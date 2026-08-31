class CoverageRegion {
  final int? id;
  final String name;
  final double centerLatitude;
  final double centerLongitude;
  final double radiusKm;
  final bool isActive;
  final DateTime createdAt;

  CoverageRegion({
    this.id,
    required this.name,
    required this.centerLatitude,
    required this.centerLongitude,
    required this.radiusKm,
    this.isActive = true,
    required this.createdAt,
  });

  factory CoverageRegion.fromMap(Map<String, dynamic> map) {
    final rawId = map['id'];
    final activeRaw = map['is_active'];
    return CoverageRegion(
      id: rawId is int ? rawId : (rawId != null ? int.tryParse(rawId.toString()) : null),
      name: map['name']?.toString() ?? '',
      centerLatitude: (map['center_latitude'] as num).toDouble(),
      centerLongitude: (map['center_longitude'] as num).toDouble(),
      radiusKm: (map['radius_km'] as num?)?.toDouble() ?? 5,
      isActive: activeRaw == 1 || activeRaw == true,
      createdAt: map['created_at'] is String
          ? DateTime.parse(map['created_at'])
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'center_latitude': centerLatitude,
      'center_longitude': centerLongitude,
      'radius_km': radiusKm,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
