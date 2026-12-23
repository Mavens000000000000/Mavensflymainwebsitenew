// Money applied with Excess Amount on the screens around its own window:
// the Invoices list and its side panel, every place a ledger entry can be
// voided or edited, the note dialog, the posting queue and the invoice
// editor (owner, 21 Dec).
import 'package:cloud_firestore/cloud_firestore.dart'
    show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart'
    show StatementLine;
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_allocation.dart'
    show allocationsUnreadText;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart';
import 'package:mavensfly/features/admin/finance_notes.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/invoice_posting_queue.dart';
import 'package:mavensfly/features/admin/service_entry_dialog.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart'
    show MoneyField;
import 'package:mavensfly/features/admin/widgets/admin_ui.dart'
    show deniedWords;

import 'support/excess_books.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

Future<void> _press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pump(); // what the press shows at once, before any answer
  await t.pumpAndSettle();
}

/// Types into a field and leaves it, as a click elsewhere does in a
/// browser.
Future<void> _type(WidgetTester t, String k, String v) async {
  await t.enterText(key(k), v);
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pumpAndSettle();
}

/// The "Edit" window lets go of its fields half a second after it closed.
Future<void> _letGo(WidgetTester t) => t.pump(const Duration(seconds: 1));

/// The colour of the message at the bottom of the screen, and its words.
({Color? colour, String words}) _message(WidgetTester t) {
  final bar = t.widget<SnackBar>(find.byType(SnackBar));
  return (
    colour: bar.backgroundColor,
    words: (bar.content as Text).data ?? '',
  );
}

/// How long it stays.
int _seconds(WidgetTester t) =>
    t.widget<SnackBar>(find.byType(SnackBar)).duration.inSeconds;

const _voidRefused = '$kOnAccount cannot be voided yet: Rs 150,000 of it is '
    'applied to invoice $kInv with Excess Amount. Take it off that invoice '
    'first, then void it. Otherwise the invoice would keep showing money '
    'that was never received.';
const _amountRefused = 'The amount cannot change yet: Rs 150,000 of '
    '$kOnAccount is applied to invoice $kInv with Excess Amount. Take it off '
    'that invoice first. The date and narration can still be changed.';

/// The refusal [says] is on the screen, nothing was written, and its button
/// opens the invoice's Excess Amount window. With [takeOff] the money is
/// taken off there. That window is closed again at the end.
Future<void> _refusedWithTheWayOut(WidgetTester t, ExcessBooks b,
    {String says = _voidRefused, bool takeOff = false}) async {
  expect(key('applied-refusal'), findsOneWidget);
  expect(find.text('Applied to an invoice'), findsOneWidget);
  expect(find.text(says), findsOneWidget);
  expect(b.repo.calls, isEmpty);
  await t.tap(key('applied-open-$kInv'));
  await t.pumpAndSettle();
  expect(key('applied-refusal'), findsNothing);
  expect(find.byType(ExcessAllocationDialog), findsOneWidget);
  expect(key('excess-applied-onacc1'), findsOneWidget);
  if (takeOff) {
    await _press(t, key('excess-takeoff-onacc1'));
    await _press(t, find.widgetWithText(FilledButton, 'Take off'));
    expect(b.repo.calls, ['take off onacc1 from $kInv']);
    b.repo.calls.clear();
  }
  await t.tap(find.descendant(
      of: find.byType(ExcessAllocationDialog), matching: find.text('Close')));
  await t.pumpAndSettle();
  expect(b.txn('onacc1').voided, isFalse);
}

void main() {
  setUpAll(() async {
    await installSignedIn();
    // What fits on a phone is measured in the console's own letters.
    await loadConsoleFonts();
  });

  group('the Invoices list and its side panel', () {
    Future<void> open(WidgetTester t, ExcessBooks b,
        {Size size = const Size(1920, 1100),
        StaffMember me = manager}) async {
      await pumpConsole(t, b, const AdminInvoicesSection(),
          size: size, me: me);
      await t.tap(find.text('Gill Travel').first);
      await t.pumpAndSettle();
      expect(find.text('Outstanding'), findsWidgets);
    }

    testWidgets('the button shows only when the account has money to apply, '
        'like the row\'s own', (t) async {
      // An unpaid invoice, everything on the account applied already.
      final b = ExcessBooks(txns: [sale, receipt, onAccount()]);
      await open(t, b);
      expect(key('invoice-peek-excess'), findsNothing);
      expect(key('invoice-excess-$kInv'), findsNothing);
      // Rs 10,000 more comes in: the open panel shows it at once.
      b.txns.value = [
        ...b.txns.value,
        onAccount(
            id: 'onacc2', ref: 'MF-VCH-261221-000004', amountPkr: 10000,
            applied: 0),
      ];
      await t.pumpAndSettle();
      expect(key('invoice-peek-excess'), findsOneWidget);
      expect(key('invoice-excess-$kInv'), findsOneWidget);
    });

    testWidgets('a cancelled invoice has neither button', (t) async {
      final b = ExcessBooks(
          invoices: [gillInvoice(status: 'cancelled')],
          txns: [sale, onAccount(applied: 0)]);
      await open(t, b);
      expect(key('invoice-peek-excess'), findsNothing);
      expect(key('invoice-excess-$kInv'), findsNothing);
    });

    testWidgets('each amount applied stands under the receipts and opens the '
        'window', (t) async {
      final b = ExcessBooks(
          txns: [sale, receipt, onAccount(), creditNote(applied: 20000)]);
      b.change('inv1', {'paidPkr': 270000});
      await open(t, b);
      final receiptLine = key('invoice-peek-receipt-${receiptDoc.number}');
      expect(wordsIn(t, key('invoice-peek-applied-onacc1')),
          '$kOnAccount\nApplied with Excess Amount | PKR 150,000');
      expect(wordsIn(t, key('invoice-peek-applied-cn1')),
          '$kCreditNote\nCredited with Excess Amount | PKR 20,000');
      expect(t.getRect(key('invoice-peek-applied-onacc1')).top,
          greaterThan(t.getRect(receiptLine).top));
      await _press(t, key('invoice-peek-applied-onacc1'));
      expect(find.byType(ExcessAllocationDialog), findsOneWidget);
      expect(find.text('Excess Amount · $kInv'), findsOneWidget);
    });

    testWidgets('a voucher voided earlier says so', (t) async {
      final b =
          ExcessBooks(txns: [sale, receipt, onAccount(voided: true)]);
      await open(t, b);
      expect(wordsIn(t, key('invoice-peek-applied-onacc1')),
          contains('Applied with Excess Amount · voucher void'));
    });

    testWidgets('on a phone the sheet shows it too, and follows a Take off',
        (t) async {
      final b = ExcessBooks();
      await open(t, b, size: phone);
      expect(key('invoice-peek-applied-onacc1'), findsOneWidget);
      await _press(t, key('invoice-peek-applied-onacc1'));
      await _press(t, key('excess-takeoff-onacc1'));
      await _press(t, find.widgetWithText(FilledButton, 'Take off'));
      await t.tap(find.descendant(
          of: find.byType(ExcessAllocationDialog),
          matching: find.text('Close')));
      await t.pumpAndSettle();
      // Back on the sheet: the line is gone, the button is there.
      expect(key('invoice-peek-applied-onacc1'), findsNothing);
      expect(key('invoice-peek-excess'), findsOneWidget);
      expect(find.text('PKR 200,000'), findsWidgets, reason: 'outstanding');
      expect(t.takeException(), isNull);
    });

    testWidgets('a login that cannot read the ledger sees neither', (t) async {
      final b = ExcessBooks(txns: [sale, receipt, onAccount(applied: 100000)]);
      await open(t, b,
          me: const StaffMember(
              email: 'umrah@example.test',
              name: 'Sana Khalid',
              department: Department.umrah,
              enabled: true,
              perms: {'invoices.view': true},
              permsConfigured: true));
      expect(key('invoice-peek-applied-onacc1'), findsNothing);
      expect(key('invoice-peek-excess'), findsNothing);
    });

    testWidgets('a refused delete says why, not "needs the Super Admin"',
        (t) async {
      final b = ExcessBooks();
      b.repo.refuses = null;
      const why = '$kInv cannot be deleted yet: Rs 150,000 from $kOnAccount '
          'is applied to it with Excess Amount. Take it off first: open '
          'Invoices, press the row of $kInv (not Open), then the line '
          "'Applied with Excess Amount', then Take off. Then delete.";
      await pumpConsole(
          t,
          b,
          const AdminInvoicesSection(),
          size: const Size(1920, 1100),
          me: const StaffMember(
              email: 'ceo@example.test',
              name: 'CEO',
              department: Department.superAdmin,
              enabled: true));
      b.repo.deleteRefuses = StateError(why);
      await t.tap(find.byTooltip('Delete').first);
      await t.pumpAndSettle();
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await t.pumpAndSettle();
      expect(_message(t), (colour: cc.error, words: why));
      expect(b.invoices.value, hasLength(2));
    });
  });

  group('voiding or changing a voucher that is applied (D6)', () {
    testWidgets('the Voucher Register', (t) async {
      final b = ExcessBooks(txns: [onAccount()]);
      await pumpConsole(t, b, const VouchersScreen(),
          size: const Size(1500, 1000));
      await _press(t, find.byTooltip('Void voucher (kept for audit)').first);
      expect(find.text('Void $kOnAccount?'), findsNothing);
      await _refusedWithTheWayOut(t, b);
      // Taken off, the same button asks as it always did, and voids.
      await b.repo.takeOffExcessAllocation(
          txn: b.txn('onacc1'), invoice: b.invoice('inv1'));
      b.repo.calls.clear();
      await t.pumpAndSettle();
      await _press(t, find.byTooltip('Void voucher (kept for audit)').first);
      expect(find.text('Void $kOnAccount?'), findsOneWidget);
      await _press(t, find.widgetWithText(FilledButton, 'Void entry'));
      // Release 3: the one write goes through the entry writer.
      expect(b.writer.calls, ['setVoided onacc1']);
      expect(b.txn('onacc1').voided, isTrue);
    });

    testWidgets('the voucher window: void refused, its amount refused, its '
        'narration saved', (t) async {
      final b = ExcessBooks(txns: [onAccount()]);
      await pumpConsole(t, b, const VouchersScreen(),
          size: const Size(1500, 1000));
      await _press(t, key('voucher-info-onacc1'));
      await _press(t, key('voucher-detail-void'));
      await _refusedWithTheWayOut(t, b);

      await _press(t, key('voucher-detail-edit'));
      await _type(t, 'voucher-edit-amount', '140000');
      await _press(t, key('voucher-edit-save'));
      await _refusedWithTheWayOut(t, b, says: _amountRefused);
      // What was typed is still there, and can be saved another way.
      expect(find.text('140000'), findsOneWidget);
      await _type(t, 'voucher-edit-amount', '150000');
      await _type(t, 'voucher-edit-narration', 'Deposit, corrected');
      await _press(t, key('voucher-edit-save'));
      // Release 3: the narration lands through setDetails; the amount is
      // as it was, so no correction is posted.
      expect(b.writer.calls, ['setDetails onacc1']);
      expect(b.writer.description, 'Deposit, corrected');
      expect(b.txn('onacc1').description, 'Deposit, corrected');
      expect(b.txn('onacc1').amountPkr, 150000);
      await _letGo(t);
    });

    testWidgets('taken off from the refusal, the same window voids the entry',
        (t) async {
      final b = ExcessBooks(txns: [onAccount()]);
      await pumpConsole(t, b, const VouchersScreen(),
          size: const Size(1500, 1000));
      await _press(t, key('voucher-info-onacc1'));
      await _press(t, key('voucher-detail-void'));
      await _refusedWithTheWayOut(t, b, takeOff: true);
      // The window was opened before the money was taken off.
      await _press(t, key('voucher-detail-void'));
      expect(key('applied-refusal'), findsNothing);
      await _press(t, find.widgetWithText(FilledButton, 'Void entry'));
      expect(b.writer.calls, ['setVoided onacc1']);
      expect(b.txn('onacc1').voided, isTrue);
    });

    testWidgets('or changes its amount, from the edit that was refused',
        (t) async {
      final b = ExcessBooks(txns: [onAccount()]);
      await pumpConsole(t, b, const VouchersScreen(),
          size: const Size(1500, 1000));
      await _press(t, key('voucher-info-onacc1'));
      await _press(t, key('voucher-detail-edit'));
      await _type(t, 'voucher-edit-amount', '140000');
      await _press(t, key('voucher-edit-save'));
      await _refusedWithTheWayOut(t, b, says: _amountRefused, takeOff: true);
      await _press(t, key('voucher-edit-save'));
      expect(key('applied-refusal'), findsNothing);
      // Release 3 (D8): a changed amount is a correction — the old line
      // voided with the reason, a copy with the new sum under a new number.
      expect(b.writer.calls, ['correct onacc1']);
      expect(b.writer.copy!['amountPkr'], 140000);
      expect(b.txn('onacc1').voided, isTrue);
      expect(b.txn('onacc1').voidReason, startsWith('Corrected by'));
      expect(b.txns.value.where((x) => x.amountPkr == 140000 && !x.voided),
          hasLength(1));
      await _letGo(t);
    });

    /// The invoice is older than the ones the console has loaded.
    ExcessBooks old([FinTxn? entry]) => ExcessBooks(
        invoices: [receiptDoc],
        older: [gillInvoice()],
        txns: [entry ?? onAccount()]);

    testWidgets('an older invoice, which is not loaded: the same window with '
        'the same button', (t) async {
      final b = old();
      await pumpConsole(t, b, const VouchersScreen(),
          size: const Size(1500, 1000));
      await _press(t, find.byTooltip('Void voucher (kept for audit)').first);
      expect(find.text('Void $kOnAccount?'), findsNothing);
      await _refusedWithTheWayOut(t, b);
      await _press(t, key('voucher-info-onacc1'));
      await _press(t, key('voucher-detail-void'));
      await _refusedWithTheWayOut(t, b);
      await _press(t, key('voucher-detail-edit'));
      await _type(t, 'voucher-edit-amount', '140000');
      await _press(t, key('voucher-edit-save'));
      await _refusedWithTheWayOut(t, b, says: _amountRefused);
    });

    testWidgets('invoices that cannot be read: refused before any question, '
        'in a message there is time to read', (t) async {
      final b = old();
      b.repo.canReadInvoices = false;
      final why = allocationsUnreadText(onAccount());
      expect(why, startsWith('Not changed: $kOnAccount carries money applied'));
      await pumpConsole(t, b, const VouchersScreen(),
          size: const Size(1500, 1000));
      await _press(t, find.byTooltip('Void voucher (kept for audit)').first);
      // Release 3 plans before it asks: with the invoices unread there is
      // no question, only the refusal, on the page's bar.
      expect(find.text('Void $kOnAccount?'), findsNothing);
      expect(_message(t), (colour: cc.error, words: why));
      expect(_seconds(t), 10);
      expect(b.writer.calls, isEmpty);
      expect(b.txn('onacc1').voided, isFalse);
    });

    Future<void> openEntry(WidgetTester t, ExcessBooks b,
        {Size size = const Size(1280, 1400)}) async {
      final entry = b.txn('onacc1');
      final line = StatementLine(
          date: entry.date,
          voucherLabel: 'Receipt',
          ref: entry.refNo,
          details: entry.description,
          debit: 0,
          credit: entry.amountPkr,
          balance: 50000);
      await pumpConsole(
          t,
          b,
          Builder(
              builder: (context) => TextButton(
                  onPressed: () => showStatementEntry(context,
                      party: gill,
                      txn: entry,
                      line: line,
                      canEdit: true),
                  child: const Text('open'))),
          size: size);
      await _press(t, find.text('open'));
    }

    testWidgets('the statement\'s entry window', (t) async {
      final b = ExcessBooks();
      await openEntry(t, b);
      await _press(t, key('statement-entry-void'));
      await _refusedWithTheWayOut(t, b);
      await _press(t, key('statement-entry-edit'));
      await _type(t, 'voucher-edit-amount', '140000');
      await _press(t, key('voucher-edit-save'));
      await _refusedWithTheWayOut(t, b, says: _amountRefused);
      await _type(t, 'voucher-edit-amount', '150000');
      await _type(t, 'voucher-edit-narration', 'Deposit, corrected');
      await _press(t, key('voucher-edit-save'));
      expect(b.writer.calls, ['setDetails onacc1']);
      expect(b.writer.description, 'Deposit, corrected');
      await _letGo(t);
    });

    testWidgets('and again from the same window once the money is off; for '
        'an older invoice too', (t) async {
      final b = old();
      await openEntry(t, b);
      await _press(t, key('statement-entry-edit'));
      await _type(t, 'voucher-edit-amount', '140000');
      await _press(t, key('voucher-edit-save'));
      await _refusedWithTheWayOut(t, b, says: _amountRefused);
      await _press(t, find.text('Cancel'));
      await _press(t, key('statement-entry-void'));
      await _refusedWithTheWayOut(t, b, takeOff: true);
      await _press(t, key('statement-entry-void'));
      expect(key('applied-refusal'), findsNothing);
      // Any refusal the database still has is there to be read: inside
      // this window it comes in a small window on top, not in a bar at
      // the bottom of the page behind it.
      b.writer.refuses = StateError('It is dated in a closed month.');
      // The window still holds the line as opened, with the money on it:
      // the plan reads the ledger's copy, so the question comes (Release 3).
      expect(find.text('Void $kOnAccount?'), findsOneWidget);
      await _press(t, find.widgetWithText(FilledButton, 'Void entry'));
      expect(find.byType(SnackBar), findsNothing);
      expect(wordsIn(t, key('refusal')),
          'Not done | It is dated in a closed month. | OK');
      await _press(t, find.widgetWithText(FilledButton, 'OK'));
      expect(key('refusal'), findsNothing);
      expect(key('statement-entry-void'), findsOneWidget);
    });

    testWidgets('the Posting Center\'s entry list', (t) async {
      final posted = FinTxn.fromMap('onacc1', {
        ...onAccount().toMap(),
        // The list shows sales only.
        'voucher': VoucherType.sale.name,
        'service': 'Umrah',
        'serviceLabel': 'Umrah Package',
      });
      for (final b in [ExcessBooks(txns: [posted]), old(posted)]) {
        await t.pumpWidget(const SizedBox());
        await pumpConsole(
            t, b, const SingleChildScrollView(child: ServiceEntryList()),
            size: const Size(1500, 1000));
        await _press(t, key('entry-void-$kOnAccount'));
        expect(key('entry-void-confirm'), findsNothing);
        await _refusedWithTheWayOut(t, b, takeOff: true);
        // Asked for now, and what the database says is not lost.
        b.writer.refuses = StateError('It is dated in a closed month.');
        await _press(t, key('entry-void-$kOnAccount'));
        await _press(t, key('entry-void-confirm'));
        expect(_message(t), (
          colour: cc.error,
          words: 'Failed: It is dated in a closed month.',
        ));
        expect(_seconds(t), 10);
        await _press(t, key('entry-void-$kOnAccount'));
        await _press(t, key('entry-void-confirm'));
        expect(b.txn('onacc1').voided, isTrue);
      }
    });

    for (final (size, keyboard) in [
      (phone, 336.0),
      (const Size(360, 640), 260.0),
    ]) {
      testWidgets('on a phone ${size.width.toInt()} wide with the keyboard '
          'open, both windows still show the amount and their buttons',
          (t) async {
        Future<void> check() async {
          await t.tap(key('voucher-edit-amount'));
          t.view.viewInsets = FakeViewPadding(bottom: keyboard);
          await t.pumpAndSettle();
          Future<void> save(String amount) async {
            await t.enterText(key('voucher-edit-amount'), amount);
            await t.pumpAndSettle();
            await t.tap(key('voucher-edit-save'));
            await t.pumpAndSettle();
          }

          await save('0');
          final why = find.text('Enter an amount above zero.').hitTestable();
          expect(why, findsOneWidget);
          // And from there back to the amount, with a finger.
          await t.drag(why, const Offset(0, -300));
          await t.pumpAndSettle();
          expect(key('voucher-edit-amount').hitTestable(), findsOneWidget);
          await save('140000');
          expect(find.text(_amountRefused), findsOneWidget);
          await _press(t, find.text('Close').last);
          expect(key('voucher-edit-amount').hitTestable(), findsOneWidget);
          expect(key('voucher-edit-save').hitTestable(), findsOneWidget);
        }

        // The windows under the two run over the edge of a phone this
        // small, as they always did. They are not what is looked at here.
        final report = FlutterError.onError;
        FlutterError.onError = (d) =>
            d.exceptionAsString().contains('overflowed')
                ? null
                : report?.call(d);
        try {
          final b = ExcessBooks(txns: [onAccount()]);
          await openEntry(t, b, size: size);
          await _press(t, key('statement-entry-edit'));
          await check();
          await t.pumpWidget(const SizedBox());
          t.view.viewInsets = FakeViewPadding.zero;
          await pumpConsole(t, b, const VouchersScreen(),
              size: const Size(1500, 1000));
          await _press(t, key('voucher-info-onacc1'));
          await _press(t, key('voucher-detail-edit'));
          t.view.physicalSize = size;
          await t.pumpAndSettle();
          await check();
        } finally {
          FlutterError.onError = report;
        }
      });
    }

    testWidgets('an entry of several lines is held by any of them, with the '
        'invoices the caller read (Release 3)', (t) async {
      // The invoice is not among the ones loaded; the caller gives it.
      final b = ExcessBooks(invoices: [receiptDoc], txns: []);
      final lines = [
        FinTxn.fromMap('jv_a',
            {...onAccount(applied: 0).toMap(), 'refNo': 'JV-1'}),
        FinTxn.fromMap('jv_b',
            {...onAccount(applied: 60000).toMap(), 'refNo': 'JV-1'}),
        FinTxn.fromMap('jv_c',
            {...onAccount(applied: 40000).toMap(), 'refNo': 'JV-1'}),
      ];
      final answers = <bool>[];
      await pumpConsole(
          t,
          b,
          Consumer(
              builder: (context, ref, _) => Column(children: [
                    TextButton(
                        onPressed: () async => answers.add(
                            await refuseIfApplied(context, ref, lines,
                                invoices: [gillInvoice()])),
                        child: const Text('given')),
                    TextButton(
                        onPressed: () async => answers
                            .add(await refuseIfApplied(context, ref, lines)),
                        child: const Text('loaded only')),
                  ])));
      await _press(t, find.text('given'));
      expect(
          find.textContaining('JV-1 cannot be voided yet: Rs 100,000 of it is '
              'applied to invoice $kInv'),
          findsOneWidget);
      await _press(t, key('applied-open-$kInv'));
      expect(find.text('Excess Amount · $kInv'), findsOneWidget);
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      await _press(t, find.text('loaded only'));
      expect(key('applied-refusal'), findsNothing);
      expect(answers, [true, false]);
    });

    testWidgets('two invoices: a button for each, on a phone one under the '
        'other', (t) async {
      final b = ExcessBooks(invoices: [
        gillInvoice(),
        gillInvoice(id: 'inv2', number: 'MF-INV-261219-0002'),
      ], txns: [
        FinTxn.fromMap('onacc1', {
          ...onAccount(applied: 100000).toMap(),
          'invoiceAllocations': [
            {'invoiceNumber': kInv, 'amountPkr': 100000},
            {'invoiceNumber': 'MF-INV-261219-0002', 'amountPkr': 50000},
          ],
        }),
      ]);
      await pumpConsole(
          t,
          b,
          Consumer(builder: (context, ref, _) {
            ref.watch(invoicesProvider); // as every screen with a Void does
            return TextButton(
                onPressed: () =>
                    refuseIfApplied(context, ref, [b.txn('onacc1')]),
                child: const Text('void'));
          }),
          size: phone);
      await _press(t, find.text('void'));
      expect(
          find.textContaining('Rs 100,000 is applied to $kInv and Rs 50,000 '
              'to MF-INV-261219-0002 with Excess Amount. Take it off those '
              'invoices first'),
          findsOneWidget);
      final first = t.getRect(key('applied-open-$kInv'));
      final second = t.getRect(key('applied-open-MF-INV-261219-0002'));
      expect(first.overlaps(second), isFalse);
      expect(first.left, closeTo(second.left, 60));
      expect(t.takeException(), isNull);
      await _press(t, key('applied-open-MF-INV-261219-0002'));
      expect(find.text('Excess Amount\nMF-INV-261219-0002'), findsOneWidget);
    });
  });

  testWidgets('a note typed with the number of an applied one says why it is '
      'refused', (t) async {
    final b = ExcessBooks(txns: [creditNote(applied: 20000)]);
    const why = '$kCreditNote is applied to invoice $kInv with Excess Amount, '
        'so its amount, account and party cannot change. Give this note a new '
        'number, or take $kCreditNote off that invoice first.';
    await pumpConsole(t, b, const NoteDialog(credit: true),
        size: const Size(1280, 1400));
    // Pressed and chosen, not typed: the box is a menu here and a window
    // of its own in Release 1.
    await _press(t, key('note-party'));
    await t.tap(find.text('Gill Travel').last);
    await t.pumpAndSettle();
    await t.enterText(key('note-amount'), '12000');
    await t.enterText(key('note-ref'), kCreditNote);
    await t.enterText(key('note-reason'), 'discount');
    b.repo.postRefuses = StateError(why);
    await _press(t, key('note-post'));
    expect(find.text(why), findsOneWidget);
    // Any other failure reads as it did.
    b.repo.postRefuses = Exception('offline');
    await _press(t, key('note-post'));
    expect(find.text('The note was not posted. Try again.'), findsOneWidget);
  });

  group('the posting queue', () {
    const note = 'Its advance entry $kInv-ADV (Rs 150,000) was left as it is';

    testWidgets('a note on a posted invoice is said, in the error colour; it '
        'stays, and so does why one was not posted', (t) async {
      final b = ExcessBooks(txns: [receipt, onAccount()]); // no sale entry
      await pumpConsole(t, b, const InvoicePostingQueue(),
          size: const Size(1144, 900));
      b.repo.saveResult = const InvoiceSaveResult(
          id: 'inv1', ledgerPosted: true, reason: note);
      await _press(t, key('posting-queue-post-inv1'));
      await _press(t, find.text('Post to ledger').last);
      expect(_message(t), (
        colour: cc.error,
        words: 'Invoice $kInv posted to the ledger. $note',
      ));
      expect(_seconds(t), 10);
      expect(b.repo.paidWhenOpened, 250000);
      ScaffoldMessenger.of(t.element(find.byType(InvoicePostingQueue)))
          .clearSnackBars();
      await t.pumpAndSettle();
      const why = 'The invoice is saved. $kInv is in the ledger already.';
      b.repo.saveResult = const InvoiceSaveResult(
          id: 'inv1', ledgerPosted: false, reason: why);
      await _press(t, key('posting-queue-post-inv1'));
      await _press(t, find.text('Post to ledger').last);
      expect(_message(t), (
        colour: cc.error,
        words: 'Invoice $kInv was NOT posted. $why',
      ));
      expect(_seconds(t), 10);
    });

    testWidgets('and by "Post now" on a statement', (t) async {
      final b = ExcessBooks(txns: [receipt, onAccount()]);
      await pumpConsole(t, b, const PartyWaitingInvoices(party: gill));
      b.repo.saveResult = const InvoiceSaveResult(
          id: 'inv1', ledgerPosted: true, reason: note);
      await _press(t, key('statement-waiting-post-$kInv'));
      await _press(t, find.widgetWithText(FilledButton, 'Post now'));
      expect(_message(t), (
        colour: cc.error,
        words: "1 invoice posted to Gill Travel's account. $kInv: $note",
      ));
      ScaffoldMessenger.of(t.element(find.byType(PartyWaitingInvoices)))
          .clearSnackBars();
      await t.pumpAndSettle();
      b.repo.refuses = StateError('Paid on $kInv changed.');
      await _press(t, key('statement-waiting-post-$kInv'));
      await _press(t, find.widgetWithText(FilledButton, 'Post now'));
      expect(_message(t).words,
          'NOT posted: $kInv: Paid on $kInv changed.');
      expect(_seconds(t), 10);
    });

    testWidgets('an ordinary one stays plain and green; a refusal is in '
        'words', (t) async {
      final b = ExcessBooks(txns: [receipt, onAccount()]);
      await pumpConsole(t, b, const InvoicePostingQueue(),
          size: const Size(1144, 900));
      await _press(t, key('posting-queue-post-inv1'));
      await _press(t, find.text('Post to ledger').last);
      expect(_message(t), (
        colour: cc.success,
        words: 'Invoice $kInv posted to the ledger.',
      ));
      expect(_seconds(t), 4);
      ScaffoldMessenger.of(t.element(find.byType(InvoicePostingQueue)))
          .clearSnackBars();
      await t.pumpAndSettle();
      b.repo.refuses = StateError('Paid on $kInv changed.');
      await _press(t, key('posting-queue-post-inv1'));
      await _press(t, find.text('Post to ledger').last);
      expect(_message(t).words,
          'Invoice $kInv was NOT posted. Paid on $kInv changed.');
      expect(_seconds(t), 10);
    });
  });

  group('the invoice editor', () {
    final uses = <List<ListedTraveller>>[];

    Future<void> open(WidgetTester t, ExcessBooks b,
        {InvoiceDoc? existing}) async {
      uses.clear();
      t.view.physicalSize = const Size(1280, 3200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final copy = existing ?? b.invoice('inv1');
      await t.pumpWidget(ProviderScope(
        overrides: [
          travellerListApiProvider.overrideWithValue(_Register(uses)),
          travellerRegisterLoaderProvider.overrideWithValue(() async => [
                RegisterTraveller.fromMap(const {
                  'key': 'P:AB1234567',
                  'name': 'Bilal Ahmed',
                  'passportNumber': 'AB1234567',
                  'gender': 'Male',
                  'status': 'Not posted',
                }),
              ]),
        ],
        child: b.console(Consumer(builder: (context, ref, _) {
          // The Invoices screen under the editor keeps both loaded.
          ref.watch(invoicesProvider);
          ref.watch(finTxnsProvider);
          return TextButton(
              onPressed: () => showInvoiceEditor(
                  context, ProviderScope.containerOf(context),
                  existing: copy, partyType: 'b2b'),
              child: const Text('open'));
        })),
      ));
      await t.pumpAndSettle();
      await _press(t, find.text('open'));
    }

    Future<void> save(WidgetTester t) async {
      await _press(t, key('invoice-save'));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pumpAndSettle();
    }

    void clearMessages(WidgetTester t) =>
        ScaffoldMessenger.of(t.element(find.text('open'))).clearSnackBars();

    Future<void> confirm(WidgetTester t) async {
      await t.tap(find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Save invoice')));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pumpAndSettle(const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
    }

    Future<void> typePaid(WidgetTester t, String v) async {
      final field = find.descendant(
          of: find.widgetWithText(MoneyField, 'Paid amount (advance)'),
          matching: find.byType(TextField));
      await t.ensureVisible(field);
      await t.enterText(field, v);
      await t.pumpAndSettle();
    }

    testWidgets('Paid below the applied money is refused before anything is '
        'saved', (t) async {
      final b = ExcessBooks();
      await FakeServer().run(() async {
        await open(t, b);
        await typePaid(t, '100,000');
        await save(t);
        expect(
            find.text('Paid cannot be less than Rs 150,000: that money was '
                'applied to this invoice with Excess Amount ($kOnAccount). To '
                "take it off, open Invoices, press the invoice's row (not "
                "Open), then the line 'Applied with Excess Amount', then Take "
                'off.'),
            findsOneWidget);
        expect(b.repo.calls, isEmpty);
        // The applied money itself is enough.
        await typePaid(t, '150,000');
        await save(t);
        await confirm(t);
        expect(b.repo.calls, ['save invoice $kInv']);
        expect(b.repo.saved!.paidPkr, 150000);
        expect(b.repo.paidWhenOpened, 250000);
      });
    });

    testWidgets('open across a Take off, it cannot put the old Paid back',
        (t) async {
      final b = ExcessBooks();
      await FakeServer().run(() async {
        await open(t, b);
        await b.repo.takeOffExcessAllocation(
            txn: b.txn('onacc1'), invoice: b.invoice('inv1'));
        b.repo.calls.clear();
        await t.pumpAndSettle();
        await save(t);
        expect(
            find.text('Paid on $kInv changed while this invoice was open '
                '(Rs 250,000 when it was opened, Rs 100,000 now), for example '
                'by Excess Amount, Take off or a payment. Nothing was saved. '
                'If you did not change Paid, set it to Rs 100,000 and save; '
                'otherwise close the invoice and open it again.'),
            findsOneWidget);
        expect(b.repo.calls, isEmpty);
      });
    });

    testWidgets('open while the invoice is cancelled, it cannot bring it '
        'back', (t) async {
      final b = ExcessBooks();
      await FakeServer().run(() async {
        await open(t, b);
        b.change('inv1', {'status': 'cancelled'});
        await t.pumpAndSettle();
        await save(t);
        expect(
            find.text('$kInv was cancelled while this copy was open. Nothing '
                'was saved. Close this window.'),
            findsOneWidget);
        expect(b.repo.calls, isEmpty);
      });
    });

    testWidgets('an invoice whose Paid was typed down by hand, before there '
        'was Take off, still saves; Paid cannot be typed up on it',
        (t) async {
      // The Rs 100,000 received is right; the Rs 150,000 applied is not
      // counted, and its voucher still names the invoice.
      final b = ExcessBooks(invoices: [gillInvoice(paidPkr: 100000)]);
      await FakeServer().run(() async {
        await open(t, b);
        await typePaid(t, '130,000');
        await save(t);
        expect(
            find.text('Paid on $kInv cannot be raised yet: it does not count '
                'the money applied with Excess Amount (Rs 150,000 from '
                '$kOnAccount), so what is typed here would not reach the '
                'ledger. Take that money off first: open Invoices, press the '
                "row of $kInv (not Open), then the line 'Applied with Excess "
                "Amount', then Take off. Then record what was received with "
                'Receive payment.'),
            findsOneWidget);
        expect(b.repo.calls, isEmpty);
        await typePaid(t, '100,000');
        await save(t);
        await confirm(t);
        expect(b.repo.calls, ['save invoice $kInv']);
        expect(b.repo.saved!.paidPkr, 100000);
      });
    });

    testWidgets('a discount sent for approval carries the Paid it was asked '
        'on', (t) async {
      final b = ExcessBooks();
      final server = FakeServer({
        '/admin/books': {'approvalLimitPkr': 1000},
      });
      await server.run(() async {
        await open(t, b);
        final discount = find.descendant(
            of: find.widgetWithText(MoneyField, 'Discount PKR'),
            matching: find.byType(TextField));
        await t.ensureVisible(discount);
        await t.enterText(discount, '10,000');
        await t.pumpAndSettle();
        await save(t);
      });
      expect(b.repo.calls, isEmpty, reason: 'it waits for approval');
      final (_, asked) = server.sent
          .firstWhere((s) => s.$1.endsWith('/admin/approvals'));
      expect(asked['type'], 'discount');
      final payload = asked['payload'] as Map;
      expect(payload['paidWhenOpened'], 250000);
      expect((payload['doc'] as Map)['discountPkr'], 10000);
    });

    testWidgets('a note about the advance is read, in the error colour; an '
        'ordinary save stays green', (t) async {
      const note = 'Its advance entry $kInv-ADV (Rs 150,000) was left as it '
          'is: it may count money applied with Excess Amount (Rs 150,000) a '
          'second time.';
      final b = ExcessBooks();
      await FakeServer().run(() async {
        b.repo.saveResult = const InvoiceSaveResult(
            id: 'inv1', ledgerPosted: true, reason: note);
        await open(t, b);
        await save(t);
        await confirm(t);
        expect(_message(t), (
          colour: cc.error,
          words: 'Invoice $kInv saved and posted to the ledger. $note',
        ));
      });
      final plain = ExcessBooks();
      await FakeServer().run(() async {
        await t.pumpWidget(const SizedBox());
        await open(t, plain);
        await save(t);
        await confirm(t);
        expect(_message(t), (
          colour: cc.success,
          words: 'Invoice $kInv saved and posted to the ledger.',
        ));
      });
    });

    testWidgets('a save the database refuses says why, and marks no '
        'traveller as invoiced', (t) async {
      final b = ExcessBooks();
      await FakeServer().run(() async {
        await open(t, b);
        // One traveller from the register, on a line of his own.
        await _press(t, key('invoice-add-travellers'));
        await _press(t, key('register-row-P:AB1234567'));
        await _press(t, key('register-use'));
        await t.enterText(key('traveller-line-rate'), '45,000');
        await _press(t, key('traveller-line-add'));
        clearMessages(t);
        await save(t);
        const why = 'Paid on $kInv changed while this invoice was open.';
        b.repo.refuses = StateError(why);
        await confirm(t);
        // In the form, where it stays until the next press.
        expect(find.text('Invoice not saved: $why'), findsOneWidget);
        expect(uses, isEmpty);
        // The same press again, once nothing refuses it.
        clearMessages(t);
        await save(t);
        await confirm(t);
        expect(b.repo.calls, hasLength(2));
        expect(uses.single.single.name, 'Bilal Ahmed');
      });
    });

    testWidgets('a save the database denies, or cannot reach, is refused in '
        'plain words, and what was typed stays', (t) async {
      final b = ExcessBooks();
      await FakeServer().run(() async {
        await open(t, b);
        await typePaid(t, '290,000');
        clearMessages(t);
        await save(t);
        b.repo.refuses = FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
            message: 'Missing or insufficient permissions.');
        await confirm(t);
        // Not the database's "[cloud_firestore/permission-denied] Missing
        // or insufficient permissions." (release 24 screens review, the
        // editor probe): the standard sentence, in the form.
        expect(find.text('Invoice not saved: $deniedWords'), findsOneWidget);
        expect(find.textContaining('permission-denied'), findsNothing);
        final paid = find.descendant(
            of: find.widgetWithText(MoneyField, 'Paid amount (advance)'),
            matching: find.byType(TextField));
        expect(t.widget<TextField>(paid).controller!.text, '290,000');
        clearMessages(t);
        await save(t);
        b.repo.refuses = FirebaseException(
            plugin: 'cloud_firestore',
            code: 'unavailable',
            message: 'The service is currently unavailable.');
        await confirm(t);
        expect(
            find.text('Invoice not saved: The connection failed. Check the '
                'connection, then look whether the change went through '
                'before trying again.'),
            findsOneWidget);
        expect(t.widget<TextField>(paid).controller!.text, '290,000');
      });
    });
  });
}

/// The register's own server calls: only posting a use is expected.
class _Register implements TravellerListApi {
  _Register(this.uses);
  final List<List<ListedTraveller>> uses;

  @override
  Future<int> postUse(List<ListedTraveller> travellers,
      {String invoice = '',
      String booking = '',
      String service = '',
      String accountName = '',
      String accountType = ''}) async {
    uses.add([...travellers]);
    return travellers.length;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
