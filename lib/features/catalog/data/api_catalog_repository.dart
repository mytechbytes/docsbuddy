import 'dart:typed_data';

import '../../../core/data/api/api_client.dart';
import '../../../core/data/api/api_exception.dart';
import '../../../core/data/api/api_family.dart';
import '../../../core/data/json.dart';
import '../../../core/error/app_failure.dart';
import '../../../core/providers/core_providers.dart';
import '../domain/catalog_inputs.dart';
import '../domain/catalog_models.dart';
import '../domain/catalog_repository.dart';
import '../domain/common_categories.dart';
import 'catalog_mappers.dart';

/// The catalog over the DocsBuddy server. The server owns the rules (who may change what, find-or-create of rooms,
/// moving a recurring date on): each method here is one call, with the answer made into the app's own models.
class ApiCatalogRepository implements CatalogRepository {
  ApiCatalogRepository(this._client, this._family, {Clock clock = DateTime.now}) : _now = clock;

  final ApiClient _client;
  final ApiFamily _family;
  final Clock _now;

  /// The date each date of the family is due on, as last seen: marking one done names the date the person saw.
  final _dueDates = <String, DateTime>{};

  // ── mapping ──

  String? _url(Object? path) => path == null ? null : _client.absolute(path as String);

  Asset _asset(Json r) {
    final room = r['room'] as Json?;
    return Asset(
      id: r['id'] as String,
      name: r['name'] as String,
      category: CatalogMapper.categoryKindFromName(r['typeGroup'] as String?),
      categoryId: r['categoryId'] as String?,
      categoryName: r['categoryName'] as String?,
      locationName: room?['name'] as String?,
      locationId: room?['id'] as String?,
      brand: r['brand'] as String?,
      model: r['model'] as String?,
      serialNo: r['serialNo'] as String?,
      purchaseDate: CatalogMapper.date(r['purchaseDate'] as String?),
      purchasePrice: (r['purchasePrice'] as num?)?.toDouble(),
      store: r['store'] as String?,
      imageUrl: _url(r['imageUrl']),
      // The order the person wrote them in is kept: a Dart map keeps the order it was filled in.
      properties: {for (final p in (r['properties'] as List? ?? const []).cast<Json>()) p['label'] as String: p['value'] as String},
    );
  }

  Reminder _reminder(Json r) {
    final label = r['label'] as String;
    final due = DateTime.parse(r['dueDate'] as String);
    _dueDates[r['id'] as String] = due;
    return Reminder(
      id: r['id'] as String,
      assetId: r['assetId'] as String,
      assetName: (r['assetName'] as String?) ?? '',
      kind: CatalogMapper.reminderKindFor(r['kind'] as String?, label),
      label: label,
      dueDate: due,
      recurrence: CatalogMapper.recurrenceFromDb(r['recurrence'] as String?),
      notifyOffsets: (r['notifyOffsets'] as List?)?.cast<int>() ?? const [30, 7, 1],
      provider: r['provider'] as String?,
      policyNo: r['policyNo'] as String?,
      cost: (r['cost'] as num?)?.toDouble(),
      notes: r['notes'] as String?,
      assetImageUrl: _url(r['assetImageUrl']),
    );
  }

  Location _room(Json r) => Location(
        id: r['id'] as String,
        name: r['name'] as String,
        assetCount: (r['assetCount'] as num?)?.toInt() ?? 0,
        kind: 'room',
        imageUrl: _url(r['imageUrl']),
      );

  AssetCategory _category(Json r) => AssetCategory(
        id: r['id'] as String,
        slug: (r['slug'] as String?) ?? 'other',
        name: (r['name'] as String?) ?? 'Other',
        iconToken: r['icon'] as String?,
        defaults: ((r['reminders'] as List?) ?? const []).cast<Json>().map((d) => DefaultReminder(
              kind: ReminderKind.values.asNameMap()[d['kind']] ?? ReminderKind.other,
              label: (d['label'] as String?) ?? 'Reminder',
              startMonths: (d['startMonths'] as num?)?.toInt() ?? 12,
              recurrence: CatalogMapper.recurrenceFromDb(d['recurrence'] as String?),
            )).toList(),
      );

  Json _assetBody(AssetInput i) => {
        'name': i.name.trim(),
        'typeGroup': i.category.name,
        // Only a type of the catalog has an id the server knows; the rest ride as the family's own words.
        'categoryId': isDbCategoryId(i.categoryId) ? i.categoryId : null,
        'customType': isDbCategoryId(i.categoryId) ? null : i.typeName,
        'roomName': i.locationName?.trim().isEmpty ?? true ? null : i.locationName!.trim(),
        'brand': i.brand,
        'model': i.model,
        'serialNo': i.serialNo,
        'purchaseDate': i.purchaseDate == null ? null : CatalogMapper.dbDate(i.purchaseDate!),
        'purchasePrice': i.purchasePrice,
        'store': i.store,
        'properties': [for (final e in i.properties.entries) {'label': e.key, 'value': e.value}],
      };

  Json _reminderBody(ReminderInput i) => {
        'kind': i.kind.name,
        'label': i.label.trim().isEmpty ? i.kind.label : i.label.trim(),
        'dueDate': CatalogMapper.dbDate(i.dueDate),
        'recurrence': CatalogMapper.recurrenceToDb(i.recurrence),
        'notifyOffsets': i.notifyOffsets,
        'provider': i.provider,
        'policyNo': i.policyNo,
        'cost': i.cost,
        'notes': i.notes,
      };

  // ── reads ──

  @override
  Future<List<Asset>> assets() => guardApi(() async =>
      itemsOf(await _client.get(await _family.path('/assets'))).map(_asset).toList());

  @override
  Future<Asset> asset(String id) => guardApi(() async => _asset(await _client.get(await _family.path('/assets/$id')) as Json));

  @override
  Future<List<AssetCategory>> categories() =>
      guardApi(() async => itemsOf(await _client.get('/api/v1/docsbuddy/categories')).map(_category).toList());

  @override
  Future<List<Location>> locations() =>
      guardApi(() async => itemsOf(await _client.get(await _family.path('/rooms'))).map(_room).toList());

  @override
  Future<List<Reminder>> upcomingReminders({int? withinDays}) => guardApi(() async {
        final until = withinDays == null ? null : _now().add(Duration(days: withinDays));
        final rows = itemsOf(await _client.get(await _family.path('/reminders'),
            query: {'status': 'open', if (until != null) 'dueBefore': CatalogMapper.dbDate(until)}));
        return rows.map(_reminder).toList();
      });

  @override
  Future<List<Reminder>> remindersFor(String assetId) => guardApi(() async =>
      itemsOf(await _client.get(await _family.path('/assets/$assetId/reminders'), query: {'status': 'open'}))
          .map(_reminder)
          .toList());

  @override
  Future<String?> resolveImageUrl(String? imageRef) async {
    if (imageRef == null || imageRef.isEmpty) return null;
    // Addresses come from the server already signed; a stale one is refreshed by loading the list again.
    return _client.absolute(imageRef);
  }

  // ── assets ──

  @override
  Future<Asset> addAsset(AssetInput input) => guardApi(() async =>
      _asset(await _client.post(await _family.path('/assets'), body: _assetBody(input)) as Json));

  @override
  Future<Asset> updateAsset(String id, AssetInput input) => guardApi(() async =>
      _asset(await _client.put(await _family.path('/assets/$id'), body: _assetBody(input)) as Json));

  @override
  Future<void> deleteAsset(String id) => guardApi(() async => _client.delete(await _family.path('/assets/$id')));

  @override
  Future<Asset> setAssetImage(
    String assetId, {
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) =>
      guardApi(() async => _asset(await _client.upload('PUT', await _family.path('/assets/$assetId/photo'),
          field: 'file', bytes: bytes, fileName: fileName, mimeType: mimeType) as Json));

  // ── dates ──

  @override
  Future<Reminder> addReminder(String assetId, ReminderInput input) => guardApi(() async =>
      _reminder(await _client.post(await _family.path('/assets/$assetId/reminders'), body: _reminderBody(input)) as Json));

  @override
  Future<Reminder> updateReminder(String id, ReminderInput input) => guardApi(() async =>
      _reminder(await _client.put(await _family.path('/reminders/$id'), body: _reminderBody(input)) as Json));

  @override
  Future<void> deleteReminder(String id) => guardApi(() async {
        await _client.delete(await _family.path('/reminders/$id'));
        _dueDates.remove(id);
      });

  @override
  Future<void> completeReminder(String reminderId) => guardApi(() async {
        var due = _dueDates[reminderId];
        if (due == null) {
          // Not seen in this run of the app: ask which date it is on.
          final all = itemsOf(await _client.get(await _family.path('/reminders'), query: {'status': 'open'}));
          all.forEach(_reminder);
          due = _dueDates[reminderId];
        }
        if (due == null) throw const ServerFailure('This date was done or removed already. Look again.');
        try {
          final answer = await _client.post(await _family.path('/reminders/$reminderId/complete'),
              body: {'dueDate': CatalogMapper.dbDate(due)}) as Json;
          _reminder(answer['reminder'] as Json);
        } on ApiException catch (e) {
          // Someone else did it first, or it changed: a second tap finds it done.
          if (e.status == 409) {
            _dueDates.remove(reminderId);
            throw const ValidationFailure('This date was changed or done already. Look again.');
          }
          rethrow;
        }
      });

  // ── rooms ──

  @override
  Future<Location> createLocation(String name) => guardApi(() async =>
      _room(await _client.post(await _family.path('/rooms'), body: {'name': name.trim()}) as Json));

  @override
  Future<void> updateLocation(String id, {String? name}) => guardApi(() async {
        if (name == null || name.trim().isEmpty) return;
        await _client.patch(await _family.path('/rooms/$id'), body: {'name': name.trim()});
      });

  @override
  Future<void> deleteLocation(String id) =>
      guardApi(() async => _client.delete(await _family.path('/rooms/$id')));

  @override
  Future<void> reorderLocations(List<String> orderedIds) =>
      guardApi(() async => _client.put(await _family.path('/rooms/order'), body: {'roomIds': orderedIds}));

  @override
  Future<void> setLocationImage(
    String locationId, {
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) =>
      guardApi(() async => _client.upload('PUT', await _family.path('/rooms/$locationId/photo'),
          field: 'file', bytes: bytes, fileName: fileName, mimeType: mimeType));
}
