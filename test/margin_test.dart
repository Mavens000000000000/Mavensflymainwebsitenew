import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/margin.dart';

/// The margin engine decides two numbers that must never be confused:
/// what the supplier charges MavensFly, and what MavensFly charges the
/// customer. Most of what is asserted here is about keeping them apart
/// and about the arithmetic never quietly costing the agency money.
void main() {
  group('the two ways a margin is expressed', () {
    test('a fixed amount is added', () {
      final q = applyMargin(
          100000, const MarginRule(kind: MarginKind.fixed, value: 20000));
      expect(q.costPkr, 100000);
      expect(q.marginPkr, 20000);
      expect(q.sellingPkr, 120000);
    });

    test('a percentage is applied to the cost', () {
      final q = applyMargin(
          100000, const MarginRule(kind: MarginKind.percent, value: 15));
      expect(q.sellingPkr, 115000);
      expect(q.marginPkr, 15000);
    });

    test('the result is whole rupees', () {
      // 12.5% of 185,000 is 23,125 exactly; 7.3% is not. A fractional
      // rupee on a quotation is noise, and a percentage produces one
      // constantly.
      final q = applyMargin(
          185000, const MarginRule(kind: MarginKind.percent, value: 7.3));
      expect(q.sellingPkr, 198505);
      expect(q.sellingPkr * 1.0, q.sellingPkr.toDouble());
    });
  });

  group('the arithmetic never gives money away', () {
    test('rounding goes UP, never to nearest', () {
      // Rounding a selling price DOWN takes the difference straight out
      // of the margin. On a 500-rupee step across a few hundred bookings
      // that is real money lost to a default nobody chose.
      final q = applyMargin(
          100100,
          const MarginRule(
              kind: MarginKind.percent, value: 10, roundTo: 500));
      // 110,110 → the next multiple of 500 above it.
      expect(q.sellingPkr, 110500);
      expect(q.sellingPkr % 500, 0);
    });

    test('an already-round figure is left alone', () {
      final q = applyMargin(
          100000,
          const MarginRule(
              kind: MarginKind.fixed, value: 10000, roundTo: 500));
      expect(q.sellingPkr, 110000);
    });

    test('a negative margin cannot reach a customer', () {
      // A minus typed into a percentage field is a data-entry error every
      // time. Selling below the supplier's cost is never the intent.
      final q = applyMargin(
          100000, const MarginRule(kind: MarginKind.percent, value: -20));
      expect(q.sellingPkr, 100000);
      expect(q.marginPkr, 0);
    });

    test('a supplier who gave no rate produces no selling price', () {
      // "Available, rate 0" is a supplier who ticked the box and left the
      // number blank. Marking that up would put PKR 0 — or a bare margin
      // with no cost behind it — in front of a customer.
      final q = applyMargin(
          0, const MarginRule(kind: MarginKind.percent, value: 20));
      expect(q.sellingPkr, 0);
      expect(q.marginPkr, 0);
    });

    test('quoting at cost is flagged, not hidden', () {
      final q = applyMargin(100000, const MarginRule());
      expect(q.isAtCost, isTrue);
      expect(q.sellingPkr, 100000);
    });
  });

  group('which rule applies', () {
    const vendorDeal =
        MarginRule(kind: MarginKind.fixed, value: 5000, source: 'vendor v1');
    const serviceCard =
        MarginRule(kind: MarginKind.percent, value: 12, source: 'service hotel');
    const house =
        MarginRule(kind: MarginKind.percent, value: 8, source: 'house default');
    const policy = MarginPolicy(
      byVendor: {'v1': vendorDeal},
      byService: {'hotel': serviceCard},
      fallback: house,
    );

    test('a deal with one supplier beats the service rate card', () {
      expect(policy.resolve(vendorId: 'v1', serviceKey: 'hotel').source,
          'vendor v1');
    });

    test('the service rate card beats the house default', () {
      expect(policy.resolve(vendorId: 'other', serviceKey: 'hotel').source,
          'service hotel');
    });

    test('the house default catches everything else', () {
      expect(policy.resolve(vendorId: 'other', serviceKey: 'visa').source,
          'house default');
    });

    test('a zero rule is not a rule', () {
      // A vendor record with the margin fields left blank must fall
      // through to the service card, not silently quote at cost.
      const withBlank = MarginPolicy(
        byVendor: {'v2': MarginRule(value: 0, source: 'vendor v2')},
        byService: {'hotel': serviceCard},
        fallback: house,
      );
      expect(withBlank.resolve(vendorId: 'v2', serviceKey: 'hotel').source,
          'service hotel');
    });

    test('every rule says where it came from', () {
      // An operator who cannot see WHY a margin is 12% will not trust the
      // selling price, and will start doing the sum by hand.
      for (final key in ['hotel', 'visa']) {
        expect(policy.resolve(serviceKey: key).source, isNotEmpty);
      }
    });

    test('no configuration at all is safe, not a crash', () {
      const empty = MarginPolicy();
      final rule = empty.resolve(vendorId: 'x', serviceKey: 'y');
      expect(applyMargin(100000, rule).sellingPkr, 100000);
    });
  });

  group('reading the settings document', () {
    test('a full document resolves at every level', () {
      final p = MarginPolicy.fromSettings({
        'default': {'kind': 'percent', 'value': 8},
        'byService': {
          'hotel': {'kind': 'percent', 'value': 12, 'roundTo': 500}
        },
        'byVendor': {
          'v1': {'kind': 'fixed', 'value': 5000}
        },
      });
      expect(p.resolve(vendorId: 'v1').kind, MarginKind.fixed);
      expect(p.resolve(serviceKey: 'hotel').roundTo, 500);
      expect(p.resolve().value, 8);
    });

    test('a missing or malformed document does not throw', () {
      // This is written by hand in the Firebase console. It will be
      // malformed at some point, and an admin console that will not open
      // is worse than a margin of zero.
      for (final bad in <Map<String, dynamic>?>[
        null,
        {},
        {'byVendor': 'not a map'},
        {'default': 42},
        {'byService': {'hotel': 'nope'}},
      ]) {
        expect(() => MarginPolicy.fromSettings(bad), returnsNormally,
            reason: '$bad');
        expect(MarginPolicy.fromSettings(bad).resolve().value, 0);
      }
    });

    test('a rule survives a round trip through Firestore', () {
      const rule =
          MarginRule(kind: MarginKind.fixed, value: 7500, roundTo: 100);
      final back = MarginRule.fromMap(rule.toMap());
      expect(back.kind, rule.kind);
      expect(back.value, rule.value);
      expect(back.roundTo, rule.roundTo);
    });
  });

  test('cost and selling price are separate fields, not one number', () {
    // The property the whole file exists for. Approving a quote used to
    // publish the SUPPLIER'S rate to the customer's tracker, so the
    // customer saw wholesale before anyone had quoted them anything.
    final q = applyMargin(
        100000, const MarginRule(kind: MarginKind.fixed, value: 20000));
    expect(q.costPkr, isNot(q.sellingPkr));
    expect(q.costPkr + q.marginPkr, q.sellingPkr);
  });

  group('the registry Margin % is a service rule too', () {
    // functions/margin.js states these same cases; the two must agree.
    final policy = MarginPolicy.fromSettings({
      'byService': {
        'hotel': {'kind': 'percent', 'value': 12, 'roundTo': 500}
      },
    }, registry: {
      'hotel': {'marginPct': 15},
      'visa': {'marginPct': 20},
      'tour': {'marginPct': 0},
    });

    test('an explicit service rule wins over the registry percentage', () {
      expect(policy.resolve(serviceKey: 'hotel').value, 12);
    });

    test('a service with only a registry percentage prices from it', () {
      final r = policy.resolve(serviceKey: 'visa');
      expect(r.kind, MarginKind.percent);
      expect(r.value, 20);
      expect(r.source, 'service registry visa');
    });

    test('a zero registry percentage is not a rule', () {
      expect(policy.resolve(serviceKey: 'tour').source, 'house default');
    });

    test('a margins document that does not exist yet still folds the '
        'registry in', () {
      final only = MarginPolicy.fromSettings(null,
          registry: {'hotel': {'marginPct': 15}});
      expect(applyMargin(185000, only.resolve(serviceKey: 'hotel')).sellingPkr,
          212750);
    });
  });
}
