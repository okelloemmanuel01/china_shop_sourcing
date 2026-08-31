import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/order_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/shop_provider.dart';
import '../../models/user.dart';
import '../../models/order.dart';
import 'add_user_screen.dart';
import '../../models/ride.dart';
import '../../services/ride_service.dart';
import '../../services/settings_service.dart';
import '../../services/firestore_service.dart';
import '../../providers/ride_provider.dart';
import 'admin_coverage_regions_section.dart';
import 'admin_shops_section.dart';
import '../../theme/pikup_colors.dart';
import '../../config/money.dart';
import '../user/profile_screen.dart';
import '../user/settings_screen.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  int _currentIndex = 0;
  List<User> _sellers = [];
  List<User> _drivers = [];
  List<Order> _allOrders = [];
  List<Ride> _allRides = [];
  bool _isLoading = false;
  double _rideCommissionPct = 10;
  String? _loadError;

  StreamSubscription? _sellersSub;
  StreamSubscription? _driversSub;
  StreamSubscription? _ridesSub;
  VoidCallback? _ordersListener;
  OrderProvider? _orderProvider;

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadUsersFromLocal();
    _listenToUsers();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _bindOrdersFromProvider();
      context.read<ShopProvider>().listenToAllShops();
    });
  }

  void _bindOrdersFromProvider() {
    final orders = context.read<OrderProvider>();
    _orderProvider = orders;
    void sync() {
      if (!mounted) return;
      final list = orders.orders;
      if (list.isEmpty && _allOrders.isNotEmpty) return;
      setState(() => _allOrders = List<Order>.from(list));
    }
    _ordersListener = sync;
    orders.addListener(sync);
    sync();
  }

  Future<void> _loadUsersFromLocal() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    try {
      final sellers = await auth.getUsersByRole('seller');
      final drivers = await auth.getUsersByRole('ride');
      if (!mounted) return;
      setState(() {
        _sellers = sellers;
        _drivers = drivers;
      });
    } catch (e) {
      debugPrint('Error loading local users: $e');
    }
  }

  List<User> _safeUsersFromMaps(List<Map<String, dynamic>> maps) {
    final users = <User>[];
    for (final map in maps) {
      try {
        users.add(User.fromMap(map));
      } catch (e) {
        debugPrint('Skip malformed user doc: $e');
      }
    }
    return users;
  }

  void _listenToUsers() {
    _sellersSub = FirestoreService.instance.usersByRoleStream('seller').listen(
      (maps) {
        if (!mounted || maps.isEmpty) return;
        setState(() => _sellers = _safeUsersFromMaps(maps));
      },
      onError: (e) {
        debugPrint('Firestore sellers stream error: $e');
        _loadUsersFromLocal();
      },
    );
    _driversSub = FirestoreService.instance.usersByRoleStream('ride').listen(
      (maps) {
        if (!mounted || maps.isEmpty) return;
        setState(() => _drivers = _safeUsersFromMaps(maps));
      },
      onError: (e) {
        debugPrint('Firestore drivers stream error: $e');
        _loadUsersFromLocal();
      },
    );
  }

  @override
  void dispose() {
    _sellersSub?.cancel();
    _driversSub?.cancel();
    _ridesSub?.cancel();
    if (_ordersListener != null) {
      _orderProvider?.removeListener(_ordersListener!);
    }
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    final orderProvider = Provider.of<OrderProvider>(context, listen: false);
    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    final shopProvider = Provider.of<ShopProvider>(context, listen: false);

    try {
      shopProvider.listenToAllShops();
      productProvider.listenToProducts();
      _rideCommissionPct = await SettingsService.instance.rideCommissionPct;

      // Prefer Firestore-backed order stream (already started in main.dart).
      if (orderProvider.orders.isNotEmpty) {
        _allOrders = List<Order>.from(orderProvider.orders);
      } else {
        final localOrders = await orderProvider.getAllOrders();
        if (localOrders.isNotEmpty) {
          _allOrders = localOrders;
        } else {
          final remote = await FirestoreService.instance.fetchAllOrders();
          _allOrders = remote
              .map((m) {
                try {
                  return Order.fromMap(m);
                } catch (_) {
                  return null;
                }
              })
              .whereType<Order>()
              .toList();
        }
      }

      // Rides: local first, then Firestore.
      try {
        _allRides = await RideService.instance.getAllRides();
      } catch (e) {
        debugPrint('Local rides load error: $e');
        _allRides = [];
      }
      if (_allRides.isEmpty) {
        final remoteRides = await FirestoreService.instance.fetchAllRides();
        _allRides = remoteRides
            .map((m) {
              try {
                return Ride.fromMap(m);
              } catch (_) {
                return null;
              }
            })
            .whereType<Ride>()
            .toList();
      }

      _ridesSub?.cancel();
      _ridesSub = FirestoreService.instance.ridesStream().listen(
        (maps) {
          if (!mounted || maps.isEmpty) return;
          setState(() {
            _allRides = maps
                .map((m) {
                  try {
                    return Ride.fromMap(m);
                  } catch (_) {
                    return null;
                  }
                })
                .whereType<Ride>()
                .toList();
          });
        },
        onError: (e) => debugPrint('Rides stream error: $e'),
      );
    } catch (e) {
      debugPrint('Error loading admin data: $e');
      _loadError = 'Could not load some admin data. Pull to refresh.';
    }

    if (!mounted) return;
    setState(() => _isLoading = false);
    if (_loadError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_loadError!), backgroundColor: Colors.orange),
      );
    }
  }

  void _openProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  void _openPersonalSettings() {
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
        _openPersonalSettings();
        break;
      case 'logout':
        Provider.of<AuthProvider>(context, listen: false).logout();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _currentIndex == 0 ? null : AppBar(
        title: Text(_getAppBarTitle()),
        elevation: 0,
        actions: [
          PopupMenuButton<String>(
            onSelected: _onMenuSelected,
            itemBuilder: (context) => [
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
            ],
          ),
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
              icon: Icon(Icons.people_outlined),
              activeIcon: Icon(Icons.people),
              label: 'Users',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.shopping_bag_outlined),
              activeIcon: Icon(Icons.shopping_bag),
              label: 'Orders',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.inventory_2_outlined),
              activeIcon: Icon(Icons.inventory_2),
              label: 'Products',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.analytics_outlined),
              activeIcon: Icon(Icons.analytics),
              label: 'Analytics',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.local_taxi_outlined),
              activeIcon: Icon(Icons.local_taxi),
              label: 'Rides',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.tune_outlined),
              activeIcon: Icon(Icons.tune),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(context.pikup.accent),
        ),
      );
    }

    switch (_currentIndex) {
      case 0:
        return _buildDashboardTab();
      case 1:
        return _buildUsersTab();
      case 2:
        return _buildOrdersTab();
      case 3:
        return _buildProductsTab();
      case 4:
        return _buildAnalyticsTab();
      case 5:
        return _buildRidesTab();
      case 6:
        return _buildSettingsTab();
      default:
        return _buildDashboardTab();
    }
  }

  Widget _buildDashboardTab() {
    return RefreshIndicator(
      onRefresh: _loadData,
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
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: context.pikup.card,
                              borderRadius: BorderRadius.circular(16),
                              border: context.isDarkMode
                                  ? Border.all(color: context.pikup.cardBorder)
                                  : null,
                              boxShadow: context.isDarkMode
                                  ? null
                                  : [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.1),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                            ),
                            child: Icon(
                              Icons.admin_panel_settings,
                              size: 30,
                              color: context.pikup.accent,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Admin Dashboard',
                                  style: TextStyle(
                                    color: context.pikup.textOnHero,
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'Manage China Shop Sourcing',
                                  style: TextStyle(
                                    color: context.pikup.textOnHero.withOpacity(0.8),
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: _onMenuSelected,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'profile',
                                child: ListTile(
                                  leading: Icon(Icons.person_outline),
                                  title: Text('Profile'),
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                ),
                              ),
                              PopupMenuItem(
                                value: 'settings',
                                child: ListTile(
                                  leading: Icon(Icons.settings_outlined),
                                  title: Text('Settings'),
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                ),
                              ),
                              PopupMenuItem(
                                value: 'logout',
                                child: ListTile(
                                  leading: Icon(Icons.logout, color: Colors.red),
                                  title: Text('Logout',
                                      style: TextStyle(color: Colors.red)),
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                ),
                              ),
                            ],
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: context.pikup.textOnHero.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: context.pikup.textOnHero.withOpacity(0.2),
                                ),
                              ),
                              child: Icon(
                                Icons.person_outline,
                                color: context.pikup.textOnHero,
                                size: 20,
                              ),
                            ),
                          ),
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
                          icon: Icons.store,
                          title: 'Sellers',
                          value: _sellers.length.toString(),
                          color: Colors.blue,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatsCard(
                          icon: Icons.local_taxi,
                          title: 'Drivers',
                          value: _drivers.length.toString(),
                          color: Colors.green,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatsCard(
                          icon: Icons.shopping_bag,
                          title: 'Total Orders',
                          value: _allOrders.length.toString(),
                          color: context.pikup.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatsCard(
                          icon: Icons.attach_money,
                          title: 'Platform wallet',
                          value: 'UGX ${_calculateAdminRevenue()}',
                          color: context.pikup.accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatsCard(
                          icon: Icons.local_taxi,
                          title: 'Total Rides',
                          value: _allRides.length.toString(),
                          color: context.pikup.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatsCard(
                          icon: Icons.directions_car,
                          title: 'Drivers',
                          value: _drivers.length.toString(),
                          color: Colors.teal,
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
                  const Text(
                    'Quick Actions',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _buildQuickActionCard(
                          icon: Icons.person_add,
                          title: 'Add Seller',
                          subtitle: 'Register new seller',
                          color: Colors.blue,
                          onTap: () => _addUser('seller'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildQuickActionCard(
                          icon: Icons.local_taxi,
                          title: 'Add Driver',
                          subtitle: 'Register ride driver',
                          color: context.pikup.accent,
                          onTap: () => _addUser('ride'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildQuickActionCard(
                          icon: Icons.list_alt,
                          title: 'View Orders',
                          subtitle: 'All orders',
                          color: context.pikup.accent,
                          onTap: () => setState(() => _currentIndex = 2),
                        ),
                      ),
                    ],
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

  Widget _buildUsersTab() {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            child: TabBar(
              labelColor: context.pikup.accent,
              unselectedLabelColor: Colors.grey,
              indicatorColor: context.pikup.accent,
              tabs: const [
                Tab(text: 'Sellers'),
                Tab(text: 'Drivers'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildUsersList(_sellers, 'seller'),
                _buildUsersList(_drivers, 'ride'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUsersList(List<User> users, String role) {
    return RefreshIndicator(
      onRefresh: () async {
        await _loadUsersFromLocal();
        await _loadData();
      },
      child: Column(
        children: [
          // Add User Button
          Container(
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _addUser(role),
                icon: const Icon(Icons.add),
                label: Text(
                  'Add ${role == 'seller' ? 'Seller' : 'Driver'}',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.pikup.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ),
          // Users List
          Expanded(
            child: users.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          role == 'seller' ? Icons.store : Icons.local_taxi,
                          size: 80,
                          color: Colors.grey[400],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No ${role}s yet',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Add your first ${role} to get started',
                          style: TextStyle(
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: users.length,
                    itemBuilder: (context, index) {
                      final user = users[index];
                      return _buildUserCard(user, role);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersTab() {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(20),
            color: Colors.white,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'All Orders',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: context.pikup.accent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${_allOrders.length} Orders',
                    style: TextStyle(
                      color: context.pikup.accent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Orders List
          Expanded(
            child: _allOrders.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.shopping_bag_outlined,
                          size: 80,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 16),
                        Text(
                          'No Orders Yet',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Orders will appear here when customers start shopping',
                          style: TextStyle(color: Colors.grey),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(20),
                    itemCount: _allOrders.length,
                    itemBuilder: (context, index) {
                      final order = _allOrders[index];
                      return _buildOrderCard(order);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnalyticsTab() {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Platform Analytics',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            // Analytics Cards
            _buildAnalyticsCard(
              'Platform wallet',
              'UGX ${_calculateAdminRevenue()}',
              Icons.attach_money,
              Colors.green,
            ),
            const SizedBox(height: 16),
            _buildAnalyticsCard(
              'Active Sellers',
              _sellers.length.toString(),
              Icons.store,
              Colors.blue,
            ),
            const SizedBox(height: 16),
            _buildAnalyticsCard(
              'Ride Drivers',
              _drivers.length.toString(),
              Icons.local_taxi,
              context.pikup.accent,
            ),
            const SizedBox(height: 16),
            _buildAnalyticsCard(
              'Total Orders',
              _allOrders.length.toString(),
              Icons.shopping_bag,
              context.pikup.accent,
            ),
          ],
        ),
      ),
    );
  }
  Widget _buildProductsTab() {
    return const AdminShopsSection();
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
      decoration: context.pikupCardDecoration,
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
        decoration: context.pikupCardDecoration,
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

  Widget _buildUserCard(User user, String role) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
        decoration: context.pikupCardDecoration,
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.pikup.accent.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            role == 'seller' ? Icons.store : Icons.local_taxi,
            color: context.pikup.accent,
            size: 24,
          ),
        ),
        title: Text(
          user.name,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(user.email),
            if (user.phone != null) Text(user.phone!),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Active',
                style: TextStyle(
                  color: Colors.green[700],
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'edit') {
              // Edit user functionality
            } else if (value == 'delete') {
              _deleteUser(user);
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
      ),
    );
  }

  Widget _buildOrderCard(Order order) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
        decoration: context.pikupCardDecoration,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Order #${order.id}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _getStatusColor(order.status).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    order.status.toUpperCase(),
                    style: TextStyle(
                      color: _getStatusColor(order.status),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildOrderDetailRow('Customer', order.customerName ?? 'Unknown'),
            _buildOrderDetailRow('Shop', order.shopName ?? 'Unknown'),
            _buildOrderDetailRow('Products', '${order.items.length} items'),
            _buildOrderDetailRow('Total Amount', 'UGX ${order.totalAmount.toStringAsFixed(0)}'),
            _buildOrderDetailRow('Delivery Address', order.deliveryAddress ?? 'Not specified'),
            _buildOrderDetailRow('Order Time', _formatDateTime(order.createdAt)),
            const SizedBox(height: 12),
            // Order Items
            const Text(
              'Items:',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            ...order.items.map((item) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${item.productName} x${item.quantity}',
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                  Text(
                    'UGX ${(item.price * item.quantity).toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            )).toList(),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnalyticsCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
        decoration: context.pikupCardDecoration,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: color,
              size: 32,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Helper Methods
  String _calculateAdminRevenue() {
    double total = 0;
    for (var order in _allOrders) {
      final productTotal = order.totalAmount - (order.transportFee ?? 0);
      total += productTotal * MoneyRules.adminWalletRate;
    }
    return total.toStringAsFixed(0);
  }

  String _calculateTotalRevenue() {
    double total = 0;
    for (var order in _allOrders) {
      total += order.totalAmount;
    }
    return total.toStringAsFixed(0);
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return context.pikup.accent;
      case 'confirmed':
        return Colors.blue;
      case 'preparing':
        return context.pikup.accent;
      case 'ready':
        return Colors.green;
      case 'delivered':
        return Colors.teal;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  void _addUser(String role) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddUserScreen(role: role),
      ),
    );
    
    if (result == true) {
      await _loadUsersFromLocal();
      _loadData();
    }
  }

  void _deleteUser(User user) async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete User'),
        content: Text('Are you sure you want to delete ${user.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              
              // Show loading
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Deleting user...'),
                  duration: Duration(seconds: 1),
                ),
              );
              
              // Delete user
              final authProvider = Provider.of<AuthProvider>(context, listen: false);
              final success = await authProvider.deleteUser(user.id!);
              
              if (success) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('User deleted successfully'),
                    backgroundColor: Colors.green,
                  ),
                );
                _loadData(); // Refresh data
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Failed to delete user'),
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

  Future<void> _confirmAdminEndRide(Ride ride) async {
    final rideId = ride.id;
    if (rideId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End Ride?'),
        content: Text(
          'Force-end ride #$rideId? The customer and driver will be notified.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('End Ride', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final rideProvider = Provider.of<RideProvider>(context, listen: false);
    final success = await rideProvider.adminEndRide(rideId);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Ride #$rideId ended successfully'
              : 'Could not end ride #$rideId',
        ),
        backgroundColor: success ? Colors.green : Colors.red,
      ),
    );
    if (success) await _loadData();
  }

  Widget _buildSettingsTab() => const _AdminSettingsTab();

  Widget _buildRidesTab() {
    final activeRides = _allRides.where((r) =>
        ['pending', 'accepted', 'driver_arrived', 'in_progress'].contains(r.status)).toList();
    final completedRides = _allRides.where((r) => r.status == 'completed').toList();
    final rideRevenue = completedRides.fold<double>(
      0,
      (s, r) => s + r.adminCommissionAt(_rideCommissionPct),
    );

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          // Summary cards
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(child: _buildStatsCard(
                  icon: Icons.local_taxi, title: 'Active Rides',
                  value: activeRides.length.toString(), color: Colors.blue)),
                const SizedBox(width: 8),
                Expanded(child: _buildStatsCard(
                  icon: Icons.check_circle, title: 'Completed',
                  value: completedRides.length.toString(), color: Colors.green)),
                const SizedBox(width: 8),
                Expanded(child: _buildStatsCard(
                  icon: Icons.attach_money, title: 'Ride Revenue',
                  value: 'UGX ${rideRevenue.toStringAsFixed(0)}', color: context.pikup.accent)),
              ],
            ),
          ),
          Container(
            color: Colors.white,
            child: TabBar(
              labelColor: context.pikup.accent,
              unselectedLabelColor: Colors.grey,
              indicatorColor: context.pikup.accent,
              tabs: const [Tab(text: 'All Rides'), Tab(text: 'Drivers')],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                // All rides list
                RefreshIndicator(
                  onRefresh: _loadData,
                  child: _allRides.isEmpty
                      ? const Center(child: Text('No rides yet', style: TextStyle(color: Colors.grey)))
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _allRides.length,
                          itemBuilder: (_, i) {
                            final ride = _allRides[i];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text('Ride #${ride.id}',
                                            style: const TextStyle(fontWeight: FontWeight.bold)),
                                        const Spacer(),
                                        _RideStatusChip(ride.status),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(children: [
                                      const Icon(Icons.person, size: 14, color: Colors.grey),
                                      const SizedBox(width: 4),
                                      Text(ride.clientName ?? 'Client',
                                          style: const TextStyle(fontSize: 13)),
                                      const SizedBox(width: 12),
                                      const Icon(Icons.directions_car, size: 14, color: Colors.grey),
                                      const SizedBox(width: 4),
                                      Text(ride.driverName ?? 'No driver',
                                          style: const TextStyle(fontSize: 13)),
                                    ]),
                                    const SizedBox(height: 4),
                                    Row(children: [
                                      const Icon(Icons.circle, size: 10, color: Colors.green),
                                      const SizedBox(width: 4),
                                      Expanded(child: Text(ride.pickupAddress,
                                          style: const TextStyle(fontSize: 12),
                                          maxLines: 1, overflow: TextOverflow.ellipsis)),
                                    ]),
                                    Row(children: [
                                      const Icon(Icons.location_on, size: 10, color: Colors.red),
                                      const SizedBox(width: 4),
                                      Expanded(child: Text(ride.destinationAddress,
                                          style: const TextStyle(fontSize: 12),
                                          maxLines: 1, overflow: TextOverflow.ellipsis)),
                                    ]),
                                    const SizedBox(height: 4),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text('${ride.distanceKm.toStringAsFixed(1)} km',
                                            style: const TextStyle(color: Colors.grey, fontSize: 12)),
                                        Text('UGX ${ride.fare.toStringAsFixed(0)}',
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: context.pikup.accent)),
                                      ],
                                    ),
                                    if (ride.canAdminEnd) ...[
                                      const SizedBox(height: 10),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: TextButton.icon(
                                          onPressed: () => _confirmAdminEndRide(ride),
                                          icon: const Icon(Icons.stop_circle_outlined,
                                              size: 18, color: Colors.red),
                                          label: const Text(
                                            'End Ride',
                                            style: TextStyle(color: Colors.red),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),

                // Drivers list
                RefreshIndicator(
                  onRefresh: _loadData,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () => _addUser('ride'),
                            icon: const Icon(Icons.add),
                            label: const Text('Add Driver'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: context.pikup.accent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: _drivers.isEmpty
                            ? const Center(child: Text('No drivers registered',
                                style: TextStyle(color: Colors.grey)))
                            : ListView.builder(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                itemCount: _drivers.length,
                                itemBuilder: (_, i) {
                                  final driver = _drivers[i];
                                  final driverRides = _allRides
                                      .where((r) => r.driverId == driver.id && r.status == 'completed')
                                      .toList();
                                  final earnings = driverRides.fold<double>(
                                      0,
                                      (s, r) =>
                                          s + r.driverEarningsAt(_rideCommissionPct));
                                  return Card(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    child: ListTile(
                                      leading: CircleAvatar(
                                        backgroundColor: context.pikup.accent,
                                        child: const Icon(Icons.directions_car,
                                            color: Colors.white, size: 18),
                                      ),
                                      title: Text(driver.name,
                                          style: const TextStyle(fontWeight: FontWeight.bold)),
                                      subtitle: Text(driver.phone ?? driver.email),
                                      trailing: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text('${driverRides.length} rides',
                                              style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                          Text('UGX ${earnings.toStringAsFixed(0)}',
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  color: context.pikup.accent)),
                                        ],
                                      ),
                                      onLongPress: () => _deleteUser(driver),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _getAppBarTitle() {
    switch (_currentIndex) {
      case 1:
        return 'User Management';
      case 2:
        return 'Orders Management';
      case 3:
        return 'Shops & Products';
      case 4:
        return 'Analytics';
      case 5:
        return 'Ride Management';
      case 6:
        return 'App Settings';
      default:
        return 'Admin Dashboard';
    }
  }
}

class _RideStatusChip extends StatelessWidget {
  final String status;
  const _RideStatusChip(this.status);

  @override
  Widget build(BuildContext context) {
    final colors = {
      'pending': context.pikup.accent,
      'accepted': Colors.blue,
      'driver_arrived': context.pikup.accent,
      'in_progress': context.pikup.heroEnd,
      'completed': Colors.green,
      'cancelled': Colors.red,
    };
    final color = colors[status] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Text(
        status.replaceAll('_', ' '),
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _AdminSettingsTab extends StatefulWidget {
  const _AdminSettingsTab();
  @override
  State<_AdminSettingsTab> createState() => _AdminSettingsTabState();
}

class _AdminSettingsTabState extends State<_AdminSettingsTab> {
  final _formKey = GlobalKey<FormState>();
  final _rideBase = TextEditingController();
  final _rideRate = TextEditingController();
  final _rideCommission = TextEditingController();
  final _minWithdrawal = TextEditingController();
  final _minWithdrawalUser = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _rideBase.dispose();
    _rideRate.dispose();
    _rideCommission.dispose();
    _minWithdrawal.dispose();
    _minWithdrawalUser.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = SettingsService.instance;
    _rideBase.text = (await s.rideBaseFare).toStringAsFixed(0);
    _rideRate.text = (await s.rideRatePerKm).toStringAsFixed(0);
    _rideCommission.text = (await s.rideCommissionPct).toStringAsFixed(0);
    _minWithdrawal.text = (await s.minWithdrawal).toStringAsFixed(0);
    _minWithdrawalUser.text = (await s.minWithdrawalUser).toStringAsFixed(0);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final s = SettingsService.instance;
    try {
      final cloudSynced = await s.setAll({
        'ride_base_fare': double.parse(_rideBase.text),
        'ride_rate_per_km': double.parse(_rideRate.text),
        'ride_commission_pct': double.parse(_rideCommission.text),
        'min_withdrawal': double.parse(_minWithdrawal.text),
        'min_withdrawal_user': double.parse(_minWithdrawalUser.text),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            cloudSynced
                ? 'Settings saved'
                : 'Settings saved on this device. Cloud sync failed — log out and sign in again to sync across devices.',
          ),
          backgroundColor: cloudSynced ? Colors.green : Colors.orange,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save settings: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return Center(child: CircularProgressIndicator(color: context.pikup.accent));
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('App Settings', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('Changes apply immediately to all users', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
            const SizedBox(height: 24),

            _SectionHeader(icon: Icons.motorcycle, title: 'Ride Pricing'),
            const SizedBox(height: 12),
            _SettingField(
              controller: _rideBase,
              label: 'Base Fare (UGX)',
              hint: 'e.g. 2000',
              icon: Icons.flag_outlined,
            ),
            const SizedBox(height: 12),
            _SettingField(
              controller: _rideRate,
              label: 'Rate per KM (UGX)',
              hint: 'e.g. 500',
              icon: Icons.route_outlined,
            ),
            const SizedBox(height: 12),
            _SettingField(
              controller: _rideCommission,
              label: 'Ride Commission (%)',
              hint: 'e.g. 10',
              icon: Icons.percent,
              suffix: '%',
            ),
            const SizedBox(height: 24),

            _SectionHeader(icon: Icons.account_balance_wallet, title: 'Withdrawal'),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Withdrawal fee',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    MoneyRules.feeSummary,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SettingField(
              controller: _minWithdrawal,
              label: 'Min Withdrawal — Seller/Driver (UGX)',
              hint: 'e.g. 5000',
              icon: Icons.arrow_downward,
            ),
            const SizedBox(height: 12),
            _SettingField(
              controller: _minWithdrawalUser,
              label: 'Min Withdrawal — Buyer (UGX)',
              hint: 'e.g. 15000',
              icon: Icons.arrow_downward,
            ),
            const SizedBox(height: 24),

            _SectionHeader(icon: Icons.map_outlined, title: 'Service Coverage Regions'),
            const SizedBox(height: 12),
            const AdminCoverageRegionsSection(),
            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.pikup.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _saving
                    ? const SizedBox(width: 22, height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Save Settings', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  const _SectionHeader({required this.icon, required this.title});
  @override
  Widget build(BuildContext context) => Row(children: [
    Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: context.pikup.accent, borderRadius: BorderRadius.circular(8)),
      child: Icon(icon, color: context.pikup.accent, size: 20),
    ),
    const SizedBox(width: 10),
    Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
  ]);
}

class _SettingField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final String? suffix;
  const _SettingField({required this.controller, required this.label, required this.hint, required this.icon, this.suffix});
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: context.pikup.accent),
      suffixText: suffix,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: context.pikup.accent, width: 2),
      ),
      filled: true,
      fillColor: Colors.grey.shade50,
    ),
    validator: (v) {
      if (v == null || v.isEmpty) return 'Required';
      if (double.tryParse(v) == null) return 'Enter a valid number';
      return null;
    },
  );
}
