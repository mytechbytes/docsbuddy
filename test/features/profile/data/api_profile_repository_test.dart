import 'package:docsbuddy/core/logging/app_logger.dart';
import 'package:docsbuddy/features/profile/data/api_profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/data/api/api_test_support.dart';

void main() {
  Map<String, Object?> me({String? phone}) => {'id': 'u1', 'name': 'Asha Rao', 'email': 'asha@example.com', 'phone': ?phone};

  test('a number is asked for with the password, confirmed with the code, and the profile read again', () async {
    final api = apiWith((r) {
      if (r.path == '/api/v1/profile/phone/code') {
        expect(r.method, 'POST');
        expect(r.body, {'phone': '+919812345678', 'currentPassword': 'Passw0rd'});
        return json({'phone': '+919812345678'});
      }
      if (r.path == '/api/v1/profile/phone/verify') {
        expect(r.body, {'phone': '+919812345678', 'code': '123456'});
        return http204();
      }
      expect(r.path, '/api/v1/docsbuddy/me');
      return json(me(phone: '+919812345678'));
    }, signedIn: tokens());
    final repo = ApiProfileRepository(api.client, localTimezone: () async => 'UTC', logger: const DebugAppLogger());
    await repo.requestPhoneCode(phone: '+919812345678', currentPassword: 'Passw0rd');
    final profile = await repo.confirmPhone(phone: '+919812345678', code: ' 123456 ');
    expect(profile.phone, '+919812345678');
  });

  test('taking the number off sends the password as a DELETE with a body', () async {
    final api = apiWith((r) {
      if (r.path == '/api/v1/profile/phone') {
        expect(r.method, 'DELETE');
        expect(r.body, {'currentPassword': 'Passw0rd'});
        return http204();
      }
      return json(me());
    }, signedIn: tokens());
    final repo = ApiProfileRepository(api.client, localTimezone: () async => 'UTC', logger: const DebugAppLogger());
    expect((await repo.removePhone(currentPassword: 'Passw0rd')).phone, isNull);
  });
}
