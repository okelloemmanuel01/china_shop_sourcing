import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../models/ride.dart';
import '../models/notification_model.dart';
import '../services/ride_service.dart';
import '../services/firestore_service.dart';
import '../services/notification_service.dart';
import '../services/location_service.dart';
import '../services/database_service.dart';

/// How long the customer waits for a nearby driver before timing out.
const rideSearchTimeoutSeconds = 60;

/// Max distance (km) from driver to pickup to count as "nearby".
const nearbyDriverRadiusKm = 15.0;

/// Distance (km) to consider driver arrived at pickup or destination.
const rideProximityThresholdKm = 0.15;

class RideProvider extends ChangeNotifier {
  Ride? _currentRide;
  List<Ride> _pendingRides = [];
  List<Ride> _activePendingRides = [];
  List<Ride> _rideHistory = [];
  bool _isLoading = false;
  String? _error;
  Timer? _locationTimer;
  Timer? _searchTimer;
  int? _searchTimerRideId;
  Position? _currentPosition;
  StreamSubscription? _pendingSub;
  StreamSubscription? _activeSub;
  final Set<int> _pushNotifiedRideIds = {};
  final Set<int> _dialogTriggeredRideIds = {};
  Timer? _pendingPollTimer;

  bool _searchTimedOut = false;
  int _searchSecondsRemaining = rideSearchTimeoutSeconds;

  Ride? get currentRide => _currentRide;
  List<Ride> get pendingRides => _pendingRides;
  List<Ride> get rideHistory => _rideHistory;
  bool get isLoading => _isLoading;
  String? get error => _error;
  Position? get currentPosition => _currentPosition;
  bool get searchTimedOut => _searchTimedOut;
  int get searchSecondsRemaining => _searchSecondsRemaining;
  bool get isSearchingForDriver =>
      !_searchTimedOut &&
      (_currentRide?.status == 'pending' || _searchTimer != null);

  static const activeClientStatuses = {
    'pending',
    'accepted',
    'driver_arrived',
    'in_progress',
  };

  bool isActiveClientRide(Ride ride) =>
      activeClientStatuses.contains(ride.status);

  bool get hasActiveClientRide {
    final ride = _currentRide;
    if (ride == null) return false;
    if (ride.status == 'completed' || ride.status == 'cancelled') return false;
    return isActiveClientRide(ride);
  }

  /// Callback when a new nearby ride is available (driver UI shows dialog).
  void Function(Ride ride)? onNearbyRideRequest;
  int? _forcedDialogRideId;

  bool shouldForceRideDialog(int rideId) => _forcedDialogRideId == rideId;

  /// Register the driver dialog handler and replay any active requests missed earlier.
  void registerNearbyRideRequestHandler(void Function(Ride ride)? handler) {
    onNearbyRideRequest = handler;
    if (handler == null) return;
    _replayPendingRideDialogs(handler);
  }

  /// Show the accept/decline dialog for a ride (e.g. after tapping a notification).
  Future<void> promptRideDialog(int rideId) async {
    Ride? ride = _activePendingRides.cast<Ride?>().firstWhere(
          (r) => r?.id == rideId,
          orElse: () => null,
        );
    ride ??= _pendingRideById(rideId);
    ride ??= await RideService.instance.getRideById(rideId);
    if (ride == null || !isRideSearchActive(ride)) return;

    if (!_pushNotifiedRideIds.contains(rideId)) {
      _pushNotifiedRideIds.add(rideId);
      await NotificationService.instance.sendRideRequestNotification(
        driverName: 'Driver',
        pickupAddress: ride.pickupAddress,
        destinationAddress: ride.destinationAddress,
        tripCost: ride.fare,
        distance: ride.distanceKm,
        rideId: rideId,
      );
    }

    _forcedDialogRideId = rideId;
    onNearbyRideRequest?.call(ride);
    _forcedDialogRideId = null;
  }

  void _replayPendingRideDialogs(void Function(Ride ride) handler) {
    for (final ride in _activePendingRides) {
      if (ride.id == null || !isRideSearchActive(ride)) continue;
      if (_dialogTriggeredRideIds.contains(ride.id)) continue;
      _dialogTriggeredRideIds.add(ride.id!);
      handler(ride);
    }
  }

  void _triggerRideRequestDialog(Ride ride) {
    if (ride.id == null || !isRideSearchActive(ride)) return;
    if (_dialogTriggeredRideIds.contains(ride.id)) return;
    _dialogTriggeredRideIds.add(ride.id!);
    onNearbyRideRequest?.call(ride);
  }

  void _processPendingRides(List<Ride> activePending) {
    _activePendingRides = activePending;

    for (final ride in activePending) {
      if (ride.id == null) continue;

      if (!_pushNotifiedRideIds.contains(ride.id)) {
        _pushNotifiedRideIds.add(ride.id!);
        NotificationService.instance.sendRideRequestNotification(
          driverName: 'Driver',
          pickupAddress: ride.pickupAddress,
          destinationAddress: ride.destinationAddress,
          tripCost: ride.fare,
          distance: ride.distanceKm,
          rideId: ride.id!,
        );
      }

      // Popup for every active request — proximity only filters the Available tab.
      _triggerRideRequestDialog(ride);
    }

    final activeIds = activePending.map((r) => r.id).toSet();
    _pushNotifiedRideIds.removeWhere((id) => !activeIds.contains(id));
    _dialogTriggeredRideIds.removeWhere((id) => !activeIds.contains(id));

    _pendingRides = _filterNearbyRides(activePending);
    notifyListeners();
  }

  // ── Firestore real-time listeners ────────────────────────────────────────────

  /// True while the customer search window (60s) is still open for this ride.
  bool isRideSearchActive(Ride ride) {
    final age = DateTime.now().difference(ride.createdAt).inSeconds;
    return age < rideSearchTimeoutSeconds;
  }

  /// Driver: listen for new pending rides in real time.
  void listenToPendingRides() {
    _pendingSub?.cancel();
    _pendingPollTimer?.cancel();
    unawaited(_refreshDriverPosition());
    unawaited(_loadPendingRidesFromLocal());

    _pendingSub = FirestoreService.instance.pendingRidesStream().listen(
      (maps) async {
        final allPending = maps.map(Ride.fromMap).toList();

        for (final ride in allPending) {
          if (ride.id != null) {
            await RideService.instance.upsertRideFromRemote(ride);
          }
        }

        for (final ride in allPending) {
          if (ride.id != null && !isRideSearchActive(ride)) {
            await _cancelExpiredPendingRide(ride.id!, sourceRide: ride);
          }
        }

        final activePending =
            allPending.where((r) => isRideSearchActive(r)).toList();
        await _refreshDriverPosition();
        _processPendingRides(activePending);
      },
      onError: (error, stack) {
        _onFirestoreStreamError(error, stack);
        _startPendingRidesPolling();
      },
    );
  }

  Future<void> _loadPendingRidesFromLocal() async {
    try {
      final all = await RideService.instance.getPendingRides();
      final active = all.where(isRideSearchActive).toList();
      await _refreshDriverPosition();
      _processPendingRides(active);
    } catch (e) {
      debugPrint('Local pending rides load error: $e');
    }
  }

  void _startPendingRidesPolling() {
    if (_pendingPollTimer != null) return;
    _pendingPollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(_loadPendingRidesFromLocal());
    });
  }

  void _onFirestoreStreamError(Object error, StackTrace stack) {
    debugPrint('RideProvider Firestore stream error: $error');
  }

  Ride? _pendingRideById(int rideId) {
    for (final ride in _activePendingRides) {
      if (ride.id == rideId) return ride;
    }
    for (final ride in _pendingRides) {
      if (ride.id == rideId) return ride;
    }
    return null;
  }

  /// Cancel a pending ride whose search window elapsed (idempotent).
  Future<void> _cancelExpiredPendingRide(int rideId, {Ride? sourceRide}) async {
    final cancelled = await RideService.instance.cancelPendingRide(
      rideId,
      sourceRide: sourceRide ?? _pendingRideById(rideId),
    );
    if (!cancelled) return;

    final ride = await RideService.instance.getRideById(rideId);
    if (ride != null) {
      await _pushRide(ride);
    }
    _pushNotifiedRideIds.remove(rideId);
  }

  List<Ride> _filterNearbyRides(List<Ride> rides) {
    final pos = _currentPosition;
    if (pos == null) return rides;
    return rides.where((ride) {
      final km = RideService.calculateDistance(
        pos.latitude,
        pos.longitude,
        ride.pickupLat,
        ride.pickupLng,
      );
      return km <= nearbyDriverRadiusKm;
    }).toList();
  }

  Future<void> _refreshDriverPosition() async {
    _currentPosition = await LocationService.getCurrentLocation();
  }

  /// Refresh GPS and push to listeners (driver active ride UI).
  Future<void> refreshDriverPosition() async {
    await _refreshDriverPosition();
    notifyListeners();
  }

  double? distanceToPickupKm(Ride ride) {
    final pos = _currentPosition;
    if (pos == null) return null;
    return RideService.calculateDistance(
      pos.latitude,
      pos.longitude,
      ride.pickupLat,
      ride.pickupLng,
    );
  }

  double? distanceToDestinationKm(Ride ride) {
    final pos = _currentPosition;
    if (pos == null) return null;
    return RideService.calculateDistance(
      pos.latitude,
      pos.longitude,
      ride.destinationLat,
      ride.destinationLng,
    );
  }

  /// Client: listen for updates to their active ride (driver location, status).
  void listenToActiveClientRide(int clientId) {
    _activeSub?.cancel();
    _activeSub = FirestoreService.instance
        .clientActiveRideStream(clientId)
        .listen((map) {
      if (map != null) {
        final ride = Ride.fromMap(map);
        // Do not adopt a stale completed ride after cancelling a different search.
        if (ride.status == 'completed') {
          final trackingSame = _currentRide?.id == ride.id;
          final unpaid = ride.paymentStatus != 'paid';
          if (!trackingSame && !(_currentRide == null && unpaid)) {
            notifyListeners();
            return;
          }
          if (_currentRide == null && ride.paymentStatus == 'paid') {
            notifyListeners();
            return;
          }
        }
        _currentRide = ride;
        if (ride.status == 'pending') {
          _syncPendingSearchTimer(ride);
        } else {
          _stopSearchTimer();
          if (ride.status == 'cancelled' && ride.driverId == null) {
            _searchTimedOut = true;
          } else {
            _searchTimedOut = false;
          }
        }
      } else if (!_searchTimedOut) {
        if (_currentRide != null && isActiveClientRide(_currentRide!)) {
          // Keep local live ride until user dismisses or stream recovers.
        } else if (_currentRide?.status == 'pending' &&
            _currentRide?.id != null &&
            isRideSearchActive(_currentRide!)) {
          _syncPendingSearchTimer(_currentRide!);
        } else if (_currentRide?.status == 'completed' &&
            _currentRide!.paymentStatus != 'paid') {
          // Keep unpaid completed ride for completion UI.
        } else {
          _currentRide = null;
        }
      }
      notifyListeners();
    }, onError: _onFirestoreStreamError);

    resumeActiveClientRide(clientId);
  }

  /// Restore any active client ride (searching, accepted, or in progress).
  Future<void> resumeActiveClientRide(int clientId) async {
    if (_currentRide != null && isActiveClientRide(_currentRide!)) {
      if (_currentRide!.status == 'pending' &&
          _currentRide!.id != null &&
          isRideSearchActive(_currentRide!)) {
        _syncPendingSearchTimer(_currentRide!);
      }
      notifyListeners();
      return;
    }

    final local = await RideService.instance.getActiveClientRide(clientId);
    if (local == null) {
      notifyListeners();
      return;
    }

    _currentRide = local;
    if (local.status == 'pending' && local.id != null) {
      if (isRideSearchActive(local)) {
        _syncPendingSearchTimer(local);
      } else {
        await expirePendingRide(local.id!);
      }
    } else {
      _stopSearchTimer();
      _searchTimedOut = false;
    }
    notifyListeners();
  }

  /// Hydrate pending search from SQLite and (re)start the countdown.
  Future<void> ensureClientSearchActive(int clientId) async {
    await resumeActiveClientRide(clientId);
  }

  /// Driver: listen for updates to their active ride.
  void listenToActiveDriverRide(int driverId) {
    _activeSub?.cancel();
    _activeSub = FirestoreService.instance
        .driverActiveRideStream(driverId)
        .listen((map) {
      if (map != null) {
        _currentRide = Ride.fromMap(map);
      } else if (_currentRide?.status == 'completed' &&
          _currentRide?.paymentStatus == 'pending') {
        // Keep completed ride visible until payment is collected.
      } else if (_currentRide?.status != 'completed') {
        _currentRide = null;
      }
      notifyListeners();
    }, onError: _onFirestoreStreamError);
  }

  void stopListening() {
    _pendingSub?.cancel();
    _activeSub?.cancel();
    _pendingPollTimer?.cancel();
    _pendingSub = null;
    _activeSub = null;
    _pendingPollTimer = null;
    _pushNotifiedRideIds.clear();
    _dialogTriggeredRideIds.clear();
    onNearbyRideRequest = null;
  }

  void resetSession() {
    stopListening();
    _locationTimer?.cancel();
    _searchTimer?.cancel();
    _locationTimer = null;
    _searchTimer = null;
    _searchTimerRideId = null;
    _currentRide = null;
    _pendingRides = [];
    _activePendingRides = [];
    _rideHistory = [];
    _isLoading = false;
    _error = null;
    _currentPosition = null;
    _searchTimedOut = false;
    _searchSecondsRemaining = rideSearchTimeoutSeconds;
    notifyListeners();
  }

  // ── Helper: push ride to Firestore after any local write ─────────────────────
  Future<void> _pushRide(Ride ride) async {
    await FirestoreService.instance.syncRide(ride.toFirestoreMap());
  }

  int _remainingSearchSeconds(Ride ride) {
    final elapsed = DateTime.now().difference(ride.createdAt).inSeconds;
    return (rideSearchTimeoutSeconds - elapsed).clamp(0, rideSearchTimeoutSeconds);
  }

  void _syncPendingSearchTimer(Ride ride) {
    if (ride.id == null || ride.status != 'pending') return;

    final remaining = _remainingSearchSeconds(ride);
    _searchSecondsRemaining = remaining;
    if (remaining <= 0) {
      unawaited(expirePendingRide(ride.id!));
      return;
    }

    if (_searchTimerRideId == ride.id && _searchTimer != null) return;
    _startSearchTimer(ride.id!);
  }

  void _startSearchTimer(int rideId) {
    _stopSearchTimer();
    _searchTimerRideId = rideId;
    _searchTimedOut = false;

    Future<void> tick() async {
      Ride? ride = _currentRide;
      if (ride?.id != rideId || ride?.status != 'pending') {
        ride = await RideService.instance.getRideById(rideId);
        if (ride != null && ride.status == 'pending') {
          _currentRide = ride;
        }
      }

      if (ride?.id != rideId || ride?.status != 'pending') {
        _stopSearchTimer();
        return;
      }

      final remaining = _remainingSearchSeconds(ride!);
      _searchSecondsRemaining = remaining;
      notifyListeners();

      if (remaining <= 0) {
        _stopSearchTimer();
        await expirePendingRide(rideId);
      }
    }

    unawaited(tick());
    _searchTimer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void _stopSearchTimer() {
    _searchTimer?.cancel();
    _searchTimer = null;
    _searchTimerRideId = null;
  }

  /// Customer search timed out — no driver accepted within 1 minute.
  Future<void> expirePendingRide(int rideId) async {
    final ride = await RideService.instance.getRideById(rideId);
    if (ride == null || ride.status != 'pending') return;

    final cancelled = await RideService.instance.cancelPendingRide(rideId);
    if (!cancelled) return;

    _currentRide = await RideService.instance.getRideById(rideId);
    if (_currentRide != null) {
      await _pushRide(_currentRide!);
    }
    _pushNotifiedRideIds.remove(rideId);
    _searchTimedOut = true;
    _stopSearchTimer();
    final clientId = _currentRide?.clientId;
    if (clientId != null) {
      await NotificationService.instance.notifyRideStatusToCustomer(
        clientId: clientId,
        rideId: rideId,
        title: '⚠️ Ride Request Expired',
        body: 'No drivers available for your ride. Please try again.',
        type: 'ride_expired',
      );
    }
    notifyListeners();
  }

  PendingRideRequest toPendingRideRequest(Ride ride) {
    final elapsed = DateTime.now().difference(ride.createdAt).inSeconds;
    final remaining = rideSearchTimeoutSeconds - elapsed;
    return PendingRideRequest(
      rideId: ride.id!,
      pickupAddress: ride.pickupAddress,
      destinationAddress: ride.destinationAddress,
      tripCost: ride.fare,
      distance: ride.distanceKm,
      clientName: ride.clientName ?? 'Customer',
      clientPhone: ride.clientPhone ?? '',
      createdAt: ride.createdAt,
      secondsRemaining: remaining.clamp(0, rideSearchTimeoutSeconds),
    );
  }

  /// Request a new ride
  Future<Ride?> requestRide({
    required int clientId,
    required String pickupAddress,
    required double pickupLat,
    required double pickupLng,
    required String destinationAddress,
    required double destinationLat,
    required double destinationLng,
    required String clientPhone,
    required String clientName,
    String paymentMethod = 'cash',
  }) async {
    _isLoading = true;
    _error = null;
    _searchTimedOut = false;
    notifyListeners();

    try {
      final distanceKm = RideService.calculateDistance(
          pickupLat, pickupLng, destinationLat, destinationLng);
      final fare = Ride.calculateFare(distanceKm);

      final ride = Ride(
        clientId: clientId,
        pickupAddress: pickupAddress,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        destinationAddress: destinationAddress,
        destinationLat: destinationLat,
        destinationLng: destinationLng,
        distanceKm: distanceKm,
        fare: fare,
        paymentMethod: paymentMethod,
        clientPhone: clientPhone,
        clientName: clientName,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      _currentRide = await RideService.instance.createRide(ride);
      if (_currentRide != null) {
        try {
          await _pushRide(_currentRide!);
          NotificationService.instance.sendRideRequestToDriversTopic(
            pickupAddress: pickupAddress,
            destinationAddress: destinationAddress,
            fare: _currentRide!.fare,
            distanceKm: _currentRide!.distanceKm,
            rideId: _currentRide!.id!,
          );
          _startSearchTimer(_currentRide!.id!);
        } catch (e) {
          if (_currentRide!.id != null) {
            await RideService.instance.deleteRide(_currentRide!.id!);
          }
          _currentRide = null;
          _error = 'Failed to sync ride (check internet connection). Please try again.';
          return null;
        }
      }
      return _currentRide;
    } catch (e) {
      _error = e.toString();
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load pending rides (for drivers)
  Future<void> loadPendingRides() async {
    await _refreshDriverPosition();
    final all = await RideService.instance.getPendingRides();

    for (final ride in all) {
      if (ride.id != null && !isRideSearchActive(ride)) {
        await _cancelExpiredPendingRide(ride.id!, sourceRide: ride);
      }
    }

    final active = all.where(isRideSearchActive).toList();
    _pendingRides = _filterNearbyRides(active);
    notifyListeners();
  }

  /// Load active ride for client
  Future<void> loadActiveClientRide(int clientId) async {
    await ensureClientSearchActive(clientId);
  }

  /// Load active ride for driver
  Future<void> loadActiveDriverRide(int driverId) async {
    _currentRide = await RideService.instance.getActiveDriverRide(driverId);
    notifyListeners();
  }

  /// Driver accepts ride
  Future<bool> acceptRide(
    int rideId,
    int driverId, {
    Ride? sourceRide,
  }) async {
    final rideData = sourceRide ?? _pendingRideById(rideId);
    final success = await RideService.instance.acceptRide(
      rideId,
      driverId,
      sourceRide: rideData,
    );
    if (success) {
      _stopSearchTimer();
      _currentRide = await RideService.instance.getRideById(rideId);
      if (_currentRide != null) {
        await _pushRide(_currentRide!);
        await NotificationService.instance.notifyRideStatusToCustomer(
          clientId: _currentRide!.clientId,
          rideId: rideId,
          title: '✅ Driver Accepted Your Ride!',
          body:
              '${_currentRide!.driverName ?? 'Your driver'} is heading to pick you up. Phone: ${_currentRide!.driverPhone ?? ''}',
          type: 'ride_accepted',
        );
      }
      _pendingRides.removeWhere((r) => r.id == rideId);
      _pushNotifiedRideIds.remove(rideId);
      notifyListeners();
    }
    return success;
  }

  /// Customer or system cancels a ride that is still pending.
  Future<bool> cancelPendingRide(int rideId) async {
    final cancelled = await RideService.instance.cancelPendingRide(rideId);
    if (!cancelled) return false;

    _currentRide = await RideService.instance.getRideById(rideId);
    if (_currentRide != null) {
      await _pushRide(_currentRide!);
    }
    _pushNotifiedRideIds.remove(rideId);
    _stopSearchTimer();
    await NotificationService.instance.pushRideCancelledToDrivers(rideId: rideId);
    notifyListeners();
    return true;
  }

  /// Customer cancels before the trip starts.
  Future<bool> cancelRideBeforeStart(int rideId) async {
    final ride = await RideService.instance.getRideById(rideId);
    if (ride == null || !ride.canUserCancel) return false;

    final cancelled = await RideService.instance.cancelRideBeforeStart(
      rideId,
      sourceRide: ride,
    );
    if (!cancelled) return false;

    final cancelledRide = await RideService.instance.getRideById(rideId);
    if (cancelledRide != null) {
      await _pushRide(cancelledRide);
    }
    _pushNotifiedRideIds.remove(rideId);
    _stopSearchTimer();
    stopTracking();
    // Drop the cancelled search so an older completed trip cannot replace it.
    _currentRide = null;
    _searchTimedOut = ride.driverId == null;
    if (ride.driverId == null) {
      // Timed-out / cancelled-while-searching — keep timeout flag for UI.
    } else {
      _searchTimedOut = false;
    }

    if (ride.driverId != null) {
      await NotificationService.instance.notifyUser(
        userId: ride.driverId!,
        title: 'Ride Cancelled',
        body: 'Ride #$rideId was cancelled by the customer.',
        channelId: 'ride_requests_channel',
        data: {
          'type': 'ride_cancelled',
          'ride_id': rideId.toString(),
          'click_action': 'FLUTTER_NOTIFICATION_CLICK',
        },
      );
    } else {
      await NotificationService.instance.pushRideCancelledToDrivers(
        rideId: rideId,
      );
    }

    notifyListeners();
    return true;
  }

  /// Admin force-ends an active ride.
  Future<bool> adminEndRide(int rideId) async {
    final ride = await RideService.instance.getRideById(rideId);
    if (ride == null || !ride.canAdminEnd) return false;

    final ended = await RideService.instance.adminEndRide(
      rideId,
      sourceRide: ride,
    );
    if (!ended) return false;

    final updated = await RideService.instance.getRideById(rideId);
    if (updated != null) {
      await _pushRide(updated);
      if (_currentRide?.id == rideId) {
        _currentRide = updated;
        _stopSearchTimer();
        stopTracking();
      }

      await NotificationService.instance.notifyRideStatusToCustomer(
        clientId: updated.clientId,
        rideId: rideId,
        title: 'Ride Ended',
        body: 'Your ride #$rideId was ended by an administrator.',
        type: 'ride_cancelled',
      );

      if (updated.driverId != null) {
        await NotificationService.instance.notifyUser(
          userId: updated.driverId!,
          title: 'Ride Ended',
          body: 'Ride #$rideId was ended by an administrator.',
          channelId: 'ride_requests_channel',
          data: {
            'type': 'ride_cancelled',
            'ride_id': rideId.toString(),
            'click_action': 'FLUTTER_NOTIFICATION_CLICK',
          },
        );
      } else if (ride.status == 'pending') {
        await NotificationService.instance.pushRideCancelledToDrivers(
          rideId: rideId,
        );
      }
    }

    notifyListeners();
    return true;
  }

  /// Update ride status
  Future<void> updateStatus(int rideId, String status) async {
    await RideService.instance.updateRideStatus(rideId, status);
    if (_currentRide?.id == rideId) {
      _currentRide = await RideService.instance.getRideById(rideId);
      if (_currentRide != null) {
        await _pushRide(_currentRide!);
        await _notifyStatusChange(_currentRide!, status);
      }
      notifyListeners();
    }
  }

  Future<void> _notifyStatusChange(Ride ride, String status) async {
    final id = ride.id;
    if (id == null) return;
    final driverName = ride.driverName ?? 'Driver';
    switch (status) {
      case 'driver_arrived':
        await NotificationService.instance.notifyRideStatusToCustomer(
          clientId: ride.clientId,
          rideId: id,
          title: '🚕 Driver Arrived!',
          body: '$driverName is waiting for you at the pickup point.',
          type: 'driver_arrived',
        );
      case 'in_progress':
        await NotificationService.instance.notifyRideStatusToCustomer(
          clientId: ride.clientId,
          rideId: id,
          title: '🚗 Ride In Progress',
          body: '$driverName is taking you to your destination.',
          type: 'ride_in_progress',
        );
      case 'completed':
        await NotificationService.instance.notifyRideStatusToCustomer(
          clientId: ride.clientId,
          rideId: id,
          title: '✨ Ride Completed',
          body:
              'Distance: ${ride.distanceKm.toStringAsFixed(1)} km | Fare: UGX ${ride.fare.toStringAsFixed(0)}',
          type: 'ride_completed',
        );
        await NotificationService.instance.notifyRideStatusToCustomer(
          clientId: ride.clientId,
          rideId: id,
          title: '⭐ Rate Your Driver',
          body: 'Please rate $driverName to help improve our service.',
          type: 'rate_driver',
        );
        if (ride.driverId != null) {
          await NotificationService.instance.notifyUser(
            userId: ride.driverId!,
            title: '💰 Trip Completed',
            body:
                'Ride #$id completed. Fare: UGX ${ride.fare.toStringAsFixed(0)}',
            channelId: 'ride_requests_channel',
            data: {
              'type': 'ride_completed',
              'ride_id': id.toString(),
              'click_action': 'FLUTTER_NOTIFICATION_CLICK',
            },
          );
        }
    }
  }

  /// Complete ride
  Future<void> completeRide(int rideId) async {
    await RideService.instance.completeRide(rideId);
    stopTracking();
    _currentRide = await RideService.instance.getRideById(rideId);
    if (_currentRide != null) {
      await _pushRide(_currentRide!);
      await _notifyStatusChange(_currentRide!, 'completed');
    }
    notifyListeners();
  }

  Future<void> _syncWalletToFirestore(int userId) async {
    try {
      final db = await DatabaseService.instance.database;
      final rows = await db.query(
        'wallets',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      if (rows.isNotEmpty) {
        await FirestoreService.instance.syncWallet(
          userId,
          Map<String, dynamic>.from(rows.first),
        );
      }
    } catch (e) {
      debugPrint('RideProvider wallet sync error: $e');
    }
  }

  /// Cash ride settlement — debits platform commission from driver wallet.
  Future<void> settleCashRide(int rideId) async {
    await RideService.instance.settleCashRide(rideId);
    _currentRide = await RideService.instance.getRideById(rideId);
    if (_currentRide != null) {
      await _pushRide(_currentRide!);
      final driverId = _currentRide!.driverId;
      if (driverId != null) {
        await _syncWalletToFirestore(driverId);
        await NotificationService.instance.notifyUser(
          userId: driverId,
          title: '💰 Wallet Updated',
          body:
              'Cash ride #$rideId settled. UGX ${_currentRide!.driverEarnings.toStringAsFixed(0)} recorded.',
          channelId: 'orders_channel',
          data: {
            'type': 'wallet_credit',
            'ride_id': rideId.toString(),
            'click_action': 'FLUTTER_NOTIFICATION_CLICK',
          },
        );
      }
    }
    notifyListeners();
  }

  /// Mobile money settlement — credits driver net earnings after collection.
  Future<void> settleMobileMoneyRide(int rideId) async {
    await RideService.instance.settleMobileMoneyRide(rideId);
    _currentRide = await RideService.instance.getRideById(rideId);
    if (_currentRide != null) {
      await _pushRide(_currentRide!);
      final driverId = _currentRide!.driverId;
      if (driverId != null) {
        await _syncWalletToFirestore(driverId);
        await NotificationService.instance.notifyUser(
          userId: driverId,
          title: '💰 Wallet Credited',
          body:
              'MoMo payment for ride #$rideId received. UGX ${_currentRide!.driverEarnings.toStringAsFixed(0)} added.',
          channelId: 'orders_channel',
          data: {
            'type': 'wallet_credit',
            'ride_id': rideId.toString(),
            'click_action': 'FLUTTER_NOTIFICATION_CLICK',
          },
        );
      }
    }
    notifyListeners();
  }

  /// Mark payment done (legacy — prefer settle methods)
  Future<void> markPaid(int rideId, String method) async {
    await RideService.instance.markRidePaid(rideId, method);
    _currentRide = await RideService.instance.getRideById(rideId);
    if (_currentRide != null) await _pushRide(_currentRide!);
    notifyListeners();
  }

  /// Start broadcasting driver location (driver side)
  void startBroadcastingLocation(int rideId) {
    _locationTimer?.cancel();
    unawaited(_broadcastDriverLocation(rideId));
    _locationTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(_broadcastDriverLocation(rideId));
    });
  }

  Future<void> _broadcastDriverLocation(int rideId) async {
    try {
      final pos = await LocationService.getCurrentLocation();
      if (pos == null) return;

      _currentPosition = pos;
      await RideService.instance.updateDriverLocation(
        rideId,
        pos.latitude,
        pos.longitude,
      );
      if (_currentRide?.id == rideId) {
        _currentRide = _currentRide?.copyWith(
          driverLat: pos.latitude,
          driverLng: pos.longitude,
        );
        if (_currentRide != null) await _pushRide(_currentRide!);
      }
      notifyListeners();
    } catch (e) {
      debugPrint(
        'RideProvider: failed to broadcast location for ride $rideId: $e',
      );
    }
  }

  void stopTracking() {
    _locationTimer?.cancel();
    _locationTimer = null;
  }

  /// Whether the driver is close enough to the pickup to start the trip.
  bool isDriverAtPickup(Ride ride) {
    final pos = _currentPosition;
    if (pos == null) return false;
    final km = RideService.calculateDistance(
      pos.latitude,
      pos.longitude,
      ride.pickupLat,
      ride.pickupLng,
    );
    return km <= rideProximityThresholdKm;
  }

  /// Whether the driver is close enough to the destination to complete.
  bool isDriverAtDestination(Ride ride) {
    final pos = _currentPosition;
    if (pos == null) return false;
    final km = RideService.calculateDistance(
      pos.latitude,
      pos.longitude,
      ride.destinationLat,
      ride.destinationLng,
    );
    return km <= rideProximityThresholdKm;
  }

  /// Load ride history for client
  Future<void> loadClientHistory(int clientId) async {
    _rideHistory = await RideService.instance.getClientRides(clientId);
    notifyListeners();
  }

  /// Load ride history for driver
  Future<void> loadDriverHistory(int driverId) async {
    _rideHistory = await RideService.instance.getDriverRides(driverId);
    notifyListeners();
  }

  void clearCurrentRide() {
    _stopSearchTimer();
    _searchTimedOut = false;
    _currentRide = null;
    notifyListeners();
  }

  void resetSearchState() {
    _searchTimedOut = false;
    _searchSecondsRemaining = rideSearchTimeoutSeconds;
    notifyListeners();
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    _searchTimer?.cancel();
    _pendingSub?.cancel();
    _activeSub?.cancel();
    super.dispose();
  }
}
