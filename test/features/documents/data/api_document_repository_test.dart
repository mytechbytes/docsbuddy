import 'dart:typed_data';

import 'package:docsbuddy/core/data/api/api_family.dart';
import 'package:docsbuddy/features/documents/data/api_document_repository.dart';
import 'package:docsbuddy/features/documents/domain/document_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/data/api/api_test_support.dart';

Map<String, Object?> doc() => {
      'id': 'doc1',
      'assetId': 'a1',
      'reminderId': null,
      'title': 'bill.pdf',
      'kind': 'invoice',
      'mimeType': 'application/pdf',
      'sizeBytes': 12,
      'createdAt': '2026-11-27T09:30:00Z',
    };

void main() {
  ({dynamic client, dynamic session, List<Sent> log}) server(Answer extra) => apiWith((r) {
        if (r.path == '/api/v1/auth/me') return json({'activeTeamId': 't1', 'teams': [{'id': 't1'}]});
        return extra(r);
      }, signedIn: tokens());

  test('lists papers, counts them and opens one from an address that runs out', () async {
    final api = server((r) {
      if (r.path.endsWith('/stats')) return json({'assets': 1, 'rooms': 1, 'reminders': 0, 'documents': 3});
      if (r.path.endsWith('/link')) return json({'url': '/api/v1/docsbuddy/files/f?e=9&s=x', 'expiresAt': '2026-11-27T09:45:00Z'});
      return json({'items': [doc()]});
    });
    final repo = ApiDocumentRepository(api.client, ApiFamily(api.client));
    final papers = await repo.forAsset('a1');
    expect(papers.single.kind, DocKind.invoice);
    expect(papers.single.sizeBytes, 12);
    expect(await repo.countAll(), 3);
    expect(await repo.viewUrl(papers.single), 'https://api.example.test/api/v1/docsbuddy/files/f?e=9&s=x');
  });

  test('uploads a file as a form with its kind and the date it belongs to', () async {
    final api = server((r) {
      expect(r.method, 'POST');
      expect(r.path, '/api/v1/teams/t1/docsbuddy/assets/a1/documents');
      expect(r.headers['content-type'], startsWith('multipart/form-data'));
      return json(doc(), 201);
    });
    final repo = ApiDocumentRepository(api.client, ApiFamily(api.client));
    final made = await repo.upload(
        assetId: 'a1', fileName: 'bill.pdf', bytes: Uint8List.fromList([1, 2, 3]), mimeType: 'application/pdf', kind: DocKind.invoice, assetDateId: 'd1');
    expect(made.id, 'doc1');
  });
}
