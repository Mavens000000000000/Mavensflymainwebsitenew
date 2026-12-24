// The day of an accountant with a pile of paper: money received over three
// invoices, a vendor paid, an expense, a transfer, a journal; the expense
// corrected from its card, the payment voided from the window behind View and
// brought back. After every step the bank, the cash and the agent's account
// are held against the stored entries, the trial balance is even, and the
// card, the Recent 10 entries and the Vouchers list say the same number, the
// same amount and the same kind.
//
// All of it on the console's own screens and the real repository. Made-up
// names only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show VouchersScreen;
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;
import 'package:mavensfly/features/admin/widgets/posting_ui.dart'
    show LedgerRow;

import 'support/accounts_desk.dart';

/// The Posting Center, and the Vouchers list of the same books behind it.
const _desk = IndexedStack(children: [PostingCenterScreen(), VouchersScreen()]);

/// The card on show: in a window of its own, or in that of the journal.
Finder get _card => key('posted-card').evaluate().isNotEmpty
    ? key('posted-card')
    : key('journal-posted-card');

typedef Told = ({String number, String kind, num pkr});

num _pkr(String words) => num.parse(
  RegExp(r'\d[\d,]*(?:\.\d+)?').allMatches(words).last[0]!.replaceAll(',', ''),
);

/// What the lists call each posting.
const _kinds = {
  'Payment received': 'Customer Receipt',
  'Vendor paid': 'Vendor Payment',
  'Vendor bill posted': 'Vendor Bill',
  'Expense posted': 'Expense',
  'Transfer posted': 'Transfer',
  'Credit note posted': 'Journal',
  'Debit note posted': 'Journal',
  'Invoice posted': 'Sale Invoice',
};

Told _onCard(WidgetTester t) {
  final said = wordsIn(t, _card).split(' | ');
  // What stands in the lists under another word than the card's own says it.
  final type = said.indexOf('Type');
  if (_kinds[said.first] == 'Journal') expect(said[type + 1], 'Journal');
  if (said.first.startsWith('Journal ')) {
    return (
      number: said.first.split(' ')[1],
      kind: 'Journal',
      pkr: _pkr(said[1]),
    );
  }
  return (
    number: said[said.indexOf('Number') + 1],
    kind: _kinds[said.first] ?? said.first,
    pkr: _pkr(said[1]),
  );
}

/// The entry of [number] among the Recent 10; null when it is not there.
Told? _recent(WidgetTester t, String number) {
  for (var i = 0; key('posting-recent-$i').evaluate().isNotEmpty; i++) {
    final [kind, words, _, amount, ...] = wordsIn(
      t,
      key('posting-recent-$i'),
    ).split(' | ');
    if (words.split(' · ').first != number) continue;
    return (number: number, kind: kind, pkr: _pkr(amount));
  }
  return null;
}

/// The lines of [number] in the Vouchers list, and how each stands there.
List<(Told, String)> _listed(WidgetTester t, String number) => [
  for (final row
      in find
          .ancestor(
            of: find.text(number, skipOffstage: false),
            matching: find.byType(LedgerRow, skipOffstage: false),
          )
          .evaluate())
    () {
      final said = [
        for (final e
            in find
                .descendant(
                  of: find.byWidget(row.widget, skipOffstage: false),
                  matching: find.byType(Text, skipOffstage: false),
                  skipOffstage: false,
                )
                .evaluate())
          (e.widget as Text).data ?? '',
      ];
      final standing = said.lastIndexWhere(
        const {'POSTED', 'VOID', 'PENDING'}.contains,
      );
      return (
        (number: said[1], kind: said[2], pkr: _pkr(said[standing - 1])),
        said[standing],
      );
    }(),
];

/// The three of them say one thing of the posting on the card. A journal has a
/// line for each of its accounts in the Vouchers list.
void _saysOne(WidgetTester t, {int lines = 1}) {
  final card = _onCard(t);
  expect(_recent(t, card.number), card, reason: 'Recent 10 entries');
  expect(_listed(t, card.number), [
    for (var i = 0; i < lines; i++)
      (
        (number: card.number, kind: card.kind.toUpperCase(), pkr: card.pkr),
        'POSTED',
      ),
  ], reason: 'Vouchers list');
}

/// An account straight from the stored rows: what it opened with, what was
/// debited, what was credited, by nobody's rule but that a void or a waiting
/// row counts for nothing.
num _byHand(String account) {
  num sum = (desk.docs['finAccounts/$account']!['openingPkr'] as num?) ?? 0;
  for (final e in desk.col('finTxns')) {
    final row = e.value;
    if (row['voided'] == true || row['approved'] == false) continue;
    if (row['debitAccountId'] == account) sum += row['amountPkr'] as num;
    if (row['creditAccountId'] == account) sum -= row['amountPkr'] as num;
  }
  return sum;
}

/// What the agent owes, the same way: his rows against the receivable they
/// stand on.
num _agentByHand() {
  num sum = 0;
  for (final e in desk.col('finTxns')) {
    final row = e.value;
    if (row['voided'] == true || row['approved'] == false) continue;
    if (row['partyId'] != alNoor.id) continue;
    final owes = isReceivableControl('${row['debitAccountId']}');
    sum += (owes ? 1 : -1) * (row['amountPkr'] as num);
  }
  return sum;
}

void _books(String after, {required num bank, required num cash, num? agent}) {
  expect(standsAt(kBankId), bank, reason: 'bank after $after');
  expect(_byHand(kBankId), bank, reason: 'bank by hand after $after');
  expect(standsAt(kCashId), cash, reason: 'cash after $after');
  expect(_byHand(kCashId), cash, reason: 'cash by hand after $after');
  expect(statementOf(alNoor), agent, reason: 'the agent after $after');
  expect(_agentByHand(), agent, reason: 'the agent by hand after $after');
  final trial = trialSides();
  expect(trial.debit, trial.credit, reason: 'debits and credits after $after');
}

Future<void> _closeWindow(WidgetTester t) async {
  await t.tap(find.text('Close').last);
  await settle(t);
}

/// Paid on each of the agent's three invoices, the oldest first.
List<num> _paid() => [
  for (final (number, _) in kAlNoorInvoices)
    deskPapers().firstWhere((d) => d.number == number).paidPkr,
];

void main() {
  // The three invoices as the desk has them: 200,000 pays them all.
  final owed = [for (final (_, pkr) in kAlNoorInvoices) pkr];

  setUpAll(installDesk);
  setUp(seedDesk);

  testWidgets('five papers posted, one corrected, one voided and brought back: '
      'the books after every step, and what the three lists say', (t) async {
    await FakeServer().run(() async {
      await openDesk(t, _desk);
      _books('nothing yet', bank: 1000000, cash: 60000, agent: 200000);

      await receiveFromAlNoor(t);
      _books('200,000 received', bank: 1200000, cash: 60000, agent: 0);
      expect(_paid(), owed);
      _saysOne(t);
      await press(t, key('posted-close'));

      await payMakkahRooms(t);
      _books('180,500 paid', bank: 1019500, cash: 60000, agent: 0);
      _saysOne(t);
      await press(t, key('posted-close'));

      await postExpense(t);
      _books('18,450 spent', bank: 1019500, cash: 41550, agent: 0);
      _saysOne(t);
      await press(t, key('posted-close'));

      await postTransfer(t);
      _books('50,000 moved', bank: 969500, cash: 91550, agent: 0);
      _saysOne(t);
      await press(t, key('posted-close'));

      await postJournal(t);
      _books('the journal', bank: 969500, cash: 91550, agent: -3500);
      _saysOne(t, lines: 2);

      // Back to the card of the expense: it was 18,540.
      await press(t, key('journal-chain-back'));
      await press(t, key('journal-chain-back'));
      final wrong = _onCard(t);
      expect((wrong.kind, wrong.pkr), ('Expense', 18450));
      await press(t, key('posted-edit'));
      await t.enterText(key('voucher-edit-amount'), '18540');
      await press(t, key('voucher-edit-save'));
      _books('the correction', bank: 969500, cash: 91460, agent: -3500);
      expect(_onCard(t), (
        number: '${wrong.number}-C1',
        kind: 'Expense',
        pkr: 18540,
      ));
      _saysOne(t);
      // The wrong one stands in the Vouchers list, void, and nowhere else.
      expect(
        [for (final (_, standing) in _listed(t, wrong.number)) standing],
        ['VOID'],
      );
      expect(_recent(t, wrong.number), isNull);

      // Back to the payment, whose window voids it whole.
      await press(t, key('journal-chain-back'));
      await press(t, key('journal-chain-back'));
      final payment = _onCard(t);
      expect((payment.kind, payment.pkr), ('Customer Receipt', 200000));
      await press(t, key('journal-chain-edit'));
      await press(t, key('payment-entry-void'));
      await t.tap(find.textContaining(RegExp(r'^Void all')).last);
      await settle(t, 30);
      await _closeWindow(t);
      _books('the void', bank: 769500, cash: 91460, agent: 196500);
      expect(_paid(), [0, 0, 0]);
      expect(wordsIn(t, _card), startsWith('Voided | Rs 200,000 | '));
      expect(_onCard(t).number, payment.number);
      expect(
        [
          for (final (told, standing) in _listed(t, payment.number))
            (told.pkr, standing),
        ],
        [(200000, 'VOID')],
      );
      expect(_recent(t, payment.number), isNull);
      expect(key('posted-edit'), findsNothing);

      await press(t, key('journal-chain-edit'));
      await press(t, key('payment-entry-unvoid'));
      await t.tap(find.textContaining(RegExp(r'^Un-void all')).last);
      await settle(t, 30);
      await _closeWindow(t);
      _books('the un-void', bank: 969500, cash: 91460, agent: -3500);
      expect(_paid(), owed);
      expect(_onCard(t), payment);
      _saysOne(t);
      expect(t.takeException(), isNull);
    });
  });

  // The other kinds of posting, each called the same in all three.
  final others = <String, Future<void> Function(WidgetTester)>{
    'a payment on one invoice': (t) => receiveFromAlNoor(t, pkr: 10000),
    'a vendor bill': postBill,
    'a credit note': (t) => postNote(t, credit: true),
    'a debit note': (t) => postNote(t, credit: false),
    'the invoice of a booking': postWaitingBooking,
  };
  for (final MapEntry(key: name, value: post) in others.entries) {
    testWidgets('$name has one number, one amount and one kind on the card, in '
        'the Recent 10 entries and in the Vouchers list', (t) async {
      await FakeServer({
        '/admin/next-invoice-number': {'number': 'MF-INV-20261224-0001'},
      }).run(() async {
        await openDesk(t, _desk);
        await post(t);
        _saysOne(t);
        expect(t.takeException(), isNull);
      });
    });
  }
}
