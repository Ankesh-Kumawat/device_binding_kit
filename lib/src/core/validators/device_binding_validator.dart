import '../models/device_binding.dart';
import '../models/validation_result.dart';
import '../policies/device_binding_policy.dart';

/// Validates device binding and login checks against a [DeviceBindingPolicy].
class DeviceBindingValidator {
  /// Policy evaluated by this validator.
  final DeviceBindingPolicy policy;

  /// Creates a [DeviceBindingValidator].
  const DeviceBindingValidator({required this.policy});

  /// Validates whether [newDeviceId] can claim [platform].
  ValidationResult validateBinding({
    required DeviceBinding? existingBinding,
    required String newDeviceId,
    required String platform,
  }) {
    if (!policy.canBind(existingBinding, newDeviceId)) {
      return ValidationResult.invalid(
        errorMessage:
            'Device Already Bound!\n\n'
            'This account is permanently bound to another $platform device.\n'
            'Device binding cannot be changed.',
        type: ValidationResultType.deviceAlreadyBound,
      );
    }

    return ValidationResult.valid();
  }

  /// Validates whether [currentDeviceId] is allowed to log in on [platform].
  ValidationResult validateLogin({
    required DeviceBinding? existingBinding,
    required String currentDeviceId,
    required String platform,
  }) {
    if (!policy.canLogin(existingBinding, currentDeviceId)) {
      return ValidationResult.invalid(
        errorMessage:
            'Device Not Matched!\n\n'
            'This account is bound to another $platform device.\n'
            'You cannot log in from a different device.',
        type: ValidationResultType.deviceMismatch,
      );
    }

    if (existingBinding == null || existingBinding.deviceId.trim().isEmpty) {
      return ValidationResult.invalid(
        errorMessage: 'First-time binding required',
        type: ValidationResultType.firstTimeBinding,
      );
    }

    return ValidationResult.valid();
  }
}
