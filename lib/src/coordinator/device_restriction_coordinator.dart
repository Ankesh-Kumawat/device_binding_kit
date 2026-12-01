import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/exceptions/device_restriction_exceptions.dart';
import '../core/models/build_mode.dart';
import '../core/models/device_binding.dart';
import '../core/models/device_eviction_event.dart';
import '../core/models/device_metadata.dart';
import '../core/models/user_info.dart';
import '../core/models/validation_result.dart';
import '../core/policies/device_binding_policy.dart';
import '../core/repositories/device_repository.dart';
import '../core/validators/device_binding_validator.dart';
import '../platform/device_id_provider.dart';

/// Orchestrates single-device binding verification, signup protection, and
/// realtime session eviction across Firebase Firestore and Supabase backends.
class DeviceRestrictionCoordinator {
  /// Backend repository used to persist and watch device bindings.
  final DeviceRepository deviceRepository;

  /// Platform provider supplying the hardware ID and slot name.
  final DeviceIdProvider deviceIdProvider;

  /// Validator used to evaluate binding and login rules.
  final DeviceBindingValidator validator;

  /// Creates a [DeviceRestrictionCoordinator].
  DeviceRestrictionCoordinator({
    required this.deviceRepository,
    required this.deviceIdProvider,
    DeviceBindingValidator? validator,
  }) : validator =
           validator ??
           const DeviceBindingValidator(policy: DeviceBindingPolicy());

  /// Returns the hardware device identifier for the current device.
  Future<String> getCurrentDeviceId() => deviceIdProvider.getDeviceId();

  /// Returns the platform slot key (for example `"android_release"` or `"desktop"`).
  String getCurrentPlatformSlot() => deviceIdProvider.getPlatformName();

  /// Returns hardware metadata collected from the current device.
  Future<DeviceMetadata> getDeviceMetadata() => deviceIdProvider.getMetadata();

  /// Verifies that the current physical device is not already registered to
  /// another account before creating a new user account.
  ///
  /// Checks all platform slots for the current OS family (for Android:
  /// `android_debug`, `android_release`, and legacy `android`).
  ///
  /// Throws [DeviceAlreadyBoundException] if the device is already bound.
  Future<void> verifyDeviceForSignup() async {
    final deviceId = await deviceIdProvider.getDeviceId();
    final platform = deviceIdProvider.getPlatformName();

    final basePlatform = platform.contains('_')
        ? platform.substring(0, platform.indexOf('_'))
        : platform;

    final boundUsers = await deviceRepository.findUsersByDeviceAnySlot(
      deviceId,
      basePlatform,
    );

    if (boundUsers.isNotEmpty) {
      throw const DeviceAlreadyBoundException(
        boundToEmail: 'another account',
        message:
            'Device Already Registered!\n\n'
            'This device is already linked to another account.\n'
            'Each device can only be used with one account.',
      );
    }
  }

  /// Verifies and binds the current device to [userId].
  ///
  /// - If the platform slot is currently empty, binds this device permanently.
  /// - If the slot already holds a binding, validates that it matches this
  ///   hardware ID and refreshes `lastActive` + optional [userInfo].
  ///
  /// Throws [DeviceMismatchException] if a different device holds this slot.
  Future<void> verifyAndBindDevice(
    String userId, {
    DeviceAuthUserInfo? userInfo,
  }) async {
    final deviceId = await deviceIdProvider.getDeviceId();
    final platform = deviceIdProvider.getPlatformName();
    final buildMode = BuildModeDetector.current();

    final existingBinding = await deviceRepository.getBinding(userId, platform);

    if (existingBinding == null || existingBinding.deviceId.trim().isEmpty) {
      final now = DateTime.now();
      final newBinding = DeviceBinding(
        deviceId: deviceId,
        platform: platform,
        boundAt: now,
        lastActive: now,
        isPermanent: true,
        buildMode: buildMode,
      );

      await deviceRepository.createBinding(
        userId,
        newBinding,
        userInfo: userInfo,
      );
      return;
    }

    final validationResult = validator.validateLogin(
      existingBinding: existingBinding,
      currentDeviceId: deviceId,
      platform: platform,
    );

    if (!validationResult.isValid &&
        validationResult.type == ValidationResultType.deviceMismatch) {
      throw DeviceMismatchException(
        expectedDeviceId: existingBinding.deviceId,
        actualDeviceId: deviceId,
        message: validationResult.errorMessage ?? 'Device mismatch',
      );
    }

    await deviceRepository.updateActivity(userId, platform, userInfo: userInfo);
  }

  /// Initializes the device record in the backend for a newly created [userId].
  Future<void> initializeDeviceDocument(
    String userId, {
    DeviceAuthUserInfo? userInfo,
  }) async {
    await deviceRepository.initializeDeviceDocument(userId, userInfo: userInfo);
  }

  /// Clears the binding in the current platform slot for [userId].
  Future<void> unbindCurrentDevice(String userId) async {
    final platform = deviceIdProvider.getPlatformName();
    await deviceRepository.unbindDevice(userId, platform);
  }

  /// Returns `true` if the current hardware ID matches the remote binding
  /// stored for [userId] on this platform slot.
  Future<bool> isCurrentDeviceBound(String userId) async {
    final deviceId = await deviceIdProvider.getDeviceId();
    final platform = deviceIdProvider.getPlatformName();
    final binding = await deviceRepository.getBinding(userId, platform);
    if (binding == null || binding.deviceId.trim().isEmpty) return false;
    return binding.deviceId.trim() == deviceId.trim();
  }

  /// Watches [userId]'s active binding in real time and emits a
  /// [DeviceEvictionEvent] whenever this running device loses ownership of its
  /// platform slot.
  ///
  /// Emits when:
  /// - Another physical device replaces this device's ID in the same slot
  ///   ([DeviceEvictionReason.replacedByAnotherDevice]).
  /// - When [evictOnUnbind] is `true` (default) and a previously active slot is
  ///   cleared or deleted remotely ([DeviceEvictionReason.unboundByAdmin]).
  Stream<DeviceEvictionEvent> watchDeviceEviction(
    String userId, {
    bool evictOnUnbind = true,
  }) async* {
    final String myDeviceId;
    try {
      myDeviceId = (await deviceIdProvider.getDeviceId()).trim();
    } catch (e) {
      debugPrint('watchDeviceEviction skipped: could not read deviceId ($e)');
      return;
    }

    final mySlot = deviceIdProvider.getPlatformName();
    var hadValidBinding = false;

    try {
      await for (final binding in deviceRepository.watchBinding(
        userId,
        mySlot,
      )) {
        final boundId = binding?.deviceId.trim() ?? '';

        if (boundId.isNotEmpty && boundId == myDeviceId) {
          hadValidBinding = true;
          continue;
        }

        if (boundId.isNotEmpty && boundId != myDeviceId) {
          yield DeviceEvictionEvent(
            userId: userId,
            platform: mySlot,
            currentDeviceId: myDeviceId,
            activeDeviceId: boundId,
            reason: DeviceEvictionReason.replacedByAnotherDevice,
            detectedAt: DateTime.now(),
          );
          return;
        }

        if (evictOnUnbind && hadValidBinding && boundId.isEmpty) {
          yield DeviceEvictionEvent(
            userId: userId,
            platform: mySlot,
            currentDeviceId: myDeviceId,
            activeDeviceId: null,
            reason: DeviceEvictionReason.unboundByAdmin,
            detectedAt: DateTime.now(),
          );
          return;
        }
      }
    } catch (e) {
      debugPrint('watchDeviceEviction stream closed with notice: $e');
    }
  }
}
