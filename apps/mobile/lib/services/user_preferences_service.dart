import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SavedAddress {
  final String id;
  final String label;
  final String address;
  final double? latitude;
  final double? longitude;

  const SavedAddress({
    required this.id,
    required this.label,
    required this.address,
    this.latitude,
    this.longitude,
  });

  factory SavedAddress.fromJson(Map<String, dynamic> json) => SavedAddress(
        id: json['id'] as String,
        label: json['label'] as String,
        address: json['address'] as String,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'address': address,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      };
}

class NotificationPreferences {
  final bool push;
  final bool email;
  final bool sms;
  final bool orderUpdates;
  final bool promotional;

  const NotificationPreferences({
    this.push = true,
    this.email = false,
    this.sms = true,
    this.orderUpdates = true,
    this.promotional = false,
  });

  NotificationPreferences copyWith({
    bool? push,
    bool? email,
    bool? sms,
    bool? orderUpdates,
    bool? promotional,
  }) {
    return NotificationPreferences(
      push: push ?? this.push,
      email: email ?? this.email,
      sms: sms ?? this.sms,
      orderUpdates: orderUpdates ?? this.orderUpdates,
      promotional: promotional ?? this.promotional,
    );
  }

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    return NotificationPreferences(
      push: json['push'] as bool? ?? true,
      email: json['email'] as bool? ?? false,
      sms: json['sms'] as bool? ?? true,
      orderUpdates: json['order_updates'] as bool? ?? true,
      promotional: json['promotional'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'push': push,
        'email': email,
        'sms': sms,
        'order_updates': orderUpdates,
        'promotional': promotional,
      };
}

class UserPreferencesService {
  static final UserPreferencesService instance = UserPreferencesService._();
  UserPreferencesService._();

  CollectionReference<Map<String, dynamic>> get _collection =>
      FirebaseFirestore.instance.collection('user_preferences');

  String _key(int userId, String suffix) => 'user_${userId}_$suffix';

  String _cloudDocId({required String email, String? firebaseUid}) {
    if (firebaseUid != null && firebaseUid.isNotEmpty) return firebaseUid;
    return email.trim().toLowerCase().replaceAll('@', '_at_').replaceAll('.', '_');
  }

  Future<void> syncFromCloud({
    required int userId,
    required String email,
    String? firebaseUid,
  }) async {
    if (kIsWeb) return;
    try {
      final doc = await _collection.doc(_cloudDocId(email: email, firebaseUid: firebaseUid)).get();
      if (!doc.exists || doc.data() == null) return;

      final data = doc.data()!;
      final prefs = await SharedPreferences.getInstance();

      if (data['accent_theme'] is String) {
        await prefs.setString(_key(userId, 'accent_theme'), data['accent_theme'] as String);
      }
      if (data['language'] is String) {
        await prefs.setString(_key(userId, 'language'), data['language'] as String);
      }
      if (data['currency'] is String) {
        await prefs.setString(_key(userId, 'currency'), data['currency'] as String);
      }
      if (data['biometric'] is bool) {
        await prefs.setBool(_key(userId, 'biometric'), data['biometric'] as bool);
      }
      if (data['notifications'] is Map) {
        await prefs.setString(
          _key(userId, 'notifications'),
          json.encode(Map<String, dynamic>.from(data['notifications'] as Map)),
        );
      }
      if (data['addresses'] is List) {
        await prefs.setString(
          _key(userId, 'addresses'),
          json.encode(data['addresses']),
        );
      }
    } catch (e) {
      debugPrint('User preferences cloud sync error: $e');
    }
  }

  Future<void> _pushToCloud({
    required int userId,
    required String email,
    String? firebaseUid,
    required Map<String, dynamic> fields,
  }) async {
    if (kIsWeb) return;
    try {
      await _collection.doc(_cloudDocId(email: email, firebaseUid: firebaseUid)).set(
        {
          'user_id': userId,
          'email': email,
          ...fields,
          'updated_at': DateTime.now().toIso8601String(),
        },
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('User preferences cloud save error: $e');
    }
  }

  Future<List<SavedAddress>> loadAddresses(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId, 'addresses'));
    if (raw == null) return [];
    final list = json.decode(raw) as List<dynamic>;
    return list
        .map((e) => SavedAddress.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> saveAddresses(
    int userId,
    List<SavedAddress> addresses, {
    required String email,
    String? firebaseUid,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = json.encode(addresses.map((a) => a.toJson()).toList());
    await prefs.setString(_key(userId, 'addresses'), encoded);
    await _pushToCloud(
      userId: userId,
      email: email,
      firebaseUid: firebaseUid,
      fields: {'addresses': json.decode(encoded)},
    );
  }

  Future<NotificationPreferences> loadNotifications(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId, 'notifications'));
    if (raw == null) return const NotificationPreferences();
    return NotificationPreferences.fromJson(
      Map<String, dynamic>.from(json.decode(raw) as Map),
    );
  }

  Future<void> saveNotifications(
    int userId,
    NotificationPreferences value, {
    required String email,
    String? firebaseUid,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(userId, 'notifications'),
      json.encode(value.toJson()),
    );
    await _pushToCloud(
      userId: userId,
      email: email,
      firebaseUid: firebaseUid,
      fields: {'notifications': value.toJson()},
    );
  }

  Future<String> loadLanguage(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key(userId, 'language')) ?? 'English';
  }

  Future<void> saveLanguage(
    int userId,
    String language, {
    required String email,
    String? firebaseUid,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(userId, 'language'), language);
    await _pushToCloud(
      userId: userId,
      email: email,
      firebaseUid: firebaseUid,
      fields: {'language': language},
    );
  }

  Future<String> loadCurrency(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key(userId, 'currency')) ?? 'UGX';
  }

  Future<void> saveCurrency(
    int userId,
    String currency, {
    required String email,
    String? firebaseUid,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(userId, 'currency'), currency);
    await _pushToCloud(
      userId: userId,
      email: email,
      firebaseUid: firebaseUid,
      fields: {'currency': currency},
    );
  }

  Future<bool> loadBiometricEnabled(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(userId, 'biometric')) ?? false;
  }

  Future<void> saveBiometricEnabled(
    int userId,
    bool enabled, {
    required String email,
    String? firebaseUid,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(userId, 'biometric'), enabled);
    await _pushToCloud(
      userId: userId,
      email: email,
      firebaseUid: firebaseUid,
      fields: {'biometric': enabled},
    );
  }

  Future<String> loadAccentTheme(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key(userId, 'accent_theme')) ??
        prefs.getString('accent_theme_user_$userId') ??
        'black';
  }

  Future<void> saveAccentTheme(
    int userId,
    String themeName, {
    required String email,
    String? firebaseUid,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(userId, 'accent_theme'), themeName);
    await prefs.setString('accent_theme_user_$userId', themeName);
    await _pushToCloud(
      userId: userId,
      email: email,
      firebaseUid: firebaseUid,
      fields: {'accent_theme': themeName},
    );
  }
}
