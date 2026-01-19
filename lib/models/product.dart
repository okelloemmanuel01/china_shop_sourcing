import 'dart:convert';

class Product {
  final int id;
  final String name;
  final String slug;
  final String description;
  final double price;
  final double? salePrice;
  final int stock;
  final String sku;
  final List<String> images;
  final List<String>? sizes;
  final List<String>? colors;
  final int categoryId;
  final int shopId;
  final bool isActive;
  final bool isFeatured;
  final Category? category;

  Product({
    required this.id,
    required this.name,
    required this.slug,
    required this.description,
    required this.price,
    this.salePrice,
    required this.stock,
    required this.sku,
    required this.images,
    this.sizes,
    this.colors,
    required this.categoryId,
    required this.shopId,
    required this.isActive,
    required this.isFeatured,
    this.category,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    try {
      return Product(
        id: json['id'],
        name: json['name'],
        slug: json['slug'],
        description: json['description'],
        price: double.parse(json['price'].toString()),
        salePrice: json['sale_price'] != null ? double.parse(json['sale_price'].toString()) : null,
        stock: json['stock'],
        sku: json['sku'],
        images: Product._parseImages(json['images']),
        sizes: Product._parseStringList(json['sizes']),
        colors: Product._parseStringList(json['colors']),
        categoryId: json['category_id'],
        shopId: json['shop_id'],
        isActive: json['is_active'],
        isFeatured: json['is_featured'],
        category: json['category'] != null ? Category.fromJson(json['category']) : null,
      );
    } catch (e) {
      print('Error parsing product: $e');
      print('JSON: $json');
      rethrow;
    }
  }

  double get currentPrice => salePrice ?? price;

  static List<String> _parseImages(dynamic images) {
    if (images == null) return [];
    if (images is List) return List<String>.from(images);
    if (images is String) {
      // Handle empty string
      if (images.trim().isEmpty) return [];
      
      try {
        // Try to parse as JSON string first
        final decoded = jsonDecode(images);
        if (decoded is List) {
          return List<String>.from(decoded);
        } else if (decoded is String) {
          return [decoded];
        }
        return [decoded.toString()];
      } catch (e) {
        // If JSON parsing fails, check if it looks like a file path
        if (images.contains('/') || images.contains('\\')) {
          return [images];
        }
        // Otherwise return empty list for invalid data
        return [];
      }
    }
    return [];
  }

  static List<String>? _parseStringList(dynamic data) {
    if (data == null) return null;
    if (data is List) return List<String>.from(data);
    if (data is String) {
      // Handle empty string
      if (data.trim().isEmpty) return null;
      
      try {
        final decoded = jsonDecode(data);
        if (decoded is List) {
          return List<String>.from(decoded);
        } else if (decoded is String) {
          return [decoded];
        }
        return [decoded.toString()];
      } catch (e) {
        // If JSON parsing fails, treat as single item
        return [data];
      }
    }
    return null;
  }
}

class Category {
  final int id;
  final String name;
  final String slug;

  Category({
    required this.id,
    required this.name,
    required this.slug,
  });

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: json['id'],
      name: json['name'],
      slug: json['slug'],
    );
  }
}