import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/money.dart';
import '../providers/wallet_provider.dart';
import '../services/settings_service.dart';
import '../theme/pikup_colors.dart';
import '../utils/phone_launcher.dart';
import '../utils/referral_codes.dart';

/// Mobile-money withdrawal form backed by [WalletProvider] and IoTec disbursement.
class WithdrawalPanel extends StatefulWidget {
  final int userId;
  final String? defaultPhone;
  final double? minWithdrawalAmount;
  final String? earningsHint;
  /// When true, uses buyer minimum from app settings.
  final bool useBuyerMinimum;
  /// Sellers must confirm with a 1-minute email code before admin approval.
  final bool requireEmailCode;

  const WithdrawalPanel({
    super.key,
    required this.userId,
    this.defaultPhone,
    this.minWithdrawalAmount,
    this.earningsHint,
    this.useBuyerMinimum = false,
    this.requireEmailCode = false,
  });

  @override
  State<WithdrawalPanel> createState() => _WithdrawalPanelState();
}

class _WithdrawalPanelState extends State<WithdrawalPanel> {
  final _phoneController = TextEditingController();
  final _amountController = TextEditingController();
  final _codeController = TextEditingController();
  bool _withdrawing = false;
  String? _message;
  String? _codeEmail;
  int _secondsLeft = 0;
  Timer? _tick;
  double _minWithdrawal = ReferralCodes.defaultMinWithdrawal;

  @override
  void initState() {
    super.initState();
    if (widget.defaultPhone != null && widget.defaultPhone!.isNotEmpty) {
      _phoneController.text = widget.defaultPhone!;
    }
    _amountController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<WalletProvider>().loadWallet(widget.userId);
    });
    _loadMin();
  }

  Future<void> _loadMin() async {
    if (widget.minWithdrawalAmount != null) {
      if (mounted) {
        setState(() => _minWithdrawal = widget.minWithdrawalAmount!);
      }
      return;
    }
    final s = SettingsService.instance;
    final value = widget.useBuyerMinimum
        ? await s.minWithdrawalUser
        : await s.minWithdrawal;
    if (mounted) setState(() => _minWithdrawal = value);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _phoneController.dispose();
    _amountController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _startCountdown(int seconds) {
    _tick?.cancel();
    setState(() => _secondsLeft = seconds);
    _tick = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        timer.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft -= 1);
      }
    });
  }

  Future<void> _sendCode(WalletProvider wallet) async {
    final amount = double.tryParse(_amountController.text.trim());
    final phone = _phoneController.text.trim();
    if (amount == null || amount <= 0 || phone.isEmpty) {
      setState(() => _message = 'Enter a valid amount and mobile money number');
      return;
    }
    setState(() {
      _withdrawing = true;
      _message = null;
    });
    final result = await wallet.sendWithdrawalCode(amount: amount, phone: phone);
    if (!mounted) return;
    setState(() {
      _withdrawing = false;
      _message = result['success'] == true
          ? 'Code sent to ${result['email']}. It expires in 1 minute.'
          : result['message'] as String?;
      if (result['success'] == true) {
        _codeEmail = result['email'] as String?;
        _startCountdown((result['expiresInSeconds'] as int?) ?? 60);
      }
    });
  }

  Future<void> _submit(WalletProvider wallet) async {
    final amount = double.tryParse(_amountController.text.trim());
    final phone = _phoneController.text.trim();
    if (amount == null || amount <= 0 || phone.isEmpty) {
      setState(() => _message = 'Enter a valid amount and mobile money number');
      return;
    }
    if (widget.requireEmailCode) {
      final code = _codeController.text.trim();
      if (_secondsLeft <= 0) {
        setState(() =>
            _message = 'Request a verification code first. Codes expire after 1 minute.');
        return;
      }
      if (!RegExp(r'^\d{6}$').hasMatch(code)) {
        setState(() => _message = 'Enter the 6-digit code from your email.');
        return;
      }
    }

    setState(() {
      _withdrawing = true;
      _message = null;
    });

    final result = await wallet.requestWithdrawal(
      userId: widget.userId,
      amount: amount,
      phone: phone,
      minWithdrawal: _minWithdrawal,
      code: widget.requireEmailCode ? _codeController.text.trim() : null,
    );

    if (!mounted) return;
    setState(() {
      _withdrawing = false;
      _message = result['message'] as String?;
    });
    if (result['success'] == true) {
      _amountController.clear();
      _codeController.clear();
      _tick?.cancel();
      _secondsLeft = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<WalletProvider>(
      builder: (context, wallet, _) {
        if (wallet.isLoading && wallet.balance == 0) {
          return const Center(child: CircularProgressIndicator());
        }

        final requested = double.tryParse(_amountController.text.trim()) ?? 0;
        final fee = MoneyRules.withdrawalFee(requested);
        final net = MoneyRules.withdrawalNet(requested);
        final isSuccess = _message != null &&
            (_message!.toLowerCase().contains('success') ||
                _message!.toLowerCase().contains('initiated') ||
                _message!.toLowerCase().contains('approval'));

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [context.pikup.accent, context.pikup.accentLight],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Available Balance',
                      style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 6),
                  Text(
                    'UGX ${wallet.balance.toStringAsFixed(0)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _StatChip(
                        label: 'Earned',
                        value: wallet.totalEarned,
                      ),
                      const SizedBox(width: 16),
                      _StatChip(
                        label: 'Withdrawn',
                        value: wallet.totalWithdrawn,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text('Withdraw to Mobile Money',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(
              widget.requireEmailCode
                  ? 'Withdrawal fees: ${MoneyRules.feeSummary}. We email a 6-digit code that expires in 1 minute. After you confirm, an admin must approve the payout. Minimum: UGX ${_minWithdrawal.toStringAsFixed(0)}.'
                  : 'Withdrawal fees: ${MoneyRules.feeSummary}. Enter the amount you want to withdraw. An admin must approve the request before it is paid. Minimum: UGX ${_minWithdrawal.toStringAsFixed(0)}.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Mobile Money Number',
                hintText: 'e.g. 0772123456',
                prefixIcon:
                    Icon(Icons.phone, color: context.pikup.accent, size: 20),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      BorderSide(color: context.pikup.accent, width: 2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText:
                    'Amount (min UGX ${_minWithdrawal.toStringAsFixed(0)})',
                prefixText: 'UGX ',
                prefixIcon: Icon(Icons.account_balance_wallet,
                    color: context.pikup.accent, size: 20),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      BorderSide(color: context.pikup.accent, width: 2),
                ),
              ),
            ),
            if (requested > 0) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Fee: UGX ${fee.toStringAsFixed(0)}',
                      style: const TextStyle(fontSize: 14),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'You will receive: UGX ${net.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (widget.requireEmailCode) ...[
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(
                  counterText: '',
                  labelText: 'Email verification code',
                  hintText: _secondsLeft > 0
                      ? 'Expires in ${_secondsLeft}s${_codeEmail != null ? ' · $_codeEmail' : ''}'
                      : 'Send a code to your email',
                  prefixIcon:
                      Icon(Icons.email, color: context.pikup.accent, size: 20),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _withdrawing ? null : () => _sendCode(wallet),
                  child: Text(_secondsLeft > 0 ? 'Resend code' : 'Send code'),
                ),
              ),
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _withdrawing ? null : () => _submit(wallet),
                icon: _withdrawing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send),
                label: Text(widget.requireEmailCode
                    ? 'Confirm withdrawal'
                    : 'Request withdrawal'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.pikup.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isSuccess ? Colors.green.shade50 : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _message!,
                  style: TextStyle(
                    color: isSuccess ? Colors.green.shade800 : Colors.red.shade800,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
            if (wallet.withdrawals.isNotEmpty) ...[
              const SizedBox(height: 24),
              const Text('Recent Withdrawals',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...wallet.withdrawals.take(5).map(_withdrawalTile),
            ],
            if (wallet.transactions.isNotEmpty) ...[
              const SizedBox(height: 24),
              const Text('Recent Earnings',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                widget.earningsHint ??
                    'MoMo ride earnings are credited here. Cash rides show commission debits.',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
              const SizedBox(height: 8),
              ...wallet.transactions.take(8).map(_transactionTile),
            ],
          ],
        );
      },
    );
  }

  Widget _transactionTile(Map<String, dynamic> tx) {
    final amount = (tx['amount'] as num?)?.toDouble() ?? 0;
    final type = tx['type']?.toString() ?? '';
    final description = tx['description']?.toString() ?? '';
    final date = tx['created_at']?.toString().substring(0, 10) ?? '';
    final isCredit = amount >= 0;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: (isCredit ? Colors.green : Colors.orange)
            .withOpacity(0.12),
        child: Icon(
          isCredit ? Icons.add_circle_outline : Icons.remove_circle_outline,
          color: isCredit ? Colors.green : Colors.orange,
          size: 20,
        ),
      ),
      title: Text(
        '${isCredit ? '+' : ''}UGX ${amount.abs().toStringAsFixed(0)}',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: isCredit ? Colors.green.shade800 : Colors.orange.shade800,
        ),
      ),
      subtitle: Text(
        description.isNotEmpty ? description : type,
        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(date, style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
    );
  }

  Widget _withdrawalTile(Map<String, dynamic> w) {
    final status = w['status']?.toString() ?? 'pending';
    final amount = (w['amount'] as num?)?.toDouble() ?? 0;
    final net = (w['net_amount'] as num?)?.toDouble() ?? amount;
    final phone = w['phone']?.toString() ?? '';
    final date = w['created_at']?.toString().substring(0, 10) ?? '';

    Color statusColor;
    switch (status) {
      case 'completed':
        statusColor = Colors.green;
        break;
      case 'failed':
        statusColor = Colors.red;
        break;
      default:
        statusColor = context.pikup.accent;
    }

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: statusColor.withOpacity(0.12),
        child: Icon(Icons.payments_outlined, color: statusColor, size: 20),
      ),
      title: Text('UGX ${net.toStringAsFixed(0)} → ${PhoneLauncher.normalize(phone)}',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      subtitle: Text('$date · ${status.toUpperCase()}',
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final double value;

  const _StatChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
        Text('UGX ${value.toStringAsFixed(0)}',
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
