// What a person reads on the statement of one payment, point by point as an
// accountant found it (24 December 2026): a settled account is at 0, the
// balance stands beside the day, a tag in riyals says riyals, every service is
// named, a receipt says who paid, a bill that was corrected says its new
// number, and the window of a part has the figures of the statement.
//
// Made-up names only.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/core/utils/format.dart' show money;
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart' show costRef;
import 'package:mavensfly/data/models/finance_models.dart';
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
        footer,
        giveTheBrowserBack,
        loadPaper,
        paper,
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

  /// [screen] at [size] on what [books] posts.
  Future<void> on(
    WidgetTester t,
    Future<void> Function() books,
    Future<void> Function() body, {
    Size size = laptop,
    Widget screen = const StatementBody(fixedParty: alNoor),
    Stream<List<FinTxn>>? ledger,
  }) => FakeServer().run(() async {
    await t.runAsync(books);
    windowSize(t, size);
    await t.pumpWidget(consoleWindows(screen, ledger: ledger));
    await settle(t);
    await body();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  List<StatementLine> linesOf(WidgetTester t) => t
      .widget<AppTable<StatementLine>>(find.byType(AppTable<StatementLine>))
      .rows;
  List<String> tagsOf(WidgetTester t) => [
    for (final e
        in find
            .descendant(
              of: find.byType(PaymentTags),
              matching: find.byType(Text),
            )
            .evaluate())
      (e.widget as Text).data ?? '',
  ];

  // 15,250.3 + 10,880.4 - 26,130.7 is less than 0 to a computer.
  Future<void> settledToThePaisa() async {
    await seedExample(first: 15250.3);
    await raiseNoor('MF-INV-261222-0007', 10880.4, daysAgo: 4);
    for (final n in [kNoorB, kNoorC]) {
      store.docs.removeWhere((k, d) => d['refNo'] == n || d['number'] == n);
      noorIds.remove(n);
    }
    await payExample(on: {kNoorA: 15250.3, 'MF-INV-261222-0007': 10880.4});
  }

  testWidgets('a settled account closes at Rs 0, never at Rs (0)', (t) async {
    await on(t, settledToThePaisa, () async {
      expect([for (final l in linesOf(t)) l.balance], [15250.3, 26130.7, 0]);
      expect(footer(t, 'CLOSING'), 'Rs 0');
      expect(find.textContaining('(0)'), findsNothing);
      expect((await sheet(t)).last.join(), isNot(contains('e-')));
      final words = await paper(t);
      if (words != null) {
        expect(closingOf(words), 'Rs 0');
        expect(words, isNot(contains('(0)')));
      }
    });
  });

  testWidgets('and stands with Rs 0 in the list of accounts', (t) async {
    await on(t, settledToThePaisa, () async {
      final row = find.ancestor(
        of: find.text(alNoor.name),
        matching: find.byType(ListTile),
      );
      expect(wordsOf(t, row), contains('Rs 0'));
      expect(wordsOf(t, row), isNot(contains('avour')));
    }, screen: const StatementBody(lockedType: 'agent'));
  });

  testWidgets('at 1366 beside the menu the balance stands in the table, beside '
      'Debit and Credit', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample();
      },
      () async {
        final table = t.getRect(find.byType(AppTable<StatementLine>));
        final balance = t.getRect(find.text('200,000').first);
        expect(balance.right, lessThanOrEqualTo(table.right));
        for (final figure in ['216,130', '16,130']) {
          final at = t.getRect(find.text(figure).first);
          expect(at.right, lessThanOrEqualTo(table.right - 8), reason: figure);
        }
        expect([
          for (final c
              in t
                  .widget<AppTable<StatementLine>>(
                    find.byType(AppTable<StatementLine>),
                  )
                  .columns)
            c.id,
        ], containsAllInOrder(['debit', 'credit', 'balance', 'payref']));
      },
      // The menu takes 236 of the window, the page 16 on each side.
      screen: const Padding(
        padding: EdgeInsets.only(left: 236),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: StatementBody(fixedParty: alNoor),
        ),
      ),
    );
  });

  testWidgets('a receipt on one invoice: how it came, its reference and who '
      'paid, and the invoice in its tag', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample(on: {kNoorA: 15250});
      },
      () async {
        final said = find.text(
          'Payment received — Al Noor Travels via Bank Transfer · '
          'Ref: 554821 · Paid by Kamran',
        );
        expect(said, findsOneWidget);
        expect(
          t.renderObject<RenderParagraph>(said).didExceedMaxLines,
          isFalse,
          reason: 'nothing of it is cut off',
        );
        expect(tagsOf(t), ['$kNoorA · 15,250']);
        // What is not on the screen's cell is where the pointer rests, and in
        // Excel: its receipt has the number of the payment.
        final paid = linesOf(t).singleWhere((l) => l.credit > 0);
        expect(paid.details, contains('Receipt $kNoorPaid'));
        final row = (await sheet(t)).singleWhere((r) => r[2] == paid.ref);
        expect(row[3], contains('Receipt $kNoorPaid'));
      },
    );
  });

  // Accounts corrected the reference of one part: either may be the one on the
  // bank's paper, and a search for it found nothing.
  testWidgets('a reference corrected on the second part stands on the line, on '
      'the paper and in the window, and the search finds the payment by it', (
    t,
  ) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample();
        final part = noorReceipts().singleWhere((t) => t.amountPkr == 110880);
        store.docs['finTxns/${part.id}']!['description'] = part.description
            .replaceFirst('554821', '777777')
            .replaceFirst('via Bank Transfer', 'via Online / IBFT');
      },
      () async {
        final paid = linesOf(t).singleWhere((l) => l.credit > 0);
        expect(paid.credit, 200000);
        expect(paid.payRef, '$kNoorPaid · 554821, 777777');
        await press(t, find.text('200,000').first);
        expect(saidOf(t, 'Reference'), '554821, 777777');
        expect(saidOf(t, 'Method'), 'Bank Transfer, Online / IBFT');
        await press(t, find.text('Close'));
        final words = await paper(t);
        if (words != null) {
          expect(
            words,
            contains(
              'received by Bank Transfer, Online / IBFT, reference 554821, '
              '777777, paid by Kamran.',
            ),
          );
        }
        await t.enterText(
          find.widgetWithText(TextField, 'Search vouchers'),
          '777777',
        );
        await settle(t);
        await t.pump(const Duration(seconds: 1));
        expect(find.text('1 of 4'), findsOneWidget);
        expect(find.text('200,000'), findsWidgets);
      },
    );
  });

  testWidgets('a payment for several services names every one of them, on its '
      'line and in its window', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await raiseNoor('MF-INV-261221-0002', 60000, dept: 'ticketing');
        await raiseNoor('MF-INV-261221-0003', 40000, dept: 'visas');
        await payExample(
          on: {
            kNoorA: 15250,
            'MF-INV-261221-0002': 60000,
            'MF-INV-261221-0003': 40000,
          },
        );
      },
      () async {
        final paid = linesOf(t).singleWhere((l) => l.credit > 0);
        final services = paid.service.split(' · ');
        expect(services, hasLength(3));
        final cell = find.text(services.join('\n'));
        expect(cell, findsOneWidget);
        expect(
          t.renderObject<RenderParagraph>(cell).didExceedMaxLines,
          isFalse,
        );
        await press(t, find.text('115,250').first);
        expect(saidOf(t, 'Service'), paid.service);
        await press(t, find.text('Close'));
      },
    );
  });

  testWidgets(
    'a part opened from the payment has the figures that stand on the '
    'statement',
    (t) async {
      await on(
        t,
        () async {
          await seedExample(first: 15252);
          await payExample(on: {kNoorA: 15252, kNoorB: 110880, kNoorC: 73868});
        },
        () async {
          await press(t, find.text('200,000'));
          await press(t, key('payment-part-entry-0'));
          expect(key('statement-entry-dialog'), findsOneWidget);
          expect(saidOf(t, 'Amount'), 'Rs 15,252');
          expect(
            saidOf(t, 'Credit on statement'),
            'Rs 200,000 · one line with the other parts of the payment',
          );
          expect(saidOf(t, 'Debit on statement'), '—');
          expect(saidOf(t, 'Balance after'), 'Rs 16,132');
          await press(t, find.text('Close').last);
          await press(t, find.text('Close').last);
          // An entry that is a line of its own: its own figures, as before.
          await press(t, find.text('110,880').first);
          expect(saidOf(t, 'Debit on statement'), 'Rs 110,880');
          await press(t, find.text('Close').last);
        },
      );
    },
  );

  testWidgets('paid in riyals: every tag says its riyals, on the screen, in '
      'Excel and on the paper in rupees', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        // Billed in riyals at 75: SAR 200 and SAR 1,000.
        for (final n in noorIds.keys) {
          store.docs.removeWhere((k, d) => d['refNo'] == n);
        }
        for (final (n, sar) in [(kNoorA, 200), (kNoorB, 1000)]) {
          store.docs['finTxns/sar-$n'] = FinTxn(
            voucher: VoucherType.sale,
            date: noorPaidOn.subtract(const Duration(days: 2)),
            debitAccountId: kAccountsReceivableId,
            creditAccountId: 'sales_umrah',
            amountPkr: sar * 75,
            partyId: alNoor.id,
            dept: 'umrah',
            refNo: n,
            description: 'Invoice $n — Al Noor Travels',
            currency: 'SAR',
            fxRate: 75,
            amountFx: sar,
          ).toMap();
        }
        // And paid in riyals at 76: SAR 200 is Rs 15,200, on an invoice that
        // stands there as Rs 15,000.
        await payExample(
          on: {kNoorA: 15200, kNoorB: 76000},
          currency: 'SAR',
          fxRate: 76,
        );
      },
      () async {
        const tags = [
          '$kNoorA · 15,200 · SAR 200',
          '$kNoorB · 76,000 · SAR 1,000',
        ];
        expect(tagsOf(t), tags);
        final row = (await sheet(t)).singleWhere((r) => r[2] == kNoorPaid);
        for (final tag in tags) {
          expect(row[3], contains(tag));
        }
        await press(t, find.text('91,200').first);
        expect(saidOf(t, 'In SAR'), 'SAR 1,200 at 76 = Rs 91,200');
        expect(wordsOf(t, key('payment-part-0')), contains('SAR 200'));
        await press(t, find.text('Close'));
        var words = await paper(t);
        if (words == null) return markTestSkipped('pdftotext is not installed');
        for (final tag in tags) {
          expect(words, contains(tag));
        }
        // A paper in riyals only has nothing in rupees.
        await choosePrint(t, 'SAR as recorded');
        words = (await paper(t))!;
        expect(words, contains('$kNoorA · 200'));
        expect(words, isNot(contains('15,200')));
      },
    );
  });

  testWidgets('a payment for a bill that was corrected since says the number '
      'the bill has now', (t) async {
    final was = roomsBill(kNoorA), now = costRef(kNoorA, 2);
    await on(
      t,
      () async {
        await seedExample();
        await oweAndPayRooms();
        correctRooms(kNoorA, 16000);
      },
      () async {
        final said = '$was was corrected: now $now.';
        expect(find.text(said), findsOneWidget);
        expect(
          [for (final l in linesOf(t)) l.ref],
          isNot(contains(was)),
          reason: 'the bill it was paid for is no line any more',
        );
        // The tag still says what was paid for: the new bill is not paid by it.
        expect(tagsOf(t).first, '$was · 15,250');
        final row = (await sheet(t)).singleWhere((r) => r[2] == kRoomsPaid);
        expect(row[3], endsWith(said));
        await press(t, find.text('200,000').first);
        expect(wordsOf(t, key('payment-part-0')), contains(said));
        expect(wordsOf(t, key('payment-part-1')), isNot(contains('corrected')));
        await press(t, find.text('Close'));
        final words = await paper(t);
        if (words != null) expect(words, contains(said));
      },
      screen: const StatementBody(fixedParty: haramRooms),
    );
  });

  testWidgets('and one for a bill that was cancelled says so', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await oweAndPayRooms();
        correctRooms(kNoorA, 16000);
        store.docs.removeWhere(
          (k, d) => d['refNo'] == costRef(kNoorA, 2) && d['voucher'] == 'bill',
        );
      },
      () async => expect(
        find.text('${roomsBill(kNoorA)} was cancelled since.'),
        findsOneWidget,
      ),
      screen: const StatementBody(fixedParty: haramRooms),
    );
  });

  // The lines are kept between two builds of the page (a big account took
  // more than half a second), with the entries they open.
  testWidgets('the kept lines open what they opened', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await raiseNoor('MF-INV-261221-0002', 60000, dept: 'ticketing');
        await payExample(
          on: {kNoorA: 15250, kNoorB: 110880, 'MF-INV-261221-0002': 60000},
        );
      },
      () async {
        // Any choice builds the page again, on the kept lines.
        await choosePrint(t, 'USD');
        await press(t, key('statement-open-$kNoorPaid'));
        expect(
          wordsOf(t, key('payment-entry-dialog')),
          startsWith('Payment | $kNoorPaid | '),
        );
        await press(t, find.text('Close').last);

        // One service has one part of it: the number is the payment's.
        await press(t, key('statement-service'));
        await press(t, find.text('Air ticket').last);
        expect(
          [for (final l in linesOf(t)) (l.ref, l.debit, l.credit)],
          [('MF-INV-261221-0002', 60000, 0), (kNoorPaid, 0, 60000)],
        );
        await press(t, key('statement-service'));
        await press(t, find.text('All services').last);
      },
    );
  });

  testWidgets('and are not kept when only the ledger changed', (t) async {
    final ledger = StreamController<List<FinTxn>>();
    addTearDown(ledger.close);
    await on(
      t,
      () async {
        await seedExample();
        await payExample();
        ledger.add(txns());
      },
      () async {
        expect(footer(t, 'CLOSING'), 'Rs 16,130');
        // The same papers all along: nothing but the entries moves.
        final part = noorReceipts().first;
        await t.runAsync(
          () async => ledger.add([
            for (final x in txns())
              x.id == part.id
                  ? FinTxn.fromMap(x.id, {...x.toMap(), 'voided': true})
                  : x,
          ]),
        );
        await settle(t);
        final paid = linesOf(t).singleWhere((l) => l.credit > 0);
        expect(paid.credit, 200000 - part.amountPkr);
        expect(footer(t, 'CLOSING'), 'Rs ${money(16130 + part.amountPkr)}');
      },
      ledger: ledger.stream,
    );
  });
}
