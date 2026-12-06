/// Features that are built but not connected end-to-end yet (they need a deployed function or provider account).
/// Each is off until its flag is set, and the UI shows it disabled as "Coming soon".
///
/// Enable one per build with `--dart-define=FEATURE_EMAIL_REMINDERS=true` (CI: a repository variable of the
/// same name). See docs/feature-flags.md.
enum AppFeature {
  /// Settings → Push notifications. The server sends reminders and family
  /// sync wakes through Firebase Cloud Messaging, so it needs
  /// `FCM_SERVICE_ACCOUNT_JSON` on the server and a Firebase app in the build.
  pushReminders(live: bool.fromEnvironment('FEATURE_PUSH_REMINDERS')),

  /// Settings → Email reminders. Sent by the server's reminder worker, so it
  /// needs the worker running (`STARTERKIT_WORKER`) and outgoing mail set up.
  emailReminders(live: bool.fromEnvironment('FEATURE_EMAIL_REMINDERS')),

  /// Settings → WhatsApp reminders. The server has no WhatsApp sender yet, so
  /// this stays off.
  whatsappReminders(live: bool.fromEnvironment('FEATURE_WHATSAPP_REMINDERS')),

  /// "Continue with Apple". Needs Apple sign-in set up on the server.
  appleSignIn(live: bool.fromEnvironment('FEATURE_APPLE_SIGN_IN')),

  /// "Continue with Microsoft". Needs the Entra app and its setup on the server.
  microsoftSignIn(live: bool.fromEnvironment('FEATURE_MICROSOFT_SIGN_IN'));

  const AppFeature({required this.live});

  /// Whether the feature works end-to-end in this build.
  final bool live;
}
