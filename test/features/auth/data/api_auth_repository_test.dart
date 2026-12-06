import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:docsbuddy/core/data/api/api_family.dart';
import 'package:docsbuddy/core/data/api/oauth_browser.dart';
import 'package:docsbuddy/core/error/app_failure.dart';
import 'package:docsbuddy/features/auth/data/api_auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/data/api/api_test_support.dart';

Map<String, Object?> signedIn({String access = 'access-1', String refresh = 'refresh-1'}) => {
      'status': 'signed_in',
      'session': {
        'user': {'id': 'u1', 'name': 'Asha Rao'}
      },
      'tokens': {'accessToken': access, 'expiresIn': 600, 'refreshToken': refresh, 'refreshExpiresAt': '2027-01-01T00:00:00Z'},
    };

/// A browser that is sent back to the app with whatever the test says, and remembers where it was sent.
class FakeBrowser implements OAuthBrowser {
  FakeBrowser(this.reply);
  final Uri Function(Uri start) reply;
  Uri? started;

  @override
  Future<Uri> authenticate(Uri start, {required String returnTo, Duration wait = const Duration(minutes: 10)}) async {
    started = start;
    return reply(start);
  }
}

ApiAuthRepository repo(({dynamic client, dynamic session, List<Sent> log}) api, {OAuthBrowser? browser, Future<void> Function()? onSignOut}) =>
    ApiAuthRepository(api.client, ApiFamily(api.client),
        browser: browser ?? FakeBrowser((s) => Uri.parse('x://y')), redirectUrl: 'in.example.app://login-callback', onSignOut: onSignOut);

void main() {
  test('signs in with a password and keeps the tokens', () async {
    final api = apiWith((r) {
      expect(r.path, '/api/v1/app/auth/login');
      expect(r.body, {'email': 'asha@example.com', 'password': 'Str0ngPass', 'remember': true});
      return json(signedIn());
    });
    final auth = repo(api);
    expect(auth.isSignedIn, isFalse);
    await auth.signInWithPassword(email: ' asha@example.com ', password: 'Str0ngPass');
    expect(auth.isSignedIn, isTrue);
    expect(api.session.tokens!.access, 'access-1');
    expect(api.session.userId, 'u1');
  });

  test('says what the server said of a wrong password', () async {
    final api = apiWith((r) => refused(401, 'invalid_credentials', 'Wrong.'));
    await expectLater(repo(api).signInWithPassword(email: 'a@b.co', password: 'x'),
        throwsA(isA<AuthFailure>().having((f) => f.reason, 'reason', FailureReason.invalidCredentials)));
  });

  test('waits for the second step with no tokens, then finishes it', () async {
    final api = apiWith((r) {
      if (r.path.endsWith('/login')) return json({'status': 'mfa_required', 'flow': 'flow-1'});
      expect(r.path, '/api/v1/app/auth/mfa/verify');
      expect(r.body, {'flow': 'flow-1', 'code': '123456'});
      return json(signedIn());
    });
    final auth = repo(api);
    await auth.signInWithPassword(email: 'a@b.co', password: 'Str0ngPass');
    expect(auth.isSignedIn, isTrue);
    expect(api.session.tokens, isNull);
    expect(api.session.pendingSecondStep, 'flow-1');
  });

  test('asks the person to confirm their email after joining', () async {
    final api = apiWith((r) {
      expect(r.body, containsPair('firstName', 'Asha'));
      expect(r.body, containsPair('lastName', 'Rao'));
      return json({'status': 'verification_required'});
    });
    await expectLater(repo(api).signUp(name: 'Asha Rao', email: 'a@b.co', password: 'Str0ngPass'),
        throwsA(isA<AuthFailure>().having((f) => f.reason, 'reason', FailureReason.emailNotConfirmed)));
    expect(api.session.signedIn, isFalse);
  });

  test('resets a forgotten password with the emailed code and signs in with the new one', () async {
    final api = apiWith((r) {
      switch (r.path) {
        case '/api/v1/auth/password/forgot':
          return http204();
        case '/api/v1/auth/password/code':
          expect(r.body, {'email': 'a@b.co', 'code': '123456'});
          return json({'token': 'reset-token'});
        case '/api/v1/auth/password/reset':
          expect(r.body, {'token': 'reset-token', 'password': 'N3wPassword'});
          return http204();
        case '/api/v1/app/auth/login':
          expect(r.body, containsPair('password', 'N3wPassword'));
          return json(signedIn());
      }
      throw StateError(r.path);
    });
    final auth = repo(api);
    await auth.sendPasswordResetCode('a@b.co');
    await auth.verifyResetCode(email: 'a@b.co', token: ' 123456 ');
    expect(auth.isSignedIn, isFalse);
    await auth.updatePassword('N3wPassword');
    expect(auth.isSignedIn, isTrue);
  });

  test('changes the password: the server checks the current one', () async {
    final api = apiWith((r) {
      expect(r.path, '/api/v1/profile/password');
      expect(r.body, {'currentPassword': 'Str0ngPass', 'newPassword': 'N3wPassword'});
      return http204();
    }, signedIn: tokens());
    await repo(api).changePassword(current: 'Str0ngPass', fresh: 'N3wPassword');
  });

  test('signs in through the browser: the challenge is made from a secret only this app holds', () async {
    String? verifier;
    final browser = FakeBrowser((start) {
      final q = start.queryParameters;
      expect(start.path, '/api/v1/app/auth/oauth/google/start');
      expect(q['redirect'], 'in.example.app://login-callback');
      return Uri.parse('in.example.app://login-callback?code=one-time&state=${q['state']}');
    });
    final api = apiWith((r) {
      expect(r.path, '/api/v1/app/auth/oauth/token');
      verifier = (r.body as Map)['codeVerifier'] as String;
      expect((r.body as Map)['code'], 'one-time');
      return json(signedIn());
    });
    final auth = repo(api, browser: browser);
    await auth.signInWithGoogle();
    final challenge = base64Url.encode(sha256.convert(ascii.encode(verifier!)).bytes).replaceAll('=', '');
    expect(browser.started!.queryParameters['challenge'], challenge);
    expect(verifier!.length, greaterThanOrEqualTo(43));
    expect(auth.isSignedIn, isTrue);
  });

  Uri registrationRequired(Uri s) =>
      Uri.parse('in.example.app://login-callback?status=registration_required&flow=flow-9&state=${s.queryParameters['state']}');

  test('a new account from a provider is made only after the person accepts the Terms', () async {
    final asked = <String>[];
    final api = apiWith((r) {
      asked.add('${r.method} ${r.path}');
      if (r.path.endsWith('/registration') && r.method == 'GET') return json({'firstName': 'Asha', 'lastName': 'Rao', 'email': 'a@b.co'});
      expect(r.path, '/api/v1/app/auth/registration');
      expect((r.body as Map)['acceptTerms'], true);
      expect((r.body as Map)['flow'], 'flow-9');
      return json(signedIn());
    });
    final auth = repo(api, browser: FakeBrowser(registrationRequired));
    var questions = 0;
    await auth.signInWithGoogle(terms: () async {
      questions++;
      return true;
    });
    expect(questions, 1);
    expect(auth.isSignedIn, isTrue);
  });

  test('a new account from a provider is not made when the Terms are declined, or not asked', () async {
    final api = apiWith((r) => throw StateError('nothing should be sent before the person agrees'));
    for (final terms in <Future<bool> Function()?>[() async => false, null]) {
      final auth = repo(api, browser: FakeBrowser(registrationRequired));
      await expectLater(auth.signInWithGoogle(terms: terms),
          throwsA(isA<AuthFailure>().having((f) => f.reason, 'reason', FailureReason.termsRequired)));
      expect(auth.isSignedIn, isFalse);
    }
  });

  test('refuses a browser that comes back with another state, or with an error', () async {
    final api = apiWith((r) => throw StateError('nothing should be asked of the server'));
    await expectLater(repo(api, browser: FakeBrowser((s) => Uri.parse('in.example.app://login-callback?code=x&state=other'))).signInWithGoogle(),
        throwsA(isA<AuthFailure>()));
    await expectLater(
        repo(api, browser: FakeBrowser((s) => Uri.parse('in.example.app://login-callback?error=failed&state=${s.queryParameters['state']}')))
            .signInWithGoogle(),
        throwsA(isA<AuthFailure>()));
  });

  test('forgets the sign-in on this phone even when the server cannot be told', () async {
    final api = apiWith((r) => r.path.endsWith('/logout') ? throw StateError('offline') : json(signedIn()));
    var told = false;
    final auth = repo(api, onSignOut: () async => told = true);
    await auth.signInWithPassword(email: 'a@b.co', password: 'Str0ngPass');
    await auth.signOut();
    expect(told, isTrue);
    expect(auth.isSignedIn, isFalse);
    expect(api.session.tokens, isNull);
  });
}
