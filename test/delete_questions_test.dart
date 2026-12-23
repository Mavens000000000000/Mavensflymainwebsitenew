// The delete and cancel questions tell the truth, and the refusals name a
// place that exists (release 24, screens review: major 1 as far as the
// questions go, minors 6 and 21; papers review: minor 18). The words alone
// first, then the real repository on the in-memory database, in the
// console's own look, on a phone and a laptop.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _rcp = 'MF-RCP-261219-0001';
const _two = 'MF-INV-261220-0002';

FinTxn _entry(
  String ref,
  VoucherType voucher,
  num amount, {
  String debit = 'bank',
  String credit = 'ar_agents',
}) => FinTxn(
  id: ref,
  voucher: voucher,
  date: DateTime(2026, 12, 21),
  debitAccountId: debit,
  creditAccountId: credit,
  amountPkr: amount,
  partyId: 'AG1',
  refNo: ref,
);

InvoiceDoc _invoice({num paidPkr = 0, String status = 'unpaid'}) => InvoiceDoc(
  id: 'inv1',
  number: kInv,
  partyType: 'b2b',
  agentId: 'AG1',
  customerName: 'Gill Travel',
  phone: '0300-7777777',
  dept: 'umrah',
  items: const [InvoiceItem(title: 'Umrah package x 2', unitPkr: 300000)],
  paidPkr: paidPkr,
  status: status,
  paymentMethod: 'Bank Transfer',
);

final _ceo = AdminRepo(ceo);

void main() {
  group('the words alone', () {
    final receipt = _entry(_rcp, VoucherType.receipt, 100000);
    final refund = _entry(
      '$kInv-REFUND',
      VoucherType.payment,
      100000,
      debit: 'ar_agents',
      credit: 'bank',
    );

    test('what was paid back is read from the refund entries', () {
      expect(refundedPkrOf(kInv, [receipt, refund]), 100000);
      // The money stood in two accounts: two refund entries.
      final second = _entry(
        '$kInv-REFUND-2',
        VoucherType.payment,
        40000,
        debit: 'ar_agents',
        credit: 'cash',
      );
      expect(refundedPkrOf(kInv, [receipt, refund, second]), 140000);
      // A voided refund, and another invoice's, do not count.
      final voided = FinTxn.fromMap('v', {...refund.toMap(), 'voided': true});
      expect(refundedPkrOf(kInv, [receipt, voided]), 0);
      expect(refundedPkrOf(_two, [receipt, refund]), 0);
    });

    test('a cancelled and refunded invoice: the receipt and the refund '
        'stay', () {
      final q = invoiceDeleteWords(
        _invoice(paidPkr: 100000, status: 'cancelled'),
        [receipt, refund],
      );
      expect(
        q.words,
        '$kInv was cancelled and Rs 100,000 was paid back. Deleting it '
        'removes the invoice and its sale and tax entries. The receipt and '
        'the refund stay in the books, so the account and the bank do not '
        'change.',
      );
      expect(q.note, isNull);
    });

    test('a partly paid invoice: its receipts stay as a credit', () {
      // A Rs 20,000 advance goes with the invoice; the Rs 40,000 receipt
      // stays (papers review, minor 18).
      final advance = _entry('$kInv-ADV', VoucherType.receipt, 20000);
      final forty = _entry(_rcp, VoucherType.receipt, 40000);
      final q = invoiceDeleteWords(
        _invoice(paidPkr: 60000, status: 'partial'),
        [advance, forty],
      );
      expect(
        q.words,
        startsWith(
          'This is permanent. The document AND the ledger entries it '
          'auto-posted are removed together',
        ),
      );
      expect(
        q.note,
        "Its receipts stay in the books as a credit of Rs 40,000 on Gill "
        "Travel's account: each receipt is a separate document in this list "
        'and stays until you delete it too.',
      );
      // Without the ledger, Paid is the nearest figure.
      expect(
        invoiceDeleteWords(
          _invoice(paidPkr: 60000, status: 'partial'),
          null,
        ).note,
        contains('a credit of Rs 60,000'),
      );
      // Nothing received: nothing stays.
      expect(invoiceDeleteWords(_invoice(), const []).note, isNull);
      // Cancelled, but nothing was paid back: the receipt is a credit.
      expect(
        invoiceDeleteWords(_invoice(paidPkr: 40000, status: 'cancelled'), [
          forty,
        ]).note,
        contains('a credit of Rs 40,000'),
      );
    });

    test('the cancel question writes the refund with Rs and separators', () {
      expect(
        cancelQuestionText(_invoice(paidPkr: 250000, status: 'partial')),
        'Its sale vouchers are voided and a refund of Rs 250,000 is posted '
        'back to Gill Travel (Accounts Receivable › Bank Account), dated '
        'today. The receipt for the money received stays on the record.',
      );
      // With the refund plan, each account is named.
      expect(
        cancelQuestionText(
          _invoice(paidPkr: 100000, status: 'partial'),
          refunds: [
            (account: 'Bank Account', amountPkr: 60000),
            (account: 'Cash in Hand', amountPkr: 40000),
          ],
        ),
        'Its sale vouchers are voided and the money received is paid back to '
        'Gill Travel (Accounts Receivable), dated today: Rs 60,000 from Bank '
        'Account and Rs 40,000 from Cash in Hand. The receipts for the money '
        'received stay on the record.',
      );
      expect(
        cancelQuestionText(_invoice()),
        'Its ledger vouchers are voided. The document stays on file marked '
        'CANCELLED.',
      );
    });

    test('the refusals name the way to Take off as it is', () {
      final applied = appliedToInvoice(kInv, [
        FinTxn.fromMap('onacc1', {
          ...onAccount().toMap(),
          'invoiceAllocations': [
            {'invoiceNumber': kInv, 'amountPkr': 150000},
          ],
        }),
      ]);
      expect(
        deleteLockText(kInv, applied),
        '$kInv cannot be deleted yet: Rs 150,000 from $kOnAccount is applied '
        'to it with Excess Amount. Take it off first: open Invoices, press '
        "the row of $kInv (not Open), then the line 'Applied with Excess "
        "Amount', then Take off. Then delete.",
      );
      // A receipt left on account and applied to another invoice.
      final left = FinTxn.fromMap('left', {
        ...onAccount(amountPkr: 100000).toMap(),
        'refNo': '$_rcp-P100000',
        'offInvoice': kInv,
        'invoiceAllocations': [
          {'invoiceNumber': _two, 'amountPkr': 100000},
        ],
      });
      expect(
        voidLockText(left, [
          (invoiceNumber: _two, amountPkr: 100000),
        ], delete: true),
        '$_rcp-P100000 cannot be deleted yet: Rs 100,000 of it is applied to '
        'invoice $_two with Excess Amount. Take it off that invoice first, '
        'then delete it. Otherwise the invoice would keep showing money that '
        'was never received. To take it off: open Invoices, press the row of '
        "$_two (not Open), then the line 'Applied with Excess Amount', then "
        'Take off.',
      );
    });
  });

  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  /// The CEO's Invoices screen over Gill Travel's books after [before].
  Future<void> onBooks(
    WidgetTester t,
    Size size, {
    required Future<void> Function() before,
    required Future<void> Function() body,
  }) async {
    windowSize(t, size);
    await FakeServer({
      '/admin/books': {'approvalLimitPkr': 100000000, 'canApprove': true},
    }).run(() async {
      await t.runAsync(before);
      await t.pumpWidget(
        consoleWindows(const AdminInvoicesSection(), me: ceo, writer: _ceo),
      );
      await settle(t);
      await body();
      await t.pump(const Duration(seconds: 11));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  Future<void> openInvoice(WidgetTester t, Size size) => press(
    t,
    (size == phone ? find.text('Open') : find.byTooltip('Open')).first,
  );

  /// Presses Delete on the list's rows until the question is about the
  /// invoice (the receipt has a row too). The question's words.
  Future<String> askDeleteInvoiceFromList(WidgetTester t) async {
    final rows = find.byTooltip('Delete');
    for (var i = 0; i < rows.evaluate().length; i++) {
      await press(t, rows.at(i));
      final asked = wordsOf(t, find.byType(AlertDialog).last);
      if (asked.startsWith('Delete invoice ')) return asked;
      await press(t, find.text('Keep it').last);
    }
    fail('no row asked about the invoice');
  }

  /// The receipt's own row and its Delete: with its invoice in the list a
  /// receipt sits inside the invoice's row, so the Type filter is set to
  /// Receipts first. The question's words.
  Future<String> askDeleteReceiptFromList(WidgetTester t) async {
    await press(t, key('invoice-type-filter'));
    await press(t, find.text('Type: Receipts').last);
    final rows = find.byTooltip('Delete');
    expect(rows, findsOneWidget);
    await press(t, rows);
    return wordsOf(t, find.byType(AlertDialog).last);
  }

  /// Opens the receipt's window the way the list offers it: the invoice's
  /// row (not Open), then the receipt's line inside it.
  Future<void> openReceipt(WidgetTester t) async {
    await press(t, find.text('Gill Travel').first);
    await press(t, key('invoice-peek-receipt-$_rcp-P100000'));
    expect(
      wordsOf(t, find.byType(AlertDialog).last),
      startsWith('Official Receipt | RECEIPT'),
    );
  }

  // Two invoices under one number (from before numbers were given one by
  // one), and a receipt whose entry carries only the number: Paid is left
  // alone on both, and the deletion says so where the person is looking
  // (papers review, minor 19; the note used to be only logged).
  const twinsNote =
      '2 invoices carry the number $kInv and 2 of them are on the account of '
      'Gill Travel, so Paid was left as it is on all of them.';

  /// Steps 1 to 4, then a second invoice under the same number on the same
  /// account, and the receipt's entry made an older one that carries only
  /// the number. The first invoice's id.
  Future<String> twinsUnderOneNumber() async {
    final id = await stepsOneToFour();
    store.docs['invoices/twin'] = {...store.docs['invoices/$id']!};
    final own = live('$_rcp-P100000').single;
    store.docs['finTxns/${own.id}']!.remove('invoiceId');
    expect(inv(id).paidPkr, 250000);
    return id;
  }

  /// The receipt and its entry are gone; Paid stands as it was on both.
  void expectTwinsLeftAlone(String id) {
    expect(inv(id).paidPkr, 250000);
    expect(inv('twin').paidPkr, 250000);
    expect(live('$_rcp-P100000'), isEmpty);
    expect(
      store.col('invoices').where((e) => e.value['kind'] == 'receipt'),
      isEmpty,
    );
  }

  for (final (w, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets('$w: deleting a partly paid invoice says that its receipt '
        'stays as a credit, in the list and in the window', (t) async {
      late String id;
      await onBooks(
        t,
        size,
        before: () async {
          id = await stepsOneToFour();
          // Only the Rs 100,000 receipt is on it.
          await _ceo.takeOffExcessAllocation(
            txn: txn('onacc1'),
            invoice: inv(id),
          );
          expect(inv(id).paidPkr, 100000);
        },
        body: () async {
          const credit =
              "Its receipts stay in the books as a credit of Rs 100,000 on "
              "Gill Travel's account: each receipt is a separate document in "
              'this list and stays until you delete it too.';
          final asked = await askDeleteInvoiceFromList(t);
          expect(asked, contains('This is permanent.'));
          expect(asked, isNot(contains('was cancelled')));
          expect(t.widget<Text>(key('delete-note')).data, credit);
          debugPrint(
            'DELETE QUESTION ${size.width.round()} px: window at '
            '${t.getRect(find.byType(AlertDialog).last)}, the bold line at '
            '${t.getRect(key('delete-note'))}, Delete at '
            '${t.getRect(find.widgetWithText(FilledButton, 'Delete').last)}',
          );
          await press(t, find.text('Keep it').last);

          await openInvoice(t, size);
          await press(t, find.widgetWithText(TextButton, 'Delete').last);
          expect(t.widget<Text>(key('confirm-note')).data, credit);
          expect(
            wordsOf(t, find.byType(AlertDialog).last),
            contains('This is permanent.'),
          );
          await press(t, find.widgetWithText(TextButton, 'Cancel').last);
          expect(store.docs.containsKey('invoices/$id'), isTrue);
        },
      );
    });

    testWidgets('$w: deleting a cancelled and refunded invoice says that '
        'the receipt and the refund stay', (t) async {
      late String id;
      await onBooks(
        t,
        size,
        before: () async {
          id = await stepsOneToFour();
          await _ceo.takeOffExcessAllocation(
            txn: txn('onacc1'),
            invoice: inv(id),
          );
          await _ceo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 100000);
          expect(inv(id).status, 'cancelled');
          expect(refundedPkrOf(kInv, txns()), 100000);
          expect(bank(), 150000);
        },
        body: () async {
          const truth =
              '$kInv was cancelled and Rs 100,000 was paid back. Deleting it '
              'removes the invoice and its sale and tax entries. The receipt '
              'and the refund stay in the books, so the account and the bank '
              'do not change.';
          final asked = await askDeleteInvoiceFromList(t);
          expect(asked, contains(truth));
          expect(asked, isNot(contains('receivables and revenue go back')));
          expect(key('delete-note'), findsNothing);
          await press(t, find.text('Keep it').last);

          await openInvoice(t, size);
          await press(t, find.widgetWithText(TextButton, 'Delete').last);
          expect(wordsOf(t, find.byType(AlertDialog).last), contains(truth));
          expect(key('confirm-note'), findsNothing);
          // Deleted: the refund and the receipt are still in the ledger.
          await press(t, find.widgetWithText(FilledButton, 'Delete').last);
          await settle(t, 20);
          expect(store.docs.containsKey('invoices/$id'), isFalse);
          expect(refundedPkrOf(kInv, txns()), 100000);
          expect(live('$_rcp-P100000'), hasLength(1));
          expect(bank(), 150000);
        },
      );
    });

    testWidgets('$w: the way the refusals name exists: the row, not Open', (
      t,
    ) async {
      late String id;
      await onBooks(
        t,
        size,
        before: () async => id = await stepsOneToFour(),
        body: () async {
          // Open: no such line and no Take off.
          await openInvoice(t, size);
          final window = wordsOf(t, find.byType(AlertDialog).last);
          expect(window, isNot(contains('with Excess Amount')));
          expect(window, isNot(contains('Take off')));
          // Its Delete is refused with the way, on top of the window.
          await press(t, find.widgetWithText(TextButton, 'Delete').last);
          await press(t, find.widgetWithText(FilledButton, 'Delete').last);
          expect(
            wordsOf(t, key('refusal')),
            'Not done | $kInv cannot be deleted yet: Rs 150,000 from '
            '$kOnAccount is applied to it with Excess Amount. Take it off '
            'first: open Invoices, press the row of $kInv (not Open), then '
            "the line 'Applied with Excess Amount', then Take off. Then "
            'delete. | OK',
          );
          await press(t, find.widgetWithText(FilledButton, 'OK'));
          await press(t, find.widgetWithText(TextButton, 'Close').last);
          expect(store.docs.containsKey('invoices/$id'), isTrue);

          // The row: the line is there and opens the window with Take off.
          await press(t, find.text('Gill Travel').first);
          final line = key('invoice-peek-applied-onacc1');
          expect(line, findsOneWidget);
          expect(wordsOf(t, line), contains('Applied with Excess Amount'));
          await press(t, line);
          expect(key('excess-takeoff-onacc1'), findsOneWidget);
          expect(find.text('Take off'), findsOneWidget);
        },
      );
    });

    testWidgets('$w: the cancel question writes the refund with separators', (
      t,
    ) async {
      await onBooks(
        t,
        size,
        before: stepsOneToFour,
        body: () async {
          await openInvoice(t, size);
          await press(
            t,
            find.widgetWithText(TextButton, 'Cancel invoice').last,
          );
          expect(
            wordsOf(t, find.byType(AlertDialog).last),
            contains(
              'a refund of Rs 250,000 is posted back to Gill Travel (Accounts '
              'Receivable › Bank Account), dated today.',
            ),
          );
          debugPrint(
            'CANCEL QUESTION ${size.width.round()} px: window at '
            '${t.getRect(find.byType(AlertDialog).last)}, Cancel invoice at '
            '${t.getRect(find.widgetWithText(FilledButton, 'Cancel invoice').last)}',
          );
          expect(find.textContaining('Rs 250000'), findsNothing);
          await press(t, find.widgetWithText(TextButton, 'Cancel').last);
          expect(bank(), 250000);
        },
      );
    });

    testWidgets('$w: deleting the receipt of twins under one number says, in '
        'the list, that Paid was left alone', (t) async {
      late String id;
      await onBooks(
        t,
        size,
        before: () async => id = await twinsUnderOneNumber(),
        body: () async {
          final asked = await askDeleteReceiptFromList(t);
          expect(asked, startsWith('Delete receipt $_rcp-P100000?'));
          await press(t, find.widgetWithText(FilledButton, 'Delete').last);
          await settle(t, 20);
          // On the page the note is the red bar.
          expect(bar(t), contains(twinsNote));
          expect(key('refusal'), findsNothing);
          expectTwinsLeftAlone(id);
        },
      );
    });

    testWidgets('$w: deleting the receipt of twins under one number says it '
        'on top of the receipt window, before the window closes', (t) async {
      late String id;
      await onBooks(
        t,
        size,
        before: () async => id = await twinsUnderOneNumber(),
        body: () async {
          await openReceipt(t);
          await press(t, find.widgetWithText(TextButton, 'Delete').last);
          await press(t, find.widgetWithText(FilledButton, 'Delete').last);
          await settle(t, 20);
          expect(wordsOf(t, key('refusal')), 'Not done | $twinsNote | OK');
          await press(t, find.widgetWithText(FilledButton, 'OK'));
          await settle(t, 20);
          expect(key('refusal'), findsNothing);
          // The window closed, and the deletion is said as before.
          expect(find.widgetWithText(TextButton, 'Delete'), findsNothing);
          expect(bar(t), contains('Deleted $_rcp-P100000'));
          expectTwinsLeftAlone(id);
        },
      );
    });
  }
}
