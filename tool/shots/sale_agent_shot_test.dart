import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/data/quotation_link.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_dashboard_home.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/quotation/quotation_confirm.dart';
import 'package:mavensfly/features/admin/quotation/quotation_to_invoice.dart';
import 'package:mavensfly/features/admin/sales_performance.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

/// Pictures of the Sale agent change for the owner (owner, 19 Dec 2026).
/// Every person, agent and invoice here is made up. Run:
///   `OUT=dir flutter test --no-pub tool/shots/sale_agent_shot_test.dart`
final _out = Platform.environment['OUT'] ?? 'build/shots';

Future<void> _fonts() async {
  const weights = {
    'Regular': 400,
    'Medium': 500,
    'SemiBold': 600,
    'Bold': 700,
    'ExtraBold': 800,
  };
  for (final e in weights.entries) {
    final file = File('assets/google_fonts/Inter-${e.key}.ttf');
    final bytes = file.readAsBytesSync();
    for (final name in ['Inter_${e.value}', 'Inter', if (e.value == 400) 'Roboto']) {
      final l = FontLoader(name)..addFont(Future.value(ByteData.view(bytes.buffer)));
      await l.load();
    }
  }
  final icons = File(
      '/root/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  final l = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
  await l.load();
}

StaffMember _s(String e, String n, Department d,
        {Map<String, bool> perms = const {}}) =>
    StaffMember(
        email: e, name: n, department: d, perms: perms, permsConfigured: true);

const _sells = {
  'invoices.view': true,
  'invoices.create': true,
  'quotations.view': true,
  'quotations.manage': true,
  'leads.view': true,
  'bookings.view': true,
};
final _sana = _s('sana.sales@example.test', 'Sana Khalid', Department.sales,
    perms: _sells);
final _omar = _s('omar.tickets@example.test', 'Omar Farooq',
    Department.ticketing, perms: _sells);
final _zara = _s('zara.umrah@example.test', 'Zara Iqbal', Department.umrah,
    perms: _sells);
final _nida = _s('nida.accounts@example.test', 'Nida Akram',
    Department.accounts, perms: {
  'invoices.view': true,
  'invoices.create': true,
  'invoices.edit': true,
  'accounts.view': true,
  'accounts.reports': true,
});
final _hina = _s('hina.hr@example.test', 'Hina Malik', Department.hr);
final _usman =
    _s('usman.ops@example.test', 'Usman Tariq', Department.operations);
final _ceo = _s('ceo.office@example.test', 'Chief Executive',
    Department.superAdmin);
final _staff = [_sana, _omar, _zara, _nida, _hina, _usman, _ceo];

final _frame = GlobalKey();

Future<void> _shoot(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  final b = _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await b.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_out).createSync(recursive: true);
    File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _size(WidgetTester t, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
}

/// Invoices of this month: some typed by Accounts before the change.
List<InvoiceDoc> _invoices() {
  final now = DateTime.now();
  DateTime at(int hoursAgo) => now.subtract(Duration(hours: hoursAgo));
  InvoiceDoc inv(String n, String by, num unit, int h,
          {String? agent,
          String entered = '',
          String customer = 'Customer',
          String agentId = '',
          String agency = '',
          String category = 'Umrah package',
          num paid = 0}) =>
      InvoiceDoc(
        id: 'id-$n',
        number: n,
        customerName: customer,
        agencyName: agency,
        partyType: agentId.isEmpty ? 'b2c' : 'b2b',
        agentId: agentId,
        phone: '',
        dept: 'umrah',
        serviceCategory: category,
        items: [InvoiceItem(title: category, unitPkr: unit)],
        paidPkr: paid,
        status: paid >= unit ? 'paid' : (paid > 0 ? 'partial' : 'unpaid'),
        createdBy: by,
        createdAt: at(h),
        saleAgent: agent,
        enteredBy: entered,
      );
  return [
    inv('MF-INV-20261216-0101', _sana.email, 485000, 2,
        agent: _sana.email, entered: _nida.email,
        customer: 'Al Noor Travels', agency: 'Al Noor Travels',
        agentId: 'ag-1', paid: 300000),
    inv('MF-INV-20261215-0094', _sana.email, 220000, 5,
        agent: _sana.email, entered: _sana.email,
        customer: 'Bilal Ahmed', category: 'Air ticket', paid: 220000),
    inv('MF-INV-20261214-0088', _sana.email, 96000, 8,
        customer: 'Rafiq Hussain', category: 'Visa', paid: 50000),
    inv('MF-INV-20261213-0071', _omar.email, 310000, 9,
        agent: _omar.email, entered: _nida.email,
        customer: 'Hira Tours', agency: 'Hira Tours', agentId: 'ag-2',
        category: 'Air ticket', paid: 310000),
    inv('MF-INV-20261212-0064', _zara.email, 640000, 11,
        agent: _zara.email, entered: _zara.email,
        customer: 'Kausar Family', paid: 400000),
    // Typed by Accounts before the change and never assigned.
    inv('MF-INV-20261210-0052', _nida.email, 180000, 13,
        customer: 'Faisal Mehmood', category: 'Hotel', paid: 180000),
    inv('MF-INV-20261209-0047', _nida.email, 75000, 14,
        customer: 'Saima Bibi', category: 'Transport'),
    // The office's own sale, chosen on purpose.
    inv('MF-INV-20261208-0040', _nida.email, 40000, 15,
        agent: '', entered: _nida.email,
        customer: 'Walk-in customer', category: 'Visa', paid: 40000),
  ];
}

const _parties = [
  Party(id: 'ag-1', name: 'Al Noor Travels', type: 'agent',
      salesAgent: 'sana.sales@example.test'),
  Party(id: 'ag-2', name: 'Hira Tours', type: 'agent',
      salesAgent: 'omar.tickets@example.test'),
  Party(id: 'ag-3', name: 'Madina Link', type: 'agent',
      salesAgent: 'sana.sales@example.test'),
];

/// The quotation strip on a sale agent's dashboard, made up.
class _Quotes extends HttpQuotationLinkApi {
  const _Quotes();
  @override
  Future<({List<QuotationPerfRow> rows, bool everyone})> performance(
          {String from = '',
          String to = '',
          String by = '',
          String type = '',
          String client = ''}) async =>
      (
        rows: const [
          QuotationPerfRow(
              name: 'Sana Khalid',
              quotations: 14,
              sent: 12,
              confirmed: 6,
              invoiced: 3,
              invoicedPkr: 801000,
              collectedPkr: 570000),
        ],
        everyone: false,
      );
}

/// Opens the invoice editor as Accounts, with a customer and one line.
Future<void> _editor(WidgetTester t) async {
  await _size(t, const Size(1440, 1300));
  final container = ProviderContainer(overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(_nida)),
    staffListProvider.overrideWith((ref) => Stream.value(_staff)),
    partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
  ]);
  addTearDown(container.dispose);
  container.listen(staffSelfProvider, (_, _) {});
  container.listen(staffListProvider, (_, _) {});
  await t.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
          body: Builder(
            // The test's own opener: invisible in the pictures.
            builder: (context) => Opacity(
              opacity: 0,
              child: TextButton(
              onPressed: () => showInvoiceEditor(context, container,
                  prefillName: 'Rafiq Hussain',
                  prefillPhone: '0300 1234567',
                  prefillDept: 'umrah',
                  prefillItems: const [
                    InvoiceItem(title: 'Umrah package, 15 days', unitPkr: 285000),
                  ]),
              child: const Text('open'),
            ),
            ),
          ),
        ),
      ),
    ),
  ));
  await GoogleFonts.pendingFonts();
  await t.pump();
  await t.tap(find.text('open'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pumpAndSettle();
}

/// The Sales performance window as [me] sees it.
Future<void> _report(WidgetTester t, StaffMember me,
    {bool onlyMe = false}) async {
  await _size(t, const Size(1440, 1000));
  final now = DateTime.now();
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      staffListProvider.overrideWith((ref) => Stream.value(_staff)),
      invoicesProvider.overrideWith((ref) => Stream.value(_invoices())),
      partiesProvider.overrideWith((ref) => Stream.value(_parties)),
      // The same links, as the API gives them to a login that cannot
      // read the accounts (a sale agent's own view).
      perfAgentLinksProvider.overrideWith((ref) async => _parties),
      confirmedBookingsProvider
          .overrideWith((ref) => Stream.value(const <ConfirmedBooking>[])),
      // Accounts posted the cost of two sales.
      finTxnsProvider.overrideWith((ref) => Stream.value([
            FinTxn(
                id: 'c1', voucher: VoucherType.bill, date: now,
                amountPkr: 410000, debitAccountId: 'cos_umrah',
                creditAccountId: 'ap', refNo: 'MF-INV-20261216-0101-COST-1'),
            FinTxn(
                id: 'c2', voucher: VoucherType.bill, date: now,
                amountPkr: 281000, debitAccountId: 'cos_ticketing',
                creditAccountId: 'ap', refNo: 'MF-INV-20261213-0071-COST-1'),
          ])),
    ],
    child: RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
          body: Builder(
            builder: (context) => Opacity(
              opacity: 0,
              child: TextButton(
                onPressed: () =>
                    showSalesPerformance(context, onlyMe: onlyMe),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  ));
  await GoogleFonts.pendingFonts();
  await t.pump();
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
  });

  testWidgets('1 the Sale agent box in the invoice, as Accounts sees it',
      (t) async {
    await _editor(t);
    expect(find.text('Sale agent *'), findsOneWidget);
    await _shoot(t, 'sales-1-invoice-sale-agent');
  });

  testWidgets('1b the Sale agent box, opened by Accounts', (t) async {
    await _editor(t);
    // The box sits in Bill to, in view without scrolling: the menu
    // opens under the customer's name.
    final box = find.byKey(const ValueKey('invoice-sale-agent'));
    await t.tap(box, warnIfMissed: false);
    await t.pumpAndSettle();
    // Only the sale agents and the office's own sale are offered.
    for (final p in [_nida, _hina, _usman, _ceo]) {
      expect(find.text(p.name), findsNothing, reason: p.name);
    }
    expect(find.text('No sale agent (office sale)'), findsWidgets);
    await _shoot(t, 'sales-1b-invoice-sale-agent-open');
  });

  testWidgets('2 Save asks for the sale agent', (t) async {
    await _editor(t);
    await t.tap(find.byKey(const ValueKey('invoice-save')));
    await t.pumpAndSettle();
    expect(find.textContaining('Choose the sale agent: the invoice counts'),
        findsOneWidget);
    await _shoot(t, 'sales-2-save-asks');
  });

  testWidgets('3 a sale agent\'s own Sales performance', (t) async {
    await _report(t, _sana, onlyMe: true);
    expect(find.text('My sales performance'), findsOneWidget);
    expect(find.text('Omar Farooq'), findsNothing);
    expect(find.text('Sale agent not set'), findsNothing);
    expect(find.text('Rank'), findsNothing);
    // Her row, opened: her travel agents and invoices, the two the CEO
    // linked to her included.
    await t.tap(find.text('Sana Khalid').first);
    await t.pumpAndSettle();
    expect(find.text('Madina Link'), findsOneWidget);
    await _shoot(t, 'sales-3-my-performance');
  });

  testWidgets('4 the CEO\'s team view, with the invoices nobody is '
      'credited with', (t) async {
    await _report(t, _ceo);
    expect(find.text('Sale agent not set'), findsOneWidget);
    expect(find.text('Nida Akram'), findsNothing);
    await t.tap(find.text('Sale agent not set'));
    await t.pumpAndSettle();
    expect(find.text('Set sale agent'), findsWidgets);
    await _shoot(t, 'sales-4-team-view');
  });

  testWidgets('5 the sale agent\'s dashboard button', (t) async {
    await _size(t, const Size(1280, 1320));
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_sana)),
        staffListProvider.overrideWith((ref) => Stream.value(_staff)),
        quotationLinkApiProvider.overrideWithValue(const _Quotes()),
        confirmedBookingsProvider
            .overrideWith((ref) => Stream.value(<ConfirmedBooking>[])),
        leadsProvider.overrideWith((ref) => const AsyncValue.data(<Lead>[])),
        activityProvider
            .overrideWith((ref) => Stream.value(<ActivityEntry>[])),
        notificationsProvider.overrideWith(
            (ref, me) => Stream.value(<AppNotification>[])),
        deskMetricsProvider.overrideWith((ref) => const DeskMetrics(
              byStatus: {},
              total: 0,
              quotesReceived: 0,
              awaitingVendors: 0,
              available: 0,
              notAvailable: 0,
              responseRate: null,
              medianResponse: null,
              lowestQuotePkr: 0,
              highestQuotePkr: 0,
            )),
        finTxnsProvider.overrideWith((ref) => Stream.value(<FinTxn>[])),
        partiesProvider.overrideWith((ref) => Stream.value(<Party>[])),
        finAccountsProvider
            .overrideWith((ref) => Stream.value(<FinAccount>[])),
      ],
      child: RepaintBoundary(
        key: _frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(cc, AppTheme.console),
          home: const Scaffold(body: AdminDashboardHome()),
        ),
      ),
    ));
    await GoogleFonts.pendingFonts();
    await t.pumpAndSettle();
    final button =
        find.byKey(const ValueKey('dashboard-my-sales-performance'));
    expect(button, findsOneWidget);
    // The greeting, the month's quotations and the button in one view.
    expect(t.getRect(button).bottom, lessThan(1320));
    await _shoot(t, 'sales-5-dashboard-button');
  });

  testWidgets('6 Accounts confirms a quotation: the box starts on the linked '
      'sale agent', (t) async {
    await _size(t, const Size(900, 900));
    const prefill = QuotationInvoicePrefill(
      partyType: 'b2b',
      customerName: 'Al Noor Travels',
      agencyName: 'Al Noor Travels',
      agentId: 'ag-1',
      phone: '0300 1234567',
      email: '',
      dept: 'visas',
      serviceCategory: 'Umrah Visa',
      items: [
        InvoiceItem(title: 'Umrah visa, Ali Raza', unitPkr: 45000),
        InvoiceItem(title: 'Umrah visa, Sara Ali', unitPkr: 45000),
      ],
      discountPkr: 0,
      notes: 'Quotation MFLY-UVS-2026-0042',
      subtotalPkr: 90000,
      totalPkr: 90000,
      quotationNetPkr: 90000,
    );
    await t.pumpWidget(RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
          body: Center(
            child: ConfirmQuotationDialog(
              number: 'MFLY-UVS-2026-0042',
              prefill: prefill,
              confirm: (n, p, {saleAgent}) async =>
                  throw UnimplementedError(),
              suggest: (n, p) async =>
                  (saleAgent: _sana.email, from: 'link'),
              me: _nida,
              staff: _staff,
            ),
          ),
        ),
      ),
    ));
    await GoogleFonts.pendingFonts();
    await t.pumpAndSettle();
    expect(find.text('Sana Khalid'), findsOneWidget);
    expect(find.textContaining('the sale agent the CEO linked'), findsOneWidget);
    await _shoot(t, 'sales-6-quotation-confirm');
  });
}
