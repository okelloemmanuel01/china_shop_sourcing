import 'dart:convert';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

List<LatLng> decodeOsrmPolyline(String encoded) {
  final List<LatLng> pts = [];
  int i = 0, lat = 0, lng = 0;
  while (i < encoded.length) {
    int shift = 0, result = 0, b;
    do {
      b = encoded.codeUnitAt(i++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
    shift = 0;
    result = 0;
    do {
      b = encoded.codeUnitAt(i++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
    pts.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return pts;
}

class RideRouteResult {
  final List<LatLng> points;
  final int durationSeconds;

  const RideRouteResult({
    required this.points,
    required this.durationSeconds,
  });
}

Future<RideRouteResult?> fetchDrivingRoute(LatLng from, LatLng to) async {
  try {
    final url = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving'
      '/${from.longitude},${from.latitude}'
      ';${to.longitude},${to.latitude}'
      '?overview=full&geometries=polyline',
    );
    final res = await http.get(url).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final data = json.decode(res.body);
    if (data['code'] != 'Ok') return null;
    final route = data['routes'][0];
    final pts = decodeOsrmPolyline(route['geometry'] as String);
    final secs = (route['duration'] as num).toInt();
    return RideRouteResult(
      points: pts.isNotEmpty ? pts : [from, to],
      durationSeconds: secs,
    );
  } catch (_) {
    return null;
  }
}
