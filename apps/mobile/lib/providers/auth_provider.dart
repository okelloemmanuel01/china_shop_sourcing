import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import '../models/login_result.dart';
import '../models/user.dart' as app;
import '../services/database_service.dart';
import '../services/notification_service.dart';
import '../services/firestore_service.dart';
import '../services/pikup_api_service.dart';
import '../services/firebase_bootstrap.dart';
import '../config/google_auth_config.dart';
import '../utils/password_strength.dart';
import '../utils/referral_codes.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;
import 'package:google_sign_in/google_sign_in.dart';

class AuthProvider with ChangeNotifier {
  app.User? _user;
  bool _isLoading = false;
  bool _sessionReady = false;
  StreamSubscription<fb.User?>? _authSub;
  /// In-memory only — restores admin Firebase session after creating other users.
  String? _firebaseSessionPassword;

  fb.FirebaseAuth? _firebaseAuth;
  fb.FirebaseAuth get firebaseAuth {
    if (!FirebaseBootstrap.isReady) {
      throw StateError('Firebase is not initialized on this platform');
    }
    return _firebaseAuth ??= fb.FirebaseAuth.instance;
  }

  /// Safe current Firebase uid — null when Firebase is unavailable (e.g. web).
  String? get firebaseUid {
    if (!FirebaseBootstrap.isReady) return null;
    try {
      return firebaseAuth.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  app.User? get user => _user;
  bool get isAuthenticated => _user != null;
  bool get isLoading => _isLoading;
  bool get sessionReady => _sessionReady;

  /// Restore Firebase + local profile on cold start (web parity).
  Future<void> bootstrapSession() async {
    if (_sessionReady) return;
    if (kIsWeb || !FirebaseBootstrap.isReady) {
      _sessionReady = true;
      notifyListeners();
      return;
    }

    _isLoading = true;
    notifyListeners();
    try {
      final fbUser = firebaseAuth.currentUser;
      if (fbUser != null) {
        await _restoreUserFromFirebase(fbUser);
      }
    } catch (e) {
      debugPrint('Session bootstrap error: $e');
    } finally {
      _isLoading = false;
      _sessionReady = true;
      notifyListeners();
    }
  }

  void startAuthListener() {
    if (_authSub != null || kIsWeb || !FirebaseBootstrap.isReady) return;
    _authSub = firebaseAuth.authStateChanges().listen((fbUser) async {
      if (fbUser == null) {
        if (_user != null) {
          _user = null;
          notifyListeners();
        }
        return;
      }
      if (_user != null) return;
      await _restoreUserFromFirebase(fbUser);
      notifyListeners();
    });
  }

  Future<void> _restoreUserFromFirebase(fb.User fbUser) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(fbUser.uid)
          .get()
          .timeout(const Duration(seconds: 8));
      if (doc.exists && doc.data() != null) {
        final restored =
            await _cacheAndReturnFirestoreUser(doc.data()!, uid: fbUser.uid);
        if (restored != null) {
          _user = restored;
          await _ensureWallet(restored);
          await _ensureReferralCode(restored);
          await _syncProfileFromApi();
          return;
        }
      }
    } catch (e) {
      debugPrint('Firestore session restore failed: $e');
    }

    final email = fbUser.email?.trim().toLowerCase();
    if (email == null || email.isEmpty || kIsWeb) return;
    try {
      final db = await DatabaseService.instance.database;
      final rows =
          await db.query('users', where: 'email = ?', whereArgs: [email]);
      if (rows.isNotEmpty) {
        _user = app.User.fromMap(rows.first);
        await _ensureWallet(_user!);
        await _ensureReferralCode(_user!);
        await _syncProfileFromApi();
      }
    } catch (e) {
      debugPrint('SQLite session restore failed: $e');
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  // ── Password hashing ───────────────────────────────────────────────────────

  /// Hash a password using SHA-256 with the email as salt.
  /// This ensures identical passwords produce different hashes for different users.
  static String hashPassword(String password, String email) {
    final salted = '$email:$password';
    return sha256.convert(utf8.encode(salted)).toString();
  }

  // ── Firestore helpers ─────────────────────────────────────────────────────

  /// Push user profile to Firestore. Uses Firebase Auth uid as doc id so the
  /// uid-based lookup always works. Also writes an `email` index doc so the
  /// email-fallback query can find the canonical uid.
  Future<void> _pushUserToFirestore(Map<String, dynamic> userMap) async {
    if (!FirebaseBootstrap.isReady) return;
    final uid = userMap['uid']?.toString();
    if (uid == null) return;
    final data = Map<String, dynamic>.from(userMap);
    // Ensure timestamps are stored as ISO strings (safe for all clients)
    data['updated_at'] = DateTime.now().toIso8601String();
    if (data['created_at'] is Timestamp) {
      data['created_at'] = (data['created_at'] as Timestamp).toDate().toIso8601String();
    }
    // Never push plaintext passwords to Firestore — store hashed version only
    if (data.containsKey('password') && data['password'] is String) {
      final email = data['email'] ?? '';
      data['password'] = hashPassword(data['password'] as String, email);
    }
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .set(data, SetOptions(merge: true));
  }

  /// Normalise a raw Firestore map so all timestamp fields are ISO strings.
  Map<String, dynamic> _normaliseFirestoreData(Map<String, dynamic> raw) {
    final data = Map<String, dynamic>.from(raw);
    for (final key in ['created_at', 'updated_at']) {
      final v = data[key];
      if (v is Timestamp) data[key] = v.toDate().toIso8601String();
      if (v == null) data[key] = DateTime.now().toIso8601String();
    }
    return data;
  }

  /// Keep a Firebase Auth session active after local SQLite login so
  /// Firestore reads/writes (settings, products, etc.) are permitted.
  Future<void> _ensureFirebaseAuthSession(String email, String password) async {
    if (!FirebaseBootstrap.isReady) return;
    try {
      if (firebaseAuth.currentUser != null) return;
      await firebaseAuth
          .signInWithEmailAndPassword(email: email, password: password)
          .timeout(const Duration(seconds: 12));
    } catch (e) {
      debugPrint('Firebase session bootstrap skipped: $e');
    }
  }

  /// Sign in with Firebase Auth → fetch profile doc by uid.
  /// Falls back to email query if the uid doc is missing (legacy accounts).
  Future<app.User?> _fetchUserFromFirestore(String email, String password) async {
    if (!FirebaseBootstrap.isReady) return null;
    try {
      final cred = await firebaseAuth
          .signInWithEmailAndPassword(email: email, password: password)
          .timeout(const Duration(seconds: 12));
      final uid = cred.user?.uid;
      if (uid == null) return null;

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get()
          .timeout(const Duration(seconds: 10));

      if (doc.exists && doc.data() != null) {
        return await _cacheAndReturnFirestoreUser(doc.data()!, uid: uid);
      }

      // uid doc missing — search by email (legacy / migrated account)
      return await _fetchUserFromFirestoreByEmail(email, uid: uid);
    } on fb.FirebaseAuthException catch (e) {
      debugPrint('Firebase Auth error: ${e.code}');
      rethrow;
    } catch (e) {
      debugPrint('_fetchUserFromFirestore error: $e');
      return await _fetchUserFromFirestoreByEmail(email);
    }
  }

  LoginFailureReason _mapFirebaseAuthError(String code) {
    switch (code) {
      case 'user-not-found':
        return LoginFailureReason.userNotFound;
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return LoginFailureReason.wrongPassword;
      case 'invalid-email':
        return LoginFailureReason.invalidEmail;
      case 'weak-password':
        return LoginFailureReason.weakPassword;
      case 'email-already-in-use':
        return LoginFailureReason.emailInUse;
      default:
        return LoginFailureReason.unknown;
    }
  }

  /// Fallback: find the Firestore doc by email field.
  /// Only used when Firebase Auth succeeded but the uid doc is missing.
  Future<app.User?> _fetchUserFromFirestoreByEmail(String email, {String? uid}) async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .where('email', isEqualTo: email)
          .limit(1)
          .get()
          .timeout(const Duration(seconds: 10));
      if (snap.docs.isEmpty) return null;
      final data = snap.docs.first.data();
      // Migrate: if we now have the correct uid, re-save the doc under that uid
      if (uid != null && uid.isNotEmpty) {
        final migrated = Map<String, dynamic>.from(data)..['uid'] = uid;
        await _pushUserToFirestore(migrated);
      }
      return await _cacheAndReturnFirestoreUser(data, uid: uid);
    } catch (e) {
      debugPrint('_fetchUserFromFirestoreByEmail error: $e');
      return null;
    }
  }

  /// Write Firestore user data into local SQLite and return an app.User.
  Future<app.User?> _cacheAndReturnFirestoreUser(
    Map<String, dynamic> rawData, {String? uid}) async {
    try {
      final data = _normaliseFirestoreData(rawData);
      final db = await DatabaseService.instance.database;

      // Use the stored integer `id` if present; otherwise let SQLite
      // auto-assign one (avoids primary-key conflicts across devices).
      final existingRows = await db.query(
        'users', where: 'email = ?', whereArgs: [data['email']]);

      int localId;
      if (existingRows.isNotEmpty) {
        localId = existingRows.first['id'] as int;
        // Store hashed password when syncing from Firestore
        final firestorePassword = data['password'] ?? '';
        await db.update('users', {
          'name': data['name'] ?? existingRows.first['name'],
          'phone': data['phone'] ?? existingRows.first['phone'] ?? '',
          'role': data['role'] ?? 'user',
          'password': firestorePassword,
          'updated_at': DateTime.now().toIso8601String(),
        }, where: 'id = ?', whereArgs: [localId]);
      } else {
        final firestorePassword = data['password'] ?? '';
        localId = await db.insert('users', {
          'name': data['name'] ?? '',
          'email': data['email'] ?? '',
          'password': firestorePassword,
          'phone': data['phone'] ?? '',
          'role': data['role'] ?? 'user',
          'created_at': data['created_at'],
          'updated_at': DateTime.now().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        // If insert was ignored (race), fetch the row that already existed
        if (localId == 0) {
          final row = await db.query('users', where: 'email = ?', whereArgs: [data['email']]);
          localId = row.isNotEmpty ? row.first['id'] as int : 0;
        }
      }

      return app.User(
        id: localId,
        name: data['name'] ?? '',
        email: data['email'] ?? '',
        phone: data['phone'],
        role: data['role'] ?? 'user',
        createdAt: DateTime.parse(data['created_at']),
        updatedAt: DateTime.now(),
      );
    } catch (e) {
      debugPrint('_cacheAndReturnFirestoreUser error: $e');
      return null;
    }
  }

  Future<bool> ensureApiProfileSynced() async {
    final changed = await _syncProfileFromApi();
    if (changed) {
      notifyListeners();
    }
    return _user?.id != null;
  }

  /// Sync profile from shared PikUp API (Firebase bearer token).
  /// Returns true when id, phone, or role changed.
  Future<bool> _syncProfileFromApi() async {
    if (!FirebaseBootstrap.isReady || _user == null) return false;
    try {
      final me = await PikUpApiService.instance.syncProfile(
        name: _user!.name,
        phone: _user!.phone,
        fcmToken: NotificationService.instance.fcmToken,
        role: _user!.role,
      );
      if (me == null) return false;
      var next = _user!;
      var changed = false;

      final apiIdRaw = me['id'];
      final apiId = apiIdRaw is int
          ? apiIdRaw
          : int.tryParse(apiIdRaw?.toString() ?? '');
      if (apiId != null && apiId > 0 && apiId != next.id) {
        if (next.id != null) {
          await _migrateLocalUserId(next.id!, apiId);
        }
        next = next.copyWith(id: apiId);
        changed = true;
      }

      final apiPhone = me['phone']?.toString().trim();
      if (apiPhone != null &&
          apiPhone.isNotEmpty &&
          apiPhone != (next.phone ?? '').trim()) {
        if (next.id != null) {
          final db = await DatabaseService.instance.database;
          await db.update(
            'users',
            {'phone': apiPhone},
            where: 'id = ?',
            whereArgs: [next.id],
          );
        }
        next = next.copyWith(phone: apiPhone);
        changed = true;
      }

      final apiRole = me['role']?.toString().trim();
      if (apiRole != null &&
          apiRole.isNotEmpty &&
          apiRole != next.role &&
          (apiRole == 'user' ||
              apiRole == 'seller' ||
              apiRole == 'admin' ||
              apiRole == 'delivery')) {
        if (next.id != null) {
          final db = await DatabaseService.instance.database;
          await db.update(
            'users',
            {'role': apiRole},
            where: 'id = ?',
            whereArgs: [next.id],
          );
        }
        next = next.copyWith(role: apiRole);
        changed = true;
      }

      if (changed || _user != next) {
        _user = next;
      }
      return changed;
    } catch (e) {
      debugPrint('API profile sync error: $e');
      return false;
    }
  }

  Future<void> _migrateLocalUserId(int oldId, int newId) async {
    if (oldId == newId || kIsWeb) return;
    try {
      final db = await DatabaseService.instance.database;
      await db.transaction((txn) async {
        await txn.update(
          'orders',
          {'user_id': newId},
          where: 'user_id = ?',
          whereArgs: [oldId],
        );
        await txn.update(
          'cart',
          {'user_id': newId},
          where: 'user_id = ?',
          whereArgs: [oldId],
        );
        await txn.update(
          'wallets',
          {'user_id': newId},
          where: 'user_id = ?',
          whereArgs: [oldId],
        );
        await txn.update(
          'wallet_transactions',
          {'user_id': newId},
          where: 'user_id = ?',
          whereArgs: [oldId],
        );
        final rows = await txn.query('users', where: 'id = ?', whereArgs: [oldId]);
        if (rows.isNotEmpty) {
          final row = Map<String, dynamic>.from(rows.first);
          row['id'] = newId;
          await txn.delete('users', where: 'id = ?', whereArgs: [oldId]);
          await txn.insert(
            'users',
            row,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      });
    } catch (e) {
      debugPrint('Local user id migration failed: $e');
    }
  }

  // ── Email / Password login ────────────────────────────────────────────────

  Future<LoginResult> login(String email, String password) async {
    _isLoading = true;
    notifyListeners();
    try {
      final normalizedEmail = email.trim();
      if (normalizedEmail.isEmpty || !normalizedEmail.contains('@')) {
        _isLoading = false;
        notifyListeners();
        return const LoginResult.failure(LoginFailureReason.invalidEmail);
      }

      // Web: no SQLite — optional Firebase path, else demo session for UI testing.
      if (kIsWeb) {
        if (FirebaseBootstrap.isReady) {
          try {
            final fsUser =
                await _fetchUserFromFirestore(normalizedEmail, password);
            if (fsUser != null) {
              _user = fsUser;
              _firebaseSessionPassword = password;
              _isLoading = false;
              notifyListeners();
              return const LoginResult.success();
            }
          } on fb.FirebaseAuthException catch (e) {
            _isLoading = false;
            notifyListeners();
            return LoginResult.failure(_mapFirebaseAuthError(e.code));
          } catch (e) {
            debugPrint('Web Firebase login error: $e');
          }
        }

        // Demo-only web session (Firebase web options not configured).
        _user = app.User(
          id: 1,
          name: normalizedEmail.split('@').first,
          email: normalizedEmail,
          phone: null,
          role: 'user',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        _isLoading = false;
        notifyListeners();
        return const LoginResult.success();
      }

      // Step 1: local SQLite fast path (same device, previously logged in)
      final db = await DatabaseService.instance.database;
      final rows = await db.query('users', where: 'email = ?', whereArgs: [normalizedEmail]);
      if (rows.isNotEmpty) {
        final storedPassword = rows.first['password'] as String? ?? '';
        final hashedInput = hashPassword(password, normalizedEmail);
        if (storedPassword.isNotEmpty && storedPassword == hashedInput) {
          _user = app.User.fromMap(rows.first);
          _firebaseSessionPassword = password;
          await _ensureWallet(_user!);
          await _ensureReferralCode(_user!);
          await _ensureFirebaseAuthSession(normalizedEmail, password);
          await NotificationService.instance.onAuthenticated(
            localUserId: _user!.id!,
            role: _user!.role,
            firebaseUid: firebaseUid,
          );
          await _syncProfileFromApi();
          _isLoading = false;
          notifyListeners();
          return const LoginResult.success();
        }
      }

      // Step 2: Firebase Auth + Firestore (new device or stale local record)
      try {
        final fsUser = await _fetchUserFromFirestore(normalizedEmail, password);
        if (fsUser != null) {
          _user = fsUser;
          _firebaseSessionPassword = password;
          await _ensureWallet(_user!);
          await _ensureReferralCode(_user!);
          await NotificationService.instance.onAuthenticated(
            localUserId: _user!.id!,
            role: _user!.role,
            firebaseUid: firebaseUid,
          );
          await _syncProfileFromApi();
          _isLoading = false;
          notifyListeners();
          return const LoginResult.success();
        }
      } on fb.FirebaseAuthException catch (e) {
        _isLoading = false;
        notifyListeners();
        return LoginResult.failure(_mapFirebaseAuthError(e.code));
      }

      _isLoading = false;
      notifyListeners();
      return LoginResult.failure(
        rows.isNotEmpty
            ? LoginFailureReason.wrongPassword
            : LoginFailureReason.userNotFound,
      );
    } catch (e) {
      debugPrint('Login error: $e');
    }
    _isLoading = false;
    notifyListeners();
    return const LoginResult.failure(LoginFailureReason.unknown);
  }

  // ── Register ──────────────────────────────────────────────────────────────

  Future<LoginResult> register(String name, String email, String password, String phone,
      {String role = 'user', String? referralCode}) async {
    _isLoading = true;
    notifyListeners();
    try {
      final normalizedEmail = email.trim();
      if (normalizedEmail.isEmpty || !normalizedEmail.contains('@')) {
        _isLoading = false;
        notifyListeners();
        return const LoginResult.failure(LoginFailureReason.invalidEmail);
      }

      final weakError = PasswordStrength.validateStrong(password);
      if (weakError != null) {
        _isLoading = false;
        notifyListeners();
        return LoginResult.failure(
          LoginFailureReason.weakPassword,
          message: weakError,
        );
      }

      final db = await DatabaseService.instance.database;

      // Reject if email already exists locally
      final existing = await db.query(
        'users',
        where: 'email = ?',
        whereArgs: [normalizedEmail],
      );
      if (existing.isNotEmpty) {
        _isLoading = false;
        notifyListeners();
        return const LoginResult.failure(LoginFailureReason.emailInUse);
      }

      // Optional referral: empty OK; non-empty must match an existing code.
      final normalizedReferral = ReferralCodes.normalize(referralCode);
      int? referrerId;
      if (normalizedReferral.isNotEmpty) {
        final referrerRows = await db.query(
          'users',
          where: 'UPPER(referral_code) = ?',
          whereArgs: [normalizedReferral],
          limit: 1,
        );
        if (referrerRows.isEmpty) {
          _isLoading = false;
          notifyListeners();
          return const LoginResult.failure(LoginFailureReason.invalidReferralCode);
        }
        referrerId = referrerRows.first['id'] as int?;
      }

      // Create Firebase Auth account
      String uid = '';
      try {
        final cred = await firebaseAuth
            .createUserWithEmailAndPassword(
              email: normalizedEmail,
              password: password,
            );
        uid = cred.user?.uid ?? '';
      } on fb.FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use' ||
            e.code == 'weak-password' ||
            e.code == 'invalid-email') {
          _isLoading = false;
          notifyListeners();
          return LoginResult.failure(_mapFirebaseAuthError(e.code));
        }
        debugPrint('Firebase Auth register skipped: ${e.code}');
      } catch (e) {
        debugPrint('Firebase Auth register skipped: $e');
      }

      final now = DateTime.now();
      final hashedPassword = hashPassword(password, normalizedEmail);
      final ownCode = await _generateUniqueReferralCode(db);
      final id = await db.insert('users', {
        'name': name,
        'email': normalizedEmail,
        'password': hashedPassword,
        'phone': phone,
        'role': role,
        'referral_code': ownCode,
        'referred_by': referrerId,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });

      _user = app.User(
        id: id,
        name: name,
        email: normalizedEmail,
        phone: phone,
        role: role,
        referralCode: ownCode,
        referredBy: referrerId,
        createdAt: now,
        updatedAt: now,
      );

      final docId = uid.isNotEmpty
          ? uid
          : normalizedEmail.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
      await _pushUserToFirestore({
        'uid': docId,
        'id': id,
        'name': name,
        'email': normalizedEmail,
        'password': password,
        'phone': phone,
        'role': role,
        'referral_code': ownCode,
        'referred_by': referrerId,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });

      await _ensureWallet(_user!);

      if (referrerId != null && role == 'user') {
        await _creditReferralBonus(
          referrerId: referrerId,
          newUserId: id,
          newUserName: name,
        );
      }

      await NotificationService.instance.onAuthenticated(
        localUserId: _user!.id!,
        role: _user!.role,
        firebaseUid: uid.isNotEmpty ? uid : null,
      );
      await NotificationService.instance.notifyAdmins(
        title: '👤 New User Registration',
        body: '$name registered as $role',
        type: 'admin_new_user',
      );
      _isLoading = false;
      notifyListeners();
      return const LoginResult.success();
    } catch (e) {
      debugPrint('Register error: $e');
    }
    _isLoading = false;
    notifyListeners();
    return const LoginResult.failure(LoginFailureReason.unknown);
  }

  // ── Google Sign-In ────────────────────────────────────────────────────────

  Future<String?> signInWithGoogle() async {
    _isLoading = true;
    notifyListeners();
    try {
      if (kIsWeb) {
        final googleProvider = fb.GoogleAuthProvider()
          ..addScope('email')
          ..addScope('profile');
        final fbResult = await firebaseAuth.signInWithProvider(googleProvider);
        final fbUser = fbResult.user;
        if (fbUser == null) {
          return 'Google sign-in returned no user.';
        }
        return _completeGoogleSession(fbUser);
      }

      final googleSignIn = GoogleSignIn(
        scopes: const ['email', 'profile'],
        serverClientId: GoogleAuthConfig.webClientId,
      );

      // Clear cached account so the picker always appears.
      await googleSignIn.signOut();

      final googleUser = await googleSignIn.signIn().timeout(
        const Duration(seconds: 90),
        onTimeout: () => null,
      );
      if (googleUser == null) {
        return '';
      }

      final googleAuth = await googleUser.authentication.timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TimeoutException('Google token request timed out'),
      );
      final idToken = googleAuth.idToken;
      if (idToken == null || idToken.isEmpty) {
        return 'Google sign-in did not return an ID token. '
            'Add your app SHA-1 fingerprint in Firebase Console → Project settings → Android app.';
      }

      final credential = fb.GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: idToken,
      );
      final fbResult = await firebaseAuth
          .signInWithCredential(credential)
          .timeout(const Duration(seconds: 20));
      final fbUser = fbResult.user;
      if (fbUser == null) {
        return 'Google sign-in returned no user.';
      }

      return _completeGoogleSession(fbUser);
    } on fb.FirebaseAuthException catch (e) {
      debugPrint('Google FirebaseAuthException: ${e.code} ${e.message}');
      return _friendlyFirebaseError(e.code);
    } on TimeoutException {
      return 'Google sign-in timed out. Check your connection and try again.';
    } catch (e) {
      debugPrint('Google sign-in error: $e');
      final message = e.toString();
      if (message.contains('ApiException: 10') ||
          message.contains('DEVELOPER_ERROR') ||
          message.contains('sign_in_failed')) {
        return 'Google sign-in is not configured for this build. '
            'Register the app SHA-1 in Firebase Console, then rebuild the APK.';
      }
      return 'Google sign-in failed: ${e.toString()}';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> _completeGoogleSession(fb.User fbUser) async {
    _user = await _upsertSocialUser(
      uid: fbUser.uid,
      name: fbUser.displayName ?? 'Google User',
      email: fbUser.email ?? '',
      phone: fbUser.phoneNumber,
    );
    await _ensureWallet(_user!);
    await _ensureReferralCode(_user!);
    await NotificationService.instance.onAuthenticated(
      localUserId: _user!.id!,
      role: _user!.role,
      firebaseUid: fbUser.uid,
    );
    await _syncProfileFromApi();
    return null;
  }

  String _friendlyFirebaseError(String code) {
    switch (code) {
      case 'account-exists-with-different-credential':
        return 'An account already exists with this email. Sign in with email/password instead.';
      case 'invalid-credential':
        return 'Invalid credential. Try again.';
      case 'network-request-failed':
        return 'No internet connection.';
      case 'popup-closed-by-user':
      case 'cancelled-popup-request':
        return ''; // user cancelled — show nothing (empty string, not "null")
      default:
        return 'Sign-in failed ($code).';
    }
  }

  // ── Forgot password ─────────────────────────────────────────────────────

  /// Sends a Firebase password-reset email.
  /// Returns null on success, or an error message string.
  Future<String?> sendPasswordResetEmail(String email) async {
    try {
      // Check locally first — gives immediate feedback if email doesn't exist
      // in our system at all (avoids silent Firebase enumeration-protection)
      if (!kIsWeb) {
        final db = await DatabaseService.instance.database;
        final rows = await db.query('users',
            where: 'email = ?', whereArgs: [email.trim()]);
        if (rows.isEmpty) {
          // Also check Firebase Auth before giving up
          try {
            final methods = await firebaseAuth
                .fetchSignInMethodsForEmail(email.trim())
                .timeout(const Duration(seconds: 8));
            if (methods.isEmpty) {
              return 'No account found with that email address.';
            }
          } catch (_) {
            // fetchSignInMethodsForEmail may throw if enumeration protection
            // is on — proceed anyway and let Firebase send
          }
        }
      }

      await firebaseAuth
          .sendPasswordResetEmail(email: email.trim())
          .timeout(const Duration(seconds: 12));
      return null; // success
    } on fb.FirebaseAuthException catch (e) {
      debugPrint('Password reset error: ${e.code}');
      switch (e.code) {
        case 'user-not-found':
          return 'No account found with that email address.';
        case 'invalid-email':
          return 'Enter a valid email address.';
        case 'network-request-failed':
          return 'No internet connection.';
        case 'too-many-requests':
          return 'Too many attempts. Please wait a few minutes and try again.';
        default:
          return 'Could not send reset email (${e.code}). Try again.';
      }
    } catch (e) {
      return 'Something went wrong. Try again.';
    }
  }

  // ── Apple Sign-In ─────────────────────────────────────────────────────────

  Future<bool> signInWithApple() async {
    _isLoading = true;
    notifyListeners();
    try {
      final nonce = _generateNonce();
      final hashedNonce = _sha256(nonce);
      final appleCredential = await SignInWithApple.getAppleIDCredential(
        scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
        nonce: hashedNonce,
      );
      final oauthCredential = fb.OAuthProvider('apple.com').credential(
        idToken: appleCredential.identityToken,
        rawNonce: nonce,
      );
      final fbResult = await firebaseAuth.signInWithCredential(oauthCredential);
      final fbUser = fbResult.user;
      if (fbUser == null) {
        _isLoading = false;
        notifyListeners();
        return false;
      }
      final name = [appleCredential.givenName, appleCredential.familyName]
          .where((s) => s != null && s.isNotEmpty)
          .join(' ')
          .trim();
      _user = await _upsertSocialUser(
        uid: fbUser.uid,
        name: name.isNotEmpty ? name : (fbUser.displayName ?? 'Apple User'),
        email: fbUser.email ?? appleCredential.email ?? '',
        phone: fbUser.phoneNumber,
      );
      await _ensureWallet(_user!);
      await _ensureReferralCode(_user!);
      await NotificationService.instance.onAuthenticated(
        localUserId: _user!.id!,
        role: _user!.role,
        firebaseUid: fbUser.uid,
      );
      await _syncProfileFromApi();
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Apple sign-in error: $e');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// Upsert a social-login user: check Firestore first (cross-device),
  /// then fall back to local SQLite insert.
  Future<app.User> _upsertSocialUser({
    required String uid,
    required String name,
    required String email,
    String? phone,
  }) async {
    if (kIsWeb) {
      return app.User(
        id: DateTime.now().millisecondsSinceEpoch,
        name: name, email: email, phone: phone,
        role: 'user', createdAt: DateTime.now(), updatedAt: DateTime.now());
    }

    // Check Firestore for existing profile (cross-device)
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users').doc(uid).get()
          .timeout(const Duration(seconds: 8));
      if (doc.exists && doc.data() != null) {
        final cached = await _cacheAndReturnFirestoreUser(doc.data()!, uid: uid);
        if (cached != null) return cached;
      }
    } catch (_) {}

    // Local upsert
    final db = await DatabaseService.instance.database;
    final existing = await db.query('users', where: 'email = ?', whereArgs: [email]);
    if (existing.isNotEmpty) {
      var user = app.User.fromMap(existing.first);
      await _ensureWallet(user);
      await _ensureReferralCode(user);
      return _user ?? user;
    }

    final now = DateTime.now();
    final ownCode = await _generateUniqueReferralCode(db);
    final id = await db.insert('users', {
      'name': name,
      'email': email,
      'password': '',
      'phone': phone ?? '',
      'role': 'user',
      'referral_code': ownCode,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });
    final newUser = app.User(
      id: id,
      name: name,
      email: email,
      phone: phone,
      role: 'user',
      referralCode: ownCode,
      createdAt: now,
      updatedAt: now,
    );
    await _pushUserToFirestore({
      'uid': uid,
      'id': id,
      'name': name,
      'email': email,
      'password': '',
      'phone': phone ?? '',
      'role': 'user',
      'referral_code': ownCode,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });
    await _ensureWallet(newUser);
    return newUser;
  }

  Future<void> _ensureWallet(app.User u) async {
    if (u.id == null) return;
    final db = await DatabaseService.instance.database;
    final w = await db.query('wallets', where: 'user_id = ?', whereArgs: [u.id]);
    if (w.isEmpty) {
      await db.insert('wallets', {
        'user_id': u.id,
        'balance': 0.0,
        'total_earned': 0.0,
        'total_withdrawn': 0.0,
        'updated_at': DateTime.now().toIso8601String(),
      });
    }
  }

  Future<String> _generateUniqueReferralCode(dynamic db) async {
    for (var attempt = 0; attempt < 20; attempt++) {
      final code = ReferralCodes.generate();
      final existing = await db.query(
        'users',
        where: 'UPPER(referral_code) = ?',
        whereArgs: [code],
        limit: 1,
      );
      if (existing.isEmpty) return code;
    }
    return 'PIK${DateTime.now().millisecondsSinceEpoch % 1000000}';
  }

  /// Backfill referral codes for accounts created before referrals existed.
  Future<void> _ensureReferralCode(app.User u) async {
    if (u.id == null || kIsWeb) return;
    if (u.referralCode != null && u.referralCode!.trim().isNotEmpty) return;
    try {
      final db = await DatabaseService.instance.database;
      final code = await _generateUniqueReferralCode(db);
      await db.update(
        'users',
        {
          'referral_code': code,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [u.id],
      );
      _user = u.copyWith(referralCode: code);
      final docId = firebaseUid ??
          u.email.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
      await _pushUserToFirestore({
        'uid': docId,
        'id': u.id,
        'name': u.name,
        'email': u.email,
        'phone': u.phone,
        'role': u.role,
        'referral_code': code,
        'referred_by': u.referredBy,
        'created_at': u.createdAt.toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
      notifyListeners();
    } catch (e) {
      debugPrint('ensureReferralCode error: $e');
    }
  }

  /// Public helper so profile/wallet screens can refresh a missing code.
  Future<void> ensureReferralCodeForCurrentUser() async {
    if (_user == null) return;
    await _ensureReferralCode(_user!);
  }

  Future<void> _creditReferralBonus({
    required int referrerId,
    required int newUserId,
    required String newUserName,
  }) async {
    if (kIsWeb) return;
    try {
      final db = await DatabaseService.instance.database;
      final reference = 'REF_$newUserId';

      await db.transaction((txn) async {
        final existing = await txn.query(
          'transactions',
          where: 'user_id = ? AND reference = ? AND type = ?',
          whereArgs: [referrerId, reference, 'referral_bonus'],
          limit: 1,
        );
        if (existing.isNotEmpty) return;

        final walletRows = await txn.query(
          'wallets',
          where: 'user_id = ?',
          whereArgs: [referrerId],
        );
        if (walletRows.isEmpty) {
          await txn.insert('wallets', {
            'user_id': referrerId,
            'balance': 0.0,
            'total_earned': 0.0,
            'total_withdrawn': 0.0,
            'updated_at': DateTime.now().toIso8601String(),
          });
        }

        await txn.rawUpdate('''
          UPDATE wallets
          SET balance = balance + ?,
              total_earned = total_earned + ?,
              updated_at = ?
          WHERE user_id = ?
        ''', [
          ReferralCodes.bonusAmount,
          ReferralCodes.bonusAmount,
          DateTime.now().toIso8601String(),
          referrerId,
        ]);

        await txn.insert('transactions', {
          'user_id': referrerId,
          'order_id': null,
          'type': 'referral_bonus',
          'amount': ReferralCodes.bonusAmount,
          'status': 'completed',
          'reference': reference,
          'description': 'Referral bonus for $newUserName joining China Shop Sourcing',
          'created_at': DateTime.now().toIso8601String(),
        });
      });

      final walletRows = await db.query(
        'wallets',
        where: 'user_id = ?',
        whereArgs: [referrerId],
      );
      if (walletRows.isNotEmpty) {
        await FirestoreService.instance.syncWallet(
          referrerId,
          Map<String, dynamic>.from(walletRows.first),
        );
      }
      final txnRows = await db.query(
        'transactions',
        where: 'user_id = ? AND reference = ?',
        whereArgs: [referrerId, reference],
        limit: 1,
      );
      if (txnRows.isNotEmpty) {
        await FirestoreService.instance.syncTransaction(
          Map<String, dynamic>.from(txnRows.first),
        );
      }

      await NotificationService.instance.notifyUser(
        userId: referrerId,
        title: 'Referral bonus',
        body:
            'You earned UGX ${ReferralCodes.bonusAmount.toStringAsFixed(0)} for inviting $newUserName.',
        channelId: 'general_channel',
        data: {'type': 'referral_bonus', 'new_user_id': newUserId.toString()},
        payload: 'referral_bonus:$newUserId',
      );
    } catch (e) {
      debugPrint('creditReferralBonus error: $e');
    }
  }

  String _generateNonce([int length = 32]) {
    const chars = '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  String _sha256(String input) => sha256.convert(utf8.encode(input)).toString();

  // ── Logout ────────────────────────────────────────────────────────────────

  void logout() {
    if (_user != null) {
      NotificationService.instance.onLoggedOut(_user!.role);
    }
    _user = null;
    _firebaseSessionPassword = null;
    if (FirebaseBootstrap.isReady) {
      try {
        firebaseAuth.signOut();
      } catch (e) {
        debugPrint('Firebase signOut skipped: $e');
      }
    }
    notifyListeners();
  }

  // ── Profile / Admin helpers ───────────────────────────────────────────────

  /// Ensures the admin account exists in Firebase Auth + Firestore + SQLite.
  /// Safe to call on every app start — no-op if account already exists.
  Future<void> seedAdminAccount() async {
    const email = 'admin@pikup.com';
    const password = 'admin123';
    const name = 'Admin';
    try {
      // Try signing in — if it works, account exists
      await firebaseAuth.signInWithEmailAndPassword(email: email, password: password);
      await firebaseAuth.signOut();
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found' || e.code == 'invalid-credential' || e.code == 'INVALID_LOGIN_CREDENTIALS') {
        // Recreate the account
        try {
          final cred = await firebaseAuth.createUserWithEmailAndPassword(email: email, password: password);
          final uid = cred.user?.uid ?? email.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
          final now = DateTime.now().toIso8601String();
          await _pushUserToFirestore({
            'uid': uid, 'name': name, 'email': email, 'password': password,
            'role': 'admin', 'created_at': now, 'updated_at': now,
          });
          await firebaseAuth.signOut();
        } catch (createErr) {
          debugPrint('Admin seed create error: $createErr');
        }
      }
    } catch (e) {
      debugPrint('Admin seed error: $e');
    }

    // Also ensure admin exists in local SQLite (mobile only)
    if (!kIsWeb) {
      try {
        final db = await DatabaseService.instance.database;
        final rows = await db.query('users', where: 'email = ?', whereArgs: [email]);
        if (rows.isEmpty) {
          final hashedPassword = hashPassword(password, email);
          final now = DateTime.now().toIso8601String();
          await db.insert('users', {
            'name': name, 'email': email, 'password': hashedPassword,
            'role': 'admin', 'created_at': now, 'updated_at': now,
          });
        }
      } catch (e) {
        debugPrint('Admin SQLite seed error: $e');
      }
    }
  }

  Future<bool> updateProfile({String? name, String? phone}) async {
    if (_user == null) return false;
    try {
      _user = _user!.copyWith(
        name: name ?? _user!.name,
        phone: phone ?? _user!.phone,
        updatedAt: DateTime.now());
      if (!kIsWeb) {
        final db = await DatabaseService.instance.database;
        await db.update('users', {
          if (name != null) 'name': name,
          if (phone != null) 'phone': phone,
          'updated_at': DateTime.now().toIso8601String(),
        }, where: 'id = ?', whereArgs: [_user!.id]);
        await _pushUserToFirestore(_user!.toMap());
      }
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('updateProfile error: $e');
      return false;
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (_user == null) return false;
    try {
      final fbUser = firebaseAuth.currentUser;
      if (fbUser == null) return false;

      final credential = fb.EmailAuthProvider.credential(
        email: _user!.email,
        password: currentPassword,
      );
      await fbUser.reauthenticateWithCredential(credential);
      await fbUser.updatePassword(newPassword);

      if (!kIsWeb) {
        final db = await DatabaseService.instance.database;
        final hashed = hashPassword(newPassword, _user!.email);
        await db.update(
          'users',
          {
            'password': hashed,
            'updated_at': DateTime.now().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [_user!.id],
        );
      }
      return true;
    } catch (e) {
      debugPrint('changePassword error: $e');
      return false;
    }
  }

  Future<List<app.User>> getAllUsers() async {
    if (kIsWeb) return [];
    final db = await DatabaseService.instance.database;
    return (await db.query('users', orderBy: 'created_at DESC'))
        .map(app.User.fromMap).toList();
  }

  Future<List<app.User>> getUsersByRole(String role) async {
    if (kIsWeb) return [];
    final db = await DatabaseService.instance.database;
    return (await db.query('users',
            where: 'role = ?', whereArgs: [role], orderBy: 'created_at DESC'))
        .map(app.User.fromMap)
        .toList();
  }

  Future<bool> addUser(String name, String email, String password,
      String phone, String role) async {
    try {
      String uid = '';
      try {
        final cred = await firebaseAuth
            .createUserWithEmailAndPassword(email: email, password: password);
        uid = cred.user?.uid ?? '';
      } on fb.FirebaseAuthException catch (e) {
        debugPrint('Firebase Auth addUser skipped: ${e.code}');
      } catch (e) {
        debugPrint('Firebase Auth addUser skipped: $e');
      }

      final db = await DatabaseService.instance.database;
      final now = DateTime.now();
      // Hash password before storing locally
      final hashedPassword = hashPassword(password, email);
      final id = await db.insert('users', {
        'name': name, 'email': email, 'password': hashedPassword, 'phone': phone,
        'role': role,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });

      final docId = uid.isNotEmpty
          ? uid
          : email.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
      await _pushUserToFirestore({
        'uid': docId, 'id': id,
        'name': name, 'email': email, 'password': password, // will be hashed in _pushUserToFirestore
        'phone': phone, 'role': role,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });

      final tempUser = app.User(
        id: id, name: name, email: email, phone: phone, role: role,
        createdAt: now, updatedAt: now);
      await _ensureWallet(tempUser);

      if (role == 'seller' && !kIsWeb) {
        final shopId = await db.insert('shops', {
          'seller_id': id,
          'name': '$name\'s Shop',
          'description': 'Welcome to my shop',
          'created_at': now.toIso8601String(),
        });
        final shopRows =
            await db.query('shops', where: 'id = ?', whereArgs: [shopId]);
        if (shopRows.isNotEmpty) {
          await FirestoreService.instance
              .syncShop(Map<String, dynamic>.from(shopRows.first));
        }
      }

      // Creating a Firebase user signs the client in as that user — restore admin.
      final adminUser = _user;
      final adminPassword = _firebaseSessionPassword;
      if (firebaseAuth.currentUser != null &&
          adminUser != null &&
          adminUser.role == 'admin' &&
          adminPassword != null) {
        await firebaseAuth.signOut();
        await _ensureFirebaseAuthSession(adminUser.email, adminPassword);
      }

      return true;
    } catch (e) {
      debugPrint('addUser error: $e');
      return false;
    }
  }

  Future<bool> deleteUser(int userId) async {
    try {
      if (kIsWeb) return true;
      final db = await DatabaseService.instance.database;
      return await db.delete('users', where: 'id = ?', whereArgs: [userId]) > 0;
    } catch (e) {
      return false;
    }
  }

  bool get isAdmin => _user?.role == 'admin';
  bool get isSeller => _user?.role == 'seller';
  bool get isDelivery => _user?.role == 'delivery';
  bool get isCustomer => _user?.role == 'user';
  String get userDisplayName => _user?.name ?? 'Guest';
  String get userRole => _user?.role ?? 'guest';
}
