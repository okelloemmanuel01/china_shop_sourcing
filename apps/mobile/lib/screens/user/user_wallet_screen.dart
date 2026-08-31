import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../theme/pikup_colors.dart';
import '../../utils/referral_codes.dart';
import '../../widgets/withdrawal_panel.dart';

/// Customer wallet: referral code, bonus history, and withdrawals (min 15,000).
class UserWalletScreen extends StatefulWidget {
  const UserWalletScreen({super.key});

  @override
  State<UserWalletScreen> createState() => _UserWalletScreenState();
}

class _UserWalletScreenState extends State<UserWalletScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final user = auth.user;
      if (user?.id == null) return;
      await auth.ensureReferralCodeForCurrentUser();
      if (!mounted) return;
      final wallet = context.read<WalletProvider>();
      await wallet.initializeWallet(user!.id!);
      if (!mounted) return;
      wallet.listenToWallet(user.id!);
    });
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Referral code copied'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Wallet & Referrals'),
      ),
      body: Consumer2<AuthProvider, WalletProvider>(
        builder: (context, auth, wallet, _) {
          final user = auth.user;
          if (user == null) {
            return const Center(child: Text('Please sign in'));
          }

          final code = user.referralCode?.trim().isNotEmpty == true
              ? user.referralCode!
              : 'Generating…';
          final bonuses = wallet.referralBonuses;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: c.accent.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.card_giftcard, color: c.accent),
                        const SizedBox(width: 8),
                        const Text(
                          'Your referral code',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Share this code. When a friend registers with it, '
                      'you earn UGX ${ReferralCodes.bonusAmount.toStringAsFixed(0)}.',
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              code,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.5,
                                color: c.accent,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton.filled(
                          onPressed: code.startsWith('PIK')
                              ? () => _copyCode(code)
                              : null,
                          style: IconButton.styleFrom(
                            backgroundColor: c.accent,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.copy),
                          tooltip: 'Copy code',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              WithdrawalPanel(
                userId: user.id!,
                defaultPhone: user.phone,
                useBuyerMinimum: true,
                earningsHint:
                    'Referral bonuses and other credits appear here. '
                    'Minimum withdrawal uses the admin setting (default UGX 15,000).',
              ),
              if (bonuses.isNotEmpty) ...[
                const SizedBox(height: 24),
                const Text(
                  'Referral bonuses',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ...bonuses.map((tx) {
                  final amount = (tx['amount'] as num?)?.toDouble() ?? 0;
                  final desc = tx['description']?.toString() ?? 'Referral bonus';
                  final date = tx['created_at']?.toString() ?? '';
                  final dateLabel =
                      date.length >= 10 ? date.substring(0, 10) : date;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: Colors.green.withValues(alpha: 0.15),
                      child: const Icon(Icons.people_alt_outlined,
                          color: Colors.green),
                    ),
                    title: Text(desc),
                    subtitle: Text(dateLabel),
                    trailing: Text(
                      '+UGX ${amount.toStringAsFixed(0)}',
                      style: const TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  );
                }),
              ],
            ],
          );
        },
      ),
    );
  }
}
