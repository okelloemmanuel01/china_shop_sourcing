import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import '../../services/location_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/order_provider.dart';
import '../../models/product.dart';
import '../../models/order.dart';
import '../../providers/shop_provider.dart';
import '../../widgets/category_product_row.dart';
import '../../widgets/flash_sales_section.dart';
import '../../widgets/home_product_slideshow.dart';
import '../user/product_detail_screen.dart';
import '../user/cart_screen.dart';
import '../user/profile_screen.dart';
import '../user/user_wallet_screen.dart';
import '../user/settings_screen.dart';
import '../../services/navigation_service.dart';
import '../../services/notification_service.dart';
import 'delivery_tracking_screen.dart';
import '../../theme/pikup_colors.dart';
import '../../utils/phone_launcher.dart';
import '../../widgets/product_image.dart';

class UserDashboard extends StatefulWidget {
  const UserDashboard({super.key});

  @override
  State<UserDashboard> createState() => _UserDashboardState();
}

class _UserDashboardState extends State<UserDashboard> {
  int _currentIndex = 0;
  List<Order> _orders = [];
  int _unreadCount = 0;
  String _locationLabel = 'Getting location...';

  // Capture provider references in initState to safely use in dispose()
  ProductProvider? _productProvider;
  // Track the notification stream subscription for cleanup
  StreamSubscription<void>? _notificationSub;

  Future<void> _loadLocation() async {
    try {
      final label = await LocationService.getShortLocationLabel();
      if (!mounted) return;
      setState(() => _locationLabel = label ?? 'Location unavailable');
    } catch (_) {
      if (mounted) setState(() => _locationLabel = 'Location unavailable');
    }
  }

  @override
  void initState() {
    super.initState();
    // Capture providers early for safe disposal
    _productProvider = context.read<ProductProvider>();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });

    // Register cart tab callback
    NavigationService.instance.switchToCartTab = () {
      setState(() => _currentIndex = 2);
    };
    NavigationService.instance.switchToOrdersTab = () {
      setState(() => _currentIndex = 3);
      unawaited(_loadOrders());
    };

    // Listen for notifications (order confirmed / delivery assigned)
    // Note: Currently the notification service stream is a stub (Stream.empty()).
    // This subscription will be replaced when real-time notification sync is implemented.
    _notificationSub = NotificationService.instance.stream.listen((_) {
      if (mounted) _loadOrders();
    });
  }

  Future<void> _loadOrders() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!auth.isAuthenticated || auth.user?.id == null) return;
    final orderProvider = Provider.of<OrderProvider>(context, listen: false);
    await orderProvider.loadOrders();
    final count =
        await NotificationService.instance.unreadCount(auth.user!.id!);
    if (mounted) {
      setState(() {
        _orders = orderProvider.buyerOrders;
        _unreadCount = count;
      });
    }
  }

  Future<void> _openSignIn() async {
    await Navigator.pushNamed(context, '/login');
  }

  void _requireSignIn(VoidCallback whenSignedIn) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isAuthenticated) {
      whenSignedIn();
      return;
    }
    unawaited(_openSignIn());
  }

  void _onNavTap(int index) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!auth.isAuthenticated && index != 0) {
      unawaited(_openSignIn());
      return;
    }
    setState(() => _currentIndex = index);
    if (index == 3) {
      unawaited(_loadOrders());
    }
  }

  void _loadData() {
    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    final cartProvider = Provider.of<CartProvider>(context, listen: false);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final shopProvider = Provider.of<ShopProvider>(context, listen: false);

    productProvider.loadCategories();
    productProvider.listenToProducts();
    shopProvider.listenToAllShops();
    _loadLocation();
    if (authProvider.user != null) {
      cartProvider.loadCart(authProvider.user!.id!);
      _loadOrders();
    }
  }

  @override
  void dispose() {
    // Clear the callback when disposing
    NavigationService.instance.switchToCartTab = null;
    NavigationService.instance.switchToOrdersTab = null;
    // Cancel the notification subscription
    _notificationSub?.cancel();
    // Use captured provider reference instead of context.read() to avoid
    // accessing BuildContext after the widget tree has been unmounted.
    _productProvider?.stopListening();
    super.dispose();
  }

  Widget _buildBody() {
    // Keep tab states (especially Cart) alive so add-to-cart updates show immediately.
    return IndexedStack(
      index: _currentIndex,
      children: [
        _buildHomeTab(),
        _buildSearchTab(),
        CartScreen(onContinueShopping: () => setState(() => _currentIndex = 0)),
        _buildOrdersTab(),
      ],
    );
  }

  Widget _buildHomeTab() {
    return Consumer<ProductProvider>(
      builder: (context, productProvider, child) {
        return RefreshIndicator(
          color: context.pikup.accent,
          onRefresh: () async {
            _loadLocation();
            await productProvider.loadCategories();
            await productProvider.loadProducts();
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // ── Sticky header ──────────────────────────────────────────
              SliverToBoxAdapter(child: _HomeHeader(
                locationLabel: _locationLabel,
                onWalletTap: () => _requireSignIn(() => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const UserWalletScreen()))),
                onCartTap: () =>
                    _requireSignIn(() => setState(() => _currentIndex = 2)),
                onProfileTap: () => _requireSignIn(() => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const ProfileScreen()))),
                onSignInTap: _openSignIn,
                onLogout: () =>
                    Provider.of<AuthProvider>(context, listen: false).logout(),
              )),

              // ── Product slideshow (flash sales, else featured catalog) ─
              SliverToBoxAdapter(
                child: HomeProductSlideshow(
                  products: productProvider.slideshowProducts,
                ),
              ),

              // ── Flash Sales grid (seller-marked discounted products) ───
              SliverToBoxAdapter(
                child: FlashSalesSection(
                  products: productProvider.flashSaleProducts,
                ),
              ),

              // ── Products by category ───────────────────────────────────
              Builder(
                builder: (context) {
                  final byCategory =
                      productProvider.catalogProductsByCategory;
                  if (byCategory.isEmpty) {
                    return SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 22, 18, 30),
                        child: Container(
                          padding: const EdgeInsets.all(26),
                          decoration: BoxDecoration(
                            color: context.pikup.accent.withOpacity(0.06),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.shopping_bag_outlined,
                                  size: 46,
                                  color: context.pikup.accent.withOpacity(0.4)),
                              const SizedBox(height: 10),
                              Text('No products yet',
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: context.pikup.textPrimary)),
                              const SizedBox(height: 4),
                              Text(
                                'Products from shops will appear here by category',
                                style: TextStyle(
                                    color: context.pikup.textSecondary,
                                    fontSize: 11),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  return SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(18, 20, 18, 2),
                            child: Text(
                              'Shop by Category',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: context.pikup.textPrimary,
                              ),
                            ),
                          );
                        }
                        final entry =
                            byCategory.entries.elementAt(index - 1);
                        return CategoryProductRow(
                          categoryName: entry.key,
                          products: entry.value,
                          titlePadding:
                              const EdgeInsets.fromLTRB(18, 10, 18, 6),
                          onProductTap: (product) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    ProductDetailScreen(product: product),
                              ),
                            );
                          },
                        );
                      },
                      childCount: byCategory.length + 1,
                    ),
                  );
                },
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSearchTab() {
    return _SearchTab();
  }

  Widget _buildOrdersTab() {
    return Consumer<OrderProvider>(
      builder: (context, orderProvider, _) {
        final orders = orderProvider.buyerOrders;
        final loading = orderProvider.isLoading && orders.isEmpty;
        return RefreshIndicator(
      onRefresh: _loadOrders,
      child: Column(
        children: [
          if (_unreadCount > 0)
            GestureDetector(
              onTap: () async {
                final auth =
                    Provider.of<AuthProvider>(context, listen: false);
                if (auth.user?.id != null) {
                  await NotificationService.instance
                      .markAllRead(auth.user!.id!);
                  if (mounted) _loadOrders();
                }
              },
              child: Container(
                width: double.infinity,
                color: context.pikup.accent,
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.notifications,
                        color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      '$_unreadCount new update${_unreadCount > 1 ? 's' : ''}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold),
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
          Expanded(
            child: loading
                ? Center(
                    child: CircularProgressIndicator(
                      color: context.pikup.accent,
                    ),
                  )
                : orders.isEmpty
          ? SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const SizedBox(height: 60),
                  Container(
                    padding: const EdgeInsets.all(40),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.grey.withOpacity(0.1),
                            blurRadius: 10,
                            offset: const Offset(0, 4))
                      ],
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: context.pikup.accent.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Icon(Icons.receipt_long,
                              size: 60, color: context.pikup.accent),
                        ),
                        const SizedBox(height: 24),
                        const Text('No Orders Yet',
                            style: TextStyle(
                                fontSize: 22, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Text('Start shopping to see your orders here',
                            style: TextStyle(
                                fontSize: 15, color: Colors.grey[600]),
                            textAlign: TextAlign.center),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () =>
                                setState(() => _currentIndex = 0),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: context.pikup.accent,
                              foregroundColor: Colors.white,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Start Shopping',
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: orders.length,
              itemBuilder: (context, i) => _buildOrderCard(orders[i]),
            ),
          ),
        ],
      ),
    );
      },
    );
  }

  Widget _buildOrderCard(Order order) {
    final statusColor = _orderStatusColor(order.status);
    final c = context.pikup;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: context.isDarkMode ? Border.all(color: c.cardBorder) : null,
        boxShadow: context.isDarkMode
            ? null
            : [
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
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _orderStatusLabel(order.status),
                    style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.location_on, size: 15, color: Colors.grey[500]),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(order.deliveryAddress,
                        style: TextStyle(
                            fontSize: 13, color: Colors.grey[700]))),
              ],
            ),
            if (order.phone.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.phone, size: 15, color: Colors.grey[500]),
                  const SizedBox(width: 6),
                  Text(order.phone,
                      style: TextStyle(
                          fontSize: 13, color: Colors.grey[700])),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.attach_money, size: 15, color: Colors.grey[500]),
                const SizedBox(width: 6),
                Text('UGX ${order.totalAmount.toStringAsFixed(0)}',
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.green)),
              ],
            ),

            if (order.deliveryFeeAmount > 0) ...[
              const SizedBox(height: 6),
              Text(
                'Delivery fee: UGX ${order.deliveryFeeAmount.toStringAsFixed(0)} (${order.deliveryFeeStatus})',
                style: TextStyle(fontSize: 13, color: Colors.grey[700]),
              ),
            ],

            if (order.courierName != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(10),
                  border:
                      Border.all(color: Colors.blue.withOpacity(0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Courier',
                        style: TextStyle(
                            fontSize: 12,
                            color: Colors.blue,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.local_shipping,
                            size: 16, color: Colors.blue),
                        const SizedBox(width: 6),
                        Text(order.courierName!,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Colors.blue)),
                      ],
                    ),
                    if (order.courierPhone != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.phone_in_talk,
                              size: 16, color: Colors.blue),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(order.courierPhone!,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Colors.blue)),
                          ),
                          TextButton(
                            onPressed: () =>
                                PhoneLauncher.dial(order.courierPhone!),
                            child: const Text('Call'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],

            if (_canTrackOrder(order.status)) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DeliveryTrackingScreen(order: order),
                      ),
                    );
                    _loadOrders();
                  },
                  icon: const Icon(Icons.local_shipping_outlined),
                  label: Text(
                    order.status == 'delivery_quoted' &&
                            order.deliveryFeeAmount > 0
                        ? 'Pay delivery fee'
                        : 'View order status',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.pikup.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],

            // Status timeline hint
            const SizedBox(height: 10),
            _statusTimeline(order.status),

            if (order.status == 'awaiting_payment' ||
                order.status == 'received') ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _cancelOrder(order),
                  icon: const Icon(Icons.cancel_outlined, color: Colors.red),
                  label: const Text('Cancel Order',
                      style: TextStyle(color: Colors.red)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.red),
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

  void _cancelOrder(Order order) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Order'),
        content: Text(
            'Cancel order #${order.id}? The seller will be notified.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Keep Order')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final ok = await context.read<OrderProvider>().cancelOrder(
                    orderId: order.id!,
                    cancelledBy: 'customer',
                  );
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(ok
                    ? 'Order cancelled. Seller notified.'
                    : 'Could not cancel this order.'),
                backgroundColor: ok ? Colors.orange : Colors.red,
              ));
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Cancel Order'),
          ),
        ],
      ),
    );
  }

  Widget _statusTimeline(String status) {
    final steps = [
      ('received', 'Received'),
      ('delivery_quoted', 'Quoted'),
      ('delivery_paid', 'Paid'),
      ('on_for_delivery', 'On way'),
      ('delivered', 'Delivered'),
    ];
    final normalized = status == 'awaiting_payment' ? 'received' : status;
    final currentIdx = steps.indexWhere((s) => s.$1 == normalized);

    return Row(
      children: List.generate(steps.length, (i) {
        final done = i <= currentIdx;
        final isLast = i == steps.length - 1;
        return Expanded(
          child: Row(
            children: [
              Column(
                children: [
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: done ? context.pikup.accent : Colors.grey[300],
                      shape: BoxShape.circle,
                    ),
                    child: done
                        ? const Icon(Icons.check,
                            size: 10, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(height: 4),
                  Text(steps[i].$2,
                      style: TextStyle(
                          fontSize: 9,
                          color: done ? context.pikup.accent : Colors.grey,
                          fontWeight: done
                              ? FontWeight.bold
                              : FontWeight.normal)),
                ],
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    height: 2,
                    color: i < currentIdx
                        ? context.pikup.accent
                        : Colors.grey[300],
                    margin: const EdgeInsets.only(bottom: 18),
                  ),
                ),
            ],
          ),
        );
      }),
    );
  }

  Color _orderStatusColor(String status) {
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

  bool _canTrackOrder(String status) {
    return status == 'received' ||
        status == 'delivery_quoted' ||
        status == 'delivery_paid' ||
        status == 'on_for_delivery';
  }

  String _orderStatusLabel(String status) {
    switch (status) {
      case 'awaiting_payment':
        return 'AWAITING PAYMENT';
      case 'on_for_delivery':
        return 'ON DELIVERY';
      case 'delivery_quoted':
        return 'DELIVERY QUOTED';
      case 'delivery_paid':
        return 'DELIVERY PAID';
      default:
        return status.replaceAll('_', ' ').toUpperCase();
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _currentIndex == 0 ? null : AppBar(
        title: Text(_getAppBarTitle(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        elevation: 0,
        centerTitle: false,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: context.pikup.accentGradient,
          ),
        ),
        actions: [
          Consumer<CartProvider>(
            builder: (context, cartProvider, child) {
              return Stack(
                children: [
                  IconButton(
                    icon: const Icon(Icons.notifications_outlined),
                    onPressed: () {
                      // Navigate to notifications
                    },
                  ),
                  if (cartProvider.itemCount > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        child: Text(
                          '${cartProvider.itemCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              if (value == 'logout') {
                Provider.of<AuthProvider>(context, listen: false).logout();
              } else if (value == 'signin') {
                unawaited(_openSignIn());
              } else if (value == 'profile') {
                _requireSignIn(() => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ProfileScreen(),
                  ),
                ));
              } else if (value == 'settings') {
                _requireSignIn(() => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SettingsScreen(),
                  ),
                ));
              }
            },
            itemBuilder: (context) {
              final isGuest =
                  !Provider.of<AuthProvider>(context, listen: false)
                      .isAuthenticated;
              if (isGuest) {
                return [
                  const PopupMenuItem(
                    value: 'signin',
                    child: ListTile(
                      leading: Icon(Icons.login),
                      title: Text('Sign in'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ];
              }
              return [
              const PopupMenuItem(
                value: 'profile',
                child: ListTile(
                  leading: Icon(Icons.person),
                  title: Text('Profile'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'settings',
                child: ListTile(
                  leading: Icon(Icons.settings),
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
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _buildBody()),
        ],
      ),
      bottomNavigationBar: Consumer<CartProvider>(
        builder: (context, cartProvider, child) {
          final sw = MediaQuery.of(context).size.width;
          final navH = sw < 360 ? 58.0 : 64.0;
          final iconSz = sw < 360 ? 17.0 : 19.0;
          final labelSz = sw < 360 ? 8.0 : 9.0;
          final hPad = sw < 360 ? 4.0 : 8.0;
          final c = context.pikup;
          return Container(
            margin: EdgeInsets.only(
              left: 12, right: 12,
              bottom: MediaQuery.of(context).padding.bottom + 10,
            ),
            height: navH,
            decoration: BoxDecoration(
              gradient: c.accentGradient,
              borderRadius: BorderRadius.circular(navH / 2),
              border: context.isDarkMode
                  ? Border.all(color: c.cardBorder)
                  : null,
              boxShadow: [
                BoxShadow(
                  color: c.accent.withOpacity(0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _NavItem(icon: Icons.home_outlined, activeIcon: Icons.home, label: 'Home', index: 0, current: _currentIndex, iconSize: iconSz, labelSize: labelSz, hPad: hPad, onTap: _onNavTap),
                _NavItem(icon: Icons.search_outlined, activeIcon: Icons.search, label: 'Search', index: 1, current: _currentIndex, iconSize: iconSz, labelSize: labelSz, hPad: hPad, onTap: _onNavTap),
                _NavItemCart(count: cartProvider.itemCount, current: _currentIndex, iconSize: iconSz, labelSize: labelSz, hPad: hPad, onTap: _onNavTap),
                _NavItem(icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long, label: 'Orders', index: 3, current: _currentIndex, iconSize: iconSz, labelSize: labelSz, hPad: hPad, onTap: _onNavTap),
              ],
            ),
          );
        },
      ),
    );
  }

  String _getAppBarTitle() {
    switch (_currentIndex) {
      case 1: return 'Search';
      case 2: return 'Shopping Cart';
      case 3: return 'My Orders';
      default: return 'China Shop Sourcing';
    }
  }
}

class _SearchTab extends StatefulWidget {
  @override
  State<_SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<_SearchTab> {
  List<Product> _results = [];
  bool _searched = false;

  void _search(String q, ProductProvider p) {
    setState(() { _results = p.searchProducts(q); _searched = q.isNotEmpty; });
  }

  Widget _buildProductImage(String? imagePath) {
    return ProductImage(
      imagePath: imagePath,
      fallbackIcon: Icons.shopping_bag,
      fallbackIconSize: 50,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ProductProvider>(
      builder: (context, productProvider, _) => Column(
        children: [
          Container(
            color: context.pikup.accent,
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 12,
              left: 16, right: 16, bottom: 16,
            ),
            child: TextField(
              autofocus: false,
              onChanged: (v) => _search(v, productProvider),
              decoration: InputDecoration(
                hintText: 'Search products...',
                hintStyle: TextStyle(color: Colors.grey.shade400),
                prefixIcon: Icon(Icons.search, color: context.pikup.accent),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          Expanded(
            child: !_searched
                ? Center(child: Text('Type to search products', style: TextStyle(color: Colors.grey.shade500)))
                : _results.isEmpty
                    ? Center(child: Text('No results found', style: TextStyle(color: Colors.grey.shade500)))
                    : GridView.builder(
                        padding: const EdgeInsets.all(14),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2, childAspectRatio: 0.74, crossAxisSpacing: 14, mainAxisSpacing: 14),
                        itemCount: _results.length,
                        itemBuilder: (ctx, i) {
                          final product = _results[i];
                          return GestureDetector(
                            onTap: () => Navigator.push(ctx, MaterialPageRoute(
                              builder: (_) => ProductDetailScreen(product: product))),
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 8)],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Container(
                                      width: double.infinity,
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade100,
                                        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                                      ),
                                      child: _buildProductImage(product.image),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(product.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                            maxLines: 2, overflow: TextOverflow.ellipsis),
                                          const Spacer(),
                                          if (product.orderUnitLabel != null)
                                            Text(product.orderUnitLabel!,
                                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.grey.shade700)),
                                          Text('UGX ${product.finalPrice.toStringAsFixed(0)}',
                                            style: TextStyle(color: context.pikup.accent, fontWeight: FontWeight.bold)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
// ── Home header with live location pin ───────────────────────────────────────

class _HomeHeader extends StatelessWidget {
  final String locationLabel;
  final VoidCallback onWalletTap;
  final VoidCallback onCartTap;
  final VoidCallback onProfileTap;
  final VoidCallback onSignInTap;
  final VoidCallback onLogout;
  const _HomeHeader({
    required this.locationLabel,
    required this.onWalletTap,
    required this.onCartTap,
    required this.onProfileTap,
    required this.onSignInTap,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;
    final sw = MediaQuery.of(context).size.width;
    final iconBtn = sw < 360 ? 32.0 : 34.0;
    final iconSz = sw < 360 ? 16.0 : 17.0;
    final iconGap = sw < 360 ? 4.0 : 5.0;
    return Container(
      decoration: BoxDecoration(
        gradient: c.heroGradient,
      ),
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned(
              top: -20, right: -20,
              child: Container(
                width: 90, height: 90,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.textOnHero.withOpacity(0.08),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Consumer<AuthProvider>(
                          builder: (_, auth, __) => Text(
                            auth.isAuthenticated
                                ? 'Hey, ${auth.user?.name.split(' ').first ?? 'there'} 👋'
                                : 'Browse China Shop Sourcing',
                            style: TextStyle(
                                color: c.textOnHero,
                                fontSize: sw < 360 ? 13 : 14,
                                fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      Consumer<AuthProvider>(
                        builder: (_, auth, __) {
                          if (!auth.isAuthenticated) {
                            return TextButton(
                              onPressed: onSignInTap,
                              style: TextButton.styleFrom(
                                backgroundColor: const Color(0xFFFF9800),
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(
                                  horizontal: sw < 360 ? 10 : 14,
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: Text(
                                'Sign in',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: sw < 360 ? 11 : 12,
                                ),
                              ),
                            );
                          }
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                      // Wallet / referrals
                      GestureDetector(
                        onTap: onWalletTap,
                        child: Container(
                          width: iconBtn,
                          height: iconBtn,
                          margin: EdgeInsets.only(right: iconGap),
                          decoration: BoxDecoration(
                            color: c.textOnHero.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: c.textOnHero.withOpacity(0.2),
                            ),
                          ),
                          child: Icon(Icons.account_balance_wallet_outlined,
                              color: c.textOnHero, size: iconSz),
                        ),
                      ),
                      // Cart
                      Consumer<CartProvider>(
                        builder: (_, cart, __) => GestureDetector(
                          onTap: onCartTap,
                          child: Container(
                            width: iconBtn,
                            height: iconBtn,
                            margin: EdgeInsets.only(right: iconGap),
                            decoration: BoxDecoration(
                              color: c.textOnHero.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: c.textOnHero.withOpacity(0.2),
                              ),
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Icon(Icons.shopping_cart_outlined,
                                    color: c.textOnHero, size: iconSz),
                                if (cart.itemCount > 0)
                                  Positioned(
                                    top: 6, right: 6,
                                    child: Container(
                                      width: 8, height: 8,
                                      decoration: const BoxDecoration(
                                        color: Colors.red,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // Profile menu
                      PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'profile') onProfileTap();
                          if (v == 'logout') onLogout();
                        },
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'profile',
                            child: ListTile(
                              leading: Icon(Icons.person_outline),
                              title: Text('Profile'),
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'logout',
                            child: ListTile(
                              leading: Icon(Icons.logout,
                                  color: Colors.red),
                              title: Text('Logout',
                                  style: TextStyle(color: Colors.red)),
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                            ),
                          ),
                        ],
                        child: Container(
                          width: iconBtn,
                          height: iconBtn,
                          decoration: BoxDecoration(
                            color: c.textOnHero.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: c.textOnHero.withOpacity(0.2),
                            ),
                          ),
                          child: Icon(Icons.person_outline,
                              color: c.textOnHero, size: iconSz),
                        ),
                      ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  _LiveLocationPill(label: locationLabel),
                  const SizedBox(height: 4),
                  Text(
                    'App v1.0.2',
                    style: TextStyle(
                      color: c.textOnHero.withOpacity(0.55),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Live location pill ────────────────────────────────────────────────────────

class _LiveLocationPill extends StatefulWidget {
  final String label;
  const _LiveLocationPill({required this.label});
  @override
  State<_LiveLocationPill> createState() => _LiveLocationPillState();
}

class _LiveLocationPillState extends State<_LiveLocationPill>
    with SingleTickerProviderStateMixin {
  late AnimationController _ping;
  late Animation<double> _pingScale;
  late Animation<double> _pingOpacity;

  @override
  void initState() {
    super.initState();
    _ping = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1400))
      ..repeat();
    _pingScale =
        Tween<double>(begin: 0.6, end: 1.6).animate(
            CurvedAnimation(parent: _ping, curve: Curves.easeOut));
    _pingOpacity =
        Tween<double>(begin: 0.6, end: 0.0).animate(
            CurvedAnimation(parent: _ping, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _ping.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = widget.label == 'Getting location...';
    final c = context.pikup;
    final maxW = MediaQuery.of(context).size.width - 28;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxW),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: c.textOnHero.withOpacity(0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: c.textOnHero.withOpacity(0.25)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18, height: 18,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Ping ring
                  AnimatedBuilder(
                    animation: _ping,
                    builder: (_, __) => Opacity(
                      opacity: _pingOpacity.value,
                      child: Transform.scale(
                        scale: _pingScale.value,
                        child: Container(
                          width: 14, height: 14,
                          decoration: BoxDecoration(
                            color: c.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Core dot
                  Container(
                    width: 10, height: 10,
                    decoration: BoxDecoration(
                      color: c.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.location_on, color: c.textOnHero, size: 14),
            const SizedBox(width: 3),
            Expanded(
              child: Text(
                isLoading ? 'Locating you...' : widget.label,
                style: TextStyle(
                    color: c.textOnHero,
                    fontSize: 11,
                    fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (!isLoading) ...[
              const SizedBox(width: 4),
              Icon(Icons.keyboard_arrow_down,
                  color: c.textOnHero.withOpacity(0.75), size: 14),
            ],
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int index;
  final int current;
  final double iconSize;
  final double labelSize;
  final double hPad;
  final void Function(int) onTap;
  const _NavItem({required this.icon, required this.activeIcon, required this.label, required this.index, required this.current, required this.iconSize, required this.labelSize, required this.hPad, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final active = current == index;
    final c = context.pikup;
    final activeColor = c.onAccent;
    final inactiveColor = c.onAccent.withOpacity(0.55);
    return GestureDetector(
      onTap: () => onTap(index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 6),
        decoration: active ? BoxDecoration(
          color: c.onAccent.withOpacity(0.15),
          borderRadius: BorderRadius.circular(20),
        ) : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Icon(active ? activeIcon : icon, color: active ? activeColor : inactiveColor, size: iconSize),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: TextStyle(color: active ? activeColor : inactiveColor, fontSize: labelSize, fontWeight: active ? FontWeight.w700 : FontWeight.normal)),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItemCart extends StatelessWidget {
  final int count;
  final int current;
  final double iconSize;
  final double labelSize;
  final double hPad;
  final void Function(int) onTap;
  const _NavItemCart({required this.count, required this.current, required this.iconSize, required this.labelSize, required this.hPad, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final active = current == 2;
    final c = context.pikup;
    final activeColor = c.onAccent;
    final inactiveColor = c.onAccent.withOpacity(0.55);
    return GestureDetector(
      onTap: () => onTap(2),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 6),
        decoration: active ? BoxDecoration(
          color: c.onAccent.withOpacity(0.15),
          borderRadius: BorderRadius.circular(20),
        ) : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(active ? Icons.shopping_cart : Icons.shopping_cart_outlined, color: active ? activeColor : inactiveColor, size: iconSize),
                  if (count > 0)
                    Positioned(
                      top: -4, right: -6,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
                        decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                        child: Text('$count', style: TextStyle(color: c.onAccent, fontSize: 9, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Cart', style: TextStyle(color: active ? activeColor : inactiveColor, fontSize: labelSize, fontWeight: active ? FontWeight.w700 : FontWeight.normal)),
            ),
          ],
        ),
      ),
    );
  }
}
