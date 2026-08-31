import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/user.dart';
import '../models/product.dart';
import '../models/cart.dart';
import '../models/category.dart' as models;

class ApiService {
  static const String baseUrl = 'https://campusshoppers.com/api';
  static const _storage = FlutterSecureStorage();
  static const Duration _timeout = Duration(seconds: 30);

  /// Helper to safely parse JSON response body, throwing a useful error.
  static dynamic _parseJson(http.Response response) {
    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw Exception('Server returned invalid JSON (${response.statusCode})');
    }
  }

  static Future<String?> getToken() async {
    return await _storage.read(key: 'auth_token');
  }

  static Future<void> setToken(String token) async {
    await _storage.write(key: 'auth_token', value: token);
  }

  static Future<void> removeToken() async {
    await _storage.delete(key: 'auth_token');
  }

  static Future<Map<String, String>> getHeaders() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'X-Requested-With': 'XMLHttpRequest',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  // Authentication
  static Future<Map<String, dynamic>> register(String name, String email, String password, String passwordConfirmation) async {
    final response = await http.post(
      Uri.parse('$baseUrl/register'),
      headers: await getHeaders(),
      body: jsonEncode({
        'name': name,
        'email': email,
        'password': password,
        'password_confirmation': passwordConfirmation,
      }),
    ).timeout(_timeout);

    if (response.statusCode == 201 || response.statusCode == 200) {
      final data = _parseJson(response) as Map<String, dynamic>;
      if (data['token'] != null) {
        await setToken(data['token']);
      }
      return data;
    } else {
      final errorData = _parseJson(response) as Map<String, dynamic>;
      throw Exception(errorData['message'] ?? 'Registration failed (${response.statusCode})');
    }
  }

  static Future<Map<String, dynamic>> login(String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/login'),
      headers: await getHeaders(),
      body: jsonEncode({
        'email': email,
        'password': password,
      }),
    ).timeout(_timeout);

    if (response.statusCode == 200) {
      final data = _parseJson(response) as Map<String, dynamic>;
      if (data['token'] != null) {
        await setToken(data['token']);
      }
      return data;
    } else {
      final errorData = _parseJson(response) as Map<String, dynamic>;
      throw Exception(errorData['message'] ?? 'Login failed (${response.statusCode})');
    }
  }

  static Future<void> logout() async {
    try {
      await http.post(
        Uri.parse('$baseUrl/logout'),
        headers: await getHeaders(),
      ).timeout(_timeout);
    } catch (_) {
      // Server may be unreachable — still clear local token
    } finally {
      await removeToken();
    }
  }

  // Password Reset
  static Future<Map<String, dynamic>> forgotPassword(String email) async {
    final response = await http.post(
      Uri.parse('$baseUrl/forgot-password'),
      headers: await getHeaders(),
      body: jsonEncode({'email': email}),
    ).timeout(_timeout);

    if (response.statusCode == 200) {
      return _parseJson(response) as Map<String, dynamic>;
    } else {
      final errorData = _parseJson(response) as Map<String, dynamic>;
      throw Exception(errorData['message'] ?? 'Failed to send reset email (${response.statusCode})');
    }
  }

  static Future<Map<String, dynamic>> resetPassword(String email, String token, String password, String passwordConfirmation) async {
    final response = await http.post(
      Uri.parse('$baseUrl/reset-password'),
      headers: await getHeaders(),
      body: jsonEncode({
        'email': email,
        'token': token,
        'password': password,
        'password_confirmation': passwordConfirmation,
      }),
    ).timeout(_timeout);

    if (response.statusCode == 200) {
      return _parseJson(response) as Map<String, dynamic>;
    } else {
      final errorData = _parseJson(response) as Map<String, dynamic>;
      throw Exception(errorData['message'] ?? 'Password reset failed (${response.statusCode})');
    }
  }

  // Products
  static Future<List<Product>> getProducts({String? category, String? search, int page = 1}) async {
    final queryParams = <String, String>{
      'page': page.toString(),
      if (category != null) 'category': category,
      if (search != null) 'search': search,
    };

    final uri = Uri.parse('$baseUrl/products').replace(queryParameters: queryParams);
    final response = await http.get(uri, headers: await getHeaders()).timeout(_timeout);

    if (response.statusCode == 200) {
      final data = _parseJson(response) as Map<String, dynamic>;
      final list = data['data'] as List? ?? [];
      return list.map((item) => Product.fromJson(item as Map<String, dynamic>)).toList();
    } else {
      throw Exception('Failed to load products (${response.statusCode})');
    }
  }

  static Future<Product> getProduct(int id) async {
    final response = await http.get(
      Uri.parse('$baseUrl/products/$id'),
      headers: await getHeaders(),
    );

    if (response.statusCode == 200) {
      return Product.fromJson(jsonDecode(response.body));
    } else {
      throw Exception('Failed to load product');
    }
  }

  // Categories
  static Future<List<models.Category>> getCategories() async {
    final response = await http.get(
      Uri.parse('$baseUrl/categories'),
      headers: await getHeaders(),
    ).timeout(_timeout);

    if (response.statusCode == 200) {
      final parsed = _parseJson(response);
      // Support both {data: [...]} and direct [...] response formats
      final list = parsed is List ? parsed : (parsed as Map<String, dynamic>)['data'] as List? ?? [];
      return list.map((item) => models.Category.fromJson(item as Map<String, dynamic>)).toList();
    } else {
      throw Exception('Failed to load categories (${response.statusCode})');
    }
  }

  // Cart
  static Future<Cart> getCart() async {
    final response = await http.get(
      Uri.parse('$baseUrl/cart'),
      headers: await getHeaders(),
    );

    if (response.statusCode == 200) {
      return Cart.fromJson(jsonDecode(response.body));
    } else {
      throw Exception('Failed to load cart');
    }
  }

  static Future<void> addToCart(int productId, int quantity, {String? size, String? color}) async {
    final response = await http.post(
      Uri.parse('$baseUrl/cart/add'),
      headers: await getHeaders(),
      body: jsonEncode({
        'product_id': productId,
        'quantity': quantity,
        if (size != null) 'size': size,
        if (color != null) 'color': color,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to add to cart');
    }
  }

  static Future<void> updateCartItem(int cartId, int quantity) async {
    final response = await http.patch(
      Uri.parse('$baseUrl/cart/$cartId'),
      headers: await getHeaders(),
      body: jsonEncode({'quantity': quantity}),
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to update cart item');
    }
  }

  static Future<void> removeFromCart(int cartId) async {
    final response = await http.delete(
      Uri.parse('$baseUrl/cart/$cartId'),
      headers: await getHeaders(),
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to remove from cart');
    }
  }

  // Checkout
  static Future<void> checkout(Map<String, dynamic> orderData) async {
    final response = await http.post(
      Uri.parse('$baseUrl/checkout'),
      headers: await getHeaders(),
      body: jsonEncode(orderData),
    );

    if (response.statusCode != 200) {
      throw Exception('Checkout failed');
    }
  }

  // Admin APIs
  static Future<Map<String, dynamic>> getAdminDashboard() async {
    final response = await http.get(
      Uri.parse('$baseUrl/admin/dashboard'),
      headers: await getHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load admin dashboard');
    }
  }

  static Future<Map<String, dynamic>> getAdminShops({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/admin/shops?page=$page'),
      headers: await getHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load shops');
    }
  }

  static Future<Map<String, dynamic>> getAdminOrders({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/admin/orders?page=$page'),
      headers: await getHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load orders');
    }
  }

  // Vendor APIs
  static Future<Map<String, dynamic>> getVendorDashboard() async {
    final response = await http.get(
      Uri.parse('$baseUrl/vendor/dashboard'),
      headers: await getHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load vendor dashboard');
    }
  }

  static Future<Map<String, dynamic>> getVendorProducts({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/vendor/products?page=$page'),
      headers: await getHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load vendor products');
    }
  }

  static Future<Map<String, dynamic>> getVendorOrders({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/vendor/orders?page=$page'),
      headers: await getHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load vendor orders');
    }
  }

  // Shop APIs
  static Future<Map<String, dynamic>> getShops({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/shops?page=$page'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load shops');
    }
  }

  static Future<Map<String, dynamic>> getShop(int id) async {
    final response = await http.get(
      Uri.parse('$baseUrl/shops/$id'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load shop');
    }
  }

  // Wishlist APIs
  static Future<Map<String, dynamic>> getWishlist({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/wishlist?page=$page'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load wishlist');
    }
  }

  static Future<void> toggleWishlist(int productId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/products/$productId/wishlist'),
      headers: await getHeaders(),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to toggle wishlist');
    }
  }

  // Rating APIs
  static Future<void> rateProduct(int productId, int rating, String? comment) async {
    final response = await http.post(
      Uri.parse('$baseUrl/products/$productId/rate'),
      headers: await getHeaders(),
      body: jsonEncode({
        'rating': rating,
        'comment': comment,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to rate product');
    }
  }

  static Future<Map<String, dynamic>> getProductRatings(int productId, {int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/products/$productId/ratings?page=$page'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load ratings');
    }
  }

  // Like APIs
  static Future<Map<String, dynamic>> toggleLike(int productId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/products/$productId/like'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to toggle like');
    }
  }

  static Future<Map<String, dynamic>> getLikes({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/likes?page=$page'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load likes');
    }
  }

  // Profile APIs
  static Future<Map<String, dynamic>> getProfile() async {
    final response = await http.get(
      Uri.parse('$baseUrl/profile'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load profile');
    }
  }

  static Future<void> updateProfile(String name, String email, String? password) async {
    final response = await http.put(
      Uri.parse('$baseUrl/profile'),
      headers: await getHeaders(),
      body: jsonEncode({
        'name': name,
        'email': email,
        if (password != null) 'password': password,
        if (password != null) 'password_confirmation': password,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to update profile');
    }
  }

  // Notification APIs
  static Future<Map<String, dynamic>> getNotifications({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/notifications?page=$page'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load notifications');
    }
  }

  static Future<void> markNotificationAsRead(int id) async {
    final response = await http.post(
      Uri.parse('$baseUrl/notifications/$id/read'),
      headers: await getHeaders(),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to mark notification as read');
    }
  }

  static Future<void> markAllNotificationsAsRead() async {
    final response = await http.post(
      Uri.parse('$baseUrl/notifications/read-all'),
      headers: await getHeaders(),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to mark all notifications as read');
    }
  }

  static Future<Map<String, dynamic>> getUnreadNotificationCount() async {
    final response = await http.get(
      Uri.parse('$baseUrl/notifications/count'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to get notification count');
    }
  }

  // Food APIs
  static Future<Map<String, dynamic>> getRestaurants({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/food/restaurants?page=$page'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load restaurants');
    }
  }

  static Future<Map<String, dynamic>> getRestaurant(int id) async {
    final response = await http.get(
      Uri.parse('$baseUrl/food/restaurants/$id'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load restaurant');
    }
  }

  static Future<Map<String, dynamic>> getMenuItems({int? restaurantId, String? search, int page = 1}) async {
    final queryParams = <String, String>{
      'page': page.toString(),
      if (restaurantId != null) 'restaurant_id': restaurantId.toString(),
      if (search != null) 'search': search,
    };
    final uri = Uri.parse('$baseUrl/food/menu-items').replace(queryParameters: queryParams);
    final response = await http.get(uri, headers: await getHeaders());
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load menu items');
    }
  }

  static Future<List<dynamic>> getCampuses() async {
    final response = await http.get(
      Uri.parse('$baseUrl/food/campuses'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load campuses');
    }
  }

  // Food Cart APIs
  static Future<Map<String, dynamic>> getFoodCart() async {
    final response = await http.get(
      Uri.parse('$baseUrl/food-cart'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load food cart');
    }
  }

  static Future<void> addToFoodCart(int menuItemId, int quantity, {String? specifications}) async {
    final response = await http.post(
      Uri.parse('$baseUrl/food-cart/add'),
      headers: await getHeaders(),
      body: jsonEncode({
        'menu_item_id': menuItemId,
        'quantity': quantity,
        if (specifications != null) 'specifications': specifications,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to add to food cart');
    }
  }

  static Future<void> updateFoodCartItem(int cartId, int quantity) async {
    final response = await http.patch(
      Uri.parse('$baseUrl/food-cart/$cartId'),
      headers: await getHeaders(),
      body: jsonEncode({'quantity': quantity}),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to update food cart item');
    }
  }

  static Future<void> removeFromFoodCart(int cartId) async {
    final response = await http.delete(
      Uri.parse('$baseUrl/food-cart/$cartId'),
      headers: await getHeaders(),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to remove from food cart');
    }
  }

  // Food Order APIs
  static Future<Map<String, dynamic>> getFoodOrders({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/food-orders?page=$page'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load food orders');
    }
  }

  static Future<Map<String, dynamic>> getFoodOrder(int id) async {
    final response = await http.get(
      Uri.parse('$baseUrl/food-orders/$id'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load food order');
    }
  }

  static Future<void> placeFoodOrder(String deliveryAddress, String phone, String paymentMethod) async {
    final response = await http.post(
      Uri.parse('$baseUrl/food-orders'),
      headers: await getHeaders(),
      body: jsonEncode({
        'delivery_address': deliveryAddress,
        'phone': phone,
        'payment_method': paymentMethod,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to place food order');
    }
  }

  // Restaurant APIs
  static Future<Map<String, dynamic>> getRestaurantDashboard() async {
    final response = await http.get(
      Uri.parse('$baseUrl/restaurant/dashboard'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load restaurant dashboard');
    }
  }

  static Future<Map<String, dynamic>> getRestaurantOrders({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/restaurant/orders?page=$page'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load restaurant orders');
    }
  }

  static Future<void> updateFoodOrderStatus(int orderId, String status) async {
    final response = await http.patch(
      Uri.parse('$baseUrl/restaurant/orders/$orderId/status'),
      headers: await getHeaders(),
      body: jsonEncode({'status': status}),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to update order status');
    }
  }

  // Menu Management APIs
  static Future<Map<String, dynamic>> getRestaurantMenuItems({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/restaurant/menu?page=$page'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load menu items');
    }
  }

  static Future<Map<String, dynamic>> createMenuItem(String name, String description, double price, String? image) async {
    final response = await http.post(
      Uri.parse('$baseUrl/restaurant/menu'),
      headers: await getHeaders(),
      body: jsonEncode({
        'name': name,
        'description': description,
        'price': price,
        'image': image,
      }),
    );
    if (response.statusCode == 201) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to create menu item');
    }
  }

  static Future<void> updateMenuItem(int id, String name, String description, double price, String? image) async {
    final response = await http.put(
      Uri.parse('$baseUrl/restaurant/menu/$id'),
      headers: await getHeaders(),
      body: jsonEncode({
        'name': name,
        'description': description,
        'price': price,
        'image': image,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to update menu item');
    }
  }

  static Future<void> toggleMenuItemStatus(int id) async {
    final response = await http.patch(
      Uri.parse('$baseUrl/restaurant/menu/$id/toggle-status'),
      headers: await getHeaders(),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to toggle menu item status');
    }
  }

  static Future<void> deleteMenuItem(int id) async {
    final response = await http.delete(
      Uri.parse('$baseUrl/restaurant/menu/$id'),
      headers: await getHeaders(),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to delete menu item');
    }
  }

  // Vendor Product Management APIs
  static Future<Map<String, dynamic>> createVendorProduct(Map<String, dynamic> productData) async {
    final response = await http.post(
      Uri.parse('$baseUrl/vendor/products'),
      headers: await getHeaders(),
      body: jsonEncode(productData),
    );
    if (response.statusCode == 201) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to create product');
    }
  }

  static Future<void> updateVendorProduct(int id, Map<String, dynamic> productData) async {
    final response = await http.put(
      Uri.parse('$baseUrl/vendor/products/$id'),
      headers: await getHeaders(),
      body: jsonEncode(productData),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to update product');
    }
  }

  static Future<void> deleteVendorProduct(int id) async {
    final response = await http.delete(
      Uri.parse('$baseUrl/vendor/products/$id'),
      headers: await getHeaders(),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to delete product');
    }
  }

  // Vendor Shop Management APIs
  static Future<Map<String, dynamic>> getVendorShops({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/vendor/shops?page=$page'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load vendor shops');
    }
  }

  static Future<Map<String, dynamic>> getVendorShop(int id) async {
    final response = await http.get(
      Uri.parse('$baseUrl/vendor/shops/$id'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load shop');
    }
  }

  static Future<void> updateVendorShop(int id, Map<String, dynamic> shopData) async {
    final response = await http.put(
      Uri.parse('$baseUrl/vendor/shops/$id'),
      headers: await getHeaders(),
      body: jsonEncode(shopData),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to update shop');
    }
  }

  // Admin Campus Management APIs
  static Future<Map<String, dynamic>> getAdminCampuses({int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/admin/campuses?page=$page'),
      headers: await getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load campuses');
    }
  }

  static Future<Map<String, dynamic>> createCampus(String name, String location) async {
    final response = await http.post(
      Uri.parse('$baseUrl/admin/campuses'),
      headers: await getHeaders(),
      body: jsonEncode({
        'name': name,
        'location': location,
      }),
    );
    if (response.statusCode == 201) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to create campus');
    }
  }

  static Future<void> updateCampus(int id, String name, String location) async {
    final response = await http.put(
      Uri.parse('$baseUrl/admin/campuses/$id'),
      headers: await getHeaders(),
      body: jsonEncode({
        'name': name,
        'location': location,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to update campus');
    }
  }

  static Future<void> deleteCampus(int id) async {
    final response = await http.delete(
      Uri.parse('$baseUrl/admin/campuses/$id'),
      headers: await getHeaders(),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to delete campus');
    }
  }
}