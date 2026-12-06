import 'dart:convert';

import 'package:docsbuddy/core/data/api/api_client.dart';
import 'package:docsbuddy/core/data/api/api_session.dart';
import 'package:docsbuddy/core/data/secure_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// What the app sent, and what the stand-in server answers to it.
class Sent {
  Sent(this.method, this.path, this.headers, this.body, this.query);
  final String method;
  final String path;
  final Map<String, String> headers;
  final Object? body;
  final Map<String, String> query;
}

typedef Answer = http.Response Function(Sent request);

http.Response json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response http204() => http.Response('', 204);

http.Response refused(int status, String code, String message, {Map<String, String>? fields}) =>
    json({'error': {'code': code, 'message': message, if (fields != null) 'fields': fields}}, status);

/// A client whose server is the function given, with the requests it received kept in [log].
({ApiClient client, ApiSession session, List<Sent> log}) apiWith(Answer answer, {DateTime Function()? clock, ApiTokens? signedIn}) {
  FlutterSecureStorage.setMockInitialValues({});
  final session = ApiSession(SecureStore(const FlutterSecureStorage()));
  final log = <Sent>[];
  final mock = MockClient((request) async {
    final text = request.body;
    final isJson = (request.headers['content-type'] ?? '').contains('json');
    final sent = Sent(request.method, request.url.path, request.headers, text.isEmpty ? null : (isJson ? jsonDecode(text) : text), request.url.queryParameters);
    log.add(sent);
    return answer(sent);
  });
  final client = ApiClient(Uri.parse('https://api.example.test'), session, client: mock, clock: clock ?? DateTime.now);
  if (signedIn != null) {
    session.rotate(signedIn);
  }
  return (client: client, session: session, log: log);
}

ApiTokens tokens({String access = 'access-1', String refresh = 'refresh-1', Duration lasts = const Duration(minutes: 10), DateTime Function()? clock}) =>
    ApiTokens(access: access, accessExpires: (clock ?? DateTime.now)().add(lasts), refresh: refresh, userId: 'u1');
