import 'package:flutter/material.dart';
import '../theme/pikup_colors.dart';
import '../utils/image_resolver.dart';
import 'product_image.dart';

/// Circular shop logo for home / browse lists.
class ShopLogo extends StatelessWidget {
  final String? logoPath;
  final double size;
  final String? shopName;

  const ShopLogo({
    super.key,
    required this.logoPath,
    this.size = 64,
    this.shopName,
  });

  @override
  Widget build(BuildContext context) {
    final display = displayableProductImage(logoPath);
    final hasImage = display != null;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.pikup.accent.withOpacity(0.08),
        border: Border.all(
          color: context.pikup.accent.withOpacity(0.18),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: hasImage
          ? ProductImage(
              imagePath: display,
              width: size,
              height: size,
              fit: BoxFit.cover,
              fallbackIcon: Icons.storefront_rounded,
              fallbackIconSize: size * 0.42,
            )
          : _InitialsFallback(
              shopName: shopName,
              size: size,
            ),
    );
  }
}

class _InitialsFallback extends StatelessWidget {
  final String? shopName;
  final double size;

  const _InitialsFallback({required this.shopName, required this.size});

  String get _initials {
    final name = (shopName ?? '').trim();
    if (name.isEmpty) return 'S';
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.pikup.accent.withOpacity(0.12),
      child: Center(
        child: Text(
          _initials,
          style: TextStyle(
            fontSize: size * 0.34,
            fontWeight: FontWeight.w700,
            color: context.pikup.accent,
          ),
        ),
      ),
    );
  }
}
