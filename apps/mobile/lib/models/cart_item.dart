class CartItem {
  final int? id;
  final int userId;
  final int productId;
  final String? catalogProductId;
  final String productName;
  final double price;
  final int quantity;
  final DateTime addedAt;
  final String? image;
  final int? shopId;
  final String? shopName;
  final String? orderUnit;
  final int? orderQuantity;

  CartItem({
    this.id,
    required this.userId,
    required this.productId,
    this.catalogProductId,
    required this.productName,
    required this.price,
    required this.quantity,
    required this.addedAt,
    this.image,
    this.shopId,
    this.shopName,
    this.orderUnit,
    this.orderQuantity,
  });

  factory CartItem.fromMap(Map<String, dynamic> map) {
    final rawProductId = map['product_id'];
    return CartItem(
      id: map['id'] is int ? map['id'] : int.tryParse('${map['id']}'),
      userId: map['user_id'] is int ? map['user_id'] : int.parse('${map['user_id']}'),
      productId: rawProductId is int ? rawProductId : int.parse('$rawProductId'),
      productName: (map['product_name'] as String?)?.trim().isNotEmpty == true
          ? map['product_name'] as String
          : 'Unknown Product',
      price: (map['item_price'] as num?)?.toDouble() ??
          (map['price'] as num?)?.toDouble() ??
          0.0,
      quantity: map['quantity'] is int ? map['quantity'] : int.parse('${map['quantity']}'),
      addedAt: DateTime.parse(map['created_at'].toString()),
      image: map['image'] as String?,
      shopId: map['shop_id'] is int
          ? map['shop_id'] as int
          : int.tryParse('${map['shop_id']}'),
      shopName: map['shop_name'] as String?,
      orderUnit: map['order_unit']?.toString(),
      orderQuantity: map['order_quantity'] is int
          ? map['order_quantity'] as int
          : int.tryParse('${map['order_quantity']}'),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'product_id': productId,
      'product_name': productName,
      'price': price,
      'image': image,
      'quantity': quantity,
      'created_at': addedAt.toIso8601String(),
    };
  }

  CartItem copyWith({
    int? id,
    int? userId,
    int? productId,
    String? catalogProductId,
    String? productName,
    double? price,
    int? quantity,
    DateTime? addedAt,
    String? image,
    int? shopId,
    String? shopName,
    String? orderUnit,
    int? orderQuantity,
  }) {
    return CartItem(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      productId: productId ?? this.productId,
      catalogProductId: catalogProductId ?? this.catalogProductId,
      productName: productName ?? this.productName,
      price: price ?? this.price,
      quantity: quantity ?? this.quantity,
      addedAt: addedAt ?? this.addedAt,
      image: image ?? this.image,
      shopId: shopId ?? this.shopId,
      shopName: shopName ?? this.shopName,
      orderUnit: orderUnit ?? this.orderUnit,
      orderQuantity: orderQuantity ?? this.orderQuantity,
    );
  }

  double get totalPrice {
    if ((orderUnit == 'carton' || orderUnit == 'dozen') &&
        orderQuantity != null &&
        orderQuantity! > 0) {
      final packs = (quantity / orderQuantity!).round();
      return price * (packs < 1 ? 1 : packs);
    }
    return price * quantity;
  }
}