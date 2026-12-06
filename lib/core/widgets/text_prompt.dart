import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/app_theme.dart';

/// Asks for one line of text in a dialog. Null when it is cancelled; otherwise what was typed, trimmed (possibly empty).
///
/// The text field's controller belongs to the dialog's own state, so it lives as long as the dialog's exit animation:
/// disposing one from the code that opened the dialog, right after it closed, breaks the frames still being drawn.
Future<String?> showTextPrompt(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initialText = '',
  String? hint,
  TextCapitalization capitalization = TextCapitalization.none,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _TextPromptDialog(
        title: title,
        confirmLabel: confirmLabel,
        initialText: initialText,
        hint: hint,
        capitalization: capitalization,
      ),
    );

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.confirmLabel,
    required this.initialText,
    required this.hint,
    required this.capitalization,
  });

  final String title;
  final String confirmLabel;
  final String initialText;
  final String? hint;
  final TextCapitalization capitalization;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AlertDialog(
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(widget.title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: palette.text)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: widget.capitalization,
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: palette.text),
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: TextStyle(color: palette.placeholder, fontWeight: FontWeight.w400),
        ),
        onSubmitted: (_) => _done(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l10n.commonCancel)),
        TextButton(onPressed: _done, child: Text(widget.confirmLabel, style: const TextStyle(fontWeight: FontWeight.w700))),
      ],
    );
  }
}
