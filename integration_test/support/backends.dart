// Backend behaviours the stock in-memory fake does not have: sessions that behave like the real auth server,
// failures, several accounts, and family members to manage.
import 'dart:async';
import 'dart:typed_data';

import 'package:docsbuddy/core/error/app_failure.dart';
import 'package:docsbuddy/features/auth/data/fake_auth_repository.dart';
import 'package:docsbuddy/features/catalog/data/fake_catalog_repository.dart';
import 'package:docsbuddy/features/catalog/domain/catalog_inputs.dart';
import 'package:docsbuddy/features/catalog/domain/catalog_models.dart';
import 'package:docsbuddy/features/catalog/domain/catalog_repository.dart';
import 'package:docsbuddy/features/devices/domain/device_repository.dart';
import 'package:docsbuddy/features/documents/data/fake_document_repository.dart';
import 'package:docsbuddy/features/documents/domain/document_models.dart';
import 'package:docsbuddy/features/family/domain/family_models.dart';
import 'package:docsbuddy/features/family/domain/family_repository.dart';
import 'package:docsbuddy/features/security/data/fake_security_repository.dart';

/// Checks the password, remembers who signed in, and records password changes.
class AccountAuth extends FakeAuthRepository {
  AccountAuth({this.password = 'Secret#123'});

  String password;
  String? email;
  final passwordChanges = <String>[];

  @override
  Future<void> signInWithPassword({required String email, required String password}) async {
    if (password != this.password) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      throw const AuthFailure('Invalid login credentials', reason: FailureReason.invalidCredentials);
    }
    await super.signInWithPassword(email: email, password: password);
    this.email = email;
  }

  @override
  Future<void> changePassword({required String current, required String fresh}) async {
    if (current != password) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      throw const AuthFailure('Invalid login credentials', reason: FailureReason.invalidCredentials);
    }
    await super.changePassword(current: current, fresh: fresh);
    password = fresh;
    passwordChanges.add(fresh);
  }
}

/// The real server's rule: verifying an emailed code signs the user in (GoTrue `verifyOTP` saves a session).
class SessionOnCodeAuth extends FakeAuthRepository {
  @override
  Future<void> verifyResetCode({required String email, required String token}) async {
    await super.verifyResetCode(email: email, token: token);
    await super.signInWithGoogle(); // stands for "a session now exists"
  }
}

/// A project with "confirm email" on: sign-up succeeds but there is no session yet.
class ConfirmEmailAuth extends FakeAuthRepository {
  int signUps = 0;

  @override
  Future<void> signUp({required String name, required String email, required String password}) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    signUps++;
  }
}

/// Every account has its own catalog, as row-level security gives it on the real backend.
class PerAccountCatalog implements CatalogRepository {
  PerAccountCatalog(this._auth, this._byEmail);

  final AccountAuth _auth;
  final Map<String, FakeCatalogRepository> _byEmail;

  FakeCatalogRepository get _mine => _byEmail.putIfAbsent(_auth.email ?? '', () => FakeCatalogRepository(seed: false));

  @override
  Future<List<AssetCategory>> categories() => _mine.categories();
  @override
  Future<List<Reminder>> upcomingReminders({int? withinDays}) => _mine.upcomingReminders(withinDays: withinDays);
  @override
  Future<List<Asset>> assets() => _mine.assets();
  @override
  Future<Asset> asset(String id) => _mine.asset(id);
  @override
  Future<List<Reminder>> remindersFor(String assetId) => _mine.remindersFor(assetId);
  @override
  Future<List<Location>> locations() => _mine.locations();
  @override
  Future<Asset> addAsset(AssetInput input) => _mine.addAsset(input);
  @override
  Future<Asset> updateAsset(String id, AssetInput input) => _mine.updateAsset(id, input);
  @override
  Future<void> deleteAsset(String id) => _mine.deleteAsset(id);
  @override
  Future<Reminder> addReminder(String assetId, ReminderInput input) => _mine.addReminder(assetId, input);
  @override
  Future<Reminder> updateReminder(String id, ReminderInput input) => _mine.updateReminder(id, input);
  @override
  Future<void> deleteReminder(String id) => _mine.deleteReminder(id);
  @override
  Future<void> completeReminder(String reminderId) => _mine.completeReminder(reminderId);
  @override
  Future<Asset> setAssetImage(String assetId, {required Uint8List bytes, required String fileName, required String mimeType}) =>
      _mine.setAssetImage(assetId, bytes: bytes, fileName: fileName, mimeType: mimeType);
  @override
  Future<String?> resolveImageUrl(String? imageRef) => _mine.resolveImageUrl(imageRef);
  @override
  Future<Location> createLocation(String name) => _mine.createLocation(name);
  @override
  Future<void> updateLocation(String id, {String? name}) => _mine.updateLocation(id, name: name);
  @override
  Future<void> deleteLocation(String id) => _mine.deleteLocation(id);
  @override
  Future<void> reorderLocations(List<String> orderedIds) => _mine.reorderLocations(orderedIds);
  @override
  Future<void> setLocationImage(String locationId, {required Uint8List bytes, required String fileName, required String mimeType}) =>
      _mine.setLocationImage(locationId, bytes: bytes, fileName: fileName, mimeType: mimeType);
}

/// A new account: no assets, reminders or rooms.
FakeCatalogRepository emptyCatalog() => FakeCatalogRepository(seed: false);

/// A catalog that counts how often the dashboard's reminders are read.
class CountingCatalog extends FakeCatalogRepository {
  int reads = 0;

  @override
  Future<List<Reminder>> upcomingReminders({int? withinDays}) {
    reads++;
    return super.upcomingReminders(withinDays: withinDays);
  }
}

/// A catalog whose reads and writes can be made to fail like a lost connection.
class FlakyCatalog extends FakeCatalogRepository {
  /// While true every dashboard read fails.
  bool readsDown = false;

  /// This many further dashboard reads fail, then the connection is back.
  int readFailuresLeft = 0;

  bool writesDown = false;

  void _read() {
    if (readFailuresLeft > 0) {
      readFailuresLeft--;
      throw const NetworkFailure();
    }
    if (readsDown) throw const NetworkFailure();
  }

  @override
  Future<List<Reminder>> upcomingReminders({int? withinDays}) async {
    _read();
    return super.upcomingReminders(withinDays: withinDays);
  }

  @override
  Future<List<Asset>> assets() async {
    _read();
    return super.assets();
  }

  @override
  Future<Asset> addAsset(AssetInput input) async {
    if (writesDown) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      throw const NetworkFailure();
    }
    return super.addAsset(input);
  }
}

class FailingUploads extends FakeDocumentRepository {
  @override
  Future<DocumentMeta> upload({
    required String assetId,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    required DocKind kind,
    String? assetDateId,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    throw const NetworkFailure();
  }
}

/// An account with an authenticator enrolled: each new session has to pass the code once.
class MfaSecurity extends FakeSecurityRepository {
  MfaSecurity({this.enrolled = true});

  bool enrolled;
  bool sessionVerified = false;
  int othersSignedOut = 0;

  @override
  Future<bool> needsMfaChallenge() async => enrolled && !sessionVerified;

  @override
  Future<void> verifyMfaChallenge(String code) async {
    await super.verifyMfaChallenge(code);
    sessionVerified = true;
  }

  @override
  Future<void> signOutOtherDevices() async => othersSignedOut++;
}

/// A family that already has people in it. [myRole] is the signed-in user's role.
class SeededFamily implements FamilyRepository {
  SeededFamily({this.myRole = FamilyRole.owner});

  final FamilyRole myRole;

  late final List<FamilyMember> people = [
    if (myRole != FamilyRole.owner)
      const FamilyMember(userId: 'boss', displayName: 'Anand Kumar', role: FamilyRole.owner),
    FamilyMember(userId: 'me', displayName: 'Asha Kumar', role: myRole, phone: '+91 98123 45678'),
    const FamilyMember(userId: 'u2', displayName: 'Rohan Kumar', role: FamilyRole.member, phone: '+91 98000 11223'),
  ];

  Family? _family;
  bool _left = false;

  Family get _current => _family ??=
      Family(id: 'fam', name: 'Kumar Family', ownerId: myRole == FamilyRole.owner ? 'me' : 'boss');

  Future<void> _delay() => Future<void>.delayed(const Duration(milliseconds: 300));

  @override
  String? get currentUserId => 'me';

  @override
  Future<Family?> currentFamily() async {
    await _delay();
    return _left ? null : _current;
  }

  @override
  Future<List<FamilyMember>> members(String familyId) async {
    await _delay();
    return List.of(people);
  }

  @override
  Future<void> updateMemberRole({required String familyId, required String userId, required FamilyRole role}) async {
    await _delay();
    final i = people.indexWhere((m) => m.userId == userId);
    people[i] = people[i].copyWith(role: role);
  }

  @override
  Future<List<Family>> myFamilies() async => [_current, const Family(id: 'fam2', name: 'Mehta Family', ownerId: 'x')];

  /// The family the app was last switched to.
  String? switchedTo;

  @override
  Future<void> switchFamily(String familyId) async {
    await _delay();
    switchedTo = familyId;
  }

  final handedOn = <String>[];

  @override
  Future<void> transferOwnership({required String familyId, required String userId}) async {
    await _delay();
    handedOn.add(userId);
    final me = people.indexWhere((m) => m.userId == 'me');
    people[me] = people[me].copyWith(role: FamilyRole.admin);
    final to = people.indexWhere((m) => m.userId == userId);
    people[to] = people[to].copyWith(role: FamilyRole.owner);
  }

  @override
  Future<void> removeMember({required String familyId, required String userId}) async {
    await _delay();
    people.removeWhere((m) => m.userId == userId);
  }

  @override
  Future<Family> createFamily(String name) async => _current;

  @override
  Future<FamilyInvite> createInvite({required String familyId, required FamilyRole role}) async {
    await _delay();
    return FamilyInvite(code: 'ABCD2345', role: role, expiresAt: DateTime.now().add(const Duration(days: 7)));
  }

  @override
  Future<Family> acceptInvite(String code) async => _current;

  @override
  Future<void> leaveFamily(String familyId) async {
    await _delay();
    _left = true;
  }
}

class RecordingDevices implements DeviceRepository {
  final tokens = <String>[];

  @override
  Future<void> registerPushToken(String token, DevicePlatform platform) async => tokens.add(token);
}
