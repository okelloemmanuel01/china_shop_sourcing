import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../providers/auth_provider.dart';
import '../../providers/order_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/firestore_service.dart';
import '../../theme/pikup_colors.dart';
import '../../utils/phone_launcher.dart';
import 'iotec_payment_screen.dart';

class DeliveryTrackingScreen extends StatefulWidget {
  final Order order;

  const DeliveryTrackingScreen({super.key, required this.order});

  @override
  State<DeliveryTrackingScreen> createState() => _DeliveryTrackingScreenState();
}

class _DeliveryTrackingScreenState extends State<DeliveryTrackingScreen> {
  GoogleMapController? _mapController;
  StreamSubscription<Map<String, dynamic>?>? _orderSub;
  Order? _liveOrder;

  @override
  void initState() {
    super.initState();
    _liveOrder = widget.order;
    _orderSub = FirestoreService.instance
        .orderStream(widget.order.id!)
        .listen((map) {
      if (map == null || !mounted) return;
      setState(() => _liveOrder = Order.fromMap(map));
      _fitMap();
    });
  }

  @override
  void dispose() {
    _orderSub?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  Order get order => _liveOrder ?? widget.order;

  LatLng? get _destination {
    final lat = order.deliveryLatitude;
    final lng = order.deliveryLongitude;
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  Set<Marker> get _markers {
    final markers = <Marker>{};
    final destination = _destination;
    if (destination != null) {
      markers.add(Marker(
        markerId: const MarkerId('destination'),
        position: destination,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
        infoWindow: const InfoWindow(title: 'Delivery address'),
      ));
    }
    return markers;
  }

  void _fitMap() {
    final controller = _mapController;
    final destination = _destination;
    if (controller == null || destination == null) return;
    controller.animateCamera(CameraUpdate.newLatLngZoom(destination, 15));
  }

  Future<void> _confirmDelivered() async {
    final ok = await context.read<OrderProvider>().confirmDelivered(order.id!);
    if (!mounted) return;
    if (ok) {
      final auth = context.read<AuthProvider>();
      if (auth.user?.id != null) {
        // Seller wallets refresh when they next open Sales; buyers just leave.
        await context.read<WalletProvider>().loadWallet(auth.user!.id!);
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'Thanks! Order marked as delivered.'
          : 'Could not confirm delivery.'),
      backgroundColor: ok ? Colors.green : Colors.red,
    ));
    if (ok) Navigator.pop(context);
  }

  Future<void> _payDeliveryFee() async {
    final trackingId = '${order.id}-delivery';
    final paid = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => IoTecPaymentScreen(
          deliveryAddress: {
            'name': order.customerName ?? 'Customer',
            'phone': order.phone,
            'address': order.deliveryAddress,
            'city': '',
            'notes': '',
          },
          totalAmount: order.deliveryFeeAmount,
          paymentMethod: 'iotec_pay',
          orderTrackingId: trackingId,
          paymentKind: 'delivery',
          onPaymentSuccess: () async {
            await context.read<OrderProvider>().loadOrders();
          },
        ),
      ),
    );
    if (paid == true && mounted) {
      await context.read<OrderProvider>().loadOrders();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final destination = _destination;
    final initialTarget = destination ?? const LatLng(0.329, 32.574);

    return Scaffold(
      appBar: AppBar(
        title: Text('Order #${order.id}'),
        backgroundColor: context.pikup.accent,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Expanded(
            child: GoogleMap(
              initialCameraPosition: CameraPosition(
                target: initialTarget,
                zoom: 14,
              ),
              markers: _markers,
              myLocationEnabled: false,
              zoomControlsEnabled: true,
              onMapCreated: (controller) {
                _mapController = controller;
                Future.delayed(const Duration(milliseconds: 400), _fitMap);
              },
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _statusLabel(order.status),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: context.pikup.accent,
                  ),
                ),
                const SizedBox(height: 8),
                if (order.deliveryFeeAmount > 0)
                  Text(
                    'Delivery fee: UGX ${order.deliveryFeeAmount.toStringAsFixed(0)} (${order.deliveryFeeStatus})',
                    style: TextStyle(color: Colors.grey[700]),
                  )
                else if (order.deliveryFeeStatus == 'paid' ||
                    order.status == 'delivery_paid' ||
                    order.status == 'on_for_delivery' ||
                    order.status == 'delivered')
                  const Text(
                    'Free delivery',
                    style: TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.location_on, color: context.pikup.accent, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        order.deliveryAddress,
                        style: TextStyle(color: Colors.grey[700]),
                      ),
                    ),
                  ],
                ),
                if (order.courierName != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    order.courierName!,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (order.courierPhone != null &&
                      order.courierPhone!.isNotEmpty)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.phone, color: context.pikup.accent),
                      title: Text(order.courierPhone!),
                      trailing: TextButton(
                        onPressed: () => PhoneLauncher.dial(order.courierPhone!),
                        child: const Text('Call'),
                      ),
                    ),
                  if (order.courierNotes != null &&
                      order.courierNotes!.isNotEmpty)
                    Text(
                      order.courierNotes!,
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                ],
                if (order.status == 'delivery_quoted' &&
                    order.deliveryFeeAmount > 0) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _payDeliveryFee,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.pikup.accent,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(
                        'Pay delivery fee — UGX ${order.deliveryFeeAmount.toStringAsFixed(0)}',
                      ),
                    ),
                  ),
                ],
                if (order.status == 'on_for_delivery') ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _confirmDelivered,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Confirm delivered'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'received':
        return 'Order received — waiting for delivery quote';
      case 'delivery_quoted':
        return 'Delivery fee quoted — pay to proceed';
      case 'delivery_paid':
        return 'Delivery fee paid — seller will dispatch soon';
      case 'on_for_delivery':
        return 'On the way — contact your courier below';
      case 'delivered':
        return 'Delivered';
      default:
        return status.replaceAll('_', ' ');
    }
  }
}
