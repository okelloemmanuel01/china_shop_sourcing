import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/shop.dart';
import '../../models/product.dart';
import '../../providers/product_provider.dart';
import '../../theme/pikup_colors.dart';
import '../../widgets/shop_logo.dart';
import '../../widgets/category_product_row.dart';
import 'product_detail_screen.dart';

class ShopDetailScreen extends StatelessWidget {
  final Shop shop;

  const ShopDetailScreen({super.key, required this.shop});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: Consumer<ProductProvider>(
        builder: (context, productProvider, _) {
          final shopId = shop.id;
          if (shopId == null) {
            return const Center(child: Text('Shop not available'));
          }

          final products = productProvider.productsForShop(shopId);
          final featured =
              products.where((p) => p.isPromoted).toList(growable: false);
          final featuredByCategory =
              productProvider.productsByCategory(featured);
          final regularProducts =
              products.where((p) => !p.isPromoted).toList(growable: false);
          final regularByCategory =
              productProvider.productsByCategory(regularProducts);

          return CustomScrollView(
            slivers: [
              SliverAppBar(
                expandedHeight: 160,
                pinned: true,
                backgroundColor: context.pikup.accent,
                foregroundColor: Colors.white,
                flexibleSpace: FlexibleSpaceBar(
                  title: Text(
                    shop.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  background: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          context.pikup.accent,
                          context.pikup.accentLight,
                        ],
                      ),
                    ),
                    child: Center(
                      child: ShopLogo(
                        logoPath: shop.logo,
                        size: 88,
                        shopName: shop.name,
                      ),
                    ),
                  ),
                ),
              ),
              if (shop.description != null && shop.description!.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Text(
                      shop.description!,
                      style: TextStyle(color: Colors.grey[600], fontSize: 14),
                    ),
                  ),
                ),
              if (featuredByCategory.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
                    child: Row(
                      children: [
                        Text(
                          'Featured',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: context.pikup.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Hot 🔥',
                            style: TextStyle(
                              color: Colors.orange.shade700,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final entry =
                          featuredByCategory.entries.elementAt(index);
                      return CategoryProductRow(
                        categoryName: entry.key,
                        products: entry.value,
                        titlePadding:
                            const EdgeInsets.fromLTRB(20, 8, 20, 12),
                        onProductTap: (p) => _openProduct(context, p),
                      );
                    },
                    childCount: featuredByCategory.length,
                  ),
                ),
              ],
              if (products.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.inventory_2_outlined,
                            size: 56, color: Colors.grey.shade400),
                        const SizedBox(height: 12),
                        const Text(
                          'No products yet',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'This shop has not added products yet.',
                          style: TextStyle(color: Colors.grey.shade500),
                        ),
                      ],
                    ),
                  ),
                )
              else if (regularByCategory.isNotEmpty)
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final entry =
                          regularByCategory.entries.elementAt(index);
                      return CategoryProductRow(
                        categoryName: entry.key,
                        products: entry.value,
                        onProductTap: (p) => _openProduct(context, p),
                      );
                    },
                    childCount: regularByCategory.length,
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          );
        },
      ),
    );
  }

  void _openProduct(BuildContext context, Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(product: product),
      ),
    );
  }
}
