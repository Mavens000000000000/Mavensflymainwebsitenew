/// What the procurement desk needs to know at a glance (§20).
///
/// Computed, never stored. A counter someone increments drifts the first
/// time a write fails halfway, and a dashboard that is quietly wrong is
/// worse than one that is missing — it is trusted.
///
/// Every figure here answers a question somebody would otherwise ask a
/// colleague: how many are waiting on suppliers, who never answers, how
/// long they take, what the spread of quotes looks like.
library;

import '../../data/models/fx.dart';
import '../../data/models/hotel_procurement.dart';
import '../../data/models/procurement.dart';
import '../../data/models/quote_status.dart';

class DeskMetrics {
  const DeskMetrics({
    required this.byStatus,
    required this.total,
    required this.quotesReceived,
    required this.awaitingVendors,
    required this.available,
    required this.notAvailable,
    required this.responseRate,
    required this.medianResponse,
    required this.lowestQuotePkr,
    required this.highestQuotePkr,
  });

  /// Every status on the board, including the ones sitting at zero —
  /// "0 cancelled" is information, and a tile that disappears when it
  /// empties makes the row jump about as work moves through it.
  final Map<RequestStatus, int> byStatus;

  final int total;
  final int quotesReceived;

  /// Requests that have gone out and have no quote back yet.
  final int awaitingVendors;

  final int available;
  final int notAvailable;

  /// Share of quotes that came back available, 0–1. Null when nothing
  /// has been quoted — a rate of "0%" against no data reads as a
  /// catastrophe rather than as silence.
  final double? responseRate;

  /// MEDIAN, not mean. One supplier who answered a stale request three
  /// weeks late drags an average into uselessness, and the number is
  /// there to answer "how long do I normally wait".
  final Duration? medianResponse;

  final int lowestQuotePkr;
  final int highestQuotePkr;

  bool get hasQuotes => quotesReceived > 0;
}

/// Builds the board from the requests and quotes already loaded.
///
/// [now] is injected so the same inputs give the same answer.
DeskMetrics deskMetrics({
  required List<HotelRequest> requests,
  required List<VendorQuote> quotes,
  DateTime? now,
  /// The procurement conversion table. Required, because the two
  /// fields below are named in rupees and used to be computed over
  /// whatever number a supplier typed, in any currency.
  required FxRates rates,
}) {
  final byStatus = <RequestStatus, int>{
    for (final s in RequestStatus.values) s: 0,
  };
  for (final r in requests) {
    byStatus[r.status] = (byStatus[r.status] ?? 0) + 1;
  }

  final quotedRefs = {for (final q in quotes) q.requestNumber};
  // Sent to suppliers and still nothing back. A request nobody has
  // distributed yet is not "awaiting vendors" — nobody was asked.
  final awaiting = requests
      .where((r) =>
          r.status.step >= RequestStatus.sentToVendors.step &&
          r.status.step < RequestStatus.quotationsReceived.step &&
          !quotedRefs.contains(r.number))
      .length;

  // `lowestQuotePkr` and `highestQuotePkr` say PKR in their names and
  // were built from `q.rate` with no currency test at all — so a SAR
  // 1,500 bid sat in the same sorted list as a PKR 150,000 one and
  // became "the lowest quote on the desk". Every figure here is a
  // converted one now, and a quote nobody can convert is left out
  // rather than counted as a small number.
  final pkrCosts = <int>[];
  for (final q in quotes) {
    if (!q.available) continue;
    final c = costOf(q, rates);
    if (c is CostInPkr && c.pkr > 0) pkrCosts.add(c.pkr);
  }
  pkrCosts.sort();

  // How long suppliers take, measured only where both ends are known.
  final waits = <Duration>[];
  final requestByRef = {for (final r in requests) r.number: r};
  for (final q in quotes) {
    final r = requestByRef[q.requestNumber];
    final from = r?.createdAt;
    final to = q.respondedAt;
    if (from == null || to == null) continue;
    final d = to.difference(from);
    // A response stamped before the request existed is a clock
    // disagreement, not a supplier who answered instantly.
    if (d.isNegative) continue;
    waits.add(d);
  }
  waits.sort();

  return DeskMetrics(
    byStatus: byStatus,
    total: requests.length,
    quotesReceived: quotes.length,
    awaitingVendors: awaiting,
    available: quotes.where((q) => q.available).length,
    notAvailable: quotes.where((q) => !q.available).length,
    responseRate: quotes.isEmpty
        ? null
        : quotes.where((q) => q.available).length / quotes.length,
    medianResponse: waits.isEmpty ? null : waits[waits.length ~/ 2],
    lowestQuotePkr: pkrCosts.isEmpty ? 0 : pkrCosts.first,
    highestQuotePkr: pkrCosts.isEmpty ? 0 : pkrCosts.last,
  );
}

/// How reliably one supplier answers, for the vendor list.
///
/// Deliberately NOT the acceptance rate the comparison uses: a supplier
/// who answers every request promptly and loses on price is doing their
/// job, and a desk needs to tell them apart from one who never replies.
class VendorResponsiveness {
  const VendorResponsiveness({
    required this.asked,
    required this.answered,
    required this.medianResponse,
  });

  final int asked;
  final int answered;
  final Duration? medianResponse;

  /// Null below three requests: two out of two is not a 100% record, it
  /// is two requests, and showing it as a rate invites a decision the
  /// data cannot support.
  double? get rate => asked < 3 ? null : answered / asked;
}

/// Counts a supplier's answers against the requests they were sent.
///
/// [askedRefs] comes from the fan-out records — the requests that
/// actually reached them. Counting against every request in the system
/// would score a hotel supplier down for not quoting air tickets.
VendorResponsiveness vendorResponsiveness({
  required Set<String> askedRefs,
  required List<VendorQuote> theirQuotes,
  required Map<String, DateTime?> requestCreatedAt,
}) {
  final answered =
      theirQuotes.where((q) => askedRefs.contains(q.requestNumber)).toList();
  final waits = <Duration>[];
  for (final q in answered) {
    final from = requestCreatedAt[q.requestNumber];
    final to = q.respondedAt;
    if (from == null || to == null) continue;
    final d = to.difference(from);
    if (d.isNegative) continue;
    waits.add(d);
  }
  waits.sort();
  return VendorResponsiveness(
    asked: askedRefs.length,
    answered: answered.length,
    medianResponse: waits.isEmpty ? null : waits[waits.length ~/ 2],
  );
}

/// "3h", "2d". Short enough for a tile, honest about precision.
String humanDuration(Duration? d) {
  if (d == null) return '—';
  if (d.inHours < 1) return '${d.inMinutes}m';
  if (d.inHours < 48) return '${d.inHours}h';
  return '${d.inDays}d';
}

/// Suppliers who owe an answer right now, for the "pending" tile.
int pendingVendorResponses({
  required Map<String, Set<String>> askedByRef,
  required List<VendorQuote> quotes,
}) {
  final answered = <String>{
    for (final q in quotes) '${q.requestNumber}|${q.vendorId}',
  };
  var pending = 0;
  askedByRef.forEach((ref, vendors) {
    for (final v in vendors) {
      if (!answered.contains('$ref|$v')) pending++;
    }
  });
  return pending;
}

/// The one-line summary of a supplier on a request, for the desk.
VendorStatus statusFor({
  required bool delivered,
  required VendorQuote? quote,
}) =>
    vendorStatusOf(
      delivered: delivered,
      hasQuote: quote != null,
      available: quote?.available ?? false,
      rate: quote?.rate ?? 0,
      decision: ReviewDecision.byId(quote?.status),
    );
