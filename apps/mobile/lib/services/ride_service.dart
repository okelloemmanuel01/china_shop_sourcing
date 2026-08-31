import 'dart:math';
import 'package:sqflite/sqflite.dart';
import '../models/ride.dart';
import '../models/user.dart';
import 'database_service.dart';
import 'settings_service.dart';

class RideService {
  static final RideService instance = RideService._init();
  RideService._init();

  /// Calculate distance between two coordinates in km (Haversine formula)
  static double calculateDistance(
    double lat1, double lng1, double lat2, double lng2) {
    const R = 6371.0;
    final dLat = _toRad(lat2 - lat1);
    final dLng = _toRad(lng2 - lng1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(lat1)) * cos(_toRad(lat2)) *
        sin(dLng / 2) * sin(dLng / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return R * c;
  }

  static double _toRad(double deg) => deg * pi / 180;

  /// Create a new ride request
  Future<Ride?> createRide(Ride ride) async {
    final db = await DatabaseService.instance.database;
    final insertMap = ride.toMap()..remove('id');
    final id = await db.insert('rides', insertMap);
    return ride.copyWith(id: id);
  }

  /// Delete a ride (used to clean up if Firestore push fails)
  Future<void> deleteRide(int id) async {
    final db = await DatabaseService.instance.database;
    await db.delete('rides', where: 'id = ?', whereArgs: [id]);
  }

  /// Mirror a Firestore ride into this device's SQLite (cross-device flow).
  Future<void> upsertRideFromRemote(Ride ride) async {
    if (ride.id == null) return;
    final db = await DatabaseService.instance.database;
    await _ensureClientUserStub(db, ride);
    await db.insert(
      'rides',
      ride.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _ensureClientUserStub(DatabaseExecutor db, Ride ride) async {
    final existing = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [ride.clientId],
      limit: 1,
    );
    if (existing.isNotEmpty) return;

    final now = DateTime.now().toIso8601String();
    await db.insert(
      'users',
      {
        'id': ride.clientId,
        'name': ride.clientName ?? 'Customer',
        'email': 'client_${ride.clientId}@pikup.remote',
        'password': 'remote_stub',
        'phone': ride.clientPhone,
        'role': 'user',
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// Get ride by ID with client/driver names
  Future<Ride?> getRideById(int id) async {
    final db = await DatabaseService.instance.database;
    final maps = await db.rawQuery('''
      SELECT r.*, 
        c.name as client_name, c.phone as client_phone,
        d.name as driver_name, d.phone as driver_phone
      FROM rides r
      LEFT JOIN users c ON r.client_id = c.id
      LEFT JOIN users d ON r.driver_id = d.id
      WHERE r.id = ?
    ''', [id]);
    if (maps.isEmpty) return null;
    return Ride.fromMap(maps.first);
  }

  /// Get pending rides (for drivers to see)
  Future<List<Ride>> getPendingRides() async {
    final db = await DatabaseService.instance.database;
    final maps = await db.rawQuery('''
      SELECT r.*, c.name as client_name, c.phone as client_phone
      FROM rides r
      LEFT JOIN users c ON r.client_id = c.id
      WHERE r.status = 'pending'
      ORDER BY r.created_at DESC
    ''');
    return maps.map((m) => Ride.fromMap(m)).toList();
  }

  /// Get rides for a specific client
  Future<List<Ride>> getClientRides(int clientId) async {
    final db = await DatabaseService.instance.database;
    final maps = await db.rawQuery('''
      SELECT r.*, d.name as driver_name, d.phone as driver_phone
      FROM rides r
      LEFT JOIN users d ON r.driver_id = d.id
      WHERE r.client_id = ?
      ORDER BY r.created_at DESC
    ''', [clientId]);
    return maps.map((m) => Ride.fromMap(m)).toList();
  }

  /// Get rides for a specific driver
  Future<List<Ride>> getDriverRides(int driverId) async {
    final db = await DatabaseService.instance.database;
    final maps = await db.rawQuery('''
      SELECT r.*, c.name as client_name, c.phone as client_phone
      FROM rides r
      LEFT JOIN users c ON r.client_id = c.id
      WHERE r.driver_id = ?
      ORDER BY r.created_at DESC
    ''', [driverId]);
    return maps.map((m) => Ride.fromMap(m)).toList();
  }

  /// Get active ride for a client (pending or in progress)
  Future<Ride?> getActiveClientRide(int clientId) async {
    final db = await DatabaseService.instance.database;
    final maps = await db.rawQuery('''
      SELECT r.*, d.name as driver_name, d.phone as driver_phone
      FROM rides r
      LEFT JOIN users d ON r.driver_id = d.id
      WHERE r.client_id = ? AND r.status IN ('pending','accepted','driver_arrived','in_progress')
      ORDER BY r.created_at DESC LIMIT 1
    ''', [clientId]);
    if (maps.isEmpty) return null;
    return Ride.fromMap(maps.first);
  }

  /// Get active ride for a driver
  Future<Ride?> getActiveDriverRide(int driverId) async {
    final db = await DatabaseService.instance.database;
    final maps = await db.rawQuery('''
      SELECT r.*, c.name as client_name, c.phone as client_phone
      FROM rides r
      LEFT JOIN users c ON r.client_id = c.id
      WHERE r.driver_id = ? AND r.status IN ('accepted','driver_arrived','in_progress')
      ORDER BY r.created_at DESC LIMIT 1
    ''', [driverId]);
    if (maps.isEmpty) return null;
    return Ride.fromMap(maps.first);
  }

  /// Driver accepts a ride
  Future<bool> acceptRide(
    int rideId,
    int driverId, {
    Ride? sourceRide,
  }) async {
    final db = await DatabaseService.instance.database;
    if (sourceRide != null) {
      await upsertRideFromRemote(sourceRide);
    }
    // Fetch driver details first
    final driverMaps = await db.query('users', where: 'id = ?', whereArgs: [driverId]);
    final driverName = driverMaps.isNotEmpty ? driverMaps.first['name'] as String? : null;
    final driverPhone = driverMaps.isNotEmpty ? driverMaps.first['phone'] as String? : null;

    final count = await db.update(
      'rides',
      {
        'driver_id': driverId,
        'driver_name': driverName,
        'driver_phone': driverPhone,
        'status': 'accepted',
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ? AND status = ?',
      whereArgs: [rideId, 'pending'],
    );
    return count > 0;
  }

  /// Cancel a ride that is still pending (search timeout or system expiry).
  Future<bool> cancelPendingRide(int rideId, {Ride? sourceRide}) async {
    return _cancelRide(
      rideId,
      allowedStatuses: const {'pending'},
      sourceRide: sourceRide,
    );
  }

  /// Customer cancels before the trip starts (pending, accepted, or driver_arrived).
  Future<bool> cancelRideBeforeStart(int rideId, {Ride? sourceRide}) async {
    return _cancelRide(
      rideId,
      allowedStatuses: Ride.userCancellableStatuses,
      sourceRide: sourceRide,
    );
  }

  /// Admin force-ends an active ride.
  Future<bool> adminEndRide(int rideId, {Ride? sourceRide}) async {
    return _cancelRide(
      rideId,
      allowedStatuses: Ride.activeStatuses,
      sourceRide: sourceRide,
    );
  }

  Future<bool> _cancelRide(
    int rideId, {
    required Set<String> allowedStatuses,
    Ride? sourceRide,
  }) async {
    final db = await DatabaseService.instance.database;
    if (sourceRide != null) {
      await upsertRideFromRemote(sourceRide);
    }
    final placeholders = List.filled(allowedStatuses.length, '?').join(',');
    final count = await db.update(
      'rides',
      {
        'status': 'cancelled',
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ? AND status IN ($placeholders)',
      whereArgs: [rideId, ...allowedStatuses],
    );
    return count > 0;
  }

  /// Update ride status
  Future<void> updateRideStatus(int rideId, String status) async {
    final db = await DatabaseService.instance.database;
    await db.update(
      'rides',
      {'status': status, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [rideId],
    );
  }

  /// Update driver location for a ride
  Future<void> updateDriverLocation(int rideId, double lat, double lng) async {
    final db = await DatabaseService.instance.database;
    await db.update(
      'rides',
      {
        'driver_lat': lat,
        'driver_lng': lng,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [rideId],
    );
  }

  /// Mark ride payment as paid
  Future<void> markRidePaid(int rideId, String paymentMethod) async {
    final db = await DatabaseService.instance.database;
    await db.update(
      'rides',
      {
        'payment_status': 'paid',
        'payment_method': paymentMethod,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [rideId],
    );
  }

  /// Mark ride as completed. Wallet settlement happens separately by payment method.
  Future<void> completeRide(int rideId) async {
    final db = await DatabaseService.instance.database;
    await db.update(
      'rides',
      {'status': 'completed', 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ? AND status != ?',
      whereArgs: [rideId, 'completed'],
    );
  }

  /// Cash ride: driver collected fare in person — debit platform commission from driver wallet.
  Future<void> settleCashRide(int rideId) async {
    final commissionPct = await SettingsService.instance.rideCommissionPct;
    final db = await DatabaseService.instance.database;
    await db.transaction((txn) async {
      final ride = await _getRideInTxn(txn, rideId);
      if (ride == null || ride.driverId == null) return;
      if (ride.paymentStatus == 'paid') return;

      final commission = ride.adminCommissionAt(commissionPct);

      await txn.update(
        'rides',
        {
          'payment_status': 'paid',
          'payment_method': 'cash',
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [rideId],
      );

      await _debitWallet(
        txn,
        ride.driverId!,
        commission,
        'ride_commission_owed',
        'Platform commission for cash Ride #$rideId',
        rideId,
      );

      final adminId = await _getAdminId(txn);
      if (adminId != null) {
        await _creditWallet(
          txn,
          adminId,
          commission,
          'ride_commission',
          'Commission from cash Ride #$rideId',
          rideId,
        );
      }
    });
  }

  /// Mobile money ride: after verified collection from customer, credit driver net earnings.
  Future<void> settleMobileMoneyRide(int rideId) async {
    final commissionPct = await SettingsService.instance.rideCommissionPct;
    final db = await DatabaseService.instance.database;
    await db.transaction((txn) async {
      final ride = await _getRideInTxn(txn, rideId);
      if (ride == null || ride.driverId == null) return;
      if (ride.paymentStatus == 'paid') return;

      final driverNet = ride.driverEarningsAt(commissionPct);
      final commission = ride.adminCommissionAt(commissionPct);

      await txn.update(
        'rides',
        {
          'payment_status': 'paid',
          'payment_method': 'mobile_money',
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [rideId],
      );

      await _creditWallet(
        txn,
        ride.driverId!,
        driverNet,
        'ride_earning',
        'Ride #$rideId earnings (mobile money)',
        rideId,
      );

      final adminId = await _getAdminId(txn);
      if (adminId != null) {
        await _creditWallet(
          txn,
          adminId,
          commission,
          'ride_commission',
          'Commission from Ride #$rideId',
          rideId,
        );
      }
    });
  }

  Future<Ride?> _getRideInTxn(DatabaseExecutor txn, int rideId) async {
    final rideMaps = await txn.rawQuery('''
      SELECT r.*,
        c.name as client_name, c.phone as client_phone,
        d.name as driver_name, d.phone as driver_phone
      FROM rides r
      LEFT JOIN users c ON r.client_id = c.id
      LEFT JOIN users d ON r.driver_id = d.id
      WHERE r.id = ?
    ''', [rideId]);
    if (rideMaps.isEmpty) return null;
    return Ride.fromMap(rideMaps.first);
  }

  /// Credit a user's wallet and record the transaction.
  /// [idempotencyKey] = the rideId, used to prevent double-crediting on retry.
  Future<void> _creditWallet(DatabaseExecutor db, int userId, double amount,
      String type, String description, int idempotencyKey) async {
    // Idempotency check: skip if this ride was already credited
    final existingTx = await db.query('transactions',
        where: 'user_id = ? AND type = ? AND description LIKE ?',
        whereArgs: [userId, type, '%#$idempotencyKey%']);
    if (existingTx.isNotEmpty) return; // Already credited — skip

    // Ensure wallet exists
    final existing = await db.query('wallets',
        where: 'user_id = ?', whereArgs: [userId]);
    if (existing.isEmpty) {
      await db.insert('wallets', {
        'user_id': userId,
        'balance': amount,
        'total_earned': amount,
        'total_withdrawn': 0,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } else {
      final current = (existing.first['balance'] as num).toDouble();
      final totalEarned = (existing.first['total_earned'] as num).toDouble();
      await db.update(
        'wallets',
        {
          'balance': current + amount,
          'total_earned': totalEarned + amount,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'user_id = ?',
        whereArgs: [userId],
      );
    }
    // Record transaction
    await db.insert('transactions', {
      'user_id': userId,
      'type': type,
      'amount': amount,
      'fee': 0,
      'status': 'completed',
      'description': description,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  /// Debit a user's wallet (e.g. platform commission owed on cash rides).
  Future<void> _debitWallet(
    DatabaseExecutor db,
    int userId,
    double amount,
    String type,
    String description,
    int idempotencyKey,
  ) async {
    final existingTx = await db.query(
      'transactions',
      where: 'user_id = ? AND type = ? AND description LIKE ?',
      whereArgs: [userId, type, '%#$idempotencyKey%'],
    );
    if (existingTx.isNotEmpty) return;

    final existing = await db.query('wallets', where: 'user_id = ?', whereArgs: [userId]);
    if (existing.isEmpty) {
      await db.insert('wallets', {
        'user_id': userId,
        'balance': -amount,
        'total_earned': 0,
        'total_withdrawn': 0,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } else {
      final current = (existing.first['balance'] as num).toDouble();
      await db.update(
        'wallets',
        {
          'balance': current - amount,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'user_id = ?',
        whereArgs: [userId],
      );
    }

    await db.insert('transactions', {
      'user_id': userId,
      'type': type,
      'amount': -amount,
      'fee': 0,
      'status': 'completed',
      'description': description,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<int?> _getAdminId(DatabaseExecutor db) async {
    final maps = await db.query('users',
        where: 'role = ?', whereArgs: ['admin'], limit: 1);
    if (maps.isEmpty) return null;
    final id = maps.first['id'];
    if (id is int) return id;
    if (id is String) return int.tryParse(id);
    return null;
  }

  /// Get all rides (admin)
  Future<List<Ride>> getAllRides() async {
    final db = await DatabaseService.instance.database;
    final maps = await db.rawQuery('''
      SELECT r.*, 
        c.name as client_name, c.phone as client_phone,
        d.name as driver_name, d.phone as driver_phone
      FROM rides r
      LEFT JOIN users c ON r.client_id = c.id
      LEFT JOIN users d ON r.driver_id = d.id
      ORDER BY r.created_at DESC
    ''');
    return maps.map((m) => Ride.fromMap(m)).toList();
  }

  /// Get all drivers (role = 'ride')
  Future<List<User>> getAllDrivers() async {
    final db = await DatabaseService.instance.database;
    final maps = await db.query('users',
        where: 'role = ?', whereArgs: ['ride']);
    return maps.map((m) => User.fromMap(m)).toList();
  }
}
