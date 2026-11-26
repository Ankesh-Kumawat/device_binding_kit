import '../models/device_binding.dart';
import '../models/user_info.dart';

/// Backend-agnostic contract for persisting and observing device bindings.
///
/// Implemented out of the box by `FirestoreDeviceRepository` (Firebase) and
/// `SupabaseDeviceRepository` (Supabase). Custom backends can implement this
/// interface directly and pass it to `DeviceRestrictionCoordinator`.
abstract class DeviceRepository {
  /// Creates a [DeviceRepository].
  const DeviceRepository();

  /// Returns the current [DeviceBinding] for [userId] on [platform] slot
  /// (e.g. `"android_debug"`, `"android_release"`, or `"desktop"`), or `null`
  /// if unbound.
  Future<DeviceBinding?> getBinding(String userId, String platform);

  /// Emits realtime updates for the [DeviceBinding] of [userId] on [platform].
  ///
  /// Emits `null` when the user document/row does not exist or when [platform]
  /// is empty/unbound. Used to detect admin unbinds and cross-device
  /// replacements while a session is running.
  Stream<DeviceBinding?> watchBinding(String userId, String platform);

  /// Persists a new [binding] for [userId], optionally merging [userInfo].
  Future<void> createBinding(
    String userId,
    DeviceBinding binding, {
    DeviceAuthUserInfo? userInfo,
  });

  /// Updates `lastActive` for [platform] and refreshes [userInfo] if supplied.
  Future<void> updateActivity(
    String userId,
    String platform, {
    DeviceAuthUserInfo? userInfo,
  });

  /// Clears the bound device in [platform] slot for [userId].
  ///
  /// Active listeners observing [watchBinding] will receive `null`, enabling
  /// immediate single-device eviction on old sessions.
  Future<void> unbindDevice(String userId, String platform);

  /// Finds user IDs whose [platform] slot currently holds [deviceId].
  Future<List<String>> findUsersByDevice(String deviceId, String platform);

  /// Finds user IDs holding [deviceId] across all slots of [basePlatform]
  /// (e.g. `android_debug`, `android_release`, and legacy `android`).
  Future<List<String>> findUsersByDeviceAnySlot(
    String deviceId,
    String basePlatform,
  );

  /// Initializes the device record for [userId] with empty slots.
  Future<void> initializeDeviceDocument(
    String userId, {
    DeviceAuthUserInfo? userInfo,
  });

  /// Updates top-level user metadata for [userId] without modifying slots.
  Future<void> updateUserInfo(String userId, DeviceAuthUserInfo userInfo);
}
