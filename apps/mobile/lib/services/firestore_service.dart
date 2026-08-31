import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../services/database_service.dart';
import '../services/firebase_bootstrap.dart';
import '../utils/image_resolver.dart';

class FirestoreService {
  static final FirestoreService instance = FirestoreService._();
  FirestoreService._();

  FirebaseFirestore get _db {
    if (!FirebaseBootstrap.isReady) {
      throw StateError('Firebase is not initialized');
    }
    return FirebaseFirestore.instance;
  }

  bool get isAvailable => FirebaseBootstrap.isReady;

  // ── Collections ─────────────────────────────────────────────────────────────
  CollectionReference get _orders => _db.collection('orders');
  CollectionReference get rides => _db.collection('rides');
  CollectionReference get _products => _db.collection('products');
  CollectionReference get _shops => _db.collection('shops');
  CollectionReference get _users => _db.collection('users');
  CollectionReference get _wallets => _db.collection('wallets');
  CollectionReference get _transactions => _db.collection('transactions');
  CollectionReference get _withdrawals => _db.collection('withdrawals');
  CollectionReference get coverageRegions => _db.collection('coverage_regions');

  /// Never write device-local file paths to Firestore (other devices can't open them).
  Map<String, dynamic> _sanitizeProductMapForFirestore(Map<String, dynamic> map) {
    final out = Map<String, dynamic>.from(map);
    final image = out['image']?.toString();
    if (isLocalImagePath(image)) {
      out.remove('image');
    }
    return out;
  }

  // ── Bulk sync: push all SQLite data to Firestore ─────────────────────────────

  Future<void> syncAllFromSQLite() async {
    if (!isAvailable) return;
    final db = await DatabaseService.instance.database;

    // Products need a JOIN so shop_name and category_name are included in
    // Firestore, otherwise new devices can't display them correctly.
    final productRows = await db.rawQuery('''
      SELECT p.*, s.name as shop_name, c.name as category_name
      FROM products p
      LEFT JOIN shops s ON p.shop_id = s.id
      LEFT JOIN categories c ON p.category_id = c.id
    ''');
    if (productRows.isNotEmpty) {
      for (var i = 0; i < productRows.length; i += 500) {
        final batch = _db.batch();
        final chunk = productRows.sublist(i, (i + 500).clamp(0, productRows.length));
        for (final row in chunk) {
          final map = _sanitizeProductMapForFirestore(Map<String, dynamic>.from(row));
          try {
            final docId = productDocId(map);
            batch.set(_products.doc(docId), map, SetOptions(merge: true));
          } catch (_) {}
        }
        await batch.commit();
      }
    }

    // Do NOT bulk-push `shops` here. Devices that still have locally cached
    // shops would resurrect documents an admin already deleted in Firestore.
    // Shops are pushed individually on create/update via syncShop().
    final tables = {
      'users': _users,
      'orders': _orders,
      'rides': rides,
      'wallets': _wallets,
      'transactions': _transactions,
      'withdrawals': _withdrawals,
      'coverage_regions': coverageRegions,
    };

    for (final entry in tables.entries) {
      final rows = await db.query(entry.key);
      if (rows.isEmpty) continue;

      // Firestore batch limit is 500 writes
      for (var i = 0; i < rows.length; i += 500) {
        final batch = _db.batch();
        final chunk = rows.sublist(i, (i + 500).clamp(0, rows.length));
        for (final row in chunk) {
          final id = row['id']?.toString();
          if (id == null) continue;
          batch.set(entry.value.doc(id), row, SetOptions(merge: true));
        }
        await batch.commit();
      }
    }
  }

  // ── Products ─────────────────────────────────────────────────────────────────

  /// Stable Firestore document id — never use bare SQLite id (collides across devices).
  String productDocId(Map<String, dynamic> map) {
    final syncId = map['sync_id']?.toString().trim();
    if (syncId != null && syncId.isNotEmpty) return syncId;
    final shopId = map['shop_id'];
    final id = map['id'];
    if (shopId != null && id != null) return '${shopId}_$id';
    if (id != null) return id.toString();
    throw ArgumentError('Product map missing sync_id and id');
  }

  Future<void> syncProduct(Map<String, dynamic> map) async {
    if (!isAvailable) return;
    final sanitized = _sanitizeProductMapForFirestore(map);
    final docId = productDocId(sanitized);
    await _products.doc(docId).set(sanitized, SetOptions(merge: true));
  }

  /// Remove a device-local / broken image path from Firestore so other devices
  /// stop trying (and failing) to display it.
  Future<void> clearProductImageField(Map<String, dynamic> productMap) async {
    if (!isAvailable) return;
    try {
      await _products.doc(productDocId(productMap)).update({
        'image': FieldValue.delete(),
      });
    } catch (e) {
      debugPrint('clearProductImageField error: $e');
    }
  }

  Future<void> updateProductField(
    Map<String, dynamic> productMap,
    Map<String, dynamic> fields,
  ) async {
    final sanitized = Map<String, dynamic>.from(fields);
    final image = sanitized['image']?.toString();
    if (isLocalImagePath(image)) {
      sanitized.remove('image');
    }
    if (sanitized.isEmpty) return;
    await _products.doc(productDocId(productMap)).set(
      sanitized,
      SetOptions(merge: true),
    );
  }

  Future<void> deleteProduct(Map<String, dynamic> productMap) async {
    await _products.doc(productDocId(productMap)).delete();
    await _deleteLegacyProductDocs(productMap);
  }

  Future<void> deleteProductByLocalId(int productId) async {
    await _products.doc(productId.toString()).delete();
  }

  /// Deletes every product document belonging to [shopId] (featured included).
  Future<int> deleteProductsForShop(int shopId) async {
    if (!isAvailable) return 0;
    var deleted = 0;
    try {
      // shop_id may be stored as int or string depending on writer.
      final snaps = await Future.wait([
        _products.where('shop_id', isEqualTo: shopId).get(),
        _products.where('shop_id', isEqualTo: shopId.toString()).get(),
      ]);
      final seen = <String>{};
      for (final snap in snaps) {
        for (var i = 0; i < snap.docs.length; i += 500) {
          final batch = _db.batch();
          final chunk = snap.docs.sublist(
            i,
            (i + 500).clamp(0, snap.docs.length),
          );
          for (final doc in chunk) {
            if (!seen.add(doc.id)) continue;
            batch.delete(doc.reference);
            deleted++;
          }
          await batch.commit();
        }
      }
    } catch (e) {
      debugPrint('deleteProductsForShop error: $e');
    }
    return deleted;
  }

  Future<void> _deleteLegacyProductDocs(Map<String, dynamic> map) async {
    final id = map['id'];
    if (id == null) return;
    final legacyId = id.toString();
    try {
      await _products.doc(legacyId).delete();
    } catch (_) {}
    final shopId = map['shop_id'];
    if (shopId != null) {
      try {
        await _products.doc('${shopId}_$id').delete();
      } catch (_) {}
    }
  }

  Stream<List<Map<String, dynamic>>> productsStream() {
    if (!isAvailable) return const Stream.empty();
    // Avoid orderBy — mixed created_at types / missing indexes break the whole stream.
    return _products.snapshots().map((s) {
      final list = s.docs.map((d) => _docToMap(d)).toList();
      list.sort((a, b) {
        final aDate = _createdAtSortKey(a['created_at']);
        final bDate = _createdAtSortKey(b['created_at']);
        return bDate.compareTo(aDate);
      });
      return list;
    });
  }

  Stream<List<Map<String, dynamic>>> shopProductsStream(int shopId) {
    if (!isAvailable) return const Stream.empty();
    return _products
        .where('shop_id', isEqualTo: shopId)
        .snapshots()
        .map((s) {
          final list = s.docs.map((d) => _docToMap(d)).toList();
          list.sort((a, b) {
            final aDate = _createdAtSortKey(a['created_at']);
            final bDate = _createdAtSortKey(b['created_at']);
            return bDate.compareTo(aDate);
          });
          return list;
        });
  }

  String _createdAtSortKey(dynamic raw) {
    if (raw == null) return '';
    if (raw is String) return raw;
    try {
      return ((raw as dynamic).toDate() as DateTime).toIso8601String();
    } catch (_) {
      return raw.toString();
    }
  }

  // ── Users ────────────────────────────────────────────────────────────────────

  Future<void> syncUser(Map<String, dynamic> map) async {
    final uid = map['uid']?.toString() ?? map['id']?.toString();
    if (uid == null) return;
    await _users.doc(uid).set(Map<String, dynamic>.from(map), SetOptions(merge: true));
  }

  Stream<List<Map<String, dynamic>>> usersStream() {
    if (!isAvailable) return Stream.value(const []);
    return _users
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => _docToMap(d)).toList());
  }

  Stream<List<Map<String, dynamic>>> usersByRoleStream(String role) {
    if (!isAvailable) return const Stream.empty();
    return _users
        .where('role', isEqualTo: role)
        .snapshots()
        .map((s) {
          final list = s.docs.map((d) => _docToMap(d)).toList();
          list.sort((a, b) {
            final aDate = _createdAtSortKey(a['created_at']);
            final bDate = _createdAtSortKey(b['created_at']);
            return bDate.compareTo(aDate);
          });
          return list;
        });
  }

  // ── Shops ────────────────────────────────────────────────────────────────────

  Future<void> syncShop(Map<String, dynamic> map) async {
    if (!isAvailable) return;
    final id = map['id']?.toString();
    if (id == null) return;
    await _shops.doc(id).set(map, SetOptions(merge: true));
  }

  Future<void> deleteShop(int shopId) async {
    if (!isAvailable) return;
    try {
      await _shops.doc(shopId.toString()).delete();
    } catch (e) {
      debugPrint('deleteShop error: $e');
    }
  }

  Future<bool> shopExists(int shopId) async {
    if (!isAvailable) return true; // offline: keep local
    try {
      final doc = await _shops.doc(shopId.toString()).get();
      return doc.exists;
    } catch (e) {
      debugPrint('shopExists error: $e');
      return true;
    }
  }

  Stream<List<Map<String, dynamic>>> shopsStream() {
    // Never emit a fake empty list when Firebase isn't ready — that would
    // prune every local shop/product on merge.
    if (!isAvailable) return const Stream.empty();
    return _shops
        .snapshots()
        .map((s) => s.docs.map((d) => _docToMap(d)).toList());
  }

  /// One-shot shops fetch for seller shop resolution.
  Future<List<Map<String, dynamic>>> fetchAllShops() async {
    if (!isAvailable) return const [];
    try {
      final snap = await _shops.get();
      return snap.docs.map((d) => _docToMap(d)).toList();
    } catch (e) {
      debugPrint('fetchAllShops error: $e');
      return const [];
    }
  }

  /// Keep denormalized shop_name on product docs in sync after a shop rename.
  Future<void> updateShopNameOnProducts(int shopId, String shopName) async {
    final snap = await _products.where('shop_id', isEqualTo: shopId).get();
    if (snap.docs.isEmpty) return;

    for (var i = 0; i < snap.docs.length; i += 500) {
      final batch = _db.batch();
      final chunk = snap.docs.sublist(i, (i + 500).clamp(0, snap.docs.length));
      for (final doc in chunk) {
        batch.set(
          doc.reference,
          {'shop_name': shopName},
          SetOptions(merge: true),
        );
      }
      await batch.commit();
    }
  }

  // ── Wallets & Transactions ───────────────────────────────────────────────────

  Future<void> syncWallet(int userId, Map<String, dynamic> map) async {
    await _wallets.doc(userId.toString()).set(map, SetOptions(merge: true));
  }

  Future<void> syncTransaction(Map<String, dynamic> map) async {
    final id = map['id']?.toString();
    if (id == null) return;
    await _transactions.doc(id).set(map, SetOptions(merge: true));
  }

  Future<void> syncWithdrawal(Map<String, dynamic> map) async {
    final id = map['id']?.toString();
    if (id == null) return;
    await _withdrawals.doc(id).set(map, SetOptions(merge: true));
  }

  Stream<Map<String, dynamic>?> walletStream(int userId) {
    return _wallets.doc(userId.toString()).snapshots().map(
        (s) => s.exists ? Map<String, dynamic>.from(s.data() as Map) : null);
  }

  Stream<List<Map<String, dynamic>>> transactionsStream(int userId) {
    return _transactions
        .where('user_id', isEqualTo: userId)
        .snapshots()
        .map((s) => _sortDocsByCreatedAtDesc(s.docs)
            .map((d) => _docToMap(d))
            .toList());
  }

  // ── Orders ───────────────────────────────────────────────────────────────────

  /// Push a new/updated order to Firestore so other phones see it.
  Future<void> syncOrder(Map<String, dynamic> orderMap) async {
    final id = orderMap['id']?.toString();
    if (id == null) return;
    await _orders.doc(id).set(orderMap, SetOptions(merge: true));
  }

  Future<void> updateOrderFields(int orderId, Map<String, dynamic> fields) async {
    await _orders.doc(orderId.toString()).set(fields, SetOptions(merge: true));
  }

  Stream<Map<String, dynamic>?> orderStream(int orderId) {
    return _orders.doc(orderId.toString()).snapshots().map(
      (snapshot) => snapshot.exists ? _docToMap(snapshot) : null,
    );
  }

  /// Stream all orders (admin/delivery view).
  Stream<List<Map<String, dynamic>>> ordersStream() {
    if (!isAvailable) return const Stream.empty();
    return _orders.snapshots().map((s) => _sortDocsByCreatedAtDesc(s.docs)
        .map((d) => _docToMap(d))
        .toList());
  }

  Future<List<Map<String, dynamic>>> fetchAllOrders() async {
    if (!isAvailable) return const [];
    try {
      final snap = await _orders.get();
      return _sortDocsByCreatedAtDesc(snap.docs)
          .map((d) => _docToMap(d))
          .toList();
    } catch (e) {
      debugPrint('fetchAllOrders error: $e');
      return const [];
    }
  }

  Stream<List<Map<String, dynamic>>> ridesStream() {
    if (!isAvailable) return const Stream.empty();
    return rides.snapshots().map((s) => _sortDocsByCreatedAtDesc(s.docs)
        .map((d) => _docToMap(d))
        .toList());
  }

  Future<List<Map<String, dynamic>>> fetchAllRides() async {
    if (!isAvailable) return const [];
    try {
      final snap = await rides.get();
      return _sortDocsByCreatedAtDesc(snap.docs)
          .map((d) => _docToMap(d))
          .toList();
    } catch (e) {
      debugPrint('fetchAllRides error: $e');
      return const [];
    }
  }

  /// Stream orders for a specific buyer.
  Stream<List<Map<String, dynamic>>> userOrdersStream(int userId) {
    if (!isAvailable) return Stream.value(const []);
    return _orders
        .where('user_id', isEqualTo: userId)
        .snapshots()
        .map((s) => _sortDocsByCreatedAtDesc(s.docs)
            .map((d) => _docToMap(d))
            .toList());
  }

  /// Stream orders that contain items from a seller's shop.
  /// Firestore can't do JOIN queries, so we store seller_ids array on the order.
  Stream<List<Map<String, dynamic>>> sellerOrdersStream(int sellerId) {
    if (!isAvailable) return Stream.value(const []);
    return _orders
        .where('seller_ids', arrayContains: sellerId)
        .snapshots()
        .map((s) => _sortDocsByCreatedAtDesc(s.docs)
            .map((d) => _docToMap(d))
            .toList());
  }

  /// Stream pending delivery requests (unassigned confirmed orders).
  Stream<List<Map<String, dynamic>>> pendingDeliveryStream() {
    if (!isAvailable) return Stream.value(const []);
    return _orders
        .where('order_status', isEqualTo: 'confirmed')
        .snapshots()
        .map((s) {
          final pending = s.docs.where((d) {
            final data = d.data() as Map<String, dynamic>?;
            if (data == null) return false;
            return data['delivery_guy_id'] == null;
          }).toList();
          return _sortDocsByCreatedAtDesc(pending)
              .map((d) => _docToMap(d))
              .toList();
        });
  }

  /// Stream orders assigned to a delivery guy.
  Stream<List<Map<String, dynamic>>> deliveryGuyOrdersStream(int deliveryGuyId) {
    return _orders
        .where('delivery_guy_id', isEqualTo: deliveryGuyId)
        .snapshots()
        .map((s) => _sortDocsByCreatedAtDesc(s.docs)
            .map((d) => _docToMap(d))
            .toList());
  }

  // ── Rides ────────────────────────────────────────────────────────────────────

  /// Push a new/updated ride to Firestore.
  Future<void> syncRide(Map<String, dynamic> rideMap) async {
    final id = rideMap['id']?.toString();
    if (id == null) return;
    await rides.doc(id).set(rideMap, SetOptions(merge: true));
  }

  /// Stream pending rides (for drivers to see new requests).
  Stream<List<Map<String, dynamic>>> pendingRidesStream() {
    if (!isAvailable) return Stream.value(const []);
    return rides
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((s) => s.docs.map((d) => _docToMap(d)).toList());
  }

  /// Stream a single ride by id (for live tracking).
  Stream<Map<String, dynamic>?> rideStream(int rideId) {
    if (!isAvailable) return Stream.value(null);
    return rides
        .doc(rideId.toString())
        .snapshots()
        .map((s) => s.exists ? _docToMap(s) : null);
  }

  /// Stream the active ride for a client (includes completed for live UI updates).
  Stream<Map<String, dynamic>?> clientActiveRideStream(int clientId) {
    if (!isAvailable) return Stream.value(null);
    return rides
        .where('client_id', isEqualTo: clientId)
        .snapshots()
        .map((s) => _pickLatestClientRide(s.docs));
  }

  /// Stream the active ride for a driver (includes completed awaiting payment).
  Stream<Map<String, dynamic>?> driverActiveRideStream(int driverId) {
    if (!isAvailable) return Stream.value(null);
    return rides
        .where('driver_id', isEqualTo: driverId)
        .snapshots()
        .map((s) => _pickLatestDriverRide(s.docs));
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  static const _liveRideStatuses = {
    'pending',
    'accepted',
    'driver_arrived',
    'in_progress',
  };

  static const _activeRideStatuses = {
    ..._liveRideStatuses,
    'completed',
  };

  Map<String, dynamic>? _pickLatestClientRide(
      List<QueryDocumentSnapshot> docs) {
    // Prefer a live trip. Never fall back to an old completed ride after cancel —
    // that resurfaced "Trip Completed / UGX …" when search was cancelled.
    final live = _pickLatestRide(
      docs,
      allowedStatuses: _liveRideStatuses,
      excludeStatuses: const {'cancelled', 'completed'},
    );
    if (live != null) return live;

    // Only surface a just-finished unpaid trip so the client can see completion UI.
    return _pickLatestCompletedUnpaidRide(docs);
  }

  Map<String, dynamic>? _pickLatestCompletedUnpaidRide(
      List<QueryDocumentSnapshot> docs) {
    final cutoff =
        DateTime.now().subtract(const Duration(hours: 2)).millisecondsSinceEpoch;
    final completed = docs.where((d) {
      final data = d.data() as Map<String, dynamic>?;
      if (data == null) return false;
      if (data['status']?.toString() != 'completed') return false;
      final payment = data['payment_status']?.toString() ?? 'pending';
      if (payment == 'paid') return false;
      final updatedMs = _fieldMillis(data, 'updated_at');
      final createdMs = _fieldMillis(data, 'created_at');
      final ms = updatedMs > 0 ? updatedMs : createdMs;
      return ms >= cutoff;
    }).toList();
    if (completed.isEmpty) return null;
    return _docToMap(_sortDocsByCreatedAtDesc(completed).first);
  }

  Map<String, dynamic>? _pickLatestDriverRide(
      List<QueryDocumentSnapshot> docs) {
    return _pickLatestRide(
      docs,
      allowedStatuses: const {
        'accepted',
        'driver_arrived',
        'in_progress',
        'completed',
      },
      excludeStatuses: const {'cancelled', 'pending'},
    );
  }

  Map<String, dynamic>? _pickLatestRide(
    List<QueryDocumentSnapshot> docs, {
    required Set<String> allowedStatuses,
    required Set<String> excludeStatuses,
  }) {
    final active = docs.where((d) {
      final data = d.data() as Map<String, dynamic>?;
      if (data == null) return false;
      final status = data['status']?.toString();
      if (status == null || excludeStatuses.contains(status)) return false;
      return allowedStatuses.contains(status);
    }).toList();
    if (active.isEmpty) return null;
    return _docToMap(_sortDocsByCreatedAtDesc(active).first);
  }

  Map<String, dynamic>? _pickLatestActiveRide(
    List<QueryDocumentSnapshot> docs, {
    required Set<String> excludeStatuses,
  }) {
    return _pickLatestRide(
      docs,
      allowedStatuses: _activeRideStatuses,
      excludeStatuses: excludeStatuses,
    );
  }

  List<QueryDocumentSnapshot> _sortDocsByCreatedAtDesc(
      List<QueryDocumentSnapshot> docs) {
    final sorted = List<QueryDocumentSnapshot>.from(docs);
    sorted.sort((a, b) {
      final aMs = _createdAtMillis(a.data() as Map<String, dynamic>?);
      final bMs = _createdAtMillis(b.data() as Map<String, dynamic>?);
      return bMs.compareTo(aMs);
    });
    return sorted;
  }

  int _createdAtMillis(Map<String, dynamic>? data) =>
      _fieldMillis(data, 'created_at');

  int _fieldMillis(Map<String, dynamic>? data, String key) {
    if (data == null) return 0;
    final raw = data[key];
    if (raw is Timestamp) return raw.millisecondsSinceEpoch;
    if (raw is DateTime) return raw.millisecondsSinceEpoch;
    if (raw is String) {
      return DateTime.tryParse(raw)?.millisecondsSinceEpoch ?? 0;
    }
    if (raw is int) return raw;
    return 0;
  }

  /// Safely convert a Firestore document to a Map with type checks.
  Map<String, dynamic> _docToMap(dynamic doc) {
    final rawData = doc.data();
    if (rawData == null) {
      // Document exists but has no data — return a map with just the doc id.
      return <String, dynamic>{'id': int.tryParse(doc.id) ?? doc.id};
    }
    if (rawData is! Map) {
      // Unexpected data type — return empty map with doc id.
      return <String, dynamic>{'id': int.tryParse(doc.id) ?? doc.id};
    }
    final data = Map<String, dynamic>.from(rawData as Map);
    // Prefer the 'id' field stored in the document (SQLite integer id).
    // Only fall back to the doc id if 'id' is absent.
    if (!data.containsKey('id') || data['id'] == null) {
      // Ensure consistent int type for the id field when possible
      final parsedId = int.tryParse(doc.id);
      data['id'] = parsedId ?? doc.id;
    } else {
      // Normalize the existing id to int when possible for type consistency
      final existingId = data['id'];
      if (existingId is String) {
        final parsedId = int.tryParse(existingId);
        if (parsedId != null) data['id'] = parsedId;
      }
    }
    return data;
  }
}
