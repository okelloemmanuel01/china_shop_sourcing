import 'package:flutter/material.dart';
import '../models/product.dart';
import '../theme/pikup_colors.dart';
import 'horizontal_product_card.dart';

class CategoryProductRow extends StatelessWidget {
  final String categoryName;
  final List<Product> products;
  final void Function(Product) onProductTap;
  final EdgeInsets titlePadding;
  final Color? titleColor;

  const CategoryProductRow({
    super.key,
    required this.categoryName,
    required this.products,
    required this.onProductTap,
    this.titlePadding = const EdgeInsets.fromLTRB(14, 12, 14, 4),
    this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();

    final sw = MediaQuery.of(context).size.width;
    // Fit 3 cards across: side padding 14*2 + gaps 6*2
    final cardWidth = ((sw - 28 - 12) / 3).clamp(94.0, 118.0);
    final imageH = (cardWidth * 0.85).clamp(76.0, 94.0);
    final rowHeight = imageH + 50;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: titlePadding,
          child: Text(
            categoryName,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: titleColor ?? context.pikup.textPrimary,
            ),
          ),
        ),
        SizedBox(
          height: rowHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 2),
            itemCount: products.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (_, i) => HorizontalProductCard(
              product: products[i],
              width: cardWidth,
              onTap: () => onProductTap(products[i]),
            ),
          ),
        ),
      ],
    );
  }
}
