import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/product.dart';
import '../../models/shop.dart';
import '../../providers/product_provider.dart';
import '../../providers/shop_provider.dart';
import '../../theme/pikup_colors.dart';
import '../../widgets/product_thumbnail.dart';
import '../../widgets/shop_logo.dart';

/// Admin page for one shop: edit shop settings and manage its products.
class AdminShopDetailScreen extends StatefulWidget {
  final Shop shop;

  const AdminShopDetailScreen({super.key, required this.shop});

  @override
  State<AdminShopDetailScreen> createState() => _AdminShopDetailScreenState();
}

class _AdminShopDetailScreenState extends State<AdminShopDetailScreen> {
  late Shop _shop;

  @override
  void initState() {
    super.initState();
    _shop = widget.shop;
  }

  Future<void> _confirmDeleteShop() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete shop?'),
        content: Text(
          'Delete "${_shop.name}" and all of its products? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || _shop.id == null) return;

    final success = await context.read<ShopProvider>().deleteShop(_shop.id!);
    if (!mounted) return;

    context.read<ProductProvider>().removeProductsForShop(_shop.id!);
    context.read<ProductProvider>().listenToProducts();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Shop deleted. Products removed.'
              : 'Could not delete shop.',
        ),
        backgroundColor: success ? Colors.green : Colors.red,
      ),
    );
    if (success) Navigator.pop(context);
  }

  Future<void> _editShop() async {
    final nameCtrl = TextEditingController(text: _shop.name);
    final descCtrl = TextEditingController(text: _shop.description ?? '');
    final phoneCtrl = TextEditingController(text: _shop.phone ?? '');
    final emailCtrl = TextEditingController(text: _shop.email ?? '');
    final addressCtrl = TextEditingController(text: _shop.address ?? '');
    final cityCtrl = TextEditingController(text: _shop.city ?? '');
    var isActive = _shop.isActive;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Edit shop'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Available to customers'),
                    subtitle: Text(
                      isActive
                          ? 'Shown on home / shops browse'
                          : 'Hidden from customers',
                    ),
                    value: isActive,
                    activeColor: context.pikup.accent,
                    onChanged: (v) => setLocal(() => isActive = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Shop name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Phone',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: addressCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Address',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: cityCtrl,
                    decoration: const InputDecoration(
                      labelText: 'City',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.pikup.accent,
                foregroundColor: Colors.white,
              ),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved != true || !mounted || _shop.id == null) {
      nameCtrl.dispose();
      descCtrl.dispose();
      phoneCtrl.dispose();
      emailCtrl.dispose();
      addressCtrl.dispose();
      cityCtrl.dispose();
      return;
    }

    final name = nameCtrl.text.trim();
    final description = descCtrl.text.trim();
    final phone = phoneCtrl.text.trim();
    final email = emailCtrl.text.trim();
    final address = addressCtrl.text.trim();
    final city = cityCtrl.text.trim();

    nameCtrl.dispose();
    descCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    addressCtrl.dispose();
    cityCtrl.dispose();

    final ok = await context.read<ShopProvider>().updateShopById(
          shopId: _shop.id!,
          name: name,
          description: description,
          phone: phone,
          email: email,
          address: address,
          city: city,
          isActive: isActive,
        );

    if (!mounted) return;
    if (ok) {
      Shop? refreshed;
      for (final s in context.read<ShopProvider>().allShops) {
        if (s.id == _shop.id) {
          refreshed = s;
          break;
        }
      }
      setState(() {
        _shop = refreshed ??
            _shop.copyWith(
              name: name.isNotEmpty ? name : _shop.name,
              description: description,
              phone: phone,
              email: email,
              address: address,
              city: city,
              isActive: isActive,
            );
      });
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Shop updated' : 'Could not update shop'),
        backgroundColor: ok ? Colors.green : Colors.red,
      ),
    );
  }

  Future<void> _toggleAvailability(bool value) async {
    if (_shop.id == null) return;
    final ok = await context.read<ShopProvider>().updateShopById(
          shopId: _shop.id!,
          isActive: value,
        );
    if (!mounted) return;
    if (ok) setState(() => _shop = _shop.copyWith(isActive: value));
  }

  Future<void> _confirmDeleteProduct(Product product) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete product?'),
        content: Text('Remove "${product.name}" from this shop?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || product.id == null) return;

    final success =
        await context.read<ProductProvider>().deleteProduct(product.id!);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(success ? 'Product deleted' : 'Could not delete product'),
        backgroundColor: success ? Colors.green : Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(_shop.name),
        actions: [
          IconButton(
            tooltip: 'Edit shop',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _editShop,
          ),
          IconButton(
            tooltip: 'Delete shop',
            icon: const Icon(Icons.delete_outline, color: Colors.red),
            onPressed: _confirmDeleteShop,
          ),
        ],
      ),
      body: Column(
        children: [
          _buildShopHeader(c),
          Expanded(child: _buildProductsList()),
        ],
      ),
    );
  }

  Widget _buildShopHeader(PikUpColors c) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: context.isDarkMode
            ? Border(bottom: BorderSide(color: c.cardBorder))
            : null,
        boxShadow: context.isDarkMode
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Row(
        children: [
          ShopLogo(
            logoPath: _shop.logo,
            size: 64,
            shopName: _shop.name,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _shop.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (_shop.description != null &&
                    _shop.description!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    _shop.description!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textSecondary, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (_shop.isActive ? Colors.green : Colors.orange)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _shop.isActive ? 'Available' : 'Unavailable',
                        style: TextStyle(
                          color: _shop.isActive ? Colors.green : Colors.orange,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (_shop.city != null && _shop.city!.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        _shop.city!,
                        style: TextStyle(color: c.textSecondary, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Switch(
            value: _shop.isActive,
            activeColor: c.accent,
            onChanged: _toggleAvailability,
          ),
        ],
      ),
    );
  }

  Widget _buildProductsList() {
    return Consumer<ProductProvider>(
      builder: (context, productProvider, _) {
        final shopId = _shop.id;
        final products = shopId == null
            ? const <Product>[]
            : productProvider.productsForShop(shopId);
        final featuredCount = products.where((p) => p.isPromoted).length;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Text(
                    '${products.length} Products',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: context.pikup.accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$featuredCount Featured',
                      style: TextStyle(
                        color: context.pikup.accent,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: products.isEmpty
                  ? Center(
                      child: Text(
                        'No products in this shop',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: products.length,
                      itemBuilder: (context, index) {
                        final product = products[index];
                        return _buildProductCard(product, productProvider);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildProductCard(Product product, ProductProvider productProvider) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: context.pikupCardDecoration,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: ProductThumbnail(
          imagePath: product.image,
          size: 48,
        ),
        title: Text(
          product.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          'UGX ${product.finalPrice.toStringAsFixed(0)}',
          style: TextStyle(
            color: context.pikup.accent,
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Featured',
                  style: TextStyle(
                    color: product.isPromoted
                        ? context.pikup.accent
                        : Colors.grey,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Switch(
                  value: product.isPromoted,
                  activeColor: context.pikup.accent,
                  onChanged: product.id == null
                      ? null
                      : (val) async {
                          final saved = await productProvider.toggleFeatured(
                            product.id!,
                            val,
                          );
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                saved
                                    ? (val
                                        ? '${product.name} marked as featured'
                                        : '${product.name} removed from featured')
                                    : 'Failed to save featured status',
                              ),
                              backgroundColor: saved
                                  ? (val ? Colors.green : Colors.grey)
                                  : Colors.red,
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                ),
              ],
            ),
            IconButton(
              tooltip: 'Delete product',
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () => _confirmDeleteProduct(product),
            ),
          ],
        ),
      ),
    );
  }
}
