import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';
import '../../widgets/themed_section_card.dart';
import '../../theme/pikup_colors.dart';
import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/user_preferences_service.dart';
import 'change_password_screen.dart';
import 'help_support_screen.dart';
import 'security_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  NotificationPreferences _notifications = const NotificationPreferences();
  String _language = 'English';
  String _currency = 'UGX';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final auth = context.read<AuthProvider>();
    final userId = auth.user?.id;
    final email = auth.user?.email;
    if (userId == null || email == null || email.isEmpty) {
      setState(() => _loading = false);
      return;
    }

    await UserPreferencesService.instance.syncFromCloud(
      userId: userId,
      email: email,
      firebaseUid: auth.firebaseUid,
    );

    final prefs = UserPreferencesService.instance;
    final notifications = await prefs.loadNotifications(userId);
    final language = await prefs.loadLanguage(userId);
    final currency = await prefs.loadCurrency(userId);
    if (mounted) {
      setState(() {
        _notifications = notifications;
        _language = language;
        _currency = currency;
        _loading = false;
      });
    }
  }

  ({int userId, String email, String? firebaseUid})? _prefsAuth() {
    final auth = context.read<AuthProvider>();
    final userId = auth.user?.id;
    final email = auth.user?.email;
    if (userId == null || email == null || email.isEmpty) return null;
    return (
      userId: userId,
      email: email,
      firebaseUid: auth.firebaseUid,
    );
  }

  Future<void> _saveNotifications(NotificationPreferences updated) async {
    final auth = _prefsAuth();
    if (auth == null) return;
    setState(() => _notifications = updated);
    await UserPreferencesService.instance.saveNotifications(
      auth.userId,
      updated,
      email: auth.email,
      firebaseUid: auth.firebaseUid,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Settings'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            _buildNotificationSettings(),
            const SizedBox(height: 20),
            _buildAppearanceSettings(),
            const SizedBox(height: 20),
            _buildLanguageSettings(),
            const SizedBox(height: 20),
            _buildPrivacySettings(),
            const SizedBox(height: 20),
            _buildSupportSettings(),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationSettings() {
    final c = context.pikup;
    return ThemedSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: c.accent.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.notifications_outlined,
                  color: c.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Notifications',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          
          _buildSwitchTile(
            title: 'Push Notifications',
            subtitle: 'Receive notifications on your device',
            value: _notifications.push,
            onChanged: (value) =>
                _saveNotifications(_notifications.copyWith(push: value)),
          ),
          _buildSwitchTile(
            title: 'Email Notifications',
            subtitle: 'Receive updates via email',
            value: _notifications.email,
            onChanged: (value) =>
                _saveNotifications(_notifications.copyWith(email: value)),
          ),
          _buildSwitchTile(
            title: 'SMS Notifications',
            subtitle: 'Receive SMS for important updates',
            value: _notifications.sms,
            onChanged: (value) =>
                _saveNotifications(_notifications.copyWith(sms: value)),
          ),
          _buildSwitchTile(
            title: 'Order Updates',
            subtitle: 'Get notified about order status',
            value: _notifications.orderUpdates,
            onChanged: (value) =>
                _saveNotifications(_notifications.copyWith(orderUpdates: value)),
          ),
          _buildSwitchTile(
            title: 'Promotional Offers',
            subtitle: 'Receive deals and discount notifications',
            value: _notifications.promotional,
            onChanged: (value) =>
                _saveNotifications(_notifications.copyWith(promotional: value)),
          ),
        ],
      ),
    );
  }

  Widget _buildAppearanceSettings() {
    final c = context.pikup;
    return ThemedSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: c.accent.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.palette_outlined,
                  color: c.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Appearance',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          const Text(
            'Theme',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            'China Shop Sourcing uses the brand red theme',
            style: TextStyle(color: c.textSecondary, fontSize: 14),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildColorOption(
                AccentTheme.black,
                ThemeProvider.colorForAccent(AccentTheme.black),
                true,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildColorOption(AccentTheme theme, Color color, bool isSelected) {
    return SizedBox(
      width: 56,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: context.pikup.textPrimary,
            width: 2,
          ),
        ),
        child: isSelected
            ? const Icon(Icons.check, color: Colors.white, size: 20)
            : null,
      ),
    );
  }

  Widget _buildLanguageSettings() {
    return ThemedSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.language_outlined,
                  color: Colors.blue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Language & Region',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          
          _buildSelectTile(
            title: 'Language',
            subtitle: 'Choose your preferred language',
            value: _language,
            options: ['English', 'Luganda', 'Swahili', 'French'],
            onChanged: (value) async {
              final auth = _prefsAuth();
              if (auth == null) return;
              setState(() => _language = value);
              await UserPreferencesService.instance.saveLanguage(
                auth.userId,
                value,
                email: auth.email,
                firebaseUid: auth.firebaseUid,
              );
            },
          ),
          const SizedBox(height: 16),
          _buildSelectTile(
            title: 'Currency',
            subtitle: 'Select your currency',
            value: _currency,
            options: ['UGX', 'USD', 'EUR', 'KES'],
            onChanged: (value) async {
              final auth = _prefsAuth();
              if (auth == null) return;
              setState(() => _currency = value);
              await UserPreferencesService.instance.saveCurrency(
                auth.userId,
                value,
                email: auth.email,
                firebaseUid: auth.firebaseUid,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacySettings() {
    return ThemedSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.security_outlined,
                  color: Colors.green,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Privacy & Security',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          
          _buildActionTile(
            icon: Icons.lock_outline,
            title: 'Change Password',
            subtitle: 'Update your account password',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
            ),
          ),
          _buildActionTile(
            icon: Icons.security_outlined,
            title: 'Security Settings',
            subtitle: 'Biometric login, privacy & terms',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SecurityScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSupportSettings() {
    return ThemedSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.help_outline,
                  color: Colors.red,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Support & Feedback',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          
          _buildActionTile(
            icon: Icons.help_center_outlined,
            title: 'Help Center',
            subtitle: 'Find answers to common questions',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
            ),
          ),
          _buildActionTile(
            icon: Icons.star_outline,
            title: 'Rate App',
            subtitle: 'Rate us on the app store',
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Thank you for using China Shop Sourcing!')),
              );
            },
          ),
          _buildActionTile(
            icon: Icons.info_outline,
            title: 'About',
            subtitle: 'App version and information',
            onTap: () {
              _showAboutDialog();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final c = context.pikup;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          CupertinoSwitch(
            value: value,
            onChanged: onChanged,
            activeColor: c.accent,
          ),
        ],
      ),
    );
  }

  Widget _buildSelectTile({
    required String title,
    required String subtitle,
    required String value,
    required List<String> options,
    required ValueChanged<String> onChanged,
  }) {
    final c = context.pikup;
    return GestureDetector(
      onTap: () {
        _showSelectionDialog(title, options, value, onChanged);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            Row(
              children: [
                Text(
                  value,
                  style: TextStyle(
                    color: c.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_ios,
                  size: 16,
                  color: c.iconMuted,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final c = context.pikup;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: c.accent.withOpacity(0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          color: c.accent,
          size: 20,
        ),
      ),
      title: Text(
        title,
        style: TextStyle(fontWeight: FontWeight.w600, color: c.textPrimary),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          color: c.textSecondary,
          fontSize: 14,
        ),
      ),
      trailing: Icon(
        Icons.arrow_forward_ios,
        size: 16,
        color: c.iconMuted,
      ),
      onTap: onTap,
    );
  }

  void _showSelectionDialog(
    String title,
    List<String> options,
    String currentValue,
    ValueChanged<String> onChanged,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Text('Select $title'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: options.map((option) {
            return RadioListTile<String>(
              title: Text(option),
              value: option,
              groupValue: currentValue,
              activeColor: context.pikup.accent,
              onChanged: (value) {
                if (value != null) {
                  onChanged(value);
                  Navigator.pop(context);
                }
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  void _showAboutDialog() {
    showAboutDialog(
      context: context,
      applicationName: 'China Shop Sourcing',
      applicationVersion: '1.0.0',
      applicationIcon: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: Image.asset(
          'assets/images/logo.png',
          width: 60,
          height: 60,
          fit: BoxFit.cover,
        ),
      ),
      children: [
        const Text(
          'China Shop Sourcing is your one-stop solution for global procurement. '
          'Connect with sellers, discover great products, and enjoy reliable delivery.',
        ),
      ],
    );
  }


}