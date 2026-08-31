import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Categories'),
        backgroundColor: context.pikup.accent,
        foregroundColor: Colors.white,
      ),
      body: const Center(
        child: Text(
          'Product Categories',
          style: TextStyle(fontSize: 24),
        ),
      ),
    );
  }
}