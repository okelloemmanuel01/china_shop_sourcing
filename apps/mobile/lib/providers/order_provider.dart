import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/order.dart';
import '../models/cart_item.dart';
import '../services/database_service.dart';
import '../services/notification_service.dart';
import '../services/firestore_service.dart';
import '../services/pikup_api_service.dart';
import '../services/settings_service.dart';
import '../config/money.dart';
import '../utils/order_match.dart';

class OrderProvider with ChangeNotifier {
  List<Order> _orders = [];
  List<Order> _buyerOrders = [];
  bool _isLoading = false;
  StreamSubscription? _firestoreSub;
  Timer? _apiPollTimer;
  // Store the userId so loadOrders() doesn't need an explicit argument
  int? _currentUserId;
  String? _currentUserPhone;
  String _listenRole = 'user';

  List<Order> get orders => _orders;
  bool get isLoading => _isLoading;
  String? get lastQuoteError => PikUpApiService.instance.lastError;

  List<Order> get buyerOrders {
    if (_buyerOrders.isNotEmpty) {
      return List<Order>.from(_buyerOrders)
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    final uid = _currentUserId;
    if (uid == null) return const [];
    final mine = _orders
        .where(
          (o) => orderBelongsToBuyer(
            orderUserId: o.userId,
            orderPhone: o.phone.isNotEmpty ? o.phone : o.customerPhone,
            buyerUserId: uid,
            buyerPhone: _currentUserPhone,
          ),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return mine;
  }

  List<Order> _parseOrderMaps(List<Map<String, dynamic>> maps) {
    final parsed = <Order>[];
    for (final map in maps) {
      try {
        parsed.add(Order.fromMap(map));
      } catch (e) {
        debugPrint('Skip malformed API order: $e');
      }
    }
    return parsed;
  }

  List<Order> _filterBuyerOrders(List<Order> orders) {
    final uid = _currentUserId;
    return orders
        .where(
          (o) => orderBelongsToBuyer(
            orderUserId: o.userId,
            orderPhone: o.phone.isNotEmpty ? o.phone : o.customerPhone,
            buyerUserId: uid,
            buyerPhone: _currentUserPhone,
          ),
        )
        .toList();
  }

  Future<void> _refreshBuyerOrdersFromApi() async {
    final api = PikUpApiService.instance;
    if (!api.isConfigured) return;
    final maps = await api.fetchBuyerOrders(phone: _currentUserPhone);
    if (maps == null) {
      final local = await _localOrdersForCurrentUser();
      if (local.isNotEmpty) {
        _buyerOrders = local;
      }
      return;
    }
    // API already scopes to the signed-in buyer account — do not re-filter
    // with local SQLite ids that may differ from the live API user id.
    _buyerOrders = _parseOrderMaps(maps);
  }

  Future<void> _refreshFromApi() async {
    final api = PikUpApiService.instance;
    if (!api.isConfigured) return;
    try {
      if (_listenRole == 'user') {
        await _refreshBuyerOrdersFromApi();
        return;
      }

      final maps = await api.fetchOrders();
      if (maps == null) {
        return;
      }
      var parsed = _parseOrderMaps(maps);
      if (_listenRole == 'seller' && _currentUserId != null) {
        parsed = parsed
            .where(
              (order) => orderBelongsToSeller(
                order,
                sellerId: _currentUserId,
              ),
            )
            .toList();
      }
      _orders = parsed;
    } catch (e) {
      debugPrint('_refreshFromApi error: $e');
    } finally {
      notifyListeners();
    }
  }

  /// Keep order polling aligned with the API user id after profile sync.
  void syncAccountContext({
    required int userId,
    required String role,
    String? phone,
    int? sellerId,
  }) {
    final normalizedPhone =
        phone?.trim().isNotEmpty == true ? phone!.trim() : null;
    final changed = _currentUserId != userId ||
        _listenRole != role ||
        _currentUserPhone != normalizedPhone;
    if (!changed) return;
    listenToOrders(
      userId: userId,
      role: role,
      sellerId: sellerId,
      phone: normalizedPhone,
    );
  }

  List<Order> _mergeOrders(List<Order> primary, List<Order> extra) {
    final byId = <int, Order>{};
    for (final order in extra) {
      if (order.id != null) byId[order.id!] = order;
    }
    for (final order in primary) {
      if (order.id != null) byId[order.id!] = order;
    }
    final list = byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<List<Order>> _localOrdersForCurrentUser() async {
    if (kIsWeb || _currentUserId == null) return const [];
    try {
      final db = await DatabaseService.instance.database;
      final rows = await db.rawQuery(
        '''
        SELECT o.*, u.name as user_name, u.phone as user_phone
        FROM orders o
        LEFT JOIN users u ON o.user_id = u.id
        WHERE o.user_id = ?
        ORDER BY o.created_at DESC
        ''',
        [_currentUserId],
      );
      return rows.map(Order.fromMap).toList();
    } catch (e) {
      debugPrint('local orders fallback: $e');
      return const [];
    }
  }

  // ── Firestore real-time listener ─────────────────────────────────────────────

  /// Call once after login. [role] is 'user'|'seller'|'delivery'|'admin'.
  void listenToOrders({
    required int userId,
    required String role,
    int? sellerId,
    String? phone,
  }) {
    _firestoreSub?.cancel();
    _apiPollTimer?.cancel();
    _currentUserId = userId;
    _currentUserPhone = phone?.trim().isNotEmpty == true ? phone!.trim() : null;
    _listenRole = role;
    _buyerOrders = [];
    final api = PikUpApiService.instance;

    if (api.isConfigured) {
      unawaited(_refreshFromApi());
      _apiPollTimer = Timer.periodic(
        PikUpApiService.pollInterval,
        (_) => _refreshFromApi(),
      );
      return;
    }

    final fs = FirestoreService.instance;

    Stream<List<Map<String, dynamic>>> stream;
    if (role == 'admin') {
      stream = fs.ordersStream();
    } else if (role == 'seller' && sellerId != null) {
      stream = fs.sellerOrdersStream(sellerId);
    } else if (role == 'delivery') {
      stream = fs.pendingDeliveryStream();
    } else {
      stream = fs.userOrdersStream(userId);
    }

    _firestoreSub = stream.listen(
      (maps) {
        final parsed = <Order>[];
        for (final map in maps) {
          try {
            parsed.add(Order.fromMap(map));
          } catch (e) {
            debugPrint('Skip malformed order doc: $e');
          }
        }
        _orders = parsed;
        notifyListeners();
      },
      onError: (Object error, StackTrace stack) {
        debugPrint('OrderProvider Firestore stream error: $error');
      },
    );
  }

  void stopListening() {
    _firestoreSub?.cancel();
    _apiPollTimer?.cancel();
    _firestoreSub = null;
    _apiPollTimer = null;
  }

  void resetSession() {
    stopListening();
    _orders = [];
    _buyerOrders = [];
    _currentUserId = null;
    _currentUserPhone = null;
    _listenRole = 'user';
    _isLoading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _firestoreSub?.cancel();
    _apiPollTimer?.cancel();
    super.dispose();
  }

  // ── Helper: push order to Firestore after any local write ────────────────────
  Future<void> _pushOrder(
    int orderId, {
    List<int>? sellerIds,
    int? shopId,
    String? shopName,
    double? productTotal,
    String? customerName,
  }) async {
    if (kIsWeb) return;
    try {
      final db = await DatabaseService.instance.database;
      final rows = await db.rawQuery('''
        SELECT o.*, u.name as user_name, u.phone as user_phone,
               d.name as delivery_guy_name, d.phone as delivery_guy_phone
        FROM orders o
        LEFT JOIN users u ON o.user_id = u.id
        LEFT JOIN users d ON o.delivery_guy_id = d.id
        WHERE o.id = ?
      ''', [orderId]);
      if (rows.isEmpty) return;
      final map = Map<String, dynamic>.from(rows.first);
      if (sellerIds != null) map['seller_ids'] = sellerIds;
      if (shopId != null) map['shop_id'] = shopId;
      if (shopName != null) map['shop_name'] = shopName;
      if (productTotal != null) map['product_total'] = productTotal;
      if (customerName != null) map['customer_name'] = customerName;
      final itemRows = await db.query(
        'order_items',
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
      map['items'] = itemRows;
      final pushed = await PikUpApiService.instance.pushOrder(map);
      if (!pushed) {
        await FirestoreService.instance.syncOrder(map);
      }
    } catch (e) { debugPrint('Firestore order sync error: $e'); }
  }

  Future<Set<int>> _sellerIdsForOrder(int orderId) async {
    final db = await DatabaseService.instance.database;
    final rows = await db.rawQuery('''
      SELECT DISTINCT s.seller_id
      FROM order_items oi
      INNER JOIN shops s ON oi.shop_id = s.id
      WHERE oi.order_id = ?
    ''', [orderId]);
    return rows.map((r) => r['seller_id'] as int).toSet();
  }

  Future<Map<String, dynamic>?> _orderRow(int orderId) async {
    final db = await DatabaseService.instance.database;
    final rows = await db.query('orders', where: 'id = ?', whereArgs: [orderId]);
    if (rows.isEmpty) return null;
    return rows.first;
  }

  Future<String> _customerNameForOrder(int orderId) async {
    final db = await DatabaseService.instance.database;
    final rows = await db.rawQuery('''
      SELECT u.name FROM orders o
      LEFT JOIN users u ON o.user_id = u.id
      WHERE o.id = ?
    ''', [orderId]);
    if (rows.isEmpty) return 'Customer';
    return rows.first['name'] as String? ?? 'Customer';
  }

  // ─── Place Order ────────────────────────────────────────────────────────────
  Future<bool> placeOrder({
    required int userId,
    required List<CartItem> cartItems,
    required String deliveryAddress,
    required String phone,
    required String customerName,
    String? deliveryNotes,
    String paymentMethod = 'iotec_pay',
    String paymentStatus = 'pending',
    double? deliveryLatitude,
    double? deliveryLongitude,
    double transportFee = 0,
    List<int>? checkoutSellerIds,
  }) async {
    try {
      if (kIsWeb) {
        await NotificationService.instance.sendOrderPlacedNotification(
          0,
          customerName,
        );
        return true;
      }

      if (cartItems.isEmpty) return false;

      final productTotal =
          cartItems.fold(0.0, (sum, item) => sum + item.totalPrice);
      final totalAmount = productTotal;
      final adminCommission = productTotal * MoneyRules.adminWalletRate;
      final sellerAmount = productTotal * MoneyRules.sellerSaleRate;
      final orderStatus =
          paymentStatus == 'paid' ? 'received' : 'awaiting_payment';

      if (PikUpApiService.instance.isConfigured) {
        final orderId = DateTime.now().millisecondsSinceEpoch;
        final primaryShopId = cartItems
            .map((item) => item.shopId)
            .firstWhere((id) => id != null, orElse: () => null);
        final primaryShopName = cartItems
            .map((item) => item.shopName?.trim())
            .firstWhere((name) => name != null && name.isNotEmpty,
                orElse: () => null);

        final pushed = await PikUpApiService.instance.pushOrder({
          'id': orderId,
          'user_id': userId,
          'shop_id': primaryShopId,
          'shop_name': primaryShopName,
          'seller_ids': checkoutSellerIds ?? const [],
          'total_amount': totalAmount,
          'product_total': productTotal,
          'transport_fee': transportFee,
          'admin_commission': adminCommission,
          'seller_amount': sellerAmount,
          'delivery_address': deliveryAddress,
          'delivery_area': deliveryAddress,
          'delivery_notes': deliveryNotes,
          'delivery_latitude': deliveryLatitude,
          'delivery_longitude': deliveryLongitude,
          'phone': phone,
          'customer_name': customerName,
          'payment_method': paymentMethod,
          'payment_status': paymentStatus,
          'order_status': orderStatus,
          'source': 'mobile',
          'items': cartItems
              .map(
                (item) => {
                  'product_id':
                      item.catalogProductId ?? item.productId.toString(),
                  'product_name': item.productName,
                  'product_image': item.image,
                  'shop_id': item.shopId ?? primaryShopId ?? 0,
                  'shop_name': item.shopName ?? primaryShopName,
                  'quantity': item.quantity,
                  'price': item.price,
                },
              )
              .toList(),
        });

        if (!pushed) return false;

        await NotificationService.instance.sendOrderPlacedNotification(
          orderId,
          customerName,
        );

        if (phone.trim().isNotEmpty) {
          _currentUserPhone = phone.trim();
          unawaited(PikUpApiService.instance.syncProfile(phone: phone.trim()));
        }

        await loadOrders();
        return true;
      }

      final db = await DatabaseService.instance.database;

      final orderId = await db.insert('orders', {
        'user_id': userId,
        'total_amount': totalAmount,
        'delivery_address': deliveryAddress,
        'delivery_area': deliveryAddress,
        'delivery_latitude': deliveryLatitude,
        'delivery_longitude': deliveryLongitude,
        'phone': phone,
        if (deliveryNotes != null && deliveryNotes.isNotEmpty)
          'delivery_notes': deliveryNotes,
        'payment_method': paymentMethod,
        'payment_status': paymentStatus,
        'order_status': orderStatus,
        'transport_fee': 0,
        'admin_commission': adminCommission,
        'seller_amount': sellerAmount,
        'created_at': DateTime.now().toIso8601String(),
      });

      final Set<int> shopIds = {};
      for (final item in cartItems) {
        final shopId =
            item.shopId ?? await _shopIdForProduct(item.productId);
        await db.insert('order_items', {
          'order_id': orderId,
          'product_id': item.productId,
          'shop_id': shopId,
          'quantity': item.quantity,
          'price': item.price,
        });
        shopIds.add(shopId);
      }

      // Clear cart
      await db.delete('cart', where: 'user_id = ?', whereArgs: [userId]);

      final sellerIds = await _sellerIdsForOrder(orderId);
      await NotificationService.instance.notifySellersNewOrder(
        orderId: orderId,
        sellerIds: sellerIds.toList(),
        customerName: customerName,
        amount: totalAmount,
      );

      await NotificationService.instance.notifyCustomerOrderStatus(
        customerId: userId,
        orderId: orderId,
        title: '🎉 Order Placed Successfully!',
        body: 'Your order #$orderId has been placed. We\'ll notify you when it\'s confirmed.',
        type: 'order_placed',
      );

      String? shopName;
      final primaryShopId = shopIds.isNotEmpty ? shopIds.first : null;
      if (primaryShopId != null) {
        final shopRows = await db.query(
          'shops',
          where: 'id = ?',
          whereArgs: [primaryShopId],
          limit: 1,
        );
        if (shopRows.isNotEmpty) {
          shopName = shopRows.first['name']?.toString();
        }
      }

      await NotificationService.instance.notifyAdmins(
        title: '📦 ${shopName ?? 'A shop'} received an order',
        body:
            'Order #$orderId from $customerName — UGX ${totalAmount.toStringAsFixed(0)}',
        type: 'shop_order_received',
        orderId: orderId,
        shopName: shopName,
      );

      // Sync to API/Firestore with real seller ids (not shop ids).
      await _pushOrder(
        orderId,
        sellerIds: sellerIds.toList(),
        shopId: primaryShopId,
        shopName: shopName,
        productTotal: productTotal,
        customerName: customerName,
      );

      if (phone.trim().isNotEmpty) {
        _currentUserPhone = phone.trim();
        unawaited(PikUpApiService.instance.syncProfile(phone: phone.trim()));
      }

      await loadOrders();
      return true;
    } catch (e) {
      debugPrint('placeOrder error: $e');
      return false;
    }
  }

  // ─── Seller confirms order ───────────────────────────────────────────────────
  Future<bool> confirmOrder(int orderId) async {
    try {
      final db = await DatabaseService.instance.database;
      await db.update(
        'orders',
        {'order_status': 'confirmed'},
        where: 'id = ?',
        whereArgs: [orderId],
      );

      // Get order info
      final orderRows =
          await db.query('orders', where: 'id = ?', whereArgs: [orderId]);
      if (orderRows.isEmpty) return false;
      final order = orderRows.first;

      final customerId = order['user_id'] as int;
      await NotificationService.instance.notifyCustomerOrderStatus(
        customerId: customerId,
        orderId: orderId,
        title: '✅ Order Received',
        body: 'Your order #$orderId has been received by the seller.',
        type: 'order_received',
      );

      await _pushOrder(orderId);
      await loadOrders();
      return true;
    } catch (e) {
      debugPrint('confirmOrder error: $e');
      return false;
    }
  }

  // ─── Delivery guy accepts delivery ──────────────────────────────────────────
  Future<bool> acceptDelivery({
    required int orderId,
    required int deliveryGuyId,
  }) async {
    try {
      final db = await DatabaseService.instance.database;

      // Use a transaction to prevent race conditions when multiple delivery
      // guys try to accept the same order simultaneously.
      bool assigned = false;
      await db.transaction((txn) async {
        // Assign delivery guy to order only if not already assigned
        final updated = await txn.update(
          'orders',
          {'delivery_guy_id': deliveryGuyId, 'order_status': 'out_for_delivery'},
          where: 'id = ? AND delivery_guy_id IS NULL',
          whereArgs: [orderId],
        );
        if (updated == 0) return; // Another delivery guy got it first

        // Update delivery request
        await txn.update(
          'delivery_requests',
          {
            'delivery_guy_id': deliveryGuyId,
            'status': 'assigned',
            'accepted_at': DateTime.now().toIso8601String(),
          },
          where: 'order_id = ? AND delivery_guy_id IS NULL',
          whereArgs: [orderId],
        );
        assigned = true;
      });

      if (!assigned) return false; // Order was already taken

      // Get delivery guy info
      final dgRows = await db
          .query('users', where: 'id = ?', whereArgs: [deliveryGuyId]);
      final dgName = dgRows.isNotEmpty ? dgRows.first['name'] as String? ?? 'Delivery Guy' : 'Delivery Guy';
      final dgPhone = dgRows.isNotEmpty ? (dgRows.first['phone'] as String? ?? 'N/A') : 'N/A';

      // Verify order still exists
      final orderRows =
          await db.query('orders', where: 'id = ?', whereArgs: [orderId]);
      if (orderRows.isEmpty) return false;

      final order = orderRows.first;
      final customerId = order['user_id'] as int;

      await NotificationService.instance.notifyCustomerOrderStatus(
        customerId: customerId,
        orderId: orderId,
        title: '🚚 Order Out for Delivery',
        body: 'Your order #$orderId is on the way! $dgName is delivering your order.',
        type: 'order_out_for_delivery',
      );

      await NotificationService.instance.notifyUser(
        userId: deliveryGuyId,
        title: '✅ Delivery Accepted',
        body: 'You have accepted delivery for order #$orderId. Pick it up from the shop.',
        channelId: 'delivery_channel',
        data: {
          'type': 'delivery_accepted',
          'order_id': orderId.toString(),
          'click_action': 'FLUTTER_NOTIFICATION_CLICK',
        },
        payload: 'delivery_accepted:$orderId',
      );

      final sellerIds = await _sellerIdsForOrder(orderId);
      await NotificationService.instance.notifyUsers(
        userIds: sellerIds.toList(),
        title: 'Delivery Accepted',
        body: 'Order #$orderId accepted by $dgName (📞 $dgPhone).',
        channelId: 'seller_channel',
        data: {
          'type': 'delivery_accepted',
          'order_id': orderId.toString(),
          'click_action': 'FLUTTER_NOTIFICATION_CLICK',
        },
      );

      await _pushOrder(orderId);
      await loadOrders();
      return true;
    } catch (e) {
      debugPrint('acceptDelivery error: $e');
      return false;
    }
  }

  // ─── Update delivery status ──────────────────────────────────────────────────
  Future<bool> updateDeliveryStatus(int orderId, String status) async {
    try {
      final db = await DatabaseService.instance.database;
      await db.update(
        'orders',
        {'order_status': status},
        where: 'id = ?',
        whereArgs: [orderId],
      );

      await db.update(
        'delivery_requests',
        {
          'status': status,
          if (status == 'delivered')
            'delivered_at': DateTime.now().toIso8601String(),
        },
        where: 'order_id = ?',
        whereArgs: [orderId],
      );

      // Get order info for notifications
      final orderRows =
          await db.query('orders', where: 'id = ?', whereArgs: [orderId]);
      if (orderRows.isNotEmpty) {
        final order = orderRows.first;
        final deliveryGuyId = order['delivery_guy_id'] as int?;

        final customerId = order['user_id'] as int;
        final sellerIds = await _sellerIdsForOrder(orderId);

        // Send notifications based on status
        if (status == 'picked_up') {
          await NotificationService.instance.notifyCustomerOrderStatus(
            customerId: customerId,
            orderId: orderId,
            title: '📦 Order Picked Up',
            body: 'Your order #$orderId has been picked up and is heading your way.',
            type: 'order_picked_up',
          );
          String dgName = 'Delivery guy';
          if (deliveryGuyId != null) {
            final dgRows = await db.query('users',
                where: 'id = ?', whereArgs: [deliveryGuyId]);
            if (dgRows.isNotEmpty) {
              dgName = dgRows.first['name'] as String? ?? dgName;
            }
          }
          await NotificationService.instance.notifyUsers(
            userIds: sellerIds.toList(),
            title: '✅ Order #$orderId Picked Up',
            body: '$dgName has picked up the order for delivery.',
            channelId: 'seller_channel',
            data: {
              'type': 'order_picked_up',
              'order_id': orderId.toString(),
              'click_action': 'FLUTTER_NOTIFICATION_CLICK',
            },
            payload: 'order_picked_up:$orderId',
          );
        } else if (status == 'in_transit') {
          await NotificationService.instance.notifyCustomerOrderStatus(
            customerId: customerId,
            orderId: orderId,
            title: '🚚 Order In Transit',
            body: 'Your order #$orderId is on the way to your address.',
            type: 'order_in_transit',
          );
        } else if (status == 'delivered') {
          await NotificationService.instance.notifyCustomerOrderStatus(
            customerId: customerId,
            orderId: orderId,
            title: '✨ Order Delivered',
            body: 'Your order #$orderId has been delivered. Thank you for shopping with us!',
            type: 'order_delivered',
          );

          await NotificationService.instance.notifyUsers(
            userIds: sellerIds.toList(),
            title: 'Order Delivered',
            body: 'Order #$orderId has been successfully delivered to the customer.',
            channelId: 'seller_channel',
            data: {
              'type': 'order_delivered',
              'order_id': orderId.toString(),
              'click_action': 'FLUTTER_NOTIFICATION_CLICK',
            },
          );
        } else if (status == 'preparing') {
          await NotificationService.instance.notifyCustomerOrderStatus(
            customerId: customerId,
            orderId: orderId,
            title: '👨‍🍳 Order Being Prepared',
            body: 'Your order #$orderId is being prepared by the seller.',
            type: 'order_preparing',
          );
        } else if (status == 'ready') {
          await NotificationService.instance.notifyCustomerOrderStatus(
            customerId: customerId,
            orderId: orderId,
            title: '📦 Order Ready for Delivery',
            body: 'Your order #$orderId is ready and will be delivered soon.',
            type: 'order_ready',
          );

          if (deliveryGuyId != null) {
            await NotificationService.instance.notifyUser(
              userId: deliveryGuyId,
              title: 'Order Ready',
              body: 'Order #$orderId is ready for pickup from the shop.',
              channelId: 'delivery_channel',
              data: {
                'type': 'order_ready',
                'order_id': orderId.toString(),
                'click_action': 'FLUTTER_NOTIFICATION_CLICK',
              },
            );
          }
        }
      }

      await _pushOrder(orderId);
      await loadOrders();
      return true;
    } catch (e) {
      debugPrint('updateDeliveryStatus error: $e');
      return false;
    }
  }

  // ─── Update payment status ───────────────────────────────────────────────────
  Future<bool> updatePaymentStatus(int orderId, String paymentStatus) async {
    try {
      final db = await DatabaseService.instance.database;
      await db.update(
        'orders',
        {'payment_status': paymentStatus},
        where: 'id = ?',
        whereArgs: [orderId],
      );

      if (paymentStatus == 'paid') {
        await db.update(
          'orders',
          {'order_status': 'received'},
          where: 'id = ?',
          whereArgs: [orderId],
        );
        final orderRows = await db.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (orderRows.isNotEmpty) {
          final userId = orderRows.first['user_id'] as int;
          await NotificationService.instance.notifyCustomerOrderStatus(
            customerId: userId,
            orderId: orderId,
            title: '💳 Payment Confirmed',
            body: 'Payment for order #$orderId has been confirmed.',
            type: 'payment_confirmed',
          );
        }
      }

      await _pushOrder(orderId);
      await loadOrders();
      return true;
    } catch (e) {
      debugPrint('updatePaymentStatus error: $e');
      return false;
    }
  }

  // ─── Cancel order ────────────────────────────────────────────────────────────
  Future<bool> cancelOrder({
    required int orderId,
    required String cancelledBy,
    String reason = 'Cancelled by user',
  }) async {
    try {
      final order = await _orderRow(orderId);
      if (order == null) return false;

      final status = order['order_status'] as String? ?? '';
      const cancellable = {
        'pending',
        'confirmed',
        'awaiting_payment',
        'received',
        'delivery_quoted',
      };
      if (!cancellable.contains(status)) return false;

      final db = await DatabaseService.instance.database;
      await db.update(
        'orders',
        {'order_status': 'cancelled'},
        where: 'id = ?',
        whereArgs: [orderId],
      );

      final customerId = order['user_id'] as int;
      final customerName = await _customerNameForOrder(orderId);
      final sellerIds = await _sellerIdsForOrder(orderId);

      if (cancelledBy == 'customer') {
        await NotificationService.instance.notifyUsers(
          userIds: sellerIds.toList(),
          title: '❌ Order #$orderId Cancelled',
          body: 'Customer $customerName cancelled their order.',
          channelId: 'seller_channel',
          data: {
            'type': 'order_cancelled',
            'order_id': orderId.toString(),
            'click_action': 'FLUTTER_NOTIFICATION_CLICK',
          },
          payload: 'order_cancelled:$orderId',
        );
        await NotificationService.instance.notifyCustomerOrderStatus(
          customerId: customerId,
          orderId: orderId,
          title: '❌ Order Cancelled',
          body: 'Your order #$orderId has been cancelled.',
          type: 'order_cancelled',
        );
      } else {
        await NotificationService.instance.notifyCustomerOrderStatus(
          customerId: customerId,
          orderId: orderId,
          title: '❌ Order Cancelled',
          body: 'Your order #$orderId was cancelled. Reason: $reason',
          type: 'order_cancelled',
        );
        await NotificationService.instance.notifyUsers(
          userIds: sellerIds.toList(),
          title: '❌ Order #$orderId Cancelled',
          body: 'Order was cancelled by the seller.',
          channelId: 'seller_channel',
          data: {
            'type': 'order_cancelled',
            'order_id': orderId.toString(),
            'click_action': 'FLUTTER_NOTIFICATION_CLICK',
          },
        );
      }

      await _pushOrder(orderId);
      await loadOrders();
      return true;
    } catch (e) {
      debugPrint('cancelOrder error: $e');
      return false;
    }
  }

  // ─── Load orders ─────────────────────────────────────────────────────────────
  /// Loads orders scoped to [_currentUserId] if set, or all orders if null.
  /// Use [forceUserId] to override the stored userId (e.g., for admin views).
  Future<void> loadOrders({int? forceUserId}) async {
    _isLoading = true;
    notifyListeners();

    try {
      if (kIsWeb) {
        _orders = [];
        return;
      }

      if (PikUpApiService.instance.isConfigured) {
        await _refreshFromApi().timeout(
          const Duration(seconds: 35),
          onTimeout: () {
            debugPrint('loadOrders: API refresh timed out');
          },
        );
        return;
      }

      final db = await DatabaseService.instance.database;
      String query = '''
        SELECT o.*, u.name as user_name, u.phone as user_phone,
               d.name as delivery_guy_name, d.phone as delivery_guy_phone
        FROM orders o
        LEFT JOIN users u ON o.user_id = u.id
        LEFT JOIN users d ON o.delivery_guy_id = d.id
      ''';

      final List<dynamic> args = [];
      final effectiveUserId = forceUserId ?? _currentUserId;
      if (effectiveUserId != null) {
        query += ' WHERE o.user_id = ?';
        args.add(effectiveUserId);
      }
      query += ' ORDER BY o.created_at DESC';

      final rows = await db.rawQuery(query, args);
      _orders = rows.map(Order.fromMap).toList();
    } catch (e) {
      debugPrint('loadOrders error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<Order>> getSellerOrders(
    int sellerId, {
    int? shopId,
    int? shopSellerId,
    String? shopName,
    String? sellerName,
  }) async {
    bool belongsToSeller(Order order) => orderBelongsToSeller(
          order,
          shopId: shopId,
          shopName: shopName,
          sellerId: sellerId,
          shopSellerId: shopSellerId,
          sellerName: sellerName,
        );

    // When API is configured, use server list (same source as web seller orders).
    if (PikUpApiService.instance.isConfigured) {
      try {
        final maps = await PikUpApiService.instance.fetchOrders();
        if (maps == null) {
          return _orders.where(belongsToSeller).toList();
        }
        final parsed = <Order>[];
        for (final map in maps) {
          try {
            parsed.add(Order.fromMap(map));
          } catch (e) {
            debugPrint('Skip malformed API seller order: $e');
          }
        }
        final visible = parsed.where(belongsToSeller).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _orders = visible;
        notifyListeners();
        return visible;
      } catch (e) {
        debugPrint('getSellerOrders API fallback: $e');
      }
    }

    if (kIsWeb) return [];
    final db = await DatabaseService.instance.database;
    final rows = await db.rawQuery('''
      SELECT DISTINCT o.*, u.name as user_name, u.phone as user_phone,
             d.name as delivery_guy_name, d.phone as delivery_guy_phone
      FROM orders o
      LEFT JOIN users u ON o.user_id = u.id
      LEFT JOIN users d ON o.delivery_guy_id = d.id
      INNER JOIN order_items oi ON o.id = oi.order_id
      INNER JOIN products p ON oi.product_id = p.id
      INNER JOIN shops s ON p.shop_id = s.id
      WHERE s.seller_id = ?
      ORDER BY o.created_at DESC
    ''', [sellerId]);
    return rows.map(Order.fromMap).toList();
  }

  int? _parseItemShopId(Map<dynamic, dynamic> item) {
    final raw = item['shop_id'] ?? item['shopId'];
    if (raw is int) return raw;
    return int.tryParse(raw?.toString() ?? '');
  }

  Future<List<Map<String, dynamic>>> getDeliveryRequests({int? deliveryGuyId}) async {
    if (kIsWeb) return [];
    final db = await DatabaseService.instance.database;

    String query = '''
      SELECT dr.*, o.delivery_address, o.delivery_latitude, o.delivery_longitude,
             o.delivery_notes, COALESCE(NULLIF(o.phone, ''), u.phone) as phone,
             o.total_amount, o.order_status,
             o.user_id, o.transport_fee, o.payment_method, o.payment_status,
             s.name as shop_name, u.name as customer_name, u.phone as user_phone,
             dg.name as delivery_guy_name, dg.phone as delivery_guy_phone
      FROM delivery_requests dr
      LEFT JOIN orders o ON dr.order_id = o.id
      LEFT JOIN shops s ON dr.shop_id = s.id
      LEFT JOIN users u ON o.user_id = u.id
      LEFT JOIN users dg ON dr.delivery_guy_id = dg.id
    ''';

    final List<dynamic> args = [];
    if (deliveryGuyId != null) {
      query += ' WHERE dr.delivery_guy_id = ?';
      args.add(deliveryGuyId);
    } else {
      // Available requests: confirmed orders not yet assigned
      query += " WHERE dr.delivery_guy_id IS NULL AND o.order_status = 'confirmed'";
    }
    query += ' ORDER BY dr.created_at DESC';

    return await db.rawQuery(query, args);
  }

  Future<List<Order>> getAllOrders() async {
    if (kIsWeb) return [];
    final db = await DatabaseService.instance.database;
    final rows = await db.rawQuery('''
      SELECT o.*, u.name as user_name, u.phone as user_phone,
             d.name as delivery_guy_name, d.phone as delivery_guy_phone
      FROM orders o
      LEFT JOIN users u ON o.user_id = u.id
      LEFT JOIN users d ON o.delivery_guy_id = d.id
      ORDER BY o.created_at DESC
    ''');
    return rows.map(Order.fromMap).toList();
  }

  Future<List<OrderItem>> getOrderItems(int orderId) async {
    if (kIsWeb) return [];
    final db = await DatabaseService.instance.database;
    final rows = await db.rawQuery('''
      SELECT oi.*, p.name as product_name, p.image as product_image,
             s.name as shop_name
      FROM order_items oi
      LEFT JOIN products p ON oi.product_id = p.id
      LEFT JOIN shops s ON oi.shop_id = s.id
      WHERE oi.order_id = ?
    ''', [orderId]);
    return rows.map(OrderItem.fromMap).toList();
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────────
  Future<int> _shopIdForProduct(int productId) async {
    final db = await DatabaseService.instance.database;
    final rows = await db.query('products',
        columns: ['shop_id'], where: 'id = ?', whereArgs: [productId]);
    if (rows.isEmpty) throw Exception('Product $productId not found');
    return rows.first['shop_id'] as int;
  }

  Future<int> _shopIdForOrder(int orderId) async {
    final db = await DatabaseService.instance.database;
    final rows = await db.query('order_items',
        columns: ['shop_id'], where: 'order_id = ?', whereArgs: [orderId]);
    if (rows.isEmpty) throw Exception('No items for order $orderId');
    return rows.first['shop_id'] as int;
  }

  Future<String> _shopName(int shopId) async {
    final db = await DatabaseService.instance.database;
    final rows = await db
        .query('shops', columns: ['name'], where: 'id = ?', whereArgs: [shopId]);
    return rows.isNotEmpty ? rows.first['name'] as String : 'Shop';
  }
  
  /// Ensure wallet exists for user. Accepts DatabaseExecutor so it can
  /// be called both from normal code and within transactions.
  Future<void> _ensureWalletExists(dynamic db, int userId) async {
    final wallets = await db.query(
      'wallets',
      where: 'user_id = ?',
      whereArgs: [userId],
    );

    if (wallets.isEmpty) {
      await db.insert('wallets', {
        'user_id': userId,
        'balance': 0.0,
        'total_earned': 0.0,
        'total_withdrawn': 0.0,
        'updated_at': DateTime.now().toIso8601String(),
      });
    }
  }

  Future<int?> _getAdminId(dynamic db) async {
    final maps =
        await db.query('users', where: 'role = ?', whereArgs: ['admin'], limit: 1);
    if (maps.isEmpty) return null;
    final id = maps.first['id'];
    if (id is int) return id;
    if (id is String) return int.tryParse(id);
    return null;
  }

  Future<bool> quoteDeliveryFee(
    int orderId, {
    required double amount,
    String? courierName,
    String? courierPhone,
    String? courierNotes,
  }) async {
    var ok = false;
    final api = PikUpApiService.instance;
    if (api.isConfigured) {
      ok = await api.quoteDeliveryFee(
        orderId,
        amount: amount,
        courierName: courierName,
        courierPhone: courierPhone,
        courierNotes: courierNotes,
      );
      if (!ok) {
        await api.syncProfile(role: 'seller');
        ok = await api.quoteDeliveryFee(
          orderId,
          amount: amount,
          courierName: courierName,
          courierPhone: courierPhone,
          courierNotes: courierNotes,
        );
      }
    } else {
      ok = true;
    }
    if (ok) {
      final free = amount <= 0;
      final db = await DatabaseService.instance.database;
      await db.update(
        'orders',
        {
          'delivery_fee_amount': amount,
          'delivery_fee_status': free ? 'paid' : 'quoted',
          'order_status': free ? 'delivery_paid' : 'delivery_quoted',
          if (courierName != null) 'courier_name': courierName,
          if (courierPhone != null) 'courier_phone': courierPhone,
          if (courierNotes != null) 'courier_notes': courierNotes,
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
      final orderRows =
          await db.query('orders', where: 'id = ?', whereArgs: [orderId]);
      if (orderRows.isNotEmpty) {
        final customerId = orderRows.first['user_id'] as int;
        await NotificationService.instance.notifyDeliveryFeeQuoted(
          customerId: customerId,
          orderId: orderId,
          amount: amount,
        );
      }
      await NotificationService.instance.notifySellerDeliveryQuoted(
        orderId: orderId,
        amount: amount,
      );
      await _pushOrder(orderId);
      await loadOrders();
    }
    return ok;
  }

  Future<bool> dispatchOrder(
    int orderId, {
    String? courierName,
    String? courierPhone,
    String? courierNotes,
  }) async {
    var ok = false;
    if (PikUpApiService.instance.isConfigured) {
      ok = await PikUpApiService.instance.dispatchOrder(
        orderId,
        courierName: courierName,
        courierPhone: courierPhone,
        courierNotes: courierNotes,
      );
    } else {
      ok = true;
    }
    if (ok) {
      final db = await DatabaseService.instance.database;
      await db.update(
        'orders',
        {
          'order_status': 'on_for_delivery',
          if (courierName != null) 'courier_name': courierName,
          if (courierPhone != null) 'courier_phone': courierPhone,
          if (courierNotes != null) 'courier_notes': courierNotes,
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
      final orderRows =
          await db.query('orders', where: 'id = ?', whereArgs: [orderId]);
      if (orderRows.isNotEmpty) {
        final customerId = orderRows.first['user_id'] as int;
        await NotificationService.instance.notifyOrderDispatched(
          customerId: customerId,
          orderId: orderId,
          courierName: courierName ?? 'Courier',
          courierPhone: courierPhone,
        );
      }
      await _pushOrder(orderId);
      await loadOrders();
    }
    return ok;
  }

  Future<bool> confirmDelivered(int orderId) async {
    var ok = false;
    if (PikUpApiService.instance.isConfigured) {
      ok = await PikUpApiService.instance.confirmDelivered(orderId);
    } else {
      ok = true;
      // Offline mirror of web settlement: credit 90% product sale to sellers.
      try {
        final row = await _orderRow(orderId);
        if (row != null) {
          final sellerAmount = (row['seller_amount'] as num?)?.toDouble() ??
              ((row['total_amount'] as num?)?.toDouble() ?? 0) * 0.9;
          final sellerIds = await _sellerIdsForOrder(orderId);
          final db = await DatabaseService.instance.database;
          for (final sellerId in sellerIds) {
            await _creditLocalWallet(
              db: db,
              userId: sellerId,
              orderId: orderId,
              amount: sellerAmount,
              type: 'product_sale',
              reference: 'sale-$orderId',
            );
          }
        }
      } catch (e) {
        debugPrint('Local seller credit on confirm failed: $e');
      }
    }
    if (ok) {
      final db = await DatabaseService.instance.database;
      await db.update(
        'orders',
        {'order_status': 'delivered'},
        where: 'id = ?',
        whereArgs: [orderId],
      );
      final sellerIds = await _sellerIdsForOrder(orderId);
      for (final sellerId in sellerIds) {
        await NotificationService.instance.notifyDeliveredConfirmed(
          sellerId: sellerId,
          orderId: orderId,
        );
      }
      await _pushOrder(orderId);
      await loadOrders();
    }
    return ok;
  }

  /// Offline wallet credit (API path settles server-side).
  Future<void> _creditLocalWallet({
    required dynamic db,
    required int userId,
    required int orderId,
    required double amount,
    required String type,
    required String reference,
  }) async {
    if (amount <= 0) return;
    final existing = await db.query(
      'transactions',
      where: 'user_id = ? AND order_id = ? AND type = ?',
      whereArgs: [userId, orderId, type],
    );
    if (existing.isNotEmpty) return;

    final wallets = await db.query(
      'wallets',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    if (wallets.isEmpty) {
      await db.insert('wallets', {
        'user_id': userId,
        'balance': amount,
        'total_earned': amount,
        'total_withdrawn': 0.0,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } else {
      final bal = (wallets.first['balance'] as num?)?.toDouble() ?? 0;
      final earned = (wallets.first['total_earned'] as num?)?.toDouble() ?? 0;
      await db.update(
        'wallets',
        {
          'balance': bal + amount,
          'total_earned': earned + amount,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'user_id = ?',
        whereArgs: [userId],
      );
    }
    await db.insert('transactions', {
      'user_id': userId,
      'order_id': orderId,
      'type': type,
      'amount': amount,
      'status': 'completed',
      'reference': reference,
      'description': reference,
      'created_at': DateTime.now().toIso8601String(),
    });

    final label = type == 'delivery_fee'
        ? 'Delivery fee'
        : type == 'product_sale'
            ? 'Product sale'
            : 'Wallet credit';
    await NotificationService.instance.notifyUser(
      userId: userId,
      title: '💰 $label credited',
      body: 'UGX ${amount.toStringAsFixed(0)} added to your wallet ($reference).',
      channelId: 'seller_channel',
      data: {
        'type': 'wallet_credit',
        'order_id': orderId.toString(),
        'click_action': 'FLUTTER_NOTIFICATION_CLICK',
      },
      payload: 'wallet_credit:$orderId',
    );
  }

  /// Mark delivery fee paid locally and credit seller 100% (offline only).
  /// Always notifies sellers; wallet credit is skipped when API settles server-side.
  Future<void> markDeliveryFeePaidLocally(int orderId) async {
    final db = await DatabaseService.instance.database;
    final row = await _orderRow(orderId);
    if (row == null) return;

    final alreadyPaid =
        (row['delivery_fee_status']?.toString() ?? '') == 'paid';
    final fee = (row['delivery_fee_amount'] as num?)?.toDouble() ?? 0;
    final sellerIds = await _sellerIdsForOrder(orderId);

    if (!alreadyPaid) {
      await db.update(
        'orders',
        {
          'delivery_fee_status': 'paid',
          'order_status': 'delivery_paid',
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );

      // Offline mirror only — API credits the seller wallet on settlement.
      if (!PikUpApiService.instance.isConfigured) {
        for (final sellerId in sellerIds) {
          await _creditLocalWallet(
            db: db,
            userId: sellerId,
            orderId: orderId,
            amount: fee,
            type: 'delivery_fee',
            reference: 'delivery-$orderId',
          );
        }
      }
      await _pushOrder(orderId);
      await loadOrders();
    }

    for (final sellerId in sellerIds) {
      await NotificationService.instance.notifyDeliveryFeePaid(
        sellerId: sellerId,
        orderId: orderId,
        amount: fee,
      );
    }
  }
}
