import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/application/submit_controller.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/media/picked_media.dart';
import '../../documents/application/document_providers.dart';
import '../../documents/domain/document_models.dart';
import '../domain/catalog_inputs.dart';
import '../domain/catalog_models.dart';
import '../domain/default_reminders.dart';
import '../../settings/application/settings_providers.dart';
import 'catalog_providers.dart';

/// Creates or edits an asset. On create it also seeds the type's default services and attaches invoices; photo, invoice
/// and seed failures don't fail the save (they can be redone from the asset page).
class AssetEditorController extends SubmitController {
  /// The days the person chose in Settings, or null (so the server's own default applies) when they cannot be read.
  Future<List<int>?> _chosenOffsets() async {
    try {
      final prefs = await ref.read(notificationPrefsProvider.future);
      return sortedOffsets(prefs.defaultOffsets);
    } catch (_) {
      return null;
    }
  }

  Future<Saved<Asset>> save({
    required AssetDraft draft,
    Asset? editing,
    PickedMedia? photo,
    List<PickedMedia> invoices = const [],
    DateTime? amcDate,
  }) =>
      submit(() async {
        final input = draft.toInput();
        final repo = ref.read(catalogRepositoryProvider);
        final refresher = ref.read(catalogRefresherProvider);
        final documentsFor = ref.read(assetDocumentsControllerFactoryProvider);
        final logger = ref.read(appLoggerProvider);
        // Started now: this controller may be gone by the time the asset is saved, and `ref` with it.
        final chosenOffsets = editing == null ? _chosenOffsets() : Future<List<int>?>.value();
        final asset = editing == null ? await repo.addAsset(input) : await repo.updateAsset(editing.id, input);

        // Files that could not be uploaded (the photo counts as one): the asset is saved all the same.
        var failedUploads = 0;
        final uploads = invoices.length + (photo == null ? 0 : 1);

        if (editing == null) {
          try {
            final seeds = expandDefaultReminders(draft.type, purchaseDate: asset.purchaseDate, amcDate: amcDate);
            // The person's own "tell me" days (Settings → Reminders), not the built-in 30, 7 and 1.
            final offsets = await chosenOffsets;
            for (final s in seeds) {
              await repo.addReminder(asset.id, offsets == null ? s : s.copyWith(notifyOffsets: offsets));
            }
          } catch (e, st) {
            // Asset saved; services can be added manually.
            logger.warning('Seeding default services failed', error: e, stackTrace: st);
          }
          if (invoices.isNotEmpty) {
            failedUploads += await documentsFor(asset.id).upload(invoices, kind: DocKind.invoice);
          }
        }

        if (photo != null) {
          try {
            await repo.setAssetImage(asset.id, bytes: photo.bytes, fileName: photo.name, mimeType: photo.imageMime);
          } catch (e, st) {
            // Retry from the asset page.
            logger.warning('Asset photo upload failed', error: e, stackTrace: st);
            failedUploads++;
          }
        }

        refresher.asset(asset.id);
        return Saved(asset, failedUploads: failedUploads, uploads: uploads);
      });
}

final assetEditorControllerProvider =
    AsyncNotifierProvider.autoDispose<AssetEditorController, void>(AssetEditorController.new);
