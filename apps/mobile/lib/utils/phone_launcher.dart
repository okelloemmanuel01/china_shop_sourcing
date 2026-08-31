import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Normalizes Ugandan numbers and opens the device dialer.
class PhoneLauncher {
  static String normalize(String raw) {
    var phone = raw.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (phone.startsWith('+')) return phone;
    if (phone.startsWith('00')) return '+${phone.substring(2)}';
    if (phone.startsWith('0') && phone.length >= 10) {
      return '+256${phone.substring(1)}';
    }
    if (phone.length == 9 && RegExp(r'^\d+$').hasMatch(phone)) {
      return '+256$phone';
    }
    return phone;
  }

  /// Format a payer/payee for IoTec Pay (and similar MoMo APIs).
  ///
  /// Sandbox simulated numbers (e.g. `0111777777`) must stay as-is — converting
  /// them to `+256…` breaks collections. Live UG numbers are sent as `256…`
  /// without a leading `+`.
  static String normalizeForMobileMoney(
    String raw, {
    String? sandboxTestPhone,
  }) {
    final digits = raw.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    final test = (sandboxTestPhone ?? '').replaceAll(RegExp(r'[\s\-\(\)]'), '');

    if (test.isNotEmpty && digits == test) return digits;
    // IoTec sandbox sims use 0111… — only keep that prefix in sandbox.
    if (test.isNotEmpty && RegExp(r'^0111\d{6,}$').hasMatch(digits)) {
      return digits;
    }

    var phone = digits;
    if (phone.startsWith('+')) phone = phone.substring(1);
    if (phone.startsWith('00')) phone = phone.substring(2);
    if (phone.startsWith('0') && phone.length >= 10) {
      return '256${phone.substring(1)}';
    }
    if (phone.length == 9 && RegExp(r'^\d+$').hasMatch(phone)) {
      return '256$phone';
    }
    if (phone.startsWith('256')) return phone;
    return phone;
  }

  static Future<bool> dial(String rawPhone) async {
    final phone = normalize(rawPhone);
    if (phone.isEmpty) return false;

    final uri = Uri(scheme: 'tel', path: phone);
    try {
      if (await canLaunchUrl(uri)) {
        return launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      // Some devices only accept tel: without path encoding quirks.
      final fallback = Uri.parse('tel:$phone');
      if (await canLaunchUrl(fallback)) {
        return launchUrl(fallback, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('PhoneLauncher.dial error: $e');
    }
    return false;
  }
}
