// Owner, 22 Dec 03:36: from the General Ledger vendor account the
// invoice opened, but costing came up in the old layer — the current
// per-traveller layout (which travellers, what cost and rate against
// them) was nowhere on that road. The entry popup and the invoice
// editor now carry the same "Costs and vendors" door as the invoice
// itself, and that dialog names the travellers on every line and
// costs a hotel in all three modes.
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
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';

import 'support/test_output.dart';

const _vendor = Party(
    id: 'v1', name: 'Test Vendor One', type: 'vendor', code: 'VN-0001');
const _agent = Party(id: 'a1', name: 'Test Tours One', type: 'agent');

final _txns = <FinTxn>[
  FinTxn(
      id: 'b1',
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 19),
      debitAccountId: 'cost_visas',
      creditAccountId: kAccountsPayableId,
      amountPkr: 108570,
      partyId: 'v1',
      dept: 'visas',
      invoiceId: 'inv1',
      refNo: 'MF-INV-261219-112439-COST-8',
      description: 'Umrah visa · SAR 470 per person × 3 persons',
      currency: 'SAR',
      fxRate: 77,
      amountFx: 1410,
      createdBy: 'accounts@mavensflytravel.com'),
];

const _accounts = <FinAccount>[
  FinAccount(
      id: kAccountsReceivableId,
      name: 'Accounts Receivable',
      type: AccountType.asset),
  FinAccount(
      id: kAccountsPayableId,
      name: 'Accounts Payable',
      type: AccountType.liability),
  FinAccount(id: 'cost_visas', name: 'Visa Cost', type: AccountType.expense),
  FinAccount(id: kCashId, name: 'Cash in Hand', type: AccountType.asset),
];

const _ceo = StaffMember(
    email: 'ceo@x.com', name: 'CEO', department: Department.superAdmin);
const _fin = FinanceUser(
    email: 'ceo@x.com',
    admin: true,
    role: 'financeManager',
    perms: {
      'view': true,
      'post': true,
      'export': true,
      'edit': true,
      'parties': true
    });

const _invoice = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-261219-112439',
  partyType: 'b2b',
  customerName: 'Test Tours One',
  phone: '0300 1234567',
  dept: 'visas',
  items: [
    InvoiceItem(
        title: 'Umrah Visa · 15 Days',
        qty: 3,
        unitPkr: 37730,
        details: [
          ItemDetail('Travellers', '3'),
          ItemDetail('Traveller 1', 'Sample Traveller One'),
          ItemDetail('Traveller 2', 'Sample Traveller Two'),
          ItemDetail('Traveller 3', 'Fatima Noor'),
        ]),
    InvoiceItem(
        title: 'Hotel · Badar Al Maasa, Makkah · Double',
        qty: 1,
        unitPkr: 36000,
        details: [
          ItemDetail('Guests', '4'),
          ItemDetail('Nights', '4'),
          ItemDetail('Rooms', '1'),
          ItemDetail('Traveller 1', 'Sample Traveller One'),
          ItemDetail('Traveller 2', 'Sample Traveller Two'),
        ]),
  ],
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
    testOutputFile('costing_layer/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _pump(WidgetTester t, Widget child) async {
  await t.runAsync(_loadFonts);
  t.view.physicalSize = const Size(1500, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWithValue(_fin),
      finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
      partiesProvider
          .overrideWith((ref) => Stream.value(const [_vendor, _agent])),
      invoicesProvider.overrideWith((ref) => Stream.value([_invoice])),
      finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: child),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
      'GL vendor ledger -> invoice -> Costs and vendors, travellers named',
      (t) async {
    await _pump(t, const GeneralLedgerScreen());
    await t.tap(find.byKey(const ValueKey('gl-party')));
    await t.pumpAndSettle();
    await t.tap(find.text('Test Vendor One').last);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('COST-8').first);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-entry-dialog')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('statement-entry-costs')),
        findsOneWidget);
    await _shot(t, '01-gl-vendor-invoice-costs-button.png');
    await t.tap(find.byKey(const ValueKey('statement-entry-costs')));
    await t.pumpAndSettle();
    expect(find.text('Costs and vendors'), findsWidgets);
    // Which travellers the cost stands against, on the line itself.
    expect(find.byKey(const ValueKey('cost-line-travellers-0')),
        findsOneWidget);
    // Travellers named on the costing line (and in the vendor-cost
    // narration behind it, owner 22 Dec).
    expect(
        find.textContaining(
            'Sample Traveller One, Sample Traveller Two, Fatima Noor'),
        findsWidgets);
    await _shot(t, '02-costs-travellers.png');

    // Hotel line: all three modes, math by hand —
    // per person 2,500 x 4 persons x 4 nights = 40,000;
    // per room 9,000 x 1 room x 4 nights = 36,000; total 38,000.
    await t.tap(find.byKey(const ValueKey('cost-line-1')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('cost-hotel-mode')), findsOneWidget);
    // The rooms, nights and persons come from the invoice line and are
    // said so (owner, 22 Dec).
    expect(
        find.textContaining(
            'Rooms 1 · Nights 4 · Persons 4 (from the invoice line'),
        findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '2500');
    await t.pumpAndSettle();
    expect(find.textContaining('40,000'), findsWidgets);
    await t.tap(find.text('Per room / night'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '9000');
    await t.pumpAndSettle();
    expect(find.textContaining('36,000'), findsWidgets);
    await t.tap(find.text('Total'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '38000');
    await t.pumpAndSettle();
    expect(find.textContaining('38,000'), findsWidgets);
    await _shot(t, '03-costs-hotel-modes.png');
  });
}
