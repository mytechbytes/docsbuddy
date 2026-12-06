import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

import '../../core/config/env.dart';
import '../../core/data/api/api_client.dart';
import '../../core/data/api/api_family.dart';
import '../../core/data/api/api_session.dart';
import '../../core/data/api/oauth_browser.dart';
import '../../core/data/secure_store.dart';
import '../../core/logging/app_logger.dart';
import '../../features/auth/data/api_auth_repository.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/catalog/data/api_catalog_repository.dart';
import '../../features/catalog/domain/catalog_repository.dart';
import '../../features/devices/data/device_repositories.dart';
import '../../features/devices/domain/device_repository.dart';
import '../../features/documents/data/api_document_repository.dart';
import '../../features/documents/domain/document_repository.dart';
import '../../features/family/data/api_family_repository.dart';
import '../../features/family/domain/family_repository.dart';
import '../../features/profile/data/api_profile_repository.dart';
import '../../features/profile/domain/profile.dart';
import '../../features/security/data/api_security_repository.dart';
import '../../features/security/domain/security_repository.dart';
import '../../features/settings/data/api_notification_prefs_repository.dart';
import '../../features/settings/domain/notification_prefs_repository.dart';
import '../backend_module.dart';

/// The DocsBuddy server: accounts, families, things, dates, papers and reminders, over HTTPS with a bearer token. All
/// of what is specific to it (the address, the tokens kept in the keychain or keystore) stays inside this file.
class ApiBackend implements BackendModule {
  ApiBackend(this._client, {required this._logger, OAuthBrowser? browser})
      : _family = ApiFamily(_client),
        _browser = browser ?? SystemOAuthBrowser() {
    _devices = ApiDeviceRepository(_client, appVersion: Env.appVersion.isEmpty ? null : Env.appVersion);
  }

  final ApiClient _client;
  final AppLogger _logger;
  final ApiFamily _family;
  final OAuthBrowser _browser;
  late final ApiDeviceRepository _devices;

  static Future<ApiBackend> initialize({required AppLogger logger}) async {
    final base = Uri.parse(Env.apiBaseUrl);
    if (base.scheme != 'https' && !(Env.allowsPlainHttp && base.scheme == 'http')) {
      throw StateError('API_BASE_URL must be an https address.');
    }
    // The tokens live in the Keychain / Keystore. The store degrades instead of throwing: an unreadable keystore
    // must not stop the app from starting, it only means signing in again.
    final vault = SecureStore(const FlutterSecureStorage(), logger: logger);
    final session = ApiSession(vault);
    await session.load();
    return ApiBackend(ApiClient(base, session, logger: logger), logger: logger);
  }

  @override
  String get label => 'DocsBuddy server';

  @override
  AuthRepository createAuthRepository() => ApiAuthRepository(
        _client,
        _family,
        browser: _browser,
        redirectUrl: Env.authRedirectUrl,
        onSignOut: _devices.forget,
        logger: _logger,
      );

  @override
  CatalogRepository createCatalogRepository() => ApiCatalogRepository(_client, _family);

  @override
  DocumentRepository createDocumentRepository() => ApiDocumentRepository(_client, _family);

  @override
  FamilyRepository createFamilyRepository() => ApiFamilyRepository(_client, _family);

  @override
  ProfileRepository createProfileRepository() => ApiProfileRepository(
        _client,
        logger: _logger,
        localTimezone: () async => (await FlutterTimezone.getLocalTimezone()).identifier,
      );

  @override
  SecurityRepository createSecurityRepository() => ApiSecurityRepository(_client);

  @override
  NotificationPrefsRepository createNotificationPrefsRepository() => ApiNotificationPrefsRepository(_client);

  @override
  DeviceRepository createDeviceRepository() => _devices;
}
