import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/ride_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../models/ride.dart';
import '../../services/iotec_service.dart';
import '../../services/settings_service.dart';
import '../../widgets/withdrawal_panel.dart';
import '../../utils/ride_route_helper.dart';
import '../../widgets/ride_request_dialog.dart';
import '../../widgets/ride_contact_sheet.dart';
import '../../theme/pikup_colors.dart';
import '../user/profile_screen.dart';
import '../user/settings_screen.dart';
import '../../services/location_service.dart';


class DriverDashboard extends StatefulWidget {
  const DriverDashboard({super.key});

  @override
  State<DriverDashboard> createState() => _DriverDashboardState();
}

class _DriverDashboardState extends State<DriverDashboard> {
  int _tab = 0;
  final Set<int> _shownRequestDialogs = {};
  final Set<int> _rejectedRideIds = {};
  int? _openDialogRideId;
  RideProvider? _rideProvider;
  double _rideCommissionPct = 10;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  void _init() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final rideProvider = Provider.of<RideProvider>(context, listen: false);
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    if (auth.user != null) {
      _rideProvider = rideProvider;
      rideProvider.registerNearbyRideRequestHandler(_showRideRequestDialog);
      rideProvider.listenToPendingRides();
      rideProvider.listenToActiveDriverRide(auth.user!.id!);
      walletProvider.initializeWallet(auth.user!.id!);
    }
    SettingsService.instance.rideCommissionPct.then((pct) {
      if (mounted) setState(() => _rideCommissionPct = pct);
    });
  }

  void _showRideRequestDialog(Ride ride) {
    if (!mounted || ride.id == null || _openDialogRideId != null) return;
    final rideProvider = Provider.of<RideProvider>(context, listen: false);
    if (!rideProvider.isRideSearchActive(ride)) return;
    final force = rideProvider.shouldForceRideDialog(ride.id!);
    if (!force && _shownRequestDialogs.contains(ride.id)) return;
    if (_rejectedRideIds.contains(ride.id)) return;
    if (rideProvider.currentRide != null) return;

    _shownRequestDialogs.add(ride.id!);
    _openDialogRideId = ride.id;
    final request = rideProvider.toPendingRideRequest(ride);
    final rideId = ride.id!;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => RideRequestDialog(
        rideRequest: request,
        onAccept: () => _handleDialogAccept(ride, rideProvider),
        onReject: () => _handleDialogReject(rideId),
      ),
    ).then((_) {
      _openDialogRideId = null;
      _shownRequestDialogs.remove(rideId);
    });
  }

  void _handleDialogReject(int rideId) {
    _openDialogRideId = null;
    _rejectedRideIds.add(rideId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Ride declined')),
    );
  }

  void _handleDialogAccept(Ride ride, RideProvider rideProvider) {
    _openDialogRideId = null;
    _acceptRide(ride, rideProvider);
  }

  @override
  void dispose() {
    _rideProvider?.registerNearbyRideRequestHandler(null);
    super.dispose();
  }

  void _openProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  void _onMenuSelected(String value) {
    switch (value) {
      case 'profile':
        _openProfile();
        break;
      case 'settings':
        _openSettings();
        break;
      case 'logout':
        Provider.of<AuthProvider>(context, listen: false).logout();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('China Shop Sourcing Driver'),
        backgroundColor: context.pikup.accent,
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _init),
          PopupMenuButton<String>(
            onSelected: _onMenuSelected,
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'profile',
                child: ListTile(
                  leading: Icon(Icons.person_outlined),
                  title: Text('Profile'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'settings',
                child: ListTile(
                  leading: Icon(Icons.settings_outlined),
                  title: Text('Settings'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'logout',
                child: ListTile(
                  leading: Icon(Icons.logout, color: Colors.red),
                  title: Text('Logout', style: TextStyle(color: Colors.red)),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: Consumer<RideProvider>(
        builder: (context, rideProvider, _) {
          return Column(
            children: [
              // Driver info bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: context.pikup.accent.withOpacity(0.08),
                child: Row(
                  children: [
                    CircleAvatar(backgroundColor: context.pikup.accent, child: Icon(Icons.person, color: Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(auth.user?.name ?? 'Driver', style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text(auth.user?.phone ?? '', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(12)),
                      child: const Text('Online', style: TextStyle(color: Colors.white, fontSize: 12)),
                    ),
                  ],
                ),
              ),

              // Tab bar
              Row(
                children: [
                  _TabBtn('Home', 0, _tab, () => setState(() => _tab = 0)),
                  _TabBtn('Available', 1, _tab, () => setState(() => _tab = 1)),
                  _TabBtn('Active', 2, _tab, () => setState(() => _tab = 2)),
                  _TabBtn('History', 3, _tab, () {
                    setState(() => _tab = 3);
                    if (auth.user != null) rideProvider.loadDriverHistory(auth.user!.id!);
                  }),
                ],
              ),

              Expanded(
                child: _tab == 0
                    ? _HomeWalletTab(
                        userId: auth.user?.id,
                        phone: auth.user?.phone,
                      )
                    : _tab == 1
                        ? _AvailableRidesTab(
                            rides: rideProvider.pendingRides,
                            onAccept: (ride) => _acceptRide(ride, rideProvider),
                            onRefresh: () => rideProvider.listenToPendingRides(),
                          )
                        : _tab == 2
                            ? _ActiveRideTab(
                                ride: rideProvider.currentRide,
                                driverId: auth.user?.id,
                                rideProvider: rideProvider,
                              )
                            : _HistoryTab(
                                rides: rideProvider.rideHistory,
                                commissionPct: _rideCommissionPct,
                              ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _acceptRide(Ride ride, RideProvider rideProvider) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.user == null || !mounted) return;
    final success = await rideProvider.acceptRide(
      ride.id!,
      auth.user!.id!,
      sourceRide: ride,
    );
    if (!mounted) return;
    if (success) {
      rideProvider.startBroadcastingLocation(ride.id!);
      setState(() => _tab = 2);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ride accepted! Head to pickup.')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ride already taken.')),
      );
      rideProvider.loadPendingRides();
    }
  }
}

// ─── Home / Wallet Tab ────────────────────────────────────────────────────────

class _HomeWalletTab extends StatelessWidget {
  final int? userId;
  final String? phone;
  const _HomeWalletTab({required this.userId, this.phone});

  @override
  Widget build(BuildContext context) {
    if (userId == null) {
      return const Center(child: Text('Sign in to view your wallet'));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: WithdrawalPanel(userId: userId!, defaultPhone: phone),
    );
  }
}

class _TabBtn extends StatelessWidget {
  final String label;
  final int index;
  final int current;
  final VoidCallback onTap;

  const _TabBtn(this.label, this.index, this.current, this.onTap);

  @override
  Widget build(BuildContext context) {
    final selected = index == current;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? context.pikup.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? context.pikup.accent : Colors.grey,
              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }
}

class _AvailableRidesTab extends StatelessWidget {
  final List<Ride> rides;
  final Function(Ride) onAccept;
  final VoidCallback onRefresh;

  const _AvailableRidesTab(
      {required this.rides,
      required this.onAccept,
      required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    if (rides.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.local_taxi, size: 64, color: Colors.grey),
            const SizedBox(height: 12),
            const Text('No pending rides',
                style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
              style: ElevatedButton.styleFrom(
                  backgroundColor: context.pikup.accent,
                  foregroundColor: Colors.white),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: rides.length,
        itemBuilder: (_, i) {
          final ride = rides[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.person, color: context.pikup.accent),
                      const SizedBox(width: 8),
                      Text(ride.clientName ?? 'Client',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: context.pikup.accent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'UGX ${ride.fare.toStringAsFixed(0)}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.circle, color: Colors.green, size: 12),
                      const SizedBox(width: 6),
                      Expanded(
                          child: Text(ride.pickupAddress,
                              style: const TextStyle(fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.location_on,
                          color: Colors.red, size: 12),
                      const SizedBox(width: 6),
                      Expanded(
                          child: Text(ride.destinationAddress,
                              style: const TextStyle(fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${ride.distanceKm.toStringAsFixed(1)} km',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => onAccept(ride),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.pikup.accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('Accept Ride'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ActiveRideTab extends StatefulWidget {
  final Ride? ride;
  final int? driverId;
  final RideProvider rideProvider;
  const _ActiveRideTab(
      {required this.ride, required this.driverId, required this.rideProvider});
  @override
  State<_ActiveRideTab> createState() => _ActiveRideTabState();
}

class _ActiveRideTabState extends State<_ActiveRideTab> {
  GoogleMapController? _mapController;
  bool _isProcessingPayment = false;
  String? _paymentMessage;
  double _rideCommissionPct = 10;
  final Set<Polyline> _polylines = {};
  String? _lastRouteKey;
  Timer? _refreshTimer;
  String? _eta;
  bool _locationDenied = false;

  @override
  void initState() {
    super.initState();
    SettingsService.instance.rideCommissionPct.then((pct) {
      if (mounted) setState(() => _rideCommissionPct = pct);
    });
    _startTracking();
    _refreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant _ActiveRideTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ride?.id != oldWidget.ride?.id) {
      _lastRouteKey = null;
      _startTracking();
    }
  }

  Future<void> _startTracking() async {
    final ride = widget.ride;
    if (ride?.id == null) return;

    final granted = await LocationService.requestLocationPermission();
    if (!granted && mounted) setState(() => _locationDenied = true);

    widget.rideProvider.startBroadcastingLocation(ride!.id!);
    await widget.rideProvider.refreshDriverPosition();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  String _routePhase(Ride ride) {
    if (ride.status == 'accepted' || ride.status == 'driver_arrived') {
      return 'to_pickup';
    }
    if (ride.status == 'in_progress') return 'to_destination';
    return 'none';
  }

  String _routeCacheKey(Ride ride, RideProvider provider) {
    final phase = _routePhase(ride);
    final pos = provider.currentPosition;
    final lat = pos?.latitude ?? ride.driverLat ?? ride.pickupLat;
    final lng = pos?.longitude ?? ride.driverLng ?? ride.pickupLng;
    return '${ride.id}_${ride.status}_${phase}_'
        '${lat.toStringAsFixed(3)}_${lng.toStringAsFixed(3)}';
  }

  LatLng? _driverLatLng(Ride ride, RideProvider provider) {
    final pos = provider.currentPosition;
    if (pos != null) return LatLng(pos.latitude, pos.longitude);
    if (ride.driverLat != null && ride.driverLng != null) {
      return LatLng(ride.driverLat!, ride.driverLng!);
    }
    return null;
  }

  Future<void> _loadRoute(Ride ride, RideProvider provider) async {
    final phase = _routePhase(ride);
    if (phase == 'none') {
      if (_polylines.isNotEmpty) setState(() => _polylines.clear());
      return;
    }

    final cacheKey = _routeCacheKey(ride, provider);
    if (_lastRouteKey == cacheKey) return;
    _lastRouteKey = cacheKey;

    final pickup = LatLng(ride.pickupLat, ride.pickupLng);
    final dest = LatLng(ride.destinationLat, ride.destinationLng);
    final driver = _driverLatLng(ride, provider);
    final from = phase == 'to_pickup'
        ? (driver ?? pickup)
        : pickup;
    final to = phase == 'to_pickup' ? pickup : dest;

    final result = await fetchDrivingRoute(from, to);
    if (!mounted || result == null) return;
    setState(() {
      _eta = '${(result.durationSeconds / 60).round()} min';
      _polylines
        ..clear()
        ..add(Polyline(
          polylineId: const PolylineId('driver_route'),
          points: result.points,
          color: phase == 'to_pickup' ? Colors.blue : context.pikup.accent,
          width: 5,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ));
    });
    _fitCamera(from, to);
  }

  void _fitCamera(LatLng a, LatLng b) {
    _mapController?.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(
        southwest: LatLng(
          a.latitude < b.latitude ? a.latitude : b.latitude,
          a.longitude < b.longitude ? a.longitude : b.longitude,
        ),
        northeast: LatLng(
          a.latitude > b.latitude ? a.latitude : b.latitude,
          a.longitude > b.longitude ? a.longitude : b.longitude,
        ),
      ),
      70,
    ));
  }

  Set<Marker> _buildMarkers(Ride ride, RideProvider provider) {
    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('pickup'),
        position: LatLng(ride.pickupLat, ride.pickupLng),
        infoWindow: InfoWindow(title: 'Pickup', snippet: ride.pickupAddress),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
      ),
      Marker(
        markerId: const MarkerId('destination'),
        position: LatLng(ride.destinationLat, ride.destinationLng),
        infoWindow: InfoWindow(
          title: 'Destination',
          snippet: ride.destinationAddress,
        ),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
      ),
    };

    final driver = _driverLatLng(ride, provider);
    if (driver != null) {
      markers.add(Marker(
        markerId: const MarkerId('driver'),
        position: driver,
        infoWindow: InfoWindow(title: 'You', snippet: 'Your location'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ));
    }

    return markers;
  }

  ({String label, IconData icon, Color color, String nextStatus})? _accentAction(
      Ride ride, RideProvider provider) {
    switch (ride.status) {
      case 'accepted':
        return (
          label: "I've Arrived",
          icon: Icons.where_to_vote_rounded,
          color: Colors.orange.shade700,
          nextStatus: 'driver_arrived',
        );
      case 'driver_arrived':
        return (
          label: 'Start Ride',
          icon: Icons.play_circle_outline,
          color: Colors.green.shade600,
          nextStatus: 'in_progress',
        );
      case 'in_progress':
        return (
          label: 'End Trip',
          icon: Icons.flag_outlined,
          color: context.pikup.accent,
          nextStatus: 'completed',
        );
      default:
        return null;
    }
  }

  String _actionHint(Ride ride, RideProvider provider) {
    final distPickup = provider.distanceToPickupKm(ride);
    final distDest = provider.distanceToDestinationKm(ride);

    switch (ride.status) {
      case 'accepted':
        if (distPickup != null) {
          return 'Navigate to pickup · ${formatRideDistance(distPickup)}';
        }
        return 'Enable location and head to the customer pickup';
      case 'driver_arrived':
        return provider.isDriverAtPickup(ride)
            ? 'At pickup — ready to start the trip'
            : 'Waiting for customer at pickup';
      case 'in_progress':
        if (distDest != null) {
          return 'Trip in progress · ${formatRideDistance(distDest)} to destination';
        }
        return 'Trip in progress — tap End Trip when you drop off the customer';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;

    if (ride == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.motorcycle, size: 64, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text('No active ride',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 16)),
            const SizedBox(height: 8),
            Text('Accept a ride from the Available tab',
                style: TextStyle(color: Colors.grey.shade400, fontSize: 13)),
          ],
        ),
      );
    }

    final provider = widget.rideProvider;
    final action = _accentAction(ride, provider);
    final hint = _actionHint(ride, provider);
    final pikup = context.pikup;
    _loadRoute(ride, provider);

    final navTarget = ride.status == 'in_progress'
        ? LatLng(ride.destinationLat, ride.destinationLng)
        : LatLng(ride.pickupLat, ride.pickupLng);

    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition: CameraPosition(
            target: LatLng(ride.pickupLat, ride.pickupLng),
            zoom: 14,
          ),
          onMapCreated: (c) => _mapController = c,
          markers: _buildMarkers(ride, provider),
          polylines: _polylines,
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
        ),

        if (_locationDenied)
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Material(
              color: Colors.orange.shade800,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.location_off, color: Colors.white),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Location access needed for navigation',
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ),
                    TextButton(
                      onPressed: _startTracking,
                      child: const Text('Enable',
                          style: TextStyle(color: Colors.white)),
                    ),
                  ],
                ),
              ),
            ),
          ),

        Positioned(
          right: 14,
          bottom: 280,
          child: Column(
            children: [
              _MapFab(
                icon: Icons.navigation_rounded,
                label: 'Navigate',
                onTap: () => openExternalNavigation(
                  lat: navTarget.latitude,
                  lng: navTarget.longitude,
                ),
              ),
              const SizedBox(height: 10),
              _MapFab(
                icon: Icons.my_location,
                onTap: () async {
                  await provider.refreshDriverPosition();
                  final driver = _driverLatLng(ride, provider);
                  if (driver != null) {
                    _mapController?.animateCamera(
                      CameraUpdate.newLatLngZoom(driver, 15),
                    );
                  }
                },
              ),
            ],
          ),
        ),

        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            decoration: BoxDecoration(
              color: pikup.card,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              border: context.isDarkMode
                  ? Border.all(color: pikup.cardBorder)
                  : null,
              boxShadow: context.isDarkMode
                  ? null
                  : const [BoxShadow(blurRadius: 20, color: Colors.black26)],
            ),
            padding: EdgeInsets.only(
              left: 18,
              right: 18,
              top: 12,
              bottom: MediaQuery.of(context).padding.bottom + 14,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: pikup.iconMuted.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: pikup.accent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.person, color: pikup.accent, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ride.clientName ?? 'Customer',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: pikup.textPrimary,
                            ),
                          ),
                          Text(
                            _statusLabel(ride.status),
                            style: TextStyle(
                              color: _statusColor(ride.status),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (ride.clientPhone != null &&
                        ride.clientPhone!.isNotEmpty)
                      _ContactBtn(
                        onTap: () => RideContactSheet.show(
                          context,
                          name: ride.clientName ?? 'Customer',
                          phone: ride.clientPhone!,
                          roleLabel: 'Customer',
                          roleIcon: Icons.person,
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),

                // ── Route rows ─────────────────────────────────────────
                _RideRow(icon: Icons.circle, color: Colors.green,
                    label: 'Pickup', address: ride.pickupAddress),
                Padding(padding: const EdgeInsets.only(left: 10),
                    child: Container(width: 2, height: 10, color: Colors.grey.shade200)),
                _RideRow(icon: Icons.location_on, color: Colors.red,
                    label: 'Drop-off', address: ride.destinationAddress),

                const SizedBox(height: 12),

                // ── Fare chip ──────────────────────────────────────────
                Row(
                  children: [
                    Flexible(
                      child: _MiniChip(
                        icon: Icons.route,
                        text: '${ride.distanceKm.toStringAsFixed(1)} km',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: _MiniChip(
                        icon: ride.paymentMethod == 'cash'
                            ? Icons.payments_outlined
                            : Icons.phone_android,
                        text: ride.paymentMethod == 'cash'
                            ? 'Cash'
                            : 'MoMo',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                          color: context.pikup.accent,
                          borderRadius: BorderRadius.circular(20)),
                      child: Text('UGX ${ride.fare.toStringAsFixed(0)}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13)),
                    ),
                  ],
                ),

                if (hint.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: pikup.accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.navigation, color: pikup.accent, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            hint,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: pikup.textPrimary,
                            ),
                          ),
                        ),
                        if (_eta != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: pikup.surfaceMuted,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _eta!,
                              style: TextStyle(
                                color: pikup.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                if (action != null)
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: () async {
                        if (action.nextStatus == 'completed') {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('End Trip?'),
                              content: const Text(
                                'Mark this ride as completed and proceed to payment?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('End Trip'),
                                ),
                              ],
                            ),
                          );
                          if (confirm != true || !mounted) return;
                          await widget.rideProvider.completeRide(ride.id!);
                          if (ride.paymentMethod == 'cash') {
                            await widget.rideProvider.settleCashRide(ride.id!);
                            await _refreshDriverWallet();
                          }
                        } else {
                          await widget.rideProvider.updateStatus(
                            ride.id!,
                            action.nextStatus,
                          );
                          _lastRouteKey = null;
                        }
                      },
                      icon: Icon(action.icon),
                      label: Text(
                        action.label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: action.color,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),

                // ── Mobile money collection (completed + unpaid) ───────
                if (ride.status == 'completed' &&
                    ride.paymentStatus == 'pending' &&
                    ride.paymentMethod == 'mobile_money') ...[
                  const SizedBox(height: 4),
                  _MobileMoneyCollectForm(
                    clientPhone: ride.clientPhone ?? '',
                    fare: ride.fare,
                    driverEarnings: ride.driverEarningsAt(_rideCommissionPct),
                    commission: ride.adminCommissionAt(_rideCommissionPct),
                    isProcessing: _isProcessingPayment,
                    onCollect: (phone) async {
                      setState(() {
                        _isProcessingPayment = true;
                        _paymentMessage =
                            'Sending MoMo prompt to customer...';
                      });
                      final iotec = IoTecService();
                      final result = await iotec.initiatePaymentCollection(
                        phoneNumber: phone,
                        amount: ride.fare,
                        reference: 'RIDE-${ride.id}',
                        customerName: ride.clientName ?? 'Client',
                      );
                      if (!mounted) return;
                      if (result == null || result['success'] != true) {
                        setState(() {
                          _isProcessingPayment = false;
                          _paymentMessage = result?['message'] ??
                              'MoMo request failed. Try again.';
                        });
                        return;
                      }

                      final txId = result['id']?.toString();
                      if (txId == null || txId.isEmpty) {
                        setState(() {
                          _isProcessingPayment = false;
                          _paymentMessage =
                              'MoMo request sent but no transaction ID returned.';
                        });
                        return;
                      }

                      setState(() {
                        _paymentMessage =
                            'Waiting for customer to enter their MoMo PIN...';
                      });

                      final paid = await iotec.waitForCollectionSuccess(
                        txId,
                        shouldCancel: () => !mounted,
                      );
                      if (!mounted) return;

                      if (paid) {
                        setState(() {
                          _paymentMessage =
                              'Payment confirmed. Crediting your wallet...';
                        });
                        await widget.rideProvider
                            .settleMobileMoneyRide(ride.id!);
                        await _refreshDriverWallet();
                        if (!mounted) return;
                        setState(() {
                          _isProcessingPayment = false;
                          _paymentMessage =
                              'UGX ${ride.driverEarningsAt(_rideCommissionPct).toStringAsFixed(0)} credited to your wallet.';
                        });
                      } else {
                        setState(() {
                          _isProcessingPayment = false;
                          _paymentMessage =
                              'Payment not completed. Ask the customer to approve on their phone, then tap Request again.';
                        });
                      }
                    },
                  ),
                  if (_paymentMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(_paymentMessage!,
                            style: const TextStyle(color: Colors.blue)),
                      ),
                    ),
                ],

                // ── Ride completed + paid ──────────────────────────────
                if (ride.status == 'completed' &&
                    ride.paymentStatus == 'paid') ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.check_circle,
                            color: Colors.green, size: 36),
                        const SizedBox(height: 6),
                        const Text('Ride Completed!',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.green,
                                fontSize: 16)),
                        if (ride.paymentMethod == 'cash')
                          Text(
                            'Cash received: UGX ${ride.fare.toStringAsFixed(0)}\n'
                            'Platform commission debited: UGX ${ride.adminCommissionAt(_rideCommissionPct).toStringAsFixed(0)}',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade700),
                          )
                        else
                          Text(
                            'UGX ${ride.driverEarningsAt(_rideCommissionPct).toStringAsFixed(0)} credited to your wallet',
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: widget.rideProvider.clearCurrentRide,
                            style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10))),
                            child: const Text('Done'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _statusLabel(String s) {
    switch (s) {
      case 'accepted': return 'Head to pickup';
      case 'driver_arrived': return 'Waiting for customer';
      case 'in_progress': return 'Trip in progress';
      case 'completed': return 'Trip completed';
      default: return s;
    }
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'accepted': return Colors.blue.shade600;
      case 'driver_arrived': return Colors.orange.shade700;
      case 'in_progress': return context.pikup.accent;
      case 'completed': return Colors.green;
      default: return Colors.grey;
    }
  }

  Future<void> _refreshDriverWallet() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.user?.id != null) {
      await Provider.of<WalletProvider>(context, listen: false)
          .loadWallet(auth.user!.id!);
    }
  }
}

// ── Shared small widgets for active ride ──────────────────────────────────────

class _RideRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String address;
  const _RideRow({required this.icon, required this.color,
      required this.label, required this.address});
  @override
  Widget build(BuildContext context) => Row(children: [
    Icon(icon, color: color, size: 18),
    const SizedBox(width: 10),
    Expanded(child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
        Text(address, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    )),
  ]);
}

class _MiniChip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _MiniChip({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(20)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 13, color: Colors.grey.shade600),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey.shade700,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ]),
  );
}

class _MapFab extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? label;

  const _MapFab({required this.icon, required this.onTap, this.label});

  @override
  Widget build(BuildContext context) {
    final pikup = context.pikup;
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      color: pikup.card,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: pikup.accent, size: 20),
              if (label != null) ...[
                const SizedBox(width: 6),
                Text(label!,
                    style: TextStyle(
                      color: pikup.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    )),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ContactBtn extends StatelessWidget {
  final VoidCallback onTap;
  const _ContactBtn({required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.green.shade50,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: const SizedBox(
            width: 44,
            height: 44,
            child: Icon(Icons.phone_in_talk, color: Colors.green, size: 22),
          ),
        ),
      );
}

class _MobileMoneyCollectForm extends StatefulWidget {
  final String clientPhone;
  final double fare;
  final double driverEarnings;
  final double commission;
  final bool isProcessing;
  final Function(String) onCollect;

  const _MobileMoneyCollectForm({
    required this.clientPhone,
    required this.fare,
    required this.driverEarnings,
    required this.commission,
    required this.isProcessing,
    required this.onCollect,
  });

  @override
  State<_MobileMoneyCollectForm> createState() => _MobileMoneyCollectFormState();
}

class _MobileMoneyCollectFormState extends State<_MobileMoneyCollectForm> {
  late final TextEditingController _phoneController;

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController(text: widget.clientPhone);
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Collect Mobile Money Payment',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 6),
            Text(
              'Collect UGX ${widget.fare.toStringAsFixed(0)} from the customer. '
              'UGX ${widget.driverEarnings.toStringAsFixed(0)} will be credited to your wallet '
              'after successful collection (platform fee: UGX ${widget.commission.toStringAsFixed(0)}).',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: "Customer's Phone Number",
                prefixIcon: Icon(Icons.phone),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8)),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: widget.isProcessing
                    ? null
                    : () => widget.onCollect(_phoneController.text.trim()),
                icon: widget.isProcessing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.phone_android),
                label: Text(
                    widget.isProcessing
                        ? 'Waiting for customer payment...'
                        : 'Request UGX ${widget.fare.toStringAsFixed(0)} via MoMo'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.pikup.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
            if (widget.isProcessing) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.pikup.accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Wallet credits automatically after the customer enters their MoMo PIN.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HistoryTab extends StatelessWidget {
  final List<Ride> rides;
  final double commissionPct;

  const _HistoryTab({required this.rides, required this.commissionPct});

  @override
  Widget build(BuildContext context) {
    if (rides.isEmpty) {
      return const Center(
          child: Text('No ride history', style: TextStyle(color: Colors.grey)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: rides.length,
      itemBuilder: (_, i) {
        final ride = rides[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: ride.status == 'completed'
                  ? Colors.green
                  : Colors.grey,
              child: const Icon(Icons.local_taxi, color: Colors.white, size: 18),
            ),
            title: Text(ride.destinationAddress,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
                '${ride.distanceKm.toStringAsFixed(1)} km • ${ride.status}'),
            trailing: Text(
              'UGX ${ride.driverEarningsAt(commissionPct).toStringAsFixed(0)}',
              style: TextStyle(
                  fontWeight: FontWeight.bold, color: context.pikup.accent),
            ),
          ),
        );
      },
    );
  }
}
