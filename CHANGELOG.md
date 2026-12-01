## 1.0.2

- **Resilient Supabase Realtime Eviction**: Wrapped `SupabaseDeviceRepository.watchBinding` in a `StreamController` with automatic exponential-backoff reconnect (`5s → 10s → 20s → max 60s`) on `RealtimeSubscribeException` / WebSocket timeouts, with clean `onCancel` teardown.
- **Safe Eviction Stream Guard**: Guarded `DeviceRestrictionCoordinator.watchDeviceEviction` stream consumption against unhandled stream errors.

## 1.0.1

- **Dependency Compatibility**: Widened version constraints to support latest stable releases (`android_id: >=0.5.1 <2.0.0`, `cloud_firestore: >=5.5.0 <8.0.0`, `device_info_plus: >=12.1.0 <14.0.0`, `supabase: >=2.6.0 <3.0.0`) while preserving full backward compatibility.
- **Static Analysis & Lint Cleanup**: Converted all `DeviceRestrictionException` constructors in `device_restriction_exceptions.dart` to Dart `super` parameters (`use_super_parameters`).
- **100% API Documentation**: Documented abstract constructors on `DeviceIdProvider` and `DeviceRepository`.
- **Documentation Upgrade**: Revamped `README.md` with architecture diagrams, security rules, multi-slot internals, custom backend/provider guides, and error-handling matrix.

## 1.0.0

**Initial `device_binding_kit` Release — Dual Firebase + Supabase Backends & Realtime Session Eviction**

### New Features

- **Supabase Backend (`SupabaseDeviceRepository`)**: Full PostgreSQL + JSONB dual-slot storage and Realtime change streaming (`watchBinding`) via `package:supabase`. Supports both an app's main Supabase client and a dedicated device-binding Supabase project.
- **Realtime Single-Session Eviction (`watchDeviceEviction`)**: `DeviceRestrictionCoordinator.watchDeviceEviction(userId)` monitors the active device slot in real time and emits a `DeviceEvictionEvent` (`replacedByAnotherDevice` or `unboundByAdmin`) when a binding is cleared remotely or taken over by another device.
- **Unbind Support (`unbindDevice` / `unbindCurrentDevice`)**: Clean slot reset across both Firestore and Supabase repositories.
- **Helper Accessors**: Added `getCurrentDeviceId()`, `getCurrentPlatformSlot()`, `getDeviceMetadata()`, and `isCurrentDeviceBound(userId)` on `DeviceRestrictionCoordinator`.
- **Configurable Collection / Table Names**: Both `FirestoreDeviceRepository(collectionName: ...)` and `SupabaseDeviceRepository(client: ..., tableName: ...)` support custom table/collection names.

### Improvements & Migration Notes

- Renamed package from `device_restricted_auth` to `device_binding_kit` with entrypoint `package:device_binding_kit/device_binding_kit.dart`.
- Moved `DeviceRepository` into backend-agnostic `core/repositories/device_repository.dart`.
- Trimmed whitespace when comparing device IDs in `DeviceBindingPolicy`.
- Restored `buildMode` accurately when reading Firestore bindings.
- Removed unused `firebase_core` and `firebase_auth` direct dependencies from the package library.
