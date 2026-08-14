/// Detects the wedged-persistence tab state and says so OUT LOUD.
///
/// The live incident (14 Aug 2026): a second admin tab left this one
/// without the IndexedDB lock, the Firestore SDK entered its "b815"
/// broken state, and every write was queued into a dead persistence
/// layer — while reads kept streaming, so the page looked perfectly
/// healthy and four saves vanished without an error.
///
/// The probe is a WRITE, deliberately: reads still work in a wedged
/// tab, so only a write proves the outbound pipe. It targets
/// `_canary/probe`, which no security rule allows — a HEALTHY tab gets
/// a fast permission-denied from the server (round-trip proven,
/// nothing stored), while a wedged tab's write never reaches the
/// network and times out. Timeout → the red banner with the one fix
/// that works: close other admin tabs and reload.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';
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
    if (mounted && wedged != _wedged) {
      setState(() => _wedged = wedged);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_wedged) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: AppColors.error,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        const Icon(Icons.cloud_off, color: Colors.white, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
              'This tab lost database access — SAVES ARE NOT REACHING '
              'THE SERVER. Close every other admin tab, then reload '
              'this one.',
              style: AppType.bodySmall(color: Colors.white)
                  .copyWith(fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white70),
              visualDensity: VisualDensity.compact),
          onPressed: reloadPage,
          child: const Text('Reload now'),
        ),
      ]),
    );
  }
}
