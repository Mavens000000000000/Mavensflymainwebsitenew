// The line drops between the entry and its answer: the entry is in the ledger
// and the window was not told. Five windows then said "This voucher is not
// posted" (review of the card after a posting, 24 Dec), and a clerk who
// believed it entered the paper again under a new number: the expense, or the
// vendor's money, left the books twice. The one entry that is there has to be
// found by the next press, and closing has to say that nobody knows.
//
// Each window of the Posting Center posts here through the real repository.
// Receive payment and the journal were right before (on_account_twice_test,
// journal_window_test). Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart'
    show InvoiceDoc, InvoiceItem, StaffMember;
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;
import 'package:mavensfly/features/admin/admin_invoices.dart'
    show showInvoiceEditor;

import 'support/accounts_desk.dart';

final card = key('posted-card');
String said(WidgetTester t) => wordsIn(t, card);
String window(WidgetTester t) => wordsIn(t, find.byType(Dialog).last);

/// Loses the answer to the first commit that writes a document with [path] in
/// its path, and with [forGood] every answer after it.
void loseAnswer(String path, {bool forGood = false}) {
  var lost = false;
  desk.answerLost = (paths, _) {
    if (lost) return forGood;
    return lost = paths.any((p) => p.contains(path));
  };
}

List<FinTxn> rows(VoucherType voucher, num pkr) => [
  for (final r in deskRows())
    if (r.voucher == voucher && r.amountPkr == pkr) r,
];

List<InvoiceDoc> invoicesNumbered(String number) => [
  for (final d in deskPapers())
    if (d.number == number) d,
];

const invoiceNumber = 'MF-INV-20261224-0001';

void desk_(
  String what,
  Future<void> Function(WidgetTester t) body, {
  StaffMember me = deskManager,
  FinanceUser perms = deskManagerPerms,
}) => testWidgets(what, (t) async {
  await FakeServer({
    '/admin/next-invoice-number': {'number': invoiceNumber},
    '/admin/vendor-names': {
      'vendors': [
        {'id': makkahRooms.id, 'name': makkahRooms.name},
      ],
    },
  }).run(() async {
    await openDesk(t, const PostingCenterScreen(), me: me, perms: perms);
    await body(t);
  });
});

/// The window stands, says that it does not know, and closing it says so too;
/// it is left open.
Future<void> knowsNothing(WidgetTester t, String what) async {
  expect(card, findsNothing);
  final words = window(t);
  expect(words, contains('it is not known whether'));
  expect(words, isNot(contains('unavailable')), reason: 'the database\'s text');
  expect(words, isNot(contains('was not ')), reason: 'nobody can tell');
  expect(words, isNot(contains('Invoice not saved')));
  final windows = find.byType(Dialog).evaluate().length;

  await t.tap(find.text('Cancel').last);
  await settle(t);
  final question = window(t);
  expect(question, contains('Close this window?'));
  expect(question, contains('it is not known whether this $what'));
  expect(question, isNot(contains('What you typed will be lost')));
  await t.tap(find.text('Stay here'));
  await settle(t);
  expect(find.byType(Dialog), findsNWidgets(windows));
}

void main() {
  setUpAll(installDesk);
  setUp(seedDesk);

  for (final (door, post, voucher, title) in [
    ('Office expense', postExpense, VoucherType.expense, 'Expense posted'),
    ('Vendor bill', postBill, VoucherType.bill, 'Vendor bill posted'),
    ('Transfer', postTransfer, VoucherType.transfer, 'Transfer posted'),
  ]) {
    desk_('$door: the next press finds it', (t) async {
      loseAnswer('finTxns/');
      await post(t, pkr: 888);
      expect(rows(voucher, 888), hasLength(1), reason: 'it landed');
      await knowsNothing(t, 'voucher was posted');

      await saveVoucher(t);
      expect(said(t), contains(title));
      expect(said(t), contains('nothing was posted again'));
      expect(rows(voucher, 888), hasLength(1));
    });
  }

  desk_('Office expense: the line was down before anything was sent, and '
      'that is known', (t) async {
    await openDoor(t, 'Office expense');
    await chooseAccount(t, 'voucher-expense-account', 'utilities');
    await t.enterText(key('voucher-amount-pkr'), '777');
    desk.readFails = (path) => path == 'finTxns';
    await saveVoucher(t);
    expect(card, findsNothing);
    expect(window(t), contains('is not posted'));
    expect(window(t), isNot(contains('it is not known whether')));
    expect(window(t), isNot(contains('unavailable')));
    await t.tap(find.text('Cancel').last);
    await settle(t);
    expect(window(t), contains('This voucher is not posted.'));
    await t.tap(find.text('Stay here'));
    await settle(t);

    desk.readFails = null;
    await saveVoucher(t);
    expect(said(t), contains('Expense posted'));
    expect(rows(VoucherType.expense, 777), hasLength(1));
  });

  for (final credit in [true, false]) {
    desk_('${credit ? 'Credit' : 'Debit'} note: the next press finds it, also '
        'when it was filed under its sub-head meanwhile', (t) async {
      loseAnswer('finTxns/', forGood: true);
      await postNote(t, credit: credit, pkr: 4321);
      expect(rows(VoucherType.journal, 4321), hasLength(1));
      await knowsNothing(t, '${credit ? 'credit' : 'debit'} note was posted');

      // The server files what a person owes under the sub-head he is in.
      desk.answerLost = null;
      final row = rows(VoucherType.journal, 4321).single;
      desk.docs['finTxns/${row.id}'] = {
        ...desk.docs['finTxns/${row.id}']!,
        credit ? 'creditAccountId' : 'debitAccountId': 'ar_agents',
      };
      await press(t, key('note-post'));
      expect(said(t), contains(credit ? 'Credit note' : 'Debit note'));
      expect(said(t), contains('Nothing was posted again'));
      expect(rows(VoucherType.journal, 4321), hasLength(1));
      expect(statementOf(alNoor), 200000 + (credit ? -4321 : 4321));
    });
  }

  desk_('Pay a vendor: the library asks again by itself and finds it: that is '
      'this payment, posted', (t) async {
    loseAnswer('finTxns/');
    await payMakkahRooms(t);
    expect(rows(VoucherType.payment, 180500), hasLength(1));
    expect(card, findsOneWidget, reason: window(t));
    expect(said(t), contains('Vendor paid'));
    expect(said(t), contains('Rs 180,500'));
  });

  desk_('Pay a vendor: no answer at all, and the ledger shows it: the window '
      'closes with its card', (t) async {
    loseAnswer('finTxns/', forGood: true);
    await payMakkahRooms(t);
    // Its bill is settled, so there is no button left to press again.
    expect(rows(VoucherType.payment, 180500), hasLength(1));
    expect(card, findsOneWidget, reason: window(t));
    expect(said(t), contains('Rs 180,500'));
    desk.answerLost = null;
    await press(t, key('posted-close'));
    expect(find.byType(Dialog), findsNothing);
  });

  desk_('Pay a vendor: no answer and nothing in the ledger', (t) async {
    desk.writeFails = (path) => path.startsWith('finTxns/');
    await payMakkahRooms(t);
    expect(rows(VoucherType.payment, 180500), isEmpty);
    await knowsNothing(t, 'payment was posted');

    desk.writeFails = null;
    await press(t, key('vpay-post'));
    await press(t, key('vpay-confirm'));
    expect(said(t), contains('Vendor paid'));
    expect(rows(VoucherType.payment, 180500), hasLength(1));
  });

  desk_('Pay a vendor: a part of a bill, pressed again after no answer', (
    t,
  ) async {
    await openDoor(t, 'Pay a vendor');
    await press(t, key('vpay-vendor-${makkahRooms.id}'));
    await press(t, key('vpay-tick-bill1'));
    await t.enterText(key('vpay-amount'), '50000');
    await settle(t, 4);
    // The ledger behind the window has not heard of it either.
    desk.writeFails = (path) => path.startsWith('finTxns/');
    await press(t, key('vpay-post'));
    await press(t, key('vpay-confirm'));
    expect(card, findsNothing);
    desk.writeFails = null;
    loseAnswer('finTxns/');
    await press(t, key('vpay-post'));
    await press(t, key('vpay-confirm'));
    expect(said(t), contains('Rs 50,000'));
    expect(rows(VoucherType.payment, 50000), hasLength(1));
    expect(statementOf(makkahRooms), 130500);
  });

  desk_('New invoice of a vendor: the next press finishes it: one invoice, '
      'one sale, one bill', (t) async {
    loseAnswer('invoices/');
    await billFromMakkahRooms(t);
    expect(invoicesNumbered(invoiceNumber), hasLength(1), reason: 'it landed');
    await knowsNothing(t, 'invoice was saved');

    await press(t, key('entry-save'));
    await settle(t, 20);
    expect(said(t), contains('Invoice posted'));
    expect(invoicesNumbered(invoiceNumber), hasLength(1));
    expect(rows(VoucherType.sale, 95000), hasLength(1));
    expect(rows(VoucherType.bill, 80000), hasLength(1));
    expect(statementOf(alNoor), 295000);
    expect(statementOf(makkahRooms), 260500);
  });

  desk_('New invoice of a vendor: no answer for its cost is no "not posted"', (
    t,
  ) async {
    loseAnswer('COST-1', forGood: true);
    await billFromMakkahRooms(t);
    expect(rows(VoucherType.bill, 80000), hasLength(1), reason: 'it landed');
    expect(said(t), contains('Invoice posted'));
    expect(said(t), contains('not known whether the cost'));
    expect(said(t), isNot(contains('NOT posted')));
  });

  desk_(
    'An invoice with a vendor on its line: no answer for that cost is no '
    '"did not post"',
    (t) async {
      await openWaitingBooking(t);
      await press(t, key('invoice-add-visa'));
      await t.enterText(key('svc-visaType'), 'Umrah Visa');
      await t.enterText(key('svc-duration'), '15 Days');
      await t.enterText(key('svc-travellers'), '2');
      await t.enterText(key('vendor-field'), makkahRooms.name);
      await settle(t);
      await t.enterText(key('svc-pCost'), '100');
      await t.enterText(key('svc-pRate'), '77');
      await t.enterText(key('svc-pMargin'), '1000');
      await settle(t);
      await press(t, key('svc-pricing-apply'));
      await press(t, key('svc-add'));
      loseAnswer('COST-1', forGood: true);
      await saveInvoice(t);
      expect(rows(VoucherType.bill, 15400), hasLength(1), reason: 'it landed');
      expect(said(t), contains('Invoice posted'));
      expect(said(t), contains('not known whether its vendor cost was posted'));
      expect(said(t), isNot(contains('did not post')));
      expect(said(t), isNot(contains('unavailable')));
    },
    me: deskCeo,
    perms: deskCeoPerms,
  );

  for (final lost in [true, false]) {
    testWidgets(
      lost
          ? 'An invoice with an imported traveller: without an answer he stays '
                'on it, or a second invoice could take him'
          : 'An invoice with an imported traveller: refused, he goes back',
      (t) async {
        final server = FakeServer({
          '/admin/next-invoice-number': {'number': invoiceNumber},
          '/admin/posting/link-invoice': {'ok': true, 'linked': 1},
        });
        List<Object?> held() => [
          for (final (path, body) in server.sent)
            if (path.endsWith('/admin/posting/link-invoice')) body['ids'],
        ];
        await server.run(() async {
          await openDesk(
            t,
            Builder(
              builder: (context) => TextButton(
                onPressed: () => showInvoiceEditor(
                  context,
                  ProviderScope.containerOf(context),
                  prefillName: zara.name,
                  prefillPhone: zara.phone,
                  prefillItems: const [
                    InvoiceItem(
                      title: 'Umrah visa',
                      unitPkr: 95000,
                      rowId: 'row:r1',
                    ),
                  ],
                ),
                child: const Text('open'),
              ),
            ),
          );
          await press(t, find.text('open'));
          if (!lost) {
            desk.denied = (path) => path.startsWith('invoices/');
            await saveInvoice(t);
            expect(window(t), contains('Invoice not saved'));
            expect(held(), [
              ['row:r1'],
              isEmpty,
            ]);
            return;
          }
          loseAnswer('invoices/');
          await saveInvoice(t);
          expect(invoicesNumbered(invoiceNumber), hasLength(1));
          expect(held(), [
            ['row:r1'],
          ]);
          await knowsNothing(t, 'invoice was saved');
          await saveInvoice(t);
          expect(said(t), contains('Invoice posted'));
          expect(invoicesNumbered(invoiceNumber), hasLength(1));
          expect(held(), [
            ['row:r1'],
            ['row:r1'],
          ]);
        });
      },
    );
  }

  desk_('The invoice of a booking that waits: closing asks, and the next press '
      'finishes it', (t) async {
    loseAnswer('invoices/');
    await postWaitingBooking(t);
    expect(invoicesNumbered(invoiceNumber), hasLength(1), reason: 'it landed');
    await knowsNothing(t, 'invoice was saved');

    await saveInvoice(t);
    expect(said(t), contains('Invoice posted'));
    expect(invoicesNumbered(invoiceNumber), hasLength(1));
    expect(rows(VoucherType.sale, 95000), hasLength(1));
    expect(statementOf(zara), 95000);
  });
}
