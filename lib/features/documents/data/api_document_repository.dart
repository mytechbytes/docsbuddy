import 'dart:typed_data';

import '../../../core/data/api/api_client.dart';
import '../../../core/data/api/api_exception.dart';
import '../../../core/data/api/api_family.dart';
import '../../../core/data/json.dart';
import '../domain/document_models.dart';
import '../domain/document_repository.dart';

/// Papers over the DocsBuddy server. A file is never reached by a path: the server hands out an address that works for
/// a quarter of an hour, and the app opens or fetches that.
class ApiDocumentRepository implements DocumentRepository {
  ApiDocumentRepository(this._client, this._family);

  final ApiClient _client;
  final ApiFamily _family;

  DocumentMeta _meta(Json r) => DocumentMeta(
        id: r['id'] as String,
        assetId: r['assetId'] as String,
        assetDateId: r['reminderId'] as String?,
        title: r['title'] as String,
        kind: DocKind.fromName(r['kind'] as String?),
        mimeType: (r['mimeType'] as String?) ?? 'application/octet-stream',
        sizeBytes: (r['sizeBytes'] as num?)?.toInt() ?? 0,
        // There is no path to a file: the id is what names it.
        storagePath: r['id'] as String,
        createdAt: DateTime.parse(r['createdAt'] as String),
      );

  @override
  Future<List<DocumentMeta>> forAsset(String assetId) => guardApi(() async =>
      itemsOf(await _client.get(await _family.path('/assets/$assetId/documents'))).map(_meta).toList());

  @override
  Future<int> countAll() => guardApi(() async =>
      (((await _client.get(await _family.path('/stats'))) as Json)['documents'] as num).toInt());

  @override
  Future<DocumentMeta> upload({
    required String assetId,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    required DocKind kind,
    String? assetDateId,
  }) =>
      guardApi(() async => _meta(await _client.upload('POST', await _family.path('/assets/$assetId/documents'),
          field: 'file',
          bytes: bytes,
          fileName: fileName,
          mimeType: mimeType,
          fields: {'kind': kind.name, 'title': fileName, 'reminderId': ?assetDateId}) as Json));

  Future<String> _address(DocumentMeta doc) async {
    final link = await _client.get(await _family.path('/documents/${doc.id}/link')) as Json;
    return _client.absolute(link['url'] as String);
  }

  @override
  Future<String> viewUrl(DocumentMeta doc) => guardApi(() => _address(doc));

  @override
  Future<Uint8List> download(DocumentMeta doc) =>
      guardApi(() async => Uint8List.fromList(await _client.bytes(await _address(doc))));

  @override
  Future<void> delete(DocumentMeta doc) =>
      guardApi(() async => _client.delete(await _family.path('/documents/${doc.id}')));
}
