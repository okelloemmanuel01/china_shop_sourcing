import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;
    return Scaffold(
      appBar: AppBar(title: const Text('About China Shop Sourcing')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(44),
              child: Image.asset(
                'assets/images/logo.png',
                width: 88,
                height: 88,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 20),
            Text('China Shop',
                style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: c.textPrimary)),
            const SizedBox(height: 4),
            const Text('SOURCING',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 3,
                    color: Colors.black)),
            const SizedBox(height: 4),
            Text('Version 1.0.0', style: TextStyle(color: c.textSecondary)),
            const SizedBox(height: 24),
            Text(
              'China Shop Sourcing is your global procurement companion. '
              'Discover trusted sellers, source products, and track '
              'orders from checkout to delivery.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textSecondary, height: 1.5),
            ),
            const Spacer(),
            Text('© 2026 China Shop Sourcing. All rights reserved.',
                style: TextStyle(color: c.textSecondary, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
