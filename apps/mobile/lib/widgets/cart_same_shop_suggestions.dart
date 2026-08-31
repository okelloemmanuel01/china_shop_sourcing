import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/product.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/product_provider.dart';
import '../models/cart_item.dart';
import '../services/navigation_service.dart';
import '../theme/pikup_colors.dart';
import '../widgets/product_thumbnail.dart';
import '../utils/cart_shop_dialogs.dart';

class CartSameShopSuggestions extends StatefulWidget {
  const CartSameShopSuggestions({super.key});

  @override
  State<CartSameShopSuggestions> createState() =>
      _CartSameShopSuggestionsState();
}

class _CartSameShopSuggestionsState extends State<CartSameShopSuggestions> {
  List<Product> _suggestions = [];
  bool _loading = true;
  String? _shopName;
  int _lastCartSignature = -1;
  int _lastCatalogSignature = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  int _cartSignature(CartProvider cart) {
    return Object.hash(
      cart.itemCount,
      Object.hashAll(cart.items.map((i) => Object.hash(i.productId, i.shopId))),
    );
  }

  int _catalogSignature(ProductProvider products) {
    return Object.hash(
      products.products.length,
      Object.hashAll(
        products.products.take(40).map((p) => Object.hash(p.id, p.shopId)),
      ),
    );
  }

  Future<void> _load() async {
    final cart = context.read<CartProvider>();
    final products = context.read<ProductProvider>();
    final validation = await cart.validateSingleShop();
    if (!mounted) return;

    if (!validation.isValid || validation.shopId == null) {
      setState(() {
        _loading = false;
        _suggestions = [];
        _shopName = null;
      });
      return;
    }

    final suggestions = await cart.getSameShopSuggestions(
      catalog: products.products,
    );
    if (!mounted) return;
    setState(() {
      _shopName = validation.shopName;
      _suggestions = suggestions;
      _loading = false;
    });
  }

  Future<void> _addProduct(Product product) async {
    final auth = context.read<AuthProvider>();
    final cart = context.read<CartProvider>();
    if (auth.user == null) return;

    final cartItem = CartItem(
      userId: auth.user!.id!,
      productId: product.cartProductKey,
      catalogProductId: product.catalogProductId,
      productName: product.name,
      price: product.finalPrice,
      quantity: product.minOrderQuantity,
      addedAt: DateTime.now(),
      image: product.image,
      shopId: product.shopId,
      shopName: product.shopName ?? _shopName,
      orderUnit: product.orderUnit,
      orderQuantity: product.orderQuantity,
    );

    final success = await cart.addToCart(cartItem);
    if (!mounted) return;

    if (success) {
      NavigationService.instance.showCartSnackBar(product.name);
      _removeAddedSuggestion(product);
      return;
    }

    final shopName = await cart.getCurrentCartShopName() ?? _shopName;
    if (!mounted || shopName == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(cart.lastError ?? 'Could not add to cart'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    await showDifferentShopAddDialog(
      context,
      currentShopName: shopName,
      onClearAndAdd: () async {
        await cart.clearCart();
        final added = await cart.addToCart(cartItem);
        if (mounted && added) {
          NavigationService.instance.showCartSnackBar(product.name);
          _removeAddedSuggestion(product);
        }
      },
    );
  }

  void _removeAddedSuggestion(Product product) {
    setState(() {
      _suggestions.removeWhere(
        (p) =>
            p.cartProductKey == product.cartProductKey ||
            (p.catalogProductId != null &&
                p.catalogProductId == product.catalogProductId),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final products = context.watch<ProductProvider>();
    final cartSig = _cartSignature(cart);
    final catalogSig = _catalogSignature(products);
    if (cartSig != _lastCartSignature || catalogSig != _lastCatalogSignature) {
      _lastCartSignature = cartSig;
      _lastCatalogSignature = catalogSig;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }

    if (cart.items.isEmpty) return const SizedBox.shrink();

    if (_loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: context.pikup.accent,
            ),
          ),
        ),
      );
    }

    if (_suggestions.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              Icon(Icons.add_shopping_cart, size: 18, color: context.pikup.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _shopName != null
                      ? 'Add more from $_shopName'
                      : 'Add more from this shop',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 16, bottom: 4),
          child: Text(
            'You can only order from one shop at a time — here are more items from this shop',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ),
        SizedBox(
          height: 168,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            itemCount: _suggestions.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, index) {
              final product = _suggestions[index];
              return _SuggestionCard(
                product: product,
                onAdd: () => _addProduct(product),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  final Product product;
  final VoidCallback onAdd;

  const _SuggestionCard({
    required this.product,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 130,
      child: Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.grey.shade200),
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: ProductThumbnail(
                  imagePath: product.image,
                  size: 56,
                  borderRadius: const BorderRadius.all(Radius.circular(10)),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                product.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'UGX ${product.finalPrice.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: context.pikup.accent,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: onAdd,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: context.pikup.accent.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.add,
                        size: 18,
                        color: context.pikup.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
