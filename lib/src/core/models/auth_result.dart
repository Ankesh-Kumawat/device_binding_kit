/// Represents the outcome of an authentication operation paired with device checks.
class AuthResult {
  /// Whether authentication and device checks succeeded.
  final bool success;

  /// Authenticated user identifier when [success] is `true`.
  final String? userId;

  /// Optional human-readable status or error message.
  final String? message;

  /// Categorized outcome type.
  final AuthResultType type;

  /// Creates an [AuthResult].
  const AuthResult({
    required this.success,
    this.userId,
    this.message,
    required this.type,
  });

  /// Creates a successful [AuthResult] for [userId].
  factory AuthResult.success({required String userId}) {
    return AuthResult(
      success: true,
      userId: userId,
      type: AuthResultType.success,
    );
  }

  /// Creates a failed [AuthResult] with [message] and [type].
  factory AuthResult.failure({
    required String message,
    required AuthResultType type,
  }) {
    return AuthResult(success: false, message: message, type: type);
  }

  @override
  String toString() {
    return 'AuthResult(success: $success, userId: $userId, message: $message, type: $type)';
  }
}

/// Categories of outcomes represented by [AuthResult].
enum AuthResultType {
  /// Authentication and device verification succeeded.
  success,

  /// Current device is already bound to a different account.
  deviceAlreadyBound,

  /// Account is bound to another device for this slot.
  deviceMismatch,

  /// Supplied login credentials were invalid.
  invalidCredentials,

  /// A network communication failure prevented verification.
  networkError,

  /// An unexpected error occurred.
  unknownError,
}
