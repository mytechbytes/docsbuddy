import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/widgets/loader.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../application/auth_controller.dart';
import '../application/auth_providers.dart';
import '../domain/password_policy.dart';
import 'password_texts.dart';
import 'widgets/auth_widgets.dart';
import 'widgets/terms_dialog.dart';
import '../../../routing/app_routes.dart';
import '../../../core/l10n/rich_template.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_theme.dart';

class SignUpPage extends ConsumerStatefulWidget {
  const SignUpPage({super.key});

  @override
  ConsumerState<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends ConsumerState<SignUpPage> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  /// Consent is given by ticking, never by default.
  bool _agreed = false;

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = await withLoader(
      context,
      context.l10n.loadingCreatingAccount,
      () => ref
          .read(authControllerProvider.notifier)
          .signUp(_name.text, _email.text, _password.text, acceptedTerms: _agreed),
    );
    if (!ok || !mounted) return;
    if (ref.read(authRepositoryProvider).isSignedIn) {
      context.go(AppRoutes.dashboard);
    } else {
      // The account exists but its address has to be confirmed first.
      context.showSuccess(context.l10n.authCheckEmailToConfirm);
      context.go(AppRoutes.signIn);
    }
  }

  /// Creating an account with Google, Apple or Microsoft is consent to the Terms like any other: the box is ticked first.
  bool _requireTerms() {
    if (_agreed) return true;
    context.showFailure(const ValidationFailure('Please accept the Terms to continue.', reason: FailureReason.termsRequired));
    return false;
  }

  Future<void> _google() async {
    if (!_requireTerms()) return;
    final ok = await withLoader(
      context,
      context.l10n.loadingOpeningGoogle,
      () => ref.read(authControllerProvider.notifier).google(terms: () async => true),
    );
    if (ok && mounted) context.go(AppRoutes.dashboard);
  }

  Future<void> _apple() async {
    if (!_requireTerms()) return;
    final ok = await withLoader(
      context,
      context.l10n.loadingOpeningApple,
      () => ref.read(authControllerProvider.notifier).apple(terms: () async => true),
    );
    if (ok && mounted) context.go(AppRoutes.dashboard);
  }

  Future<void> _microsoft() async {
    if (!_requireTerms()) return;
    final ok = await withLoader(
      context,
      context.l10n.loadingOpeningMicrosoft,
      () => ref.read(authControllerProvider.notifier).microsoft(terms: () async => true),
    );
    if (ok && mounted) context.go(AppRoutes.dashboard);
  }

  @override
  Widget build(BuildContext context) {
    listenAuthErrors(ref, context);
    final (strength, _) = signUpStrength(_password.text);
    final strengthHint = context.signUpHint(strength);

    return AuthScaffold(
      showLogo: false,
      children: [
        const SizedBox(height: 4),
        const AuthBrand(),
        const SizedBox(height: 20),
        AppTextField(label: context.l10n.authFullName, controller: _name, icon: Icons.person_outline, hint: context.l10n.authFullNameHint, textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.name]),
        const SizedBox(height: 14),
        AppTextField(label: context.l10n.commonEmail, controller: _email, icon: Icons.mail_outline, hint: context.l10n.commonEmailHint, keyboardType: TextInputType.emailAddress, textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.email]),
        const SizedBox(height: 14),
        AppTextField(label: context.l10n.commonPassword, controller: _password, icon: Icons.lock_outline, hint: '••••••••', obscure: true, autofillHints: const [AutofillHints.newPassword]),
        const SizedBox(height: 10),
        _StrengthBar(strength: strength),
        const SizedBox(height: 6),
        Text(strengthHint, style: TextStyle(fontSize: 11, color: context.palette.textMuted)),
        const SizedBox(height: 14),
        _TermsRow(value: _agreed, onChanged: (v) => setState(() => _agreed = v)),
        const SizedBox(height: 16),
        PrimaryButton(label: context.l10n.authCreateAccountCta, onPressed: _submit),
        const OrDivider(),
        SocialButton(provider: SocialProvider.google, onPressed: _google),
        const SizedBox(height: 10),
        SocialButton(provider: SocialProvider.apple, onPressed: _apple),
        const SizedBox(height: 10),
        SocialButton(provider: SocialProvider.microsoft, onPressed: _microsoft),
        const SizedBox(height: 22),
        InlineLink(lead: context.l10n.authHaveAccountLead, action: context.l10n.commonSignIn, onTap: () => context.go(AppRoutes.signIn)),
      ],
    );
  }
}

class _StrengthBar extends StatelessWidget {
  const _StrengthBar({required this.strength});
  final int strength;

  @override
  Widget build(BuildContext context) {
    Color colorFor(int i) {
      if (i >= strength) return context.palette.hairline;
      return switch (strength) {
        1 => context.palette.danger,
        2 => context.palette.warning,
        _ => context.palette.success,
      };
    }

    return Row(
      children: [
        for (var i = 0; i < 4; i++) ...[
          Expanded(
            child: Container(height: 4, decoration: BoxDecoration(color: colorFor(i), borderRadius: BorderRadius.circular(999))),
          ),
          if (i < 3) const SizedBox(width: 4),
        ],
      ],
    );
  }
}

class _TermsRow extends StatefulWidget {
  const _TermsRow({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<_TermsRow> createState() => _TermsRowState();
}

class _TermsRowState extends State<_TermsRow> {
  late final TapGestureRecognizer _terms = TapGestureRecognizer()..onTap = () => _open(termsUrl);
  late final TapGestureRecognizer _privacy = TapGestureRecognizer()..onTap = () => _open(privacyUrl);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  Future<void> _open(Uri url) => runLocalAction(context, () async {
        if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
          throw const NetworkFailure();
        }
      });

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final link = TextStyle(color: context.palette.accent, fontWeight: FontWeight.w700);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          checked: value,
          // The sentence beside it is the label.
          label: context.l10n.authTermsAgreement(context.l10n.authTermsOfService, context.l10n.authPrivacyPolicy),
          excludeSemantics: true,
          onTap: () => widget.onChanged(!value),
          child: GestureDetector(
            key: const Key('termsCheckbox'),
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.onChanged(!value),
            // The box is 20 pixels; what answers a touch is 44.
            child: SizedBox(
              width: 44,
              height: 44,
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: Container(
                  width: 20,
                  height: 20,
                  margin: const EdgeInsetsDirectional.only(top: 12),
                  decoration: BoxDecoration(
                    color: value ? context.palette.accent : context.palette.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: value ? context.palette.accent : context.palette.fieldBorder, width: 1.5),
                  ),
                  child: value ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 12, height: 1.45, color: context.palette.textSecondary),
              children: richTemplate(context.l10n.authTermsAgreement('{terms}', '{privacy}'), {
                'terms': TextSpan(text: context.l10n.authTermsOfService, style: link, recognizer: _terms),
                'privacy': TextSpan(text: context.l10n.authPrivacyPolicy, style: link, recognizer: _privacy),
              }),
            ),
          ),
          ),
        ),
      ],
    );
  }
}
