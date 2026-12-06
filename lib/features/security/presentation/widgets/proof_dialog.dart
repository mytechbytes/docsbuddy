import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_text_field.dart';

/// What the person typed to prove they are the account's owner.
typedef Proof = ({String password, String code});

/// Asks for the account's password, and, to turn two-step verification off, a code too. Nothing is kept: it goes to the
/// server, which decides. Null when the person backs out.
Future<Proof?> askForProof(BuildContext context, {bool withCode = false}) {
  return showDialog<Proof>(context: context, builder: (context) => _ProofDialog(withCode: withCode));
}

class _ProofDialog extends StatefulWidget {
  const _ProofDialog({required this.withCode});
  final bool withCode;

  @override
  State<_ProofDialog> createState() => _ProofDialogState();
}

class _ProofDialogState extends State<_ProofDialog> {
  final _password = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.palette.surface,
      title: Text(context.l10n.securityProofTitle, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.withCode ? context.l10n.securityProofBodyWithCode : context.l10n.securityProofBody),
            const SizedBox(height: 12),
            AppTextField(
              label: context.l10n.securityPasswordLabel,
              controller: _password,
              icon: Icons.lock_outline,
              obscure: true,
            ),
            if (widget.withCode) ...[
              const SizedBox(height: 8),
              AppTextField(label: context.l10n.mfaCodeLabel, controller: _code, icon: Icons.pin_outlined),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l10n.commonCancel)),
        TextButton(
          onPressed: () => Navigator.of(context).pop((password: _password.text, code: _code.text)),
          child: Text(context.l10n.commonContinue, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

/// Shows the recovery codes, once, with a way to keep them.
Future<void> showRecoveryCodes(BuildContext context, List<String> codes) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      backgroundColor: context.palette.surface,
      title: Text(context.l10n.securityRecoveryTitle, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.securityRecoveryBody),
            const SizedBox(height: 12),
            for (final c in codes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: SelectableText(c,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 1)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: codes.join('\n')));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.securityCodesCopied)));
            }
          },
          child: Text(context.l10n.securityCopyCodes),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.commonDone, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
}
