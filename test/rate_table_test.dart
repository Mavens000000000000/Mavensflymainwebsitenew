// The rate table's rules (multi-currency step 1): the numbers counted in
// ten-thousandths, the suggested agency ROE, the 7-day review state, the
// switch, how a table edited by hand is read, every refusal of a save,
// the history entry (a new cushion alone is a change), the activity
// lines of a save, the weekly bell item, and the decision half of the
// owner's save in the transaction.
//
// tool/rules/fxrates.fixtures.json holds the cases the Dart and the
// JavaScript share (its `tableRead` rows are the ones the server's reader
// must give too); tool/rules/fxwrites.test.mjs writes the documents of
// its `saves` and `reminder` under the rules. Every date here is a UTC
// instant, so the results are the same in any time zone (run it with
// TZ=UTC and TZ=Asia/Karachi).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/rate_table_repo.dart';

final Map<String, dynamic> _fixtures =
    jsonDecode(File('tool/rules/fxrates.fixtures.json').readAsStringSync())
        as Map<String, dynamic>;

List<Map<String, dynamic>> _section(String name) =>
    (_fixtures[name] as List).cast<Map<String, dynamic>>();

double _d(Object? v) => (v as num).toDouble();

RateEdit _editOf(Map<String, dynamic> e) => RateEdit(
      first: e['first'] as bool,
      openedVersion: e['openedVersion'] as int,
      reason: e['reason'] as String,
      note: e['note'] as String,
      lines: [
        for (final l in (e['lines'] as List).cast<Map<String, dynamic>>())
          RateEditLine(
            code: l['code'] as String,
            market: l['market'] as String,
            agency: l['agency'] as String,
            cushion: l['cushion'] as String,
          ),
      ],
    );

RateEditLine _line(String code, String market, String agency,
        [String cushion = '1.50']) =>
    RateEditLine(code: code, market: market, agency: agency, cushion: cushion);

RateEdit _edit(List<RateEditLine> lines,
        {required int opened,
        bool first = false,
        String reason = 'Weekly review',
        String note = ''}) =>
    RateEdit(
        lines: lines,
        reason: reason,
        note: note,
        openedVersion: opened,
        first: first);

const _owner = 'owner@example.test';

RateEditOutcome _apply(RateTable current, RateEdit edit, String nowIso) =>
    applyRateEdit(current, edit,
        by: _owner, byName: 'CEO', now: DateTime.parse(nowIso));

/// The first save's table, live, version 1.
RateTable _live() => RateTable.fromMap(
    _section('saves').first['table'] as Map<String, dynamic>);

RateEditApplied _applied(RateEditOutcome o) {
  expect(o, isA<RateEditApplied>(),
      reason: o is RateEditRefused ? o.message : '');
  return o as RateEditApplied;
}

String _refusal(RateEditOutcome o) {
  expect(o, isA<RateEditRefused>());
  return (o as RateEditRefused).message;
}

const _staleForm = 'Someone saved the rates while you were typing. Nothing '
    'was saved. Close this and open Change rates again to see the new '
    'numbers.';

void main() {
  group('the shared fixture file', () {
    test('is present and every section is populated', () {
      for (final name in [
        'suggestedRoe',
        'stale',
        'nextWeeklyReview',
        'switch',
        'tableRead',
        'saves',
        'conversion',
      ]) {
        expect(_section(name), isNotEmpty, reason: name);
      }
      expect(_fixtures['reminder'], isA<Map<String, dynamic>>());
    });

    test('every tableRead case is a live table with its rows, and each '
        'reading has a case', () {
      final readings = <String>{};
      for (final c in _section('tableRead')) {
        final name = c['name'];
        expect(c.keys.toSet(), {'name', 'reading', 'doc', 'rows'},
            reason: '$name');
        readings.add(c['reading'] as String);
        final doc = c['doc'] as Map<String, dynamic>;
        expect(doc['firstRatesAt'], isA<String>(), reason: '$name');
        expect(doc['firstRatesAt'], isNotEmpty, reason: '$name');
        final rows = (c['rows'] as Map).cast<String, dynamic>();
        // The codes of the table, in its order SAR, USD, AED.
        expect(rows.keys.toList(),
            [for (final code in kRateCurrencies) if (rows.containsKey(code)) code],
            reason: '$name');
        for (final row in rows.values.cast<Map<String, dynamic>>()) {
          expect(row.keys.toSet(), {'market', 'agency'}, reason: '$name');
          for (final v in row.values) {
            // A number above 0 with at most 4 decimals.
            expect(v, isA<num>(), reason: '$name');
            final rate = _d(v);
            expect(rate > 0 && unitsToRate(rateToUnits(rate)) == rate, isTrue,
                reason: '$name $v');
          }
        }
      }
      // Design 10.2: the three readings and a clean table.
      expect(readings, {'clean', 'text', 'zeroOrBelow', 'moreThan4Decimals'});
    });

    test('every conversion case names its inputs and its expected answer',
        () {
      const keys = {
        'name', 'native', 'cell', 'pick', 'usual', 'market', 'roe', 'table',
        'stamps', 'code', 'source', 'cost', 'base', 'unknown',
      };
      for (final c in _section('conversion')) {
        final name = c['name'];
        expect(c.keys.toSet(), keys, reason: '$name');
        expect(c['native'], isA<int>(), reason: '$name');
        for (final k in ['cell', 'pick', 'usual', 'code', 'source']) {
          expect(c[k], isA<String>(), reason: '$name $k');
        }
        expect(c['table'], isIn(['legacy', 'fxRates']), reason: '$name');
        expect(c['source'], isIn(['sheet', 'desk', 'supplier', '']),
            reason: '$name');
        expect(c['unknown'], isIn(['', 'notQuoted', 'noCurrency', 'noFxRate']),
            reason: '$name');
        expect(c['code'], (c['code'] as String).trim().toUpperCase(),
            reason: '$name');
        for (final k in ['market', 'roe']) {
          for (final v in (c[k] as Map).values) {
            expect(v, isA<num>(), reason: '$name $k');
          }
        }
        // A figure is null exactly when the cost is unknown.
        final known = c['unknown'] == '';
        expect(c['cost'] is int, known, reason: '$name cost');
        expect(c['base'] is int, known, reason: '$name base');
        if (c['table'] == 'legacy') {
          // One table for both jobs before the switch.
          expect(c['roe'], c['market'], reason: '$name');
        }
      }
    });

    test('an unstamped foreign case converts at the table the switch picks',
        () {
      for (final c in _section('conversion')) {
        if ((c['stamps'] as Map).isNotEmpty || c['unknown'] != '') continue;
        final code = c['code'] as String;
        final native = c['native'] as int;
        if (code == 'PKR') {
          expect([c['cost'], c['base']], [native, native], reason: c['name']);
          continue;
        }
        final market = _d((c['market'] as Map)[code]);
        final priceTable = c['table'] == 'fxRates' ? c['roe'] : c['market'];
        final roe = _d((priceTable as Map)[code]);
        expect(c['cost'], (native * market).round(), reason: c['name']);
        expect(c['base'], (native * roe).round(), reason: c['name']);
      }
    });
  });

  group('parseRateUnits (rates as typed, in ten-thousandths)', () {
    test('the cases of the design', () {
      expect(parseRateUnits('76.5'), 765000);
      expect(parseRateUnits('76.50'), 765000);
      expect(parseRateUnits('74.9235'), 749235);
      expect(parseRateUnits('1,234.5'), 12345000);
      expect(parseRateUnits(' 280 '), 2800000);
      expect(parseRateUnits('74.92351'), isNull);
      expect(parseRateUnits('0'), isNull);
      expect(parseRateUnits('-1'), isNull);
      expect(parseRateUnits(''), isNull);
      expect(parseRateUnits('abc'), isNull);
    });

    test('text that is not a plain number is refused', () {
      for (final raw in ['1e2', '+76', '76.5.1', '.', ' ', '0.0000', 'Rs 76']) {
        expect(parseRateUnits(raw), isNull, reason: raw);
      }
    });

    test('a point without a whole part, or without decimals, is a number', () {
      expect(parseRateUnits('.5'), 5000);
      expect(parseRateUnits('76.'), 760000);
      expect(parseRateUnits('0.0001'), 1);
    });

    test('a rate too long to count exactly on the web is refused', () {
      expect(parseRateUnits('99999999999.9999'), 999999999999999);
      expect(parseRateUnits('999999999999'), isNull);
    });
  });

  group('rateToUnits and unitsToRate', () {
    test('round to the nearest ten-thousandth', () {
      expect(rateToUnits(76.5), 765000);
      expect(rateToUnits(74.92), 749200);
      expect(rateToUnits(74.9235), 749235);
      expect(unitsToRate(749235), 74.9235);
      expect(unitsToRate(rateToUnits(280.95)), 280.95);
    });

    test('a value that is not finite is 0 units, not an exception', () {
      expect(rateToUnits(double.nan), 0);
      expect(rateToUnits(double.infinity), 0);
      expect(rateToUnits(double.negativeInfinity), 0);
    });
  });

  group('formatRate and formatRateShort', () {
    test('formatRate: 2 to 4 decimals, no grouping', () {
      expect(formatRate(76.5), '76.50');
      expect(formatRate(280), '280.00');
      expect(formatRate(77), '77.00');
      expect(formatRate(74.9235), '74.9235');
      expect(formatRate(74.925), '74.925');
      expect(formatRate(0.5), '0.50');
      expect(formatRate(1234.5), '1234.50');
      expect(formatRate(-1.5), '-1.50');
    });

    test('formatRateShort: the documents\' own text, else as typed', () {
      expect(formatRateShort(77), '77');
      expect(formatRateShort(80), '80');
      expect(formatRateShort(76.5), '76.50');
      expect(formatRateShort(280), '280');
      expect(formatRateShort(74.9235), '74.9235');
      expect(formatRateShort(74.925), '74.925');
    });

    test('formatRateShort equals toStringAsFixed for every rate with at most '
        '2 decimals', () {
      for (var cents = 1; cents <= 150000; cents += 7) {
        final v = cents / 100;
        expect(formatRateShort(v),
            v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2),
            reason: '$v');
      }
      for (final v in [76.5, 77.0, 74.92, 280.95, 286.5, 0.01, 0.1, 1000.0]) {
        expect(formatRateShort(v),
            v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2),
            reason: '$v');
      }
    });

    test('an old ROE stored with more than 4 decimals prints rounded to 4, '
        'the same in both', () {
      expect(formatRate(76.123456), '76.1235');
      expect(formatRateShort(76.123456), '76.1235');
      expect(formatRate(280.12344), '280.1234');
      expect(formatRateShort(280.12344), '280.1234');
    });
  });

  group('formatCushion (rupees to 2 decimals)', () {
    test('the cushions of decision 3 and typed ones', () {
      expect(formatCushion(1.5), '1.50');
      expect(formatCushion(5.5), '5.50');
      expect(formatCushion(2), '2.00');
      expect(formatCushion(0), '0.00');
      expect(formatCushion(0.05), '0.05');
      expect(formatCushion(1234.5), '1234.50');
    });

    test('a stored cushion with more decimals prints to the nearest paisa',
        () {
      expect(formatCushion(1.555), '1.56');
      expect(formatCushion(1.554), '1.55');
      expect(formatCushion(1.5049), '1.50');
      expect(formatCushion(-1.5), '-1.50');
    });
  });

  group('suggestedRoe (decision 3: market + cushion, up to the next Rs 0.50)',
      () {
    for (final c in _section('suggestedRoe')) {
      test('${c['market']} + ${c['cushion']} › ${c['roe']}', () {
        final roe = suggestedRoe(_d(c['market']), _d(c['cushion']));
        expect(roe, _d(c['roe']));
        expect(rateToUnits(roe) % kRoeStepUnits, 0);
      });
    }

    test('the design\'s worked example prints as the screen shows it', () {
      expect(formatRate(suggestedRoe(74.92, 1.5)), '76.50');
      expect(formatRate(suggestedRoe(280.95, 5.5)), '286.50');
    });
  });

  group('isRateStale (decision 2: review due after 7 days)', () {
    for (final c in _section('stale')) {
      test(c['name'] as String, () {
        final reviewed = c['reviewedAt'] == null
            ? null
            : DateTime.parse(c['reviewedAt'] as String);
        final now = DateTime.parse(c['now'] as String);
        expect(isRateStale(reviewed, now), c['stale']);
        // The same instants read as local time give the same answer.
        expect(isRateStale(reviewed?.toLocal(), now.toLocal()), c['stale']);
      });
    }
  });

  group('nextWeeklyReview (Monday 00:00 Pakistan time)', () {
    for (final c in _section('nextWeeklyReview')) {
      test(c['name'] as String, () {
        final last = DateTime.parse(c['lastReview'] as String);
        final next = nextWeeklyReview(last);
        expect(next.isUtc, isTrue);
        expect(next, DateTime.parse(c['next'] as String));
        expect(nextWeeklyReview(last.toLocal()), next);
        expect(pkDayMonth(next), isNotEmpty);
      });
    }

    test('the review tile reads "14 Dec" for a review on Mon 7 Dec', () {
      expect(pkDayMonth(nextWeeklyReview(DateTime.utc(2026, 12, 7, 5, 5))),
          '14 Dec');
    });
  });

  group('Pakistan dates on the screens', () {
    final monday = DateTime.utc(2026, 12, 7, 5, 5); // 10:05 in Lahore
    test('each format', () {
      expect(pkDay(monday), 'Mon 7 Dec');
      expect(pkDayTime(monday), 'Mon 7 Dec 2026 · 10:05');
      expect(pkLongDate(DateTime.utc(2026, 12, 8, 4)),
          'Tuesday, 8 December 2026');
      expect(pkDayMonth(DateTime.utc(2026, 12, 13, 19)), '14 Dec');
      expect(pkDayTimeShort(monday), 'Mon 7 Dec, 10:05');
    });

    test('hours and minutes have two digits', () {
      expect(pkDayTime(DateTime.utc(2026, 12, 7, 4, 5)),
          'Mon 7 Dec 2026 · 09:05');
    });

    test('an evening in UTC is the next morning in Lahore', () {
      final t = DateTime.utc(2026, 12, 7, 20, 30);
      expect(pkDay(t), 'Tue 8 Dec');
      expect(pkDayTimeShort(t), 'Tue 8 Dec, 01:30');
    });

    test('a local DateTime gives the same text as its UTC instant', () {
      expect(pkDayTime(monday.toLocal()), pkDayTime(monday));
      expect(pkLongDate(monday.toLocal()), pkLongDate(monday));
    });
  });

  group('RateTable.fromMap and toMap', () {
    test('the stored shape round-trips exactly', () {
      for (final s in _section('saves')) {
        final map = s['table'] as Map<String, dynamic>;
        expect(RateTable.fromMap(map).toMap(), map, reason: s['name']);
      }
    });

    test('no document, an empty one, or junk: never throws, not live', () {
      for (final m in <Map<String, dynamic>?>[
        null,
        {},
        {
          'market': 'x',
          'agency': [1, 2],
          'reviewed': 5,
          'version': 'v',
          'firstRatesAt': 3,
          'cushion': {1: 2},
        },
      ]) {
        final t = RateTable.fromMap(m);
        expect(t.isLive, isFalse);
        expect(t.version, 0);
        expect(t.rows, isEmpty);
        expect(t.marketFor('SAR'), isNull);
      }
      expect(RateTable.empty.isLive, isFalse);
    });

    test('a bad currency is absent, the others stay', () {
      final t = RateTable.fromMap({
        'firstRatesAt': '2026-12-07T05:05:00.000Z',
        'version': 3,
        'market': {
          'SAR': '74.92', // a number written as text
          'USD': 280.95,
          'AED': 76.5,
          'GBP': 350, // not a table currency
        },
        'agency': {'SAR': 76.5, 'USD': 0, 'AED': 78, 'GBP': 360},
      });
      expect(t.isLive, isTrue);
      expect(t.rows.keys, ['AED']);
      expect(t.agencyFor('AED'), 78);
    });

    test('negative, not-a-number, infinite and huge rates are absent', () {
      final t = RateTable.fromMap({
        'market': {'SAR': -1, 'USD': double.nan, 'AED': 76.5},
        'agency': {'SAR': 76.5, 'USD': 286.5, 'AED': double.infinity},
      });
      expect(t.rows, isEmpty);
      final huge = RateTable.fromMap({
        'market': {'SAR': 1e300, 'USD': 99999999999.9999},
        'agency': {'SAR': 1e300, 'USD': 99999999999.9999},
      });
      expect(huge.rows.keys, ['USD']);
    });

    test('a stored rate with more than 4 decimals is read to 4', () {
      final t = RateTable.fromMap({
        'market': {'SAR': 74.923456},
        'agency': {'SAR': 76.5},
      });
      expect(t.marketFor('SAR'), 74.9235);
    });

    group('a table edited by hand gives exactly the fixture\'s rows '
        '(tableRead, design 10.2)', () {
      for (final c in _section('tableRead')) {
        test('${c['reading']}: ${c['name']}', () {
          final t = RateTable.fromMap(c['doc'] as Map<String, dynamic>);
          final rows = (c['rows'] as Map).cast<String, dynamic>();
          expect(t.isLive, isTrue);
          expect(t.rows.keys.toList(), rows.keys.toList());
          expect({
            for (final r in t.rows.values)
              r.code: {'market': r.market, 'agency': r.agency},
          }, rows);
          // A currency left out is "no rate yet": no hidden rate.
          for (final code in kRateCurrencies) {
            final row = rows[code] as Map<String, dynamic>?;
            expect(t.marketFor(code),
                row == null ? isNull : _d(row['market']),
                reason: code);
            expect(t.agencyFor(code),
                row == null ? isNull : _d(row['agency']),
                reason: code);
          }
        });
      }
    });

    test('a missing or negative cushion reads as the default one', () {
      final t = RateTable.fromMap({
        'market': {'SAR': 74.92, 'USD': 280.95},
        'agency': {'SAR': 76.5, 'USD': 286.5},
        'cushion': {'USD': -2},
      });
      expect(t.rows['SAR']!.cushion, 1.5);
      expect(t.rows['USD']!.cushion, 5.5);
    });

    test('a version that is not a whole number reads as 0, a whole double '
        'as its value', () {
      expect(RateTable.fromMap({'version': 'two'}).version, 0);
      expect(RateTable.fromMap({'version': 2.0}).version, 2);
      expect(RateTable.fromMap({'version': double.infinity}).version, 0);
    });

    test('missing stamps read as none', () {
      final t = RateTable.fromMap({
        'market': {'SAR': 74.92},
        'agency': {'SAR': 76.5},
        'marketSet': {'SAR': 'junk'},
      });
      final row = t.rows['SAR']!;
      expect(row.marketSet.when, isNull);
      expect(row.agencySet.at, '');
      expect(row.reviewed.when, isNull);
    });

    test('marketFor and agencyFor: any case, PKR is 1, unknown is null', () {
      final t = _live();
      expect(t.marketFor('sar'), 74.92);
      expect(t.agencyFor(' usd '), 286.5);
      expect(t.marketFor('PKR'), 1);
      expect(t.agencyFor('PKR'), 1);
      expect(t.marketFor('GBP'), isNull);
      expect(RateTable.empty.agencyFor('SAR'), isNull);
    });
  });

  group('the gap between the two numbers', () {
    test('in rupees and as a share of the market rate', () {
      final t = _live();
      String gap(String c) => 'Rs ${formatRate(t.rows[c]!.gap)}';
      String share(String c) =>
          '${t.rows[c]!.gapPercent.toStringAsFixed(1)}%';
      expect([gap('SAR'), share('SAR')], ['Rs 1.58', '2.1%']);
      expect([gap('USD'), share('USD')], ['Rs 5.55', '2.0%']);
      expect([gap('AED'), share('AED')], ['Rs 1.50', '2.0%']);
      expect(t.rows['SAR']!.gapUnits, 15800);
      expect(t.rows['SAR']!.gapPercent, 2.1);
    });
  });

  group('the switch (firstRatesAt is a non-empty string)', () {
    for (final c in _section('switch')) {
      test(c['name'] as String, () {
        final doc = c['doc'] as Map<String, dynamic>?;
        expect(RateTable.fromMap(doc).isLive, c['table'] == 'fxRates');
      });
    }

    test('the first save turns it on and later saves keep the moment', () {
      final saves = _section('saves');
      var table = RateTable.empty;
      for (final s in saves) {
        table = _applied(_apply(table, _editOf(s['edit'] as Map<String, dynamic>),
                s['now'] as String))
            .next;
        expect(table.isLive, isTrue);
        expect(table.firstRatesAt, saves.first['now']);
      }
    });
  });

  group('applyRateEdit: the saves of the fixture', () {
    test('produce exactly the stored table and history entry', () {
      var table = RateTable.empty;
      for (final s in _section('saves')) {
        final o = _applied(applyRateEdit(
            table, _editOf(s['edit'] as Map<String, dynamic>),
            by: s['by'] as String,
            byName: s['byName'] as String,
            now: DateTime.parse(s['now'] as String)));
        expect(o.next.toMap(), s['table'], reason: s['name']);
        expect(o.entry.toMap(), s['entry'], reason: s['name']);
        table = o.next;
      }
    });
  });

  group('applyRateEdit: what a save changes', () {
    const now = '2026-12-14T05:05:00.000Z';

    test('the first save: version 1, firstRatesAt, every stamp, kind first',
        () {
      final o = _applied(_apply(
          RateTable.empty,
          _edit([
            _line('SAR', '74.92', '76.50'),
            _line('USD', '280.95', '286.50', '5.50'),
            _line('AED', '76.50', '78.00'),
          ], opened: 0, first: true, reason: 'First rates'),
          '2026-12-07T05:05:00.000Z'));
      expect(o.next.version, 1);
      expect(o.next.firstRatesAt, '2026-12-07T05:05:00.000Z');
      expect(o.next.isLive, isTrue);
      for (final c in kRateCurrencies) {
        final row = o.next.rows[c]!;
        for (final s in [row.marketSet, row.agencySet, row.reviewed]) {
          expect(s.toMap(), {
            'at': '2026-12-07T05:05:00.000Z',
            'by': _owner,
            'byName': 'CEO',
          });
        }
      }
      expect(o.entry.kind, 'first');
      expect(o.entry.id, 'r0001');
      expect(o.entry.changes.map((c) => c.code), kRateCurrencies);
      expect(o.entry.changes.every((c) => c.marketFrom == null), isTrue);
      expect(o.entry.changes.every((c) => c.agencyFrom == null), isTrue);
    });

    test('a change of the SAR market rate only', () {
      final before = _live();
      final o = _applied(
          _apply(before, _edit([_line('SAR', '75.10', '76.50')], opened: 1), now));
      final sar = o.next.rows['SAR']!;
      final old = before.rows['SAR']!;
      expect(sar.market, 75.1);
      expect(sar.marketSet.at, now);
      expect(sar.agencySet.toMap(), old.agencySet.toMap());
      expect(sar.reviewed.at, now);
      for (final c in ['USD', 'AED']) {
        expect(o.next.rows[c]!.reviewed.at, before.rows[c]!.reviewed.at);
      }
      expect(o.next.version, before.version + 1);
      expect(o.entry.kind, 'change');
      final change = o.entry.changes.single;
      expect([change.marketFrom, change.marketTo], [74.92, 75.1]);
      expect([change.agencyFrom, change.agencyTo], [76.5, 76.5]);
      expect([change.cushionFrom, change.cushion], [1.5, 1.5]);
      expect(o.entry.cushionOnlyCodes, isEmpty);
      expect(o.entry.isCushionOnly, isFalse);
    });

    test('a save that changes no number and no cushion is a review and '
        'replaces only the review stamp', () {
      final before = _live();
      // "1.5" is the stored 1.50 written another way.
      final o = _applied(_apply(
          before, _edit([_line('SAR', '74.92', '76.5', '1.5')], opened: 1), now));
      final sar = o.next.rows['SAR']!;
      final old = before.rows['SAR']!;
      expect(o.entry.kind, 'review');
      expect([sar.market, sar.agency, sar.cushion],
          [old.market, old.agency, old.cushion]);
      expect(sar.marketSet.toMap(), old.marketSet.toMap());
      expect(sar.agencySet.toMap(), old.agencySet.toMap());
      expect(sar.reviewed.at, now);
      final change = o.entry.changes.single;
      expect([change.marketFrom, change.agencyFrom], [74.92, 76.5]);
      expect([change.cushionFrom, change.cushion], [1.5, 1.5]);
      expect(o.entry.cushionOnlyCodes, isEmpty);
      expect(o.next.version, 2);
    });

    test('a new cushion alone is a change, not a review (design 10.2): the '
        'cushion before and after, both rates and their stamps kept', () {
      final before = _live();
      final o = _applied(_apply(before,
          _edit([_line('SAR', '74.92', '76.50', '2.00')], opened: 1), now));
      final sar = o.next.rows['SAR']!;
      final old = before.rows['SAR']!;
      expect(o.entry.kind, 'change');
      expect(o.next.version, 2);
      expect([sar.market, sar.agency, sar.cushion], [74.92, 76.5, 2.0]);
      expect(sar.marketSet.toMap(), old.marketSet.toMap());
      expect(sar.agencySet.toMap(), old.agencySet.toMap());
      expect(sar.reviewed.at, now);
      expect(o.entry.changes.single.toMap(), {
        'code': 'SAR',
        'marketFrom': 74.92,
        'marketTo': 74.92,
        'agencyFrom': 76.5,
        'agencyTo': 76.5,
        'cushionFrom': 1.5,
        'cushion': 2.0,
      });
      // What the rates screen needs for its snack: only cushions changed,
      // and whose.
      expect(o.entry.isCushionOnly, isTrue);
      expect(o.entry.cushionOnlyCodes, ['SAR']);
      // The other currencies are untouched.
      for (final c in ['USD', 'AED']) {
        expect(o.next.rows[c]!.cushion, before.rows[c]!.cushion);
        expect(o.next.rows[c]!.reviewed.at, before.rows[c]!.reviewed.at);
      }
    });

    test('cushions of two currencies in one save, beside a currency that '
        'changed nothing: SAR and AED, in the order SAR, USD, AED', () {
      final o = _applied(_apply(
          _live(),
          _edit([
            _line('AED', '76.50', '78.00', '2.50'),
            _line('USD', '280.95', '286.50', '5.50'),
            _line('SAR', '74.92', '76.50', '2.00'),
          ], opened: 1),
          now));
      expect(o.entry.kind, 'change');
      expect(o.entry.changes.map((c) => c.code), kRateCurrencies);
      expect(o.entry.changes.map((c) => c.cushionMoved), [true, false, true]);
      expect(o.entry.cushionOnlyCodes, ['SAR', 'AED']);
      expect(o.next.toMap()['cushion'], {'SAR': 2.0, 'USD': 5.5, 'AED': 2.5});
    });

    test('a new cushion beside a new rate is a change, not a cushion-only '
        'save', () {
      final sameCurrency = _applied(_apply(_live(),
          _edit([_line('SAR', '75.10', '76.50', '2.00')], opened: 1), now));
      expect(sameCurrency.entry.kind, 'change');
      expect(sameCurrency.entry.changes.single.cushionMoved, isTrue);
      expect(sameCurrency.entry.cushionOnlyCodes, isEmpty);
      expect(sameCurrency.entry.isCushionOnly, isFalse);

      final otherCurrency = _applied(_apply(
          _live(),
          _edit([
            _line('SAR', '74.92', '76.50', '2.00'),
            _line('USD', '280.95', '287.00', '5.50'),
          ], opened: 1),
          now));
      expect(otherCurrency.entry.kind, 'change');
      expect(otherCurrency.entry.cushionOnlyCodes, isEmpty);
    });

    test('the first save is never cushion-only: there was no cushion before '
        'it', () {
      final first = _section('saves').first;
      final o = _applied(_apply(RateTable.empty,
          _editOf(first['edit'] as Map<String, dynamic>), first['now'] as String));
      expect(o.entry.changes.map((c) => c.cushionFrom), [null, null, null]);
      expect(o.entry.changes.any((c) => c.cushionMoved), isFalse);
      expect(o.entry.cushionOnlyCodes, isEmpty);
    });

    test('rates are kept as typed, to 4 decimals', () {
      final o = _applied(_apply(
          _live(), _edit([_line('USD', '280.9235', '1,286.5')], opened: 1), now));
      expect(o.next.marketFor('USD'), 280.9235);
      expect(o.next.agencyFor('USD'), 1286.5);
      expect(formatRate(o.next.marketFor('USD')!), '280.9235');
    });

    test('codes in any case; a code outside the table is ignored; the first '
        'line of a code wins', () {
      final o = _applied(_apply(
          _live(),
          _edit([
            _line(' sar ', '75.00', '76.50'),
            _line('SAR', '80.00', '81.00'),
            _line('GBP', '350', '360'),
          ], opened: 1),
          now));
      expect(o.next.marketFor('SAR'), 75);
      expect(o.next.rows.keys, kRateCurrencies);
      expect(o.entry.changes.map((c) => c.code), ['SAR']);
    });

    test('the reason and the note are trimmed and kept to their sizes', () {
      final o = _applied(_apply(
          _live(),
          _edit([_line('SAR', '74.92', '76.50')],
              opened: 1,
              reason: '  ${'r' * 90}  ',
              note: ' ${'n' * 250} '),
          now));
      expect(o.entry.reason, 'r' * 80);
      expect(o.entry.note, 'n' * 200);
      final short = _applied(_apply(
          _live(),
          _edit([_line('SAR', '74.92', '76.50')],
              opened: 1, reason: ' Weekly review ', note: ' Bank sheet. '),
          now));
      expect([short.entry.reason, short.entry.note],
          ['Weekly review', 'Bank sheet.']);
    });

    test('the moment is stored in UTC, to the millisecond', () {
      final local = DateTime.utc(2026, 12, 14, 5, 5, 0, 123, 456).toLocal();
      final o = _applied(applyRateEdit(
          _live(), _edit([_line('SAR', '74.92', '76.50')], opened: 1),
          by: _owner, byName: 'CEO', now: local));
      expect(o.entry.at, '2026-12-14T05:05:00.123Z');
      expect(o.next.updatedAt, o.entry.at);
    });

    test('the entry id is r and the version, at least 4 digits', () {
      final t = RateTable.fromMap({
        ...(_section('saves').first['table'] as Map<String, dynamic>),
        'version': 12344,
      });
      final o = _applied(
          _apply(t, _edit([_line('SAR', '74.92', '76.50')], opened: 12344), now));
      expect([o.entry.id, o.entry.version, o.next.version],
          ['r12345', 12345, 12345]);
    });
  });

  group('applyRateEdit: every refusal, with its sentence', () {
    const now = '2026-12-14T05:05:00.000Z';
    List<RateEditLine> all({String sar = '74.92'}) => [
          _line('SAR', sar, '76.50'),
          _line('USD', '280.95', '286.50', '5.50'),
          _line('AED', '76.50', '78.00'),
        ];

    test('1. the table moved since the form was opened', () {
      expect(
          _refusal(_apply(
              _live(), _edit([_line('SAR', '75', '76.5')], opened: 0), now)),
          _staleForm);
    });

    test('2. a first save on a live table, or a change before the first rates',
        () {
      expect(
          _refusal(_apply(_live(), _edit(all(), opened: 1, first: true), now)),
          _staleForm);
      expect(
          _refusal(_apply(RateTable.empty,
              _edit([_line('SAR', '74.92', '76.50')], opened: 0), now)),
          _staleForm);
    });

    test('3. a first save without both numbers for SAR, USD and AED', () {
      const sentence = 'Type both numbers for SAR, USD and AED. The first '
          'save sets all three.';
      final noAed = all()..removeLast();
      expect(
          _refusal(_apply(RateTable.empty,
              _edit(noAed, opened: 0, first: true), now)),
          sentence);
      final blankAgency = [
        ...noAed,
        _line('AED', '76.50', '  '),
      ];
      expect(
          _refusal(_apply(RateTable.empty,
              _edit(blankAgency, opened: 0, first: true), now)),
          sentence);
      expect(
          _refusal(_apply(RateTable.empty,
              _edit(all(sar: ''), opened: 0, first: true), now)),
          sentence);
    });

    test('4. a market rate that is not a number above 0 with up to 4 '
        'decimals', () {
      for (final bad in ['abc', '0', '-74.92', '74.92351']) {
        expect(
            _refusal(_apply(
                _live(), _edit([_line('SAR', bad, '76.50')], opened: 1), now)),
            'Type the SAR market rate as a number above 0, with up to 4 '
            'decimals, for example 74.92.',
            reason: bad);
      }
      expect(
          _refusal(_apply(_live(),
              _edit([_line('USD', '0', '286.50', '5.50')], opened: 1), now)),
          'Type the USD market rate as a number above 0, with up to 4 '
          'decimals, for example 280.95.');
    });

    test('5. an agency ROE that is not a number above 0 with up to 4 '
        'decimals', () {
      expect(
          _refusal(_apply(_live(),
              _edit([_line('SAR', '74.92', '76.50001')], opened: 1), now)),
          'Type the SAR agency ROE as a number above 0, with up to 4 '
          'decimals, for example 76.50.');
    });

    test('4, 5 and 6 for SAR, USD and AED: each currency gives its own '
        'figures as the example, the sentences otherwise as for SAR '
        '(design 10.2)', () {
      // The rates in force; one of the three is replaced by text.
      const typed = {
        'SAR': ['74.92', '76.50', '1.50'],
        'USD': ['280.95', '286.50', '5.50'],
        'AED': ['76.50', '78.00', '1.50'],
      };
      List<String> refusals(String code) => [
            for (var bad = 0; bad < 3; bad++)
              _refusal(_apply(
                  _live(),
                  _edit([
                    _line(
                      code,
                      bad == 0 ? 'abc' : typed[code]![0],
                      bad == 1 ? 'abc' : typed[code]![1],
                      bad == 2 ? 'abc' : typed[code]![2],
                    ),
                  ], opened: 1),
                  now)),
          ];
      expect(refusals('SAR'), [
        'Type the SAR market rate as a number above 0, with up to 4 '
            'decimals, for example 74.92.',
        'Type the SAR agency ROE as a number above 0, with up to 4 '
            'decimals, for example 76.50.',
        'Type the SAR cushion in rupees, for example 1.50.',
      ]);
      expect(refusals('USD'), [
        'Type the USD market rate as a number above 0, with up to 4 '
            'decimals, for example 280.95.',
        'Type the USD agency ROE as a number above 0, with up to 4 '
            'decimals, for example 286.50.',
        'Type the USD cushion in rupees, for example 5.50.',
      ]);
      expect(refusals('AED'), [
        'Type the AED market rate as a number above 0, with up to 4 '
            'decimals, for example 76.50.',
        'Type the AED agency ROE as a number above 0, with up to 4 '
            'decimals, for example 78.00.',
        'Type the AED cushion in rupees, for example 1.50.',
      ]);
      // The same on the first save, where all three are typed.
      expect(
          _refusal(_apply(
              RateTable.empty,
              _edit([
                _line('SAR', '74.92', '76.50'),
                _line('USD', '280.95', '286.50', '5.50'),
                _line('AED', '76.50', '78.00', '1.505'),
              ], opened: 0, first: true, reason: 'First rates'),
              now)),
          'Type the AED cushion in rupees, for example 1.50.');
      expect(
          _refusal(_apply(
              RateTable.empty,
              _edit([
                _line('SAR', '74.92', '76.50'),
                _line('USD', '280.95', '-286.50', '5.50'),
                _line('AED', '76.50', '78.00'),
              ], opened: 0, first: true, reason: 'First rates'),
              now)),
          'Type the USD agency ROE as a number above 0, with up to 4 '
          'decimals, for example 286.50.');
    });

    test('6. a cushion that is not 0 or more with at most 2 decimals', () {
      for (final bad in ['-1', '1.505', '', 'abc']) {
        expect(
            _refusal(_apply(_live(),
                _edit([_line('SAR', '74.92', '76.50', bad)], opened: 1), now)),
            'Type the SAR cushion in rupees, for example 1.50.',
            reason: bad);
      }
      expect(
          _apply(_live(), _edit([_line('SAR', '74.92', '76.50', '0')], opened: 1),
              now),
          isA<RateEditApplied>());
    });

    test('7. an agency ROE below the market rate', () {
      expect(
          _refusal(_apply(
              _live(), _edit([_line('SAR', '76.20', '75')], opened: 1), now)),
          'The SAR agency ROE (75.00) cannot be below the market rate '
          '(76.20).');
      // Equal is not below.
      expect(
          _apply(_live(), _edit([_line('SAR', '76.5', '76.50')], opened: 1),
              now),
          isA<RateEditApplied>());
    });

    test('8. no reason', () {
      for (final reason in ['', '   ']) {
        expect(
            _refusal(_apply(
                _live(),
                _edit([_line('SAR', '74.92', '76.50')],
                    opened: 1, reason: reason),
                now)),
            'Type a reason, for example Weekly review.');
      }
    });

    test('are checked in the design\'s order', () {
      // 1 before everything.
      expect(
          _refusal(_apply(_live(),
              _edit([_line('SAR', 'x', 'y', 'z')], opened: 0, reason: ''), now)),
          _staleForm);
      // 4 before 8.
      expect(
          _refusal(_apply(_live(),
              _edit([_line('SAR', 'x', '76.50')], opened: 1, reason: ''), now)),
          startsWith('Type the SAR market rate'));
      // Every market rate before any agency ROE.
      expect(
          _refusal(_apply(
              _live(),
              _edit([
                _line('SAR', '74.92', 'bad'),
                _line('USD', 'bad', '286.50', '5.50'),
              ], opened: 1),
              now)),
          startsWith('Type the USD market rate'));
      // 6 before 7, 7 before 8.
      expect(
          _refusal(_apply(_live(),
              _edit([_line('SAR', '80', '76.50', 'bad')], opened: 1), now)),
          startsWith('Type the SAR cushion'));
      expect(
          _refusal(_apply(_live(),
              _edit([_line('SAR', '80', '76.50')], opened: 1, reason: ''), now)),
          startsWith('The SAR agency ROE (76.50) cannot be below'));
    });

    test('never throw, whatever was typed', () {
      final edits = [
        _edit(const [], opened: 1),
        _edit([_line('', '', '', '')], opened: 1),
        _edit([_line('SAR', '9' * 40, '9' * 41, '9' * 30)], opened: 1),
        _edit([_line('AED', '١٢', '٧٨', '١')], opened: 1),
      ];
      for (final e in edits) {
        expect(() => _apply(_live(), e, now), returnsNormally);
      }
    });
  });

  group('rateReminderFor (the weekly bell item)', () {
    final reminder = _fixtures['reminder'] as Map<String, dynamic>;
    final table = RateTable.fromMap(reminder['table'] as Map<String, dynamic>);
    final now = DateTime.parse(reminder['now'] as String);

    test('the design\'s case: id, title, body, audience, priority', () {
      final r = rateReminderFor(table, now)!;
      expect(r.id, reminder['id']);
      expect(r.data, reminder['data']);
      expect(r.data.containsKey('readBy'), isFalse);
      expect(r.data.containsKey('refPath'), isFalse);
    });

    test('an hour later, and in local time, the identical item', () {
      final a = rateReminderFor(table, now)!;
      final b = rateReminderFor(table, now.add(const Duration(hours: 1)))!;
      final c = rateReminderFor(table, now.toLocal())!;
      expect([b.id, c.id], [a.id, a.id]);
      expect(b.data, a.data);
      expect(c.data, a.data);
    });

    test('nothing before the first rates, nothing while every currency was '
        'reviewed within 7 days', () {
      final notLive = RateTable.fromMap({
        ...(reminder['table'] as Map<String, dynamic>),
        'firstRatesAt': '',
      });
      expect(rateReminderFor(notLive, now), isNull);
      final fresh = _live(); // every currency reviewed Mon 7 Dec 10:05
      expect(rateReminderFor(fresh, DateTime.utc(2026, 12, 14, 5, 5)),
          isNull);
      expect(rateReminderFor(fresh, DateTime.utc(2026, 12, 14, 5, 6)),
          isNotNull);
    });

    test('a currency that became due after Monday stamps that moment', () {
      // Reviewed Mon 7 Dec 10:05; due from Mon 14 Dec 10:05, which is
      // after Mon 14 Dec 00:00.
      final r = rateReminderFor(_live(), DateTime.utc(2026, 12, 14, 6))!;
      expect(r.id, 'fxReview_20261214_SAR-USD-AED');
      expect(r.data['at'], '2026-12-14T05:05:00.000Z');
      expect(r.data['body'],
          'Last reviewed: SAR Mon 7 Dec, USD Mon 7 Dec, AED Mon 7 Dec. Open '
          'Settings › Currencies and rates.');
    });

    test('Sunday night in Lahore still belongs to the week before', () {
      final r =
          rateReminderFor(table, DateTime.utc(2026, 12, 13, 18, 59))!;
      expect(r.id, 'fxReview_20261207_SAR-USD');
      // Due from Mon 7 Dec 10:05 (30 Nov + 7 days), later than that
      // week's Monday 00:00.
      expect(r.data['at'], '2026-12-07T05:05:00.000Z');
    });

    test('a currency missing from a live table is due, with no date', () {
      final noAed = RateTable.fromMap({
        ...(reminder['table'] as Map<String, dynamic>),
        'agency': {'SAR': 76.5, 'USD': 286.5},
      });
      final r = rateReminderFor(noAed, now)!;
      expect(r.id, 'fxReview_20261214_SAR-USD-AED');
      expect(r.data['body'],
          'Last reviewed: SAR Mon 30 Nov, USD Mon 30 Nov, AED —. Open '
          'Settings › Currencies and rates.');
    });
  });

  group('planRateSave (the decision inside the save transaction)', () {
    final first = _section('saves').first;
    final second = _section('saves')[1];
    final edit = _editOf(second['edit'] as Map<String, dynamic>);
    Map<String, dynamic> logWith(int n) => {
          'schema': 1,
          'count': n,
          'entries': List.generate(n, (i) => {'id': 'r$i'}),
        };

    test('the version check runs on the table as read in the transaction',
        () {
      final moved = RateTable.fromMap(first['table'] as Map<String, dynamic>);
      final newer = _applied(_apply(moved,
              _edit([_line('SAR', '76.00', '77.00')], opened: 1),
              '2026-12-10T05:05:00.000Z'))
          .next
          .toMap();
      final plan = planRateSave(
          table: newer,
          log: logWith(2),
          edit: edit,
          by: _owner,
          byName: 'CEO',
          now: DateTime.parse(second['now'] as String));
      expect(_refusal(plan.outcome), _staleForm);
    });

    test('a save from the table as stored: the fixture\'s second save', () {
      final plan = planRateSave(
          table: first['table'] as Map<String, dynamic>,
          log: logWith(1),
          edit: edit,
          by: second['by'] as String,
          byName: second['byName'] as String,
          now: DateTime.parse(second['now'] as String));
      final o = _applied(plan.outcome);
      expect(o.next.toMap(), second['table']);
      expect(o.entry.toMap(), second['entry']);
      expect(plan.count, second['count']);
    });

    test('the first save, with no history document yet', () {
      final plan = planRateSave(
          table: null,
          log: null,
          edit: _editOf(first['edit'] as Map<String, dynamic>),
          by: _owner,
          byName: 'CEO',
          now: DateTime.parse(first['now'] as String));
      expect(_applied(plan.outcome).entry.kind, 'first');
      expect(plan.count, 1);
    });

    test('a save that changes only a cushion, from the table as stored: a '
        'change carrying the cushion before it (design 10.2)', () {
      final plan = planRateSave(
          table: first['table'] as Map<String, dynamic>,
          log: logWith(1),
          edit: _edit([_line('USD', '280.95', '286.50', '6.00')], opened: 1),
          by: _owner,
          byName: 'CEO',
          now: DateTime.parse(second['now'] as String));
      final o = _applied(plan.outcome);
      expect(o.entry.kind, 'change');
      expect(o.entry.id, 'r0002');
      expect(o.entry.changes.single.toMap(), {
        'code': 'USD',
        'marketFrom': 280.95,
        'marketTo': 280.95,
        'agencyFrom': 286.5,
        'agencyTo': 286.5,
        'cushionFrom': 5.5,
        'cushion': 6.0,
      });
      expect(o.entry.cushionOnlyCodes, ['USD']);
      expect(o.next.toMap()['cushion'], {'SAR': 1.5, 'USD': 6.0, 'AED': 1.5});
      // Both rates of USD keep the stamps of the first save.
      final stored = first['table'] as Map<String, dynamic>;
      expect(o.next.toMap()['marketSet'], stored['marketSet']);
      expect(o.next.toMap()['agencySet'], stored['agencySet']);
      expect(plan.count, 2);
      expect(rateActivityLines(o.entry), [
        (
          summary: 'USD cushion 5.50 › 6.00',
          field: 'settings/fxRates.cushion.USD',
          from: '5.50',
          to: '6.00',
        ),
      ]);
    });

    test('refused when the history holds 2,500 entries', () {
      PlanOutcome planWith(Map<String, dynamic> log) => planRateSave(
          table: first['table'] as Map<String, dynamic>,
          log: log,
          edit: edit,
          by: _owner,
          byName: 'CEO',
          now: DateTime.parse(second['now'] as String));
      final last = planWith(logWith(kRateHistoryCap - 1));
      expect(last.outcome, isA<RateEditApplied>());
      expect(last.count, kRateHistoryCap);
      expect(
          _refusal(planWith(logWith(kRateHistoryCap)).outcome),
          'The rate history is full. Ask for it to be moved to a new page '
          'before saving.');
      // A history whose list is unreadable is counted from its count.
      expect(
          _refusal(planWith({'count': kRateHistoryCap, 'entries': 'x'}).outcome),
          startsWith('The rate history is full.'));
    });
  });

  group('rateActivityLines (one activity line per changed number)', () {
    const now = '2026-12-14T05:05:00.000Z';
    RateLogEntry entryOf(List<RateEditLine> lines) =>
        _applied(_apply(_live(), _edit(lines, opened: 1), now)).entry;

    test('a save that changes only the cushion writes that one line '
        '(design 10.2)', () {
      expect(rateActivityLines(entryOf([_line('SAR', '74.92', '76.50', '2.00')])),
          [
            (
              summary: 'SAR cushion 1.50 › 2.00',
              field: 'settings/fxRates.cushion.SAR',
              from: '1.50',
              to: '2.00',
            ),
          ]);
    });

    test('the fixture\'s change of the SAR market rate: one line', () {
      final second = _section('saves')[1];
      final entry =
          RateLogEntry.fromMap(second['entry'] as Map<String, dynamic>);
      expect(rateActivityLines(entry), [
        (
          summary: 'SAR market rate 74.92 › 75.10',
          field: 'settings/fxRates.market.SAR',
          from: '74.92',
          to: '75.10',
        ),
      ]);
    });

    test('a rate and the cushion of one currency: the rate\'s line, then '
        'the cushion\'s', () {
      expect(
          rateActivityLines(entryOf([_line('SAR', '74.92', '77.00', '2.00')])),
          [
            (
              summary: 'SAR agency ROE 76.50 › 77.00',
              field: 'settings/fxRates.agency.SAR',
              from: '76.50',
              to: '77.00',
            ),
            (
              summary: 'SAR cushion 1.50 › 2.00',
              field: 'settings/fxRates.cushion.SAR',
              from: '1.50',
              to: '2.00',
            ),
          ]);
    });

    test('a review writes none', () {
      expect(rateActivityLines(entryOf([_line('SAR', '74.92', '76.50')])),
          isEmpty);
    });

    test('the first save: both first rates of each currency, no cushion '
        'line', () {
      final first = _section('saves').first;
      final entry =
          RateLogEntry.fromMap(first['entry'] as Map<String, dynamic>);
      expect(rateActivityLines(entry).map((l) => l.summary), [
        'SAR market rate 74.92 (first rate)',
        'SAR agency ROE 76.50 (first rate)',
        'USD market rate 280.95 (first rate)',
        'USD agency ROE 286.50 (first rate)',
        'AED market rate 76.50 (first rate)',
        'AED agency ROE 78.00 (first rate)',
      ]);
      final sar = rateActivityLines(entry).first;
      expect([sar.field, sar.from, sar.to],
          ['settings/fxRates.market.SAR', null, '74.92']);
    });
  });

  group('RateLogEntry', () {
    test('cushionFrom is read as stored; a save in which only cushions '
        'changed names them in the order SAR, USD, AED', () {
      Map<String, Object?> change(String code, Object? from, Object? to) => {
            'code': code,
            'marketFrom': 74.92,
            'marketTo': 74.92,
            'agencyFrom': 76.5,
            'agencyTo': 76.5,
            'cushionFrom': from,
            'cushion': to,
          };
      final e = RateLogEntry.fromMap({
        'kind': 'change',
        'changes': [
          change('AED', 1.5, 2.5),
          change('USD', 'x', 6),
          change('SAR', 1.5, 2),
        ],
      });
      expect(e.changes.map((c) => c.cushionFrom), [1.5, null, 1.5]);
      expect(e.changes.map((c) => c.cushionMoved), [true, false, true]);
      expect(e.cushionOnlyCodes, ['SAR', 'AED']);
      expect(e.isCushionOnly, isTrue);

      // An entry that also moved a rate is not cushion-only.
      final withRate = RateLogEntry.fromMap({
        'kind': 'change',
        'changes': [
          change('SAR', 1.5, 2),
          {...change('USD', 5.5, 5.5), 'marketTo': 281},
        ],
      });
      expect(withRate.cushionOnlyCodes, isEmpty);
      expect(withRate.isCushionOnly, isFalse);

      // An entry stored without cushionFrom reads no cushion change.
      final noFrom = RateLogEntry.fromMap({
        'kind': 'review',
        'changes': [
          {...change('SAR', null, 2)}..remove('cushionFrom'),
        ],
      });
      expect(noFrom.changes.single.cushionFrom, isNull);
      expect(noFrom.cushionOnlyCodes, isEmpty);
    });

    test('the fixture entries round-trip', () {
      for (final s in _section('saves')) {
        final map = s['entry'] as Map<String, dynamic>;
        expect(RateLogEntry.fromMap(map).toMap(), map, reason: s['name']);
      }
    });

    test('a change that cannot be read is skipped; junk never throws', () {
      final e = RateLogEntry.fromMap({
        'id': 'r0007',
        'version': 7.0,
        'kind': 'change',
        'changes': [
          'junk',
          {'marketTo': 75, 'agencyTo': 76.5},
          {'code': 'SAR', 'marketTo': -1, 'agencyTo': 76.5},
          {'code': 'usd', 'marketTo': 280.95, 'agencyTo': 286.5, 'cushion': 'x'},
        ],
      });
      expect(e.version, 7);
      expect(e.changes.map((c) => c.code), ['USD']);
      expect(e.changes.single.marketFrom, isNull);
      expect(e.changes.single.cushion, 0);
      expect(e.changes.single.cushionFrom, isNull);
      expect(() => RateLogEntry.fromMap({'changes': 5, 'at': 3}),
          returnsNormally);
    });
  });

  group('value classes', () {
    test('RateEdit compares by value', () {
      RateEdit make(String sar) => _edit([_line('SAR', sar, '76.50')],
          opened: 3, reason: 'Weekly review', note: 'n');
      expect(make('74.92'), make('74.92'));
      expect(make('74.92').hashCode, make('74.92').hashCode);
      expect(make('74.92') == make('74.93'), isFalse);
    });

    test('RateStamp.when is the UTC instant, or null', () {
      expect(RateStamp.none.when, isNull);
      expect(const RateStamp(at: 'not a date').when, isNull);
      final w = const RateStamp(at: '2026-12-07T05:05:00.000Z').when!;
      expect([w.isUtc, w], [true, DateTime.utc(2026, 12, 7, 5, 5)]);
    });

    test('the constants of the decisions', () {
      expect(kRateCurrencies, ['SAR', 'USD', 'AED']);
      expect(kDefaultCushion, {'SAR': 1.5, 'USD': 5.5, 'AED': 1.5});
      expect(kRateReviewDays, 7);
      expect([kRateUnit, kRoeStepUnits, kRateHistoryCap], [10000, 5000, 2500]);
      expect([kRateTablePath, kRateLogPath, kLegacyDeskRatesPath],
          ['settings/fxRates', 'settings/fxRatesLog', 'settings/currencyRates']);
      expect(kPkOffset, const Duration(hours: 5));
    });
  });
}

typedef PlanOutcome = ({RateEditOutcome outcome, int count});
