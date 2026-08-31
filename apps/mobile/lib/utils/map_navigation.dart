import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

class MapNavigation {
  static Future<bool> openDirections({
    required double latitude,
    required double longitude,
    String? label,
  }) async {
    final navUri = Uri.parse('google.navigation:q=$latitude,$longitude&mode=d');
    try {
      if (await canLaunchUrl(navUri)) {
        return launchUrl(navUri, mode: LaunchMode.externalApplication);
      }
      final mapsUri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$latitude,$longitude&travelmode=driving',
      );
      if (await canLaunchUrl(mapsUri)) {
        return launchUrl(mapsUri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('MapNavigation error: $e');
    }
    return false;
  }
}
