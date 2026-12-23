// Two statements of one vendor must meet: this month opens where last month
// closed (22 Dec). A bill of 60,000 of last month corrected this month to
// 65,000 printed CLOSING Rs 60,000 and then OPENING Rs 0, because the old
// bill and its reversal were left out before the opening was added up; and
// a reversal whose bill was voided by hand was hidden by its name alone, so
// the paper closed at 65,000 on a ledger of 5,000. The real screen, paper
// and Excel sheet, with the bills and reversals the console itself writes.
//
// The exchange gain or loss follows: a bill taken back is no payment, and a
// loss of last month is not counted again this month.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart' show FxCarry;
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';

import 'support/statement_bench.dart';

final _now = DateTime.now();
DateTime _lastMonth(int day) => DateTime(_now.year, _now.month - 1, day, 10);

/// The first of this month, which is never after today.
DateTime _thisMonth([int hour = 1]) => DateTime(_now.year, _now.month, 1, hour);

const _invoice = InvoiceDoc(
    id: 'i1',
    number: 'MF-INV-261101-0001',
    customerName: 'Sample Agency',
    phone: '',
    dept: 'hotels',
    items: [
      InvoiceItem(title: 'Hotel — ZZ Test Makkah', unitPkr: 90000, details: [
        ItemDetail('Guest name', 'Test Traveller One'),
        ItemDetail('Check-in', '10 Jan 2027'),
        ItemDetail('Check-out', '14 Jan 2027'),
      ]),
    ]);

FinTxn _bill(int n, DateTime on, num pkr, {num sar = 0, double rate = 1}) {
  final b = buildCostBill(
      invoice: _invoice,
      n: n,
      vendorId: 'v1',
      vendorName: 'ZZ Test Desk',
      service: 'hotels',
      amountPkr: pkr,
      by: 'ceo@example.test',
      approved: true,
      now: on,
      note: costLineTag(0, _invoice.items.first.title),
      currency: sar > 0 ? 'SAR' : 'PKR',
      fxAmount: sar,
      fxRate: rate);
  return FinTxn.fromMap(costDocId(b.refNo), b.toMap());
}

FinTxn _back(FinTxn bill, DateTime on) {
  final r = buildCostReversal(bill,
      by: 'ceo@example.test', approved: true, now: on);
  return FinTxn.fromMap(costDocId(r.refNo), r.toMap());
}

FinTxn _with(FinTxn t, Map<String, Object> change) =>
    FinTxn.fromMap(t.id, {...t.toMap(), ...change});

/// What the statement offers to post for the exchange, '' when nothing.
String _offered(WidgetTester t) {
  final button = find.byKey(const ValueKey('statement-fx-post'));
  return button.evaluate().isEmpty
      ? ''
      : t
          .widget<Text>(
              find.descendant(of: button, matching: find.byType(Text)))
          .data!;
}

int _rows(WidgetTester t) => find
    .byWidgetPredicate((w) => '${w.key}'.contains('statement-open-'))
    .evaluate()
    .length;

void main() {
  setUpAll(loadPaper);
  setUp(standInForTheBrowser);
  tearDown(giveTheBrowserBack);

  // Entered on the 15th of last month, corrected this month.
  final old = _bill(1, _lastMonth(15), 60000);
  final back = _back(old, _thisMonth(1));
  final right = _bill(2, _thisMonth(1), 65000);

  testWidgets('a cost corrected in the next month: this month opens where '
      'last month closed, and shows the old bill taken back', (t) async {
    await pumpStatement(t, zzDesk, [old, back, right], invoices: [_invoice]);

    await choosePeriod(t, 'Previous month');
    expect(footer(t, 'OPENING'), 'Rs 0');
    expect(footer(t, 'CLOSING'), 'Rs 60,000');
    expect(_rows(t), 1);
    final before = await paper(t);

    await choosePeriod(t, 'This month');
    expect(footer(t, 'OPENING'), 'Rs 60,000');
    expect(footer(t, 'CLOSING'), 'Rs 65,000');
    expect(_rows(t), 2, reason: 'the reversal and the corrected bill');
    expect(find.byKey(ValueKey('statement-open-${back.refNo}')),
        findsOneWidget);

    // The sheet says what the screen says.
    final rows = await sheet(t);
    String cell(int row, String head) => rows[row][rows.first.indexOf(head)];
    expect(cell(2, 'Voucher'), 'Opening');
    expect(num.parse(cell(2, 'Balance')), 60000);
    expect([rows[3][2], num.parse(cell(3, 'Credit'))], [back.refNo, 60000]);
    expect([rows[4][2], num.parse(cell(4, 'Debit'))], [right.refNo, 65000]);
    expect(num.parse(cell(5, 'Balance')), 65000);

    final after = await paper(t);
    if (before == null || after == null) {
      return markTestSkipped('pdftotext is not installed');
    }
    expect(closingOf(before), 'Rs 60,000');
    expect(figuresOf(after),
        ['Rs 60,000', 'Rs 65,000', 'Rs 60,000', 'Rs 65,000']);
    expect(closingOf(after), 'Rs 65,000');
    // The reference breaks over two lines in its narrow column.
    expect(after, contains('-COST-1-REV'));
  });

  // The entry that takes a bill back offered the customer's invoice as its
  // paper, with what we sell at (Rs 90,000): from the vendor's own ledger.
  for (final row in [back, right]) {
    testWidgets('${row.refNo.endsWith('-REV') ? 'a bill taken back' : 'a bill'}'
        ' opened from the vendor\'s ledger hands over his voucher, never '
        'our selling rate', (t) async {
      await pumpStatement(t, zzDesk, [old, back, right], invoices: [_invoice]);
      await choosePeriod(t, 'This month');
      await t.tap(find.byKey(ValueKey('statement-open-${row.refNo}')));
      await t.pumpAndSettle();
      Finder button(String key) => find.byKey(ValueKey('statement-entry-$key'));
      expect(button('invoice'), findsOneWidget);
      expect(button('preview'), findsNothing);
      expect(
          find.descendant(
              of: button('download'), matching: find.text('Download voucher')),
          findsOneWidget);
      final words = await paperOf(t, 'Download voucher');
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(words, contains('Rs ${row == back ? '60,000' : '65,000'}'));
      expect(words, isNot(contains('90,000')));
    });
  }

  testWidgets('corrected inside the period, or both before it, the pair '
      'stays out and no figure moves', (t) async {
    final inside = [old, _back(old, _lastMonth(20)), _bill(2, _lastMonth(20), 65000)];
    await pumpStatement(t, zzDesk, inside, invoices: [_invoice]);
    for (final (period, opening, rows) in [
      ('All time', 'Rs 0', 1),
      ('Previous month', 'Rs 0', 1),
      ('This month', 'Rs 65,000', 0),
    ]) {
      await choosePeriod(t, period);
      expect(footer(t, 'OPENING'), opening, reason: period);
      expect(footer(t, 'CLOSING'), 'Rs 65,000', reason: period);
      expect(_rows(t), rows, reason: period);
    }
  });

  testWidgets('the old bill voided, edited or still waiting while its '
      'reversal stands: the paper closes as the ledger and its own age '
      'strip do', (t) async {
    for (final (how, first, closing) in [
      ('edited', _with(old, {'amountPkr': 50000}), 55000),
      ('waiting for approval', _with(old, {'approved': false}), 5000),
      ('voided', _with(old, {'voided': true}), 5000),
    ]) {
      final txns = [first, back, right];
      expect(partyBalance(zzDesk, txns), closing, reason: how);
      await pumpStatement(t, zzDesk, txns, invoices: [_invoice]);
      expect(num.parse(footer(t, 'CLOSING').replaceAll(RegExp(r'[^\d]'), '')),
          closing,
          reason: how);
    }
    expect(_rows(t), 2);
    final words = await paper(t);
    if (words == null) return markTestSkipped('pdftotext is not installed');
    expect(closingOf(words), 'Rs 5,000');
    expect(words, contains('90+ days Rs 5,000 Rs 0 Rs 0 Rs 0'));
  });

  test('a reversal is not hidden by its name alone', () {
    expect(isReversedCostPair(back, const {}), isFalse);
    expect(isReversedCostPair(old, const {}), isFalse);
    expect(isReversedCostPair(back, {back.refNo}), isTrue);
    expect(isReversedCostPair(old, {back.refNo}), isTrue);
    expect(isReversedCostPair(right, {back.refNo}), isFalse);
  });

  testWidgets('a bill taken back is no payment: it makes no exchange gain, '
      'and the two months meet in riyals', (t) async {
    // Two bills of last month at two rates; the first is corrected now.
    final a = _bill(1, _lastMonth(15), 75000, sar: 1000, rate: 75);
    await pumpStatement(
        t,
        zzDesk,
        [
          a,
          _bill(2, _lastMonth(16), 77000, sar: 1000, rate: 77),
          _back(a, _thisMonth(1)),
          _bill(3, _thisMonth(1), 82500, sar: 1100, rate: 75),
        ],
        invoices: [_invoice]);
    await choosePeriod(t, 'This month');
    expect(footer(t, 'OPENING'), 'Rs 152,000');
    expect(footer(t, 'CLOSING'), 'Rs 159,500');
    expect(footer(t, 'CLOSING IN SAR'), 'SAR 2,100');
    expect(footer(t, 'EXCHANGE GAIN'), 'Rs 0');
    expect(find.byKey(const ValueKey('statement-fx-post')), findsNothing);
    // The same two months in riyals meet as well.
    await choosePrint(t, 'SAR as recorded');
    final now = await paper(t);
    await choosePeriod(t, 'Previous month');
    final last = await paper(t);
    if (now == null || last == null) {
      return markTestSkipped('pdftotext is not installed');
    }
    expect(closingOf(last), 'SAR 2,000');
    expect(figuresOf(now),
        ['SAR 2,000', 'SAR 1,100', 'SAR 1,000', 'SAR 2,100']);
  });

  testWidgets('the exchange loss of a bill paid last month is not counted '
      'again when the bill is corrected', (t) async {
    final a = _bill(1, _lastMonth(15), 75000, sar: 1000, rate: 75);
    await pumpStatement(
        t,
        zzDesk,
        [
          a,
          zzPay('P1', _lastMonth(20), 76000, sar: 1000, rate: 76),
          _back(a, _thisMonth(1)),
          _bill(2, _thisMonth(1), 82500, sar: 1100, rate: 75),
        ],
        invoices: [_invoice]);
    await choosePeriod(t, 'Previous month');
    expect(footer(t, 'EXCHANGE LOSS'), 'Rs 1,000');
    final closed = footer(t, 'CLOSING');
    await choosePeriod(t, 'This month');
    expect(footer(t, 'OPENING'), closed);
    expect(footer(t, 'EXCHANGE GAIN'), 'Rs 0');
    expect(find.byKey(const ValueKey('statement-fx-post')), findsNothing);
    await choosePeriod(t, 'All time');
    expect(footer(t, 'EXCHANGE LOSS'), 'Rs 1,000');
  });

  testWidgets('a riyal bill corrected a month later: the exchange differences '
      'offered month by month add up to the one of all time', (t) async {
    // Two months ago a wrong bill and a right one, partly paid; last month
    // the wrong one corrected; this month the rest paid. No riyal is open
    // and Rs 2,000 are left: that is what Accounts has to post.
    DateTime twoAgo(int day) =>
        DateTime(_now.year, _now.month - 2, day, 10);
    final wrong = _bill(1, twoAgo(2), 75000, sar: 1000, rate: 75);
    await pumpStatement(
        t,
        zzDesk,
        [
          wrong,
          _bill(2, twoAgo(3), 231000, sar: 3000, rate: 77),
          zzPay('P1', twoAgo(20), 152000, sar: 2000, rate: 76),
          _back(wrong, _lastMonth(3)),
          _bill(3, _lastMonth(3), 75000, sar: 1000, rate: 75),
          zzPay('P2', _thisMonth(2), 152000, sar: 2000, rate: 76),
        ],
        invoices: [_invoice],
        width: 1900);
    expect(footer(t, 'CLOSING'), 'Rs 2,000');
    expect(footer(t, 'CLOSING IN SAR'), 'SAR 0');
    expect(_offered(t), 'Post exchange gain of Rs 2,000');
    await chooseDates(t, DateTime(_now.year, _now.month - 2),
        DateTime(_now.year, _now.month - 1, 0));
    expect(_offered(t), 'Post exchange gain of Rs 1,000');
    await choosePeriod(t, 'Previous month');
    expect(_offered(t), '');
    await choosePeriod(t, 'This month');
    expect(_offered(t), 'Post exchange gain of Rs 1,000');
  });

  testWidgets('corrected inside the period, after a payment: the difference '
      'that falls on the pair left out is offered with the rest', (t) async {
    final wrong = _bill(1, _lastMonth(2), 75000, sar: 1000, rate: 75);
    await pumpStatement(
        t,
        zzDesk,
        [
          wrong,
          _bill(2, _lastMonth(3), 77000, sar: 1000, rate: 77),
          zzPay('P1', _lastMonth(10), 76000, sar: 1000, rate: 76),
          _back(wrong, _lastMonth(12)),
        ],
        invoices: [_invoice]);
    for (final period in ['All time', 'Previous month']) {
      await choosePeriod(t, period);
      expect(_rows(t), 2, reason: period);
      expect(footer(t, 'CLOSING'), 'Rs 1,000', reason: period);
      expect(footer(t, 'CLOSING IN SAR'), 'SAR 0', reason: period);
      expect(_offered(t), 'Post exchange gain of Rs 1,000', reason: period);
    }
    await choosePeriod(t, 'This month');
    expect(footer(t, 'OPENING'), 'Rs 1,000');
    expect(_offered(t), '');
  });

  test('a bill taken back leaves the open riyals at its own value', () {
    // Two bills at two rates, the first taken back: the second is paid
    // at its own rate, no difference.
    var c = FxCarry();
    c.apply(1000, 75000);
    c.apply(1000, 77000);
    expect(c.takeBack(-1000, 75000), isNull);
    expect(c.apply(-1000, 77000), 0);
    // Paid before it was taken back: the payment waits for the new bill
    // at the value the loss was worked at.
    c = FxCarry();
    c.apply(1000, 75000);
    expect(c.apply(-1000, 76000), -1000);
    expect(c.takeBack(-1000, 75000), isNull);
    expect(c.apply(1100, 82500), 0);
    expect(c.apply(-100, 7500), 0);
    // Nothing open after it: what the average of the two bills hid is
    // the second bill's own gain.
    c = FxCarry();
    c.apply(1000, 75000);
    c.apply(1000, 77000);
    expect(c.apply(-1000, 76000), 0);
    expect(c.takeBack(-1000, 75000), 1000);
    expect(c.apply(500, 38000), isNull);
    expect(c.apply(-500, 38000), 0);
  });
}
