import 'package:docsbuddy/core/error/app_failure.dart';
import 'package:docsbuddy/features/security/data/api_security_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/data/api/api_test_support.dart';

void main() {
  test('reads whether two-step verification is on', () async {
    final on = apiWith((r) => json({'twoStep': {'enabled': true, 'enabledAt': '2026-11-01T10:00:00Z'}}), signedIn: tokens());
    final status = await ApiSecurityRepository(on.client).status();
    expect(status.totpEnabled, isTrue);
    expect(status.enrolledAt, DateTime.utc(2026, 11, 1, 10));
    final off = apiWith((r) => json({'twoStep': {'enabled': false}}), signedIn: tokens());
    expect((await ApiSecurityRepository(off.client).status()).totpEnabled, isFalse);
  });

  test('sets it up with the password, turns it on with a code and shows the recovery codes', () async {
    final api = apiWith((r) {
      if (r.path.endsWith('/setup')) {
        expect(r.body, {'currentPassword': 'Str0ngPass'});
        return json({'secret': 'JBSWY3DP', 'url': 'otpauth://totp/x?secret=JBSWY3DP', 'qr': 'data:'});
      }
      expect(r.path, '/api/v1/security/mfa/enable');
      expect(r.body, {'code': '123456'});
      return json({'recoveryCodes': ['AAAA-BBBB', 'CCCC-DDDD']});
    }, signedIn: tokens());
    final repo = ApiSecurityRepository(api.client);
    final enrolment = await repo.enrollTotp(currentPassword: 'Str0ngPass');
    expect(enrolment.secret, 'JBSWY3DP');
    expect(await repo.verifyTotp(factorId: enrolment.factorId, code: ' 123456 '), ['AAAA-BBBB', 'CCCC-DDDD']);
  });

  test('gives the second step with the flow the server gave, and then has tokens', () async {
    final api = apiWith((r) {
      expect(r.body, {'flow': 'f1', 'code': '123456'});
      return json({
        'status': 'signed_in',
        'session': {'user': {'id': 'u1'}},
        'tokens': {'accessToken': 'a', 'expiresIn': 600, 'refreshToken': 'r', 'refreshExpiresAt': '2027-01-01T00:00:00Z'},
      });
    });
    api.session.waitForSecondStep('f1');
    final repo = ApiSecurityRepository(api.client);
    expect(await repo.needsMfaChallenge(), isTrue);
    await repo.verifyMfaChallenge('123456');
    expect(await repo.needsMfaChallenge(), isFalse);
    expect(api.session.tokens!.access, 'a');
  });

  test('a wrong code is refused in the server\'s words and the second step stays to be given', () async {
    final api = apiWith((r) => refused(422, 'invalid_code', 'That code is wrong. 4 tries left.', fields: {'code': 'That code is wrong. 4 tries left.'}));
    api.session.waitForSecondStep('f1');
    await expectLater(ApiSecurityRepository(api.client).verifyMfaChallenge('000000'),
        throwsA(isA<AuthFailure>().having((f) => f.reason, 'reason', FailureReason.codeInvalid)));
    expect(api.session.pendingSecondStep, 'f1');
  });

  test('names this device from the session list', () async {
    final api = apiWith((r) => json({'items': [
          {'current': false, 'device': 'Tablet', 'os': 'Android', 'createdAt': '2026-10-01T10:00:00Z'},
          {'current': true, 'device': 'iPhone', 'os': 'iOS', 'createdAt': '2026-11-27T09:30:00Z'},
        ]}), signedIn: tokens());
    final info = await ApiSecurityRepository(api.client).currentSession();
    expect(info.device, 'iPhone · iOS');
    expect(info.lastSignIn, DateTime.utc(2026, 11, 27, 9, 30));
  });
}
