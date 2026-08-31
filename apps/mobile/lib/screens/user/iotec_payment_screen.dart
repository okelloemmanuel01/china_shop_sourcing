import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';
import 'package:provider/provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/order_provider.dart';
import '../../providers/shop_provider.dart';
import '../../services/iotec_pay_service.dart';
import '../../config/iotec_pay_config.dart';
import '../../services/pikup_api_service.dart';
import '../../services/navigation_service.dart';
import '../../utils/phone_launcher.dart';

class IoTecPaymentScreen extends StatefulWidget {
  final Map<String, dynamic> deliveryAddress;
  final double totalAmount;
  final String paymentMethod;
  final String orderTrackingId;
  final String paymentKind;
  final VoidCallback? onPaymentSuccess;

  const IoTecPaymentScreen({
    super.key,
    required this.deliveryAddress,
    required this.totalAmount,
    required this.paymentMethod,
    required this.orderTrackingId,
    this.paymentKind = 'product',
    this.onPaymentSuccess,
  });

  @override
  State<IoTecPaymentScreen> createState() => _IoTecPaymentScreenState();
}

class _IoTecPaymentScreenState extends State<IoTecPaymentScreen> {
  bool _isLoading = false;
  bool _isAutoVerifying = false;
  final _iotecPayService = IoTecPayService();
  String? _transactionId;
  String? _transactionStatus;
  final _phoneController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (IoTecPayConfig.useSandbox) {
      _phoneController.text = IoTecPayConfig.testPhone;
    } else {
      _phoneController.text = authProvider.user?.phone ?? '';
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _initiatePayment() async {
    if (_phoneController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter phone number'), backgroundColor: Colors.red),
      );
      return;
    }

    // Prefer the shared API so live keys stay on the server, not in the APK.
    final hasDeviceKeys = IoTecPayConfig.validateConfig() == null;
    final api = PikUpApiService.instance;
    if (api.isConfigured) {
      await _initiatePaymentViaApi();
      return;
    }
    if (hasDeviceKeys) {
      await _initiatePaymentDirect();
      return;
    }

    _showIoTecErrorDialog(
      'IoTec Pay is not configured. Rebuild with live keys or set PIKUP_API_URL.',
    );
  }

  Future<void> _initiatePaymentDirect() async {
    final configError = IoTecPayConfig.validateConfig();
    if (configError != null) {
      _showIoTecErrorDialog(configError);
      return;
    }

    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;
      final phone = _phoneController.text.trim();

      final response = await _iotecPayService.initiateCollection(
        orderId: widget.orderTrackingId,
        amount: widget.totalAmount,
        customerPhone: phone,
        customerName: user?.name ?? 'Customer',
      );

      if (response != null) {
        final txId = response['id']?.toString();
        setState(() {
          _transactionId = txId;
          _transactionStatus = response['status']?.toString();
        });

        if (mounted) {
          final payer = PhoneLauncher.normalizeForMobileMoney(
            phone,
            sandboxTestPhone:
                IoTecPayConfig.useSandbox ? IoTecPayConfig.testPhone : null,
          );
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                IoTecPayConfig.useSandbox
                    ? 'Sandbox request sent to $payer (no real MoMo PIN on a live phone).'
                    : 'MoMo prompt sent to $payer. Enter your PIN — your order will be placed automatically.',
              ),
              backgroundColor: Colors.green,
            ),
          );
        }

        if (txId != null && txId.isNotEmpty) {
          _startAutoVerification(txId);
        }
      } else {
        _showIoTecErrorDialog('No response from IoTec Pay.');
      }
    } catch (e) {
      _showIoTecErrorDialog(_friendlyError(e));
    } finally {
      if (mounted && _transactionId == null) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _initiatePaymentViaApi() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;
      final phone = PhoneLauncher.normalizeForMobileMoney(
        _phoneController.text.trim(),
        sandboxTestPhone:
            IoTecPayConfig.useSandbox ? IoTecPayConfig.testPhone : null,
      );
      final result = await PikUpApiService.instance.startIotecPayment(
        orderTrackingId: widget.orderTrackingId,
        amount: widget.totalAmount,
        customerPhone: phone,
        customerName: user?.name ?? 'Customer',
        paymentKind: widget.paymentKind,
      );

      final trackingId =
          result['trackingId']?.toString() ?? widget.orderTrackingId;
      final isMock = result['mock'] == true;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isMock
                  ? 'API mock payment (no MoMo prompt). Waiting for auto-complete…'
                  : 'MoMo prompt sent to $phone. Enter your PIN on the phone.',
            ),
            backgroundColor: isMock ? Colors.orange : Colors.green,
          ),
        );
      }

      _startApiVerification(trackingId);
    } catch (e) {
      _showIoTecErrorDialog(_friendlyError(e));
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _startApiVerification(String trackingId) async {
    if (_isAutoVerifying) return;
    _isAutoVerifying = true;

    if (mounted) {
      setState(() {
        _isLoading = true;
        _transactionStatus = 'Pending';
      });
    }

    try {
      final paid = await PikUpApiService.instance.waitForIotecPayment(
        trackingId,
        shouldCancel: () => !mounted,
      );

      if (!mounted) return;

      if (paid) {
        setState(() => _transactionStatus = 'Success');
        await _onVerifiedPayment();
      } else if (mounted) {
        setState(() {
          _transactionStatus = 'Pending';
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Still waiting for payment. Enter your MoMo PIN or tap Verify when done.',
            ),
            backgroundColor: context.pikup.accent,
          ),
        );
      }
    } finally {
      _isAutoVerifying = false;
      if (mounted && _transactionStatus != 'Success') {
        setState(() => _isLoading = false);
      }
    }
  }

  String _friendlyError(Object e) {
    final raw = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
    if (raw.contains('invalid_scope') || raw.contains('Invalid scopes')) {
      return 'IoTec rejected the OAuth scope.\n\n'
          'Live pay-* clients usually need no scope. Rebuild without '
          'IOTEC_AUTH_SCOPE=payments (leave it empty).\n\n'
          '($raw)';
    }
    if (raw.contains('unauthorized_client') ||
        raw.contains('Invalid client') ||
        raw.contains('401')) {
      return 'IoTec rejected the client secret for this Client ID (401).\n\n'
          'Your Client ID is recognized, but the Secret does not match.\n'
          'Re-copy IOTEC_CLIENT_SECRET from the ioTec welcome email / API '
          'credentials page (not the Wallet ID), update .env.sandbox, then rebuild.\n\n'
          '($raw)';
    }
    if (raw.contains('SocketException') ||
        raw.contains('Failed host lookup') ||
        raw.contains('Connection reset') ||
        raw.contains('TimeoutException')) {
      return 'Could not reach IoTec Pay. Check your internet connection and try again.\n\n($raw)';
    }
    return raw;
  }

  void _showIoTecErrorDialog(String detail) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.error_outline, color: context.pikup.accent, size: 28),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Payment Failed'),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                IoTecPayConfig.useSandbox
                    ? 'Sandbox payment could not start.\n'
                      'Test number: ${IoTecPayConfig.testPhone}'
                    : 'ioTec Pay could not start this collection.',
              ),
              const SizedBox(height: 12),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Try Again'),
                    ),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.pop(context);
                      },
                      child: const Text('Cancel Order'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onVerifiedPayment() async {
    if (widget.paymentKind == 'delivery') {
      final orderProvider = Provider.of<OrderProvider>(context, listen: false);
      // Tracking id is either bare order id or `${orderId}-delivery`.
      final tracking = widget.orderTrackingId;
      final orderId = int.tryParse(
        tracking.endsWith('-delivery')
            ? tracking.substring(0, tracking.length - '-delivery'.length)
            : tracking,
      );
      if (orderId != null) {
        await orderProvider.markDeliveryFeePaidLocally(orderId);
        await orderProvider.loadOrders();
      }
      widget.onPaymentSuccess?.call();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Delivery fee paid successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.of(context).pop(true);
      }
      return;
    }

    await _placeOrderOnVerifiedPayment();
  }

  Future<void> _placeOrderOnVerifiedPayment() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final cartProvider = Provider.of<CartProvider>(context, listen: false);
    final orderProvider = Provider.of<OrderProvider>(context, listen: false);
    final shopProvider = Provider.of<ShopProvider>(context, listen: false);

    // Resolve the cart's shop seller id (web parity) so the order is tagged
    // with `seller_ids` up front — otherwise it never shows up in the
    // seller's order list even though wallet settlement still finds it later.
    final cartShopId = cartProvider.items.isNotEmpty
        ? cartProvider.items.first.shopId
        : null;
    int? resolvedSellerId;
    if (cartShopId != null) {
      for (final shop in shopProvider.allShops) {
        if (shop.id == cartShopId) {
          resolvedSellerId = shop.sellerId;
          break;
        }
      }
    }

    final success = await orderProvider.placeOrder(
      userId: authProvider.user!.id!,
      cartItems: cartProvider.items,
      deliveryAddress:
          '${widget.deliveryAddress['address']}, ${widget.deliveryAddress['city']}',
      phone: widget.deliveryAddress['phone'].toString(),
      customerName: widget.deliveryAddress['name'].toString(),
      deliveryNotes: widget.deliveryAddress['notes']?.toString(),
      deliveryLatitude: widget.deliveryAddress['latitude'] as double?,
      deliveryLongitude: widget.deliveryAddress['longitude'] as double?,
      paymentMethod: 'iotec_pay',
      paymentStatus: 'paid',
      checkoutSellerIds: resolvedSellerId != null && resolvedSellerId != 0
          ? [resolvedSellerId]
          : null,
    );

    if (success) {
      await cartProvider.clearCart();
      await orderProvider.loadOrders();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment successful! Order created.'),
            backgroundColor: Colors.green,
          ),
        );
        NavigationService.instance.navigateToOrdersTab();
      }
    }
  }

  Future<void> _startAutoVerification(String transactionId) async {
    if (_isAutoVerifying) return;
    _isAutoVerifying = true;

    if (mounted) {
      setState(() {
        _isLoading = true;
        _transactionStatus = 'Pending';
      });
    }

    try {
      final paid = await _iotecPayService.waitForPaymentSuccess(
        transactionId,
        shouldCancel: () => !mounted,
      );

      if (!mounted) return;

      if (paid) {
        setState(() => _transactionStatus = 'Success');
        await _onVerifiedPayment();
      } else {
        setState(() {
          _transactionStatus = 'Pending';
          _isLoading = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Still waiting for payment. Enter your MoMo PIN or tap Verify when done.',
              ),
              backgroundColor: context.pikup.accent,
            ),
          );
        }
      }
    } finally {
      _isAutoVerifying = false;
      if (mounted && _transactionStatus != 'Success') {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _verifyPayment() async {
    if (_isLoading) return; // Prevent double-tap
    if (_transactionId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No transaction to verify'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      if (PikUpApiService.instance.isConfigured) {
        final paid = await PikUpApiService.instance.waitForIotecPayment(
          widget.orderTrackingId,
          shouldCancel: () => !mounted,
        );
        if (paid) {
          setState(() => _transactionStatus = 'Success');
          await _onVerifiedPayment();
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Payment not yet completed. Please try again.'),
              backgroundColor: context.pikup.accent,
            ),
          );
        }
        return;
      }

      final isVerified = await _iotecPayService.isPaymentSuccessful(_transactionId!);

      if (isVerified) {
        setState(() => _transactionStatus = 'Success');
        await _onVerifiedPayment();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Payment not yet completed. Please try again.'),
              backgroundColor: context.pikup.accent,
            ),
          );
        }
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ioTec Pay - Mobile Money'),
        backgroundColor: context.pikup.accent,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: context.pikup.accent))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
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
                        const Text('Payment Information', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Amount:'),
                            Text(
                              'UGX ${widget.totalAmount.toStringAsFixed(0)}',
                              style: TextStyle(fontWeight: FontWeight.bold, color: context.pikup.accent, fontSize: 16),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Order ID:'),
                            Text(widget.orderTrackingId, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                          ],
                        ),
                        if (_transactionStatus != null) ...[
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Status:'),
                              Text(_transactionStatus!, style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: _transactionStatus == 'Success' ? Colors.green : context.pikup.accent,
                              )),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  
                  TextField(
                    controller: _phoneController,
                    decoration: InputDecoration(
                      labelText: 'Mobile Money Number',
                      hintText: IoTecPayConfig.useSandbox
                          ? 'Sandbox test: ${IoTecPayConfig.testPhone}'
                          : 'Enter your mobile money number',
                      prefixIcon: const Icon(Icons.phone),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    keyboardType: TextInputType.phone,
                  ),
                  if (IoTecPayConfig.useSandbox) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _phoneController.text = IoTecPayConfig.testPhone;
                          });
                        },
                        icon: const Icon(Icons.science_outlined, size: 18),
                        label: Text('Use sandbox test number (${IoTecPayConfig.testPhone})'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info, color: Colors.blue),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            IoTecPayConfig.useSandbox
                                ? 'Sandbox mode: use ${IoTecPayConfig.testPhone} to simulate MoMo collections (no real money).'
                                : 'You will receive a prompt on your phone to approve the payment.',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (_transactionId == null)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _initiatePayment,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.pikup.accent,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        child: const Text('Send Payment Request', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                      ),
                    )
                  else ...[
                    if (_isLoading && _transactionStatus == 'Pending')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: context.pikup.accent,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'Waiting for you to enter your MoMo PIN. Order places automatically when payment succeeds.',
                                style: TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _verifyPayment,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        child: const Text('Verify Payment & Complete Order', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => setState(() {
                          _transactionId = null;
                          _transactionStatus = null;
                        }),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        child: const Text('Try Again', style: TextStyle(fontSize: 16)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
