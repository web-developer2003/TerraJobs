/// Typed failures surfaced by [ApiClient]. UI code switches on the subtype
/// to choose the right presentation (retry banner, field errors, logout...).
///
/// The class is sealed: every concrete failure type lives in this file, so
/// `switch (e)` over an ApiException is exhaustively checked.
sealed class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  /// Human-readable summary (server-provided detail when available).
  final String message;

  /// HTTP status code, when the failure came from an HTTP response.
  final int? statusCode;

  @override
  String toString() => '$runtimeType: $message (HTTP ${statusCode ?? '-'})';
}

/// Could not reach the server at all (DNS, refused, airplane mode...).
class NetworkException extends ApiException {
  const NetworkException(super.message, {super.statusCode});
}

/// The request was sent but no response arrived within the deadline.
class ApiTimeoutException extends ApiException {
  const ApiTimeoutException(super.message, {super.statusCode});
}

/// 5xx response, or an error body that was not valid JSON.
class ServerException extends ApiException {
  const ServerException(super.message, {super.statusCode});
}

/// DRF 400 with a per-field error map, e.g. {"phone": ["required"]}.
class ValidationException extends ApiException {
  const ValidationException(super.message,
      {required this.fieldErrors, super.statusCode});

  final Map<String, List<String>> fieldErrors;
}

/// The session is dead: the access token was rejected and the refresh
/// token could not mint a new one.
class AuthException extends ApiException {
  const AuthException(super.message, {super.statusCode});
}

/// Any other 4xx client error carrying a DRF {"detail": ...} message
/// (403 permission denied, 404 not found, 409 conflict, ...).
class ApiRequestException extends ApiException {
  const ApiRequestException(super.message, {super.statusCode});
}
