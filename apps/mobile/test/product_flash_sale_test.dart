import 'package:flutter_test/flutter_test.dart';
import 'package:pikup_mobile/models/product.dart';

void main() {
  group('Product flash sale parsing', () {
    test('isFlashSale defaults to discount presence when is_flash_sale missing', () {
      final p = Product.fromMap({
        'id': 1,
        'sync_id': 'sync1',
        'shop_id': 10,
        'category_id': 1,
        'name': 'Test',
        'description': 'd',
        'price': 100,
        'discount_price': 70,
        'image': 'img',
        'stock_quantity': 5,
        'is_promoted': 0,
        // 'is_flash_sale' intentionally missing
        'created_at': '2026-01-01T00:00:00.000Z',
        'shop_name': 'Shop',
        'category_name': 'Cat',
      });

      expect(p.hasDiscount, isTrue);
      expect(p.isFlashSale, isTrue);
    });

    test('isFlashSale false when is_flash_sale=0 even if discounted', () {
      final p = Product.fromMap({
        'id': 1,
        'sync_id': 'sync1',
        'shop_id': 10,
        'category_id': 1,
        'name': 'Test',
        'description': 'd',
        'price': 100,
        'discount_price': 70,
        'image': 'img',
        'stock_quantity': 5,
        'is_promoted': 0,
        'is_flash_sale': 0,
        'created_at': '2026-01-01T00:00:00.000Z',
        'shop_name': 'Shop',
        'category_name': 'Cat',
      });

      expect(p.hasDiscount, isTrue);
      expect(p.isFlashSale, isFalse);
    });

    test('isFlashSale false when discount_price is not lower than price', () {
      final p = Product.fromMap({
        'id': 1,
        'sync_id': 'sync1',
        'shop_id': 10,
        'category_id': 1,
        'name': 'Test',
        'description': 'd',
        'price': 100,
        'discount_price': 100,
        'image': 'img',
        'stock_quantity': 5,
        'is_promoted': 0,
        // missing is_flash_sale
        'created_at': '2026-01-01T00:00:00.000Z',
        'shop_name': 'Shop',
        'category_name': 'Cat',
      });

      expect(p.hasDiscount, isFalse);
      expect(p.isFlashSale, isFalse);
    });
  });
}

