import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_text_field.dart';

/// Asks for the 6-digit code texted to [phone]. Null when the person backs out.
Future<String?> askForPhoneCode(BuildContext context, String phone) =>
    showDialog<String>(context: context, builder: (_) => _PhoneCodeDialog(phone: phone));

class _PhoneCodeDialog extends StatefulWidget {
  const _PhoneCodeDialog({required this.phone});
  final String phone;

  @override
  State<_PhoneCodeDialog> createState() => _PhoneCodeDialogState();
}

class _PhoneCodeDialogState extends State<_PhoneCodeDialog> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.palette.surface,
      title: Text(context.l10n.profilePhoneCodeTitle, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.profilePhoneCodeBody(widget.phone)),
            const SizedBox(height: 12),
            AppTextField(
              label: context.l10n.mfaCodeLabel,
              controller: _code,
              icon: Icons.pin_outlined,
              keyboardType: TextInputType.number,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l10n.commonCancel)),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_code.text),
          child: Text(context.l10n.commonContinue, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
