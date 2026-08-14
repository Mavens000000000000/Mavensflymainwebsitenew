import 'package:cloud_firestore/cloud_firestore.dart';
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

  /// `host:port` of a local Auth emulator, empty in every normal build.
  ///
  /// Set only when FIRESTORE_EMULATOR is also set, so a build can never
  /// end up reading a local database while authenticating against the
  /// live user directory.
  static String authEmulator = '';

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

      // Point at a local Firestore emulator when asked.
      //
      // Built with:
      //   flutter build web --dart-define=FIRESTORE_EMULATOR=127.0.0.1:8080
      //
      // This exists so the whole request pipeline can be exercised for
      // real — a real browser, the real forms, real Firestore reads and
      // writes — without touching the live customer database. It is off
      // unless the define is passed, so a normal build cannot pick it up
      // by accident.
      const emulator = String.fromEnvironment('FIRESTORE_EMULATOR');
      if (emulator.isNotEmpty) {
        final host = emulator.split(':').first;
        final port = int.tryParse(emulator.split(':').last) ?? 8080;
        FirebaseFirestore.instance.useFirestoreEmulator(host, port);
        debugPrint('Firestore → emulator $host:$port');
        // The admin console needs a signed-in staff user, so the auth
        // emulator has to be pointed at too — otherwise the demo signs in
        // against the LIVE user directory while reading a local database.
        // `const` is load-bearing: dart2js only substitutes dart-define
        // values into CONST fromEnvironment expressions, and the
        // non-const form silently evaluates to the empty default.
        authEmulator = const String.fromEnvironment('AUTH_EMULATOR');
        // Persistence and the emulator together serve stale documents
        // between runs, which makes a test look like it passed on data
        // the previous run left behind.
        return;
      }

      // MEMORY-ONLY cache, deliberately (two live incidents, 14 Aug
      // 2026). IndexedDB persistence means a same-origin lock and
      // leader election between tabs, and BOTH modes lost writes in
      // production:
      //  - exclusive mode: a second admin tab left this one in the
      //    SDK's b815 state — reads kept streaming while every write
      //    was queued into a dead persistence layer and silently
      //    dropped ("Save tracking settings" lost four saves in a row);
      //  - multi-tab mode: the PUBLIC site shares this origin and this
      //    bundle, so the CEO browsing his own site next to the admin
      //    re-created the wedge deterministically — non-leader tabs
      //    proxy their writes through an elected leader, and that
      //    hand-off is exactly the machinery that broke.
      // No persistence, no lock, no leader: every tab talks straight
      // to the server, and a save either lands or FAILS LOUDLY. This
      // is an online tool — a write that always reaches the server is
      // worth more than a cached render that lies.
      try {
        FirebaseFirestore.instance.settings =
            const Settings(persistenceEnabled: false);
      } catch (e) {
        debugPrint('Firestore settings not applied: $e');
      }
    } catch (e) {
      // Never let a backend hiccup take the storefront down.
      debugPrint('Firebase init failed, continuing with sample data: $e');
    }
  }
}
