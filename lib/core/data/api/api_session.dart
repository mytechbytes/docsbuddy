import 'dart:async';
import 'dart:convert';

import '../secure_store.dart';

/// The tokens that hold a sign-in, and what is waiting to finish one.
class ApiTokens {
  const ApiTokens({required this.access, required this.accessExpires, required this.refresh, this.userId});

  final String access;
  final DateTime accessExpires;
  final String refresh;
  final String? userId;

  Map<String, Object?> toJson() =>
      {'a': access, 'e': accessExpires.toUtc().toIso8601String(), 'r': refresh, 'u': userId};

  static ApiTokens? fromJson(Object? json) {
    if (json is! Map) return null;
    final a = json['a'], e = json['e'], r = json['r'];
    if (a is! String || e is! String || r is! String) return null;
    final when = DateTime.tryParse(e);
    return when == null ? null : ApiTokens(access: a, accessExpires: when, refresh: r, userId: json['u'] as String?);
  }
}

/// Keeps who is signed in: the tokens, in the keychain or keystore, and whether a second step is still to be given.
/// Everything else the app asks of the server is asked with the access token.
class ApiSession {
  ApiSession(this._store);

  static const _key = 'docsbuddy.api.session';

  final SecureStore _store;
  final _changes = StreamController<bool>.broadcast();

  ApiTokens? _tokens;

  /// Set between giving a right password and giving the second step: there are no tokens yet.
  String? _pendingSecondStep;

  Future<void> load() async {
    final text = await _store.read(_key);
    if (text == null) return;
    try {
      _tokens = ApiTokens.fromJson(jsonDecode(text));
    } catch (_) {
      await _store.delete(_key);
    }
  }

  ApiTokens? get tokens => _tokens;

  String? get userId => _tokens?.userId;

  String? get pendingSecondStep => _pendingSecondStep;

  /// Signed in, or waiting only for the second step.
  bool get signedIn => _tokens != null || _pendingSecondStep != null;

  Stream<bool> get changes => _changes.stream;

  Future<void> save(ApiTokens tokens) async {
    final before = signedIn;
    _tokens = tokens;
    _pendingSecondStep = null;
    await _store.write(_key, jsonEncode(tokens.toJson()));
    if (!before) _changes.add(true);
  }

  /// Only the tokens change: the person is still the same.
  Future<void> rotate(ApiTokens tokens) async {
    _tokens = tokens;
    await _store.write(_key, jsonEncode(tokens.toJson()));
  }

  void waitForSecondStep(String flow) {
    final before = signedIn;
    _pendingSecondStep = flow;
    if (!before) _changes.add(true);
  }

  Future<void> clear() async {
    final before = signedIn;
    _tokens = null;
    _pendingSecondStep = null;
    await _store.delete(_key);
    if (before) _changes.add(false);
  }
}
