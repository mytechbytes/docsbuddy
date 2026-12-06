import '../../auth/application/auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';

import '../domain/asset_search.dart';
import '../domain/catalog_models.dart';
import '../domain/catalog_repository.dart';
import '../domain/common_categories.dart';
import '../domain/reminder_ordering.dart';
import 'rooms_controller.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => throw UnimplementedError('catalogRepositoryProvider must be overridden'),
);

/// The repository, read again when somebody else signs in ([sessionEpochProvider]).
CatalogRepository _catalog(Ref ref) {
  ref.watch(sessionEpochProvider);
  return ref.watch(catalogRepositoryProvider);
}


// ── Queries ──

final upcomingRemindersProvider = FutureProvider<List<Reminder>>((ref) {
  return _catalog(ref).upcomingReminders();
});

final assetsProvider = FutureProvider<List<Asset>>((ref) {
  return _catalog(ref).assets();
});

final assetProvider = FutureProvider.family<Asset, String>((ref, id) {
  return _catalog(ref).asset(id);
});

final assetRemindersProvider = FutureProvider.family<List<Reminder>, String>((ref, assetId) {
  return _catalog(ref).remindersFor(assetId);
});

/// The appliance/vehicle type catalog (specific types only). Falls back to the built-in common types when the
/// backend catalog is empty or unreachable, so the picker is never blank.
final categoriesProvider = FutureProvider<List<AssetCategory>>((ref) async {
  try {
    final all = await _catalog(ref).categories();
    final specific = all.where((c) => !c.isGeneric).toList();
    if (specific.isNotEmpty) return specific;
  } catch (e, st) {
    ref.read(appLoggerProvider).warning('Category catalog unavailable; using built-ins', error: e, stackTrace: st);
  }
  return commonAssetCategories;
});

/// Displayable URL for a stored image reference (signed for bucket paths),
/// cached per reference so list rows don't re-sign on every rebuild.
final assetImageUrlProvider = FutureProvider.family<String?, String>((ref, imageRef) {
  return _catalog(ref).resolveImageUrl(imageRef);
});

// ── Derived read models ──

/// Search results across assets and services (empty query → nothing). Dropped when the query is, so a query typed and
/// changed is not kept.
final catalogSearchProvider =
    Provider.autoDispose.family<({List<Asset> assets, List<Reminder> reminders}), String>((ref, query) {
  if (query.trim().isEmpty) return (assets: const <Asset>[], reminders: const <Reminder>[]);
  final assets = ref.watch(assetsProvider).value ?? const <Asset>[];
  final reminders = ref.watch(upcomingRemindersProvider).value ?? const <Reminder>[];
  return (
    assets: assets.where((a) => assetMatches(a, query)).toList(),
    reminders: reminders.where((r) => reminderMatches(r, query)).toList(),
  );
});

/// The Assets tab list filtered by its search box. Worked out from the list already loaded, so that typing changes
/// the rows at once: a provider of its own for each query would show the loader on every keystroke.
final filteredAssetsProvider = Provider.autoDispose.family<AsyncValue<List<Asset>>, String>((ref, query) {
  return ref.watch(assetsProvider).whenData((assets) => assets.where((a) => assetMatches(a, query)).toList());
});

/// Appliance-picker types filtered by its search box (worked out from the loaded types, as above).
final filteredCategoriesProvider = Provider.autoDispose.family<AsyncValue<List<AssetCategory>>, String>((ref, query) {
  return ref.watch(categoriesProvider).whenData((categories) => categories.where((c) => categoryMatches(c, query)).toList());
});

/// An asset's services, most urgent first, plus the soonest one.
final assetServicesProvider =
    FutureProvider.family<({List<Reminder> all, Reminder? next}), String>((ref, assetId) async {
  final list = await ref.watch(assetRemindersProvider(assetId).future);
  return (all: list, next: soonest(list));
});

/// One room with the appliances in it and each appliance's services.
typedef RoomDetail = ({Location room, List<({Asset asset, List<Reminder> reminders})> appliances});

final roomDetailProvider = FutureProvider.family<RoomDetail?, String>((ref, locationId) async {
  // A list, not a record: see `dashboardViewProvider`.
  final loaded = await Future.wait<Object>([
    ref.watch(locationsProvider.future),
    ref.watch(assetsProvider.future),
    ref.watch(upcomingRemindersProvider.future),
  ]);
  final rooms = loaded[0] as List<Location>;
  final assets = loaded[1] as List<Asset>;
  final reminders = loaded[2] as List<Reminder>;
  final room = rooms.where((l) => l.id == locationId).firstOrNull;
  if (room == null) return null;
  return (
    room: room,
    appliances: [
      for (final a in assets.where((a) => a.isIn(room))) (asset: a, reminders: remindersForAsset(a.id, reminders)),
    ],
  );
});

// ── Invalidation ──

/// Refreshes catalog reads after a mutation or on pull-to-refresh.
class CatalogRefresher {
  CatalogRefresher(this._ref);
  final Ref _ref;

  void all() {
    _ref.invalidate(upcomingRemindersProvider);
    _ref.invalidate(assetsProvider);
    _ref.invalidate(locationsProvider);
  }

  void asset(String assetId) {
    _ref.invalidate(assetProvider(assetId));
    _ref.invalidate(assetRemindersProvider(assetId));
    all();
  }
}

final catalogRefresherProvider = Provider<CatalogRefresher>((ref) => CatalogRefresher(ref));
