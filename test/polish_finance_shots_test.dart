// Console polish audit (owner, 22 Dec 2026), Accounts & Finance: every
// finance screen and its main windows, mounted on a laptop (1280) and
// on a phone (390 and 360), with made-up books. Each mount proves the
// screen lays out without an overflow and that its window has a way
// out, then takes a picture under build/test-output/polish/area1/ for
// the owner to see before and after (POLISH_STAGE=before|after).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/cms_providers.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/management_reports.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/admin_reconcile.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/reports_hub.dart';

import 'support/console_look.dart';
import 'support/made_up_days.dart';
import 'support/test_output.dart';

// ── Made-up books ───────────────────────────────────────────────────────

const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'ZZ Owner',
    department: Department.superAdmin,
    role: 'systemAdmin');
const _finManager = FinanceUser(
    email: 'ceo@example.test', admin: true, role: 'financeManager');

const _agent = Party(
    id: 'a1',
    name: 'ZZ Noor Travels',
    type: 'agent',
    code: 'AG-0001',
    phone: '+92 300 0000000',
    email: 'noor@example.test',
    address: 'Office 12, ZZ Plaza, Example Road, Lahore',
    openingPkr: 50000);
const _customer = Party(
    id: 'c1',
    name: 'ZZ Ahmed Test',
    type: 'customer',
    code: 'CU-0001',
    phone: '+92 300 0000001',
    note: 'Prefers WhatsApp. Pays by bank transfer on the 5th.');
const _vendor = Party(
    id: 'v1',
    name: 'ZZ Hotel Supplies',
    type: 'vendor',
    code: 'VN-0001',
    services: ['hotel']);

const _accounts = <FinAccount>[
  FinAccount(
      id: kAccountsReceivableId,
      name: 'Accounts Receivable',
      type: AccountType.asset),
  FinAccount(
      id: 'ar_agents',
      name: 'Receivable - Travel Agents',
      type: AccountType.asset,
      parentId: kAccountsReceivableId),
  FinAccount(
      id: kCashId,
      name: 'Cash in Hand',
      type: AccountType.asset,
      isCash: true,
      openingPkr: 120000),
  FinAccount(
      id: 'bank_main',
      name: 'ZZ Bank — Main Account 0000001',
      type: AccountType.asset,
      isCash: true,
      openingPkr: 2500000),
  FinAccount(
      id: 'payable_vendors',
      name: 'Payable - Vendors',
      type: AccountType.liability),
  FinAccount(
      id: 'sales_visas', name: 'Sales — Visas', type: AccountType.income,
      group: 'Sales'),
  FinAccount(
      id: 'cost_visas',
      name: 'Cost of Sales — Visas',
      type: AccountType.expense,
      group: 'Cost of Sales'),
  FinAccount(
      id: 'rent', name: 'Office Rent', type: AccountType.expense,
      group: 'Operating Expenses'),
];

const _longNarration =
    'Umrah visas × 6 for the ZZ Noor Travels December group, '
    'passports ZZ0000001 to ZZ0000006, processed through the Riyadh '
    'portal with the 15-day validity; the agent asked for the invoice '
    'in two parts so the second family pays separately.';

final _txns = <FinTxn>[
  FinTxn(
      id: 't1',
      voucher: VoucherType.sale,
      date: madeUpDay(-4),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_visas',
      amountPkr: 215730,
      partyId: 'a1',
      dept: 'visas',
      invoiceId: 'inv1',
      refNo: 'MF-INV-20261218-0001',
      description: _longNarration,
      createdBy: 'ceo@example.test',
      createdAt: madeUpDay(-4)),
  FinTxn(
      id: 't2',
      voucher: VoucherType.receipt,
      date: madeUpDay(-3),
      debitAccountId: 'bank_main',
      creditAccountId: kAccountsReceivableId,
      amountPkr: 100000,
      partyId: 'a1',
      refNo: 'MF-RCP-20261219-0001',
      description: 'Bank transfer received · Ref: ZZ-7781',
      reconciled: true,
      createdBy: 'ceo@example.test'),
  FinTxn(
      id: 't3',
      voucher: VoucherType.bill,
      date: madeUpDay(-3),
      debitAccountId: 'cost_visas',
      creditAccountId: 'payable_vendors',
      amountPkr: 73150,
      partyId: 'v1',
      dept: 'visas',
      refNo: 'MF-INV-20261218-0001-COST-1',
      description: 'Cost of invoice MF-INV-20261218-0001',
      serviceLabel: 'Umrah Visa',
      currency: 'SAR',
      amountFx: 950,
      fxRate: 77,
      details: const [
        (l: 'Travellers', v: 'ZZ Traveller One and 5 more'),
        (l: 'Calculation', v: 'SAR 950 total at 77 = Rs 73,150'),
      ],
      createdBy: 'ceo@example.test'),
  FinTxn(
      id: 't4',
      voucher: VoucherType.payment,
      date: madeUpDay(-2),
      debitAccountId: 'payable_vendors',
      creditAccountId: 'bank_main',
      amountPkr: 50000,
      partyId: 'v1',
      refNo: 'MF-PAY-20261220-0001',
      description: 'Part payment to ZZ Hotel Supplies',
      createdBy: 'ceo@example.test'),
  FinTxn(
      id: 't5',
      voucher: VoucherType.transfer,
      date: madeUpDay(-2),
      debitAccountId: kCashId,
      creditAccountId: 'bank_main',
      amountPkr: 30000,
      refNo: 'MF-TRF-20261220-0001',
      description: 'Cash drawn for the office',
      createdBy: 'ceo@example.test'),
  FinTxn(
      id: 't6',
      voucher: VoucherType.journal,
      date: madeUpDay(-1),
      debitAccountId: 'rent',
      creditAccountId: kCashId,
      amountPkr: 45000,
      refNo: 'MF-JV-20261221-0001',
      description: 'December office rent',
      createdBy: 'ceo@example.test'),
  FinTxn(
      id: 't7',
      voucher: VoucherType.sale,
      date: madeUpDay(-1),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_visas',
      amountPkr: 37730,
      partyId: 'c1',
      dept: 'visas',
      refNo: 'MF-INV-20261221-0002',
      description: 'Umrah visa × 1',
      createdBy: 'ceo@example.test'),
  FinTxn(
      id: 't8',
      voucher: VoucherType.journal,
      date: madeUpDay(-1),
      debitAccountId: 'payable_vendors',
      creditAccountId: 'cost_visas',
      amountPkr: 73150,
      partyId: 'v1',
      refNo: 'MF-INV-20261218-0001-COST-1-REV',
      voided: true,
      description: 'Reversal of MF-INV-20261218-0001-COST-1',
      createdBy: 'ceo@example.test'),
];

final _invoice = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-20261218-0001',
  partyType: 'b2b',
  customerName: 'ZZ Noor Travels',
  phone: '+92 300 0000000',
  dept: 'visas',
  items: const [
    InvoiceItem(
        title: 'Umrah Visa · Saudi Arabia · 15 Days · ZZ Traveller One',
        qty: 6,
        unitPkr: 35955,
        details: [
          ItemDetail('Passenger name', 'ZZ Traveller One'),
          ItemDetail('Passport number', 'ZZ0000001'),
          ItemDetail('Visa type', 'Umrah Visa'),
          ItemDetail('Travellers', '6'),
          ItemDetail('Vendor', 'ZZ Hotel Supplies'),
        ]),
  ],
  paidPkr: 100000,
  status: 'partial',
  email: 'noor@example.test',
  notes: 'Visa files received',
  createdBy: 'ceo@example.test',
  createdAt: madeUpDay(-4),
);

final _pricing = <String, dynamic>{
  'taxPct': 0,
  'discountPct': 0,
  'charges': [
    {'name': 'Service Fee', 'pct': 2},
    {'name': 'Bank Charges', 'pct': 1},
  ],
};

final _docSettings = <String, dynamic>{
  'terms': 'Payment within 7 days of invoice.',
  'invoiceFooter': 'Thank you for travelling with us.',
  'signatureLabel': 'Authorised signatory',
};

/// The Reports dashboard with no server-run reports: only its own cards.
class _NoReports implements ManagementReportsApi {
  @override
  Future<List<ReportInfo>> catalog() async => const [];
  @override
  Future<ReportResult> run(String report,
          {Map<String, String> filters = const {},
          String sortKey = '',
          bool ascending = false,
          int page = 1,
          int pageSize = 50}) async =>
      throw const ReportFailure('No reports in this test.');
  @override
  Future<(String, String)> export(String report,
          {Map<String, String> filters = const {},
          String sortKey = '',
          bool ascending = false}) async =>
      ('x.csv', '');
  @override
  Future<ReportResult> exportAll(String report,
          {Map<String, String> filters = const {},
          String sortKey = '',
          bool ascending = false}) =>
      run(report);
  @override
  Future<Map<String, dynamic>> summary() async => const {};
  @override
  Future<List<ReportView>> views() async => const [];
  @override
  Future<void> saveView(
      {String id = '',
      required String name,
      required String report,
      required Map<String, String> filters,
      String frequency = 'none',
      String emails = ''}) async {}
  @override
  Future<void> deleteView(String id) async {}
}

// ── Harness ─────────────────────────────────────────────────────────────

final _stage = Platform.environment['POLISH_STAGE'] ?? 'after';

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

Future<void> _shot(WidgetTester t, String screen, double width) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('polish/area1/$screen-$_stage-${width.round()}.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Widget _scope(Widget home, List<FinTxn> txns, List<FinAccount> accounts) =>
    ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
        finPermsProvider.overrideWithValue(_finManager),
        finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
        partiesProvider.overrideWith(
            (ref) => Stream.value(const [_agent, _customer, _vendor])),
        invoicesProvider.overrideWith((ref) => Stream.value([_invoice])),
        finAccountsProvider.overrideWith((ref) => Stream.value(accounts)),
        bookingFilesProvider
            .overrideWith((ref) => Stream.value(const <BookingFile>[])),
        docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
        fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
        pricingSettingsProvider.overrideWith((ref) => Stream.value(_pricing)),
        docSettingsProvider
            .overrideWith((ref) => Stream.value(_docSettings)),
        managementReportsProvider.overrideWithValue(_NoReports()),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          builder: consoleLookBuilder,
          home: Scaffold(body: home),
        ),
      ),
    );

/// [scale] is the size of the text the reader has chosen.
Future<void> _mount(WidgetTester t, Widget home, double width,
    {double scale = 1,
    List<FinTxn>? txns,
    List<FinAccount> accounts = _accounts}) async {
  await t.runAsync(_loadFonts);
  t.view.physicalSize = Size(width, width >= 1000 ? 800 : 844);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(_scope(home, txns ?? _txns, accounts));
  await _settle(t);
}

/// Bounded, unlike pumpAndSettle: a screen that keeps an animation
/// alive (a spinner, a shimmer) never settles, and the default wait is
/// ten minutes. Twelve frames cover every dialog transition.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// The picture, then the proof: nothing overflowed and no error was
/// thrown while this screen (and its window) was on screen. The BEFORE
/// survey only records what it found, so every state is still pictured.
Future<void> _check(WidgetTester t, String screen, double width) async {
  await _shot(t, screen, width);
  final raised = t.takeException();
  if (_stage == 'before' && raised != null) {
    debugPrint('BEFORE $screen@${width.round()}: '
        '${'$raised'.split('\n').first}');
    return;
  }
  expect(raised, isNull,
      reason: '$screen at ${width.round()}px raised: $raised');
}

/// A dialog's way out: a Close or Cancel button, or a close icon.
Finder get _closeDoor => find.byWidgetPredicate((w) {
      if (w is Text) {
        final s = w.data ?? '';
        return s == 'Close' || s == 'Cancel' || s == 'Done' ||
            s.startsWith('Close ');
      }
      if (w is Icon) return w.icon == Icons.close;
      if (w is Tooltip) return w.message == 'Close';
      return false;
    });

const _widths = [1280.0, 390.0, 360.0];

void main() {
  testWidgets('voucher register at 1024: the type tag and the reference '
      'are read in full', (t) async {
    await _mount(t, const VouchersScreen(), 1024);
    expect(find.byKey(const ValueKey('voucher-table')), findsOneWidget);
    for (final text in ['CUSTOMER RECEIPT', 'MF-INV-20261218-0001-COST-1']) {
      expect(
          t.renderObject<RenderParagraph>(find.text(text)).didExceedMaxLines,
          isFalse,
          reason: '$text is cut short at 1024');
    }
    await _check(t, 'vouchers', 1024);
  });

  // On a narrow window Credit and Balance lie off to the right. The bar that
  // says so stood under the last row, far below a ledger of many rows.
  testWidgets('a long ledger: the sideways bar stands in the window, and the '
      'mouse pulls it', (t) async {
    final many = [
      for (var i = 0; i < 60; i++)
        FinTxn(
            id: 'm$i',
            voucher: VoucherType.sale,
            date: madeUpDay(-355).add(Duration(days: i)),
            debitAccountId: kAccountsReceivableId,
            creditAccountId: 'sales_visas',
            amountPkr: 1000000 + i,
            partyId: 'a1',
            refNo: 'MF-INV-20260101-${1000 + i}',
            description: _longNarration),
    ];
    for (final width in [390.0, 480.0]) {
      await t.pumpWidget(const SizedBox());
      await _mount(t, const ChartOfAccountsScreen(), width, txns: many);
      final account = find.byKey(const ValueKey('account-row-ar'));
      await t.ensureVisible(account);
      await _settle(t);
      await t.tap(account);
      await _settle(t);
      final table = find.byKey(const ValueKey('report-table'));
      expect(t.getRect(table).height, greaterThan(844));
      final sideways = t
          .stateList<ScrollableState>(
              find.ancestor(of: table, matching: find.byType(Scrollable)))
          .firstWhere((s) =>
              axisDirectionToAxis(s.axisDirection) == Axis.horizontal);
      expect(sideways.position.maxScrollExtent, greaterThan(0),
          reason: 'nothing lies off to the right at ${width.round()} px');
      final bar = t.getRect(find.byWidgetPredicate((w) =>
          w is Scrollbar && w.controller == sideways.widget.controller));
      expect(bar.bottom, lessThan(844), reason: 'at ${width.round()} px');
      // The bar lies on the last few pixels of its box.
      final pull = await t.startGesture(bar.bottomLeft + const Offset(40, -4),
          kind: PointerDeviceKind.mouse);
      await pull.moveBy(const Offset(40, 0));
      await _settle(t);
      await pull.up();
      await _settle(t);
      expect(sideways.position.pixels, greaterThan(0),
          reason: 'the bar cannot be pulled at ${width.round()} px');
    }
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('the trial balance on a phone: a total stands on one line, '
      'also with large text', (t) async {
    for (final scale in [1.0, 1.3]) {
      for (final width in [320.0, 360.0, 390.0, 430.0]) {
        await t.pumpWidget(const SizedBox());
        await _mount(t, const FinanceReportsScreen(), width,
            scale: scale,
            txns: const [],
            accounts: const [
              // Words beside the figures: they are what the width of a
              // column is limited for.
              FinAccount(
                  id: 'bank_main',
                  name: 'ZZ Bank — Main Account 0000001',
                  type: AccountType.asset,
                  isCash: true,
                  openingPkr: 153488445.5),
            ]);
        await t.ensureVisible(find.text('Trial Balance'));
        await _settle(t);
        await t.tap(find.text('Trial Balance'));
        await _settle(t);
        final total = find.text('153,488,445.50');
        expect(total, findsWidgets);
        for (final cell in t.renderObjectList<RenderParagraph>(total)) {
          final lines = cell
              .getBoxesForSelection(
                  const TextSelection(baseOffset: 0, extentOffset: 14))
              .map((b) => b.top.round())
              .toSet();
          expect(lines, hasLength(1),
              reason: 'at ${width.round()} px, text at $scale');
        }
      }
    }
  });

  for (final width in _widths) {
    final w = width.round();

    testWidgets('finance dashboard at $w', (t) async {
      await _mount(t, const FinanceDashboardScreen(), width);
      expect(find.text('Finance overview'), findsOneWidget);
      await _check(t, 'finance-dashboard', width);
    });

    testWidgets('chart of accounts at $w, its ledger popup and new account',
        (t) async {
      await _mount(t, const ChartOfAccountsScreen(), width);
      expect(find.text('Chart of Accounts'), findsOneWidget);
      await _check(t, 'chart-of-accounts', width);

      await t.tap(find.byKey(const ValueKey('account-row-bank_main')));
      await _settle(t);
      expect(find.textContaining('— Ledger'), findsOneWidget);
      expect(_closeDoor, findsWidgets);
      // The sideways scroll shows its bar, and on a laptop the money
      // columns stay inside the window: a long narration wraps
      // instead of pushing Balance out of sight.
      expect(
          find.ancestor(
              of: find.byKey(const ValueKey('report-table')),
              matching: find.byType(Scrollbar)),
          findsOneWidget);
      if (width >= 1000) {
        expect(t.getSize(find.byKey(const ValueKey('report-table'))).width,
            lessThanOrEqualTo(640));
      }
      // On a phone the balance sits under the account name.
      final inDialog = find.byType(AlertDialog);
      if (width < 560) {
        expect(
            t
                .getTopLeft(find.descendant(
                    of: inDialog, matching: find.text('Rs 2,520,000')))
                .dy,
            greaterThan(t
                .getBottomLeft(find.descendant(
                    of: inDialog, matching: find.textContaining('— Ledger')))
                .dy));
      }
      await _check(t, 'account-ledger-popup', width);
      await t.tap(find.text('Close').last);
      await _settle(t);

      // The Accounts Receivable ledger carries the long narration: it
      // wraps, and the five columns still fit the 640 px window.
      await t.tap(find.byKey(const ValueKey('account-row-ar')));
      await _settle(t);
      expect(find.textContaining('passports ZZ0000001'), findsOneWidget);
      if (width >= 1000) {
        expect(t.getSize(find.byKey(const ValueKey('report-table'))).width,
            lessThanOrEqualTo(640));
      }
      await _check(t, 'account-ledger-popup-ar', width);
      await t.tap(find.text('Close').last);
      await _settle(t);

      await t.tap(find.text('New Account'));
      await _settle(t);
      expect(find.text('Account name *'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      await _check(t, 'new-account-popup', width);
    });

    testWidgets('general ledger at $w', (t) async {
      await _mount(t, const GeneralLedgerScreen(), width);
      expect(find.byKey(const ValueKey('gl-filters')), findsOneWidget);
      await _check(t, 'general-ledger', width);
    });

    testWidgets('bank reconciliation at $w', (t) async {
      await _mount(t, const BankReconcileScreen(), width);
      await _check(t, 'bank-reconciliation-empty', width);
      await t.tap(find.text('Cash / bank account'), warnIfMissed: false);
      await _settle(t);
      await t.tap(find.text('ZZ Bank — Main Account 0000001').last);
      await _settle(t);
      expect(find.byType(CheckboxListTile), findsWidgets);
      await _check(t, 'bank-reconciliation', width);
    });

    testWidgets('customers at $w and the new customer window', (t) async {
      await _mount(t, const FinPartiesScreen(type: 'customer'), width);
      expect(find.text('ZZ Ahmed Test'), findsWidgets);
      // No empty segment between the dots when a detail is missing.
      expect(find.textContaining('·  ·'), findsNothing);
      await _check(t, 'customers', width);
      await t.tap(find.text('New Customer'));
      await _settle(t);
      expect(find.text('Cancel'), findsOneWidget);
      await _check(t, 'new-customer-popup', width);
    });

    testWidgets('travel agents at $w', (t) async {
      await _mount(t, const FinPartiesScreen(type: 'agent'), width);
      expect(find.text('ZZ Noor Travels'), findsWidgets);
      // This list shows no balance, so the menu stays beside the name: a
      // line of its own for the menu alone doubled every row on a phone.
      if (width < 600) {
        final name = t.getRect(find.text('ZZ Noor Travels'));
        final menu =
            t.getRect(find.byKey(const ValueKey('party-actions-menu')));
        expect(menu.top, lessThan(name.bottom));
        expect(menu.left, greaterThan(name.left));
      }
      await _check(t, 'travel-agents', width);
    });

    testWidgets('statements at $w: the list, an agent statement, an entry',
        (t) async {
      await _mount(t, const PartyStatementsScreen(), width);
      expect(
          t
              .renderObject<RenderParagraph>(
                  find.textContaining('tap for statement'))
              .didExceedMaxLines,
          isFalse);
      await _check(t, 'statements-list', width);
      await t.tap(find.text('B2B Agents'));
      await _settle(t);
      await t.tap(find.text('ZZ Noor Travels').first);
      await _settle(t);
      expect(find.textContaining('Statement period:'), findsOneWidget);
      await _check(t, 'statement-agent', width);
      await t.ensureVisible(find.text('MF-RCP-20261219-0001').first);
      await _settle(t);
      await t.tap(find.text('MF-RCP-20261219-0001').first);
      await _settle(t);
      expect(_closeDoor, findsWidgets);
      await _check(t, 'statement-entry-popup', width);
    });

    testWidgets('vouchers at $w, the view popup and a new payment',
        (t) async {
      await _mount(t, const VouchersScreen(), width);
      expect(find.text('Voucher Register'), findsOneWidget);
      // The type tag is read in full on a phone card, not "CUSTOMER RECE…".
      expect(
          t
              .renderObject<RenderParagraph>(find.text('CUSTOMER RECEIPT'))
              .didExceedMaxLines,
          isFalse);
      // A cost reference is read whole in the register table, and a
      // narration is read whole on a phone card.
      if (width >= 600) {
        expect(
            t
                .renderObject<RenderParagraph>(
                    find.text('MF-INV-20261218-0001-COST-1'))
                .didExceedMaxLines,
            isFalse);
      }
      // (The table keeps a narration to one line; it opens whole in the
      // popup. The card has no popup-sized room to hide it in.)
      if (width < 600) {
        expect(
            t
                .renderObject<RenderParagraph>(
                    find.textContaining('passports ZZ0000001'))
                .didExceedMaxLines,
            isFalse);
      }
      await _check(t, 'vouchers', width);

      // New Voucher first: the register scrolls as one list, toolbar
      // included, so a row brought into view below takes the toolbar
      // out of the tree.
      await t.tap(find.byKey(const ValueKey('voucher-new')));
      await _settle(t);
      await t.tap(find.text('Vendor Payment').last);
      await _settle(t);
      expect(_closeDoor, findsWidgets);
      await _check(t, 'voucher-new-payment', width);
      await t.tap(find.text('Cancel'));
      await _settle(t);

      await t.ensureVisible(find.byKey(const ValueKey('voucher-info-t3')));
      await _settle(t);
      await t.tap(find.byKey(const ValueKey('voucher-info-t3')));
      await _settle(t);
      expect(find.byKey(const ValueKey('voucher-detail-dialog')),
          findsOneWidget);
      expect(_closeDoor, findsWidgets);
      expect(find.byKey(const ValueKey('voucher-detail-ref')),
          width < 560 ? findsOneWidget : findsNothing);
      await _check(t, 'voucher-view-popup', width);
      await t.tap(find.descendant(
          of: find.byKey(const ValueKey('voucher-detail-dialog')),
          matching: find.text('Close')));
      await _settle(t);
      expect(find.byKey(const ValueKey('voucher-detail-dialog')),
          findsNothing);
    });

    testWidgets('bank & cash at $w and the transfer window', (t) async {
      await _mount(t, const BankCashScreen(), width);
      expect(find.byKey(const ValueKey('bank-total')), findsOneWidget);
      await _check(t, 'bank-cash', width);
      await t.tap(find.byKey(const ValueKey('bank-transfer')));
      await _settle(t);
      expect(_closeDoor, findsWidgets);
      await _check(t, 'bank-transfer-popup', width);
    });

    testWidgets('finance reports at $w and the trial balance', (t) async {
      await _mount(t, const FinanceReportsScreen(), width);
      expect(find.text('Finance Reports'), findsOneWidget);
      await _check(t, 'finance-reports', width);
      await t.tap(find.text('Trial Balance'));
      await _settle(t);
      expect(find.byKey(const ValueKey('report-table')), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      await _check(t, 'report-trial-balance', width);
    });

    testWidgets('tax & charges at $w and the charge editor', (t) async {
      await _mount(t, const TaxChargesScreen(), width);
      expect(find.text('Tax & Charges'), findsOneWidget);
      await _check(t, 'tax-charges', width);
      await t.tap(find.text('Add charge'));
      await _settle(t);
      expect(find.text('Cancel'), findsOneWidget);
      await _check(t, 'tax-charge-popup', width);
    });

    testWidgets('document branding at $w', (t) async {
      await _mount(t, const DocBrandingScreen(), width);
      expect(find.text('Document Branding'), findsOneWidget);
      // A four-line field carries its label at the top, not mid-field.
      for (final label in [
        'Terms & conditions (on invoices and receipts)',
        'Quotation terms & conditions',
      ]) {
        final terms =
            t.widget<TextField>(find.widgetWithText(TextField, label));
        expect(terms.decoration?.alignLabelWithHint, isTrue, reason: label);
      }
      await _check(t, 'document-branding', width);
    });

    testWidgets('reports dashboard at $w', (t) async {
      await _mount(
          t,
          ReportsHubScreen(
              onOpenSection: (_) {}, canOpenSection: (_) => true),
          width);
      expect(find.text('Party Statements'), findsOneWidget);
      // Where only one card fits a row it takes the whole width.
      final card = find.byKey(const ValueKey('report-Statements'));
      if (width < 600) {
        expect(t.getSize(card).width, greaterThan(width - 60));
      }
      await _check(t, 'reports-hub', width);
    });

    testWidgets('journal entry at $w (findings only)', (t) async {
      await _mount(t, const JournalEntryScreen(), width);
      await _check(t, 'journal-entry', width);
    });
  }
}
