/// Base exception for all errors thrown by `device_binding_kit`.
class DeviceRestrictionException implements Exception {
  /// Human-readable description of the restriction failure.
  final String message;

  /// Machine-readable category of the failure.
  final DeviceRestrictionErrorType type;

  /// Creates a [DeviceRestrictionException].
  const DeviceRestrictionException({required this.message, required this.type});

  @override
  String toString() => message;
}

/// Categories of failures that can occur during device restriction checks.
enum DeviceRestrictionErrorType {
  /// Current hardware device is already bound to another account.
  deviceAlreadyBound,

  /// Account is bound to a different hardware device for this platform slot.
  deviceMismatch,

  /// Hardware device identifier could not be obtained from the OS.
  deviceIdNotFound,

  /// Current operating system is not supported by the chosen provider.
  platformNotSupported,

  /// Error reported by the Firebase Firestore backend.
  firestoreError,

  /// Error reported by the Supabase backend.
  supabaseError,

  /// Generic repository persistence or streaming error.
  repositoryError,
}

/// Thrown during signup when the current physical device is already linked
/// to another user account.
class DeviceAlreadyBoundException extends DeviceRestrictionException {
  /// Email or label describing the conflicting owner when available.
  final String boundToEmail;

  /// Creates a [DeviceAlreadyBoundException].
  const DeviceAlreadyBoundException({
    required this.boundToEmail,
    required String message,
  }) : super(
         message: message,
         type: DeviceRestrictionErrorType.deviceAlreadyBound,
       );
}

/// Thrown during login when a different physical device attempts to access an
/// already-bound platform slot.
class DeviceMismatchException extends DeviceRestrictionException {
  /// Hardware ID currently recorded in the backend for this slot.
  final String expectedDeviceId;

  /// Hardware ID of the device attempting to sign in.
  final String actualDeviceId;

  /// Creates a [DeviceMismatchException].
  const DeviceMismatchException({
    required this.expectedDeviceId,
    required this.actualDeviceId,
    required String message,
  }) : super(message: message, type: DeviceRestrictionErrorType.deviceMismatch);
}

/// Thrown when the platform provider cannot read a valid hardware identifier.
class DeviceIdNotFoundException extends DeviceRestrictionException {
  /// Creates a [DeviceIdNotFoundException].
  const DeviceIdNotFoundException({required String message})
    : super(
        message: message,
        type: DeviceRestrictionErrorType.deviceIdNotFound,
      );
}

/// Thrown when a platform-specific provider is called on an unsupported OS.
class PlatformNotSupportedException extends DeviceRestrictionException {
  /// Identifier of the unsupported platform.
  final String platform;

  /// Creates a [PlatformNotSupportedException].
  const PlatformNotSupportedException({
    required this.platform,
    required String message,
  }) : super(
         message: message,
         type: DeviceRestrictionErrorType.platformNotSupported,
       );
}
