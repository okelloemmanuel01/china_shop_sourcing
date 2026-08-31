import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../models/coverage_region.dart';
import '../utils/distance_calculator.dart';
import 'database_service.dart';

class CoverageValidationResult {
  final bool isValid;
  final String? message;

  const CoverageValidationResult({required this.isValid, this.message});
}

class CoverageService {
  static final CoverageService instance = CoverageService._();
  CoverageService._();

  CollectionReference<Map<String, dynamic>> get _collection =>
      FirebaseFirestore.instance.collection('coverage_regions');

  Future<List<CoverageRegion>> getActiveRegions() async {
    final all = await getAllRegions();
    return all.where((r) => r.isActive).toList();
  }

  Future<List<CoverageRegion>> getAllRegions() async {
    if (!kIsWeb) {
      try {
        final remote = await _collection.orderBy('created_at', descending: true).get();
        if (remote.docs.isNotEmpty) {
          final regions = remote.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            if (!data.containsKey('id') || data['id'] == null) {
              data['id'] = int.tryParse(doc.id) ?? doc.id;
            }
            return CoverageRegion.fromMap(data);
          }).toList();
          await _cacheRegions(regions);
          return regions;
        }
      } catch (e) {
        debugPrint('Firestore coverage read error: $e');
      }
    }

    final db = await DatabaseService.instance.database;
    final rows = await db.query('coverage_regions', orderBy: 'created_at DESC');
    return rows.map((r) => CoverageRegion.fromMap(r)).toList();
  }

  Stream<List<CoverageRegion>> regionsStream() {
    return _collection.orderBy('created_at', descending: true).snapshots().map(
      (snapshot) => snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        if (!data.containsKey('id') || data['id'] == null) {
          data['id'] = int.tryParse(doc.id) ?? doc.id;
        }
        return CoverageRegion.fromMap(data);
      }).toList(),
    );
  }

  bool isWithinAnyRegion({
    required double latitude,
    required double longitude,
    required List<CoverageRegion> regions,
  }) {
    for (final region in regions.where((r) => r.isActive)) {
      final distance = DistanceCalculator.calculateDistance(
        lat1: latitude,
        lon1: longitude,
        lat2: region.centerLatitude,
        lon2: region.centerLongitude,
      );
      if (distance <= region.radiusKm) return true;
    }
    return false;
  }

  CoverageRegion? matchingRegion({
    required double latitude,
    required double longitude,
    required List<CoverageRegion> regions,
  }) {
    for (final region in regions.where((r) => r.isActive)) {
      final distance = DistanceCalculator.calculateDistance(
        lat1: latitude,
        lon1: longitude,
        lat2: region.centerLatitude,
        lon2: region.centerLongitude,
      );
      if (distance <= region.radiusKm) return region;
    }
    return null;
  }

  Future<CoverageValidationResult> validateLocation({
    required double latitude,
    required double longitude,
    String subject = 'Your location',
  }) async {
    final regions = await getActiveRegions();
    if (regions.isEmpty) {
      return const CoverageValidationResult(
        isValid: false,
        message: 'Service is not available yet. Admin has not configured coverage regions.',
      );
    }

    if (isWithinAnyRegion(
      latitude: latitude,
      longitude: longitude,
      regions: regions,
    )) {
      return const CoverageValidationResult(isValid: true);
    }

    final names = regions.map((r) => r.name).join(', ');
    return CoverageValidationResult(
      isValid: false,
      message: '$subject is outside our service areas ($names).',
    );
  }

  Future<CoverageValidationResult> validateShopLocation({
    required double? latitude,
    required double? longitude,
    required String shopName,
  }) async {
    // Shop pin is optional — sellers can take orders before setting a map location.
    if (latitude == null || longitude == null) {
      return const CoverageValidationResult(isValid: true);
    }
    return validateLocation(
      latitude: latitude,
      longitude: longitude,
      subject: shopName,
    );
  }

  Future<CoverageValidationResult> validateOrderLocations({
    required double? deliveryLatitude,
    required double? deliveryLongitude,
    required List<Map<String, dynamic>> shops,
  }) async {
    // Delivery map pin is optional; text address is enough to place an order.
    if (deliveryLatitude == null || deliveryLongitude == null) {
      return const CoverageValidationResult(isValid: true);
    }

    final customerCheck = await validateLocation(
      latitude: deliveryLatitude,
      longitude: deliveryLongitude,
      subject: 'Your delivery location',
    );
    if (!customerCheck.isValid) {
      // Soft-fail: allow checkout; coverage is advisory only.
      debugPrint('Coverage advisory: ${customerCheck.message}');
      return const CoverageValidationResult(isValid: true);
    }

    for (final shop in shops) {
      final shopCheck = await validateShopLocation(
        latitude: (shop['latitude'] as num?)?.toDouble(),
        longitude: (shop['longitude'] as num?)?.toDouble(),
        shopName: shop['name']?.toString() ?? 'A shop in your cart',
      );
      if (!shopCheck.isValid) {
        debugPrint('Coverage advisory (shop): ${shopCheck.message}');
      }
    }

    return const CoverageValidationResult(isValid: true);
  }

  Future<CoverageValidationResult> validateRideRoute({
    required double pickupLat,
    required double pickupLng,
    required double destinationLat,
    required double destinationLng,
  }) async {
    final pickupCheck = await validateLocation(
      latitude: pickupLat,
      longitude: pickupLng,
      subject: 'Pickup location',
    );
    if (!pickupCheck.isValid) return pickupCheck;

    return validateLocation(
      latitude: destinationLat,
      longitude: destinationLng,
      subject: 'Destination',
    );
  }

  Future<bool> saveRegion(CoverageRegion region) async {
    try {
      if (!kIsWeb) {
        final db = await DatabaseService.instance.database;
        int id;
        if (region.id == null) {
          id = await db.insert('coverage_regions', region.toMap());
        } else {
          id = region.id!;
          await db.update(
            'coverage_regions',
            region.toMap(),
            where: 'id = ?',
            whereArgs: [id],
          );
        }
        final saved = Map<String, dynamic>.from(region.toMap());
        saved['id'] = id;
        await _collection.doc(id.toString()).set(saved, SetOptions(merge: true));
        return true;
      }

      final doc = region.id == null
          ? _collection.doc()
          : _collection.doc(region.id.toString());
      final data = region.toMap();
      if (region.id == null) data.remove('id');
      await doc.set(data, SetOptions(merge: true));
      return true;
    } catch (e) {
      debugPrint('Error saving coverage region: $e');
      return false;
    }
  }

  Future<bool> deleteRegion(int id) async {
    try {
      if (!kIsWeb) {
        final db = await DatabaseService.instance.database;
        await db.delete('coverage_regions', where: 'id = ?', whereArgs: [id]);
      }
      await _collection.doc(id.toString()).delete();
      return true;
    } catch (e) {
      debugPrint('Error deleting coverage region: $e');
      return false;
    }
  }

  Future<void> _cacheRegions(List<CoverageRegion> regions) async {
    if (kIsWeb) return;
    final db = await DatabaseService.instance.database;
    for (final region in regions) {
      if (region.id == null) continue;
      await db.insert(
        'coverage_regions',
        region.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }
}
