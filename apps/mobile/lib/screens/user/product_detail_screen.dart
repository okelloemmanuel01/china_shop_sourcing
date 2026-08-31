import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';
import 'package:provider/provider.dart';
import '../../models/product.dart';
import '../../widgets/product_image.dart';
import '../../providers/cart_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/wishlist_provider.dart';
import '../../models/cart_item.dart';
import '../../services/navigation_service.dart';
import '../../utils/cart_shop_dialogs.dart';

class ProductDetailScreen extends StatefulWidget {
  final Product product;

  const ProductDetailScreen({super.key, required this.product});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  late int _quantity;
  bool _addingToCart = false;

  @override
  void initState() {
    super.initState();
    _quantity = widget.product.minOrderQuantity;
  }

  void _showCartMessage(String message, {Color? backgroundColor, SnackBarAction? action}) {
    final messengerContext = NavigationService.instance.context ?? context;
    if (!messengerContext.mounted) return;
    ScaffoldMessenger.of(messengerContext).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        action: action,
      ),
    );
  }

  Widget _buildProductImage(String imagePath) {
    return ProductImage(
      imagePath: imagePath,
      fallbackIconSize: 80,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: CustomScrollView(
        slivers: [
          _buildSliverAppBar(),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildProductInfo(),
                  const SizedBox(height: 24),
                  _buildPriceSection(),
                  const SizedBox(height: 24),
                  _buildQuantitySelector(),
                  const SizedBox(height: 24),
                  _buildDescriptionSection(),
                  const SizedBox(height: 24),
                  _buildSellerInfo(),
                  const SizedBox(height: 24),
                  _buildSpecifications(),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  Widget _buildSliverAppBar() {
    return SliverAppBar(
      expandedHeight: 300,
      floating: false,
      pinned: true,
      backgroundColor: context.pikup.accent,
      foregroundColor: Colors.white,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.grey[100]!,
                Colors.grey[200]!,
              ],
            ),
          ),
          child: widget.product.image != null && widget.product.image!.isNotEmpty
              ? _buildProductImage(widget.product.image!)
              : Icon(
                  _getProductIcon(widget.product.categoryName),
                  size: 100,
                  color: Colors.grey[400],
                ),
        ),
      ),
      actions: [
        Consumer<WishlistProvider>(
          builder: (context, wishlist, _) {
            final saved = wishlist.isWishlisted(widget.product.id);
            return IconButton(
              icon: Icon(
                saved ? Icons.favorite : Icons.favorite_border,
                color: saved ? Colors.red : Colors.white,
              ),
              onPressed: () => wishlist.toggle(widget.product),
            );
          },
        ),
        IconButton(
          icon: const Icon(Icons.share),
          onPressed: () {
            // Share product
          },
        ),
      ],
    );
  }

  Widget _buildProductInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.product.categoryName != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: context.pikup.accent.withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              widget.product.categoryName!,
              style: TextStyle(
                color: context.pikup.accent,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          widget.product.name,
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        if (widget.product.shopName != null)
          Row(
            children: [
              const Icon(
                Icons.store,
                size: 16,
                color: Colors.grey,
              ),
              const SizedBox(width: 4),
              Text(
                'Sold by ${widget.product.shopName}',
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 14,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildPriceSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.product.hasDiscount) ...[
                  Text(
                    'UGX ${widget.product.price.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 16,
                      decoration: TextDecoration.lineThrough,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  'UGX ${widget.product.finalPrice.toStringAsFixed(0)}${widget.product.pricePackLabel ?? ''}',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: widget.product.hasDiscount ? Colors.red : context.pikup.accent,
                  ),
                ),
                if (widget.product.orderUnitLabel != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    widget.product.orderUnitLabel!,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[700],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (widget.product.hasDiscount)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${((widget.product.price - widget.product.finalPrice) / widget.product.price * 100).round()}% OFF',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuantitySelector() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Quantity',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey[300]!),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: () {
                        if (_quantity > widget.product.minOrderQuantity) {
                          setState(() =>
                              _quantity = widget.product.adjustQuantity(_quantity, -1));
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        child: Icon(
                          Icons.remove,
                          size: 18,
                          color: context.pikup.accent,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      child: Text(
                        '$_quantity',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        setState(() =>
                            _quantity = widget.product.adjustQuantity(_quantity, 1));
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        child: Icon(
                          Icons.add,
                          size: 18,
                          color: context.pikup.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (widget.product.minOrderQuantity > 1) ...[
            const SizedBox(height: 10),
            Text(
              widget.product.isPackPriced
                  ? 'Sold in packs of ${widget.product.minOrderQuantity}. Plus adds another pack and the pack price.'
                  : 'Minimum order ${widget.product.minOrderQuantity}. You can increase by 1 and cannot go below this.',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDescriptionSection() {
    if (widget.product.description == null || widget.product.description!.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Description',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            widget.product.description!,
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey[700],
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSellerInfo() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: context.pikup.accent.withOpacity(0.1),
              borderRadius: BorderRadius.circular(25),
            ),
            child: Icon(
              Icons.store,
              color: context.pikup.accent,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.product.shopName ?? 'China Shop Sourcing Store',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.star,
                      size: 16,
                      color: Colors.amber[600],
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      '4.8 (120 reviews)',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          OutlinedButton(
            onPressed: () {
              // View seller profile
            },
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: context.pikup.accent),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'View Store',
              style: TextStyle(color: context.pikup.accent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpecifications() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Product Details',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          _buildSpecRow('Category', widget.product.categoryName ?? 'General'),
          _buildSpecRow('SKU', 'CS${widget.product.id}'),
        ],
      ),
    );
  }

  Widget _buildSpecRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: Consumer<WishlistProvider>(
                builder: (context, wishlist, _) {
                  final saved = wishlist.isWishlisted(widget.product.id);
                  return OutlinedButton(
                    onPressed: () async {
                      await wishlist.toggle(widget.product);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(saved
                              ? 'Removed from wishlist'
                              : 'Added to wishlist'),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      side: BorderSide(color: context.pikup.accent),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          saved ? Icons.favorite : Icons.favorite_border,
                          color: saved ? Colors.red : context.pikup.accent,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          saved ? 'Saved' : 'Wishlist',
                          style: TextStyle(
                            color: saved ? Colors.red : context.pikup.accent,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _addingToCart ? null : () => _addToCart(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.pikup.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _addingToCart
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.shopping_cart),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Add to Cart • UGX ${widget.product.lineTotal(_quantity).toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getProductIcon(String? categoryName) {
    switch (categoryName) {
      case 'Electronics':
        return Icons.smartphone;
      case 'Fashion':
        return Icons.checkroom;
      case 'Books':
        return Icons.menu_book;
      case 'Food & Beverages':
        return Icons.fastfood;
      case 'Health & Beauty':
        return Icons.spa;
      case 'Sports':
        return Icons.sports_soccer;
      default:
        return Icons.shopping_bag;
    }
  }

  Future<void> _addToCart(BuildContext context) async {
    if (_addingToCart) return;
    setState(() => _addingToCart = true);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final cartProvider = Provider.of<CartProvider>(context, listen: false);

    try {
      if (!authProvider.isAuthenticated || authProvider.user?.id == null) {
        await Navigator.pushNamed(context, '/login');
        if (!mounted) return;
        if (!authProvider.isAuthenticated || authProvider.user?.id == null) {
          _showCartMessage(
            'Sign in to add items to your cart',
            backgroundColor: Colors.orange,
          );
          return;
        }
      }

      await authProvider.ensureApiProfileSynced();
      final userId = authProvider.user?.id;
      if (userId == null) {
        _showCartMessage(
          'Could not verify your account. Please sign in again.',
          backgroundColor: Colors.red,
        );
        return;
      }

      final cartItem = CartItem(
        id: DateTime.now().millisecondsSinceEpoch,
        userId: userId,
        productId: widget.product.cartProductKey,
        catalogProductId: widget.product.catalogProductId,
        productName: widget.product.name,
        price: widget.product.finalPrice,
        quantity: _quantity,
        addedAt: DateTime.now(),
        image: widget.product.image,
        shopId: widget.product.shopId,
        shopName: widget.product.shopName,
        orderUnit: widget.product.orderUnit,
        orderQuantity: widget.product.orderQuantity,
      );

      final success = await cartProvider.addToCart(cartItem);

      if (!mounted) return;

      if (success) {
        NavigationService.instance.showCartSnackBar(widget.product.name);
        return;
      }

      final shopName = await cartProvider.getCurrentCartShopName();
      if (!mounted) return;

      if (shopName != null) {
        await showDifferentShopAddDialog(
          context,
          currentShopName: shopName,
          onClearAndAdd: () async {
            await cartProvider.clearCart();
            final added = await cartProvider.addToCart(cartItem);
            if (added) {
              NavigationService.instance.showCartSnackBar(widget.product.name);
            }
          },
        );
        return;
      }

      _showCartMessage(
        cartProvider.lastError ?? 'Could not add to cart',
        backgroundColor: Colors.red,
      );
    } catch (e) {
      debugPrint('Add to cart error: $e');
      if (!mounted) return;
      _showCartMessage(
        'Could not add to cart. Please try again.',
        backgroundColor: Colors.red,
      );
    } finally {
      if (mounted) {
        setState(() => _addingToCart = false);
      }
    }
  }
}