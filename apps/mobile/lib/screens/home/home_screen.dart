import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('China Shop Sourcing'),
        backgroundColor: context.pikup.accent,
        foregroundColor: Colors.white,
      ),
      body: const Center(
        child: Text(
          'China Shop Sourcing Home',
          style: TextStyle(fontSize: 24),
        ),
      ),
    );
  }
}