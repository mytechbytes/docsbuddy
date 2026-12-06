# Notifications setup

## What's already done (no setup needed)

**On-device reminder notifications** are implemented and need no backend:
- `core/notifications/notification_service.dart` schedules OS-level local
  notifications at the 30/7/1/0-day thresholds (09:00 local) for upcoming
  reminders, re-arming whenever the reminder set changes.
- Android manifest has `POST_NOTIFICATIONS` + the reboot receiver; gradle has
  core-library desugaring (both required by `flutter_local_notifications`).
- Settings → **Enable reminders** requests permission and fires a test.

This already delivers the "never miss a renewal" promise offline. The only
user-facing step: **tap Settings → Enable reminders** once to grant permission.

> iOS extra (when you build iOS): in `ios/Runner/AppDelegate.swift` add
> `UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate`
> in `didFinishLaunching` so notifications present in the foreground.

## FCM (push from the server)

Push is sent by `docsbuddy-server`, through Firebase Cloud Messaging. It carries two things: the reminder itself (the
server's worker sends it at 09:00 local time, outside the person's quiet hours, for the days they chose), and a message
with no content that wakes the app on the family's other phones to look again after someone changes something. Reminders
also fire on the device without it.

### ✅ Wired in the app (Android)

- `android/app/google-services.json` + the `com.google.gms.google-services`
  Gradle plugin (app + settings).
- `firebase_core` + `firebase_messaging` in `pubspec.yaml`.
- `lib/core/notifications/fcm_service.dart` — initialises Firebase, requests
  permission, **registers the phone's token with the server** (`POST /api/v1/docsbuddy/devices`), and on a foreground
  message refreshes the catalog. A top-level background handler is registered. Started from `HomeShell` after sign-in
  (all guarded, so platforms without config are a no-op).

### Still on you

1. **The server's Firebase key.** Make a service account and set `FCM_SERVICE_ACCOUNT_JSON` on the server
   ([service-credentials.md](service-credentials.md)). Without it the server sends nothing by push.
2. **iOS** (when you ship it): add an iOS app in Firebase → download
   **`GoogleService-Info.plist`** into `ios/Runner/` (via Xcode), enable the
   **Push Notifications** + **Background Modes → Remote notifications**
   capabilities, and upload an **APNs key** in Firebase → Cloud Messaging.
3. **Switch the setting on.** Settings → Push notifications is off in a build until `FEATURE_PUSH_REMINDERS=true`
   ([feature-flags.md](feature-flags.md)).
4. **Test:** with the server running its worker, change a reminder on one phone and watch another phone of the same
   family refresh; or use Firebase Console → Cloud Messaging → send a test message to the registered token.
