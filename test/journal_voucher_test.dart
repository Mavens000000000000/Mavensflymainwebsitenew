// Owner, 20 Dec 05:10 + 05:38 correction (Punjabi): Journal Voucher
// general adjustment ke liye hai — vendor payment, refund, loss,
// koi bhi adjustment. Bank lazmi nahi. Pehle sub-head choose karna
// limitation hai: form open rakho, ek search mein koi bhi account
// (client, agent, vendor, bank, cash, expense), receivables/agents
// concept show na karo; backend te account ka sub-head khud hit/link
// ho jaye. Account nahi hai te nava bana lo, woh bhi ithe show ho.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/design/typography.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/admin_providers.dart'
    show AdminRepo, adminRepoProvider, finPermsProvider;

import 'support/test_output.dart';

FinAccount _a(String id) {
  final base = kDefaultAccounts[id]!;
  return FinAccount(
    id: id,
    name: base.name,
    type: base.type,
    group: base.group,
    parentId: base.parentId,
    isCash: base.isCash,
    order: base.order,
  );
}

const _ubl = FinAccount(
    id: 'ubl_bank',
    name: 'UBL Bank',
    type: AccountType.asset,
    group: 'Cash & Bank',
    isCash: true,
    openingPkr: 200000,
    order: 3);
const _loss = FinAccount(
    id: 'loss_adjustment',
    name: 'Loss on Adjustment',
    type: AccountType.expense,
    group: 'Operating Expenses',
    order: 15);
const _clearing = FinAccount(
    id: 'clearing',
    name: 'Journal Clearing',
    type: AccountType.equity,
    group: 'System');

final _accounts = <FinAccount>[
  _a(kCashId),
  _a(kBankId),
  _ubl,
  _a(kAccountsReceivableId),
  _a(kAgentsSubHeadId),
  _a(kCustomersSubHeadId),
  _a('vendor_advances'),
  _a(kAccountsPayableId),
  _a(kVendorsSubHeadId),
  _a('customer_advances'),
  _a('sales_umrah'),
  _a('cos_umrah'),
  _a('salaries'),
  _a('rent'),
  _loss,
  _a('owner_capital'),
];

const _gill = Party(
    id: 'party-gill',
    name: 'Gill Travel',
    type: 'agent',
    code: 'AG-0007',
    phone: '0300 1234567',
    openingPkr: -50000);
const _customer = Party(
    id: 'party-customer',
    name: 'Test Traveller One',
    type: 'customer',
    code: 'CU-0012',
    openingPkr: 25000);
const _kashif = Party(
    id: 'party-kashif',
    name: 'kashif MTTL',
    type: 'vendor',
    code: 'VN-0003',
    openingPkr: 108570);
const _parties = [_gill, _customer, _kashif];

List<FinTxn> _refundTxns() => buildJournalTxns(
      lines: const [
        (
          accountId: kAgentsSubHeadId,
          partyId: 'party-gill',
          debit: true,
          amount: 50000, showCurrency: 'PKR', showRate: 1
        ),
        (accountId: 'ubl_bank', partyId: null, debit: false, amount: 50000, showCurrency: 'PKR', showRate: 1),
      ],
      clearingId: 'clearing',
      date: DateTime(2026, 12, 20),
      narration: 'Refund of advance to travel agent',
      refNo: 'JV-261220-001',
      reference: 'UBL online transfer',
      approved: true,
      createdBy: 'owner@mavensflytravel.com',
      accountNames: {for (final a in _accounts) a.id: a.name},
      partyNames: {for (final p in _parties) p.id: p.name},
    );

Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final loader = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await loader.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await loadMaterialIconsFont();
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await load('Inter_w800', 'Inter-ExtraBold.ttf');
}

Future<void> _shot(WidgetTester t, String name) async {
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('costing-single-mechanism-2026-12-20/screenshots/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

class _FakeRepo extends AdminRepo {
  _FakeRepo() : super(null);
  final saved = <String, Map<String, dynamic>>{};
  @override
  Future<void> saveDoc(String collection, String? id,
      Map<String, dynamic> data,
      {String? logAs}) async {
    saved['$collection/$id'] = data;
  }
}

final _repo = _FakeRepo();

Widget _app(Widget child) => ProviderScope(
      overrides: [
        adminRepoProvider.overrideWithValue(_repo),
        finPermsProvider.overrideWithValue(
            const FinanceUser(email: 'owner@mavensflytravel.com', admin: true)),
        finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
        partiesProvider.overrideWith((ref) => Stream.value(_parties)),
        fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, ThemeData.light()),
          home: Scaffold(body: child),
        ),
      ),
    );

Future<void> _settle(WidgetTester t) async {
  // pumpAndSettle never settles here: the autofocused form's cursor
  // blink keeps scheduling frames. Fixed pumps are enough.
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}


Future<void> _pickAccountByName(
    WidgetTester t, int line, String typed) async {
  await t.enterText(
      find.byKey(ValueKey('journal-account-field-$line')), typed);
  await _settle(t);
  await t.tap(find.text(typed).last);
  await _settle(t);
}

void main() {
  group('open account search: any account, backend sub-head', () {
    test('one list: parties + chart, control accounts not offered', () {
      final options = journalAccountOptions(_accounts, _parties);
      final names = options.map((o) => o.name);
      expect(names, containsAll(['Gill Travel', 'Test Traveller One',
        'kashif MTTL', 'UBL Bank', 'Cash in Hand', 'Loss on Adjustment']));
      // No receivable/payable concept on the form.
      expect(options.map((o) => o.accountId),
          isNot(contains(kAccountsReceivableId)));
      expect(options.map((o) => o.accountId),
          isNot(contains(kAccountsPayableId)));
      // Backend mapping: party -> own sub-head + partyId.
      final gill = options.singleWhere((o) => o.name == 'Gill Travel');
      expect(gill.accountId, kAgentsSubHeadId);
      expect(gill.partyId, 'party-gill');
      final kashif = options.singleWhere((o) => o.name == 'kashif MTTL');
      expect(kashif.accountId, kVendorsSubHeadId);
      expect(kashif.partyId, 'party-kashif');
      final ubl = options.singleWhere((o) => o.name == 'UBL Bank');
      expect(ubl.accountId, 'ubl_bank');
      expect(ubl.partyId, isNull);
    });

    test('search by name, code, phone, head', () {
      final options = journalAccountOptions(_accounts, _parties);
      expect(journalSearchAccounts(options, 'gill').single.name,
          'Gill Travel');
      expect(journalSearchAccounts(options, 'AG-0007').single.name,
          'Gill Travel');
      expect(journalSearchAccounts(options, '0300123').single.name,
          'Gill Travel');
      expect(journalSearchAccounts(options, 'loss').single.name,
          'Loss on Adjustment');
      expect(journalSearchAccounts(options, 'bank').map((o) => o.name),
          contains('UBL Bank'));
    });
  });

  group('balanced double entry', () {
    test('refund balances; unbalanced and party-less control do not', () {
      expect(
          journalBalanced(const [
            (accountId: kAgentsSubHeadId, partyId: 'party-gill',
                debit: true, amount: 50000, showCurrency: 'PKR', showRate: 1),
            (accountId: 'ubl_bank', partyId: null,
                debit: false, amount: 50000, showCurrency: 'PKR', showRate: 1),
          ]),
          isTrue);
      expect(
          journalBalanced(const [
            (accountId: kAgentsSubHeadId, partyId: 'party-gill',
                debit: true, amount: 50000, showCurrency: 'PKR', showRate: 1),
            (accountId: 'ubl_bank', partyId: null,
                debit: false, amount: 49000, showCurrency: 'PKR', showRate: 1),
          ]),
          isFalse);
      // Control line without the client/agent/vendor named: refused,
      // or the subledger could never reconcile to the control.
      expect(
          journalBalanced(const [
            (accountId: kAgentsSubHeadId, partyId: null,
                debit: true, amount: 50000, showCurrency: 'PKR', showRate: 1),
            (accountId: 'ubl_bank', partyId: null,
                debit: false, amount: 50000, showCurrency: 'PKR', showRate: 1),
          ]),
          isFalse);
    });

    test('refund hits agent ledger, sub-head, bank; clearing nets zero',
        () {
      final txns = _refundTxns();
      expect(txns, hasLength(2));
      expect(txns.first.partyId, 'party-gill');
      expect(txns.first.debitAccountId, kAgentsSubHeadId);
      expect(txns.first.description, contains('Gill Travel'));
      expect(txns.first.description, contains('Receivable - Travel Agents'));
      expect(txns.first.description, contains('Ref UBL online transfer'));
      // Agent advance -50,000 (we owed) -> refund debit -> 0.
      expect(partyBalance(_gill, txns), 0);
      // Bank 200,000 opening -> 150,000.
      expect(accountDisplayBalance(_ubl, txns), 150000);
      // Sub-head rollup moved by the same 50,000 debit.
      expect(accountDisplayBalance(_a(kAgentsSubHeadId), txns), 50000);
      expect(accountLedgerBalance(_clearing, txns), 0);
    });

    test('vendor payment journal settles the vendor ledger', () {
      final txns = buildJournalTxns(
        lines: const [
          (accountId: kVendorsSubHeadId, partyId: 'party-kashif',
              debit: true, amount: 108570, showCurrency: 'PKR', showRate: 1),
          (accountId: 'ubl_bank', partyId: null,
              debit: false, amount: 108570, showCurrency: 'PKR', showRate: 1),
        ],
        clearingId: 'clearing',
        date: DateTime(2026, 12, 20),
        narration: 'Vendor payment — Umrah visas',
        refNo: 'JV-261220-002',
        approved: true,
        createdBy: 'owner@mavensflytravel.com',
      );
      expect(partyBalance(_kashif, txns), 0);
      expect(accountDisplayBalance(_ubl, txns), 91430);
    });

    test('loss adjustment: Dr loss head, Cr customer — no bank needed',
        () {
      final txns = buildJournalTxns(
        lines: const [
          (accountId: 'loss_adjustment', partyId: null,
              debit: true, amount: 25000, showCurrency: 'PKR', showRate: 1),
          (accountId: kCustomersSubHeadId, partyId: 'party-customer',
              debit: false, amount: 25000, showCurrency: 'PKR', showRate: 1),
        ],
        clearingId: 'clearing',
        date: DateTime(2026, 12, 20),
        narration: 'Balance written off as loss on adjustment',
        refNo: 'JV-261220-003',
        approved: true,
        createdBy: 'owner@mavensflytravel.com',
      );
      expect(accountDisplayBalance(_loss, txns), 25000);
      expect(partyBalance(_customer, txns), 0);
      expect(accountLedgerBalance(_clearing, txns), 0);
    });
  });

  testWidgets('screenshot: refund journal voucher filled', (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(1400, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const JournalEntryScreen()));
    await _settle(t);

    await t.enterText(
        find.widgetWithText(TextField, 'Narration / description *'),
        'Refund of advance to travel agent');
    await t.enterText(
        find.byKey(const ValueKey('journal-reference')),
        'UBL online transfer');
    // Open search: no sub-head step anywhere on the form.
    expect(find.text('Head / sub-head'), findsNothing);
    expect(find.text('Choose a sub-head first'), findsNothing);
    await _pickAccountByName(t, 0, 'Gill Travel');
    await _pickAccountByName(t, 1, 'UBL Bank');
    await t.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('journal-amount-0')),
            matching: find.byType(TextField)),
        '50000');
    await t.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('journal-amount-1')),
            matching: find.byType(TextField)),
        '50000');
    await _settle(t);
    expect(find.text('BALANCED'), findsOneWidget);
    await _shot(t, '16-journal-voucher-open-search.png');
  });

  testWidgets('screenshot: loss adjustment journal voucher', (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(1400, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const JournalEntryScreen()));
    await _settle(t);

    await t.enterText(
        find.widgetWithText(TextField, 'Narration / description *'),
        'Balance written off as loss on adjustment');
    await _pickAccountByName(t, 0, 'Loss on Adjustment');
    await _pickAccountByName(t, 1, 'Test Traveller One');
    await t.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('journal-amount-0')),
            matching: find.byType(TextField)),
        '25000');
    await t.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('journal-amount-1')),
            matching: find.byType(TextField)),
        '25000');
    await _settle(t);
    expect(find.text('BALANCED'), findsOneWidget);
    await _shot(t, '09-journal-voucher-loss-adjustment.png');
  });

  testWidgets('new account inline: created and chosen on the line',
      (t) async {
    t.view.physicalSize = const Size(1400, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const JournalEntryScreen()));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('journal-new-0')));
    await _settle(t);
    await t.tap(find.text('New account').last);
    await _settle(t);
    await t.enterText(
        find.byKey(const ValueKey('journal-new-account-name')),
        'Bad Debt Written Off');
    await t.tap(find.text('Save account'));
    await _settle(t);
    // Saved to the chart and shown chosen on the line at once.
    expect(_repo.saved.keys.single, startsWith('finAccounts/acct_'));
    expect(_repo.saved.values.single['name'], 'Bad Debt Written Off');
    expect(find.text('Bad Debt Written Off'), findsOneWidget);
  });

  testWidgets('screenshot: ledger result of the refund', (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(1100, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final txns = _refundTxns();
    String rs(num v) => 'PKR ${v.toStringAsFixed(0)}';
    Widget row(String a, String b, String c, {bool bold = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            Expanded(
                flex: 3,
                child: Text(a,
                    style: AppType.body().copyWith(
                        fontWeight:
                            bold ? FontWeight.w700 : FontWeight.w500))),
            Expanded(
                flex: 2,
                child: Text(b,
                    style: AppType.body(color: cc.textSecondary))),
            Expanded(
                child: Text(c,
                    textAlign: TextAlign.right,
                    style: AppType.body().copyWith(
                        fontWeight:
                            bold ? FontWeight.w700 : FontWeight.w500))),
          ]),
        );
    await t.pumpWidget(_app(Container(
      color: cc.paper,
      padding: const EdgeInsets.all(28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Journal Voucher JV-261220-001 — ledger result',
            style: AppType.h2()),
        const SizedBox(height: 4),
        Text(
            'Refund of advance to travel agent · Ref UBL online transfer',
            style: AppType.body(color: cc.textSecondary)),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: cc.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cc.line)),
          child: Column(children: [
            row('Ledger', 'Entry', 'Balance after', bold: true),
            const Divider(),
            row('Gill Travel (AG-0007) — travel agent account',
                'Dr ${rs(50000)}', rs(partyBalance(_gill, txns))),
            row('Receivable - Travel Agents (sub-head)',
                'Dr ${rs(50000)}',
                rs(accountDisplayBalance(_a(kAgentsSubHeadId), txns))),
            row('UBL Bank (Cash & Bank)', 'Cr ${rs(50000)}',
                rs(accountDisplayBalance(_ubl, txns))),
            row('Journal Clearing (system)', 'nets to zero',
                rs(accountLedgerBalance(_clearing, txns))),
          ]),
        ),
        const SizedBox(height: 14),
        Text(
            'Agent advance settled, bank reduced, sub-head and agent '
            'ledger moved together — control reconciles to subledger.',
            style: AppType.body(color: cc.textSecondary)),
      ]),
    )));
    await _settle(t);
    await _shot(t, '10-journal-voucher-ledger-result.png');
  });
}
