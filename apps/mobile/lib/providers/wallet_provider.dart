import 'dart:async';
import 'package:flutter/foundation.dart';
import '../services/database_service.dart';
import '../services/firestore_service.dart';
import '../services/pikup_api_service.dart';
import '../services/iotec_service.dart';
import '../services/notification_service.dart';
import '../config/iotec_pay_config.dart';
import '../config/money.dart';
import '../utils/phone_launcher.dart';
import '../utils/referral_codes.dart';

class WalletProvider with ChangeNotifier {
  double _balance = 0.0;
  double _totalEarned = 0.0;
  double _totalWithdrawn = 0.0;
  List<Map<String, dynamic>> _transactions = [];
  List<Map<String, dynamic>> _withdrawals = [];
  bool _isLoading = false;
  int? _listeningUserId;
  StreamSubscription? _walletSub;
  StreamSubscription? _txnSub;

  double get balance => _balance;
  double get totalEarned => _totalEarned;
  double get totalWithdrawn => _totalWithdrawn;
  int feeFor(num amount) => MoneyRules.withdrawalFee(amount);
  List<Map<String, dynamic>> get transactions => _transactions;
  List<Map<String, dynamic>> get withdrawals => _withdrawals;
  bool get isLoading => _isLoading;

  List<Map<String, dynamic>> get referralBonuses => _transactions
      .where((t) => t['type']?.toString() == 'referral_bonus')
      .toList();

  final IoTecService _iotecService = IoTecService();

  Future<void> _refreshWithdrawalFee() async {}

  Future<void> _syncWalletFromApi(int userId) async {
    final api = PikUpApiService.instance;
    if (!api.isConfigured) return;

    try {
      final summary = await api.fetchWallet();
      if (summary == null) return;

      final db = await DatabaseService.instance.database;
      final balance = (summary['balance'] as num?)?.toDouble() ?? 0.0;
      final earned = (summary['totalEarned'] as num?)?.toDouble() ??
          (summary['total_earned'] as num?)?.toDouble() ??
          0.0;
      final withdrawn = (summary['totalWithdrawn'] as num?)?.toDouble() ??
          (summary['total_withdrawn'] as num?)?.toDouble() ??
          0.0;

      final existing = await db.query('wallets', where: 'user_id = ?', whereArgs: [userId]);
      if (existing.isEmpty) {
        await db.insert('wallets', {
          'user_id': userId,
          'balance': balance,
          'total_earned': earned,
          'total_withdrawn': withdrawn,
          'updated_at': DateTime.now().toIso8601String(),
        });
      } else {
        await db.update(
          'wallets',
          {
            'balance': balance,
            'total_earned': earned,
            'total_withdrawn': withdrawn,
            'updated_at': DateTime.now().toIso8601String(),
          },
          where: 'user_id = ?',
          whereArgs: [userId],
        );
      }

      _balance = balance;
      _totalEarned = earned;
      _totalWithdrawn = withdrawn;

      final txns = await api.fetchWalletTransactions();
      for (final txn in txns) {
        final orderId = txn['orderId'] ?? txn['order_id'];
        final type = txn['type']?.toString() ?? 'adjustment';
        final existingTxn = await db.query(
          'transactions',
          where: orderId == null
              ? 'user_id = ? AND type = ? AND description = ?'
              : 'user_id = ? AND order_id = ? AND type = ?',
          whereArgs: orderId == null
              ? [userId, type, txn['reference']?.toString() ?? type]
              : [userId, orderId, type],
        );
        if (existingTxn.isNotEmpty) continue;
        await db.insert('transactions', {
          'user_id': userId,
          if (orderId != null) 'order_id': orderId,
          'type': type,
          'amount': (txn['amount'] as num?)?.toDouble() ?? 0.0,
          'status': txn['status']?.toString() ?? 'completed',
          'description': txn['reference']?.toString() ?? type,
          'created_at': txn['createdAt']?.toString() ??
              txn['created_at']?.toString() ??
              DateTime.now().toIso8601String(),
        });
      }

      try {
        final withdrawals = await api.fetchMyWithdrawals();
        for (final w in withdrawals) {
          final reference = w['reference']?.toString();
          if (reference == null || reference.isEmpty) continue;
          final existing = await db.query(
            'withdrawals',
            where: 'reference = ?',
            whereArgs: [reference],
          );
          if (existing.isNotEmpty) continue;
          await db.insert('withdrawals', {
            'user_id': userId,
            'amount': (w['amount'] as num?)?.toDouble() ?? 0,
            'fee': (w['fee'] as num?)?.toDouble() ?? 0,
            'net_amount': (w['netAmount'] as num?)?.toDouble() ?? 0,
            'phone': w['phone']?.toString() ?? '',
            'status': w['status']?.toString() ?? 'processing',
            'reference': reference,
            'iotec_response': '',
            'created_at':
                w['createdAt']?.toString() ?? DateTime.now().toIso8601String(),
          });
        }
      } catch (e) {
        debugPrint('sync withdrawals from API: $e');
      }

      _transactions = await db.query(
        'transactions',
        where: 'user_id = ?',
        whereArgs: [userId],
        orderBy: 'created_at DESC',
        limit: 50,
      );
      notifyListeners();
    } catch (e) {
      debugPrint('Wallet API sync error: $e');
    }
  }

  Future<void> _pushWallet(int userId) async {
    final db = await DatabaseService.instance.database;
    final rows = await db.query('wallets', where: 'user_id = ?', whereArgs: [userId]);
    if (rows.isEmpty) return;
    await FirestoreService.instance.syncWallet(userId, Map<String, dynamic>.from(rows.first));
  }

  Future<void> _pushWithdrawal(String reference) async {
    final db = await DatabaseService.instance.database;
    final rows = await db.query('withdrawals', where: 'reference = ?', whereArgs: [reference]);
    if (rows.isEmpty) return;
    await FirestoreService.instance.syncWithdrawal(Map<String, dynamic>.from(rows.first));
  }

  /// Initialize or get wallet for user
  Future<void> initializeWallet(int userId) async {
    if (kIsWeb) return;

    try {
      final db = await DatabaseService.instance.database;

      // Check if wallet exists
      final wallets = await db.query(
        'wallets',
        where: 'user_id = ?',
        whereArgs: [userId],
      );

      if (wallets.isEmpty) {
        // Create wallet
        await db.insert('wallets', {
          'user_id': userId,
          'balance': 0.0,
          'total_earned': 0.0,
          'total_withdrawn': 0.0,
          'updated_at': DateTime.now().toIso8601String(),
        });
      }

      await loadWallet(userId);
      await _refreshWithdrawalFee();
      await _syncWalletFromApi(userId);
      await _pushWallet(userId);
      listenToWallet(userId);
    } catch (e) {
      debugPrint('Error initializing wallet: $e');
    }
  }

  /// Real-time wallet + transaction updates from Firestore.
  void listenToWallet(int userId) {
    if (kIsWeb || !FirestoreService.instance.isAvailable) return;
    if (_listeningUserId == userId && _walletSub != null) return;
    stopListening();
    _listeningUserId = userId;

    _walletSub = FirestoreService.instance.walletStream(userId).listen(
      (map) {
        if (map == null) return;
        _balance = (map['balance'] as num?)?.toDouble() ?? _balance;
        _totalEarned = (map['total_earned'] as num?)?.toDouble() ?? _totalEarned;
        _totalWithdrawn =
            (map['total_withdrawn'] as num?)?.toDouble() ?? _totalWithdrawn;
        notifyListeners();
      },
      onError: (e) => debugPrint('Wallet stream error: $e'),
    );

    _txnSub = FirestoreService.instance.transactionsStream(userId).listen(
      (maps) {
        if (maps.isEmpty) return;
        _transactions = maps;
        notifyListeners();
      },
      onError: (e) => debugPrint('Transactions stream error: $e'),
    );
  }

  void stopListening() {
    _walletSub?.cancel();
    _txnSub?.cancel();
    _walletSub = null;
    _txnSub = null;
    _listeningUserId = null;
  }

  /// Load wallet data. Resets balance to 0 if wallet doesn't exist yet
  /// to prevent stale data from a previous user session.
  Future<void> loadWallet(int userId) async {
    if (kIsWeb) return;

    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseService.instance.database;
      await _refreshWithdrawalFee();

      final wallets = await db.query(
        'wallets',
        where: 'user_id = ?',
        whereArgs: [userId],
      );

      if (wallets.isNotEmpty) {
        final wallet = wallets.first;
        _balance = (wallet['balance'] as num).toDouble();
        _totalEarned = (wallet['total_earned'] as num).toDouble();
        _totalWithdrawn = (wallet['total_withdrawn'] as num).toDouble();
      } else {
        // No wallet yet — reset to zero to avoid showing stale data
        _balance = 0.0;
        _totalEarned = 0.0;
        _totalWithdrawn = 0.0;
      }

      await _syncWalletFromApi(userId);

      // Load transactions
      _transactions = await db.query(
        'transactions',
        where: 'user_id = ?',
        whereArgs: [userId],
        orderBy: 'created_at DESC',
        limit: 50,
      );

      // Load withdrawals
      _withdrawals = await db.query(
        'withdrawals',
        where: 'user_id = ?',
        whereArgs: [userId],
        orderBy: 'created_at DESC',
        limit: 20,
      );
    } catch (e) {
      debugPrint('Error loading wallet: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  /// Add funds to wallet (called after order completion).
  /// Idempotent: skips if a transaction for the same orderId+type already exists.
  Future<bool> addFunds({
    required int userId,
    required int orderId,
    required double amount,
    required String type,
    required String description,
  }) async {
    if (kIsWeb) return false;

    try {
      final db = await DatabaseService.instance.database;

      bool success = false;
      await db.transaction((txn) async {
        // Idempotency check
        final existing = await txn.query('transactions',
            where: 'user_id = ? AND order_id = ? AND type = ?',
            whereArgs: [userId, orderId, type]);
        if (existing.isNotEmpty) {
          return; // Already credited — skip
        }

        // Ensure wallet exists
        final walletRows = await txn.query('wallets', where: 'user_id = ?', whereArgs: [userId]);
        if (walletRows.isEmpty) {
          await txn.insert('wallets', {
            'user_id': userId,
            'balance': 0.0,
            'total_earned': 0.0,
            'total_withdrawn': 0.0,
            'updated_at': DateTime.now().toIso8601String(),
          });
        }

        // Add transaction
        final txnId = await txn.insert('transactions', {
          'user_id': userId,
          'order_id': orderId,
          'type': type,
          'amount': amount,
          'status': 'completed',
          'description': description,
          'created_at': DateTime.now().toIso8601String(),
        });

        // Update wallet balance
        await txn.rawUpdate('''
          UPDATE wallets
          SET balance = balance + ?,
              total_earned = total_earned + ?,
              updated_at = ?
          WHERE user_id = ?
        ''', [amount, amount, DateTime.now().toIso8601String(), userId]);

        success = true;
        _lastTxnId = txnId;
      });

      await loadWallet(userId);
      await _pushWallet(userId);
      if (_lastTxnId != null) {
        final db = await DatabaseService.instance.database;
        final rows = await db.query(
          'transactions',
          where: 'id = ?',
          whereArgs: [_lastTxnId],
        );
        if (rows.isNotEmpty) {
          await FirestoreService.instance.syncTransaction(
            Map<String, dynamic>.from(rows.first),
          );
        }
      }
      return success;
    } catch (e) {
      debugPrint('Error adding funds: $e');
      return false;
    }
  }

  int? _lastTxnId;

  /// Request withdrawal.
  /// Idempotent: if a withdrawal with the same reference already exists, returns success.
  Future<Map<String, dynamic>> sendWithdrawalCode({
    required double amount,
    required String phone,
  }) async {
    final api = PikUpApiService.instance;
    if (!api.isConfigured) {
      return {'success': false, 'message': 'API is not configured'};
    }
    try {
      final result = await api.requestWithdrawalCode(
        amount: amount,
        phone: phone,
      );
      return {
        'success': true,
        'email': result?['email']?.toString() ?? '',
        'expiresInSeconds': (result?['expiresInSeconds'] as num?)?.toInt() ?? 60,
        'message': 'Code sent',
      };
    } catch (e) {
      return {
        'success': false,
        'message': e.toString().replaceFirst('Exception: ', ''),
      };
    }
  }

  /// Uses a transaction so that if the IoTec call fails after deduction, the balance is rolled back.
  Future<Map<String, dynamic>> requestWithdrawal({
    required int userId,
    required double amount,
    required String phone,
    double minWithdrawal = ReferralCodes.defaultMinWithdrawal,
    String? code,
  }) async {
    if (kIsWeb) {
      return {'success': false, 'message': 'Not available on web'};
    }

    await _refreshWithdrawalFee();

    // Prefer server-side IoTec disbursement (same as web) when API is up.
    final api = PikUpApiService.instance;
    if (api.isConfigured) {
      try {
        final settings = await api.fetchSettings();
        if (settings != null) {
          final apiMin = (settings['minWithdrawal'] as num?)?.toDouble();
          if (apiMin != null && apiMin > 0) minWithdrawal = apiMin;
        }

        if (amount > _balance) {
          return {'success': false, 'message': 'Insufficient balance'};
        }
        if (MoneyRules.exceedsMax(amount)) {
          return {
            'success': false,
            'message':
                'Maximum withdrawal is UGX ${MoneyRules.maxWithdrawal}',
          };
        }
        if (amount < minWithdrawal) {
          return {
            'success': false,
            'message':
                'Minimum withdrawal is UGX ${minWithdrawal.toStringAsFixed(0)}',
          };
        }
        final net = MoneyRules.withdrawalNet(amount);
        if (net <= 0) {
          return {
            'success': false,
            'message': 'Amount is too small after the withdrawal fee',
          };
        }

        final result = await api.requestWithdrawal(
          amount: amount,
          phone: phone,
          code: code,
        );
        await _syncWalletFromApi(userId);
        await loadWallet(userId);
        final paidNet = (result?['netAmount'] as num?)?.toDouble() ?? net.toDouble();
        final reference = result?['reference']?.toString() ?? '';
        final isMock = result?['mock'] == true;
        final status = result?['status']?.toString() ?? '';
        final pending = status == 'pending';
        await NotificationService.instance.notifyUser(
          userId: userId,
          title: pending
              ? '💸 Withdrawal requested'
              : isMock
                  ? '💸 Mock withdrawal'
                  : '💸 Withdrawal Initiated',
          body: pending
              ? 'Request for UGX ${paidNet.toStringAsFixed(0)} is waiting for admin approval.'
              : isMock
                  ? 'Mock payout of UGX ${paidNet.toStringAsFixed(0)} recorded.'
                  : 'UGX ${paidNet.toStringAsFixed(0)} is being sent to $phone.'
                      '${reference.isNotEmpty ? ' Ref: $reference' : ''}',
          channelId: 'seller_channel',
          data: {
            'type': pending ? 'withdrawal_pending' : 'withdrawal_initiated',
            'reference': reference,
            'click_action': 'FLUTTER_NOTIFICATION_CLICK',
          },
        );
        return {
          'success': true,
          'message': pending
              ? 'Request sent for admin approval. You will receive UGX ${paidNet.toStringAsFixed(0)} after the withdrawal fee.'
              : isMock
                  ? 'Mock payout of UGX ${paidNet.toStringAsFixed(0)} sent'
                  : 'Withdrawal initiated successfully',
          'reference': reference,
        };
      } catch (e) {
        return {
          'success': false,
          'message': e.toString().replaceFirst('Exception: ', ''),
        };
      }
    }

    if (amount > _balance) {
      return {'success': false, 'message': 'Insufficient balance'};
    }

    if (MoneyRules.exceedsMax(amount)) {
      return {
        'success': false,
        'message': 'Maximum withdrawal is UGX ${MoneyRules.maxWithdrawal}',
      };
    }

    if (amount < minWithdrawal) {
      return {
        'success': false,
        'message':
            'Minimum withdrawal is UGX ${minWithdrawal.toStringAsFixed(0)}',
      };
    }

    final netAmount = MoneyRules.withdrawalNet(amount);
    if (netAmount <= 0) {
      return {
        'success': false,
        'message': 'Amount is too small after the withdrawal fee',
      };
    }

    final normalizedPhone = PhoneLauncher.normalizeForMobileMoney(
      phone,
      sandboxTestPhone:
          IoTecPayConfig.useSandbox ? IoTecPayConfig.testPhone : null,
    );
    if (normalizedPhone.length < 10) {
      return {'success': false, 'message': 'Enter a valid mobile money number'};
    }

    try {
      final db = await DatabaseService.instance.database;
      await _refreshWithdrawalFee();
      final appliedFee = MoneyRules.withdrawalFee(amount);
      final netAmount = MoneyRules.withdrawalNet(amount);

      // Generate reference
      final reference = 'WD_${userId}_${DateTime.now().millisecondsSinceEpoch}';

      // Idempotency: check if this reference was already processed
      final existingWithdrawal = await db.query('withdrawals',
          where: 'reference = ?', whereArgs: [reference]);
      if (existingWithdrawal.isNotEmpty) {
        return {
          'success': true,
          'message': 'Withdrawal already initiated',
          'reference': reference,
        };
      }

      // Deduct from wallet within a transaction (so we can rollback if IoTec fails)
      await db.transaction((txn) async {
        await txn.rawUpdate('''
          UPDATE wallets
          SET balance = balance - ?,
              total_withdrawn = total_withdrawn + ?,
              updated_at = ?
          WHERE user_id = ?
        ''', [amount, amount, DateTime.now().toIso8601String(), userId]);

        // Record withdrawal
        await txn.insert('withdrawals', {
          'user_id': userId,
          'amount': amount,
          'fee': appliedFee,
          'net_amount': netAmount,
          'phone': normalizedPhone,
          'status': 'processing',
          'reference': reference,
          'iotec_response': '',
          'created_at': DateTime.now().toIso8601String(),
        });

        // Add transaction
        await txn.insert('transactions', {
          'user_id': userId,
          'type': 'withdrawal',
          'amount': -amount,
          'fee': appliedFee,
          'status': 'processing',
          'reference': reference,
          'description': 'Withdrawal to $normalizedPhone',
          'created_at': DateTime.now().toIso8601String(),
        });
      });

      // Initiate withdrawal via IoTec (outside transaction — external API call)
      final iotecResponse = await _iotecService.initiateWithdrawal(
        phoneNumber: normalizedPhone,
        amount: netAmount.toDouble(),
        reference: reference,
      );

      if (iotecResponse == null || iotecResponse['success'] == false) {
        // IoTec failed — rollback the wallet deduction
        final errorMsg = iotecResponse?['message'] ?? 'Withdrawal failed';
        await db.transaction((txn) async {
          await txn.rawUpdate('''
            UPDATE wallets
            SET balance = balance + ?,
                total_withdrawn = total_withdrawn - ?,
                updated_at = ?
            WHERE user_id = ?
          ''', [amount, amount, DateTime.now().toIso8601String(), userId]);
          await txn.update('withdrawals',
              {'status': 'failed', 'iotec_response': errorMsg},
              where: 'reference = ?', whereArgs: [reference]);
          await txn.update('transactions',
              {'status': 'failed'},
              where: 'reference = ?', whereArgs: [reference]);
        });
        await loadWallet(userId);
        await NotificationService.instance.notifyUser(
          userId: userId,
          title: '❌ Withdrawal Failed',
          body: errorMsg,
          channelId: 'orders_channel',
          data: {
            'type': 'withdrawal_failed',
            'reference': reference,
            'click_action': 'FLUTTER_NOTIFICATION_CLICK',
          },
        );
        return {'success': false, 'message': errorMsg};
      }

      // Update withdrawal with IoTec response
      await db.update('withdrawals',
          {'iotec_response': iotecResponse.toString()},
          where: 'reference = ?', whereArgs: [reference]);

      await loadWallet(userId);
      await _pushWallet(userId);
      await _pushWithdrawal(reference);

      await NotificationService.instance.notifyUser(
        userId: userId,
        title: '💸 Withdrawal Initiated',
        body:
            'UGX ${netAmount.toStringAsFixed(0)} is being sent to $normalizedPhone. Ref: $reference',
        channelId: 'orders_channel',
        data: {
          'type': 'withdrawal_initiated',
          'reference': reference,
          'click_action': 'FLUTTER_NOTIFICATION_CLICK',
        },
      );

      return {
        'success': true,
        'message': 'Withdrawal initiated successfully',
        'reference': reference,
      };
    } catch (e) {
      debugPrint('Error requesting withdrawal: $e');
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }

  /// Update withdrawal status
  Future<void> updateWithdrawalStatus(String reference, String status) async {
    if (kIsWeb) return;

    try {
      final db = await DatabaseService.instance.database;

      await db.update(
        'withdrawals',
        {
          'status': status,
          'processed_at': DateTime.now().toIso8601String(),
        },
        where: 'reference = ?',
        whereArgs: [reference],
      );

      await db.update(
        'transactions',
        {'status': status},
        where: 'reference = ?',
        whereArgs: [reference],
      );

      await _pushWithdrawal(reference);
      notifyListeners();
    } catch (e) {
      debugPrint('Error updating withdrawal status: $e');
    }
  }

  void resetSession() {
    stopListening();
    _balance = 0.0;
    _totalEarned = 0.0;
    _totalWithdrawn = 0.0;
    _transactions = [];
    _withdrawals = [];
    _isLoading = false;
    notifyListeners();
  }
}
