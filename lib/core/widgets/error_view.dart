import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/app_theme.dart';

/// What a screen shows when its data could not be loaded: the reason and a Retry button. It is a scrollable list, so a
/// screen that has pull-to-refresh keeps it working while it shows an error.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.cloud_off_outlined, size: 36, color: context.palette.textSecondary),
                  const SizedBox(height: 12),
                  Text(message,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.palette.text)),
                  const SizedBox(height: 16),
                  OutlinedButton(onPressed: onRetry, child: Text(context.l10n.commonRetry)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
