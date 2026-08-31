import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'database_service.dart';
import 'firestore_service.dart';
import 'location_service.dart';

class DeliveryTrackingService {
  static final DeliveryTrackingService instance = DeliveryTrackingService._();
  DeliveryTrackingService._();

  StreamSubscription<Position>? _positionSub;
  int? _activeOrderId;

  int? get activeOrderId => _activeOrderId;

  Future<void> startTracking(int orderId) async {
    if (_activeOrderId == orderId && _positionSub != null) return;

    await stopTracking();
    _activeOrderId = orderId;

    final hasPermission = await LocationService.requestLocationPermission();
    if (!hasPermission) {
      debugPrint('Delivery tracking: location permission denied');
      return;
    }

    await _publishCurrentPosition(orderId);

    _positionSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 20,
      ),
    ).listen(
      (position) => _publishPosition(orderId, position),
      onError: (Object e) => debugPrint('Delivery tracking stream error: $e'),
    );
  }

  Future<void> _publishCurrentPosition(int orderId) async {
    final position = await LocationService.getCurrentLocation();
    if (position != null) {
      await _publishPosition(orderId, position);
    }
  }

  Future<void> _publishPosition(int orderId, Position position) async {
    if (_activeOrderId != orderId) return;
    await _updateDeliveryGuyLocation(orderId, position.latitude, position.longitude);
  }

  Future<void> _updateDeliveryGuyLocation(
    int orderId,
    double latitude,
    double longitude,
  ) async {
    if (kIsWeb) return;
    try {
      final db = await DatabaseService.instance.database;
      await db.update(
        'orders',
        {
          'delivery_guy_latitude': latitude,
          'delivery_guy_longitude': longitude,
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
      await FirestoreService.instance.updateOrderFields(orderId, {
        'delivery_guy_latitude': latitude,
        'delivery_guy_longitude': longitude,
        'delivery_guy_location_updated_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Delivery location update error: $e');
    }
  }

  Future<void> stopTracking() async {
    await _positionSub?.cancel();
    _positionSub = null;
    _activeOrderId = null;
  }
}
