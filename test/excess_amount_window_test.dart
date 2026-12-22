// The Excess Amount window: what is applied to the invoice and can be
// taken off, what is waiting on the account and can be applied, and what
// each kind of money is called (owner, 21 Dec: credit notes stay in the
// list, shown as credited).
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart';

import 'support/excess_books.dart';

ExcessBooks _books({List<dynamic> more = const []}) => ExcessBooks(
    txns: [sale, receipt, onAccount(), creditNote(), badDebt, ...more.cast()]);

Finder get _window => find.byType(ExcessAllocationDialog);

Future<void> _open(WidgetTester t, ExcessBooks b, {Size size = laptop}) =>
    pumpConsole(t, b, ExcessAllocationDialog(invoice: b.invoice('inv1')),
        size: size);

Future<void> _press(WidgetTester t, String k) async {
  await t.ensureVisible(key(k));
  await t.pumpAndSettle();
  await t.tap(key(k));
  await t.pumpAndSettle();
}

String _line(WidgetTester t, String k) => (t.widget(key(k)) as Text).data!;

/// The amount suggested for what is waiting on a voucher.
String _suggested(WidgetTester t, String id) =>
    t.widget<TextField>(key('excess-amount-$id')).controller!.text;

void main() {
  testWidgets('money received reads received; credit notes, journals and '
      'transfers read credited', (t) async {
    await _open(t, _books());
    final words = wordsIn(t, _window);
    expect(words, contains('Money on Gill Travel (AG-0001) that is not yet '
        'applied to an invoice: payments received, and credits such as credit '
        'notes. Apply it to this invoice; it is already in the ledger, so the '
        'statement does not change — the invoice catches up.'));
    expect(words, contains('Credit note · $kCreditNote'));
    expect(words, contains('20/12/2026 · credited Rs 20,000'));
    expect(words, isNot(contains('received Rs 20,000')));
    expect(words, contains('Journal · JV-2'));
    expect(words, contains('21/12/2026 · credited Rs 5,000 · Written off'));
    // The figures, in rupees as the console writes them.
    expect(words, contains('INVOICE TOTAL | Rs 300,000 | ALLOCATED / PAID | '
        'Rs 250,000 | REMAINING | Rs 50,000 | EXCESS AVAILABLE | Rs 25,000'));
  });

  testWidgets('what is applied is listed, and taken off after a question',
      (t) async {
    final b = _books();
    await _open(t, b);
    final words = wordsIn(t, _window);
    expect(words.indexOf('APPLIED TO THIS INVOICE'),
        lessThan(words.indexOf('NOT YET APPLIED')));
    expect(wordsIn(t, key('excess-applied-onacc1')),
        'Customer Receipt · $kOnAccount | 20/12/2026 · applied with Excess '
        'Amount | Rs 150,000 | Take off');
    expect(key('excess-source-onacc1'), findsNothing, reason: 'nothing left');

    await _press(t, 'excess-takeoff-onacc1');
    expect(find.text('Take Rs 150,000 off $kInv?'), findsOneWidget);
    expect(
        find.text("Rs 150,000 from $kOnAccount goes back to Gill Travel's "
            'account as money not yet applied. $kInv will show Rs 100,000 '
            'paid and Rs 200,000 to pay. Nothing is posted to the ledger and '
            'the statement does not change.'),
        findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(b.repo.calls, isEmpty, reason: 'asked first');

    await _press(t, 'excess-takeoff-onacc1');
    await t.tap(find.widgetWithText(FilledButton, 'Take off'));
    await t.pumpAndSettle();
    expect(b.repo.calls, ['take off onacc1 from $kInv']);
    expect(_line(t, 'excess-done'),
        "Rs 150,000 taken off $kInv. It is back on Gill Travel's account.");
    // The window follows: the money is waiting again, and the invoice owes
    // what the question said.
    expect(key('excess-applied-onacc1'), findsNothing);
    expect(key('excess-source-onacc1'), findsOneWidget);
    expect(wordsIn(t, _window), isNot(contains('APPLIED TO THIS INVOICE')));
    expect(wordsIn(t, _window), contains('REMAINING | Rs 200,000'));
    expect(_suggested(t, 'onacc1'), '150,000');
  });

  testWidgets('the invoice owes more after a Take off, and the amounts '
      'suggested for the other money follow', (t) async {
    final b = _books(more: [
      onAccount(
          id: 'onacc2',
          ref: 'MF-VCH-261221-000004',
          amountPkr: 120000,
          applied: 0),
    ]);
    await _open(t, b);
    expect(_suggested(t, 'onacc2'), '50,000', reason: 'all it owes');
    await _press(t, 'excess-takeoff-onacc1');
    await t.tap(find.widgetWithText(FilledButton, 'Take off'));
    await t.pumpAndSettle();
    expect(_suggested(t, 'onacc2'), '120,000');
    expect(_suggested(t, 'cn1'), '20,000');
  });

  testWidgets('the month-end lock cannot be checked: nothing is asked of the '
      'ledger', (t) async {
    final b = _books()..lock = () async => throw Exception('no connection');
    await _open(t, b);
    await _press(t, 'excess-takeoff-onacc1');
    await t.tap(find.widgetWithText(FilledButton, 'Take off'));
    await t.pumpAndSettle();
    expect(_line(t, 'excess-error'),
        startsWith('Not taken off: the month-end lock could not be checked.'));
    expect(b.repo.calls, isEmpty);
    expect(key('excess-applied-onacc1'), findsOneWidget);
    // The button works again once the lock answers.
    b.lock = () async => const Books(closedThrough: '2026-11');
    await _press(t, 'excess-takeoff-onacc1');
    await t.tap(find.widgetWithText(FilledButton, 'Take off'));
    await t.pumpAndSettle();
    expect(b.repo.calls, hasLength(1));
    expect(b.repo.books?.closedThrough, '2026-11',
        reason: 'the repository refuses a closed month by it');
    expect(key('excess-error'), findsNothing);
  });

  testWidgets('a refusal is shown in its own words', (t) async {
    final b = _books()
      ..repo.refuses = StateError('$kOnAccount is dated 20 Dec 2026 and '
          'December 2026 is closed, so its money cannot be taken off. Ask the '
          'CEO to reopen December.');
    await _open(t, b);
    await _press(t, 'excess-takeoff-onacc1');
    await t.tap(find.widgetWithText(FilledButton, 'Take off'));
    await t.pumpAndSettle();
    expect(_line(t, 'excess-error'), startsWith('$kOnAccount is dated 20 Dec'));
    expect(key('excess-applied-onacc1'), findsOneWidget);
  });

  testWidgets('a login the database refuses reads what to do about it, not '
      'the database\'s own words', (t) async {
    const why = 'Your account does not have permission for this action. Ask '
        'an admin to grant it under User Management.';
    final denied = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'The caller does not have permission to execute the '
            'specified operation.');
    final b = _books()..repo.refuses = denied;
    await _open(t, b);
    await _press(t, 'excess-takeoff-onacc1');
    await t.tap(find.widgetWithText(FilledButton, 'Take off'));
    await t.pumpAndSettle();
    expect(_line(t, 'excess-error'), why);
    b.repo.refuses = denied;
    await _press(t, 'excess-allocate-cn1');
    expect(_line(t, 'excess-error'), why);
  });

  testWidgets('an invoice whose Paid was typed down by hand, before there was '
      'Take off: the money is taken off and Paid stays', (t) async {
    // Rs 100,000 received on it is right; the Rs 150,000 is not counted.
    final b = _books()..change('inv1', {'paidPkr': 100000});
    await _open(t, b);
    await _press(t, 'excess-takeoff-onacc1');
    expect(
        find.text("Rs 150,000 from $kOnAccount goes back to Gill Travel's "
            'account as money not yet applied. $kInv does not count it in '
            'Paid, so it stays at Rs 100,000 paid and Rs 200,000 to pay. '
            'Nothing is posted to the ledger and the statement does not '
            'change.'),
        findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Take off'));
    await t.pumpAndSettle();
    expect(b.repo.calls, ['take off onacc1 from $kInv']);
    expect(b.invoice('inv1').paidPkr, 100000);
    expect(wordsIn(t, _window), contains('ALLOCATED / PAID | Rs 100,000'));
    expect(key('excess-source-onacc1'), findsOneWidget);
  });

  testWidgets('a credit note is applied as a credit, and taken off as one',
      (t) async {
    final b = _books();
    await _open(t, b);
    await _press(t, 'excess-allocate-cn1');
    expect(b.repo.calls, ['apply 20000 of cn1 to $kInv']);
    expect(_line(t, 'excess-done'),
        'Rs 20,000 credited to $kInv from Credit note $kCreditNote.');
    expect(wordsIn(t, key('excess-applied-cn1')),
        contains('20/12/2026 · credited with Excess Amount'));
    // A receipt still reads as it always did.
    await _press(t, 'excess-takeoff-onacc1');
    await t.tap(find.widgetWithText(FilledButton, 'Take off'));
    await t.pumpAndSettle();
    await _press(t, 'excess-allocate-onacc1');
    expect(_line(t, 'excess-done'), 'Rs 150,000 allocated to $kInv.');
  });

  testWidgets('a voucher voided before this release can still be taken off, '
      'and the words do not promise its money back', (t) async {
    final b = ExcessBooks(txns: [sale, receipt, onAccount(voided: true)]);
    await _open(t, b);
    expect(wordsIn(t, key('excess-applied-onacc1')),
        contains('applied with Excess Amount · this voucher is void'));
    await _press(t, 'excess-takeoff-onacc1');
    expect(
        find.textContaining("The voucher $kOnAccount is void, so its Rs "
            "150,000 is not money on Gill Travel's account. $kInv will show "
            'Rs 100,000 paid and Rs 200,000 to pay.'),
        findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Take off'));
    await t.pumpAndSettle();
    expect(_line(t, 'excess-done'), 'Rs 150,000 taken off $kInv.');
  });

  testWidgets('nothing can be taken off a cancelled invoice', (t) async {
    final b = _books()..change('inv1', {'status': 'cancelled'});
    await _open(t, b);
    await _press(t, 'excess-takeoff-onacc1');
    expect(_line(t, 'excess-error'),
        '$kInv is cancelled and its money was refunded when it was cancelled, '
        'so nothing can be taken off it.');
    expect(find.text('Take Rs 150,000 off $kInv?'), findsNothing);
    expect(b.repo.calls, isEmpty);
  });

  testWidgets('nothing waiting on the account says so', (t) async {
    await _open(t, ExcessBooks());
    expect(
        _line(t, 'excess-none'),
        'Nothing on this account is waiting to be applied: every payment and '
        'credit is already applied to an invoice.');
    expect(key('excess-applied-onacc1'), findsOneWidget);
    expect(find.text('NOT YET APPLIED'), findsNothing);
  });

  testWidgets('an invoice older than the ones loaded follows what is done to '
      'it here', (t) async {
    final b = _books();
    final old = b.invoice('inv1');
    b.invoices.value = [];
    await pumpConsole(t, b, ExcessAllocationDialog(invoice: old));
    await _press(t, 'excess-takeoff-onacc1');
    await t.tap(find.widgetWithText(FilledButton, 'Take off'));
    await t.pumpAndSettle();
    expect(wordsIn(t, _window), contains('ALLOCATED / PAID | Rs 100,000'));
    await _press(t, 'excess-allocate-onacc1');
    expect(wordsIn(t, _window), contains('ALLOCATED / PAID | Rs 250,000'));
  });

  testWidgets('on a phone a long number is read in full beside the amount and '
      'Take off', (t) async {
    final b = ExcessBooks(txns: [
      sale,
      receipt,
      onAccount(ref: 'MF-VCH-261220-000077-HBL-MAIN-BRANCH-LAHORE'),
      creditNote(),
    ]);
    await _open(t, b, size: phone);
    expect(t.takeException(), isNull);
    final title = find.textContaining('HBL-MAIN-BRANCH');
    expect(t.getSize(title).height, greaterThan(30), reason: 'two lines');
    final button = key('excess-takeoff-onacc1');
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    expect(button.hitTestable(), findsOneWidget);
    final r = t.getRect(button);
    expect(r.right, lessThanOrEqualTo(390));
    expect(r.overlaps(t.getRect(title)), isFalse);
    expect(r.top, greaterThan(t.getRect(find.text('Rs 150,000').first).top));
    // The question and the answer fit too.
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Take off').hitTestable(),
        findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Take off'));
    await t.pumpAndSettle();
    expect(key('excess-done').hitTestable(), findsOneWidget,
        reason: 'the window goes back up to its answer');
    expect(t.takeException(), isNull);
  });
}
