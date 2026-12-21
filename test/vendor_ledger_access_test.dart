// Owner, 22 Dec (naraz, and rightly): no vendor statement or ledger
// could be taken out — Statements offered only Customers and B2B
// Agents, the Vendors row hid the door behind an unlabelled icon, and
// the General Ledger account picker offered only chart sub-heads, so
// no client/vendor/agent ledger existed there either. Both roads now
// work: Statements has a Vendors tab, every vendor row carries a
// labelled Statement button, and the General Ledger searches any
// client, vendor or agent beside any chart account.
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
import 'package:mavensfly/features/admin/general_ledger.dart';

const _vendor = Party(
    id: 'v1',
    name: 'kashif MTTL',
    type: 'vendor',
    code: 'VN-0001',
    phone: '0300 7654321');
const _vendor2 = Party(
    id: 'v2', name: 'Makkah Towers', type: 'vendor', code: 'VN-0002');
const _customer = Party(
    id: 'c1', name: 'Adeeba Shahzad', type: 'customer', code: 'CU-0001');
const _agent = Party(
    id: 'a1', name: 'Gill Travel', type: 'agent', code: 'AG-0001');

// Vendor book by hand: bill SAR 470 x 3 = 1,410 at 77 = Rs 108,570,
// then a payment of Rs 50,000. We owe 108,570 - 50,000 = 58,570.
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
      refNo: 'MF-INV-261219-112439-COST-8',
      description: 'Umrah visa · SAR 470 per person × 3 persons',
      currency: 'SAR',
      fxRate: 77,
      amountFx: 1410,
      createdBy: 'accounts@mavensflytravel.com'),
  FinTxn(
      id: 'p1',
      voucher: VoucherType.payment,
      date: DateTime(2026, 12, 20),
      debitAccountId: kAccountsPayableId,
      creditAccountId: kCashId,
      amountPkr: 50000,
      partyId: 'v1',
      refNo: 'MF-PAY-261220-001',
      description: 'Cash paid · Ref: UBL-9911',
      createdBy: 'accounts@mavensflytravel.com'),
  FinTxn(
      id: 's1',
      voucher: VoucherType.sale,
      date: DateTime(2026, 12, 19),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_visas',
      amountPkr: 113190,
      partyId: 'a1',
      dept: 'visas',
      refNo: 'MF-INV-261219-001',
      description: 'Umrah visas x3'),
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
  FinAccount(id: 'sales_visas', name: 'Visa Sales', type: AccountType.income),
  FinAccount(id: 'cost_visas', name: 'Visa Cost', type: AccountType.expense),
  FinAccount(id: kCashId, name: 'Cash in Hand', type: AccountType.asset),
  FinAccount(
      id: 'bank_ubl', name: 'UBL Bank', type: AccountType.asset),
];

const _ceo = StaffMember(
    email: 'ceo@x.com', name: 'CEO', department: Department.superAdmin);
const _fin = FinanceUser(
    email: 'ceo@x.com',
    admin: true,
    role: 'financeManager',
    perms: {'view': true, 'post': true, 'export': true, 'edit': true, 'parties': true});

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
    Directory('../vendor-ledger-2026-12-22/screenshots')
        .createSync(recursive: true);
    File('../vendor-ledger-2026-12-22/screenshots/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _pump(WidgetTester t, Widget child) async {
  await t.runAsync(_loadFonts);
  t.view.physicalSize = const Size(1500, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWithValue(_fin),
      finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
      partiesProvider.overrideWith(
          (ref) => Stream.value(const [_vendor, _vendor2, _customer, _agent])),
      invoicesProvider.overrideWith((ref) => Stream.value([
            InvoiceDoc(
              id: 'inv1',
              number: 'MF-INV-261219-001',
              partyType: 'b2b',
              customerName: 'Gill Travel', phone: '0300 1234567',
              dept: 'visas',
              items: const [
                InvoiceItem(
                    title: 'Umrah Visa · Saudia · 15 Days',
                    qty: 3,
                    unitPkr: 37730),
              ],
            ),
          ])),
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
  test('party ledger math: vendor bill credit, payment debit, we owe', () {
    final r = buildPartyLedger(txns: _txns, party: _vendor);
    expect(r.lines.length, 2);
    expect(r.lines[0].credit, 108570);
    expect(r.lines[0].debit, 0);
    expect(r.lines[0].balance, 108570);
    expect(r.lines[1].debit, 50000);
    expect(r.closing, 58570); // 108,570 - 50,000 by hand
    expect(r.debit, 50000);
    expect(r.credit, 108570);
  });

  testWidgets('Statements: Vendors tab, balance, statement opens',
      (t) async {
    await _pump(t, const PartyStatementsScreen());
    expect(find.text('Vendors'), findsOneWidget);
    await t.tap(find.text('Vendors'));
    await t.pumpAndSettle();
    expect(find.text('kashif MTTL'), findsWidgets);
    expect(find.textContaining('58,570'), findsWidgets);
    expect(find.text('we owe'), findsWidgets);
    await _shot(t, '01-statements-vendors-tab.png');
    await t.tap(find.byKey(const ValueKey('statement-party-v1')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-party-banner')),
        findsOneWidget);
    expect(find.text('Download statement'), findsOneWidget);
    await _shot(t, '02-vendor-statement.png');
  });

  testWidgets('Vendors screen: labelled Statement button on the row',
      (t) async {
    await _pump(t, const FinPartiesScreen(type: 'vendor'));
    expect(find.byKey(const ValueKey('vendor-statement-v1')),
        findsOneWidget);
    expect(find.text('Statement'), findsWidgets);
    await _shot(t, '03-vendors-statement-button.png');
    await t.tap(find.byKey(const ValueKey('vendor-statement-v1')));
    await t.pumpAndSettle();
    expect(find.textContaining('Statement — kashif MTTL'), findsOneWidget);
    expect(find.text('Download statement'), findsOneWidget);
  });

  testWidgets('General Ledger: search any vendor, ledger + statement',
      (t) async {
    await _pump(t, const GeneralLedgerScreen());
    await t.tap(find.byKey(const ValueKey('gl-party')));
    await t.pumpAndSettle();
    expect(find.text('kashif MTTL'), findsWidgets);
    await _shot(t, '04-gl-party-search.png');
    await t.tap(find.text('kashif MTTL').last);
    await t.pumpAndSettle();
    expect(find.textContaining('General Ledger · kashif MTTL'),
        findsOneWidget);
    expect(find.textContaining('58,570'), findsWidgets);
    expect(find.byKey(const ValueKey('gl-party-statement')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('gl-pdf')), findsOneWidget);
    await _shot(t, '05-gl-vendor-ledger.png');
  });

  // Owner, 22 Dec: clicking an entry in the General Ledger (or a
  // statement) opens that whole invoice/voucher/receipt/journal.
  testWidgets('General Ledger: invoice entry click opens the invoice',
      (t) async {
    await _pump(t, const GeneralLedgerScreen());
    await t.tap(find.text('MF-INV-261219-001').first);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-entry-dialog')),
        findsOneWidget);
    expect(find.text('Invoice MF-INV-261219-001'), findsOneWidget);
    expect(find.textContaining('Umrah Visa'), findsWidgets);
    expect(find.textContaining('113,190'), findsWidgets);
    await _shot(t, '06-gl-invoice-open.png');
  });
}
