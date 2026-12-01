import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase/supabase.dart';

import '../core/models/build_mode.dart';
import '../core/models/device_binding.dart';
import '../core/models/user_info.dart';
import '../core/repositories/device_repository.dart';

/// Supabase PostgreSQL implementation of [DeviceRepository].
///
/// Works with either your app's primary `SupabaseClient` or a dedicated
/// [SupabaseClient] pointed at a separate device-binding Supabase project.
///
/// Expects a table (default `user_devices`) with columns:
/// - `user_id` (`text`, primary key)
/// - `user_name` (`text`, nullable)
/// - `email` (`text`, nullable)
/// - `android_debug` (`jsonb`)
/// - `android_release` (`jsonb`)
/// - `desktop` (`jsonb`)
/// - `custom_fields` (`jsonb`)
/// - `created_at` (`timestamptz`)
/// - `last_seen_at` (`timestamptz`)
class SupabaseDeviceRepository implements DeviceRepository {
  /// Supabase client used to query and stream device binding records.
  final SupabaseClient client;

  /// Table name storing per-user device binding slots.
  final String tableName;

  /// Creates a [SupabaseDeviceRepository].
  SupabaseDeviceRepository({
    required this.client,
    this.tableName = 'user_devices',
  });

  static Map<String, dynamic> _emptySlotPayload(String slot) {
    return {
      'deviceId': null,
      if (slot == 'android_debug') 'buildMode': 'debug',
      if (slot == 'android_release') 'buildMode': 'release',
      'boundAt': null,
      'lastActive': null,
    };
  }

  DeviceBinding? _parseSlot(dynamic slotRaw, String platform) {
    if (slotRaw is! Map) return null;
    final data = Map<String, dynamic>.from(slotRaw);
    final deviceId = (data['deviceId'] as String?)?.trim();
    if (deviceId == null || deviceId.isEmpty) return null;

    BuildMode? buildMode;
    final buildModeStr = data['buildMode'] as String?;
    if (buildModeStr != null && buildModeStr.isNotEmpty) {
      buildMode = BuildMode.values.firstWhere(
        (e) => e.name == buildModeStr,
        orElse: () => BuildMode.release,
      );
    }

    return DeviceBinding(
      deviceId: deviceId,
      platform: platform,
      boundAt: _parseTimestamp(data['boundAt']) ?? DateTime.now(),
      lastActive: _parseTimestamp(data['lastActive']) ?? DateTime.now(),
      isPermanent: data['isPermanent'] as bool? ?? true,
      buildMode: buildMode,
    );
  }

  static DateTime? _parseTimestamp(dynamic raw) {
    if (raw is DateTime) return raw;
    if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
    return null;
  }

  Map<String, dynamic> _buildUserMetadataColumns(DeviceAuthUserInfo? userInfo) {
    if (userInfo == null) return const {};
    return {
      if (userInfo.userName != null) 'user_name': userInfo.userName,
      if (userInfo.email != null) 'email': userInfo.email,
      if (userInfo.customFields.isNotEmpty)
        'custom_fields': userInfo.customFields,
    };
  }

  @override
  Future<DeviceBinding?> getBinding(String userId, String platform) async {
    try {
      final row = await client
          .from(tableName)
          .select()
          .eq('user_id', userId)
          .maybeSingle();

      if (row == null) return null;
      return _parseSlot(row[platform], platform);
    } catch (e) {
      debugPrint('Error getting Supabase device binding: $e');
      return null;
    }
  }

  @override
  Stream<DeviceBinding?> watchBinding(String userId, String platform) {
    late final StreamController<DeviceBinding?> controller;
    StreamSubscription<DeviceBinding?>? sub;
    Timer? retryTimer;
    var cancelled = false;
    var backoffSeconds = 5;

    void subscribe() {
      if (cancelled) return;
      sub?.cancel();
      sub = client
          .from(tableName)
          .stream(primaryKey: const ['user_id'])
          .eq('user_id', userId)
          .map((rows) {
            if (rows.isEmpty) return null;
            return _parseSlot(rows.first[platform], platform);
          })
          .listen(
            (binding) {
              backoffSeconds = 5;
              if (!controller.isClosed) {
                controller.add(binding);
              }
            },
            onError: (Object error, StackTrace stackTrace) {
              if (cancelled) return;
              debugPrint(
                '⚠️ [SupabaseDeviceRepository] Realtime stream error ($error), '
                'retrying in ${backoffSeconds}s...',
              );
              sub?.cancel();
              sub = null;
              retryTimer?.cancel();
              retryTimer = Timer(Duration(seconds: backoffSeconds), subscribe);
              backoffSeconds = (backoffSeconds * 2).clamp(5, 60);
            },
            cancelOnError: false,
          );
    }

    controller = StreamController<DeviceBinding?>(
      onListen: subscribe,
      onCancel: () async {
        cancelled = true;
        retryTimer?.cancel();
        retryTimer = null;
        await sub?.cancel();
        sub = null;
      },
    );

    return controller.stream;
  }

  @override
  Future<void> createBinding(
    String userId,
    DeviceBinding binding, {
    DeviceAuthUserInfo? userInfo,
  }) async {
    try {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final slotMap = binding.toJsonMap();
      final metadataCols = _buildUserMetadataColumns(userInfo);

      final existing = await client
          .from(tableName)
          .select('user_id')
          .eq('user_id', userId)
          .maybeSingle();

      if (existing != null) {
        await client
            .from(tableName)
            .update({
              binding.platform: slotMap,
              'last_seen_at': nowIso,
              ...metadataCols,
            })
            .eq('user_id', userId);
      } else {
        await client.from(tableName).upsert({
          'user_id': userId,
          'android_debug': _emptySlotPayload('android_debug'),
          'android_release': _emptySlotPayload('android_release'),
          'desktop': _emptySlotPayload('desktop'),
          binding.platform: slotMap,
          'created_at': nowIso,
          'last_seen_at': nowIso,
          ...metadataCols,
        });
      }
    } catch (e) {
      debugPrint('Error creating Supabase device binding: $e');
      rethrow;
    }
  }

  @override
  Future<void> updateActivity(
    String userId,
    String platform, {
    DeviceAuthUserInfo? userInfo,
  }) async {
    try {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final existing = await client
          .from(tableName)
          .select(platform)
          .eq('user_id', userId)
          .maybeSingle();

      final currentSlot = existing?[platform] is Map
          ? Map<String, dynamic>.from(existing![platform] as Map)
          : <String, dynamic>{};

      currentSlot['lastActive'] = nowIso;

      await client
          .from(tableName)
          .update({
            platform: currentSlot,
            'last_seen_at': nowIso,
            ..._buildUserMetadataColumns(userInfo),
          })
          .eq('user_id', userId);
    } catch (e) {
      debugPrint('Error updating Supabase device activity: $e');
      rethrow;
    }
  }

  @override
  Future<void> unbindDevice(String userId, String platform) async {
    try {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      await client
          .from(tableName)
          .update({
            platform: _emptySlotPayload(platform),
            'last_seen_at': nowIso,
          })
          .eq('user_id', userId);
    } catch (e) {
      debugPrint('Error unbinding Supabase device slot: $e');
      rethrow;
    }
  }

  @override
  Future<List<String>> findUsersByDevice(
    String deviceId,
    String platform,
  ) async {
    try {
      final rows = await client
          .from(tableName)
          .select('user_id')
          .contains(platform, {'deviceId': deviceId})
          .limit(1);

      return rows
          .map((row) => row['user_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('Error finding users by device in Supabase: $e');
      return [];
    }
  }

  @override
  Future<List<String>> findUsersByDeviceAnySlot(
    String deviceId,
    String basePlatform,
  ) async {
    try {
      final slots = <String>[
        if (basePlatform == 'android') ...[
          'android_debug',
          'android_release',
        ] else
          basePlatform,
      ];

      for (final slot in slots) {
        final users = await findUsersByDevice(deviceId, slot);
        if (users.isNotEmpty) return users;
      }

      return [];
    } catch (e) {
      debugPrint('Error finding users by device (any slot) in Supabase: $e');
      return [];
    }
  }

  @override
  Future<void> initializeDeviceDocument(
    String userId, {
    DeviceAuthUserInfo? userInfo,
  }) async {
    try {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      await client.from(tableName).upsert({
        'user_id': userId,
        'android_debug': _emptySlotPayload('android_debug'),
        'android_release': _emptySlotPayload('android_release'),
        'desktop': _emptySlotPayload('desktop'),
        'created_at': nowIso,
        'last_seen_at': nowIso,
        ..._buildUserMetadataColumns(userInfo),
      });
    } catch (e) {
      debugPrint('Error initializing Supabase device record: $e');
      rethrow;
    }
  }

  @override
  Future<void> updateUserInfo(
    String userId,
    DeviceAuthUserInfo userInfo,
  ) async {
    try {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      await client.from(tableName).upsert({
        'user_id': userId,
        'last_seen_at': nowIso,
        ..._buildUserMetadataColumns(userInfo),
      });
    } catch (e) {
      debugPrint('Error updating Supabase user info: $e');
      rethrow;
    }
  }
}
