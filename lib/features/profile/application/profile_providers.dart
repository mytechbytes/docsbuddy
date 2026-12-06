import '../../auth/application/auth_providers.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/media/picked_media.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../documents/application/document_providers.dart';
import '../domain/phone_validation.dart';
import '../domain/profile.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => throw UnimplementedError('profileRepositoryProvider must be overridden'),
);

/// The signed-in user's profile and its edits. Edits throw `AppFailure`
/// (a `ValidationFailure` for a malformed phone number).
class ProfileController extends AsyncNotifier<Profile> {
  ProfileRepository get _repo => ref.read(profileRepositoryProvider);

  @override
  Future<Profile> build() async {
    ref.watch(sessionEpochProvider);
    final repo = ref.watch(profileRepositoryProvider);
    final profile = await repo.get();
    // Keep the server-side scheduler's timezone current (best-effort).
    unawaited(repo.syncTimezone());
    return profile;
  }

  /// Saves the name. [phone] is the raw field text, checked here so a typo is told before anything is saved (blank, or
  /// a valid international number); the number itself changes only through [requestPhoneCode] and [confirmPhone].
  Future<void> updateInfo({required String displayName, required String phone}) async {
    validatePhoneInput(phone);
    state = AsyncData(await _repo.update(displayName: displayName));
  }

  /// Texts a code to [phone] (raw field text, validated) after the backend checks the [password].
  Future<String> requestPhoneCode(String phone, String password) async {
    final normalized = validatePhoneInput(phone);
    await _repo.requestPhoneCode(phone: normalized, currentPassword: password);
    return normalized;
  }

  Future<void> confirmPhone(String phone, String code) async {
    state = AsyncData(await _repo.confirmPhone(phone: phone, code: code));
  }

  Future<void> removePhone(String password) async {
    state = AsyncData(await _repo.removePhone(currentPassword: password));
  }

  /// Deletes the account (the backend checks the password), then ends this phone's session.
  Future<void> deleteAccount(String currentPassword) async {
    await _repo.deleteAccount(currentPassword: currentPassword);
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (_) {
      // The account is gone; the phone's own session ends anyway when the backend refuses it.
    }
  }

  Future<void> setAvatar(PickedMedia photo) async {
    state = AsyncData(
      await _repo.setAvatar(bytes: photo.bytes, fileName: photo.name, mimeType: photo.imageMime),
    );
  }
}

final profileProvider = AsyncNotifierProvider<ProfileController, Profile>(ProfileController.new);

/// The profile screen's stats row.
typedef ProfileStats = ({int assets, int reminders, int documents});

final profileStatsProvider = FutureProvider<ProfileStats>((ref) async {
  final assets = await ref.watch(assetsProvider.future);
  final reminders = await ref.watch(upcomingRemindersProvider.future);
  final documents = await ref.watch(documentCountProvider.future);
  return (assets: assets.length, reminders: reminders.length, documents: documents);
});
