import 'dart:math';

import '../config/money.dart';

class DistanceCalculator {
  /// Calculate distance between two coordinates using Haversine formula
  /// Returns distance in kilometers
  static double calculateDistance({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    const double earthRadius = 6371; // Earth's radius in kilometers

    // Convert degrees to radians
    double dLat = _degreesToRadians(lat2 - lat1);
    double dLon = _degreesToRadians(lon2 - lon1);

    double a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_degreesToRadians(lat1)) *
            cos(_degreesToRadians(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);

    double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    double distance = earthRadius * c;

    return distance;
  }

  static double _degreesToRadians(double degrees) {
    return degrees * pi / 180;
  }

  /// Calculate transport fee based on distance
  /// Rate: 700 UGX per km
  /// Minimum: 2000 UGX (for distances < 3km)
  static double calculateTransportFee(double distanceInKm) {
    const double ratePerKm = 700;
    const double minimumFee = 2000;
    const double minimumDistance = 2000 / ratePerKm; // ~2.86 km

    if (distanceInKm <= minimumDistance) {
      return minimumFee;
    }

    return distanceInKm * ratePerKm;
  }

  /// Revenue split for an order. Seller gets 90% of product total.
  static Map<String, double> calculateRevenueSplit({
    required double productTotal,
    required double transportFee,
  }) {
    final adminCommission = productTotal * MoneyRules.adminWalletRate;
    final sellerAmount = productTotal * MoneyRules.sellerSaleRate;
    final deliveryAmount = transportFee;

    return {
      'admin_commission': adminCommission,
      'seller_amount': sellerAmount,
      'delivery_amount': deliveryAmount,
      'total': productTotal + transportFee,
    };
  }

  /// Calculate withdrawal fee (2% of amount)
  static double calculateWithdrawalFee(double amount) {
    const double feeRate = 0.02; // 2%
    return amount * feeRate;
  }

  /// Format distance for display
  static String formatDistance(double distanceInKm) {
    if (distanceInKm < 1) {
      return '${(distanceInKm * 1000).toStringAsFixed(0)} m';
    }
    return '${distanceInKm.toStringAsFixed(2)} km';
  }
}
