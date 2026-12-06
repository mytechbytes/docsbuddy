import '../../../core/data/api/api_client.dart';
import '../../../core/data/api/api_exception.dart';
import '../../../core/data/api/api_family.dart';
import '../../../core/data/json.dart';
import '../../../core/error/app_failure.dart';
import '../domain/family_models.dart';
import '../domain/family_repository.dart';

/// The family over the DocsBuddy server, which is where its rules live: who may invite, change a role or remove
/// someone, that the owner is never touched and that a family has at most eight people.
class ApiFamilyRepository implements FamilyRepository {
  ApiFamilyRepository(this._client, this._family);

  final ApiClient _client;
  final ApiFamily _family;

  /// What the last look at the people showed: the ids a change needs.
  Json? _last;
  String? _lastFamily;

  @override
  String? get currentUserId => _client.session.userId;

  Future<Json> _people(String familyId) async {
    final body = await _client.get('/api/v1/teams/$familyId/docsbuddy/members') as Json;
    _last = body;
    _lastFamily = familyId;
    return body;
  }

  FamilyMember _member(Json r) => FamilyMember(
        userId: r['userId'] as String,
        displayName: (r['name'] as String?) ?? 'Member',
        role: FamilyRole.fromName(r['role'] as String?),
        phone: r['phone'] as String?,
        avatarUrl: r['avatarUrl'] == null ? null : _client.absolute(r['avatarUrl'] as String),
      );

  Family _familyOf(String id, Json people) =>
      Family(id: id, name: people['familyName'] as String, ownerId: (people['ownerId'] as String?) ?? '');

  @override
  Future<Family?> currentFamily() => guardApi(() async {
        final id = await _family.id();
        return _familyOf(id, await _people(id));
      });

  @override
  Future<List<FamilyMember>> members(String familyId) =>
      guardApi(() async => (await _people(familyId))['items'].cast<Json>().map<FamilyMember>(_member).toList());

  Future<Json> _memberOf(String familyId, String userId) async {
    final people = _lastFamily == familyId && _last != null ? _last! : await _people(familyId);
    final found = (people['items'] as List).cast<Json>().where((m) => m['userId'] == userId).firstOrNull;
    if (found != null) return found;
    final fresh = await _people(familyId);
    return (fresh['items'] as List).cast<Json>().where((m) => m['userId'] == userId).firstOrNull ??
        (throw const ServerFailure('This person is not in the family.'));
  }

  @override
  Future<void> updateMemberRole({required String familyId, required String userId, required FamilyRole role}) =>
      guardApi(() async {
        final member = await _memberOf(familyId, userId);
        final roleId = ((_last!['roles'] as Map)[role.name]) as String?;
        if (roleId == null) throw const ValidationFailure('This role cannot be given.');
        await _client.patch('/api/v1/teams/$familyId/members/${member['memberId']}', body: {'roleId': roleId});
      });

  @override
  Future<void> removeMember({required String familyId, required String userId}) => guardApi(() async {
        final member = await _memberOf(familyId, userId);
        await _client.delete('/api/v1/teams/$familyId/members/${member['memberId']}');
      });

  @override
  Future<Family> createFamily(String name) => guardApi(() async {
        final made = await _client.post('/api/v1/teams', body: {'name': name.trim()}) as Json;
        final id = made['id'] as String;
        await _client.post('/api/v1/teams/$id/switch');
        _family.use(id);
        return _familyOf(id, await _people(id));
      });

  @override
  Future<FamilyInvite> createInvite({required String familyId, required FamilyRole role}) => guardApi(() async {
        final people = await _people(familyId);
        final roleId = (people['roles'] as Map)[role.name] as String?;
        final made = await _client.post('/api/v1/teams/$familyId/docsbuddy/join-codes', body: {'roleId': roleId}) as Json;
        return FamilyInvite(
          code: made['code'] as String,
          role: FamilyRole.fromName(role.name),
          expiresAt: DateTime.parse(made['expiresAt'] as String),
        );
      });

  @override
  Future<Family> acceptInvite(String code) => guardApi(() async {
        try {
          final joined = await _client.post('/api/v1/docsbuddy/join-codes/accept', body: {'code': code.trim()}) as Json;
          final id = joined['teamId'] as String;
          await _client.post('/api/v1/teams/$id/switch');
          _family.use(id);
          return _familyOf(id, await _people(id));
        } on ApiException catch (e) {
          if (e.code == 'invalid_code') {
            throw const ValidationFailure('That invite code is not valid.', reason: FailureReason.inviteCodeInvalid);
          }
          rethrow;
        }
      });

  @override
  Future<List<Family>> myFamilies() => guardApi(() async {
        final me = await _client.get('/api/v1/auth/me') as Json;
        return [
          for (final t in (me['teams'] as List? ?? const []).cast<Json>())
            Family(id: t['id'] as String, name: t['name'] as String, ownerId: ''),
        ];
      });

  @override
  Future<void> switchFamily(String familyId) => guardApi(() async {
        await _client.post('/api/v1/teams/$familyId/switch');
        _family.use(familyId);
      });

  @override
  Future<void> transferOwnership({required String familyId, required String userId}) => guardApi(() async {
        final member = await _memberOf(familyId, userId);
        await _client.post('/api/v1/teams/$familyId/ownership', body: {'memberId': member['memberId']});
      });

  @override
  Future<void> leaveFamily(String familyId) => guardApi(() async {
        try {
          await _client.post('/api/v1/teams/$familyId/leave');
        } on ApiException catch (e) {
          if (e.status == 409 || e.status == 403) {
            throw const ValidationFailure('The owner has to hand the family on before leaving.', reason: FailureReason.ownerNotRemovable);
          }
          rethrow;
        }
        _family.reset();
      });
}
