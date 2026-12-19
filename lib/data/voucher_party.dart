/// A journal voucher that touches an agent's, customer's or vendor's
/// account names that agent, customer or vendor.
///
/// Owner, 19 Dec: "If I am paying a travel agent, it should hit that
/// travel agent's account and the sub-head account linked with that
/// agent." The Journal voucher let any account be the debit or the
/// credit, including Receivable - Travel Agents, but never asked who the
/// entry was for. It was saved with no party, so it counted in the
/// ledger and the trial balance and on no statement, no party balance
/// and no dashboard.
///
/// The debit and credit choice stays exactly as it was. What is added:
///  - when one side is a receivable or payable account, the voucher must
///    name the travel agent, customer or vendor (from the parties filed
///    under that account when a sub-head was chosen);
///  - that side is posted to the party's own sub-head, the rule the
///    server uses to re-file a voucher (functions/party-accounts.js
///    subHeadOf/repointOf), so it lands on their statement at once;
///  - two party sides in one voucher are refused, because one voucher
///    can carry only one party.
///
/// Pure functions only: the voucher dialog and its tests share them.
library;

import 'finance_providers.dart';
import 'models/finance_models.dart';

/// An account that belongs to agents, customers or vendors: the two
/// control accounts ('ar', 'ap') and every sub-head under them
/// ('ar_agents', 'ar_customers', 'ap_vendors' and any 'ar_…'/'ap_…').
bool isPartyAccount(String id) =>
    isReceivableControl(id) || isPayableControl(id);

/// The parties an entry on [accountId] may name.
///
/// On a control account, every switched-on party of that side (agents
/// and customers for 'ar', vendors for 'ap'). On a sub-head, only the
/// parties filed under it ([subHeadIdOf]), so the entry lands where the
/// party lives. Not a party account: nobody.
List<Party> partiesForAccount(String accountId, List<Party> parties) {
  final receivable = isReceivableControl(accountId);
  if (!receivable && !isPayableControl(accountId)) return const [];
  final control = accountId == kAccountsReceivableId ||
      accountId == kAccountsPayableId;
  return [
    for (final p in parties)
      if (p.enabled &&
          p.isReceivable == receivable &&
          (control || subHeadIdOf(p) == accountId))
        p,
  ];
}

/// Which side of a journal belongs to a party.
enum JournalPartySide { none, debit, credit, both }

JournalPartySide journalPartySide(String? debitId, String? creditId) {
  final d = debitId != null && isPartyAccount(debitId);
  final c = creditId != null && isPartyAccount(creditId);
  return d && c
      ? JournalPartySide.both
      : d
          ? JournalPartySide.debit
          : c
              ? JournalPartySide.credit
              : JournalPartySide.none;
}

/// The name of an account as Chart of Accounts shows it.
String accountNameOf(String id, List<FinAccount> accounts) {
  for (final a in accounts) {
    if (a.id == id) return a.name;
  }
  return kDefaultAccounts[id]?.name ?? id;
}

/// The label of the party picker for an entry on [accountId].
String journalPartyLabel(String accountId) => isPayableControl(accountId)
    ? 'Vendor *'
    : 'Travel agent or customer *';

/// The refusal when the party side names nobody.
String journalChooseParty(String accountId) => isPayableControl(accountId)
    ? 'Choose the vendor this entry is for.'
    : 'Choose the travel agent or customer this entry is for.';

/// Who an entry on a party account is for, in words.
String _whoOf(String accountId) =>
    isPayableControl(accountId) ? 'vendor' : 'travel agent or customer';

/// The name the set-off account is suggested under when the chart has
/// none yet.
const kSetOffSuggestedName = 'Set-off Clearing';

/// An account two vouchers can pass a set-off through: switched on, not
/// an agent's, customer's or vendor's account, not cash or bank, and
/// named for it ("set-off", "set off", "setoff" or "clearing"). Journal
/// Clearing is left out: it belongs to Journal Entry, and the voucher's
/// lists never offer it.
FinAccount? setOffAccountOf(List<FinAccount> accounts) {
  for (final a in accounts) {
    final n = a.name.toLowerCase();
    if (a.enabled &&
        !a.isCash &&
        !isPartyAccount(a.id) &&
        a.name != 'Journal Clearing' &&
        (n.contains('set-off') ||
            n.contains('set off') ||
            n.contains('setoff') ||
            n.contains('clearing'))) {
      return a;
    }
  }
  return null;
}

/// The refusal when both accounts belong to parties, with the route
/// that does work: two vouchers through one set-off account, each
/// naming one party.
///
/// Journal Entry (admin_journal.dart) cannot yet name a party on a line.
/// When it can, this may point to Journal Entry instead.
String journalBothPartiesRefusal(
    String debitId, String creditId, List<FinAccount> accounts) {
  final d = accountNameOf(debitId, accounts);
  final c = accountNameOf(creditId, accounts);
  final s = setOffAccountOf(accounts);
  final via = s?.name ?? kSetOffSuggestedName;
  return 'Both accounts belong to travel agents, customers or vendors, and '
      'one voucher can name only one of them. Post it as two vouchers '
      'through $via${s == null ? ' (make it once in Chart of Accounts › '
          'New Account, type Asset, not a sub-head)' : ''}: first Debit $d '
      'and Credit $via, naming the ${_whoOf(debitId)}; then Debit $via and '
      'Credit $c, naming the ${_whoOf(creditId)}. Once both are posted, '
      '$via is back to zero.';
}

/// What a party's kind is called on screen.
String partyKindLabel(Party p) => Party.labelFor(p.type);

/// The list a party is kept in, where it is switched on or off.
String partyListName(Party p) => switch (p.type) {
      'vendor' => 'Vendors',
      'agent' => 'Travel Agents',
      _ => 'Customers',
    };

/// Why nothing can be posted to [p]'s own sub-head, or null when it can:
/// the sub-head is switched off, or is no longer in the chart. A missing
/// default sub-head is fine: it is created before posting
/// (seedDefaultAccounts).
String? subHeadProblem(Party p, List<FinAccount> accounts) {
  final to = subHeadIdOf(p);
  FinAccount? sub;
  for (final a in accounts) {
    if (a.id == to) sub = a;
  }
  if (sub == null && !kDefaultAccounts.containsKey(to)) {
    return '${p.name} is filed under a sub-head that is no longer in Chart '
        'of Accounts. File ${p.name} under another sub-head, then post '
        'again.';
  }
  if (sub != null && !sub.enabled) {
    return '${p.name} is filed under ${sub.name}, which is switched off in '
        'Chart of Accounts. Switch it on, or file ${p.name} under another '
        'sub-head, then post again.';
  }
  return null;
}

/// The words beside a party in the picker when its sub-head cannot be
/// posted to, or null.
String? subHeadProblemTag(Party p, List<FinAccount> accounts) {
  final problem = subHeadProblem(p, accounts);
  if (problem == null) return null;
  return problem.contains('switched off')
      ? 'its sub-head is switched off'
      : 'its sub-head is no longer in the chart';
}

/// A journal changes a party's balance and statement, but never marks a
/// bill or an invoice paid: Pay a vendor and Receive payment work from
/// the bills and invoices. Said under the picker when the journal lowers
/// what a vendor is owed (vendor debited) or what an agent or customer
/// owes (their account credited), so nobody pays a bill twice. Null in
/// the other direction.
String? journalSettlementNote({
  required String partyAccount,
  required bool partyOnDebit,
  required bool otherIsCash,
  Party? party,
}) {
  if (isPayableControl(partyAccount)) {
    if (!partyOnDebit) return null;
    final who = party == null ? "the vendor's" : "${party.name}'s";
    return 'This lowers $who balance and statement, but marks no bill '
        'paid: Pay a vendor will still list the bills as owed.'
        '${otherIsCash ? ' To pay a bill, use Pay a vendor instead.' : ''}';
  }
  if (partyOnDebit) return null;
  final who = party == null ? "the agent's or customer's" : "${party.name}'s";
  return 'This lowers $who balance and statement, but marks no invoice '
      'paid: Receive payment will still list the invoices as unpaid.'
      '${otherIsCash ? ' To receive money against invoices, use Receive '
          'payment instead.' : ''}';
}

/// The whole decision of one journal voucher: refused with a reason in
/// plain words, or the debit, credit and party it posts.
class JournalPlan {
  const JournalPlan.refused(String this.refusal)
      : debit = '',
        credit = '',
        party = null,
        subHeadName = '';

  const JournalPlan.post(
      {required this.debit,
      required this.credit,
      this.party,
      this.subHeadName = ''})
      : refusal = null;

  /// Why it cannot be posted; null when it can.
  final String? refusal;
  final String debit;
  final String credit;

  /// The agent, customer or vendor it is for; null when neither account
  /// belongs to one.
  final Party? party;

  /// The name of the party's sub-head, where the party side posts.
  final String subHeadName;

  String? get partyId => party?.id;
}

/// Plans a journal voucher from the two accounts the operator chose and
/// the party they named. Assumes two different accounts were chosen.
JournalPlan planJournalVoucher({
  required String debitId,
  required String creditId,
  required String? partyId,
  required List<Party> parties,
  required List<FinAccount> accounts,
}) {
  final side = journalPartySide(debitId, creditId);
  switch (side) {
    case JournalPartySide.none:
      return JournalPlan.post(debit: debitId, credit: creditId);
    case JournalPartySide.both:
      return JournalPlan.refused(
          journalBothPartiesRefusal(debitId, creditId, accounts));
    case JournalPartySide.debit:
    case JournalPartySide.credit:
      break;
  }
  final account = side == JournalPartySide.debit ? debitId : creditId;
  Party? party;
  for (final p in parties) {
    if (p.id == partyId) party = p;
  }
  if (partyId == null || party == null) {
    return JournalPlan.refused(journalChooseParty(account));
  }
  // Disabled while the voucher was open: say so, not "not filed".
  if (!party.enabled) {
    return JournalPlan.refused('${party.name} is disabled. Choose another, '
        'or enable them again from the Disabled list in '
        '${partyListName(party)}.');
  }
  if (!partiesForAccount(account, parties).any((p) => p.id == partyId)) {
    return JournalPlan.refused('${party.name} is not filed under '
        '${accountNameOf(account, accounts)}. Choose again.');
  }
  // The party's own sub-head. On a sub-head the filter above makes it
  // the chosen account; on the control account it is the party's.
  final to = subHeadIdOf(party);
  final problem = subHeadProblem(party, accounts);
  if (problem != null) return JournalPlan.refused(problem);
  return JournalPlan.post(
    debit: side == JournalPartySide.debit ? to : debitId,
    credit: side == JournalPartySide.credit ? to : creditId,
    party: party,
    subHeadName: accountNameOf(to, accounts),
  );
}
