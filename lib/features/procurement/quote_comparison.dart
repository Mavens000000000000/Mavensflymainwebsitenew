/// Comparing quotations, with the reasoning shown.
///
/// ── WHAT THIS REPLACES ──────────────────────────────────────────────────
///
/// The desk scored quotes 60% price, 25% vendor track record, 15% response
/// speed and stamped the winner "AI RECOMMENDED". Three things were wrong
/// with that, and they compound:
///
/// 1. **It was not reproducible.** The speed term decayed against
///    `DateTime.now()`, so the recommendation could change between two
///    openings of the same dialog with no new information. Nobody can
///    trust, or argue with, a recommendation that moves on its own.
///
/// 2. **The track record was small-sample noise.** `acceptanceRate` is
///    accepted ÷ quoted, so a supplier who has been quoted once and
///    accepted once scored 100% and beat one at 50 out of 60.
///
/// 3. **"AI" was not true**, and the label mattered more than the maths.
///    A weighted sum presented as a machine's judgement, with no reason
///    attached, trains a person to defer to it — which is exactly what
///    the brief means by not letting the cheapest quote select itself.
///
/// So: the same comparison, deterministic, with the reason in words and
/// the things a human should look at before approving anything.
library;

import '../../data/models/hotel_procurement.dart';
import '../../data/models/vendor.dart';

/// How many quotes a supplier needs before their acceptance rate is
/// treated as information rather than an accident.
const int kTrackRecordMinimum = 5;

/// A rate this far below the middle of the field is usually a different
/// room category, a missing meal plan, or a per-person figure where
/// everyone else quoted per-room — not a bargain.
const double kSuspiciouslyLow = 0.6;

/// And this far above usually means they quoted a higher category.
const double kSuspiciouslyHigh = 1.5;

/// One quote, in the context of the others it is competing with.
class QuoteInsight {
  const QuoteInsight({
    required this.quote,
    required this.deltaFromCheapestPkr,
    required this.flags,
    required this.isBestValue,
    required this.isCheapest,
    required this.reason,
  });

  final VendorQuote quote;

  /// How much more than the cheapest available quote, in rupees. 0 for
  /// the cheapest. Shown as money rather than a percentage because that
  /// is what the difference actually costs.
  final int deltaFromCheapestPkr;

  /// Things a person should look at before approving. Never blocking —
  /// a supplier really can be cheaper — but never hidden either.
  final List<String> flags;

  /// The best balance of price and track record. NOT a selection: no
  /// code path approves this, and the cheapest is labelled separately so
  /// the two can be compared when they differ.
  final bool isBestValue;
  final bool isCheapest;

  /// Why, in a sentence, for whoever has to defend the decision later.
  final String reason;
}

/// Ranks quotes and explains the ranking.
///
/// [now] is injected rather than read, so the same inputs always give the
/// same answer — see the note on reproducibility above. It is used only
/// to decide whether a rate has expired, never to score.
List<QuoteInsight> compareQuotes(
  List<VendorQuote> quotes,
  Map<String, Vendor> vendorById, {
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  final priced =
      quotes.where((q) => q.available && q.rate > 0).toList(growable: false);
  if (priced.isEmpty) {
    return [
      for (final q in quotes)
        QuoteInsight(
          quote: q,
          deltaFromCheapestPkr: 0,
          flags: [
            if (!q.available) 'Supplier says not available',
            if (q.available && q.rate == 0) 'No rate given',
          ],
          isBestValue: false,
          isCheapest: false,
          reason: '',
        )
    ];
  }

  final rates = [for (final q in priced) q.rate]..sort();
  final cheapest = rates.first;
  final median = rates[rates.length ~/ 2];

  // Price, relative to the cheapest quote on the table: the cheapest
  // scores 1.0 and something twice the price scores 0.5. Anchoring to the
  // cheapest rather than the most expensive means adding one absurd quote
  // cannot re-rank the sensible ones.
  double priceScore(VendorQuote q) => cheapest / q.rate;

  // Neutral until there is enough history to mean anything. A brand-new
  // supplier is an unknown, not a bad one, and scoring them 0 buried
  // every vendor the agency had just signed.
  double recordScore(VendorQuote q) {
    final v = vendorById[q.vendorId];
    if (v == null || v.quotesCount < kTrackRecordMinimum) return 0.5;
    return v.acceptanceRate.clamp(0.0, 1.0);
  }

  String? bestId;
  double best = -1;
  for (final q in priced) {
    final score = priceScore(q) * 0.75 + recordScore(q) * 0.25;
    // Ties break towards the cheaper quote, then towards the earlier
    // vendor id, so the answer never depends on map iteration order.
    if (score > best ||
        (score == best &&
            q.rate < priced.firstWhere((p) => p.id == bestId).rate)) {
      best = score;
      bestId = q.id;
    }
  }

  return [
    for (final q in quotes)
      () {
        final isPriced = q.available && q.rate > 0;
        final flags = <String>[
          if (!q.available) 'Supplier says not available',
          if (q.available && q.rate == 0) 'No rate given',
          if (isPriced && q.rate < median * kSuspiciouslyLow)
            'Well below the others — check the room type and meal plan',
          if (isPriced && q.rate > median * kSuspiciouslyHigh)
            'Well above the others — check what is included',
          if (_expired(q.validity, at)) 'This rate has expired',
          if (isPriced && (vendorById[q.vendorId]?.quotesCount ?? 0) == 0)
            'First quote from this supplier',
          if (isPriced && priced.length == 1)
            'The only quote received — there is nothing to compare it with',
        ];
        final v = vendorById[q.vendorId];
        final enoughHistory =
            v != null && v.quotesCount >= kTrackRecordMinimum;
        return QuoteInsight(
          quote: q,
          deltaFromCheapestPkr: isPriced ? q.rate - cheapest : 0,
          flags: flags,
          isBestValue: q.id == bestId,
          isCheapest: isPriced && q.rate == cheapest,
          reason: q.id != bestId
              ? ''
              : q.rate == cheapest
                  ? 'Cheapest available'
                      '${enoughHistory ? ', and this supplier has been '
                          'accepted ${(v.acceptanceRate * 100).round()}% '
                          'of the time' : ''}'
                  : 'PKR ${q.rate - cheapest} more than the cheapest, but '
                      '${enoughHistory ? 'accepted '
                          '${(v.acceptanceRate * 100).round()}% of the '
                          'time' : 'a known supplier'}',
        );
      }()
  ];
}

/// Whether a supplier's own validity date has passed.
///
/// The cell is free text a person typed — "20 Aug", "2026-08-20",
/// "till end of month". Only something unambiguously parseable counts as
/// expired; anything else is left alone rather than guessed at, because
/// wrongly telling a desk that a live rate has expired costs a booking.
bool _expired(String validity, DateTime at) {
  final s = validity.trim();
  if (s.isEmpty) return false;
  final parsed = DateTime.tryParse(s);
  if (parsed == null) return false;
  return parsed.isBefore(DateTime(at.year, at.month, at.day));
}
