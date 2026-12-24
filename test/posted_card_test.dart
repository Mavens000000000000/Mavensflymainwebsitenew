// The owner, 23 Dec: "after posting anything in Posting Center › Bookings &
// payments, why does no card show, so that we can go back, edit …". Until
// then a payment ended in a bar that was gone after some seconds, and an
// expense, a vendor's bill or a transfer in nothing at all.
//
// Every posting that starts there is made here through its own window, on
// the real repository, and the card has to stand on the screen until it is
// closed. Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mavensfly/core/utils/app_messenger.dart' show showRootSnack;
import 'package:mavensfly/data/admin_api.dart' show kBoardsBehind;
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show BankCashScreen, showVoucherDialog;
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;
import 'package:mavensfly/features/admin/admin_invoices.dart'
    show AdminInvoicesSection;
import 'package:mavensfly/features/admin/posted_card.dart';

import 'support/accounts_desk.dart';

const laptop = Size(1366, 900);
const phone = Size(390, 844);

final card = key('posted-card');
String said(WidgetTester t) =>
    wordsIn(t, card).replaceAll('\u00A0', ' '); // `Rs 18,450` in one piece
String get today => DateFormat('d MMM yyyy').format(DateTime.now());

/// The last entry written, by the ledger.
FinTxn last(VoucherType voucher) =>
    (deskRows()..sort(
          (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
            a.createdAt ?? DateTime(2000),
          ),
        ))
        .firstWhere((t) => t.voucher == voucher);

void desk_(
  String what,
  Future<void> Function(WidgetTester t) body, {
  Map<String, Map<String, dynamic>> answers = const {},
}) => testWidgets(what, (t) async {
  await FakeServer({
    '/admin/next-invoice-number': {'number': 'MF-INV-20261224-0001'},
    ...answers,
  }).run(() => body(t));
});

void main() {
  setUpAll(installDesk);
  setUp(seedDesk);

  // Every door of the page: how it is posted, the voucher it writes, and
  // what the card has to say beside its number and its day.
  final doors =
      <
        String,
        (Future<void> Function(WidgetTester), VoucherType, List<String>)
      >{
        'Receive payment': (
          receiveFromAlNoor,
          VoucherType.receipt,
          [
            'Payment received',
            'Rs 200,000',
            'Al Noor Travels',
            'Bank Account',
            'Bank Transfer',
            '554821',
            'MF-INV-20261201-0003',
            'Rs 15,250',
            'MF-INV-20261203-0007',
            'Rs 110,880',
            'MF-INV-20261210-0002',
            'Rs 73,870',
          ],
        ),
        'Pay a vendor': (
          payMakkahRooms,
          VoucherType.payment,
          [
            'Vendor paid',
            'Rs 180,500',
            'Makkah Rooms Co.',
            'Bank Account',
            'TT-9001',
            kRoomsBill,
          ],
        ),
        'Vendor bill without a sale': (
          postBill,
          VoucherType.bill,
          ['Vendor bill posted', 'Rs 40,000', 'Makkah Rooms Co.', 'HTL-77'],
        ),
        'Office expense': (
          postExpense,
          VoucherType.expense,
          [
            'Expense posted',
            'Rs 18,450',
            'Utilities',
            'Cash in Hand',
            'LESCO-11',
          ],
        ),
        'Credit note': (
          (t) => postNote(t, credit: true),
          VoucherType.journal,
          [
            'Credit note posted',
            'Rs 5,000',
            'Al Noor Travels',
            'Agreed on the phone',
          ],
        ),
        'Debit note': (
          (t) => postNote(t, credit: false),
          VoucherType.journal,
          ['Debit note posted', 'Rs 5,000', 'Al Noor Travels'],
        ),
        'Bank or cash transfer': (
          postTransfer,
          VoucherType.transfer,
          ['Transfer posted', 'Rs 50,000', 'Bank Account', 'Cash in Hand'],
        ),
      };
  for (final MapEntry(key: door, value: (post, voucher, words))
      in doors.entries) {
    desk_('$door ends in a card that stays until it is closed', (t) async {
      await openDesk(t, const PostingCenterScreen());
      await post(t);
      expect(card, findsOneWidget, reason: 'nothing on the screen says it');
      await t.pump(const Duration(seconds: 15));
      expect(card, findsOneWidget, reason: 'it does not go away by itself');
      final text = said(t);
      for (final w in words) {
        expect(text, contains(w));
      }
      expect(text, contains(today));
      // One payment over several invoices has a number of its own; every
      // other entry stands under the number of its row.
      final number = voucher == VoucherType.receipt
          ? RegExp(r'MF-CRV-[0-9-]+').firstMatch(text)![0]!
          : last(voucher).refNo;
      expect(text, contains(number));
      expect(text, isNot(contains('waits for approval')));
      expect(
        find.byType(SnackBar),
        findsNothing,
        reason: 'said once, on the card',
      );
      expect(t.takeException(), isNull);

      // Back on the Posting Center, whose list has it on top.
      await press(t, key('posted-close'));
      expect(find.byType(Dialog), findsNothing);
      final first = find.descendant(
        of: key('posting-recent-0'),
        matching: find.byType(Text),
      );
      expect(
        [for (final e in first.evaluate()) (e.widget as Text).data].join(' '),
        contains(number),
      );
    });
  }

  desk_('the invoice of a booking that waited ends in the card', (t) async {
    await openDesk(t, const PostingCenterScreen());
    await postWaitingBooking(t);
    expect(card, findsOneWidget);
    final text = said(t);
    for (final w in [
      'Invoice posted',
      'MF-INV-20261224-0001',
      'Zara Test',
      'Rs 95,000',
      kWaiting,
      today,
    ]) {
      expect(text, contains(w));
    }
    expect(text, isNot(contains(kBoardsBehind)), reason: 'they followed');
    await press(t, key('posted-close'));
    expect(find.byType(Dialog), findsNothing);
    expect(key('waiting-post-$kWaiting'), findsNothing);
  });

  // One save, and Hotel check-ins and Transport dispatch follow it. When they
  // cannot, the invoice is saved all the same and its card says so.
  desk_(
    'an invoice saved while the boards could not follow it says so',
    (t) async {
      await openDesk(t, const PostingCenterScreen());
      await postWaitingBooking(t);
      expect(said(t), startsWith('Invoice posted | Rs 95,000 | '));
      expect(said(t), contains(kBoardsBehind));
      expect(
        deskPapers().map((d) => d.number),
        contains('MF-INV-20261224-0001'),
      );
    },
    answers: {
      '/admin/posting/sync-invoice': {'ok': true, 'boardsBehind': true},
    },
  );

  desk_('a journal keeps its own card, in the same shape', (t) async {
    await openDesk(t, const PostingCenterScreen());
    await postJournal(t);
    final own = key('journal-posted-card');
    expect(own, findsOneWidget);
    final ref = last(VoucherType.journal).refNo;
    final text = wordsIn(t, own);
    expect(text, contains('Journal $ref posted'));
    expect(text, contains('2 lines · PKR 3,500 balanced'));
    expect(text, contains('Dr Loss on Cancelled Tickets — PKR 3,500'));
    expect(text, contains('Cr Al Noor Travels — PKR 3,500'));
    expect(find.text('Open this voucher'), findsOneWidget);
    expect(find.text('Add another voucher'), findsOneWidget);
    // A paper made from the card is told in the window, not behind it.
    var opened = 0;
    showRootSnack(
      'Download started: voucher.pdf.',
      actionLabel: 'Open',
      onAction: () => opened++,
    );
    await settle(t);
    await t.tap(find.text('Open'));
    await settle(t);
    expect(opened, 1);
    await press(t, key('journal-done'));
    expect(find.byType(Dialog), findsNothing);
  });

  desk_('the five of a morning: Back walks to the payment and its three '
      'invoices, Forward comes back', (t) async {
    await openDesk(t, const PostingCenterScreen());
    await receiveFromAlNoor(t);
    final receipt = RegExp(r'MF-CRV-[0-9-]+').firstMatch(said(t))![0]!;
    expect(said(t), isNot(contains('this sitting')));
    await press(t, key('posted-close'));
    await payMakkahRooms(t);
    expect(said(t), contains('2 of 2 this sitting'));
    await press(t, key('posted-close'));
    await postExpense(t);
    await press(t, key('posted-close'));
    await postTransfer(t);
    await press(t, key('posted-close'));
    await postJournal(t);
    expect(
      wordsIn(t, key('journal-posted-card')),
      contains('voucher 5 of 5 this sitting'),
    );
    // Four steps back, in the window of the journal.
    for (var i = 0; i < 4; i++) {
      await press(t, key('journal-chain-back'));
    }
    final first = wordsIn(t, key('journal-posted-card'));
    for (final w in [
      receipt,
      'Payment received',
      'Rs 200,000',
      'Rs 15,250',
      'Rs 110,880',
      'Rs 73,870',
      '1 of 5 this sitting',
    ]) {
      expect(first, contains(w));
    }
    await press(t, key('journal-chain-forward'));
    expect(
      wordsIn(t, key('journal-posted-card')),
      contains('Makkah Rooms Co.'),
    );

    // And the books are what the example says.
    expect(standsAt(kBankId), 969500);
    expect(standsAt(kCashId), 91550);
    expect(statementOf(alNoor), -3500);
    final trial = trialSides();
    expect(trial.debit, trial.credit);
  });

  desk_('View opens the entry itself; what is changed there, the card says', (
    t,
  ) async {
    await openDesk(t, const PostingCenterScreen());
    await postExpense(t);
    final ref = last(VoucherType.expense).refNo;
    await press(t, key('posted-view'));
    expect(key('voucher-detail-dialog'), findsOneWidget);
    expect(wordsIn(t, key('voucher-detail-dialog')), contains(ref));
    await t.tap(find.text('Close').last);
    await settle(t);
    expect(card, findsOneWidget);

    // Edit: a new amount voids the entry and posts a corrected one (Release
    // 3). The card goes along to the one that counts, under its number, and
    // says which one it replaces.
    await press(t, key('posted-edit'));
    await t.enterText(key('voucher-edit-amount'), '18540');
    await press(t, key('voucher-edit-save'));
    final corrected = last(VoucherType.expense);
    expect((corrected.refNo, corrected.amountPkr), ('$ref-C1', 18540));
    expect(said(t), startsWith('Expense posted | Rs 18,540 | '));
    expect(said(t), contains('| Number | $ref-C1 |'));
    expect(said(t), contains('It replaces $ref for Rs 18,450, which is void.'));

    // Voided from its window: the card does not go on saying "posted".
    await press(t, key('posted-view'));
    await press(t, key('voucher-detail-void'));
    await t.tap(find.text('Void entry').last);
    await settle(t);
    await t.tap(find.text('Close').last);
    await settle(t);
    expect(said(t), contains('Voided'));
    expect(said(t), isNot(contains('Expense posted')));
    expect(key('posted-edit'), findsNothing);
  });

  desk_('a payment over three invoices opens whole, and each of its parts', (
    t,
  ) async {
    await openDesk(t, const PostingCenterScreen());
    await receiveFromAlNoor(t, pkr: 205000);
    // Rs 5,000 more than the invoices owe: on the account, on the card.
    expect(said(t), contains('On account'));
    expect(said(t), contains('Rs 5,000'));
    await press(t, key('posted-part-1'));
    // The entry of that invoice, under its own number and with its own
    // amount. Void in this window takes off all of the payment (Release 3:
    // one entry means all its lines), so the window lists the other lines too
    // and says what they come to, apart from the total of this one.
    final window = wordsIn(t, key('voucher-detail-dialog'));
    expect(window, contains('MF-RCP-20261203-0007'));
    expect(window, contains('| Total of this line | 110,880 | 110,880 |'));
    expect(
      window,
      contains('| Total of all lines — entry balances · Rs 205,000 |'),
    );
    await t.tap(find.text('Close').last);
    await settle(t);
    // View is the payment itself: all of its money, and where it went.
    await press(t, key('posted-view'));
    final whole = wordsIn(t, key('payment-entry-dialog'));
    for (final w in [
      'Rs 205,000',
      for (final (number, _) in kAlNoorInvoices) number,
      'On account',
    ]) {
      expect(whole, contains(w));
    }
  });

  desk_('a vendor payment over two bills lists each with its own amount', (
    t,
  ) async {
    desk.docs['finTxns/bill2'] = {
      ...desk.docs['finTxns/bill1']!,
      'refNo': 'Bill 78 of May',
      'amountPkr': 40000,
      'date': DateTime(2026, 12, 3).toIso8601String(),
    };
    await openDesk(t, const PostingCenterScreen());
    await openDoor(t, 'Pay a vendor');
    await press(t, key('vpay-vendor-${makkahRooms.id}'));
    await press(t, key('vpay-tick-bill1'));
    await press(t, key('vpay-tick-bill2'));
    await t.enterText(key('vpay-reference'), 'TT-9002');
    await press(t, key('vpay-post'));
    await press(t, key('vpay-confirm'));
    expect(said(t), contains('Rs 220,500'));
    expect(said(t), contains('shared over 2 bills'));
    expect(
      said(t),
      contains('$kRoomsBill | Rs 180,500 | Bill 78 of May | Rs 40,000'),
      reason: 'both carry the number of the payment',
    );
    await press(t, key('posted-part-1'));
    final window = wordsIn(t, key('voucher-detail-dialog'));
    expect(window, contains('| Total of this line | 40,000 | 40,000 |'));
    expect(
      window,
      contains('| Total of all lines — entry balances · Rs 220,500 |'),
    );
    await t.tap(find.text('Close').last);
    await settle(t);
    await press(t, key('posted-view'));
    final whole = wordsIn(t, key('payment-entry-dialog'));
    expect(whole, contains('Rs 220,500'));
    expect(whole, contains(kRoomsBill));
  });

  // Release 3 corrects and prints an entry of several lines: a journal has the
  // buttons every other entry has (posted_card_corrected_test.dart presses
  // them).
  desk_('a journal has Edit and Print, and no sentence that it has none', (
    t,
  ) async {
    await openDesk(t, const PostingCenterScreen());
    await postExpense(t);
    await press(t, key('posted-close'));
    await postJournal(t);
    expect(key('posted-edit'), findsOneWidget);
    expect(key('posted-print'), findsOneWidget);
    expect(key('posted-why-not-edit'), findsNothing);
    await press(t, key('journal-chain-edit'));
    expect(key('voucher-detail-dialog'), findsOneWidget);
    expect(key('voucher-detail-edit'), findsOneWidget);
  });

  desk_('a clerk is told that it waits, and gets no button that is not hers', (
    t,
  ) async {
    await openDesk(
      t,
      const PostingCenterScreen(),
      me: deskClerk,
      perms: deskPostingPerms,
    );
    await postExpense(t);
    expect(said(t), contains('It waits for approval'));
    expect(key('posted-edit'), findsNothing);
    expect(
      said(t),
      contains('Only the CEO or the Accounts & Finance Manager changes'),
    );
    expect(key('posted-print'), findsNothing, reason: 'no right to print');
    expect(key('posted-send'), findsNothing, reason: 'no paper of a customer');
    expect(key('posted-view'), findsOneWidget);
  });

  desk_('a receipt is printed and sent from the card', (t) async {
    await openDesk(t, const PostingCenterScreen());
    await receiveFromAlNoor(t);
    expect(find.text('Print receipt'), findsOneWidget);
    expect(key('posted-download'), findsOneWidget);
    await press(t, key('posted-send'));
    expect(key('posted-send-whatsapp'), findsOneWidget);
    await t.tap(key('posted-send-email'));
    await settle(t);
    // The window for it, filled in: the payment's number and its amount.
    expect(wordsIn(t, find.byType(Dialog).last), contains('MF-CRV-'));
    expect(find.textContaining('200,000'), findsWidgets);
  });

  desk_('Add another opens the same window, empty', (t) async {
    await openDesk(t, const PostingCenterScreen());
    await postExpense(t);
    expect(find.text('Add another expense'), findsOneWidget);
    await press(t, key('posted-another'));
    expect(card, findsNothing);
    expect(find.text('New Expense'), findsOneWidget);
    expect(
      t.widget<TextField>(key('voucher-amount-pkr')).controller!.text,
      isEmpty,
    );
    await t.tap(find.text('Cancel').last);
    await settle(t);
    expect(find.byType(Dialog), findsNothing, reason: 'no card left under it');
  });

  // The other doors that open the same windows.
  desk_('Bank & Cash: money received, paid out and moved', (t) async {
    await openDesk(t, const BankCashScreen());
    await press(t, key('bank-transfer'));
    await chooseAccount(t, 'voucher-from-account', kBankId);
    await chooseAccount(t, 'voucher-to-account', kCashId);
    await t.enterText(key('voucher-amount-pkr'), '50000');
    await saveVoucher(t);
    expect(said(t), contains('Transfer posted'));
    await press(t, key('posted-close'));
    await nextSecond(t);
    await press(t, key('bank-pay'));
    await choosePerson(t, 'voucher-party-browse', makkahRooms);
    await t.enterText(key('voucher-amount-pkr'), '1000');
    await saveVoucher(t);
    expect(said(t), contains('Vendor paid'));
    expect(said(t), contains('Makkah Rooms Co.'));
    expect(said(t), contains('2 of 2 this sitting'));
  });

  desk_('Vouchers › New Voucher › Customer Receipt', (t) async {
    await openDesk(
      t,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showVoucherDialog(context, VoucherType.receipt),
          child: const Text('open'),
        ),
      ),
    );
    await press(t, find.text('open'));
    await choosePerson(t, 'voucher-party-browse', alNoor);
    await t.enterText(key('voucher-amount-pkr'), '7000');
    await saveVoucher(t);
    expect(said(t), contains('Payment received'));
    expect(said(t), contains('Al Noor Travels'));
    expect(said(t), contains(last(VoucherType.receipt).refNo));
  });

  desk_('Receive payment on an invoice, from its own window', (t) async {
    await openDesk(t, const AdminInvoicesSection());
    // The newest stands on top.
    await press(t, find.byTooltip('Open').first);
    await press(t, find.text('Receive payment').last);
    await t.enterText(key('receive-amount'), '50000');
    await t.enterText(key('receive-reference'), 'HBL-88');
    await press(t, key('receive-save'));
    await settle(t, 30);
    expect(card, findsOneWidget);
    final text = said(t);
    for (final w in [
      'Payment received',
      'Rs 50,000',
      'MF-INV-20261210-0002',
      'HBL-88',
    ]) {
      expect(text, contains(w));
    }
    await press(t, key('posted-close'));
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('the card has the look of the page it stands on: the console '
      'puts it over its page, not over every window', (t) async {
    const look = Color(0xFF123456);
    await openDesk(
      t,
      Builder(
        builder: (context) => Theme(
          data: Theme.of(context).copyWith(dividerColor: look),
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => PostedPlace.of(context).show(
                const PostedEntry(
                  kind: PostedKind.invoice,
                  number: 'MF-INV-20261224-0001',
                  by: 'accounts@example.test',
                  invoice: InvoiceDoc(
                    number: 'MF-INV-20261224-0001',
                    customerName: 'Zara Test',
                    phone: '',
                    dept: 'visas',
                    items: [InvoiceItem(title: 'Visa', unitPkr: 95000)],
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await press(t, find.text('open'));
    expect(Theme.of(t.element(card)).dividerColor, look);
    // A tap beside it, meant for the window that has just closed, leaves it.
    await t.tapAt(const Offset(5, 5));
    await settle(t);
    expect(card, findsOneWidget);
    // What is said meanwhile (a download, a file that could not be made) is
    // read on the card, and its button can be pressed: not behind it.
    var opened = 0;
    showRootSnack(
      'Download started: receipt.pdf.',
      actionLabel: 'Open',
      onAction: () => opened++,
    );
    await settle(t);
    await t.tap(find.text('Open'));
    await settle(t);
    expect(opened, 1);
    expect(card, findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    expect(card, findsNothing);
    // On the page again once the card is closed.
    showRootSnack('On the page.');
    await settle(t);
    expect(find.text('On the page.'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await settle(t);
  });

  for (final (name, post) in [
    ('a payment with three invoices', receiveFromAlNoor),
    ('a vendor payment', payMakkahRooms),
    ('an expense', postExpense),
  ]) {
    desk_('on a phone, $name: every button of the card can be reached', (
      t,
    ) async {
      await openDesk(t, const PostingCenterScreen(), size: phone);
      await post(t);
      expect(t.takeException(), isNull);
      final screen = Offset.zero & phone;
      for (final k in [
        'posted-card',
        'posted-back',
        'posted-forward',
        'posted-view',
        'posted-edit',
        'posted-print',
        'posted-another',
        'posted-close',
      ]) {
        final at = t.getRect(key(k));
        expect(
          screen.contains(at.topLeft) &&
              screen.contains(at.bottomRight - const Offset(1, 1)),
          isTrue,
          reason: '$k stands at $at',
        );
      }
      await press(t, key('posted-close'));
      expect(find.byType(Dialog), findsNothing);
    });
  }
}
