import '../core/models/device_metadata.dart';

/// Contract for retrieving a hardware identifier and platform slot name.
abstract class DeviceIdProvider {
  /// Creates a [DeviceIdProvider].
  const DeviceIdProvider();

  /// Returns the unique hardware device identifier for the current platform.
  Future<String> getDeviceId();

  /// Returns the backend slot name for this platform (for example
  /// `"android_debug"`, `"android_release"`, or `"desktop"`).
  String getPlatformName();

  /// Returns descriptive hardware metadata for the current device.
  Future<DeviceMetadata> getMetadata();
}
