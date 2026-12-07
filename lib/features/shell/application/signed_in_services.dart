import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notifications/notification_service.dart';
import '../../../core/push/push_messaging_service.dart';
import '../../../routing/app_router.dart';
import '../../auth/application/auth_providers.dart';
import '../../catalog/application/catalog_sync.dart';
import '../../devices/application/push_registration.dart';
import '../../reminders/application/reminder_notification_sync.dart';
import '../../reminders/domain/notification_payload.dart';

/// The work that goes on while somebody is signed in: local reminder notifications, a refresh when another family
/// member's change arrives by push, and registering this phone for push. It is watched from the top of the app, not from
/// a screen: a screen that is covered by another stops listening, and notifications would then lag behind a change made
/// on the page above it.
final signedInServicesProvider = Provider<void>((ref) {
  if (ref.watch(authStateProvider).value != true) return;
  ref.watch(reminderNotificationSyncProvider);
  ref.watch(remoteChangeSyncProvider);
  ref.watch(pushRegistrationProvider);
  ref.watch(notificationTapsProvider);
});

/// Tapping a reminder notification, scheduled on the phone or pushed by the server, opens the asset it is about,
/// whether the app was running or the tap started it.
final notificationTapsProvider = Provider.autoDispose<void>((ref) {
  final service = ref.watch(notificationServiceProvider);
  final push = ref.watch(pushMessagingServiceProvider);
  final router = ref.read(routerProvider);
  void open(String? payload) {
    final location = locationForPayload(payload);
    if (location != null) router.push(location);
  }

  final taps = [service.taps.listen(open), push.taps.listen(open)];
  ref.onDispose(() {
    for (final tap in taps) {
      tap.cancel();
    }
  });
  service.launchPayload().then(open);
  push.launchPayload().then(open);
});
