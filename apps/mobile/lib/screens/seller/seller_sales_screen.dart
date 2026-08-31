import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../../theme/pikup_colors.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/shop_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/database_service.dart';
import '../../widgets/withdrawal_panel.dart';
import '../../config/money.dart';

class SellerSalesScreen extends StatefulWidget {
  const SellerSalesScreen({super.key});

  @override
  State<SellerSalesScreen> createState() => _SellerSalesScreenState();
}

class _SellerSalesScreenState extends State<SellerSalesScreen> {
  String _selectedPeriod = 'This Month';
  double _totalSales = 0.0;
  int _totalOrders = 0;
  List<Map<String, dynamic>> _recentSales = [];
  bool _isLoading = true;

  final List<String> _periods = [
    'Today',
    'This Week',
    'This Month',
    'Last Month',
    'This Year',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureShopAndLoad();
      final userId = context.read<AuthProvider>().user?.id;
      if (userId != null) {
        context.read<WalletProvider>().loadWallet(userId);
      }
    });
  }

  Future<void> _ensureShopAndLoad() async {
    final auth = context.read<AuthProvider>();
    final shopProvider = context.read<ShopProvider>();
    if (shopProvider.currentShop == null && auth.user?.id != null) {
      await shopProvider.loadShopForSeller(
        auth.user!.id!,
        email: auth.user!.email,
        name: auth.user!.name,
      );
    }
    if (!mounted) return;
    await _loadSalesData();
  }

  Future<void> _loadSalesData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    final shopProvider = Provider.of<ShopProvider>(context, listen: false);

    if (shopProvider.currentShop == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      if (kIsWeb) {
        if (!mounted) return;
        setState(() {
          _totalSales = 0.0;
          _totalOrders = 0;
          _recentSales = [];
          _isLoading = false;
        });
        return;
      }

      final db = await DatabaseService.instance.database;
      final shopId = shopProvider.currentShop!.id!;

      // Product sales (90%) only after delivery confirmed — matches web wallet timing.
      // Delivery fees are shown via wallet balance, not this product sum.
      final salesRows = await db.rawQuery('''
        SELECT SUM(oi.price * oi.quantity * 0.90) as total_sales,
               COUNT(DISTINCT o.id) as total_orders
        FROM order_items oi
        INNER JOIN orders o ON oi.order_id = o.id
        WHERE oi.shop_id = ? AND o.order_status = 'delivered'
      ''', [shopId]);

      if (salesRows.isNotEmpty && salesRows.first['total_sales'] != null) {
        _totalSales = (salesRows.first['total_sales'] as num).toDouble();
        _totalOrders = (salesRows.first['total_orders'] as int?) ?? 0;
      }

      // Add paid delivery fees for this shop's delivered/paid-fee orders.
      final feeRows = await db.rawQuery('''
        SELECT SUM(COALESCE(o.delivery_fee_amount, 0)) as fees
        FROM orders o
        INNER JOIN order_items oi ON oi.order_id = o.id
        WHERE oi.shop_id = ?
          AND o.delivery_fee_status = 'paid'
      ''', [shopId]);
      if (feeRows.isNotEmpty && feeRows.first['fees'] != null) {
        _totalSales += (feeRows.first['fees'] as num).toDouble();
      }

      // Get recent sales for this shop
      final recentSalesRows = await db.rawQuery('''
        SELECT o.id, o.created_at, o.order_status,
               oi.product_name, oi.price, oi.quantity,
               (oi.price * oi.quantity) as amount
        FROM order_items oi
        INNER JOIN orders o ON oi.order_id = o.id
        WHERE oi.shop_id = ? AND o.order_status = 'delivered'
        ORDER BY o.created_at DESC
        LIMIT 10
      ''', [shopId]);

      _recentSales = recentSalesRows.map((row) => {
        'orderId': '#ORD${row['id']}',
        'product': row['product_name'],
        'amount': (row['amount'] as num).toDouble(),
        'sellerEarnings': (row['amount'] as num).toDouble() * MoneyRules.sellerSaleRate,
        'adminCommission': (row['amount'] as num).toDouble() * MoneyRules.adminWalletRate,
        'date': row['created_at'].toString().split(' ')[0],
        'status': row['order_status'],
      }).toList();

      if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      debugPrint('Error loading sales data: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final shop = context.watch<ShopProvider>().currentShop;
    if (shop == null) {
      return Scaffold(
        backgroundColor: Colors.grey[50],
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Shop is still loading...'),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _ensureShopAndLoad,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Header with Period Selector
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Sales Analytics',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  DropdownButton<String>(
                    value: _selectedPeriod,
                    items: _periods.map((period) {
                      return DropdownMenuItem<String>(
                        value: period,
                        child: Text(period),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setState(() {
                        _selectedPeriod = value!;
                        _loadSalesData();
                      });
                    },
                  ),
                ],
              ),
            ),

            // Sales Summary Cards
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _buildSummaryCard(
                          'Total Sales',
                          'UGX ${_totalSales.toStringAsFixed(0)}',
                          Icons.trending_up,
                          Colors.green,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildSummaryCard(
                          'Total Orders',
                          _totalOrders.toString(),
                          Icons.shopping_bag,
                          Colors.blue,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Consumer<WalletProvider>(
                    builder: (context, wallet, _) {
                      final pending = wallet.withdrawals
                          .where((w) =>
                              w['status'] == 'processing' ||
                              w['status'] == 'pending')
                          .fold<double>(
                            0,
                            (sum, w) =>
                                sum + ((w['amount'] as num?)?.toDouble() ?? 0),
                          );
                      return Row(
                        children: [
                          Expanded(
                            child: _buildSummaryCard(
                              'Wallet Balance',
                              'UGX ${wallet.balance.toStringAsFixed(0)}',
                              Icons.account_balance_wallet,
                              context.pikup.accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildSummaryCard(
                              'Pending Withdrawals',
                              'UGX ${pending.toStringAsFixed(0)}',
                              Icons.pending,
                              context.pikup.accent,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Consumer<AuthProvider>(
                builder: (context, auth, _) {
                  final userId = auth.user?.id;
                  if (userId == null) return const SizedBox.shrink();
                  return WithdrawalPanel(
                    userId: userId,
                    defaultPhone: auth.user?.phone,
                    requireEmailCode: true,
                  );
                },
              ),
            ),

            const SizedBox(height: 8),

            // Recent Sales
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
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
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Recent Sales',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _recentSales.length,
                    separatorBuilder: (context, index) => Divider(
                      height: 1,
                      color: Colors.grey[200],
                    ),
                    itemBuilder: (context, index) {
                      final sale = _recentSales[index];
                      return _buildSaleItem(sale);
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(String title, String value, IconData icon, Color color) {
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
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              color: color,
              size: 24,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSaleItem(Map<String, dynamic> sale) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _getSaleStatusColor(sale['status']).withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.shopping_bag,
              color: _getSaleStatusColor(sale['status']),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sale['product'],
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
                Text(
                  '${sale['orderId']} • ${sale['date']}',
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'UGX ${sale['amount'].toStringAsFixed(0)}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              Text(
                'Your Earnings: ${sale['sellerEarnings'].toStringAsFixed(0)}',
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _getSaleStatusColor(String status) {
    switch (status) {
      case 'completed':
        return Colors.green;
      case 'pending':
        return context.pikup.accent;
      default:
        return Colors.grey;
    }
  }
}