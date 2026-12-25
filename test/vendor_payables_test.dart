// Pay a vendor: bills, what is paid on each, and how one payment is
// shared (owner brief 2026-12-18: A 1,000 + B 500 + C 700, pay 1,500).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/vendor_payables.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/vendor_payment_dialog.dart';

FinTxn bill(String id, num sar, {int day = 1, double rate = 75}) => FinTxn(
    id: id,
    voucher: VoucherType.bill,
    date: DateTime(2026, 12, day),
    debitAccountId: 'cos_hotels',
    creditAccountId: kAccountsPayableId,
    amountPkr: sar * rate,
    partyId: 'V1',
    dept: 'hotels',
    refNo: 'INV-$id-COST-1',
    currency: 'SAR',
    fxRate: rate,
    amountFx: sar);

class _Writer implements VendorPaymentWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(String vendorId, List<FinTxn> vouchers,
      {required String logAs}) async {
    if (posted.any((p) => vouchers.any((v) => v.id == p.id))) {
      throw const VendorPaymentRefused('already in the ledger');
    }
    posted.addAll(vouchers);
  }
}

void main() {
  final a = bill('A', 1000, day: 1), b = bill('B', 500, day: 2);
  final c = bill('C', 700, day: 3);

  test('1,500 over A, B, C settles A and B and leaves C at 700', () {
    final open = vendorPayables([a, b, c], 'V1');
    expect([for (final x in open) x.outstanding], [1000, 500, 700]);
    final shares = allocateInOrder(1500, [for (final x in open) x.outstanding]);
    expect(shares, [1000, 500, 0]);
    final posted = buildVendorPayment(
        group: 'PV1',
        vendorId: 'V1',
        vendorName: 'Hotel Co',
        shares: [for (var i = 0; i < 3; i++) (bill: open[i], amount: shares[i])],
        cashAccountId: kBankId,
        date: DateTime(2026, 12, 10),
        method: 'Bank Transfer',
        by: 'acc@x.test',
        approved: true,
        payRate: 75);
    // Two shares, no exchange difference at the booked rate.
    expect([for (final p in posted) '${p.id} ${p.billId} ${p.amountFx} ${p.amountPkr}'],
        ['PV1-1 A 1000 75000', 'PV1-2 B 500 37500']);
    expect(posted.every((p) => p.debitAccountId == kAccountsPayableId), isTrue);
    final after = vendorPayables([a, b, c, ...posted], 'V1');
    expect([for (final x in after) x.settled], [true, true, false]);
    expect(after[2].outstanding, 700);
  });

  test('a part payment keeps the bill open; the rest can be paid later; '
      'more than is outstanding, or a settled bill, is refused', () {
    FinTxn pay(String id, num sar) => FinTxn(
        id: id,
        voucher: VoucherType.payment,
        date: DateTime(2026, 12, 5),
        debitAccountId: kAccountsPayableId,
        creditAccountId: kBankId,
        amountPkr: sar * 75,
        partyId: 'V1',
        currency: 'SAR',
        fxRate: 75,
        amountFx: sar,
        billId: 'A',
        payGroup: id);
    var open = vendorPayables([a, pay('P1', 400)], 'V1');
    expect((open.single.paid, open.single.outstanding, open.single.settled),
        (400, 600, false));
    expect(allocationProblem([(bill: open.single, amount: 601)]),
        contains('more than'));
    expect(allocationProblem([(bill: open.single, amount: 600)]), isNull);
    open = vendorPayables([a, pay('P1', 400), pay('P2', 600)], 'V1');
    expect(open.single.settled, isTrue);
    expect(allocationProblem([(bill: open.single, amount: 1)]),
        contains('already settled'));
    // A voided payment gives the bill its balance back.
    final voided = FinTxn.fromMap('P2', {...pay('P2', 600).toMap(), 'voided': true});
    expect(vendorPayables([a, pay('P1', 400), voided], 'V1').single.outstanding,
        600);
  });

  test('paid at another ROE: the bank pays the new rate and the difference '
      'is an exchange loss, so the bill still closes', () {
    final open = vendorPayables([a], 'V1');
    final posted = buildVendorPayment(
        group: 'PV2',
        vendorId: 'V1',
        vendorName: 'Hotel Co',
        shares: [(bill: open.single, amount: 1000)],
        cashAccountId: kBankId,
        date: DateTime(2026, 12, 10),
        method: 'Bank Transfer',
        by: 'x',
        approved: false,
        payRate: 77);
    expect(posted.length, 2);
    expect((posted[0].amountPkr, posted[0].fxRate, posted[0].approved),
        (77000, 77, false));
    expect(
        (posted[1].debitAccountId, posted[1].creditAccountId, posted[1].amountPkr),
        (kFxLossId, kAccountsPayableId, 2000));
    expect(vendorPayables([a, ...posted], 'V1').single.settled, isTrue);
  });

  test('payments made before shares existed count against the oldest bills; '
      'a reversed bill and another vendor are left out', () {
    final old = FinTxn(
        voucher: VoucherType.payment,
        date: DateTime(2026, 11, 1),
        debitAccountId: kAccountsPayableId,
        creditAccountId: kBankId,
        amountPkr: 90000,
        partyId: 'V1');
    final rev = FinTxn(
        voucher: VoucherType.journal,
        date: DateTime(2026, 12, 4),
        debitAccountId: kAccountsPayableId,
        creditAccountId: 'cos_hotels',
        amountPkr: 52500,
        partyId: 'V1',
        refNo: 'INV-C-COST-1-REV');
    final other = FinTxn.fromMap('Z', {...bill('Z', 10).toMap(), 'partyId': 'V2'});
    final open = vendorPayables([a, b, c, old, rev, other], 'V1');
    expect([for (final x in open) x.bill.id], ['A', 'B']);
    // 90,000 rupees = SAR 1,000 on A and SAR 200 on B.
    expect([for (final x in open) x.outstanding], [0, 300]);
    expect(open[1].earlier, 200);
  });

  FinTxn paid(String id, String billId, num pkr) => FinTxn(
      id: id,
      voucher: VoucherType.payment,
      date: DateTime(2026, 12, 5),
      debitAccountId: 'ap_vendors',
      creditAccountId: kBankId,
      amountPkr: pkr,
      partyId: 'V1',
      billId: billId,
      refNo: 'MF-VPV-$id');

  test('a payment the server has filed under "Payable - Vendors" pays its '
      'bill; money for a bill that is gone pays no other bill', () {
    final open =
        vendorPayables([a, b, paid('1', 'A', 75000), paid('2', 'gone', 37500)], 'V1');
    expect([for (final x in open) x.outstanding], [0, 500]);
  });

  testWidgets('when the bills come to more than we owe, the window says so',
      (t) async {
    t.view.physicalSize = const Size(1300, 1100);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    Future<String> line(List<FinTxn> book) async {
      await t.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          partiesProvider.overrideWith((ref) => Stream.value(const [
                Party(id: 'V1', name: 'Hotel Co', type: 'vendor', code: 'VN-0001'),
              ])),
          finTxnsProvider.overrideWith((ref) => Stream.value(book)),
          finAccountsProvider.overrideWith((ref) => Stream.value(const <FinAccount>[])),
          finPermsProvider.overrideWith((ref) => const FinanceUser(email: 'acc@x.test', admin: true)),
        ],
        child: MaterialApp(
            theme: consoleTheme(cc, AppTheme.console),
            home: const Scaffold(body: VendorPaymentDialog(vendorId: 'V1'))),
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final f = find.byKey(const ValueKey('vpay-owe-less'));
      return f.evaluate().isEmpty ? '' : t.widget<Text>(f).data!;
    }

    expect(await line([a, b]), '');
    expect(await line([a, b, paid('1', 'A', 75000)]), '');
    expect(
        await line([a, b, paid('2', 'gone', 37500)]),
        'We owe Hotel Co PKR 75,000 in all. The bills below come to more. '
        'Look at its statement before paying.');
    expect(await line([b, paid('2', 'gone', 37500)]),
        startsWith('We owe Hotel Co nothing, although bills are listed below.'));
    expect(await line([b, paid('2', 'gone', 40000)]),
        startsWith('Hotel Co is paid ahead by PKR 2,500, although bills'));
    // A rupee or two of such money is enough to say so.
    expect(await line([a, b, paid('2', 'gone', 2)]),
        startsWith('We owe Hotel Co PKR 112,498 in all. The bills below '
            'come to more.'));
    // A bill awaiting approval is not listed, and what the statement
    // already counts for it (a payment approved on it, its reversal
    // approved while it waits) is no money on a wrong bill.
    final bWaits = FinTxn.fromMap('B', {...b.toMap(), 'approved': false});
    expect(await line([a, bWaits]), '');
    expect(await line([a, bWaits, paid('1', 'B', 37500)]), '');
    expect(await line([a, bWaits, paid('1', 'B', 20000)]), '');
    final revB = FinTxn(
        voucher: VoucherType.journal,
        date: DateTime(2026, 12, 4),
        debitAccountId: kAccountsPayableId,
        creditAccountId: 'cos_hotels',
        amountPkr: 37500,
        partyId: 'V1',
        refNo: 'INV-B-COST-1-REV');
    expect(await line([a, bWaits, revB]), '');
    // Gone money beside a waiting bill is still said.
    expect(
        await line(
            [a, bWaits, paid('1', 'B', 37500), paid('2', 'gone', 37500)]),
        startsWith('We owe Hotel Co nothing, although bills are listed'));
    // Every bill settled, the money of a voided bill still on the account:
    // the line stands where the bills would be.
    expect(await line([a, paid('1', 'A', 75000), paid('2', 'gone', 37500)]),
        'Hotel Co is paid ahead by PKR 37,500 although no bill is open. '
        'Look at its statement before paying.');
    expect(await line([a, paid('1', 'A', 75000)]), '');
  });

  testWidgets('the vendor list shows the statement beside the bills when '
      'they differ', (t) async {
    t.view.physicalSize = const Size(1300, 1100);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        partiesProvider.overrideWith((ref) => Stream.value(const [
              Party(id: 'V1', name: 'Hotel Co', type: 'vendor', code: 'VN-0001'),
              Party(id: 'V2', name: 'Bus Co', type: 'vendor', code: 'VN-0002'),
            ])),
        finTxnsProvider.overrideWith(
            (ref) => Stream.value([a, b, paid('2', 'gone', 37500)])),
        finAccountsProvider.overrideWith((ref) => Stream.value(const <FinAccount>[])),
        finPermsProvider.overrideWith((ref) => const FinanceUser(email: 'acc@x.test', admin: true)),
      ],
      child: MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: const Scaffold(body: VendorPaymentDialog())),
    ));
    await t.pumpAndSettle();
    expect(
        find.text('2 unpaid bills · PKR 112,500 outstanding · statement '
            'PKR 75,000'),
        findsOneWidget);
    expect(find.text('Nothing outstanding'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the screen: search the vendor, tick two bills, one payment is '
      'shared and posted once', (t) async {
    t.view.physicalSize = const Size(1300, 1100);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final writer = _Writer();
    await t.pumpWidget(ProviderScope(
      overrides: [
        partiesProvider.overrideWith((ref) => Stream.value(const [
              Party(id: 'V1', name: 'Hotel Co', type: 'vendor', code: 'VN-0001'),
              Party(id: 'V2', name: 'Bus Co', type: 'vendor', code: 'VN-0002'),
            ])),
        finTxnsProvider.overrideWith((ref) => Stream.value([a, b, c])),
        finAccountsProvider.overrideWith((ref) => Stream.value(const [
              FinAccount(
                  id: kBankId, name: 'Bank', type: AccountType.asset,
                  isCash: true),
            ])),
        finPermsProvider.overrideWith((ref) => const FinanceUser(email: 'acc@x.test', admin: true)),
        vendorPaymentWriterProvider.overrideWithValue(writer),
      ],
      child: MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: const Scaffold(body: VendorPaymentDialog())),
    ));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('vpay-search')), 'vn-0001');
    await t.pump();
    expect(find.byKey(const ValueKey('vpay-vendor-V2')), findsNothing);
    expect(find.textContaining('3 unpaid bills'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('vpay-vendor-V1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('vpay-tick-A')));
    await t.tap(find.byKey(const ValueKey('vpay-tick-B')));
    await t.tap(find.byKey(const ValueKey('vpay-tick-C')));
    await t.pump();
    String text(String k) => t.widget<Text>(find.byKey(ValueKey(k))).data!;
    expect(text('vpay-sel-due'), 'SAR 2200');
    await t.enterText(find.byKey(const ValueKey('vpay-amount')), '1500');
    await t.pump();
    expect(text('vpay-sel-left'), 'SAR 700');
    // The PKR side is an editable box now (owner rule, 25 Dec:
    // conversion both ways): SAR 1,500 at ROE 75 fills PKR 112,500.
    expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('vpay-pkr')))
            .controller!
            .text,
        '112500');
    await t.tap(find.byKey(const ValueKey('vpay-post')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('vpay-confirm')));
    await t.pumpAndSettle();
    expect([for (final p in writer.posted) '${p.billId} ${p.amountFx}'],
        ['A 1000', 'B 500']);
    expect(t.takeException(), isNull);
  });
}
