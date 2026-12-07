import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../logging/app_logger.dart';
import 'local_alert.dart';

/// Schedules OS-level [LocalAlert]s. Feature-agnostic and independent of FCM.
/// Implementations never throw — notifications are best-effort.
abstract interface class NotificationService {
  /// Asks for permission (Android 13+, iOS, macOS); false when denied.
  Future<bool> requestPermission();

  /// Cancels what is still waiting to fire and schedules [alerts]. Notifications already shown stay until the person
  /// dismisses them.
  Future<void> replaceAll(List<LocalAlert> alerts);

  /// Removes everything, waiting or already shown, pushes included: for signing out.
  Future<void> clearAll();

  Future<void> showTest();

  /// The payload of each notification the person taps while the app is running.
  Stream<String> get taps;

  /// The payload of the notification whose tap started the app, if it was started by one (read once).
  Future<String?> launchPayload();
}

class LocalNotificationService implements NotificationService {
  LocalNotificationService(this._plugin, {required this._logger});

  final FlutterLocalNotificationsPlugin _plugin;
  final AppLogger _logger;
  bool _ready = false;
  final _taps = StreamController<String>.broadcast();

  /// Pushes from the server use this channel too: AndroidManifest.xml names it as Firebase's default.
  static const channelId = 'reminders';
  static const _channelName = 'Reminders';
  static const _channelDescription = 'Asset due-date reminders';

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
  );

  /// All plugin calls are guarded so the app degrades to a no-op on platforms
  /// without the plugin (e.g. widget tests) rather than throwing.
  Future<void> init() async {
    if (_ready) return;
    try {
      tzdata.initializeTimeZones();
      try {
        final timezone = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(timezone.identifier));
      } catch (e) {
        _logger.warning('Device timezone unavailable; scheduling in UTC', error: e);
        tz.setLocalLocation(tz.UTC);
      }
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
          macOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) _taps.add(payload);
        },
      );
      // Made now, not with the first local notification: a push may arrive before there has been one.
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(const AndroidNotificationChannel(channelId, _channelName,
              description: _channelDescription, importance: Importance.high));
      _ready = true;
    } catch (e, st) {
      _logger.warning('Local notifications unavailable', error: e, stackTrace: st);
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      await init();
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final androidOk = await android?.requestNotificationsPermission();
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      final iosOk = await ios?.requestPermissions(alert: true, badge: true, sound: true);
      return androidOk ?? iosOk ?? true;
    } catch (e, st) {
      _logger.warning('Notification permission request failed', error: e, stackTrace: st);
      return false;
    }
  }

  @override
  Future<void> replaceAll(List<LocalAlert> alerts) async {
    try {
      await init();
      if (!_ready) return;
      // Not cancelAll: that also takes down what is on screen and not yet read, the server's pushes among it.
      for (final pending in await _plugin.pendingNotificationRequests()) {
        await _plugin.cancel(pending.id);
      }
      for (final a in alerts) {
        await _plugin.zonedSchedule(
          a.id,
          a.title,
          a.body,
          tz.TZDateTime.from(a.when, tz.local),
          _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          payload: a.payload,
        );
      }
    } catch (e, st) {
      _logger.warning('Scheduling reminders failed', error: e, stackTrace: st);
    }
  }

  @override
  Future<void> clearAll() async {
    try {
      await init();
      if (!_ready) return;
      await _plugin.cancelAll();
    } catch (e, st) {
      _logger.warning('Clearing notifications failed', error: e, stackTrace: st);
    }
  }

  @override
  Stream<String> get taps => _taps.stream;

  @override
  Future<String?> launchPayload() async {
    try {
      await init();
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp != true) return null;
      return details?.notificationResponse?.payload;
    } catch (e, st) {
      _logger.warning('Reading the notification that started the app failed', error: e, stackTrace: st);
      return null;
    }
  }

  @override
  Future<void> showTest() async {
    try {
      await init();
      await _plugin.show(0, 'DocsBuddy', 'Notifications are working ✅', _details);
    } catch (e, st) {
      _logger.warning('Test notification failed', error: e, stackTrace: st);
    }
  }
}

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => throw UnimplementedError('notificationServiceProvider must be overridden'),
);
