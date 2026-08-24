/// The FAST submission path — one implementation, every service form.
///
/// The brief's contract: validate → request number → save → confirm,
/// in about a second. What that means here, measured against the audit
/// of the old paths (4-5 sequential round-trips, 8s worst case):
///
///  AWAITED (the truth of "submitted"):
///   1. the number transaction (capped at 2.5s — the offline fallback
///      is graceful and marked, so a slow counter costs a
///      distinguishable reference, not a stuck spinner);
///   2. the ONE procurement write. The request must exist before the
///      confirmation claims it does — a fire-and-forget save that
///      failed silently would be a lie to the customer.
///
///  DEFERRED (projections, not the record):
///   - the public tracking mirror (`hotelRequestStatus`) — the server
///     re-stamps it on every status advance;
///   - the CRM inquiry mirror — the desk's convenience list;
///   - the perf stamp.
///  Everything heavier (sheets, vendor WhatsApp, email, AI, PDFs) was
///  already server-side listeners and never blocked the browser.
///
/// Call [prewarmRequestCounter] when a form mounts: a plain get warms
/// the connection and the counter document, so the transaction's read
/// round-trip is nearly free by the time the user presses Submit.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'firebase/firebase_bootstrap.dart';
import 'request_number.dart';

/// Warms the Firestore channel + today's counter doc. Fire-and-forget.
void prewarmRequestCounter() {
  if (!FirebaseBootstrap.initialized) return;
  final day = dayKey(DateTime.now());
  unawaited(FirebaseFirestore.instance
      .collection(kCountersCollection)
      .doc('requests-$day')
      .get()
      .then((_) {}, onError: (_) {}));
}

class SubmitOutcome {
  const SubmitOutcome(
      {required this.number,
      required this.offline,
      required this.elapsedMs,
      this.docId = ''});

  /// The reference the customer quotes. Always present — offline
  /// submissions get the marked 9000-range fallback.
  final String number;

  /// True when the backend was unreachable and nothing was saved —
  /// the form should hand off to WhatsApp, exactly as before.
  final bool offline;

  /// The hotelRequests document id, for callers that attach follow-up
  /// data (passport uploads live in a staff-only subcollection under
  /// it). Empty for offline submissions — there is no document.
  final String docId;

  final int elapsedMs;
}

/// Submits one procurement request on the fast path.
///
/// [requestDoc] builds the `hotelRequests` document for the allocated
/// number (this write is awaited). [statusMirror] builds the public
/// tracking projection; [deferred] is any extra best-effort work (the
/// CRM mirror) — both run AFTER the confirmation, never before it, and
/// a failure there can never un-submit a saved request.
Future<SubmitOutcome> submitProcurementRequest({
  required Map<String, dynamic> Function(String number) requestDoc,
  Map<String, dynamic> Function(String number)? statusMirror,
  Future<void> Function(String number)? deferred,
  DateTime? now,
}) async {
  final t0 = DateTime.now();
  final at = now ?? t0;
  if (!FirebaseBootstrap.initialized) {
    return SubmitOutcome(
        number: offlineRequestNumber(now: at), offline: true, elapsedMs: 0);
  }
  final db = FirebaseFirestore.instance;
  final number = await nextRequestNumber(db,
      now: at, timeout: const Duration(milliseconds: 2500));

  // The one write "submitted" stands on.
  //
  // BOUNDED, deliberately. Local write-acknowledgement is off (the
  // Firestore cache is memory-only so admin saves can never wedge), so
  // this future completes on the SERVER ack — and an unbounded wait on
  // a flaky mobile connection left "Submitting…" spinning forever with
  // no way out. Twelve seconds is far beyond a healthy round trip; past
  // it the caller is told plainly rather than left hanging.
  final docRef = await db
      .collection('hotelRequests')
      .add(requestDoc(number))
      .timeout(const Duration(seconds: 12));
  final elapsed = DateTime.now().difference(t0).inMilliseconds;

  // ── After the confirmation, not before it ──────────────────────────
  if (statusMirror != null) {
    unawaited(db
        .collection('hotelRequestStatus')
        .doc(number)
        .set(statusMirror(number), SetOptions(merge: true))
        .then((_) {}, onError: (_) {}));
  }
  if (deferred != null) {
    unawaited(deferred(number).then((_) {}, onError: (_) {}));
  }
  // ── THE PERF STAMP THAT USED TO BE HERE ────────────────────────────
  //
  // A merge-set of `{'perf': {...}}` onto the document just created,
  // with a comment calling it "the measurement the admin reads to find
  // slow services — written onto the request itself so the desk can
  // sort by it". Both halves of that sentence were false.
  //
  // It could not be written. A merge-set on an EXISTING document is an
  // update, and `firestore.rules` allows an update on hotelRequests
  // only with `procurement.manage`. Every public submission — which is
  // every submission this measurement was for — was denied, and the
  // denial was swallowed by `onError: (_) {}`.
  //
  // And nothing read it. There is no desk column, no sort, no chart:
  // grep finds `perf` written here and referenced nowhere in lib/,
  // functions/ or server/. On the one path where the write DID succeed
  // — a staff member submitting from the desk, who holds the
  // permission — it produced a field no screen has ever shown.
  //
  // So it was a denied write on the hot path, feeding a feature that
  // was never built, described by a comment read as if it had been.
  // The elapsed time is still returned on [SubmitOutcome.elapsedMs] for
  // any caller that wants it. If submit latency should be visible to
  // the desk, that is a column and a sort somebody decides to build,
  // not a field quietly accumulating where nobody looks.

  return SubmitOutcome(
      number: number, offline: false, elapsedMs: elapsed, docId: docRef.id);
}
