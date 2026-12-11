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

  /// Whether a connection attempt is still in flight.
  ///
  /// `initialized == false` used to mean two completely different
  /// things — "still connecting" and "gave up" — and the admin screen
  /// read it as the second one. On a Lahore mobile connection the
  /// Firebase SDK took nine seconds to arrive, the four-second boot
  /// timeout fired, and /admin painted "Backend not connected — admin
  /// unavailable." while the connection was still being made.
  static bool _connecting = false;
  static bool get connecting => _connecting;

  /// Fires whenever [initialized] or [connecting] changes, so a screen
  /// can stop reading a static bool once at build time and never
  /// hearing about it again. That is why the dead end sat there for
  /// forty seconds after the backend was actually up.
  static final ValueNotifier<int> state = ValueNotifier<int>(0);

  static void _announce() => state.value++;

  /// How many attempts have failed outright. The terminal message is
  /// for the third one, not the first slow fetch.
  static int _failures = 0;
  static int get failures => _failures;

  /// FAIL-VISIBLE backend state (Phase B, 2026-10-25). The old code
  /// swallowed an init failure into a debugPrint and let the storefront
  /// carry on showing bundled sample prices as if they were live — a
  /// customer could book against a price the company never set, and
  /// nobody was alerted. Now a failure is a first-class, observable
  /// fact: [backendFailed] drives the banner in AppShell, [failureDetail]
  /// carries the cause, and the catch below logs an MF-ALERT line that
  /// is greppable in the browser console and in crash logs. The flag
  /// clears the moment a later attempt succeeds (via [_announce] +
  /// [_initialized]), so a slow connection that recovers does not
  /// leave a permanent error on screen.
  static bool _backendFailed = false;
  static bool get backendFailed => _backendFailed && !_initialized;
  static String _failureDetail = '';
  static String get failureDetail => _failureDetail;

  /// `host:port` of a local Auth emulator, empty in every normal build.
  ///
  /// Set only when FIRESTORE_EMULATOR is also set, so a build can never
  /// end up reading a local database while authenticating against the
  /// live user directory.
  static String authEmulator = '';

  /// Initializes Firebase when configured; silently no-ops otherwise so the
  /// app keeps working on sample data.
  ///
  /// One attempt at a time: a caller that arrives while an attempt is
  /// in flight waits for that one. The boot's four-second timeout does
  /// not cancel its attempt, and the console's retry used to start a
  /// second one on top of it.
  static Future<void> ensureInitialized() {
    if (!isConfigured || _initialized) return Future<void>.value();
    return _inFlight ??= _attempt().whenComplete(() => _inFlight = null);
  }

  static Future<void>? _inFlight;

  static Future<void> _attempt() async {
    _connecting = true;
    _announce();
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
      // Never let a backend hiccup take the storefront down — but never
      // let it pass silently either. The storefront may still render
      // (see the flagged sample fallback in repositories.dart), but the
      // failure is now visible: banner + this alert line. A future
      // successful attempt resets the flag at the top of this method's
      // success path via _initialized.
      _failures++;
      _backendFailed = true;
      _failureDetail = '$e';
      debugPrint('MF-ALERT: Firebase init failed (attempt $_failures) — '
          'live backend unavailable, storefront is NOT showing live data: $e');
    } finally {
      _connecting = false;
      _announce();
    }
  }

  /// Tries again, with a widening gap between attempts.
  ///
  /// Three tries over about fourteen seconds. A slow CDN fetch is not a
  /// failure, and treating one as a failure is what put a terminal
  /// error on the screen of anybody on a normal Pakistani mobile
  /// connection.
  static Future<void> retryUntilUp({int attempts = 3}) async {
    for (var i = 0; i < attempts && !_initialized; i++) {
      if (i > 0) {
        await Future<void>.delayed(Duration(seconds: 2 * i * i + 2));
      }
      await ensureInitialized();
    }
  }
}
