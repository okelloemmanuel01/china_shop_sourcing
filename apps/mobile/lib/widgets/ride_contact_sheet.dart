import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/pikup_colors.dart';
import '../utils/phone_launcher.dart';

/// Contact sheet + in-app call UI that opens the native phone dialer.
class RideContactSheet extends StatelessWidget {
  final String name;
  final String phone;
  final String roleLabel;
  final IconData roleIcon;

  const RideContactSheet({
    super.key,
    required this.name,
    required this.phone,
    this.roleLabel = 'Contact',
    this.roleIcon = Icons.person,
  });

  static Future<void> show(
    BuildContext context, {
    required String name,
    required String phone,
    String roleLabel = 'Contact',
    IconData roleIcon = Icons.person,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => RideContactSheet(
        name: name,
        phone: phone,
        roleLabel: roleLabel,
        roleIcon: roleIcon,
      ),
    );
  }

  Future<void> _dialPhone(BuildContext context) async {
    final ok = await PhoneLauncher.dial(phone);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not open dialer. Number: ${PhoneLauncher.normalize(phone)}',
          ),
        ),
      );
    }
  }

  void _startInAppCall(BuildContext context) {
    Navigator.pop(context);
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => RideInAppCallScreen(
          name: name,
          phone: phone,
          roleLabel: roleLabel,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;
    final bottom = MediaQuery.of(context).padding.bottom;
    final displayPhone = PhoneLauncher.normalize(phone);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(24),
        border: context.isDarkMode
            ? Border.all(color: c.cardBorder)
            : null,
        boxShadow: context.isDarkMode
            ? null
            : const [BoxShadow(blurRadius: 24, color: Colors.black26)],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.iconMuted.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            CircleAvatar(
              radius: 36,
              backgroundColor: c.accent.withValues(alpha: 0.15),
              child: Icon(roleIcon, color: c.accent, size: 32),
            ),
            const SizedBox(height: 12),
            Text(
              name,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(roleLabel, style: TextStyle(color: c.textSecondary, fontSize: 13)),
            const SizedBox(height: 6),
            Text(
              displayPhone,
              style: TextStyle(
                color: c.accent,
                fontWeight: FontWeight.w600,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: () => _startInAppCall(context),
                icon: const Icon(Icons.call),
                label: const Text('Call Now'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green.shade600,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: () async {
                  Navigator.pop(context);
                  await _dialPhone(context);
                },
                icon: const Icon(Icons.phone_outlined),
                label: const Text('Open Phone Dialer'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.accent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: displayPhone));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Phone number copied')),
                );
              },
              icon: Icon(Icons.copy, size: 18, color: c.textSecondary),
              label: Text('Copy number', style: TextStyle(color: c.textSecondary)),
            ),
          ],
        ),
      ),
    );
  }
}

class RideInAppCallScreen extends StatefulWidget {
  final String name;
  final String phone;
  final String roleLabel;

  const RideInAppCallScreen({
    super.key,
    required this.name,
    required this.phone,
    required this.roleLabel,
  });

  @override
  State<RideInAppCallScreen> createState() => _RideInAppCallScreenState();
}

class _RideInAppCallScreenState extends State<RideInAppCallScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  Timer? _timer;
  int _seconds = 0;
  bool _connected = false;
  bool _dialed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _placeCall();
  }

  Future<void> _placeCall() async {
    final ok = await PhoneLauncher.dial(widget.phone);
    if (!mounted) return;
    setState(() {
      _dialed = ok;
      _connected = ok;
      _error = ok ? null : 'Could not open the phone dialer on this device.';
    });
    if (ok) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _seconds++);
      });
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _timer?.cancel();
    super.dispose();
  }

  String get _durationLabel {
    final m = (_seconds ~/ 60).toString().padLeft(2, '0');
    final s = (_seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;
    final displayPhone = PhoneLauncher.normalize(widget.phone);

    return Scaffold(
      backgroundColor: context.isDarkMode
          ? PikUpPalette.black
          : const Color(0xFF994D00),
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white),
              ),
            ),
            const Spacer(),
            ScaleTransition(
              scale: Tween<double>(begin: 0.92, end: 1.08).animate(
                CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
              ),
              child: CircleAvatar(
                radius: 56,
                backgroundColor: c.accent.withValues(alpha: 0.25),
                child: Text(
                  widget.name.isNotEmpty
                      ? widget.name[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 40,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              widget.name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              displayPhone,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.8)),
            ),
            const SizedBox(height: 12),
            Text(
              _error ??
                  (_connected ? _durationLabel : 'Opening phone dialer...'),
              style: TextStyle(
                color: _error != null ? Colors.orangeAccent : Colors.white70,
                fontSize: 16,
              ),
              textAlign: TextAlign.center,
            ),
            if (!_dialed) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _placeCall,
                icon: const Icon(Icons.call),
                label: const Text('Tap to Call'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green.shade600,
                ),
              ),
            ],
            const Spacer(),
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.call_end, color: Colors.white, size: 32),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

Future<void> openExternalNavigation({
  required double lat,
  required double lng,
  String? label,
}) async {
  final dest = '$lat,$lng';
  final url = Uri.parse(
    'https://www.google.com/maps/dir/?api=1&destination=$dest&travelmode=driving',
  );
  if (await canLaunchUrl(url)) {
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }
}

String formatRideDistance(double km) {
  if (km < 0.15) return 'At location';
  if (km < 1) return '${(km * 1000).round()} m away';
  return '${km.toStringAsFixed(1)} km away';
}
