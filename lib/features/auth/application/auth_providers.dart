import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => throw UnimplementedError('authRepositoryProvider must be overridden'),
);

/// Reactive signed-in flag: how things stand now, then every change. A repository reports changes only, so a session
/// restored at launch is never one of them; without the first value nothing that waits for a sign-in would start.
final authStateProvider = StreamProvider<bool>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  return Stream<bool>.multi((listener) {
    final changes = auth.authStateChanges().listen(listener.add, onError: listener.addError, onDone: listener.close);
    listener.onCancel = changes.cancel;
    listener.add(auth.isSignedIn);
  });
});

/// Counts the times somebody has signed in or out. Everything that is one person's (their assets, their family, a
/// two-factor check that was "not needed", the phone's push registration) watches it, so that when the next person
/// signs in on the same phone none of the last one's answers is reused.
class SessionEpoch extends Notifier<int> {
  @override
  int build() {
    ref.listen(authStateProvider, (previous, next) {
      final before = previous?.value;
      final now = next.value;
      if (before != null && now != null && before != now) state++;
    });
    return 0;
  }
}

final sessionEpochProvider = NotifierProvider<SessionEpoch, int>(SessionEpoch.new);

/// True from the moment a password-reset code is checked until the new password is saved. A backend may give the
/// person a session as soon as the emailed code is verified; while this is set, the router keeps them on the reset
/// screens instead of sending them on to the dashboard before they have chosen the new password.
class PasswordRecovery extends Notifier<bool> {
  @override
  bool build() => false;

  void begin() => state = true;

  void end() => state = false;
}

final passwordRecoveryProvider = NotifierProvider<PasswordRecovery, bool>(PasswordRecovery.new);
