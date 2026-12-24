// The owner, 23 Dec (point 17): "and the entry must hit that account, plus
// and minus, for whatever reason the journal is posted."
//
// Every kind of account the box offers is posted to through the real window,
// once on the debit side and once on the credit side, against the bank; then
// the account's ledger, the person's statement and the trial balance are read
// as their screens read them. Made-up names only.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;
import 'package:mavensfly/features/admin/general_ledger.dart';

import 'support/accounts_desk.dart';

Future<void> post(
  WidgetTester t,
  (String, String) debit,
  (String, String) credit,
  num pkr,
) async {
  await openDoor(t, 'Journal voucher');
  await t.enterText(journalNarration, 'Adjustment for the test');
  await journalAccount(t, 0, debit.$1, debit.$2);
  await journalAmount(t, 0, pkr);
  await journalAccount(t, 1, credit.$1, credit.$2);
  await journalAmount(t, 1, pkr);
  await postTheJournal(t);
  await press(t, key('journal-done'));
}

void main() {
  setUpAll(installDesk);
  setUp(seedDesk);

  const bank = ('Bank Account', kBankId);
  // The kind, the account, and whether a debit is a plus on it.
  final chart = <String, ((String, String), bool)>{
    'cash': (('Cash in Hand', kCashId), true),
    'an expense': (('Office Rent', 'rent'), true),
    'a loss': (('Loss on Cancelled Tickets', 'loss_cancelled'), true),
    'a gain': (('Exchange Gain', kFxGainId), false),
    'an income': (('Commission Income', 'commission_income'), false),
    'an asset': (('Office Equipment', 'office_equipment'), true),
    'a liability': (('Loans from Directors', 'staff_loans'), false),
    'the owner\'s capital': (('Owner Capital', 'owner_capital'), false),
  };
  for (final MapEntry(key: kind, value: (account, debitIsPlus))
      in chart.entries) {
    testWidgets('$kind: plus on one side, minus on the other, in its ledger '
        'and the trial balance', (t) async {
      await FakeServer().run(() async {
        await openDesk(t, const PostingCenterScreen());
        final id = account.$2;
        final begin = standsAt(id);
        await post(t, account, bank, 7000);
        expect(standsAt(id) - begin, debitIsPlus ? 7000 : -7000);
        await post(t, bank, account, 2500);
        expect(standsAt(id) - begin, debitIsPlus ? 4500 : -4500);

        final accounts = {for (final a in deskAccounts()) a.id: a};
        final ledger = buildLedger(
          txns: deskRows(),
          accounts: accounts,
          accountId: id,
        );
        expect(ledger.closing, standsAt(id));
        expect([
          for (final l in ledger.lines)
            if (l.txn.voucher == VoucherType.journal) (l.debit, l.credit),
        ], unorderedEquals([(7000, 0), (0, 2500)]));
        final row = trialBalance(
          deskAccounts(),
          deskRows(),
        ).firstWhere((r) => r.account.id == id);
        expect(
          row.debit - row.credit,
          accountLedgerBalance(accounts[id]!, deskRows()),
        );
        final trial = trialSides();
        expect(trial.debit, trial.credit, reason: 'the books balance');
        expect(standsAt(kBankId), 1000000 - 7000 + 2500);
      });
    });
  }

  // People: their statement, their sub-head and the trial balance.
  final people = <String, (Party, String)>{
    'a travel agent': (alNoor, kAgentsSubHeadId),
    'a customer': (zara, kCustomersSubHeadId),
    'a vendor': (makkahRooms, kVendorsSubHeadId),
    'a customer under a sub-head of its own': (
      deskParties().firstWhere((p) => p.id == 'CU3'),
      'ar_corporate',
    ),
  };
  for (final MapEntry(key: kind, value: (person, subHead)) in people.entries) {
    testWidgets('$kind: the statement and the sub-head move together', (
      t,
    ) async {
      await FakeServer().run(() async {
        await openDesk(t, const PostingCenterScreen());
        final his = (person.name, person.id);
        final begin = statementOf(person);
        final head = standsAt(subHead);
        // A debit is more a customer owes us, and less we owe a vendor.
        final plus = person.isReceivable ? 1 : -1;
        await post(t, his, bank, 7000);
        expect(statementOf(person) - begin, 7000 * plus);
        await post(t, bank, his, 2500);
        expect(statementOf(person) - begin, 4500 * plus);
        expect(standsAt(subHead) - head, 4500 * plus);

        final ledger = buildPartyLedger(txns: deskRows(), party: person);
        expect(ledger.closing, statementOf(person));
        expect([
          for (final l in ledger.lines)
            if (l.txn.voucher == VoucherType.journal) (l.debit, l.credit),
        ], unorderedEquals([(7000, 0), (0, 2500)]));
        final trial = trialSides();
        expect(trial.debit, trial.credit, reason: 'the books balance');
      });
    });
  }
}
