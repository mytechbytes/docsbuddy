import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';

/// The tabs of the signed-in shell, in the order of its navigation bar.
enum ShellTab { home, rooms, assets, family, settings }

/// Which tab of the shell is showing. Held here, not in the shell's own state, so that a screen pushed over the shell
/// can send the person to a tab (Profile → Notification preferences → Settings).
class ShellTabController extends Notifier<ShellTab> {
  @override
  ShellTab build() {
    // The next person to sign in starts on Home.
    ref.watch(sessionEpochProvider);
    return ShellTab.home;
  }

  void show(ShellTab tab) => state = tab;
}

final shellTabProvider = NotifierProvider<ShellTabController, ShellTab>(ShellTabController.new);
