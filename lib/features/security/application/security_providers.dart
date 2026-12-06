import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/l10n/language_controller.dart';
import '../../../core/providers/core_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../domain/security_models.dart';
import '../domain/security_repository.dart';

// ── Bindings (overridden at the composition root) ──

final securityRepositoryProvider = Provider<SecurityRepository>(
  (ref) => throw UnimplementedError('securityRepositoryProvider must be overridden'),
);

final biometricAuthenticatorProvider = Provider<BiometricAuthenticator>(
  (ref) => throw UnimplementedError('biometricAuthenticatorProvider must be overridden'),
);

final securityPrefsStoreProvider = Provider<SecurityPrefsStore>(
  (ref) => throw UnimplementedError('securityPrefsStoreProvider must be overridden'),
);

// ── Queries ──

final securityStatusProvider = FutureProvider<SecurityStatus>((ref) {
  ref.watch(sessionEpochProvider);
  return ref.watch(securityRepositoryProvider).status();
});

/// True when the session must step up to AAL2 before using the app.
final mfaChallengeRequiredProvider = FutureProvider<bool>((ref) {
  ref.watch(sessionEpochProvider);
  return ref.watch(securityRepositoryProvider).needsMfaChallenge();
});

final biometricsAvailableProvider = FutureProvider<bool>((ref) {
  return ref.watch(biometricAuthenticatorProvider).isAvailable();
});

final biometricKindsProvider = FutureProvider<List<BiometricKind>>((ref) {
  return ref.watch(biometricAuthenticatorProvider).kinds();
});

// ── Device-local switches ──

class SecurityPrefsController extends Notifier<SecurityPrefs> {
  SecurityPrefsStore get _store => ref.read(securityPrefsStoreProvider);

  @override
  SecurityPrefs build() => ref.watch(securityPrefsStoreProvider).load();

  Future<void> _save(SecurityPrefs next) async {
    await _store.save(next);
    state = next;
  }

  /// Turns the app lock on or off. Either way it first needs one successful authentication: turning it on, so nobody
  /// locks themselves out behind a sensor that doesn't work; turning it off, because that is what somebody who picked up
  /// an unlocked phone would do. A change that is refused leaves the lock as it was and is returned so the screen can
  /// say why. [authenticate] is false only for the escape from a device that lost its screen lock.
  Future<BiometricResult> setAppLock(bool enabled, {bool authenticate = true}) async {
    // Either way it takes the device's own check: turning the lock off from an unlocked phone is what somebody who
    // picked it up would do. (Turning it on first needs one success, so nobody locks themselves out behind a sensor
    // that doesn't work.)
    if (authenticate && enabled != state.appLock) {
      final l10n = ref.read(appLocalizationsProvider);
      final reason = enabled ? l10n.lockPromptEnable : l10n.lockPromptDisable;
      final result = await ref.read(biometricAuthenticatorProvider).authenticate(reason);
      if (!result.isSuccess) return result;
    }
    await _save(state.copyWith(appLock: enabled));
    return BiometricResult.success;
  }

  Future<void> setAutoLockMinutes(int minutes) => _save(state.copyWith(autoLockMinutes: minutes));
}

final securityPrefsProvider = NotifierProvider<SecurityPrefsController, SecurityPrefs>(SecurityPrefsController.new);

// ── Account security actions ──

/// TOTP and session actions from the Security screen. Methods throw
/// [AppFailure]; the 2FA status is refreshed after changes.
class SecurityActions {
  SecurityActions(this._ref);
  final Ref _ref;

  SecurityRepository get _repo => _ref.read(securityRepositoryProvider);

  Future<TotpEnrollment> startTotpEnrollment({String? password}) => _repo.enrollTotp(currentPassword: password);

  /// Answers the recovery codes, which the server shows once.
  Future<List<String>> confirmTotp(TotpEnrollment enrollment, String code) async {
    final codes = await _repo.verifyTotp(factorId: enrollment.factorId, code: code);
    _ref.invalidate(securityStatusProvider);
    return codes;
  }

  /// Call when the enrollment sheet closes (verified or not).
  void enrollmentFinished() => _ref.invalidate(securityStatusProvider);

  Future<void> disableTotp({String? password, String? code}) async {
    final factorId = _ref.read(securityStatusProvider).value?.totpFactorId;
    if (factorId == null) return;
    try {
      await _repo.disableTotp(factorId, currentPassword: password, code: code);
    } finally {
      _ref.invalidate(securityStatusProvider);
    }
  }

  Future<SessionInfo> currentSession() => _repo.currentSession();

  Future<void> signOutOtherDevices() => _repo.signOutOtherDevices();

  /// AAL2 step-up for the current session.
  Future<void> verifyMfaChallenge(String code) async {
    await _repo.verifyMfaChallenge(code);
    _ref.invalidate(mfaChallengeRequiredProvider);
  }
}

final securityActionsProvider = Provider<SecurityActions>((ref) => SecurityActions(ref));

// ── App lock ──

/// Whether the app is locked behind fingerprint / Face ID (or the device PIN). Starts locked on a cold start with the
/// lock on and a saved session, and re-locks after the app was away longer than the auto-lock window. There is nothing
/// to protect when signed out and a sign-in is itself authentication, so signing out (or turning the lock off) unlocks.
class AppLockController extends Notifier<bool> {
  DateTime? _pausedAt;

  @override
  bool build() {
    ref.listen(authStateProvider, (_, signedIn) {
      if (signedIn.value == false) state = false;
    });
    ref.listen(securityPrefsProvider, (_, prefs) {
      if (!prefs.appLock) state = false;
    });
    return ref.read(securityPrefsProvider).appLock && ref.read(authRepositoryProvider).isSignedIn;
  }

  void appPaused() {
    if (!ref.read(securityPrefsProvider).appLock) return;
    _pausedAt ??= ref.read(clockProvider)();
  }

  void appResumed() {
    final prefs = ref.read(securityPrefsProvider);
    final pausedAt = _pausedAt;
    _pausedAt = null;
    if (!prefs.appLock || pausedAt == null) return;
    if (shouldAutoLock(pausedAt: pausedAt, resumedAt: ref.read(clockProvider)(), autoLockMinutes: prefs.autoLockMinutes)) {
      state = true;
    }
  }

  /// Runs the system prompt; unlocks on success. The result says why it did
  /// not, so the lock screen can respond (retry, wait, or offer a way out).
  Future<BiometricResult> unlock() async {
    final reason = ref.read(appLocalizationsProvider).lockPromptUnlock;
    final result = await ref.read(biometricAuthenticatorProvider).authenticate(reason);
    if (result.isSuccess) state = false;
    return result;
  }

  /// The way out when the device can no longer authenticate (its screen lock
  /// was removed): without it the app would be locked for good.
  Future<void> turnOffAppLock() => ref.read(securityPrefsProvider.notifier).setAppLock(false, authenticate: false);
}

final appLockProvider = NotifierProvider<AppLockController, bool>(AppLockController.new);
