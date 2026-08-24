/// Detects a tab whose WRITES are not reaching the server, and says so.
///
/// The probe is a WRITE, deliberately: reads can keep streaming while
/// writes go nowhere, so only a write proves the outbound pipe. It
/// targets `_canary/probe`, which no security rule allows — a healthy
/// tab gets a fast permission-denied from the server (round-trip
/// proven, nothing stored).
///
/// ── WHY THIS ALARM WAS REWRITTEN ──────────────────────────────────
///
/// It was built for the 14 Aug incident: a second admin tab left this
/// one without the IndexedDB lock, the SDK entered its "b815" state,
/// and four saves vanished silently. The fix for THAT was to disable
/// persistence entirely (firebase_bootstrap.dart) — no persistence, no
/// lock, no leader election, so the wedge it describes can no longer
/// occur in this app at all.
///
/// The banner kept firing anyway. With no local queue to wedge, a
/// single 8-second timeout no longer means "your saves are lost"; it
/// means the round trip was slow — a phone on hotel wifi, a cold
/// Firestore connection, a laptop waking up. The old copy answered
/// that with "SAVES ARE NOT REACHING THE SERVER. Close every other
/// admin tab" — a terrifying claim, and advice for a condition that
/// does not exist any more.
///
/// An alarm that cries wolf on the tool the business runs on is worse
/// than no alarm, because the one time it is right nobody believes it.
/// So it now requires [_strikesToAlarm] CONSECUTIVE failed probes
/// before it says anything, and says the true thing: the connection is
/// down, retry.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../core/utils/page_reload_stub.dart'
    if (dart.library.js_interop) '../../core/utils/page_reload_web.dart';
import '../../data/firebase/firebase_bootstrap.dart';

class FirestoreHealthBanner extends StatefulWidget {
  const FirestoreHealthBanner({super.key});

  @override
  State<FirestoreHealthBanner> createState() =>
      _FirestoreHealthBannerState();
}

class _FirestoreHealthBannerState extends State<FirestoreHealthBanner> {
  Timer? _timer;
  bool _wedged = false;
  bool _probing = false;

  /// Consecutive failures before the banner appears.
  ///
  /// One timeout is a slow network. Three, two minutes apart, is six
  /// minutes of a tab that cannot write — which is worth interrupting
  /// someone for.
  static const int _strikesToAlarm = 3;
  int _strikes = 0;

  @override
  void initState() {
    super.initState();
    if (!FirebaseBootstrap.initialized) return;
    // First probe after boot settles; then a slow heartbeat — the
    // failure mode develops when tabs open/close mid-session, not only
    // at load.
    Timer(const Duration(seconds: 6), _probe);
    _timer =
        Timer.periodic(const Duration(seconds: 120), (_) => _probe());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _probe() async {
    if (_probing || !mounted) return;
    _probing = true;
    var wedged = false;
    try {
      await FirebaseFirestore.instance
          .collection('_canary')
          .doc('probe')
          .set({'at': FieldValue.serverTimestamp()}).timeout(
              const Duration(seconds: 8));
      // A success would also prove the round-trip — rules deny it, so
      // in practice the healthy path is the catch below.
    } on TimeoutException {
      // No server response at all: the write is sitting in a dead
      // local queue. This is the silent-save state.
      wedged = true;
    } catch (_) {
      // permission-denied (expected) or any other SERVER answer: the
      // pipe works — writes reach the backend and get responses.
    }
    _probing = false;
    if (!mounted) return;
    // A success resets the count immediately — recovery should clear
    // the banner on the very next good probe, even though raising it
    // took three bad ones. Slow to alarm, fast to stand down.
    _strikes = wedged ? _strikes + 1 : 0;
    final show = _strikes >= _strikesToAlarm;
    if (show != _wedged) {
      setState(() => _wedged = show);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_wedged) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: cc.error,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        Icon(Icons.cloud_off, color: cc.onAccent, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
              'Cannot reach the database — this tab has failed to write '
              'for several minutes, so anything you save may not be '
              'stored. Check your connection, then retry.',
              style: AppType.bodySmall(color: cc.onAccent)
                  .copyWith(fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
              foregroundColor: cc.onAccent,
              side: BorderSide(color: cc.onAccent.withValues(alpha: .7)),
              visualDensity: VisualDensity.compact),
          onPressed: reloadPage,
          child: const Text('Reload now'),
        ),
      ]),
    );
  }
}
