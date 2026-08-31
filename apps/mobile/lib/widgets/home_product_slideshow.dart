import 'dart:async';

import 'package:flutter/material.dart';

import '../models/product.dart';
import '../screens/user/product_detail_screen.dart';
import 'product_image.dart';

/// Home hero slideshow matching the web ProductSlideshow:
/// flash-sale products when available, otherwise featured catalog items.
class HomeProductSlideshow extends StatefulWidget {
  final List<Product> products;

  const HomeProductSlideshow({super.key, required this.products});

  @override
  State<HomeProductSlideshow> createState() => _HomeProductSlideshowState();
}

class _HomeProductSlideshowState extends State<HomeProductSlideshow> {
  late final PageController _pageController;
  Timer? _timer;
  int _current = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _startAutoPlay();
  }

  @override
  void didUpdateWidget(covariant HomeProductSlideshow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldIds = oldWidget.products.map((p) => p.id).join(',');
    final newIds = widget.products.map((p) => p.id).join(',');
    if (oldIds != newIds) {
      _current = 0;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
      _restartAutoPlay();
    }
  }

  void _startAutoPlay() {
    _timer?.cancel();
    if (widget.products.length <= 1) return;
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _nextSlide());
  }

  void _restartAutoPlay() {
    _timer?.cancel();
    _startAutoPlay();
  }

  void _goTo(int index) {
    if (!mounted || widget.products.isEmpty) return;
    final next = index % widget.products.length;
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    } else {
      setState(() => _current = next);
    }
    _restartAutoPlay();
  }

  void _nextSlide() {
    if (!mounted || widget.products.isEmpty) return;
    _goTo(_current + 1);
  }

  void _openProduct(Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(product: product),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.products.isEmpty) return const SizedBox.shrink();

    const slideH = 208.0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: const Color(0xFF171717),
          child: SizedBox(
            height: slideH,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: _pageController,
                  itemCount: widget.products.length,
                  onPageChanged: (i) => setState(() => _current = i),
                  itemBuilder: (_, i) => _Slide(
                    product: widget.products[i],
                    height: slideH,
                    onOpen: () => _openProduct(widget.products[i]),
                  ),
                ),
                if (widget.products.length > 1)
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(widget.products.length, (i) {
                        final active = i == _current;
                        return GestureDetector(
                          onTap: () => _goTo(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            margin: const EdgeInsets.only(left: 4),
                            width: active ? 16 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: active
                                  ? const Color(0xFFE53935)
                                  : Colors.white.withOpacity(0.4),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Slide extends StatelessWidget {
  final Product product;
  final double height;
  final VoidCallback onOpen;

  const _Slide({
    required this.product,
    required this.height,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final eyebrow = product.isFlashSale
        ? 'Flash Sale on China Shop Sourcing'
        : 'Featured on China Shop Sourcing';

    return GestureDetector(
      onTap: onOpen,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ProductImage(
            imagePath: product.image,
            width: double.infinity,
            height: height,
            fallbackIcon: Icons.shopping_bag_outlined,
            fallbackIconSize: 56,
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x33000000),
                  Color(0x33000000),
                  Color(0xB3000000),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow.toUpperCase(),
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
                ),
                const Spacer(),
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      'UGX ${product.finalPrice.toStringAsFixed(0)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (product.hasDiscount) ...[
                      const SizedBox(width: 8),
                      Text(
                        'UGX ${product.price.toStringAsFixed(0)}',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.6),
                          fontSize: 12,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ],
                  ],
                ),
                if (product.orderUnitLabel != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    product.orderUnitLabel!,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.85),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Material(
                  color: const Color(0xFFFFD600),
                  borderRadius: BorderRadius.circular(6),
                  child: InkWell(
                    onTap: onOpen,
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                      child: Text(
                        'Shop Now',
                        style: TextStyle(
                          color: Colors.black87,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
