// Owner, 26 Dec: Vouchers filters — choose a vendor, only that
// vendor's bills; choose an agent, only that agent's invoices.
// Bill click popup: aligned premium detail (hotel check-in/out,
// nights, guest). Screenshots first.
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
import 'package:mavensfly/core/utils/export/statement_pdf.dart'
    show StatementLine;
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart'
    show showStatementEntry;

import 'support/test_output.dart';

const _agent = Party(
    id: 'a1', name: 'Sample Travels', type: 'agent', code: 'AG-0001');
const _agent2 = Party(
    id: 'a2', name: 'Other Agency', type: 'agent', code: 'AG-0002');
const _vendor = Party(
    id: 'v1', name: 'Sample Hotel Supplier', type: 'vendor', code: 'VN-0001');
const _vendor2 = Party(
    id: 'v2', name: 'Other Supplier', type: 'vendor', code: 'VN-0002');

final _txns = <FinTxn>[
  FinTxn(
      id: 't1', voucher: VoucherType.sale, date: DateTime(2026, 12, 22),
      debitAccountId: kAccountsReceivableId, creditAccountId: 'sales_hotels',
      amountPkr: 178640, partyId: 'a1', dept: 'hotels',
      refNo: 'MF-INV-20261222-0011',
      description: 'Invoice MF-INV-20261222-0011 · Hotel',
      createdBy: 'accounts@example.test'),
  FinTxn(
      id: 't2', voucher: VoucherType.bill, date: DateTime(2026, 12, 22),
      debitAccountId: 'cost_hotels', creditAccountId: 'payable_vendors',
      amountPkr: 200200, partyId: 'v1', dept: 'hotels',
      refNo: 'MF-INV-20261222-0011-COST-1',
      description: 'Cost of invoice MF-INV-20261222-0011 — Hotel',
      serviceLabel: 'Hotel',
      currency: 'SAR', amountFx: 2600, fxRate: 77,
      details: const [
        (l: 'Guest name', v: 'Sample Guest'),
        (l: 'Hotel', v: 'Sample Hotel, Makkah'),
        (l: 'Room category', v: 'Quad'),
        (l: 'Check-in', v: '2026-12-23'),
        (l: 'Check-out', v: '2026-12-27'),
        (l: 'Adults', v: '4'),
        (l: 'Calculation', v: 'SAR 650 per person × 4 = SAR 2,600 at 77'),
      ],
      createdBy: 'accounts@example.test'),
  FinTxn(
      id: 't3', voucher: VoucherType.sale, date: DateTime(2026, 12, 21),
      debitAccountId: kAccountsReceivableId, creditAccountId: 'sales_visas',
      amountPkr: 45000, partyId: 'a2', dept: 'visas',
      refNo: 'MF-INV-20261221-0009',
      description: 'Invoice MF-INV-20261221-0009 · Visa'),
  FinTxn(
      id: 't4', voucher: VoucherType.bill, date: DateTime(2026, 12, 21),
      debitAccountId: 'cost_visas', creditAccountId: 'payable_vendors',
      amountPkr: 38000, partyId: 'v2', dept: 'visas',
      refNo: 'MF-INV-20261221-0009-COST-1',
      description: 'Cost of invoice MF-INV-20261221-0009 — Visa'),
];

const _accounts = <FinAccount>[
  FinAccount(id: kAccountsReceivableId, name: 'Receivable - Travel Agents',
      type: AccountType.asset),
  FinAccount(id: 'sales_hotels', name: 'Sales — Hotels',
      type: AccountType.income),
  FinAccount(id: 'sales_visas', name: 'Sales — Visas',
      type: AccountType.income),
  FinAccount(id: 'cost_hotels', name: 'Cost of Sales — Hotels',
      type: AccountType.expense),
  FinAccount(id: 'cost_visas', name: 'Cost of Sales — Visas',
      type: AccountType.expense),
  FinAccount(id: 'payable_vendors', name: 'Payable - Vendors',
      type: AccountType.liability),
];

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
    testOutputFile('vouchers-filters/screenshots/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _pump(WidgetTester t) async {
  await t.runAsync(_loadFonts);
  t.view.physicalSize = const Size(1500, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
          email: 'ceo@example.test', name: 'CEO',
          department: Department.superAdmin))),
      finPermsProvider.overrideWithValue(const FinanceUser(
          email: 'manager@example.test', admin: true,
          role: 'financeManager')),
      finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
      partiesProvider.overrideWith(
          (ref) => Stream.value(const [_agent, _agent2, _vendor, _vendor2])),
      invoicesProvider.overrideWith((ref) => Stream.value(const [])),
      finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: const Scaffold(body: VouchersScreen()),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('vendor filter shows only that vendor bills; agent filter '
      'only that agent invoices; popup detail aligned', (t) async {
    await _pump(t);
    expect(find.byKey(const ValueKey('voucher-agent-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-vendor-filter')), findsOneWidget);
    await _shot(t, '01-vouchers-filters.png');

    // Vendor choose -> only Sample Hotel Supplier's bill below.
    await t.tap(find.byKey(const ValueKey('voucher-vendor-filter')));
    await t.pumpAndSettle();
    await t.tap(find.text('Sample Hotel Supplier').last);
    await t.pumpAndSettle();
    expect(find.textContaining('MF-INV-20261222-0011-COST-1'), findsWidgets);
    expect(find.textContaining('MF-INV-20261221-0009'), findsNothing);
    await _shot(t, '02-vendor-filtered.png');

    // Bill click -> premium aligned detail, nights derived 23->27 = 4.
    await t.tap(find.byKey(const ValueKey('voucher-info-t2')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('voucher-detail-dialog')), findsOneWidget);
    expect(find.text('SERVICE DETAILS'), findsOneWidget);
    expect(find.text('Sample Guest'), findsWidgets);
    expect(find.text('2026-12-23'), findsWidgets);
    expect(find.text('2026-12-27'), findsWidgets);
    expect(find.text('NIGHTS'), findsOneWidget);
    expect(find.text('4'), findsWidgets);
    await _shot(t, '03-bill-popup-premium.png');
    await t.tap(find.text('Close').last);
    await t.pumpAndSettle();

    // Clear, then agent choose -> only that agent's invoice.
    await t.tap(find.byKey(const ValueKey('voucher-clear-filters')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('voucher-agent-filter')));
    await t.pumpAndSettle();
    await t.tap(find.text('Sample Travels').last);
    await t.pumpAndSettle();
    expect(find.textContaining('MF-INV-20261222-0011'), findsWidgets);
    expect(find.textContaining('MF-INV-20261221-0009'), findsNothing);
    expect(find.textContaining('COST-1'), findsNothing);
    await _shot(t, '04-agent-filtered.png');
  });

  testWidgets('statement vendor bill: View voucher opens preview popup '
      'with full detail, not download only', (t) async {
    await _pump(t);
    final ctx = t.element(find.byType(VouchersScreen));
    showStatementEntry(
      ctx,
      party: _vendor,
      txn: _txns[1],
      canEdit: true,
      line: StatementLine(
        date: DateTime(2026, 12, 22),
        voucherLabel: 'Vendor bill',
        ref: 'MF-INV-20261222-0011-COST-1',
        details: 'Hotel · Sample Guest',
        debit: 0,
        credit: 200200,
        balance: 200200,
        invoiceNo: 'MF-INV-20261222-0011',
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-entry-view-voucher')),
        findsOneWidget);
    expect(find.text('View voucher'), findsOneWidget);
    expect(find.text('Download voucher'), findsOneWidget);
    await _shot(t, '05-statement-view-voucher.png');
    await t.tap(find.byKey(const ValueKey('statement-entry-view-voucher')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('voucher-detail-dialog')), findsOneWidget);
    expect(find.text('Sample Guest'), findsWidgets);
    expect(find.text('2026-12-27'), findsWidgets);
    expect(find.text('NIGHTS'), findsOneWidget);
    await _shot(t, '06-statement-voucher-preview.png');
  });
}
