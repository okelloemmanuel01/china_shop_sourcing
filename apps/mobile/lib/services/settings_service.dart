import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'database_service.dart';

class SettingsService {
  static final SettingsService instance = SettingsService._();
  SettingsService._();

  CollectionReference<Map<String, dynamic>> get _settingsCollection =>
      FirebaseFirestore.instance.collection('app_settings');

  Future<double> getDouble(String key, double defaultValue) async {
    if (!kIsWeb) {
      try {
        final doc = await _settingsCollection.doc(key).get();
        final remoteValue = doc.data()?['value']?.toString();
        final parsed = double.tryParse(remoteValue ?? '');
        if (parsed != null) {
          await _cacheLocal(key, parsed);
          return parsed;
        }
      } catch (e) {
        debugPrint('Firestore settings read error: $e');
      }
    }

    final db = await DatabaseService.instance.database;
    final rows = await db.query('app_settings', where: 'key = ?', whereArgs: [key]);
    if (rows.isEmpty) return defaultValue;
    return double.tryParse(rows.first['value'] as String) ?? defaultValue;
  }

  /// Saves locally first, then best-effort sync to Firestore.
  /// Returns true when cloud sync succeeded (or web-only path).
  Future<bool> set(String key, double value) async {
    if (!kIsWeb) {
      await _cacheLocal(key, value);
    }

    if (kIsWeb) {
      try {
        await _settingsCollection.doc(key).set({
          'key': key,
          'value': value.toString(),
          'updated_at': DateTime.now().toIso8601String(),
        }, SetOptions(merge: true));
        return true;
      } catch (e) {
        debugPrint('Firestore settings write error: $e');
        return false;
      }
    }

    final payload = {
      'key': key,
      'value': value.toString(),
      'updated_at': DateTime.now().toIso8601String(),
    };

    try {
      await _settingsCollection.doc(key).set(payload, SetOptions(merge: true));
      return true;
    } catch (e) {
      debugPrint('Firestore settings write error: $e');
      return false;
    }
  }

  /// Save multiple settings. Always persists locally; returns whether cloud sync worked.
  Future<bool> setAll(Map<String, double> values) async {
    var cloudOk = !kIsWeb;
    for (final entry in values.entries) {
      final synced = await set(entry.key, entry.value);
      cloudOk = cloudOk && synced;
    }
    return cloudOk || kIsWeb;
  }

  Future<void> _cacheLocal(String key, double value) async {
    if (kIsWeb) return;
    final db = await DatabaseService.instance.database;
    await db.insert(
      'app_settings',
      {
        'key': key,
        'value': value.toString(),
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, double>> getAll() async {
    final db = await DatabaseService.instance.database;
    final rows = await db.query('app_settings');
    return {
      for (final r in rows)
        r['key'] as String: double.tryParse(r['value'] as String) ?? 0,
    };
  }

  // Convenience getters
  Future<double> get rideRatePerKm => getDouble('ride_rate_per_km', 500);
  Future<double> get rideBaseFare => getDouble('ride_base_fare', 2000);
  Future<double> get productCommissionPct => getDouble('product_commission_pct', 10);
  Future<double> get rideCommissionPct => getDouble('ride_commission_pct', 10);
  Future<double> get deliveryCommissionPct => getDouble('delivery_commission_pct', 10);
  Future<double> get withdrawalFee => getDouble('withdrawal_fee', 500);
  Future<double> get minWithdrawal => getDouble('min_withdrawal', 5000);
  Future<double> get minWithdrawalUser => getDouble('min_withdrawal_user', 15000);
}
