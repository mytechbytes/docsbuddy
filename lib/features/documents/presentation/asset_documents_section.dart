import '../../../core/widgets/text_link_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/loader.dart';
import '../../../core/media/media_picker.dart';
import '../../../core/widgets/feedback.dart';
import '../application/document_providers.dart';
import 'attachment_widgets.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_theme.dart';

class AssetDocumentsSection extends ConsumerStatefulWidget {
  const AssetDocumentsSection({super.key, required this.assetId, this.canEdit = true});
  final String assetId;

  /// False for a viewer: they can open and share documents, not add or delete them.
  final bool canEdit;

  @override
  ConsumerState<AssetDocumentsSection> createState() => _AssetDocumentsSectionState();
}

class _AssetDocumentsSectionState extends ConsumerState<AssetDocumentsSection> {
  /// Camera scan, gallery multi-select, or file browser multi-select —
  /// every picked file is uploaded.
  Future<void> _add() async {
    final files = await pickDocuments(context);
    if (files.isEmpty || !mounted) return;
    await runAction(
      context,
      () => ref.read(assetDocumentsControllerProvider(widget.assetId)).attach(files),
      loading: context.l10n.loadingUploadingDocument,
    );
  }

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(assetDocumentsProvider(widget.assetId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(context.l10n.docsTitle, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: context.palette.textMuted, letterSpacing: context.tracking(1))),
            ),
            const SizedBox(width: 8),
            if (widget.canEdit)
              TextLinkButton(
                label: context.l10n.docsAdd,
                onTap: _add,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.palette.accent),
              ),
          ],
        ),
        const SizedBox(height: 10),
        docs.when(
          loading: () => LoadingView.section(message: context.l10n.loadingDocuments),
          error: (e, _) => Text(context.failureText(e), style: TextStyle(color: context.palette.textMuted)),
          data: (list) => list.isEmpty
              ? Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text(context.l10n.docsEmpty, style: TextStyle(color: context.palette.textMuted)))
              : DocumentGrid(assetId: widget.assetId, docs: list, canDelete: widget.canEdit),
        ),
      ],
    );
  }
}
