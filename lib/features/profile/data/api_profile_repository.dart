import 'dart:typed_data';

import '../../../core/data/api/api_client.dart';
import '../../../core/data/api/api_exception.dart';
import '../../../core/data/json.dart';
import '../../../core/logging/app_logger.dart';
import '../domain/profile.dart';

/// The person over the DocsBuddy server. The mobile number is changed by a code the server texts (and the password),
/// never by the profile form.
class ApiProfileRepository implements ProfileRepository {
  ApiProfileRepository(this._client, {required this.localTimezone, required this.logger});

  final ApiClient _client;
  final Future<String> Function() localTimezone;
  final AppLogger logger;

  Profile _profile(Json me) => Profile(
        id: me['id'] as String,
        displayName: (me['name'] as String?) ?? 'You',
        email: (me['email'] as String?) ?? '',
        avatarUrl: me['avatarUrl'] == null ? null : _client.absolute(me['avatarUrl'] as String),
        phone: me['phone'] as String?,
        timezone: me['timezone'] as String?,
        verified: me['emailVerified'] == true,
      );

  Future<Profile> _me() async => _profile(await _client.get('/api/v1/docsbuddy/me') as Json);

  /// What the server holds, as the form it takes back: leaving a field out would empty it.
  Future<Json> _form(Json stored) async {
    final user = stored['user'] as Json;
    return {
      'firstName': stored['firstName'],
      'lastName': stored['lastName'],
      'name': user['name'],
      'jobTitle': user['jobTitle'] ?? '',
      'company': stored['company'] ?? '',
      'timezone': stored['timezone'] ?? '',
      'language': stored['language'] ?? '',
      'country': stored['country'] ?? '',
      'address': stored['address'] ?? '',
      'city': stored['city'] ?? '',
      'postcode': stored['postcode'] ?? '',
      'dateOfBirth': stored['dateOfBirth'] ?? '',
      'customFields': stored['customFields'] ?? const {},
    };
  }

  @override
  Future<Profile> get() => guardApi(_me);

  @override
  Future<Profile> update({String? displayName}) => guardApi(() async {
        if (displayName != null && displayName.trim().isNotEmpty) {
          final form = await _form(await _client.get('/api/v1/profile') as Json);
          form['name'] = displayName.trim();
          await _client.patch('/api/v1/profile', body: form);
        }
        return _me();
      });

  @override
  Future<void> requestPhoneCode({required String phone, required String currentPassword}) => guardApi(() =>
      _client.post('/api/v1/profile/phone/code', body: {'phone': phone, 'currentPassword': currentPassword}));

  @override
  Future<Profile> confirmPhone({required String phone, required String code}) => guardApi(() async {
        await _client.post('/api/v1/profile/phone/verify', body: {'phone': phone, 'code': code.trim()});
        return _me();
      });

  @override
  Future<Profile> removePhone({required String currentPassword}) => guardApi(() async {
        await _client.delete('/api/v1/profile/phone', body: {'currentPassword': currentPassword});
        return _me();
      });

  @override
  Future<Profile> setAvatar({required Uint8List bytes, required String fileName, required String mimeType}) =>
      guardApi(() async {
        await _client.upload('POST', '/api/v1/profile/avatar', field: 'picture', bytes: bytes, fileName: fileName, mimeType: mimeType);
        return _me();
      });

  @override
  Future<void> deleteAccount({required String currentPassword}) =>
      guardApi(() => _client.post('/api/v1/profile/delete', body: {'currentPassword': currentPassword}));

  @override
  Future<void> syncTimezone() async {
    try {
      final zone = await localTimezone();
      final form = await _form(await _client.get('/api/v1/profile') as Json);
      if (form['timezone'] == zone) return;
      form['timezone'] = zone;
      await _client.patch('/api/v1/profile', body: form);
    } catch (e, st) {
      logger.warning('Timezone sync failed', error: e, stackTrace: st);
    }
  }
}

/// Whether an answer said the sign-in is no longer good.
bool isSignedOut(Object e) => e is ApiException && e.status == 401;
