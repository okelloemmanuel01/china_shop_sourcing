import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../providers/cart_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/order_provider.dart';
import '../../models/order.dart';
import '../../services/coverage_service.dart';
import '../../services/database_service.dart';
import 'payment_screen.dart';
import '../../utils/cart_shop_dialogs.dart';
import 'location_picker_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _notesController = TextEditingController();
  
  // Location picker fields
  LatLng? _selectedLocation;
  String? _selectedAddress;

  // Places autocomplete — API key should be set via --dart-define=GOOGLE_MAPS_API_KEY=xxx
  // Fallback to empty string; Places autocomplete will be disabled if not configured
  static const String _apiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY', defaultValue: '');
  List<Map<String, dynamic>> _addressSuggestions = [];
  Timer? _addressDebounce;
  bool _showAddressSuggestions = false;

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (authProvider.user != null) {
      _nameController.text = authProvider.user!.name;
      _phoneController.text = authProvider.user!.phone ?? '';
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _validateCartOnEntry());
  }

  Future<void> _validateCartOnEntry() async {
    final cartProvider = Provider.of<CartProvider>(context, listen: false);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.user != null) {
      await cartProvider.loadCart(auth.user!.id!);
    }
    if (!mounted) return;
    final ok = await ensureSingleShopCart(context);
    if (!ok && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _notesController.dispose();
    _addressDebounce?.cancel();
    super.dispose();
  }

  void _onAddressChanged(String query) {
    _addressDebounce?.cancel();
    if (query.length < 3 || _apiKey.isEmpty) {
      setState(() { _addressSuggestions = []; _showAddressSuggestions = false; });
      return;
    }
    _addressDebounce = Timer(const Duration(milliseconds: 400), () => _fetchAddressSuggestions(query));
  }

  Future<void> _fetchAddressSuggestions(String query) async {
    final url = Uri.parse(
      'https://maps.googleapis.com/maps/api/place/autocomplete/json'
      '?input=${Uri.encodeComponent(query)}&key=$_apiKey&components=country:ug&language=en',
    );
    try {
      final res = await http.get(url);
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['status'] == 'OK') {
          setState(() {
            _addressSuggestions = List<Map<String, dynamic>>.from(data['predictions']);
            _showAddressSuggestions = true;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _selectAddressSuggestion(Map<String, dynamic> suggestion) async {
    final placeId = suggestion['place_id'];
    final description = suggestion['description'] ?? '';
    setState(() { _showAddressSuggestions = false; });
    _addressController.text = description;

    // Fetch coordinates
    final url = Uri.parse(
      'https://maps.googleapis.com/maps/api/place/details/json'
      '?place_id=$placeId&fields=geometry,formatted_address&key=$_apiKey',
    );
    try {
      final res = await http.get(url);
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['status'] == 'OK') {
          final loc = data['result']['geometry']['location'];
          setState(() {
            _selectedLocation = LatLng(loc['lat'], loc['lng']);
            _selectedAddress = data['result']['formatted_address'] ?? description;
          });
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Checkout'),
        backgroundColor: context.pikup.accent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Consumer<CartProvider>(
        builder: (context, cartProvider, child) {
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Order Summary Card
                        _buildOrderSummary(cartProvider),
                        const SizedBox(height: 24),
                        
                        // Delivery Address Section
                        _buildDeliveryAddressSection(),
                        const SizedBox(height: 24),
                        
                        // Payment Method Section
                        _buildPaymentMethodSection(),
                      ],
                    ),
                  ),
                ),
              ),
              
              // Place Order Button
              _buildPlaceOrderButton(cartProvider),
            ],
          );
        },
      ),
    );
  }

  Widget _buildOrderSummary(CartProvider cartProvider) {
    return Container(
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
          Row(
            children: [
              Icon(
                Icons.receipt_long,
                color: context.pikup.accent,
                size: 24,
              ),
              const SizedBox(width: 8),
              const Text(
                'Order Summary',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          // Items List
          ...cartProvider.items.map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '${item.quantity}x ${item.productName}',
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                Text(
                  'UGX ${(item.price * item.quantity).toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          )).toList(),
          
          const Divider(height: 24),
          
          // Totals
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Subtotal'),
              Text('UGX ${cartProvider.totalAmount.toStringAsFixed(0)}'),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Delivery fee is quoted by the seller after your order is received.',
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'UGX ${cartProvider.totalAmount.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: context.pikup.accent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryAddressSection() {
    return Container(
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
          Row(
            children: [
              Icon(
                Icons.location_on,
                color: context.pikup.accent,
                size: 24,
              ),
              const SizedBox(width: 8),
              const Text(
                'Delivery Address',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          // Full Name
          TextFormField(
            controller: _nameController,
            decoration: InputDecoration(
              labelText: 'Full Name *',
              prefixIcon: Icon(Icons.person, color: context.pikup.accent),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: context.pikup.accent, width: 2),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Please enter your full name';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          
          // Phone Number
          TextFormField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: 'Phone Number *',
              prefixIcon: Icon(Icons.phone, color: context.pikup.accent),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: context.pikup.accent, width: 2),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Please enter your phone number';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          
          // Street Address with Places autocomplete
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _addressController,
                maxLines: 1,
                decoration: InputDecoration(
                  labelText: 'Street Address *',
                  prefixIcon: Icon(Icons.home, color: context.pikup.accent),
                  suffixIcon: Icon(Icons.search, color: context.pikup.accent, size: 18),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: context.pikup.accent, width: 2),
                  ),
                ),
                onChanged: _onAddressChanged,
                onTap: () { if (_addressSuggestions.isNotEmpty) setState(() => _showAddressSuggestions = true); },
                validator: (v) => (v == null || v.isEmpty) ? 'Please enter your street address' : null,
              ),
              if (_showAddressSuggestions && _addressSuggestions.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.25), blurRadius: 8)],
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _addressSuggestions.length > 5 ? 5 : _addressSuggestions.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final s = _addressSuggestions[i];
                      return ListTile(
                        dense: true,
                        leading: Icon(Icons.location_on, color: context.pikup.accent, size: 18),
                        title: Text(
                          s['structured_formatting']?['main_text'] ?? s['description'] ?? '',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          s['structured_formatting']?['secondary_text'] ?? '',
                          style: const TextStyle(fontSize: 11),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => _selectAddressSuggestion(s),
                      );
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          
          // Map Picker Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _openMapPicker,
              icon: const Icon(Icons.location_searching),
              label: Text(_selectedLocation == null 
                ? 'Select Location on Map (Optional)'
                : 'Change Location'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _selectedLocation == null ? context.pikup.accent : Colors.blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          
          if (_selectedAddress != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.green),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Delivery Location:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.green,
                            ),
                          ),
                          Text(
                            _selectedAddress ?? '',
                            style: const TextStyle(fontSize: 12),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          
          const SizedBox(height: 16),
          
          // City
          TextFormField(
            controller: _cityController,
            decoration: InputDecoration(
              labelText: 'City *',
              prefixIcon: Icon(Icons.location_city, color: context.pikup.accent),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: context.pikup.accent, width: 2),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Please enter your city';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          
          // Delivery Notes
          TextFormField(
            controller: _notesController,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'Delivery Notes (Optional)',
              prefixIcon: Icon(Icons.note, color: context.pikup.accent),
              hintText: 'e.g., Leave at door, Ring bell, etc.',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: context.pikup.accent, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodSection() {
    return Container(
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
          Row(
            children: [
              Icon(
                Icons.payment,
                color: context.pikup.accent,
                size: 24,
              ),
              const SizedBox(width: 8),
              const Text(
                'Payment Method',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          // Payment Options
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.green),
              borderRadius: BorderRadius.circular(12),
              color: Colors.green.withOpacity(0.05),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.phone_android,
                  color: Colors.green,
                  size: 24,
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ioTec Pay - Mobile Money',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Pay before delivery with Mobile Money',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.check_circle,
                  color: Colors.green,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaceOrderButton(CartProvider cartProvider) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: () => _placeOrder(cartProvider),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.pikup.accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Place Order',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _placeOrder(CartProvider cartProvider) async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill in all required fields'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final shopOk = await ensureSingleShopCart(context);
    if (!shopOk || !mounted) return;

    // Location / coverage are optional — do not block checkout if the shop
    // or customer has no map pin. Text address + phone are enough.
    final shops = await _getCartShops(cartProvider);
    await CoverageService.instance.validateOrderLocations(
      deliveryLatitude: _selectedLocation?.latitude,
      deliveryLongitude: _selectedLocation?.longitude,
      shops: shops,
    );

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PaymentScreen(
          deliveryAddress: {
            'name': _nameController.text,
            'phone': _phoneController.text,
            'address': _addressController.text,
            'city': _cityController.text,
            'notes': _notesController.text,
            if (_selectedLocation != null) 'latitude': _selectedLocation!.latitude,
            if (_selectedLocation != null) 'longitude': _selectedLocation!.longitude,
          },
          totalAmount: cartProvider.totalAmount,
        ),
      ),
    );
  }

  Future<void> _openMapPicker() async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (context) => LocationPickerScreen(
          initialLocation: _selectedLocation,
          initialAddress: _selectedAddress,
        ),
      ),
    );

    if (result != null) {
      setState(() {
        _selectedLocation = result['location'] as LatLng?;
        _selectedAddress = result['address'] as String?;
        if (_selectedAddress != null) {
          _addressController.text = _selectedAddress!;
        }
      });
    }
  }
  
  Future<List<Map<String, dynamic>>> _getCartShops(CartProvider cartProvider) async {
    if (cartProvider.items.isEmpty) return [];

    final first = cartProvider.items.first;
    if (first.shopId != null) {
      return [
        {
          'id': first.shopId,
          'name': first.shopName ?? 'Shop',
        },
      ];
    }

    final db = await DatabaseService.instance.database;
    final productId = first.productId;
    final rows = await db.rawQuery('''
      SELECT s.id, s.name, s.latitude, s.longitude
      FROM products p
      JOIN shops s ON p.shop_id = s.id
      WHERE p.id = ?
      LIMIT 1
    ''', [productId]);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }
}