import 'package:flutter/material.dart';
import '../theme/pikup_colors.dart';
import 'product_image.dart';

class ProductThumbnail extends StatelessWidget {
  final String? imagePath;
  final double size;
  final IconData fallbackIcon;
  final BorderRadius borderRadius;

  const ProductThumbnail({
    super.key,
    required this.imagePath,
    this.size = 48,
    this.fallbackIcon = Icons.inventory_2,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.pikup.accent.withOpacity(0.08),
        borderRadius: borderRadius,
      ),
      clipBehavior: Clip.antiAlias,
      child: ProductImage(
        imagePath: imagePath,
        width: size,
        height: size,
        fallbackIcon: fallbackIcon,
        fallbackIconSize: size * 0.45,
      ),
    );
  }
}
