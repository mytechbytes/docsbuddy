import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;

import '../../error/app_failure.dart';
import '../../logging/app_logger.dart';
import '../json.dart';
import 'api_exception.dart';
import 'api_session.dart';

/// Speaks to the DocsBuddy server. Everything after signing in carries the access token as "Authorization: Bearer";
/// when it is refused, or about to run out, a new one is asked for, by one request at a time. The server, not the
/// phone, decides what is allowed, so nothing here checks anyone's role.
class ApiClient {
  ApiClient(
    this._baseUrl,
    this._session, {
    http.Client? client,
    this._logger,
    DateTime Function() clock = DateTime.now,
    this.timeout = const Duration(seconds: 30),
  })  : _http = client ?? http.Client(),
        _now = clock;

  final Uri _baseUrl;
  final ApiSession _session;
  final http.Client _http;
  final AppLogger? _logger;
  final DateTime Function() _now;
  final Duration timeout;

  Future<bool>? _refreshing;

  ApiSession get session => _session;

  Uri _uri(String path, [Map<String, String?>? query]) {
    final clean = <String, String>{
      for (final e in (query ?? const {}).entries)
        if (e.value != null) e.key: e.value!,
    };
    final base = _baseUrl.path.endsWith('/') ? _baseUrl.path.substring(0, _baseUrl.path.length - 1) : _baseUrl.path;
    return _baseUrl.replace(path: '$base$path', queryParameters: clean.isEmpty ? null : clean);
  }

  /// Where a path the server hands out (such as a picture's signed address) leads.
  String absolute(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    return _baseUrl.replace(path: path.split('?').first, query: path.contains('?') ? path.split('?').last : null).toString();
  }

  Map<String, String> _headers({bool auth = true, bool json = false}) => {
        'Accept': 'application/json',
        // The server asks that a change says it is not from another site's page; the app says what it is.
        'X-Requested-With': 'docsbuddy-app',
        'X-Client-Type': 'app',
        if (json) 'Content-Type': 'application/json',
        if (auth && _session.tokens != null) 'Authorization': 'Bearer ${_session.tokens!.access}',
      };

  /// A new access token, unless the one held is good for a while yet.
  Future<void> _fresh() async {
    final tokens = _session.tokens;
    if (tokens != null && tokens.accessExpires.difference(_now()) < const Duration(seconds: 20)) {
      await _refresh();
    }
  }

  /// One refresh at a time: the server lets a refresh token be used once, so two at once would end the session.
  Future<bool> _refresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<bool> _doRefresh() async {
    final tokens = _session.tokens;
    if (tokens == null) return false;
    try {
      final response = await _http
          .post(_uri('/api/v1/app/auth/refresh'),
              headers: _headers(auth: false, json: true), body: jsonEncode({'refreshToken': tokens.refresh}))
          .timeout(timeout);
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Json;
        await _session.rotate(tokensFrom(body, userId: tokens.userId, refreshFallback: tokens.refresh, now: _now()));
        return true;
      }
      if (response.statusCode == 401) {
        _logger?.info('The session has ended on the server; signing out.');
        await _session.clear();
      }
      return false;
    } catch (e) {
      // Offline: the tokens stay, and the next request tries again.
      _logger?.warning('Could not refresh the session', error: e);
      return false;
    }
  }

  /// The tokens an answer holds. A refresh may answer with no new refresh token: the old one still stands.
  static ApiTokens tokensFrom(Json body, {String? userId, String? refreshFallback, required DateTime now}) {
    final tokens = (body['tokens'] as Json?) ?? body;
    final refresh = (tokens['refreshToken'] as String?) ?? refreshFallback;
    if (refresh == null) throw const UnknownFailure('The answer held no refresh token.');
    return ApiTokens(
      access: tokens['accessToken'] as String,
      accessExpires: now.add(Duration(seconds: (tokens['expiresIn'] as num).toInt())),
      refresh: refresh,
      userId: userId,
    );
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String?>? query,
    Object? body,
    bool auth = true,
    bool retried = false,
  }) async {
    if (auth) await _fresh();
    final request = http.Request(method, _uri(path, query))..headers.addAll(_headers(auth: auth, json: body != null));
    if (body != null) request.body = jsonEncode(body);
    return _finish(request, auth: auth, retried: retried, again: () => _send(method, path, query: query, body: body, auth: auth, retried: true));
  }

  Future<dynamic> _finish(http.BaseRequest request, {required bool auth, required bool retried, required Future<dynamic> Function() again}) async {
    final streamed = await _http.send(request).timeout(timeout);
    final response = await http.Response.fromStream(streamed).timeout(timeout);
    if (response.statusCode == 401 && auth && !retried && _session.tokens != null) {
      if (await _refresh()) return again();
    }
    return _read(response);
  }

  dynamic _read(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.bodyBytes.isEmpty) return null;
      return jsonDecode(utf8.decode(response.bodyBytes));
    }
    var code = 'internal_error';
    var message = 'Something went wrong. Please try again.';
    var fields = <String, String>{};
    try {
      final error = (jsonDecode(utf8.decode(response.bodyBytes)) as Json)['error'] as Json;
      code = (error['code'] as String?) ?? code;
      message = (error['message'] as String?) ?? message;
      fields = ((error['fields'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      // Not the server's own answer: a proxy's, say. The status tells enough.
    }
    throw ApiException(response.statusCode, code, message, fields: fields);
  }

  Future<dynamic> get(String path, {Map<String, String?>? query}) => _send('GET', path, query: query);

  Future<dynamic> post(String path, {Object? body, bool auth = true}) => _send('POST', path, body: body ?? const {}, auth: auth);

  Future<dynamic> put(String path, {Object? body}) => _send('PUT', path, body: body ?? const {});

  Future<dynamic> patch(String path, {Object? body}) => _send('PATCH', path, body: body ?? const {});

  Future<dynamic> delete(String path, {Map<String, String?>? query, Object? body}) => _send('DELETE', path, query: query, body: body);

  /// Sends a file, with any further fields, as a form.
  Future<dynamic> upload(
    String method,
    String path, {
    required String field,
    required List<int> bytes,
    required String fileName,
    required String mimeType,
    Map<String, String> fields = const {},
    bool retried = false,
  }) async {
    await _fresh();
    final request = http.MultipartRequest(method, _uri(path))
      ..headers.addAll(_headers())
      ..fields.addAll(fields)
      ..files.add(http.MultipartFile.fromBytes(field, bytes,
          filename: fileName, contentType: MediaType.parse(mimeType.contains('/') ? mimeType : 'application/octet-stream')));
    return _finish(request, auth: true, retried: retried,
        again: () => upload(method, path, field: field, bytes: bytes, fileName: fileName, mimeType: mimeType, fields: fields, retried: true));
  }

  /// The bytes of a file at an address that proves itself (a signed one), with no sign-in sent.
  Future<List<int>> bytes(String address) async {
    final response = await _http.get(Uri.parse(absolute(address)), headers: {'X-Client-Type': 'app'}).timeout(timeout);
    if (response.statusCode != 200) throw ApiException(response.statusCode, 'not_found', 'The file could not be fetched.');
    return response.bodyBytes;
  }

  /// Takes in what a sign-in step answered: tokens, or a second step still to give. Returns the step's status.
  Future<String> acceptSignIn(Json result) async {
    final status = result['status'] as String;
    if (status == 'signed_in') {
      final user = ((result['session'] as Json?)?['user'] as Json?)?['id'] as String?;
      await _session.save(tokensFrom(result, userId: user, now: _now()));
    } else if (status == 'mfa_required') {
      _session.waitForSecondStep(result['flow'] as String);
    }
    return status;
  }

  void close() => _http.close();
}

/// How the app uses the answer of a list address: `{ "items": [...] }`.
List<Json> itemsOf(dynamic body) => ((body as Json)['items'] as List).cast<Json>();
