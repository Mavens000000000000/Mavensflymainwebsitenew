// Receipt numbers never repeat (rule R11), on the screens: what a refused
// payment says, to its last word, and the figures the Invoices list makes
// from the receipts' numbers. (One payment over several invoices, and what
// the books hold when it stops half-way: combined_payment_window_test.dart.)
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';
import 'package:mavensfly/features/admin/finance_notes.dart';

import 'support/excess_books.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _second = 'MF-INV-261220-0002';

Future<void> _press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

/// A button that runs [open], as a screen of the console would.
class _Opens extends ConsumerWidget {
  const _Opens(this.open);
  final void Function(BuildContext context, WidgetRef ref) open;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
      child: FilledButton(
          onPressed: () => open(context, ref), child: const Text('Open')));
}

/// The footer of the window says [says], and all of it can be read: it is
/// not cut off, and what is not in view can be scrolled to. Finding the
/// words is not enough, they are found when they are not painted too.
void _readable(WidgetTester t, String says, {bool atOnce = true}) {
  final error = key('entry-shell-error');
  expect(t.widget<Text>(error).data, says);
  final painted = t.renderObject<RenderParagraph>(
      find.descendant(of: error, matching: find.byType(RichText)));
  expect(painted.didExceedMaxLines, isFalse, reason: 'cut off: $says');
  final scroll = Scrollable.of(t.element(error)).position;
  expect(scroll.viewportDimension + scroll.maxScrollExtent,
      greaterThanOrEqualTo(painted.size.height));
  if (atOnce) expect(scroll.maxScrollExtent, 0, reason: 'all in view: $says');
  final free = (t.view.physicalSize.height - t.view.viewInsets.bottom) /
      t.view.devicePixelRatio;
  expect(scroll.viewportDimension, lessThanOrEqualTo(free / 3 + 0.5),
      reason: 'the form keeps its room beside: $says');
  expect(t.takeException(), isNull);
}

void main() {
  setUpAll(() async {
    await installSignedIn();
    await loadConsoleFonts();
  });

  // The sentences of rule R11, as the repository says them.
  const receiptNo = 'MF-RCP-261219-0001-P150000';
  final sentences = [
    shareAlreadyPostedText(kInv, 'MF-RCP-261219-0001-P300000', 50000),
    paidMovedText(kInv, 250000, 100000, combined: true),
    uncountedReceiptText(receiptNo, 50000, kInv, 100000),
    takenReceiptText(receiptNo),
    voidedReceiptText(receiptNo),
    combinedTooMuchText(
        group: 'MF-CRV-261222-101500',
        heldPkr: 50000,
        heldOn: const [kInv],
        sentPkr: 110000,
        receivedPkr: 110000),
  ];

  for (final (size, keyboard) in [
    (phone, 0.0),
    (laptop, 0.0),
    (const Size(360, 640), 260.0),
  ]) {
    final at = '${size.width.toInt()} wide'
        '${keyboard > 0 ? ', the keyboard open' : ''}';

    testWidgets('why a payment over several invoices is refused, $at',
        (t) async {
      final b = ExcessBooks(invoices: [
        gillInvoice(), // owes 50,000
        gillInvoice(id: 'inv2', number: _second, paidPkr: 0, status: 'unpaid'),
      ]);
      await pumpConsole(
          t,
          b,
          _Opens((context, ref) =>
              showCombinedReceipt(context, startWith: b.invoice('inv1'))),
          size: size);
      await _press(t, find.text('Open'));
      await _press(t, key('combined-tick-inv2'));
      await t.ensureVisible(key('combined-amount'));
      await t.enterText(key('combined-amount'), '110000');
      await t.pumpAndSettle();
      await t.ensureVisible(key('combined-reference'));
      await t.enterText(key('combined-reference'), 'HBL-22');
      await t.pumpAndSettle();
      for (final says in sentences) {
        b.repo.refuses = StateError(says);
        await _press(t, key('combined-post'));
        await _press(t, key('combined-confirm'));
        t.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await t.pumpAndSettle();
        // The window says the sentence as the repository does, with its
        // own way out (Share again, then Post payment).
        _readable(t, combinedRefusalWords(StateError(says)),
            atOnce: keyboard == 0);
        t.view.viewInsets = FakeViewPadding.zero;
        await t.pumpAndSettle();
      }
    });

    testWidgets('why a note with the number of an applied one is refused, '
        '$at', (t) async {
      const why = '$kCreditNote is applied to invoice $kInv with Excess '
          'Amount, so its amount, account and party cannot change. Give this '
          'note a new number, or take $kCreditNote off that invoice first.';
      final b = ExcessBooks(txns: [creditNote(applied: 20000)]);
      // The account is chosen on a wide window; then the window is as wide
      // as the phone, where its menu opens differently.
      await pumpConsole(t, b, const NoteDialog(credit: true));
      await _press(t, key('note-party'));
      await t.tap(find.text('Gill Travel').last);
      await t.pumpAndSettle();
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      for (final (field, words) in [
        ('note-amount', '12000'),
        ('note-ref', kCreditNote),
        ('note-reason', 'discount'),
      ]) {
        await t.ensureVisible(key(field));
        await t.enterText(key(field), words);
      }
      b.repo.postRefuses = StateError(why);
      await _press(t, key('note-post'));
      t.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await t.pumpAndSettle();
      _readable(t, why, atOnce: keyboard == 0);
    });
  }

  group('a refused payment', () {
    /// Types Rs 50,000 by bank into the form [receivePaymentOn] opens and
    /// presses Record payment while the repository refuses it. The form
    /// posts the payment itself, so it is still open afterwards, with
    /// everything typed (release 24, B8).
    Future<ExcessBooks> receive(WidgetTester t, Object refusal) async {
      final b = ExcessBooks();
      await pumpConsole(
          t,
          b,
          _Opens((context, ref) =>
              receivePaymentOn(context, ref, b.invoice('inv1'))),
          size: phone);
      await _press(t, find.text('Open'));
      await t.enterText(key('receive-amount'), '50000');
      await t.pumpAndSettle();
      await t.enterText(key('receive-reference'), 'HBL-9');
      await t.pumpAndSettle();
      b.repo.refuses = refusal;
      await _press(t, key('receive-save'));
      expect(b.repo.calls, ['receive 50000 on $kInv']);
      expect(key('receive-save'), findsOneWidget, reason: 'the form stays');
      expect(t.widget<TextField>(key('receive-amount')).controller!.text,
          '50000');
      expect(t.widget<TextField>(key('receive-reference')).controller!.text,
          'HBL-9');
      return b;
    }

    /// Cancel, and yes: what is typed is not lost unasked.
    Future<void> leave(WidgetTester t) async {
      await _press(t, find.widgetWithText(TextButton, 'Cancel'));
      expect(key('receive-save'), findsOneWidget);
      await _press(t, find.text('Close without posting'));
      expect(key('receive-save'), findsNothing);
    }

    testWidgets('says why in the form, which stays with what was typed '
        'until it is closed: it has steps to follow, with amounts in them',
        (t) async {
      for (final says in [
        uncountedReceiptText(receiptNo, 50000, kInv, 100000),
        paidMovedText(kInv, 250000, 100000),
        voidedReceiptText(receiptNo),
        takenReceiptText(receiptNo),
      ]) {
        await receive(t, StateError(says));
        _readable(t, says, atOnce: false);
        expect(key('refusal'), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        // The form is open still, so nothing sends the clerk to a window
        // that is gone.
        expect(says, isNot(contains('lose this window')));
        await t.pump(const Duration(minutes: 5));
        expect(find.text(says), findsOneWidget);
        await leave(t);
        expect(find.byType(SnackBar), findsNothing);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('any other failure is said in the form too, as what did not '
        'happen', (t) async {
      await receive(t, Exception('offline'));
      expect(key('refusal'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      _readable(t, 'Payment not recorded. Exception: offline');
      await leave(t);
    });

    testWidgets('and from the invoice\'s own window', (t) async {
      final b = ExcessBooks(invoices: [gillInvoice()]);
      await pumpConsole(t, b, const AdminInvoicesSection(),
          size: const Size(1920, 1100));
      await _press(t, find.text('Gill Travel').first);
      await _press(t, find.widgetWithText(FilledButton, 'Open'));
      await _press(t, find.widgetWithText(FilledButton, 'Receive payment'));
      await t.enterText(key('receive-amount'), '50000');
      await t.pumpAndSettle();
      await t.enterText(key('receive-reference'), 'HBL-9');
      await t.pumpAndSettle();
      final says = paidMovedText(kInv, 250000, 100000);
      b.repo.refuses = StateError(says);
      await _press(t, key('receive-save'));
      // Said in the form, which keeps what was typed.
      _readable(t, says);
      expect(t.widget<TextField>(key('receive-amount')).controller!.text,
          '50000');
      await leave(t);
      // Back on the invoice, whose button can be pressed again.
      expect(
          t
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Receive payment'))
              .enabled,
          isTrue);
    });
  });

  testWidgets('a receipt numbered -2 is counted once in Collected and stands '
      'under its invoice, with no link to it but its number', (t) async {
    // An invoice of Rs 300,000 with Rs 100,000 received, on a receipt that
    // does not name it.
    InvoiceDoc unlinked(String number, num pkr) => InvoiceDoc.fromMap(number, {
          ...receiptDoc.toMap(),
          'number': number,
          'paidPkr': pkr,
          'items': [
            InvoiceItem(title: 'Payment', unitPkr: pkr).toMap(),
          ],
        }..remove('relatedNumber'));
    final b = ExcessBooks(invoices: [
      gillInvoice(paidPkr: 100000),
      unlinked('MF-RCP-261219-0001-P60000', 60000),
      unlinked('MF-RCP-261219-0001-P60000-2', 40000),
    ], txns: [
      sale
    ]);
    await pumpConsole(t, b, const AdminInvoicesSection());
    // Not 140,000, the Rs 40,000 once as a receipt and once as money of an
    // invoice that has none.
    expect(wordsIn(t, find.byType(AdminInvoicesSection)),
        contains('COLLECTED | PKR 100,000'));
    // Under its invoice, on the side panel.
    t.view.physicalSize = const Size(1920, 1100);
    await t.pumpAndSettle();
    await t.tap(find.text('Gill Travel').first);
    await t.pumpAndSettle();
    expect(find.textContaining('MF-RCP-261219-0001-P60000-2'), findsWidgets);
  });
}
