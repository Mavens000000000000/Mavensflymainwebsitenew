// The Journal voucher names the travel agent, customer or vendor it is
// for, and posts to their own sub-head (owner, 19 Dec). Made-up data.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/vendor_payables.dart';
import 'package:mavensfly/data/voucher_party.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/widgets/account_picker.dart';

final _accounts = [
  for (final e in kDefaultAccounts.entries)
    FinAccount.fromMap(e.key, e.value.toMap()),
  // Custom sub-heads, as Chart of Accounts › New account makes them.
  const FinAccount(
      id: 'ar_vip',
      name: 'Receivable - VIP Agents',
      type: AccountType.asset,
      group: 'Receivables',
      parentId: 'ar'),
  const FinAccount(
      id: 'ar_xyz',
      name: 'Receivable - Karachi Agents',
      type: AccountType.asset,
      group: 'Receivables',
      parentId: 'ar'),
  const FinAccount(
      id: 'Jc1',
      name: 'Journal Clearing',
      type: AccountType.asset,
      group: 'Journal'),
];

const _agentA =
    Party(id: 'agA', name: 'Test Agent Alpha', type: 'agent', code: 'AG-0001');
const _agentVip = Party(
    id: 'agVip', name: 'Test Agent Vip', type: 'agent', accountId: 'ar_vip');
const _agentK = Party(
    id: 'agK', name: 'Test Agent Karachi', type: 'agent', accountId: 'ar_xyz');
const _custB = Party(id: 'cuB', name: 'Test Customer Bravo');
const _custX =
    Party(id: 'cuX', name: 'Test Customer Xray', accountId: 'ar_agents');
const _vendorV = Party(id: 'veV', name: 'Test Vendor Victor', type: 'vendor');
const _agentOff =
    Party(id: 'agOff', name: 'Test Agent Off', type: 'agent', enabled: false);
const _parties = [
  _agentA,
  _agentVip,
  _agentK,
  _custB,
  _custX,
  _vendorV,
  _agentOff,
];

JournalPlan _plan(String dr, String cr, String? party,
        {List<FinAccount>? accounts}) =>
    planJournalVoucher(
        debitId: dr,
        creditId: cr,
        partyId: party,
        parties: _parties,
        accounts: accounts ?? _accounts);

/// The voucher exactly as the dialog's save builds it from the plan.
FinTxn _posted(JournalPlan p, String ref, num amount) => FinTxn(
    id: ref,
    voucher: VoucherType.journal,
    date: DateTime(2026, 12, 12),
    debitAccountId: p.debit,
    creditAccountId: p.credit,
    amountPkr: amount,
    partyId: p.partyId,
    refNo: ref,
    description: 'Cash paid to the agent');

List<String> _names(List<Party> ps) => [for (final p in ps) p.name];

Future<void> _open(WidgetTester t, VoucherType type,
    {List<FinAccount>? accounts, List<Party>? parties}) async {
  t.view.physicalSize = const Size(1400, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      finAccountsProvider
          .overrideWith((ref) => Stream.value(accounts ?? _accounts)),
      partiesProvider.overrideWith((ref) => Stream.value(parties ?? _parties)),
    ],
    child: MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    onPressed: () => showVoucherDialog(c, type),
                    child: const Text('open'))))),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

Future<void> _pick(WidgetTester t, String field, String id) async {
  await t.tap(find.byKey(ValueKey(field)));
  await t.pumpAndSettle();
  // The search box of the account list: the id narrows it to the account.
  await t.enterText(find.byType(TextField).last, id);
  await t.pumpAndSettle();
  await t.tap(find.byKey(ValueKey('account-option-$id')));
  await t.pumpAndSettle();
}

/// The ids an account field offers.
List<String> _accountsOf(WidgetTester t, String field) => [
      for (final a
          in t.widget<AccountPickerField>(find.byKey(ValueKey(field))).accounts)
        a.id,
    ];

Finder get _partyField => find.descendant(
    of: find.byKey(const ValueKey('voucher-journal-party')),
    matching: find.byType(TextField));

/// The names the party picker offers when nothing is typed.
Future<List<String>> _offered(WidgetTester t) async {
  await t.tap(_partyField);
  await t.pumpAndSettle();
  final tiles = find.descendant(
      of: find.byType(ListView).last, matching: find.byType(ListTile));
  final out = [
    for (final e in tiles.evaluate())
      ((e.widget as ListTile).title as Text).data!,
  ];
  // Close the list without choosing: a tap inside the dialog, off the
  // field.
  await t.tap(find.text('New Journal'), warnIfMissed: false);
  await t.pumpAndSettle();
  return out;
}

Future<void> _choose(WidgetTester t, String typed, String option) async {
  await t.tap(_partyField);
  await t.pumpAndSettle();
  await t.enterText(_partyField, typed);
  await t.pumpAndSettle();
  await t.tap(find.text(option).last);
  await t.pumpAndSettle();
}

Future<void> _amount(WidgetTester t, String v) =>
    t.enterText(find.widgetWithText(TextField, 'Amount (PKR) *'), v);

Future<void> _save(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('voucher-save')));
  await t.pumpAndSettle();
}

String _readBack(WidgetTester t) =>
    t.widget<Text>(find.textContaining('will be posted to the ledger')).data!;

Future<void> _pumpStatement(WidgetTester t, List<FinTxn> txns, String name) async {
  t.view.physicalSize = const Size(1500, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
          email: 'tester@example.invalid',
          name: 'Tester',
          department: Department.superAdmin))),
      finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
      partiesProvider.overrideWith((ref) => Stream.value(_parties)),
      invoicesProvider
          .overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: const MaterialApp(
        home: Scaffold(body: PartyStatementsScreen(type: 'agent'))),
  ));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('statement-party')));
  await t.pumpAndSettle();
  await t.tap(find.text(name).last);
  await t.pumpAndSettle();
}

void main() {
  group('which accounts belong to a party', () {
    test('receivable and payable accounts and their sub-heads', () {
      for (final id in [
        'ar', 'ar_agents', 'ar_customers', 'ar_vip', 'ar_xyz', 'ap', //
        'ap_vendors',
      ]) {
        expect(isPartyAccount(id), isTrue, reason: id);
      }
      for (final id in [
        'cash', 'bank', 'vendor_advances', 'customer_advances', //
        'sales_umrah', 'commission_income', 'arrears', 'apples', 'Jc1',
      ]) {
        expect(isPartyAccount(id), isFalse, reason: id);
      }
    });

    test('a sub-head offers only the parties filed under it', () {
      expect(_names(partiesForAccount('ar_agents', _parties)),
          ['Test Agent Alpha', 'Test Customer Xray']);
      expect(_names(partiesForAccount('ar_customers', _parties)),
          ['Test Customer Bravo']);
      expect(_names(partiesForAccount('ar_vip', _parties)), ['Test Agent Vip']);
      expect(_names(partiesForAccount('ar_xyz', _parties)),
          ['Test Agent Karachi']);
      expect(_names(partiesForAccount('ap_vendors', _parties)),
          ['Test Vendor Victor']);
    });

    test('a control account offers every switched-on party of its side', () {
      expect(_names(partiesForAccount('ar', _parties)), [
        'Test Agent Alpha', 'Test Agent Vip', 'Test Agent Karachi', //
        'Test Customer Bravo', 'Test Customer Xray',
      ]);
      expect(_names(partiesForAccount('ap', _parties)), ['Test Vendor Victor']);
      expect(partiesForAccount('cash', _parties), isEmpty);
    });
  });

  group('the journal plan', () {
    test('Dr Receivable - Travel Agents names the agent and posts there', () {
      final p = _plan('ar_agents', 'cash', 'agA');
      expect(p.refusal, isNull);
      expect((p.debit, p.credit, p.partyId), ('ar_agents', 'cash', 'agA'));
      expect(p.subHeadName, 'Receivable - Travel Agents');
    });

    test('a receivable side with nobody named is refused', () {
      expect(_plan('ar_agents', 'cash', null).refusal,
          'Choose the travel agent or customer this entry is for.');
      expect(_plan('cash', 'ar', null).refusal,
          'Choose the travel agent or customer this entry is for.');
    });

    test('a payable side asks for the vendor', () {
      expect(_plan('cash', 'ap_vendors', null).refusal,
          'Choose the vendor this entry is for.');
      final p = _plan('ap_vendors', 'bank', 'veV');
      expect((p.debit, p.credit, p.partyId), ('ap_vendors', 'bank', 'veV'));
      expect(p.subHeadName, 'Payable - Vendors');
    });

    test('the control account posts to the party\'s own sub-head', () {
      final vip = _plan('ar', 'cash', 'agVip');
      expect((vip.debit, vip.credit, vip.partyId), ('ar_vip', 'cash', 'agVip'));
      expect(vip.subHeadName, 'Receivable - VIP Agents');
      final a = _plan('cash', 'ar', 'agA');
      expect((a.debit, a.credit), ('cash', 'ar_agents'));
      final v = _plan('cash', 'ap', 'veV');
      expect((v.debit, v.credit), ('cash', 'ap_vendors'));
    });

    test('an agent under a custom sub-head (ar_xyz) posts there', () {
      final p = _plan('ar_xyz', 'bank', 'agK');
      expect((p.debit, p.credit, p.partyId), ('ar_xyz', 'bank', 'agK'));
      expect(p.subHeadName, 'Receivable - Karachi Agents');
      expect(_plan('ar', 'bank', 'agK').debit, 'ar_xyz');
    });

    test('a party not filed under the chosen sub-head is refused', () {
      expect(_plan('ar_vip', 'cash', 'agA').refusal,
          'Test Agent Alpha is not filed under Receivable - VIP Agents. '
          'Choose again.');
      expect(_plan('ar_agents', 'cash', 'veV').refusal,
          'Test Vendor Victor is not filed under Receivable - Travel Agents. '
          'Choose again.');
      // Disabled while the voucher was open: said as it is (review F4b).
      expect(_plan('ar', 'cash', 'agOff').refusal,
          'Test Agent Off is disabled. Choose another, or enable them again '
          'from the Disabled list in Travel Agents.');
    });

    test('two party sides are refused in plain words', () {
      for (final (dr, cr) in [
        ('ar_agents', 'ap_vendors'),
        ('ap', 'ar_customers'),
        ('ar_agents', 'ar_customers'),
      ]) {
        expect(_plan(dr, cr, 'agA').refusal,
            journalBothPartiesRefusal(dr, cr, _accounts));
      }
      expect(journalBothPartiesRefusal('ar_agents', 'ap_vendors', _accounts),
          contains('one voucher can name only one of them'));
    });

    test('no party account: posted as chosen, with no party', () {
      final p = _plan('bank', 'cash', 'agA');
      expect(p.refusal, isNull);
      expect((p.debit, p.credit, p.partyId), ('bank', 'cash', null));
    });

    test('a switched-off or missing sub-head is refused; a missing default '
        'is created before posting', () {
      final off = [
        for (final a in _accounts)
          a.id == 'ar_xyz'
              ? FinAccount.fromMap(
                  a.id, {...a.toMap(), 'enabled': false})
              : a,
      ];
      expect(_plan('ar', 'cash', 'agK', accounts: off).refusal,
          'Test Agent Karachi is filed under Receivable - Karachi Agents, '
          'which is switched off in Chart of Accounts. Switch it on, or file '
          'Test Agent Karachi under another sub-head, then post again.');
      final gone = [for (final a in _accounts) if (a.id != 'ar_xyz') a];
      expect(_plan('ar', 'cash', 'agK', accounts: gone).refusal,
          contains('no longer in Chart of Accounts'));
      final noDefault = [for (final a in _accounts) if (a.id != 'ar_agents') a];
      final p = _plan('ar', 'cash', 'agA', accounts: noDefault);
      expect(p.refusal, isNull);
      expect(p.debit, 'ar_agents');
    });
  });

  group('where the posted journal shows', () {
    final sale = FinTxn(
        id: 's1',
        voucher: VoucherType.sale,
        date: DateTime(2026, 12, 1),
        debitAccountId: 'ar_agents',
        creditAccountId: 'sales_umrah',
        amountPkr: 100000,
        partyId: 'agA',
        refNo: 'MF-INV-TEST-1');
    final receipt = FinTxn(
        id: 'r1',
        voucher: VoucherType.receipt,
        date: DateTime(2026, 12, 5),
        debitAccountId: 'cash',
        creditAccountId: 'ar_agents',
        amountPkr: 40000,
        partyId: 'agA',
        refNo: 'MF-RCP-TEST-1');

    test('the agent\'s balance and the sub-head ledger agree', () {
      // Paying the agent: Dr Receivable - Travel Agents / Cr Cash.
      final j = _posted(_plan('ar_agents', 'cash', 'agA'), 'MF-VCH-TEST-J1',
          5000);
      final txns = [sale, receipt, j];
      expect(partyBalance(_agentA, txns), 65000);
      final byId = {for (final a in _accounts) a.id: a};
      expect(accountLedgerBalance(byId['ar_agents']!, txns), 65000);
      final gl = buildLedger(txns: txns, accounts: byId, accountId: 'ar_agents');
      expect(gl.closing, 65000);
      // Everyone owed in the party views = the receivable books.
      num dash(List<FinTxn> tx) => _parties
          .where((p) => p.isReceivable && p.enabled)
          .fold<num>(0, (s, p) => s + partyBalance(p, tx));
      num books(List<FinTxn> tx) => _accounts
          .where((a) => isReceivableControl(a.id))
          .fold<num>(0, (s, a) => s + accountLedgerBalance(a, tx));
      expect(dash(txns), books(txns));
    });

    test('a custom sub-head agent: the balance and that ledger', () {
      final j = _posted(_plan('ar', 'bank', 'agK'), 'MF-VCH-TEST-K1', 2500);
      expect(j.debitAccountId, 'ar_xyz');
      expect(partyBalance(_agentK, [j]), 2500);
      final xyz = _accounts.firstWhere((a) => a.id == 'ar_xyz');
      expect(accountLedgerBalance(xyz, [j]), 2500);
    });

    test('a vendor journal lowers what we owe the vendor', () {
      final bill = FinTxn(
          id: 'b1',
          voucher: VoucherType.bill,
          date: DateTime(2026, 12, 1),
          debitAccountId: 'cos_umrah',
          creditAccountId: 'ap_vendors',
          amountPkr: 9000,
          partyId: 'veV',
          refNo: 'MF-BILL-TEST');
      final j = _posted(_plan('ap_vendors', 'bank', 'veV'), 'MF-VCH-V1', 4000);
      expect(partyBalance(_vendorV, [bill, j]), 5000);
    });

    testWidgets('the journal is on the agent\'s statement', (t) async {
      final j = _posted(_plan('ar_agents', 'cash', 'agA'), 'MF-VCH-TEST-J1',
          5000);
      await _pumpStatement(t, [sale, receipt, j], 'Test Agent Alpha');
      expect(find.textContaining('MF-VCH-TEST-J1'), findsWidgets);
      expect(find.text('Rs 65,000'), findsWidgets);
      expect(find.text('Rs 60,000'), findsNothing);
    });

    testWidgets('a custom sub-head agent\'s statement shows it too',
        (t) async {
      final j = _posted(_plan('ar', 'bank', 'agK'), 'MF-VCH-TEST-K1', 2500);
      await _pumpStatement(t, [j], 'Test Agent Karachi');
      expect(find.textContaining('MF-VCH-TEST-K1'), findsWidgets);
      expect(find.text('Rs 2,500'), findsWidgets);
    });
  });

  group('the Journal voucher dialog', () {
    testWidgets('Dr Receivable - Travel Agents cannot be saved without the '
        'agent; with the agent it reads back the agent and the sub-head',
        (t) async {
      await _open(t, VoucherType.journal);
      expect(find.byKey(const ValueKey('voucher-journal-party')), findsNothing);
      await _pick(t, 'voucher-debit-account', 'ar_agents');
      await _pick(t, 'voucher-credit-account', 'cash');
      expect(find.widgetWithText(TextField, 'Travel agent or customer *'),
          findsOneWidget);
      expect(await _offered(t),
          ['AG-0001 · Test Agent Alpha', 'Test Customer Xray']);

      await _amount(t, '5000');
      await _save(t);
      expect(find.text('Choose the travel agent or customer this entry is '
          'for.'), findsOneWidget);
      expect(find.text('Post voucher'), findsNothing);

      await _choose(t, 'alpha', 'AG-0001 · Test Agent Alpha');
      expect(
          find.text('Will be posted to the account of Test Agent Alpha, under '
              'Receivable - Travel Agents.'),
          findsOneWidget);
      await _save(t);
      expect(find.text('Post voucher'), findsOneWidget);
      expect(_readBack(t),
          contains('· Rs 5,000 · Test Agent Alpha (Receivable - Travel '
              'Agents) will be posted'));
    });

    testWidgets('a payable side asks for the vendor', (t) async {
      await _open(t, VoucherType.journal);
      await _pick(t, 'voucher-debit-account', 'cash');
      await _pick(t, 'voucher-credit-account', 'ap_vendors');
      expect(find.widgetWithText(TextField, 'Vendor *'), findsOneWidget);
      expect(await _offered(t), ['Test Vendor Victor']);
      await _amount(t, '1200');
      await _save(t);
      expect(find.text('Choose the vendor this entry is for.'), findsOneWidget);
      await _choose(t, 'victor', 'Test Vendor Victor');
      await _save(t);
      expect(_readBack(t), contains('Test Vendor Victor (Payable - Vendors)'));
    });

    testWidgets('the control account offers every agent and customer and '
        'posts to the chosen one\'s sub-head', (t) async {
      await _open(t, VoucherType.journal);
      await _pick(t, 'voucher-debit-account', 'cash');
      await _pick(t, 'voucher-credit-account', 'ar');
      expect(await _offered(t), [
        'AG-0001 · Test Agent Alpha', 'Test Agent Vip', //
        'Test Agent Karachi', 'Test Customer Bravo', 'Test Customer Xray',
      ]);
      await _choose(t, 'vip', 'Test Agent Vip');
      expect(
          find.text('Will be posted to the account of Test Agent Vip, under '
              'Receivable - VIP Agents.'),
          findsOneWidget);
      await _amount(t, '700');
      await _save(t);
      expect(_readBack(t), contains('Test Agent Vip (Receivable - VIP Agents)'));
    });

    testWidgets('an agent under a custom sub-head (ar_xyz)', (t) async {
      await _open(t, VoucherType.journal);
      await _pick(t, 'voucher-debit-account', 'ar_xyz');
      await _pick(t, 'voucher-credit-account', 'bank');
      expect(await _offered(t), ['Test Agent Karachi']);
      await _choose(t, 'karachi', 'Test Agent Karachi');
      await _amount(t, '2500');
      await _save(t);
      expect(_readBack(t),
          contains('Test Agent Karachi (Receivable - Karachi Agents)'));
    });

    testWidgets('both sides party accounts: refused, inline and on save',
        (t) async {
      await _open(t, VoucherType.journal);
      await _pick(t, 'voucher-debit-account', 'ar_agents');
      await _pick(t, 'voucher-credit-account', 'ap_vendors');
      expect(find.byKey(const ValueKey('voucher-journal-party')), findsNothing);
      expect(find.byKey(const ValueKey('voucher-journal-both')), findsOneWidget);
      await _amount(t, '900');
      await _save(t);
      expect(
          find.text(journalBothPartiesRefusal(
              'ar_agents', 'ap_vendors', _accounts)),
          findsNWidgets(2));
      expect(find.text('Post voucher'), findsNothing);
    });

    testWidgets('cash to bank: no picker, no party, as before', (t) async {
      await _open(t, VoucherType.journal);
      await _pick(t, 'voucher-debit-account', 'bank');
      await _pick(t, 'voucher-credit-account', 'cash');
      expect(find.byKey(const ValueKey('voucher-journal-party')), findsNothing);
      await _amount(t, '5000');
      await _save(t);
      expect(
          RegExp(r'^Voucher MF-VCH-\S+ · Rs 5,000 will be posted')
              .hasMatch(_readBack(t)),
          isTrue,
          reason: _readBack(t));
    });

    testWidgets('changing the account drops a party it no longer offers',
        (t) async {
      await _open(t, VoucherType.journal);
      await _pick(t, 'voucher-debit-account', 'ar_agents');
      await _pick(t, 'voucher-credit-account', 'cash');
      await _choose(t, 'alpha', 'AG-0001 · Test Agent Alpha');
      // The control account still offers Agent Alpha: kept.
      await _pick(t, 'voucher-debit-account', 'ar');
      expect(find.widgetWithText(TextField, 'AG-0001 · Test Agent Alpha'),
          findsOneWidget);
      // The VIP sub-head does not: dropped.
      await _pick(t, 'voucher-debit-account', 'ar_vip');
      expect(find.widgetWithText(TextField, 'AG-0001 · Test Agent Alpha'),
          findsNothing);
      await _amount(t, '100');
      await _save(t);
      expect(find.text('Choose the travel agent or customer this entry is '
          'for.'), findsOneWidget);
    });

    test('the save posts exactly what the plan says', () {
      // The test bench has no database, so the write itself cannot run
      // here: pin the two lines that carry the plan into the voucher.
      final src =
          File('lib/features/admin/admin_finance.dart').readAsStringSync();
      expect(src,
          contains('VoucherType.journal => (journal!.debit, journal.credit)'));
      expect(src,
          contains('partyId: type == VoucherType.journal ? journal!.partyId '
              ': _partyId'));
      expect(src, contains('final sameParty = storedParty == txn.partyId;'));
    });

    testWidgets('debit and credit still offer every switched-on account but '
        'Journal Clearing', (t) async {
      final accounts = [
        ..._accounts,
        const FinAccount(
            id: 'old', name: 'Old Account', type: AccountType.asset,
            enabled: false),
      ];
      await _open(t, VoucherType.journal, accounts: accounts);
      final want = [
        for (final a in accounts)
          if (a.enabled && a.name != 'Journal Clearing') a.id,
      ];
      expect(want, containsAll(['ar', 'ar_agents', 'ar_customers', 'ar_vip',
        'ar_xyz', 'ap', 'ap_vendors', 'cash', 'bank']));
      expect(_accountsOf(t, 'voucher-debit-account'), want);
      expect(_accountsOf(t, 'voucher-credit-account'), want);
    });
  });

  group('transfers and expenses never post to a party account', () {
    // Someone marked Receivable - Customers as cash and re-typed Payable -
    // Vendors as an expense in Chart of Accounts.
    final mislabelled = [
      for (final a in _accounts)
        a.id == 'ar_customers'
            ? FinAccount.fromMap(a.id, {...a.toMap(), 'isCash': true})
            : a.id == 'ap_vendors'
                ? FinAccount.fromMap(a.id, {...a.toMap(), 'type': 'expense'})
                : a,
    ];

    testWidgets('a transfer does not offer them', (t) async {
      await _open(t, VoucherType.transfer, accounts: mislabelled);
      for (final field in ['voucher-from-account', 'voucher-to-account']) {
        expect(_accountsOf(t, field), ['cash', 'bank'], reason: field);
      }
    });

    testWidgets('an expense does not offer them, and refuses one as the cash '
        'account', (t) async {
      await _open(t, VoucherType.expense, accounts: [
        for (final a in mislabelled)
          if (a.id != 'cash' && a.id != 'bank') a,
      ]);
      final expenses = _accountsOf(t, 'voucher-expense-account');
      expect(expenses, isNot(contains('ap_vendors')));
      expect(expenses, contains('rent'));
      await _pick(t, 'voucher-expense-account', 'rent');
      await _amount(t, '300');
      await _save(t);
      expect(
          find.text('Receivable - Customers belongs to travel agents, '
              'customers or vendors, so it cannot be the cash or bank '
              'account. Choose a cash or bank account.'),
          findsOneWidget);
      expect(find.text('Post voucher'), findsNothing);
    });

    testWidgets('an ordinary expense is unchanged', (t) async {
      await _open(t, VoucherType.expense);
      await _pick(t, 'voucher-expense-account', 'rent');
      await _amount(t, '300');
      await _save(t);
      expect(find.text('Post voucher'), findsOneWidget);
    });
  });

  group('customer and vendor vouchers are unchanged', () {
    testWidgets('a receipt still asks for the customer, with New customer',
        (t) async {
      await _open(t, VoucherType.receipt);
      expect(find.widgetWithText(TextField, 'Customer *'), findsOneWidget);
      expect(find.byTooltip('New customer'), findsOneWidget);
      expect(find.byKey(const ValueKey('voucher-journal-party')), findsNothing);
      await _amount(t, '1000');
      await _save(t);
      expect(find.text('Select the customer.'), findsOneWidget);
    });

    testWidgets('a vendor payment still asks for the vendor', (t) async {
      await _open(t, VoucherType.payment);
      expect(find.widgetWithText(TextField, 'Vendor *'), findsOneWidget);
      expect(find.byTooltip('New vendor'), findsOneWidget);
      await _amount(t, '1000');
      await _save(t);
      expect(find.text('Select the vendor.'), findsOneWidget);
    });
  });
  // ---------------------------------------------------------------------
  // Review follow-ups (F1-F4), 19 Dec.
  // ---------------------------------------------------------------------

  group('F1 a journal marks no bill or invoice paid, and says so', () {
    test('said when a vendor is debited or an agent or customer credited',
        () {
      final vendorCash = journalSettlementNote(
          partyAccount: 'ap_vendors',
          partyOnDebit: true,
          otherIsCash: true,
          party: _vendorV);
      expect(
          vendorCash,
          "This lowers Test Vendor Victor's balance and statement, but marks "
          'no bill paid: Pay a vendor will still list the bills as owed. To '
          'pay a bill, use Pay a vendor instead.');
      // Not against cash or bank (a set-off): the warning, no pointer.
      expect(
          journalSettlementNote(
              partyAccount: 'ap',
              partyOnDebit: true,
              otherIsCash: false,
              party: _vendorV),
          isNot(contains('instead')));
      expect(
          journalSettlementNote(
              partyAccount: 'ar_agents',
              partyOnDebit: false,
              otherIsCash: true,
              party: _agentA),
          "This lowers Test Agent Alpha's balance and statement, but marks no "
          'invoice paid: Receive payment will still list the invoices as '
          'unpaid. To receive money against invoices, use Receive payment '
          'instead.');
      // The owner's own case (paying the agent: Dr agent) and a vendor
      // credited: nothing to warn about.
      expect(
          journalSettlementNote(
              partyAccount: 'ar_agents',
              partyOnDebit: true,
              otherIsCash: true,
              party: _agentA),
          isNull);
      expect(
          journalSettlementNote(
              partyAccount: 'ap_vendors',
              partyOnDebit: false,
              otherIsCash: true,
              party: _vendorV),
          isNull);
    });

    testWidgets('the dialog shows it under the vendor picker', (t) async {
      await _open(t, VoucherType.journal);
      await _pick(t, 'voucher-debit-account', 'ap_vendors');
      await _pick(t, 'voucher-credit-account', 'bank');
      await _choose(t, 'victor', 'Test Vendor Victor');
      final note = t.widget<Text>(
          find.byKey(const ValueKey('voucher-journal-settlement-note')));
      expect(note.data, contains("Test Vendor Victor's balance"));
      expect(note.data, contains('To pay a bill, use Pay a vendor instead.'));
    });

    testWidgets('and under the agent picker when the agent is credited',
        (t) async {
      await _open(t, VoucherType.journal);
      await _pick(t, 'voucher-debit-account', 'cash');
      await _pick(t, 'voucher-credit-account', 'ar_agents');
      expect(
          t
              .widget<Text>(find
                  .byKey(const ValueKey('voucher-journal-settlement-note')))
              .data,
          contains('Receive payment will still list the invoices as unpaid'));
    });

    testWidgets('not when the agent is paid (Dr agent / Cr cash)', (t) async {
      await _open(t, VoucherType.journal);
      await _pick(t, 'voucher-debit-account', 'ar_agents');
      await _pick(t, 'voucher-credit-account', 'cash');
      await _choose(t, 'alpha', 'AG-0001 · Test Agent Alpha');
      expect(find.byKey(const ValueKey('voucher-journal-settlement-note')),
          findsNothing);
    });

    final bill9 = FinTxn(
        id: 'b9',
        voucher: VoucherType.bill,
        date: DateTime(2026, 12, 1),
        debitAccountId: 'cos_hotels',
        creditAccountId: 'ap',
        amountPkr: 9000,
        partyId: 'veV',
        refNo: 'MF-BILL-T9');
    FinTxn pay(String on, {String billId = 'b9'}) => FinTxn(
        id: 'p-$on-$billId',
        voucher: VoucherType.payment,
        date: DateTime(2026, 12, 5),
        debitAccountId: on,
        creditAccountId: 'bank',
        amountPkr: 9000,
        partyId: 'veV',
        billId: billId,
        refNo: 'MF-PAY-T9');

    test('Pay a vendor still counts a payment the server moved from the '
        'payable account to the vendor\'s sub-head', () {
      for (final on in ['ap', 'ap_vendors', 'ap_air']) {
        expect(
            [for (final x in vendorPayables([bill9, pay(on)], 'veV')) x.outstanding],
            [0],
            reason: on);
        // A payment naming no bill: counted against the oldest bill.
        expect(
            [
              for (final x in vendorPayables([bill9, pay(on, billId: '')], 'veV'))
                x.outstanding
            ],
            [0],
            reason: '$on, no bill named');
      }
      // A payment on no payable account is still not a bill payment.
      expect(
          [
            for (final x
                in vendorPayables([bill9, pay('vendor_advances')], 'veV'))
              x.outstanding
          ],
          [9000]);
    });

    test('a vendor paid by journal: the balance drops, the bill stays owed '
        '(what the note under the picker says)', () {
      final j = _posted(_plan('ap_vendors', 'bank', 'veV'), 'MF-VCH-T9', 9000);
      expect(partyBalance(_vendorV, [bill9, j]), 0);
      expect(
          [for (final x in vendorPayables([bill9, j], 'veV')) x.outstanding],
          [9000]);
    });
  });

  group('F2 the statement footer keeps journals apart', () {
    final sale = FinTxn(
        id: 's48',
        voucher: VoucherType.sale,
        date: DateTime(2026, 12, 2),
        debitAccountId: 'ar_agents',
        creditAccountId: 'sales_umrah',
        amountPkr: 480000,
        partyId: 'agA',
        refNo: 'MF-INV-T48');
    final receipt = FinTxn(
        id: 'r50',
        voucher: VoucherType.receipt,
        date: DateTime(2026, 12, 9),
        debitAccountId: 'bank',
        creditAccountId: 'ar_agents',
        amountPkr: 505000,
        partyId: 'agA',
        refNo: 'MF-RCP-T50');

    /// The value under a footer label.
    String stat(WidgetTester t, String label) {
      final col = find
          .ancestor(of: find.text(label).last, matching: find.byType(Column))
          .first;
      return t
          .widget<Text>(
              find.descendant(of: col, matching: find.byType(Text)).at(1))
          .data!;
    }

    testWidgets('paying the agent 25,000 is an adjustment, not invoiced',
        (t) async {
      final j = _posted(_plan('ar_agents', 'cash', 'agA'), 'MF-VCH-T25', 25000);
      await _pumpStatement(t, [sale, receipt, j], 'Test Agent Alpha');
      expect(stat(t, 'INVOICED'), 'Rs 480,000');
      expect(stat(t, 'ADJUSTMENTS'), 'Rs 25,000');
      expect(stat(t, 'RECEIVED'), 'Rs 505,000');
      expect(stat(t, 'CLOSING'), 'Rs 0');
    });

    testWidgets('a journal that lowers the balance shows in brackets',
        (t) async {
      final j = _posted(_plan('bank', 'ar_agents', 'agA'), 'MF-VCH-T5', 5000);
      await _pumpStatement(t, [sale, j], 'Test Agent Alpha');
      expect(stat(t, 'INVOICED'), 'Rs 480,000');
      expect(stat(t, 'ADJUSTMENTS'), 'Rs (5,000)');
      expect(stat(t, 'RECEIVED'), 'Rs 0');
      expect(stat(t, 'CLOSING'), 'Rs 475,000');
    });

    StatementLine line(num debit, num credit, {bool journal = false}) =>
        StatementLine(
            date: DateTime(2026, 12, 9),
            voucherLabel: journal ? 'Journal' : 'Sale Invoice',
            ref: 'X',
            details: '',
            debit: debit,
            credit: credit,
            balance: 0,
            adjustment: journal);

    test('the totals the footer and the PDF share', () {
      final t = statementTotals([
        line(480000, 0),
        line(0, 505000),
        line(25000, 0, journal: true),
        line(0, 4000, journal: true),
      ]);
      expect((t.invoiced, t.adjustments, t.received, t.anyAdjustment),
          (480000, 21000, 505000, true));
      // Opening + invoiced + adjustments - received = closing.
      expect(0 + t.invoiced + t.adjustments - t.received, -4000);
      final none = statementTotals([line(100, 0), line(0, 40)]);
      expect((none.invoiced, none.adjustments, none.received,
          none.anyAdjustment), (100, 0, 40, false));
    });

    test('the PDF builds with a journal line, converted too', () async {
      for (final (cur, rate) in [('PKR', 0.0), ('SAR', 75.0)]) {
        final bytes = await buildPartyStatementPdfBytes(
            party: _agentA,
            from: DateTime(2026, 12),
            to: DateTime(2026, 12, 18),
            scopeLabel: 'All services',
            opening: 0,
            aging: const [0, 0, 0, 0],
            docSettings: const {},
            printCurrency: cur,
            printRate: rate,
            lines: [
              line(480000, 0),
              line(0, 505000),
              line(25000, 0, journal: true),
            ]);
        expect(bytes.length, greaterThan(1000), reason: cur);
      }
    });

    testWidgets('no journal: no Adjustments, the footer as before', (t) async {
      await _pumpStatement(t, [sale, receipt], 'Test Agent Alpha');
      expect(find.text('ADJUSTMENTS'), findsNothing);
      expect(stat(t, 'INVOICED'), 'Rs 480,000');
      expect(stat(t, 'RECEIVED'), 'Rs 505,000');
    });
  });

  group('F3 two party accounts: the refusal names the route', () {
    const setOff = FinAccount(
        id: 'Xs1',
        name: 'Set-off Clearing',
        type: AccountType.asset,
        group: 'Journal');
    final withSetOff = [..._accounts, setOff];

    test('with no set-off account yet: how to make one, then both vouchers',
        () {
      // Journal Clearing is in the chart but never named: it belongs to
      // Journal Entry and the voucher's lists do not offer it.
      expect(setOffAccountOf(_accounts), isNull);
      expect(
          journalBothPartiesRefusal('ap_vendors', 'ar_agents', _accounts),
          'Both accounts belong to travel agents, customers or vendors, and '
          'one voucher can name only one of them. Post it as two vouchers '
          'through Set-off Clearing (make it once in Chart of Accounts › '
          'New Account, type Asset, not a sub-head): first Debit Payable - '
          'Vendors and Credit Set-off Clearing, naming the vendor; then Debit '
          'Set-off Clearing and Credit Receivable - Travel Agents, naming the '
          'travel agent or customer. Once both are posted, Set-off Clearing '
          'is back to zero.');
    });

    test('with one: it is named, and only a usable one', () {
      expect(setOffAccountOf(withSetOff)?.id, 'Xs1');
      expect(
          journalBothPartiesRefusal('ar_agents', 'ar_customers', withSetOff),
          allOf(
              contains('through Set-off Clearing: first Debit Receivable - '
                  'Travel Agents and Credit Set-off Clearing'),
              isNot(contains('make it once'))));
      final off = [
        ..._accounts,
        FinAccount.fromMap('Xs1', {...setOff.toMap(), 'enabled': false}),
        FinAccount.fromMap('Xs2', {...setOff.toMap(), 'isCash': true}),
      ];
      expect(setOffAccountOf(off), isNull);
    });

    test('the route posts: each voucher names one party, the set-off '
        'account comes back to zero', () {
      final v1 = _plan('ap_vendors', 'Xs1', 'veV', accounts: withSetOff);
      final v2 = _plan('Xs1', 'ar_agents', 'agA', accounts: withSetOff);
      expect((v1.refusal, v1.debit, v1.credit, v1.partyId),
          (null, 'ap_vendors', 'Xs1', 'veV'));
      expect((v2.refusal, v2.debit, v2.credit, v2.partyId),
          (null, 'Xs1', 'ar_agents', 'agA'));
      final bill = FinTxn(
          id: 'b1',
          voucher: VoucherType.bill,
          date: DateTime(2026, 12, 1),
          debitAccountId: 'cos_umrah',
          creditAccountId: 'ap_vendors',
          amountPkr: 9000,
          partyId: 'veV');
      final sale = FinTxn(
          id: 's1',
          voucher: VoucherType.sale,
          date: DateTime(2026, 12, 1),
          debitAccountId: 'ar_agents',
          creditAccountId: 'sales_umrah',
          amountPkr: 20000,
          partyId: 'agA');
      final txns = [
        bill,
        sale,
        _posted(v1, 'MF-VCH-SO1', 9000),
        _posted(v2, 'MF-VCH-SO2', 9000),
      ];
      expect(partyBalance(_vendorV, txns), 0);
      expect(partyBalance(_agentA, txns), 11000);
      expect(accountLedgerBalance(setOff, txns), 0);
    });

    testWidgets('the set-off account is offered on both sides of the voucher',
        (t) async {
      await _open(t, VoucherType.journal, accounts: withSetOff);
      expect(_accountsOf(t, 'voucher-debit-account'), contains('Xs1'));
      expect(_accountsOf(t, 'voucher-credit-account'), contains('Xs1'));
      expect(_accountsOf(t, 'voucher-debit-account'), isNot(contains('Jc1')));
    });
  });

  group('F4 parties that cannot be posted to are marked at once', () {
    final closed = [
      ..._accounts,
      const FinAccount(
          id: 'ar_closed',
          name: 'Receivable - Closed Agents',
          type: AccountType.asset,
          group: 'Receivables',
          parentId: 'ar',
          enabled: false),
    ];
    const agClosed = Party(
        id: 'agC',
        name: 'Test Agent Closed',
        type: 'agent',
        accountId: 'ar_closed');
    const agGone = Party(
        id: 'agG', name: 'Test Agent Gone', type: 'agent', accountId: 'ar_gone');
    final ps = [_agentA, agClosed, agGone];

    test('the tag beside a party whose sub-head is off or gone', () {
      expect(subHeadProblemTag(agClosed, closed), 'its sub-head is switched off');
      expect(subHeadProblemTag(agGone, closed),
          'its sub-head is no longer in the chart');
      expect(subHeadProblemTag(_agentA, closed), isNull);
    });

    testWidgets('on the control account: marked in the list, and the reason '
        'shows under the field as soon as one is chosen', (t) async {
      await _open(t, VoucherType.journal, accounts: closed, parties: ps);
      await _pick(t, 'voucher-debit-account', 'ar');
      await _pick(t, 'voucher-credit-account', 'cash');
      await t.tap(_partyField);
      await t.pumpAndSettle();
      expect(find.text('Agent · its sub-head is switched off'), findsOneWidget);
      expect(find.text('Agent · its sub-head is no longer in the chart'),
          findsOneWidget);
      await t.tap(find.text('New Journal'), warnIfMissed: false);
      await t.pumpAndSettle();
      await _choose(t, 'closed', 'Test Agent Closed');
      const reason = 'Test Agent Closed is filed under Receivable - Closed '
          'Agents, which is switched off in Chart of Accounts. Switch it on, '
          'or file Test Agent Closed under another sub-head, then post again.';
      expect(
          t
              .widget<Text>(
                  find.byKey(const ValueKey('voucher-journal-party-note')))
              .data,
          reason);
      expect(find.textContaining('Will be posted'), findsNothing);
      await _amount(t, '100');
      await _save(t);
      expect(find.text('Post voucher'), findsNothing);
    });
  });
}
