/// Every account of the books, as a line of a journal chooses it (owner, 23
/// Dec: "every account made in the whole console must show, expense, loss,
/// sub-head"): the chart and everybody filed under it, under the headings of
/// the Chart of Accounts and in the order a person looks for them.
///
/// Nothing is left out in silence. What cannot take an entry is in the list
/// all the same and says why: an account that is switched off, the console's
/// own clearing account, and a sub-head that holds people. That one opens its
/// accounts instead: an entry on `Payable - Vendors` alone would be on no
/// vendor's statement, and the statements would no longer add up to the books.
library;

import 'finance_providers.dart';
import 'models/finance_models.dart';

/// The headings, in the order they stand.
enum AccountHeading {
  cash('Bank & cash'),
  expenses('Expenses'),
  income('Income'),
  results('Losses and gains'),
  assets('Assets'),
  liabilities('Liabilities'),
  equity('Equity'),
  agents('Travel agents'),
  customers('Customers'),
  vendors('Vendors');

  const AccountHeading(this.label);
  final String label;
}

/// One row of the list.
///
/// [accountId] is where the line posts: for a person his own sub-head,
/// resolved here; whoever writes the entry only ever picks the account by its
/// name. It is '' for a row that takes no entry, so that nothing can be posted
/// on one by mistake.
typedef JournalAccountOption = ({
  /// What the row is known by: the person, or the account of the chart.
  String id,
  String accountId,
  String? partyId,
  String name,
  String detail,

  /// What typing looks through, in small letters and without signs.
  String search,
  AccountHeading heading,

  /// The sub-head a person is filed under; '' for an account of the chart.
  String under,

  /// A sub-head that holds people: chosen, it shows them.
  bool opens,

  /// Why it cannot be chosen; '' when it can.
  String off,
});

/// A control account must name its subledger party, or the control balance
/// and the party ledgers can never reconcile.
bool journalNeedsParty(String? accountId) =>
    accountId != null &&
    (isReceivableControl(accountId) || isPayableControl(accountId));

/// Income and expense accounts that hold a result, not a sale or a cost:
/// exchange differences, tickets lost, balances written off.
final _result = RegExp(
  r'\b(?:loss|losses|gain|gains|bad debts?|write[ -]?offs?|written off)\b',
  caseSensitive: false,
);

AccountHeading _headingOf(FinAccount a) {
  if (a.isCash) return AccountHeading.cash;
  final result =
      a.id == kFxGainId ||
      a.id == kFxLossId ||
      _result.hasMatch('${a.name} ${a.group}');
  return switch (a.type) {
    AccountType.expense =>
      result ? AccountHeading.results : AccountHeading.expenses,
    AccountType.income =>
      result ? AccountHeading.results : AccountHeading.income,
    AccountType.asset => AccountHeading.assets,
    AccountType.liability => AccountHeading.liabilities,
    AccountType.equity => AccountHeading.equity,
  };
}

String _count(int n) => '$n ${n == 1 ? 'account' : 'accounts'}';

/// Every row of the box: [accounts] and [parties] whole, switched off or not.
List<JournalAccountOption> journalAccountOptions(
  List<FinAccount> accounts,
  List<Party> parties,
) {
  final byId = {for (final a in accounts) a.id: a};
  final out = {
    for (final h in AccountHeading.values) h: <JournalAccountOption>[],
  };

  // The heads and sub-heads that hold people, and who is in each.
  final controls = [
    for (final a in accounts)
      if (journalNeedsParty(a.id)) a,
  ];
  final people = <String, List<Party>>{};
  for (final p in [
    ...parties,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()))) {
    (people[subHeadIdOf(p)] ??= []).add(p);
  }
  bool isHead(String id) =>
      id == kAccountsReceivableId || id == kAccountsPayableId;
  String headOf(String id) =>
      isPayableControl(id) ? kAccountsPayableId : kAccountsReceivableId;
  String nameOf(String id) => switch (byId[id]) {
    final a? => accountHeadName(
      a,
      controls.where((k) => k.parentId == id && k.id != id).length,
    ),
    null => '',
  };
  JournalAccountOption opener(String id, AccountHeading heading) {
    final holds = [
      for (final e in people.entries)
        if (e.key == id || isHead(id) && headOf(e.key) == id)
          for (final p in e.value)
            if (p.enabled) p,
    ].length;
    return (
      id: id,
      accountId: '',
      partyId: null,
      name: nameOf(id),
      detail: '${_count(holds)}. Choose one of them.',
      search: Party.normaliseName('${nameOf(id)} $id sub-head'),
      heading: heading,
      under: '',
      opens: true,
      off: holds == 0 ? 'Nobody is filed under it yet.' : '',
    );
  }

  // The chart in its own order, each sub-head behind its head.
  var clearingShown = false;
  for (final (:account, :depth, kids: _) in accountTree(accounts)) {
    final id = account.id;
    if (isHead(id)) {
      final heading = _headingOf(account);
      out[heading]!.add(opener(id, heading));
      continue;
    }
    if (journalNeedsParty(id)) continue;
    // Until 22 Dec every journal made one more of these. One row says it.
    final clearing = account.name == 'Journal Clearing';
    if (clearing && clearingShown) continue;
    clearingShown = clearingShown || clearing;
    final head = depth == 0 ? null : byId[account.parentId];
    out[_headingOf(account)]!.add((
      id: id,
      accountId: account.enabled && !clearing ? id : '',
      partyId: null,
      name: account.name,
      detail: [
        if (head != null)
          'Sub-head of ${head.name}'
        else if (account.group.trim().isNotEmpty)
          account.group.trim(),
        account.type.label,
      ].join(' · '),
      search: Party.normaliseName(
        '${account.name} ${account.group} ${account.type.label} $id '
        '${head?.name ?? ''}',
      ),
      heading: _headingOf(account),
      under: '',
      opens: false,
      off: clearing
          ? 'The console uses it for every journal. Not for posting.'
          : account.enabled
          ? ''
          : 'Switched off. Switch it on in Chart of Accounts.',
    ));
  }

  // Everybody, behind the sub-head he is filed under. One that holds nobody
  // stands with the customers or with the vendors.
  final opened = <String>{};
  for (final (type, heading, screen) in const [
    ('agent', AccountHeading.agents, 'Travel Agents'),
    ('customer', AccountHeading.customers, 'Customers'),
    ('vendor', AccountHeading.vendors, 'Vendors'),
  ]) {
    bool his(Party p) => switch (p.type) {
      'agent' || 'vendor' => p.type == type,
      _ => type == 'customer',
    };
    final own = subHeadIdOf(Party(name: '', type: type));
    for (final id in {
      own,
      for (final a in controls)
        if (!isHead(a.id) &&
            headOf(a.id) == headOf(own) &&
            (people[a.id]?.any(his) ?? type != 'agent'))
          a.id,
      for (final e in people.entries)
        if (e.value.any(his)) e.key,
    }) {
      if (byId.containsKey(id) && opened.add(id)) {
        out[heading]!.add(opener(id, heading));
      }
      for (final p in people[id] ?? const <Party>[]) {
        if (!his(p)) continue;
        out[heading]!.add((
          id: p.id,
          accountId: p.enabled ? id : '',
          partyId: p.id,
          name: p.name,
          detail: [
            Party.labelFor(p.type),
            if (p.code.isNotEmpty) p.code,
            if (p.phone.isNotEmpty) p.phone,
          ].join(' · '),
          search: Party.normaliseName(
            '${p.name} ${p.code} ${p.phone} ${Party.labelFor(p.type)} '
            '${nameOf(id)} ${nameOf(headOf(id))}',
          ),
          heading: heading,
          under: id,
          opens: false,
          off: p.enabled ? '' : 'Switched off. Switch it on under $screen.',
        ));
      }
    }
  }
  return [
    for (final h in AccountHeading.values) ...[
      // Losses before gains; what cannot be chosen stands last.
      for (final o in out[h]!)
        if (o.off.isEmpty && !_isGain(o)) o,
      for (final o in out[h]!)
        if (o.off.isEmpty && _isGain(o)) o,
      for (final o in out[h]!)
        if (o.off.isNotEmpty) o,
    ],
  ];
}

bool _isGain(JournalAccountOption o) =>
    o.heading == AccountHeading.results &&
    o.detail.endsWith(AccountType.income.label);

final _numberOnly = RegExp(r'^[0-9+().-]+$');
String _digits(String v) => v.replaceAll(RegExp(r'[^0-9]'), '');

/// The rows of [options] for what is typed: every word has to be in the
/// name, the code, the phone, the head or the kind of the account. All of
/// them, however many; nothing typed is the whole list.
///
/// The name of a sub-head that holds people shows them, and what is typed
/// behind it looks among them ([accountsOf]).
List<JournalAccountOption> journalSearchAccounts(
  List<JournalAccountOption> options,
  String query,
) {
  final typed = '${query.trim().toLowerCase()} ';
  final scope = options
      .where(
        (o) =>
            o.opens &&
            o.off.isEmpty &&
            typed.startsWith('${o.name.toLowerCase()} '),
      )
      .firstOrNull;
  // Under a head: its sub-heads and everybody in them.
  bool within(JournalAccountOption o) {
    if (scope == null || o.id == scope.id) return true;
    final under = o.opens ? o.id : o.under;
    return under == scope.id ||
        scope.id == kAccountsReceivableId && isReceivableControl(under) ||
        scope.id == kAccountsPayableId && isPayableControl(under);
  }

  final words = [
    for (final w
        in (scope == null ? typed : typed.substring(scope.name.length)).split(
          RegExp(r'\s+'),
        ))
      if (Party.normaliseName(w).isNotEmpty) w,
  ];
  return [
    for (final o in options)
      if (within(o) &&
          words.every((w) {
            if (o.search.contains(Party.normaliseName(w))) return true;
            // Only a number is looked for among the numbers, however it is
            // spaced: a phone read off a message.
            if (!_numberOnly.hasMatch(w)) return false;
            final d = _digits(w);
            return d.length >= 4 && _digits(o.search).contains(d);
          }))
        o,
  ];
}

/// What is typed for somebody who chooses the sub-head [o]: its name, and
/// room for more.
String accountsOf(JournalAccountOption o) => '${o.name} ';
