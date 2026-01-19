import 'product.dart';

class CartItem {
  final int id;
  final int userId;
  final int productId;
  final int quantity;
  final String? size;
  final String? color;
  final Product? product;

  CartItem({
    required this.id,
    required this.userId,
    required this.productId,
    required this.quantity,
    this.size,
    this.color,
    this.product,
  });

  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      id: json['id'],
      userId: json['user_id'],
      productId: json['product_id'],
      quantity: json['quantity'],
      size: json['size'],
      color: json['color'],
      product: json['product'] != null ? Product.fromJson(json['product']) : null,
    );
  }

  double get total => (product?.currentPrice ?? 0) * quantity;
}

class Cart {
  final List<CartItem> items;
  final double total;

  Cart({
    required this.items,
    required this.total,
  });

  factory Cart.fromJson(Map<String, dynamic> json) {
    return Cart(
      items: (json['items'] as List).map((item) => CartItem.fromJson(item)).toList(),
      total: double.parse(json['total'].toString()),
    );
  }
}