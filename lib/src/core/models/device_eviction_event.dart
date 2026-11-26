/// Reason why an active device session was evicted from its binding slot.
enum DeviceEvictionReason {
  /// Another physical device replaced this device in the same platform slot.
  replacedByAnotherDevice,

  /// The binding slot was cleared or deleted remotely (e.g. by an admin).
  unboundByAdmin,
}

/// Event emitted when the currently running device loses its active binding.
///
/// Emitted by `DeviceRestrictionCoordinator.watchDeviceEviction` whenever the
/// remote record in Firestore or Supabase indicates that this device is no
/// longer the authorized holder of its slot.
class DeviceEvictionEvent {
  /// User identifier associated with the revoked binding.
  final String userId;

  /// Platform slot that was revoked (e.g. `android_release`, `desktop`).
  final String platform;

  /// Hardware device ID of the current running device.
  final String currentDeviceId;

  /// New device ID now holding the slot, or `null` if the slot was cleared.
  final String? activeDeviceId;

  /// Why the eviction was triggered.
  final DeviceEvictionReason reason;

  /// Timestamp when the eviction was detected locally.
  final DateTime detectedAt;

  /// Creates a [DeviceEvictionEvent].
  const DeviceEvictionEvent({
    required this.userId,
    required this.platform,
    required this.currentDeviceId,
    this.activeDeviceId,
    required this.reason,
    required this.detectedAt,
  });

  @override
  String toString() {
    return 'DeviceEvictionEvent(userId: $userId, platform: $platform, '
        'reason: ${reason.name}, currentDeviceId: $currentDeviceId, '
        'activeDeviceId: $activeDeviceId, detectedAt: $detectedAt)';
  }
}
