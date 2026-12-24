// Which accounts a journal line can choose from, in which order, and what
// typing finds: the list behind the account box. Made-up names only.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/account_choice.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';

FinAccount _a(
  String id,
  String name,
  AccountType type, {
  String group = '',
  String parentId = '',
  bool isCash = false,
  bool enabled = true,
}) => FinAccount(
  id: id,
  name: name,
  type: type,
  group: group,
  parentId: parentId,
  isCash: isCash,
  enabled: enabled,
);

final _chart = [
  _a(kAccountsReceivableId, 'Accounts Receivable', AccountType.asset),
  _a(
    kAgentsSubHeadId,
    'Receivable - Travel Agents',
    AccountType.asset,
    parentId: kAccountsReceivableId,
  ),
  _a(
    kCustomersSubHeadId,
    'Receivable - Customers',
    AccountType.asset,
    parentId: kAccountsReceivableId,
  ),
  _a(kAccountsPayableId, 'Accounts Payable', AccountType.liability),
  _a(
    kVendorsSubHeadId,
    'Payable - Vendors',
    AccountType.liability,
    parentId: kAccountsPayableId,
  ),
  _a('bank', 'Bank Account', AccountType.asset, isCash: true),
  _a('rent', 'Office Rent', AccountType.expense, group: 'Operating Expenses'),
  _a('rent_multan', 'Multan Branch', AccountType.expense, parentId: 'rent'),
  _a('bad', 'Bad Debts Written Off', AccountType.expense),
  _a('glossary', 'Glossy Brochures', AccountType.expense),
  _a(kFxGainId, 'Exchange Gain', AccountType.income),
  _a(kFxLossId, 'Exchange Loss', AccountType.expense),
  _a('old', 'Old Till', AccountType.asset, isCash: true, enabled: false),
  _a('jc1', 'Journal Clearing', AccountType.equity),
  _a('jc2', 'Journal Clearing', AccountType.equity),
];
const _people = [
  Party(
    id: 'AG1',
    name: 'Gill Test Travel',
    type: 'agent',
    code: 'AG-0007',
    phone: '0300-1234567',
  ),
  Party(id: 'AG2', name: 'Badar Tours', type: 'agent', code: 'AG-0008'),
  Party(id: 'VN1', name: 'Sky Consolidators', type: 'vendor', code: 'VN-0002'),
];

List<String> _ids(Iterable<JournalAccountOption> rows) => [
  for (final o in rows) o.id,
];

void main() {
  final all = journalAccountOptions(_chart, _people);

  test('bank first, then expenses, results, and people behind their sub-head; '
      'losses before gains, what cannot be chosen last', () {
    expect(_ids(all), [
      'bank', 'old', // Bank & cash
      'rent', 'rent_multan', 'glossary', // Expenses
      'bad', kFxLossId, kFxGainId, // Losses and gains
      kAccountsReceivableId, // Assets
      kAccountsPayableId, // Liabilities
      'jc1', // Equity: one row for every "Journal Clearing" there is
      kAgentsSubHeadId, 'AG2', 'AG1', // Travel agents
      kCustomersSubHeadId, // Customers
      kVendorsSubHeadId, 'VN1', // Vendors
    ]);
  });

  test('only what takes an entry has an account to post to', () {
    final postable = {
      for (final o in all)
        if (o.accountId.isNotEmpty) o.id: (o.accountId, o.partyId),
    };
    expect(postable, {
      'bank': ('bank', null),
      'rent': ('rent', null),
      'rent_multan': ('rent_multan', null),
      'glossary': ('glossary', null),
      'bad': ('bad', null),
      kFxLossId: (kFxLossId, null),
      kFxGainId: (kFxGainId, null),
      'AG1': (kAgentsSubHeadId, 'AG1'),
      'AG2': (kAgentsSubHeadId, 'AG2'),
      'VN1': (kVendorsSubHeadId, 'VN1'),
    });
    JournalAccountOption of(String id) => all.firstWhere((o) => o.id == id);
    expect(of('old').off, 'Switched off. Switch it on in Chart of Accounts.');
    expect(of('jc1').off, isNotEmpty);
    expect(of(kCustomersSubHeadId).off, 'Nobody is filed under it yet.');
    expect(of(kAccountsReceivableId).opens, isTrue);
    expect(of('rent_multan').detail, 'Sub-head of Office Rent · Expense');
  });

  test('every word has to match; nothing typed is the whole list', () {
    List<String> found(String typed) => _ids(journalSearchAccounts(all, typed));
    expect(found(''), _ids(all));
    expect(found('  '), _ids(all));
    expect(found('gill'), ['AG1']);
    expect(found('AG-0007'), ['AG1']);
    // A phone, however it is spaced; a short number is no phone.
    expect(found('0300 1234567'), ['AG1']);
    expect(found('rent multan'), ['rent_multan']);
    expect(found('loss exchange'), [kFxLossId]);
    expect(found('nobody here'), isEmpty);
  });

  test('the name of a sub-head shows its people, and more typed behind it '
      'looks among them', () {
    List<String> found(String typed) => _ids(journalSearchAccounts(all, typed));
    final agents = all.firstWhere((o) => o.id == kAgentsSubHeadId);
    expect(found(accountsOf(agents)), [kAgentsSubHeadId, 'AG2', 'AG1']);
    expect(found('${accountsOf(agents)}badar'), ['AG2']);
    // The head over the sub-heads shows all of theirs.
    final head = all.firstWhere((o) => o.id == kAccountsReceivableId);
    expect(found(accountsOf(head)).toSet(), {
      kAccountsReceivableId, kAgentsSubHeadId, 'AG1', 'AG2', //
      kCustomersSubHeadId,
    });
  });
}
