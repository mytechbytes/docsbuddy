import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../error/app_failure.dart';
import '../l10n/l10n.dart';
import '../theme/app_theme.dart';
import '../widgets/feedback.dart';
import 'picked_media.dart';

export 'picked_media.dart';

/// The most the app uploads: pictures 10 MB, documents 25 MB (the server's own limits are the final word).
const maxImageMb = 10;
const maxDocumentMb = 25;

/// Throws [FileTooLargeFailure] before the file is read into memory.
void _checkSize(String name, int bytes, int limitMb) {
  if (bytes > limitMb * 1024 * 1024) throw FileTooLargeFailure(name, limitMb);
}

Future<PickedMedia?> _fromXFile(XFile? f, int limitMb) async {
  if (f == null) return null;
  _checkSize(f.name, await f.length(), limitMb);
  return PickedMedia(name: f.name, bytes: await f.readAsBytes());
}

/// A file from the browser, read from its path once its size is known (nothing is loaded for one too large).
Future<PickedMedia?> _fromPlatformFile(PlatformFile f, int limitMb) async {
  _checkSize(f.name, f.size, limitMb);
  final bytes = f.bytes ?? (f.path == null ? null : await XFile(f.path!).readAsBytes());
  return bytes == null ? null : PickedMedia(name: f.name, bytes: bytes);
}

/// Picks ONE image: camera capture, gallery, or the file browser.
/// Used everywhere a photo is set (asset/room photos, avatar).
Future<PickedMedia?> pickImage(BuildContext context) async {
  final l10n = context.l10n;
  final source = await _showSourceSheet(context, [
    _SourceOption('camera', Icons.photo_camera_outlined, l10n.mediaTakePhoto),
    _SourceOption('gallery', Icons.photo_library_outlined, l10n.mediaChooseFromGallery),
    _SourceOption('files', Icons.folder_open_outlined, l10n.mediaBrowseFiles),
  ]);
  if (!context.mounted) return null;
  return _explainDenial(context, null, () async {
    switch (source) {
      case 'camera':
        return _fromXFile(await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 88), maxImageMb);
      case 'gallery':
        return _fromXFile(await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 92), maxImageMb);
      case 'files':
        final res = await FilePicker.platform.pickFiles(type: FileType.image);
        final f = res?.files.firstOrNull;
        return f == null ? null : _fromPlatformFile(f, maxImageMb);
    }
    return null;
  });
}

/// Runs a pick; a camera or photo permission the person refused is explained (and the pick returns [fallback]) instead of
/// being thrown at the screen that asked.
Future<T> _explainDenial<T>(BuildContext context, T fallback, Future<T> Function() pick) async {
  try {
    return await pick();
  } on FileTooLargeFailure catch (e) {
    if (context.mounted) context.showFailure(e);
    return fallback;
  } on PlatformException catch (e) {
    const denied = {'camera_access_denied', 'photo_access_denied', 'camera_access_restricted', 'photo_access_restricted'};
    if (!denied.contains(e.code) || !context.mounted) rethrow;
    context.showFailure(const PermissionFailure());
    return fallback;
  }
}

/// Picks one or more documents: camera scan (single shot), gallery photos
/// (multi-select) or the file browser (multi-select — PDFs, images, docs).
Future<List<PickedMedia>> pickDocuments(BuildContext context) async {
  final l10n = context.l10n;
  final source = await _showSourceSheet(context, [
    _SourceOption('camera', Icons.document_scanner_outlined, l10n.mediaScanWithCamera),
    _SourceOption('gallery', Icons.photo_library_outlined, l10n.mediaPhotosFromGallery),
    _SourceOption('files', Icons.folder_open_outlined, l10n.mediaBrowseFiles),
  ]);
  if (!context.mounted) return const [];
  return _explainDenial(context, const <PickedMedia>[], () async {
    switch (source) {
      case 'camera':
        final shot = await _fromXFile(await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 88), maxDocumentMb);
        return [?shot];
      case 'gallery':
        final picked = await ImagePicker().pickMultiImage(imageQuality: 92);
        final files = <PickedMedia>[];
        for (final f in picked) {
          files.add((await _fromXFile(f, maxDocumentMb))!);
        }
        return files;
      case 'files':
        final res = await FilePicker.platform.pickFiles(allowMultiple: true);
        final files = <PickedMedia>[];
        for (final f in res?.files ?? const <PlatformFile>[]) {
          final one = await _fromPlatformFile(f, maxDocumentMb);
          if (one != null) files.add(one);
        }
        return files;
    }
    return const <PickedMedia>[];
  });
}

class _SourceOption {
  const _SourceOption(this.key, this.icon, this.label);
  final String key;
  final IconData icon;
  final String label;
}

Future<String?> _showSourceSheet(BuildContext context, List<_SourceOption> options) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(color: context.palette.border, borderRadius: BorderRadius.circular(999)),
          ),
          const SizedBox(height: 8),
          for (final o in options)
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: context.palette.background, borderRadius: BorderRadius.circular(12)),
                child: Icon(o.icon, size: 20, color: context.palette.textSecondary),
              ),
              title: Text(o.label,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: context.palette.text)),
              onTap: () => Navigator.of(context).pop(o.key),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}
