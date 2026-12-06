import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../../core/data/api/api_client.dart';
import '../../../core/data/api/api_exception.dart';
import '../../../core/data/api/api_family.dart';
import '../../../core/data/api/oauth_browser.dart';
import '../../../core/data/json.dart';
import '../../../core/error/app_failure.dart';
import '../../../core/logging/app_logger.dart';
import '../domain/auth_repository.dart';

/// Signing in over the DocsBuddy server. The server keeps the sessions and the rules; the app keeps two tokens, and
/// sends the access token with each request. A browser sign-in (Google, Microsoft) leaves the app and comes back to
/// [redirectUrl] with a one-time code, which only the app that made the challenge can exchange.
class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(
    this._client,
    this._family, {
    required this._browser,
    required this.redirectUrl,
    this.onSignOut,
    this.onSignedIn,
    this.logger,
    Random? random,
  }) : _random = random ?? Random.secure();

  final ApiClient _client;
  final ApiFamily _family;
  final OAuthBrowser _browser;
  final String redirectUrl;
  final AppLogger? logger;

  /// Told just before signing out, while the tokens still stand: forget this phone's push address.
  final Future<void> Function()? onSignOut;

  /// Told when someone has signed in, whoever they are.
  final void Function()? onSignedIn;
  final Random _random;

  /// What a reset by code holds between the code and the new password.
  String? _resetToken;
  String? _resetEmail;

  @override
  Stream<bool> authStateChanges() => _client.session.changes.map((signedIn) {
        // Whoever signs in or out, nothing of the last person's is kept.
        _family.reset();
        return signedIn;
      });

  @override
  bool get isSignedIn => _client.session.signedIn;

  @override
  Stream<AppFailure> get callbackFailures => const Stream.empty();

  Future<void> _took(Json result, {String? password, TermsCheck? terms}) async {
    final status = await _client.acceptSignIn(result);
    switch (status) {
      case 'signed_in':
      case 'mfa_required':
        _family.reset();
        onSignedIn?.call();
      case 'verification_required':
        throw const AuthFailure('Check your email to confirm your address, then sign in.',
            reason: FailureReason.emailNotConfirmed);
      case 'registration_required':
        await _finishJoining(result['flow'] as String, terms);
      case 'link_required':
        throw const AuthFailure(
            'There is an account with this email already. Sign in with its password, then connect this sign-in from Security.',
            reason: FailureReason.userExists);
      default:
        throw const AuthFailure('Sign-in didn’t finish. Please try again.', reason: FailureReason.signInIncomplete);
    }
  }

  /// A first sign-in with a provider makes a new account: the name it gave is used, once the person has accepted the
  /// Terms ([terms] asks them; without it, or on a no, nothing is made).
  Future<void> _finishJoining(String flow, TermsCheck? terms) async {
    if (terms == null || !await terms()) {
      throw const AuthFailure('Please accept the Terms to continue.', reason: FailureReason.termsRequired);
    }
    final pending = await _client.get('/api/v1/app/auth/registration', query: {'flow': flow}) as Json;
    final done = await _client.post('/api/v1/app/auth/registration', auth: false, body: {
      'flow': flow,
      'firstName': (pending['firstName'] as String?) ?? '',
      'lastName': (pending['lastName'] as String?) ?? '',
      'email': (pending['email'] as String?) ?? '',
      'acceptTerms': true,
    }) as Json;
    await _took(done);
  }

  @override
  Future<void> signInWithPassword({required String email, required String password}) => guardApi(() async {
        final result = await _client.post('/api/v1/app/auth/login',
            auth: false, body: {'email': email.trim(), 'password': password, 'remember': true}) as Json;
        await _took(result, password: password);
      });

  @override
  Future<void> signUp({required String name, required String email, required String password}) => guardApi(() async {
        final words = name.trim().split(RegExp(r'\s+'));
        final result = await _client.post('/api/v1/app/auth/register', auth: false, body: {
          'firstName': words.first,
          'lastName': words.length > 1 ? words.skip(1).join(' ') : '',
          'email': email.trim(),
          'password': password,
          'acceptTerms': true,
        }) as Json;
        await _took(result, password: password);
      });

  String _random64() {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    return List.generate(64, (_) => alphabet[_random.nextInt(alphabet.length)]).join();
  }

  Future<void> _browserSignIn(String provider, TermsCheck? terms) => guardApi(() async {
        final verifier = _random64();
        final challenge = base64Url.encode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');
        final state = base64Url.encode(List.generate(18, (_) => _random.nextInt(256))).replaceAll('=', '');
        final start = Uri.parse(_client.absolute('/api/v1/app/auth/oauth/$provider/start')).replace(queryParameters: {
          'redirect': redirectUrl,
          'challenge': challenge,
          'state': state,
          'remember': '1',
        });
        final Uri back;
        try {
          back = await _browser.authenticate(start, returnTo: redirectUrl);
        } on TimeoutException {
          throw const AuthFailure('Sign-in didn’t finish. Please try again.', reason: FailureReason.signInIncomplete);
        }
        final q = back.queryParameters;
        if (q['state'] != state) {
          throw const AuthFailure('Sign-in didn’t finish. Please try again.', reason: FailureReason.signInIncomplete);
        }
        if (q['error'] != null) {
          logger?.warning('Sign-in with $provider ended: ${q['error']}');
          throw const AuthFailure('Sign-in didn’t finish. Please try again.', reason: FailureReason.signInIncomplete);
        }
        if (q['code'] != null) {
          final result = await _client.post('/api/v1/app/auth/oauth/token',
              auth: false, body: {'code': q['code'], 'codeVerifier': verifier}) as Json;
          return _took(result, terms: terms);
        }
        final status = q['status'];
        if (status == 'mfa_required') {
          _client.session.waitForSecondStep(q['flow'] ?? '');
          onSignedIn?.call();
          return;
        }
        if (status == 'registration_required') return _finishJoining(q['flow'] ?? '', terms);
        if (status == 'link_required') return _took({'status': 'link_required'});
        throw const AuthFailure('Sign-in didn’t finish. Please try again.', reason: FailureReason.signInIncomplete);
      });

  @override
  Future<void> signInWithGoogle({TermsCheck? terms}) => _browserSignIn('google', terms);

  @override
  Future<void> signInWithApple({TermsCheck? terms}) => _browserSignIn('apple', terms);

  @override
  Future<void> signInWithMicrosoft({TermsCheck? terms}) => _browserSignIn('microsoft', terms);

  @override
  Future<void> sendPasswordResetCode(String email) =>
      guardApi(() async => _client.post('/api/v1/auth/password/forgot', auth: false, body: {'email': email.trim()}));

  @override
  Future<void> verifyResetCode({required String email, required String token}) => guardApi(() async {
        final answer = await _client.post('/api/v1/auth/password/code',
            auth: false, body: {'email': email.trim(), 'code': token.trim()}) as Json;
        _resetToken = answer['token'] as String;
        _resetEmail = email.trim();
      });

  @override
  Future<void> updatePassword(String newPassword) => guardApi(() async {
        final token = _resetToken;
        if (token != null) {
          // After a code: the password is chosen, every other session of the account ends, and this one begins.
          await _client.post('/api/v1/auth/password/reset', auth: false, body: {'token': token, 'password': newPassword});
          final email = _resetEmail;
          _resetToken = null;
          _resetEmail = null;
          if (email != null) {
            final result = await _client.post('/api/v1/app/auth/login',
                auth: false, body: {'email': email, 'password': newPassword, 'remember': true}) as Json;
            await _took(result, password: newPassword);
          }
          return;
        }
        // Not after a reset code: that is `changePassword`.
        throw const AuthFailure('Verify the code first.', reason: FailureReason.codeInvalid);
      });

  @override
  Future<void> changePassword({required String current, required String fresh}) => guardApi(() async {
        // The server checks the current password and ends the other sessions of the account.
        await _client.post('/api/v1/profile/password', body: {'currentPassword': current, 'newPassword': fresh});
      });

  @override
  Future<void> signOut() => guardApi(() async {
        try {
          await onSignOut?.call();
          final refresh = _client.session.tokens?.refresh;
          if (refresh != null) {
            await _client.post('/api/v1/app/auth/logout', body: {'refreshToken': refresh});
          }
        } catch (e) {
          // Whatever the server says, this phone forgets the sign-in.
          logger?.warning('The server could not be told of the sign-out', error: e);
        } finally {
          _resetToken = null;
          await _client.session.clear();
        }
      });
}
