// Multi-currency step 1 on the procurement desk (design 3.1-3.6, 6.1, 6.2).
//
// Pure part: the shared conversion cases of tool/rules/fxrates.fixtures.json
// — the server's pull meets the same ones in tool/rules/fxrates.test.mjs —
// then the desk's own cases: a supplier's cost at the market rate, the
// price base at the agency ROE (decision 7), a blank currency that is never
// rupees (decision 8), and a stamp that keeps the price a quote was given.
//
// Widget part: the quote tile, its currency buttons and its approval, the
// margins dialog and the supplier dialog, pumped with fake providers. No
// Firebase: every write goes to a fake that records it.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/fx.dart';
import 'package:mavensfly/data/models/hotel_procurement.dart';
import 'package:mavensfly/data/models/margin.dart';
import 'package:mavensfly/data/models/procurement.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/models/vendor.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/procurement/quote_comparison.dart';

final Map<String, dynamic> _fixture = jsonDecode(
        File('tool/rules/fxrates.fixtures.json').readAsStringSync())
    as Map<String, dynamic>;

const _ref = 'MF-REQ-261207-0001';

Map<String, double> _rates(Object? m) => {
      for (final e in (m as Map<String, dynamic>).entries)
        e.key: (e.value as num).toDouble(),
    };

VendorQuote _quote({
  String id = 'vA_$_ref',
  String vendorId = 'vA',
  String vendorName = 'Makkah Rooms',
  int rate = 1500,
  String currency = 'SAR',
  String status = 'pending',
  int ratePkr = 0,
  int priceBasePkr = 0,
  String currencyPick = '',
  String currencyPickByName = '',
  String currencyUsed = '',
  double? fxMarket,
  double? fxRoe,
  String fxTable = '',
}) =>
    VendorQuote(
      id: id,
      requestNumber: _ref,
      vendorId: vendorId,
      vendorName: vendorName,
      rate: rate,
      currency: currency,
      status: status,
      ratePkr: ratePkr,
      priceBasePkr: priceBasePkr,
      currencyPick: currencyPick,
      currencyPickByName: currencyPickByName,
      currencyUsed: currencyUsed,
      fxMarket: fxMarket,
      fxRoe: fxRoe,
      fxTable: fxTable,
    );

const _oldTable = FxRates({'SAR': 74, 'USD': 278, 'AED': 76});
const _live = FxRates.split(
  market: {'SAR': 74.92, 'USD': 280.95, 'AED': 76.5},
  roe: {'SAR': 76.5, 'USD': 286.5, 'AED': 78},
);
const _later = FxRates.split(
  market: {'SAR': 75.4, 'USD': 280.95, 'AED': 76.5},
  roe: {'SAR': 77, 'USD': 286.5, 'AED': 78},
);
const _tenPercent = MarginRule(value: 10, source: 'house default');
const _policy = MarginPolicy(fallback: _tenPercent);

int? _pkr(QuoteCost c) => c is CostInPkr ? c.pkr : null;
String _why(QuoteCost c) => c is CostUnknown ? c.why.name : '';

/// What the comparison sells a quote at, with the house 10%.
int _selling(VendorQuote q, FxRates rates) => compareQuotes([q], const {},
        policy: _policy, rates: rates)
    .single
    .quotation
    .sellingPkr;

void main() {
  group('the shared conversion cases (fxrates.fixtures.json)', () {
    final cases = (_fixture['conversion'] as List).cast<Map<String, dynamic>>();
    test('the fixture holds the cases this file was written for', () {
      expect(cases.length, greaterThanOrEqualTo(27));
    });
    for (final c in cases) {
      test(c['name'], () {
        final stamps = c['stamps'] as Map<String, dynamic>;
        // The desk reads a stamped case as the same row read again after
        // an earlier pull: the usual currency is the `currencyUsed` the
        // server wrote from it.
        final q = VendorQuote(
          id: 'q',
          requestNumber: _ref,
          vendorId: 'v',
          vendorName: 'Supplier',
          rate: c['native'] as int,
          currency: c['cell'] as String,
          currencyPick: c['pick'] as String,
          currencyUsed: c['usual'] as String,
          ratePkr: (stamps['ratePkr'] as num?)?.toInt() ?? 0,
          priceBasePkr: (stamps['priceBasePkr'] as num?)?.toInt() ?? 0,
          fxTable: stamps['fxTable'] as String? ?? '',
          fxMarket: (stamps['fxMarket'] as num?)?.toDouble(),
          fxRoe: (stamps['fxRoe'] as num?)?.toDouble(),
        );
        final rates = c['table'] == 'fxRates'
            ? FxRates.split(
                market: _rates(c['market']), roe: _rates(c['roe']))
            : FxRates(_rates(c['market']));
        final cost = costOf(q, rates);
        final base = priceBaseOf(q, rates);
        expect(quoteCurrency(q), c['code']);
        expect(_pkr(cost), c['cost']);
        expect(_pkr(base), c['base']);
        expect(_why(cost), c['unknown']);
        expect(_why(base), c['unknown']);
      });
    }
  });

  group('quoteCurrency: the cell, the pick, the usual currency, nothing', () {
    test('cell SAR', () => expect(quoteCurrency(_quote()), 'SAR'));
    test('blank cell, pick AED', () {
      expect(quoteCurrency(_quote(currency: '', currencyPick: 'AED')), 'AED');
    });
    test('blank cell, used SAR', () {
      expect(quoteCurrency(_quote(currency: '', currencyUsed: 'SAR')), 'SAR');
    });
    test('cell USD wins over pick AED', () {
      expect(
          quoteCurrency(_quote(currency: 'USD', currencyPick: 'AED')), 'USD');
    });
    test('all blank is nobody knows', () {
      expect(quoteCurrency(_quote(currency: '')), '');
    });
    test('a lower-case cell reads upper-case', () {
      expect(quoteCurrency(_quote(currency: ' sar ')), 'SAR');
    });
  });

  group('FxRates: one table, or two', () {
    test('a blank code has no rate; PKR is 1, in both tables', () {
      expect(_live.rateFor(''), isNull);
      expect(_live.roeFor(''), isNull);
      expect(_live.rateFor('pkr'), 1);
      expect(_live.roeFor('PKR'), 1);
    });
    test('split: costs at the market rate, prices at the agency ROE', () {
      expect(_live.isSplit, isTrue);
      expect(_live.rateFor('SAR'), 74.92);
      expect(_live.roeFor('sar'), 76.5);
    });
    test('one table: one number for both', () {
      expect(_oldTable.isSplit, isFalse);
      expect(_oldTable.rateFor('SAR'), 74);
      expect(_oldTable.roeFor('SAR'), 74);
      expect(FxRates.empty.isSplit, isFalse);
    });
    test('fromRateTable: the rows of a live table, nothing else', () {
      final t = RateTable.fromMap({
        'firstRatesAt': '2026-12-07T05:05:00.000Z',
        'market': {'SAR': 74.92, 'USD': '280.95', 'AED': 76.5},
        'agency': {'SAR': 76.5, 'USD': 286.5, 'AED': 78},
      });
      final fx = FxRates.fromRateTable(t);
      expect(fx.isSplit, isTrue);
      expect(fx.rateFor('SAR'), 74.92);
      expect(fx.roeFor('AED'), 78);
      // A rate stored as text leaves USD out of the table (design 10.2):
      // no hidden rate.
      expect(fx.rateFor('USD'), isNull);
      expect(fx.roeFor('USD'), isNull);
    });
    test('the halfway rate reads the same here as on the server', () {
      // 76.49995 x 10000 is 764999.5: Dart's round() and JavaScript's
      // Math.round both give 765000 (tool/rules/fxrates.test.mjs).
      final t = RateTable.fromMap({
        'firstRatesAt': '2026-12-07T05:05:00.000Z',
        'market': {'SAR': 74.92, 'USD': 280.95, 'AED': 76.49995},
        'agency': {'SAR': 76.5, 'USD': 286.5, 'AED': 78},
      });
      expect(t.rows['AED']!.market, 76.5);
    });
  });

  group('cost and price base, before and after the switch', () {
    test('before the switch: SAR 1,500 at 74 is 111,000 for both', () {
      final q = _quote();
      expect(_pkr(costOf(q, const FxRates({'SAR': 74}))), 111000);
      expect(_pkr(priceBaseOf(q, const FxRates({'SAR': 74}))), 111000);
    });
    test('after: SAR 1,500 costs 112,380, its price base is 114,750', () {
      final q = _quote();
      expect(_pkr(costOf(q, _live)), 112380);
      expect(_pkr(priceBaseOf(q, _live)), 114750);
    });
    test('USD 400: 112,380 and 114,600', () {
      final q = _quote(rate: 400, currency: 'USD');
      expect(_pkr(costOf(q, _live)), 112380);
      expect(_pkr(priceBaseOf(q, _live)), 114600);
    });
    test('AED 1,000: 76,500 and 78,000', () {
      final q = _quote(rate: 1000, currency: 'AED');
      expect(_pkr(costOf(q, _live)), 76500);
      expect(_pkr(priceBaseOf(q, _live)), 78000);
    });
    test('a stamp taken before the switch keeps cost and price', () {
      for (final table in ['legacy', '']) {
        final q = _quote(ratePkr: 111000, fxTable: table);
        expect(_pkr(costOf(q, _live)), 111000);
        expect(_pkr(priceBaseOf(q, _live)), 111000);
        expect(_selling(q, _live), 122100);
      }
    });
    test('a stamp taken after it: both stamps, also while rates load', () {
      final q = _quote(
          ratePkr: 112380,
          priceBasePkr: 114750,
          fxTable: 'fxRates',
          fxMarket: 74.92,
          fxRoe: 76.5);
      for (final rates in [_live, _later, FxRates.empty]) {
        expect(_pkr(costOf(q, rates)), 112380);
        expect(_pkr(priceBaseOf(q, rates)), 114750);
      }
      final cost = costOf(q, FxRates.empty) as CostInPkr;
      expect(cost.basis, FxBasis.stamped);
      expect(cost.rateUsed, 74.92);
      expect((priceBaseOf(q, FxRates.empty) as CostInPkr).rateUsed, 76.5);
    });
    test('the pair an undo leaves is one number for both (branch 3)', () {
      final q = _quote(
          ratePkr: 111000,
          priceBasePkr: 114750,
          fxTable: 'fxRates',
          fxMarket: 74.92);
      expect(_pkr(costOf(q, _live)), 111000);
      expect(_pkr(priceBaseOf(q, _live)), 111000);
      expect((costOf(q, _live) as CostInPkr).rateUsed, isNull,
          reason: '74.92 is not the rate 111,000 was taken at');
    });
    test('a stamp taken in another currency no longer counts', () {
      // The server converted a blank cell with the supplier's usual PKR,
      // then the desk picked SAR.
      final q = _quote(
          currency: '',
          currencyUsed: 'PKR',
          currencyPick: 'SAR',
          ratePkr: 1500,
          priceBasePkr: 1500,
          fxTable: 'fxRates');
      expect(_pkr(costOf(q, _live)), 112380);
      expect(_pkr(priceBaseOf(q, _live)), 114750);
      expect(_selling(q, _live), 126225);
      expect(_pkr(costOf(q, _oldTable)), 111000);
      expect(_pkr(priceBaseOf(q, _oldTable)), 111000);
    });
    test('a SAR stamp, then picked AED: AED at the rates in force', () {
      final q = _quote(
          currency: '',
          currencyUsed: 'SAR',
          currencyPick: 'AED',
          ratePkr: 112380,
          priceBasePkr: 114750,
          fxTable: 'fxRates',
          fxMarket: 74.92);
      expect(_pkr(costOf(q, _live)), 114750);
      expect(_pkr(priceBaseOf(q, _live)), 117000);
    });
    test('the legacy sync reset (ratePkr 0) converts both live', () {
      final q = _quote(
          rate: 1300, ratePkr: 0, priceBasePkr: 114750, fxTable: 'fxRates');
      expect(_pkr(costOf(q, _live)), 97396);
      expect(_pkr(priceBaseOf(q, _live)), 99450);
      expect(_selling(q, _live), 109395);
    });
    test('blank is noCurrency; EUR is noFxRate, naming the rates screen', () {
      final blank = costOf(_quote(currency: ''), _live) as CostUnknown;
      expect(blank.why, UnknownCost.noCurrency);
      expect(blank.message,
          'The supplier left the currency empty. Pick it on the desk before '
          'pricing.');
      final eur = costOf(_quote(currency: 'EUR'), _live) as CostUnknown;
      expect(eur.why, UnknownCost.noFxRate);
      expect(eur.message, contains('Currencies and rates'));
      expect(
          eur.message,
          'Quoted in EUR and there is no rate for it in Settings › '
          'Currencies and rates — ask the owner');
    });
  });

  group('priceWithCushion (decision 7)', () {
    test('112,380 cost, 114,750 base, 10%: 126,225', () {
      final p = priceWithCushion(
          costPkr: 112380, priceBasePkr: 114750, rule: _tenPercent);
      expect(p.sellingPkr, 126225);
      expect(p.marginPkr, 13845);
      expect(p.cushionPkr, 2370);
      expect(p.isAtCost, isFalse);
    });
    test('0%: sold at the price base, and that is "no margin"', () {
      final p = priceWithCushion(
          costPkr: 112380, priceBasePkr: 114750, rule: const MarginRule());
      expect(p.sellingPkr, 114750);
      expect(p.isAtCost, isTrue);
    });
    test('10% rounded up to 500: 126,500', () {
      final p = priceWithCushion(
          costPkr: 112380,
          priceBasePkr: 114750,
          rule: const MarginRule(value: 10, roundTo: 500));
      expect(p.sellingPkr, 126500);
    });
    test('equal base and cost is applyMargin, field for field', () {
      for (final rule in [
        _tenPercent,
        const MarginRule(),
        const MarginRule(kind: MarginKind.fixed, value: 5000, roundTo: 500),
        const MarginRule(value: -20),
      ]) {
        for (final cost in [100000, 0]) {
          final a = priceWithCushion(
              costPkr: cost, priceBasePkr: cost, rule: rule);
          final b = applyMargin(cost, rule);
          expect([a.costPkr, a.marginPkr, a.sellingPkr, a.cushionPkr, a.rule],
              [b.costPkr, b.marginPkr, b.sellingPkr, b.cushionPkr, b.rule]);
          expect(a.isAtCost, b.isAtCost);
        }
      }
    });
  });

  group('compareQuotes with two tables', () {
    test('a cushion-only quote still says "No margin"', () {
      final out = compareQuotes([_quote()], const {}, rates: _live);
      expect(out.single.quotation.sellingPkr, 114750);
      expect(out.single.quotation.cushionPkr, 2370);
      expect(out.single.flags,
          contains("No margin — this would be sold at the supplier's own "
              'rate'));
    });
    test('ranking is on the customer\'s price, outliers on market cost', () {
      // A: cost 112,380, base 114,750, a 20% supplier deal: 137,700.
      // B: PKR 120,000 at 5%: 126,000 — dearer to buy, cheaper to sell.
      // C: PKR 60,000, well below the middle COST (112,380).
      const policy = MarginPolicy(
        byVendor: {
          'vA': MarginRule(value: 20, source: 'vendor vA'),
          'vB': MarginRule(value: 5, source: 'vendor vB'),
        },
        fallback: _tenPercent,
      );
      final out = compareQuotes([
        _quote(id: 'a'),
        _quote(id: 'b', vendorId: 'vB', rate: 120000, currency: 'PKR'),
        _quote(id: 'c', vendorId: 'vC', rate: 60000, currency: 'PKR'),
      ], const {}, policy: policy, rates: _live);
      final byId = {for (final i in out) i.quote.id: i};
      expect(byId['a']!.quotation.costPkr, 112380);
      expect(byId['a']!.quotation.sellingPkr, 137700);
      expect(byId['b']!.quotation.sellingPkr, 126000);
      expect(byId['b']!.deltaFromCheapestPkr,
          126000 - byId['c']!.quotation.sellingPkr);
      expect(byId['a']!.deltaFromCheapestPkr,
          137700 - byId['c']!.quotation.sellingPkr);
      expect(byId['c']!.flags,
          contains('Well below the others — check the room type and meal '
              'plan'));
      expect(byId['a']!.flags.any((f) => f.startsWith('Well')), isFalse);
    });
    test('a blank currency is flagged with what to do, not ranked', () {
      final out = compareQuotes(
          [_quote(id: 'a', currency: ''), _quote(id: 'b', currency: 'PKR')],
          const {},
          rates: _live);
      final blank = out.firstWhere((i) => i.quote.id == 'a');
      expect(blank.isCheapest, isFalse);
      expect(blank.quotation.sellingPkr, 0);
      expect(blank.flags,
          contains('The supplier left the currency empty. Pick it on the '
              'desk before pricing.'));
    });
    test('a market rate with no agency ROE is not priced at cost', () {
      // Only a hand-built table can do this — a rate table's row always
      // has both — but the price must never fall back to the cost.
      const odd = FxRates.split(market: {'SAR': 74.92}, roe: {});
      final out = compareQuotes([_quote()], const {}, rates: odd);
      expect(out.single.quotation.sellingPkr, 0);
      expect(out.single.isCheapest, isFalse);
    });
  });

  group('the desk\'s words for a quote\'s rupees', () {
    test('the working line after the switch', () {
      final q = _quote();
      expect(
          deskWorkingLine(costOf(q, _live), priceBaseOf(q, _live), _live),
          'SAR 1,500 × 74.92 = Rs 112,380 cost · × 76.50 = Rs 114,750 '
          'price before margin');
    });
    test('the working line of a stamp taken before the switch', () {
      final q = _quote(ratePkr: 111000, fxTable: 'legacy');
      expect(
          deskWorkingLine(costOf(q, _live), priceBaseOf(q, _live), _live),
          'SAR 1,500 = Rs 111,000 cost (converted when the quote arrived)');
    });
    test('a stamp taken after the switch shows its own rates', () {
      final q = _quote(
          ratePkr: 112380,
          priceBasePkr: 114750,
          fxTable: 'fxRates',
          fxMarket: 74.92,
          fxRoe: 76.5);
      expect(
          deskWorkingLine(costOf(q, _later), priceBaseOf(q, _later), _later),
          'SAR 1,500 × 74.92 = Rs 112,380 cost · × 76.50 = Rs 114,750 '
          'price before margin');
    });
    test('no working line for rupees or an unknown cost', () {
      final pkr = _quote(currency: 'PKR');
      expect(deskWorkingLine(costOf(pkr, _live), priceBaseOf(pkr, _live),
          _live), isNull);
      final blank = _quote(currency: '');
      expect(deskWorkingLine(costOf(blank, _live),
          priceBaseOf(blank, _live), _live), isNull);
    });
    test('approval refuses while the rates load, and with no agency ROE',
        () {
      expect(approvalRefusal(_quote(), null),
          'Cannot approve yet — the rates are still loading. Try again.');
      expect(
          approvalRefusal(
              _quote(), const FxRates.split(market: {'SAR': 74.92}, roe: {})),
          'Cannot approve — there is no agency ROE for SAR. Ask the owner to '
          'set it in Settings › Currencies and rates.');
      expect(approvalRefusal(_quote(currency: ''), _live),
          'Cannot approve — The supplier left the currency empty. Pick it on '
          'the desk before pricing.');
      expect(approvalRefusal(_quote(), _live), isNull);
    });
    test('the bill and the costing: a stamp taken after the switch', () {
      final q = _quote(
          ratePkr: 112380,
          priceBasePkr: 114750,
          fxTable: 'fxRates',
          fxMarket: 74.92,
          fxRoe: 76.5);
      final cost = costOf(q, _later) as CostInPkr;
      final base = priceBaseOf(q, _later) as CostInPkr;
      final priced = priceWithCushion(
          costPkr: cost.pkr, priceBasePkr: base.pkr, rule: _tenPercent);
      expect(billConversionNote(cost, _later),
          ' — SAR 1,500 × 74.92 market rate');
      expect(
          approvalCostingKeys(
              cost: cost, base: base, priced: priced, rates: _later),
          {
            'cushionPkr': 2370,
            'currency': 'SAR',
            'amountFx': 1500,
            'fxTable': 'fxRates',
            'fxMarket': 74.92,
            'fxRoe': 76.5,
          });
    });
    test('the bill and the costing: a stamp taken before it', () {
      final q = _quote(ratePkr: 111000, fxTable: 'legacy');
      final cost = costOf(q, _live) as CostInPkr;
      final base = priceBaseOf(q, _live) as CostInPkr;
      final priced = priceWithCushion(
          costPkr: cost.pkr, priceBasePkr: base.pkr, rule: _tenPercent);
      expect(billConversionNote(cost, _live),
          ' — SAR 1,500 (converted when the quote arrived)');
      expect(
          approvalCostingKeys(
              cost: cost, base: base, priced: priced, rates: _live),
          {
            'cushionPkr': 0,
            'currency': 'SAR',
            'amountFx': 1500,
            'fxTable': 'legacy',
          });
    });
    test('the bill and the costing: a live conversion, old and new table',
        () {
      final q = _quote();
      final old = costOf(q, _oldTable) as CostInPkr;
      expect(billConversionNote(old, _oldTable),
          ' — SAR 1,500 × 74 (old desk table)');
      final oldKeys = approvalCostingKeys(
          cost: old,
          base: priceBaseOf(q, _oldTable) as CostInPkr,
          priced: applyMargin(old.pkr, _tenPercent),
          rates: _oldTable);
      expect(oldKeys['fxTable'], 'legacy');
      expect(oldKeys.containsKey('fxMarket'), isFalse);
      final now = costOf(q, _live) as CostInPkr;
      expect(billConversionNote(now, _live),
          ' — SAR 1,500 × 74.92 market rate');
      final keys = approvalCostingKeys(
          cost: now,
          base: priceBaseOf(q, _live) as CostInPkr,
          priced: priceWithCushion(
              costPkr: 112380, priceBasePkr: 114750, rule: _tenPercent),
          rates: _live);
      expect(keys['fxTable'], 'fxRates');
      expect(keys['fxMarket'], 74.92);
      expect(keys['fxRoe'], 76.5);
      expect(keys['cushionPkr'], 2370);
    });
    test('a rupee quote: no conversion note, no table, no rates', () {
      final q = _quote(currency: 'PKR', rate: 150000);
      final cost = costOf(q, _live) as CostInPkr;
      expect(billConversionNote(cost, _live), '');
      expect(
          approvalCostingKeys(
              cost: cost,
              base: priceBaseOf(q, _live) as CostInPkr,
              priced: applyMargin(150000, _tenPercent),
              rates: _live),
          {'cushionPkr': 0, 'currency': 'PKR', 'amountFx': 150000});
    });
  });

  group('the selected quote keeps the price it was given', () {
    // Each quote is the request's selected one; the request carries
    // the 122,100 it was approved at (SAR 1,500 at 74, 10%).
    final selected = <String, VendorQuote>{
      'approved before the switch': _quote(
          status: 'approved', ratePkr: 111000, fxTable: 'legacy'),
      'auto-sent before the switch': _quote(ratePkr: 111000),
      'desk-picked from a Gateway supplier, approved before it': _quote(
          currency: '', currencyPick: 'SAR', status: 'approved'),
      'read again by the legacy reader after it': _quote(
          ratePkr: 112380,
          priceBasePkr: 114750,
          fxTable: 'fxRates',
          fxMarket: 74.92,
          fxRoe: 76.5),
      'reset by "Sync all"': _quote(ratePkr: 0),
    };
    for (final e in selected.entries) {
      test(e.key, () {
        final q = e.value;
        final r = _request(selected: q.id, sellingPkr: 122100);
        for (final rates in [_oldTable, _live, _later]) {
          final insight = compareQuotes([q], const {},
                  policy: _policy, rates: rates)
              .single;
          expect(deskCustomerPkr(r, q, insight), 122100);
        }
        final confirmed = _request(selected: q.id, sellingPkr: 125000);
        expect(
            deskCustomerPkr(confirmed, q,
                compareQuotes([q], const {}, policy: _policy, rates: _live)
                    .single),
            125000);
      });
    }
    test('any other quote shows the comparison\'s price', () {
      final q = _quote(id: 'other');
      final r = _request(selected: 'vA_$_ref', sellingPkr: 122100);
      final insight =
          compareQuotes([q], const {}, policy: _policy, rates: _live).single;
      expect(deskCustomerPkr(r, q, insight), 126225);
    });
  });

  group('models carry the new fields', () {
    test('VendorQuote writes each new key only when set', () {
      final plain = _quote().toMap();
      for (final k in [
        'currencyPick', 'currencyPickByName', 'currencyPickAt',
        'currencyUsed', 'currencySource', 'priceBasePkr', 'fxMarket',
        'fxRoe', 'fxTable', 'fxAt',
      ]) {
        expect(plain.containsKey(k), isFalse, reason: k);
      }
      final full = VendorQuote.fromMap('q', {
        'rate': 1500,
        'currency': '',
        'currencyPick': 'SAR',
        'currencyPickByName': 'Ayesha',
        'currencyPickAt': '2026-12-09T05:00:00.000Z',
        'currencyUsed': 'PKR',
        'currencySource': 'supplier',
        'priceBasePkr': 114750,
        'fxMarket': 74.92,
        'fxRoe': 76.5,
        'fxTable': 'fxRates',
        'fxAt': '2026-12-09T05:00:00.000Z',
      });
      expect(full.currency, '');
      expect(full.currencyPick, 'SAR');
      expect(full.priceBasePkr, 114750);
      expect(full.fxMarket, 74.92);
      final back = full.toMap();
      expect(back['currencyPick'], 'SAR');
      expect(back['currencyPickByName'], 'Ayesha');
      expect(back['currencyPickAt'], '2026-12-09T05:00:00.000Z');
      expect(back['currencyUsed'], 'PKR');
      expect(back['currencySource'], 'supplier');
      expect(back['priceBasePkr'], 114750);
      expect(back['fxRoe'], 76.5);
      expect(back['fxTable'], 'fxRates');
    });
    test('a missing currency still reads as PKR (very old documents)', () {
      expect(VendorQuote.fromMap('q', const {}).currency, 'PKR');
    });
    test('HotelRequest reads sellingPkr and never writes it', () {
      final r = HotelRequest.fromMap('r1', {
        'number': _ref,
        'sellingPkr': 122100,
      });
      expect(r.sellingPkr, 122100);
      expect(r.toMap().containsKey('sellingPkr'), isFalse);
      expect(HotelRequest.fromMap('r1', const {}).sellingPkr, 0);
    });
    test('Vendor reads usualCurrency, "" when absent', () {
      expect(Vendor.fromMap('v', const {}).usualCurrency, '');
      expect(Vendor.fromMap('v', const {'usualCurrency': 'sar'}).usualCurrency,
          'SAR');
      expect(const Vendor(name: 'x', usualCurrency: 'AED').toMap()
          ['usualCurrency'], 'AED');
    });
  });

  _widgetTests();
}

// ── Widgets ──────────────────────────────────────────────────────────────

HotelRequest _request({String selected = '', int sellingPkr = 0}) =>
    HotelRequest(
      id: 'r1',
      number: _ref,
      customerName: 'Bilal Ahmed',
      phone: '03211234567',
      city: 'Makkah',
      checkIn: DateTime.utc(2026, 12, 20),
      checkOut: DateTime.utc(2026, 12, 24),
      status: RequestStatus.quotationsReceived,
      selectedQuoteId: selected,
      sellingPkr: sellingPkr,
    );

// No address on any staff record here: nothing in this file signs in.
const _hotels = StaffMember(
    email: '', name: 'Ayesha', department: Department.hotels);
const _transport = StaffMember(
    email: '', name: 'Transport desk', department: Department.transport);
const _viewOnly = StaffMember(
    email: '', name: 'Ticketing', department: Department.ticketing);

/// The two writes of the currency buttons, recorded instead of sent.
class _Writes extends DeskCurrencyWrites {
  final picks = <(String, Map<String, Object?>)>[];
  final usual = <(String, String)>[];
  Object? refusePick;
  Object? refuseUsual;

  @override
  Future<void> pickCurrency(String quoteId, Map<String, Object?> data) async {
    if (refusePick != null) throw refusePick!;
    picks.add((quoteId, data));
  }

  @override
  Future<void> setUsualCurrency(String vendorId, String code) async {
    if (refuseUsual != null) throw refuseUsual!;
    usual.add((vendorId, code));
  }
}

/// The audit trail and the settings, recorded instead of sent.
class _Repo extends AdminRepo {
  _Repo() : super(null);
  final changes = <Map<String, Object?>>[];
  final settings = <String, Map<String, Object?>>{};
  final docs = <(String, String?, Map<String, dynamic>)>[];

  @override
  Future<void> logChange({
    required String action,
    required String summary,
    String requestRef = '',
    String field = '',
    Object? from,
    Object? to,
  }) async {
    changes.add({
      'action': action,
      'summary': summary,
      'requestRef': requestRef,
      'field': field,
      'from': from,
      'to': to,
    });
  }

  @override
  Future<void> saveSettings(String doc, Map<String, Object?> data) async {
    settings[doc] = data;
  }

  @override
  Future<void> saveDoc(
      String collection, String? id, Map<String, dynamic> data,
      {String? logAs}) async {
    docs.add((collection, id, data));
  }
}

class _PermissionDenied implements Exception {
  @override
  String toString() => '[cloud_firestore/permission-denied] refused';
}

Map<String, dynamic> _liveTableDoc({int reviewedDaysAgo = 1}) {
  final at = DateTime.now()
      .toUtc()
      .subtract(Duration(days: reviewedDaysAgo))
      .toIso8601String();
  final stamp = {'at': at, 'by': '', 'byName': 'CEO'};
  return {
    'schema': 1,
    'version': 1,
    'firstRatesAt': at,
    'market': {'SAR': 74.92, 'USD': 280.95, 'AED': 76.5},
    'agency': {'SAR': 76.5, 'USD': 286.5, 'AED': 78},
    'cushion': {'SAR': 1.5, 'USD': 5.5, 'AED': 1.5},
    'marketSet': {'SAR': stamp, 'USD': stamp, 'AED': stamp},
    'agencySet': {'SAR': stamp, 'USD': stamp, 'AED': stamp},
    'reviewed': {'SAR': stamp, 'USD': stamp, 'AED': stamp},
  };
}

/// Every URL the console asked the platform to open.
final _launched = <String>[];

void _catchLaunches() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'), (call) async {
    if (call.method == 'launch') {
      _launched.add((call.arguments as Map)['url'] as String);
    }
    return true;
  });
  const codec = StandardMessageCodec();
  messenger.setMockMessageHandler(
      'dev.flutter.pigeon.url_launcher_linux.UrlLauncherApi.launchUrl',
      (data) async {
    final args = codec.decodeMessage(data) as List<Object?>;
    _launched.add(args.first! as String);
    return codec.encodeMessage(<Object?>[null]);
  });
}

class _Desk {
  _Desk({
    required this.request,
    required this.quotes,
    this.vendors = const [Vendor(id: 'vA', name: 'Makkah Rooms')],
    this.me = _hotels,
    this.fx,
    this.table,
    this.old = _oldTable,
    this.policy = _policy,
  });

  final HotelRequest request;
  final List<VendorQuote> quotes;
  final List<Vendor> vendors;
  final StaffMember me;

  /// The desk's conversion table; null leaves it loading for good.
  final FxRates? fx;
  final Map<String, dynamic>? table;
  final FxRates old;
  final MarginPolicy policy;
  final writes = _Writes();
  final repo = _Repo();

  List<Override> get overrides => [
        hotelRequestsProvider.overrideWith((ref) => Stream.value([request])),
        hotelQuotesProvider.overrideWith((ref) => Stream.value(quotes)),
        vendorsProvider.overrideWith((ref) => Stream.value(vendors)),
        marginPolicyProvider.overrideWith((ref) => Stream.value(policy)),
        procurementFxProvider.overrideWith((ref) => fx == null
            ? StreamController<FxRates>().stream
            : Stream.value(fx!)),
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        rateTableProvider.overrideWith(
            (ref) => Stream.value(RateTable.fromMap(table))),
        legacyDeskRatesProvider.overrideWith((ref) => Stream.value(old)),
        deskCurrencyWritesProvider.overrideWithValue(writes),
        adminRepoProvider.overrideWithValue(repo),
      ];

  Future<void> pump(WidgetTester t) async {
    t.view.physicalSize = const Size(1280, 1000);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
          home: Scaffold(body: requestDialogForTest(request.id))),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
  }
}

const _blankSentence = 'Currency not given by the supplier.';
const _remember = "Also make this the supplier's usual currency";

Finder _button(String label) => find.ancestor(
    of: find.text(label), matching: find.byWidgetPredicate(
        (w) => w is ButtonStyleButton));

void _widgetTests() {
  setUp(_launched.clear);

  group('a quote whose currency cell is empty', () {
    testWidgets('the sentence and four buttons, the usual one first',
        (t) async {
      final d = _Desk(
        request: _request(),
        quotes: [_quote(currency: '')],
        vendors: const [
          Vendor(id: 'vA', name: 'Makkah Rooms', usualCurrency: 'SAR'),
        ],
        fx: _live,
      );
      await d.pump(t);
      expect(find.text(_blankSentence), findsOneWidget);
      for (final label in ['SAR (usual)', 'PKR', 'USD', 'AED']) {
        expect(_button(label), findsOneWidget, reason: label);
      }
      expect(find.text('SAR'), findsNothing,
          reason: 'the usual currency is offered once, as "(usual)"');
      // First and filled.
      final sar = t.getRect(_button('SAR (usual)'));
      final pkr = t.getRect(_button('PKR'));
      expect(sar.left, lessThan(pkr.left));
      expect(t.widget(_button('SAR (usual)')), isA<FilledButton>());
      expect(t.widget(_button('PKR')), isA<OutlinedButton>());
      expect(find.text(_remember), findsOneWidget);
    });

    testWidgets('pressing one asks, then writes the pick and the trail',
        (t) async {
      final d = _Desk(
          request: _request(), quotes: [_quote(currency: '')], fx: _live);
      await d.pump(t);
      await t.tap(_button('SAR'));
      await t.pumpAndSettle();
      expect(find.text('Price this quote in SAR?'), findsOneWidget);
      expect(
          find.text('SAR 1,500 from Makkah Rooms. The desk converts it at '
              'the rates in force.'),
          findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Use SAR'));
      await t.pumpAndSettle();
      expect(d.writes.picks, hasLength(1));
      final (id, data) = d.writes.picks.single;
      expect(id, 'vA_$_ref');
      expect(data.keys, ['currencyPick', 'currencyPickByName',
          'currencyPickAt']);
      expect(data['currencyPick'], 'SAR');
      expect(data['currencyPickByName'], 'Ayesha');
      expect(DateTime.parse(data['currencyPickAt']! as String).isUtc, isTrue);
      expect(d.repo.changes.single, {
        'action': 'procurement',
        'summary': 'Quote currency picked',
        'requestRef': _ref,
        'field': 'currency',
        'from': '',
        'to': 'SAR',
      });
      expect(d.writes.usual, isEmpty, reason: 'the box was not ticked');
    });

    testWidgets('Cancel writes nothing', (t) async {
      final d = _Desk(
          request: _request(), quotes: [_quote(currency: '')], fx: _live);
      await d.pump(t);
      await t.tap(_button('AED'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(TextButton, 'Cancel'));
      await t.pumpAndSettle();
      expect(d.writes.picks, isEmpty);
      expect(d.repo.changes, isEmpty);
    });

    testWidgets('ticked, the same press makes it the usual currency',
        (t) async {
      final d = _Desk(
          request: _request(), quotes: [_quote(currency: '')], fx: _live);
      await d.pump(t);
      await t.tap(find.byType(Checkbox));
      await t.pump();
      await t.tap(_button('USD'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Use USD'));
      await t.pumpAndSettle();
      expect(d.writes.picks.single.$2['currencyPick'], 'USD');
      expect(d.writes.usual.single, ('vA', 'USD'));
    });

    testWidgets('the remember box needs procurement.vendors', (t) async {
      final d = _Desk(
          request: _request(),
          quotes: [_quote(currency: '')],
          me: _transport,
          fx: _live);
      await d.pump(t);
      expect(_button('PKR'), findsOneWidget,
          reason: 'procurement.manage may pick');
      expect(find.text(_remember), findsNothing);
    });

    testWidgets('refused writes say so in words', (t) async {
      final d = _Desk(
          request: _request(), quotes: [_quote(currency: '')], fx: _live)
        ..writes.refusePick = _PermissionDenied();
      await d.pump(t);
      await t.tap(_button('SAR'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Use SAR'));
      await t.pumpAndSettle();
      expect(
          find.text('Nothing was saved — your account cannot change this '
              'quote.'),
          findsOneWidget);
      expect(d.repo.changes, isEmpty);

      final e = _Desk(
          request: _request(), quotes: [_quote(currency: '')], fx: _live)
        ..writes.refuseUsual = _PermissionDenied();
      await e.pump(t);
      await t.tap(find.byType(Checkbox));
      await t.pump();
      await t.tap(_button('SAR'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Use SAR'));
      await t.pumpAndSettle();
      expect(e.writes.picks, hasLength(1));
      expect(
          find.text('Nothing was saved — your account cannot change this '
              'supplier.'),
          findsOneWidget);
    });

    testWidgets('a view-only login sees the sentence, no buttons',
        (t) async {
      final d = _Desk(
          request: _request(),
          quotes: [_quote(currency: '')],
          me: _viewOnly,
          fx: _live);
      await d.pump(t);
      expect(find.text(_blankSentence), findsOneWidget);
      for (final label in ['PKR', 'SAR', 'USD', 'AED']) {
        expect(_button(label), findsNothing, reason: label);
      }
    });

    testWidgets('an approved quote, and the selected one, get no buttons',
        (t) async {
      final approved = _Desk(
          request: _request(),
          quotes: [_quote(currency: '', status: 'approved')],
          fx: _live);
      await approved.pump(t);
      expect(_button('PKR'), findsNothing);

      // The selected quote whatever its status: a re-read sets it back
      // to pending.
      final selected = _Desk(
          request: _request(selected: 'vA_$_ref', sellingPkr: 122100),
          quotes: [_quote(currency: '')],
          fx: _live);
      await selected.pump(t);
      expect(_button('PKR'), findsNothing);

      final picked = _Desk(
          request: _request(selected: 'vA_$_ref', sellingPkr: 122100),
          quotes: [
            _quote(
                currency: '', currencyPick: 'SAR', currencyPickByName: 'Ayesha'),
          ],
          fx: _live);
      await picked.pump(t);
      expect(find.text('SAR (picked by Ayesha)'), findsOneWidget);
      expect(find.text('Change'), findsNothing);
    });
  });

  group('where the currency came from, and "Change"', () {
    testWidgets('the supplier\'s usual currency, then Change to SAR',
        (t) async {
      // Blank cell, usual currency PKR: the server stamped PKR 1,500
      // after the switch.
      var quotes = [
        _quote(
            currency: '',
            currencyUsed: 'PKR',
            ratePkr: 1500,
            priceBasePkr: 1500,
            fxTable: 'fxRates'),
      ];
      final d = _Desk(request: _request(), quotes: quotes, fx: _live);
      await d.pump(t);
      expect(find.text("PKR (the supplier's usual currency)"), findsOneWidget);
      expect(find.text(_blankSentence), findsNothing);
      await t.tap(find.text('Change'));
      await t.pump();
      await t.tap(_button('SAR'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Use SAR'));
      await t.pumpAndSettle();
      expect(d.writes.picks.single.$2['currencyPick'], 'SAR');
      expect(d.repo.changes.single['from'], 'PKR');

      // The pick lands; the quote reads SAR from now on.
      quotes = [
        _quote(
            currency: '',
            currencyUsed: 'PKR',
            currencyPick: 'SAR',
            currencyPickByName: 'Ayesha',
            ratePkr: 1500,
            priceBasePkr: 1500,
            fxTable: 'fxRates'),
      ];
      final after = _Desk(request: _request(), quotes: quotes, fx: _live);
      await after.pump(t);
      expect(find.text('SAR (picked by Ayesha)'), findsOneWidget);
      expect(
          find.text('cost Rs 112,380 · margin Rs 13,845 (incl. Rs 2,370 rate '
              'cushion)'),
          findsOneWidget);
      expect(
          find.text('SAR 1,500 × 74.92 = Rs 112,380 cost · × 76.50 = Rs '
              '114,750 price before margin'),
          findsOneWidget);
      expect(find.text('Rs 126,225'), findsOneWidget);
      final cost = costOf(quotes.single, _live) as CostInPkr;
      expect(cost.pkr, 112380);
      expect(billConversionNote(cost, _live),
          ' — SAR 1,500 × 74.92 market rate');
    });
  });

  group('the tile\'s figures and the approval', () {
    testWidgets('the cost line with the cushion and the working line',
        (t) async {
      final d = _Desk(request: _request(), quotes: [_quote()], fx: _live);
      await d.pump(t);
      expect(find.text('Rs 126,225'), findsOneWidget);
      expect(
          find.text('cost Rs 112,380 · margin Rs 13,845 (incl. Rs 2,370 rate '
              'cushion)'),
          findsOneWidget);
      expect(
          find.text('SAR 1,500 × 74.92 = Rs 112,380 cost · × 76.50 = Rs '
              '114,750 price before margin'),
          findsOneWidget);
    });

    testWidgets('before the switch: today\'s cost line', (t) async {
      final d = _Desk(request: _request(), quotes: [_quote()], fx: _oldTable);
      await d.pump(t);
      expect(find.text('Rs 122,100'), findsOneWidget);
      expect(find.text('cost Rs 111,000 · margin Rs 11,100'), findsOneWidget);
    });

    testWidgets('a stamp taken before the switch says so', (t) async {
      final d = _Desk(
          request: _request(),
          quotes: [_quote(ratePkr: 111000, fxTable: 'legacy')],
          fx: _live);
      await d.pump(t);
      expect(find.text('Rs 122,100'), findsOneWidget);
      expect(
          find.text('SAR 1,500 = Rs 111,000 cost (converted when the quote '
              'arrived)'),
          findsOneWidget);
    });

    testWidgets('the confirm dialog shows the figure approval writes',
        (t) async {
      final d = _Desk(request: _request(), quotes: [_quote()], fx: _live);
      await d.pump(t);
      await t.tap(find.widgetWithText(FilledButton, 'Approve'));
      await t.pumpAndSettle();
      expect(find.text('Approve this quotation?'), findsOneWidget);
      expect(find.text('Makkah Rooms — Rs 126,225 to the customer'),
          findsOneWidget);
      expect(
          find.text('Supplier cost Rs 112,380 · your margin Rs 13,845 (incl. '
              'Rs 2,370 rate cushion) (house default)'),
          findsOneWidget);
      await t.tap(find.widgetWithText(TextButton, 'Cancel'));
      await t.pumpAndSettle();
    });

    testWidgets('approval waits while the rates load', (t) async {
      final d = _Desk(request: _request(), quotes: [_quote()]);
      await d.pump(t);
      await t.tap(find.widgetWithText(FilledButton, 'Approve'));
      await t.pump();
      expect(
          find.text('Cannot approve yet — the rates are still loading. Try '
              'again.'),
          findsOneWidget);
      expect(find.text('Approve this quotation?'), findsNothing);
    });

    testWidgets('approval refuses a currency with no agency ROE',
        (t) async {
      final d = _Desk(
          request: _request(),
          quotes: [_quote()],
          fx: const FxRates.split(market: {'SAR': 74.92}, roe: {}));
      await d.pump(t);
      await t.tap(find.widgetWithText(FilledButton, 'Approve'));
      await t.pump();
      expect(
          find.text('Cannot approve — there is no agency ROE for SAR. Ask the '
              'owner to set it in Settings › Currencies and rates.'),
          findsOneWidget);
    });

    testWidgets('the rates in force, after the switch and before',
        (t) async {
      final live = _Desk(
          request: _request(),
          quotes: [_quote()],
          fx: _live,
          table: _liveTableDoc());
      await live.pump(t);
      expect(
          find.text('Rates in force (PKR for 1): SAR 74.92 cost · 76.50 '
              'price; USD 280.95 cost · 286.50 price; AED 76.50 cost · '
              '78.00 price.'),
          findsOneWidget);

      final stale = _Desk(
          request: _request(),
          quotes: [_quote()],
          fx: _live,
          table: _liveTableDoc(reviewedDaysAgo: 10));
      await stale.pump(t);
      expect(
          find.text('Rates in force (PKR for 1): SAR 74.92 cost · 76.50 '
              'price; USD 280.95 cost · 286.50 price; AED 76.50 cost · '
              '78.00 price. Review due.',
              findRichText: true),
          findsOneWidget);

      final before = _Desk(
          request: _request(),
          quotes: [_quote()],
          fx: _oldTable,
          old: const FxRates({'SAR': 74, 'USD': 278}));
      await before.pump(t);
      expect(
          find.text("Rates in force (PKR for 1, the desk's old table): SAR 74 "
              '· USD 278 · AED 76 (built-in).'),
          findsOneWidget);
    });
  });

  group('the selected quote across the switch', () {
    // Rule 10%; the request was approved on each at 122,100 (SAR 1,500 at
    // 74). Its tile shows that, and sends it, whatever the rates do.
    final cases = <String, VendorQuote>{
      'approved before the switch':
          _quote(status: 'approved', ratePkr: 111000, fxTable: 'legacy'),
      'auto-sent before the switch': _quote(status: 'approved', ratePkr: 111000),
      'desk-picked from a Gateway supplier':
          _quote(currency: '', currencyPick: 'SAR', status: 'approved'),
      'stamped again by the legacy reader': _quote(
          ratePkr: 112380,
          priceBasePkr: 114750,
          fxTable: 'fxRates',
          fxMarket: 74.92,
          fxRoe: 76.5),
      'reset by "Sync all"': _quote(ratePkr: 0),
    };
    for (final e in cases.entries) {
      testWidgets(e.key, (t) async {
        _catchLaunches();
        for (final fx in [_oldTable, _live, _later]) {
          final d = _Desk(
              request: _request(selected: e.value.id, sellingPkr: 122100),
              quotes: [e.value],
              fx: fx);
          await d.pump(t);
          expect(find.text('Rs 122,100'), findsOneWidget,
              reason: 'the big price, with $fx');
          expect(find.byTooltip('Quotation PDF (customer price only)'),
              findsOneWidget);
          _launched.clear();
          await t.tap(find.byTooltip('WhatsApp this quote to the customer'));
          await t.pump();
          expect(_launched, hasLength(1));
          expect(Uri.decodeComponent(_launched.single),
              contains('Total: PKR 122,100'));
        }
        // "Set final rate" writes the request's sellingPkr; the tile
        // follows it.
        final d = _Desk(
            request: _request(selected: e.value.id, sellingPkr: 125000),
            quotes: [e.value],
            fx: _later);
        await d.pump(t);
        expect(find.text('Rs 125,000'), findsOneWidget);
        _launched.clear();
        await t.tap(find.byTooltip('WhatsApp this quote to the customer'));
        await t.pump();
        expect(Uri.decodeComponent(_launched.single),
            contains('Total: PKR 125,000'));
      });
    }
  });

  group('the margins dialog', () {
    Future<_Repo> open(WidgetTester t,
        {Map<String, dynamic>? table, FxRates old = _oldTable}) async {
      t.view.physicalSize = const Size(1280, 1400);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final repo = _Repo();
      await t.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          marginPolicyProvider.overrideWith((ref) => Stream.value(_policy)),
          vendorsProvider.overrideWith((ref) => Stream.value(const <Vendor>[])),
          rateTableProvider.overrideWith(
              (ref) => Stream.value(RateTable.fromMap(table))),
          legacyDeskRatesProvider.overrideWith((ref) => Stream.value(old)),
          adminRepoProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => showMarginsDialogForTest(context, ref),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await t.pump();
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      return repo;
    }

    testWidgets('titled Margins, the old table read only before the switch',
        (t) async {
      await open(t, old: const FxRates({'SAR': 74, 'USD': 278}));
      expect(find.text('Margins'), findsOneWidget);
      expect(find.text('Margins & currency'), findsNothing);
      expect(find.text('Currency › PKR'), findsNothing);
      expect(find.text('Add currency'), findsNothing);
      expect(find.text('Currency rates'), findsOneWidget);
      expect(
          find.text('The desk still converts with its old table until the '
              'owner saves the first rates in Settings › Currencies and '
              'rates:'),
          findsOneWidget);
      expect(find.text('SAR 74 · USD 278 · AED 76 (built-in)'),
          findsOneWidget);
    });

    testWidgets('after the switch: the rates in force, review due in amber',
        (t) async {
      await open(t, table: _liveTableDoc(reviewedDaysAgo: 10));
      expect(
          find.text('Set in Settings › Currencies and rates by the owner '
              'accounts. Supplier costs use the market rate; customer '
              'prices use the agency ROE.'),
          findsOneWidget);
      expect(find.text('SAR 74.92 cost · 76.50 price · review due',
          findRichText: true), findsOneWidget);
      expect(find.text('AED 76.50 cost · 78.00 price · review due',
          findRichText: true), findsOneWidget);
    });

    testWidgets('a fresh table has no "review due"', (t) async {
      await open(t, table: _liveTableDoc());
      expect(find.text('USD 280.95 cost · 286.50 price', findRichText: true),
          findsOneWidget);
    });

    testWidgets('Save writes the margins only, and says so', (t) async {
      final repo = await open(t);
      await t.tap(find.widgetWithText(FilledButton, 'Save'));
      await t.pumpAndSettle();
      expect(repo.settings.keys, ['margins']);
      expect(find.text('Margins saved.'), findsOneWidget);
    });

    testWidgets('leaving with changes asks in the new words', (t) async {
      await open(t);
      await t.enterText(find.widgetWithText(TextField,
          'Percent added to the supplier cost'), '12');
      await t.tap(find.widgetWithText(TextButton, 'Cancel'));
      await t.pumpAndSettle();
      expect(
          find.text('Margins have been changed but not saved. Close without '
              'saving them?'),
          findsOneWidget);
    });
  });

  group('the supplier dialog', () {
    const existing = Vendor(
      id: 'vA',
      name: 'Makkah Rooms',
      sheetUrl: '',
      tier: 'standard',
      usualCurrency: 'SAR',
    );

    Future<_Repo> open(WidgetTester t, Vendor? vendor) async {
      t.view.physicalSize = const Size(1280, 3000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final repo = _Repo();
      await t.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(_hotels)),
          adminRepoProvider.overrideWithValue(repo),
        ],
        // Opened the way the desk opens it, so a landed save closes a
        // dialog and not the page under it.
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => vendorDialogForTest(existing: vendor)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await t.pump();
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      return repo;
    }

    Future<void> save(WidgetTester t) async {
      final saveButton = find.widgetWithText(FilledButton, 'Save');
      await t.ensureVisible(saveButton);
      await t.tap(saveButton);
      await t.pumpAndSettle();
    }

    testWidgets('the Usual currency control, with its help', (t) async {
      await open(t, existing);
      expect(find.text('Usual currency'), findsOneWidget);
      for (final label in ['Not set', 'PKR', 'SAR', 'USD', 'AED']) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(
          find.text('Used when the supplier leaves the Currency cell empty. '
              'Not set: the desk asks before pricing.'),
          findsOneWidget);
    });

    testWidgets('untouched: an existing supplier\'s save has no key',
        (t) async {
      final repo = await open(t, existing);
      await save(t);
      final (collection, id, data) = repo.docs.single;
      expect(collection, 'vendors');
      expect(id, 'vA');
      expect(data.containsKey('usualCurrency'), isFalse);
    });

    testWidgets('changed: the save carries the value', (t) async {
      final repo = await open(t, existing);
      final aed = find.text('AED').last;
      await t.ensureVisible(aed);
      await t.tap(aed);
      await t.pump();
      await save(t);
      expect(repo.docs.single.$3['usualCurrency'], 'AED');
    });

    testWidgets('a new supplier is written with its usual currency',
        (t) async {
      final repo = await open(t, null);
      await t.enterText(
          find.widgetWithText(TextField, 'Vendor name').first,
          'Madinah Stays');
      await save(t);
      expect(repo.docs.single.$3['usualCurrency'], '');
    });
  });
}
