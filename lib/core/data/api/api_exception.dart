import '../../error/app_failure.dart';

/// What the server answered when it refused a request: the status, the stable [code] and the words it wrote.
class ApiException implements Exception {
  const ApiException(this.status, this.code, this.message, {this.fields = const {}});

  final int status;
  final String code;
  final String message;

  /// Inputs by name, each with what is wrong with it.
  final Map<String, String> fields;

  @override
  String toString() => 'ApiException($status $code: $message)';
}

/// The single translation from what the server answered to an [AppFailure]. The server's `code` is stable, so it
/// chooses the localised message; one the app does not know passes through as the server wrote it.
AppFailure translateApiError(Object e) {
  switch (e) {
    case AppFailure():
      return e;
    case ApiException():
      return _fromServer(e);
  }
  return isNetworkError(e) ? const NetworkFailure() : UnknownFailure(e);
}

AppFailure _fromServer(ApiException e) {
  final text = e.fields.values.isNotEmpty ? e.fields.values.first : e.message;
  switch (e.code) {
    case 'unauthorized':
      return AuthFailure(e.message, reason: FailureReason.notSignedIn);
    case 'invalid_credentials':
      return AuthFailure(e.message, reason: FailureReason.invalidCredentials);
    case 'email_unverified':
      return AuthFailure(e.message, reason: FailureReason.emailNotConfirmed);
    case 'rate_limited':
      return ServerFailure(e.message, reason: FailureReason.rateLimited);
    case 'invalid_code':
      return AuthFailure(text, reason: FailureReason.codeInvalid);
    case 'reauthentication_required':
      return AuthFailure(e.message, reason: FailureReason.invalidCredentials);
    case 'validation_failed':
      if (e.fields.containsKey('password') || e.fields.containsKey('newPassword')) {
        return ValidationFailure(text, reason: FailureReason.weakPassword);
      }
      if (e.fields.containsKey('currentPassword')) {
        return ValidationFailure(text, reason: FailureReason.currentPasswordIncorrect);
      }
      return ValidationFailure(text);
  }
  if (e.status == 401) return AuthFailure(e.message, reason: FailureReason.notSignedIn);
  if (e.status == 403 && e.code == 'forbidden') return ServerFailure(e.message);
  if (e.status == 422) return ValidationFailure(text);
  if (e.status == 429) return ServerFailure(e.message, reason: FailureReason.rateLimited);
  if (e.status >= 500) return ServerFailure(e.message);
  return ServerFailure(e.message);
}

/// Heuristic for socket/DNS/HTTP-client failures, which surface as several unrelated exception types by platform.
bool isNetworkError(Object e) {
  final s = e.toString();
  return s.contains('SocketException') ||
      s.contains('Failed host lookup') ||
      s.contains('ClientException') ||
      s.contains('Connection') ||
      s.contains('TimeoutException') ||
      s.contains('HandshakeException');
}

/// Runs a call and translates anything it throws into an [AppFailure], so nothing transport-specific leaks past the
/// data layer.
Future<T> guardApi<T>(Future<T> Function() run) async {
  try {
    return await run();
  } on AppFailure {
    rethrow;
  } catch (e) {
    throw translateApiError(e);
  }
}
