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
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/payment_rows.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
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
      await books();
    });
    windowSize(t, size);
    await t.pumpWidget(
      consoleWindows(const StatementBody(fixedParty: haramRooms)),
    );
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

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: three bills and one payment of Rs 200,000 are four '
        'lines, and we still owe Rs 16,130', (t) async {
      await on(t, oweAndPayRooms, () async {
        expect(
          [for (final l in linesOf(t)) (l.ref, l.debit, l.credit, l.balance)],
          [
            (roomsBill(kNoorA), 15250, 0, 15250),
            (roomsBill(kNoorB), 110880, 0, 126130),
            (roomsBill(kNoorC), 90000, 0, 216130),
            (kRoomsPaid, 0, 200000, 16130),
          ],
        );
        expect(tagsOf(t), [
          (number: roomsBill(kNoorA), amountPkr: 15250),
          (number: roomsBill(kNoorB), amountPkr: 110880),
          (number: roomsBill(kNoorC), amountPkr: 73870),
        ]);
        expect(find.text('3 bills'), findsOneWidget);
        expect(find.text('200,000'), findsOneWidget);
        expect(linesOf(t).last.payRef, '$kRoomsPaid · FT-9001');
        expect(footer(t, 'PAID'), 'Rs 200,000');
        expect(footer(t, 'CLOSING'), 'Rs 16,130');
        expect(partyBalance(haramRooms, txns()), 16130);
      }, size: size);
    });
  }

  testWidgets('a press opens the payment whole, with a voucher for all of it; '
      'a press on a tag his bill', (t) async {
    await on(t, oweAndPayRooms, () async {
      await press(t, find.text('200,000'));
      expect(t.widget<Text>(key('payment-entry-amount')).data, 'Rs 200,000');
      expect(key('payment-part-2'), findsOneWidget);
      expect(find.text('Open bill'), findsNWidgets(3));
      final voucher = pdfWords(await handedOver(t, 'Download voucher'));
      if (voucher != null) {
        expect(voucher, contains(kRoomsPaid));
        expect(voucher, contains('200,000'));
        expect(voucher, contains('${roomsBill(kNoorC)} · 73,870'));
        expect(voucher, isNot(contains('Al Noor')));
      }
      await press(t, find.text('Close'));
      await press(t, key('payment-tag-${roomsBill(kNoorB)}'));
      expect(
        wordsOf(t, key('statement-entry-dialog')),
        contains(roomsBill(kNoorB)),
      );
    });
  });

  testWidgets('his paper and the sheet: one entry with all of the money, his '
      'bills in boxes, and nothing of our customer', (t) async {
    await on(t, oweAndPayRooms, () async {
      final rows = await sheet(t);
      final row = rows.singleWhere((r) => r[2] == kRoomsPaid);
      expect(row[5], '200000');
      expect(row[3], contains('Payment to Haram Rooms'));
      expect(row[3], contains('${roomsBill(kNoorC)} · 73,870'));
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
        '${roomsBill(kNoorA)} · 15,250',
        '${roomsBill(kNoorB)} · 110,880',
        '${roomsBill(kNoorC)} · 73,870',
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
        oweRooms(kNoorA, 15400, 5, sar: 200);
        oweRooms(kNoorB, 77000, 4, sar: 1000);
        await payRooms({kNoorA: 200, kNoorB: 800}, payRate: 78);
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
        expect(words, contains('${roomsBill(kNoorB)} · 800'));
        expect(words, isNot(contains('78')));
        expect(closingOf(words), 'SAR 200');
      },
    );
  });
}
