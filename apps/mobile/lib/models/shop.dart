class Shop {
  final int? id;
  final int sellerId;
  final String name;
  final String? logo;
  final String? description;
  final String? phone;
  final String? email;
  final double? latitude;
  final double? longitude;
  final String? city;
  final String? address;
  final bool isActive;
  final DateTime createdAt;

  // Additional fields for display
  final String? sellerName;

  Shop({
    this.id,
    required this.sellerId,
    required this.name,
    this.logo,
    this.description,
    this.phone,
    this.email,
    this.latitude,
    this.longitude,
    this.city,
    this.address,
    this.isActive = true,
    required this.createdAt,
    this.sellerName,
  });

  static bool _parseActive(dynamic raw) {
    if (raw == null) return true;
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      final normalized = raw.trim().toLowerCase();
      return normalized == '1' || normalized == 'true' || normalized == 'yes';
    }
    return true;
  }

  factory Shop.fromMap(Map<String, dynamic> map) {
    final rawSeller = map['seller_id'] ?? map['sellerId'];
    final sellerId = rawSeller is int
        ? rawSeller
        : int.tryParse('${rawSeller ?? ''}') ?? 0;
    final rawActive = map['is_active'] ?? map['isActive'];
    final createdRaw = map['created_at'] ?? map['createdAt'];

    return Shop(
      id: map['id'] is int ? map['id'] as int : int.tryParse('${map['id']}'),
      sellerId: sellerId,
      name: map['name'] ?? '',
      logo: map['logo'],
      description: map['description'],
      phone: map['phone'],
      email: map['email'],
      latitude: map['latitude'] != null ? (map['latitude'] as num).toDouble() : null,
      longitude: map['longitude'] != null ? (map['longitude'] as num).toDouble() : null,
      city: map['city'],
      address: map['address'],
      isActive: _parseActive(rawActive),
      createdAt: createdRaw is String
          ? DateTime.parse(createdRaw)
          : (createdRaw as dynamic)?.toDate() ?? DateTime.now(),
      sellerName: map['seller_name'] ?? map['sellerName'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'seller_id': sellerId,
      'name': name,
      'logo': logo,
      'description': description,
      'phone': phone,
      'email': email,
      'latitude': latitude,
      'longitude': longitude,
      'city': city,
      'address': address,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
    };
  }

  Shop copyWith({
    int? id,
    int? sellerId,
    String? name,
    String? logo,
    String? description,
    String? phone,
    String? email,
    double? latitude,
    double? longitude,
    String? city,
    String? address,
    bool? isActive,
    DateTime? createdAt,
    String? sellerName,
  }) {
    return Shop(
      id: id ?? this.id,
      sellerId: sellerId ?? this.sellerId,
      name: name ?? this.name,
      logo: logo ?? this.logo,
      description: description ?? this.description,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      city: city ?? this.city,
      address: address ?? this.address,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      sellerName: sellerName ?? this.sellerName,
    );
  }

  bool get hasLocation => latitude != null && longitude != null;
  bool get isAvailable => isActive;
}
