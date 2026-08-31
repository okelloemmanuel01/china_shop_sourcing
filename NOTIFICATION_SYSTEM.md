# Notification System Implementation Guide

## Overview
Comprehensive notification system for:
- **Drivers**: Ride requests with auto-expiry after 2 minutes
- **Sellers**: New orders and order status updates
- **Customers**: Order confirmations and delivery updates
- **Delivery Personnel**: Delivery assignments and completion

## Architecture

### Models
- `NotificationModel` - Complete notification data structure
- `PendingRideRequest` - Ride request tracking with countdown timer

### Services
- `NotificationService` - FCM and local notification handling
- Enhanced with ride, order, and delivery notification methods

### Providers
- `RideNotificationProvider` - Manages ride request lifecycle (2-min timeout)
- `OrderNotificationProvider` - Order notifications for sellers & customers
- `DeliveryNotificationProvider` - Delivery and payment notifications

### Widgets
- `RideRequestDialog` - Modern dialog showing pickup, destination, cost, timer
- `NotificationHandler` - Manages notification display and routing
- `NotificationBanner` - Top banner for alerts
- `OverlayNotification` - Bottom-right corner notifications

## Usage

### 1. Ride Request Notifications (2-Minute Timeout)

#### Driver Side - Sending Ride Request
```dart
import 'package:provider/provider.dart';
import 'package:pikup_mobile/models/notification_model.dart';
import 'package:pikup_mobile/providers/notification_provider.dart';

// When a customer requests a ride
Future<void> requestRide(Ride ride) async {
  final rideNotifProvider = context.read<RideNotificationProvider>();
  
  // Create pending ride request
  final pendingRide = PendingRideRequest(
    rideId: ride.id ?? 0,
    pickupAddress: ride.pickupAddress,
    destinationAddress: ride.destinationAddress,
    tripCost: ride.fare,
    distance: ride.distanceKm,
    clientName: ride.clientName ?? 'Customer',
    clientPhone: ride.clientPhone ?? '+256...',
    createdAt: DateTime.now(),
    secondsRemaining: 120, // 2 minutes
  );

  // Add to pending rides (sends notification and starts 2-min timer)
  rideNotifProvider.addRideRequest(pendingRide);
  // Auto-removes after 2 minutes or when driver accepts/rejects
}
```

#### Driver Side - Automatic Dialog Display
The `NotificationHandler` widget automatically shows the ride request dialog:
```dart
// In your driver dashboard or main navigation
@override
Widget build(BuildContext context) {
  return NotificationHandler(
    child: YourDriverDashboard(),
  );
}
```

#### Driver Accepting Ride
```dart
void acceptRide(int rideId) async {
  final rideNotifProvider = context.read<RideNotificationProvider>();
  
  // Accept and remove from pending
  rideNotifProvider.acceptRide(rideId);
  
  // Update API
  await ApiService.acceptRide(rideId);
  
  // Navigate to ride details
  Navigator.pushNamed(context, '/ride-tracking', arguments: rideId);
}
```

#### Handling Ride Expiry
When 2 minutes pass without any driver accepting:
- Ride automatically removed from all drivers' screens
- Customer receives "drivers unavailable" notification
- Customer can retry after 1 minute

```dart
// Automatic handling in RideNotificationProvider._expireRide()
// When ride expires:
_notificationService.sendRideExpiredNotification(rideId);
// Shows: "No drivers available for your ride. Please try again."
```

### 2. Order Notifications - Sellers

#### New Order Placed
```dart
import 'package:provider/provider.dart';

Future<void> placeOrder(Order order) async {
  // Send notification to seller
  final orderNotif = context.read<OrderNotificationProvider>();
  
  await orderNotif.notifySellerNewOrder(
    orderId: order.id ?? 0,
    customerName: order.customerName,
    orderAmount: order.totalAmount,
    orderNumber: order.orderNumber,
  );
  
  // Shows: "🛍️ New Order #ORD-001234
  //         Customer: John Doe
  //         Amount: UGX 50,000"
}
```

#### Order Picked Up for Delivery
```dart
Future<void> pickUpOrder(int orderId, String deliveryGuyName) async {
  final orderNotif = context.read<OrderNotificationProvider>();
  
  await orderNotif.notifySellerOrderPickedUp(
    orderId: orderId,
    orderNumber: 'ORD-001234',
    deliveryGuyName: deliveryGuyName,
  );
  
  // Shows: "✅ Order #ORD-001234 Picked Up
  //         John Doe has picked up the order for delivery."
}
```

### 3. Order Notifications - Customers

#### Order Confirmed by Seller
```dart
Future<void> confirmOrder(int orderId) async {
  final orderNotif = context.read<OrderNotificationProvider>();
  
  await orderNotif.notifyCustomerOrderConfirmed(
    orderId: orderId,
    orderNumber: 'ORD-001234',
    sellerName: 'Campus Shop',
  );
  
  // Shows: "✅ Order #ORD-001234 Confirmed
  //         Campus Shop has confirmed your order. It will be ready soon."
}
```

#### Order Ready for Delivery
```dart
Future<void> markOrderReady(int orderId) async {
  final orderNotif = context.read<OrderNotificationProvider>();
  
  await orderNotif.notifyCustomerOrderReady(
    orderId: orderId,
    orderNumber: 'ORD-001234',
  );
  
  // Shows: "📦 Order #ORD-001234 Ready
  //         Your order is ready and waiting for a delivery driver."
}
```

#### Order Out for Delivery
```dart
Future<void> sendForDelivery(int orderId, String driverName, String driverPhone) async {
  final orderNotif = context.read<OrderNotificationProvider>();
  
  await orderNotif.notifyCustomerOrderOutForDelivery(
    orderId: orderId,
    orderNumber: 'ORD-001234',
    deliveryGuyName: driverName,
    deliveryPhone: driverPhone,
  );
  
  // Shows: "🚚 Order #ORD-001234 Out for Delivery
  //         John is on the way. Phone: +256 700 123 456"
}
```

#### Order Delivered
```dart
Future<void> completeOrder(int orderId) async {
  final orderNotif = context.read<OrderNotificationProvider>();
  
  await orderNotif.notifyCustomerOrderDelivered(
    orderId: orderId,
    orderNumber: 'ORD-001234',
  );
  
  // Shows: "✨ Order #ORD-001234 Delivered
  //         Thank you for your purchase! Rate your delivery experience."
}
```

### 4. Delivery Personnel Notifications

#### New Delivery Assigned
```dart
Future<void> assignDelivery(
  int orderId, 
  String shopName, 
  String shopAddress,
  String customerAddress,
  String customerName,
  double deliveryFee,
) async {
  final deliveryNotif = context.read<DeliveryNotificationProvider>();
  
  await deliveryNotif.notifyDeliveryGuyNewDelivery(
    orderId: orderId,
    orderNumber: 'ORD-001234',
    shopName: shopName,
    shopAddress: shopAddress,
    customerAddress: customerAddress,
    customerName: customerName,
    deliveryFee: deliveryFee,
  );
  
  // Shows: "🚴 Delivery Request #ORD-001234
  //         From: Campus Shop (Plot 5, Kampala)
  //         To: John Doe (Makerere University)
  //         Fee: UGX 5,000"
}
```

#### Delivery Completed
```dart
Future<void> completeDelivery(
  int orderId, 
  double earnings,
) async {
  final deliveryNotif = context.read<DeliveryNotificationProvider>();
  
  await deliveryNotif.notifyDeliveryGuyDeliveryCompleted(
    orderId: orderId,
    orderNumber: 'ORD-001234',
    earnings: earnings,
  );
  
  // Shows: "💰 Delivery #ORD-001234 Completed
  //         You earned UGX 5,000. Total balance updated."
}
```

### 5. Rating Requests

#### Request Driver Rating
```dart
Future<void> requestRideRating(int rideId, String driverName) async {
  final deliveryNotif = context.read<DeliveryNotificationProvider>();
  
  await deliveryNotif.requestRideRating(
    rideId: rideId,
    driverName: driverName,
  );
  
  // Shows: "⭐ Rate Your Driver
  //         Please rate John to help improve our service."
}
```

### 6. Payment Confirmations

```dart
Future<void> confirmPayment(
  String recipientName,
  double amount,
  String transactionId,
) async {
  final deliveryNotif = context.read<DeliveryNotificationProvider>();
  
  await deliveryNotif.notifyPaymentConfirmed(
    recipientName: recipientName,
    amount: amount,
    transactionId: transactionId,
  );
  
  // Shows: "💳 Payment Confirmed
  //         Amount: UGX 50,000 | Ref: TXN-123456789"
}
```

## Notification Channels (Android)

Three notification channels are automatically created:

1. **orders_channel** - Customer & admin notifications
2. **seller_channel** - Seller notifications
3. **delivery_channel** - Delivery & driver notifications
4. **ride_requests_channel** - High-priority ride requests (auto-created)

All channels have:
- High importance
- Sound enabled
- Vibration enabled
- Can't be turned off by users

## FCM Topic Subscriptions

Users automatically subscribe to topics based on role:
- `users` - Regular customers
- `sellers` - Shop owners
- `delivery_guys` - Delivery personnel
- `admins` - System administrators
- `drivers` - Ride drivers (implied from ride requests)

## Implementation Checklist

- [ ] Import notification models and providers in your screens
- [ ] Add `NotificationHandler` widget to driver dashboard
- [ ] Implement `RideNotificationProvider.addRideRequest()` when ride is requested
- [ ] Call order notification methods when order status changes
- [ ] Set up delivery notifications when assigning deliveries
- [ ] Test 2-minute ride request timeout
- [ ] Verify notifications appear on correct devices
- [ ] Test notification taps navigate to correct screens
- [ ] Implement rating request flow after delivery completion

## Testing Checklist

### Ride Requests (2-Minute Timeout)
- [ ] Ride request appears on driver device
- [ ] Countdown timer visible and accurate
- [ ] Accepting ride removes notification
- [ ] Rejecting ride keeps it for other drivers
- [ ] Notification disappears after 2 minutes
- [ ] "Drivers unavailable" message shows to customer

### Orders
- [ ] Seller receives notification when order placed
- [ ] Customer receives notification when order confirmed
- [ ] Notifications appear in correct order
- [ ] All location and amount details are correct

### Deliveries
- [ ] Delivery person gets assignment notification
- [ ] Completion notification with correct earnings
- [ ] Payment confirmations sent to all parties

## Troubleshooting

### Ride requests not appearing
1. Check if driver has subscribed to ride topic
2. Verify `NotificationHandler` is in widget tree
3. Check device notification permissions

### Notifications not expiring
1. Verify `RideNotificationProvider` timer is running
2. Check system time isn't skewed
3. Review device battery saver settings

### Wrong recipient getting notifications
1. Verify correct topic subscriptions
2. Check FCM payload data is correct
3. Ensure user role is set correctly in auth

## Future Enhancements

1. Sound customization per notification type
2. Visual map preview in ride request dialogs
3. Quick-call integration for customer/driver
4. Real-time tracking map in notifications
5. Notification history and archive
6. Notification preference settings per user
7. SMS fallback for critical notifications
8. Email notifications for sellers
9. WhatsApp integration for delivery updates
10. In-app notification bell with badge count
