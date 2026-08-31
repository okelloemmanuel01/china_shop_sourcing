import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../models/cart_item.dart';
import '../../models/product.dart';
import '../../widgets/product_thumbnail.dart';
import '../../utils/cart_shop_validation.dart';
import '../../utils/cart_shop_dialogs.dart';
import '../../widgets/cart_same_shop_suggestions.dart';
import 'checkout_screen.dart';
import '../../theme/pikup_colors.dart';

class StandaloneCartScreen extends StatefulWidget {
  const StandaloneCartScreen({super.key});

  @override
  State<StandaloneCartScreen> createState() => _StandaloneCartScreenState();
}

class _StandaloneCartScreenState extends State<StandaloneCartScreen> {
  SingleShopValidation? _shopValidation;
  int _lastCartSignature = -1;
  int _previousItemCount = 0;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCart());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadCart() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final cartProvider = Provider.of<CartProvider>(context, listen: false);
    if (authProvider.user != null) {
      await cartProvider.loadCart(authProvider.user!.id!);
      if (!mounted) return;
      _previousItemCount = cartProvider.items.length;
      await _refreshShopValidation(cartProvider);
    }
  }

  Future<void> _refreshShopValidation(CartProvider cartProvider) async {
    final validation = await cartProvider.validateSingleShop();
    if (!mounted) return;
    setState(() => _shopValidation = validation);
  }

  Product? _productForCartItem(CartItem item) {
    try {
      final products = context.read<ProductProvider>().products;
      for (final p in products) {
        if (p.id == item.productId) return p;
      }
    } catch (_) {}
    return null;
  }

  int _cartSignature(CartProvider cart) {
    return Object.hash(
      cart.itemCount,
      Object.hashAll(
        cart.items.map((i) => Object.hash(i.id, i.productId, i.quantity, i.shopId)),
      ),
    );
  }

  void _scrollToTopIfNeeded(int lineItemCount) {
    if (lineItemCount <= _previousItemCount) {
      _previousItemCount = lineItemCount;
      return;
    }
    _previousItemCount = lineItemCount;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _goToCheckout() async {
    final ok = await ensureSingleShopCart(context);
    if (!ok || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const CheckoutScreen()),
    );
    await _loadCart();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Shopping Cart'),
        elevation: 0,
      ),
      body: Consumer<CartProvider>(
        builder: (context, cartProvider, child) {
          final signature = _cartSignature(cartProvider);
          if (signature != _lastCartSignature) {
            final previous = _lastCartSignature;
            _lastCartSignature = signature;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _refreshShopValidation(cartProvider);
              if (previous != -1) {
                _scrollToTopIfNeeded(cartProvider.items.length);
              } else {
                _previousItemCount = cartProvider.items.length;
              }
            });
          }

          if (cartProvider.isLoading) {
            return Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(context.pikup.accent),
              ),
            );
          }

          if (cartProvider.items.isEmpty) {
            return _buildEmptyCart();
          }

          final items = List<CartItem>.from(cartProvider.items);

          return Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    if (_shopValidation != null && !_shopValidation!.isValid)
                      SliverToBoxAdapter(child: _buildMixedShopBanner()),
                    if (_shopValidation != null &&
                        _shopValidation!.isValid &&
                        _shopValidation!.shopName != null)
                      SliverToBoxAdapter(
                          child: _buildShopBanner(_shopValidation!.shopName!)),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      sliver: SliverList(
                        key: ValueKey('cart-items-$signature'),
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final item = items[index];
                            return _buildCartItem(item, cartProvider);
                          },
                          childCount: items.length,
                        ),
                      ),
                    ),
                    const SliverToBoxAdapter(child: CartSameShopSuggestions()),
                  ],
                ),
              ),
              _buildCartSummary(cartProvider),
            ],
          );
        },
      ),
    );
  }

  Widget _buildShopBanner(String shopName) {
    final c = context.pikup;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.accent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.accent.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(Icons.storefront, color: c.accent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Ordering from $shopName',
              style: TextStyle(fontWeight: FontWeight.w600, color: c.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMixedShopBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.orange.shade800),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Your cart has items from multiple shops. Remove extras or clear the cart before checkout.',
              style: TextStyle(color: Colors.orange.shade900, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCart() {
    final c = context.pikup;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: c.accent.withOpacity(0.15),
                borderRadius: BorderRadius.circular(50),
                border: context.isDarkMode
                    ? Border.all(color: c.cardBorder)
                    : null,
              ),
              child: Icon(
                Icons.shopping_cart_outlined,
                size: 80,
                color: c.accent,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Your Cart is Empty',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Add some products to get started',
              style: TextStyle(
                fontSize: 16,
                color: c.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: c.accent,
                foregroundColor: c.onAccent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Continue Shopping',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCartItem(CartItem item, CartProvider cartProvider) {
    final c = context.pikup;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(20),
        border: context.isDarkMode ? Border.all(color: c.cardBorder) : null,
        boxShadow: context.isDarkMode
            ? null
            : [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            ProductThumbnail(
              imagePath: item.image,
              size: 80,
              borderRadius: const BorderRadius.all(Radius.circular(16)),
            ),
            const SizedBox(width: 16),
            
            // Product Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.productName,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: c.textPrimary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'UGX ${item.price.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontSize: 16,
                      color: c.accent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  
                  // Quantity Controls
                  Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: c.surfaceMuted,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.cardBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              onTap: () {
                                final product = _productForCartItem(item);
                                final step = product?.orderStep ?? 1;
                                final min = product?.minOrderQuantity ?? 1;
                                final next = item.quantity - step;
                                if (next < min) return;
                                cartProvider.updateQuantity(
                                  item.id!,
                                  next,
                                );
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                child: Icon(
                                  Icons.remove,
                                  size: 18,
                                  color: c.accent,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              child: Text(
                                '${item.quantity}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: c.textPrimary,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                final product = _productForCartItem(item);
                                final step = product?.orderStep ?? 1;
                                cartProvider.updateQuantity(
                                  item.id!,
                                  item.quantity + step,
                                );
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                child: Icon(
                                  Icons.add,
                                  size: 18,
                                  color: c.accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      
                      // Remove Button
                      InkWell(
                        onTap: () {
                          _showRemoveDialog(context, item, cartProvider);
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCartSummary(CartProvider cartProvider) {
    final c = context.pikup;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(32),
        ),
        border: context.isDarkMode
            ? const Border(top: BorderSide(color: PikUpPalette.blackBorder))
            : null,
        boxShadow: context.isDarkMode
            ? null
            : [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.15),
                  blurRadius: 20,
                  offset: const Offset(0, -8),
                ),
              ],
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Handle bar
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.iconMuted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            
            // Order Summary Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: c.accent.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.receipt_long,
                    color: c.accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Order Summary',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            
            // Price breakdown
            _buildPriceRow('Subtotal', 'UGX ${cartProvider.totalAmount.toStringAsFixed(0)}'),
            const SizedBox(height: 12),
            Container(
              height: 1,
              color: c.cardBorder,
            ),
            const SizedBox(height: 12),
            _buildPriceRow(
              'Total',
              'UGX ${cartProvider.totalAmount.toStringAsFixed(0)}',
              isTotal: true,
            ),
            const SizedBox(height: 24),
            
            // Checkout Button
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _goToCheckout,
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.accent,
                  foregroundColor: c.onAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.shopping_bag),
                    const SizedBox(width: 12),
                    Text(
                      'Checkout (${cartProvider.itemCount} items)',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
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

  Widget _buildPriceRow(String label, String value, {bool isTotal = false}) {
    final c = context.pikup;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isTotal ? 18 : 16,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
            color: isTotal ? c.textPrimary : c.textSecondary,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isTotal ? 18 : 16,
            fontWeight: FontWeight.bold,
            color: isTotal ? c.accent : c.textPrimary,
          ),
        ),
      ],
    );
  }

  void _showRemoveDialog(BuildContext context, CartItem item, CartProvider cartProvider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Text('Remove Item'),
        content: Text('Are you sure you want to remove "${item.productName}" from your cart?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              cartProvider.removeFromCart(item.id!);
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}