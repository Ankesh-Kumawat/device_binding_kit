import 'dart:io';

import 'package:android_id/android_id.dart';
import 'package:device_info_plus/device_info_plus.dart';

import '../core/exceptions/device_restriction_exceptions.dart';
import '../core/models/build_mode.dart';
import '../core/models/device_metadata.dart';
import 'device_id_provider.dart';

/// Retrieves the Android hardware device ID using `android_id` (SSAID).
///
/// The SSAID (`Settings.Secure.ANDROID_ID`) differs per app signing key on
/// Android 8+, so debug and release builds receive separate slot names
/// (`android_debug` and `android_release`) to avoid forcing re-login when
/// switching build flavors.
///
/// Throws [PlatformNotSupportedException] on non-Android platforms and
/// [DeviceIdNotFoundException] when the SSAID cannot be read.
class AndroidDeviceIdProvider implements DeviceIdProvider {
  final DeviceInfoPlugin _deviceInfo;

  /// Creates an [AndroidDeviceIdProvider].
  AndroidDeviceIdProvider({DeviceInfoPlugin? deviceInfo})
    : _deviceInfo = deviceInfo ?? DeviceInfoPlugin();

  @override
  Future<String> getDeviceId() async {
    if (!Platform.isAndroid) {
      throw const PlatformNotSupportedException(
        platform: 'android',
        message: 'This provider only works on Android platform',
      );
    }

    try {
      await _deviceInfo.androidInfo;
      const androidIdPlugin = AndroidId();
      final deviceId = await androidIdPlugin.getId();

      if (deviceId == null || deviceId.isEmpty) {
        throw const DeviceIdNotFoundException(
          message: 'Failed to get Android secure device ID (SSAID)',
        );
      }

      return deviceId;
    } catch (e) {
      if (e is DeviceIdNotFoundException) rethrow;
      throw DeviceIdNotFoundException(
        message: 'Failed to retrieve Android device information: $e',
      );
    }
  }

  @override
  String getPlatformName() {
    return 'android_${BuildModeDetector.current().slotName}';
  }

  @override
  Future<DeviceMetadata> getMetadata() async {
    final androidInfo = await _deviceInfo.androidInfo;
    return DeviceMetadata(
      brand: androidInfo.brand,
      model: androidInfo.model,
      osVersion: androidInfo.version.release,
      additional: {
        'manufacturer': androidInfo.manufacturer,
        'sdkInt': androidInfo.version.sdkInt,
        'buildSlot': getPlatformName(),
      },
    );
  }
}
