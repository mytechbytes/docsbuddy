import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/password_policy.dart';
import '../../security/application/security_providers.dart';

/// Change password: validates the new password, then has the backend check the current one and change it. `state` is the in-flight status; the
/// failure (an [AppFailure]) is stored in `state` and rethrown.
class ChangePasswordController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<void> submit({required String current, required String fresh, required String confirmation}) async {
    state = const AsyncLoading();
    try {
      validateNewPassword(fresh, confirmation);
      final auth = ref.read(authRepositoryProvider);
      final security = ref.read(securityRepositoryProvider);
      // The current password is always asked for: changing a password is what somebody holding an unlocked phone
      // would do to take the account over.
      if (current.isEmpty) {
        throw const AuthFailure('Current password is incorrect.', reason: FailureReason.currentPasswordIncorrect);
      }
      try {
        // The backend checks the current password itself: signing in again with it would, for an account with a second
        // step, start a new sign-in that asks for the authenticator code.
        await auth.changePassword(current: current, fresh: fresh);
      } on AuthFailure catch (e) {
        if (e.reason != FailureReason.invalidCredentials) rethrow;
        throw const AuthFailure('Current password is incorrect.', reason: FailureReason.currentPasswordIncorrect);
      }
      // The screen says the other devices are signed out: say it to the backend too, whatever it does by itself.
      try {
        await security.signOutOtherDevices();
      } catch (_) {
        // The password is changed; the other devices are ended from Security if this failed.
      }
      if (ref.mounted) state = const AsyncData(null);
    } catch (e, st) {
      final failure = AppFailure.from(e);
      if (ref.mounted) state = AsyncError(failure, st);
      throw failure;
    }
  }
}

final changePasswordControllerProvider =
    AsyncNotifierProvider.autoDispose<ChangePasswordController, void>(ChangePasswordController.new);
