// What the first pictures of money on account showed (owner, 23 Dec 2026):
// the agent's name twice on his receipt, the console's own mark "AUTO" on the
// statement that goes to him, the receipt's number under "Invoice no.", two
// words for rupees in one window, a receipt number broken in two, and a
// message that used half of its bar. One case for each, over the console's
// real repository on the in-memory database.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_payment.dart' show kOnAccountLine;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';
import 'package:mavensfly/features/admin/receive_payment_dialog.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';
import 'support/statement_bench.dart'
    show
        giveTheBrowserBack,
        loadPaper,
        paper,
        pdfWords,
        pumpStatement,
        sheet,
        standInForTheBrowser;

/// Rs 80,000 of Gill Travel: Rs 50,000 on the invoice, the rest stays.
const _mixed = 'MF-CRV-261222-101500';

/// Rs 20,000 of Gill Travel, all on account.
const _alone = 'MF-CRV-261222-113000';

/// Lately, so that the statement's own period holds it whatever the day of
/// the run.
final _day = DateTime.now().subtract(const Duration(days: 3));

late String _invoice;

/// What the desk was given to print for the payment on both.
late InvoiceDoc _given;

Future<List<InvoiceDoc>> _pay(
  String group, {
  num onInvoice = 0,
  required num onAccount,
}) => repo.recordCombinedPayment(
  [if (onInvoice > 0) (invoice: inv(_invoice), amountPkr: onInvoice)],
  group: group,
  method: 'Bank Transfer',
  paidAt: _day,
  reference: 'HBL-9',
  receivedPkr: onInvoice + onAccount,
  onAccount: (account: gill, amountPkr: onAccount),
);

Future<void> _seed() async {
  seed();
  _invoice = await secondInvoice(number: kInv, unitPkr: 50000);
  _given = combinedReceiptDoc(
    _mixed,
    await _pay(_mixed, onInvoice: 50000, onAccount: 30000),
  );
  await _pay(_alone, onAccount: 20000);
}

List<InvoiceDoc> _documents() => [
  for (final e in store.col('invoices')) inv(e.key.split('/').last),
];

InvoiceDoc _receiptOf(String name, String agency) => InvoiceDoc(
  number: _alone,
  kind: 'receipt',
  onAccount: true,
  partyType: 'b2b',
  customerName: name,
  agencyName: agency,
  phone: gill.phone,
  dept: Department.accounts.id,
  items: const [InvoiceItem(title: kOnAccountLine, unitPkr: 20000)],
  paidPkr: 20000,
  status: 'paid',
);

/// The words of a paper and where each stands, in points from the left, or
/// null where pdftotext is not installed.
List<({String word, ({double left, double right, double height}) at})>? _placed(
  List<int> bytes,
) {
  final f = File(
    '${Directory.systemTemp.createTempSync('mf-words').path}/p.pdf',
  )..writeAsBytesSync(bytes);
  try {
    final r = Process.runSync('pdftotext', ['-bbox', f.path, '-']);
    if (r.exitCode != 0) return null;
    return [
      for (final m in RegExp(
        r'<word xMin="([\d.]+)" yMin="([\d.]+)" xMax="([\d.]+)" '
        r'yMax="([\d.]+)">([^<]*)</word>',
      ).allMatches('${r.stdout}'))
        (
          word: m[5]!,
          at: (
            left: double.parse(m[1]!),
            right: double.parse(m[3]!),
            height: double.parse(m[4]!) - double.parse(m[2]!),
          ),
        ),
    ];
  } catch (_) {
    return null;
  } finally {
    f.parent.deleteSync(recursive: true);
  }
}

int _times(String words, String what) =>
    RegExp(RegExp.escape(what)).allMatches(words).length;

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
    await loadPaper();
  });

  group('the receipt names who paid', () {
    test('once, and his agency under it when that says something else', () {
      expect(agencyLine(_receiptOf('Gill Travel', 'Gill Travel')), '');
      expect(agencyLine(_receiptOf('Gill Travel', ' GILL  travel ')), '');
      expect(agencyLine(_receiptOf('Gill Travel', '')), '');
      expect(
        agencyLine(_receiptOf('Bilal Ahmed', 'Gill Travel')),
        'Gill Travel',
      );
    });

    test('as it is printed, on account and with invoices', () async {
      await _seed();
      for (final (what, doc, names) in [
        ('all on account', inv(_alone), 1),
        ('invoices and the rest', _given, 1),
        ('another agency', _receiptOf('Bilal Ahmed', 'Gill Travel'), 1),
      ]) {
        final words = pdfWords(await buildInvoicePdfBytes(doc));
        if (words == null) return markTestSkipped('pdftotext is not installed');
        // Read twice: across the page, and as it was written.
        expect(_times(words, 'Gill Travel'), names * 2, reason: what);
      }
    });
  });

  group('the statement', () {
    setUp(_seed);
    setUp(standInForTheBrowser);
    tearDown(giveTheBrowserBack);

    /// Money that stayed on the account when its invoice was deleted, and an
    /// entry the console posted by itself.
    List<FinTxn> older() => [
      FinTxn(
        id: 'off1',
        voucher: VoucherType.receipt,
        date: _day,
        debitAccountId: kBankId,
        creditAccountId: kAccountsReceivableId,
        amountPkr: 7000,
        partyId: gill.id,
        refNo: 'MF-RCP-261201-0009-P1250000-2',
        offInvoice: 'MF-INV-261201-0009',
        description:
            'AUTO · Payment on account — Gill Travel via Bank Transfer · Ref: '
            'HBL-1 · was on MF-INV-261201-0009',
      ),
      FinTxn(
        id: 'adv1',
        voucher: VoucherType.receipt,
        date: _day,
        debitAccountId: kBankId,
        creditAccountId: kAccountsReceivableId,
        amountPkr: 5000,
        partyId: gill.id,
        invoiceId: _invoice,
        refNo: '$kInv-ADV',
        description: 'AUTO · Advance on $kInv — Gill Travel',
      ),
    ];

    Future<void> open(WidgetTester t, {double width = 1500}) => pumpStatement(
      t,
      gill,
      [...txns(), ...older()],
      invoices: _documents(),
      width: width,
    );

    testWidgets('the console\'s own mark is on no line of it: not on the '
        'screen, not in Excel, not on paper', (t) async {
      await open(t);
      // Money on account alone, twice; and the payment that was one for the
      // invoice and the account together is one line (owner, 23 Dec 2026).
      expect(find.textContaining('Payment on account — '), findsNWidgets(2));
      expect(find.textContaining('Payment received — '), findsOneWidget);
      expect(find.textContaining('Advance on $kInv'), findsOneWidget);
      expect(find.textContaining('AUTO'), findsNothing);
      expect([
        for (final tip in t.widgetList<Tooltip>(find.byType(Tooltip)))
          if ((tip.message ?? '').contains('AUTO')) tip.message,
      ], isEmpty);

      final rows = await sheet(t);
      expect([
        for (final r in rows)
          if (r.join(' ').contains('Payment on account — ')) r,
      ], hasLength(2));
      expect([
        for (final r in rows)
          if (r.join(' ').contains('Payment received — ')) r[5],
      ], ['80000']);
      expect([
        for (final r in rows)
          if (r.join(' ').contains('AUTO')) r,
      ], isEmpty);

      final words = await paper(t);
      if (words != null) {
        // Each payment in one plain sentence, and where it went.
        for (final said in [
          'Rs 80,000 was received by Bank Transfer, reference HBL-9.',
          '$kInv · 50,000',
          'On account · 30,000',
          'Rs 20,000 was received by Bank Transfer, reference HBL-9.',
          'On account · 20,000',
          'Rs 7,000 was received by Bank Transfer, reference HBL-1.',
        ]) {
          expect(words, contains(said));
        }
        expect(words, isNot(contains('AUTO')));
      }

      // Nor in the window a line opens.
      await t.tap(find.textContaining('Payment on account — ').first);
      await t.pumpAndSettle();
      expect(key('statement-entry-dialog'), findsOneWidget);
      expect(find.textContaining('AUTO'), findsNothing);
    });

    for (final (where, width) in [('phone', 390.0), ('laptop', 1500.0)]) {
      testWidgets('$where: money on account says On account under Invoice '
          'no., and its number stands under Payment ref', (t) async {
        await open(t, width: width);
        expect(find.text('On account'), findsNWidgets(2));
        expect(find.text('1 invoice + on account'), findsOneWidget);
        for (final number in [
          _mixed,
          _alone,
          'MF-RCP-261201-0009-P1250000-2',
        ]) {
          expect(find.text(number), findsNothing);
        }
        expect(find.text('$_alone · HBL-9'), findsOneWidget);
        // It named only the bank's reference, and the number was lost.
        expect(
          find.text('MF-RCP-261201-0009-P1250000-2 · HBL-1'),
          findsOneWidget,
        );
        // An invoice's own money names the invoice, as before.
        expect(find.text(kInv), findsAtLeastNWidgets(2));
      });
    }

    testWidgets('no receipt number is broken in two on the paper', (t) async {
      await open(t);
      final words = await paper(t);
      if (words == null) return markTestSkipped('pdftotext is not installed');
      final share = _documents().firstWhere((d) => d.relatedNumber == kInv);
      for (final number in [
        _mixed,
        _alone,
        '$kInv-ADV',
        'MF-RCP-261201-0009-P1250000-2',
      ]) {
        expect(words, contains('Customer Receipt $number '), reason: number);
      }
      // The invoice's part of the payment has no line and no number of its own.
      expect(words, isNot(contains(share.number)));
    });

    test('a long number keeps to its own column, in smaller letters', () async {
      const long = 'MF-RCP-20261220-0001-P1250000-2';
      final bytes = await buildPartyStatementPdfBytes(
        party: gill,
        from: DateTime(2026, 12),
        to: DateTime(2026, 12, 31),
        scopeLabel: 'All services',
        opening: 0,
        lines: [
          for (final number in [long, _mixed])
            StatementLine(
              date: DateTime(2026, 12, 22),
              voucherLabel: 'Customer Receipt',
              ref: number,
              details: 'Sentence beside $number',
              debit: 0,
              credit: 1000,
              balance: -1000,
            ),
        ],
        aging: const [0, 0, 0, 0],
      );
      final words = _placed(bytes);
      if (words == null) return markTestSkipped('pdftotext is not installed');
      ({double left, double right, double height}) of(String word) =>
          words.firstWhere((w) => w.word == word).at;
      for (final number in [long, _mixed]) {
        expect(
          of(number).right,
          lessThan(of('Sentence').left),
          reason: '$number runs into the sentence',
        );
      }
      expect(of(long).height, lessThan(of(_mixed).height));
      expect(of(long).height, greaterThan(of(_mixed).height * .65));
    });
  });

  group('Receive payment', () {
    /// The window over Gill Travel's books, opened by [door].
    Future<void> onBooks(
      WidgetTester t,
      Size size,
      Future<void> Function() body, {
      AdminRepo? writer,
      double textScale = 1,
      Widget Function(BuildContext context)? door,
    }) async {
      windowSize(t, size);
      t.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await FakeServer().run(() async {
        await t.runAsync(() async {
          seed();
          _invoice = await secondInvoice(number: kInv, unitPkr: 50000);
        });
        await t.pumpWidget(
          consoleWindows(
            Consumer(
              builder: (context, ref, _) {
                ref.watch(invoicesProvider);
                ref.watch(finTxnsProvider);
                return Center(
                  child:
                      door?.call(context) ??
                      FilledButton(
                        onPressed: () => showCombinedReceipt(context),
                        child: const Text('Open it'),
                      ),
                );
              },
            ),
            writer: writer,
          ),
        );
        await settle(t);
        await press(t, find.text('Open it'));
        await body();
        await t.pump(const Duration(seconds: 11));
        await settle(t);
        await t.pumpWidget(const SizedBox());
      });
    }

    /// Every amount in rupees that is not written with the word Rs.
    List<String> otherWords(WidgetTester t) => [
      for (final said in wordsOf(t).split(' | '))
        if (RegExp(r'PKR\s+[\d—]').hasMatch(said)) said,
      for (final box in t.widgetList<TextField>(find.byType(TextField)))
        if ((box.decoration?.prefixText ?? '').trim() == 'PKR')
          'the box ${box.decoration?.labelText}',
    ];

    Future<void> type(WidgetTester t, String amount) async {
      await t.enterText(key('combined-amount'), amount);
      await settle(t);
      await t.enterText(key('combined-reference'), 'HBL-22');
      await settle(t);
    }

    testWidgets('one word for rupees: in the list, the form, the question and '
        'the message', (t) async {
      await onBooks(t, laptop, () async {
        expect(
          wordsOf(t, key('combined-account-a:AG1')),
          contains('| Rs 50,000'),
        );
        expect(otherWords(t), isEmpty);
        await press(t, key('combined-account-a:AG1'));
        expect(
          wordsOf(t, key('combined-row-$_invoice')),
          contains('owes Rs 50,000 of 50,000'),
        );
        await type(t, '80000');
        expect(otherWords(t), isEmpty);
        await press(t, key('combined-post'));
        expect(
          wordsOf(t, find.byType(AlertDialog)),
          startsWith(
            'Post this payment? | Rs 80,000 from Gill Travel by Bank '
            'Transfer into Bank Account on ',
          ),
        );
        expect(
          wordsOf(t, key('combined-share-of-$_invoice')),
          '$kInv | Rs 50,000',
        );
        expect(
          wordsOf(t, key('combined-share-on-account')),
          'On account (advance) | Rs 30,000',
        );
        expect(otherWords(t), isEmpty);
        await press(t, key('combined-confirm'));
        expect(
          bar(t),
          startsWith(
            'Rs 80,000 received into Bank Account: Rs 50,000 on 1 invoice '
            'and Rs 30,000 on account.',
          ),
        );
      });
    });

    testWidgets('and in the form on one invoice', (t) async {
      await onBooks(
        t,
        laptop,
        door: (context) => FilledButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => ReceivePaymentForm(invoice: inv(_invoice)),
          ),
          child: const Text('Open it'),
        ),
        () async {
          await t.enterText(key('receive-amount'), '20000');
          await settle(t);
          expect(otherWords(t), isEmpty);
          expect(
            t.widget<Text>(key('receive-balance-after')).data,
            'Rs 30,000',
          );
        },
      );
    });

    /// On how many lines [words] stands in the message.
    int linesOf(WidgetTester t, String words) {
      final p = t.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.byWidgetPredicate(
            (w) => w is RichText && w.text.toPlainText().contains(words),
          ),
        ),
      );
      final at = p.text.toPlainText().indexOf(words);
      return {
        for (final b in p.getBoxesForSelection(
          TextSelection(baseOffset: at, extentOffset: at + words.length),
        ))
          b.top.round(),
      }.length;
    }

    Future<void> post(WidgetTester t, String amount) async {
      await press(t, key('combined-account-a:AG1'));
      await type(t, amount);
      await press(t, key('combined-post'));
      await press(t, key('combined-confirm'));
    }

    String number() => _documents()
        .where((d) => d.kind == 'receipt' && d.onAccount)
        .last
        .number;

    for (final (where, size, scale) in [
      ('phone', phone, 1.0),
      ('the smallest phone at large text', const Size(360, 640), 1.3),
    ]) {
      testWidgets('$where: the message takes the width of its bar, the number '
          'stands whole, and the button goes under the words', (t) async {
        await onBooks(t, size, textScale: scale, () async {
          await post(t, '80000');
          expect(t.takeException(), isNull);
          final box = t.getRect(find.byType(SnackBar));
          final said = t.getRect(find.textContaining('received into'));
          final button = t.getRect(find.text('Print receipt'));
          // The bar stands 15 px from the sides, its words 16 px inside it.
          expect(said.width, greaterThan(size.width - 70));
          expect(linesOf(t, number()), 1);
          final last = t.getRect(
            find.descendant(
              of: find.byType(SnackBar),
              matching: find.textContaining('Receipt MF-CRV-'),
            ),
          );
          expect(last.left, greaterThanOrEqualTo(box.left + 15));
          expect(last.right, lessThanOrEqualTo(size.width - 15));
          expect(button.top, greaterThanOrEqualTo(last.bottom - 1));
          expect(button.right, lessThanOrEqualTo(size.width - 15));
          expect(button.bottom, lessThanOrEqualTo(size.height));
        });
      });
    }

    testWidgets('laptop: one line, and the button beside it', (t) async {
      await onBooks(t, laptop, () async {
        await post(t, '80000');
        final said = t.getRect(find.textContaining('received into'));
        final whole = t.getRect(find.textContaining('Receipt MF-CRV-'));
        final button = t.getRect(find.text('Print receipt'));
        expect(whole.center.dy, closeTo(said.center.dy, 2));
        expect(button.center.dy, closeTo(said.center.dy, 2));
        expect(button.left, greaterThan(whole.right));
        expect(linesOf(t, number()), 1);
      });
    });

    testWidgets('the message of the next payment takes the place of the last '
        'one, whose receipt it would have printed', (t) async {
      await onBooks(t, laptop, () async {
        await post(t, '80000');
        expect(bar(t), startsWith('Rs 80,000 received'));
        // A payment's number is made from the second it is asked in, and what
        // the same login sends under the same number is the same payment sent
        // again. A fast machine comes here within that second.
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1010)),
        );
        await press(t, find.text('Open it'));
        await press(t, key('combined-account-p:AG1'));
        await type(t, '7000');
        await press(t, key('combined-post'));
        await press(t, key('combined-confirm'));
        expect(find.byType(SnackBar), findsOneWidget);
        expect(bar(t), startsWith('Rs 7,000 received'));
      });
    });
  });
}
