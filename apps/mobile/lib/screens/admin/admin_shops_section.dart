import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/shop.dart';
import '../../providers/product_provider.dart';
import '../../providers/shop_provider.dart';
import '../../theme/pikup_colors.dart';
import '../../widgets/shop_logo.dart';
import 'admin_shop_detail_screen.dart';

/// Admin Products tab: list of shops. Tap a shop to manage its products.
class AdminShopsSection extends StatefulWidget {
  const AdminShopsSection({super.key});

  @override
  State<AdminShopsSection> createState() => _AdminShopsSectionState();
}

class _AdminShopsSectionState extends State<AdminShopsSection> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ShopProvider>().listenToAllShops();
    });
  }

  void _openShop(Shop shop) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminShopDetailScreen(shop: shop),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<ShopProvider, ProductProvider>(
      builder: (context, shops, products, _) {
        final list = shops.allShops;
        if (list.isEmpty) {
          return Center(
            child: Text(
              'No shops yet',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          );
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Text(
                    '${list.length} Shops',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${products.products.length} products total',
                    style: TextStyle(
                      color: context.pikup.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final shop = list[index];
                  final shopProducts = shop.id == null
                      ? const []
                      : products.productsForShop(shop.id!);
                  final featured =
                      shopProducts.where((p) => p.isPromoted).length;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: context.pikupCardDecoration,
                    child: ListTile(
                      onTap: () => _openShop(shop),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      leading: ShopLogo(
                        logoPath: shop.logo,
                        size: 52,
                        shopName: shop.name,
                      ),
                      title: Text(
                        shop.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            shop.isActive ? 'Available' : 'Unavailable',
                            style: TextStyle(
                              color: shop.isActive
                                  ? Colors.green
                                  : Colors.orange,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${shopProducts.length} products'
                            '${featured > 0 ? ' · $featured featured' : ''}',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      trailing: Icon(
                        Icons.chevron_right,
                        color: context.pikup.textSecondary,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
