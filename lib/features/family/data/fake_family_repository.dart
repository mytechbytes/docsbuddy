import 'dart:math';

import '../../../core/error/app_failure.dart';
import '../domain/family_models.dart';
import '../domain/family_repository.dart';

/// In-memory family store for local dev / tests / the CI APK. Starts with no
/// family so the empty state shows; mutations update an internal model.
class FakeFamilyRepository implements FamilyRepository {
  Family? _family;
  final List<FamilyMember> _members = [];
  final _rng = Random();

  Future<void> _delay() => Future<void>.delayed(const Duration(milliseconds: 500));

  String _code() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return List.generate(8, (_) => alphabet[_rng.nextInt(alphabet.length)]).join();
  }

  @override
  String? get currentUserId => 'me';

  @override
  Future<Family?> currentFamily() async {
    await _delay();
    return _family;
  }

  @override
  Future<void> updateMemberRole({
    required String familyId,
    required String userId,
    required FamilyRole role,
  }) async {
    await _delay();
    final i = _members.indexWhere((m) => m.userId == userId);
    if (i < 0) throw const ValidationFailure('Member not found.');
    if (_members[i].role == FamilyRole.owner) throw const ValidationFailure("The owner's role can't be changed.", reason: FailureReason.ownerRoleLocked);
    _members[i] = _members[i].copyWith(role: role);
  }

  @override
  Future<List<Family>> myFamilies() async => [?_family];

  @override
  Future<void> switchFamily(String familyId) async {}

  @override
  Future<void> transferOwnership({required String familyId, required String userId}) async {
    await _delay();
    final i = _members.indexWhere((m) => m.userId == userId);
    if (i < 0) throw const ValidationFailure('Member not found.');
    final me = _members.indexWhere((m) => m.role == FamilyRole.owner);
    if (me >= 0) _members[me] = _members[me].copyWith(role: FamilyRole.admin);
    _members[i] = _members[i].copyWith(role: FamilyRole.owner);
    _family = _family?.copyWith(ownerId: userId);
  }

  @override
  Future<void> removeMember({required String familyId, required String userId}) async {
    await _delay();
    final target = _members.where((m) => m.userId == userId).firstOrNull;
    if (target == null) throw const ValidationFailure('Member not found.');
    if (target.role == FamilyRole.owner) throw const ValidationFailure("The owner can't be removed.", reason: FailureReason.ownerNotRemovable);
    _members.removeWhere((m) => m.userId == userId);
  }

  @override
  Future<List<FamilyMember>> members(String familyId) async {
    await _delay();
    return List.unmodifiable(_members);
  }

  @override
  Future<Family> createFamily(String name) async {
    await _delay();
    if (name.trim().isEmpty) throw const ValidationFailure('Please enter a family name.', reason: FailureReason.familyNameRequired);
    final family = Family(id: 'fam_${_rng.nextInt(99999)}', name: name.trim(), ownerId: 'me');
    _family = family;
    _members
      ..clear()
      ..add(const FamilyMember(userId: 'me', displayName: 'You', role: FamilyRole.owner, phone: '+91 98123 45678'));
    return family;
  }

  @override
  Future<FamilyInvite> createInvite({required String familyId, required FamilyRole role}) async {
    await _delay();
    return FamilyInvite(code: _code(), role: role, expiresAt: DateTime.now().add(const Duration(days: 7)));
  }

  @override
  Future<Family> acceptInvite(String code) async {
    await _delay();
    if (code.trim().length < 6) throw const ValidationFailure('Enter a valid invite code.', reason: FailureReason.inviteCodeInvalid);
    // Demo behaviour: joining lands you in a shared family with an existing owner.
    _family ??= const Family(id: 'fam_shared', name: 'Shared Home', ownerId: 'owner');
    if (_members.isEmpty) {
      _members.add(const FamilyMember(
          userId: 'owner', displayName: 'Anand Kumar', role: FamilyRole.owner, phone: '+91 98000 11223'));
    }
    _members.add(const FamilyMember(userId: 'me', displayName: 'You', role: FamilyRole.member, phone: '+91 98123 45678'));
    return _family!;
  }

  @override
  Future<void> leaveFamily(String familyId) async {
    await _delay();
    _family = null;
    _members.clear();
  }
}
