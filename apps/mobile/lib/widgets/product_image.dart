import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../utils/image_resolver.dart';

/// Displays a product image from a remote URL, local file, or asset path.
class ProductImage extends StatelessWidget {
  final String? imagePath;
  final BoxFit fit;
  final double? width;
  final double? height;
  final IconData fallbackIcon;
  final double fallbackIconSize;

  const ProductImage({
    super.key,
    required this.imagePath,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.fallbackIcon = Icons.image_not_supported,
    this.fallbackIconSize = 60,
  });

  @override
  Widget build(BuildContext context) {
    final path = displayableProductImage(imagePath);
    if (path == null) return _fallback();

    if (path.startsWith('http://') || path.startsWith('https://')) {
      return Image.network(
        path,
        fit: fit,
        width: width,
        height: height,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        cacheWidth: () {
          final w = width;
          if (w != null && w.isFinite) return (w * 2).round();
          return 900;
        }(),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          final total = progress.expectedTotalBytes;
          return ColoredBox(
            color: Colors.grey.shade100,
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: total != null && total > 0
                      ? progress.cumulativeBytesLoaded / total
                      : null,
                ),
              ),
            ),
          );
        },
        errorBuilder: (_, __, ___) => _fallback(),
      );
    }

    if (path.startsWith('assets/')) {
      return Image.asset(
        path,
        fit: fit,
        width: width,
        height: height,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    }

    if (!kIsWeb && path.contains('/')) {
      final file = File(path);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: fit,
          width: width,
          height: height,
          errorBuilder: (_, __, ___) => _fallback(),
        );
      }
    }

    return _fallback();
  }

  Widget _fallback() {
    return ColoredBox(
      color: Colors.grey.shade100,
      child: Center(
        child: Icon(
          fallbackIcon,
          size: fallbackIconSize,
          color: Colors.grey[400],
        ),
      ),
    );
  }
}
