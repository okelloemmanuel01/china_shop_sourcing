import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/shop_provider.dart';
import '../../services/coverage_service.dart';
import 'shop_location_picker_screen.dart';
import '../../theme/pikup_colors.dart';
import '../../utils/image_resolver.dart';
import '../../widgets/product_image.dart';
import '../user/settings_screen.dart';
import '../user/help_support_screen.dart';
import '../user/payment_methods_screen.dart';

class ShopSettingsScreen extends StatefulWidget {
  const ShopSettingsScreen({super.key});

  @override
  State<ShopSettingsScreen> createState() => _ShopSettingsScreenState();
}

class _ShopSettingsScreenState extends State<ShopSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _shopNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();
  
  bool _isLoading = false;
  bool _isLoadingShop = true;
  bool _isOpen = true;
  String? _logoPath;
  double? _latitude;
  double? _longitude;
  String? _locationAddress;
  bool _isLocationOutsideCoverage = false;
  bool _isValidatingLocation = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadShopSettings());
  }

  Future<void> _loadShopSettings() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final shopProvider = Provider.of<ShopProvider>(context, listen: false);
    
    if (authProvider.user == null) return;
    
    await shopProvider.loadShopForSeller(
      authProvider.user!.id!,
      email: authProvider.user!.email,
      name: authProvider.user!.name,
    );
    
    if (shopProvider.currentShop != null) {
      _shopNameController.text = shopProvider.currentShop!.name;
      _descriptionController.text = shopProvider.currentShop!.description ?? '';
      _phoneController.text = shopProvider.currentShop!.phone ?? '';
      _emailController.text = shopProvider.currentShop!.email ?? '';
      _addressController.text = shopProvider.currentShop!.address ?? '';
      _latitude = shopProvider.currentShop!.latitude;
      _longitude = shopProvider.currentShop!.longitude;
      _locationAddress = shopProvider.currentShop!.address;
      _logoPath = shopProvider.currentShop!.logo;
      _isOpen = shopProvider.currentShop!.isActive;
    }

    if (mounted) setState(() => _isLoadingShop = false);
  }

  @override
  void dispose() {
    _shopNameController.dispose();
    _descriptionController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _updateShopSettings() async {
    if (!_formKey.currentState!.validate()) return;

    if (_latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please set your shop location on the map before saving'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (_isLocationOutsideCoverage) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Location Outside Service Area'),
          content: const Text(
            'Your shop location appears to be outside the current delivery coverage area. '
            'Customers may not be able to order from your shop until the admin expands coverage.\n\n'
            'Do you still want to save this location?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save Anyway'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    setState(() => _isLoading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final shopProvider = Provider.of<ShopProvider>(context, listen: false);
      
      if (authProvider.user == null) {
        throw Exception('User not authenticated');
      }

      // Update shop settings
      final success = await shopProvider.updateShop(
        sellerId: authProvider.user!.id!,
        name: _shopNameController.text,
        description: _descriptionController.text,
        address: _addressController.text,
        phone: _phoneController.text,
        email: _emailController.text,
        logo: _logoPath,
        latitude: _latitude,
        longitude: _longitude,
        city: _locationAddress,
        isActive: _isOpen,
      );
      
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Shop settings saved successfully!'),
              backgroundColor: Colors.green,
            ),
          );
        } else {
          throw Exception('Failed to save settings');
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving settings: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }

    setState(() => _isLoading = false);
  }

  Future<void> _pickLogo() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      
      if (pickedFile != null) {
        setState(() {
          _logoPath = pickedFile.path;
        });
        
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Logo updated successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error picking image: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _pickShopLocation() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ShopLocationPickerScreen(
          initialLatitude: _latitude,
          initialLongitude: _longitude,
          initialAddress: _locationAddress,
        ),
      ),
    );

    if (result != null && result is Map<String, dynamic>) {
      final lat = result['latitude'] as double;
      final lng = result['longitude'] as double;
      final addr = result['address'] as String;

      setState(() {
        _latitude = lat;
        _longitude = lng;
        _locationAddress = addr;
        _isValidatingLocation = true;
        _isLocationOutsideCoverage = false;
      });

      // Validate whether the chosen location is within service coverage
      try {
        final validation = await CoverageService.instance.validateShopLocation(
          latitude: lat,
          longitude: lng,
          shopName: _shopNameController.text.isNotEmpty ? _shopNameController.text : 'Your shop',
        );

        if (mounted) {
          setState(() {
            _isLocationOutsideCoverage = !validation.isValid;
            _isValidatingLocation = false;
          });

          if (!validation.isValid) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(validation.message ?? 'This location may be outside the current service area.'),
                backgroundColor: Colors.orange,
                duration: const Duration(seconds: 6),
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Shop location updated!'), backgroundColor: Colors.green),
            );
          }
        }
      } catch (_) {
        if (mounted) {
          setState(() => _isValidatingLocation = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Shop location saved. Coverage check unavailable — verify with admin.'), backgroundColor: Colors.blue),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Shop Settings'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
      ),
      body: _isLoadingShop
          ? Center(child: CircularProgressIndicator(color: context.pikup.accent))
          : SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Shop Logo Section
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: context.pikup.accent.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: context.pikup.accent.withOpacity(0.3)),
                      ),
                      child: () {
                        final logo = _logoPath;
                        if (logo == null || logo.trim().isEmpty) {
                          return Icon(
                            Icons.store,
                            size: 60,
                            color: context.pikup.accent,
                          );
                        }
                        if (!kIsWeb && isLocalImagePath(logo)) {
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Image.file(
                              File(logo),
                              fit: BoxFit.cover,
                              width: 120,
                              height: 120,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.store,
                                size: 60,
                                color: context.pikup.accent,
                              ),
                            ),
                          );
                        }
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: ProductImage(
                            imagePath: logo,
                            width: 120,
                            height: 120,
                            fit: BoxFit.cover,
                            fallbackIcon: Icons.store,
                            fallbackIconSize: 60,
                          ),
                        );
                      }(),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: _pickLogo,
                      icon: const Icon(Icons.camera_alt),
                      label: Text(_logoPath != null ? 'Change Logo' : 'Upload Logo'),
                      style: TextButton.styleFrom(foregroundColor: context.pikup.accent),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Shop Status
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.1),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Shop Status',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          _isOpen ? 'Currently Open' : 'Currently Closed',
                          style: TextStyle(
                            color: _isOpen ? Colors.green : Colors.red,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                    Switch(
                      value: _isOpen,
                      onChanged: (value) {
                        setState(() {
                          _isOpen = value;
                        });
                      },
                      activeColor: context.pikup.accent,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Shop Information
              const Text(
                'Shop Information',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),

              // Shop Name
              TextFormField(
                controller: _shopNameController,
                decoration: InputDecoration(
                  labelText: 'Shop Name',
                  prefixIcon: Icon(Icons.store, color: context.pikup.accent),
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
                    return 'Please enter shop name';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Description
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Shop Description',
                  prefixIcon: Icon(Icons.description, color: context.pikup.accent),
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
                    return 'Please enter shop description';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),

              // Contact Information
              const Text(
                'Contact Information',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),

              // Phone
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Phone Number',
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
                    return 'Please enter phone number';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Email
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Email Address',
                  prefixIcon: Icon(Icons.email, color: context.pikup.accent),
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
                    return 'Please enter email address';
                  }
                  if (!value.contains('@')) {
                    return 'Please enter a valid email';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Address
              TextFormField(
                controller: _addressController,
                decoration: InputDecoration(
                  labelText: 'Shop Address',
                  prefixIcon: Icon(Icons.location_on, color: context.pikup.accent),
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
                    return 'Please enter shop address';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Shop Location on Map
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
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
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: context.pikup.accent.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.map,
                            color: context.pikup.accent,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Shop Location',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                _locationAddress ?? 'Not set',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: _locationAddress != null
                                      ? Colors.grey[700]
                                      : Colors.red,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_isValidatingLocation)
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.blue.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          children: [
                            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                            SizedBox(width: 8),
                            Text('Checking coverage area...', style: TextStyle(fontSize: 12, color: Colors.blue)),
                          ],
                        ),
                      )
                    else if (_latitude != null && _longitude != null)
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _isLocationOutsideCoverage
                              ? Colors.orange.withOpacity(0.1)
                              : Colors.green.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _isLocationOutsideCoverage ? Icons.warning_amber_rounded : Icons.check_circle,
                              color: _isLocationOutsideCoverage ? Colors.orange : Colors.green,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _isLocationOutsideCoverage
                                    ? 'Outside current service area — orders may not be available'
                                    : 'Location set: ${_latitude!.toStringAsFixed(5)}, ${_longitude!.toStringAsFixed(5)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _isLocationOutsideCoverage ? Colors.orange[800] : Colors.green,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isValidatingLocation ? null : _pickShopLocation,
                        icon: Icon(
                          _latitude != null ? Icons.edit_location : Icons.add_location,
                          size: 18,
                        ),
                        label: Text(
                          _latitude != null ? 'Change Location' : 'Set Location on Map',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.pikup.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.blue.withOpacity(0.2),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 16,
                            color: Colors.blue[700],
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Shop location is required. It is used for delivery fees and to verify your shop is inside admin coverage regions.',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.blue[700],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Business Hours Section
              const Text(
                'Business Hours',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),

              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.1),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    _buildBusinessHourRow('Monday - Friday', '8:00 AM - 6:00 PM'),
                    const Divider(),
                    _buildBusinessHourRow('Saturday', '9:00 AM - 5:00 PM'),
                    const Divider(),
                    _buildBusinessHourRow('Sunday', 'Closed'),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Save Button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _updateShopSettings,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.pikup.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          'Save Changes',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),

              // Additional Options
              Column(
                children: [
                  _buildOptionTile(
                    icon: Icons.notifications,
                    title: 'Notification Settings',
                    subtitle: 'Manage your notification preferences',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    ),
                  ),
                  _buildOptionTile(
                    icon: Icons.payment,
                    title: 'Payment Settings',
                    subtitle: 'Configure payment methods',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PaymentMethodsScreen()),
                    ),
                  ),
                  _buildOptionTile(
                    icon: Icons.help,
                    title: 'Help & Support',
                    subtitle: 'Get help with your shop',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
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

  Widget _buildBusinessHourRow(String day, String hours) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            day,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          Text(
            hours,
            style: TextStyle(
              color: hours == 'Closed' ? Colors.red : Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: context.pikup.accent.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: context.pikup.accent),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: onTap,
      ),
    );
  }
}