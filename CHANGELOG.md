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
