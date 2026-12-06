import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'confirm_dialog.dart';

/// Wraps a multi-step form so that the system Back button (and the back gesture) does not throw away what was typed.
/// On a later step it goes back one step; on the first, it asks before leaving when [isDirty] says something was entered.
class DiscardGuard extends StatelessWidget {
  const DiscardGuard({
    super.key,
    required this.step,
    required this.firstStep,
    required this.onStepBack,
    required this.isDirty,
    required this.child,
  });

  final int step;
  final int firstStep;
  final VoidCallback onStepBack;
  final bool Function() isDirty;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (step > firstStep) {
          onStepBack();
          return;
        }
        if (!isDirty()) {
          Navigator.of(context).pop();
          return;
        }
        final leave = await confirmDialog(
          context,
          title: context.l10n.discardTitle,
          message: context.l10n.discardMessage,
          action: context.l10n.discardAction,
        );
        if (leave && context.mounted) Navigator.of(context).pop();
      },
      child: child,
    );
  }
}
