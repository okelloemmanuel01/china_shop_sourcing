import 'package:flutter/material.dart';
import '../models/product.dart';
import '../theme/pikup_colors.dart';
import 'product_image.dart';

class HorizontalProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback onTap;
  final double width;

  const HorizontalProductCard({
    super.key,
    required this.product,
    required this.onTap,
    this.width = 102,
  });

  @override
  Widget build(BuildContext context) {
    final imageH = (width * 0.85).clamp(76.0, 94.0);
    return SizedBox(
      width: width,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: context.pikup.card,
            borderRadius: BorderRadius.circular(8),
            border: context.isDarkMode
                ? Border.all(color: context.pikup.cardBorder)
                : null,
            boxShadow: context.isDarkMode
                ? null
                : [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.1),
                      blurRadius: 5,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  SizedBox(
                    height: imageH,
                    width: double.infinity,
                    child: ProductImage(
                      imagePath: product.image,
                      width: width,
                      height: imageH,
                      fallbackIcon: Icons.shopping_bag_outlined,
                      fallbackIconSize: 26,
                    ),
                  ),
                  if (product.hasDiscount)
                    Positioned(
                      top: 2,
                      right: 2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 3, vertical: 1),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${((product.price - product.finalPrice) / product.price * 100).round()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 7,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 3, 4, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w600,
                        color: context.pikup.textPrimary,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'UGX ${product.finalPrice.toStringAsFixed(0)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.bold,
                        color: context.pikup.accent,
                      ),
                    ),
                    if (product.orderUnitLabel != null)
                      Text(
                        product.orderUnitLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 7,
                          fontWeight: FontWeight.w600,
                          color: context.pikup.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
