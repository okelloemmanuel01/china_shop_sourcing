// Notification types enum
enum NotificationType {
  rideRequest,      // Driver notification for new ride requests
  rideAccepted,     // Client notification when driver accepts
  rideArrived,      // Client notification when driver arrives
  rideInProgress,   // Client notification when ride starts
  rideCompleted,    // Both parties - ride completed
  rideCancelled,    // Both parties - ride cancelled
  
  orderPlaced,      // Seller notification - new order
  orderConfirmed,   // Customer notification - seller confirmed
  orderReady,       // Customer & Delivery - order ready for pickup
  orderOutForDelivery, // Customer notification - on the way
  orderDelivered,   // Customer notification - delivered
  orderCancelled,   // Both parties - order cancelled
  
  deliveryRequest,  // Delivery guy notification - new delivery
  deliveryAccepted, // Shop owner - delivery guy accepted
  deliveryCompleted, // Customer & Seller - delivery complete
  
  paymentConfirmed, // All parties - payment confirmed
  rateDriver,       // Customer - rate your driver
  rateOrder,        // Customer - rate your order
}

class NotificationModel {
  final String id;
  final int recipientId;
  final String recipientRole; // user, driver, seller, delivery, admin
  final NotificationType type;
  final String title;
  final String body;
  final Map<String, dynamic>? data; // Additional context data
  final bool isRead;
  final DateTime createdAt;
  final DateTime? readAt;
  
  // For ride requests
  final int? rideId;
  final String? pickupAddress;
  final String? destinationAddress;
  final double? tripCost;
  final double? distance;
  
  // For orders
  final int? orderId;
  final String? orderNumber;
  final double? orderAmount;
  
  // For deliveries
  final int? deliveryId;
  final String? deliveryStatus;
  
  NotificationModel({
    required this.id,
    required this.recipientId,
    required this.recipientRole,
    required this.type,
    required this.title,
    required this.body,
    this.data,
    this.isRead = false,
    required this.createdAt,
    this.readAt,
    this.rideId,
    this.pickupAddress,
    this.destinationAddress,
    this.tripCost,
    this.distance,
    this.orderId,
    this.orderNumber,
    this.orderAmount,
    this.deliveryId,
    this.deliveryStatus,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: json['id'],
      recipientId: json['recipient_id'],
      recipientRole: json['recipient_role'],
      type: _parseNotificationType(json['type']),
      title: json['title'],
      body: json['body'],
      data: json['data'],
      isRead: json['is_read'] ?? false,
      createdAt: DateTime.parse(json['created_at']),
      readAt: json['read_at'] != null ? DateTime.parse(json['read_at']) : null,
      rideId: json['ride_id'],
      pickupAddress: json['pickup_address'],
      destinationAddress: json['destination_address'],
      tripCost: json['trip_cost']?.toDouble(),
      distance: json['distance']?.toDouble(),
      orderId: json['order_id'],
      orderNumber: json['order_number'],
      orderAmount: json['order_amount']?.toDouble(),
      deliveryId: json['delivery_id'],
      deliveryStatus: json['delivery_status'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'recipient_id': recipientId,
      'recipient_role': recipientRole,
      'type': type.toString().split('.').last,
      'title': title,
      'body': body,
      'data': data,
      'is_read': isRead,
      'created_at': createdAt.toIso8601String(),
      'read_at': readAt?.toIso8601String(),
      'ride_id': rideId,
      'pickup_address': pickupAddress,
      'destination_address': destinationAddress,
      'trip_cost': tripCost,
      'distance': distance,
      'order_id': orderId,
      'order_number': orderNumber,
      'order_amount': orderAmount,
      'delivery_id': deliveryId,
      'delivery_status': deliveryStatus,
    };
  }

  static NotificationType _parseNotificationType(String type) {
    try {
      return NotificationType.values.firstWhere(
        (e) => e.toString().split('.').last == type,
        orElse: () => NotificationType.rideRequest,
      );
    } catch (e) {
      return NotificationType.rideRequest;
    }
  }

  // Helper to get emoji based on type
  String get typeEmoji {
    switch (type) {
      case NotificationType.rideRequest:
        return '🚗';
      case NotificationType.rideAccepted:
      case NotificationType.rideArrived:
      case NotificationType.rideInProgress:
      case NotificationType.rideCompleted:
        return '🚕';
      case NotificationType.rideCancelled:
        return '❌';
      case NotificationType.orderPlaced:
        return '🛍️';
      case NotificationType.orderConfirmed:
      case NotificationType.orderReady:
        return '✅';
      case NotificationType.orderOutForDelivery:
        return '🚚';
      case NotificationType.orderDelivered:
        return '📦';
      case NotificationType.orderCancelled:
        return '❌';
      case NotificationType.deliveryRequest:
        return '🚴';
      case NotificationType.deliveryAccepted:
        return '✓';
      case NotificationType.deliveryCompleted:
        return '💰';
      case NotificationType.paymentConfirmed:
        return '💳';
      case NotificationType.rateDriver:
      case NotificationType.rateOrder:
        return '⭐';
    }
  }

  // Check if notification is still active (within 2 minutes for ride requests)
  bool get isStillActive {
    if (type == NotificationType.rideRequest) {
      final twoMinutesAgo = DateTime.now().subtract(const Duration(minutes: 2));
      return createdAt.isAfter(twoMinutesAgo);
    }
    return true;
  }

  // Time remaining for ride request (in seconds)
  int get secondsRemaining {
    if (type == NotificationType.rideRequest) {
      final expiryTime = createdAt.add(const Duration(minutes: 2));
      final remaining = expiryTime.difference(DateTime.now()).inSeconds;
      return remaining > 0 ? remaining : 0;
    }
    return 0;
  }
}

// Class for managing pending ride requests at driver level
class PendingRideRequest {
  final int rideId;
  final String pickupAddress;
  final String destinationAddress;
  final double tripCost;
  final double distance;
  final String clientName;
  final String clientPhone;
  final DateTime createdAt;
  int secondsRemaining;

  PendingRideRequest({
    required this.rideId,
    required this.pickupAddress,
    required this.destinationAddress,
    required this.tripCost,
    required this.distance,
    required this.clientName,
    required this.clientPhone,
    required this.createdAt,
    this.secondsRemaining = 60,
  });

  bool get isExpired => secondsRemaining <= 0;

  void updateTimeRemaining() {
    final elapsed = DateTime.now().difference(createdAt).inSeconds;
    secondsRemaining = 60 - elapsed;
  }
}
