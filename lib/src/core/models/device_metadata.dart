/// Hardware metadata describing the current physical device.
class DeviceMetadata {
  /// Device brand or vendor (for example `"Samsung"` or `"Windows"`).
  final String brand;

  /// Device model or computer name.
  final String model;

  /// Operating system version or build number.
  final String osVersion;

  /// Additional platform-specific key/value attributes.
  final Map<String, dynamic> additional;

  /// Creates a [DeviceMetadata].
  const DeviceMetadata({
    required this.brand,
    required this.model,
    required this.osVersion,
    this.additional = const {},
  });

  /// Restores a [DeviceMetadata] instance from a serialized map.
  factory DeviceMetadata.fromMap(Map<String, dynamic> map) {
    return DeviceMetadata(
      brand: map['brand'] as String? ?? '',
      model: map['model'] as String? ?? '',
      osVersion: map['osVersion'] as String? ?? '',
      additional: Map<String, dynamic>.from(map['additional'] as Map? ?? {}),
    );
  }

  /// Serializes this metadata into a map.
  Map<String, dynamic> toMap() {
    return {
      'brand': brand,
      'model': model,
      'osVersion': osVersion,
      'additional': additional,
    };
  }

  @override
  String toString() {
    return 'DeviceMetadata(brand: $brand, model: $model, osVersion: $osVersion)';
  }
}
