/// Single-device login restriction, dual-slot hardware binding, and realtime
/// session eviction for Flutter apps backed by Firebase Firestore or Supabase.
library;

// Core Models
export 'src/core/models/auth_result.dart';
export 'src/core/models/build_mode.dart';
export 'src/core/models/device_binding.dart';
export 'src/core/models/device_eviction_event.dart';
export 'src/core/models/device_metadata.dart';
export 'src/core/models/user_info.dart';
export 'src/core/models/validation_result.dart';

// Core Exceptions
export 'src/core/exceptions/device_restriction_exceptions.dart';

// Core Policies & Validators
export 'src/core/policies/device_binding_policy.dart';
export 'src/core/validators/device_binding_validator.dart';

// Backend Repository Abstraction
export 'src/core/repositories/device_repository.dart';

// Platform Adapters (Android + Windows Desktop)
export 'src/platform/android_device_id_provider.dart';
export 'src/platform/device_id_provider.dart';
export 'src/platform/windows_device_id_provider.dart';

// Firebase Firestore Adapter
export 'src/firebase/firestore_device_repository.dart';

// Supabase PostgreSQL Adapter
export 'src/supabase/supabase_device_repository.dart';

// Coordinator
export 'src/coordinator/device_restriction_coordinator.dart';
