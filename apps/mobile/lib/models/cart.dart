class CartItem {
  final int? id;
  final int userId;
  final int productId;
  final int quantity;
  final DateTime createdAt;

  // Additional fields for display
  final String? productName;
  final double? productPrice;
  final double? discountPrice;
  final String? productImage;
  final String? shopName;

  CartItem({
    this.id,
    required this.userId,
    required this.productId,
    required this.quantity,
    required this.createdAt,
    this.productName,
    this.productPrice,
    this.discountPrice,
    this.productImage,
    this.shopName,
  });

  factory CartItem.fromMap(Map<String, dynamic> map) {
    return CartItem(
      id: map['id'],
      userId: map['user_id'],
      productId: map['product_id'],
      quantity: map['quantity'],
      createdAt: DateTime.parse(map['created_at']),
      productName: map['product_name'],
      productPrice: map['product_price']?.toDouble(),
      discountPrice: map['discount_price']?.toDouble(),
      productImage: map['product_image'],
      shopName: map['shop_name'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'product_id': productId,
      'quantity': quantity,
      'created_at': createdAt.toIso8601String(),
    };
  }

  double get finalPrice => discountPrice ?? productPrice ?? 0.0;
  double get totalPrice => finalPrice * quantity;
}

class Cart {
  final List<CartItem> items;
  final double totalAmount;

  Cart({
    required this.items,
    required this.totalAmount,
  });

  factory Cart.fromJson(Map<String, dynamic> json) {
    return Cart(
      items: (json['items'] as List).map((item) => CartItem.fromMap(item)).toList(),
      totalAmount: json['total_amount']?.toDouble() ?? 0.0,
    );
  }
}