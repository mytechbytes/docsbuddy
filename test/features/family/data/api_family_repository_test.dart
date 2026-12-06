import 'package:docsbuddy/core/data/api/api_family.dart';
import 'package:docsbuddy/core/error/app_failure.dart';
import 'package:docsbuddy/features/family/data/api_family_repository.dart';
import 'package:docsbuddy/features/family/domain/family_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/data/api/api_test_support.dart';

const team = 't1';
final people = {
  'familyName': 'Rao Home',
  'ownerId': 'u1',
  'roles': {'admin': 'role-admin', 'member': 'role-member', 'viewer': 'role-viewer'},
  'items': [
    {'memberId': 'm1', 'userId': 'u1', 'name': 'Asha Rao', 'role': 'owner', 'phone': '+919812345678', 'avatarUrl': null},
    {'memberId': 'm2', 'userId': 'u2', 'name': 'Ravi Rao', 'role': 'member', 'phone': null, 'avatarUrl': '/api/v1/docsbuddy/files/f?e=1&s=2'},
  ],
};

void main() {
  ({dynamic client, dynamic session, List<Sent> log}) server(Answer extra) => apiWith((r) {
        if (r.path == '/api/v1/auth/me') return json({'activeTeamId': team, 'teams': [{'id': team}]});
        if (r.path == '/api/v1/teams/$team/docsbuddy/members') return json(people);
        return extra(r);
      }, signedIn: tokens());

  test('shows the family and its people with the roles the app knows', () async {
    final api = server((r) => throw StateError(r.path));
    final repo = ApiFamilyRepository(api.client, ApiFamily(api.client));
    final family = (await repo.currentFamily())!;
    expect((family.id, family.name, family.ownerId), (team, 'Rao Home', 'u1'));
    final members = await repo.members(team);
    expect(members.map((m) => m.role), [FamilyRole.owner, FamilyRole.member]);
    expect(members.last.avatarUrl, startsWith('https://api.example.test/api/v1/docsbuddy/files/'));
  });

  test('changes a role and removes a person by the ids the server gave', () async {
    final api = server((r) {
      if (r.method == 'PATCH') {
        expect(r.path, '/api/v1/teams/$team/members/m2');
        expect(r.body, {'roleId': 'role-viewer'});
      } else {
        expect(r.method, 'DELETE');
        expect(r.path, '/api/v1/teams/$team/members/m2');
      }
      return http204();
    });
    final repo = ApiFamilyRepository(api.client, ApiFamily(api.client));
    await repo.updateMemberRole(familyId: team, userId: 'u2', role: FamilyRole.viewer);
    await repo.removeMember(familyId: team, userId: 'u2');
  });

  test('makes a code with the role chosen, and says a wrong code is wrong', () async {
    final api = server((r) {
      if (r.path.endsWith('/join-codes')) {
        expect(r.body, {'roleId': 'role-admin'});
        return json({'code': 'K7M2QX9D', 'roleId': 'role-admin', 'roleName': 'Team Admin', 'expiresAt': '2026-12-13T09:30:00Z'}, 201);
      }
      return refused(422, 'invalid_code', 'That code is wrong, used or out of date.');
    });
    final repo = ApiFamilyRepository(api.client, ApiFamily(api.client));
    final invite = await repo.createInvite(familyId: team, role: FamilyRole.admin);
    expect(invite.code, 'K7M2QX9D');
    await expectLater(repo.acceptInvite('NOPE'),
        throwsA(isA<ValidationFailure>().having((f) => f.reason, 'reason', FailureReason.inviteCodeInvalid)));
  });

  test('says an owner has to hand the family on before leaving', () async {
    final api = server((r) => refused(409, 'conflict', 'Hand it on first.'));
    await expectLater(ApiFamilyRepository(api.client, ApiFamily(api.client)).leaveFamily(team), throwsA(isA<ValidationFailure>()));
  });
}
