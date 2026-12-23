// What we pay a vendor once is one line of his statement too (owner, 23
// December 2026: one payment is one entry with its whole amount, so that it
// can be held against the bank).
//
// The owner's example the other way round: Haram Rooms bills us Rs 15,250,
// Rs 110,880 and Rs 90,000, and we send ONE transfer of Rs 200,000. Posted by
// the app's own "Pay a vendor" writer on the in-memory database, and shown by
// the real statement, its paper and its sheet.
//
// Made-up names only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/payment_rows.dart';
import 'package:mavensfly/data/vendor_payables.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/vendor_payment_dialog.dart'
    show FirestoreVendorPaymentWriter;
import 'package:mavensfly/features/admin/widgets/app_table.dart';
import 'package:mavensfly/features/admin/widgets/payment_tags.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';
import 'support/statement_bench.dart'
    show
        choosePrint,
        closingOf,
        figuresOf,
        footer,
        giveTheBrowserBack,
        handedOver,
        loadPaper,
        paper,
        pdfWords,
        sheet,
        standInForTheBrowser;

const _rooms = Party(
  id: 'VE9',
  name: 'Haram Rooms',
  type: 'vendor',
  code: 'VE-0009',
  phone: '0300-8888888',
);
const _paid = 'MF-VPV-261223-204500';

String _bill(String invoice) => costRef(invoice, 1);

/// The vendor's bill for the rooms of [invoice], as "Costs and vendors" posts
/// it; [sar] when he bills in riyals, at 77.
void _owe(String invoice, num amountPkr, int daysAgo, {num sar = 0}) {
  final bill = buildCostBill(
    invoice: noorInvoice(invoice),
    n: 1,
    vendorId: _rooms.id,
    vendorName: _rooms.name,
    service: 'hotels',
    amountPkr: amountPkr,
    by: ceo.email,
    approved: true,
    now: DateTime.now().subtract(Duration(days: daysAgo)),
    currency: sar > 0 ? 'SAR' : 'PKR',
    fxAmount: sar,
    fxRate: sar > 0 ? 77 : 1,
  );
  store.docs['finTxns/${costDocId(bill.refNo)}'] = bill.toMap();
}

/// Pays [on] at once, through the window's own writer.
Future<void> _pay(
  Map<String, num> on, {
  double payRate = 0,
  String remarks = '',
}) async {
  final due = {
    for (final b in vendorPayables(txns(), _rooms.id)) b.bill.refNo: b,
  };
  await FirestoreVendorPaymentWriter(FirebaseFirestore.instance, null).post(
    _rooms.id,
    buildVendorPayment(
      group: _paid,
      vendorId: _rooms.id,
      vendorName: _rooms.name,
      shares: [
        for (final e in on.entries) (bill: due[_bill(e.key)]!, amount: e.value),
      ],
      cashAccountId: kBankId,
      date: noorPaidOn,
      method: 'Bank Transfer',
      by: ceo.email,
      approved: true,
      payRate: payRate,
      reference: 'FT-9001',
      remarks: remarks,
    ),
    logAs: 'Paid ${_rooms.name}',
  );
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
    await loadPaper();
  });
  setUp(standInForTheBrowser);
  tearDown(giveTheBrowserBack);

  Future<void> on(
    WidgetTester t,
    Future<void> Function() books,
    Future<void> Function() body, {
    Size size = laptop,
  }) => FakeServer().run(() async {
    await t.runAsync(() async {
      await seedExample();
      store.docs['parties/${_rooms.id}'] = {..._rooms.toMap()};
      await books();
    });
    windowSize(t, size);
    await t.pumpWidget(consoleWindows(const StatementBody(fixedParty: _rooms)));
    await settle(t);
    await body();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  List<StatementLine> linesOf(WidgetTester t) => t
      .widget<AppTable<StatementLine>>(find.byType(AppTable<StatementLine>))
      .rows;
  List<PaymentTag> tagsOf(WidgetTester t) => [
    for (final w in t.widgetList<PaymentTags>(find.byType(PaymentTags)))
      ...w.tags,
  ];

  Future<void> owesAndPays() async {
    _owe(kNoorA, 15250, 5);
    _owe(kNoorB, 110880, 4);
    _owe(kNoorC, 90000, 3);
    await _pay({kNoorA: 15250, kNoorB: 110880, kNoorC: 73870});
  }

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: three bills and one payment of Rs 200,000 are four '
        'lines, and we still owe Rs 16,130', (t) async {
      await on(t, owesAndPays, () async {
        expect(
          [for (final l in linesOf(t)) (l.ref, l.debit, l.credit, l.balance)],
          [
            (_bill(kNoorA), 15250, 0, 15250),
            (_bill(kNoorB), 110880, 0, 126130),
            (_bill(kNoorC), 90000, 0, 216130),
            (_paid, 0, 200000, 16130),
          ],
        );
        expect(tagsOf(t), [
          (number: _bill(kNoorA), amountPkr: 15250),
          (number: _bill(kNoorB), amountPkr: 110880),
          (number: _bill(kNoorC), amountPkr: 73870),
        ]);
        expect(find.text('3 bills'), findsOneWidget);
        expect(find.text('200,000'), findsOneWidget);
        expect(linesOf(t).last.payRef, '$_paid · FT-9001');
        expect(footer(t, 'PAID'), 'Rs 200,000');
        expect(footer(t, 'CLOSING'), 'Rs 16,130');
        expect(partyBalance(_rooms, txns()), 16130);
      }, size: size);
    });
  }

  testWidgets('a press opens the payment whole, with a voucher for all of it; '
      'a press on a tag his bill', (t) async {
    await on(t, owesAndPays, () async {
      await press(t, find.text('200,000'));
      expect(t.widget<Text>(key('payment-entry-amount')).data, 'Rs 200,000');
      expect(key('payment-part-2'), findsOneWidget);
      expect(find.text('Open bill'), findsNWidgets(3));
      final voucher = pdfWords(await handedOver(t, 'Download voucher'));
      if (voucher != null) {
        expect(voucher, contains(_paid));
        expect(voucher, contains('200,000'));
        expect(voucher, contains('${_bill(kNoorC)} · 73,870'));
        expect(voucher, isNot(contains('Al Noor')));
      }
      await press(t, find.text('Close'));
      await press(t, key('payment-tag-${_bill(kNoorB)}'));
      expect(
        wordsOf(t, key('statement-entry-dialog')),
        contains(_bill(kNoorB)),
      );
    });
  });

  testWidgets('his paper and the sheet: one entry with all of the money, his '
      'bills in boxes, and nothing of our customer', (t) async {
    await on(t, owesAndPays, () async {
      final rows = await sheet(t);
      final row = rows.singleWhere((r) => r[2] == _paid);
      expect(row[5], '200000');
      expect(row[3], contains('Payment to Haram Rooms'));
      expect(row[3], contains('${_bill(kNoorC)} · 73,870'));
      final words = await paper(t);
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(figuresOf(words), [
        'Rs 0',
        'Rs 216,130',
        'Rs 200,000',
        'Rs 16,130',
      ]);
      expect(
        words,
        contains(
          'Payment made Rs 200,000 was paid by Bank Transfer, reference '
          'FT-9001.',
        ),
      );
      for (final tag in [
        '${_bill(kNoorA)} · 15,250',
        '${_bill(kNoorB)} · 110,880',
        '${_bill(kNoorC)} · 73,870',
      ]) {
        expect(words, contains(tag));
      }
      expect(words, isNot(contains('Al Noor')));
    });
  });

  testWidgets('billed in riyals and paid at another rate: one line of riyals, '
      'and the exchange difference in its own lines', (t) async {
    await on(
      t,
      () async {
        _owe(kNoorA, 15400, 5, sar: 200);
        _owe(kNoorB, 77000, 4, sar: 1000);
        await _pay({kNoorA: 200, kNoorB: 800}, payRate: 78);
      },
      () async {
        expect(
          [for (final l in linesOf(t)) (l.debit, l.credit, l.fx, l.balance)],
          [
            (15400, 0, 200, 15400),
            (77000, 0, 1000, 92400),
            (0, 78000, -1000, 14400),
            (200, 0, null, 14600),
            (800, 0, null, 15400),
          ],
        );
        final paid = linesOf(t)[2];
        expect(paid.tagsFx, [200, 800]);
        expect(footer(t, 'CLOSING'), 'Rs 15,400');
        expect(footer(t, 'CLOSING IN SAR'), 'SAR 200');
        await choosePrint(t, 'SAR as recorded');
        final words = await paper(t);
        if (words == null) return markTestSkipped('pdftotext is not installed');
        expect(words, contains('SAR 1,000 was paid by Bank Transfer'));
        expect(words, contains('${_bill(kNoorB)} · 800'));
        expect(words, isNot(contains('78')));
        expect(closingOf(words), 'SAR 200');
      },
    );
  });
}
