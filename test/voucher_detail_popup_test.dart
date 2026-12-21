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
        (l: 'Travellers', v: 'Adeeba Shahzad and 2 more'),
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
  final icons = FontLoader('MaterialIcons')
    ..addFont(File(
            '${Platform.environment['HOME']}/workspace/.flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
        .readAsBytes()
        .then((b) => ByteData.view(b.buffer)));
  await icons.load();
}

Future<void> _shot(WidgetTester t, String name) async {
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('../screenshots').createSync(recursive: true);
    File('../screenshots/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _pump(WidgetTester t,
    {required StaffMember me, required FinanceUser fin}) async {
  await t.runAsync(_loadFonts);
  t.view.physicalSize = const Size(1500, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      finPermsProvider.overrideWithValue(fin),
      finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_gill, _shah])),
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
  });
}
