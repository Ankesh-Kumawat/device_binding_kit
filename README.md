# Device Binding Kit

A Flutter package for enforcing **single-device login restrictions**, **dual-slot hardware binding** (`android_debug` + `android_release` + `desktop`), and **realtime session eviction** — with built-in support for both **Firebase Firestore** and **Supabase** backends.

## Features

- **Dual Backend Support**: Switch seamlessly between `FirestoreDeviceRepository` (Firebase) and `SupabaseDeviceRepository` (Supabase PostgreSQL + Realtime), or pass your own custom `DeviceRepository`.
- **Dedicated Supabase Project Ready**: Pass any `SupabaseClient(url, anonKey)` directly to `SupabaseDeviceRepository` — ideal for isolating device-binding reads/writes into its own Supabase project.
- **Realtime Session Eviction**: Use `coordinator.watchDeviceEviction(userId)` to automatically sign out old sessions the instant an admin unbinds a slot or approves a new device.
- **Android Debug + Release Dual Slots**: Debug and release builds receive separate slots (`android_debug` and `android_release`) so developers do not have to re-login when switching build flavors, while physical-device uniqueness across all slots is enforced at signup.
- **Hardware-Level Device IDs**: Uses Android SSAID (`android_id`) and Windows hardware ID (`device_info_plus`).
- **Extensible User Metadata**: Store `userName`, `email`, and arbitrary `customFields` alongside device slots for admin dashboards.

## Supported Platforms

| Platform | Support | Device ID Source | Slot Key |
| --- | --- | --- | --- |
| Android | Yes | SSAID (`android_id`) | `android_debug` / `android_release` |
| Windows | Yes | Windows Device ID (`device_info_plus`) | `desktop` |
| iOS / macOS / Linux / Web | No | Not implemented | — |

## Installation

```yaml
dependencies:
  device_binding_kit: ^1.0.0
```

Then run:

```bash
flutter pub get
```

---

## Backend Setup

### Option A: Supabase (PostgreSQL + Realtime)

#### 1. Create Table & Indexes

Run this SQL in your Supabase SQL Editor:

```sql
CREATE TABLE IF NOT EXISTS public.user_devices (
  user_id TEXT PRIMARY KEY,
  user_name TEXT,
  email TEXT,
  android_debug JSONB DEFAULT '{"deviceId": null, "buildMode": "debug", "boundAt": null, "lastActive": null}'::jsonb,
  android_release JSONB DEFAULT '{"deviceId": null, "buildMode": "release", "boundAt": null, "lastActive": null}'::jsonb,
  desktop JSONB DEFAULT '{"deviceId": null, "boundAt": null, "lastActive": null}'::jsonb,
  custom_fields JSONB DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  last_seen_at TIMESTAMPTZ DEFAULT NOW()
);

-- Enable Realtime so watchDeviceEviction() receives instant updates
ALTER PUBLICATION supabase_realtime ADD TABLE public.user_devices;
```

#### 2. Configure Row Level Security (RLS)

```sql
ALTER TABLE public.user_devices ENABLE ROW LEVEL SECURITY;

-- Example policy when using Supabase Auth:
CREATE POLICY "Users manage own device bindings"
  ON public.user_devices
  FOR ALL
  USING (auth.uid()::text = user_id)
  WITH CHECK (auth.uid()::text = user_id);
```

> If you authenticate users with Firebase Auth and use a **separate Supabase project** strictly for device binding, create scoped policies or RPC/Edge Function guards according to your security requirements.

---

### Option B: Firebase Firestore

#### Firestore Rules (`user_devices/{userId}`)

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /user_devices/{userId} {
      allow read, write: if request.auth != null && request.auth.uid == userId;
    }
  }
}
```

---

## Usage

### 1. Initialize the Coordinator

Choose **Supabase** or **Firebase Firestore**:

```dart
import 'dart:io';
import 'package:device_binding_kit/device_binding_kit.dart';
import 'package:supabase/supabase.dart';

final deviceIdProvider = Platform.isAndroid
    ? AndroidDeviceIdProvider()
    : WindowsDeviceIdProvider();

// Option 1: Dedicated Supabase client (or Supabase.instance.client)
final deviceSupabase = SupabaseClient(
  'https://your-device-project.supabase.co',
  'your-anon-key',
);

final coordinator = DeviceRestrictionCoordinator(
  deviceRepository: SupabaseDeviceRepository(client: deviceSupabase),
  deviceIdProvider: deviceIdProvider,
);

// Option 2: Firebase Firestore
// final coordinator = DeviceRestrictionCoordinator(
//   deviceRepository: FirestoreDeviceRepository(),
//   deviceIdProvider: deviceIdProvider,
// );
```

### 2. Signup Protection

```dart
try {
  // Ensures this physical hardware device is not already bound to another account
  await coordinator.verifyDeviceForSignup();

  // Create user in Firebase Auth / Supabase Auth...
  final userId = createdUser.uid;

  await coordinator.initializeDeviceDocument(
    userId,
    userInfo: DeviceAuthUserInfo(
      userName: displayName,
      email: email,
      customFields: {'plan': 'free'},
    ),
  );

  await coordinator.verifyAndBindDevice(
    userId,
    userInfo: DeviceAuthUserInfo(userName: displayName, email: email),
  );
} on DeviceAlreadyBoundException catch (e) {
  // Show error: device is already linked to another account
}
```

### 3. Login Verification

```dart
try {
  // Sign in user first...
  await coordinator.verifyAndBindDevice(
    userId,
    userInfo: DeviceAuthUserInfo(userName: displayName, email: email),
  );
} on DeviceMismatchException catch (e) {
  // Another device owns this slot -> sign out immediately
}
```

### 4. Realtime Single-Session Eviction

Prevent a user from staying logged in on an older device after an admin approves a device change:

```dart
final evictionSub = coordinator
    .watchDeviceEviction(userId)
    .listen((DeviceEvictionEvent event) async {
  // Triggered when event.reason is:
  // - DeviceEvictionReason.unboundByAdmin
  // - DeviceEvictionReason.replacedByAnotherDevice
  await signOutLocally();
  // Navigate to a "Device Access Revoked" screen
});
```

## API Reference

- **`DeviceRestrictionCoordinator`** — Main orchestrator (`verifyDeviceForSignup`, `verifyAndBindDevice`, `initializeDeviceDocument`, `watchDeviceEviction`, `unbindCurrentDevice`, `isCurrentDeviceBound`)
- **`SupabaseDeviceRepository`** — Supabase PostgreSQL + Realtime implementation of `DeviceRepository`
- **`FirestoreDeviceRepository`** — Firebase Firestore implementation of `DeviceRepository`
- **`AndroidDeviceIdProvider` / `WindowsDeviceIdProvider`** — Hardware device ID & slot providers
- **`DeviceEvictionEvent` / `DeviceEvictionReason`** — Realtime eviction payload
- **`DeviceBinding` / `DeviceAuthUserInfo` / `DeviceMetadata` / `BuildMode`** — Core data models
- **`DeviceAlreadyBoundException` / `DeviceMismatchException` / `DeviceIdNotFoundException` / `PlatformNotSupportedException`** — Typed error handling

## License

MIT License — see [LICENSE](LICENSE).
