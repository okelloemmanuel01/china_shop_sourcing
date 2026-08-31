import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../theme/pikup_colors.dart';
import '../../providers/auth_provider.dart';
import '../../providers/order_provider.dart';
import '../../providers/shop_provider.dart';
import '../../models/order.dart';
import '../../services/notification_service.dart';

class SellerOrdersScreen extends StatefulWidget {
  const SellerOrdersScreen({super.key});

  @override
  State<SellerOrdersScreen> createState() => _SellerOrdersScreenState();
}

class _SellerOrdersScreenState extends State<SellerOrdersScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Order> _orders = [];
  bool _isLoading = false;
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadOrders();
    NotificationService.instance.stream.listen((_) {
      if (mounted) _loadOrders();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadOrders() async {
    setState(() => _isLoading = true);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final orderProvider = Provider.of<OrderProvider>(context, listen: false);
    if (auth.user?.id != null) {
      final shop = Provider.of<ShopProvider>(context, listen: false).currentShop;
      _orders = await orderProvider.getSellerOrders(
        auth.user!.id!,
        shopId: shop?.id,
        shopSellerId: shop?.sellerId,
        shopName: shop?.name,
        sellerName: auth.user?.name,
      );
      _unreadCount =
          await NotificationService.instance.unreadCount(auth.user!.id!);
    }
    if (mounted) setState(() => _isLoading = false);
  }

  List<Order> _filtered(String bucket) {
    switch (bucket) {
      case 'received':
        return _orders
            .where((o) =>
                o.status == 'received' || o.status == 'awaiting_payment')
            .toList();
      case 'delivery_quoted':
        return _orders
            .where((o) =>
                o.status == 'delivery_quoted' || o.status == 'delivery_paid')
            .toList();
      case 'on_delivery':
        return _orders.where((o) => o.status == 'on_for_delivery').toList();
      case 'delivered':
        return _orders
            .where((o) => o.status == 'delivered' || o.status == 'cancelled')
            .toList();
      default:
        return _orders;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: Column(
        children: [
          if (_unreadCount > 0)
            GestureDetector(
              onTap: () async {
                final auth =
                    Provider.of<AuthProvider>(context, listen: false);
                if (auth.user?.id != null) {
                  await NotificationService.instance
                      .markAllRead(auth.user!.id!);
                  _loadOrders();
                }
              },
              child: Container(
                width: double.infinity,
                color: context.pikup.accent,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.notifications,
                        color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      '$_unreadCount new notification${_unreadCount > 1 ? 's' : ''}',
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    const Text('Dismiss',
                        style: TextStyle(
                            color: Colors.white,
                            decoration: TextDecoration.underline)),
                  ],
                ),
              ),
            ),
          Container(
            color: Colors.white,
            child: TabBar(
              controller: _tabController,
              labelColor: context.pikup.accent,
              unselectedLabelColor: Colors.grey,
              indicatorColor: context.pikup.accent,
              isScrollable: true,
              tabs: [
                Tab(text: 'All (${_orders.length})'),
                Tab(text: 'Received (${_filtered('received').length})'),
                Tab(text: 'Delivery (${_filtered('delivery_quoted').length})'),
                Tab(text: 'On way (${_filtered('on_delivery').length})'),
                Tab(text: 'Done (${_filtered('delivered').length})'),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? Center(
                    child: CircularProgressIndicator(
                        valueColor:
                            AlwaysStoppedAnimation<Color>(context.pikup.accent)))
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildList(_orders),
                      _buildList(_filtered('received')),
                      _buildList(_filtered('delivery_quoted')),
                      _buildList(_filtered('on_delivery')),
                      _buildList(_filtered('delivered')),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<Order> orders) {
    if (orders.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 80, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text('No orders here',
                style: TextStyle(fontSize: 16, color: Colors.grey[600])),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadOrders,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: orders.length,
        itemBuilder: (context, i) => _buildOrderCard(orders[i]),
      ),
    );
  }

  Widget _buildOrderCard(Order order) {
    final statusColor = _statusColor(order.status);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.grey.withOpacity(0.1),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Order #${order.id}',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16)),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _statusLabel(order),
                    style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _infoRow(Icons.person, order.customerName ?? 'Customer'),
            const SizedBox(height: 6),
            _infoRow(
              Icons.phone,
              order.phone.isNotEmpty
                  ? order.phone
                  : (order.customerPhone ?? 'No phone'),
            ),
            const SizedBox(height: 6),
            _infoRow(Icons.location_on, order.deliveryAddress),
            const SizedBox(height: 6),
            _infoRow(Icons.attach_money,
                'UGX ${order.totalAmount.toStringAsFixed(0)}',
                color: Colors.green),

            // Courier preview when quoted or dispatched
            if (order.courierName != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blue.withOpacity(0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Courier',
                        style: TextStyle(
                            fontSize: 12,
                            color: Colors.blue,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    _infoRow(Icons.local_shipping, order.courierName!,
                        color: Colors.blue),
                    if (order.courierPhone != null)
                      _infoRow(Icons.phone_in_talk, order.courierPhone!,
                          color: Colors.blue),
                  ],
                ),
              ),
            ],

            if (order.deliveryFeeAmount > 0) ...[
              const SizedBox(height: 8),
              _infoRow(
                Icons.payments_outlined,
                'Delivery fee: UGX ${order.deliveryFeeAmount.toStringAsFixed(0)} (${order.deliveryFeeStatus})',
                color: Colors.orange,
              ),
            ],
            if (order.deliveryFeeAmount <= 0 &&
                (order.status == 'delivery_paid' ||
                    order.deliveryFeeStatus == 'paid')) ...[
              const SizedBox(height: 8),
              _infoRow(
                Icons.card_giftcard_outlined,
                'Free delivery',
                color: Colors.green,
              ),
            ],

            const SizedBox(height: 14),

            if (order.status == 'awaiting_payment') ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _rejectOrder(order),
                  icon: const Icon(Icons.cancel_outlined, color: Colors.red),
                  label: const Text('Cancel unpaid order',
                      style: TextStyle(color: Colors.red)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.red),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],

            if (order.status == 'received') ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _quoteDelivery(order),
                  icon: const Icon(Icons.price_change_outlined),
                  label: const Text('Quote delivery'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.pikup.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],

            if (order.status == 'delivery_paid') ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _dispatchOrder(order),
                  icon: const Icon(Icons.local_shipping_outlined),
                  label: const Text('Confirm and send for delivery'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String text, {Color? color}) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color ?? Colors.grey[600]),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontSize: 14,
                  color: color ?? Colors.grey[800],
                  fontWeight:
                      color != null ? FontWeight.w600 : FontWeight.normal)),
        ),
      ],
    );
  }

  void _quoteDelivery(Order order) {
    final amountCtrl = TextEditingController();
    final nameCtrl = TextEditingController(text: order.courierName ?? '');
    final phoneCtrl = TextEditingController(text: order.courierPhone ?? '');
    final notesCtrl = TextEditingController(text: order.courierNotes ?? '');

    double? parseAmount(String raw) {
      final text = raw.trim();
      if (text.isEmpty) return null;
      if (text.toLowerCase() == 'free') return 0;
      return double.tryParse(text.replaceAll(',', ''));
    }

    Future<void> submit(BuildContext ctx, double amount) async {
      if (amount < 0) return;
      Navigator.pop(ctx);
      final ok = await context.read<OrderProvider>().quoteDeliveryFee(
            order.id!,
            amount: amount,
            courierName:
                nameCtrl.text.trim().isEmpty ? null : nameCtrl.text.trim(),
            courierPhone:
                phoneCtrl.text.trim().isEmpty ? null : phoneCtrl.text.trim(),
            courierNotes:
                notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
          );
      if (mounted) {
        final apiError = context.read<OrderProvider>().lastQuoteError;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(ok
              ? (amount == 0
                  ? 'Free delivery set. Confirm the order to send it out.'
                  : 'Delivery fee quoted. Customer notified.')
              : (apiError ?? 'Failed to quote delivery fee.')),
          backgroundColor: ok ? Colors.green : Colors.red,
        ));
        if (ok) _loadOrders();
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Quote delivery #${order.id}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Delivery fee (UGX)',
                  hintText: 'e.g. 15000, 0, or free',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => submit(ctx, 0),
                  child: const Text('Set as free delivery'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Courier name (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneCtrl,
                decoration: const InputDecoration(
                  labelText: 'Courier phone (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final amount = parseAmount(amountCtrl.text);
              if (amount == null || amount < 0) return;
              submit(ctx, amount);
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: context.pikup.accent),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _dispatchOrder(Order order) {
    final nameCtrl = TextEditingController(text: order.courierName ?? '');
    final phoneCtrl = TextEditingController(text: order.courierPhone ?? '');
    final notesCtrl = TextEditingController(text: order.courierNotes ?? '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Dispatch order #${order.id}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Courier name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneCtrl,
                decoration: const InputDecoration(
                  labelText: 'Courier phone',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Delivery notes',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty) {
                return;
              }
              Navigator.pop(ctx);
              final ok = await context.read<OrderProvider>().dispatchOrder(
                    order.id!,
                    courierName: nameCtrl.text.trim(),
                    courierPhone: phoneCtrl.text.trim(),
                    courierNotes: notesCtrl.text.trim().isEmpty
                        ? null
                        : notesCtrl.text.trim(),
                  );
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok
                      ? 'Order marked on delivery.'
                      : 'Failed to dispatch order.'),
                  backgroundColor: ok ? Colors.green : Colors.red,
                ));
                if (ok) _loadOrders();
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
            child: const Text('Dispatch'),
          ),
        ],
      ),
    );
  }

  void _rejectOrder(Order order) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Reject Order'),
        content: Text(
            'Reject order #${order.id}? The customer will be notified.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Keep')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final ok = await context.read<OrderProvider>().cancelOrder(
                    orderId: order.id!,
                    cancelledBy: 'seller',
                    reason: 'Rejected by seller',
                  );
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok
                      ? 'Order rejected. Customer notified.'
                      : 'Failed to reject order.'),
                  backgroundColor: ok ? Colors.orange : Colors.red,
                ));
                if (ok) _loadOrders();
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'awaiting_payment':
        return Colors.orange;
      case 'received':
        return context.pikup.accent;
      case 'delivery_quoted':
        return Colors.amber;
      case 'delivery_paid':
        return Colors.teal;
      case 'on_for_delivery':
        return Colors.blue;
      case 'delivered':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _statusLabel(Order order) {
    if (order.status == 'delivery_paid' && order.deliveryFeeAmount <= 0) {
      return 'FREE DELIVERY';
    }
    switch (order.status) {
      case 'awaiting_payment':
        return 'AWAITING PAYMENT';
      case 'on_for_delivery':
        return 'ON DELIVERY';
      case 'delivery_quoted':
        return 'DELIVERY QUOTED';
      case 'delivery_paid':
        return 'DELIVERY PAID';
      default:
        return order.status.replaceAll('_', ' ').toUpperCase();
    }
  }
}
