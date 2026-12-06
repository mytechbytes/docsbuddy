import 'package:flutter/foundation.dart';

/// Which backend the app talks to. A new one needs a value here and a `BackendModule`.
enum BackendKind { fake, api }

/// Compile-time configuration from `--dart-define`.
///
/// `BACKEND` selects the implementation (`fake`, `api`); when absent, the DocsBuddy server is used if `API_BASE_URL` is
/// given, otherwise the in-memory fake so every screen runs without a server.
abstract final class Env {
  static const _backend = String.fromEnvironment('BACKEND');

  /// Where the DocsBuddy server is, such as `https://api.docsbuddy.mytechbytes.in`.
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// App Link / Universal Link served from the marketing site.
  static const authRedirectAppLink = 'https://docsbuddy.mytechbytes.in/login-callback';

  /// Custom-scheme address the app is registered for in Info.plist / AndroidManifest. The server sends the browser
  /// back to it after a sign-in with Google or Microsoft, and must list it in `APP_REDIRECT_URIS`.
  static const authRedirectScheme = 'in.mytechbytes.docsbuddy://login-callback';

  /// Where a sign-in in the browser returns to. The custom scheme is used on every platform: it needs no domain files.
  static String get authRedirectUrl => authRedirectScheme;

  static bool get hasApi => apiBaseUrl.isNotEmpty;

  /// Whether `BACKEND` was given, as opposed to being chosen by the absence of a server address.
  static bool get backendWasChosen => _backend.isNotEmpty;

  static BackendKind get backend =>
      BackendKind.values.asNameMap()[_backend] ?? (hasApi ? BackendKind.api : BackendKind.fake);

  /// The app's own version, sent with the phone's address for push.
  static const appVersion = String.fromEnvironment('APP_VERSION');

  /// Debug builds may talk to a server on this machine without https.
  static bool get allowsPlainHttp => kDebugMode;
}
