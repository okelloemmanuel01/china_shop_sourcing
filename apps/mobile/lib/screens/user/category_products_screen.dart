import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';
import 'package:provider/provider.dart';
import '../../models/category.dart' as models;
import '../../widgets/product_image.dart';
import '../../models/product.dart';
import '../../providers/product_provider.dart';
import 'product_detail_screen.dart';

class CategoryProductsScreen extends StatefulWidget {
  final models.Category category;

  const CategoryProductsScreen({super.key, required this.category});

  @override
  State<CategoryProductsScreen> createState() => _CategoryProductsScreenState();
}

class _CategoryProductsScreenState extends State<CategoryProductsScreen> {
  List<Product> _categoryProducts = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadCategoryProducts();
  }

  Future<void> _loadCategoryProducts() async {
    setState(() => _isLoading = true);
    
    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    
    // Ensure products are loaded first
    await productProvider.loadProducts();
    
    // Filter products by category name
    final allProducts = productProvider.products;
    _categoryProducts = allProducts.where((product) => 
      product.categoryName == widget.category.name
    ).toList();
    
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        toolbarHeight: 56,
        title: Text(
          widget.category.name,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        backgroundColor: context.pikup.accent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Consumer<ProductProvider>(
        builder: (context, productProvider, child) {
          // Update category products when provider changes
          final allProducts = productProvider.products;
          final categoryProducts = allProducts.where((product) => 
            product.categoryName == widget.category.name
          ).toList();
          
          if (productProvider.isLoading) {
            return Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(context.pikup.accent),
              ),
            );
          }
          
          return RefreshIndicator(
            onRefresh: () async {
              await productProvider.loadProducts();
            },
            child: categoryProducts.isEmpty
                ? _buildEmptyState()
                : _buildProductsList(categoryProducts),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: context.pikup.accent.withOpacity(0.1),
                borderRadius: BorderRadius.circular(50),
              ),
              child: Icon(
                _getCategoryIcon(widget.category.name),
                size: 60,
                color: context.pikup.accent,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'No Products in ${widget.category.name}',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Products in this category will appear here when sellers add them.',
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () async {
                final productProvider = Provider.of<ProductProvider>(context, listen: false);
                await productProvider.loadProducts();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: context.pikup.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('Refresh'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductsList(List<Product> categoryProducts) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          sliver: SliverToBoxAdapter(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${categoryProducts.length} Products Found',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: context.pikup.accent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    widget.category.name,
                    style: TextStyle(
                      color: context.pikup.accent,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.all(14),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.74,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => _buildProductCard(
                  categoryProducts[index]),
              childCount: categoryProducts.length,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProductCard(Product product) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ProductDetailScreen(product: product),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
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
            // Product Image
            Expanded(
              flex: 3,
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.grey[100]!,
                          Colors.grey[200]!,
                        ],
                      ),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(14),
                      ),
                    ),
                    child: product.image != null && product.image!.isNotEmpty
                        ? ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(14),
                            ),
                            child: _buildProductImage(product.image!),
                          )
                        : Icon(
                            _getProductIcon(product.categoryName),
                            size: 54,
                            color: Colors.grey[400],
                          ),
                  ),
                  if (product.hasDiscount)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${((product.price - product.finalPrice) / product.price * 100).round()}% OFF',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            
            // Product Info
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    if (product.shopName != null)
                      Text(
                        product.shopName!,
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontSize: 12,
                        ),
                      ),
                    const Spacer(),
                    if (product.orderUnitLabel != null)
                      Text(
                        product.orderUnitLabel!,
                        style: TextStyle(
                          color: Colors.grey[700],
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (product.hasDiscount) ...[
                          Text(
                            'UGX ${product.price.toStringAsFixed(0)}',
                            style: const TextStyle(
                              decoration: TextDecoration.lineThrough,
                              color: Colors.grey,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            'UGX ${product.finalPrice.toStringAsFixed(0)}',
                            style: TextStyle(
                              color: product.hasDiscount ? Colors.red : Colors.black87,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildProductImage(String imagePath) {
    return ProductImage(imagePath: imagePath);
  }

  IconData _getCategoryIcon(String categoryName) {
    switch (categoryName) {
      case 'Electronics':
        return Icons.devices;
      case 'Fashion':
        return Icons.checkroom;
      case 'Books':
        return Icons.menu_book;
      case 'Food & Beverages':
        return Icons.restaurant;
      case 'Wines & Spirits':
        return Icons.wine_bar;
      case 'Health & Beauty':
        return Icons.spa;
      case 'Sports':
        return Icons.sports_soccer;
      case 'Home & Garden':
        return Icons.home;
      case 'Stationery':
        return Icons.edit;
      default:
        return Icons.category;
    }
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
      case 'Wines & Spirits':
        return Icons.wine_bar;
      case 'Health & Beauty':
        return Icons.spa;
      case 'Sports':
        return Icons.sports_soccer;
      default:
        return Icons.shopping_bag;
    }
  }
}