import '../json.dart';
import 'api_client.dart';

/// Which family the app is working in. Everything of a family is asked of the server under its id; this finds it once
/// (the one the server says is active, else the first, else a new "My Home") and forgets it when the person changes.
class ApiFamily {
  ApiFamily(this._client);

  final ApiClient _client;
  Future<String>? _id;

  /// The family's id; made if the person has none.
  Future<String> id() => _id ??= _find();

  /// Forget it: another person signed in, or the family changed.
  void reset() => _id = null;

  /// Choose the family to work in.
  void use(String teamId) => _id = Future.value(teamId);

  Future<String> _find() async {
    final me = (await _client.get('/api/v1/auth/me')) as Json;
    final active = me['activeTeamId'] as String?;
    if (active != null) return active;
    final teams = (me['teams'] as List?)?.cast<Json>() ?? const [];
    if (teams.isNotEmpty) return teams.first['id'] as String;
    final made = (await _client.post('/api/v1/docsbuddy/home')) as Json;
    final id = made['teamId'] as String?;
    if (id != null) return id;
    // Someone made one at once: ask again.
    final again = (await _client.get('/api/v1/auth/me')) as Json;
    return (again['activeTeamId'] as String?) ?? ((again['teams'] as List).cast<Json>().first['id'] as String);
  }

  /// A path of the family's own.
  Future<String> path(String rest) async => '/api/v1/teams/${await id()}/docsbuddy$rest';
}
