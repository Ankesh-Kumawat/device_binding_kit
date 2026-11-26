import 'build_mode.dart';

/// Represents a physical device bound to a user account slot.
class DeviceBinding {
  /// Hardware identifier of the bound device (SSAID on Android, machine ID on Windows).
  final String deviceId;

  /// Backend slot key for this binding.
  ///
  /// Android builds use `"android_debug"` or `"android_release"`.
  /// Windows Desktop uses `"desktop"`.
  final String platform;

  /// Timestamp when the device was initially bound.
  final DateTime boundAt;

  /// Timestamp of the device's most recent activity.
  final DateTime lastActive;

  /// Whether the binding is intended to remain locked to this device.
  final bool isPermanent;

  /// Build mode that created this binding, or `null` on non-Android platforms.
  final BuildMode? buildMode;

  /// Creates a [DeviceBinding].
  const DeviceBinding({
    required this.deviceId,
    required this.platform,
    required this.boundAt,
    required this.lastActive,
    this.isPermanent = true,
    this.buildMode,
  });

  /// Restores a [DeviceBinding] from a serialized map (JSON or backend snapshot).
  factory DeviceBinding.fromMap(Map<String, dynamic> map) {
    BuildMode? buildMode;
    final buildModeStr = map['buildMode'] as String?;
    if (buildModeStr != null && buildModeStr.isNotEmpty) {
      buildMode = BuildMode.values.firstWhere(
        (e) => e.name == buildModeStr,
        orElse: () => BuildMode.release,
      );
    }

    return DeviceBinding(
      deviceId: (map['deviceId'] as String?) ?? '',
      platform: (map['platform'] as String?) ?? '',
      boundAt: _parseDateTime(map['boundAt']) ?? DateTime.now(),
      lastActive: _parseDateTime(map['lastActive']) ?? DateTime.now(),
      isPermanent: map['isPermanent'] as bool? ?? true,
      buildMode: buildMode,
    );
  }

  /// Parses [DateTime], ISO-8601 [String], or epoch millisecond [int] values.
  static DateTime? _parseDateTime(dynamic raw) {
    if (raw is DateTime) return raw;
    if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    return null;
  }

  /// Serializes this binding into a Dart map preserving [DateTime] instances.
  Map<String, dynamic> toMap() {
    return {
      'deviceId': deviceId,
      'platform': platform,
      'boundAt': boundAt,
      'lastActive': lastActive,
      'isPermanent': isPermanent,
      if (buildMode != null) 'buildMode': buildMode!.name,
    };
  }

  /// Serializes this binding into JSON-safe values with ISO-8601 timestamps
  /// suitable for Postgres JSONB / REST storage.
  Map<String, dynamic> toJsonMap() {
    return {
      'deviceId': deviceId,
      'buildMode': buildMode?.name,
      'boundAt': boundAt.toUtc().toIso8601String(),
      'lastActive': lastActive.toUtc().toIso8601String(),
      'isPermanent': isPermanent,
    };
  }

  /// Returns a copy of this binding with the given fields overridden.
  DeviceBinding copyWith({
    String? deviceId,
    String? platform,
    DateTime? boundAt,
    DateTime? lastActive,
    bool? isPermanent,
    BuildMode? buildMode,
  }) {
    return DeviceBinding(
      deviceId: deviceId ?? this.deviceId,
      platform: platform ?? this.platform,
      boundAt: boundAt ?? this.boundAt,
      lastActive: lastActive ?? this.lastActive,
      isPermanent: isPermanent ?? this.isPermanent,
      buildMode: buildMode ?? this.buildMode,
    );
  }

  @override
  String toString() {
    return 'DeviceBinding(deviceId: $deviceId, platform: $platform, '
        'boundAt: $boundAt, lastActive: $lastActive, '
        'isPermanent: $isPermanent, buildMode: $buildMode)';
  }
}
