// A vendor's statement in Saudi riyals, alongside the rupee figures.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';

final _now = DateTime.now();
DateTime _ago(int days) => _now.subtract(Duration(days: days));

FinTxn _bill(String id, int daysAgo, int pkr,
        {int sar = 0, double rate = 1, String party = 'v1', String dept = 'hotels'}) =>
    FinTxn(
        id: id,
        voucher: VoucherType.bill,
        date: _ago(daysAgo),
        debitAccountId: 'cost_hotels',
        creditAccountId: kAccountsPayableId,
        amountPkr: pkr,
        partyId: party,
        dept: dept,
        refNo: 'BILL-$id',
        description: 'bill $id',
        currency: sar > 0 ? 'SAR' : 'PKR',
        fxRate: rate,
        amountFx: sar);

FinTxn _pay(String id, int daysAgo, int pkr, {int sar = 0, double rate = 1}) =>
    FinTxn(
        id: id,
        voucher: VoucherType.payment,
        date: _ago(daysAgo),
        debitAccountId: kAccountsPayableId,
        creditAccountId: kCashId,
        amountPkr: pkr,
        partyId: 'v1',
        refNo: 'PAY-$id',
        description: 'payment $id',
        currency: sar > 0 ? 'SAR' : 'PKR',
        fxRate: rate,
        amountFx: sar);

const _vendor = Party(id: 'v1', name: 'Makkah Towers', type: 'vendor');
const _local = Party(id: 'v2', name: 'Lahore Coaches', type: 'vendor');

final _posted = <String>[];

Future<void> _pump(WidgetTester t, Party party, List<FinTxn> txns) async {
  t.view.physicalSize = const Size(1500, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
          email: 'ceo@x.com', name: 'CEO', department: Department.superAdmin))),
      finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_vendor, _local])),
      invoicesProvider.overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
      fxDiffPosterProvider.overrideWithValue((
          {required refNo,
          required amountPkr,
          required loss,
          required partyId,
          required description}) async {
        _posted.add('$refNo $amountPkr loss=$loss $partyId');
        return AutoPostResult.posted;
      }),
    ],
    child: MaterialApp(
        home: Scaffold(body: StatementBody(fixedParty: party))),
  ));
  await t.pumpAndSettle();
}

void main() {
  final txns = [
    _bill('1', 200, 75000, sar: 1000, rate: 75), // before the period
    _bill('2', 20, 148000, sar: 2000, rate: 74),
    _pay('3', 10, 114000, sar: 1500, rate: 76),
    _pay('4', 5, 20000), // rupees only
    _bill('5', 3, 50000, party: 'v2', dept: 'transport'),
  ];

  test('the riyal figures are what was recorded on each entry', () {
    final lines = [
      StatementLine(date: _ago(20), voucherLabel: 'Bill', ref: 'a', details: '',
          debit: 148000, credit: 0, balance: 223000, fx: 2000, fxBalance: 3000, fxRate: 74),
      StatementLine(date: _ago(10), voucherLabel: 'Payment', ref: 'b', details: '',
          debit: 0, credit: 114000, balance: 109000, fx: -1500, fxBalance: 1500, fxRate: 76),
      StatementLine(date: _ago(5), voucherLabel: 'Payment', ref: 'c', details: '',
          debit: 0, credit: 20000, balance: 89000, fxBalance: 1500),
    ];
    final fx = FxStatement('SAR', 1000, lines);
    expect([fx.billed, fx.paid, fx.closing], [2000, 1500, 1500]);
    expect([fx.pkrOnly, fx.pkrOnlyPkr], [1, 20000]);
  });

  testWidgets('a vendor billed in riyals has the riyal columns and totals',
      (t) async {
    await _pump(t, _vendor, txns);
    // Opened on every department, not "Visas only": the hotel bills show.
    expect(find.text('bill 2'), findsOneWidget);
    expect(find.text('SAR'), findsOneWidget);
    expect(find.text('SAR balance'), findsOneWidget);
    expect(find.text('2,000'), findsOneWidget);
    expect(find.text('(1,500)'), findsOneWidget);
    expect(find.text('Rs only'), findsOneWidget);
    // The statement opens on all time (2026-12-18): the first bill is a
    // row of its own, not a balance brought forward.
    expect(find.text('3,000'), findsOneWidget); // 1,000 + 2,000
    // Rupee side unchanged: 75,000 + 148,000 − 114,000 − 20,000.
    expect(find.text('Rs 89,000'), findsOneWidget);
    expect(find.text('SAR 3,000'), findsOneWidget);
    expect(find.text('SAR 1,500'), findsNWidgets(2)); // paid, and closing
    expect(find.byKey(const ValueKey('statement-fx-note')), findsOneWidget);
    expect(find.textContaining('1 entry in this period was recorded in rupees '
        'only (Rs 20,000)'), findsOneWidget);
  });

  test('gain or loss at the average billed rate', () {
    final c = FxCarry();
    expect(c.apply(1000, 75000), isNull); // billed 1,000 at 75
    expect(c.apply(2000, 148000), isNull); // billed 2,000 at 74: avg 74.33
    // Paying 1,500 at 76 = 114,000 against 111,500 billed: a loss.
    expect(c.apply(-1500, 114000), -2500);
    // Paying the other 1,500 at 73 = 109,500 against 111,500: a gain.
    expect(c.apply(-1500, 109500), 2000);
    // Nothing owed now: a payment in advance waits for its bill.
    expect(c.apply(-1000, 70000), isNull);
    // Billed 1,000 at 75 against 70,000 already paid: a gain.
    expect(c.apply(1000, 75000), 5000);
    // Paid at the billed rate: no difference.
    expect(c.apply(500, 37500), isNull);
    expect(c.apply(-500, 37500), 0);
  });

  testWidgets('the statement shows the loss on a payment at a higher rate',
      (t) async {
    await _pump(t, _vendor, txns);
    expect(find.text('Rate gain / loss'), findsOneWidget);
    expect(find.text('Loss 2,500'), findsOneWidget);
    expect(find.text('EXCHANGE LOSS'), findsOneWidget);
    expect(find.text('Rs 2,500'), findsOneWidget);
    expect(find.byKey(const ValueKey('statement-fx-gain')), findsOneWidget);
    expect(find.textContaining('Still to post: Rs 2,500 loss'), findsOneWidget);
  });

  testWidgets('the loss is posted with one confirmed entry, once', (t) async {
    _posted.clear();
    await _pump(t, _vendor, txns);
    expect(find.text('Post exchange loss of Rs 2,500'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('statement-fx-post')));
    await t.pumpAndSettle();
    expect(find.textContaining('Debit   Exchange Loss   Rs 2,500'),
        findsOneWidget);
    expect(find.textContaining('Credit  Accounts Payable, Makkah Towers'),
        findsOneWidget);
    expect(_posted, isEmpty, reason: 'nothing before the confirmation');
    await t.tap(find.byKey(const ValueKey('statement-fx-confirm')));
    await t.pumpAndSettle();
    expect(_posted, hasLength(1));
    expect(_posted.single, startsWith('FXD-v1-'));
    expect(_posted.single, endsWith(' 2500 loss=true v1'));
  });

  testWidgets('once posted, the vendor\'s rupee balance carries it and there '
      'is nothing left to post', (t) async {
    await _pump(t, _vendor, [
      ...txns,
      FinTxn(
          id: 'fxd',
          voucher: VoucherType.journal,
          date: _ago(1),
          debitAccountId: kFxLossId,
          creditAccountId: kAccountsPayableId,
          amountPkr: 2500,
          partyId: 'v1',
          refNo: '${kFxDiffPrefix}v1-a-b',
          description: 'Exchange loss'),
    ]);
    expect(find.byKey(const ValueKey('statement-fx-post')), findsNothing);
    expect(find.textContaining('All of it is posted.'), findsOneWidget);
    expect(find.text('Exchange'), findsOneWidget);
    // 89,000 owed plus the 2,500 the rate cost.
    expect(find.text('Rs 91,500'), findsOneWidget);
    // Still one rupee-only entry: the posted difference is not one.
    expect(find.textContaining('1 entry in this period was recorded in rupees '
        'only'), findsOneWidget);
  });

  testWidgets('a vendor never billed in riyals has the rupee statement only',
      (t) async {
    await _pump(t, _local, txns);
    expect(find.text('bill 5'), findsOneWidget);
    expect(find.text('SAR balance'), findsNothing);
    expect(find.byKey(const ValueKey('statement-fx-note')), findsNothing);
    expect(find.text('Rs 50,000'), findsWidgets);
  });

  test('the PDF carries the riyal side and still builds without it', () async {
    final lines = [
      StatementLine(date: _ago(20), voucherLabel: 'Bill', ref: 'a', details: 'x',
          debit: 148000, credit: 0, balance: 223000, fx: 2000, fxBalance: 3000, fxRate: 74),
      StatementLine(date: _ago(5), voucherLabel: 'Payment', ref: 'c', details: 'y',
          debit: 0, credit: 20000, balance: 203000, fxBalance: 3000),
    ];
    for (final fx in [FxStatement('SAR', 1000, lines), null]) {
      final bytes = await buildPartyStatementPdfBytes(
          party: _vendor, from: _ago(60), to: _now, scopeLabel: 'All departments',
          opening: 75000, lines: lines, aging: const [0, 0, 0, 0],
          docSettings: const {}, fx: fx);
      expect(bytes.length, greaterThan(1000));
    }
  });
}
