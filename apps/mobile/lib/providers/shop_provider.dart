import 'package:flutter/foundation.dart';
import 'dart:async';
import '../models/shop.dart';
import '../services/database_service.dart';
import '../services/firestore_service.dart';
import '../services/pikup_api_service.dart';
import '../services/storage_service.dart';
import '../utils/image_resolver.dart';

class ShopProvider with ChangeNotifier {
  Shop? _currentShop;
  List<Shop> _allShops = [];
  bool _isLoading = false;
  StreamSubscription? _allShopsSub;
  Timer? _apiPollTimer;
  /// Local user id the current shop was resolved for (may differ from shop.sellerId).
  int? _boundSellerUserId;

  /// Locally created shops not yet confirmed in a Firestore snapshot.
  /// Prevents reconcile from deleting a brand-new shop before the stream catches up.
  final Set<int> _pendingRemoteShopIds = {};

  Shop? get currentShop => _currentShop;
  List<Shop> get allShops => _allShops;

  /// Shops visible to customers on home / browse.
  List<Shop> get availableShops =>
      _allShops.where((s) => s.isAvailable).toList();

  bool get isLoading => _isLoading;
  bool get hasShop => _currentShop != null;

  static String _norm(String? value) =>
      (value ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static bool _namesMatch(String? a, String? b) {
    final left = _norm(a);
    final right = _norm(b);
    if (left.isEmpty || right.isEmpty) return false;
    return left == right || left.contains(right) || right.contains(left);
  }

  /// Public alias for order/dashboard filtering.
  static bool namesMatchPublic(String? a, String? b) => _namesMatch(a, b);

  Shop? _pickShopForSeller(
    List<Shop> shops, {
    required int sellerId,
    String? email,
    String? name,
  }) {
    if (shops.isEmpty) return null;

    for (final shop in shops) {
      if (shop.sellerId == sellerId) return shop;
    }

    final emailKey = email?.trim().toLowerCase();
    if (emailKey != null && emailKey.isNotEmpty) {
      for (final shop in shops) {
        if (shop.email?.trim().toLowerCase() == emailKey) return shop;
      }
      final localPart = emailKey.split('@').first;
      for (final shop in shops) {
        if (_namesMatch(shop.name, localPart)) return shop;
      }
    }

    if (name != null && name.trim().isNotEmpty) {
      for (final shop in shops) {
        if (_namesMatch(shop.name, name)) return shop;
      }
    }

    return null;
  }

  Future<void> _pushShop(int shopId) async {
    if (kIsWeb) return;
    try {
      final db = await DatabaseService.instance.database;
      final rows = await db.query('shops', where: 'id = ?', whereArgs: [shopId]);
      if (rows.isEmpty) return;
      final map = Map<String, dynamic>.from(rows.first);
      final logo = map['logo']?.toString();
      if (isLocalImagePath(logo)) {
        final url = await StorageService.instance.resolveImageUrl(
          logo,
          shopId: shopId,
          isShopLogo: true,
        );
        if (url != null && isRemoteImageUrl(url)) {
          map['logo'] = url;
          await db.update('shops', {'logo': url}, where: 'id = ?', whereArgs: [shopId]);
          if (_currentShop?.id == shopId) {
            _currentShop = _currentShop!.copyWith(logo: url);
          }
        }
      }
      await FirestoreService.instance.syncShop(map);
      _pendingRemoteShopIds.add(shopId);
    } catch (e) {
      debugPrint('Firestore shop sync error: $e');
    }
  }

  /// Load shop for current seller.
  /// Matches Firestore/mobile seller id, then email, then fuzzy shop name
  /// (same idea as web `findShopForSeller`) so China Town still resolves when
  /// local user id ≠ Firestore `seller_id`.
  Future<void> loadShopForSeller(
    int sellerId, {
    String? email,
    String? name,
  }) async {
    _isLoading = true;
    if (_boundSellerUserId != sellerId) {
      _currentShop = null;
      _boundSellerUserId = null;
    }
    notifyListeners();

    try {
      if (kIsWeb) {
        _currentShop = Shop(
          id: sellerId,
          sellerId: sellerId,
          name: name?.isNotEmpty == true ? name! : 'Demo Shop',
          description: 'This is a demo shop',
          createdAt: DateTime.now(),
        );
        _boundSellerUserId = sellerId;
      } else {
        // Prefer a fresh Firestore catalog so we don't rely only on empty SQLite.
        if (FirestoreService.instance.isAvailable) {
          try {
            final remoteMaps = await FirestoreService.instance.fetchAllShops();
            if (remoteMaps.isNotEmpty) {
              await _mergeAllShops(remoteMaps);
            }
          } catch (e) {
            debugPrint('Firestore shops prefetch for seller failed: $e');
          }
        }

        final local = await _fetchShopsFromDatabase();
        final candidates = [
          ...local,
          ..._allShops.where((s) => !local.any((l) => l.id == s.id)),
        ];

        Shop? matched = _pickShopForSeller(
          candidates,
          sellerId: sellerId,
          email: email,
          name: name,
        );

        if (matched != null) {
          final shopId = matched.id;
          if (shopId != null &&
              FirestoreService.instance.isAvailable &&
              !await FirestoreService.instance.shopExists(shopId)) {
            await _deleteLocalShopCascade(shopId);
            _currentShop = null;
            _boundSellerUserId = null;
          } else {
            await _upsertLocalShopFromRemote(matched);
            _currentShop = matched;
            _boundSellerUserId = sellerId;
          }
        } else {
          _currentShop = null;
          _boundSellerUserId = null;
        }
      }
    } catch (e) {
      debugPrint('Error loading shop: $e');
      _currentShop = null;
      _boundSellerUserId = null;
    }

    _isLoading = false;
    notifyListeners();
  }

  bool shopBelongsToSeller(int sellerId) =>
      _currentShop != null &&
      (_currentShop!.sellerId == sellerId || _boundSellerUserId == sellerId);

  /// Real-time list of all shops for buyers/admin browse.
  /// Firestore is the source of truth for catalog (API is payments/orders only).
  void listenToAllShops() {
    _allShopsSub?.cancel();
    _apiPollTimer?.cancel();
    unawaited(_refreshAllShopsFromDatabase());

    _allShopsSub = FirestoreService.instance.shopsStream().listen(
      (maps) => unawaited(_mergeAllShops(maps)),
      onError: (e) {
        debugPrint('Shops stream error: $e');
        unawaited(_refreshAllShopsFromDatabase());
      },
    );
  }

  Future<List<Shop>> _fetchShopsFromDatabase() async {
    if (kIsWeb) return [];
    final db = await DatabaseService.instance.database;
    final rows = await db.query('shops', orderBy: 'name ASC');
    return rows.map((m) => Shop.fromMap(m)).toList();
  }

  Future<void> _refreshAllShopsFromDatabase() async {
    try {
      final local = await _fetchShopsFromDatabase();
      if (local.isEmpty && _allShops.isNotEmpty) return;
      _allShops = local;
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading shops: $e');
    }
  }

  Future<void> _mergeAllShops(List<Map<String, dynamic>> remoteMaps) async {
    try {
      final remote = <Shop>[];
      for (final m in remoteMaps) {
        try {
          remote.add(Shop.fromMap(m));
        } catch (e) {
          debugPrint('Skip malformed shop: $e');
        }
      }
      final remoteIds = <int>{};
      for (final shop in remote) {
        final id = shop.id;
        if (id != null) remoteIds.add(id);
      }

      // Confirmed in Firestore — no longer pending.
      _pendingRemoteShopIds.removeWhere(remoteIds.contains);

      final local = await _fetchShopsFromDatabase();
      final localById = <int, Shop>{};
      for (final shop in local) {
        final id = shop.id;
        if (id != null) localById[id] = shop;
      }

      final merged = <int, Shop>{};

      for (final shop in remote) {
        final id = shop.id;
        if (id == null) continue;
        final existing = localById[id];
        final bestLogo = resolveProductImage(existing?.logo, shop.logo) ??
            _preferNonEmpty(shop.logo, existing?.logo);
        merged[id] = Shop(
          id: id,
          sellerId: shop.sellerId,
          name: shop.name.isNotEmpty ? shop.name : (existing?.name ?? shop.name),
          logo: bestLogo,
          description: shop.description ?? existing?.description,
          phone: shop.phone ?? existing?.phone,
          email: shop.email ?? existing?.email,
          latitude: shop.latitude ?? existing?.latitude,
          longitude: shop.longitude ?? existing?.longitude,
          city: shop.city ?? existing?.city,
          address: shop.address ?? existing?.address,
          isActive: shop.isActive,
          createdAt: shop.createdAt,
          sellerName: shop.sellerName ?? existing?.sellerName,
        );
        if (!kIsWeb) {
          unawaited(_upsertLocalShopFromRemote(merged[id]!));
          if (isRemoteImageUrl(bestLogo) && bestLogo != existing?.logo) {
            unawaited(_persistShopLogo(id, bestLogo!));
          }
        }
      }

      // Keep shops we just created until Firestore snapshot includes them.
      for (final id in _pendingRemoteShopIds) {
        if (merged.containsKey(id)) continue;
        final localShop = localById[id];
        if (localShop != null) merged[id] = localShop;
      }

      if (!kIsWeb && FirestoreService.instance.isAvailable) {
        await _pruneLocalShopsNotInRemote(remoteIds);
      }

      _allShops = merged.values.toList()
        ..sort((a, b) => a.name.compareTo(b.name));

      // Drop current seller shop if it was deleted remotely.
      if (_currentShop?.id != null &&
          !merged.containsKey(_currentShop!.id) &&
          !_pendingRemoteShopIds.contains(_currentShop!.id)) {
        _currentShop = null;
      }

      notifyListeners();
    } catch (e) {
      debugPrint('Error merging shops: $e');
      await _refreshAllShopsFromDatabase();
    }
  }

  Future<void> _upsertLocalShopFromRemote(Shop shop) async {
    final id = shop.id;
    if (id == null) return;
    try {
      final db = await DatabaseService.instance.database;
      final existing = await db.query('shops', where: 'id = ?', whereArgs: [id]);
      final map = shop.toMap();
      map['id'] = id;
      if (existing.isEmpty) {
        await db.insert('shops', map);
      } else {
        map.remove('id');
        await db.update('shops', map, where: 'id = ?', whereArgs: [id]);
      }
    } catch (e) {
      debugPrint('Upsert local shop error: $e');
    }
  }

  /// Remove local shops (and their products) that no longer exist in Firestore.
  Future<void> _pruneLocalShopsNotInRemote(Set<int> remoteIds) async {
    try {
      final db = await DatabaseService.instance.database;
      final rows = await db.query('shops', columns: ['id']);
      for (final row in rows) {
        final id = (row['id'] as num?)?.toInt();
        if (id == null) continue;
        if (remoteIds.contains(id) || _pendingRemoteShopIds.contains(id)) {
          continue;
        }
        await _deleteLocalShopCascade(id);
        debugPrint('Pruned local shop $id (deleted remotely)');
      }
    } catch (e) {
      debugPrint('Prune local shops error: $e');
    }
  }

  Future<void> _deleteLocalShopCascade(int shopId) async {
    final db = await DatabaseService.instance.database;
    final productRows = await db.query(
      'products',
      columns: ['id'],
      where: 'shop_id = ?',
      whereArgs: [shopId],
    );
    await db.delete('cart', where: 'shop_id = ?', whereArgs: [shopId]);
    for (final p in productRows) {
      final pid = p['id'];
      if (pid != null) {
        await db.delete('cart', where: 'product_id = ?', whereArgs: [pid]);
      }
    }
    await db.delete('products', where: 'shop_id = ?', whereArgs: [shopId]);
    await db.delete('shops', where: 'id = ?', whereArgs: [shopId]);
    _pendingRemoteShopIds.remove(shopId);
  }

  String? _preferNonEmpty(String? primary, String? fallback) {
    if (primary != null && primary.trim().isNotEmpty) return primary;
    return fallback;
  }

  Future<void> _persistShopLogo(int shopId, String logoUrl) async {
    try {
      final db = await DatabaseService.instance.database;
      await db.update(
        'shops',
        {'logo': logoUrl},
        where: 'id = ?',
        whereArgs: [shopId],
      );
    } catch (e) {
      debugPrint('Persist shop logo error: $e');
    }
  }

  void stopAllShopsListening() {
    _allShopsSub?.cancel();
    _allShopsSub = null;
  }

  /// Update shop settings by seller.
  Future<bool> updateShop({
    required int sellerId,
    String? name,
    String? description,
    String? logo,
    String? phone,
    String? email,
    String? address,
    double? latitude,
    double? longitude,
    String? city,
    bool? isActive,
  }) async {
    try {
      if (kIsWeb) {
        if (_currentShop != null) {
          final updatedName = name ?? _currentShop!.name;
          _currentShop = _currentShop!.copyWith(
            name: updatedName,
            description: description ?? _currentShop!.description,
            logo: logo ?? _currentShop!.logo,
            phone: phone ?? _currentShop!.phone,
            email: email ?? _currentShop!.email,
            latitude: latitude ?? _currentShop!.latitude,
            longitude: longitude ?? _currentShop!.longitude,
            city: city ?? _currentShop!.city,
            address: address ?? _currentShop!.address,
            isActive: isActive ?? _currentShop!.isActive,
          );
          final idx = _allShops.indexWhere((s) => s.id == _currentShop!.id);
          if (idx >= 0) _allShops[idx] = _currentShop!;
          if (_currentShop!.id != null && name != null) {
            await FirestoreService.instance.updateShopNameOnProducts(
              _currentShop!.id!,
              updatedName,
            );
          }
          notifyListeners();
          return true;
        }
        return false;
      }

      final db = await DatabaseService.instance.database;
      final existing = await db.query(
        'shops',
        where: 'seller_id = ?',
        whereArgs: [sellerId],
      );

      final shopIdForUpload = existing.isNotEmpty
          ? (existing.first['id'] as num?)?.toInt()
          : null;

      var resolvedLogo = logo;
      if (shopIdForUpload != null && isLocalImagePath(logo)) {
        resolvedLogo = await StorageService.instance.resolveImageUrl(
          logo,
          shopId: shopIdForUpload,
          isShopLogo: true,
        );
        if (resolvedLogo == null || !isRemoteImageUrl(resolvedLogo)) {
          debugPrint('Shop logo upload failed; keeping previous logo');
          resolvedLogo = null;
        }
      }

      final updateData = <String, dynamic>{};
      if (name != null) updateData['name'] = name;
      if (description != null) updateData['description'] = description;
      if (resolvedLogo != null) updateData['logo'] = resolvedLogo;
      if (phone != null) updateData['phone'] = phone;
      if (email != null) updateData['email'] = email;
      if (address != null) updateData['address'] = address;
      if (latitude != null) updateData['latitude'] = latitude;
      if (longitude != null) updateData['longitude'] = longitude;
      if (city != null) updateData['city'] = city;
      if (isActive != null) updateData['is_active'] = isActive ? 1 : 0;

      if (existing.isNotEmpty) {
        final shopId = existing.first['id'];
        await db.update(
          'shops',
          updateData,
          where: 'id = ?',
          whereArgs: [shopId],
        );
      } else {
        updateData['seller_id'] = sellerId;
        updateData['is_active'] = (isActive ?? true) ? 1 : 0;
        updateData['created_at'] = DateTime.now().toIso8601String();
        final newId = await db.insert('shops', updateData);
        _pendingRemoteShopIds.add(newId);
      }

      await loadShopForSeller(sellerId, email: email, name: name);
      if (_currentShop?.id != null) {
        await _pushShop(_currentShop!.id!);
        await _refreshAllShopsFromDatabase();
        if (name != null) {
          await FirestoreService.instance.updateShopNameOnProducts(
            _currentShop!.id!,
            name,
          );
        }
      }
      return true;
    } catch (e) {
      debugPrint('Error updating shop: $e');
      return false;
    }
  }

  /// Admin/edit-by-id update (does not require seller session).
  Future<bool> updateShopById({
    required int shopId,
    String? name,
    String? description,
    String? logo,
    String? phone,
    String? email,
    String? address,
    double? latitude,
    double? longitude,
    String? city,
    bool? isActive,
  }) async {
    try {
      if (kIsWeb) {
        final idx = _allShops.indexWhere((s) => s.id == shopId);
        if (idx < 0) return false;
        _allShops[idx] = _allShops[idx].copyWith(
          name: name,
          description: description,
          logo: logo,
          phone: phone,
          email: email,
          address: address,
          latitude: latitude,
          longitude: longitude,
          city: city,
          isActive: isActive,
        );
        if (_currentShop?.id == shopId) {
          _currentShop = _allShops[idx];
        }
        notifyListeners();
        return true;
      }

      final db = await DatabaseService.instance.database;
      final existing = await db.query(
        'shops',
        where: 'id = ?',
        whereArgs: [shopId],
        limit: 1,
      );
      if (existing.isEmpty) return false;

      var resolvedLogo = logo;
      if (isLocalImagePath(logo)) {
        resolvedLogo = await StorageService.instance.resolveImageUrl(
          logo,
          shopId: shopId,
          isShopLogo: true,
        );
        if (resolvedLogo == null || !isRemoteImageUrl(resolvedLogo)) {
          resolvedLogo = null;
        }
      }

      final updateData = <String, dynamic>{};
      if (name != null) updateData['name'] = name;
      if (description != null) updateData['description'] = description;
      if (resolvedLogo != null) updateData['logo'] = resolvedLogo;
      if (phone != null) updateData['phone'] = phone;
      if (email != null) updateData['email'] = email;
      if (address != null) updateData['address'] = address;
      if (latitude != null) updateData['latitude'] = latitude;
      if (longitude != null) updateData['longitude'] = longitude;
      if (city != null) updateData['city'] = city;
      if (isActive != null) updateData['is_active'] = isActive ? 1 : 0;

      if (updateData.isEmpty) return true;

      await db.update('shops', updateData, where: 'id = ?', whereArgs: [shopId]);
      await _pushShop(shopId);
      await _refreshAllShopsFromDatabase();

      if (name != null) {
        await FirestoreService.instance.updateShopNameOnProducts(shopId, name);
      }
      if (_currentShop?.id == shopId) {
        final rows = await db.query('shops', where: 'id = ?', whereArgs: [shopId]);
        if (rows.isNotEmpty) _currentShop = Shop.fromMap(rows.first);
      }
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error updating shop by id: $e');
      return false;
    }
  }

  /// Deletes a shop and all of its products (local + Firestore).
  Future<bool> deleteShop(int shopId) async {
    try {
      if (kIsWeb) {
        _allShops.removeWhere((s) => s.id == shopId);
        if (_currentShop?.id == shopId) _currentShop = null;
        notifyListeners();
        return true;
      }

      final db = await DatabaseService.instance.database;

      // Collect product maps for Firestore deletion before removing rows.
      final productRows = await db.query(
        'products',
        where: 'shop_id = ?',
        whereArgs: [shopId],
      );

      await _deleteLocalShopCascade(shopId);

      // Always wipe Firestore products by shop_id — local rows alone can miss
      // remote-only / featured products that still appear in admin & home.
      await FirestoreService.instance.deleteProductsForShop(shopId);
      for (final map in productRows) {
        await FirestoreService.instance
            .deleteProduct(Map<String, dynamic>.from(map));
      }
      await FirestoreService.instance.deleteShop(shopId);

      _pendingRemoteShopIds.remove(shopId);
      _allShops.removeWhere((s) => s.id == shopId);
      if (_currentShop?.id == shopId) _currentShop = null;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error deleting shop: $e');
      return false;
    }
  }

  int? get shopId => _currentShop?.id;

  void clear() {
    _currentShop = null;
    _boundSellerUserId = null;
    _allShops = [];
    _pendingRemoteShopIds.clear();
    stopAllShopsListening();
    notifyListeners();
  }
}
