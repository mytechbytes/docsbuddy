import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../domain/auth_repository.dart';
import '../domain/password_policy.dart';
import 'auth_providers.dart';

/// Drives the auth screens' async actions: `state` is the in-flight status and holds the error the page shows
/// (an [AppFailure]); actions return true on success so the page can navigate.
class AuthController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // A browser sign-in (Google / Apple / Microsoft) finishes after the call that started it returned,
    // so its failures can only arrive here.
    final failures = _repo.callbackFailures.listen((failure) {
      if (ref.mounted) state = AsyncError(failure, StackTrace.current);
    });
    ref.onDispose(failures.cancel);
  }

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  Future<bool> _run(FutureOr<void> Function() action) async {
    state = const AsyncLoading();
    try {
      await action();
      if (ref.mounted) state = const AsyncData(null);
      return true;
    } catch (e, st) {
      if (ref.mounted) state = AsyncError(AppFailure.from(e), st);
      return false;
    }
  }

  Future<bool> signIn(String email, String password) =>
      _run(() => _repo.signInWithPassword(email: email.trim(), password: password));

  /// [acceptedTerms] must be true — the sign-up form's checkbox.
  Future<bool> signUp(String name, String email, String password, {required bool acceptedTerms}) => _run(() {
        if (!acceptedTerms) throw const ValidationFailure('Please accept the Terms to continue.', reason: FailureReason.termsRequired);
        validatePasswordRule(password);
        return _signUpAllowingConfirmation(name.trim(), email.trim(), password);
      });

  /// A server that wants the address confirmed first makes the account but gives no session; that is not a failure
  /// of the sign-up, and the page tells the person to check their email.
  Future<void> _signUpAllowingConfirmation(String name, String email, String password) async {
    try {
      await _repo.signUp(name: name, email: email, password: password);
    } on AuthFailure catch (e) {
      if (e.reason != FailureReason.emailNotConfirmed) rethrow;
    }
  }

  /// [terms] is asked only if the provider's sign-in makes a new account.
  Future<bool> google({TermsCheck? terms}) => _run(() => _repo.signInWithGoogle(terms: terms));

  Future<bool> apple({TermsCheck? terms}) => _run(() => _repo.signInWithApple(terms: terms));

  Future<bool> microsoft({TermsCheck? terms}) => _run(() => _repo.signInWithMicrosoft(terms: terms));

  Future<bool> sendResetCode(String email) => _run(() => _repo.sendPasswordResetCode(email.trim()));

  Future<bool> verifyResetCode(String email, String token) async {
    // Before the call: the session a backend may give for a verified code must not take the person to the dashboard.
    ref.read(passwordRecoveryProvider.notifier).begin();
    final ok = await _run(() => _repo.verifyResetCode(email: email.trim(), token: token.trim()));
    if (!ok && ref.mounted) ref.read(passwordRecoveryProvider.notifier).end();
    return ok;
  }

  /// Validates against the reset rules before calling the backend.
  Future<bool> resetPassword(String password, String confirmation) async {
    final ok = await _run(() {
      validateResetPassword(password, confirmation);
      return _repo.updatePassword(password);
    });
    if (ok && ref.mounted) ref.read(passwordRecoveryProvider.notifier).end();
    return ok;
  }

  Future<bool> signOut() => _run(_repo.signOut);
}

final authControllerProvider = AsyncNotifierProvider<AuthController, void>(AuthController.new);
