// Boots the real app the way `main.dart` does (startup gate → provider scope → router → screens) on the in-memory
// backend. Only what needs a server or system UI is replaced: the backend, and the notification, push, biometric,
// camera, file, share and URL plugins. Preference stores are the real SharedPreferences-backed ones.
import 'package:docsbuddy/app.dart';
import 'package:docsbuddy/bootstrap/app_startup.dart';
import 'package:docsbuddy/bootstrap/backends/fake_backend.dart';
import 'package:docsbuddy/bootstrap/dependencies.dart';
import 'package:docsbuddy/bootstrap/startup_gate.dart';
import 'package:docsbuddy/core/error/failure_reporter.dart';
import 'package:docsbuddy/core/l10n/language_controller.dart';
import 'package:docsbuddy/core/l10n/language_store.dart';
import 'package:docsbuddy/core/logging/app_logger.dart';
import 'package:docsbuddy/core/notifications/notification_service.dart';
import 'package:docsbuddy/core/providers/core_providers.dart';
import 'package:docsbuddy/core/push/push_messaging_service.dart';
import 'package:docsbuddy/features/auth/domain/auth_repository.dart';
import 'package:docsbuddy/features/catalog/domain/catalog_repository.dart';
import 'package:docsbuddy/features/devices/domain/device_repository.dart';
import 'package:docsbuddy/features/documents/domain/document_repository.dart';
import 'package:docsbuddy/features/family/domain/family_repository.dart';
import 'package:docsbuddy/features/onboarding/application/onboarding_controller.dart';
import 'package:docsbuddy/features/onboarding/data/shared_prefs_onboarding_store.dart';
import 'package:docsbuddy/features/profile/domain/profile.dart';
import 'package:docsbuddy/features/security/application/security_providers.dart';
import 'package:docsbuddy/features/security/data/device_security.dart';
import 'package:docsbuddy/features/security/domain/security_repository.dart';
import 'package:docsbuddy/features/settings/application/appearance_controller.dart';
import 'package:docsbuddy/features/settings/data/shared_prefs_appearance_store.dart';
import 'package:docsbuddy/features/settings/domain/notification_prefs_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test/helpers/test_app.dart' show FakeBiometrics, FakePushMessagingService, RecordingLogger, RecordingNotificationService;
import 'platform_fakes.dart';
import 'robot.dart';

export 'package:flutter_test/flutter_test.dart';
export 'platform_fakes.dart' show tinyPng;
export 'robot.dart';

/// Counts permission requests on top of recording what was scheduled.
class E2ENotifications extends RecordingNotificationService {
  int permissionRequests = 0;

  @override
  Future<bool> requestPermission() {
    permissionRequests++;
    return super.requestPermission();
  }
}

/// One installation of the app: its backend, its device (preferences, biometrics, notifications) and its clock.
/// Relaunching keeps all of it, the way a real phone would.
class E2EApp {
  E2EApp({
    AuthRepository? auth,
    CatalogRepository? catalog,
    DocumentRepository? documents,
    FamilyRepository? family,
    ProfileRepository? profile,
    SecurityRepository? security,
    NotificationPrefsRepository? notificationPrefs,
    DeviceRepository? devices,
  }) : backend = FakeBackend(
          auth: auth,
          catalog: catalog,
          documents: documents,
          family: family,
          profile: profile,
          security: security,
          notificationPrefs: notificationPrefs,
          devices: devices,
        );

  final FakeBackend backend;
  final notifications = E2ENotifications();
  final push = FakePushMessagingService();
  final biometrics = FakeBiometrics();
  final logger = RecordingLogger();
  late final PlatformFakes platform;

  /// Moves the app's clock forward, e.g. past the auto-lock window.
  Duration clockSkew = Duration.zero;

  CatalogRepository get catalog => backend.createCatalogRepository();
  DocumentRepository get documents => backend.createDocumentRepository();
  FamilyRepository get family => backend.createFamilyRepository();
  ProfileRepository get profile => backend.createProfileRepository();
  AuthRepository get auth => backend.createAuthRepository();
  NotificationPrefsRepository get notificationPrefs => backend.createNotificationPrefsRepository();

  /// Runs a repository call from a test. The fakes answer after a timer, which only elapses while the test pumps.
  Future<T> query<T>(WidgetTester tester, Future<T> Function() call) async {
    var done = false;
    late T value;
    Object? error;
    call().then((v) {
      value = v;
      done = true;
    }, onError: (Object e) {
      error = e;
      done = true;
    });
    for (var i = 0; i < 100 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (error != null) throw error!;
    if (!done) fail('Backend call did not finish');
    return value;
  }

  /// Installs the app and opens it for the first time. [prefs] is what is already stored on the device.
  Future<Robot> launch(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
    Future<void> Function()? beforeBackend,
  }) async {
    platform = PlatformFakes();
    SharedPreferences.setMockInitialValues({'app_language': 'en', ...prefs});
    // A blinking cursor schedules frames for ever, so "idle" could never be detected.
    EditableText.debugDeterministicCursor = true;
    final ui = Robot(tester);
    await _pumpApp(tester, beforeBackend: beforeBackend);
    await ui.idle();
    return ui;
  }

  /// Opens the app on a device that has already finished onboarding, and signs in through the UI.
  Future<Robot> launchSignedIn(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
    final ui = await launch(tester, prefs: {'onboarding_complete': true, ...prefs});
    await ui.signIn();
    return ui;
  }

  /// Kills the process and starts it again: new widgets and providers, same device and backend.
  Future<void> relaunch(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    await _pumpApp(tester);
    await Robot(tester).idle();
  }

  Future<void> _pumpApp(WidgetTester tester, {Future<void> Function()? beforeBackend}) async {
    await tester.pumpWidget(StartupGate(
      key: UniqueKey(),
      startup: AppStartup(
        initFirebase: () async => false,
        createLogger: ({required firebaseReady}) => logger,
        reportUncaughtErrors: (_) {},
        createBackend: (_) async {
          await beforeBackend?.call();
          return backend;
        },
        loadPreferences: SharedPreferences.getInstance,
      ),
      appBuilder: (boot) {
        final reporter = FailureReporter(boot.logger);
        return ProviderScope(
          observers: [FailureObserver(reporter)],
          overrides: [
            failureReporterProvider.overrideWithValue(reporter),
            appLoggerProvider.overrideWithValue(boot.logger),
            sharedPreferencesProvider.overrideWithValue(boot.prefs),
            appearanceStoreProvider.overrideWith((ref) => SharedPrefsAppearanceStore(boot.prefs)),
            languageStoreProvider.overrideWith((ref) => SharedPrefsLanguageStore(boot.prefs)),
            onboardingStoreProvider.overrideWith((ref) => SharedPrefsOnboardingStore(boot.prefs)),
            securityPrefsStoreProvider.overrideWith((ref) => SharedPrefsSecurityPrefsStore(boot.prefs)),
            clockProvider.overrideWithValue(() => DateTime.now().add(clockSkew)),
            biometricAuthenticatorProvider.overrideWithValue(biometrics),
            notificationServiceProvider.overrideWithValue(notifications as NotificationService),
            pushMessagingServiceProvider.overrideWithValue(push as PushMessagingService),
            ...backendOverrides(boot.backend),
          ],
          child: const DocsBuddyApp(),
        );
      },
    ));
  }

  /// Tears the app down and lets any simulated network call still in flight finish.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    EditableText.debugDeterministicCursor = false;
  }
}

/// A phone-sized window when running headless; a real device keeps its own.
void usePhoneViewport(WidgetTester tester, {Size logical = const Size(390, 844)}) {
  if (tester.binding is! AutomatedTestWidgetsFlutterBinding) return;
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = logical * 3;
  addTearDown(tester.view.reset);
}

/// `testWidgets` for a whole-app scenario: phone viewport, and the app is torn down afterwards.
void appTest(
  String description,
  Future<void> Function(WidgetTester tester, E2EApp app) body, {
  E2EApp Function()? create,
  Object? skip,
}) {
  testWidgets(description, (tester) async {
    usePhoneViewport(tester);
    final app = create?.call() ?? E2EApp();
    await body(tester, app);
    await app.close(tester);
  }, skip: skip != null && skip != false);
}
