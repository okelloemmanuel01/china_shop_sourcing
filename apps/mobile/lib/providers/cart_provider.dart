import 'package:flutter/foundation.dart';
import '../models/cart_item.dart';
import '../models/product.dart';
import '../services/database_service.dart';
import '../utils/cart_shop_validation.dart';
import '../services/pikup_api_service.dart';

class CartProvider with ChangeNotifier {
  List<CartItem> _cartItems = [];
  bool _isLoading = false;
  String? _lastError;
  int? _activeUserId;

  bool get _useMemoryCart =>
      kIsWeb || PikUpApiService.instance.isConfigured;

  bool _sameCartProduct(CartItem left, CartItem right) {
    final leftCatalog = left.catalogProductId?.trim();
    final rightCatalog = right.catalogProductId?.trim();
    if (leftCatalog != null &&
        leftCatalog.isNotEmpty &&
        rightCatalog != null &&
        rightCatalog.isNotEmpty) {
      return leftCatalog == rightCatalog;
    }
    return left.productId == right.productId;
  }

  List<CartItem> get items => _cartItems;
  List<CartItem> get cartItems => _cartItems;
  bool get isLoading => _isLoading;
  String? get lastError => _lastError;
  int get itemCount => _cartItems.fold(0, (sum, item) => sum + item.quantity);
  double get totalAmount =>
      _cartItems.fold(0.0, (sum, item) => sum + item.totalPrice);

  static const _cartSelectSql = '''
    SELECT c.id, c.user_id, c.product_id, c.quantity, c.created_at,
           COALESCE(c.product_name, p.name) as product_name,
           COALESCE(c.price, p.discount_price, p.price) as item_price,
           COALESCE(c.image, p.image) as image,
           COALESCE(c.shop_id, p.shop_id) as shop_id,
           COALESCE(c.shop_name, s.name) as shop_name
    FROM cart c
    LEFT JOIN products p ON c.product_id = p.id
    LEFT JOIN shops s ON COALESCE(c.shop_id, p.shop_id) = s.id
    WHERE c.user_id = ?
    ORDER BY c.created_at DESC
  ''';

  /// Reassign in-memory cart rows when the local user id is migrated to the API id.
  void migrateUserId(int oldUserId, int newUserId) {
    if (oldUserId == newUserId || !_useMemoryCart) return;
    var changed = false;
    for (var i = 0; i < _cartItems.length; i++) {
      if (_cartItems[i].userId == oldUserId) {
        _cartItems[i] = _cartItems[i].copyWith(userId: newUserId);
        changed = true;
      }
    }
    if (_activeUserId == oldUserId) {
      _activeUserId = newUserId;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  Future<void> loadCart(int userId) async {
    _activeUserId = userId;
    if (_useMemoryCart) {
      _cartItems = _cartItems.where((item) => item.userId == userId).toList();
      notifyListeners();
      return;
    }

    final showSpinner = _cartItems.isEmpty;
    if (showSpinner) {
      _isLoading = true;
      notifyListeners();
    }

    try {
      if (kIsWeb) {
        _cartItems = _cartItems.where((item) => item.userId == userId).toList();
      } else {
        final db = await DatabaseService.instance.database;
        final result = await db.rawQuery(_cartSelectSql, [userId]);
        _cartItems = result.map((map) => CartItem.fromMap(map)).toList();

        var backfilled = false;
        for (final item in _cartItems) {
          if (item.id == null || item.productName != 'Unknown Product') {
            continue;
          }
          final productRows = await db.query(
            'products',
            where: 'id = ?',
            whereArgs: [item.productId],
          );
          if (productRows.isEmpty) continue;
          final product = productRows.first;
          await db.update(
            'cart',
            {
              'product_name': product['name'],
              'price': product['discount_price'] ?? product['price'],
              'image': product['image'],
            },
            where: 'id = ?',
            whereArgs: [item.id],
          );
          backfilled = true;
        }
        if (backfilled) {
          final refreshed = await db.rawQuery(_cartSelectSql, [userId]);
          _cartItems = refreshed.map((map) => CartItem.fromMap(map)).toList();
        }
      }
    } catch (e) {
      debugPrint('Error loading cart: $e');
      _cartItems = [];
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> addToCart(CartItem cartItem) async {
    _lastError = null;
    try {
      final newShopId = cartItem.shopId ??
          (_useMemoryCart ? null : await _getProductShopId(cartItem.productId));
      final newShopName =
          cartItem.shopName ??
          (newShopId != null ? await _getShopName(newShopId) : null);
      final cartShopId = await getCurrentCartShopId();

      if (cartShopId != null &&
          newShopId != null &&
          cartShopId != newShopId) {
        final currentShopName =
            await _getShopName(cartShopId) ??
            await getCurrentCartShopName() ??
            'the current shop';
        _lastError =
            'Your cart already has items from $currentShopName. '
            'You can only order from one shop at a time.';
        debugPrint(_lastError);
        return false;
      }

      final itemToSave = cartItem.copyWith(
        shopId: newShopId ?? cartItem.shopId,
        shopName: newShopName ?? cartItem.shopName,
      );

      if (_useMemoryCart) {
        _activeUserId = itemToSave.userId;
        final existingIndex = _cartItems.indexWhere(
          (item) =>
              item.userId == itemToSave.userId &&
              _sameCartProduct(item, itemToSave),
        );

        if (existingIndex >= 0) {
          _cartItems[existingIndex] = _cartItems[existingIndex].copyWith(
            quantity: _cartItems[existingIndex].quantity + itemToSave.quantity,
            productName: itemToSave.productName,
            price: itemToSave.price,
            image: itemToSave.image,
            shopId: itemToSave.shopId,
            shopName: itemToSave.shopName,
            orderUnit: itemToSave.orderUnit,
            orderQuantity: itemToSave.orderQuantity,
            catalogProductId: itemToSave.catalogProductId,
          );
        } else {
          _cartItems.insert(
            0,
            itemToSave.copyWith(
              id: DateTime.now().millisecondsSinceEpoch,
            ),
          );
        }
        notifyListeners();
        return true;
      }

      if (kIsWeb) {
        final existingIndex = _cartItems.indexWhere(
          (item) => item.productId == itemToSave.productId,
        );

        if (existingIndex >= 0) {
          _cartItems[existingIndex] = _cartItems[existingIndex].copyWith(
            quantity: _cartItems[existingIndex].quantity + itemToSave.quantity,
            productName: itemToSave.productName,
            price: itemToSave.price,
            image: itemToSave.image,
            shopId: itemToSave.shopId,
            shopName: itemToSave.shopName,
            orderUnit: itemToSave.orderUnit,
            orderQuantity: itemToSave.orderQuantity,
          );
        } else {
          _cartItems.add(itemToSave.copyWith(
            id: DateTime.now().millisecondsSinceEpoch,
          ));
        }
        notifyListeners();
        return true;
      }

      final db = await DatabaseService.instance.database;
      final existing = await db.query(
        'cart',
        where: 'user_id = ? AND product_id = ?',
        whereArgs: [itemToSave.userId, itemToSave.productId],
      );

      if (existing.isNotEmpty) {
        final newQuantity =
            (existing.first['quantity'] as int) + itemToSave.quantity;
        final cartId = existing.first['id'] as int;
        await db.update(
          'cart',
          {
            'quantity': newQuantity,
            'product_name': itemToSave.productName,
            'price': itemToSave.price,
            'image': itemToSave.image,
            'shop_id': itemToSave.shopId,
            'shop_name': itemToSave.shopName,
          },
          where: 'user_id = ? AND product_id = ?',
          whereArgs: [itemToSave.userId, itemToSave.productId],
        );
        _applyCartItemUpdate(
          cartId: cartId,
          cartItem: itemToSave,
          quantity: newQuantity,
        );
      } else {
        final cartId = await db.insert('cart', {
          'user_id': itemToSave.userId,
          'product_id': itemToSave.productId,
          'product_name': itemToSave.productName,
          'price': itemToSave.price,
          'image': itemToSave.image,
          'shop_id': itemToSave.shopId,
          'shop_name': itemToSave.shopName,
          'quantity': itemToSave.quantity,
          'created_at': DateTime.now().toIso8601String(),
        });
        _cartItems.insert(
          0,
          itemToSave.copyWith(id: cartId),
        );
        notifyListeners();
      }

      return true;
    } catch (e) {
      _lastError = 'Could not add item to cart.';
      debugPrint('Error adding to cart: $e');
      return false;
    }
  }

  void _applyCartItemUpdate({
    required int cartId,
    required CartItem cartItem,
    required int quantity,
  }) {
    final index = _cartItems.indexWhere((item) => item.id == cartId);
    final updated = cartItem.copyWith(id: cartId, quantity: quantity);
    if (index >= 0) {
      _cartItems[index] = updated;
    } else {
      _cartItems.insert(0, updated);
    }
    notifyListeners();
  }

  Future<bool> updateQuantity(int cartId, int quantity) async {
    try {
      if (_useMemoryCart) {
        final index = _cartItems.indexWhere((item) => item.id == cartId);
        if (index >= 0) {
          if (quantity <= 0) {
            _cartItems.removeAt(index);
          } else {
            _cartItems[index] = _cartItems[index].copyWith(quantity: quantity);
          }
          notifyListeners();
        }
        return true;
      }

      final db = await DatabaseService.instance.database;
      if (quantity <= 0) {
        await db.delete('cart', where: 'id = ?', whereArgs: [cartId]);
        _cartItems.removeWhere((item) => item.id == cartId);
        notifyListeners();
      } else {
        await db.update(
          'cart',
          {'quantity': quantity},
          where: 'id = ?',
          whereArgs: [cartId],
        );
        final index = _cartItems.indexWhere((item) => item.id == cartId);
        if (index >= 0) {
          _cartItems[index] = _cartItems[index].copyWith(quantity: quantity);
          notifyListeners();
        }
      }
      return true;
    } catch (e) {
      debugPrint('Error updating cart quantity: $e');
      return false;
    }
  }

  Future<bool> removeFromCart(int cartId) async {
    try {
      if (_useMemoryCart) {
        _cartItems.removeWhere((item) => item.id == cartId);
        notifyListeners();
        return true;
      }

      final db = await DatabaseService.instance.database;
      await db.delete('cart', where: 'id = ?', whereArgs: [cartId]);
      _cartItems.removeWhere((item) => item.id == cartId);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error removing from cart: $e');
      return false;
    }
  }

  Future<bool> clearCart() async {
    try {
      if (_useMemoryCart) {
        if (_activeUserId != null) {
          _cartItems.removeWhere((item) => item.userId == _activeUserId);
        } else {
          _cartItems.clear();
        }
        notifyListeners();
        return true;
      }

      if (kIsWeb) {
        _cartItems.clear();
        notifyListeners();
        return true;
      }

      final db = await DatabaseService.instance.database;
      if (_cartItems.isNotEmpty) {
        await db.delete('cart',
            where: 'user_id = ?', whereArgs: [_cartItems.first.userId]);
      }
      _cartItems.clear();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error clearing cart: $e');
      return false;
    }
  }

  void resetSession() {
    _cartItems = [];
    _activeUserId = null;
    _isLoading = false;
    _lastError = null;
    notifyListeners();
  }

  bool isInCartProduct(Product product) {
    final catalog = product.catalogProductId;
    return _cartItems.any(
      (item) =>
          (catalog != null &&
              item.catalogProductId != null &&
              item.catalogProductId == catalog) ||
          (product.id != null && item.productId == product.id),
    );
  }

  bool isInCart(int productId) {
    return _cartItems.any((item) => item.productId == productId);
  }

  CartItem? getCartItem(int productId) {
    try {
      return _cartItems.firstWhere((item) => item.productId == productId);
    } catch (_) {
      return null;
    }
  }

  Future<SingleShopValidation> validateSingleShop() async {
    if (_cartItems.isEmpty) {
      return const SingleShopValidation(isValid: true);
    }

    final shopNamesById = <int, String>{};
    for (final item in _cartItems) {
      final shopId = item.shopId ?? await _getProductShopId(item.productId);
      if (shopId == null) continue;
      shopNamesById[shopId] =
          item.shopName ?? await _getShopName(shopId) ?? 'Shop #$shopId';
    }

    if (shopNamesById.isEmpty) {
      return const SingleShopValidation(isValid: true);
    }

    return SingleShopValidation(
      isValid: shopNamesById.length <= 1,
      shopId: shopNamesById.length == 1 ? shopNamesById.keys.first : null,
      shopName: shopNamesById.length == 1 ? shopNamesById.values.first : null,
      shopNames: shopNamesById.values.toList(),
    );
  }

  Future<List<Product>> getSameShopSuggestions({
    int limit = 8,
    List<Product>? catalog,
  }) async {
    final shopId = await getCurrentCartShopId();
    if (shopId == null) return [];

    final cartProductIds =
        _cartItems.map((item) => item.productId).toSet();
    final cartCatalogIds = _cartItems
        .map((item) => item.catalogProductId?.trim())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();

    List<Product> filterCatalog(List<Product> source) {
      final filtered = source
          .where(
            (p) =>
                p.shopId == shopId &&
                !cartProductIds.contains(p.cartProductKey) &&
                (p.catalogProductId == null ||
                    !cartCatalogIds.contains(p.catalogProductId)),
          )
          .toList();
      filtered.sort((a, b) {
        if (a.isPromoted != b.isPromoted) {
          return a.isPromoted ? -1 : 1;
        }
        return b.createdAt.compareTo(a.createdAt);
      });
      return filtered.take(limit).toList();
    }

    if (catalog != null && catalog.isNotEmpty) {
      final fromCatalog = filterCatalog(catalog);
      if (fromCatalog.isNotEmpty) return fromCatalog;
    }

    if (kIsWeb) return [];

    try {
      final db = await DatabaseService.instance.database;
      final rows = await db.rawQuery('''
        SELECT p.*, s.name as shop_name, c.name as category_name
        FROM products p
        LEFT JOIN shops s ON p.shop_id = s.id
        LEFT JOIN categories c ON p.category_id = c.id
        WHERE p.shop_id = ?
        ORDER BY p.is_promoted DESC, p.created_at DESC
        LIMIT ?
      ''', [shopId, limit + cartProductIds.length]);

      return filterCatalog(rows.map((map) => Product.fromMap(map)).toList());
    } catch (e) {
      debugPrint('Error loading same-shop suggestions: $e');
      return [];
    }
  }

  Future<int?> _getProductShopId(int productId) async {
    if (kIsWeb) return null;

    try {
      final db = await DatabaseService.instance.database;
      final result = await db.query(
        'products',
        columns: ['shop_id'],
        where: 'id = ?',
        whereArgs: [productId],
      );

      if (result.isNotEmpty) {
        return result.first['shop_id'] as int;
      }
      return null;
    } catch (e) {
      debugPrint('Error getting product shop ID: $e');
      return null;
    }
  }

  Future<String?> _getShopName(int shopId) async {
    if (kIsWeb) return null;
    try {
      final db = await DatabaseService.instance.database;
      final rows = await db.query(
        'shops',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [shopId],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return rows.first['name'] as String?;
    } catch (e) {
      debugPrint('Error getting shop name: $e');
      return null;
    }
  }

  Future<int?> getCurrentCartShopId() async {
    if (_cartItems.isEmpty) return null;
    for (final item in _cartItems) {
      if (item.shopId != null) return item.shopId;
    }
    final validation = await validateSingleShop();
    return validation.shopId;
  }

  Future<String?> getCurrentCartShopName() async {
    for (final item in _cartItems) {
      final name = item.shopName?.trim();
      if (name != null && name.isNotEmpty) return name;
    }
    final validation = await validateSingleShop();
    return validation.shopName;
  }
}
