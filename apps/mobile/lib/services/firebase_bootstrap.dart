import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

/// Tracks whether Firebase was successfully initialized for this process.
class FirebaseBootstrap {
  static bool _ready = false;
  static bool get isReady => _ready;

  /// Initializes Firebase when platform options exist.
  /// Web/Linux currently have no FlutterFire options — leave Firebase disabled.
  static Future<void> ensureInitialized() async {
    if (_ready || Firebase.apps.isNotEmpty) {
      _ready = Firebase.apps.isNotEmpty;
      return;
    }

    try {
      if (kIsWeb) {
        // Web options are not configured yet in firebase_options.dart.
        // Running without Firebase avoids the JS interop red-screen crash.
        debugPrint(
          'Firebase skipped on web: add DefaultFirebaseOptions.web via FlutterFire.',
        );
        return;
      }

      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      _ready = true;
    } on UnsupportedError catch (e) {
      debugPrint('Firebase unsupported on this platform: $e');
    } catch (e) {
      debugPrint('Firebase initialization error: $e');
    }
  }
}
