import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../services/iotec_service.dart';
import '../../providers/order_provider.dart';
import '../../theme/pikup_colors.dart';

class CollectPaymentScreen extends StatefulWidget {
  final int orderId;
  final double amount;
  final String customerName;
  final String? customerPhone;
  final bool isPackageCollection;

  const CollectPaymentScreen({
    super.key,
    required this.orderId,
    required this.amount,
    required this.customerName,
    this.customerPhone,
    this.isPackageCollection = false,
  });

  @override
  State<CollectPaymentScreen> createState() => _CollectPaymentScreenState();
}

class _CollectPaymentScreenState extends State<CollectPaymentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _iotecService = IoTecService();
  
  bool _isProcessing = false;
  String? _transactionId;
  String _status = 'idle'; // idle, pending, success, failed

  @override
  void initState() {
    super.initState();
    if (widget.customerPhone != null) {
      _phoneController.text = widget.customerPhone!;
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _initiateCollection() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isProcessing = true;
      _status = 'pending';
    });

    try {
      final result = await _iotecService.initiatePaymentCollection(
        phoneNumber: _phoneController.text.trim(),
        amount: widget.amount,
        reference: 'ORDER-${widget.orderId}',
        customerName: widget.customerName,
      );

      if (result != null && result['success'] == true) {
        final txId = result['id']?.toString();
        if (txId == null || txId.isEmpty) {
          setState(() => _status = 'failed');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Payment request sent but no transaction ID returned'),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }

        setState(() {
          _transactionId = txId;
          _status = 'pending';
        });

        final paid = await _iotecService.waitForCollectionSuccess(
          txId,
          shouldCancel: () => !mounted,
        );

        if (!mounted) return;

        if (paid) {
          setState(() => _status = 'success');
          final orderProvider =
              Provider.of<OrderProvider>(context, listen: false);
          await orderProvider.updatePaymentStatus(widget.orderId, 'paid');
        } else {
          setState(() => _status = 'failed');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Payment not completed. Customer must approve on their phone.',
                ),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      } else {
        setState(() {
          _status = 'failed';
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result?['message'] ?? 'Payment collection failed'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      setState(() {
        _status = 'failed';
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isSmallScreen = size.width < 360;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text(widget.isPackageCollection ? 'Collect Package Amount' : 'Collect Payment'),
        backgroundColor: context.pikup.accent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(isSmallScreen ? 16 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Order Info Card
              Container(
                padding: EdgeInsets.all(isSmallScreen ? 16 : 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.1),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: context.pikup.accent.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            widget.isPackageCollection ? Icons.local_shipping : Icons.receipt_long,
                            color: context.pikup.accent,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Order #${widget.orderId}',
                                style: TextStyle(
                                  fontSize: isSmallScreen ? 16 : 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                widget.customerName,
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontSize: isSmallScreen ? 13 : 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          widget.isPackageCollection ? 'Package Amount:' : 'Amount to Collect:',
                          style: TextStyle(
                            fontSize: isSmallScreen ? 14 : 16,
                            color: Colors.grey[700],
                          ),
                        ),
                        Text(
                          'UGX ${widget.amount.toStringAsFixed(0)}',
                          style: TextStyle(
                            fontSize: isSmallScreen ? 18 : 22,
                            fontWeight: FontWeight.bold,
                            color: widget.isPackageCollection ? Colors.blue : Colors.green,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              SizedBox(height: isSmallScreen ? 20 : 24),

              // Status Display
              if (_status != 'idle') ...[
                _buildStatusCard(isSmallScreen),
                SizedBox(height: isSmallScreen ? 20 : 24),
              ],

              // Payment Form
              if (_status == 'idle' || _status == 'failed') ...[
                Container(
                  padding: EdgeInsets.all(isSmallScreen ? 16 : 20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.1),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Customer Phone Number',
                          style: TextStyle(
                            fontSize: isSmallScreen ? 14 : 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: InputDecoration(
                            hintText: '0700000000',
                            prefixIcon: Icon(Icons.phone, color: context.pikup.accent),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: Colors.grey[300]!),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: context.pikup.accent, width: 2),
                            ),
                            filled: true,
                            fillColor: Colors.grey[50],
                          ),
                          validator: (v) {
                            if (v == null || v.isEmpty) {
                              return 'Phone number required';
                            }
                            if (v.length != 10 || !v.startsWith('0')) {
                              return 'Enter valid 10-digit number (e.g., 0700000000)';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),

                SizedBox(height: isSmallScreen ? 20 : 24),

                // Collect Button
                SizedBox(
                  height: isSmallScreen ? 50 : 56,
                  child: ElevatedButton(
                    onPressed: _isProcessing ? null : _initiateCollection,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.pikup.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                    ),
                    child: _isProcessing
                        ? const SizedBox(
                            height: 24,
                            width: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(widget.isPackageCollection ? Icons.local_shipping : Icons.payment),
                              const SizedBox(width: 8),
                              Text(
                                widget.isPackageCollection ? 'Collect Package Amount' : 'Request Payment',
                                style: TextStyle(
                                  fontSize: isSmallScreen ? 16 : 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],

              // Success Actions
              if (_status == 'success') ...[
                SizedBox(
                  height: isSmallScreen ? 50 : 56,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.check_circle),
                        const SizedBox(width: 8),
                        Text(
                          'Complete Delivery',
                          style: TextStyle(
                            fontSize: isSmallScreen ? 16 : 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              SizedBox(height: isSmallScreen ? 16 : 20),

              // Instructions
              Container(
                padding: EdgeInsets.all(isSmallScreen ? 12 : 16),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber.withOpacity(0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lightbulb_outline, size: 18, color: Colors.amber[800]),
                        const SizedBox(width: 8),
                        Text(
                          'How it works',
                          style: TextStyle(
                            fontSize: isSmallScreen ? 13 : 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.amber[900],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _instructionStep('1', 'Enter customer\'s phone number', isSmallScreen),
                    _instructionStep('2', 'Tap "Request Payment"', isSmallScreen),
                    _instructionStep('3', 'Customer receives mobile money prompt', isSmallScreen),
                    _instructionStep('4', 'Customer approves payment on their phone', isSmallScreen),
                    _instructionStep('5', 'Wait for confirmation', isSmallScreen),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusCard(bool isSmallScreen) {
    IconData icon;
    Color color;
    String title;
    String message;

    switch (_status) {
      case 'pending':
        icon = Icons.hourglass_empty;
        color = context.pikup.accent;
        title = 'Payment Request Sent';
        message = 'Waiting for customer to approve payment on their phone...';
        break;
      case 'success':
        icon = Icons.check_circle;
        color = Colors.green;
        title = 'Payment Collected!';
        message = 'Payment of UGX ${widget.amount.toStringAsFixed(0)} collected successfully.';
        break;
      case 'failed':
        icon = Icons.error;
        color = Colors.red;
        title = 'Payment Failed';
        message = 'Customer declined or payment timed out. Try again.';
        break;
      default:
        return const SizedBox.shrink();
    }

    return Container(
      padding: EdgeInsets.all(isSmallScreen ? 16 : 20),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, size: isSmallScreen ? 48 : 60, color: color),
          SizedBox(height: isSmallScreen ? 12 : 16),
          Text(
            title,
            style: TextStyle(
              fontSize: isSmallScreen ? 18 : 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: TextStyle(
              fontSize: isSmallScreen ? 13 : 14,
              color: Colors.grey[700],
            ),
            textAlign: TextAlign.center,
          ),
          if (_transactionId != null) ...[
            const SizedBox(height: 12),
            Text(
              'Transaction ID: $_transactionId',
              style: TextStyle(
                fontSize: isSmallScreen ? 11 : 12,
                color: Colors.grey[600],
                fontFamily: 'monospace',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _instructionStep(String number, String text, bool isSmallScreen) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: Colors.amber[700],
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: isSmallScreen ? 12 : 13,
                color: Colors.grey[800],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
