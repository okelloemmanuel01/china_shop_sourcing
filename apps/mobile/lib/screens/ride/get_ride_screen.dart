import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/ride_provider.dart';
import '../../models/ride.dart';
import '../../services/ride_service.dart';
import '../../services/settings_service.dart';
import '../../services/coverage_service.dart';
import 'ride_tracking_screen.dart';

const _apiKey = 'AIzaSyBIXGr5MRXfxokTsfvIrriutWFp6dUFV80';

class GetRideScreen extends StatefulWidget {
  const GetRideScreen({super.key});
  @override
  State<GetRideScreen> createState() => _GetRideScreenState();
}

class _GetRideScreenState extends State<GetRideScreen> {
  GoogleMapController? _mapController;
  LatLng? _pickupLatLng;
  LatLng? _destinationLatLng;
  String _pickupAddress = 'Getting your location...';
  String _destinationAddress = '';
  double? _distanceKm;
  double? _fare;
  String? _duration;
  bool _isLoadingLocation = true;
  bool _isOrdering = false;
  String _paymentMethod = 'cash';

  final _destController = TextEditingController();
  final _focusNode = FocusNode();
  List<Map<String, String>> _suggestions = []; // [{placeId, description}]
  Timer? _debounce;
  bool _showSuggestions = false;

  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
    _destController.addListener(_onDestinationChanged);
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) setState(() => _showSuggestions = false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _resumeActiveRideIfAny());
  }

  void _resumeActiveRideIfAny() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final rides = Provider.of<RideProvider>(context, listen: false);
    if (auth.user == null) return;
    rides.listenToActiveClientRide(auth.user!.id!);
    rides.resumeActiveClientRide(auth.user!.id!).then((_) {
      if (!mounted) return;
      if (rides.hasActiveClientRide) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const RideTrackingScreen()),
        );
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _destController.dispose();
    _focusNode.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.deniedForever) {
        setState(() { _pickupAddress = 'Location permission denied'; _isLoadingLocation = false; });
        return;
      }
      final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      final placemarks = await placemarkFromCoordinates(pos.latitude, pos.longitude);
      final p = placemarks.isNotEmpty ? placemarks.first : null;
      final addr = p != null
          ? '${p.street ?? ''}, ${p.locality ?? ''}'.trim().replaceAll(RegExp(r'^,\s*|,\s*$'), '')
          : '${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}';
      setState(() {
        _pickupLatLng = LatLng(pos.latitude, pos.longitude);
        _pickupAddress = addr;
        _isLoadingLocation = false;
        _markers.add(Marker(
          markerId: const MarkerId('pickup'),
          position: _pickupLatLng!,
          infoWindow: InfoWindow(title: 'Pickup', snippet: addr),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        ));
      });
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(_pickupLatLng!, 15));
    } catch (_) {
      setState(() { _pickupAddress = 'Could not get location'; _isLoadingLocation = false; });
    }
  }

  // --- Autocomplete ---
  void _onDestinationChanged() {
    final q = _destController.text.trim();
    if (q.isEmpty) {
      setState(() { _suggestions = []; _showSuggestions = false; });
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _fetchSuggestions(q));
  }

  Future<void> _fetchSuggestions(String input) async {
    try {
      // Use Places API (New) autocomplete
      final uri = Uri.parse('https://places.googleapis.com/v1/places:autocomplete');
      final body = json.encode({
        'input': input,
        if (_pickupLatLng != null)
          'locationBias': {
            'circle': {
              'center': {'latitude': _pickupLatLng!.latitude, 'longitude': _pickupLatLng!.longitude},
              'radius': 50000.0,
            }
          },
      });
      final res = await http.post(uri,
        headers: {
          'Content-Type': 'application/json',
          'X-Goog-Api-Key': _apiKey,
        },
        body: body,
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        final suggestions = (data['suggestions'] as List? ?? [])
            .map((s) {
              final pred = s['placePrediction'];
              if (pred == null) return null;
              return {
                'placeId': pred['placeId'] as String? ?? '',
                'description': pred['text']?['text'] as String? ?? '',
              };
            })
            .whereType<Map<String, String>>()
            .where((s) => s['description']!.isNotEmpty)
            .toList();
        if (mounted) setState(() { _suggestions = suggestions; _showSuggestions = suggestions.isNotEmpty; });
      }
    } catch (_) {}
  }

  Future<void> _selectSuggestion(Map<String, String> suggestion) async {
    _focusNode.unfocus();
    setState(() { _showSuggestions = false; _destController.text = suggestion['description']!; });
    await _resolveDestination(suggestion['placeId']!, suggestion['description']!);
  }

  Future<void> _resolveDestination(String placeId, String description) async {
    try {
      // Get place coordinates via Places API (New)
      final uri = Uri.parse('https://places.googleapis.com/v1/places/$placeId');
      final res = await http.get(uri, headers: {
        'X-Goog-Api-Key': _apiKey,
        'X-Goog-FieldMask': 'location',
      }).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        final loc = data['location'];
        if (loc != null) {
          final lat = (loc['latitude'] as num).toDouble();
          final lng = (loc['longitude'] as num).toDouble();
          setState(() {
            _destinationLatLng = LatLng(lat, lng);
            _destinationAddress = description;
            _markers.removeWhere((m) => m.markerId.value == 'destination');
            _markers.add(Marker(
              markerId: const MarkerId('destination'),
              position: _destinationLatLng!,
              infoWindow: InfoWindow(title: 'Destination', snippet: description),
              icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
            ));
          });
          await _calculateRoute();
          return;
        }
      }
    } catch (_) {}
    // Fallback: geocode from description text
    await _geocodeFallback(description);
  }

  Future<void> _geocodeFallback(String query) async {
    try {
      final locations = await locationFromAddress(query);
      if (locations.isNotEmpty) {
        final loc = locations.first;
        setState(() {
          _destinationLatLng = LatLng(loc.latitude, loc.longitude);
          _destinationAddress = query;
          _markers.removeWhere((m) => m.markerId.value == 'destination');
          _markers.add(Marker(
            markerId: const MarkerId('destination'),
            position: _destinationLatLng!,
            infoWindow: InfoWindow(title: 'Destination', snippet: query),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          ));
        });
        await _calculateRoute();
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location not found'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  // --- Route calculation ---
  Future<void> _calculateRoute() async {
    if (_pickupLatLng == null || _destinationLatLng == null) return;

    final dist = RideService.calculateDistance(
      _pickupLatLng!.latitude, _pickupLatLng!.longitude,
      _destinationLatLng!.latitude, _destinationLatLng!.longitude,
    );

    final baseFare = await SettingsService.instance.rideBaseFare;
    final ratePerKm = await SettingsService.instance.rideRatePerKm;
    final result = await _fetchRoutePoints(_pickupLatLng!, _destinationLatLng!);
    final points = result['points'] as List<LatLng>;
    final duration = result['duration'] as String?;

    setState(() {
      _distanceKm = dist;
      _fare = Ride.calculateFare(dist, baseFare: baseFare, ratePerKm: ratePerKm);
      _duration = duration;
      _polylines.clear();
      _polylines.add(Polyline(
        polylineId: const PolylineId('route'),
        points: points.isNotEmpty ? points : [_pickupLatLng!, _destinationLatLng!],
        color: context.pikup.accent,
        width: 5,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
        jointType: JointType.round,
      ));
    });

    if (_mapController != null) {
      final sw = LatLng(
        _pickupLatLng!.latitude < _destinationLatLng!.latitude ? _pickupLatLng!.latitude : _destinationLatLng!.latitude,
        _pickupLatLng!.longitude < _destinationLatLng!.longitude ? _pickupLatLng!.longitude : _destinationLatLng!.longitude,
      );
      final ne = LatLng(
        _pickupLatLng!.latitude > _destinationLatLng!.latitude ? _pickupLatLng!.latitude : _destinationLatLng!.latitude,
        _pickupLatLng!.longitude > _destinationLatLng!.longitude ? _pickupLatLng!.longitude : _destinationLatLng!.longitude,
      );
      _mapController!.animateCamera(CameraUpdate.newLatLngBounds(LatLngBounds(southwest: sw, northeast: ne), 80));
    }
  }

  Future<Map<String, dynamic>> _fetchRoutePoints(LatLng origin, LatLng dest) async {
    // OSRM — free, no billing required
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving'
        '/${origin.longitude},${origin.latitude}'
        ';${dest.longitude},${dest.latitude}'
        '?overview=full&geometries=polyline',
      );
      final res = await http.get(url).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['code'] == 'Ok') {
          final route = data['routes'][0];
          final pts = _decodePolyline(route['geometry'] as String);
          final secs = (route['duration'] as num).toInt();
          return {'points': pts, 'duration': '${(secs / 60).round()} min'};
        }
      }
    } catch (_) {}
    return {'points': <LatLng>[], 'duration': null};
  }

  List<LatLng> _decodePolyline(String encoded) {
    final List<LatLng> pts = [];
    int i = 0, lat = 0, lng = 0;
    while (i < encoded.length) {
      int shift = 0, result = 0, b;
      do { b = encoded.codeUnitAt(i++) - 63; result |= (b & 0x1f) << shift; shift += 5; } while (b >= 0x20);
      lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      shift = 0; result = 0;
      do { b = encoded.codeUnitAt(i++) - 63; result |= (b & 0x1f) << shift; shift += 5; } while (b >= 0x20);
      lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      pts.add(LatLng(lat / 1e5, lng / 1e5));
    }
    return pts;
  }

  Future<void> _orderRide() async {
    if (_pickupLatLng == null || _destinationLatLng == null) return;

    final coverageCheck = await CoverageService.instance.validateRideRoute(
      pickupLat: _pickupLatLng!.latitude,
      pickupLng: _pickupLatLng!.longitude,
      destinationLat: _destinationLatLng!.latitude,
      destinationLng: _destinationLatLng!.longitude,
    );
    if (!coverageCheck.isValid) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(coverageCheck.message ?? 'Ride is outside service coverage'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isOrdering = true);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final rides = Provider.of<RideProvider>(context, listen: false);
    final user = auth.user;
    if (user == null) { setState(() => _isOrdering = false); return; }

    final ride = await rides.requestRide(
      clientId: user.id!,
      pickupAddress: _pickupAddress,
      pickupLat: _pickupLatLng!.latitude,
      pickupLng: _pickupLatLng!.longitude,
      destinationAddress: _destinationAddress,
      destinationLat: _destinationLatLng!.latitude,
      destinationLng: _destinationLatLng!.longitude,
      clientPhone: user.phone ?? '',
      clientName: user.name,
      paymentMethod: _paymentMethod,
    );

    if (!mounted) return;
    setState(() => _isOrdering = false);
    if (ride != null) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const RideTrackingScreen()));
    } else {
      final error = Provider.of<RideProvider>(context, listen: false).error ?? 'Failed to request ride. Try again.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), behavior: SnackBarBehavior.floating, backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasRoute = _fare != null;
    return Scaffold(
      body: Stack(
        children: [
          // Full-screen map
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: _pickupLatLng ?? const LatLng(0.3476, 32.5825),
              zoom: 14,
            ),
            onMapCreated: (c) {
              _mapController = c;
              if (_pickupLatLng != null) c.animateCamera(CameraUpdate.newLatLngZoom(_pickupLatLng!, 15));
            },
            markers: _markers,
            polylines: _polylines,
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
          ),

          // Top search bar + suggestions
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(
                    children: [
                      _CircleBtn(icon: Icons.arrow_back, onTap: () => Navigator.pop(context)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black12)],
                          ),
                          child: TextField(
                            controller: _destController,
                            focusNode: _focusNode,
                            onSubmitted: (v) => _geocodeFallback(v),
                            decoration: InputDecoration(
                              hintText: 'Where to?',
                              hintStyle: TextStyle(color: Colors.grey.shade400),
                              prefixIcon: Icon(Icons.search, color: context.pikup.accent, size: 20),
                              suffixIcon: _destController.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.close, size: 18),
                                      onPressed: () {
                                        _destController.clear();
                                        setState(() {
                                          _destinationLatLng = null;
                                          _fare = null; _distanceKm = null; _duration = null;
                                          _polylines.clear(); _suggestions = []; _showSuggestions = false;
                                          _markers.removeWhere((m) => m.markerId.value == 'destination');
                                        });
                                      },
                                    )
                                  : null,
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _CircleBtn(
                        icon: Icons.my_location,
                        onTap: () {
                          if (_pickupLatLng != null) {
                            _mapController?.animateCamera(CameraUpdate.newLatLngZoom(_pickupLatLng!, 15));
                          }
                        },
                      ),
                    ],
                  ),
                ),

                // Suggestions dropdown
                if (_showSuggestions && _suggestions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black12)],
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: _suggestions.length > 5 ? 5 : _suggestions.length,
                        separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade100),
                        itemBuilder: (_, i) {
                          final s = _suggestions[i];
                          return ListTile(
                            dense: true,
                            leading: Icon(Icons.location_on_outlined, color: context.pikup.accent, size: 20),
                            title: Text(s['description']!, style: const TextStyle(fontSize: 13)),
                            onTap: () => _selectSuggestion(s),
                          );
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Bottom sheet
          Positioned(
            left: 0, right: 0, bottom: 0,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: [BoxShadow(blurRadius: 20, color: Colors.black26)],
              ),
              padding: EdgeInsets.only(
                left: 20, right: 20, top: 14,
                bottom: MediaQuery.of(context).padding.bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: Container(width: 40, height: 4,
                    decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: 14),

                  // Pickup row
                  _LocationRow(icon: Icons.radio_button_checked, color: Colors.green,
                    label: 'Pickup', address: _isLoadingLocation ? 'Getting location...' : _pickupAddress),

                  if (_destinationAddress.isNotEmpty) ...[
                    Padding(padding: const EdgeInsets.only(left: 11),
                      child: Container(width: 2, height: 14, color: Colors.grey.shade300)),
                    _LocationRow(icon: Icons.location_on, color: context.pikup.accent,
                      label: 'Destination', address: _destinationAddress),
                  ],

                  if (hasRoute) ...[
                    const SizedBox(height: 14),
                    // Fare card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [context.pikup.accent, context.pikup.heroEnd],
                          begin: Alignment.topLeft, end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.motorcycle, color: Colors.white, size: 34),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Text('Boda Boda', style: TextStyle(color: Colors.white70, fontSize: 12)),
                              Text('UGX ${_fare!.toStringAsFixed(0)}',
                                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                            ]),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text('${_distanceKm!.toStringAsFixed(1)} km',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                            if (_duration != null)
                              Text(_duration!, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          ]),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Payment method
                    const Text('Pay with', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black54)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: _PaymentChip(label: 'Cash', icon: Icons.payments_outlined,
                        selected: _paymentMethod == 'cash', onTap: () => setState(() => _paymentMethod = 'cash'))),
                      const SizedBox(width: 10),
                      Expanded(child: _PaymentChip(label: 'Mobile Money', icon: Icons.phone_android,
                        selected: _paymentMethod == 'mobile_money', onTap: () => setState(() => _paymentMethod = 'mobile_money'))),
                    ]),
                    const SizedBox(height: 14),
                  ],

                  SizedBox(
                    width: double.infinity, height: 52,
                    child: ElevatedButton(
                      onPressed: hasRoute && !_isOrdering ? _orderRide : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.pikup.accent,
                        disabledBackgroundColor: Colors.grey.shade200,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _isOrdering
                          ? const SizedBox(width: 22, height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              const Icon(Icons.motorcycle, size: 20),
                              const SizedBox(width: 8),
                              Text(hasRoute ? 'Order Rider' : 'Enter destination',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                            ]),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _CircleBtn({required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 44, height: 44,
      decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle,
        boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black12)]),
      child: Icon(icon, size: 20, color: Colors.black87),
    ),
  );
}

class _LocationRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String address;
  const _LocationRow({required this.icon, required this.color, required this.label, required this.address});
  @override
  Widget build(BuildContext context) => Row(children: [
    Icon(icon, color: color, size: 22),
    const SizedBox(width: 12),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w500)),
      Text(address, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        maxLines: 1, overflow: TextOverflow.ellipsis),
    ])),
  ]);
}

class _PaymentChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _PaymentChip({required this.label, required this.icon, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
      decoration: BoxDecoration(
        color: selected ? context.pikup.accent.withValues(alpha: 0.1) : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: selected ? context.pikup.accent : Colors.grey.shade200, width: selected ? 2 : 1),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 18, color: selected ? context.pikup.accent : Colors.grey.shade600),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
          color: selected ? context.pikup.accent : Colors.grey.shade700), overflow: TextOverflow.ellipsis)),
      ]),
    ),
  );
}
