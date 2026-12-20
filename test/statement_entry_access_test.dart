// Owner, 20 Dec: Travel Agents is the account book only (create /
// edit / delete, no statement, no money); Statements carries every
// customer and B2B statement, every ledger entry opens, the CEO and
// the Accounts & Finance Manager may edit from there, and every
// other reader only views and downloads.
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
import 'package:mavensfly/features/admin/finance_statement.dart';

const _agent = Party(
    id: 'a1',
    name: 'Gill Travel',
    type: 'agent',
    code: 'AG-0001',
    phone: '0300 1234567',
    openingPkr: 50000);
const _agent2 = Party(
    id: 'a2', name: 'Al Noor Travels', type: 'agent', code: 'AG-0002');
const _customer = Party(
    id: 'c1', name: 'Adeeba Shahzad', type: 'customer', code: 'CU-0001');

final _invoice = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-261220-001',
  partyType: 'b2b',
  customerName: 'Gill Travel',
  phone: '0300 1234567',
  dept: 'visas',
  items: const [
    InvoiceItem(
        title: 'Umrah Visa · Saudia · 15 Days · Adeeba Shahzad',
        qty: 3,
        unitPkr: 37730,
        details: [
          ItemDetail('Passenger name', 'Adeeba Shahzad'),
          ItemDetail('Passport number', 'AB1234567'),
          ItemDetail('Gender', 'Female'),
          ItemDetail('Visa type', 'Umrah Visa'),
          ItemDetail('Country', 'Saudia'),
          ItemDetail('Duration', '15 Days'),
          ItemDetail('Travellers', '3'),
          ItemDetail('Vendor', 'kashif MTTL'),
          ItemDetail('Calculation',
              'Rs 37,730 per person × 3 persons = Rs 113,190'),
        ]),
  ],
  paidPkr: 50000,
  status: 'partial',
  email: 'gill@example.com',
  bookingNumber: 'MF-BKG-261220-001',
  quotationNumber: 'MF-QT-261220-001',
  notes: 'Visa files received',
  createdBy: 'accounts@mavensflytravel.com',
  createdAt: DateTime(2026, 12, 19),
);

final _txns = <FinTxn>[
  FinTxn(
      id: 't1',
      voucher: VoucherType.sale,
      date: DateTime(2026, 12, 19),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_visas',
      amountPkr: 113190,
      partyId: 'a1',
      dept: 'visas',
      invoiceId: 'inv1',
      refNo: 'MF-INV-261220-001',
      description: 'Umrah visas x3',
      createdBy: 'accounts@mavensflytravel.com'),
  FinTxn(
      id: 't2',
      voucher: VoucherType.receipt,
      date: DateTime(2026, 12, 20),
      debitAccountId: kCashId,
      creditAccountId: kAccountsReceivableId,
      amountPkr: 50000,
      partyId: 'a1',
      refNo: 'MF-RCP-261220-001',
      description: 'Cash received · Ref: UBL-7781'),
  FinTxn(
      id: 't3',
      voucher: VoucherType.journal,
      date: DateTime(2026, 12, 20),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_visas',
      amountPkr: 5000,
      partyId: 'a1',
      refNo: 'MF-JV-261220-001',
      description: 'Rate adjustment',
      serviceLabel: 'Umrah Visa',
      details: const [
        (l: 'Travellers', v: '3'),
        (l: 'Vendor', v: 'kashif MTTL'),
        (l: 'Calculation', v: 'SAR 470 per person × 3 = SAR 1,410 at 77'),
      ],
      createdBy: 'accounts@mavensflytravel.com'),
  // The journal's other leg, on another account: the popup must show
  // the whole voucher, not only Gill Travel's leg.
  FinTxn(
      id: 't4',
      voucher: VoucherType.journal,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'sales_visas',
      creditAccountId: kCashId,
      amountPkr: 5000,
      refNo: 'MF-JV-261220-001',
      description: 'Rate adjustment — cash side'),
];

const _accounts = <FinAccount>[
  FinAccount(
      id: kAccountsReceivableId,
      name: 'Accounts Receivable',
      type: AccountType.asset),
  FinAccount(id: 'sales_visas', name: 'Visa Sales', type: AccountType.income),
  FinAccount(id: kCashId, name: 'Cash in Hand', type: AccountType.asset),
];

const _ceo = StaffMember(
    email: 'ceo@x.com', name: 'CEO', department: Department.superAdmin);
const _accountant = StaffMember(
    email: 'acc@x.com',
    name: 'Accountant',
    department: Department.accounts,
    role: 'staff');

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
    File('../statements-agents-2026-12-20/screenshots/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Widget _app(Widget child,
        {required StaffMember me, required FinanceUser fin}) =>
    ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        finPermsProvider.overrideWithValue(fin),
        finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
        partiesProvider
            .overrideWith((ref) => Stream.value(const [_agent, _agent2, _customer])),
        invoicesProvider.overrideWith((ref) => Stream.value([_invoice])),
        finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
        docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          // The console's own theme, exactly as the router wraps it in
          // production. ThemeData.light() here painted every button and
          // the page ground Material's default purple in the owner's
          // screenshots (20 Dec) — the console has never been purple.
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: Scaffold(body: child),
        ),
      ),
    );

Future<void> _pump(WidgetTester t, Widget child,
    {required StaffMember me, required FinanceUser fin}) async {
  await t.runAsync(_loadFonts);
  t.view.physicalSize = const Size(1500, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(_app(child, me: me, fin: fin));
  await t.pumpAndSettle();
}

const _finManager =
    FinanceUser(email: 'manager@x.com', admin: true, role: 'financeManager');
const _finAccountant = FinanceUser(
    email: 'acc@x.com',
    role: 'accountant',
    perms: {'view': true, 'post': true, 'export': true, 'edit': true});

void main() {
  group('role matrix: who may change a statement entry', () {
    bool check(
            {bool ceo = false,
            bool accounts = true,
            String role = 'staff',
            FinanceUser fin = _finAccountant}) =>
        canEditStatementEntries(
            isCeo: ceo,
            worksAccounts: accounts,
            staffRole: role,
            finance: fin);

    test('CEO edits', () => expect(check(ceo: true, accounts: false), isTrue));
    test('Accounts & Finance Manager edits (dept admin)',
        () => expect(check(role: 'deptAdmin'), isTrue));
    test('Finance Manager finance record edits',
        () => expect(check(fin: _finManager), isTrue));
    test('accountant with edit perm still view-only here',
        () => expect(check(), isFalse));
    test('fail-open admin bridge is not the manager',
        () => expect(
            check(
                fin: const FinanceUser(
                    email: 'new@x.com', admin: true, role: 'custom')),
            isFalse));
    test('outside Accounts never edits',
        () => expect(check(accounts: false, role: 'deptAdmin'), isFalse));
  });

  test('console colours: navy palette, never Material purple', () {
    // Owner, 20 Dec: buttons and screen were purple in the screenshots.
    // The harness must wear the production console theme — navy
    // #102748 / blue #004577 — not ThemeData.light()'s purple seed.
    final theme = consoleTheme(ConsolePalette.light, AppTheme.console);
    expect(theme.colorScheme.primary, AppColors.ink800);
    expect(theme.scaffoldBackgroundColor, AppColors.paper);
    final filled = theme.filledButtonTheme.style!.backgroundColor!
        .resolve(<WidgetState>{});
    expect(filled, AppColors.ink800);
    final outlined = theme.outlinedButtonTheme.style!.foregroundColor!
        .resolve(<WidgetState>{});
    expect(outlined, AppColors.ink800);
  });

  testWidgets('Travel Agents: accounts only, no statement, no money',
      (t) async {
    await _pump(t, const FinPartiesScreen(type: 'agent'),
        me: _ceo, fin: _finManager);
    expect(find.text('Gill Travel'), findsOneWidget);
    expect(find.text('New Agent'), findsOneWidget);
    // No balance, no owes-us, no statement door, no export of money.
    expect(find.textContaining('113,190'), findsNothing);
    expect(find.textContaining('owes us'), findsNothing);
    expect(find.byTooltip('Open statement'), findsNothing);
    expect(find.byTooltip('Export to Excel (.xlsx)'), findsNothing);
    expect(find.textContaining('tap for ledger'), findsNothing);
    // Edit / disable / delete stay.
    expect(find.byKey(const ValueKey('party-edit-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-delete-a1')), findsOneWidget);
    await _shot(t, '01-travel-agents-accounts-only.png');
  });

  testWidgets('Statements list, then the statement on screen', (t) async {
    await _pump(t, const PartyStatementsScreen(),
        me: _accountant, fin: _finAccountant);
    // Customers first; switch to B2B agents.
    await t.tap(find.text('B2B Agents'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-party-list')),
        findsOneWidget);
    expect(find.text('Gill Travel'), findsWidgets);
    await _shot(t, '02-statements-list.png');
    await t.tap(find.byKey(const ValueKey('statement-party-a1')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-party-banner')),
        findsOneWidget);
    expect(find.text('MF-INV-261220-001'), findsWidgets);
    expect(find.textContaining('UBL-7781'), findsWidgets);
    expect(find.textContaining('Tap an entry to open or download it'),
        findsOneWidget);
    await _shot(t, '03-statement-detail.png');
  });

  testWidgets('view-only reader opens the invoice and downloads, '
      'never edits', (t) async {
    await _pump(t, const PartyStatementsScreen(),
        me: _accountant, fin: _finAccountant);
    await t.tap(find.text('B2B Agents'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('statement-party-a1')));
    await t.pumpAndSettle();
    await t.tap(
        find.byKey(const ValueKey('statement-open-MF-INV-261220-001')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-entry-dialog')),
        findsOneWidget);
    expect(find.text('Invoice MF-INV-261220-001'), findsOneWidget);
    expect(find.byKey(const ValueKey('statement-entry-download')),
        findsOneWidget);
    expect(find.text('Download invoice'), findsOneWidget);
    expect(find.byKey(const ValueKey('statement-entry-edit')),
        findsNothing);
    expect(find.byKey(const ValueKey('statement-entry-void')),
        findsNothing);
    await _shot(t, '04-invoice-open-view-only.png');
  });

  testWidgets('CEO opens the invoice with edit; manager opens the '
      'voucher with edit and void', (t) async {
    await _pump(t, const PartyStatementsScreen(),
        me: _ceo, fin: _finManager);
    await t.tap(find.text('B2B Agents'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('statement-party-a1')));
    await t.pumpAndSettle();
    expect(find.textContaining('Tap an entry to open or edit it'),
        findsOneWidget);
    await t.tap(
        find.byKey(const ValueKey('statement-open-MF-INV-261220-001')));
    await t.pumpAndSettle();
    expect(find.text('Edit invoice'), findsOneWidget);
    expect(find.text('Void entry'), findsOneWidget);
    // Full detail in the popup (owner, 20 Dec): travellers, passport,
    // vendor, calculation, document meta — A-to-Z entered detail.
    expect(find.textContaining('Passport number: AB1234567'),
        findsWidgets);
    expect(find.textContaining('Vendor: kashif MTTL'), findsWidgets);
    expect(
        find.textContaining(
            'Calculation: Rs 37,730 per person × 3 persons = Rs 113,190'),
        findsWidgets);
    expect(find.text('MF-BKG-261220-001'), findsWidgets);
    expect(find.text('Grand total'), findsOneWidget);
    expect(find.text('Narration'), findsOneWidget);
    await _shot(t, '05-invoice-open-ceo-edit.png');
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    // The journal voucher opens too, with its own edit door.
    await t.tap(
        find.byKey(const ValueKey('statement-open-MF-JV-261220-001')));
    await t.pumpAndSettle();
    expect(find.text('Download voucher'), findsOneWidget);
    expect(find.text('Edit entry'), findsOneWidget);
    // JV popup full detail: narration, service facts, both legs.
    expect(find.text('Rate adjustment'), findsWidgets);
    expect(find.text('JOURNAL LEGS'), findsOneWidget);
    expect(find.textContaining('cash side'), findsWidgets);
    expect(find.text('SAR 470 per person × 3 = SAR 1,410 at 77'),
        findsWidgets);
    await _shot(t, '06-voucher-open-manager-edit.png');
  });
}
