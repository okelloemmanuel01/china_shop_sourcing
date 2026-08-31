import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../services/firebase_bootstrap.dart';

/// Shared PikUp REST API client (Firebase Auth bearer tokens).
class PikUpApiService {
  PikUpApiService._();
  static final PikUpApiService instance = PikUpApiService._();

  static const Duration _timeout = Duration(seconds: 30);
  static const Duration _tokenTimeout = Duration(seconds: 12);
  static const Duration pollInterval = Duration(seconds: 8);

  /// Override with `--dart-define=PIKUP_API_URL=...` (see scripts/build_live_apk.sh).
  static const String baseUrl = String.fromEnvironment(
    'PIKUP_API_URL',
    defaultValue: 'https://chinashopsourcing.shop/shoppia-api',
  );

  bool get isConfigured => baseUrl.isNotEmpty;

  Future<String?> _idToken({bool forceRefresh = false}) async {
    if (!FirebaseBootstrap.isReady) return null;
    try {
      final user = fb.FirebaseAuth.instance.currentUser;
      if (user == null) return null;
      return await user
          .getIdToken(forceRefresh)
          .timeout(_tokenTimeout);
    } on TimeoutException {
      debugPrint('PikUpApiService token timeout');
      if (!forceRefresh) {
        return _idToken(forceRefresh: true);
      }
      return null;
    } catch (e) {
      debugPrint('PikUpApiService token error: $e');
      return null;
    }
  }

  Future<Map<String, String>> _headers() async {
    final token = await _idToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  dynamic _decode(http.Response response) {
    try {
      if (response.body.isEmpty) return {};
      return jsonDecode(response.body);
    } on FormatException {
      throw Exception('Invalid API response (${response.statusCode})');
    }
  }

  Future<dynamic> _get(String path) async {
    final response = await http
        .get(Uri.parse('$baseUrl$path'), headers: await _headers())
        .timeout(_timeout);
    final body = _decode(response);
    if (response.statusCode >= 400) {
      throw Exception(body is Map ? (body['error'] ?? 'API error') : 'API error');
    }
    return body;
  }

  Future<dynamic> _post(String path, Map<String, dynamic> payload) async {
    final response = await http
        .post(
          Uri.parse('$baseUrl$path'),
          headers: await _headers(),
          body: jsonEncode(payload),
        )
        .timeout(_timeout);
    final body = _decode(response);
    if (response.statusCode >= 400) {
      throw Exception(body is Map ? (body['error'] ?? 'API error') : 'API error');
    }
    return body;
  }

  Future<dynamic> _patch(String path, Map<String, dynamic> payload) async {
    final response = await http
        .patch(
          Uri.parse('$baseUrl$path'),
          headers: await _headers(),
          body: jsonEncode(payload),
        )
        .timeout(_timeout);
    final body = _decode(response);
    if (response.statusCode >= 400) {
      throw Exception(body is Map ? (body['error'] ?? 'API error') : 'API error');
    }
    return body;
  }

  String? lastError;

  String _errorMessage(Object e) {
    final text = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
    return text.isEmpty ? 'Request failed' : text;
  }

  Future<Map<String, dynamic>?> syncProfile({
    String? name,
    String? phone,
    String? fcmToken,
    String? role,
  }) async {
    if (!isConfigured) return null;
    try {
      if (name != null || phone != null || fcmToken != null || role != null) {
        await _patch('/users/me', {
          if (name != null) 'name': name,
          if (phone != null) 'phone': phone,
          if (fcmToken != null) 'fcm_token': fcmToken,
          if (role != null &&
              (role == 'seller' || role == 'user' || role == 'admin' || role == 'delivery'))
            'role': role == 'delivery' ? 'user' : role,
        });
      }
      final me = await _get('/users/me');
      if (me is Map<String, dynamic>) return me;
      return null;
    } catch (e) {
      debugPrint('PikUpApiService.syncProfile: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchProducts() async {
    if (!isConfigured) return const [];
    try {
      final data = await _get('/products');
      if (data is! List) return const [];
      return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (e) {
      debugPrint('PikUpApiService.fetchProducts: $e');
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> fetchCatalogProducts() async {
    if (!isConfigured) return const [];
    try {
      final data = await _get('/catalog/products');
      if (data is! List) return const [];
      return data
          .map((e) => _catalogProductToLocalMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      debugPrint('PikUpApiService.fetchCatalogProducts: $e');
      return const [];
    }
  }

  Map<String, dynamic> _catalogProductToLocalMap(Map<String, dynamic> raw) {
    return {
      'id': raw['id'],
      'sync_id': raw['syncId'] ?? raw['sync_id'] ?? raw['id'],
      'shop_id': raw['shopId'] ?? raw['shop_id'],
      'category_id': raw['categoryId'] ?? raw['category_id'],
      'name': raw['name'],
      'description': raw['description'],
      'price': raw['price'],
      'discount_price': raw['discountPrice'] ?? raw['discount_price'],
      'image': raw['image'],
      'stock_quantity': raw['stockQuantity'] ?? raw['stock_quantity'],
      'is_promoted': raw['isPromoted'] ?? raw['is_promoted'],
      'is_flash_sale': raw['isFlashSale'] ?? raw['is_flash_sale'],
      'shop_name': raw['shopName'] ?? raw['shop_name'],
      'category_name': raw['categoryName'] ?? raw['category_name'],
      'order_unit': raw['orderUnit'] ?? raw['order_unit'],
      'order_quantity': raw['orderQuantity'] ?? raw['order_quantity'],
      'created_at': raw['createdAt'] ?? raw['created_at'] ?? DateTime.now().toIso8601String(),
    };
  }

  Future<List<Map<String, dynamic>>> fetchShops() async {
    if (!isConfigured) return const [];
    try {
      final data = await _get('/shops');
      if (data is! List) return const [];
      return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (e) {
      debugPrint('PikUpApiService.fetchShops: $e');
      return const [];
    }
  }

  /// Returns `null` when the request fails so callers can keep cached orders.
  Future<List<Map<String, dynamic>>?> fetchOrders() async {
    if (!isConfigured) return const [];
    try {
      final data = await _get('/orders');
      if (data is! List) return const [];
      return data.map((e) => _orderToLocalMap(e as Map)).toList();
    } catch (e) {
      debugPrint('PikUpApiService.fetchOrders: $e');
      return null;
    }
  }

  /// Buyer purchases for the signed-in account (matches web `/orders?scope=buyer`).
  Future<List<Map<String, dynamic>>?> fetchBuyerOrders({String? phone}) async {
    if (!isConfigured) return const [];
    try {
      final params = <String, String>{'scope': 'buyer'};
      final trimmed = phone?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        params['phone'] = trimmed;
      }
      final qs = params.entries
          .map((e) =>
              '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
          .join('&');
      final data = await _get('/orders?$qs');
      if (data is! List) return const [];
      return data.map((e) => _orderToLocalMap(e as Map)).toList();
    } catch (e) {
      debugPrint('PikUpApiService.fetchBuyerOrders: $e');
      return null;
    }
  }

  Map<String, dynamic> _orderToLocalMap(Map raw) {
    final items = (raw['items'] as List? ?? const [])
        .map((item) {
          final m = Map<String, dynamic>.from(item as Map);
          return {
            'product_id': m['productId'] ?? m['product_id'],
            'product_name': m['productName'] ?? m['product_name'],
            'shop_id': m['shopId'] ?? m['shop_id'],
            'quantity': m['quantity'],
            'price': m['price'],
            'image': m['image'] ?? m['product_image'],
          };
        })
        .toList();
    return {
      'id': int.tryParse('${raw['id']}') ?? raw['id'],
      'user_id': raw['userId'] ?? raw['user_id'],
      'total_amount': raw['totalAmount'] ?? raw['total_amount'],
      'product_total': raw['productTotal'] ?? raw['product_total'],
      'delivery_address': raw['deliveryAddress'] ?? raw['delivery_address'],
      'delivery_area': raw['deliveryArea'] ?? raw['delivery_area'],
      'order_status': raw['status'] ?? raw['order_status'],
      'payment_method': raw['paymentMethod'] ?? raw['payment_method'],
      'payment_status': raw['paymentStatus'] ?? raw['payment_status'],
      'phone': raw['phone'],
      'customer_name': raw['customerName'] ?? raw['customer_name'],
      'user_name': raw['customerName'] ?? raw['customer_name'],
      'user_phone': raw['phone'],
      'shop_id': raw['shopId'] ?? raw['shop_id'],
      'shop_name': raw['shopName'] ?? raw['shop_name'],
      'seller_ids': raw['sellerIds'] ?? raw['seller_ids'],
      'delivery_fee_amount': raw['deliveryFeeAmount'] ?? raw['delivery_fee_amount'],
      'delivery_fee_status': raw['deliveryFeeStatus'] ?? raw['delivery_fee_status'],
      'courier_name': raw['courierName'] ?? raw['courier_name'],
      'courier_phone': raw['courierPhone'] ?? raw['courier_phone'],
      'courier_notes': raw['courierNotes'] ?? raw['courier_notes'],
      'created_at': raw['createdAt'] ?? raw['created_at'],
      'items': items,
    };
  }

  Map<String, dynamic> _productToLocalMap(Map raw) {
    return {
      'id': raw['id'],
      'sync_id': raw['syncId'] ?? raw['sync_id'],
      'shop_id': raw['shopId'] ?? raw['shop_id'],
      'category_id': raw['categoryId'] ?? raw['category_id'],
      'name': raw['name'],
      'description': raw['description'],
      'price': raw['price'],
      'discount_price': raw['discountPrice'] ?? raw['discount_price'],
      'image': raw['image'],
      'stock_quantity': raw['stockQuantity'] ?? raw['stock_quantity'],
      'is_promoted': (raw['isPromoted'] ?? raw['is_promoted']) == true ? 1 : 0,
      'is_flash_sale': (raw['isFlashSale'] ?? raw['is_flash_sale']) == true ? 1 : 0,
      'shop_name': raw['shopName'] ?? raw['shop_name'],
      'category_name': raw['categoryName'] ?? raw['category_name'],
    };
  }

  List<Map<String, dynamic>> productsToLocalMaps(List<Map<String, dynamic>> remote) {
    return remote.map((m) => _productToLocalMap(m)).toList();
  }

  Map<String, dynamic> shopToLocalMap(Map raw) {
    return {
      'id': raw['id'],
      'seller_id': raw['sellerId'] ?? raw['seller_id'],
      'name': raw['name'],
      'logo': raw['logo'],
      'description': raw['description'],
      'phone': raw['phone'],
      'email': raw['email'],
      'is_active': (raw['isActive'] ?? raw['is_active']) == false ? 0 : 1,
      'city': raw['city'],
      'address': raw['address'],
      'latitude': raw['latitude'],
      'longitude': raw['longitude'],
    };
  }

  Future<bool> pushOrder(Map<String, dynamic> orderMap) async {
    if (!isConfigured) return false;
    try {
      final dbItems = orderMap['items'];
      final items = dbItems is List
          ? dbItems.map((item) {
              final m = Map<String, dynamic>.from(item as Map);
              return {
                'product_id': '${m['product_id']}',
                'product_name': m['product_name'] ?? 'Item',
                'product_image': m['product_image'] ?? m['image'],
                'shop_id': m['shop_id'] ?? 0,
                'shop_name': m['shop_name'],
                'quantity': m['quantity'] ?? 1,
                'price': m['price'] ?? 0,
              };
            }).toList()
          : <Map<String, dynamic>>[];

      await _post('/orders', {
        'id': orderMap['id'],
        'shop_id': orderMap['shop_id'],
        'shop_name': orderMap['shop_name'],
        'seller_ids': orderMap['seller_ids'] ?? [],
        'total_amount': orderMap['total_amount'],
        'product_total': orderMap['product_total'],
        'transport_fee': orderMap['transport_fee'],
        'admin_commission': orderMap['admin_commission'],
        'seller_amount': orderMap['seller_amount'],
        'delivery_address': orderMap['delivery_address'],
        'delivery_area': orderMap['delivery_area'],
        'delivery_notes': orderMap['delivery_notes'],
        'delivery_latitude': orderMap['delivery_latitude'],
        'delivery_longitude': orderMap['delivery_longitude'],
        'phone': orderMap['phone'],
        'customer_name': orderMap['customer_name'] ?? orderMap['user_name'],
        'payment_method': orderMap['payment_method'] ?? 'iotec_pay',
        'payment_status': orderMap['payment_status'] ?? 'pending',
        'payment_transaction_id': orderMap['payment_transaction_id'],
        'order_tracking_id': orderMap['order_tracking_id'],
        'source': orderMap['source'] ?? 'mobile',
        'items': items,
      });
      return true;
    } catch (e) {
      debugPrint('PikUpApiService.pushOrder: $e');
      return false;
    }
  }

  Future<bool> updateOrderStatus(int orderId, String status) async {
    if (!isConfigured) return false;
    try {
      await _patch('/orders/$orderId/status', {'order_status': status});
      return true;
    } catch (e) {
      debugPrint('PikUpApiService.updateOrderStatus: $e');
      return false;
    }
  }

  Future<bool> quoteDeliveryFee(
    int orderId, {
    required double amount,
    String? courierName,
    String? courierPhone,
    String? courierNotes,
  }) async {
    if (!isConfigured) return false;
    lastError = null;
    try {
      await _post('/orders/$orderId/quote-delivery', {
        'amount': amount.round(),
        if (courierName != null) 'courier_name': courierName,
        if (courierPhone != null) 'courier_phone': courierPhone,
        if (courierNotes != null) 'courier_notes': courierNotes,
      });
      return true;
    } catch (e) {
      lastError = _errorMessage(e);
      debugPrint('PikUpApiService.quoteDeliveryFee: $e');
      return false;
    }
  }

  Future<bool> dispatchOrder(
    int orderId, {
    String? courierName,
    String? courierPhone,
    String? courierNotes,
  }) async {
    if (!isConfigured) return false;
    try {
      await _post('/orders/$orderId/dispatch', {
        if (courierName != null) 'courier_name': courierName,
        if (courierPhone != null) 'courier_phone': courierPhone,
        if (courierNotes != null) 'courier_notes': courierNotes,
      });
      return true;
    } catch (e) {
      debugPrint('PikUpApiService.dispatchOrder: $e');
      return false;
    }
  }

  Future<bool> confirmDelivered(int orderId) async {
    if (!isConfigured) return false;
    try {
      await _post('/orders/$orderId/confirm-delivered', {});
      return true;
    } catch (e) {
      debugPrint('PikUpApiService.confirmDelivered: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchWallet() async {
    if (!isConfigured) return null;
    try {
      final data = await _get('/wallets/me');
      if (data is Map<String, dynamic>) return data;
      return null;
    } catch (e) {
      debugPrint('PikUpApiService.fetchWallet: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchWalletTransactions() async {
    if (!isConfigured) return [];
    try {
      final data = await _get('/wallets/me/transactions');
      if (data is List) {
        return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      return [];
    } catch (e) {
      debugPrint('PikUpApiService.fetchWalletTransactions: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> fetchSettings() async {
    if (!isConfigured) return null;
    try {
      final data = await _get('/settings');
      if (data is Map<String, dynamic>) return data;
      return null;
    } catch (e) {
      debugPrint('PikUpApiService.fetchSettings: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchMyWithdrawals() async {
    if (!isConfigured) return [];
    try {
      final data = await _get('/withdrawals/me');
      if (data is List) {
        return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      return [];
    } catch (e) {
      debugPrint('PikUpApiService.fetchMyWithdrawals: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> requestWithdrawalCode({
    required double amount,
    required String phone,
  }) async {
    if (!isConfigured) return null;
    final data = await _post('/withdrawals/otp', {
      'amount': amount.round(),
      'phone': phone,
    });
    if (data is Map<String, dynamic>) return data;
    return {'ok': true};
  }

  Future<Map<String, dynamic>?> requestWithdrawal({
    required double amount,
    required String phone,
    String? code,
  }) async {
    if (!isConfigured) return null;
    try {
      final data = await _post('/withdrawals', {
        'amount': amount.round(),
        'phone': phone,
        if (code != null && code.isNotEmpty) 'code': code,
      });
      if (data is Map<String, dynamic>) return data;
      return {'ok': true};
    } catch (e) {
      debugPrint('PikUpApiService.requestWithdrawal: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> startIotecPayment({
    required String orderTrackingId,
    required double amount,
    required String customerPhone,
    required String customerName,
    String paymentKind = 'product',
  }) async {
    if (!isConfigured) {
      throw Exception('API not configured');
    }
    final data = await _post('/payments/iotec/collect', {
      'order_tracking_id': orderTrackingId,
      'amount': amount.round(),
      'customer_phone': customerPhone,
      'customer_name': customerName,
      'payment_kind': paymentKind,
    });
    if (data is Map<String, dynamic>) {
      return {
        ...data,
        'trackingId': data['trackingId'] ?? orderTrackingId,
      };
    }
    return {'trackingId': orderTrackingId, 'mock': false};
  }

  Future<bool> waitForIotecPayment(
    String trackingId, {
    bool Function()? shouldCancel,
  }) async {
    final deadline = DateTime.now().add(const Duration(minutes: 3));
    while (DateTime.now().isBefore(deadline)) {
      if (shouldCancel?.call() == true) return false;
      try {
        final data = await _get('/payments/iotec/$trackingId');
        if (data is Map) {
          final status = data['status']?.toString().toLowerCase();
          if (status == 'success') return true;
          if (status == 'failed' || status == 'timeout' || status == 'error') {
            return false;
          }
        }
      } catch (e) {
        debugPrint('PikUpApiService.waitForIotecPayment: $e');
      }
      await Future.delayed(pollInterval);
    }
    return false;
  }
}
