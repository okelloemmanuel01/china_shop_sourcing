class Order {
  final int? id;
  final int userId;
  final double totalAmount;
  final double transportFee;
  final double deliveryFeeAmount;
  final String deliveryFeeStatus;
  final String? courierName;
  final String? courierPhone;
  final String? courierNotes;
  final String deliveryAddress;
  final String? deliveryArea;
  final String phone;
  final String paymentMethod;
  final String paymentStatus;
  final String status;
  final int? deliveryGuyId;
  final DateTime createdAt;
  final String? deliveryNotes;
  final double? deliveryLatitude;
  final double? deliveryLongitude;
  final double? deliveryGuyLatitude;
  final double? deliveryGuyLongitude;

  // Display fields
  final String? customerName;
  final String? customerPhone;
  final String? shopName;
  final int? shopId;
  final List<int> sellerIds;
  final String? deliveryGuyName;
  final String? deliveryGuyPhone;
  final List<dynamic> items;

  Order({
    this.id,
    required this.userId,
    required this.totalAmount,
    this.transportFee = 0.0,
    this.deliveryFeeAmount = 0.0,
    this.deliveryFeeStatus = 'none',
    this.courierName,
    this.courierPhone,
    this.courierNotes,
    required this.deliveryAddress,
    this.deliveryArea,
    required this.phone,
    required this.paymentMethod,
    this.paymentStatus = 'pending',
    required this.status,
    this.deliveryGuyId,
    required this.createdAt,
    this.deliveryNotes,
    this.deliveryLatitude,
    this.deliveryLongitude,
    this.deliveryGuyLatitude,
    this.deliveryGuyLongitude,
    this.customerName,
    this.customerPhone,
    this.shopName,
    this.shopId,
    this.sellerIds = const [],
    this.deliveryGuyName,
    this.deliveryGuyPhone,
    this.items = const [],
  });

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    return int.tryParse(value.toString());
  }

  static List<int> _parseIntList(dynamic value) {
    if (value is! List) return const [];
    return value
        .map((entry) => _parseInt(entry))
        .whereType<int>()
        .toList();
  }

  factory Order.fromMap(Map<String, dynamic> map) {
    final rawId = map['id'];
    final rawUserId = map['user_id'] ?? map['userId'];
    final rawDeliveryGuyId = map['delivery_guy_id'] ?? map['deliveryGuyId'];
    final rawCreatedAt = map['created_at'] ?? map['createdAt'];
    final rawTotal = map['total_amount'] ?? map['totalAmount'] ?? map['product_total'] ?? map['productTotal'] ?? 0;
    return Order(
      id: rawId is int ? rawId : (rawId != null ? int.tryParse(rawId.toString()) : null),
      userId: rawUserId is int
          ? rawUserId
          : int.tryParse(rawUserId?.toString() ?? '') ?? 0,
      totalAmount: rawTotal is num
          ? rawTotal.toDouble()
          : double.tryParse(rawTotal.toString()) ?? 0,
      transportFee: (map['transport_fee'] as num?)?.toDouble() ??
          (map['transportFee'] as num?)?.toDouble() ??
          0.0,
      deliveryFeeAmount: (map['delivery_fee_amount'] as num?)?.toDouble() ??
          (map['deliveryFeeAmount'] as num?)?.toDouble() ??
          0.0,
      deliveryFeeStatus: map['delivery_fee_status']?.toString() ??
          map['deliveryFeeStatus']?.toString() ??
          'none',
      courierName: map['courier_name']?.toString() ?? map['courierName']?.toString(),
      courierPhone: map['courier_phone']?.toString() ?? map['courierPhone']?.toString(),
      courierNotes: map['courier_notes']?.toString() ?? map['courierNotes']?.toString(),
      deliveryAddress: (map['delivery_address'] ?? map['deliveryAddress'] ?? '').toString(),
      deliveryArea: map['delivery_area']?.toString() ?? map['deliveryArea']?.toString(),
      phone: (map['phone'] ?? map['customerPhone'] ?? '').toString(),
      paymentMethod: (map['payment_method'] ?? map['paymentMethod'] ?? 'cash_on_delivery').toString(),
      paymentStatus: (map['payment_status'] ?? map['paymentStatus'] ?? 'pending').toString(),
      status: (map['order_status'] ?? map['status'] ?? 'pending').toString(),
      deliveryGuyId: rawDeliveryGuyId is int
          ? rawDeliveryGuyId
          : (rawDeliveryGuyId != null ? int.tryParse(rawDeliveryGuyId.toString()) : null),
      createdAt: rawCreatedAt is String
          ? DateTime.tryParse(rawCreatedAt) ?? DateTime.now()
          : (rawCreatedAt as dynamic)?.toDate() ?? DateTime.now(),
      deliveryNotes: map['delivery_notes']?.toString() ?? map['deliveryNotes']?.toString(),
      deliveryLatitude: (map['delivery_latitude'] as num?)?.toDouble() ??
          (map['deliveryLatitude'] as num?)?.toDouble(),
      deliveryLongitude: (map['delivery_longitude'] as num?)?.toDouble() ??
          (map['deliveryLongitude'] as num?)?.toDouble(),
      deliveryGuyLatitude: (map['delivery_guy_latitude'] as num?)?.toDouble(),
      deliveryGuyLongitude: (map['delivery_guy_longitude'] as num?)?.toDouble(),
      customerName: map['customer_name']?.toString() ??
          map['customerName']?.toString() ??
          map['user_name']?.toString(),
      customerPhone: map['customer_phone']?.toString() ??
          map['customerPhone']?.toString() ??
          map['user_phone']?.toString() ??
          map['phone']?.toString(),
      shopName: map['shop_name']?.toString() ?? map['shopName']?.toString(),
      shopId: _parseInt(map['shop_id'] ?? map['shopId']),
      sellerIds: _parseIntList(map['seller_ids'] ?? map['sellerIds']),
      deliveryGuyName: map['delivery_guy_name']?.toString() ?? map['deliveryGuyName']?.toString(),
      deliveryGuyPhone: map['delivery_guy_phone']?.toString() ?? map['deliveryGuyPhone']?.toString(),
      items: map['items'] is List ? List<dynamic>.from(map['items'] as List) : const [],
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'user_id': userId,
        'total_amount': totalAmount,
        'transport_fee': transportFee,
        'delivery_fee_amount': deliveryFeeAmount,
        'delivery_fee_status': deliveryFeeStatus,
        if (courierName != null) 'courier_name': courierName,
        if (courierPhone != null) 'courier_phone': courierPhone,
        if (courierNotes != null) 'courier_notes': courierNotes,
        'delivery_address': deliveryAddress,
        'delivery_area': deliveryArea ?? deliveryAddress,
        'phone': phone,
        'payment_method': paymentMethod,
        'payment_status': paymentStatus,
        'order_status': status,
        'delivery_guy_id': deliveryGuyId,
        if (deliveryNotes != null) 'delivery_notes': deliveryNotes,
        if (deliveryLatitude != null) 'delivery_latitude': deliveryLatitude,
        if (deliveryLongitude != null) 'delivery_longitude': deliveryLongitude,
        if (deliveryGuyLatitude != null) 'delivery_guy_latitude': deliveryGuyLatitude,
        if (deliveryGuyLongitude != null) 'delivery_guy_longitude': deliveryGuyLongitude,
        'created_at': createdAt.toIso8601String(),
      };

  Order copyWith({
    int? id,
    int? userId,
    double? totalAmount,
    double? transportFee,
    String? deliveryAddress,
    String? deliveryArea,
    String? phone,
    String? paymentMethod,
    String? paymentStatus,
    String? status,
    int? deliveryGuyId,
    DateTime? createdAt,
    String? deliveryNotes,
    double? deliveryLatitude,
    double? deliveryLongitude,
    double? deliveryGuyLatitude,
    double? deliveryGuyLongitude,
    String? customerName,
    String? customerPhone,
    String? shopName,
    String? deliveryGuyName,
    String? deliveryGuyPhone,
    List<dynamic>? items,
  }) {
    return Order(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      totalAmount: totalAmount ?? this.totalAmount,
      transportFee: transportFee ?? this.transportFee,
      deliveryAddress: deliveryAddress ?? this.deliveryAddress,
      deliveryArea: deliveryArea ?? this.deliveryArea,
      phone: phone ?? this.phone,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      status: status ?? this.status,
      deliveryGuyId: deliveryGuyId ?? this.deliveryGuyId,
      createdAt: createdAt ?? this.createdAt,
      deliveryNotes: deliveryNotes ?? this.deliveryNotes,
      deliveryLatitude: deliveryLatitude ?? this.deliveryLatitude,
      deliveryLongitude: deliveryLongitude ?? this.deliveryLongitude,
      deliveryGuyLatitude: deliveryGuyLatitude ?? this.deliveryGuyLatitude,
      deliveryGuyLongitude: deliveryGuyLongitude ?? this.deliveryGuyLongitude,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      shopName: shopName ?? this.shopName,
      deliveryGuyName: deliveryGuyName ?? this.deliveryGuyName,
      deliveryGuyPhone: deliveryGuyPhone ?? this.deliveryGuyPhone,
      items: items ?? this.items,
    );
  }
}

class OrderItem {
  final int? id;
  final int orderId;
  final int productId;
  final int shopId;
  final int quantity;
  final double price;
  final String? productName;
  final String? productImage;
  final String? shopName;

  OrderItem({
    this.id,
    required this.orderId,
    required this.productId,
    required this.shopId,
    required this.quantity,
    required this.price,
    this.productName,
    this.productImage,
    this.shopName,
  });

  factory OrderItem.fromMap(Map<String, dynamic> map) {
    return OrderItem(
      id: map['id'],
      orderId: map['order_id'],
      productId: map['product_id'],
      shopId: map['shop_id'],
      quantity: map['quantity'],
      price: (map['price'] as num).toDouble(),
      productName: map['product_name'],
      productImage: map['product_image'],
      shopName: map['shop_name'],
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'order_id': orderId,
        'product_id': productId,
        'shop_id': shopId,
        'quantity': quantity,
        'price': price,
      };

  double get totalPrice => price * quantity;
}
