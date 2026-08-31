import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/product.dart';

class WishlistProvider with ChangeNotifier {
  final Set<int> _productIds = {};
  int? _userId;

  Set<int> get productIds => Set.unmodifiable(_productIds);

  bool isWishlisted(int? productId) =>
      productId != null && _productIds.contains(productId);

  List<Product> filterWishlisted(List<Product> products) =>
      products.where((p) => isWishlisted(p.id)).toList();

  Future<void> loadForUser(int? userId) async {
    _userId = userId;
    _productIds.clear();
    if (userId == null) {
      notifyListeners();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList('wishlist_user_$userId') ?? [];
    _productIds.addAll(raw.map(int.parse));
    notifyListeners();
  }

  Future<void> toggle(Product product) async {
    final id = product.id;
    final userId = _userId;
    if (id == null || userId == null) return;

    if (_productIds.contains(id)) {
      _productIds.remove(id);
    } else {
      _productIds.add(id);
    }
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'wishlist_user_$userId',
      _productIds.map((i) => i.toString()).toList(),
    );
  }

  void clear() {
    _productIds.clear();
    _userId = null;
    notifyListeners();
  }
}
