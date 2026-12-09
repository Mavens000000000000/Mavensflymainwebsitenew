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

import '../../data/models/fx.dart';
import '../../data/models/hotel_procurement.dart';
import '../../data/models/margin.dart';
import '../../data/models/quote_status.dart';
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
    required this.quotation,
    required this.deltaFromCheapestPkr,
    required this.flags,
    required this.isBestValue,
    required this.isCheapest,
    required this.reason,
  });

  final VendorQuote quote;

  /// The supplier's cost, MavensFly's margin and the customer's price.
  ///
  /// Everything below ranks and compares on `sellingPkr`, because that is
  /// what the customer pays and therefore what wins or loses the booking.
  /// Two suppliers can quote the same cost and produce different customer
  /// prices when they carry different margin deals, and ranking on cost
  /// would recommend the one that earns less.
  final Quotation quotation;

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
  MarginPolicy policy = const MarginPolicy(),
  String? serviceKey,
  /// The procurement conversion table — the rate table's market rates
  /// and agency ROEs once the first rates are saved, the desk's old
  /// table before that (`procurementFxProvider`). NOT defaulted: a
  /// default of "empty" silently means "nothing foreign is
  /// convertible", which is the forgetting this whole change is about.
  /// Pass `FxRates.empty` deliberately if that is what you mean.
  required FxRates rates,
}) {
  final at = now ?? DateTime.now();
  // The margin is applied to RUPEES, never to whatever number the
  // supplier happened to type. `applyMargin(1500, 10%)` on a SAR quote
  // is how a PKR 111,000 stay was quoted to a customer at PKR 1,650 and
  // billed to the ledger at PKR 1,500. The cost is at the market rate
  // and the margin goes on the price base at the agency ROE (decision
  // 7); with one table they are the same number.
  Quotation priceOf(VendorQuote q) {
    final cost = costOf(q, rates);
    final base = priceBaseOf(q, rates);
    return priceWithCushion(
      costPkr: cost is CostInPkr ? cost.pkr : 0,
      priceBasePkr: base is CostInPkr ? base.pkr : 0,
      rule: policy.resolve(vendorId: q.vendorId, serviceKey: serviceKey),
    );
  }

  /// Why a quote has no rupee price: its cost's reason first, then its
  /// price base's (a currency with a market rate and no agency ROE).
  String unknownMessage(VendorQuote q) {
    final cost = costOf(q, rates);
    if (cost is CostUnknown) return cost.message;
    final base = priceBaseOf(q, rates);
    return base is CostUnknown ? base.message : '';
  }
  // A quote a reviewer has already rejected, or sent back for a new
  // number, is out of the running — it must not be recommended, must not
  // set the "cheapest" bar that the others are measured against, and must
  // not make a request look like it has more live options than it does.
  bool inPlay(VendorQuote q) {
    final d = ReviewDecision.byId(q.status);
    return d == ReviewDecision.pending || d == ReviewDecision.approved;
  }

  // Only same-currency quotes are RANKED against each other. A SAR
  // 2,000 hotel bid sorted numerically under PKR 150,000 would look
  // like the bargain of the year — never compare across currencies
  // silently. Foreign-currency quotes stay visible, flagged, and out of
  // the cheapest/best-value race until somebody converts them on
  // purpose.
  // Rankable means "we know what it costs in rupees", not "it was
  // quoted in rupees". A SAR bid with a rate behind it is now a real
  // PKR number and belongs in the race; one with no rate still is not,
  // and stays visible and flagged exactly as before. The race is run on
  // the selling price, so its price base must be known too.
  bool isBase(VendorQuote q) =>
      costOf(q, rates) is CostInPkr && priceBaseOf(q, rates) is CostInPkr;

  final priced = quotes
      .where((q) => inPlay(q) && q.available && q.rate > 0 && isBase(q))
      .toList(growable: false);
  final foreign = quotes
      .where((q) => inPlay(q) && q.available && q.rate > 0 && !isBase(q))
      .toList(growable: false);
  if (priced.isEmpty) {
    return [
      for (final q in quotes)
        QuoteInsight(
          quote: q,
          quotation: priceOf(q),
          deltaFromCheapestPkr: 0,
          flags: [
            if (q.available && q.rate > 0 && !isBase(q))
              unknownMessage(q),
            if (!q.available) 'Supplier says not available',
            // A supplier who filled the adult fare and left the child or
            // infant fare blank has not finished quoting. The sheet
            // deliberately computes no total in that state, so the rate
            // arrives as zero — which without this reads as "no rate
            // given" and hides a quote that is nearly there.
            if (q.available && q.rate == 0 && q.adultRate > 0)
              'Partly quoted — a passenger fare is still blank'
            else if (q.available && q.rate == 0)
              'No rate given',
          ],
          isBestValue: false,
          isCheapest: false,
          reason: '',
        )
    ];
  }

  // Selling prices, not costs: the comparison is about what the customer
  // pays. `median` stays on cost, because the outlier flags below are
  // about a SUPPLIER quoting oddly — a margin difference is not a sign
  // that somebody priced a different room.
  final selling = [for (final q in priced) priceOf(q).sellingPkr]..sort();
  final cheapest = selling.first;
  // On the CONVERTED rupee cost, like every other figure here. The
  // median used to run over `q.rate` — the supplier's raw number —
  // so once a converted SAR bid joined the race its 2,000 sat in the
  // same list as PKR 150,000 bids, dragged the median, and earned a
  // false "well below the others" flag (or hid a real one).
  final costs = [for (final q in priced) priceOf(q).costPkr]..sort();
  final median = costs[costs.length ~/ 2];

  // Price, relative to the cheapest quote on the table: the cheapest
  // scores 1.0 and something twice the price scores 0.5. Anchoring to the
  // cheapest rather than the most expensive means adding one absurd quote
  // cannot re-rank the sensible ones.
  double priceScore(VendorQuote q) => cheapest / priceOf(q).sellingPkr;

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
            priceOf(q).sellingPkr <
                priceOf(priced.firstWhere((p) => p.id == bestId))
                    .sellingPkr)) {
      best = score;
      bestId = q.id;
    }
  }

  return [
    for (final q in quotes)
      () {
        final isPriced = inPlay(q) && q.available && q.rate > 0 && isBase(q);
        final isForeign = foreign.contains(q);
        final quotation = priceOf(q);
        final decision = ReviewDecision.byId(q.status);
        final flags = <String>[
          if (decision == ReviewDecision.rejected)
            'Rejected${q.reviewNote.isEmpty ? '' : ' — ${q.reviewNote}'}'
                '${q.reviewedBy.isEmpty ? '' : ' (by ${q.reviewedBy})'}',
          if (decision == ReviewDecision.revision)
            'Waiting on a revised quote'
                '${q.reviewNote.isEmpty ? '' : ' — ${q.reviewNote}'}'
                '${q.reviewedBy.isEmpty ? '' : ' (asked by ${q.reviewedBy})'}',
          // The per-passenger fares a supplier filed, where they filed
          // them. They were stored and shown nowhere, so a child or
          // infant fare was silently discarded from every screen.
          if (q.available && (q.childRate > 0 || q.infantRate > 0))
            'Per passenger: adult ${q.adultRate}'
                '${q.childRate > 0 ? ', child ${q.childRate}' : ''}'
                '${q.infantRate > 0 ? ', infant ${q.infantRate}' : ''}'
                ' ${q.currency.trim().toUpperCase()}',
          // A blank currency is not rupees (decision 8): it says what
          // the desk must do instead.
          if (isForeign)
            quoteCurrency(q).isEmpty
                ? unknownMessage(q)
                : 'Quoted in ${quoteCurrency(q)} — not ranked '
                    'against the PKR quotes; convert before comparing',
          if (!q.available) 'Supplier says not available',
          // A supplier who filled the adult fare and left the child or
            // infant fare blank has not finished quoting. The sheet
            // deliberately computes no total in that state, so the rate
            // arrives as zero — which without this reads as "no rate
            // given" and hides a quote that is nearly there.
            if (q.available && q.rate == 0 && q.adultRate > 0)
              'Partly quoted — a passenger fare is still blank'
            else if (q.available && q.rate == 0)
              'No rate given',
          if (isPriced && quotation.costPkr < median * kSuspiciouslyLow)
            'Well below the others — check the room type and meal plan',
          if (isPriced && quotation.costPkr > median * kSuspiciouslyHigh)
            'Well above the others — check what is included',
          if (_expired(q.validity, at)) 'This rate has expired',
          if (isPriced && (vendorById[q.vendorId]?.quotesCount ?? 0) == 0)
            'First quote from this supplier',
          if (isPriced && priced.length == 1)
            'The only quote received — there is nothing to compare it with',
          // Quoting at cost earns the agency nothing. It is a margin
          // rule nobody filled in far more often than a decision, and
          // approving it silently is how a booking is taken for free.
          if (isPriced && quotation.isAtCost)
            'No margin — this would be sold at the supplier\'s own rate',
        ];
        final v = vendorById[q.vendorId];
        final enoughHistory =
            v != null && v.quotesCount >= kTrackRecordMinimum;
        return QuoteInsight(
          quote: q,
          quotation: quotation,
          deltaFromCheapestPkr:
              isPriced ? quotation.sellingPkr - cheapest : 0,
          flags: flags,
          isBestValue: q.id == bestId,
          isCheapest: isPriced && quotation.sellingPkr == cheapest,
          reason: q.id != bestId
              ? ''
              : quotation.sellingPkr == cheapest
                  ? 'Cheapest for the customer'
                      '${enoughHistory ? ', and this supplier has been '
                          'accepted ${(v.acceptanceRate * 100).round()}% '
                          'of the time' : ''}'
                  : 'PKR ${quotation.sellingPkr - cheapest} more than the '
                      'cheapest, but '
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
