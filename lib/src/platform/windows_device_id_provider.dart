import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';

import '../core/exceptions/device_restriction_exceptions.dart';
import '../core/models/device_metadata.dart';
import 'device_id_provider.dart';

/// Retrieves the Windows hardware machine identifier via `device_info_plus`.
///
/// Throws [PlatformNotSupportedException] on non-Windows platforms and
/// [DeviceIdNotFoundException] when the device ID cannot be read.
class WindowsDeviceIdProvider implements DeviceIdProvider {
  final DeviceInfoPlugin _deviceInfo;

  /// Creates a [WindowsDeviceIdProvider].
  WindowsDeviceIdProvider({DeviceInfoPlugin? deviceInfo})
    : _deviceInfo = deviceInfo ?? DeviceInfoPlugin();

  @override
  Future<String> getDeviceId() async {
    if (!Platform.isWindows) {
      throw const PlatformNotSupportedException(
        platform: 'windows',
        message: 'This provider only works on Windows platform',
      );
    }

    try {
      final windowsInfo = await _deviceInfo.windowsInfo;
      final deviceId = windowsInfo.deviceId;

      if (deviceId.isEmpty) {
        throw const DeviceIdNotFoundException(
          message: 'Failed to get Windows device ID',
        );
      }

      return deviceId;
    } catch (e) {
      if (e is DeviceIdNotFoundException) rethrow;
      throw DeviceIdNotFoundException(
        message: 'Failed to retrieve Windows device information: $e',
      );
    }
  }

  @override
  String getPlatformName() {
    return 'desktop';
  }

  @override
  Future<DeviceMetadata> getMetadata() async {
    final windowsInfo = await _deviceInfo.windowsInfo;
    return DeviceMetadata(
      brand: 'Windows',
      model: windowsInfo.computerName,
      osVersion: windowsInfo.buildNumber.toString(),
      additional: {
        'computerName': windowsInfo.computerName,
        'numberOfCores': windowsInfo.numberOfCores,
        'systemMemoryInMegabytes': windowsInfo.systemMemoryInMegabytes,
      },
    );
  }
}
