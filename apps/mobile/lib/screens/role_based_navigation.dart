import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/order_provider.dart';
import '../providers/ride_provider.dart';
import '../providers/product_provider.dart';
import '../providers/shop_provider.dart';
import '../services/firestore_service.dart';
import 'main_navigation.dart';

class RoleBasedNavigation extends StatefulWidget {
  const RoleBasedNavigation({super.key});

  @override
  State<RoleBasedNavigation> createState() => _RoleBasedNavigationState();
}

class _RoleBasedNavigationState extends State<RoleBasedNavigation> {
  int? _listeningUserId;
  // Store provider references captured in initState to safely dispose later
  OrderProvider? _orderProvider;
  RideProvider? _rideProvider;
  ProductProvider? _productProvider;

  @override
  void initState() {
    super.initState();
    // Capture provider references early so dispose() can safely stop listeners
    // without using BuildContext after the widget is unmounted.
    _orderProvider = context.read<OrderProvider>();
    _rideProvider = context.read<RideProvider>();
    _productProvider = context.read<ProductProvider>();
  }

  void _startListeners(BuildContext context, int userId, String role) {
    if (_listeningUserId == userId) return;
    _listeningUserId = userId;

    // Push all existing SQLite data to Firestore once on login
    FirestoreService.instance.syncAllFromSQLite();

    final orders = context.read<OrderProvider>();
    final rides = context.read<RideProvider>();
    final products = context.read<ProductProvider>();
    final shops = context.read<ShopProvider>();

    orders.listenToOrders(
      userId: userId,
      role: role,
      sellerId: role == 'seller' ? userId : null,
    );

    if (role == 'seller') {
      shops
          .loadShopForSeller(
            userId,
            email: context.read<AuthProvider>().user?.email,
            name: context.read<AuthProvider>().user?.name,
          )
          .then((_) {
        products.listenToProducts(shopId: shops.shopId);
      });
    } else {
      products.listenToProducts();
    }

    if (role == 'delivery') {
      rides.listenToPendingRides();
    } else if (role == 'user') {
      rides.listenToActiveClientRide(userId);
    } else if (role == 'ride') {
      rides.listenToPendingRides();
      rides.listenToActiveDriverRide(userId);
    }
  }

  @override
  void dispose() {
    // Use captured provider references instead of context.read() to avoid
    // accessing BuildContext after the widget tree has been unmounted.
    _orderProvider?.stopListening();
    _rideProvider?.stopListening();
    _productProvider?.stopListening();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final user = authProvider.user;

        if (user == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        _startListeners(context, user.id!, user.role);

        return const MainNavigation();
      },
    );
  }
}
