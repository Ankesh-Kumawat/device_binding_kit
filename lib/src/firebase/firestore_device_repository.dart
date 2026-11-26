import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../core/models/build_mode.dart';
import '../core/models/device_binding.dart';
import '../core/models/user_info.dart';
import '../core/repositories/device_repository.dart';

/// Firebase Firestore implementation of [DeviceRepository].
///
/// Stores each user's bindings in `user_devices/{userId}` (configurable via
/// [collectionName]) with top-level user metadata and per-platform slot maps:
/// `android_debug`, `android_release`, and `desktop`.
class FirestoreDeviceRepository implements DeviceRepository {
  final FirebaseFirestore? _firestoreOverride;

  /// Name of the Firestore collection storing device binding documents.
  final String collectionName;

  /// Creates a [FirestoreDeviceRepository].
  FirestoreDeviceRepository({
    FirebaseFirestore? firestore,
    this.collectionName = 'user_devices',
  }) : _firestoreOverride = firestore;

  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _userDoc(String userId) =>
      _firestore.collection(collectionName).doc(userId);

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
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
    return null;
  }

  @override
  Future<DeviceBinding?> getBinding(String userId, String platform) async {
    try {
      final doc = await _userDoc(userId).get();
      if (!doc.exists || doc.data() == null) return null;

      final data = doc.data()!;

      // Legacy migration: old "android" slot -> current Android slot.
      if (platform.startsWith('android') && data.containsKey('android')) {
        final legacyRaw = data['android'];
        final legacyData = legacyRaw is Map
            ? Map<String, dynamic>.from(legacyRaw)
            : null;
        final legacyId = legacyData?['deviceId'] as String?;
        if (legacyId != null && legacyId.isNotEmpty) {
          final targetRaw = data[platform];
          final targetData = targetRaw is Map
              ? Map<String, dynamic>.from(targetRaw)
              : null;
          final targetId = targetData?['deviceId'] as String?;
          if (targetId == null || targetId.isEmpty) {
            await _userDoc(userId).set({
              platform: {
                'deviceId': legacyId,
                'buildMode': platform == 'android_release'
                    ? 'release'
                    : 'debug',
                'boundAt': legacyData!['boundAt'],
                'lastActive': FieldValue.serverTimestamp(),
                'isPermanent': legacyData['isPermanent'] ?? true,
                'migratedFromLegacy': true,
              },
            }, SetOptions(merge: true));

            final freshDoc = await _userDoc(userId).get();
            final freshData = freshDoc.data();
            if (freshData == null) return null;
            return _parseSlot(freshData[platform], platform);
          }
        }
      }

      return _parseSlot(data[platform], platform);
    } catch (e) {
      debugPrint('Error getting Firestore device binding: $e');
      return null;
    }
  }

  @override
  Stream<DeviceBinding?> watchBinding(String userId, String platform) {
    return _userDoc(userId).snapshots().map((snapshot) {
      if (!snapshot.exists || snapshot.data() == null) return null;
      return _parseSlot(snapshot.data()![platform], platform);
    });
  }

  @override
  Future<void> createBinding(
    String userId,
    DeviceBinding binding, {
    DeviceAuthUserInfo? userInfo,
  }) async {
    try {
      final Map<String, dynamic> payload = {
        binding.platform: {
          'deviceId': binding.deviceId,
          'buildMode': binding.buildMode?.name,
          'boundAt': FieldValue.serverTimestamp(),
          'lastActive': FieldValue.serverTimestamp(),
          'isPermanent': binding.isPermanent,
        },
        'lastSeenAt': FieldValue.serverTimestamp(),
      };

      if (userInfo != null) {
        payload.addAll(userInfo.toFirestoreMap());
      }

      await _userDoc(userId).set(payload, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error creating Firestore device binding: $e');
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
      final Map<String, dynamic> payload = {
        '$platform.lastActive': FieldValue.serverTimestamp(),
        'lastSeenAt': FieldValue.serverTimestamp(),
      };

      if (userInfo != null) {
        payload.addAll(userInfo.toFirestoreMap());
      }

      await _userDoc(userId).update(payload);
    } catch (e) {
      debugPrint('Error updating Firestore device activity: $e');
      rethrow;
    }
  }

  @override
  Future<void> unbindDevice(String userId, String platform) async {
    try {
      await _userDoc(userId).update({
        '$platform.deviceId': null,
        '$platform.boundAt': null,
        '$platform.lastActive': null,
        '$platform.buildMode': null,
        '$platform.isPermanent': FieldValue.delete(),
        'lastSeenAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error unbinding Firestore device slot: $e');
      rethrow;
    }
  }

  @override
  Future<List<String>> findUsersByDevice(
    String deviceId,
    String platform,
  ) async {
    try {
      final querySnapshot = await _firestore
          .collection(collectionName)
          .where('$platform.deviceId', isEqualTo: deviceId)
          .limit(1)
          .get();

      return querySnapshot.docs.map((doc) => doc.id).toList();
    } catch (e) {
      debugPrint('Error finding users by device in Firestore: $e');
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
          'android',
        ] else
          basePlatform,
      ];

      for (final slot in slots) {
        final querySnapshot = await _firestore
            .collection(collectionName)
            .where('$slot.deviceId', isEqualTo: deviceId)
            .limit(1)
            .get();

        if (querySnapshot.docs.isNotEmpty) {
          return querySnapshot.docs.map((doc) => doc.id).toList();
        }
      }

      return [];
    } catch (e) {
      debugPrint('Error finding users by device (any slot) in Firestore: $e');
      return [];
    }
  }

  @override
  Future<void> initializeDeviceDocument(
    String userId, {
    DeviceAuthUserInfo? userInfo,
  }) async {
    try {
      final Map<String, dynamic> payload = {
        'android_debug': {
          'deviceId': null,
          'buildMode': 'debug',
          'boundAt': null,
          'lastActive': null,
        },
        'android_release': {
          'deviceId': null,
          'buildMode': 'release',
          'boundAt': null,
          'lastActive': null,
        },
        'desktop': {'deviceId': null, 'boundAt': null, 'lastActive': null},
        'createdAt': FieldValue.serverTimestamp(),
        'lastSeenAt': FieldValue.serverTimestamp(),
      };

      if (userInfo != null) {
        payload.addAll(userInfo.toFirestoreMap());
      }

      await _userDoc(userId).set(payload);
    } catch (e) {
      debugPrint('Error initializing Firestore device document: $e');
      rethrow;
    }
  }

  @override
  Future<void> updateUserInfo(
    String userId,
    DeviceAuthUserInfo userInfo,
  ) async {
    try {
      await _userDoc(userId)
          .set(userInfo.toFirestoreMap(), SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error updating Firestore user info: $e');
      rethrow;
    }
  }
}
