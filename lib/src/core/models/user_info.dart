/// Holds user metadata stored alongside device bindings in Firestore or Supabase.
///
/// Stored at the top level of the user's record (not inside platform slots) so
/// admins can query and filter users directly from the `user_devices` collection
/// or table.
///
/// The [customFields] map is open-ended — pass any extra metadata your app
/// needs (e.g. subscription plan, role, referral code).
class DeviceAuthUserInfo {
  /// Display name of the user (for example, from your auth provider).
  final String? userName;

  /// Email address of the user.
  final String? email;

  /// Arbitrary key/value metadata stored alongside device bindings.
  ///
  /// Values should be JSON/Firestore-compatible primitives, lists, or maps.
  final Map<String, dynamic> customFields;

  /// Creates a [DeviceAuthUserInfo].
  const DeviceAuthUserInfo({
    this.userName,
    this.email,
    this.customFields = const {},
  });

  /// Returns a flat map of non-null top-level fields merged with [customFields],
  /// suitable for merging into a Firestore `user_devices` document.
  Map<String, dynamic> toFirestoreMap() {
    return {
      if (userName != null) 'userName': userName,
      if (email != null) 'email': email,
      ...customFields,
    };
  }

  /// Alias for [toFirestoreMap] when serializing user metadata generically.
  Map<String, dynamic> toMetadataMap() => toFirestoreMap();

  @override
  String toString() =>
      'DeviceAuthUserInfo(userName: $userName, email: $email, '
      'customFields: $customFields)';
}
