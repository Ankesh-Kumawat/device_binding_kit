import '../models/device_binding.dart';

/// Policy rules governing when a device can be bound or used for login.
class DeviceBindingPolicy {
  /// Creates a [DeviceBindingPolicy].
  const DeviceBindingPolicy();

  /// Returns `true` only when no device is currently bound to the slot.
  bool canBind(DeviceBinding? existingBinding, String newDeviceId) {
    if (existingBinding == null) {
      return true;
    }

    if (existingBinding.deviceId.trim().isEmpty) {
      return true;
    }

    return false;
  }

  /// Returns `true` when no device is bound yet or [currentDeviceId] matches
  /// the existing bound device ID.
  bool canLogin(DeviceBinding? existingBinding, String currentDeviceId) {
    if (existingBinding == null) {
      return true;
    }

    if (existingBinding.deviceId.trim().isEmpty) {
      return true;
    }

    return existingBinding.deviceId.trim() == currentDeviceId.trim();
  }

  /// Returns whether [binding] is marked permanent.
  bool isPermanentBinding(DeviceBinding binding) {
    return binding.isPermanent;
  }

  /// Returns whether client-side automatic device replacement is permitted.
  bool canReplaceDevice(DeviceBinding existingBinding) {
    return false;
  }
}
