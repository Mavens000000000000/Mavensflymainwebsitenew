// Owner, 22 Dec 04:25: Recent 10 entries must work, not only show
// — view, edit, print, void on the row. A vendor statement's linked
// invoice narration was broken ("Cost of invoice … vendor … Line 4:
// visa Saudi Arabia 3 adults") and clicking it showed only the
// selling side, no costing popup. Now the narration is clean
// (bill no, invoice no, passengers, per-pax Riyal + PKR) and the
// vendor side opens the costing.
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
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/widgets/recent_entries.dart';

import 'support/test_output.dart';

const _vendor = Party(
    id: 'v1', name: 'kashif MTTL', type: 'vendor', code: 'VN-0001');
const _agent = Party(id: 'a1', name: 'Gill Travel', type: 'agent');

final _bill = FinTxn(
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
  description: 'Cost of invoice MF-INV-261219-112439 — Visa — '
      'kashif MTTL — Line 4: Visa · Saudi Arabia · 3 adults — '
      'SAR 470 per person × 3 persons = SAR 1,410 at 77 = PKR 108,570',
  currency: 'SAR',
  fxRate: 77,
  amountFx: 1410,
  createdBy: 'accounts@mavensflytravel.com',
  createdAt: DateTime(2026, 12, 22, 4, 20),
);

final _jv = FinTxn(
  id: 'j1',
  voucher: VoucherType.journal,
  date: DateTime(2026, 12, 22),
  debitAccountId: kCashId,
  creditAccountId: kAccountsReceivableId,
  amountPkr: 82795,
  partyId: 'a1',
  refNo: 'JV-1042',
  description: 'refund processed into Gill Travel account',
  createdAt: DateTime(2026, 12, 22, 4, 10),
);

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
      'void': true,
      'parties': true
    });

const _invoice = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-261219-112439',
  partyType: 'b2b',
  customerName: 'Gill Travel',
  phone: '0300 1234567',
  dept: 'visas',
  items: [
    InvoiceItem(title: 'Hotel · Badar Al Maasa', qty: 1, unitPkr: 36000),
    InvoiceItem(title: 'Transport · Jeddah', qty: 1, unitPkr: 9240),
    InvoiceItem(title: 'Air ticket · Airblue', qty: 1, unitPkr: 90000),
    InvoiceItem(
        title: 'Visa · Saudi Arabia · 3 adults',
        qty: 3,
        unitPkr: 37730,
        details: [
          ItemDetail('Travellers', '3'),
          ItemDetail('Traveller 1', 'Adeeba Shahzad'),
          ItemDetail('Traveller 2', 'Bilal Hussain'),
          ItemDetail('Traveller 3', 'Fatima Noor'),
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
    testOutputFile('recent_vendor_costing/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _pump(WidgetTester t, Widget child,
    {List<InvoiceDoc> invoices = const [_invoice], FinTxn? bill}) async {
  await t.runAsync(_loadFonts);
  t.view.physicalSize = const Size(1500, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWithValue(_fin),
      finTxnsProvider
          .overrideWith((ref) => Stream.value([bill ?? _bill, _jv])),
      partiesProvider
          .overrideWith((ref) => Stream.value(const [_vendor, _agent])),
      invoicesProvider.overrideWith((ref) => Stream.value(invoices)),
      finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  test('vendor narration clean: bill, invoice, passengers, Riyal + PKR',
      () {
    final lines = costStatementDetails(_bill, [_invoice]);
    final all = lines.join('\n');
    // Hand math: SAR 470 x 3 = SAR 1,410; 1,410 x 77 = PKR 108,570.
    expect(470 * 3, 1410);
    expect(1410 * 77, 108570);
    expect(all, contains('Vendor bill MF-INV-261219-112439-COST-8'));
    expect(all, contains('Against invoice MF-INV-261219-112439'));
    expect(all, contains('Adeeba Shahzad, Bilal Hussain, Fatima Noor'));
    expect(all,
        contains('SAR 470 per person × 3 persons = SAR 1,410 at 77 = PKR 108,570'));
    // The broken machinery is gone, and no selling price stands here.
    expect(all, isNot(contains('Cost of invoice')));
    expect(all, isNot(contains('Line 4')));
    expect(all, isNot(contains('kashif MTTL')));
    expect(all, isNot(contains('37,730')));
    // Statement details use the clean narration only, never doubled
    // with the raw description.
    final details =
        statementEntryDetails(_bill, [_invoice], fallback: 'Vendor Bill');
    expect(details, lines);
    expect(costPassengerNames(_bill, [_invoice]),
        'Adeeba Shahzad, Bilal Hussain, Fatima Noor');
    expect(
        statementInvoiceNo(_bill, {_invoice.number: _invoice}),
        'MF-INV-261219-112439');
    expect(linkedInvoiceOf(_bill, [_invoice])!.number,
        'MF-INV-261219-112439');
  });

  testWidgets('recent 10 row actions + vendor cost popup opens costing',
      (t) async {
    await _pump(
        t,
        const Padding(
            padding: EdgeInsets.all(24), child: RecentEntriesCard()));
    expect(find.text('Recent 10 entries'), findsOneWidget);
    // Vendor bill is newest: view, edit, costs, print, void on row.
    for (final action in ['view', 'edit', 'costs', 'print', 'void']) {
      expect(find.byKey(ValueKey('posting-recent-$action-0')),
          findsOneWidget,
          reason: action);
    }
    await _shot(t, '01-recent-10-actions.png');

    // View opens the voucher with the vendor cost first, not only
    // the selling side, and the costing door stands there.
    await t.tap(find.byKey(const ValueKey('posting-recent-view-0')));
    await t.pumpAndSettle();
    expect(find.text('VENDOR COST — TO PAY'), findsOneWidget);
    expect(find.textContaining('Adeeba Shahzad, Bilal Hussain'),
        findsWidgets);
    expect(find.byKey(const ValueKey('voucher-detail-costs')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('voucher-detail-edit')),
        findsOneWidget);
    expect(find.text('Print voucher'), findsOneWidget);
    expect(find.text('Void entry'), findsOneWidget);
    await _shot(t, '02-vendor-bill-cost-popup.png');

    // Costing popup itself opens from the vendor side.
    await t.tap(find.byKey(const ValueKey('voucher-detail-costs')));
    await t.pumpAndSettle();
    expect(find.text('Costs and vendors'), findsWidgets);
    expect(find.textContaining('Adeeba Shahzad'), findsWidgets);
    await _shot(t, '03-costing-from-vendor-side.png');
  });

  // The screens hold the newest 250 invoices and receipts. Of a bill whose
  // invoice is not among them staff read what was written on it: the
  // customer, the booking, the line with its traveller. What the vendor is
  // given stays clean (vendor_papers_words_test.dart).
  group('a bill whose invoice is not loaded: staff read its own words', () {
    final old = FinTxn.fromMap(_bill.id, {
      ..._bill.toMap(),
      'description': '${_bill.description} — Booking MF-BKG-1 — '
          'Customer Sample Agency',
      'createdAt': '2026-12-22T04:20:00.000Z',
    });
    const recent =
        Padding(padding: EdgeInsets.all(24), child: RecentEntriesCard());

    testWidgets('in Recent entries', (t) async {
      await _pump(t, recent, invoices: const [], bill: old);
      expect(find.textContaining(old.description), findsOneWidget);
    });

    testWidgets('in the window of the voucher', (t) async {
      await _pump(t, recent, invoices: const [], bill: old);
      await t.tap(find.byKey(const ValueKey('posting-recent-view-0')));
      await t.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('voucher-detail-dialog')),
              matching: find.text(old.description)),
          findsOneWidget);
      expect(find.text('VENDOR COST — TO PAY'), findsNothing);
    });

    testWidgets('in the window of a statement entry; the row itself is what '
        'the vendor gets', (t) async {
      await _pump(
          t,
          const SizedBox(
              height: 1000, child: StatementBody(fixedParty: _vendor)),
          invoices: const [],
          bill: old);
      expect(find.textContaining('Customer Sample Agency'), findsNothing);
      final open = find.byKey(ValueKey('statement-open-${old.refNo}'));
      await t.ensureVisible(open);
      await t.pumpAndSettle();
      await t.tap(open);
      await t.pumpAndSettle();
      final entry = find.byKey(const ValueKey('statement-entry-dialog'));
      expect(entry, findsOneWidget);
      expect(find.descendant(of: entry, matching: find.text(old.description)),
          findsOneWidget);
      expect(find.text('VENDOR COST — TO PAY'), findsNothing);
    });
  });
}
