import 'package:cloud_firestore/cloud_firestore.dart';

class Ride {
  final int? id;
  final int clientId;
  final int? driverId;
  final String pickupAddress;
  final double pickupLat;
  final double pickupLng;
  final String destinationAddress;
  final double destinationLat;
  final double destinationLng;
  final double distanceKm;
  final double fare;
  final String status; // pending, accepted, driver_arrived, in_progress, completed, cancelled
  final String paymentMethod; // cash, mobile_money
  final String paymentStatus; // pending, paid
  final double? driverLat;
  final double? driverLng;
  final String? clientPhone;
  final String? driverPhone;
  final String? clientName;
  final String? driverName;
  final DateTime createdAt;
  final DateTime updatedAt;

  Ride({
    this.id,
    required this.clientId,
    this.driverId,
    required this.pickupAddress,
    required this.pickupLat,
    required this.pickupLng,
    required this.destinationAddress,
    required this.destinationLat,
    required this.destinationLng,
    required this.distanceKm,
    required this.fare,
    this.status = 'pending',
    this.paymentMethod = 'cash',
    this.paymentStatus = 'pending',
    this.driverLat,
    this.driverLng,
    this.clientPhone,
    this.driverPhone,
    this.clientName,
    this.driverName,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Ride.fromMap(Map<String, dynamic> map) {
    final rawId = map['id'];
    return Ride(
      id: rawId is int ? rawId : (rawId != null ? int.tryParse(rawId.toString()) : null),
      clientId: (map['client_id'] as num).toInt(),
      driverId: map['driver_id'] != null ? (map['driver_id'] as num).toInt() : null,
      pickupAddress: map['pickup_address'],
      pickupLat: (map['pickup_lat'] as num).toDouble(),
      pickupLng: (map['pickup_lng'] as num).toDouble(),
      destinationAddress: map['destination_address'],
      destinationLat: (map['destination_lat'] as num).toDouble(),
      destinationLng: (map['destination_lng'] as num).toDouble(),
      distanceKm: (map['distance_km'] as num).toDouble(),
      fare: (map['fare'] as num).toDouble(),
      status: map['status'] ?? 'pending',
      paymentMethod: map['payment_method'] ?? 'cash',
      paymentStatus: map['payment_status'] ?? 'pending',
      driverLat: map['driver_lat'] != null ? (map['driver_lat'] as num).toDouble() : null,
      driverLng: map['driver_lng'] != null ? (map['driver_lng'] as num).toDouble() : null,
      clientPhone: map['client_phone'],
      driverPhone: map['driver_phone'],
      clientName: map['client_name'],
      driverName: map['driver_name'],
      createdAt: map['created_at'] is String
          ? DateTime.parse(map['created_at'])
          : (map['created_at'] as dynamic)?.toDate() ?? DateTime.now(),
      updatedAt: map['updated_at'] is String
          ? DateTime.parse(map['updated_at'])
          : (map['updated_at'] as dynamic)?.toDate() ?? DateTime.now(),
    );
  }

  /// For SQLite reads/writes (includes id for updates, excludes for inserts — remove 'id' before insert).
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'client_id': clientId,
      'driver_id': driverId,
      'pickup_address': pickupAddress,
      'pickup_lat': pickupLat,
      'pickup_lng': pickupLng,
      'destination_address': destinationAddress,
      'destination_lat': destinationLat,
      'destination_lng': destinationLng,
      'distance_km': distanceKm,
      'fare': fare,
      'status': status,
      'payment_method': paymentMethod,
      'payment_status': paymentStatus,
      'driver_lat': driverLat,
      'driver_lng': driverLng,
      'client_phone': clientPhone,
      'driver_phone': driverPhone,
      'client_name': clientName,
      'driver_name': driverName,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  /// For Firestore: uses Timestamps so ordering/querying works correctly.
  Map<String, dynamic> toFirestoreMap() {
    return {
      if (id != null) 'id': id,
      'client_id': clientId,
      'driver_id': driverId,
      'pickup_address': pickupAddress,
      'pickup_lat': pickupLat,
      'pickup_lng': pickupLng,
      'destination_address': destinationAddress,
      'destination_lat': destinationLat,
      'destination_lng': destinationLng,
      'distance_km': distanceKm,
      'fare': fare,
      'status': status,
      'payment_method': paymentMethod,
      'payment_status': paymentStatus,
      'driver_lat': driverLat,
      'driver_lng': driverLng,
      'client_phone': clientPhone,
      'driver_phone': driverPhone,
      'client_name': clientName,
      'driver_name': driverName,
      'created_at': Timestamp.fromDate(createdAt),
      'updated_at': Timestamp.fromDate(updatedAt),
    };
  }

  Ride copyWith({
    int? id,
    int? clientId,
    int? driverId,
    String? pickupAddress,
    double? pickupLat,
    double? pickupLng,
    String? destinationAddress,
    double? destinationLat,
    double? destinationLng,
    double? distanceKm,
    double? fare,
    String? status,
    String? paymentMethod,
    String? paymentStatus,
    double? driverLat,
    double? driverLng,
    String? clientPhone,
    String? driverPhone,
    String? clientName,
    String? driverName,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Ride(
      id: id ?? this.id,
      clientId: clientId ?? this.clientId,
      driverId: driverId ?? this.driverId,
      pickupAddress: pickupAddress ?? this.pickupAddress,
      pickupLat: pickupLat ?? this.pickupLat,
      pickupLng: pickupLng ?? this.pickupLng,
      destinationAddress: destinationAddress ?? this.destinationAddress,
      destinationLat: destinationLat ?? this.destinationLat,
      destinationLng: destinationLng ?? this.destinationLng,
      distanceKm: distanceKm ?? this.distanceKm,
      fare: fare ?? this.fare,
      status: status ?? this.status,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      driverLat: driverLat ?? this.driverLat,
      driverLng: driverLng ?? this.driverLng,
      clientPhone: clientPhone ?? this.clientPhone,
      driverPhone: driverPhone ?? this.driverPhone,
      clientName: clientName ?? this.clientName,
      driverName: driverName ?? this.driverName,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Fare calculation using dynamic rates from settings
  static double calculateFare(double distanceKm, {double baseFare = 2000, double ratePerKm = 500}) {
    final raw = baseFare + (distanceKm * ratePerKm);
    return roundFare(raw);
  }

  /// Round fare up to nearest 500
  static double roundFare(double fare) {
    return (fare / 500).ceil() * 500.0;
  }

  static const activeStatuses = {
    'pending',
    'accepted',
    'driver_arrived',
    'in_progress',
  };

  static const userCancellableStatuses = {
    'pending',
    'accepted',
    'driver_arrived',
  };

  bool get isActive => activeStatuses.contains(status);

  bool get canUserCancel => userCancellableStatuses.contains(status);

  bool get canAdminEnd => isActive;

  /// Admin commission at the given percentage (default 10%).
  double adminCommissionAt(double commissionPct) => fare * commissionPct / 100;

  /// Driver net earnings after platform commission.
  double driverEarningsAt(double commissionPct) =>
      fare - adminCommissionAt(commissionPct);

  /// Admin commission: 10% of fare (legacy default; use [adminCommissionAt] with settings).
  double get adminCommission => adminCommissionAt(10);

  /// Driver earnings: 90% of fare (legacy default; use [driverEarningsAt] with settings).
  double get driverEarnings => driverEarningsAt(10);
}
