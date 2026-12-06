import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart';

import '../core/providers/core_providers.dart';
import '../features/auth/application/auth_providers.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/catalog/application/catalog_providers.dart';
import '../features/catalog/domain/catalog_repository.dart';
import '../features/devices/application/push_registration.dart';
import '../features/devices/domain/device_repository.dart';
import '../features/documents/application/document_providers.dart';
import '../features/documents/domain/document_repository.dart';
import '../features/family/application/family_controller.dart';
import '../features/family/domain/family_repository.dart';
import '../features/profile/application/profile_providers.dart';
import '../features/profile/domain/profile.dart';
import '../features/security/application/security_providers.dart';
import '../features/security/domain/security_repository.dart';
import '../features/settings/application/settings_providers.dart';
import '../features/settings/domain/notification_prefs_repository.dart';

/// Abstract factory for everything that talks to a backend. One implementation per backend (the DocsBuddy server, the in-memory
/// fake); every repository is a method here, so a backend that forgets one fails to compile.
abstract interface class BackendModule {
  /// Shown in Settings → App → Backend.
  String get label;

  AuthRepository createAuthRepository();
  CatalogRepository createCatalogRepository();
  DocumentRepository createDocumentRepository();
  FamilyRepository createFamilyRepository();
  ProfileRepository createProfileRepository();
  SecurityRepository createSecurityRepository();
  NotificationPrefsRepository createNotificationPrefsRepository();
  DeviceRepository createDeviceRepository();
}

/// Binds [backend] to the app's repository providers. Backend-independent
/// wiring rules live here once, not in each module.
List<Override> backendOverrides(BackendModule backend) => [
      backendLabelProvider.overrideWithValue(backend.label),
      authRepositoryProvider.overrideWith((ref) => backend.createAuthRepository()),
      catalogRepositoryProvider.overrideWith((ref) {
        // Family-scoped data: rebuild when membership changes (create/join/leave).
        ref.watch(familyScopeProvider);
        _watchSession(ref);
        return backend.createCatalogRepository();
      }),
      documentRepositoryProvider.overrideWith((ref) {
        _watchSession(ref);
        return backend.createDocumentRepository();
      }),
      familyRepositoryProvider.overrideWith((ref) {
        _watchSession(ref);
        return backend.createFamilyRepository();
      }),
      profileRepositoryProvider.overrideWith((ref) {
        _watchSession(ref);
        return backend.createProfileRepository();
      }),
      securityRepositoryProvider.overrideWith((ref) {
        _watchSession(ref);
        return backend.createSecurityRepository();
      }),
      notificationPrefsRepositoryProvider.overrideWith((ref) {
        _watchSession(ref);
        return backend.createNotificationPrefsRepository();
      }),
      deviceRepositoryProvider.overrideWith((ref) {
        _watchSession(ref);
        return backend.createDeviceRepository();
      }),
    ];

/// Everything of one person's is rebuilt when somebody signs in or out ([sessionEpochProvider]): the next person on the phone must not meet the last one's data, or their cached answers (a two-factor check
/// that was "not needed", a family, a push registration).
void _watchSession(Ref ref) => ref.watch(sessionEpochProvider);
