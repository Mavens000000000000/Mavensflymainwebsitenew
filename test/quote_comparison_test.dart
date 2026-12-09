import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/fx.dart';
import 'package:mavensfly/data/models/hotel_procurement.dart';
import 'package:mavensfly/data/models/margin.dart';
import 'package:mavensfly/data/models/vendor.dart';
import 'package:mavensfly/features/procurement/quote_comparison.dart';

VendorQuote q(
  String id,
  int rate, {
  bool available = true,
  String vendorId = 'v1',
  String validity = '',
  String status = 'pending',
  String reviewNote = '',
  String currency = 'PKR',
}) =>
    VendorQuote(
      id: id,
      requestNumber: 'MF-REQ-260810-1111',
      vendorId: vendorId,
      vendorName: vendorId,
      available: available,
      rate: rate,
      validity: validity,
      status: status,
      reviewNote: reviewNote,
      currency: currency,
    );

Vendor v(String id, {int quoted = 0, int accepted = 0}) => Vendor(
      id: id,
      name: id,
      quotesCount: quoted,
      acceptedCount: accepted,
    );

void main() {
  final today = DateTime(2026, 8, 10);

  group('nothing selects itself', () {
    test('best value is a label, and the cheapest is labelled separately',
        () {
      // The brief: do NOT auto-select the cheapest. Both markers are
      // returned so a person can see when they disagree — which is the
      // only moment the comparison is doing any work.
      final out = compareQuotes(
        [q('a', 200000, vendorId: 'good'), q('b', 185000, vendorId: 'new')],
        {'good': v('good', quoted: 20, accepted: 18), 'new': v('new')},
        now: today,
       rates: FxRates.empty);
      final byId = {for (final i in out) i.quote.id: i};
      expect(byId['b']!.isCheapest, isTrue);
      expect(out.where((i) => i.isBestValue).length, 1);
      // And nothing here approves anything: the type carries no such
      // field, so no caller can act on it by accident.
      expect(byId['a']!.quote.status, 'pending');
      expect(byId['b']!.quote.status, 'pending');
    });

    test('every best-value verdict carries its reason in words', () {
      final out = compareQuotes(
        [q('a', 200000), q('b', 185000)],
        {'v1': v('v1', quoted: 20, accepted: 18)},
        now: today,
       rates: FxRates.empty);
      final best = out.firstWhere((i) => i.isBestValue);
      expect(best.reason, isNotEmpty);
      expect(best.reason.toLowerCase(), contains('cheapest'));
    });
  });

  group('the same inputs always give the same answer', () {
    test('the verdict does not move with the wall clock', () {
      // The defect this replaces: the old score decayed a "response
      // speed" term against DateTime.now(), so the recommendation could
      // change between two openings of the same dialog with no new
      // information. Nobody can argue with a recommendation that moves
      // on its own.
      final quotes = [q('a', 200000, vendorId: 'x'), q('b', 190000, vendorId: 'y')];
      final vendors = {
        'x': v('x', quoted: 30, accepted: 27),
        'y': v('y', quoted: 30, accepted: 6),
      };
      final first = compareQuotes(quotes, vendors, now: today, rates: FxRates.empty);
      final later = compareQuotes(quotes, vendors,
          now: today.add(const Duration(days: 400)), rates: FxRates.empty);
      expect(
        [for (final i in first) '${i.quote.id}:${i.isBestValue}'],
        [for (final i in later) '${i.quote.id}:${i.isBestValue}'],
      );
    });

    test('a ruinous outlier does not re-rank the sensible quotes', () {
      // Scoring anchored to the MOST expensive quote meant one supplier
      // typing an extra zero changed which of the others won.
      List<String> order(List<VendorQuote> qs) => [
            for (final i in compareQuotes(
                qs, {'v1': v('v1')}, now: today, rates: FxRates.empty))
              if (i.isBestValue) i.quote.id
          ];
      expect(order([q('a', 185000), q('b', 190000)]), ['a']);
      expect(
        order([q('a', 185000), q('b', 190000), q('c', 9000000)]),
        ['a'],
      );
    });
  });

  group('track record is not small-sample noise', () {
    test('one lucky acceptance does not beat a long record', () {
      // Old behaviour: acceptanceRate alone, so 1-of-1 scored 100% and
      // outranked 50-of-60.
      final out = compareQuotes(
        [q('lucky', 200000, vendorId: 'lucky'),
         q('proven', 195000, vendorId: 'proven')],
        {
          'lucky': v('lucky', quoted: 1, accepted: 1),
          'proven': v('proven', quoted: 60, accepted: 50),
        },
        now: today,
       rates: FxRates.empty);
      expect(out.firstWhere((i) => i.isBestValue).quote.id, 'proven');
    });

    test('a brand-new supplier is an unknown, not a bad one', () {
      // Scoring an unknown as 0 buried every vendor the agency had just
      // signed, permanently — they can never win, so they never build a
      // record, so they can never win.
      final out = compareQuotes(
        [q('new', 150000, vendorId: 'new'),
         q('old', 250000, vendorId: 'old')],
        {'new': v('new'), 'old': v('old', quoted: 40, accepted: 36)},
        now: today,
       rates: FxRates.empty);
      expect(out.firstWhere((i) => i.isBestValue).quote.id, 'new');
      expect(
        out.firstWhere((i) => i.quote.id == 'new').flags,
        contains('First quote from this supplier'),
      );
    });
  });

  group('what a person is warned about', () {
    test('a rate far below the field is flagged, not celebrated', () {
      // For this business the usual cause is a different room category, a
      // missing meal plan, or a per-person figure where everyone else
      // quoted per-room. Approving it silently is how a pilgrim is
      // quoted for a room nobody booked.
      final out = compareQuotes(
        [q('cheap', 50000), q('a', 185000), q('b', 190000)],
        {'v1': v('v1')},
        now: today,
       rates: FxRates.empty);
      expect(
        out.firstWhere((i) => i.quote.id == 'cheap').flags.join(),
        contains('below'),
      );
    });

    test('an expired rate is flagged', () {
      final out = compareQuotes(
        [q('a', 185000, validity: '2026-08-01')],
        {'v1': v('v1')},
        now: today,
       rates: FxRates.empty);
      expect(out.first.flags, contains('This rate has expired'));
    });

    test('free text a human typed is never guessed at', () {
      // Wrongly telling the desk a live rate has expired costs a booking.
      for (final text in ['till end of month', '20 Aug', 'ASAP', '']) {
        final out = compareQuotes(
          [q('a', 185000, validity: text)],
          {'v1': v('v1')},
          now: today,
         rates: FxRates.empty);
        expect(out.first.flags, isNot(contains('This rate has expired')),
            reason: text);
      }
    });

    test('a single quote says so', () {
      final out = compareQuotes([q('a', 185000)], {'v1': v('v1')}, now: today, rates: FxRates.empty);
      expect(out.first.flags.join(), contains('nothing to compare'));
    });

    test('an unavailable quote is never best value', () {
      final out = compareQuotes(
        [q('gone', 1000, available: false), q('real', 185000)],
        {'v1': v('v1')},
        now: today,
       rates: FxRates.empty);
      expect(out.firstWhere((i) => i.quote.id == 'gone').isBestValue, isFalse);
      expect(out.firstWhere((i) => i.quote.id == 'real').isBestValue, isTrue);
    });

    test('a zero rate is not the cheapest quote', () {
      // "Available, rate 0" is a supplier who ticked the box and did not
      // fill in the number. Treating it as free would put it top of every
      // comparison.
      final out = compareQuotes(
        [q('blank', 0), q('real', 185000)],
        {'v1': v('v1')},
        now: today,
       rates: FxRates.empty);
      expect(out.firstWhere((i) => i.quote.id == 'blank').isCheapest, isFalse);
      expect(out.firstWhere((i) => i.quote.id == 'real').isCheapest, isTrue);
      expect(out.firstWhere((i) => i.quote.id == 'blank').flags,
          contains('No rate given'));
    });
  });

  test('the difference is shown in money, not a percentage', () {
    final out = compareQuotes(
      [q('a', 185000), q('b', 205000)],
      {'v1': v('v1')},
      now: today,
     rates: FxRates.empty);
    expect(out.firstWhere((i) => i.quote.id == 'a').deltaFromCheapestPkr, 0);
    expect(
        out.firstWhere((i) => i.quote.id == 'b').deltaFromCheapestPkr, 20000);
  });

  group('the comparison is about what the CUSTOMER pays', () {
    // §14. Two suppliers can quote the same cost and produce different
    // customer prices, because the margin deal differs. Ranking on the
    // supplier's cost would recommend whichever earns the agency less.
    const policy = MarginPolicy(
      byVendor: {
        'greedy': MarginRule(kind: MarginKind.percent, value: 40),
        'lean': MarginRule(kind: MarginKind.percent, value: 5),
      },
      fallback: MarginRule(kind: MarginKind.percent, value: 10),
    );

    test('identical costs rank by the price the customer sees', () {
      final out = compareQuotes(
        [q('a', 100000, vendorId: 'greedy'), q('b', 100000, vendorId: 'lean')],
        {'greedy': v('greedy'), 'lean': v('lean')},
        now: today,
        policy: policy,
       rates: FxRates.empty);
      final byId = {for (final i in out) i.quote.id: i};
      expect(byId['a']!.quotation.sellingPkr, 140000);
      expect(byId['b']!.quotation.sellingPkr, 105000);
      expect(byId['b']!.isCheapest, isTrue);
      expect(out.firstWhere((i) => i.isBestValue).quote.id, 'b');
    });

    test('a cheaper supplier can still be the dearer customer price', () {
      // The case that makes ranking on cost actively wrong.
      final out = compareQuotes(
        [q('cheapCost', 100000, vendorId: 'greedy'),
         q('dearCost', 120000, vendorId: 'lean')],
        {'greedy': v('greedy'), 'lean': v('lean')},
        now: today,
        policy: policy,
       rates: FxRates.empty);
      final byId = {for (final i in out) i.quote.id: i};
      expect(byId['cheapCost']!.quotation.sellingPkr, 140000);
      expect(byId['dearCost']!.quotation.sellingPkr, 126000);
      expect(byId['dearCost']!.isCheapest, isTrue,
          reason: 'the customer pays less for the costlier supplier');
    });

    test('the difference shown is the difference the customer pays', () {
      final out = compareQuotes(
        [q('a', 100000, vendorId: 'lean'), q('b', 120000, vendorId: 'lean')],
        {'lean': v('lean')},
        now: today,
        policy: policy,
       rates: FxRates.empty);
      final byId = {for (final i in out) i.quote.id: i};
      expect(byId['a']!.deltaFromCheapestPkr, 0);
      // 126,000 − 105,000, not 120,000 − 100,000.
      expect(byId['b']!.deltaFromCheapestPkr, 21000);
    });

    test('cost is still carried, and is not the selling price', () {
      final out = compareQuotes([q('a', 100000, vendorId: 'lean')],
          {'lean': v('lean')}, now: today, policy: policy, rates: FxRates.empty);
      expect(out.first.quotation.costPkr, 100000);
      expect(out.first.quotation.marginPkr, 5000);
    });

    test('selling at cost is flagged', () {
      // No policy configured at all — the default. Every quote would go
      // out at the supplier's own rate, which earns nothing.
      final out = compareQuotes([q('a', 100000)], {'v1': v('v1')}, now: today, rates: FxRates.empty);
      expect(out.first.flags.join(), contains('No margin'));
    });

    test('an outlier is still judged on COST, not on selling price', () {
      // The "well below the others" flag is about a supplier pricing a
      // different room. A margin difference is not evidence of that, so
      // it must not trigger the warning.
      final out = compareQuotes(
        [q('a', 100000, vendorId: 'greedy'),
         q('b', 100000, vendorId: 'lean'),
         q('c', 100000, vendorId: 'lean')],
        {'greedy': v('greedy'), 'lean': v('lean')},
        now: today,
        policy: policy,
       rates: FxRates.empty);
      for (final i in out) {
        expect(i.flags.join(), isNot(contains('below')), reason: i.quote.id);
      }
    });
  });

  group('a decided quote is out of the running', () {
    test('a rejected quote is never recommended', () {
      final out = compareQuotes(
        [q('rejected', 100000, status: 'rejected'), q('live', 185000)],
        {'v1': v('v1')},
        now: today,
       rates: FxRates.empty);
      final byId = {for (final i in out) i.quote.id: i};
      expect(byId['rejected']!.isBestValue, isFalse);
      expect(byId['live']!.isBestValue, isTrue);
    });

    test('and does not set the bar the others are measured against', () {
      // The bug this prevents: a rejected 100k quote stays "cheapest",
      // so every live quote is shown as costing 85k more than an option
      // that is not on the table.
      final out = compareQuotes(
        [q('rejected', 100000, status: 'rejected'), q('live', 185000)],
        {'v1': v('v1')},
        now: today,
       rates: FxRates.empty);
      final live = out.firstWhere((i) => i.quote.id == 'live');
      expect(live.isCheapest, isTrue);
      expect(live.deltaFromCheapestPkr, 0);
    });

    test('one sent back for revision is also out, and says why', () {
      final out = compareQuotes(
        [q('revising', 100000, status: 'revision', reviewNote: 'per person?'),
         q('live', 185000)],
        {'v1': v('v1')},
        now: today,
       rates: FxRates.empty);
      final r = out.firstWhere((i) => i.quote.id == 'revising');
      expect(r.isBestValue, isFalse);
      expect(r.isCheapest, isFalse);
      expect(r.flags.join(), contains('revised quote'));
      expect(r.flags.join(), contains('per person?'));
    });

    test('an approved quote stays in the comparison', () {
      // It is the one being sold. Removing it would empty the screen
      // that has to justify the decision afterwards.
      final out = compareQuotes(
        [q('chosen', 185000, status: 'approved')],
        {'v1': v('v1')},
        now: today,
       rates: FxRates.empty);
      expect(out.first.isCheapest, isTrue);
    });

    test('every quote rejected leaves nothing to compare, not a crash', () {
      final out = compareQuotes(
        [q('a', 100000, status: 'rejected'), q('b', 185000, status: 'rejected')],
        {'v1': v('v1')},
        now: today,
       rates: FxRates.empty);
      expect(out.where((i) => i.isBestValue), isEmpty);
      expect(out.length, 2);
    });
  });

  test('no quotes at all does not throw', () {
    expect(compareQuotes(const [], const {}, now: today, rates: FxRates.empty), isEmpty);
  });

  group('currencies never race each other', () {
    test('a SAR quote cannot become the cheapest against PKR bids', () {
      // SAR 2,000 sorted numerically under PKR 150,000 looks like the
      // bargain of the year. It must be flagged, not ranked.
      final insights = compareQuotes(
        [
          q('a', 150000, vendorId: 'v1'),
          q('b', 2000, vendorId: 'v2', currency: 'SAR'),
        ],
        const {},
       rates: FxRates.empty);
      final sar = insights.firstWhere((i) => i.quote.vendorId == 'v2');
      final pkr = insights.firstWhere((i) => i.quote.vendorId == 'v1');
      expect(sar.isCheapest, isFalse);
      expect(sar.isBestValue, isFalse);
      expect(sar.flags.join(), contains('SAR'));
      expect(pkr.isCheapest, isTrue);
    });

    test('a blank currency is flagged and never the cheapest', () {
      // Decision 8: an empty Currency cell is not rupees. The quote stays
      // visible with the sentence that tells the desk what to do.
      final insights = compareQuotes(
        [q('a', 100, vendorId: 'v1', currency: '')],
        const {},
       rates: FxRates.empty);
      expect(insights.single.isCheapest, isFalse);
      expect(insights.single.flags,
          contains('The supplier left the currency empty. Pick it on the '
              'desk before pricing.'));
    });
  });
}
