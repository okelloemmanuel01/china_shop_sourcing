import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/cart_provider.dart';
import '../theme/pikup_colors.dart';
import 'cart_shop_validation.dart';

Future<bool> ensureSingleShopCart(BuildContext context) async {
  final validation =
      await context.read<CartProvider>().validateSingleShop();
  if (validation.isValid) return true;
  await showMixedShopCartDialog(context, validation);
  return false;
}

Future<void> showMixedShopCartDialog(
  BuildContext context,
  SingleShopValidation validation,
) {
  final shops = validation.shopNames.join(', ');
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.storefront_outlined, color: Colors.orange),
          SizedBox(width: 10),
          Expanded(child: Text('One shop per order')),
        ],
      ),
      content: Text(
        'Your cart has items from multiple shops ($shops). '
        'Please keep products from only one shop before checkout.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Review cart'),
        ),
        TextButton(
          onPressed: () async {
            await context.read<CartProvider>().clearCart();
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Clear cart', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );
}

Future<void> showDifferentShopAddDialog(
  BuildContext context, {
  required String currentShopName,
  required VoidCallback onClearAndAdd,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Different shop'),
      content: Text(
        'Your cart already has items from $currentShopName. '
        'You can only order from one shop at a time. '
        'Clear your cart to add items from another shop.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Keep current cart'),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(ctx);
            onClearAndAdd();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: context.pikup.accent,
            foregroundColor: Colors.white,
          ),
          child: const Text('Clear & add'),
        ),
      ],
    ),
  );
}
