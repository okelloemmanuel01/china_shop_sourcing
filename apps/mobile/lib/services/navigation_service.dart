import 'package:flutter/material.dart';

class NavigationService {
  static final NavigationService _instance = NavigationService._internal();
  factory NavigationService() => _instance;
  NavigationService._internal();

  static NavigationService get instance => _instance;

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  
  // Callback to switch to cart tab
  VoidCallback? switchToCartTab;
  VoidCallback? switchToOrdersTab;

  BuildContext? get context => navigatorKey.currentContext;

  void navigateToCartTab() {
    if (switchToCartTab != null) {
      // Pop back to the dashboard first, then switch tab
      final nav = navigatorKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.popUntil((route) => route.isFirst);
      }
      switchToCartTab!();
    } else {
      navigateToStandaloneCart();
    }
  }

  void navigateToOrdersTab() {
    if (switchToOrdersTab != null) {
      final nav = navigatorKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.popUntil((route) => route.isFirst);
      }
      switchToOrdersTab!();
    }
  }

  void navigateToStandaloneCart() {
    if (context != null) {
      Navigator.pushNamed(context!, '/standalone-cart');
    }
  }

  void showCartSnackBar(String productName) {
    if (context != null) {
      ScaffoldMessenger.of(context!).showSnackBar(
        SnackBar(
          content: Text('$productName added to cart!'),
          backgroundColor: Colors.green,
          action: SnackBarAction(
            label: 'View Cart',
            textColor: Colors.white,
            onPressed: () {
              navigateToCartTab();
            },
          ),
        ),
      );
    }
  }
}