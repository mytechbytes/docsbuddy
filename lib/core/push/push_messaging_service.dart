import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_logger.dart';

/// Background isolate handler (must be top-level). Pushes are silent data pushes and sync happens on next open,
/// so there is nothing to do here.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {}

/// Transport-only wrapper over FCM silent data pushes (docs/push-setup.md). It knows nothing about the backend:
/// callers register the token themselves and react to [remoteChanges].
abstract interface class PushMessagingService {
  /// Asks for permission and starts listening. Returns false when push
  /// isn't available here (no Firebase config, desktop, tests).
  Future<bool> start();

  Future<String?> token();

  Stream<String> get tokenRefreshes;

  /// Fires when another device changed shared data (foreground data push).
  Stream<void> get remoteChanges;

  /// The payload of each push notification the person taps while the app is running or in the background.
  Stream<String> get taps;

  /// The payload of the push notification whose tap started the app, if it was started by one (read once).
  Future<String?> launchPayload();
}

class FirebasePushMessagingService implements PushMessagingService {
  FirebasePushMessagingService({required this.firebaseReady, required this._logger});

  final bool firebaseReady;
  final AppLogger _logger;
  bool _started = false;

  // Broadcast so listeners can subscribe before [start] runs.
  final _changes = StreamController<void>.broadcast();
  final _tokens = StreamController<String>.broadcast();

  @override
  Future<bool> start() async {
    if (_started) return true;
    if (!firebaseReady) return false;
    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      await FirebaseMessaging.instance.requestPermission();
      FirebaseMessaging.onMessage.listen((_) => _changes.add(null));
      FirebaseMessaging.instance.onTokenRefresh.listen(_tokens.add);
      return _started = true;
    } catch (e, st) {
      _logger.warning('Push unavailable', error: e, stackTrace: st);
      return false;
    }
  }

  @override
  Future<String?> token() async {
    if (!_started) return null;
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (e, st) {
      _logger.warning('Push token unavailable', error: e, stackTrace: st);
      return null;
    }
  }

  @override
  Stream<String> get tokenRefreshes => _tokens.stream;

  @override
  Stream<void> get remoteChanges => _changes.stream;

  // The system shows a push that arrives while the app is away, so its tap comes from Firebase, not from the local
  // notification plugin.
  @override
  Stream<String> get taps => firebaseReady
      ? FirebaseMessaging.onMessageOpenedApp.map(_payload).where((p) => p != null).cast<String>()
      : const Stream.empty();

  @override
  Future<String?> launchPayload() async {
    if (!firebaseReady) return null;
    try {
      final message = await FirebaseMessaging.instance.getInitialMessage();
      return message == null ? null : _payload(message);
    } catch (e, st) {
      _logger.warning('Reading the push that started the app failed', error: e, stackTrace: st);
      return null;
    }
  }

  static String? _payload(RemoteMessage message) => message.data['payload'] as String?;
}

final pushMessagingServiceProvider = Provider<PushMessagingService>(
  (ref) => throw UnimplementedError('pushMessagingServiceProvider must be overridden'),
);
