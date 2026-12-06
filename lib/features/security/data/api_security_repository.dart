import '../../../core/data/api/api_client.dart';
import '../../../core/data/api/api_exception.dart';
import '../../../core/data/json.dart';
import '../../../core/error/app_failure.dart';
import '../domain/security_models.dart';
import '../domain/security_repository.dart';

/// Two-step verification and sessions over the DocsBuddy server. Setting it up and turning it off ask for the
/// account's password, which the server checks; the second step at sign-in is finished with the flow the server gave.
class ApiSecurityRepository implements SecurityRepository {
  ApiSecurityRepository(this._client);

  final ApiClient _client;

  /// The one authenticator an account has stands under this name: the server keeps it as a setting of the account.
  static const _factor = 'totp';

  @override
  Future<SecurityStatus> status() => guardApi(() async {
        final overview = await _client.get('/api/v1/security') as Json;
        final two = overview['twoStep'] as Json?;
        if (two == null || two['enabled'] != true) return const SecurityStatus();
        final at = two['enabledAt'] as String?;
        return SecurityStatus(totpFactorId: _factor, enrolledAt: at == null ? null : DateTime.tryParse(at));
      });

  @override
  Future<TotpEnrollment> enrollTotp({String? currentPassword}) => guardApi(() async {
        final answer = await _client.post('/api/v1/security/mfa/setup', body: {'currentPassword': currentPassword ?? ''}) as Json;
        return TotpEnrollment(factorId: _factor, secret: answer['secret'] as String, uri: answer['url'] as String);
      });

  @override
  Future<List<String>> verifyTotp({required String factorId, required String code}) => guardApi(() async {
        final answer = await _client.post('/api/v1/security/mfa/enable', body: {'code': code.trim()}) as Json;
        return ((answer['recoveryCodes'] as List?) ?? const []).cast<String>();
      });

  @override
  Future<void> disableTotp(String factorId, {String? currentPassword, String? code}) => guardApi(() async {
        await _client.post('/api/v1/security/mfa/disable',
            body: {'currentPassword': currentPassword ?? '', 'code': (code ?? '').trim()});
      });

  @override
  Future<bool> needsMfaChallenge() async => _client.session.pendingSecondStep != null;

  @override
  Future<void> verifyMfaChallenge(String code) => guardApi(() async {
        final flow = _client.session.pendingSecondStep;
        if (flow == null) throw const ValidationFailure('No authenticator enrolled.', reason: FailureReason.noAuthenticator);
        final result = await _client.post('/api/v1/app/auth/mfa/verify', auth: false, body: {'flow': flow, 'code': code.trim()}) as Json;
        final status = await _client.acceptSignIn(result);
        if (status != 'signed_in') throw const AuthFailure('Sign-in didn’t finish. Please try again.', reason: FailureReason.signInIncomplete);
      });

  @override
  Future<SessionInfo> currentSession() => guardApi(() async {
        final items = ((await _client.get('/api/v1/security/sessions')) as Json)['items'] as List? ?? const [];
        final mine = items.cast<Json>().where((s) => s['current'] == true).firstOrNull;
        if (mine == null) return const SessionInfo(device: 'This device');
        final device = [mine['device'], mine['os']].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
        return SessionInfo(
          device: device.isEmpty ? 'This device' : device,
          lastSignIn: DateTime.tryParse((mine['createdAt'] as String?) ?? ''),
        );
      });

  @override
  Future<void> signOutOtherDevices() =>
      guardApi(() async => _client.post('/api/v1/app/auth/logout-others'));
}

/// Whether the server wants the second step to be a code from the authenticator or one of the recovery codes: both are
/// typed into the same box, so the app does not tell them apart.
bool looksLikeRecoveryCode(String code) => code.replaceAll(RegExp(r'[\s-]'), '').length > 6;

/// Re-exported so the data layer has one place to ask about a refusal.
bool isRefused(Object e, String code) => e is ApiException && e.code == code;
