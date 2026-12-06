import '../../../core/data/api/api_client.dart';
import '../../../core/data/api/api_exception.dart';
import '../../../core/data/json.dart';
import '../domain/notification_prefs.dart';
import '../domain/notification_prefs_repository.dart';

/// How the person wants to be reminded, kept by the DocsBuddy server so that the messages it sends follow it.
class ApiNotificationPrefsRepository implements NotificationPrefsRepository {
  ApiNotificationPrefsRepository(this._client);

  final ApiClient _client;

  /// What the server knows how to do; a choice it does not offer (WhatsApp) is not sent.
  static const _offered = ['push', 'email', 'local'];

  NotificationPrefs _prefs(Json r) => NotificationPrefs(
        channels: (r['channels'] as List?)?.cast<String>() ?? const ['push', 'local'],
        defaultOffsets: (r['defaultOffsets'] as List?)?.cast<int>() ?? const [30, 7, 1],
        quietStart: (r['quietStart'] as String?) ?? '22:00',
        quietEnd: (r['quietEnd'] as String?) ?? '07:00',
      );

  @override
  Future<NotificationPrefs> get() =>
      guardApi(() async => _prefs(await _client.get('/api/v1/docsbuddy/reminder-preferences') as Json));

  @override
  Future<NotificationPrefs> update(NotificationPrefs prefs) => guardApi(() async => _prefs(
      await _client.put('/api/v1/docsbuddy/reminder-preferences', body: {
        'channels': prefs.channels.where(_offered.contains).toList(),
        'defaultOffsets': prefs.defaultOffsets,
        'quietStart': prefs.quietStart,
        'quietEnd': prefs.quietEnd,
      }) as Json));
}
