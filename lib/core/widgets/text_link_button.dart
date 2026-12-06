import 'package:flutter/material.dart';

/// A line of text that is a button ("Forgot password?", "Skip", "Sign up"): announced as a button by screen readers, with
/// a tap target of at least 44 logical pixels, which a bare `GestureDetector` around a `Text` does not give.
class TextLinkButton extends StatelessWidget {
  const TextLinkButton({super.key, required this.label, required this.onTap, required this.style});

  final String label;
  final VoidCallback onTap;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Center(widthFactor: 1, child: Text(label, style: style)),
          ),
        ),
      ),
    );
  }
}
