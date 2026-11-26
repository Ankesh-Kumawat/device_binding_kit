import 'dart:async';

import 'package:device_binding_kit/device_binding_kit.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryDeviceRepository implements DeviceRepository {
  final Map<String, Map<String, DeviceBinding>> _store = {};
  final Map<String, StreamController<DeviceBinding?>> _controllers = {};

  String _key(String userId, String platform) => '$userId::$platform';

  StreamController<DeviceBinding?> _ctrl(String userId, String platform) {
    return _controllers.putIfAbsent(
      _key(userId, platform),
      () => StreamController<DeviceBinding?>.broadcast(),
    );
  }

  void pushRemoteState(String userId, String platform, DeviceBinding? binding) {
    if (binding == null) {
      _store[userId]?.remove(platform);
    } else {
      _store.putIfAbsent(userId, () => {})[platform] = binding;
    }
    _ctrl(userId, platform).add(binding);
  }

  @override
  Future<void> createBinding(
    String userId,
    DeviceBinding binding, {
    DeviceAuthUserInfo? userInfo,
  }) async {
    pushRemoteState(userId, binding.platform, binding);
  }

  @override
  Future<List<String>> findUsersByDevice(
    String deviceId,
    String platform,
  ) async {
    return _store.entries
        .where((e) => e.value[platform]?.deviceId == deviceId)
        .map((e) => e.key)
        .toList();
  }

  @override
  Future<List<String>> findUsersByDeviceAnySlot(
    String deviceId,
    String basePlatform,
  ) async {
    return _store.entries
        .where(
          (e) => e.value.values.any(
            (b) =>
                b.platform.startsWith(basePlatform) && b.deviceId == deviceId,
          ),
        )
        .map((e) => e.key)
        .toList();
  }

  @override
  Future<DeviceBinding?> getBinding(String userId, String platform) async {
    return _store[userId]?[platform];
  }

  @override
  Future<void> initializeDeviceDocument(
    String userId, {
    DeviceAuthUserInfo? userInfo,
  }) async {
    _store.putIfAbsent(userId, () => {});
  }

  @override
  Future<void> unbindDevice(String userId, String platform) async {
    pushRemoteState(userId, platform, null);
  }

  @override
  Future<void> updateActivity(
    String userId,
    String platform, {
    DeviceAuthUserInfo? userInfo,
  }) async {}

  @override
  Future<void> updateUserInfo(
    String userId,
    DeviceAuthUserInfo userInfo,
  ) async {}

  @override
  Stream<DeviceBinding?> watchBinding(String userId, String platform) {
    return _ctrl(userId, platform).stream;
  }
}

class _FakeDeviceIdProvider implements DeviceIdProvider {
  final String deviceId;
  final String slot;

  _FakeDeviceIdProvider({required this.deviceId, required this.slot});

  @override
  Future<String> getDeviceId() async => deviceId;

  @override
  Future<DeviceMetadata> getMetadata() async => const DeviceMetadata(
        brand: 'TestBrand',
        model: 'TestModel',
        osVersion: '14',
      );

  @override
  String getPlatformName() => slot;
}

void main() {
  group('DeviceBinding Models & Serialization', () {
    test('toJsonMap and fromMap round-trip ISO timestamps and buildMode', () {
      final now = DateTime.now().toUtc();
      final binding = DeviceBinding(
        deviceId: 'device-123',
        platform: 'android_release',
        boundAt: now,
        lastActive: now,
        isPermanent: true,
        buildMode: BuildMode.release,
      );

      final json = binding.toJsonMap();
      final restored = DeviceBinding.fromMap({
        ...json,
        'platform': 'android_release',
      });

      expect(restored.deviceId, 'device-123');
      expect(restored.buildMode, BuildMode.release);
      expect(restored.boundAt.toUtc().toIso8601String(), now.toIso8601String());
    });

    test('DeviceAuthUserInfo toMetadataMap merges custom fields cleanly', () {
      const info = DeviceAuthUserInfo(
        userName: 'Ankesh',
        email: 'ankesh@example.com',
        customFields: {'plan': 'vip'},
      );
      final map = info.toMetadataMap();
      expect(map['userName'], 'Ankesh');
      expect(map['email'], 'ankesh@example.com');
      expect(map['plan'], 'vip');
    });
  });

  group('DeviceBindingPolicy & Validator', () {
    test('trims whitespace when checking device match', () {
      const policy = DeviceBindingPolicy();
      final binding = DeviceBinding(
        deviceId: ' abc-123 ',
        platform: 'desktop',
        boundAt: DateTime.now(),
        lastActive: DateTime.now(),
      );
      expect(policy.canLogin(binding, 'abc-123'), isTrue);
    });

    test('rejects login on mismatched device', () {
      const validator = DeviceBindingValidator(policy: DeviceBindingPolicy());
      final binding = DeviceBinding(
        deviceId: 'dev-a',
        platform: 'android_release',
        boundAt: DateTime.now(),
        lastActive: DateTime.now(),
      );
      final res = validator.validateLogin(
        existingBinding: binding,
        currentDeviceId: 'dev-b',
        platform: 'android_release',
      );
      expect(res.isValid, isFalse);
      expect(res.type, ValidationResultType.deviceMismatch);
    });
  });

  group('DeviceRestrictionCoordinator & Eviction Watcher', () {
    test(
        'binds new device, enforces mismatch, and emits eviction on unbind/replace',
        () async {
      final repo = _InMemoryDeviceRepository();
      final coordA = DeviceRestrictionCoordinator(
        deviceRepository: repo,
        deviceIdProvider: _FakeDeviceIdProvider(
          deviceId: 'device-A',
          slot: 'android_release',
        ),
      );
      final coordB = DeviceRestrictionCoordinator(
        deviceRepository: repo,
        deviceIdProvider: _FakeDeviceIdProvider(
          deviceId: 'device-B',
          slot: 'android_release',
        ),
      );

      await coordA.verifyAndBindDevice('user-1');
      expect(await coordA.isCurrentDeviceBound('user-1'), isTrue);

      await expectLater(
        () => coordB.verifyAndBindDevice('user-1'),
        throwsA(isA<DeviceMismatchException>()),
      );

      final events = <DeviceEvictionEvent>[];
      final sub = coordA.watchDeviceEviction('user-1').listen(events.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // Push Device A valid state first, then simulate admin unbind
      repo.pushRemoteState(
        'user-1',
        'android_release',
        DeviceBinding(
          deviceId: 'device-A',
          platform: 'android_release',
          boundAt: DateTime.now(),
          lastActive: DateTime.now(),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await coordA.unbindCurrentDevice('user-1');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await sub.cancel();

      expect(events, hasLength(1));
      expect(events.first.reason, DeviceEvictionReason.unboundByAdmin);

      // Also verify eviction when replaced directly by another device
      final replaceEvents = <DeviceEvictionEvent>[];
      final replaceSub =
          coordA.watchDeviceEviction('user-1').listen(replaceEvents.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      repo.pushRemoteState(
        'user-1',
        'android_release',
        DeviceBinding(
          deviceId: 'device-B',
          platform: 'android_release',
          boundAt: DateTime.now(),
          lastActive: DateTime.now(),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await replaceSub.cancel();

      expect(replaceEvents, hasLength(1));
      expect(
        replaceEvents.first.reason,
        DeviceEvictionReason.replacedByAnotherDevice,
      );
      expect(replaceEvents.first.activeDeviceId, 'device-B');
    });
  });
}
