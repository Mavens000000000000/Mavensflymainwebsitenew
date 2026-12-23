// "Print in" on a statement (22 Dec). A vendor billed SAR 620 and paid SAR
// 400 and the rest in rupees was printed "CLOSING SAR 220 payable" on an
// account that is settled; and an agent or customer billed in rupees could
// no longer have a statement in riyals at all. The choice is back for every
// party, converted at the rate typed beside it; "SAR as recorded" is offered
// only while the whole account up to the end of the period is in riyals.
// The real screen, its real buttons, and the papers they hand over.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/vendor_payables.dart';
import 'package:mavensfly/features/admin/admin_journal.dart';

import 'support/statement_bench.dart';

final _now = DateTime.now();

/// A day of this month that is never after today, and one of last month.
DateTime _thisMonth([int hour = 1]) => DateTime(_now.year, _now.month, 1, hour);
DateTime _lastMonth(int day) => DateTime(_now.year, _now.month - 1, day, 10);

final _why = find.byKey(const ValueKey('statement-print-why'));
final _rate = find.byKey(const ValueKey('statement-print-rate'));
String _said(WidgetTester t) => t.widget<Text>(_why).data ?? '';

const _agent = Party(id: 'a1', name: 'Sample Agency', type: 'agent');

void main() {
  setUpAll(loadPaper);
  setUp(standInForTheBrowser);
  tearDown(giveTheBrowserBack);

  group('"SAR as recorded" is not offered while anything is left out of it',
      () {
    testWidgets('a rupee payment inside the period', (t) async {
      await pumpStatement(t, zzDesk, [
        zzBill('BILL-1', _thisMonth(1), 47740, sar: 620),
        zzPay('PAY-1', _thisMonth(2), 30800, sar: 400),
        zzPay('PAY-2', _thisMonth(3), 16940),
      ]);
      expect(footer(t, 'CLOSING'), 'Rs 0');
      expect(printChoices(t), ['PKR', 'SAR', 'GBP', 'USD', 'AED']);
      expect(_said(t), startsWith('SAR as recorded is not offered: 1 entry '));
      expect(_said(t), contains('Rs 16,940'));
      // Riyals can still be had: every rupee figure at one rate, so the
      // paper closes as the books do.
      await choosePrint(t, 'SAR');
      expect(t.widget<TextField>(_rate).controller!.text, '77');
      final words = await paper(t);
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(figuresOf(words), ['SAR 0', 'SAR 620', 'SAR 620', 'SAR 0']);
      expect(closingOf(words), 'SAR 0');
      expect(
          words,
          contains('All amounts are shown in SAR, converted from Pakistani '
              'rupees at Rs 77 per SAR 1.'));
    });

    testWidgets('a rupee payment before the period', (t) async {
      await pumpStatement(t, zzDesk, [
        zzBill('BILL-1', _lastMonth(5), 47740, sar: 620),
        zzPay('PAY-1', _lastMonth(6), 30800, sar: 400),
        zzPay('PAY-2', _lastMonth(7), 16940),
        zzBill('BILL-2', _thisMonth(), 7700, sar: 100),
      ]);
      await choosePeriod(t, 'This month');
      expect(footer(t, 'OPENING'), 'Rs 0');
      expect(footer(t, 'CLOSING'), 'Rs 7,700');
      expect(printChoices(t), ['PKR', 'SAR', 'GBP', 'USD', 'AED']);
      expect(_said(t), startsWith('SAR as recorded is not offered: 1 entry '));
      await choosePrint(t, 'SAR');
      final words = await paper(t);
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(figuresOf(words), ['SAR 0', 'SAR 100', 'SAR 0', 'SAR 100']);
      expect(closingOf(words), 'SAR 100');
    });

    testWidgets('a rupee opening balance', (t) async {
      const desk = Party(
          id: 'v1', name: 'ZZ Test Desk', type: 'vendor', openingPkr: 100000);
      await pumpStatement(
          t, desk, [zzBill('BILL-1', _thisMonth(), 47740, sar: 620)]);
      expect(footer(t, 'CLOSING'), 'Rs 147,740');
      expect(printChoices(t), ['PKR', 'SAR', 'GBP', 'USD', 'AED']);
      expect(
          _said(t),
          'SAR as recorded is not offered: the opening balance is in rupees '
          '(Rs 100,000).');
      final words = await paper(t);
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(closingOf(words), 'Rs 147,740');
    });

    testWidgets('a rupee bill of another service, not on show', (t) async {
      await pumpStatement(t, zzDesk, [
        zzBill('BILL-1', _thisMonth(1), 47740, sar: 620),
        zzBill('BILL-2', _thisMonth(2), 9000, dept: 'transport'),
      ]);
      await t.tap(find.byKey(const ValueKey('statement-service')));
      await t.pumpAndSettle();
      await t.tap(find.text('Hotel').last);
      await t.pumpAndSettle();
      expect(footer(t, 'CLOSING'), 'Rs 47,740');
      expect(printChoices(t), isNot(contains('SAR as recorded')));
      expect(_said(t), contains('Rs 9,000'));
    });

    testWidgets('chosen for one period, it does not stay on for another',
        (t) async {
      await pumpStatement(t, zzDesk, [
        zzBill('BILL-1', _lastMonth(5), 47740, sar: 620),
        zzPay('PAY-2', _thisMonth(), 16940),
      ]);
      await choosePeriod(t, 'Previous month');
      expect(printChoices(t),
          ['PKR', 'SAR as recorded', 'SAR', 'GBP', 'USD', 'AED']);
      expect(_why, findsNothing);
      await choosePrint(t, 'SAR as recorded');
      expect(printChoice(t), 'SAR as recorded');
      await choosePeriod(t, 'All time');
      expect(printChoice(t), 'PKR');
      expect(_rate, findsNothing);
      final words = await paper(t);
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(closingOf(words), 'Rs 30,800');
    });
  });

  test('the paper itself never closes on a part of the account', () async {
    final lines = [
      StatementLine(date: _thisMonth(1), voucherLabel: 'Vendor Bill',
          ref: 'BILL-1', details: 'Rooms', debit: 47740, credit: 0,
          balance: 47740, fx: 620, fxBalance: 620, fxRate: 77),
      StatementLine(date: _thisMonth(2), voucherLabel: 'Vendor Payment',
          ref: 'PAY-1', details: 'Paid', debit: 0, credit: 47740,
          balance: 0, fxBalance: 620),
    ];
    final words = pdfWords(await buildPartyStatementPdfBytes(
        party: zzDesk,
        from: _thisMonth(),
        to: _now,
        scopeLabel: 'All services',
        opening: 0,
        lines: lines,
        aging: const [0, 0, 0, 0],
        docSettings: const {},
        fx: FxStatement('SAR', 0, lines),
        printCurrency: 'SAR'));
    if (words == null) return markTestSkipped('pdftotext is not installed');
    expect(closingOf(words), 'Rs 0');
  });

  testWidgets('a whole account in riyals: PKR first, then as recorded, with '
      'no rupee and no rate on the paper', (t) async {
    final bill = zzBill('BILL-1', _lastMonth(5), 47740, sar: 620);
    final due = vendorPayables([bill], 'v1').single;
    await pumpStatement(t, zzDesk, [
      bill,
      // As "Pay a vendor" writes it, at another rate: the exchange
      // difference it posts is rupees by nature and leaves nothing out.
      ...buildVendorPayment(
          group: 'MF-VPV-1',
          vendorId: 'v1',
          vendorName: 'ZZ Test Desk',
          shares: [(bill: due, amount: 400)],
          cashAccountId: kBankId,
          date: _thisMonth(),
          method: 'Bank Transfer',
          by: 'ceo@example.test',
          approved: true,
          payRate: 78),
    ]);
    expect(printChoice(t), 'PKR');
    expect(printChoices(t),
        ['PKR', 'SAR as recorded', 'SAR', 'GBP', 'USD', 'AED']);
    expect(_why, findsNothing);
    var words = await paper(t);
    if (words == null) return markTestSkipped('pdftotext is not installed');
    expect(closingOf(words), 'Rs 16,940');

    await choosePrint(t, 'SAR as recorded');
    expect(_rate, findsNothing, reason: 'nothing is converted');
    words = (await paper(t))!;
    expect(figuresOf(words), ['SAR 0', 'SAR 620', 'SAR 400', 'SAR 220']);
    expect(closingOf(words), 'SAR 220');
    expect(
        words,
        contains('All amounts are in SAR, exactly as recorded on each '
            'entry.'));
    expect(
        words,
        contains('Payment to ZZ Test Desk against BILL-1 · SAR 400 · SAR 220 '
            'still outstanding.'));
    expect(words, isNot(contains('converted')));
    expect(words, isNot(matches(RegExp(r'\b(PKR|Rs|ROE)\b'))));
    expect(words, isNot(contains('78')));
  });

  testWidgets('a cost corrected from rupees to riyals inside the period '
      'leaves the account whole', (t) async {
    const ref = 'MF-INV-261201-0001-COST-1';
    final wrong = zzBill(ref, _thisMonth(1), 620);
    await pumpStatement(t, zzDesk, [
      wrong,
      buildCostReversal(wrong,
          by: 'ceo@example.test', approved: true, now: _thisMonth(2)),
      zzBill('MF-INV-261201-0001-COST-2', _thisMonth(2), 47740, sar: 620),
    ]);
    expect(footer(t, 'CLOSING'), 'Rs 47,740');
    expect(printChoices(t), contains('SAR as recorded'));
    expect(_why, findsNothing);
  });

  group('every party has the choice, with its rate', () {
    final sale = FinTxn(
        id: 's1',
        voucher: VoucherType.sale,
        date: _thisMonth(),
        debitAccountId: kAccountsReceivableId,
        creditAccountId: 'sales_umrah',
        amountPkr: 1500000,
        partyId: 'a1',
        dept: 'umrah',
        refNo: 'MF-INV-261201-0009',
        description: 'Invoice MF-INV-261201-0009 — Sample Agency');

    testWidgets('an agent billed in rupees, printed in riyals', (t) async {
      await pumpStatement(t, _agent, [sale], fx: const BenchFx(sar: '75'));
      expect(printChoice(t), 'PKR');
      expect(printChoices(t), ['PKR', 'SAR', 'GBP', 'USD', 'AED']);
      expect(_why, findsNothing, reason: 'nothing was recorded in riyals');
      expect(_rate, findsNothing);
      await choosePrint(t, 'SAR');
      final box = t.widget<TextField>(_rate);
      expect(box.decoration!.labelText, 'ROE (PKR per 1 SAR)');
      expect(box.controller!.text, '75', reason: 'the daily rate');
      final words = await paper(t);
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(closingOf(words), 'SAR 20,000');
      expect(words, contains('0–30 days'), reason: 'the age strip stays');
      expect(
          words,
          contains('All amounts are shown in SAR, converted from Pakistani '
              'rupees at Rs 75 per SAR 1.'));
      expect(words, isNot(contains('1,500,000')));
    });

    testWidgets('no daily rate: the box asks for one, and until it has one '
        'the paper stays in rupees', (t) async {
      await pumpStatement(t, _agent, [sale]);
      await choosePrint(t, 'GBP');
      expect(find.text('Enter the rate'), findsOneWidget);
      var words = await paper(t);
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(closingOf(words), 'Rs 1,500,000');
      await t.enterText(_rate, '375.5');
      await t.pumpAndSettle();
      expect(find.text('Enter the rate'), findsNothing);
      words = (await paper(t))!;
      expect(closingOf(words), 'GBP 3,994.67');
      expect(words, contains('at Rs 375.5 per GBP 1.'));
    });

    for (final width in [390.0, 820.0]) {
      testWidgets('the choice, its rate and its reason fit at W $width',
          (t) async {
        await pumpStatement(
            t,
            zzDesk,
            [
              zzBill('BILL-1', _thisMonth(1), 47740, sar: 620),
              zzPay('PAY-2', _thisMonth(2), 16940),
            ],
            width: width);
        await choosePrint(t, 'SAR');
        expect(_rate, findsOneWidget);
        expect(_why, findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  });

  group('the words of an entry on a paper in riyals: no rupee, no rate, '
      'nothing left dangling', () {
    String strip(String s) => stripRupeeFigures(s);

    test('the working of a cost, as "Costs and vendors" writes it', () {
      expect(
          strip('Cost: SAR 310 per person × 2 persons = SAR 620 at 77 = '
              'PKR 47,740'),
          'Cost: SAR 310 per person × 2 persons = SAR 620');
      expect(strip('Total cost for the stay: SAR 1,240 at 77.5 = PKR 96,100'),
          'Total cost for the stay: SAR 1,240');
      // The three lines a cost bill has on a statement, whole.
      const inv = InvoiceDoc(
          id: 'i1',
          number: 'MF-INV-261201-0001',
          customerName: 'Sample Agency',
          phone: '',
          dept: 'visas',
          items: [
            InvoiceItem(title: 'Umrah Visa', qty: 2, unitPkr: 40000, details: [
              ItemDetail('Passenger name', 'Test Traveller One'),
            ]),
          ]);
      final bill = buildCostBill(
          invoice: inv,
          n: 1,
          vendorId: 'v1',
          vendorName: 'ZZ Test Desk',
          service: 'visas',
          amountPkr: 47740,
          by: 'ceo@example.test',
          approved: true,
          now: _thisMonth(),
          currency: 'SAR',
          fxAmount: 620,
          fxRate: 77);
      final lines = costStatementDetails(bill, const [inv]);
      expect(lines.last, contains('PKR 47,740'));
      expect(strip(lines.join('\n')).split('\n').last, 'Cost: SAR 620');
      expect(strip(lines.join('\n')).split('\n').take(2), lines.take(2));
    });

    test('a payment, as "Pay a vendor" and the receipt form write it', () {
      final bill = zzBill('BILL-1', _lastMonth(5), 47740, sar: 620);
      final paid = buildVendorPayment(
          group: 'MF-VPV-1',
          vendorId: 'v1',
          vendorName: 'ZZ Test Desk',
          shares: [
            (bill: vendorPayables([bill], 'v1').single, amount: 620),
          ],
          cashAccountId: kBankId,
          date: _thisMonth(),
          method: 'Bank Transfer',
          by: 'ceo@example.test',
          approved: true,
          payRate: 78.25,
          reference: 'FT-001');
      expect(
          strip(paid.first.description),
          'Payment to ZZ Test Desk against BILL-1 · SAR 620 · settled · '
          'via Bank Transfer · Ref: FT-001');
      expect(
          strip('Payment MF-INV-1 — Test Traveller One via Cash · SAR 100 '
              'at 77.0 · Ref: 12'),
          'Payment MF-INV-1 — Test Traveller One via Cash · SAR 100 · '
          'Ref: 12');
      // The API's own receipt of a foreign invoice (functions/fx-ledger.js).
      expect(
          strip('Payment MF-INV-1 — Test Traveller One via Cash: SAR 100 '
              'received at 77.5, cleared at the invoice rate 75'),
          'Payment MF-INV-1 — Test Traveller One via Cash: SAR 100 '
          'received, cleared at the invoice rate');
      expect(strip('SAR 5,844.16 at 77 (PKR 450,000) · PKR 93,960 on account'),
          'SAR 5,844.16');
      expect(strip('SAR 400 on account'), 'SAR 400 on account');
    });

    test('a journal line shown in riyals, as the journal writes it', () {
      final leg = buildJournalTxns(
        lines: [
          (
            accountId: kAccountsPayableId,
            partyId: 'v1',
            debit: true,
            amount: 45000,
            showCurrency: 'SAR',
            showRate: 77,
          ),
        ],
        clearingId: 'clear_a',
        date: _thisMonth(),
        narration: 'Sample adjustment',
        refNo: 'JV-1',
        reference: '12',
        approved: true,
        createdBy: 'ceo@example.test',
        partyNames: const {'v1': 'ZZ Test Desk'},
      ).single;
      expect(leg.description, contains('PKR 45,000 = SAR 584.42 at ROE 77'));
      expect(
          strip(leg.description),
          'Sample adjustment — ZZ Test Desk — SAR 584.42 — Ref 12 — '
          '(compound JV-1)');
    });

    test('typed by hand', () {
      expect(strip('Visit visa, 2 adults. SAR 310 x 2 = SAR 620 '
          '(PKR 47,740 @ 77)'), 'Visit visa, 2 adults. SAR 310 x 2 = SAR 620');
      expect(strip('Rooms, SAR 620 @77 = Rs. 47,740/-, paid'),
          'Rooms, SAR 620, paid');
      expect(strip('SAR 620 at Rs 77 per SAR 1'), 'SAR 620');
      expect(strip('Rs. 1,500 courier fee'), 'courier fee');
      expect(strip('Rooms @ 77, SAR 620'), 'Rooms, SAR 620');
    });

    test('an hour, a day or a place typed after "at" or "@" is no rate', () {
      for (final kept in [
        'SAR 200 each at 4, 5 and 6 Jan',
        'SAR 300 pickup at 10, Makkah',
        'Pickup @ 14:00 from Jeddah Airport',
        'Check-in @ 3 pm, SAR 620',
      ]) {
        expect(strip(kept), kept);
      }
    });

    test('the dash after a cost keeps its space', () {
      expect(
          strip('Cost of invoice MF-INV-1 — Hotel — SAR 1,000 at 75 = '
              'PKR 75,000 — Line 1: Hotel'),
          'Cost of invoice MF-INV-1 — Hotel — SAR 1,000 — Line 1: Hotel');
    });

    test('a fact that is only a rate or only rupees goes with its label; '
        'every other word stays as it was written', () {
      expect(
          strip('2 × Hotel\n   Hotel: ZZ Test Makkah · Rate of exchange: '
              'SAR 1 = PKR 77 (SAR 620 = PKR 47,740) · Discount: PKR 1,000 · '
              'Check-in: 24 Dec 2026'),
          '2 × Hotel\n   Hotel: ZZ Test Makkah · Check-in: 24 Dec 2026');
      for (final kept in [
        'Invoice MF-INV-261201-0009 — Sample Agency',
        'Pickup at 10:30 from Jeddah Airport, 2 vehicles at 14',
        'SAR 620 at 2 hotels',
        'Transport: Airport to hotel - Jeddah - HiAce x 2 @ SAR 300',
        '2 × Hotel\n   Hotel: ZZ Test Makkah · Check-in: 24 Dec 2026',
      ]) {
        expect(strip(kept), kept);
      }
    });
  });
}
