import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import '../../providers/product_provider.dart';
import '../../providers/shop_provider.dart';
import '../../models/product.dart';
import '../../theme/pikup_colors.dart';

class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController();
  final _discountController = TextEditingController();

  String _selectedCategory = 'Electronics';
  String? _imagePath;
  bool _isLoading = false;
  bool _markFlashSale = false;
  String _orderUnit = 'moq';
  final _orderQtyController = TextEditingController();

  final List<String> _categories = [
    'Electronics',
    'Fashion',
    'Books',
    'Food & Beverages',
    'Wines & Spirits',
    'Health & Beauty',
    'Sports',
    'Home & Garden',
    'Stationery',
  ];

  
  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _discountController.dispose();
    _orderQtyController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (kIsWeb) return; // image_picker gallery not supported on web
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) setState(() => _imagePath = pickedFile.path);
  }

  Future<void> _addProduct() async {
    if (!_formKey.currentState!.validate()) return;
    if (_imagePath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add a product image'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    setState(() => _isLoading = true);

    try {
      final shopProvider = Provider.of<ShopProvider>(context, listen: false);
      if (shopProvider.currentShop == null) {
        throw Exception('Shop not found. Please set up your shop first.');
      }

      final price = double.parse(_priceController.text);
      final discountText = _discountController.text.trim();
      final discountPrice = discountText.isNotEmpty ? double.tryParse(discountText) : null;

      if (discountPrice != null && discountPrice >= price) {
        throw Exception('Discount price must be less than the original price.');
      }

      final orderQty = int.tryParse(_orderQtyController.text.trim());
      if (orderQty == null || orderQty < 1) {
        throw Exception(
          _orderUnit == 'moq'
              ? 'Enter the minimum order quantity.'
              : 'Enter how many pieces are in one carton or dozen.',
        );
      }

      final product = Product(
        shopId: shopProvider.currentShop!.id!,
        categoryId: _categories.indexOf(_selectedCategory) + 1,
        name: _nameController.text.trim(),
        description: _descriptionController.text.trim(),
        price: price,
        discountPrice: discountPrice,
        isFlashSale: _markFlashSale && discountPrice != null,
        image: _imagePath,
        createdAt: DateTime.now(),
        shopName: shopProvider.currentShop!.name,
        categoryName: _selectedCategory,
        orderUnit: _orderUnit,
        orderQuantity: orderQty,
      );

      final productProvider = Provider.of<ProductProvider>(context, listen: false);
      final success = await productProvider.addProduct(product);

      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Product added successfully!'), backgroundColor: Colors.green),
        );
        Navigator.pop(context, true);
      } else {
        throw Exception('Failed to add product');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
    setState(() => _isLoading = false);
  }

  InputDecoration _fieldDecoration(String label, IconData icon, {String? prefix}) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: context.pikup.accent),
        prefixText: prefix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: context.pikup.accent, width: 2),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Add Product'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Product Image
              const Text('Product Image',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: _pickImage,
                child: Container(
                  width: double.infinity,
                  height: 200,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: _imagePath != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.file(File(_imagePath!), fit: BoxFit.cover),
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_photo_alternate, size: 60, color: Colors.grey[400]),
                            const SizedBox(height: 8),
                            Text('Tap to add product image',
                                style: TextStyle(color: Colors.grey[600], fontSize: 16)),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 24),

              // Product Name
              TextFormField(
                controller: _nameController,
                decoration: _fieldDecoration('Product Name', Icons.shopping_bag),
                validator: (v) => (v == null || v.isEmpty) ? 'Please enter product name' : null,
              ),
              const SizedBox(height: 16),

              // Category
              DropdownButtonFormField<String>(
                value: _selectedCategory,
                decoration: _fieldDecoration('Category', Icons.category),
                items: _categories
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setState(() => _selectedCategory = v!),
              ),
              const SizedBox(height: 16),

              // Description
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: _fieldDecoration('Description', Icons.description),
                validator: (v) => (v == null || v.isEmpty) ? 'Please enter product description' : null,
              ),
              const SizedBox(height: 16),

              const Text('Order quantity',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              RadioListTile<String>(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('MOQ', style: TextStyle(fontSize: 13)),
                subtitle: const Text('Min. order, then +1',
                    style: TextStyle(fontSize: 10)),
                value: 'moq',
                groupValue: _orderUnit,
                onChanged: (v) => setState(() => _orderUnit = v ?? 'moq'),
              ),
              RadioListTile<String>(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Carton', style: TextStyle(fontSize: 13)),
                value: 'carton',
                groupValue: _orderUnit,
                onChanged: (v) => setState(() => _orderUnit = v ?? 'carton'),
              ),
              RadioListTile<String>(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Dozen', style: TextStyle(fontSize: 13)),
                value: 'dozen',
                groupValue: _orderUnit,
                onChanged: (v) => setState(() {
                  _orderUnit = v ?? 'dozen';
                  if (_orderQtyController.text.trim().isEmpty) {
                    _orderQtyController.text = '12';
                  }
                }),
              ),
              TextFormField(
                controller: _orderQtyController,
                keyboardType: TextInputType.number,
                decoration: _fieldDecoration(
                  _orderUnit == 'carton'
                      ? 'Pieces per carton'
                      : _orderUnit == 'dozen'
                          ? 'Pieces per dozen'
                          : 'Minimum order quantity',
                  Icons.inventory_2,
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Enter quantity';
                  final n = int.tryParse(v);
                  if (n == null || n < 1) return 'Enter a valid quantity';
                  return null;
                },
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 8),
                child: Text(
                  _orderUnit == 'carton' || _orderUnit == 'dozen'
                      ? 'Plus adds another pack (e.g. 30 → 60) and the pack price is added again.'
                      : 'Customers can add one unit at a time and cannot go below this minimum.',
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ),

              const Text('Amount for one unit, carton or dozen',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              TextFormField(
                controller: _priceController,
                keyboardType: TextInputType.number,
                decoration: _fieldDecoration(
                  _orderUnit == 'carton'
                      ? 'Price for one carton'
                      : _orderUnit == 'dozen'
                          ? 'Price for one dozen'
                          : 'Price for one unit',
                  Icons.attach_money,
                  prefix: 'UGX ',
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Enter price';
                  if (double.tryParse(v) == null) return 'Invalid price';
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Discount Price (optional)
              TextFormField(
                controller: _discountController,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: _fieldDecoration('Flash Sale Price (optional)', Icons.flash_on,
                    prefix: 'UGX '),
                validator: (v) {
                  if (v == null || v.isEmpty) return null; // optional
                  if (double.tryParse(v) == null) return 'Invalid discount price';
                  return null;
                },
              ),
              if (_discountController.text.trim().isNotEmpty)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _markFlashSale,
                  onChanged: (v) => setState(() => _markFlashSale = v ?? false),
                  title: const Text(
                    'Show in Flash Sales on home',
                    style: TextStyle(fontSize: 14),
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              const SizedBox(height: 8),
              Text('Set a lower price and enable Flash Sales to feature on home',
                  style: TextStyle(color: Colors.grey[500], fontSize: 12)),
              const SizedBox(height: 32),

              // Submit Button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _addProduct,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.pikup.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('Add Product',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
