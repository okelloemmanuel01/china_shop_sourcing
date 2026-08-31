import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/ride_provider.dart';
import '../../models/ride.dart';
import '../../utils/ride_route_helper.dart';
import '../../widgets/ride_contact_sheet.dart';
import '../../services/location_service.dart';
import '../../theme/pikup_colors.dart';


class RideTrackingScreen extends StatefulWidget {
  const RideTrackingScreen({super.key});

  @override
  State<RideTrackingScreen> createState() => _RideTrackingScreenState();
}

class _RideTrackingScreenState extends State<RideTrackingScreen>
    with TickerProviderStateMixin {
  GoogleMapController? _mapController;
  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};
  String? _lastRoutePhase;
  String? _eta;
  bool _navigatedToPayment = false; // Prevent infinite navigation loop

  // Pulse animation for the "searching" state
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  // Track last driver position to smoothly animate camera
  LatLng? _lastDriverPos;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 1))
      ..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.6, end: 1.0).animate(_pulseCtrl);

    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  void _init() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final rides = Provider.of<RideProvider>(context, listen: false);
    if (auth.user != null) {
      rides.listenToActiveClientRide(auth.user!.id!);
      rides.resumeActiveClientRide(auth.user!.id!);
      LocationService.requestLocationPermission();
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    Provider.of<RideProvider>(context, listen: false).stopTracking();
    _mapController?.dispose();
    super.dispose();
  }

  String _routePhase(Ride ride) {
    if (ride.status == 'pending') return 'none';
    if (ride.status == 'accepted' || ride.status == 'driver_arrived') {
      return ride.driverLat != null ? 'to_pickup' : 'pickup_dest_preview';
    }
    return 'to_destination';
  }

  Future<void> _loadRoute(Ride ride) async {
    final phase = _routePhase(ride);
    if (phase == 'none') {
      if (_polylines.isNotEmpty) setState(() => _polylines.clear());
      return;
    }

    final driverKey = ride.driverLat != null
        ? '${ride.driverLat!.toStringAsFixed(3)}_${ride.driverLng!.toStringAsFixed(3)}'
        : 'no_driver';
    final phaseKey = '${ride.id}_${ride.status}_${phase}_$driverKey';
    if (_lastRoutePhase == phaseKey) return;
    _lastRoutePhase = phaseKey;
    final pickup = LatLng(ride.pickupLat, ride.pickupLng);
    final dest = LatLng(ride.destinationLat, ride.destinationLng);
    LatLng from;
    LatLng to;

    if (phase == 'to_pickup') {
      from = LatLng(ride.driverLat!, ride.driverLng!);
      to = pickup;
    } else {
      from = pickup;
      to = dest;
    }

    final result = await fetchDrivingRoute(from, to);
    if (!mounted || result == null) return;
    setState(() {
      _eta = '${(result.durationSeconds / 60).round()} min';
      _polylines
        ..clear()
        ..add(Polyline(
          polylineId: const PolylineId('route'),
          points: result.points,
          color: phase == 'to_pickup' ? Colors.blue : context.pikup.accent,
          width: 5,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          jointType: JointType.round,
        ));
    });
    _fitBounds(from, to);
  }

  void _fitBounds(LatLng a, LatLng b) {
    if (_mapController == null) return;
    _mapController!.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(
        southwest: LatLng(
            a.latitude < b.latitude ? a.latitude : b.latitude,
            a.longitude < b.longitude ? a.longitude : b.longitude),
        northeast: LatLng(
            a.latitude > b.latitude ? a.latitude : b.latitude,
            a.longitude > b.longitude ? a.longitude : b.longitude),
      ),
      80,
    ));
  }

  void _updateMarkers(Ride ride) {
    _markers.clear();
    _markers.add(Marker(
      markerId: const MarkerId('pickup'),
      position: LatLng(ride.pickupLat, ride.pickupLng),
      infoWindow: InfoWindow(title: 'Pickup', snippet: ride.pickupAddress),
      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
    ));
    _markers.add(Marker(
      markerId: const MarkerId('destination'),
      position: LatLng(ride.destinationLat, ride.destinationLng),
      infoWindow:
          InfoWindow(title: 'Destination', snippet: ride.destinationAddress),
      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
    ));
    if (ride.driverLat != null && ride.driverLng != null) {
      final driverPos = LatLng(ride.driverLat!, ride.driverLng!);
      _markers.add(Marker(
        markerId: const MarkerId('driver'),
        position: driverPos,
        infoWindow: InfoWindow(title: ride.driverName ?? 'Driver'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ));
      if (_lastDriverPos == null ||
          (_lastDriverPos!.latitude - driverPos.latitude).abs() > 0.0001 ||
          (_lastDriverPos!.longitude - driverPos.longitude).abs() > 0.0001) {
        _lastDriverPos = driverPos;
        if (ride.status == 'accepted' ||
            ride.status == 'driver_arrived' ||
            ride.status == 'in_progress') {
          _lastRoutePhase = null;
          _mapController?.animateCamera(
              CameraUpdate.newLatLngZoom(driverPos, 15));
        }
      }
    }
  }

  void _contactDriver(BuildContext context, Ride ride) {
    final phone = ride.driverPhone;
    if (phone == null || phone.isEmpty) return;
    RideContactSheet.show(
      context,
      name: ride.driverName ?? 'Your Rider',
      phone: phone,
      roleLabel: 'China Shop Sourcing Rider',
      roleIcon: Icons.motorcycle,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<RideProvider>(
      builder: (context, rideProvider, _) {
        final ride = rideProvider.currentRide;

        if (rideProvider.searchTimedOut ||
            (ride != null &&
                ride.status == 'cancelled' &&
                ride.driverId == null)) {
          return _NoDriverFoundScreen(
            onRetry: () {
              rideProvider.resetSearchState();
              rideProvider.clearCurrentRide();
              Navigator.pop(context);
            },
          );
        }

        if (rideProvider.isSearchingForDriver ||
            ride == null ||
            ride.status == 'pending') {
          return _SearchingScreen(
            pulseAnim: _pulseAnim,
            secondsRemaining: rideProvider.searchSecondsRemaining,
            onCancel: () async {
              if (ride?.id != null) {
                await rideProvider.cancelRideBeforeStart(ride!.id!);
              }
              rideProvider.resetSearchState();
              rideProvider.clearCurrentRide();
              if (context.mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            },
          );
        }

        _updateMarkers(ride);
        _loadRoute(ride);

        // Payment is collected by the driver (cash or mobile money) — stay on tracking screen.
        if (ride.status == 'completed') {
          _navigatedToPayment = true;
        }

        return Scaffold(
          body: Stack(
            children: [
              // ── Full-screen map ──────────────────────────────────────────
              GoogleMap(
                initialCameraPosition: CameraPosition(
                    target: LatLng(ride.pickupLat, ride.pickupLng), zoom: 14),
                onMapCreated: (c) {
                  _mapController = c;
                  _loadRoute(ride);
                },
                markers: _markers,
                polylines: _polylines,
                myLocationEnabled: true,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                mapToolbarEnabled: false,
              ),

              // ── Top bar: status pill + cancel ────────────────────────────
              SafeArea(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      _MapCircleBtn(
                        icon: Icons.arrow_back,
                        onTap: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: _StatusPill(status: ride.status, eta: _eta)),
                      if (ride.canUserCancel) ...[
                        const SizedBox(width: 10),
                        _MapCircleBtn(
                          icon: Icons.close,
                          color: Colors.red.shade400,
                          onTap: () async {
                            final ok = await _confirmCancel(context);
                            if (ok && mounted) {
                              await rideProvider.cancelRideBeforeStart(ride.id!);
                              rideProvider.clearCurrentRide();
                              if (mounted) Navigator.pop(context);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // ── Bottom info sheet ────────────────────────────────────────
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _BottomSheet(
                  ride: ride,
                  eta: _eta,
                  onContact: () => _contactDriver(context, ride),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<bool> _confirmCancel(BuildContext ctx) async {
    return await showDialog<bool>(
          context: ctx,
          builder: (_) => AlertDialog(
            title: const Text('Cancel Ride?'),
            content: const Text(
              'You can cancel before your trip starts. Are you sure you want to cancel?',
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('No')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Yes',
                      style: TextStyle(color: Colors.red))),
            ],
          ),
        ) ??
        false;
  }
}

// ── Searching screen (no ride yet) ─────────────────────────────────────────────

class _SearchingScreen extends StatelessWidget {
  final Animation<double> pulseAnim;
  final int secondsRemaining;
  final VoidCallback onCancel;

  const _SearchingScreen({
    required this.pulseAnim,
    required this.secondsRemaining,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Finding a Rider')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: pulseAnim,
                builder: (_, __) => Transform.scale(
                  scale: pulseAnim.value,
                  child: Container(
                    width: 90,
                    height: 90,
                    decoration: BoxDecoration(
                      color: context.pikup.accent.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.motorcycle, color: context.pikup.accent, size: 42),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'Searching for nearby riders...',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                'Drivers in your area are being notified',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Text(
                '${secondsRemaining}s',
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  color: context.pikup.accent,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Search ends in 1 minute',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: context.pikup.accent),
              ),
              const SizedBox(height: 28),
              OutlinedButton(
                onPressed: onCancel,
                child: const Text('Cancel Search'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoDriverFoundScreen extends StatelessWidget {
  final VoidCallback onRetry;

  const _NoDriverFoundScreen({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Ride Unavailable')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.motorcycle_outlined, size: 72, color: Colors.grey.shade400),
              const SizedBox(height: 20),
              const Text(
                'No nearby ride found',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                'No drivers accepted your request within 1 minute. Please try again.',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: onRetry,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.pikup.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('Try Again', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Status pill ────────────────────────────────────────────────────────────────

class _StatusPill extends StatelessWidget {
  final String status;
  final String? eta;
  const _StatusPill({required this.status, this.eta});

  @override
  Widget build(BuildContext context) {
    final info = _info(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: info.color,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black12)],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(info.icon, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Text(info.label,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13)),
          if (eta != null && (status == 'accepted')) ...[
            const SizedBox(width: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.25),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(eta!,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600)),
            ),
          ],
        ],
      ),
    );
  }

  ({String label, Color color, IconData icon}) _info(BuildContext context, String s) {
    switch (s) {
      case 'pending':
        return (
          label: 'Finding your rider...',
          color: context.pikup.accent,
          icon: Icons.search
        );
      case 'accepted':
        return (
          label: 'Rider is on the way',
          color: Colors.blue.shade600,
          icon: Icons.motorcycle
        );
      case 'driver_arrived':
        return (
          label: 'Rider has arrived!',
          color: Colors.green.shade600,
          icon: Icons.where_to_vote_outlined
        );
      case 'in_progress':
        return (
          label: 'Trip in progress',
          color: context.pikup.accentLight,
          icon: Icons.navigation
        );
      case 'completed':
        return (
          label: 'Trip completed!',
          color: Colors.teal.shade600,
          icon: Icons.flag
        );
      default:
        return (label: s, color: Colors.grey.shade600, icon: Icons.info_outline);
    }
  }
}

// ── Bottom info sheet ─────────────────────────────────────────────────────────

class _BottomSheet extends StatelessWidget {
  final Ride ride;
  final String? eta;
  final VoidCallback onContact;
  const _BottomSheet(
      {required this.ride, required this.eta, required this.onContact});

  @override
  Widget build(BuildContext context) {
    final pikup = context.pikup;
    return Container(
      decoration: BoxDecoration(
        color: pikup.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: context.isDarkMode
            ? Border.all(color: pikup.cardBorder)
            : null,
        boxShadow: context.isDarkMode
            ? null
            : const [BoxShadow(blurRadius: 20, color: Colors.black26)],
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).padding.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 16),

          if (ride.status == 'completed') ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Column(
                children: [
                  const Icon(Icons.check_circle, color: Colors.green, size: 40),
                  const SizedBox(height: 8),
                  const Text(
                    'Trip Completed',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: Colors.green,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ride.paymentMethod == 'mobile_money'
                        ? 'Payment collected by your rider via mobile money.'
                        : 'Pay your rider in cash if you have not already.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Fare: UGX ${ride.fare.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ] else if (ride.driverName != null) ...[
            _DriverCard(ride: ride, eta: eta, onContact: onContact),
            const Divider(height: 20),
          ] else
            _WaitingForDriver(),

          // ── Route summary ─────────────────────────────────────────────
          _RouteRow(
              icon: Icons.radio_button_checked,
              color: Colors.green,
              label: 'From',
              address: ride.pickupAddress),
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Container(
                width: 2, height: 12, color: Colors.grey.shade200),
          ),
          _RouteRow(
              icon: Icons.location_on,
              color: context.pikup.accent,
              label: 'To',
              address: ride.destinationAddress),
          const SizedBox(height: 12),

          // ── Fare + trip info chips ─────────────────────────────────────
          Row(
            children: [
              _Chip(
                  icon: Icons.route,
                  text: '${ride.distanceKm.toStringAsFixed(1)} km'),
              const SizedBox(width: 8),
              _Chip(
                  icon: ride.paymentMethod == 'cash'
                      ? Icons.payments_outlined
                      : Icons.phone_android,
                  text: ride.paymentMethod == 'cash'
                      ? 'Cash'
                      : 'Mobile Money'),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                    color: context.pikup.accent,
                    borderRadius: BorderRadius.circular(20)),
                child: Text(
                  'UGX ${ride.fare.toStringAsFixed(0)}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DriverCard extends StatelessWidget {
  final Ride ride;
  final String? eta;
  final VoidCallback onContact;
  const _DriverCard(
      {required this.ride, required this.eta, required this.onContact});

  @override
  Widget build(BuildContext context) {
    final pikup = context.pikup;
    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: pikup.accent.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.motorcycle, color: pikup.accent, size: 26),
        ),
        const SizedBox(width: 12),
        // Name + subtitle
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ride.driverName!,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: pikup.textPrimary,
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.motorcycle,
                      size: 13, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text('Your Rider',
                      style: TextStyle(
                          color: Colors.grey.shade500, fontSize: 12)),
                  if (eta != null &&
                      (ride.status == 'accepted' ||
                          ride.status == 'driver_arrived')) ...[
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        ride.status == 'driver_arrived'
                            ? 'Arrived!'
                            : 'ETA $eta',
                        style: TextStyle(
                            color: ride.status == 'driver_arrived'
                                ? Colors.green
                                : Colors.blue.shade700,
                            fontSize: 11,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        if (ride.driverPhone != null && ride.driverPhone!.isNotEmpty)
          Material(
            color: Colors.green.shade50,
            shape: const CircleBorder(),
            child: InkWell(
              onTap: onContact,
              customBorder: const CircleBorder(),
              child: const SizedBox(
                width: 46,
                height: 46,
                child: Icon(Icons.phone_in_talk, color: Colors.green, size: 22),
              ),
            ),
          ),
      ],
    );
  }
}

class _WaitingForDriver extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: Colors.grey.shade400),
          ),
          const SizedBox(width: 10),
          Text('Searching for a rider nearby...',
              style:
                  TextStyle(color: Colors.grey.shade600, fontSize: 14)),
        ],
      ),
    );
  }
}

// ── Shared tiny widgets ────────────────────────────────────────────────────────

class _MapCircleBtn extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final VoidCallback onTap;
  const _MapCircleBtn({required this.icon, required this.onTap, this.color});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black12)],
          ),
          child: Icon(icon, size: 20, color: color ?? Colors.black87),
        ),
      );
}

class _RouteRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String address;
  const _RouteRow(
      {required this.icon,
      required this.color,
      required this.label,
      required this.address});

  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade500,
                      fontWeight: FontWeight.w500)),
              Text(address,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ]);
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Chip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.grey.shade600),
            const SizedBox(width: 4),
            Text(text,
                style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w500)),
          ],
        ),
      );
}
