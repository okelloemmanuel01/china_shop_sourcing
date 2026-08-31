import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../theme/pikup_colors.dart';

class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  final _feedbackController = TextEditingController();

  static const _faqs = [
    (
      'How do I place an order?',
      'Browse products, add items to your cart, then go to checkout and confirm your delivery address.',
    ),
    (
      'How does delivery work?',
      'After checkout, a delivery partner picks up your order from the seller and brings it to your address.',
    ),
    (
      'What payment methods are supported?',
      'You can pay with mobile money (MTN MoMo / Airtel Money).',
    ),
    (
      'How do I request a ride?',
      'Open Get Ride from the home screen, set pickup and destination, then wait for a driver to accept.',
    ),
    (
      'Can I cancel my order?',
      'Yes — pending or confirmed orders can be cancelled from your order history before delivery starts.',
    ),
  ];

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  Future<void> _launch(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _sendFeedback() {
    final text = _feedbackController.text.trim();
    if (text.isEmpty) return;
    _feedbackController.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Thank you for your feedback!'),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Frequently Asked Questions',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: c.textPrimary)),
          const SizedBox(height: 12),
          ..._faqs.map(
            (faq) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ExpansionTile(
                title: Text(faq.$1,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text(faq.$2, style: TextStyle(color: c.textSecondary)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('Contact Support',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: c.textPrimary)),
          const SizedBox(height: 12),
          ListTile(
            leading: Icon(Icons.email_outlined, color: c.accent),
            title: const Text('Email'),
            subtitle: const Text('support@pikup.app'),
            onTap: () => _launch('mailto:support@pikup.app'),
          ),
          ListTile(
            leading: Icon(Icons.phone_outlined, color: c.accent),
            title: const Text('Phone'),
            subtitle: const Text('+256 700 000 000'),
            onTap: () => _launch('tel:+256700000000'),
          ),
          const SizedBox(height: 20),
          Text('Send Feedback',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: c.textPrimary)),
          const SizedBox(height: 12),
          TextField(
            controller: _feedbackController,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: 'Tell us what you think or report an issue...',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _sendFeedback,
              child: const Text('Submit Feedback'),
            ),
          ),
        ],
      ),
    );
  }
}
