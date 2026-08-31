import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shopping Cart'),
        backgroundColor: context.pikup.accent,
        foregroundColor: Colors.white,
      ),
      body: const Center(
        child: Text(
          'Your Shopping Cart',
          style: TextStyle(fontSize: 24),
        ),
      ),
    );
  }
}