// The owner is the one login that may delete, and post, look, delete is how he
// tries things. The card then went on saying "Invoice posted" and offered to
// print and send a paper that is not in the books any more (review of the card
// after a posting, POST-3). Through the real windows and the real repository;
// made-up names only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/finance_models.dart' show VoucherType;
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;
import 'package:mavensfly/features/admin/admin_providers.dart' show AdminRepo;

import 'support/accounts_desk.dart';

final card = key('posted-card');
String said(WidgetTester t) => wordsIn(t, card);

void desk_(String what, Future<void> Function(WidgetTester t) body) =>
    testWidgets(what, (t) async {
      await FakeServer({
        '/admin/next-invoice-number': {'number': 'MF-INV-20261224-0001'},
      }).run(() async {
        await openDesk(
          t,
          const PostingCenterScreen(),
          me: deskCeo,
          perms: deskCeoPerms,
        );
        await body(t);
      });
    });

/// Nothing of the card says that it is posted, and none of its buttons opens,
/// changes, prints or sends what is not there.
void isDeleted(WidgetTester t, String amount) {
  final words = said(t);
  expect(words, startsWith('Deleted'));
  expect(words, contains('It is not in the books any more.'));
  expect(words, contains(amount));
  expect(words, isNot(contains('posted')));
  expect(words, isNot(contains('received')));
  expect(words, isNot(contains('Still owed')));
  expect(words, isNot(contains('waits for approval')));
  expect(words, isNot(contains('Only the CEO')));
  for (final k in ['view', 'edit', 'print', 'download', 'send']) {
    expect(key('posted-$k'), findsNothing, reason: k);
  }
  expect(key('posted-close'), findsOneWidget);
}

/// Deletes the paper [number] as the list of Invoices & Receipts does.
Future<void> deletePaper(WidgetTester t, String number) async {
  await t.runAsync(
    () => AdminRepo(
      deskCeo,
    ).deleteInvoiceDoc(deskPapers().firstWhere((d) => d.number == number)),
  );
  await settle(t);
}

String receiptOf(String invoice) =>
    deskPapers().firstWhere((d) => d.relatedNumber == invoice).number;

void main() {
  setUpAll(installDesk);
  setUp(seedDesk);

  desk_('the invoice he posted, deleted from its own window', (t) async {
    await postWaitingBooking(t);
    expect(said(t), contains('Invoice posted'));
    await press(t, key('posted-view'));
    await press(t, find.text('Delete').last);
    await t.tap(find.text('Delete').last);
    await settle(t, 30);
    expect([
      for (final d in deskPapers()) d.number,
    ], isNot(contains('MF-INV-20261224-0001')));
    isDeleted(t, 'Rs 95,000');
    expect(said(t), contains('MF-INV-20261224-0001'));
    await press(t, key('posted-close'));
    expect(find.byType(Dialog), findsNothing);
  });

  desk_('a receipt deleted since, on the way back through the sitting', (
    t,
  ) async {
    await receiveFromAlNoor(t, pkr: 15000);
    expect(said(t), contains('Payment received'));
    await press(t, key('posted-close'));
    await deletePaper(t, receiptOf('MF-INV-20261201-0003'));
    await postExpense(t);
    expect(said(t), contains('Expense posted'));
    await press(t, key('posted-back'));
    isDeleted(t, 'Rs 15,000');
    // The way on is there: forward to the expense, or another payment.
    expect(key('posted-another'), findsOneWidget);
    await press(t, key('posted-forward'));
    expect(said(t), contains('Expense posted'));
  });

  desk_('one receipt of a payment over three invoices: that part is gone, the '
      'rest stands', (t) async {
    await receiveFromAlNoor(t);
    final (number, pkr) = kAlNoorInvoices.last;
    await deletePaper(t, receiptOf(number));
    expect(said(t), contains('Payment received'));
    expect(said(t), contains(rsText(200000 - pkr)));
    expect(said(t), contains('$number | DELETED | ${rsText(pkr)}'));
    expect(said(t), isNot(contains('VOID')));
    await t.tap(key('posted-part-2'));
    await settle(t);
    expect(key('voucher-detail-dialog'), findsNothing, reason: 'nothing there');
    await press(t, key('posted-part-0'));
    expect(key('voucher-detail-dialog'), findsOneWidget);
  });

  desk_('an entry that waited, taken out of the ledger', (t) async {
    await postExpense(t, pkr: 640);
    final row = deskRows().firstWhere((r) => r.amountPkr == 640);
    Future<void> books(Future<void> Function(DocumentReference row) change) =>
        t.runAsync(
          () => change(FirebaseFirestore.instance.doc('finTxns/${row.id}')),
        );
    await books((d) => d.update({'approved': false}));
    await settle(t);
    expect(said(t), contains('It waits for approval'));
    await books((d) => d.delete());
    await settle(t);
    isDeleted(t, 'Rs 640');
  });

  desk_('a journal taken out of the ledger: its lines open nothing', (t) async {
    await postJournal(t);
    expect(key('posted-edit'), findsOneWidget);
    for (final row in deskRows()) {
      if (row.voucher != VoucherType.journal) continue;
      await t.runAsync(
        () => FirebaseFirestore.instance.doc('finTxns/${row.id}').delete(),
      );
    }
    await settle(t);
    final words = wordsIn(t, key('journal-posted-card'));
    expect(words, contains(' deleted | It is not in the books any more. |'));
    for (final k in ['journal-chain-edit', 'posted-edit', 'posted-print']) {
      expect(key(k), findsNothing, reason: k);
    }
    await t.tap(key('posted-line-0'), warnIfMissed: false);
    await settle(t);
    expect(key('voucher-detail-dialog'), findsNothing, reason: 'nothing there');
    expect(find.textContaining('Could not open'), findsNothing);
  });
}
