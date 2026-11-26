/// Outcome of evaluating a binding or login check against policy.
class ValidationResult {
  /// Whether the operation passed validation.
  final bool isValid;

  /// Description of why validation failed, or `null` when valid.
  final String? errorMessage;

  /// Categorized validation status.
  final ValidationResultType type;

  /// Creates a [ValidationResult].
  const ValidationResult({
    required this.isValid,
    this.errorMessage,
    required this.type,
  });

  /// Creates a passing [ValidationResult].
  factory ValidationResult.valid() {
    return const ValidationResult(
      isValid: true,
      type: ValidationResultType.valid,
    );
  }

  /// Creates a failing [ValidationResult].
  factory ValidationResult.invalid({
    required String errorMessage,
    required ValidationResultType type,
  }) {
    return ValidationResult(
      isValid: false,
      errorMessage: errorMessage,
      type: type,
    );
  }

  @override
  String toString() {
    return 'ValidationResult(isValid: $isValid, errorMessage: $errorMessage, type: $type)';
  }
}

/// Categories of outcomes returned by `DeviceBindingValidator`.
enum ValidationResultType {
  /// Operation is permitted.
  valid,

  /// Slot is already occupied by another device.
  deviceAlreadyBound,

  /// Login device does not match the bound device.
  deviceMismatch,

  /// Slot has no binding yet and should be bound now.
  firstTimeBinding,

  /// Expected device record could not be found.
  deviceNotFound,
}
