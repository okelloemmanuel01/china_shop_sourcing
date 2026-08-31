import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/user_preferences_service.dart';
import 'change_password_screen.dart';
import 'help_support_screen.dart';

class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  bool _biometric = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    final userId = auth.user?.id;
    final email = auth.user?.email;
    if (userId == null || email == null || email.isEmpty) return;
    await UserPreferencesService.instance.syncFromCloud(
      userId: userId,
      email: email,
      firebaseUid: auth.firebaseUid,
    );
    final enabled =
        await UserPreferencesService.instance.loadBiometricEnabled(userId);
    if (mounted) setState(() { _biometric = enabled; _loading = false; });
  }

  Future<void> _toggleBiometric(bool value) async {
    final auth = context.read<AuthProvider>();
    final userId = auth.user?.id;
    final email = auth.user?.email;
    if (userId == null || email == null || email.isEmpty) return;
    await UserPreferencesService.instance.saveBiometricEnabled(
      userId,
      value,
      email: email,
      firebaseUid: auth.firebaseUid,
    );
    if (mounted) setState(() => _biometric = value);
  }

  void _showPolicy(String title, String body) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Security')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Change Password'),
            subtitle: const Text('Update your account password'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
            ),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.fingerprint),
            title: const Text('Biometric Login'),
            subtitle: const Text('Use fingerprint or face ID when available'),
            value: _biometric,
            onChanged: _toggleBiometric,
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy Policy'),
            onTap: () => _showPolicy(
              'Privacy Policy',
              'China Shop Sourcing collects only the information needed to deliver orders: '
              'your name, email, phone, delivery addresses, and order history. '
              'We do not sell your personal data. Location is used only during active '
              'delivery.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Terms of Service'),
            onTap: () => _showPolicy(
              'Terms of Service',
              'By using China Shop Sourcing you agree to place orders responsibly, '
              'pay agreed product prices, and treat sellers and '
              'delivery partners respectfully. China Shop Sourcing may suspend accounts that violate '
              'these terms.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('Help & Support'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
            ),
          ),
        ],
      ),
    );
  }
}
