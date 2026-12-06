import '../../../core/l10n/l10n.dart';
import 'package:flutter/widgets.dart';

/// The words for the password meters, in the person's language. The meters' scores come from `password_policy.dart`.
extension PasswordTexts on BuildContext {
  /// The sign-up hint for a score of 0–4.
  String signUpHint(int score) => switch (score) {
        <= 1 => l10n.passwordHintStart,
        2 => l10n.passwordHintFair,
        3 => l10n.passwordHintStrong,
        _ => l10n.passwordHintExcellent,
      };

  /// The change-password label for a score of 1–4.
  String strengthLabel(int score) => switch (score) {
        <= 1 => l10n.passwordStrengthWeak,
        2 => l10n.passwordStrengthFair,
        3 => l10n.passwordStrengthGood,
        _ => l10n.passwordStrengthExcellent,
      };
}
