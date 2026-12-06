import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/error/app_failure.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/l10n/rich_template.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/feedback.dart';

/// The site's pages the Terms and the Privacy Policy are read on.
final termsUrl = Uri.parse('https://docsbuddy.mytechbytes.in/terms');
final privacyUrl = Uri.parse('https://docsbuddy.mytechbytes.in/privacy');

/// Asks a person whose sign-in with a provider is about to make a new account to accept the Terms. True on "Agree".
Future<bool> askTerms(BuildContext context) async {
  final agreed = await showDialog<bool>(context: context, builder: (_) => const _TermsDialog());
  return agreed ?? false;
}

class _TermsDialog extends StatefulWidget {
  const _TermsDialog();

  @override
  State<_TermsDialog> createState() => _TermsDialogState();
}

class _TermsDialogState extends State<_TermsDialog> {
  late final TapGestureRecognizer _terms = TapGestureRecognizer()..onTap = () => _open(termsUrl);
  late final TapGestureRecognizer _privacy = TapGestureRecognizer()..onTap = () => _open(privacyUrl);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  Future<void> _open(Uri url) => runLocalAction(context, () async {
        if (!await launchUrl(url, mode: LaunchMode.externalApplication)) throw const NetworkFailure();
      });

  @override
  Widget build(BuildContext context) {
    final link = TextStyle(color: context.palette.accent, fontWeight: FontWeight.w700);
    return AlertDialog(
      backgroundColor: context.palette.surface,
      title: Text(context.l10n.authTermsDialogTitle, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      content: Text.rich(
        TextSpan(
          style: TextStyle(fontSize: 14, height: 1.45, color: context.palette.textSecondary),
          children: richTemplate(context.l10n.authTermsDialogBody('{terms}', '{privacy}'), {
            'terms': TextSpan(text: context.l10n.authTermsOfService, style: link, recognizer: _terms),
            'privacy': TextSpan(text: context.l10n.authPrivacyPolicy, style: link, recognizer: _privacy),
          }),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(context.l10n.commonCancel)),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(context.l10n.authTermsDialogAgree, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
