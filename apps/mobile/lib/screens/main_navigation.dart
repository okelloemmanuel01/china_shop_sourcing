import 'package:flutter/material.dart';
import '../widgets/bottom_nav_bar.dart';
import '../services/navigation_service.dart';
import 'home/home_screen.dart';
import 'categories/categories_screen.dart';
import 'cart/cart_screen.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const HomeScreen(),
    const CategoriesScreen(),
    CartScreen(),
    const Placeholder(), // Wishlist
    const Placeholder(), // Account
  ];

  @override
  void initState() {
    super.initState();
    // Register the callback to switch to cart tab
    NavigationService.instance.switchToCartTab = () {
      setState(() => _currentIndex = 2);
    };
  }

  @override
  void dispose() {
    // Clear the callback when disposing
    NavigationService.instance.switchToCartTab = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_currentIndex],
      bottomNavigationBar: BottomNavBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
      ),
    );
  }
}