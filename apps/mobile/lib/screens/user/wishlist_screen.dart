import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/wishlist_provider.dart';
import '../../theme/pikup_colors.dart';
import '../../widgets/product_thumbnail.dart';
import 'product_detail_screen.dart';

class WishlistScreen extends StatelessWidget {
  const WishlistScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;
    return Scaffold(
      appBar: AppBar(title: const Text('Wishlist')),
      body: Consumer2<WishlistProvider, ProductProvider>(
        builder: (context, wishlist, products, _) {
          final items = wishlist.filterWishlisted(products.products);
          if (items.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.favorite_border, size: 64, color: c.iconMuted),
                  const SizedBox(height: 16),
                  Text('No saved items yet',
                      style: TextStyle(fontSize: 18, color: c.textSecondary)),
                  const SizedBox(height: 8),
                  Text('Tap the heart on a product to save it here',
                      style: TextStyle(color: c.textSecondary)),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) {
              final product = items[i];
              return ListTile(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProductDetailScreen(product: product),
                  ),
                ),
                leading: ProductThumbnail(
                  imagePath: product.image,
                  size: 56,
                  borderRadius: BorderRadius.circular(10),
                ),
                title: Text(product.name,
                    style: TextStyle(
                        fontWeight: FontWeight.w600, color: c.textPrimary)),
                subtitle: Text(
                  'UGX ${product.finalPrice.toStringAsFixed(0)}'
                  '${product.shopName != null ? ' · ${product.shopName}' : ''}',
                  style: TextStyle(color: c.textSecondary, fontSize: 13),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.favorite, color: Colors.red),
                  onPressed: () => wishlist.toggle(product),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
