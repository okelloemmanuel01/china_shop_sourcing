import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_bootstrap.dart';
import 'navigation_service.dart';

// Background message handler
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  print('Handling background message: ${message.messageId}');
}

class NotificationService {
  static final NotificationService instance = NotificationService._init();

  FirebaseMessaging? _fcm;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  String? _fcmToken;
  int? _currentUserId;
  String? _currentFirebaseUid;

  /// Called when a ride-request notification is received or tapped (driver app).
  void Function(int rideId)? onRideRequestReceived;

  NotificationService._init();

  FirebaseMessaging? get _messaging {
    if (kIsWeb || !FirebaseBootstrap.isReady) return null;
    return _fcm ??= FirebaseMessaging.instance;
  }

  String? get fcmToken => _fcmToken;
  int? get currentUserId => _currentUserId;

  Future<void> initialize() async {
    if (kIsWeb) {
      print('Notifications not supported on web');
      return;
    }

    final fcm = _messaging;
    if (fcm == null) {
      print('Firebase Messaging unavailable');
      return;
    }

    try {
      // Request permission
      NotificationSettings settings = await fcm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        print('User granted notification permission');
      } else {
        print('User declined notification permission');
        return;
      }

      // Initialize local notifications
      await _initializeLocalNotifications();

      // Get FCM token
      _fcmToken = await fcm.getToken();
      print('FCM Token: $_fcmToken');
      
      // Save token to preferences
      if (_fcmToken != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('fcm_token', _fcmToken!);
      }

      // Listen for token refresh
      fcm.onTokenRefresh.listen((newToken) {
        _fcmToken = newToken;
        _saveTokenToPreferences(newToken);
        _persistFcmTokenIfBound();
      });

      // Set up background message handler
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

      // Handle foreground messages
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

      // Handle notification tap when app is in background
      FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

      // Check if app was opened from a notification
      RemoteMessage? initialMessage = await fcm.getInitialMessage();
      if (initialMessage != null) {
        _handleNotificationTap(initialMessage);
      }

    } catch (e) {
      print('Error initializing notifications: $e');
    }
  }

  Future<void> _initializeLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    // Create notification channels for Android
    const orderChannel = AndroidNotificationChannel(
      'orders_channel',
      'Order Updates',
      description: 'Notifications for order status updates',
      importance: Importance.high,
      playSound: true,
    );

    const deliveryChannel = AndroidNotificationChannel(
      'delivery_channel',
      'Delivery Updates',
      description: 'Notifications for delivery requests and updates',
      importance: Importance.high,
      playSound: true,
    );

    const sellerChannel = AndroidNotificationChannel(
      'seller_channel',
      'Seller Notifications',
      description: 'Notifications for new orders and sales',
      importance: Importance.high,
      playSound: true,
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(orderChannel);
    
    await _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(deliveryChannel);
    
    await _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(sellerChannel);

    const rideChannel = AndroidNotificationChannel(
      'ride_requests_channel',
      'Ride Requests',
      description: 'Incoming ride requests for drivers',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );
    await _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(rideChannel);
  }

  void _handleForegroundMessage(RemoteMessage message) {
    print('Foreground message received: ${message.notification?.title}');
    
    final data = message.data;
    final type = data['type']?.toString();
    final id = data['order_id']?.toString() ?? data['ride_id']?.toString();

    if (type == 'ride_request') {
      final rideId = int.tryParse(id ?? '');
      if (rideId != null) {
        onRideRequestReceived?.call(rideId);
      }
    }

    if (message.notification != null) {
      _showLocalNotification(
        title: message.notification!.title ?? 'China Shop Sourcing',
        body: message.notification!.body ?? '',
        payload: type != null && id != null ? '$type:$id' : null,
        channelId: _getChannelId(type),
      );
    }
  }

  void _handleNotificationTap(RemoteMessage message) {
    _routeFromNotificationData(message.data);
  }

  void _onNotificationTapped(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.startsWith('ride_request:')) {
      final rideId = int.tryParse(payload.substring('ride_request:'.length));
      if (rideId != null) {
        onRideRequestReceived?.call(rideId);
      }
    }
    _routeFromPayload(payload);
  }

  void _routeFromNotificationData(Map<String, dynamic> data) {
    final type = data['type']?.toString();
    final id = data['order_id']?.toString() ?? data['ride_id']?.toString();
    _navigateForType(type, id);
  }

  void _routeFromPayload(String? payload) {
    if (payload == null || !payload.contains(':')) return;
    final sep = payload.indexOf(':');
    _navigateForType(payload.substring(0, sep), payload.substring(sep + 1));
  }

  void _navigateForType(String? type, String? id) {
    final nav = NavigationService.instance.navigatorKey.currentState;
    if (nav == null || type == null) return;

    if (type == 'ride_request') {
      final rideId = int.tryParse(id ?? '');
      if (rideId != null) {
        onRideRequestReceived?.call(rideId);
      }
      nav.pushNamed('/driver-dashboard');
      return;
    }

    switch (type) {
      case 'new_order':
      case 'delivery_quote_set':
      case 'delivery_fee_paid':
      case 'wallet_credit':
      case 'withdrawal_initiated':
      case 'withdrawal_failed':
      case 'withdrawal_success':
      case 'seller_order_delivered':
        nav.pushNamed('/seller-dashboard');
        break;
      case 'order_placed':
      case 'order_confirmed':
      case 'order_ready':
      case 'order_out_for_delivery':
      case 'order_dispatched':
      case 'delivery_fee_quoted':
      case 'order_delivered':
      case 'order_cancelled':
      case 'order_picked_up':
      case 'payment_confirmed':
      case 'rate_order':
        nav.pushNamed('/user-dashboard');
        break;
      case 'delivery_request':
      case 'delivery_accepted':
      case 'delivery_completed':
        nav.pushNamed('/delivery-dashboard');
        break;
      case 'ride_cancelled':
        nav.pushNamed('/driver-dashboard');
        break;
      case 'ride_accepted':
      case 'driver_arrived':
      case 'ride_in_progress':
      case 'ride_completed':
      case 'ride_expired':
      case 'rate_driver':
        nav.pushNamed('/ride-tracking');
        break;
      case 'admin_new_user':
        nav.pushNamed('/admin-dashboard');
        break;
      default:
        break;
    }
  }

  String _getChannelId(String? type) {
    switch (type) {
      case 'new_order':
      case 'delivery_quote_set':
      case 'order_cancelled':
      case 'order_picked_up':
      case 'low_stock':
        return 'seller_channel';
      case 'delivery_request':
      case 'delivery_accepted':
      case 'delivery_completed':
        return 'delivery_channel';
      case 'ride_request':
      case 'ride_accepted':
      case 'driver_arrived':
      case 'ride_in_progress':
      case 'ride_completed':
      case 'ride_cancelled':
      case 'ride_expired':
        return 'ride_requests_channel';
      default:
        return 'orders_channel';
    }
  }

  Future<void> _showLocalNotification({
    required String title,
    required String body,
    String? payload,
    String channelId = 'orders_channel',
  }) async {
    final importance = channelId == 'ride_requests_channel'
        ? Importance.max
        : Importance.high;
    final priority = channelId == 'ride_requests_channel'
        ? Priority.max
        : Priority.high;

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelId == 'ride_requests_channel'
          ? 'Ride Requests'
          : channelId == 'seller_channel'
              ? 'Seller Notifications'
              : channelId == 'delivery_channel'
                  ? 'Delivery Updates'
                  : 'Order Updates',
      importance: importance,
      priority: priority,
      playSound: true,
      icon: '@mipmap/ic_launcher',
      fullScreenIntent: channelId == 'ride_requests_channel',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      notificationDetails,
      payload: payload,
    );

    _onNotificationShown(
      title: title,
      body: body,
      userId: _currentUserId,
    );
  }

  Future<void> _saveTokenToPreferences(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('fcm_token', token);
  }

  // User notifications
  Future<void> sendOrderPlacedNotification(int orderId, String customerName) async {
    await _showLocalNotification(
      title: '🎉 Order Placed Successfully!',
      body: 'Your order #$orderId has been placed. We\'ll notify you when it\'s confirmed.',
      channelId: 'orders_channel',
    );
  }

  Future<void> sendOrderConfirmedNotification(int orderId) async {
    await _showLocalNotification(
      title: '✅ Order Confirmed',
      body: 'Your order #$orderId has been confirmed by the seller and is being prepared.',
      channelId: 'orders_channel',
    );
  }

  Future<void> sendOrderReadyNotification(int orderId) async {
    await _showLocalNotification(
      title: '📦 Order Ready for Delivery',
      body: 'Your order #$orderId is ready and will be delivered soon.',
      channelId: 'orders_channel',
    );
  }

  Future<void> sendOrderOutForDeliveryNotification(int orderId, String deliveryGuyName) async {
    await _showLocalNotification(
      title: '🚚 Order Out for Delivery',
      body: 'Your order #$orderId is on the way! $deliveryGuyName is delivering your order.',
      channelId: 'orders_channel',
    );
  }

  Future<void> sendOrderDeliveredNotification(int orderId) async {
    await _showLocalNotification(
      title: '✨ Order Delivered',
      body: 'Your order #$orderId has been delivered. Thank you for shopping with us!',
      channelId: 'orders_channel',
    );
  }

  // Seller notifications
  Future<void> sendNewOrderNotification(int orderId, String customerName, double amount) async {
    await _showLocalNotification(
      title: '🛍️ New Order Received!',
      body: 'Order #$orderId from $customerName - UGX ${amount.toStringAsFixed(0)}',
      channelId: 'seller_channel',
    );
  }

  Future<void> sendOrderCancelledNotification(int orderId) async {
    await _showLocalNotification(
      title: '❌ Order Cancelled',
      body: 'Order #$orderId has been cancelled by the customer.',
      channelId: 'seller_channel',
    );
  }

  Future<void> sendLowStockNotification(String productName, int quantity) async {
    await _showLocalNotification(
      title: '⚠️ Low Stock Alert',
      body: '$productName is running low (only $quantity left). Please restock soon.',
      channelId: 'seller_channel',
    );
  }

  // Delivery guy notifications
  Future<void> sendNewDeliveryRequestNotification(int orderId, String shopName, String deliveryAddress) async {
    await _showLocalNotification(
      title: '🚴 New Delivery Request',
      body: 'Order #$orderId from $shopName to $deliveryAddress',
      channelId: 'delivery_channel',
    );
  }

  Future<void> sendDeliveryAcceptedNotification(int orderId) async {
    await _showLocalNotification(
      title: '✅ Delivery Accepted',
      body: 'You have accepted delivery for order #$orderId. Please pick it up from the shop.',
      channelId: 'delivery_channel',
    );
  }

  Future<void> sendDeliveryCompletedNotification(int orderId, double earnings) async {
    await _showLocalNotification(
      title: '💰 Delivery Completed',
      body: 'Order #$orderId delivered successfully! You earned UGX ${earnings.toStringAsFixed(0)}',
      channelId: 'delivery_channel',
    );
  }

  // Admin notifications
  Future<void> sendNewUserRegistrationNotification(String userName, String role) async {
    await _showLocalNotification(
      title: '👤 New User Registration',
      body: '$userName registered as $role',
      channelId: 'orders_channel',
    );
  }

  Future<void> sendSystemAlertNotification(String title, String message) async {
    await _showLocalNotification(
      title: '🔔 $title',
      body: message,
      channelId: 'orders_channel',
    );
  }

  // Subscribe to topics based on user role
  Future<void> subscribeToRoleTopic(String role) async {
    if (kIsWeb) return;
    final fcm = _messaging;
    if (fcm == null) return;
    
    try {
      switch (role) {
        case 'user':
          await fcm.subscribeToTopic('users');
          break;
        case 'seller':
          await fcm.subscribeToTopic('sellers');
          break;
        case 'admin':
          await fcm.subscribeToTopic('admins');
          break;
        case 'ride':
          await fcm.subscribeToTopic('drivers');
          break;
      }
      print('Subscribed to $role topic');
    } catch (e) {
      print('Error subscribing to topic: $e');
    }
  }

  Future<void> unsubscribeFromRoleTopic(String role) async {
    if (kIsWeb) return;
    final fcm = _messaging;
    if (fcm == null) return;
    
    try {
      switch (role) {
        case 'user':
          await fcm.unsubscribeFromTopic('users');
          break;
        case 'seller':
          await fcm.unsubscribeFromTopic('sellers');
          break;
        case 'admin':
          await fcm.unsubscribeFromTopic('admins');
          break;
        case 'ride':
          await fcm.unsubscribeFromTopic('drivers');
          break;
      }
      print('Unsubscribed from $role topic');
    } catch (e) {
      print('Error unsubscribing from topic: $e');
    }
  }

  // Cancel all notifications
  Future<void> cancelAllNotifications() async {
    await _localNotifications.cancelAll();
  }

  // Cancel specific notification
  Future<void> cancelNotification(int id) async {
    await _localNotifications.cancel(id);
  }

  // ============== RIDE REQUEST NOTIFICATIONS ==============
  
  /// Send ride request notification to driver
  /// Shows pickup, destination, and trip cost
  /// Request expires after 1 minute
  Future<void> sendRideRequestNotification({
    required String driverName,
    required String pickupAddress,
    required String destinationAddress,
    required double tripCost,
    required double distance,
    required int rideId,
  }) async {
    const rideChannel = AndroidNotificationChannel(
      'ride_requests_channel',
      'Ride Requests',
      description: 'Active ride requests from customers',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(rideChannel);

    final title = '🚗 New Ride Request - $distance km';
    final body = '📍 From: $pickupAddress\n📍 To: $destinationAddress\nCost: UGX ${tripCost.toStringAsFixed(0)}\n⏱️ Expires in 1 minute';

    await _showLocalNotification(
      title: title,
      body: body,
      channelId: 'ride_requests_channel',
      payload: 'ride_request:$rideId',
    );
  }

  /// Send ride expired notification (no drivers available)
  Future<void> sendRideExpiredNotification(int rideId) async {
    await _showLocalNotification(
      title: '⚠️ Ride Request Expired',
      body: 'No drivers available for your ride. Please try again.',
      channelId: 'orders_channel',
    );
  }

  /// Driver accepted ride notification to customer
  Future<void> sendRideAcceptedNotification({
    required int rideId,
    required String driverName,
    required String driverPhone,
    required double pickupLat,
    required double pickupLng,
  }) async {
    await _showLocalNotification(
      title: '✅ Driver Accepted Your Ride!',
      body: '$driverName is heading to pick you up. Phone: $driverPhone',
      channelId: 'ride_requests_channel',
      payload: 'ride_accepted:$rideId',
    );
  }

  /// Driver arrived notification to customer
  Future<void> sendDriverArrivedNotification({
    required int rideId,
    required String driverName,
    required String vehicleInfo,
  }) async {
    await _showLocalNotification(
      title: '🚕 Driver Arrived!',
      body: '$driverName in $vehicleInfo is waiting for you. Please get in.',
      channelId: 'ride_requests_channel',
      payload: 'driver_arrived:$rideId',
    );
  }

  /// Ride in progress notification
  Future<void> sendRideInProgressNotification(int rideId, String driverName) async {
    await _showLocalNotification(
      title: '🚗 Ride In Progress',
      body: '$driverName is taking you to your destination.',
      channelId: 'ride_requests_channel',
      payload: 'ride_in_progress:$rideId',
    );
  }

  /// Ride completed notification
  Future<void> sendRideCompletedNotification({
    required int rideId,
    required double fare,
    required double distance,
    required String durationMinutes,
  }) async {
    await _showLocalNotification(
      title: '✨ Ride Completed',
      body: 'Distance: ${distance.toStringAsFixed(1)} km | Duration: $durationMinutes | Fare: UGX ${fare.toStringAsFixed(0)}',
      channelId: 'ride_requests_channel',
      payload: 'ride_completed:$rideId',
    );
  }

  // ============== ORDER NOTIFICATIONS (SELLERS) ==============

  /// Seller notification - new order placed
  Future<void> sendSellerNewOrderNotification({
    required int orderId,
    required String customerName,
    required double orderAmount,
    required String orderNumber,
  }) async {
    final body = 'Customer: $customerName\nAmount: UGX ${orderAmount.toStringAsFixed(0)}';
    
    await _showLocalNotification(
      title: '🛍️ New Order #$orderNumber',
      body: body,
      channelId: 'seller_channel',
      payload: 'order_placed:$orderId',
    );
  }

  /// Seller notification - order cancelled
  Future<void> sendSellerOrderCancelledNotification({
    required int orderId,
    required String orderNumber,
    required String customerName,
  }) async {
    await _showLocalNotification(
      title: '❌ Order #$orderNumber Cancelled',
      body: 'Customer $customerName cancelled their order.',
      channelId: 'seller_channel',
      payload: 'order_cancelled:$orderId',
    );
  }

  /// Seller notification - order picked up for delivery
  Future<void> sendSellerOrderPickedUpNotification({
    required int orderId,
    required String orderNumber,
    required String deliveryGuyName,
  }) async {
    await _showLocalNotification(
      title: '✅ Order #$orderNumber Picked Up',
      body: '$deliveryGuyName has picked up the order for delivery.',
      channelId: 'seller_channel',
      payload: 'order_picked_up:$orderId',
    );
  }

  // ============== ORDER NOTIFICATIONS (CUSTOMERS) ==============

  /// Customer notification - order confirmed by seller
  Future<void> sendCustomerOrderConfirmedNotification({
    required int orderId,
    required String orderNumber,
    required String sellerName,
  }) async {
    await _showLocalNotification(
      title: '✅ Order #$orderNumber Confirmed',
      body: '$sellerName has confirmed your order. It will be ready soon.',
      channelId: 'orders_channel',
      payload: 'order_confirmed:$orderId',
    );
  }

  /// Customer notification - order ready for delivery
  Future<void> sendCustomerOrderReadyNotification({
    required int orderId,
    required String orderNumber,
  }) async {
    await _showLocalNotification(
      title: '📦 Order #$orderNumber Ready',
      body: 'Your order is ready and waiting for a delivery driver.',
      channelId: 'orders_channel',
      payload: 'order_ready:$orderId',
    );
  }

  /// Customer notification - order out for delivery
  Future<void> sendCustomerOrderOutForDeliveryNotification({
    required int orderId,
    required String orderNumber,
    required String deliveryGuyName,
    required String deliveryPhone,
  }) async {
    await _showLocalNotification(
      title: '🚚 Order #$orderNumber Out for Delivery',
      body: '$deliveryGuyName is on the way. Phone: $deliveryPhone',
      channelId: 'orders_channel',
      payload: 'order_out_for_delivery:$orderId',
    );
  }

  /// Customer notification - order delivered
  Future<void> sendCustomerOrderDeliveredNotification({
    required int orderId,
    required String orderNumber,
  }) async {
    await _showLocalNotification(
      title: '✨ Order #$orderNumber Delivered',
      body: 'Thank you for your purchase! Rate your delivery experience.',
      channelId: 'orders_channel',
      payload: 'order_delivered:$orderId',
    );
  }

  /// Customer notification - order cancelled
  Future<void> sendCustomerOrderCancelledNotification({
    required int orderId,
    required String orderNumber,
    required String reason,
  }) async {
    await _showLocalNotification(
      title: '❌ Order #$orderNumber Cancelled',
      body: 'Reason: $reason. Your payment has been refunded.',
      channelId: 'orders_channel',
      payload: 'order_cancelled:$orderId',
    );
  }

  // ============== DELIVERY GUY NOTIFICATIONS ==============

  /// Delivery guy notification - new order to deliver
  Future<void> sendDeliveryGuyNewDeliveryNotification({
    required int orderId,
    required String orderNumber,
    required String shopName,
    required String shopAddress,
    required String customerAddress,
    required String customerName,
    required double deliveryFee,
  }) async {
    final body = 'From: $shopName ($shopAddress)\nTo: $customerName ($customerAddress)\nFee: UGX ${deliveryFee.toStringAsFixed(0)}';
    
    await _showLocalNotification(
      title: '🚴 Delivery Request #$orderNumber',
      body: body,
      channelId: 'delivery_channel',
      payload: 'delivery_request:$orderId',
    );
  }

  /// Delivery guy notification - delivery completed
  Future<void> sendDeliveryGuyDeliveryCompletedNotification({
    required int orderId,
    required String orderNumber,
    required double earnings,
  }) async {
    await _showLocalNotification(
      title: '💰 Delivery #$orderNumber Completed',
      body: 'You earned UGX ${earnings.toStringAsFixed(0)}. Total balance updated.',
      channelId: 'delivery_channel',
      payload: 'delivery_completed:$orderId',
    );
  }

  // ============== PAYMENT NOTIFICATIONS ==============

  /// Payment confirmed notification for all parties
  Future<void> sendPaymentConfirmedNotification({
    required String recipientName,
    required double amount,
    required String transactionId,
  }) async {
    await _showLocalNotification(
      title: '💳 Payment Confirmed',
      body: 'Amount: UGX ${amount.toStringAsFixed(0)} | Ref: $transactionId',
      channelId: 'orders_channel',
      payload: 'payment_confirmed:$transactionId',
    );
  }

  // ============== RATING REQUESTS ==============

  /// Request customer to rate driver
  Future<void> sendRateDriverRequestNotification({
    required int rideId,
    required String driverName,
  }) async {
    await _showLocalNotification(
      title: '⭐ Rate Your Driver',
      body: 'Please rate $driverName to help improve our service.',
      channelId: 'orders_channel',
      payload: 'rate_driver:$rideId',
    );
  }

  /// Request customer to rate order delivery
  Future<void> sendRateOrderRequestNotification({
    required int orderId,
    required String orderNumber,
  }) async {
    await _showLocalNotification(
      title: '⭐ Rate Your Order',
      body: 'How was your delivery experience for order #$orderNumber?',
      channelId: 'orders_channel',
      payload: 'rate_order:$orderId',
    );
  }

  // ── Notification stream & unread count ──────────────────────────────────────

  /// Stream of new notification events (fires when a local notification is shown).
  final StreamController<Map<String, dynamic>> _notificationController =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get stream => _notificationController.stream;

  /// Track unread notification count per user.
  final Map<int, int> _unreadCounts = {};

  /// Get unread notification count for a user.
  Future<int> unreadCount(int userId) async {
    return _unreadCounts[userId] ?? 0;
  }

  /// Mark all notifications as read for a user.
  Future<void> markAllRead(int userId) async {
    _unreadCounts[userId] = 0;
  }

  /// Internal: increment unread count and emit to stream.
  void _onNotificationShown({
    required String title,
    required String body,
    int? userId,
  }) {
    if (userId != null) {
      _unreadCounts[userId] = (_unreadCounts[userId] ?? 0) + 1;
    }
    _notificationController.add({
      'title': title,
      'body': body,
      'userId': userId,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  /// Close the notification stream (call on app shutdown).
  void close() {
    _notificationController.close();
  }

  // ── User binding & cross-device push ───────────────────────────────────────

  void bindUser({required int? localUserId, String? firebaseUid}) {
    _currentUserId = localUserId;
    _currentFirebaseUid = firebaseUid;
  }

  /// Call after login/register to save token and subscribe to role topic.
  Future<void> onAuthenticated({
    required int localUserId,
    required String role,
    String? firebaseUid,
  }) async {
    bindUser(localUserId: localUserId, firebaseUid: firebaseUid);
    await subscribeToRoleTopic(role);
    if (firebaseUid != null && firebaseUid.isNotEmpty) {
      await _persistFcmToken(
        localUserId: localUserId,
        role: role,
        firebaseUid: firebaseUid,
      );
    }
  }

  Future<void> onLoggedOut(String role) async {
    await unsubscribeFromRoleTopic(role);
    bindUser(localUserId: null, firebaseUid: null);
  }

  Future<void> _persistFcmTokenIfBound() async {
    if (_currentFirebaseUid == null || _currentUserId == null) return;
    final prefs = await SharedPreferences.getInstance();
    final role = prefs.getString('user_role') ?? 'user';
    await _persistFcmToken(
      localUserId: _currentUserId!,
      role: role,
      firebaseUid: _currentFirebaseUid!,
    );
  }

  Future<void> _persistFcmToken({
    required int localUserId,
    required String role,
    required String firebaseUid,
  }) async {
    if (kIsWeb) return;
    final fcm = _messaging;
    if (fcm == null) return;
    _fcmToken ??= await fcm.getToken();
    if (_fcmToken == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_role', role);
      await FirebaseFirestore.instance.collection('users').doc(firebaseUid).set({
        'id': localUserId,
        'fcm_token': _fcmToken,
        'role': role,
        'fcm_updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('FCM token persist error: $e');
    }
  }

  /// Look up a user's FCM token from Firestore by local SQLite user id.
  Future<String?> getFcmTokenForUser(int userId) async {
    if (kIsWeb) return null;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .where('id', isEqualTo: userId)
          .limit(1)
          .get();
      if (snap.docs.isEmpty) return null;
      return snap.docs.first.data()['fcm_token'] as String?;
    } catch (e) {
      debugPrint('FCM token lookup error for user $userId: $e');
      return null;
    }
  }

  /// Push to a specific user: local if current device, FCM token otherwise.
  Future<void> notifyUser({
    required int userId,
    required String title,
    required String body,
    required String channelId,
    required Map<String, String> data,
    String? payload,
  }) async {
    if (userId == _currentUserId) {
      await _showLocalNotification(
        title: title,
        body: body,
        channelId: channelId,
        payload: payload,
      );
      return;
    }

    final token = await getFcmTokenForUser(userId);
    if (token != null && token.isNotEmpty) {
      await _queueFcm(
        title: title,
        body: body,
        channelId: channelId,
        token: token,
        data: data,
      );
    }
  }

  Future<void> notifyUsers({
    required List<int> userIds,
    required String title,
    required String body,
    required String channelId,
    required Map<String, String> data,
    String? payload,
  }) async {
    final unique = userIds.toSet();
    for (final id in unique) {
      await notifyUser(
        userId: id,
        title: title,
        body: body,
        channelId: channelId,
        data: data,
        payload: payload,
      );
    }
  }

  Future<void> notifySellersNewOrder({
    required int orderId,
    required List<int> sellerIds,
    required String customerName,
    required double amount,
  }) async {
    var delivered = 0;
    for (final sellerId in sellerIds.toSet()) {
      final token = await getFcmTokenForUser(sellerId);
      if (token != null && token.isNotEmpty) {
        await _queueFcm(
          title: '🛍️ New Order #$orderId',
          body: 'From $customerName — UGX ${amount.toStringAsFixed(0)}',
          channelId: 'seller_channel',
          token: token,
          data: {
            'type': 'new_order',
            'order_id': orderId.toString(),
            'click_action': 'FLUTTER_NOTIFICATION_CLICK',
          },
        );
        delivered++;
      } else {
        // Still show locally if this device is that seller.
        await notifyUser(
          userId: sellerId,
          title: '🛍️ New Order #$orderId',
          body: 'From $customerName — UGX ${amount.toStringAsFixed(0)}',
          channelId: 'seller_channel',
          data: {
            'type': 'new_order',
            'order_id': orderId.toString(),
            'click_action': 'FLUTTER_NOTIFICATION_CLICK',
          },
          payload: 'new_order:$orderId',
        );
        delivered++;
      }
    }
    if (delivered == 0) {
      debugPrint(
        'notifySellersNewOrder: no FCM tokens for sellers $sellerIds '
        '(skipped sellers topic broadcast)',
      );
    }
  }

  Future<void> notifyCustomerOrderStatus({
    required int customerId,
    required int orderId,
    required String title,
    required String body,
    required String type,
    String? payload,
  }) async {
    await notifyUser(
      userId: customerId,
      title: title,
      body: body,
      channelId: 'orders_channel',
      data: {
        'type': type,
        'order_id': orderId.toString(),
        'click_action': 'FLUTTER_NOTIFICATION_CLICK',
      },
      payload: payload ?? '$type:$orderId',
    );
  }

  Future<void> notifyRideStatusToCustomer({
    required int clientId,
    required int rideId,
    required String title,
    required String body,
    required String type,
  }) async {
    await notifyUser(
      userId: clientId,
      title: title,
      body: body,
      channelId: 'ride_requests_channel',
      data: {
        'type': type,
        'ride_id': rideId.toString(),
        'click_action': 'FLUTTER_NOTIFICATION_CLICK',
      },
      payload: '$type:$rideId',
    );
  }

  Future<void> pushRideCancelledToDrivers({required int rideId}) async {
    await _queueFcm(
      title: 'Ride Cancelled',
      body: 'Ride #$rideId was cancelled by the customer.',
      channelId: 'ride_requests_channel',
      topic: 'drivers',
      data: {
        'type': 'ride_cancelled',
        'ride_id': rideId.toString(),
        'click_action': 'FLUTTER_NOTIFICATION_CLICK',
      },
    );
  }

  Future<void> notifyAdmins({
    required String title,
    required String body,
    required String type,
    int? orderId,
    String? shopName,
  }) async {
    await _queueFcm(
      title: title,
      body: body,
      channelId: 'orders_channel',
      topic: 'admins',
      data: {
        'type': type,
        if (orderId != null) 'order_id': orderId.toString(),
        if (shopName != null) 'shop_name': shopName,
        'click_action': 'FLUTTER_NOTIFICATION_CLICK',
      },
    );
  }

  // ── FCM queue helpers (all background pushes go through Cloud Function) ───

  /// Generic helper — writes one doc to fcm_queue; Cloud Function sends it.
  Future<void> _queueFcm({
    required String title,
    required String body,
    required String channelId,
    required Map<String, String> data,
    String? topic,
    String? token,
    String priority = 'high',
  }) async {
    if (kIsWeb) return;
    try {
      await FirebaseFirestore.instance.collection('fcm_queue').add({
        'type': token != null ? 'token' : 'topic',
        if (token != null) 'token': token,
        if (topic != null) 'topic': topic,
        'title': title,
        'body': body,
        'data': data,
        'channel_id': channelId,
        'priority': priority,
        'created_at': FieldValue.serverTimestamp(),
        'status': 'pending',
      });
    } catch (e) {
      debugPrint('FCM queue write error: $e');
    }
  }

  /// Push ride request to ALL drivers (topic push — works with screen off).
  Future<void> sendRideRequestToDriversTopic({
    required String pickupAddress,
    required String destinationAddress,
    required double fare,
    required double distanceKm,
    required int rideId,
  }) async {
    await _queueFcm(
      title: '🚗 New Ride Request — ${distanceKm.toStringAsFixed(1)} km',
      body: '📍 $pickupAddress → $destinationAddress\nUGX ${fare.toStringAsFixed(0)}',
      channelId: 'ride_requests_channel',
      topic: 'drivers',
      data: {
        'type': 'ride_request',
        'ride_id': rideId.toString(),
        'click_action': 'FLUTTER_NOTIFICATION_CLICK',
      },
    );
  }

  /// Push new-order alert to ALL sellers (topic push — works with screen off).
  Future<void> pushNewOrderToSellers({
    required int orderId,
    required String customerName,
    required double amount,
  }) async {
    await _queueFcm(
      title: '🛍️ New Order #$orderId',
      body: 'From $customerName — UGX ${amount.toStringAsFixed(0)}',
      channelId: 'seller_channel',
      topic: 'sellers',
      data: {
        'type': 'new_order',
        'order_id': orderId.toString(),
        'click_action': 'FLUTTER_NOTIFICATION_CLICK',
      },
    );
  }

  /// Confirm on the seller device that a delivery quote was saved.
  Future<void> notifySellerDeliveryQuoted({
    required int orderId,
    required double amount,
  }) async {
    await _showLocalNotification(
      title: amount > 0 ? '📦 Delivery quote sent' : '🎁 Free delivery set',
      body: amount > 0
          ? 'Order #$orderId — buyer was asked to pay UGX ${amount.toStringAsFixed(0)} delivery.'
          : 'Order #$orderId — delivery is free. Confirm the order to send it out.',
      channelId: 'seller_channel',
      payload: 'delivery_quote_set:$orderId',
    );
  }

  /// Notify buyer that seller quoted a delivery fee.
  Future<void> notifyDeliveryFeeQuoted({
    required int customerId,
    required int orderId,
    required double amount,
  }) async {
    await notifyCustomerOrderStatus(
      customerId: customerId,
      orderId: orderId,
      title: amount > 0 ? '📦 Delivery fee quoted' : '🎁 Free delivery',
      body: amount > 0
          ? 'Order #$orderId — pay UGX ${amount.toStringAsFixed(0)} delivery fee to proceed.'
          : 'Order #$orderId — the seller set delivery as free. No payment needed.',
      type: 'delivery_fee_quoted',
    );
  }

  /// Notify seller that delivery fee was paid.
  Future<void> notifyDeliveryFeePaid({
    required int sellerId,
    required int orderId,
    required double amount,
  }) async {
    await notifyUser(
      userId: sellerId,
      title: '💰 Delivery fee paid',
      body: 'Order #$orderId — UGX ${amount.toStringAsFixed(0)} delivery fee received.',
      channelId: 'seller_channel',
      data: {
        'type': 'delivery_fee_paid',
        'order_id': orderId.toString(),
        'click_action': 'FLUTTER_NOTIFICATION_CLICK',
      },
    );
  }

  /// Notify buyer that order is on the way with courier details.
  Future<void> notifyOrderDispatched({
    required int customerId,
    required int orderId,
    required String courierName,
    String? courierPhone,
  }) async {
    await notifyCustomerOrderStatus(
      customerId: customerId,
      orderId: orderId,
      title: '🚚 Order on the way',
      body: courierPhone != null && courierPhone.isNotEmpty
          ? '$courierName ($courierPhone) is delivering order #$orderId.'
          : '$courierName is delivering order #$orderId.',
      type: 'order_dispatched',
    );
  }

  /// Notify seller that buyer confirmed delivery.
  Future<void> notifyDeliveredConfirmed({
    required int sellerId,
    required int orderId,
  }) async {
    await notifyUser(
      userId: sellerId,
      title: '✅ Order delivered',
      body: 'Customer confirmed delivery for order #$orderId.',
      channelId: 'seller_channel',
      data: {
        'type': 'seller_order_delivered',
        'order_id': orderId.toString(),
        'click_action': 'FLUTTER_NOTIFICATION_CLICK',
      },
    );
  }

  /// @deprecated Delivery role removed — no-op for legacy callers.
  Future<void> pushDeliveryAvailableToDeliveryGuys({
    required int orderId,
    required String shopName,
    required String deliveryAddress,
  }) async {}

  /// Push order status update to a specific customer device token.
  Future<void> pushOrderStatusToCustomer({
    required String? customerToken,
    required int orderId,
    required String title,
    required String body,
    required String type,
  }) async {
    if (customerToken == null || customerToken.isEmpty) return;
    await _queueFcm(
      title: title,
      body: body,
      channelId: 'orders_channel',
      token: customerToken,
      data: {
        'type': type,
        'order_id': orderId.toString(),
        'click_action': 'FLUTTER_NOTIFICATION_CLICK',
      },
    );
  }
}
