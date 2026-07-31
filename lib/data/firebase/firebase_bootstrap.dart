import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Firebase connection settings.
///
/// HOW TO GO LIVE (one-time, ~3 minutes):
///  1. Go to https://console.firebase.google.com and create a project
///     (suggested name: mavensfly).
///  2. In the project: click the Web icon (</>) to add a Web app, name it
///     "MavensFly Web". Firebase shows a `firebaseConfig` code block.
///  3. Copy each value from that block into the matching constant below.
///  4. In Build → Firestore Database → Create database (production mode,
///     region: your choice, e.g. europe-west or asia-south).
///  5. In Build → Authentication → Sign-in method → enable Email/Password
///     (for the admin panel login).
///
/// Until these values are filled in, the app automatically runs on built-in
/// sample data — nothing breaks.
/// ─────────────────────────────────────────────────────────────────────────
abstract final class FirebaseConfigValues {
  // Live values from the `mavensfly` Firebase project (created 2026-07-03).
  // These are publishable client identifiers, not secrets.
  static const apiKey = 'AIzaSyDBk63LvckLdiaBZBEfz5HFKRHdR7dCJ60';
  static const authDomain = 'mavensfly.firebaseapp.com';
  static const projectId = 'mavensfly';
  static const storageBucket = 'mavensfly.firebasestorage.app';
  static const messagingSenderId = '273850367248';
  static const appId = '1:273850367248:web:51c95bfd5cdc0a72537995';
  // GA4 measurement ID — enables Firebase Analytics on web (Google Analytics 4).
  static const measurementId = 'G-Q15PEVV1XW';
}

abstract final class FirebaseBootstrap {
  /// True once real config values are pasted above.
  static bool get isConfigured =>
      !FirebaseConfigValues.apiKey.startsWith('PASTE_');

  static bool _initialized = false;
  static bool get initialized => _initialized;

  /// Initializes Firebase when configured; silently no-ops otherwise so the
  /// app keeps working on sample data.
  static Future<void> ensureInitialized() async {
    if (!isConfigured || _initialized) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: FirebaseConfigValues.apiKey,
          authDomain: FirebaseConfigValues.authDomain,
          projectId: FirebaseConfigValues.projectId,
          storageBucket: FirebaseConfigValues.storageBucket,
          messagingSenderId: FirebaseConfigValues.messagingSenderId,
          appId: FirebaseConfigValues.appId,
          measurementId: FirebaseConfigValues.measurementId,
        ),
      );
      _initialized = true;
      // App Check: attest that Firestore/Storage writes come from the real
      // app, not a scripted client hitting the public API key directly. This
      // is the anti-abuse layer that the open `create` storefront collections
      // (inquiries/bookings/hotelRequests) rely on. Best-effort: never blocks
      // startup. Enforcement stays OFF until the owner enables it per-service
      // in Firebase console → App Check, so activating here is safe today and
      // simply starts sending attestation tokens.
      try {
        await _activateAppCheck();
      } catch (e) {
        debugPrint('App Check activation skipped: $e');
      }
      // Local persistent cache: pages and the admin console render
      // instantly from the on-device copy while fresh data streams in —
      // and keep working through short network drops.
      try {
        FirebaseFirestore.instance.settings = const Settings(
          persistenceEnabled: true,
          cacheSizeBytes: 40 * 1024 * 1024,
        );
      } catch (e) {
        debugPrint('Firestore persistence unavailable: $e');
      }
    } catch (e) {
      // Never let a backend hiccup take the storefront down.
      debugPrint('Firebase init failed, continuing with sample data: $e');
    }
  }

  /// Activates Firebase App Check with the right attestation provider per
  /// platform. On web this needs a reCAPTCHA v3 site key (create one in
  /// Firebase console → App Check → Web app) passed at build time via
  /// `--dart-define=APP_CHECK_RECAPTCHA_KEY=<site-key>`. Without it, web
  /// activation is skipped so nothing breaks; native platforms use Play
  /// Integrity / App Attest (debug providers in debug builds).
  static Future<void> _activateAppCheck() async {
    const webKey = String.fromEnvironment('APP_CHECK_RECAPTCHA_KEY');
    if (kIsWeb) {
      if (webKey.isEmpty) {
        debugPrint(
          'App Check: APP_CHECK_RECAPTCHA_KEY not set — web attestation '
          'disabled. Create a reCAPTCHA v3 key in Firebase console → App '
          'Check and pass it via --dart-define to enable it.',
        );
        return;
      }
      await FirebaseAppCheck.instance.activate(
        webProvider: ReCaptchaV3Provider(webKey),
      );
    } else {
      await FirebaseAppCheck.instance.activate(
        androidProvider:
            kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
        appleProvider:
            kDebugMode ? AppleProvider.debug : AppleProvider.appAttest,
      );
    }
  }
}
