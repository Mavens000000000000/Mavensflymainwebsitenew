// The windows around a vendor's papers: the statement whose rows feed the
// PDF and the Excel file, the entry a row opens, the ledger's opening and
// closing, and the Vendors list on a phone. Where a button hands out a
// file, the button is pressed and the file is read.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/csv_download_stub.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart' show kCostServices;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';
import 'package:mavensfly/features/admin/widgets/posting_ui.dart';

import 'support/pdf_text.dart';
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

const _riyal = Party(
    id: 'v3', name: 'Sample Riyal House', type: 'vendor', code: 'VN-9003');

const _accounts = <FinAccount>[
  FinAccount(id: 'ar', name: 'Accounts Receivable', type: AccountType.asset),
  FinAccount(id: 'ap', name: 'Accounts Payable', type: AccountType.liability),
  FinAccount(id: 'sales_visas', name: 'Visa Sales', type: AccountType.income),
  FinAccount(id: 'cos_visas', name: 'Visa Cost', type: AccountType.expense),
  FinAccount(id: 'bank', name: 'Sample Bank', type: AccountType.asset),
  FinAccount(id: 'fx_gain', name: 'Exchange Gain', type: AccountType.income),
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
        num sar = 0,
        double rate = 0,
        int? made,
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
        currency: sar == 0 ? 'PKR' : 'SAR',
        amountFx: sar,
        fxRate: rate,
        voided: voided,
        approved: approved,
        createdAt: made == null ? null : DateTime(2026, 12, day, 10, made),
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

// SAR 200 billed at 77 and paid at 75: a gain of ours of Rs 400.
final _riyals = <FinTxn>[
  _tx('r1', VoucherType.bill, 1, 'cos_visas', 'ap', 15400,
      party: 'v3', ref: 'MF-VCH-261201-000011', desc: 'Visas', sar: 200,
      rate: 77),
  _tx('r2', VoucherType.payment, 5, 'ap', 'bank', 15000,
      party: 'v3',
      ref: 'MF-VPV-261205-0002',
      desc: 'Payment to Sample Riyal House against MF-VCH-261201-000011 · '
          'SAR 200 at ROE 75.0 · settled · via Cash',
      sar: 200,
      rate: 75),
  _tx('r3', VoucherType.journal, 5, 'ap', 'fx_gain', 400,
      party: 'v3',
      ref: 'FXD-MF-VPV-261205-0002-1',
      desc: 'Exchange gain on MF-VPV-261205-0002: SAR 200 booked at 77.0, '
          'paid at 75.0'),
];

// A vendor billed in riyals whose bill stands on the customer's invoice:
// his statement printed in SAR is his paper in SAR, nothing of ours.
const _sar = Party(
    id: 'v4', name: 'Sample Riyal Visas', type: 'vendor', code: 'VN-9004');
final _sarBooks = <FinTxn>[
  _tx('q1', VoucherType.bill, 2, 'cos_visas', 'ap', 34650,
      party: 'v4',
      ref: '$_no-COST-2',
      invoiceId: 'inv1',
      desc: 'Cost of invoice $_no — Visa — Sample Riyal Visas — Line 1: '
          'Umrah visa — Sample Traveller One — SAR 450 per person × 1 '
          'person = SAR 450 at 77 = PKR 34,650 — customer paid 45000, '
          'our margin 7000',
      sar: 450,
      rate: 77),
  _tx('q2', VoucherType.payment, 6, 'ap', 'bank', 22500,
      party: 'v4',
      ref: 'MF-VPV-261206-0003',
      desc: 'Payment to Sample Riyal Visas against $_no-COST-2 · '
          'SAR 300 at ROE 75.0 · SAR 150 still outstanding · via JazzCash · '
          'Ref: TX7654321',
      sar: 300,
      rate: 75),
];

// Money the vendor gave back: on his papers a refund received, never a
// "Customer Receipt".
final _refund = _tx('rf', VoucherType.receipt, 7, 'bank', 'ap', 5000,
    ref: 'MF-RCV-261207-0001',
    desc: 'Refund from Sample Vendor Zed · via Bank · Ref: RT998877');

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

Future<void> _pump(WidgetTester t, Widget child, Size size,
    {List<FinTxn>? books, List<Party>? parties}) async {
  await t.runAsync(_fonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWithValue(_fin),
      finTxnsProvider
          .overrideWith((ref) => Stream.value(books ?? [..._books, ..._riyals])),
      partiesProvider.overrideWith((ref) => Stream.value(
          parties ?? const [_vendor, _long, _customer, _riyal])),
      invoicesProvider.overrideWith((ref) => Stream.value([_invoice])),
      finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        scaffoldMessengerKey: rootMessengerKey,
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

/// A device that takes its files from the "Your file is ready" sheet, so
/// that a test finds them there.
class _Phone extends FileHandOver {
  const _Phone();
  @override
  bool get needsFreshTap => true;
}

/// Presses [button] and returns the words of the file it hands out.
Future<String> _file(WidgetTester t, Finder button) async {
  fileHandOver = const _Phone();
  Uint8List? sheet;
  catchDownload = (name, bytes) => sheet = bytes;
  addTearDown(() {
    fileHandOver = const FileHandOver();
    catchDownload = null;
  });
  await t.ensureVisible(button);
  await t.pumpAndSettle();
  await t.runAsync(() async {
    await t.tap(button);
    for (var i = 0; i < 200 && sheet == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await t.pump(const Duration(milliseconds: 50));
      if (find.byType(FileReadySheet).evaluate().isNotEmpty) break;
    }
  });
  await t.pump(const Duration(milliseconds: 300));
  var words = '';
  if (sheet case final Uint8List bytes) {
    words = readXlsxRows(bytes).map((r) => r.join(' | ')).join('\n');
  } else {
    words = pdfText(
        t.widget<FileReadySheet>(find.byType(FileReadySheet)).bytes);
    rootNavigatorKey.currentState!.pop();
  }
  // The message "Preparing…" or "Saved…" goes away by itself.
  await t.pump(const Duration(seconds: 10));
  await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)));
  await t.pumpAndSettle();
  return words;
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

    // The files the buttons hand out say the same.
    final excel = await _file(t, find.text('Excel'));
    final pdf = await _file(t, find.text('Download statement'));
    for (final file in [excel, pdf]) {
      for (final s in _secret) {
        expect(file, isNot(contains(s)), reason: '"$s" is in the file');
      }
      expect(file, contains('Travel date: 2026-12-24'));
    }
  });

  testWidgets('a vendor paid in riyals: our gain on the rate is on our screen '
      'and in no file of his', (t) async {
    await _pump(t, const StatementBody(fixedParty: _riyal),
        const Size(1700, 1000));
    expect(find.textContaining('Exchange gain of Rs 400'), findsOneWidget);
    expect(find.textContaining('PDF and Excel file do not tell it'),
        findsOneWidget);
    final excel = await _file(t, find.text('Excel'));
    final pdf = await _file(t, find.text('Download statement'));
    for (final file in [excel, pdf]) {
      expect(file, isNot(matches(RegExp(r'\b[Gg]ain\b'))));
      expect(file, isNot(contains('ROE')));
      expect(file, isNot(contains('booked at')));
      expect(file,
          contains('Exchange rate difference on payment MF-VPV-261205-0002'));
    }
    // His voucher of it does not name our account.
    await t.tap(find.text('FXD-MF-VPV-261205-0002-1').first);
    await t.pumpAndSettle();
    final voucher = await _file(
        t, find.byKey(const ValueKey('statement-entry-download')));
    expect(voucher, isNot(matches(RegExp(r'\b[Gg]ain\b'))));
    expect(voucher, contains('Exchange rate difference'));
  });

  testWidgets('a vendor\'s statement printed in riyals is his paper in '
      'riyals: no rupee figure, nothing of ours', (t) async {
    await _pump(t, const StatementBody(fixedParty: _sar),
        const Size(1700, 1000),
        books: [..._books, ..._sarBooks],
        parties: const [_vendor, _long, _customer, _riyal, _sar]);
    // Our screen keeps the customer.
    expect(_rows(t).map((l) => l.details).join('\n'),
        contains('Sample Customer Xen'));
    await t.tap(find.byKey(const ValueKey('statement-print-currency')));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
    final pdf = await _file(t, find.text('Download statement'));
    for (final s in _secret) {
      expect(pdf, isNot(contains(s)), reason: '"$s" is in the file:\n$pdf');
    }
    expect(pdf, contains('All amounts are in SAR'));
    expect(pdf, contains('Umrah visa — Sample Traveller One'));
    expect(pdf, contains('SAR 450 per person'));
    expect(pdf, contains('via JazzCash'));
    expect(pdf, isNot(contains('PKR')), reason: pdf);
    expect(pdf, isNot(matches(RegExp(r'Rs\.? ?\d'))), reason: pdf);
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
        'vendor\'s voucher; the invoice beside it is called the sale\'s',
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
      // The voucher stands before the invoice: left of it, or above.
      Offset at(String text) => t.getTopLeft(inside(text));
      final voucher = at('Download voucher');
      final sale = at(size.width < 600 ? 'Sale invoice' : 'View sale invoice');
      expect(
          voucher.dy < sale.dy - 8 ||
              (voucher.dy - sale.dy).abs() < 8 && voucher.dx < sale.dx,
          isTrue,
          reason: 'voucher at $voucher, sale invoice at $sale');
      await _shot(t, 'entry-$name');
      if (size.width < 600) {
        // On a phone the two share one button.
        await t.tap(find.byKey(
            const ValueKey('statement-entry-customer-menu')));
        await t.pumpAndSettle();
        await _shot(t, 'entry-$name-menu');
      }
      expect(find.text('View sale invoice'), findsOneWidget);
      expect(find.text('Download sale invoice'), findsOneWidget);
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

  testWidgets('a voided and a waiting entry open whole, with their buttons; '
      'the window says what they are and gives no balance', (t) async {
    await _pump(t, const GeneralLedgerScreen(), const Size(1700, 1400), books: [
      ..._books,
      _tx('cwait', VoucherType.sale, 5, 'ar', 'sales_visas', 45000,
          party: 'c1',
          ref: 'MF-VCH-261205-000009',
          desc: 'Sale waiting',
          approved: false),
    ]);
    final window = find.byKey(const ValueKey('statement-entry-dialog'));
    Future<void> open(String party, String ref, String says,
        List<String> buttons) async {
      await _ledgerOf(t, party);
      await t.tap(find.byKey(const ValueKey('gl-status-All')));
      await t.pumpAndSettle();
      await t.tap(find.text(ref).first);
      await t.pumpAndSettle();
      expect(window, findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('statement-entry-state')),
              matching: find.textContaining(says)),
          findsOneWidget);
      expect(_field(t, 'Balance after'), 'Not in the balance');
      for (final b in buttons) {
        expect(find.descendant(of: window, matching: find.text(b)),
            findsOneWidget, reason: b);
      }
      await _shot(t, 'state-$ref');
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
    }

    await open('v1', 'MF-VCH-261204-000004', 'Voided', ['Download voucher']);
    await open('v1', 'MF-VCH-261205-000005', 'Waiting for approval',
        ['Download voucher', 'Edit entry', 'Void entry']);
    await open('c1', 'MF-VCH-261205-000009', 'Waiting for approval',
        ['Download voucher', 'Edit entry', 'Void entry']);
    // A posted one says nothing of the kind.
    await t.tap(find.text(_no).first);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('statement-entry-state')), findsNothing);
  });

  testWidgets('a waiting bill and an expense with a long note fit an iPhone '
      'with its bars, 390 x 664', (t) async {
    const long = 'Cost of invoice $_no — Visa — Sample Vendor Zed — Line 1: '
        'Umrah visa — Sample Traveller One — PKR 38000 per person × 1 person '
        '= PKR 38000 — Booking MF-BKG-261110-0001 — Customer Sample Customer '
        'Xen — the passports were brought by his brother in the evening and '
        'one photograph is still missing, it follows tomorrow';
    final books = [
      _tx('w', VoucherType.bill, 5, 'cos_visas', 'ap', 38000,
          ref: '$_no-COST-1', invoiceId: 'inv1', desc: long, approved: false),
      _tx('e', VoucherType.expense, 5, 'cos_visas', 'bank', 900,
          party: '', ref: 'MF-EXP-261205-000001', desc: '$long. $long'),
    ];
    await _pump(t, const GeneralLedgerScreen(), const Size(390, 664),
        books: books);
    final all = find.byKey(const ValueKey('gl-status-All'));
    await t.ensureVisible(all);
    await t.pumpAndSettle();
    await t.tap(all);
    await t.pumpAndSettle();
    for (final (i, name) in const ['expense', 'waiting'].indexed) {
      final row = find.byKey(ValueKey('gl-row-$i'));
      await t.scrollUntilVisible(row, 200,
          scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byKey(const ValueKey('statement-entry-dialog')),
          name == 'waiting' ? findsOneWidget : findsNothing);
      expect(t.takeException(), isNull, reason: '$name runs out of its window');
      await _shot(t, 'iphone-$name');
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
    }
  });

  testWidgets('forty bills on one day: the window of each shows the balance of '
      'its row', (t) async {
    // As Firestore hands them over: in the order of their ids.
    final day = [
      for (var i = 0; i < 40; i++)
        _tx('d${(i * 17) % 40}', VoucherType.bill, 9, 'cos_visas', 'ap',
            1000 + i,
            ref: 'MF-VCH-261209-${100 + i}', desc: 'Bill $i', made: i),
    ]..sort((a, b) => a.id.compareTo(b.id));
    await _pump(t, const GeneralLedgerScreen(), const Size(1700, 3400),
        books: day);
    await _ledgerOf(t, 'v1');
    var balance = 10000;
    for (var i = 0; i < 40; i++) {
      balance += 1000 + i;
      final ref = find.text('MF-VCH-261209-${100 + i}');
      if (i % 7 != 0) continue;
      final says = formatPkrPlain(balance);
      expect(
          find.descendant(
              of: find.ancestor(of: ref, matching: find.byType(LedgerRow)),
              matching: find.text(says)),
          findsOneWidget,
          reason: 'row $i: $says');
      await t.tap(ref);
      await t.pumpAndSettle();
      expect(_field(t, 'Balance after'), 'Rs $says');
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
    }
  });

  testWidgets('a filtered ledger of one account does not pass its totals off '
      'as the way from opening to closing', (t) async {
    await _pump(t, const GeneralLedgerScreen(), const Size(1700, 1400));
    await _ledgerOf(t, 'v1');
    expect(_bar(t), isNot(contains('ALL ENTRIES')));
    await t.tap(find.byKey(const ValueKey('gl-status-Voided')));
    await t.pumpAndSettle();
    expect(_bar(t), contains('OPENING (ALL ENTRIES): '));
    expect(_bar(t), contains('CLOSING BALANCE (ALL ENTRIES): '));
    // "All" shows more rows, but the totals are whole.
    await t.tap(find.byKey(const ValueKey('gl-status-All')));
    await t.pumpAndSettle();
    expect(_bar(t), isNot(contains('ALL ENTRIES')));
  });

  testWidgets('the ledger of one vendor as a file says what his statement '
      'says; the screen keeps the customer', (t) async {
    await _pump(t, const GeneralLedgerScreen(), const Size(1700, 1400),
        books: [..._books, ..._riyals, _refund]);
    await _ledgerOf(t, 'v1');
    expect(find.textContaining('our margin 7000'), findsWidgets);
    final excel = await _file(t, find.byKey(const ValueKey('gl-export')));
    await t.tap(find.byKey(const ValueKey('gl-pdf')));
    await t.pumpAndSettle();
    final pdf = await _file(t, find.text('Download PDF'));
    for (final file in [excel, pdf]) {
      for (final s in _secret) {
        expect(file, isNot(contains(s)), reason: '"$s" is in the file');
      }
      expect(file, contains('Umrah visa — Sample Traveller One'));
      // His refund carries the statement's word, and the file names no
      // member of our staff.
      expect(file, contains('Refund received'));
      expect(file, isNot(contains('Customer Receipt')));
      expect(file, isNot(contains('by CEO')));
    }
    // A customer's ledger is ours alone, and is what it was.
    await _ledgerOf(t, 'c1');
    expect(await _file(t, find.byKey(const ValueKey('gl-export'))),
        contains('Invoice $_no — Sample Customer Xen'));
  });

  testWidgets('the window behind a tap on the vendor\'s name: both files say '
      'what his statement says, and the amounts can be read', (t) async {
    await _pump(t, const FinPartiesScreen(type: 'vendor'),
        const Size(1500, 1000));
    await t.tap(find.text(_vendor.name).first);
    await t.pumpAndSettle();
    expect(find.text('${_vendor.name} — Ledger'), findsOneWidget);
    // The window is ours: it keeps the desk's note.
    expect(find.textContaining('our margin 7000'), findsOneWidget);
    final pdf = await _file(t, find.widgetWithText(TextButton, 'PDF'));
    final excel = await _file(t, find.widgetWithText(TextButton, 'Excel'));
    for (final file in [excel, pdf]) {
      for (final s in _secret) {
        expect(file, isNot(contains(s)), reason: '"$s" is in the file');
      }
      expect(file, contains('Umrah visa — Sample Traveller One'));
      expect(file, contains('Travel date: 2026-12-24'));
    }
    // A column too narrow for its figure breaks it into pieces.
    for (final s in ['1 Dec 26', '+38,000', '48,000', '-30,000', '18,000']) {
      expect(pdf, contains(' $s '));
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
      // What he supplies stands whole beside no balance; that is under
      // the name.
      for (final p in [_vendor, _long]) {
        final row = t.getRect(find
            .ancestor(of: find.text(p.name), matching: find.byType(ListTile))
            .first);
        final menu = t.getRect(
            find.byKey(const ValueKey('party-actions-menu')).first);
        for (final service in kCostServices.keys) {
          final chip = t.getRect(
              find.byKey(ValueKey('vendor-${p.id}-supplies-$service')));
          final label = t.getRect(find.descendant(
              of: find.byKey(ValueKey('vendor-${p.id}-supplies-$service')),
              matching: find.text(kCostServices[service]!)));
          expect(chip.right, lessThanOrEqualTo(menu.left));
          expect(row.contains(chip.topLeft), isTrue);
          // The whole word, not the start of it.
          final words = (TextPainter(
                  text: TextSpan(
                      text: kCostServices[service],
                      style: AppType.bodySmall().copyWith(fontSize: 11)),
                  textDirection: TextDirection.ltr)
                ..layout())
              .width;
          expect(label.width, greaterThanOrEqualTo(words - 1), reason: service);
        }
      }
      expect(find.textContaining('· we owe'), findsWidgets);
    });
  }

  for (final (w, labelled) in const [
    (1500.0, true), (999.0, true), (768.0, true), (720.0, true), //
    (700.0, false), (620.0, false),
  ]) {
    testWidgets('the Vendors list at ${w.round()} px: the statement has its '
        'name on the button${labelled ? '' : ' of the menu'}, and one door',
        (t) async {
      await _pump(t, const FinPartiesScreen(type: 'vendor'), Size(w, 1000));
      final rows = find.byType(ListTile).evaluate().length;
      expect(find.widgetWithText(OutlinedButton, 'Statement'),
          labelled ? findsNWidgets(rows) : findsNothing);
      // Never the paper icon by itself.
      expect(find.byTooltip('Open statement'), findsNothing);
      if (!labelled) {
        await t.tap(find.byKey(const ValueKey('party-actions-menu')).first);
        await t.pumpAndSettle();
        expect(find.text('Open statement'), findsOneWidget);
        expect(find.text('Edit Vendor'), findsOneWidget);
      }
      await _shot(t, 'vendors-${w.round()}');
      expect(t.takeException(), isNull);
    });
  }
}
