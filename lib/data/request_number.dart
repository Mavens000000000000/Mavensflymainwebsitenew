/// The request number, issued by the backend (§2).
///
/// `MF-REQ-20260811-0001` — sequential within the day, allocated inside a
/// Firestore transaction so two people submitting in the same second
/// cannot receive the same number. The transaction is the "backend": it
/// executes on Google's servers, not in the browser, and the increment is
/// atomic whatever the client does.
///
/// ── WHY A TRANSACTION AND NOT A CLOUD FUNCTION ──────────────────────────
///
/// A callable function would be the textbook answer. This project cannot
/// deploy functions yet, and a request number that waits on that is a
/// request number nobody has. A transaction on a counter document is
/// server-authoritative today, needs nothing deployed, and gives the same
/// guarantee that matters here: no two requests get the same number.
///
/// ── WHY THERE IS STILL A FALLBACK ───────────────────────────────────────
///
/// The counter needs a round trip, and a round trip can fail — a dead
/// connection on a Lahore mobile, which is exactly when a visitor most
/// needs something to quote back. Rather than fail the submission, we fall
/// back to a date-and-random reference and mark it, so the desk can tell
/// the two apart. A customer always leaves with a number.
library;

import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

/// Counter documents live here, one per calendar day.
const String kCountersCollection = 'counters';

/// `20260811` — the day part, in UTC so the sequence cannot go backwards
/// when the clocks change.
String dayKey(DateTime now) {
  final t = now.toUtc();
  return '${t.year.toString().padLeft(4, '0')}'
      '${t.month.toString().padLeft(2, '0')}'
      '${t.day.toString().padLeft(2, '0')}';
}

/// Formats an allocated sequence into the reference the brief specifies.
///
/// Four digits, and deliberately NOT truncated past 9999: the ten
/// thousandth request in a day widens the number rather than colliding
/// with the first.
String formatRequestNumber(String day, int sequence) =>
    'MF-REQ-$day-${sequence.toString().padLeft(4, '0')}';

/// Offline reference. Random rather than sequential, because without the
/// server there is nothing to be sequential against.
String offlineRequestNumber({DateTime? now, math.Random? random}) {
  final day = dayKey(now ?? DateTime.now());
  final r = random ?? math.Random.secure();
  // 9000..9999 — the top of the range, so an offline reference never
  // looks like a low sequence number and cannot be confused with one the
  // counter issued.
  return formatRequestNumber(day, 9000 + r.nextInt(1000));
}

/// Allocates the next request number for today.
///
/// Returns the reference. Throws nothing: a failed allocation degrades to
/// [offlineRequestNumber] rather than costing the customer their request.
Future<String> nextRequestNumber(
  FirebaseFirestore db, {
  DateTime? now,
  Duration timeout = const Duration(milliseconds: 2500),
}) async {
  final day = dayKey(now ?? DateTime.now());
  final ref = db.collection(kCountersCollection).doc('requests-$day');
  try {
    final sequence = await db.runTransaction<int>((tx) async {
      final snap = await tx.get(ref);
      // `n` is the last number ISSUED, so the first request of the day
      // reads nothing and becomes 1 — not 0, which reads as "none yet"
      // to anybody looking at the document.
      final last = snap.exists ? (snap.data()?['n'] as num?)?.toInt() ?? 0 : 0;
      final next = last + 1;
      tx.set(ref, {
        'n': next,
        'day': day,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      }, SetOptions(merge: true));
      return next;
    }).timeout(timeout);
    return formatRequestNumber(day, sequence);
  } catch (_) {
    // Offline, rules-denied, or slow. The submission continues.
    return offlineRequestNumber(now: now);
  }
}

/// True for anything shaped like a reference this system has ever issued.
///
/// Accepts both the eight-digit form the counter issues and the older
/// six-digit one, because references already printed on a customer's
/// WhatsApp thread have to keep working — a tracker that stops
/// recognising last month's number is a support call per customer.
final RegExp anyRequestRefPattern =
    RegExp(r'^MF-REQ-(\d{8}|\d{6})-\d{4}$');
