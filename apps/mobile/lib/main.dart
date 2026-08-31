import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:google_maps_flutter_android/google_maps_flutter_android.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'providers/auth_provider.dart';
import 'services/firebase_bootstrap.dart';
import 'providers/cart_provider.dart';
import 'providers/product_provider.dart';
import 'providers/order_provider.dart';
import 'providers/shop_provider.dart';
import 'providers/wallet_provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/user/user_dashboard.dart';
import 'screens/admin/admin_dashboard.dart';
import 'screens/seller/seller_dashboard.dart';
import 'screens/delivery/delivery_dashboard.dart';
import 'services/database_service.dart';
import 'services/navigation_service.dart';
import 'services/notification_service.dart';
import 'screens/user/standalone_cart_screen.dart';
import 'screens/ride/ride_unavailable_screen.dart';
import 'providers/ride_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/wishlist_provider.dart';
import 'theme/app_theme.dart';
import 'screens/splash_screen.dart';
import 'widgets/notification_handler.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final mapsImpl = GoogleMapsFlutterPlatform.instance;
  if (mapsImpl is GoogleMapsFlutterAndroid) {
    mapsImpl.useAndroidViewSurface = true;
  }

  await FirebaseBootstrap.ensureInitialized();

  if (!kIsWeb) {
    try {
      await DatabaseService.instance.database;
      // Non-blocking: notifications + admin seed run after first frame path starts
      unawaited(NotificationService.instance.initialize());
      unawaited(AuthProvider().seedAdminAccount());
    } catch (e) {
      debugPrint('Local bootstrap error: $e');
    }
  }

  runApp(const PikUpApp());
}

class PikUpApp extends StatelessWidget {
  const PikUpApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) {
            final provider = AuthProvider();
            Future.microtask(() {
              provider.startAuthListener();
              provider.bootstrapSession();
            });
            return provider;
          },
        ),
        ChangeNotifierProvider(create: (_) => CartProvider()),
        ChangeNotifierProvider(create: (_) => ShopProvider()),
        ChangeNotifierProvider(
          create: (_) {
            final provider = ProductProvider();
            // Load initial data
            Future.microtask(() {
              provider.loadProducts();
              provider.loadCategories();
            });
            return provider;
          },
        ),
        ChangeNotifierProvider(create: (_) => OrderProvider()),
        ChangeNotifierProvider(create: (_) => RideProvider()),
        ChangeNotifierProvider(create: (_) => WalletProvider()),
        ChangeNotifierProvider(create: (_) => RideNotificationProvider()),
        ChangeNotifierProvider(create: (_) => OrderNotificationProvider()),
        ChangeNotifierProvider(create: (_) => DeliveryNotificationProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => WishlistProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) => MaterialApp(
        key: ValueKey('theme-${themeProvider.accentTheme.name}'),
        title: 'China Shop Sourcing',
        debugShowCheckedModeBanner: false,
        navigatorKey: NavigationService.instance.navigatorKey,
        theme: AppTheme.light(seedColor: themeProvider.accentColor),
        themeMode: ThemeMode.light,
        home: const NotificationHandler(
          child: SplashScreen(nextScreen: AuthWrapper()),
        ),
        routes: {
          '/login': (context) {
            final args = ModalRoute.of(context)?.settings.arguments;
            return LoginScreen(
              initialMessage: args is String ? args : null,
            );
          },
          '/register': (context) => const RegisterScreen(),
          '/user-dashboard': (context) => const UserDashboard(),
          '/admin-dashboard': (context) => const AdminDashboard(),
          '/seller-dashboard': (context) => const SellerDashboard(),
          '/delivery-dashboard': (context) => const DeliveryDashboard(),
          '/standalone-cart': (context) => const StandaloneCartScreen(),
          '/driver-dashboard': (context) => const RideUnavailableScreen(),
        },
      ),
      ),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  int? _lastUserId;
  String? _lastUserPhone;
  String? _lastUserRole;
  int? _lastThemeUserId;
  bool _guestBrowsingReady = false;

  void _ensureGuestBrowsing(BuildContext context) {
    if (_guestBrowsingReady) return;
    _guestBrowsingReady = true;
    final products = context.read<ProductProvider>();
    final shops = context.read<ShopProvider>();
    products.listenToProducts();
    shops.listenToAllShops();
    unawaited(products.loadCategories());
  }

  void _resetSessionState(BuildContext context, {bool keepCart = false}) {
    NotificationService.instance.onRideRequestReceived = null;
    context.read<OrderProvider>().resetSession();
    context.read<ProductProvider>().resetSession();
    context.read<RideProvider>().resetSession();
    context.read<ShopProvider>().clear();
    context.read<WalletProvider>().resetSession();
    if (!keepCart) {
      context.read<CartProvider>().resetSession();
    }
    context.read<WishlistProvider>().clear();
  }

  void _startListeners(BuildContext context, AuthProvider auth) {
    final user = auth.user;
    final userId = user?.id;
    if (user == null || userId == null) return;

    final userPhone = user.phone?.trim();
    final role = user.role;
    final userIdChanged = userId != _lastUserId;
    final roleChanged = role != _lastUserRole;
    final phoneChanged = userPhone != _lastUserPhone;
    final identityChanged = userIdChanged || roleChanged || phoneChanged;

    if (userIdChanged || roleChanged) {
      final previousUserId = _lastUserId;
      if (userIdChanged &&
          !roleChanged &&
          previousUserId != null &&
          userId != null) {
        context.read<CartProvider>().migrateUserId(previousUserId, userId);
        _resetSessionState(context, keepCart: true);
      } else {
        _resetSessionState(context);
      }
      _guestBrowsingReady = false;
      _lastUserId = userId;
      _lastUserPhone = userPhone;
      _lastUserRole = role;
    } else if (phoneChanged) {
      _lastUserPhone = userPhone;
    }

    final orders = context.read<OrderProvider>();
    final products = context.read<ProductProvider>();
    final shops = context.read<ShopProvider>();

    Future.microtask(() async {
      await NotificationService.instance.onAuthenticated(
        localUserId: userId,
        role: role,
        firebaseUid: auth.firebaseUid,
      );
    });

    orders.syncAccountContext(
      userId: userId,
      role: role,
      phone: userPhone,
      sellerId: role == 'seller' ? userId : null,
    );

    if (!identityChanged) return;

    context.read<CartProvider>().loadCart(userId);

    // Products: sellers see only their shop's products; others see all
    if (user.role == 'seller') {
      Future.microtask(() async {
        await shops.loadShopForSeller(
          userId,
          email: user.email,
          name: user.name,
        );
        if (!mounted || auth.user?.id != userId) return;
        final shopId = shops.shopId;
        if (shopId != null) {
          products.listenToProducts(shopId: shopId);
        }
      });
    } else {
      products.listenToProducts();
      if (user.role == 'user' || user.role == 'admin') {
        shops.listenToAllShops();
      }
    }

    if (user.role == 'seller' ||
        user.role == 'delivery' ||
        user.role == 'user') {
      final wallet = context.read<WalletProvider>();
      wallet.initializeWallet(userId);
      wallet.listenToWallet(userId);
    }
  }

  void _stopListeners(BuildContext context) {
    if (_lastUserId == null) return;
    _resetSessionState(context);
    _guestBrowsingReady = false;
    _lastUserId = null;
    _lastUserPhone = null;
    _lastUserRole = null;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        if (!authProvider.sessionReady) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (!authProvider.isAuthenticated) {
          if (_lastUserId != null) {
            _stopListeners(context);
          }
          if (_lastThemeUserId != null) {
            _lastThemeUserId = null;
            context.read<ThemeProvider>().loadForUser(userId: null);
          }
          _ensureGuestBrowsing(context);
          return const UserDashboard();
        }

        _guestBrowsingReady = true;

        _startListeners(context, authProvider);
        final user = authProvider.user;
        final userId = user?.id;
        if (userId != null && userId != _lastThemeUserId) {
          _lastThemeUserId = userId;
          context.read<ThemeProvider>().loadForUser(
            userId: userId,
            email: user?.email,
            firebaseUid: authProvider.firebaseUid,
          );
        }
        context.read<WishlistProvider>().loadForUser(userId);

        switch (authProvider.user?.role) {
          case 'admin':
            return const AdminDashboard();
          case 'seller':
            return const SellerDashboard();
          case 'delivery':
            return const UserDashboard();
          case 'ride':
            return const RideUnavailableScreen();
          default:
            return const UserDashboard();
        }
      },
    );
  }
}