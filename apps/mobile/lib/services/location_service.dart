import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

class LocationService {
  static Future<bool> requestLocationPermission() async {
    final permission = await Geolocator.checkPermission();
    
    if (permission == LocationPermission.denied) {
      final result = await Geolocator.requestPermission();
      return result == LocationPermission.whileInUse ||
          result == LocationPermission.always;
    } else if (permission == LocationPermission.deniedForever) {
      return false;
    }
    return true;
  }

  static Future<Position?> getCurrentLocation() async {
    try {
      final hasPermission = await requestLocationPermission();
      if (!hasPermission) return null;

      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      );
    } catch (e) {
      print('Error getting location: $e');
      return null;
    }
  }

  /// Compact label for UI headers — e.g. "Nakasero, State House".
  static String formatShortLocation(Placemark place) {
    final parts = <String>[];

    final neighborhood = place.subLocality?.trim();
    if (neighborhood != null && neighborhood.isNotEmpty) {
      parts.add(neighborhood);
    }

    final building = _buildingLabel(place);
    if (building != null && !parts.contains(building)) {
      parts.add(building);
    }

    if (parts.isEmpty) {
      final street = place.thoroughfare?.trim();
      if (street != null && street.isNotEmpty) parts.add(street);
    }

    if (parts.isEmpty) {
      final city = place.locality?.trim();
      if (city != null && city.isNotEmpty) parts.add(city);
    }

    return parts.isEmpty ? 'Current location' : parts.join(', ');
  }

  static String? _buildingLabel(Placemark place) {
    final name = place.name?.trim();
    if (name != null &&
        name.isNotEmpty &&
        _isDistinct(name, [place.locality, place.subLocality, place.thoroughfare, place.street])) {
      return name;
    }

    final streetNumber = place.subThoroughfare?.trim();
    final street = place.thoroughfare?.trim();
    if (streetNumber != null &&
        streetNumber.isNotEmpty &&
        street != null &&
        street.isNotEmpty) {
      return '$streetNumber $street';
    }

    return street;
  }

  static bool _isDistinct(String? value, List<String?> others) {
    if (value == null || value.trim().isEmpty) return false;
    final normalized = value.trim().toLowerCase();
    for (final other in others) {
      if (other != null && other.trim().toLowerCase() == normalized) return false;
    }
    return true;
  }

  static Future<String?> getShortLocationLabel() async {
    final position = await getCurrentLocation();
    if (position == null) return null;

    try {
      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (placemarks.isEmpty) return null;
      return formatShortLocation(placemarks.first);
    } catch (e) {
      print('Error getting short location: $e');
      return null;
    }
  }

  static Future<String?> getAddressFromCoordinates(
      double latitude, double longitude) async {
    try {
      final placemarks =
          await placemarkFromCoordinates(latitude, longitude);
      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        return '${place.street}, ${place.locality}, ${place.administrativeArea}, ${place.postalCode}';
      }
    } catch (e) {
      print('Error getting address: $e');
    }
    return null;
  }

  static Future<List<Location>> getCoordinatesFromAddress(
      String address) async {
    try {
      return await locationFromAddress(address);
    } catch (e) {
      print('Error getting coordinates: $e');
      return [];
    }
  }
}
