import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../models/product.dart';
import '../models/category.dart' as models;
import '../services/database_service.dart';
import '../services/firestore_service.dart';
import '../services/pikup_api_service.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../utils/image_resolver.dart';
import '../utils/sync_id.dart';

class ProductProvider with ChangeNotifier {
  List<Product> _products = [];
  List<models.Category> _categories = [];
  bool _isLoading = false;
  StreamSubscription? _firestoreSub;
  StreamSubscription? _shopsSub;
  Timer? _apiPollTimer;
  int? _listeningShopId;
  final Map<int, bool> _featuredOverrides = {};
  final Map<int, String> _shopNames = {};
  /// Shop IDs currently known from Firestore. Used to drop orphan products
  /// (e.g. featured items whose shop was deleted).
  final Set<int> _knownShopIds = {};
  bool _shopsCatalogReady = false;
  List<Product>? _localProductsCache;
  int? _localCacheShopId;
  Timer? _mergeDebounceTimer;
  List<Product>? _pendingRemoteProducts;
  int _mergeGeneration = 0;
  static bool _syncMigrationAttempted = false;

  List<Product> get products => _products;

  List<Product> productsForShop(int shopId) =>
      _products.where((p) => p.shopId == shopId).toList();
  List<models.Category> get categories => _categories;
  bool get isLoading => _isLoading;

  List<Product> get promotedProducts => _dedupeProducts(
        _products
            .where((p) => p.isPromoted && _shopStillExists(p.shopId))
            .toList(),
      );

  /// Seller-marked flash sale products with a discounted price.
  List<Product> get flashSaleProducts => _dedupeProducts(
        _products
            .where((p) =>
                p.isFlashSale &&
                p.hasDiscount &&
                _shopStillExists(p.shopId))
            .toList(),
      );

  /// Home hero slides — flash sales when any exist, otherwise the first 8 catalog products (same as web).
  List<Product> get slideshowProducts {
    final flash = flashSaleProducts;
    if (flash.isNotEmpty) return flash;
    return _dedupeProducts(
      _products.where((p) => _shopStillExists(p.shopId)).toList(),
    ).take(8).toList();
  }

  /// Featured products grouped by category name (one row per category in UI).
  Map<String, List<Product>> get promotedProductsByCategory =>
      productsByCategory(promotedProducts);

  /// Catalog products grouped by category for the home feed.
  Map<String, List<Product>> get catalogProductsByCategory {
    final available = _products
        .where((p) => _shopStillExists(p.shopId))
        .toList();
    return productsByCategory(available);
  }

  // ── Firestore real-time listener ─────────────────────────────────────────────

  /// Call after login. Pass shopId for seller, null for buyer/admin (all products).
  void listenToProducts({int? shopId}) {
    _firestoreSub?.cancel();
    _shopsSub?.cancel();
    _apiPollTimer?.cancel();
    if (shopId != _listeningShopId) {
      _products = [];
      notifyListeners();
    }
    _listeningShopId = shopId;

    // Catalog (products/shops) stays on Firestore — local API is for payments/orders only.
    // Do not prefer empty API product lists when PIKUP_API_URL is set.
    final stream = shopId != null
        ? FirestoreService.instance.shopProductsStream(shopId)
        : FirestoreService.instance.productsStream();

    _firestoreSub = stream.listen(
      (maps) {
        final remote = <Product>[];
        for (final map in maps) {
          try {
            remote.add(Product.fromMap(map));
          } catch (e) {
            debugPrint('Skip malformed product doc: $e');
          }
        }
        _scheduleProductMerge(remote);
      },
      onError: (Object e, StackTrace st) {
        debugPrint('Products stream error: $e');
        unawaited(_fallbackLoadProductsFromLocal());
      },
    );

    _shopsSub = FirestoreService.instance.shopsStream().listen(
      (maps) {
        _shopNames.clear();
        final ids = <int>{};
        for (final map in maps) {
          final id = _parseShopId(map['id']);
          final shopName = map['name']?.toString();
          if (id != null) {
            ids.add(id);
            if (shopName != null && shopName.isNotEmpty) {
              _shopNames[id] = shopName;
            }
          }
        }
        _knownShopIds
          ..clear()
          ..addAll(ids);
        _shopsCatalogReady = true;
        _applyShopNamesToProducts();
        unawaited(_purgeOrphanProducts(deleteRemote: true));
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('ProductProvider shops stream error: $e');
      },
    );

    // Seed UI quickly from local SQLite while Firestore connects.
    unawaited(_fallbackLoadProductsFromLocal());

    if (PikUpApiService.instance.isConfigured) {
      unawaited(_refreshCatalogFromApi());
      _apiPollTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _refreshCatalogFromApi(),
      );
    }

    if (!kIsWeb) {
      unawaited(() async {
        await _migrateLocalProductImages(shopId: shopId);
        await _clearBrokenRemoteProductImages(shopId: shopId);
      }());
    }
    if (!kIsWeb && !_syncMigrationAttempted) {
      _syncMigrationAttempted = true;
      unawaited(_ensureProductSyncIds());
    }
  }

  void _scheduleProductMerge(List<Product> remoteProducts) {
    _pendingRemoteProducts = remoteProducts;
    _mergeDebounceTimer?.cancel();
    _mergeDebounceTimer = Timer(const Duration(milliseconds: 200), () {
      final pending = _pendingRemoteProducts;
      if (pending == null) return;
      final generation = ++_mergeGeneration;
      unawaited(_mergeProductLists(pending, generation));
    });
  }

  void _invalidateLocalCache() {
    _localProductsCache = null;
    _localCacheShopId = null;
  }

  void _upsertProductInList(Product product) {
    final id = product.id;
    if (id == null) return;
    final idx = _products.indexWhere((p) => p.id == id);
    if (idx >= 0) {
      _products[idx] = product;
    } else {
      _products.insert(0, product);
      _products.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    notifyListeners();
  }

  void _removeProductFromList(int productId) {
    _products.removeWhere((p) => p.id == productId);
    notifyListeners();
  }

  String _productMergeKey(Product product) {
    if (product.id != null) {
      return '${product.shopId}_${product.id}';
    }
    final syncId = product.syncId?.trim();
    if (syncId != null && syncId.isNotEmpty) return 'sync:$syncId';
    return '';
  }

  List<Product> _dedupeProducts(List<Product> products) {
    final seen = <String>{};
    final unique = <Product>[];
    for (final product in products) {
      final key = _productMergeKey(product);
      if (key.isEmpty || seen.contains(key)) continue;
      seen.add(key);
      unique.add(product);
    }
    return unique;
  }

  /// Groups products into category rows using the app's category order.
  Map<String, List<Product>> productsByCategory(List<Product> products) {
    final unique = _dedupeProducts(products);
    final order = _categories.map((c) => c.name).toList();
    final grouped = <String, List<Product>>{};
    for (final product in unique) {
      final raw = product.categoryName?.trim();
      final name =
          (raw == null || raw.isEmpty) ? 'Other' : raw;
      grouped.putIfAbsent(name, () => []).add(product);
    }
    final sorted = <String, List<Product>>{};
    for (final name in order) {
      final list = grouped.remove(name);
      if (list != null && list.isNotEmpty) sorted[name] = list;
    }
    grouped.forEach((name, list) {
      if (list.isNotEmpty) sorted[name] = list;
    });
    return sorted;
  }

  /// Assign UUID sync_ids and re-push to Firestore so products no longer collide.
  Future<void> _ensureProductSyncIds() async {
    try {
      final db = await DatabaseService.instance.database;
      final rows = await db.query(
        'products',
        where: 'sync_id IS NULL OR sync_id = ?',
        whereArgs: [''],
      );
      if (rows.isEmpty) return;

      var migrated = 0;
      for (final row in rows) {
        final id = row['id'] as int?;
        if (id == null) continue;
        final syncId = generateSyncId();
        await db.update(
          'products',
          {'sync_id': syncId},
          where: 'id = ?',
          whereArgs: [id],
        );
        final map = Map<String, dynamic>.from(row);
        map['sync_id'] = syncId;
        await FirestoreService.instance.syncProduct(map);
        await FirestoreService.instance.deleteProductByLocalId(id);
        migrated++;
      }
      if (migrated > 0) {
        debugPrint('Assigned sync_id to $migrated product(s) and re-synced');
        _invalidateLocalCache();
      }
    } catch (e) {
      debugPrint('Product sync_id migration error: $e');
    }
  }

  String? _getCategoryNameById(int categoryId) {
    for (final c in _categories) {
      if (c.id == categoryId) return c.name;
    }
    return null;
  }

  int? _parseShopId(dynamic id) {
    if (id is int) return id;
    return int.tryParse(id.toString());
  }

  String? _resolveShopName(int shopId, String? fallback) {
    final fromShops = _shopNames[shopId];
    if (fromShops != null && fromShops.isNotEmpty) return fromShops;
    return fallback;
  }

  void _applyShopNamesToProducts() {
    if (_shopNames.isEmpty || _products.isEmpty) return;
    _products = _products
        .map((p) {
          final name = _resolveShopName(p.shopId, p.shopName);
          if (name == null || name == p.shopName) return p;
          return p.copyWith(shopName: name);
        })
        .toList();
    notifyListeners();
  }

  /// Uploads existing local-only product images so other devices can load them.
  Future<void> _migrateLocalProductImages({int? shopId}) async {
    if (kIsWeb) return;
    var migrated = 0;
    try {
      final db = await DatabaseService.instance.database;
      final rows = shopId != null
          ? await db.query('products', where: 'shop_id = ?', whereArgs: [shopId])
          : await db.query('products');
      for (final row in rows) {
        final image = row['image']?.toString();
        if (!isLocalImagePath(image)) continue;

        final rowShopId = (row['shop_id'] as num?)?.toInt() ?? shopId;
        if (rowShopId == null) continue;

        final url = await StorageService.instance.resolveImageUrl(
          image,
          shopId: rowShopId,
        );
        if (url == null || !_isUsableRemote(url)) continue;

        final id = row['id'] as int;
        await db.update('products', {'image': url}, where: 'id = ?', whereArgs: [id]);
        final map = Map<String, dynamic>.from(row);
        map['image'] = url;
        await FirestoreService.instance.updateProductField(map, {'image': url});
        migrated++;
      }
      if (migrated > 0) {
        debugPrint('Migrated $migrated product image(s) to Cloudinary');
        _invalidateLocalCache();
        if (_pendingRemoteProducts != null) {
          _scheduleProductMerge(_pendingRemoteProducts!);
        } else {
          final local = await _loadProductsFromDatabase(force: true);
          _products = local.map(_withDisplayableImage).toList();
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('Image migration error: $e');
    }
  }

  /// Drop device-local image paths already stored in Firestore (other devices
  /// cannot open them). Sellers with the file still on disk migrate via
  /// [_migrateLocalProductImages] first.
  Future<void> _clearBrokenRemoteProductImages({int? shopId}) async {
    if (kIsWeb || !FirestoreService.instance.isAvailable) return;
    try {
      final db = await DatabaseService.instance.database;
      final rows = shopId != null
          ? await db.query('products', where: 'shop_id = ?', whereArgs: [shopId])
          : await db.query('products');
      for (final row in rows) {
        final image = row['image']?.toString();
        if (!isLocalImagePath(image)) continue;
        // Still present on this device — leave for upload migration.
        if (_isUsableLocalFile(image)) continue;
        final map = Map<String, dynamic>.from(row);
        await FirestoreService.instance.clearProductImageField(map);
        final id = row['id'] as int?;
        if (id != null) {
          await db.update(
            'products',
            {'image': null},
            where: 'id = ?',
            whereArgs: [id],
          );
        }
      }
      _invalidateLocalCache();
    } catch (e) {
      debugPrint('Clear broken remote images error: $e');
    }
  }

  bool _isUsableLocalFile(String? path) {
    final p = path?.trim();
    if (p == null || p.isEmpty || kIsWeb) return false;
    if (p.startsWith('assets/')) return true;
    if (!p.contains('/')) return false;
    try {
      return File(p).existsSync();
    } catch (_) {
      return false;
    }
  }

  Future<void> _fallbackLoadProductsFromLocal() async {
    try {
      final local = await _loadProductsFromDatabase(force: true);
      _products = local.map(_withDisplayableImage).toList();
      notifyListeners();
    } catch (e) {
      debugPrint('Local product fallback error: $e');
    }
  }

  Future<void> _refreshCatalogFromApi() async {
    if (!PikUpApiService.instance.isConfigured) return;
    try {
      final maps = await PikUpApiService.instance.fetchCatalogProducts();
      if (maps.isEmpty) return;
      final remote = <Product>[];
      for (final map in maps) {
        try {
          remote.add(Product.fromMap(map));
        } catch (e) {
          debugPrint('Skip malformed API catalog product: $e');
        }
      }
      if (remote.isEmpty) return;
      _scheduleProductMerge(remote);
    } catch (e) {
      debugPrint('API catalog refresh error: $e');
    }
  }

  bool _isUsableRemote(String? path) {
    final p = path?.trim();
    if (p == null || p.isEmpty) return false;
    return p.startsWith('http://') || p.startsWith('https://');
  }

  Future<void> _persistProductImage(int productId, String imageUrl) async {
    try {
      final db = await DatabaseService.instance.database;
      await db.update(
        'products',
        {'image': imageUrl},
        where: 'id = ?',
        whereArgs: [productId],
      );
      _invalidateLocalCache();
    } catch (e) {
      debugPrint('Persist product image error: $e');
    }
  }

  Product _withDisplayableImage(Product product) {
    final image = displayableProductImage(product.image);
    if (image == product.image) return product;
    return product.copyWith(image: image);
  }

  Future<List<Product>> _loadProductsFromDatabase({bool force = false}) async {
    if (kIsWeb) return [];
    if (!force &&
        _localProductsCache != null &&
        _localCacheShopId == _listeningShopId) {
      return _localProductsCache!;
    }
    final db = await DatabaseService.instance.database;
    final args = <Object>[];
    var whereClause = '';
    if (_listeningShopId != null) {
      whereClause = 'WHERE p.shop_id = ?';
      args.add(_listeningShopId!);
    }
    final result = await db.rawQuery('''
      SELECT p.*, s.name as shop_name, c.name as category_name
      FROM products p
      LEFT JOIN shops s ON p.shop_id = s.id
      LEFT JOIN categories c ON p.category_id = c.id
      $whereClause
      ORDER BY p.created_at DESC
    ''', args.isEmpty ? null : args);
    final products = result.map((map) => Product.fromMap(map)).toList();
    _localProductsCache = products;
    _localCacheShopId = _listeningShopId;
    return products;
  }

  Product _applyFeaturedOverride(Product product) {
    final id = product.id;
    if (id == null || !_featuredOverrides.containsKey(id)) return product;

    final override = _featuredOverrides[id]!;
    if (product.isPromoted == override) {
      _featuredOverrides.remove(id);
    }
    return product.copyWith(isPromoted: override);
  }

  Future<void> _mergeProductLists(
    List<Product> remoteProducts,
    int generation,
  ) async {
    final localProducts = await _loadProductsFromDatabase();
    if (generation != _mergeGeneration) return;
    final localById = {
      for (final product in localProducts)
        if (product.id != null) product.id!: product,
    };

    final merged = <Product>[];
    final seenKeys = <String>{};

    for (final remote in remoteProducts) {
      final key = _productMergeKey(remote);
      if (key.isEmpty) continue;
      if (_listeningShopId != null && remote.shopId != _listeningShopId) {
        continue;
      }
      // Drop products for shops that no longer exist (keeps featured clean).
      if (_shopsCatalogReady && !_knownShopIds.contains(remote.shopId)) {
        unawaited(_maybeDeleteOrphanProduct(remote));
        continue;
      }
      seenKeys.add(key);

      final local = localById[remote.id];
      var product = remote;
      if (local != null) {
        // Prefer HTTPS; ignore remote device-local paths that can't display here.
        final remoteImage = isRemoteImageUrl(remote.image)
            ? remote.image
            : (isLocalImagePath(remote.image) ? null : remote.image);
        final bestImage = displayableProductImage(
          resolveProductImage(local.image, remoteImage),
        ) ??
            displayableProductImage(local.image);
        product = remote.copyWith(
          image: bestImage ?? local.image,
          shopName: _resolveShopName(
            remote.shopId,
            local.shopName ?? remote.shopName,
          ),
          categoryName: local.categoryName ??
              remote.categoryName ??
              _getCategoryNameById(remote.categoryId),
          description: local.description ?? remote.description,
        );
        // Prefer cloud URLs on disk so restarts and other flows keep working.
        if (_isUsableRemote(bestImage) &&
            bestImage != local.image &&
            local.id != null &&
            !kIsWeb) {
          unawaited(_persistProductImage(local.id!, bestImage!));
        }
        // If local already has HTTPS but Firestore still has a local path, fix it.
        if (_isUsableRemote(local.image) &&
            isLocalImagePath(remote.image) &&
            local.id != null) {
          unawaited(_pushProduct(local.id!));
        }
      } else {
        final remoteImage = isRemoteImageUrl(remote.image)
            ? remote.image
            : (isLocalImagePath(remote.image) ? null : remote.image);
        product = remote.copyWith(
          image: displayableProductImage(remoteImage),
          shopName: _resolveShopName(remote.shopId, remote.shopName),
          categoryName: remote.categoryName ?? _getCategoryNameById(remote.categoryId),
        );
      }
      merged.add(_applyFeaturedOverride(product));
    }

    for (final local in localProducts) {
      final key = _productMergeKey(local);
      if (key.isEmpty || seenKeys.contains(key)) continue;
      if (_listeningShopId != null && local.shopId != _listeningShopId) continue;
      if (_shopsCatalogReady && !_knownShopIds.contains(local.shopId)) {
        continue;
      }
      seenKeys.add(key);
      merged.add(_applyFeaturedOverride(
        _withDisplayableImage(
          local.copyWith(shopName: _resolveShopName(local.shopId, local.shopName)),
        ),
      ));
    }

    merged.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _products = _dedupeProducts(merged);
    notifyListeners();
  }

  bool _shopStillExists(int shopId) {
    if (!_shopsCatalogReady) return true;
    return _knownShopIds.contains(shopId);
  }

  Future<void> _maybeDeleteOrphanProduct(Product product) async {
    try {
      final shopStillThere =
          await FirestoreService.instance.shopExists(product.shopId);
      if (shopStillThere) return;
      await FirestoreService.instance.deleteProduct(product.toMap());
      await FirestoreService.instance.deleteProductsForShop(product.shopId);
    } catch (e) {
      debugPrint('Orphan product delete error: $e');
    }
  }

  /// Remove in-memory (+ confirmed-remote) products for shops that no longer exist.
  Future<void> _purgeOrphanProducts({bool deleteRemote = false}) async {
    if (!_shopsCatalogReady) return;
    final orphans = _products
        .where((p) => !_knownShopIds.contains(p.shopId))
        .toList();
    if (orphans.isEmpty) return;

    _products =
        _products.where((p) => _knownShopIds.contains(p.shopId)).toList();
    for (final orphan in orphans) {
      _featuredOverrides.remove(orphan.id);
    }
    notifyListeners();

    if (!deleteRemote) return;
    final orphanShopIds = orphans.map((p) => p.shopId).toSet();
    for (final shopId in orphanShopIds) {
      try {
        final shopStillThere =
            await FirestoreService.instance.shopExists(shopId);
        if (shopStillThere) continue;
        await FirestoreService.instance.deleteProductsForShop(shopId);
      } catch (e) {
        debugPrint('Orphan shop products cleanup error: $e');
      }
    }
  }

  /// Call after a shop is deleted so featured/catalog update immediately.
  void removeProductsForShop(int shopId) {
    final before = _products.length;
    _products.removeWhere((p) {
      if (p.shopId != shopId) return false;
      if (p.id != null) _featuredOverrides.remove(p.id);
      return true;
    });
    _knownShopIds.remove(shopId);
    _shopNames.remove(shopId);
    _invalidateLocalCache();
    if (_products.length != before) notifyListeners();
  }

  void stopListening() {
    _firestoreSub?.cancel();
    _firestoreSub = null;
    _shopsSub?.cancel();
    _shopsSub = null;
    _apiPollTimer?.cancel();
    _apiPollTimer = null;
    _listeningShopId = null;
    _mergeDebounceTimer?.cancel();
    _mergeDebounceTimer = null;
    _pendingRemoteProducts = null;
  }

  /// Clear in-memory catalog when switching accounts.
  void resetSession() {
    stopListening();
    _products = [];
    _featuredOverrides.clear();
    _shopNames.clear();
    _knownShopIds.clear();
    _shopsCatalogReady = false;
    _invalidateLocalCache();
    _isLoading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _mergeDebounceTimer?.cancel();
    _firestoreSub?.cancel();
    _shopsSub?.cancel();
    _apiPollTimer?.cancel();
    super.dispose();
  }

  // ── Helper ───────────────────────────────────────────────────────────────────

  Future<void> _pushProduct(int productId) async {
    if (kIsWeb) return;
    try {
      final map = await _productMapById(productId);
      final image = map['image']?.toString();
      final shopId = (map['shop_id'] as num?)?.toInt();
      if (shopId != null && isLocalImagePath(image)) {
        final url = await StorageService.instance.resolveImageUrl(
          image,
          shopId: shopId,
        );
        if (url != null && _isUsableRemote(url)) {
          map['image'] = url;
          final db = await DatabaseService.instance.database;
          await db.update(
            'products',
            {'image': url},
            where: 'id = ?',
            whereArgs: [productId],
          );
          _invalidateLocalCache();
          final idx = _products.indexWhere((p) => p.id == productId);
          if (idx != -1) {
            _products[idx] = _products[idx].copyWith(image: url);
            notifyListeners();
          }
        } else if (isLocalImagePath(image)) {
          // Never publish a local path; leave existing remote image untouched.
          map.remove('image');
        }
      }
      await FirestoreService.instance.syncProduct(map);
    } catch (e) { debugPrint('Firestore product sync error: $e'); }
  }

  Future<Map<String, dynamic>> _productMapById(int productId) async {
    if (!kIsWeb) {
      final db = await DatabaseService.instance.database;
      final rows = await db.rawQuery('''
        SELECT p.*, s.name as shop_name, c.name as category_name
        FROM products p
        LEFT JOIN shops s ON p.shop_id = s.id
        LEFT JOIN categories c ON p.category_id = c.id
        WHERE p.id = ?
      ''', [productId]);
      if (rows.isEmpty) {
        throw StateError('Product $productId not found');
      }
      return Map<String, dynamic>.from(rows.first);
    }

    final product = _products.firstWhere(
      (p) => p.id == productId,
      orElse: () => throw StateError('Product $productId not found'),
    );
    return product.toMap();
  }

  Future<void> loadCategories() async {
    _isLoading = true;
    notifyListeners();

    try {
      if (kIsWeb) {
        // For web, use demo data
        _categories = _getDemoCategories();
      } else {
        final db = await DatabaseService.instance.database;
        final result = await db.query('categories', orderBy: 'name ASC');
        _categories = result.map((map) => models.Category.fromMap(map)).toList();
      }
    } catch (e) {
      debugPrint('Error loading categories: $e');
      _categories = _getDemoCategories();
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadProducts() async {
    // If the Firestore stream is active it will push updates automatically.
    // Only do a one-shot SQLite read when the stream hasn't populated _products yet.
    if (_firestoreSub != null) {
      if (_isLoading) {
        _isLoading = false;
        notifyListeners();
      }
      return;
    }

    _isLoading = true;
    notifyListeners();

    try {
      if (kIsWeb) {
        _products = _getDemoProducts();
      } else {
        final db = await DatabaseService.instance.database;
        final result = await db.rawQuery('''
          SELECT p.*, s.name as shop_name, c.name as category_name
          FROM products p
          LEFT JOIN shops s ON p.shop_id = s.id
          LEFT JOIN categories c ON p.category_id = c.id
          ORDER BY p.created_at DESC
        ''');
        _products = result.map((map) => Product.fromMap(map)).toList();
      }
    } catch (e) {
      debugPrint('Error loading products: $e');
      _products = _getDemoProducts();
    }

    _isLoading = false;
    notifyListeners();
  }

  List<models.Category> _getDemoCategories() {
    return [
      models.Category(id: 1, name: 'Electronics', createdAt: DateTime.now()),
      models.Category(id: 2, name: 'Fashion', createdAt: DateTime.now()),
      models.Category(id: 3, name: 'Books', createdAt: DateTime.now()),
      models.Category(id: 4, name: 'Food & Beverages', createdAt: DateTime.now()),
      models.Category(id: 5, name: 'Wines & Spirits', createdAt: DateTime.now()),
      models.Category(id: 6, name: 'Health & Beauty', createdAt: DateTime.now()),
      models.Category(id: 7, name: 'Sports', createdAt: DateTime.now()),
      models.Category(id: 8, name: 'Home & Garden', createdAt: DateTime.now()),
      models.Category(id: 9, name: 'Stationery', createdAt: DateTime.now()),
    ];
  }

  List<Product> _getDemoProducts() {
    return [];
  }

  Future<List<Product>> getProductsByCategory(int categoryId) async {
    final db = await DatabaseService.instance.database;
    final result = await db.rawQuery('''
      SELECT p.*, s.name as shop_name, c.name as category_name
      FROM products p
      LEFT JOIN shops s ON p.shop_id = s.id
      LEFT JOIN categories c ON p.category_id = c.id
      WHERE p.category_id = ?
      ORDER BY p.created_at DESC
    ''', [categoryId]);
    return result.map((map) => Product.fromMap(map)).toList();
  }

  Future<List<Product>> getProductsByShop(int shopId) async {
    final fromProvider = productsForShop(shopId);
    if (fromProvider.isNotEmpty) return fromProvider;

    final db = await DatabaseService.instance.database;
    final result = await db.rawQuery('''
      SELECT p.*, s.name as shop_name, c.name as category_name
      FROM products p
      LEFT JOIN shops s ON p.shop_id = s.id
      LEFT JOIN categories c ON p.category_id = c.id
      WHERE p.shop_id = ?
      ORDER BY p.created_at DESC
    ''', [shopId]);
    return result.map((map) => Product.fromMap(map)).toList();
  }

  Future<bool> addProduct(Product product) async {
    try {
      final imageUrl = await StorageService.instance.resolveImageUrl(
        product.image,
        shopId: product.shopId,
      );

      Product productToSave = product;
      if (isLocalImagePath(product.image)) {
        if (imageUrl == null || !_isUsableRemote(imageUrl)) {
          debugPrint('Cannot add product: local image upload failed');
          return false;
        }
        productToSave = product.copyWith(image: imageUrl);
      } else if (imageUrl != null && imageUrl != product.image) {
        productToSave = product.copyWith(image: imageUrl);
      }

      if (kIsWeb) {
        final syncId = generateSyncId();
        final map = productToSave.copyWith(syncId: syncId).toMap();
        map['sync_id'] = syncId;
        await FirestoreService.instance.syncProduct(map);
        return true;
      } else {
        final db = await DatabaseService.instance.database;
        final syncId = generateSyncId();
        final data = productToSave.copyWith(syncId: syncId).toMap();
        data.remove('id');
        data['sync_id'] = syncId;
        final id = await db.insert('products', data);
        _invalidateLocalCache();
        await _pushProduct(id);
        final rows = await db.rawQuery('''
          SELECT p.*, s.name as shop_name, c.name as category_name
          FROM products p
          LEFT JOIN shops s ON p.shop_id = s.id
          LEFT JOIN categories c ON p.category_id = c.id
          WHERE p.id = ?
        ''', [id]);
        if (rows.isNotEmpty) {
          _upsertProductInList(Product.fromMap(rows.first));
        }
        return true;
      }
    } catch (e) {
      debugPrint('Error adding product: $e');
      return false;
    }
  }

  Future<bool> updateProduct(Product product) async {
    try {
      final imageUrl = await StorageService.instance.resolveImageUrl(
        product.image,
        shopId: product.shopId,
      );
      final productToSave = imageUrl != null && imageUrl != product.image
          ? product.copyWith(image: imageUrl)
          : product;

      if (kIsWeb) {
        // For web, update in demo data
        final index = _products.indexWhere((p) => p.id == product.id);
        if (index != -1) {
          _products[index] = productToSave;
          notifyListeners();
          return true;
        }
        return false;
      } else {
        final db = await DatabaseService.instance.database;
        await db.update(
          'products',
          productToSave.toMap(),
          where: 'id = ?',
          whereArgs: [product.id],
        );
        _invalidateLocalCache();
        _upsertProductInList(productToSave);
        unawaited(_pushProduct(product.id!));
        if (product.stockQuantity > 0 && product.stockQuantity <= 5) {
          final shopRows = await db.query('shops',
              where: 'id = ?', whereArgs: [product.shopId]);
          if (shopRows.isNotEmpty) {
            final sellerId = shopRows.first['seller_id'] as int?;
            if (sellerId != null) {
              await NotificationService.instance.notifyUser(
                userId: sellerId,
                title: '⚠️ Low Stock Alert',
                body:
                    '${product.name} is running low (only ${product.stockQuantity} left).',
                channelId: 'seller_channel',
                data: {
                  'type': 'low_stock',
                  'product_id': product.id.toString(),
                  'click_action': 'FLUTTER_NOTIFICATION_CLICK',
                },
              );
            }
          }
        }
        return true;
      }
    } catch (e) {
      debugPrint('Error updating product: $e');
      return false;
    }
  }

  Future<bool> deleteProduct(int productId) async {
    try {
      if (kIsWeb) {
        // For web, remove from demo data
        _products.removeWhere((p) => p.id == productId);
        notifyListeners();
        return true;
      } else {
        final db = await DatabaseService.instance.database;
        final rows = await db.query(
          'products',
          where: 'id = ?',
          whereArgs: [productId],
        );
        await db.delete(
          'products',
          where: 'id = ?',
          whereArgs: [productId],
        );
        if (rows.isNotEmpty) {
          unawaited(FirestoreService.instance.deleteProduct(
            Map<String, dynamic>.from(rows.first),
          ));
        }
        _invalidateLocalCache();
        _removeProductFromList(productId);
        return true;
      }
    } catch (e) {
      debugPrint('Error deleting product: $e');
      return false;
    }
  }

  Future<bool> applyDiscount(
    int productId,
    double discountPrice, {
    bool flashSale = true,
  }) async {
    try {
      final idx = _products.indexWhere((p) => p.id == productId);
      if (idx != -1) {
        _products[idx] = _products[idx].copyWith(
          discountPrice: discountPrice,
          isFlashSale: flashSale,
        );
        notifyListeners();
      }

      var localSaved = kIsWeb;
      if (!kIsWeb) {
        final db = await DatabaseService.instance.database;
        try {
          final rows = await db.update(
            'products',
            {
              'discount_price': discountPrice,
              'is_flash_sale': flashSale ? 1 : 0,
            },
            where: 'id = ?',
            whereArgs: [productId],
          );
          localSaved = rows > 0;
        } catch (e) {
          debugPrint('Discount update with flash flag failed: $e');
          final rows = await db.update(
            'products',
            {'discount_price': discountPrice},
            where: 'id = ?',
            whereArgs: [productId],
          );
          localSaved = rows > 0;
        }
        if (localSaved) _invalidateLocalCache();
      }

      if (!localSaved && idx == -1) return false;

      unawaited(() async {
        try {
          final map = await _productMapById(productId);
          await FirestoreService.instance.updateProductField(
            map,
            {
              'discount_price': discountPrice,
              'is_flash_sale': flashSale ? 1 : 0,
            },
          );
          if (!kIsWeb) await _pushProduct(productId);
        } catch (e) {
          debugPrint('Firestore discount sync error: $e');
        }
      }());

      return true;
    } catch (e) {
      debugPrint('Error applying discount: $e');
      return false;
    }
  }

  Future<bool> toggleFeatured(int productId, bool featured) async {
    try {
      final promotedValue = featured ? 1 : 0;
      _featuredOverrides[productId] = featured;

      final idx = _products.indexWhere((p) => p.id == productId);
      if (idx != -1) {
        _products[idx] = _products[idx].copyWith(isPromoted: featured);
        notifyListeners();
      }

      if (!kIsWeb) {
        final db = await DatabaseService.instance.database;
        await db.update(
          'products',
          {'is_promoted': promotedValue},
          where: 'id = ?',
          whereArgs: [productId],
        );
        _invalidateLocalCache();
      }

      unawaited(() async {
        try {
          await FirestoreService.instance.updateProductField(
            await _productMapById(productId),
            {'is_promoted': promotedValue},
          );
          if (!kIsWeb) await _pushProduct(productId);
        } catch (e) {
          debugPrint('Background featured sync error: $e');
        }
      }());

      return true;
    } catch (e) {
      _featuredOverrides.remove(productId);
      debugPrint('Error toggling featured: $e');
      return false;
    }
  }

  Future<bool> removeDiscount(int productId) async {
    try {
      final db = await DatabaseService.instance.database;
      await db.update(
        'products',
        {'discount_price': null, 'is_flash_sale': 0},
        where: 'id = ?',
        whereArgs: [productId],
      );
      _invalidateLocalCache();
      final idx = _products.indexWhere((p) => p.id == productId);
      if (idx != -1) {
        _products[idx] = _products[idx].copyWith(
          discountPrice: null,
          isFlashSale: false,
        );
        notifyListeners();
      }
      unawaited(_pushProduct(productId));
      return true;
    } catch (e) {
      debugPrint('Error removing discount: $e');
      return false;
    }
  }

  List<Product> searchProducts(String query) {
    return _products.where((product) =>
      product.name.toLowerCase().contains(query.toLowerCase()) ||
      (product.description?.toLowerCase().contains(query.toLowerCase()) ?? false)
    ).toList();
  }
}