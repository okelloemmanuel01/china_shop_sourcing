import 'package:flutter/foundation.dart';
import 'dart:async';
import '../models/notification_model.dart';
import '../services/notification_service.dart';

/// Provider to manage ride request notifications and timeouts
/// Handles 2-minute timeout for ride requests
class RideNotificationProvider extends ChangeNotifier {
  final NotificationService _notificationService = NotificationService.instance;
  
  final Map<int, PendingRideRequest> _pendingRides = {};
  final Map<int, Timer> _rideTimers = {};
  
  List<PendingRideRequest> get pendingRides => _pendingRides.values.toList();
  int get pendingRidesCount => _pendingRides.length;

  /// Add a new ride request with 2-minute timeout
  void addRideRequest(PendingRideRequest rideRequest) {
    _pendingRides[rideRequest.rideId] = rideRequest;
    
    // Send notification to driver
    _notificationService.sendRideRequestNotification(
      driverName: 'Driver',
      pickupAddress: rideRequest.pickupAddress,
      destinationAddress: rideRequest.destinationAddress,
      tripCost: rideRequest.tripCost,
      distance: rideRequest.distance,
      rideId: rideRequest.rideId,
    );

    // Set up 2-minute timer to expire ride
    _startRideTimer(rideRequest.rideId);
    notifyListeners();
  }

  /// Start timer for ride request (2 minutes)
  void _startRideTimer(int rideId) {
    // Cancel existing timer if any
    _rideTimers[rideId]?.cancel();

    // Create new timer that updates every second
    _rideTimers[rideId] = Timer.periodic(const Duration(seconds: 1), (timer) {
      final ride = _pendingRides[rideId];
      if (ride != null) {
        ride.updateTimeRemaining();
        notifyListeners();

        // If ride expired
        if (ride.secondsRemaining <= 0) {
          _expireRide(rideId);
        }
      }
    });
  }

  /// Expire ride request (no drivers accepted)
  void _expireRide(int rideId) {
    _rideTimers[rideId]?.cancel();
    _rideTimers.remove(rideId);
    
    final ride = _pendingRides.remove(rideId);
    if (ride != null) {
      _notificationService.sendRideExpiredNotification(rideId);
    }
    notifyListeners();
  }

  /// Driver accepts ride
  void acceptRide(int rideId) {
    _rideTimers[rideId]?.cancel();
    _rideTimers.remove(rideId);
    _pendingRides.remove(rideId);
    notifyListeners();
  }

  /// Driver rejects ride
  void rejectRide(int rideId) {
    // Keep in pending for other drivers (don't remove)
    notifyListeners();
  }

  /// Get ride by ID
  PendingRideRequest? getRideById(int rideId) {
    return _pendingRides[rideId];
  }

  /// Clear all expired rides
  void clearExpiredRides() {
    _pendingRides.removeWhere((_, ride) => ride.isExpired);
    _rideTimers.removeWhere((rideId, timer) {
      if (!_pendingRides.containsKey(rideId)) {
        timer.cancel();
        return true;
      }
      return false;
    });
    notifyListeners();
  }

  /// Clear all rides (for logout or reset)
  void clearAllRides() {
    _rideTimers.forEach((_, timer) => timer.cancel());
    _rideTimers.clear();
    _pendingRides.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    clearAllRides();
    super.dispose();
  }
}

/// Provider for order notifications
class OrderNotificationProvider extends ChangeNotifier {
  final NotificationService _notificationService = NotificationService.instance;

  /// Seller: New order placed
  Future<void> notifySellerNewOrder({
    required int orderId,
    required String customerName,
    required double orderAmount,
    required String orderNumber,
  }) async {
    await _notificationService.sendSellerNewOrderNotification(
      orderId: orderId,
      customerName: customerName,
      orderAmount: orderAmount,
      orderNumber: orderNumber,
    );
  }

  /// Seller: Order cancelled
  Future<void> notifySellerOrderCancelled({
    required int orderId,
    required String orderNumber,
    required String customerName,
  }) async {
    await _notificationService.sendSellerOrderCancelledNotification(
      orderId: orderId,
      orderNumber: orderNumber,
      customerName: customerName,
    );
  }

  /// Seller: Order picked up for delivery
  Future<void> notifySellerOrderPickedUp({
    required int orderId,
    required String orderNumber,
    required String deliveryGuyName,
  }) async {
    await _notificationService.sendSellerOrderPickedUpNotification(
      orderId: orderId,
      orderNumber: orderNumber,
      deliveryGuyName: deliveryGuyName,
    );
  }

  /// Customer: Order confirmed by seller
  Future<void> notifyCustomerOrderConfirmed({
    required int orderId,
    required String orderNumber,
    required String sellerName,
  }) async {
    await _notificationService.sendCustomerOrderConfirmedNotification(
      orderId: orderId,
      orderNumber: orderNumber,
      sellerName: sellerName,
    );
  }

  /// Customer: Order ready for delivery
  Future<void> notifyCustomerOrderReady({
    required int orderId,
    required String orderNumber,
  }) async {
    await _notificationService.sendCustomerOrderReadyNotification(
      orderId: orderId,
      orderNumber: orderNumber,
    );
  }

  /// Customer: Order out for delivery
  Future<void> notifyCustomerOrderOutForDelivery({
    required int orderId,
    required String orderNumber,
    required String deliveryGuyName,
    required String deliveryPhone,
  }) async {
    await _notificationService.sendCustomerOrderOutForDeliveryNotification(
      orderId: orderId,
      orderNumber: orderNumber,
      deliveryGuyName: deliveryGuyName,
      deliveryPhone: deliveryPhone,
    );
  }

  /// Customer: Order delivered
  Future<void> notifyCustomerOrderDelivered({
    required int orderId,
    required String orderNumber,
  }) async {
    await _notificationService.sendCustomerOrderDeliveredNotification(
      orderId: orderId,
      orderNumber: orderNumber,
    );
  }

  /// Customer: Order cancelled
  Future<void> notifyCustomerOrderCancelled({
    required int orderId,
    required String orderNumber,
    required String reason,
  }) async {
    await _notificationService.sendCustomerOrderCancelledNotification(
      orderId: orderId,
      orderNumber: orderNumber,
      reason: reason,
    );
  }

  /// Request customer to rate order
  Future<void> requestOrderRating({
    required int orderId,
    required String orderNumber,
  }) async {
    await _notificationService.sendRateOrderRequestNotification(
      orderId: orderId,
      orderNumber: orderNumber,
    );
  }
}

/// Provider for delivery notifications
class DeliveryNotificationProvider extends ChangeNotifier {
  final NotificationService _notificationService = NotificationService.instance;

  /// Delivery guy: New delivery request
  Future<void> notifyDeliveryGuyNewDelivery({
    required int orderId,
    required String orderNumber,
    required String shopName,
    required String shopAddress,
    required String customerAddress,
    required String customerName,
    required double deliveryFee,
  }) async {
    await _notificationService.sendDeliveryGuyNewDeliveryNotification(
      orderId: orderId,
      orderNumber: orderNumber,
      shopName: shopName,
      shopAddress: shopAddress,
      customerAddress: customerAddress,
      customerName: customerName,
      deliveryFee: deliveryFee,
    );
  }

  /// Delivery guy: Delivery completed
  Future<void> notifyDeliveryGuyDeliveryCompleted({
    required int orderId,
    required String orderNumber,
    required double earnings,
  }) async {
    await _notificationService.sendDeliveryGuyDeliveryCompletedNotification(
      orderId: orderId,
      orderNumber: orderNumber,
      earnings: earnings,
    );
  }

  /// Request driver to rate ride
  Future<void> requestRideRating({
    required int rideId,
    required String driverName,
  }) async {
    await _notificationService.sendRateDriverRequestNotification(
      rideId: rideId,
      driverName: driverName,
    );
  }

  /// Payment confirmed notification
  Future<void> notifyPaymentConfirmed({
    required String recipientName,
    required double amount,
    required String transactionId,
  }) async {
    await _notificationService.sendPaymentConfirmedNotification(
      recipientName: recipientName,
      amount: amount,
      transactionId: transactionId,
    );
  }
}
