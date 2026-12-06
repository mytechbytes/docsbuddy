import 'package:docsbuddy/core/data/api/api_exception.dart';
import 'package:docsbuddy/core/error/app_failure.dart';
import 'package:flutter_test/flutter_test.dart';

import 'api_test_support.dart';

void main() {
  test('sends the access token and says what the app is', () async {
    final api = apiWith((r) => json({'ok': true}), signedIn: tokens());
    await api.client.get('/api/v1/auth/me');
    final sent = api.log.single;
    expect(sent.headers['Authorization'], 'Bearer access-1');
    expect(sent.headers['X-Client-Type'], 'app');
    expect(sent.headers['X-Requested-With'], isNotEmpty);
  });

  test('asks for new tokens once when one is refused, and goes on with the new ones', () async {
    var first = true;
    final api = apiWith((r) {
      if (r.path == '/api/v1/app/auth/refresh') {
        expect(r.body, {'refreshToken': 'refresh-1'});
        return json({'accessToken': 'access-2', 'expiresIn': 600, 'refreshToken': 'refresh-2', 'refreshExpiresAt': '2027-01-01T00:00:00Z'});
      }
      if (r.headers['Authorization'] == 'Bearer access-1' && first) {
        first = false;
        return refused(401, 'unauthorized', 'Sign in.');
      }
      return json({'ok': true});
    }, signedIn: tokens());
    await api.client.get('/api/v1/teams');
    expect(api.session.tokens!.refresh, 'refresh-2');
    expect(api.log.where((r) => r.path.endsWith('/refresh')), hasLength(1));
    expect(api.log.last.headers['Authorization'], 'Bearer access-2');
  });

  test('one refresh serves every request that was refused at once', () async {
    final answered = <String>[];
    final api = apiWith((r) {
      if (r.path.endsWith('/refresh')) {
        return json({'accessToken': 'access-2', 'expiresIn': 600, 'refreshToken': 'refresh-2', 'refreshExpiresAt': '2027-01-01T00:00:00Z'});
      }
      answered.add(r.headers['Authorization']!);
      return r.headers['Authorization'] == 'Bearer access-1' ? refused(401, 'unauthorized', 'Sign in.') : json({'ok': true});
    }, signedIn: tokens());
    await Future.wait([for (var i = 0; i < 4; i++) api.client.get('/api/v1/assets$i')]);
    expect(api.log.where((r) => r.path.endsWith('/refresh')), hasLength(1));
  });

  test('asks before a token runs out, not after', () async {
    var now = DateTime(2026, 12, 6, 10);
    final api = apiWith((r) {
      if (r.path.endsWith('/refresh')) {
        return json({'accessToken': 'access-2', 'expiresIn': 600, 'refreshToken': 'refresh-2', 'refreshExpiresAt': '2027-01-01T00:00:00Z'});
      }
      return json({'ok': true});
    }, clock: () => now, signedIn: tokens(clock: () => now, lasts: const Duration(minutes: 10)));
    await api.client.get('/x');
    expect(api.log.map((r) => r.path), ['/x']);
    now = now.add(const Duration(minutes: 9, seconds: 50));
    await api.client.get('/y');
    expect(api.log.map((r) => r.path), ['/x', '/api/v1/app/auth/refresh', '/y']);
    expect(api.log.last.headers['Authorization'], 'Bearer access-2');
  });

  test('forgets the sign-in when the server says the session has ended', () async {
    final api = apiWith((r) => r.path.endsWith('/refresh') ? refused(401, 'unauthorized', 'No.') : refused(401, 'unauthorized', 'No.'),
        signedIn: tokens());
    final signedOut = <bool>[];
    api.session.changes.listen(signedOut.add);
    await expectLater(api.client.get('/x'), throwsA(isA<ApiException>()));
    await Future<void>.delayed(Duration.zero);
    expect(api.session.signedIn, isFalse);
    expect(signedOut, [false]);
  });

  test('keeps the sign-in when only the connection failed', () async {
    var offline = false;
    final api = apiWith((r) {
      if (offline) throw const SocketExceptionLike();
      return refused(401, 'unauthorized', 'No.');
    }, signedIn: tokens());
    offline = true;
    await expectLater(guardApi(() => api.client.get('/x')), throwsA(isA<NetworkFailure>()));
    expect(api.session.signedIn, isTrue);
  });

  test('turns what the server refused with into the app\'s own failures', () {
    expect(translateApiError(const ApiException(401, 'invalid_credentials', 'x')), isA<AuthFailure>().having((f) => f.reason, 'reason', FailureReason.invalidCredentials));
    expect(translateApiError(const ApiException(403, 'email_unverified', 'x')), isA<AuthFailure>().having((f) => f.reason, 'reason', FailureReason.emailNotConfirmed));
    expect(translateApiError(const ApiException(429, 'rate_limited', 'x')), isA<ServerFailure>().having((f) => f.reason, 'reason', FailureReason.rateLimited));
    expect(translateApiError(const ApiException(422, 'validation_failed', 'Use more.', fields: {'password': 'Use more.'})),
        isA<ValidationFailure>().having((f) => f.reason, 'reason', FailureReason.weakPassword));
    expect(translateApiError(const ApiException(422, 'validation_failed', 'Name it.', fields: {'name': 'Name it.'})),
        isA<ValidationFailure>().having((f) => f.message, 'message', 'Name it.'));
    expect(translateApiError(const ApiException(422, 'invalid_code', 'Wrong.', fields: {'code': 'Wrong.'})),
        isA<AuthFailure>().having((f) => f.reason, 'reason', FailureReason.codeInvalid));
    expect(translateApiError(StateError('x')), isA<UnknownFailure>());
  });

  test('turns an unknown refusal into the words the server wrote', () async {
    final api = apiWith((r) => refused(409, 'conflict', 'There is a room of this name already.'), signedIn: tokens());
    try {
      await api.client.get('/x');
      fail('not refused');
    } on ApiException catch (e) {
      expect(e.status, 409);
      expect(translateApiError(e).message, 'There is a room of this name already.');
    }
  });

  test('shows a path the server hands out as an address of its own', () {
    final api = apiWith((r) => json({}));
    expect(api.client.absolute('/api/v1/docsbuddy/files/abc?e=1&s=2'), 'https://api.example.test/api/v1/docsbuddy/files/abc?e=1&s=2');
    expect(api.client.absolute('https://elsewhere.example/x.png'), 'https://elsewhere.example/x.png');
  });
}

/// Stands for a socket error: the data layer recognises those by name.
class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
  @override
  String toString() => 'SocketException: Failed host lookup';
}
