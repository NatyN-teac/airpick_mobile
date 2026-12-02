/// Error thrown by [ApiClient] for a failed request. Carries the backend's
/// `errors.errorCode` and `errors.details` so callers can branch on the code
/// instead of the human-readable message (which can change).
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final String? errorCode;
  final Map<String, dynamic>? details;

  const ApiException(
    this.message, {
    this.statusCode,
    this.errorCode,
    this.details,
  });

  /// `403 BIZ_021 VERIFICATION_REQUIRED`: an unverified user tried to engage
  /// (send/accept a proposal, create/accept a match, post an offer or request,
  /// send a chat message).
  static const verificationRequiredCode = 'BIZ_021';

  bool get isVerificationRequired => errorCode == verificationRequiredCode;

  /// Reads the error code from an `ApiResponseDto` error body. The backend
  /// sends `errors.errorCode`; the `error.code` shape some guides show is read
  /// too so either one works.
  static String? errorCodeFrom(Object? body) {
    if (body is! Map) return null;
    for (final key in const ['errors', 'error']) {
      final errors = body[key];
      if (errors is! Map) continue;
      for (final field in const ['errorCode', 'code']) {
        final code = errors[field];
        if (code is String && code.isNotEmpty) return code;
      }
    }
    return null;
  }

  /// Reads `errors.details` from an `ApiResponseDto` error body.
  static Map<String, dynamic>? detailsFrom(Object? body) {
    if (body is! Map) return null;
    final errors = body['errors'];
    if (errors is! Map) return null;
    final details = errors['details'];
    return details is Map ? Map<String, dynamic>.from(details) : null;
  }

  // Same text as a plain `Exception(message)` so existing
  // `toString().replaceFirst('Exception: ', '')` call sites keep working.
  @override
  String toString() => 'Exception: $message';
}

/// True when [error] is the server's `BIZ_021` verification wall. The app-wide
/// verification sheet is already shown for it (see [AppSession]), so callers
/// skip their own error toast.
bool isVerificationRequiredError(Object? error) =>
    error is ApiException && error.isVerificationRequired;
