// Owner, 21 Dec: Voucher Register — (i) button / row click opens the
// full entry popup: debit account, credit account, proper entry,
// Edit, and Un-void for a voided entry. Screenshots first.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/ledger_entry_actions.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart'
    show splitTitleAtReference;

import 'support/entry_fakes.dart';
import 'support/test_output.dart';

const _gill = Party(
    id: 'a1', name: 'Gill Travel', type: 'agent', code: 'AG-0001',
    phone: '0324 4619805');
const _shah = Party(
    id: 'v1', name: 'Shah Sheraz DXB Visa', type: 'vendor', code: 'VN-0007');

final _txns = <FinTxn>[
  FinTxn(
      id: 't1', voucher: VoucherType.sale, date: DateTime(2026, 12, 20),
      debitAccountId: kAccountsReceivableId, creditAccountId: 'sales_visas',
      amountPkr: 215730, partyId: 'a1', dept: 'visas',
      refNo: 'MF-INV-20261220-0001',
      description: 'Invoice MF-INV-20261220-0001 · Umrah visas x6',
      createdBy: 'accounts@mavensflytravel.com',
      createdAt: DateTime(2026, 12, 20)),
  FinTxn(
      id: 't2', voucher: VoucherType.bill, date: DateTime(2026, 12, 20),
      debitAccountId: 'cost_visas', creditAccountId: 'payable_vendors',
      amountPkr: 7315, partyId: 'v1', dept: 'visas',
      refNo: 'MF-INV-20261219-0001-COST-3',
      description: 'Cost of invoice MF-INV-20261219-0001',
      serviceLabel: 'Umrah Visa',
      currency: 'SAR', amountFx: 95, fxRate: 77,
      details: const [
        (l: 'Travellers', v: 'Test Traveller One and 2 more'),
        (l: 'Calculation', v: 'SAR 95 total at 77 = Rs 7,315'),
      ],
      createdBy: 'accounts@mavensflytravel.com'),
  FinTxn(
      id: 't3', voucher: VoucherType.journal, date: DateTime(2026, 12, 20),
      debitAccountId: 'payable_vendors', creditAccountId: 'cost_ticketing',
      amountPkr: 600921, partyId: 'v1', dept: 'ticketing',
      refNo: 'MF-INV-20261219-0001-COST-8-REV', voided: true,
      description: 'Reversal of MF-INV-20261219-0001-COST-8',
      createdBy: 'ceo@mavensflytravel.com'),
  // Release 3 (c): the voided sale of an invoice that was cancelled.
  FinTxn(
      id: 't4', voucher: VoucherType.sale, date: DateTime(2026, 12, 20),
      debitAccountId: kAccountsReceivableId, creditAccountId: 'sales_visas',
      amountPkr: 50000, partyId: 'a1', dept: 'visas',
      refNo: 'MF-INV-20261220-0002',
      description: 'Invoice MF-INV-20261220-0002 · Umrah visas x2',
      voided: true,
      voidedBy: 'accounts@example.test',
      voidedAt: DateTime(2026, 12, 21),
      createdBy: 'accounts@example.test',
      createdAt: DateTime(2026, 12, 20)),
];

/// The cancelled invoice the voided sale t4 belongs to.
final _cancelled = InvoiceDoc(
  id: 'inv-c',
  number: 'MF-INV-20261220-0002',
  partyType: 'b2b',
  customerName: 'Sample Agency',
  phone: '',
  dept: 'visas',
  status: 'cancelled',
  items: const [InvoiceItem(title: 'Umrah Visa', qty: 2, unitPkr: 25000)],
);

/// A journal of ten lines under one number, as the Journal Voucher window
/// writes it: five debits and five credits, each against the clearing
/// account.
final _jvTen = <FinTxn>[
  for (var i = 1; i <= 5; i++)
    FinTxn(
        id: 'jv10-d$i', voucher: VoucherType.journal,
        date: DateTime(2026, 12, 21),
        debitAccountId: 'expense_$i', creditAccountId: 'clearing',
        amountPkr: 10000, refNo: 'JV-10',
        description: 'Year-end adjustment line $i',
        createdAt: DateTime(2026, 12, 21, 10)),
  for (var i = 1; i <= 5; i++)
    FinTxn(
        id: 'jv10-c$i', voucher: VoucherType.journal,
        date: DateTime(2026, 12, 21),
        debitAccountId: 'clearing', creditAccountId: 'bank_$i',
        amountPkr: 10000, refNo: 'JV-10',
        description: 'Year-end adjustment line $i',
        createdAt: DateTime(2026, 12, 21, 10)),
];

const _accounts = <FinAccount>[
  FinAccount(id: kAccountsReceivableId, name: 'Receivable - Travel Agents',
      type: AccountType.asset),
  FinAccount(id: 'sales_visas', name: 'Sales — Visas',
      type: AccountType.income),
  FinAccount(id: 'cost_visas', name: 'Cost of Sales — Visas',
      type: AccountType.expense),
  FinAccount(id: 'cost_ticketing', name: 'Cost of Sales — Ticketing',
      type: AccountType.expense),
  FinAccount(id: 'payable_vendors', name: 'Payable - Vendors',
      type: AccountType.liability),
];

const _ceo = StaffMember(
    email: 'ceo@x.com', name: 'CEO', department: Department.superAdmin);
const _accountant = StaffMember(
    email: 'acc@x.com', name: 'Accountant',
    department: Department.accounts, role: 'staff');
const _finManager =
    FinanceUser(email: 'manager@x.com', admin: true, role: 'financeManager');
const _finAccountant = FinanceUser(
    email: 'acc@x.com', role: 'accountant',
    perms: {'view': true, 'export': true, 'void': true});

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
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await loadMaterialIconsFont();
}

Future<void> _shot(WidgetTester t, String name) async {
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('voucher-register/screenshots/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _pump(WidgetTester t,
    {required StaffMember me,
    required FinanceUser fin,
    Widget body = const VouchersScreen(),
    List<FinTxn>? txns,
    Size size = const Size(1500, 1000)}) async {
  final ledger = txns ?? _txns;
  await t.runAsync(_loadFonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      finPermsProvider.overrideWithValue(fin),
      finTxnsProvider.overrideWith((ref) => Stream.value(ledger)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_gill, _shah])),
      invoicesProvider.overrideWith((ref) => Stream.value([_cancelled])),
      finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
      // Release 3: the window's actions plan and write through fakes.
      ledgerEntryWriterProvider.overrideWithValue(FakeEntryWriter()),
      entryInvoiceReaderProvider
          .overrideWithValue(FakeEntryReader(() => [_cancelled])),
      entryActionReadsProvider.overrideWithValue(
          FakeEntryReads(ledger: () => ledger, docs: () => [_cancelled])),
    ],
    child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: body),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('register rows carry the (i) button; click opens the '
      'proper Dr/Cr entry with Edit and Void (CEO)', (t) async {
    await _pump(t, me: _ceo, fin: _finManager);
    expect(find.text('Voucher Register'), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-info-t1')), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-info-t3')), findsOneWidget);
    await _shot(t, '01-voucher-register-info-button.png');
    await t.tap(find.byKey(const ValueKey('voucher-info-t2')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('voucher-detail-dialog')),
        findsOneWidget);
    expect(find.text('THE ENTRY — DEBIT / CREDIT'), findsOneWidget);
    expect(find.text('Cost of Sales — Visas'), findsWidgets);
    expect(find.text('Payable - Vendors'), findsWidgets);
    expect(find.text('Dr'), findsOneWidget);
    expect(find.text('Cr'), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-detail-edit')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-detail-void')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-detail-unvoid')),
        findsNothing);
    await _shot(t, '02-voucher-popup-entry.png');
  });

  testWidgets('voided voucher popup offers Un-void (CEO)', (t) async {
    await _pump(t, me: _ceo, fin: _finManager);
    await t.tap(find.byKey(const ValueKey('voucher-info-t3')));
    await t.pumpAndSettle();
    expect(find.textContaining('This entry is VOID'), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-detail-unvoid')),
        findsOneWidget);
    expect(find.textContaining('Un-void below'), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-detail-edit')),
        findsNothing);
    await _shot(t, '03-voucher-popup-voided-unvoid.png');
  });

  testWidgets('accountant views only: no edit, no un-void', (t) async {
    await _pump(t, me: _accountant, fin: _finAccountant);
    await t.tap(find.byKey(const ValueKey('voucher-info-t3')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('voucher-detail-dialog')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-detail-unvoid')),
        findsNothing);
    expect(find.byKey(const ValueKey('voucher-detail-edit')),
        findsNothing);
    // The VOID box does not point to a button this login has not got
    // (screens review SCR-6).
    expect(find.textContaining('This entry is VOID'), findsOneWidget);
    expect(find.textContaining('Un-void below'), findsNothing);
  });

  // Release 3 (P7, case c): a sale of a cancelled invoice is never brought
  // back from here; the window says why instead of offering Un-void.
  testWidgets('(c) the voided sale of a cancelled invoice offers no Un-void '
      'and says why', (t) async {
    await _pump(t, me: _ceo, fin: _finManager);
    await t.tap(find.byKey(const ValueKey('voucher-info-t4')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('voucher-detail-dialog')),
        findsOneWidget);
    expect(find.textContaining('This entry is VOID'), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-detail-unvoid')),
        findsNothing);
    expect(find.byKey(const ValueKey('voucher-detail-unvoid-reason')),
        findsOneWidget);
    expect(find.textContaining('MF-INV-20261220-0002, which was cancelled'),
        findsOneWidget);
    expect(find.textContaining('Voided by'), findsOneWidget);
    // A voided entry offers no Edit either.
    expect(find.byKey(const ValueKey('voucher-detail-edit')), findsNothing);
  });

  // Release 3 (P5, decision 7.4): on a phone the confirm of a ten-line
  // journal lists every line and keeps its buttons in reach.
  testWidgets('a ten-line journal\'s Void confirm at 390x844 lists every '
      'line and its button can be pressed', (t) async {
    final pressed = _jvTen.first;
    await _pump(t,
        me: _ceo,
        fin: _finManager,
        txns: [..._txns, ..._jvTen],
        size: const Size(390, 844),
        body: Builder(
            builder: (context) => Center(
                child: TextButton(
                    onPressed: () => showVoucherDetail(context, pressed),
                    child: const Text('open')))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('voucher-detail-dialog')),
        findsOneWidget);
    expect(find.text('ALL LINES OF THIS ENTRY'), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('voucher-detail-void')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('voucher-detail-void')));
    await t.pumpAndSettle();
    expect(find.textContaining('This voids the whole entry: all 10 lines.'),
        findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Void all 10 lines');
    expect(button.hitTestable(), findsOneWidget);
    expect(t.getBottomLeft(button).dy, lessThanOrEqualTo(844));
    // The lines scroll inside the question (the window beneath lists them
    // too, so the look is scoped to the confirm); the last one is reachable
    // and the button stays where it is.
    final confirm = find.byType(AlertDialog).last;
    final last =
        find.descendant(of: confirm, matching: find.textContaining('bank_5'));
    expect(last, findsOneWidget);
    await t.drag(
        find.descendant(
            of: confirm, matching: find.byType(SingleChildScrollView)),
        const Offset(0, -2000));
    await t.pumpAndSettle();
    expect(
        t.getBottomLeft(last).dy, lessThanOrEqualTo(t.getTopLeft(button).dy));
    expect(button.hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull, reason: 'nothing overflows');
    await t.tap(find.text('Cancel').last);
    await t.pumpAndSettle();
    expect(find.textContaining('This voids the whole entry'), findsNothing);
  });

  // Release 3 (C-3): a line the system took off carries who voided it and
  // the reason; the VOID box gives each row its own key, so the window of
  // such a line (the old line behind the editor after a correction) builds
  // without a duplicate-key error.
  testWidgets('the VOID box of a corrected line shows who and the reason '
      'under their own keys, without an error', (t) async {
    final corrected = FinTxn(
        id: 't3c', voucher: VoucherType.expense, date: DateTime(2026, 12, 20),
        debitAccountId: 'cost_visas', creditAccountId: kAccountsReceivableId,
        amountPkr: 60000, refNo: 'MF-VCH-261220-000031', voided: true,
        voidedBy: 'accounts@example.test', voidedAt: DateTime(2026, 12, 21),
        voidReason: 'Corrected by MF-VCH-261220-000031-C1',
        description: 'Office rent December',
        createdBy: 'accounts@example.test');
    await _pump(t, me: _ceo, fin: _finManager, txns: [..._txns, corrected]);
    await t.tap(find.byKey(const ValueKey('voucher-info-t3c')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byKey(const ValueKey('voucher-detail-dialog')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-detail-voided-by')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-detail-void-reason')),
        findsOneWidget);
    expect(find.textContaining('Voided by accounts on 21 Dec 2026'),
        findsOneWidget);
    expect(find.textContaining('Reason: Corrected by MF-VCH-261220-000031-C1'),
        findsOneWidget);
  });

  // Release 3 (screens review SCR-7): on a phone the confirm's title puts
  // the reference on its own line, so "Void JV-10?" never breaks inside the
  // number; on a laptop it stays one line.
  testWidgets('the confirm title keeps the reference whole: its own line at '
      '360 px, one line at 1500 px', (t) async {
    final pressed = _jvTen.first;
    for (final (size, oneLine) in [
      (const Size(360, 800), false),
      (const Size(1500, 1000), true),
    ]) {
      await _pump(t,
          me: _ceo,
          fin: _finManager,
          txns: [..._txns, ..._jvTen],
          size: size,
          body: Builder(
              builder: (context) => Center(
                  child: TextButton(
                      onPressed: () => showVoucherDetail(context, pressed),
                      child: const Text('open')))));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const ValueKey('voucher-detail-void')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('voucher-detail-void')));
      await t.pumpAndSettle();
      final confirm = find.byType(AlertDialog).last;
      if (oneLine) {
        expect(find.descendant(of: confirm, matching: find.text('Void JV-10?')),
            findsOneWidget, reason: '$size');
      } else {
        expect(find.descendant(of: confirm, matching: find.text('Void')),
            findsOneWidget, reason: '$size');
        expect(find.descendant(of: confirm, matching: find.text('JV-10?')),
            findsOneWidget, reason: '$size');
        expect(find.text('Void JV-10?'), findsNothing);
      }
      expect(t.takeException(), isNull);
      await t.tap(find.text('Cancel').last);
      await t.pumpAndSettle();
    }
  });

  test('splitTitleAtReference cuts a title around its reference', () {
    expect(splitTitleAtReference('Void MF-RCP-261220-001?'),
        ['Void', 'MF-RCP-261220-001?']);
    expect(splitTitleAtReference('MF-RCP-261220-001 cannot be voided here'),
        ['MF-RCP-261220-001', 'cannot be voided here']);
    expect(splitTitleAtReference('Un-void FXD-MF-RCP-261220-0002?'),
        ['Un-void', 'FXD-MF-RCP-261220-0002?']);
    expect(splitTitleAtReference('Approve JV-261222-100000?'),
        ['Approve', 'JV-261222-100000?']);
    expect(splitTitleAtReference('Edit the whole voucher'), isNull);
    expect(splitTitleAtReference('MF-RCP-261220-001'), isNull);
  });
}
