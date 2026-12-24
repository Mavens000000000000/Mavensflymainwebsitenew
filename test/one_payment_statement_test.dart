// One payment is one line of the statement (owner, 23 December 2026: "Rs
// 200,000 came in and was shared over three invoices; why does the statement
// show the amounts apart and not one entry of 200,000? How is anybody to
// reconcile that?").
//
// The owner's own example, with the real statement on the console's real
// repository over the in-memory database, at the two sizes the staff work at.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/core/utils/format.dart' show money2;
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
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
        pumpStatement,
        sheet,
        standInForTheBrowser;

/// The lines the statement shows, as its own table has them.
List<StatementLine> linesOf(WidgetTester t) => t
    .widget<AppTable<StatementLine>>(find.byType(AppTable<StatementLine>))
    .rows;

/// What the tags of the page say, in order.
List<String> tagsOf(WidgetTester t) => [
  for (final e
      in find
          .descendant(of: find.byType(PaymentTags), matching: find.byType(Text))
          .evaluate())
    (e.widget as Text).data ?? '',
];

Future<void> openStatement(
  WidgetTester t,
  Size size, {
  Party party = alNoor,
}) async {
  windowSize(t, size);
  await t.pumpWidget(consoleWindows(StatementBody(fixedParty: party)));
  await settle(t);
}

/// An account as a year of work leaves it: invoices, money on one invoice or
/// over several or on account, and here and there a part that was voided, waits
/// or was put on another day.
List<FinTxn> _anyLedger(Random r, {required bool sar}) {
  final out = <FinTxn>[];
  void post(
    VoucherType voucher,
    int daysAgo,
    num amount,
    String ref,
    String words, {
    bool onAccount = false,
    bool whole = false,
  }) {
    final rate = voucher == VoucherType.sale ? 75.0 : 76.0;
    final paid = voucher == VoucherType.receipt;
    final odd = whole ? 9 : r.nextInt(20);
    out.add(
      FinTxn(
        id: 't${out.length}',
        voucher: voucher,
        date: _day.subtract(Duration(days: daysAgo + (odd == 0 ? 1 : 0))),
        debitAccountId: paid ? kBankId : kAccountsReceivableId,
        creditAccountId: paid ? kAccountsReceivableId : 'sales_umrah',
        amountPkr: sar ? money2(amount * rate) : amount,
        amountFx: sar ? amount : 0,
        fxRate: sar ? rate : 1,
        currency: sar ? 'SAR' : 'PKR',
        partyId: alNoor.id,
        dept: 'umrah',
        refNo: ref,
        description: words,
        onAccount: onAccount,
        voided: odd == 1,
        approved: odd != 2,
        createdAt: _day.add(Duration(milliseconds: out.length)),
      ),
    );
  }

  num amount() => 100 + r.nextInt(90000) + (r.nextBool() ? .25 : 0);
  for (var i = 0; i < 30; i++) {
    final invoice = 'MF-INV-26120${i % 10}-${1000 + i}';
    final day = 1 + r.nextInt(60);
    switch (r.nextInt(4)) {
      case 0 || 1:
        post(VoucherType.sale, day, amount(), invoice, 'Invoice $invoice');
      case 2:
        post(
          VoucherType.receipt,
          day,
          amount(),
          'MF-RCP-$i',
          'Payment $invoice — Al Noor Travels via Cash',
        );
      default:
        final number = 'MF-CRV-261223-${200000 + i}';
        for (var part = 0; part < 2 + r.nextInt(5); part++) {
          final on = r.nextInt(5) > 0;
          post(
            VoucherType.receipt,
            day,
            amount(),
            'MF-RCP-$i-$part',
            '${on ? 'Payment $invoice$part' : 'Payment on account'} — Al Noor '
                'Travels via Cash · Receipt $number',
            onAccount: !on,
            // Two parts that always stand together.
            whole: part < 2,
          );
        }
    }
  }
  return out;
}

final _day = DateTime(noorPaidOn.year, noorPaidOn.month, noorPaidOn.day, 9);

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
    await loadPaper();
  });
  setUp(standInForTheBrowser);
  tearDown(giveTheBrowserBack);

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: three invoices and one payment of Rs 200,000 are '
        'four lines, and Rs 16,130 is left', (t) async {
      await FakeServer().run(() async {
        await t.runAsync(() async {
          await seedExample();
          await payExample();
        });
        await openStatement(t, size);

        expect(
          [for (final l in linesOf(t)) (l.ref, l.debit, l.credit, l.balance)],
          [
            (kNoorA, 15250, 0, 15250),
            (kNoorB, 110880, 0, 126130),
            (kNoorC, 90000, 0, 216130),
            (kNoorPaid, 0, 200000, 16130),
          ],
        );
        // As it stands on the page: the money that came, once, and never cut
        // into the invoices it went on.
        expect(find.text('200,000'), findsOneWidget);
        expect(find.text('73,870'), findsNothing);
        expect(tagsOf(t), [
          '$kNoorA · 15,250',
          '$kNoorB · 110,880',
          '$kNoorC · 73,870',
        ]);
        expect(find.text('3 invoices'), findsOneWidget);
        expect(footer(t, 'RECEIVED'), 'Rs 200,000');
        expect(footer(t, 'CLOSING'), 'Rs 16,130');
        expect(partyBalance(alNoor, txns()), 16130);
        expect(t.takeException(), isNull);
      });
    });
  }

  /// The statement of [party] at [size] on what [books] posts.
  Future<void> on(
    WidgetTester t,
    Future<void> Function() books,
    Future<void> Function() body, {
    Size size = laptop,
    Party party = alNoor,
  }) => FakeServer().run(() async {
    await t.runAsync(books);
    await openStatement(t, size, party: party);
    await body();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  /// The one line of money received.
  StatementLine payment(WidgetTester t) =>
      linesOf(t).where((l) => l.credit > 0).single;

  testWidgets('what is over stays in the line, and what of it goes on an '
      'invoice later moves in its tags: the money of the line is the same', (
    t,
  ) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample(on: {kNoorA: 15250, kNoorB: 110880}, onAccount: 73870);
      },
      () async {
        expect(payment(t).credit, 200000);
        expect(payment(t).invoiceNo, '2 invoices + on account');
        expect(tagsOf(t), [
          '$kNoorA · 15,250',
          '$kNoorB · 110,880',
          'On account · 73,870',
        ]);
        await t.runAsync(
          () => repo.allocateExcessAmount(
            txn: noorReceipts().firstWhere((t) => t.onAccount),
            invoice: noorInvoice(kNoorC),
            amountPkr: 73870,
          ),
        );
        await settle(t);
        expect(payment(t).credit, 200000);
        expect(payment(t).invoiceNo, '3 invoices');
        expect(tagsOf(t).last, '$kNoorC · 73,870');
        expect(footer(t, 'CLOSING'), 'Rs 16,130');
      },
    );
  });

  testWidgets('a payment on one invoice is a line like before, with its tag; '
      'one on no invoice says On account', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample(on: {kNoorA: 15250});
        await payExample(
          on: const {},
          onAccount: 5000,
          group: 'MF-CRV-261223-201700',
          reference: '77',
        );
      },
      () async {
        final [one, none] = linesOf(t).where((l) => l.credit > 0).toList();
        expect(one.ref, 'MF-RCP-261220-0001-P15250');
        expect(one.invoiceNo, kNoorA);
        expect(one.details, startsWith('Payment $kNoorA — Al Noor Travels'));
        expect(one.payRef, '$kNoorPaid · 554821');
        expect(none.invoiceNo, 'On account');
        expect(none.payRef, 'MF-CRV-261223-201700 · 77');
        expect(tagsOf(t), ['$kNoorA · 15,250', 'On account · 5,000']);
        // On paper the same plain sentence, with the bank's reference.
        final words = await paper(t);
        if (words != null) {
          for (final said in [
            'Rs 15,250 was received by Bank Transfer, reference 554821, paid '
                'by Kamran.',
            'Rs 5,000 was received by Bank Transfer, reference 77, paid by '
                'Kamran.',
            '$kNoorA · 15,250',
            'On account · 5,000',
          ]) {
            expect(words, contains(said));
          }
        }
        // Its own window, as always.
        await press(t, find.text('Customer Receipt').first);
        expect(key('statement-entry-dialog'), findsOneWidget);
        expect(key('payment-entry-dialog'), findsNothing);
      },
    );
  });

  testWidgets('a press on the line opens the payment, a press on a tag the '
      'invoice, and the search finds the payment by each invoice', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample();
      },
      () async {
        await press(t, find.text('200,000'));
        expect(key('payment-entry-dialog'), findsOneWidget);
        await press(t, find.text('Close'));
        await press(t, key('payment-tag-$kNoorB'));
        expect(
          wordsOf(t, key('statement-entry-dialog')),
          startsWith('Invoice · $kNoorB'),
        );
        await press(t, find.text('Close'));
        await t.enterText(find.byType(TextField).last, kNoorC);
        await t.pump(const Duration(milliseconds: 400));
        await settle(t);
        expect(find.text('90,000'), findsOneWidget);
        expect(find.text('200,000'), findsOneWidget);
        expect(find.text('110,880'), findsNothing);
      },
    );
  });

  testWidgets('one service: its part of the payment, and the payment it is a '
      'part of', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await raiseNoor('MF-INV-261221-0002', 60000, dept: 'ticketing');
        await payExample(
          on: {kNoorA: 15250, kNoorB: 110880, 'MF-INV-261221-0002': 60000},
          onAccount: 13870,
        );
      },
      () async {
        expect(payment(t).credit, 200000);
        expect(payment(t).service, 'Umrah / Hajj · Air ticket');
        await press(t, key('statement-service'));
        await press(t, find.text('Air ticket').last);
        // Money on account is of no one service and stays in each.
        expect(payment(t).credit, 73870);
        expect(payment(t).ref, kNoorPaid);
        expect(tagsOf(t), [
          'MF-INV-261221-0002 · 60,000',
          'On account · 13,870',
        ]);
        expect(find.text('Part of a payment of Rs 200,000'), findsOneWidget);
        expect(footer(t, 'RECEIVED'), 'Rs 73,870');
        await press(t, find.text('73,870'));
        expect(t.widget<Text>(key('payment-entry-amount')).data, 'Rs 200,000');
        await press(t, find.text('Close'));
        final words = await paper(t);
        if (words == null) return markTestSkipped('pdftotext is not installed');
        expect(
          words,
          contains(
            'Rs 73,870 was received by Bank Transfer, reference 554821, paid '
            'by Kamran.',
          ),
        );
        expect(words, contains('Part of a payment of Rs 200,000.'));
      },
    );
  });

  // The bank and the agent have one deposit of Rs 200,000, reference 554821.
  // One of its invoices went to another account since, with its money: the
  // agent's statement has Rs 126,130 of it, and has to say so, or nobody can
  // hold it against the bank's paper.
  testWidgets('an invoice that went to another account took its money along: '
      'the line, the paper and the window say of how much it is a part', (
    t,
  ) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample();
        await moveNoorInvoice(kNoorC, gill);
      },
      () async {
        const part = 'Part of a payment of Rs 200,000';
        expect(payment(t).credit, 126130);
        expect(payment(t).partOfWords(), part);
        expect(find.text(part), findsOneWidget);
        // Whose account the rest is on is nothing for this agent's paper.
        expect(payment(t).detailsWithTags, isNot(contains('Gill')));
        expect(payment(t).detailsWithTags, isNot(contains(kNoorC)));
        expect(footer(t, 'CLOSING'), 'Rs 0');
        await press(t, find.text('126,130').last);
        expect(t.widget<Text>(key('payment-entry-amount')).data, 'Rs 126,130');
        final window = wordsOf(t, key('payment-entry-dialog'));
        expect(window, contains('$part, by Bank Transfer on 2 invoices'));
        expect(window, isNot(contains('One payment')));
        // One number has one paper: the whole payment, as the agent has it.
        final receipt = pdfWords(await handedOver(t, 'Download receipt'));
        if (receipt != null) {
          expect(receipt, contains(kNoorPaid));
          expect(receipt, contains('200,000'));
          expect(receipt, isNot(contains('126,130')));
        }
        await press(t, find.text('Close'));
        final row = (await sheet(t)).singleWhere((r) => r[2] == kNoorPaid);
        expect(row[3], contains(part));
        final words = await paper(t);
        if (words != null) {
          expect(
            words,
            contains(
              'Rs 126,130 was received by Bank Transfer, reference 554821, '
              'paid by Kamran.',
            ),
          );
          expect(words, contains('$part.'));
          expect(words, isNot(contains('Gill')));
        }
        // And the account the invoice went to.
        await t.pumpWidget(const SizedBox());
        await openStatement(t, laptop, party: gill);
        expect(payment(t).credit, 73870);
        expect(find.text(part), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      },
    );
  });

  testWidgets('one part put on another day: both lines say what they are a '
      'part of', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample();
        final a = noorReceipts().firstWhere((t) => t.amountPkr == 15250);
        store.docs['finTxns/${a.id}']!['date'] = noorPaidOn
            .subtract(const Duration(days: 1))
            .toUtc()
            .toIso8601String();
      },
      () async {
        expect(
          [
            for (final l in linesOf(t))
              if (l.credit > 0) (l.ref, l.credit, l.wholePkr),
          ],
          [
            ('MF-RCP-261220-0001-P15250', 15250, 200000),
            (kNoorPaid, 184750, 200000),
          ],
        );
        expect(find.text('Part of a payment of Rs 200,000'), findsNWidgets(2));
        expect(footer(t, 'CLOSING'), 'Rs 16,130');
      },
    );
  });

  testWidgets('a part whose words lost the number of the payment (Edit receipt '
      'before 23 December): the payment is still one line', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample();
        // The first part, whose words speak for the line, and another one.
        loseTheNumber(15250);
        loseTheNumber(110880);
      },
      () async {
        expect(
          [for (final l in linesOf(t)) (l.ref, l.debit, l.credit, l.balance)],
          [
            (kNoorA, 15250, 0, 15250),
            (kNoorB, 110880, 0, 126130),
            (kNoorC, 90000, 0, 216130),
            (kNoorPaid, 0, 200000, 16130),
          ],
        );
        expect(payment(t).payRef, '$kNoorPaid · 554821');
        await press(t, find.text('200,000'));
        expect(t.widget<Text>(key('payment-entry-amount')).data, 'Rs 200,000');
        expect(
          wordsOf(t, key('payment-entry-dialog')),
          startsWith('Payment | $kNoorPaid | '),
        );
        expect(saidOf(t, 'Balance after'), 'Rs 16,130');
        await press(t, find.text('Close'));
      },
    );
  });

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: twelve invoices keep the line low, and nothing runs '
        'over its edge', (t) async {
      final numbers = [
        for (var i = 1; i <= 12; i++) 'MF-INV-261220-01${'$i'.padLeft(2, '0')}',
      ];
      await on(
        t,
        () async {
          await seedExample();
          for (final n in numbers) {
            await raiseNoor(n, 1110880);
          }
          await payExample(on: {for (final n in numbers) n: 1110880});
        },
        () async {
          expect(payment(t).credit, 13330560);
          expect(payment(t).tags, hasLength(12));
          expect(payment(t).invoiceNo, '12 invoices');
          final line = find.byWidgetPredicate(
            (w) => w is PaymentTags && w.tags.length == 12,
          );
          await t.ensureVisible(line);
          await settle(t);
          expect(find.text('+ 9 more'), findsOneWidget);
          expect(t.getSize(line).height, lessThan(150));
          // No number and no amount is cut off.
          for (final e
              in find
                  .descendant(of: line, matching: find.byType(RichText))
                  .evaluate()) {
            final p = e.renderObject;
            if (p is RenderParagraph) {
              expect(
                p.didExceedMaxLines,
                isFalse,
                reason: p.text.toPlainText(),
              );
            }
          }
          await press(t, find.text('+ 9 more'));
          expect(key('payment-part-11'), findsOneWidget);
        },
        size: size,
      );
    });
  }

  testWidgets('a part that was voided or corrected stands for itself; the '
      'balance is what the books say', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample();
        final [a, b, _] = noorReceipts();
        store.docs['finTxns/${a.id}']!['voided'] = true;
        store.docs['finTxns/${b.id}']!['date'] = DateTime.now()
            .subtract(const Duration(days: 1))
            .toUtc()
            .toIso8601String();
      },
      () async {
        expect(
          [
            for (final l in linesOf(t))
              if (l.credit > 0) (l.ref, l.credit),
          ],
          [
            ('MF-RCP-261221-0001-P73870', 73870),
            ('MF-RCP-261220-0002-P110880', 110880),
          ],
        );
        expect(linesOf(t).last.balance, partyBalance(alNoor, txns()));
        expect(footer(t, 'CLOSING'), 'Rs 31,380');
      },
    );
  });

  testWidgets('riyals: the line has them all, and the exchange working is what '
      'it was entry by entry', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        // Three invoices of SAR 200, 1,000 and 1,100 at 75.
        for (final (i, sar) in [200, 1000, 1100].indexed) {
          store.docs['finTxns/sar$i'] = FinTxn(
            voucher: VoucherType.sale,
            date: noorPaidOn.subtract(Duration(days: 9 - i)),
            debitAccountId: kAccountsReceivableId,
            creditAccountId: 'sales_umrah',
            amountPkr: sar * 75,
            partyId: alNoor.id,
            dept: 'umrah',
            refNo: 'MF-INV-26121$i-0001',
            description: 'Invoice MF-INV-26121$i-0001 — Al Noor Travels',
            currency: 'SAR',
            fxRate: 75,
            amountFx: sar,
          ).toMap();
        }
        for (final n in noorIds.keys) {
          store.docs.removeWhere((k, d) => d['refNo'] == n);
        }
        await payExample(
          on: {kNoorA: 15200, kNoorB: 76000},
          onAccount: 60800,
          currency: 'SAR',
          fxRate: 76,
        );
      },
      () async {
        final line = payment(t);
        expect((line.credit, line.fx, line.fxRate), (152000, -2000, 76));
        expect(line.tagsFx, [200, 1000, 800]);
        // The same working, entry by entry.
        final carry = FxCarry();
        num gain = 0;
        for (final e in txns()..sort((a, b) => a.date.compareTo(b.date))) {
          final fx = e.voucher == VoucherType.sale ? e.amountFx : -e.amountFx;
          gain -= carry.apply(fx, e.amountPkr) ?? 0;
        }
        expect(gain, isNot(0));
        expect(line.fxDiff, gain);
        expect(footer(t, 'CLOSING IN SAR'), 'SAR 300');
        expect(footer(t, 'EXCHANGE GAIN'), 'Rs 2,000');

        // The paper in rupees says the riyals that came.
        var words = await paper(t);
        if (words == null) return markTestSkipped('pdftotext is not installed');
        expect(
          words,
          contains('Rs 152,000 (SAR 2,000 at 76) was received by Bank'),
        );

        // The paper in riyals as they were recorded, tags and all.
        await choosePrint(t, 'SAR as recorded');
        words = (await paper(t))!;
        expect(words, contains('SAR 2,000 was received by Bank Transfer'));
        for (final tag in [
          '$kNoorA · 200',
          '$kNoorB · 1,000',
          'On account · 800',
        ]) {
          expect(words, contains(tag));
        }
        expect(words, isNot(contains('152,000')));
        expect(closingOf(words), 'SAR 300');

        // And at a typed rate.
        await choosePrint(t, 'USD');
        await t.enterText(key('statement-print-rate'), '304');
        await settle(t);
        words = await paper(t);
        expect(
          words,
          contains('USD 500 (SAR 2,000 at 76) was received by Bank Transfer'),
        );
        expect(words, contains('$kNoorA · 50 '));
        expect(words, contains('On account · 200 '));
      },
    );
  });

  testWidgets('Excel: one row of Rs 200,000 with the invoices in Details', (
    t,
  ) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample();
      },
      () async {
        final rows = await sheet(t);
        final row = rows.singleWhere((r) => r[2] == kNoorPaid);
        expect(row[5], '200000');
        for (final said in [
          'Payment received — Al Noor Travels via Bank Transfer · Ref: 554821',
          '$kNoorA · 15,250',
          '$kNoorB · 110,880',
          '$kNoorC · 73,870',
        ]) {
          expect(row[3], contains(said));
        }
        expect(num.parse(row[6]), 16130);
        expect(
          [
            for (final r in rows)
              if (r[4] == '15250' || r[5] == '15250') r[2],
          ],
          [kNoorA],
          reason: 'the invoice itself, and no receipt of 15,250',
        );
      },
    );
  });

  testWidgets('the paper: one entry, one sentence, the invoices in small '
      'boxes', (t) async {
    await on(
      t,
      () async {
        await seedExample();
        await payExample();
      },
      () async {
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
            'Payment received Rs 200,000 was received by Bank Transfer, '
            'reference 554821, paid by Kamran.',
          ),
        );
        for (final tag in [
          '$kNoorA · 15,250',
          '$kNoorB · 110,880',
          '$kNoorC · 73,870',
        ]) {
          expect(words, contains(tag));
        }
        expect(words, contains('− Rs 200,000'));
        expect(words, isNot(contains('− Rs 15,250')));
        expect(words, isNot(contains('MF-RCP-')));
      },
    );
  });

  for (final (what, sar) in [('rupees', false), ('riyals', true)]) {
    testWidgets('any account in $what: its lines come to what its entries come '
        'to, line by line and in all', (t) async {
      for (var seed = 1; seed <= 12; seed++) {
        final ledger = _anyLedger(Random(seed), sar: sar);
        await pumpStatement(t, alNoor, ledger);
        final live = [
          for (final e in ledger)
            if (!e.voided && e.approved) e,
        ]..sort((a, b) => a.date.compareTo(b.date));
        num sum(Iterable<num> all) => money2(all.fold<num>(0, (a, b) => a + b));
        num came(FinTxn e) => partySignedAmount(alNoor, e);
        final lines = linesOf(t);
        final reason = 'ledger $seed';
        expect(lines, hasLength(ledgerRows(live).length), reason: reason);
        expect(lines.length, lessThan(live.length), reason: reason);
        expect(
          (sum(lines.map((l) => l.debit)), sum(lines.map((l) => l.credit))),
          (
            sum(live.map((e) => max(0, came(e)))),
            sum(live.map((e) => max(0, -came(e)))),
          ),
          reason: reason,
        );
        num balance = 0;
        for (final l in lines) {
          balance += l.debit - l.credit;
          expect(l.balance, closeTo(balance, .001), reason: reason);
          if (l.tags.isNotEmpty) {
            expect(
              sum(l.tags.map((t) => t.amountPkr)),
              money2(l.credit),
              reason: reason,
            );
          }
        }
        expect(money2(balance), money2(partyBalance(alNoor, ledger)));
        if (sar) {
          final carry = FxCarry();
          expect(
            (
              sum(lines.map((l) => l.fx ?? 0)),
              sum(lines.map((l) => l.fxDiff ?? 0)),
            ),
            (
              sum(live.map((e) => came(e) > 0 ? e.amountFx : -e.amountFx)),
              sum(
                live.map(
                  (e) =>
                      -(carry.apply(
                            came(e) > 0 ? e.amountFx : -e.amountFx,
                            came(e).abs(),
                          ) ??
                          0),
                ),
              ),
            ),
            reason: reason,
          );
        }
        await t.pumpWidget(const SizedBox());
      }
    });
  }

  test('a payment over 130 invoices prints, every one of them', () async {
    final tags = [
      for (var i = 1; i <= 130; i++)
        (number: 'MF-INV-261220-${1000 + i}', amountPkr: 1000 + i),
    ];
    final bytes = await buildPartyStatementPdfBytes(
      party: alNoor,
      from: DateTime(2026, 12),
      to: DateTime(2026, 12, 31),
      scopeLabel: 'All services',
      opening: 0,
      lines: [
        StatementLine(
          date: DateTime(2026, 12, 23),
          voucherLabel: 'Customer Receipt',
          ref: kNoorPaid,
          details:
              'Payment received — Al Noor Travels via Bank Transfer · Ref: 5',
          debit: 0,
          credit: 138515,
          balance: -138515,
          payment: true,
          tags: tags,
        ),
      ],
      aging: const [0, 0, 0, 0],
    );
    final words = pdfWords(bytes);
    if (words == null) return markTestSkipped('pdftotext is not installed');
    for (final x in tags) {
      expect(words, contains(paymentTagText(x)));
    }
  });
}
