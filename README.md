<div align="center">

# 🔐 Device Binding Kit

**Production-grade single-device login enforcement, dual-slot hardware binding, and realtime session eviction for Flutter.**

[![pub package](https://img.shields.io/pub/v/device_binding_kit.svg?logo=dart&color=0175C2)](https://pub.dev/packages/device_binding_kit)
[![pub points](https://img.shields.io/pub/points/device_binding_kit?logo=dart)](https://pub.dev/packages/device_binding_kit/score)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](https://opensource.org/licenses/MIT)
[![Flutter](https://img.shields.io/badge/Flutter-%3E%3D3.10.0-02569B?logo=flutter)](https://flutter.dev)
[![Backends](https://img.shields.io/badge/Backends-Firebase%20%7C%20Supabase-3ECF8E?logo=supabase)](https://pub.dev/packages/device_binding_kit)

*Built for streaming apps, ed-tech platforms, SaaS clients, and premium communities that need strict anti-account-sharing without breaking developer workflows.*

</div>

---

## ✨ Why `device_binding_kit`?

Naive "store one `deviceId` string in Firestore" checks break in production: Android 8+ rotates SSAIDs between debug and release signing keys, shared desktop/mobile logins overwrite each other, and revoking a stolen session from an admin panel still leaves old logged-in devices active until restart.

| Capability | Naive `deviceId` Check | `device_binding_kit` |
| --- | :---: | :---: |
| **Dual Android Slots (`android_debug` + `android_release`)** | ❌ Breaks flavor switching | ✅ Separate slots + cross-slot signup uniqueness |
| **Cross-Platform Desktop Slot (`desktop`)** | ❌ Overwrites mobile binding | ✅ Independent desktop binding per account |
| **Backend Choice (Firebase & Supabase)** | ❌ Locked to one vendor | ✅ `FirestoreDeviceRepository` & `SupabaseDeviceRepository` |
| **Isolated Auth vs Device DB** | ❌ Coupled to main backend | ✅ Pass any dedicated `SupabaseClient` or `FirebaseFirestore` |
| **Instant Remote Logout** | ❌ Waits for next cold start | ✅ Realtime `watchDeviceEviction()` stream (`unboundByAdmin` / `replacedByAnotherDevice`) |
| **Admin Dashboard Metadata** | ❌ Raw ID strings only | ✅ Stores `userName`, `email`, `boundAt`, `lastActive`, & `customFields` |

---

## 🏗️ Architecture & Eviction Flow

```text
┌─────────────────────────────────────────────────────────────────────────┐
│                          Your Flutter App                               │
│                                                                         │
│   Signup / Login Gate ──▶ DeviceRestrictionCoordinator ◀── Eviction     │
│                               │              │             Stream       │
└───────────────────────────────┼──────────────┼──────────────────────────┘
                                │              │
          ┌─────────────────────▼──┐        ┌──▼──────────────────────┐
          │   DeviceIdProvider     │        │    DeviceRepository     │
          ├────────────────────────┤        ├─────────────────────────┤
          │ • AndroidDeviceId      │        │ • SupabaseDeviceRepo    │
          │   (SSAID + build slot) │        │   (JSONB + Realtime)    │
          │ • WindowsDeviceId      │        │ • FirestoreDeviceRepo   │
          │   (Hardware MachineId) │        │   (Snapshots + Legacy)  │
          │ • Custom Provider      │        │ • Custom Repository     │
          └────────────────────────┘        └────────────┬────────────┘
                                                         │
                                     Admin unbinds slot / approves new device
                                                         │
                                                         ▼
                                      watchDeviceEviction(userId) emits
                                    DeviceEvictionEvent ──▶ Instant Sign-Out
```

### How Dual-Slot Binding Works

On Android 8+, `Settings.Secure.ANDROID_ID` (SSAID) is scoped to your **app signing key**. That means a debug APK and a Play Store release APK on the same physical phone produce **different SSAIDs**:

1. **Per-Flavor Slots**: Debug builds bind to `android_debug`, release/profile builds bind to `android_release`, and Windows binds to `desktop`.
2. **Zero Developer Friction**: Switching between `flutter run` (debug) and a release build on your own phone never locks you out.
3. **Strict Anti-Abuse at Signup**: `verifyDeviceForSignup()` calls `findUsersByDeviceAnySlot()`, checking `android_debug`, `android_release`, and legacy `android` slots together so one physical phone cannot farm multiple free accounts.

---

## 📦 Installation

Add `device_binding_kit` to your `pubspec.yaml`:

```yaml
dependencies:
  device_binding_kit: ^1.0.1
```

Install dependencies:

```bash
flutter pub get
```

> **Note:** On Android, ensure your `minSdkVersion` satisfies `cloud_firestore` and `device_info_plus` requirements (typically Android 5.0 / API 21+).

---

## 🗄️ Backend Setup

Choose **Supabase**, **Firebase Firestore**, or mix **Firebase Auth + Dedicated Supabase Device DB** to isolate device-tracking reads/writes from your primary database.

<details>
<summary><strong>Option A: Supabase (PostgreSQL + JSONB + Realtime) — Click to expand SQL</strong></summary>

### 1. Create Table & Enable Realtime

Run this in your **Supabase SQL Editor**:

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

-- Fast lookups for duplicate device checks across slots
CREATE INDEX IF NOT EXISTS idx_user_devices_android_debug_id
  ON public.user_devices ((android_debug->>'deviceId'));
CREATE INDEX IF NOT EXISTS idx_user_devices_android_release_id
  ON public.user_devices ((android_release->>'deviceId'));
CREATE INDEX IF NOT EXISTS idx_user_devices_desktop_id
  ON public.user_devices ((desktop->>'deviceId'));

-- Enable Realtime so watchDeviceEviction() receives instant unbind/takeover events
ALTER PUBLICATION supabase_realtime ADD TABLE public.user_devices;
```

### 2. Row Level Security (RLS)

For standard **Supabase Auth** apps:

```sql
ALTER TABLE public.user_devices ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users manage own device bindings"
  ON public.user_devices
  FOR ALL
  USING (auth.uid()::text = user_id)
  WITH CHECK (auth.uid()::text = user_id);
```

> **Using Firebase Auth with a separate Supabase project?** Use a dedicated Edge Function / RPC proxy or tightly scoped policies so client requests cannot enumerate or overwrite other users' slots.

</details>

<details>
<summary><strong>Option B: Firebase Firestore — Click to expand Rules & Document Schema</strong></summary>

Each user gets one document at `user_devices/{userId}` (configurable via `collectionName`):

```json
{
  "userName": "Alex",
  "email": "alex@example.com",
  "plan": "pro",
  "android_debug": {
    "deviceId": "a1b2c3d4...",
    "buildMode": "debug",
    "boundAt": "Timestamp",
    "lastActive": "Timestamp",
    "isPermanent": true
  },
  "android_release": { "deviceId": null, "buildMode": "release" },
  "desktop": { "deviceId": "WIN-MACHINE-ID...", "isPermanent": true }
}
```

### Firestore Security Rules (`user_devices/{userId}`)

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

</details>

---

## 🚀 Quick Start

### 1. Configure `DeviceRestrictionCoordinator`

Create a single shared coordinator (for example in a service singleton or Riverpod/Provider container):

```dart
import 'dart:io';
import 'package:device_binding_kit/device_binding_kit.dart';
import 'package:supabase/supabase.dart';

DeviceRestrictionCoordinator buildDeviceCoordinator() {
  final deviceIdProvider = Platform.isAndroid
      ? AndroidDeviceIdProvider()
      : WindowsDeviceIdProvider();

  // Option A: Dedicated or primary Supabase client
  final supabaseClient = SupabaseClient(
    'https://your-device-project.supabase.co',
    'your-anon-key',
  );

  return DeviceRestrictionCoordinator(
    deviceRepository: SupabaseDeviceRepository(
      client: supabaseClient,
      tableName: 'user_devices', // optional override
    ),
    deviceIdProvider: deviceIdProvider,
  );

  // Option B: Firebase Firestore
  // return DeviceRestrictionCoordinator(
  //   deviceRepository: FirestoreDeviceRepository(
  //     collectionName: 'user_devices', // optional override
  //   ),
  //   deviceIdProvider: deviceIdProvider,
  // );
}
```

### 2. Protect Account Creation (Signup)

Run `verifyDeviceForSignup()` **before** creating the auth user so one physical phone cannot create unlimited accounts:

```dart
Future<void> signUpUser({
  required String email,
  required String password,
  required String displayName,
}) async {
  try {
    // 1. Reject if this hardware ID is already linked to another account
    await coordinator.verifyDeviceForSignup();

    // 2. Create user in Firebase Auth / Supabase Auth...
    final userId = await yourAuthCreateUser(email, password);

    final userInfo = DeviceAuthUserInfo(
      userName: displayName,
      email: email,
      customFields: {'tier': 'free'},
    );

    // 3. Seed empty slots & bind the current device
    await coordinator.initializeDeviceDocument(userId, userInfo: userInfo);
    await coordinator.verifyAndBindDevice(userId, userInfo: userInfo);
  } on DeviceAlreadyBoundException catch (e) {
    // Show dialog: "This device is already registered (${e.boundToEmail})."
  }
}
```

### 3. Enforce Device Check on Login & App Startup

Call `verifyAndBindDevice(userId)` right after sign-in **and** silently on startup for already-signed-in sessions:

```dart
Future<void> loginAndVerify(String userId, String email, String name) async {
  try {
    await coordinator.verifyAndBindDevice(
      userId,
      userInfo: DeviceAuthUserInfo(userName: name, email: email),
    );
    // Access granted — proceed to home screen
  } on DeviceMismatchException catch (e) {
    // Expected ID: e.expectedDeviceId | Current ID: e.actualDeviceId
    await yourAuthSignOut();
    // Show "Account is bound to another device" / Admin Rebind Request sheet
  }
}
```

### 4. Realtime Single-Session Eviction

Attach `watchDeviceEviction(userId)` once the user enters your authenticated shell. The moment an admin unbinds the slot or a newly approved device takes over, the older session is evicted immediately:

```dart
StreamSubscription<DeviceEvictionEvent>? _evictionSub;

void startSessionGuard(String userId) {
  _evictionSub?.cancel();
  _evictionSub = coordinator
      .watchDeviceEviction(userId, evictOnUnbind: true)
      .listen((DeviceEvictionEvent event) async {
    switch (event.reason) {
      case DeviceEvictionReason.unboundByAdmin:
        // Admin cleared this user's slot from the dashboard
        break;
      case DeviceEvictionReason.replacedByAnotherDevice:
        // Another hardware device (`event.activeDeviceId`) took ownership
        break;
    }

    await yourAuthSignOut();
    // Show toast/modal and route back to login
  });
}
```

> **Tip:** Set `evictOnUnbind: false` if you only want to evict when another device takes over (`replacedByAnotherDevice`), while letting an existing session stay alive until next login after an admin unbind.

---

## 🧩 Extending with Custom Backends & Platforms

All dependencies sit behind two focused interfaces:

- **Need iOS (`identifierForVendor`), macOS, or Linux?** Implement `DeviceIdProvider`:

```dart
class AppleDeviceIdProvider implements DeviceIdProvider {
  const AppleDeviceIdProvider();

  @override
  Future<String> getDeviceId() async => /* read keychain/IDFV */;

  @override
  String getPlatformName() => 'ios';

  @override
  Future<DeviceMetadata> getMetadata() async => const DeviceMetadata(
        brand: 'Apple',
        model: 'iPhone',
        osVersion: '18.0',
      );
}
```

- **Need REST API / Appwrite / PocketBase / Custom gRPC?** Implement `DeviceRepository` and pass it into `DeviceRestrictionCoordinator`. You keep all dual-slot validation (`DeviceBindingValidator` + `DeviceBindingPolicy`) and `watchDeviceEviction` orchestration for free.

---

## 🛡️ Typed Exception Reference

| Exception | When It Throws | Key Fields |
| --- | --- | --- |
| `DeviceAlreadyBoundException` | `verifyDeviceForSignup()` finds existing owner | `boundToEmail`, `message` |
| `DeviceMismatchException` | `verifyAndBindDevice()` sees a different device ID | `expectedDeviceId`, `actualDeviceId`, `message` |
| `DeviceIdNotFoundException` | OS returns empty/null hardware identifier | `message` |
| `PlatformNotSupportedException` | Provider invoked on unsupported OS | `platform`, `message` |

All exceptions extend `DeviceRestrictionException` (`message`, `type` via `DeviceRestrictionErrorType`).

---

## 📚 Core API Surface

| Symbol | Role |
| --- | --- |
| `DeviceRestrictionCoordinator` | Main entry point: `verifyDeviceForSignup`, `verifyAndBindDevice`, `initializeDeviceDocument`, `watchDeviceEviction`, `unbindCurrentDevice`, `isCurrentDeviceBound`, `getCurrentDeviceId`, `getCurrentPlatformSlot`, `getDeviceMetadata` |
| `SupabaseDeviceRepository` | PostgreSQL + JSONB + Realtime repository (`tableName` configurable) |
| `FirestoreDeviceRepository` | Cloud Firestore repository with legacy `android` → `android_debug`/`android_release` auto-migration |
| `AndroidDeviceIdProvider` | Android SSAID provider with debug/release slot isolation |
| `WindowsDeviceIdProvider` | Windows hardware ID provider mapped to `desktop` slot |
| `DeviceBindingValidator` / `DeviceBindingPolicy` | Pure domain validator & policy rules for unit testing and custom overrides |
| `DeviceEvictionEvent` / `DeviceEvictionReason` | Realtime eviction stream payload (`unboundByAdmin`, `replacedByAnotherDevice`) |

---

## ❓ Troubleshooting

- **`watchDeviceEviction()` does not fire on Supabase**: Verify `ALTER PUBLICATION supabase_realtime ADD TABLE public.user_devices;` has been executed and Realtime is enabled in your Supabase dashboard for `user_devices`.
- **Android emulator returns null/unstable SSAID**: Standard physical Android devices always expose SSAID; ensure your emulator image includes Google Play Services / initialized secure settings.
- **Migrating legacy single `"android"` Firestore field**: `FirestoreDeviceRepository.getBinding()` automatically migrates an old top-level `android` slot object into `android_debug` or `android_release` on first read so existing users are never locked out.

---

## 📄 License

MIT License — see [LICENSE](LICENSE) for details.
