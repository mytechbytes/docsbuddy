import '../../../core/data/api/api_client.dart';
import '../../../core/data/api/api_exception.dart';
import '../domain/device_repository.dart';

/// Tells the server where this phone can be reached, so that it can be sent a reminder or told of a change. The server
/// gives a phone to whoever registered it last, and the app forgets it when its person signs out.
class ApiDeviceRepository implements DeviceRepository {
  ApiDeviceRepository(this._client, {this.appVersion});

  final ApiClient _client;
  final String? appVersion;
  String? _token;

  @override
  Future<void> registerPushToken(String token, DevicePlatform platform) => guardApi(() async {
        if (_client.session.tokens == null) return;
        _token = token;
        await _client.post('/api/v1/docsbuddy/devices',
            body: {'token': token, 'platform': platform.name, 'appVersion': appVersion});
      });

  /// Stops pushes to this phone for the person signed in, while they still are.
  Future<void> forget() async {
    final token = _token;
    if (token == null || _client.session.tokens == null) return;
    try {
      await _client.delete('/api/v1/docsbuddy/devices', query: {'token': token});
    } catch (_) {
      // Pushes to a phone that is signed out are dropped by the server when it next answers them.
    }
    _token = null;
  }
}

/// Offline build: nothing to register with.
class FakeDeviceRepository implements DeviceRepository {
  final registered = <String>[];

  @override
  Future<void> registerPushToken(String token, DevicePlatform platform) async => registered.add(token);
}
