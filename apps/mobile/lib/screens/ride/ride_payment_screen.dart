import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';
import 'package:provider/provider.dart';
import '../../providers/ride_provider.dart';
import '../../services/iotec_service.dart';

class RidePaymentScreen extends StatefulWidget {
  const RidePaymentScreen({super.key});

  @override
  State<RidePaymentScreen> createState() => _RidePaymentScreenState();
}

class _RidePaymentScreenState extends State<RidePaymentScreen> {
  String _selectedMethod = 'cash';
  bool _isProcessing = false;
  String? _message;

  Future<void> _payWithCash() async {
    final rideProvider = Provider.of<RideProvider>(context, listen: false);
    final ride = rideProvider.currentRide;
    if (ride == null) return;

    setState(() => _isProcessing = true);
    await rideProvider.markPaid(ride.id!, 'cash');
    setState(() {
      _isProcessing = false;
      _message = 'Cash payment confirmed. Thank you!';
    });
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) {
      rideProvider.clearCurrentRide();
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  Future<void> _payWithMobileMoney(String phone) async {
    if (phone.isEmpty) {
      setState(() => _message = 'Please enter your phone number');
      return;
    }

    final rideProvider = Provider.of<RideProvider>(context, listen: false);
    final ride = rideProvider.currentRide;
    if (ride == null) return;

    setState(() {
      _isProcessing = true;
      _message = 'Initiating payment...';
    });

    final iotec = IoTecService();
    final result = await iotec.initiatePaymentCollection(
      phoneNumber: phone,
      amount: ride.fare,
      reference: 'RIDE-${ride.id}',
      customerName: ride.clientName ?? 'Client',
    );

    if (result == null || result['success'] != true) {
      setState(() {
        _isProcessing = false;
        _message = result?['message'] ?? 'Payment failed. Try again.';
      });
      return;
    }

    final txId = result['id']?.toString();
    if (txId == null || txId.isEmpty) {
      setState(() {
        _isProcessing = false;
        _message = 'Payment request sent but no transaction ID returned.';
      });
      return;
    }

    setState(() {
      _message = 'Waiting for you to enter your MoMo PIN on your phone...';
    });

    final paid = await iotec.waitForCollectionSuccess(
      txId,
      shouldCancel: () => !mounted,
    );

    if (!mounted) return;

    if (paid) {
      await rideProvider.markPaid(ride.id!, 'mobile_money');
      setState(() {
        _isProcessing = false;
        _message = 'Payment successful! Thank you.';
      });
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) {
        rideProvider.clearCurrentRide();
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } else {
      setState(() {
        _isProcessing = false;
        _message =
            'Payment not completed. Approve the prompt on your phone and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = Provider.of<RideProvider>(context).currentRide;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pay for Ride'),
        backgroundColor: context.pikup.accent,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Fare summary
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.pikup.accent.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: context.pikup.accent.withOpacity(0.3)),
              ),
              child: Column(
                children: [
                  const Text('Total Fare',
                      style: TextStyle(color: Colors.grey, fontSize: 14)),
                  const SizedBox(height: 4),
                  Text(
                    'UGX ${ride?.fare.toStringAsFixed(0) ?? '0'}',
                    style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: context.pikup.accent),
                  ),
                  if (ride != null)
                    Text('${ride.distanceKm.toStringAsFixed(1)} km trip',
                        style: const TextStyle(color: Colors.grey)),
                ],
              ),
            ),
            const SizedBox(height: 24),

            const Text('Choose Payment Method',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),

            // Cash option
            _PaymentOption(
              icon: Icons.money,
              title: 'Cash',
              subtitle: 'Pay the driver directly',
              selected: _selectedMethod == 'cash',
              onTap: () => setState(() => _selectedMethod = 'cash'),
            ),
            const SizedBox(height: 8),

            // Mobile money option
            _PaymentOption(
              icon: Icons.phone_android,
              title: 'Mobile Money',
              subtitle: 'MTN / Airtel Money',
              selected: _selectedMethod == 'mobile_money',
              onTap: () => setState(() => _selectedMethod = 'mobile_money'),
            ),

            // Phone input for mobile money
            if (_selectedMethod == 'mobile_money') ...[
              const SizedBox(height: 16),
              _MobileMoneyForm(
                isProcessing: _isProcessing,
                onPay: _payWithMobileMoney,
              ),
            ],

            if (_message != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(_message!,
                    style: const TextStyle(color: Colors.blue)),
              ),
            ],

            const Spacer(),

            if (_selectedMethod == 'cash')
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isProcessing ? null : _payWithCash,
                  icon: _isProcessing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check_circle),
                  label: const Text('Confirm Cash Payment',
                      style: TextStyle(fontSize: 16)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.pikup.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PaymentOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _PaymentOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? context.pikup.accent.withOpacity(0.08) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? context.pikup.accent : Colors.grey.shade300,
              width: selected ? 2 : 1),
        ),
        child: Row(
          children: [
            Icon(icon,
                color: selected ? context.pikup.accent : Colors.grey, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: selected ? context.pikup.accent : Colors.black)),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 12, color: Colors.grey.shade600)),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle, color: context.pikup.accent),
          ],
        ),
      ),
    );
  }
}

class _MobileMoneyForm extends StatefulWidget {
  final bool isProcessing;
  final Function(String phone) onPay;

  const _MobileMoneyForm(
      {required this.isProcessing, required this.onPay});

  @override
  State<_MobileMoneyForm> createState() => _MobileMoneyFormState();
}

class _MobileMoneyFormState extends State<_MobileMoneyForm> {
  final _phoneController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: 'Phone Number',
            hintText: '07XXXXXXXX',
            prefixIcon: Icon(Icons.phone),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: widget.isProcessing
                ? null
                : () => widget.onPay(_phoneController.text.trim()),
            icon: widget.isProcessing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send),
            label: const Text('Pay via Mobile Money',
                style: TextStyle(fontSize: 16)),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.pikup.accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
      ],
    );
  }
}
