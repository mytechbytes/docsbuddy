import '../../../core/error/app_failure.dart';
import 'dart:typed_data';

import '../domain/profile.dart';

/// In-memory profile for local dev / tests / the offline build.
class FakeProfileRepository implements ProfileRepository {
  Profile _profile = const Profile(
    id: 'u_local',
    displayName: 'DocsBuddy User',
    email: 'you@docsbuddy.app',
    verified: true,
  );

  @override
  Future<Profile> get() async => _profile;

  @override
  Future<void> deleteAccount({required String currentPassword}) async {
    if (currentPassword.isEmpty) throw const AuthFailure('Password is incorrect.', reason: FailureReason.currentPasswordIncorrect);
  }

  @override
  Future<Profile> update({String? displayName}) async {
    return _profile = _profile.copyWith(
      displayName: displayName?.trim().isNotEmpty == true ? displayName!.trim() : _profile.displayName,
    );
  }

  static const _wrongPassword = AuthFailure('Password is incorrect.', reason: FailureReason.currentPasswordIncorrect);

  /// The code every number is "sent" in this build.
  static const phoneCode = '123456';

  @override
  Future<void> requestPhoneCode({required String phone, required String currentPassword}) async {
    if (currentPassword.isEmpty) throw _wrongPassword;
  }

  @override
  Future<Profile> confirmPhone({required String phone, required String code}) async {
    if (code.trim() != phoneCode) {
      throw const AuthFailure('That code is not right.', reason: FailureReason.codeInvalid);
    }
    return _profile = _profile.copyWith(phone: phone);
  }

  @override
  Future<Profile> removePhone({required String currentPassword}) async {
    if (currentPassword.isEmpty) throw _wrongPassword;
    return _profile = _profile.copyWith(phone: null);
  }

  @override
  Future<Profile> setAvatar({required Uint8List bytes, required String fileName, required String mimeType}) async {
    return _profile = _profile.copyWith(avatarUrl: 'local/avatar/$fileName');
  }

  @override
  Future<void> syncTimezone() async {}
}
