import 'dart:async';
import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/order_provider.dart';
import '../../services/notification_service.dart';
import '../../providers/wallet_provider.dart';
import 'collect_payment_screen.dart';
import '../../widgets/withdrawal_panel.dart';
import '../user/profile_screen.dart';
import '../user/settings_screen.dart';
import '../../services/delivery_tracking_service.dart';
import '../../utils/map_navigation.dart';
import '../../utils/phone_launcher.dart';
// import '../../services/notification_service.dart'; // Notifications now work automatically

class DeliveryDashboard extends StatefulWidget {
  const DeliveryDashboard({super.key});

  @override
  State<DeliveryDashboard> createState() => _DeliveryDashboardState();
}

class _DeliveryDashboardState extends State<DeliveryDashboard> {
  int _currentIndex = 0;
  List<Map<String, dynamic>> _available = [];
  List<Map<String, dynamic>> _myDeliveries = [];
  bool _isLoading = false;
  int _unreadCount = 0;
  StreamSubscription<Map<String, dynamic>>? _notificationSub;

  @override
  void initState() {
    super.initState();
    _loadData();
    _notificationSub = NotificationService.instance.stream.listen((_) async {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (auth.user?.id != null && mounted) {
        final count =
            await NotificationService.instance.unreadCount(auth.user!.id!);
        setState(() => _unreadCount = count);
      }
    });
  }

  @override
  void dispose() {
    _notificationSub?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final orderProvider = Provider.of<OrderProvider>(context, listen: false);

    try {
      _available = await orderProvider.getDeliveryRequests();
      if (auth.user?.id != null) {
        _myDeliveries = await orderProvider.getDeliveryRequests(
            deliveryGuyId: auth.user!.id!);
        _unreadCount =
            await NotificationService.instance.unreadCount(auth.user!.id!);
      }
    } catch (e) {
      debugPrint('DeliveryDashboard load error: $e');
    }

    if (mounted) setState(() => _isLoading = false);
    _resumeActiveTracking();
  }

  void _resumeActiveTracking() {
    final active = _myDeliveries.firstWhere(
      (delivery) {
        final status = delivery['status']?.toString() ?? '';
        return status != 'delivered' && status != 'cancelled';
      },
      orElse: () => <String, dynamic>{},
    );
    final orderId = active['order_id'];
    if (orderId is int) {
      DeliveryTrackingService.instance.startTracking(orderId);
    }
  }

  double? _readDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  void _openProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  void _onMenuSelected(String value) {
    switch (value) {
      case 'profile':
        _openProfile();
        break;
      case 'settings':
        _openSettings();
        break;
      case 'logout':
        Provider.of<AuthProvider>(context, listen: false).logout();
        break;
    }
  }

  List<PopupMenuEntry<String>> _accountMenuItems() => [
        const PopupMenuItem(
          value: 'profile',
          child: ListTile(
            leading: Icon(Icons.person_outlined),
            title: Text('Profile'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        const PopupMenuItem(
          value: 'settings',
          child: ListTile(
            leading: Icon(Icons.settings_outlined),
            title: Text('Settings'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        const PopupMenuItem(
          value: 'logout',
          child: ListTile(
            leading: Icon(Icons.logout, color: Colors.red),
            title: Text('Logout', style: TextStyle(color: Colors.red)),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ];

  Widget _buildAccountMenu({Color? iconColor}) {
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert, color: iconColor ?? Colors.white),
      onSelected: _onMenuSelected,
      itemBuilder: (_) => _accountMenuItems(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user =
        Provider.of<AuthProvider>(context, listen: false).user;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _currentIndex == 0
          ? null
          : AppBar(
              title: Text(_appBarTitle()),
              backgroundColor: context.pikup.accent,
              foregroundColor: Colors.white,
              elevation: 0,
              actions: [
                if (_unreadCount > 0)
                  Stack(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.notifications),
                        onPressed: () async {
                          if (user?.id != null) {
                            _loadData();
                          }
                        },
                      ),
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                              color: Colors.red, shape: BoxShape.circle),
                          child: Text('$_unreadCount',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 10)),
                        ),
                      ),
                    ],
                  ),
                PopupMenuButton<String>(
                  onSelected: _onMenuSelected,
                  itemBuilder: (_) => _accountMenuItems(),
                ),
              ],
            ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                  valueColor:
                      AlwaysStoppedAnimation<Color>(context.pikup.accent)))
          : _buildBody(user?.name ?? 'Delivery Guy'),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                blurRadius: 10,
                offset: const Offset(0, -2))
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (i) => setState(() => _currentIndex = i),
          type: BottomNavigationBarType.fixed,
          selectedItemColor: context.pikup.accent,
          unselectedItemColor: Colors.grey,
          backgroundColor: Colors.transparent,
          elevation: 0,
          items: [
            const BottomNavigationBarItem(
                icon: Icon(Icons.dashboard_outlined),
                activeIcon: Icon(Icons.dashboard),
                label: 'Dashboard'),
            BottomNavigationBarItem(
                icon: Badge(
                  isLabelVisible: _available.isNotEmpty,
                  label: Text('${_available.length}'),
                  child: const Icon(Icons.local_shipping_outlined),
                ),
                activeIcon: const Icon(Icons.local_shipping),
                label: 'Requests'),
            const BottomNavigationBarItem(
                icon: Icon(Icons.assignment_outlined),
                activeIcon: Icon(Icons.assignment),
                label: 'My Deliveries'),
            const BottomNavigationBarItem(
                icon: Icon(Icons.account_balance_wallet_outlined),
                activeIcon: Icon(Icons.account_balance_wallet),
                label: 'Wallet'),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(String name) {
    switch (_currentIndex) {
      case 0:
        return _buildDashboard(name);
      case 1:
        return _buildRequestsTab();
      case 2:
        return _buildMyDeliveriesTab();
      case 3:
        return _buildWalletTab();
      default:
        return _buildDashboard(name);
    }
  }

  // ─── Dashboard ───────────────────────────────────────────────────────────────
  Widget _buildDashboard(String name) {
    final completed =
        _myDeliveries.where((d) => d['status'] == 'delivered').length;
    
    // Calculate actual earnings from completed deliveries
    final totalEarnings = _myDeliveries
        .where((d) => d['status'] == 'delivered')
        .fold(0.0, (sum, d) => sum + ((d['transport_fee'] as num?)?.toDouble() ?? 0.0));

    return RefreshIndicator(
      onRefresh: _loadData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          children: [
            // Hero
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    context.pikup.accent,
                    context.pikup.accent
                  ],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(Icons.delivery_dining,
                            size: 30, color: context.pikup.accent),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Welcome back!',
                                style: TextStyle(
                                    color: Colors.white.withOpacity(0.9),
                                    fontSize: 14)),
                            Text(name,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                      if (_unreadCount > 0) ...[
                        GestureDetector(
                          onTap: () async {
                            final auth = Provider.of<AuthProvider>(context,
                                listen: false);
                            if (auth.user?.id != null) {
                              _loadData();
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.notifications,
                                    color: context.pikup.accent, size: 16),
                                const SizedBox(width: 4),
                                Text('$_unreadCount',
                                    style: TextStyle(
                                        color: context.pikup.accent,
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      _buildAccountMenu(),
                    ],
                  ),
                ),
              ),
            ),

            // Stats
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Overview',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                          child: _statCard(Icons.local_shipping,
                              'Available', '${_available.length}',
                              Colors.blue)),
                      const SizedBox(width: 12),
                      Expanded(
                          child: _statCard(Icons.assignment,
                              'My Deliveries', '${_myDeliveries.length}',
                              Colors.green)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                          child: _statCard(Icons.check_circle, 'Completed',
                              '$completed', context.pikup.accent)),
                      const SizedBox(width: 12),
                      Expanded(
                          child: _statCard(
                              Icons.attach_money,
                              'Earnings',
                              'UGX ${totalEarnings.toStringAsFixed(0)}',
                              context.pikup.accent)),
                    ],
                  ),
                ],
              ),
            ),

            // Quick actions
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: _actionCard(
                      Icons.search,
                      'Find Requests',
                      Colors.blue,
                      () => setState(() => _currentIndex = 1),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _actionCard(
                      Icons.assignment,
                      'My Deliveries',
                      Colors.green,
                      () => setState(() => _currentIndex = 2),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  // ─── Requests Tab ────────────────────────────────────────────────────────────
  Widget _buildRequestsTab() {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.white,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Available Requests',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: context.pikup.accent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('${_available.length} Available',
                      style: TextStyle(
                          color: context.pikup.accent,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          Expanded(
            child: _available.isEmpty
                ? _emptyState(Icons.local_shipping_outlined,
                    'No Delivery Requests',
                    'Confirmed orders will appear here')
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _available.length,
                    itemBuilder: (_, i) =>
                        _requestCard(_available[i]),
                  ),
          ),
        ],
      ),
    );
  }

  // ─── My Deliveries Tab ───────────────────────────────────────────────────────
  Widget _buildMyDeliveriesTab() {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.white,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('My Deliveries',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('${_myDeliveries.length} Active',
                      style: const TextStyle(
                          color: Colors.green,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          Expanded(
            child: _myDeliveries.isEmpty
                ? _emptyState(Icons.assignment_outlined, 'No Active Deliveries',
                    'Accept requests to see them here')
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _myDeliveries.length,
                    itemBuilder: (_, i) =>
                        _myDeliveryCard(_myDeliveries[i]),
                  ),
          ),
        ],
      ),
    );
  }

  // ─── Cards ───────────────────────────────────────────────────────────────────
  Widget _requestCard(Map<String, dynamic> req) {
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
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: context.pikup.accent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.store,
                      color: context.pikup.accent, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(req['shop_name'] ?? 'Shop',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                      Text('Order #${req['order_id']}',
                          style: TextStyle(
                              color: Colors.grey[600], fontSize: 13)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text('NEW',
                      style: TextStyle(
                          color: Colors.blue,
                          fontSize: 11,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _infoRow(Icons.person, req['customer_name'] ?? 'Customer'),
            const SizedBox(height: 6),
            _infoRow(Icons.location_on,
                req['delivery_address'] ?? 'No address'),
            const SizedBox(height: 6),
            _infoRow(Icons.phone, req['phone'] ?? req['user_phone'] ?? 'N/A'),
            if ((req['delivery_notes']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              _infoRow(Icons.note_alt, req['delivery_notes'].toString()),
            ],
            const SizedBox(height: 6),
            _infoRow(Icons.shopping_bag,
                'Product Total: UGX ${((req['total_amount'] ?? 0) - (req['transport_fee'] ?? 0)).toStringAsFixed(0)}'),
            const SizedBox(height: 6),
            _infoRow(Icons.local_shipping,
                'Your Delivery Fee: UGX ${(req['transport_fee'] ?? 0).toStringAsFixed(0)}',
                color: Colors.green),
            const SizedBox(height: 6),
            _infoRow(Icons.attach_money,
                'Total Amount: UGX ${(req['total_amount'] ?? 0).toStringAsFixed(0)}',
                color: context.pikup.accent),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _showDetails(req),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: context.pikup.accent),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    child: Text('Details',
                        style: TextStyle(color: context.pikup.accent)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _acceptRequest(req),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.pikup.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Accept'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _myDeliveryCard(Map<String, dynamic> delivery) {
    final status = delivery['status'] ?? 'assigned';
    final statusColor = _statusColor(status);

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
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.assignment,
                      color: Colors.green, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(delivery['shop_name'] ?? 'Shop',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                      Text('Order #${delivery['order_id']}',
                          style: TextStyle(
                              color: Colors.grey[600], fontSize: 13)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(status.toUpperCase().replaceAll('_', ' '),
                      style: TextStyle(
                          color: statusColor,
                          fontSize: 11,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _infoRow(Icons.person, delivery['customer_name'] ?? 'Customer'),
            const SizedBox(height: 6),
            _infoRow(Icons.location_on,
                delivery['delivery_address'] ?? 'No address'),
            const SizedBox(height: 6),
            _infoRow(
              Icons.phone,
              delivery['phone'] ?? delivery['user_phone'] ?? 'N/A',
            ),
            if ((delivery['delivery_notes']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              _infoRow(Icons.note_alt, delivery['delivery_notes'].toString()),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _callNumber(
                      delivery['phone'] ?? delivery['user_phone'],
                    ),
                    icon: const Icon(Icons.phone, size: 16),
                    label: const Text('Call'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.blue,
                      side: const BorderSide(color: Colors.blue),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openNavigation(delivery),
                    icon: const Icon(Icons.navigation, size: 16),
                    label: const Text('Navigate'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.pikup.accent,
                      side: BorderSide(color: context.pikup.accent),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: status == 'delivered'
                        ? null
                        : () => _updateStatus(delivery),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.pikup.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Update Status'),
                  ),
                ),
              ],
            ),
            // Collect Payment button for cash on delivery
            if (delivery['payment_method'] == 'cash_on_delivery' && 
                delivery['payment_status'] != 'paid' &&
                status != 'delivered')
              const SizedBox(height: 8),
            if (delivery['payment_method'] == 'cash_on_delivery' && 
                delivery['payment_status'] != 'paid' &&
                status != 'delivered')
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _collectPayment(delivery),
                  icon: const Icon(Icons.payment, size: 18),
                  label: const Text('Collect Payment'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ─── Actions ─────────────────────────────────────────────────────────────────
  void _acceptRequest(Map<String, dynamic> req) {
    final phone = req['phone'] ?? req['user_phone'] ?? 'N/A';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Accept Delivery'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Shop: ${req['shop_name']}'),
            Text('Customer: ${req['customer_name']}'),
            Text('Phone: $phone'),
            Text('Address: ${req['delivery_address']}'),
            if ((req['delivery_notes']?.toString() ?? '').isNotEmpty)
              Text('Notes: ${req['delivery_notes']}'),
            const SizedBox(height: 12),
            const Text(
                'Your contact details will be shared with the seller and customer.',
                style: TextStyle(fontSize: 13, color: Colors.grey)),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final auth =
                  Provider.of<AuthProvider>(context, listen: false);
              final orderProvider =
                  Provider.of<OrderProvider>(context, listen: false);

              if (auth.user?.id == null) return;

              final ok = await orderProvider.acceptDelivery(
                orderId: req['order_id'] as int,
                deliveryGuyId: auth.user!.id!,
              );

              if (!mounted) return;

              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(ok
                    ? 'Delivery accepted! Seller & customer notified.'
                    : 'Failed to accept delivery.'),
                backgroundColor: ok ? Colors.green : Colors.red,
              ));

              if (ok) {
                final orderId = req['order_id'] as int;
                await DeliveryTrackingService.instance.startTracking(orderId);
                await _loadData();
                _openNavigation(req);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: context.pikup.accent),
            child: const Text('Accept'),
          ),
        ],
      ),
    );
  }

  void _updateStatus(Map<String, dynamic> delivery) {
    final statuses = [
      ('picked_up', 'Picked Up'),
      ('in_transit', 'In Transit'),
      ('delivered', 'Delivered'),
    ];

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Update Status'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: statuses
              .map((s) => ListTile(
                    title: Text(s.$2),
                    leading: Icon(Icons.circle, size: 12,
                        color: context.pikup.accent),
                    onTap: () async {
                      Navigator.pop(ctx);
                      final orderProvider = Provider.of<OrderProvider>(
                          context,
                          listen: false);
                      final ok = await orderProvider.updateDeliveryStatus(
                          delivery['order_id'] as int, s.$1);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(ok
                              ? 'Status updated to ${s.$2}'
                              : 'Failed to update status'),
                          backgroundColor:
                              ok ? Colors.green : Colors.red,
                        ));
                        if (ok) {
                          if (s.$1 == 'delivered') {
                            await DeliveryTrackingService.instance.stopTracking();
                          }
                          _loadData();
                        }
                      }
                    },
                  ))
              .toList(),
        ),
      ),
    );
  }

  void _showDetails(Map<String, dynamic> req) {
    final phone = req['phone'] ?? req['user_phone'] ?? 'N/A';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Order #${req['order_id']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Shop: ${req['shop_name']}'),
            Text('Customer: ${req['customer_name']}'),
            Text('Phone: $phone'),
            Text('Address: ${req['delivery_address']}'),
            if ((req['delivery_notes']?.toString() ?? '').isNotEmpty)
              Text('Notes: ${req['delivery_notes']}'),
            Text(
                'Value: UGX ${(req['total_amount'] ?? 0).toStringAsFixed(0)}'),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _openNavigation(Map<String, dynamic> delivery) async {
    final lat = _readDouble(delivery['delivery_latitude']);
    final lng = _readDouble(delivery['delivery_longitude']);
    if (lat == null || lng == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Delivery location coordinates are not available.'),
        ),
      );
      return;
    }

    final opened = await MapNavigation.openDirections(
      latitude: lat,
      longitude: lng,
    );
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open navigation app.')),
      );
    }
  }

  void _callNumber(String? phone) async {
    if (phone == null || phone.isEmpty || phone == 'N/A') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Customer phone number not available.')),
      );
      return;
    }
    final ok = await PhoneLauncher.dial(phone);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not dial $phone')),
      );
    }
  }

  void _collectPayment(Map<String, dynamic> delivery) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CollectPaymentScreen(
          orderId: delivery['order_id'] as int,
          amount: (delivery['total_amount'] as num).toDouble(),
          customerName: delivery['customer_name'] ?? 'Customer',
          customerPhone: delivery['phone'] ?? delivery['user_phone'],
        ),
      ),
    );

    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Payment collected successfully!'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    }
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────────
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

  Widget _statCard(IconData icon, String title, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 10),
          Text(title,
              style: TextStyle(color: Colors.grey[600], fontSize: 13)),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _actionCard(
      IconData icon, String title, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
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
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 14)),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(IconData icon, String title, String subtitle) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(title,
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[600])),
          const SizedBox(height: 8),
          Text(subtitle,
              style: TextStyle(color: Colors.grey[500]),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'assigned':
        return Colors.blue;
      case 'picked_up':
        return context.pikup.accent;
      case 'in_transit':
        return context.pikup.accent;
      case 'delivered':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  Widget _buildWalletTab() {
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    if (user?.id == null) {
      return const Center(child: Text('Sign in to view your wallet'));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: WithdrawalPanel(
        userId: user!.id!,
        defaultPhone: user.phone,
      ),
    );
  }

  String _appBarTitle() {
    switch (_currentIndex) {
      case 1:
        return 'Delivery Requests';
      case 2:
        return 'My Deliveries';
      case 3:
        return 'Wallet';
      default:
        return 'Delivery Dashboard';
    }
  }
}
