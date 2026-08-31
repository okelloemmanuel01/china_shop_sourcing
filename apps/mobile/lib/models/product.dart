class Product {
  final int? id;
  final String? syncId;
  final int shopId;
  final int categoryId;
  final String name;
  final String? description;
  final double price;
  final double? discountPrice;
  final String? image;
  final int stockQuantity;
  final bool isPromoted;
  final bool isFlashSale;
  final DateTime createdAt;

  // Additional fields for display
  final String? shopName;
  final String? categoryName;
  /// `moq`, `carton`, or `dozen`
  final String? orderUnit;
  final int? orderQuantity;

  Product({
    this.id,
    this.syncId,
    required this.shopId,
    required this.categoryId,
    required this.name,
    this.description,
    required this.price,
    this.discountPrice,
    this.image,
    this.stockQuantity = 0,
    this.isPromoted = false,
    this.isFlashSale = false,
    required this.createdAt,
    this.shopName,
    this.categoryName,
    this.orderUnit,
    this.orderQuantity,
  });

  static bool _parsePromoted(dynamic raw) {
    if (raw == null) return false;
    if (raw is bool) return raw;
    if (raw is num) return raw == 1;
    if (raw is String) {
      final normalized = raw.trim().toLowerCase();
      return normalized == '1' || normalized == 'true';
    }
    return false;
  }

  factory Product.fromMap(Map<String, dynamic> map) {
    final rawId = map['id'];
    int? localId;
    String? syncId =
        map['sync_id']?.toString() ?? map['syncId']?.toString();
    if (rawId is int) {
      localId = rawId;
    } else if (rawId != null) {
      final asString = rawId.toString();
      final parsed = int.tryParse(asString);
      if (parsed != null) {
        localId = parsed;
      } else {
        syncId = syncId ?? asString;
      }
    }
    final price = _asDouble(map['price']) ?? 0;
    final discountPrice = _asDouble(map['discount_price']);
    final hasDiscount =
        discountPrice != null && discountPrice > 0 && discountPrice < price;
    final flashRaw = map['is_flash_sale'];
    final isFlashSale = flashRaw != null
        ? _parsePromoted(flashRaw)
        : hasDiscount;
    return Product(
      id: localId,
      syncId: syncId,
      shopId: _asInt(map['shop_id']) ?? 0,
      categoryId: _asInt(map['category_id']) ?? 0,
      name: map['name']?.toString() ?? '',
      description: map['description']?.toString(),
      price: price,
      discountPrice: discountPrice,
      image: map['image']?.toString(),
      stockQuantity: _asInt(map['stock_quantity']) ?? 0,
      isPromoted: _parsePromoted(map['is_promoted']),
      isFlashSale: isFlashSale,
      createdAt: _parseDateTime(map['created_at']),
      shopName: map['shop_name']?.toString(),
      categoryName: map['category_name']?.toString(),
      orderUnit: _parseOrderUnit(map['order_unit'] ?? map['orderUnit']),
      orderQuantity: _asInt(map['order_quantity'] ?? map['orderQuantity']),
    );
  }

  static String? _parseOrderUnit(dynamic raw) {
    final unit = raw?.toString().trim().toLowerCase();
    if (unit == 'moq' || unit == 'carton' || unit == 'dozen') return unit;
    return null;
  }

  static int? _asInt(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString());
  }

  static double? _asDouble(dynamic raw) {
    if (raw == null) return null;
    if (raw is double) return raw;
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString());
  }

  static DateTime _parseDateTime(dynamic raw) {
    if (raw == null) return DateTime.now();
    if (raw is DateTime) return raw;
    if (raw is String) {
      try {
        return DateTime.parse(raw);
      } catch (_) {
        return DateTime.now();
      }
    }
    try {
      return (raw as dynamic).toDate() as DateTime;
    } catch (_) {
      return DateTime.now();
    }
  }

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'],
      shopId: json['shop_id'],
      categoryId: json['category_id'],
      name: json['name'],
      description: json['description'],
      price: json['price'].toDouble(),
      discountPrice: json['discount_price']?.toDouble(),
      image: json['image'],
      stockQuantity: json['stock_quantity'] ?? 0,
      isPromoted: json['is_promoted'] == 1,
      isFlashSale: json['is_flash_sale'] == 1,
      createdAt: DateTime.parse(json['created_at']),
      shopName: json['shop_name'],
      categoryName: json['category_name'],
      orderUnit: _parseOrderUnit(json['order_unit'] ?? json['orderUnit']),
      orderQuantity: _asInt(json['order_quantity'] ?? json['orderQuantity']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'sync_id': syncId,
      'shop_id': shopId,
      'category_id': categoryId,
      'name': name,
      'description': description,
      'price': price,
      'discount_price': discountPrice,
      'image': image,
      'stock_quantity': stockQuantity,
      'is_promoted': isPromoted ? 1 : 0,
      'is_flash_sale': isFlashSale ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
      'order_unit': orderUnit,
      'order_quantity': orderQuantity,
    };
  }

  double get finalPrice => discountPrice ?? price;
  bool get hasDiscount => discountPrice != null && discountPrice! < price;
  bool get isPackPriced => orderUnit == 'carton' || orderUnit == 'dozen';

  int get packSize {
    if (orderQuantity != null && orderQuantity! > 0) return orderQuantity!;
    if (orderUnit == 'dozen') return 12;
    return 1;
  }

  int get minOrderQuantity {
    if (isPackPriced) return packSize;
    if (orderUnit == 'moq' && orderQuantity != null && orderQuantity! > 0) {
      return orderQuantity!;
    }
    return 1;
  }

  int get orderStep => isPackPriced ? packSize : 1;

  int packCount(int quantity) {
    if (!isPackPriced || packSize < 1) return quantity;
    final packs = (quantity / packSize).round();
    return packs < 1 ? 1 : packs;
  }

  double lineTotal(int quantity) {
    if (isPackPriced) return finalPrice * packCount(quantity);
    return finalPrice * quantity;
  }

  int adjustQuantity(int current, int direction) {
    final next = current + direction * orderStep;
    if (next < minOrderQuantity) return minOrderQuantity;
    return next;
  }

  String? get orderUnitLabel {
    if (orderUnit == null || orderQuantity == null || orderQuantity! < 1) {
      return null;
    }
    if (orderUnit == 'carton') return 'Carton · $orderQuantity';
    if (orderUnit == 'dozen') return 'Dozen · $orderQuantity';
    return 'MOQ · $orderQuantity';
  }

  String? get pricePackLabel {
    if (orderUnit == 'carton') return ' / carton of $packSize';
    if (orderUnit == 'dozen') return ' / dozen of $packSize';
    return null;
  }

  String? get catalogProductId {
    final sync = syncId?.trim();
    if (sync != null && sync.isNotEmpty) return sync;
    if (id != null) return id.toString();
    return null;
  }

  int get cartProductKey {
    if (id != null) return id!;
    final catalog = catalogProductId;
    if (catalog != null) return catalog.hashCode & 0x7fffffff;
    return name.hashCode & 0x7fffffff;
  }

  Product copyWith({
    int? id,
    String? syncId,
    int? shopId,
    int? categoryId,
    String? name,
    String? description,
    double? price,
    double? discountPrice,
    String? image,
    int? stockQuantity,
    bool? isPromoted,
    bool? isFlashSale,
    DateTime? createdAt,
    String? shopName,
    String? categoryName,
    String? orderUnit,
    int? orderQuantity,
  }) {
    return Product(
      id: id ?? this.id,
      syncId: syncId ?? this.syncId,
      shopId: shopId ?? this.shopId,
      categoryId: categoryId ?? this.categoryId,
      name: name ?? this.name,
      description: description ?? this.description,
      price: price ?? this.price,
      discountPrice: discountPrice ?? this.discountPrice,
      image: image ?? this.image,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      isPromoted: isPromoted ?? this.isPromoted,
      isFlashSale: isFlashSale ?? this.isFlashSale,
      createdAt: createdAt ?? this.createdAt,
      shopName: shopName ?? this.shopName,
      categoryName: categoryName ?? this.categoryName,
      orderUnit: orderUnit ?? this.orderUnit,
      orderQuantity: orderQuantity ?? this.orderQuantity,
    );
  }
}