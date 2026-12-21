// The windows around a vendor's papers: the statement whose rows feed the
// PDF and the Excel file, the entry a row opens, the ledger's opening and
// closing, and the Vendors list on a phone.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';
import 'package:mavensfly/features/admin/widgets/posting_ui.dart';

import 'support/test_output.dart';

const _vendor = Party(
    id: 'v1',
    name: 'Sample Vendor Zed',
    type: 'vendor',
    code: 'VN-9001',
    phone: '0300 0000001',
    openingPkr: 10000);
const _long = Party(
    id: 'v2',
    name: 'Sample Hotels and Transport Group Makkah',
    type: 'vendor',
    code: 'VN-9002',
    openingPkr: 1234567);
const _customer = Party(
    id: 'c1',
    name: 'Sample Customer Xen',
    type: 'customer',
    code: 'CU-9001');

const _accounts = <FinAccount>[
  FinAccount(id: 'ar', name: 'Accounts Receivable', type: AccountType.asset),
  FinAccount(id: 'ap', name: 'Accounts Payable', type: AccountType.liability),
  FinAccount(id: 'sales_visas', name: 'Visa Sales', type: AccountType.income),
  FinAccount(id: 'cos_visas', name: 'Visa Cost', type: AccountType.expense),
  FinAccount(id: 'bank', name: 'Sample Bank', type: AccountType.asset),
];

const _no = 'MF-INV-261110-0001';
final _invoice = InvoiceDoc(
  id: 'inv1',
  number: _no,
  customerName: 'Sample Customer Xen',
  phone: '0300 0000003',
  dept: 'visas',
  bookingNumber: 'MF-BKG-261110-0001',
  items: const [
    InvoiceItem(
        title: 'Umrah visa — Sample Traveller One',
        unitPkr: 45000,
        details: [
          ItemDetail('Passenger name', 'Sample Traveller One'),
          ItemDetail('Passport number', 'ZZ1000001'),
          ItemDetail('Visa type', 'Umrah'),
          ItemDetail('Travel date', '2026-12-24'),
          ItemDetail('Priced at', 'SAR 600 at ROE 75'),
          ItemDetail('Description', 'Group leader is his brother'),
        ]),
  ],
  createdAt: DateTime(2026, 11, 10),
);

FinTxn _tx(String id, VoucherType v, int day, String dr, String cr, num amt,
        {String party = 'v1',
        required String ref,
        required String desc,
        String? invoiceId,
        bool voided = false,
        bool approved = true}) =>
    FinTxn(
        id: id,
        voucher: v,
        date: DateTime(2026, 12, day),
        debitAccountId: dr,
        creditAccountId: cr,
        amountPkr: amt,
        partyId: party,
        dept: 'visas',
        invoiceId: invoiceId,
        refNo: ref,
        description: desc,
        voided: voided,
        approved: approved,
        createdBy: 'accounts@example.test');

// Opening 10,000 + bill 38,000 = 48,000; paid 30,000 = 18,000; the voided
// 99,000 and the waiting 7,000 count nowhere; + 6,000 = 24,000.
final _books = <FinTxn>[
  _tx('b1', VoucherType.bill, 1, 'cos_visas', 'ap', 38000,
      ref: '$_no-COST-1',
      invoiceId: 'inv1',
      desc: 'Cost of invoice $_no — Visa — Sample Vendor Zed — Line 1: '
          'Umrah visa — Sample Traveller One — PKR 38000 per person × 1 '
          'person = PKR 38000 — our margin 7000'),
  _tx('p1', VoucherType.payment, 3, 'ap', 'bank', 30000,
      ref: 'MF-VPV-261203-0001',
      desc: 'Payment to Sample Vendor Zed against $_no-COST-1 · '
          'Ref: TX1234567'),
  _tx('void', VoucherType.bill, 4, 'cos_visas', 'ap', 99000,
      ref: 'MF-VCH-261204-000004', desc: 'Wrong bill', voided: true),
  _tx('wait', VoucherType.bill, 5, 'cos_visas', 'ap', 7000,
      ref: 'MF-VCH-261205-000005', desc: 'Bill waiting', approved: false),
  _tx('late', VoucherType.bill, 6, 'cos_visas', 'ap', 6000,
      ref: 'MF-VCH-261206-000006', desc: 'Bill after the waiting one'),
  _tx('s1', VoucherType.sale, 1, 'ar', 'sales_visas', 45000,
      party: 'c1',
      ref: _no,
      invoiceId: 'inv1',
      desc: 'Invoice $_no — Sample Customer Xen'),
];

const _ceo = StaffMember(
    email: 'ceo@example.test', name: 'CEO', department: Department.superAdmin);
const _fin = FinanceUser(email: 'ceo@example.test', admin: true);

/// What a vendor must never read.
const _secret = [
  'Sample Customer Xen', 'MF-BKG', 'ZZ1000001', 'SAR 600', 'ROE',
  'Priced', 'brother', 'margin',
];

Future<void> _fonts() async {
  Future<void> load(String family, String file) async {
    final l = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await l.load();
  }

  for (final f in ['Inter', 'Roboto', 'Inter_w400']) {
    await load(f, 'Inter-Regular.ttf');
  }
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await loadMaterialIconsFont();
}

Future<void> _pump(WidgetTester t, Widget child, Size size) async {
  await t.runAsync(_fonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWithValue(_fin),
      finTxnsProvider.overrideWith((ref) => Stream.value(_books)),
      partiesProvider.overrideWith(
          (ref) => Stream.value(const [_vendor, _long, _customer])),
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

Future<void> _shot(WidgetTester t, String name) async {
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('vendor_paper/$name.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

List<StatementLine> _rows(WidgetTester t) => t
    .widget<AppTable<StatementLine>>(
        find.byWidgetPredicate((w) => w is AppTable<StatementLine>))
    .rows;

String _field(WidgetTester t, String label) => t
    .widget<DetailRow>(find
        .byWidgetPredicate((w) => w is DetailRow && w.label == label)
        .first)
    .value;

Future<void> _ledgerOf(WidgetTester t, String party) async {
  await t.tap(find.byKey(const ValueKey('gl-party')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(ValueKey('picker-option-$party')));
  await t.pumpAndSettle();
}

String _bar(WidgetTester t) => t
    .widget<TotalsBar>(find.byKey(const ValueKey('gl-totals')))
    .items
    .map((i) => '${i.$1}: ${i.$2}')
    .join(' | ');

void main() {
  testWidgets('a vendor\'s statement: the screen keeps the customer, the '
      'PDF and the Excel file do not carry him', (t) async {
    await _pump(t, const StatementBody(fixedParty: _vendor),
        const Size(1700, 1000));
    final rows = _rows(t);
    expect(rows, hasLength(3));
    final screen = rows.map((l) => l.details).join('\n');
    expect(screen, contains('Sample Customer Xen'));
    expect(screen, contains('MF-BKG-261110-0001'));
    expect(screen, contains('ZZ1000001'));
    expect(screen, isNot(contains('SAR 600')));

    final sheet = rows.map((l) => statementSheetWords(_vendor, l)).join('\n');
    expect(sheet, rows.map((l) => l.paper).join('\n'));
    for (final s in _secret) {
      expect(sheet, isNot(contains(s)), reason: '"$s" is in the file:\n$sheet');
    }
    expect(sheet, contains('Umrah visa — Sample Traveller One'));
    expect(sheet, contains('Travel date: 2026-12-24'));
    expect(sheet, contains('Cost: PKR 38000 per person'));
    expect(sheet, contains('Ref: TX1234567'));
    await _shot(t, 'statement-1700');
  });

  testWidgets('a customer\'s statement is what it was', (t) async {
    await _pump(t, const StatementBody(fixedParty: _customer),
        const Size(1700, 1000));
    final row = _rows(t).single;
    expect(row.paper, isNull);
    expect(statementSheetWords(_customer, row), row.details);
    expect(row.details, contains('Umrah visa'));
  });

  test('without words for the paper a vendor\'s file says the kind of entry, '
      'never the words of the screen', () {
    final l = StatementLine(
        date: DateTime(2026, 12, 1),
        voucherLabel: 'Vendor Bill',
        ref: 'X',
        details: 'Sample Customer Xen, SAR 600',
        debit: 1,
        credit: 0,
        balance: 1);
    expect(statementSheetWords(_vendor, l), 'Vendor Bill');
  });

  for (final (name, size) in const [
    ('1500', Size(1500, 1000)),
    ('390', Size(390, 844)),
    ('360', Size(360, 740)),
  ]) {
    testWidgets('an entry of a vendor, $name px: the first button is the '
        'vendor\'s voucher; the customer\'s invoice says whose it is',
        (t) async {
      await _pump(t, const StatementBody(fixedParty: _vendor), size);
      final ref = find.textContaining(_no).first;
      await t.ensureVisible(ref);
      await t.pumpAndSettle();
      await t.tap(ref);
      await t.pumpAndSettle();
      final window = find.byKey(const ValueKey('statement-entry-dialog'));
      expect(window, findsOneWidget);
      Finder inside(String text) =>
          find.descendant(of: window, matching: find.text(text));
      expect(inside('Vendor Bill $_no-COST-1'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('statement-entry-download')),
              matching: find.text('Download voucher')),
          findsOneWidget);
      expect(inside('Download invoice'), findsNothing);
      await _shot(t, 'entry-$name');
      if (size.width < 600) {
        // On a phone the two share one button.
        await t.tap(find.byKey(
            const ValueKey('statement-entry-customer-menu')));
        await t.pumpAndSettle();
        await _shot(t, 'entry-$name-menu');
      }
      expect(find.text('View customer invoice'), findsOneWidget);
      expect(find.text('Download customer invoice'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a customer\'s entry keeps its buttons', (t) async {
    await _pump(t, const StatementBody(fixedParty: _customer),
        const Size(1500, 1000));
    await t.tap(find.textContaining(_no).first);
    await t.pumpAndSettle();
    expect(find.text('Invoice $_no'), findsOneWidget);
    expect(find.text('View PDF'), findsOneWidget);
    expect(find.text('Download invoice'), findsOneWidget);
    expect(find.text('Download voucher'), findsNothing);
  });

  testWidgets('General Ledger, one vendor: opening and closing, no red '
      'difference; the window shows the balance of its row', (t) async {
    await _pump(t, const GeneralLedgerScreen(), const Size(1700, 1400));
    await _ledgerOf(t, 'v1');
    final bar = _bar(t);
    expect(bar, contains('OPENING: '));
    expect(bar, contains('10,000'));
    expect(bar, contains('CLOSING BALANCE: '));
    expect(bar, contains('24,000'));
    expect(bar, isNot(contains('DIFFERENCE')));

    // The bill after the waiting one: 24,000, not 31,000.
    await t.tap(find.text('MF-VCH-261206-000006').first);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-entry-dialog')),
        findsOneWidget);
    expect(_field(t, 'Balance after'), 'Rs 24,000');
    await _shot(t, 'ledger-entry');
  });

  testWidgets('a voided and a waiting entry do not open as a posted one',
      (t) async {
    await _pump(t, const GeneralLedgerScreen(), const Size(1700, 1400));
    await _ledgerOf(t, 'v1');
    await t.tap(find.byKey(const ValueKey('gl-status-All')));
    await t.pumpAndSettle();
    for (final ref in ['MF-VCH-261204-000004', 'MF-VCH-261205-000005']) {
      await t.tap(find.text(ref).first);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('statement-entry-dialog')),
          findsNothing);
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
    }
  });

  for (final w in const [390.0, 360.0]) {
    testWidgets('the Vendors list on a phone, $w px: the name can be read '
        'and the statement is in the row\'s menu', (t) async {
      await _pump(t, const FinPartiesScreen(type: 'vendor'), Size(w, 844));
      final name = t.getRect(find.text(_vendor.name).first);
      expect(name.width, greaterThan(110));
      expect(find.widgetWithText(OutlinedButton, 'Statement'), findsNothing);
      await t.tap(find.byKey(const ValueKey('party-actions-menu')).first);
      await t.pumpAndSettle();
      expect(find.text('Open statement'), findsOneWidget);
      await _shot(t, 'vendors-${w.round()}');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('the Vendors list on a desk keeps its Statement button',
      (t) async {
    await _pump(t, const FinPartiesScreen(type: 'vendor'),
        const Size(1500, 1000));
    expect(find.widgetWithText(OutlinedButton, 'Statement'), findsNWidgets(2));
  });
}
