import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/foundation.dart';
import '../../providers/auth_provider.dart';
import '../../providers/order_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/shop_provider.dart';
import '../../models/product.dart';
import '../../models/user.dart';
import '../../services/database_service.dart';
import 'add_product_screen.dart';
import 'edit_product_screen.dart';
import 'seller_orders_screen.dart';
import 'seller_sales_screen.dart';
import 'shop_settings_screen.dart';
import '../user/profile_screen.dart';
import '../user/settings_screen.dart';
import '../../theme/pikup_colors.dart';
import '../../widgets/product_thumbnail.dart';
import '../../widgets/shop_logo.dart';

class SellerDashboard extends StatefulWidget {
  const SellerDashboard({super.key});

  @override
  State<SellerDashboard> createState() => _SellerDashboardState();
}

class _SellerDashboardState extends State<SellerDashboard> {
  int _currentIndex = 0;
  String _shopName = 'My Shop';
  String _shopLogo = '';
  double _totalSales = 0.0;
  int _totalOrders = 0;
  int _pendingOrders = 0;
  int _productCount = 0;

  @override
  void initState() {
    super.initState();
    _loadSellerData();
  }

  void _loadSellerData() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final shopProvider = Provider.of<ShopProvider>(context, listen: false);
    final productProvider = Provider.of<ProductProvider>(context, listen: false);

    if (authProvider.user == null) return;

    final sellerId = authProvider.user!.id!;

    // Load shop data first, then subscribe to this shop's products (Firestore + SQLite merge)
    await shopProvider.loadShopForSeller(
      sellerId,
      email: authProvider.user!.email,
      name: authProvider.user!.name,
    );
    if (!shopProvider.shopBelongsToSeller(sellerId)) {
      debugPrint('Seller shop mismatch for user $sellerId');
      if (mounted) {
        setState(() {
          _shopName = 'My Shop';
          _totalSales = 0;
          _totalOrders = 0;
          _pendingOrders = 0;
          _productCount = 0;
        });
      }
      return;
    }
    if (shopProvider.shopId != null) {
      productProvider.listenToProducts(shopId: shopProvider.shopId);
    }

    try {
      if (kIsWeb) {
        // For web, use placeholder data
        setState(() {
          _shopName = shopProvider.currentShop?.name ?? 'My Shop';
          _totalSales = 0.0;
          _totalOrders = 0;
          _pendingOrders = 0;
        });
        return;
      }

      final db = await DatabaseService.instance.database;
      final orderProvider = Provider.of<OrderProvider>(context, listen: false);

      if (shopProvider.currentShop != null) {
        _shopName = shopProvider.currentShop!.name;
        _shopLogo = shopProvider.currentShop!.logo ?? '';

        final shopId = shopProvider.currentShop!.id!;

        // Prefer API/order provider list (web parity); fall back to SQLite.
        final shop = shopProvider.currentShop!;
        final sellerOrders = await orderProvider.getSellerOrders(
          authProvider.user!.id!,
          shopId: shop.id,
          shopSellerId: shop.sellerId,
          shopName: shop.name,
          sellerName: authProvider.user?.name,
        );
        if (sellerOrders.isNotEmpty) {
          final relevant = sellerOrders.where((o) {
            final status = o.status.toLowerCase();
            return status != 'cancelled' && status != 'canceled';
          }).toList();
          _totalOrders = relevant.length;
          _pendingOrders = relevant
              .where((o) =>
                  o.status == 'received' ||
                  o.status == 'awaiting_payment' ||
                  o.status == 'delivery_quoted')
              .length;
          _totalSales = relevant
              .where((o) => o.status == 'delivered')
              .fold<double>(0, (sum, o) {
            final productShare = o.totalAmount * 0.9;
            final fee = o.deliveryFeeStatus == 'paid' ? o.deliveryFeeAmount : 0.0;
            return sum + productShare + fee;
          });
        } else {
          final salesRows = await db.rawQuery('''
            SELECT SUM(CASE WHEN o.order_status = 'delivered'
              THEN oi.price * oi.quantity * 0.90 ELSE 0 END) as total_sales,
                   COUNT(DISTINCT o.id) as total_orders,
                   SUM(CASE WHEN o.order_status IN ('received','awaiting_payment','delivery_quoted') THEN 1 ELSE 0 END) as pending_orders
            FROM order_items oi
            INNER JOIN orders o ON oi.order_id = o.id
            WHERE oi.shop_id = ?
          ''', [shopId]);

          if (salesRows.isNotEmpty) {
            _totalSales = (salesRows.first['total_sales'] as num?)?.toDouble() ?? 0;
            _totalOrders = (salesRows.first['total_orders'] as int?) ?? 0;
            _pendingOrders = (salesRows.first['pending_orders'] as int?) ?? 0;
          }
        }

        _productCount = productProvider.productsForShop(shopId).length;
      }
      
      setState(() {});
    } catch (e) {
      debugPrint('Error loading seller data: $e');
      setState(() {
        _shopName = 'My Shop';
        _totalSales = 0.0;
        _totalOrders = 0;
        _pendingOrders = 0;
      });
    }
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

  Future<void> _onMenuSelected(String value) async {
    switch (value) {
      case 'profile':
        _openProfile();
        break;
      case 'settings':
        _openSettings();
        break;
      case 'shop_settings':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ShopSettingsScreen()),
        );
        if (mounted) _loadSellerData();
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
          value: 'shop_settings',
          child: ListTile(
            leading: Icon(Icons.store_outlined),
            title: Text('Shop Settings'),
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
      icon: Icon(Icons.more_vert, color: iconColor),
      onSelected: _onMenuSelected,
      itemBuilder: (context) => _accountMenuItems(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _currentIndex == 0 ? null : AppBar(
        title: Text(_getAppBarTitle()),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () {},
          ),
          _buildAccountMenu(),
        ],
      ),
      body: _buildBody(),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: context.pikup.bottomNavBg,
          border: context.isDarkMode
              ? Border(top: BorderSide(color: context.pikup.cardBorder))
              : null,
          boxShadow: context.isDarkMode
              ? null
              : [
                  BoxShadow(
                    color: Colors.grey.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (index) => setState(() => _currentIndex = index),
          type: BottomNavigationBarType.fixed,
          selectedItemColor: context.pikup.bottomNavSelected,
          unselectedItemColor: context.pikup.bottomNavUnselected,
          backgroundColor: Colors.transparent,
          elevation: 0,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_outlined),
              activeIcon: Icon(Icons.dashboard),
              label: 'Dashboard',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.inventory_outlined),
              activeIcon: Icon(Icons.inventory),
              label: 'Products',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.shopping_bag_outlined),
              activeIcon: Icon(Icons.shopping_bag),
              label: 'Orders',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.analytics_outlined),
              activeIcon: Icon(Icons.analytics),
              label: 'Sales',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    return IndexedStack(
      index: _currentIndex,
      children: [
        _buildDashboardTab(),
        _buildProductsTab(),
        _buildOrdersTab(),
        _buildSalesTab(),
      ],
    );
  }

  Widget _buildDashboardTab() {
    return RefreshIndicator(
      onRefresh: () async {
        _loadSellerData();
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          children: [
            // Hero Section
            Container(
              decoration: BoxDecoration(
                gradient: context.pikup.heroGradient,
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Consumer<ShopProvider>(
                            builder: (context, shops, _) {
                              final shop = shops.currentShop;
                              final logo = shop?.logo ?? _shopLogo;
                              final name = shop?.name ?? _shopName;
                              return Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.35),
                                    width: 2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.15),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: ShopLogo(
                                  logoPath: logo.isEmpty ? null : logo,
                                  size: 60,
                                  shopName: name,
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Welcome back!',
                                  style: TextStyle(
                                    color: context.pikup.textOnHero.withOpacity(0.85),
                                    fontSize: 16,
                                  ),
                                ),
                                Consumer<ShopProvider>(
                                  builder: (context, shops, _) {
                                    final name =
                                        shops.currentShop?.name ?? _shopName;
                                    return Text(
                                      name,
                                      style: TextStyle(
                                        color: context.pikup.textOnHero,
                                        fontSize: 24,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          _buildAccountMenu(iconColor: context.pikup.textOnHero),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ),

            // Stats Cards
            Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Overview',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: context.pikup.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatsCard(
                          icon: Icons.attach_money,
                          title: 'Total Sales',
                          value: 'UGX ${_totalSales.toStringAsFixed(0)}',
                          color: Colors.green,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatsCard(
                          icon: Icons.shopping_bag,
                          title: 'Total Orders',
                          value: _totalOrders.toString(),
                          color: Colors.blue,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatsCard(
                          icon: Icons.pending,
                          title: 'Pending Orders',
                          value: _pendingOrders.toString(),
                          color: context.pikup.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Consumer2<ShopProvider, ProductProvider>(
                          builder: (context, shopProvider, productProvider, _) {
                            final count = shopProvider.shopId != null
                                ? productProvider
                                    .productsForShop(shopProvider.shopId!)
                                    .length
                                : _productCount;
                            return _buildStatsCard(
                              icon: Icons.inventory,
                              title: 'Products',
                              value: count.toString(),
                              color: context.pikup.accent,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Quick Actions
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quick Actions',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: context.pikup.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _buildQuickActionCard(
                          icon: Icons.add_box,
                          title: 'Add Product',
                          subtitle: 'Add new item',
                          color: Colors.green,
                          onTap: () async {
                            final result = await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const AddProductScreen(),
                              ),
                            );
                            // Refresh products if a product was added
                            if (result == true) {
                              _loadSellerData();
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildQuickActionCard(
                          icon: Icons.local_offer,
                          title: 'Discounts',
                          subtitle: 'Manage offers',
                          color: Colors.red,
                          onTap: () {},
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildQuickActionCard(
                          icon: Icons.account_balance_wallet,
                          title: 'Withdraw',
                          subtitle: 'Request payout',
                          color: Colors.blue,
                          onTap: () {
                            // Real withdrawal flow (wallet balance + OTP) lives
                            // in the Sales tab's WithdrawalPanel — the old
                            // dialog here showed a stale balance and didn't
                            // actually submit anything.
                            setState(() => _currentIndex = 3);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductsTab() {
    return Consumer2<ShopProvider, ProductProvider>(
      builder: (context, shopProvider, productProvider, _) {
        if (shopProvider.isLoading && shopProvider.currentShop == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (shopProvider.currentShop == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Please set up your shop first'),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _loadSellerData,
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }

        final shopId = shopProvider.currentShop!.id!;
        final products = productProvider.productsForShop(shopId);

        if (productProvider.isLoading && products.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        return Column(
          children: [
            // Header with Add Product button
            Container(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'My Products (${products.length})',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final result = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const AddProductScreen(),
                        ),
                      );
                      // Refresh products and dashboard count if a product was added
                      if (result == true) {
                        _loadSellerData();
                      }
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Add Product'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.pikup.accent,
                      foregroundColor: context.pikup.onAccent,
                    ),
                  ),
                ],
              ),
            ),
            // Products List
            Expanded(
              child: products.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.inventory_2_outlined,
                              size: 80, color: Colors.grey[400]),
                          const SizedBox(height: 16),
                          const Text(
                            'No Products Yet',
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Add your first product to get started',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: products.length,
                      itemBuilder: (context, index) {
                        final product = products[index];
                        return _buildProductCard(product);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOrdersTab() {
    return SellerOrdersScreen();
  }

  Widget _buildSalesTab() {
    return SellerSalesScreen();
  }

  Widget _buildStatsCard({
    required IconData icon,
    required String title,
    required String value,
    required Color color,
  }) {
    final c = context.pikup;
    return Container(
      padding: const EdgeInsets.all(20),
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
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(context.isDarkMode ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              color: color,
              size: 24,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    final c = context.pikup;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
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
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withOpacity(context.isDarkMode ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: color,
                size: 24,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: c.textPrimary,
              ),
            ),
            Text(
              subtitle,
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 10,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductCard(Product product) {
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
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product Image
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: c.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
                border: context.isDarkMode
                    ? Border.all(color: c.cardBorder)
                    : null,
              ),
              child: product.image != null && product.image!.isNotEmpty
                  ? ProductThumbnail(
                      imagePath: product.image,
                      size: 80,
                      fallbackIcon: _getProductIcon(product.categoryName),
                      borderRadius: BorderRadius.circular(12),
                    )
                  : Icon(
                      _getProductIcon(product.categoryName),
                      size: 40,
                      color: Colors.grey[400],
                    ),
            ),
            const SizedBox(width: 16),
            // Product Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    product.categoryName ?? 'Category',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  if (product.orderUnitLabel != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      product.orderUnitLabel!,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (product.isFlashSale && product.hasDiscount) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Flash Sale',
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (product.hasDiscount) ...[
                        Text(
                          'UGX ${product.price.toStringAsFixed(0)}',
                          style: const TextStyle(
                            decoration: TextDecoration.lineThrough,
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        'UGX ${product.finalPrice.toStringAsFixed(0)}',
                        style: TextStyle(
                          color: product.hasDiscount
                              ? Colors.redAccent
                              : c.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Actions
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => EditProductScreen(product: product),
                    ),
                  ).then((result) {
                    // Refresh products if edit was successful
                    if (result == true) {
                      _loadSellerData();
                    }
                  });
                } else if (value == 'discount') {
                  _showDiscountDialog(product);
                } else if (value == 'delete') {
                  _showDeleteDialog(product);
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: ListTile(
                    leading: Icon(Icons.edit),
                    title: Text('Edit'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'discount',
                  child: ListTile(
                    leading: Icon(Icons.flash_on, color: Colors.red.shade400),
                    title: const Text('Flash Sale / Discount'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: ListTile(
                    leading: Icon(Icons.delete, color: Colors.red),
                    title: Text('Delete', style: TextStyle(color: Colors.red)),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _getProductIcon(String? categoryName) {
    switch (categoryName) {
      case 'Electronics':
        return Icons.smartphone;
      case 'Fashion':
        return Icons.checkroom;
      case 'Books':
        return Icons.menu_book;
      case 'Food & Beverages':
        return Icons.fastfood;
      case 'Wines & Spirits':
        return Icons.wine_bar;
      case 'Health & Beauty':
        return Icons.spa;
      case 'Sports':
        return Icons.sports_soccer;
      default:
        return Icons.shopping_bag;
    }
  }

  void _showDiscountDialog(Product product) {
    final discountController = TextEditingController(
      text: product.discountPrice?.toString() ?? '',
    );
    // If the product already has a discount, default to showing it in
    // flash sales so sellers don't have to remember the extra checkbox.
    var markFlashSale = product.isFlashSale || product.hasDiscount;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
        title: const Text('Flash Sale / Discount'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Product: ${product.name}'),
            Text('Current Price: UGX ${product.price.toStringAsFixed(0)}'),
            const SizedBox(height: 16),
            TextField(
              controller: discountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Flash Sale Price',
                prefixText: 'UGX ',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: markFlashSale,
              onChanged: (v) =>
                  setDialogState(() => markFlashSale = v ?? false),
              title: const Text(
                'Show in Flash Sales on home',
                style: TextStyle(fontSize: 14),
              ),
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final discountPrice = double.tryParse(discountController.text);
              if (discountPrice != null && discountPrice < product.price) {
                final productProvider = Provider.of<ProductProvider>(context, listen: false);
                final success = await productProvider.applyDiscount(
                  product.id!,
                  discountPrice,
                  flashSale: markFlashSale,
                );
                
                Navigator.pop(context);
                
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(markFlashSale
                          ? 'Flash sale price set!'
                          : 'Discount applied successfully!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Failed to apply discount'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter a valid discount price'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: context.pikup.accent,
              foregroundColor: context.pikup.onAccent,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
      ),
    );
  }

  void _showDeleteDialog(Product product) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Product'),
        content: Text('Are you sure you want to delete "${product.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final productProvider = Provider.of<ProductProvider>(context, listen: false);
              final success = await productProvider.deleteProduct(product.id!);
              
              Navigator.pop(context);
              
              if (success) {
                _loadSellerData(); // refresh product count on dashboard
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Product deleted successfully!'),
                    backgroundColor: Colors.green,
                  ),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Failed to delete product'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  String _getAppBarTitle() {
    switch (_currentIndex) {
      case 1:
        return 'Products';
      case 2:
        return 'Orders';
      case 3:
        return 'Sales & Analytics';
      default:
        return 'Seller Dashboard';
    }
  }

}