// Stand-ins for the plugins that would open system UI (camera, file browser, dialler, share sheet). They are
// installed at the plugin platform interface, so the app's own code runs unchanged above them.
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// A valid 1×1 PNG, so picked "photos" decode.
final Uint8List tinyPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

class FakeImagePicker extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  /// Set to make the next camera / gallery call fail, as a denied permission does.
  Object? error;
  String fileName = 'photo.png';
  final sources = <ImageSource>[];

  XFile get _file => XFile.fromData(tinyPng, name: fileName, path: fileName, mimeType: 'image/png');

  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async {
    sources.add(source);
    if (error != null) throw error!;
    return _file;
  }

  @override
  Future<List<XFile>> getMultiImageWithOptions({MultiImagePickerOptions options = const MultiImagePickerOptions()}) async {
    if (error != null) throw error!;
    return [_file];
  }
}

class FakeFilePicker extends FilePicker with MockPlatformInterfaceMixin {
  /// What the file browser "returns"; empty = the user cancelled.
  List<String> names = ['invoice.pdf'];
  int calls = 0;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    calls++;
    if (names.isEmpty) return null;
    return FilePickerResult([for (final n in names) PlatformFile(name: n, size: tinyPng.length, bytes: tinyPng)]);
  }
}

class FakeUrlLauncher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final launched = <String>[];
  bool succeeds = true;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => succeeds;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return succeeds;
  }
}

class FakeShare extends SharePlatform with MockPlatformInterfaceMixin {
  final shared = <ShareParams>[];

  @override
  Future<ShareResult> share(ShareParams params) async {
    shared.add(params);
    return const ShareResult('ok', ShareResultStatus.success);
  }
}

/// Everything above, installed together.
class PlatformFakes {
  PlatformFakes() {
    ImagePickerPlatform.instance = images;
    FilePicker.platform = files;
    UrlLauncherPlatform.instance = urls;
    SharePlatform.instance = share;
  }

  final images = FakeImagePicker();
  final files = FakeFilePicker();
  final urls = FakeUrlLauncher();
  final share = FakeShare();
}
