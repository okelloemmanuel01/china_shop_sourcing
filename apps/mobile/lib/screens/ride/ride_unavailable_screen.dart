import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../theme/pikup_colors.dart';

/// Shown when a legacy driver (`ride`) account signs in — rides are discontinued.
class RideUnavailableScreen extends StatelessWidget {
  const RideUnavailableScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.motorcycle_outlined, size: 72, color: c.textSecondary),
              const SizedBox(height: 20),
              Text(
                'Rides unavailable',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: c.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                'Driver and ride features have been removed from China Shop Sourcing. '
                'Please sign out and use a customer or seller account.',
                style: TextStyle(color: c.textSecondary, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () =>
                      context.read<AuthProvider>().logout(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.accent,
                    foregroundColor: c.onAccent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('Sign out'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
