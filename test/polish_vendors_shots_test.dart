// Console polish audit, area 4: Vendors, the vendor statement and
// ledger, CEO Service Costing with its dialogs, booking costing, the
// vendor bill trail, service rates, the catalogue and the procurement
// settings. Every screen and dialog is laid out at laptop and phone
// widths, must not overflow and must have a way out, and leaves a
// picture under build/test-output/polish/area4/. Run with
// POLISH_STAGE=before to record how things were. Made-up people and
// data only.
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
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/cms_providers.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/models/travel_package.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/data/sample_data.dart';
import 'package:mavensfly/data/service_catalogue.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/service_rates.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_link.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_costing.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/costing_delete_dialog.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/procurement_settings.dart';
import 'package:mavensfly/features/admin/service_catalogue.dart';
import 'package:mavensfly/features/admin/service_rate_management.dart';
import 'package:mavensfly/features/admin/service_rate_picker.dart';
import 'package:mavensfly/features/admin/uncosted_report.dart';
import 'package:mavensfly/features/admin/vendor_bill_trail.dart';
import 'package:mavensfly/features/admin/vendor_payment_dialog.dart';
import 'package:mavensfly/features/admin/vendor_pipeline_dialogs.dart';
import 'package:mavensfly/features/admin/vendor_spend_report.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

import 'support/test_output.dart';

// ── Which pictures these are ────────────────────────────────────────────

final _stage = Platform.environment['POLISH_STAGE'] ?? 'after';

/// Laptop and phone. 360 is added where a list or a dense dialog
/// could break only there.
const _laptopAndPhone = [1280.0, 390.0];
const _allWidths = [1280.0, 390.0, 360.0];

// ── Made-up people ──────────────────────────────────────────────────────

const _ceo = StaffMember(
    email: 'zz.owner@example.test',
    name: 'ZZ Owner',
    department: Department.superAdmin);

const _fin = FinanceUser(
    email: 'zz.owner@example.test',
    admin: true,
    role: 'financeManager',
    perms: {
      'view': true, 'post': true, 'export': true, 'edit': true,
      'parties': true, 'costing': true,
    });

// ── Made-up vendors, customers and books ────────────────────────────────

const _hotel = Party(
    id: 'v1',
    name: 'ZZ Makkah Towers Hotel',
    type: 'vendor',
    code: 'VN-0001',
    phone: '+92 300 0000000',
    address: 'Makkah',
    note: 'Quad and triple rooms, near the Haram',
    services: ['hotels']);
const _airline = Party(
    id: 'v2',
    name: 'ZZ Saudia Consolidator',
    type: 'vendor',
    code: 'VN-0002',
    services: ['ticketing']);
const _coach = Party(
    id: 'v3',
    name: 'ZZ Lahore Coaches',
    type: 'vendor',
    code: 'VN-0003',
    enabled: false);
const _customer = Party(
    id: 'c1', name: 'ZZ Ahmed Test', type: 'customer', code: 'CU-0001');
const _agent = Party(
    id: 'a1', name: 'ZZ Noor Travels', type: 'agent', code: 'AG-0001');

const _parties = [_hotel, _airline, _coach, _customer, _agent];

const _accounts = <FinAccount>[
  FinAccount(
      id: kAccountsReceivableId,
      name: 'Accounts Receivable',
      type: AccountType.asset),
  FinAccount(
      id: kAccountsPayableId,
      name: 'Accounts Payable',
      type: AccountType.liability),
  FinAccount(id: 'sales_hotels', name: 'Hotel Sales', type: AccountType.income),
  FinAccount(id: 'cost_hotels', name: 'Hotel Cost', type: AccountType.expense),
  FinAccount(id: 'cost_visas', name: 'Visa Cost', type: AccountType.expense),
  FinAccount(
      id: kCashId, name: 'Cash in Hand', type: AccountType.asset, isCash: true),
  FinAccount(
      id: 'bank_zz', name: 'ZZ Bank', type: AccountType.asset, isCash: true),
];

const _invNo = 'MF-INV-261219-0001';

/// A hotel bill in riyals (SAR 470 × 3 at 77), a payment against it,
/// and the sale it costs: the vendor's book is one line each way.
final _txns = <FinTxn>[
  FinTxn(
      id: 'b1',
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 19),
      debitAccountId: 'cost_hotels',
      creditAccountId: kAccountsPayableId,
      amountPkr: 108570,
      partyId: 'v1',
      dept: 'hotels',
      refNo: '$_invNo-COST-1',
      description: 'Cost of invoice $_invNo — Line 1: Hotel Makkah · '
          '3 nights quad — ZZ Makkah Towers Hotel',
      currency: 'SAR',
      fxRate: 77,
      amountFx: 1410,
      approved: true),
  FinTxn(
      id: 'p1',
      voucher: VoucherType.payment,
      date: DateTime(2026, 12, 20),
      debitAccountId: kAccountsPayableId,
      creditAccountId: 'bank_zz',
      amountPkr: 50000,
      partyId: 'v1',
      refNo: 'MF-PAY-261220-0001',
      description: 'Bank transfer · Ref: ZZ-0001',
      approved: true),
  FinTxn(
      id: 's1',
      voucher: VoucherType.sale,
      date: DateTime(2026, 12, 19),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_hotels',
      amountPkr: 150000,
      partyId: 'c1',
      dept: 'hotels',
      refNo: _invNo,
      description: 'Hotel and visa',
      approved: true),
];

final _inv1 = InvoiceDoc(
    id: 'i1',
    number: _invNo,
    customerName: 'ZZ Ahmed Test',
    phone: '+92 300 0000000',
    dept: 'hotels',
    items: const [
      InvoiceItem(title: 'Hotel Makkah · 3 nights quad', unitPkr: 100000),
      InvoiceItem(title: 'Umrah visa', unitPkr: 50000),
    ],
    createdAt: DateTime(2026, 12, 19));
final _inv2 = InvoiceDoc(
    id: 'i2',
    number: 'MF-INV-261218-0002',
    customerName: 'ZZ Noor Travels',
    phone: '',
    dept: 'ticketing',
    items: const [
      InvoiceItem(title: 'LHE-JED return · Saudia', qty: 2, unitPkr: 95000),
    ],
    createdAt: DateTime(2026, 12, 18));
final _invoices = [_inv1, _inv2];

// ── Standard costs ──────────────────────────────────────────────────────

TravelPackage _sample(String id) =>
    SampleData.packages.firstWhere((p) => p.id == id);

const _ownPackage = TravelPackage(
  id: 'family-umrah-21',
  category: PackageCategory.umrah,
  title: '21 Day Family Umrah',
  subtitle: 'Made by staff',
  pricePkr: 310000,
  nights: 21,
  inclusions: ['Visa'],
);

final _packages = [
  _sample('umrah-economy-15'),
  _sample('umrah-executive-10'),
  _ownPackage,
];

const _services = [
  ServiceItem(id: 's-a', categoryId: 'hotels', title: 'ZZ Makkah Towers Hotel'),
  ServiceItem(id: 's-own', categoryId: 'transport', title: 'Ziyarat tour'),
];

const _rates = [
  RateOption(
      id: 'r1',
      serviceId: 's-a',
      label: 'Per night',
      pricePkr: 450,
      detail: '300 m from the Haram'),
  RateOption(
      id: 'r3',
      serviceId: 's-own',
      label: 'Full day',
      pricePkr: 15000,
      detail: 'Makkah',
      enabled: false),
];

const _costs = [
  ServiceCost(
      id: 'package_umrah-economy-15',
      linkedType: 'package',
      linkedId: 'umrah-economy-15',
      label: 'Economy Umrah Package',
      items: [
        CostLine(
            description: 'Hotel Makkah, 15 nights quad',
            vendor: 'ZZ Makkah Towers Hotel',
            amountPkr: 150000),
        CostLine(description: 'Umrah visa', vendor: '', amountPkr: 25000),
      ],
      note: 'Low season'),
];

// ── Bookings ────────────────────────────────────────────────────────────

/// Not invoiced yet, its hotel has no cost: listed under Missing costs.
const _bookingOpen = ConfirmedBooking(
    number: 'MF-BKG-261210-0001',
    customerName: 'ZZ Ahmed Test',
    components: [
      BookingComponent(id: 'c1', kind: 'hotel', costPkr: 0, sellPkr: 90000, pax: 3),
      BookingComponent(
          id: 'c2',
          kind: 'visa',
          costPkr: 25000,
          sellPkr: 30000,
          supplierName: 'ZZ Visa Desk'),
    ]);

/// Invoiced on the hotel invoice: the panel reads the posted cost.
const _bookingInvoiced = ConfirmedBooking(
    number: 'MF-BKG-261219-0002',
    customerName: 'ZZ Ahmed Test',
    invoiceNumber: _invNo,
    components: [
      BookingComponent(
          id: 'inv1', kind: 'hotel', costPkr: 108570, sellPkr: 100000, pax: 3,
          supplierId: 'v1', supplierName: 'ZZ Makkah Towers Hotel'),
      BookingComponent(id: 'inv2', kind: 'visa', costPkr: 0, sellPkr: 50000),
    ],
    otherCosts: [
      CostLine(description: 'Courier', vendor: 'ZZ Courier', amountPkr: 1500),
    ]);

const _summary = PostingSummary(
  all: PostingCount(total: 10, unposted: 8, noVendor: 5, noCost: 4),
  services: {
    'visa': PostingCount(total: 5, unposted: 4, noVendor: 3, noCost: 2),
    'hotel': PostingCount(total: 2, unposted: 2, noVendor: 0, noCost: 2),
  },
  labels: {'visa': 'Visa', 'hotel': 'Hotel'},
);

// ── Made-up servers ─────────────────────────────────────────────────────

Future<({int status, Map<String, dynamic> body})> _cleanup(
    String method, String path, Map<String, dynamic>? body) async {
  if (path == '/admin/costing/removed') {
    return (
      status: 200,
      body: <String, dynamic>{
        'ok': true,
        'records': [
          {
            'id': 'rec-1',
            'batchId': 'del_20261218',
            'kind': 'package',
            'docId': 'umrah-vip-7',
            'title': 'VIP Umrah Package',
            'mode': 'costing',
            'reason': 'Website sample nobody added',
            'by': 'zz.owner@example.test',
            'at': '2026-12-18T20:30:00.000Z',
          },
        ],
      }
    );
  }
  final items = [for (final i in body!['items'] as List) i as Map];
  return (
    status: 200,
    body: <String, dynamic>{
      'ok': true,
      'dryRun': true,
      'mode': body['mode'],
      'items': [
        for (final i in items)
          {
            'type': i['type'], 'id': i['id'], 'title': i['id'],
            'found': true, 'enabled': true, 'category': 'umrah',
            'hasStandardCost': true, 'bookings': 2, 'enquiries': 1,
          },
      ],
    }
  );
}

class _CostsApi implements BookingCostsApi {
  @override
  Future<Map<String, BookingCosts>> all() async => const {};
  @override
  Future<List<VendorBill>> vendorBills(String vendorId) async => const [
        VendorBill({
          'id': 'T1', 'refNo': 'ZZ-MKH-77', 'date': '2026-12-10',
          'vendorName': 'ZZ Makkah Towers Hotel',
          'amountPkr': 100000, 'allocatedPkr': 60000, 'remainingPkr': 40000,
          'status': 'Partially allocated', 'posted': true,
          'description': 'Hotel Makkah · 3 nights quad · SAR 470 per person',
          'allocations': [
            {'booking': 'MF-BKG-261210-0009', 'amountPkr': 60000},
          ],
        }),
        VendorBill({
          'id': 'T2', 'refNo': 'ZZ-MKH-78', 'date': '2026-12-12',
          'vendorName': 'ZZ Makkah Towers Hotel',
          'amountPkr': 5000, 'remainingPkr': 0, 'allocatedPkr': 5000,
          'status': 'Fully allocated',
        }),
      ];
  @override
  Future<void> linkBill(String n, String c, String t, num a,
      {String reason = ''}) async {}
  @override
  Future<void> unlinkBill(String n, String c, String reason) async {}
  @override
  Future<List<VendorBill>> billTrail(
          {String vendorId = '', bool open = false}) async =>
      [
        for (final v in await vendorBills(vendorId))
          if (!open || v.remainingPkr > 0) v,
      ];
  @override
  Future<void> setComponentCost(String n, String c, num pkr,
      {({String currency, String amount, String rate})? fx,
      String vendorId = '',
      String vendorName = ''}) async {}
  @override
  Future<void> addOther(String n, CostLine l) async {}
  @override
  Future<void> removeOther(String n, CostLine l) async {}
}

class _RatesApi implements ServiceRatesApi {
  @override
  Future<RateSheet> sheet(String kind) async => RateSheet.fromMap({
        'canEdit': true,
        'today': '2026-12-22',
        'fields': [
          {'key': 'name', 'label': 'Hotel Name', 'type': 'text', 'required': true},
          {'key': 'city', 'label': 'City', 'type': 'text', 'required': true},
          {'key': 'roomType', 'label': 'Room Type', 'type': 'text'},
          {'key': 'basis', 'label': 'Rate Basis', 'type': 'text'},
          {'key': 'validTo', 'label': 'Valid To', 'type': 'day'},
          {'key': 'notes', 'label': 'Notes', 'type': 'text'},
          {'key': 'b2cAdult', 'label': 'B2C Rate', 'type': 'num', 'rate': true},
          {'key': 'b2bAdult', 'label': 'B2B Rate', 'type': 'num', 'rate': true},
          {'key': 'costAdult', 'label': 'Cost', 'type': 'num', 'rate': true},
        ],
        'rows': kind != 'hotel'
            ? const []
            : [
                {
                  'id': 'h1', 'name': 'ZZ Makkah Towers Hotel', 'city': 'Makkah',
                  'roomType': 'Quad', 'basis': 'Per room per night',
                  'b2cAdult': 450, 'b2bAdult': 380, 'costAdult': 330,
                  'currency': 'SAR', 'standing': 'Current',
                  'validTo': '2027-02-28',
                  'rateUpdatedAt': '2026-12-12T05:00:00.000Z',
                  'updatedByName': 'ZZ Owner',
                },
                {
                  'id': 'h2', 'name': 'ZZ Madinah Rose Hotel', 'city': 'Madinah',
                  'roomType': 'Triple', 'basis': 'Per person per night',
                  'b2cAdult': 220, 'b2bAdult': 190, 'costAdult': 160,
                  'currency': 'SAR', 'standing': 'Expired',
                  'validTo': '2026-11-30',
                },
              ],
        'imports': const [],
      });
  @override
  Future<void> save(String kind, Map<String, Object?> row) async {}
  @override
  Future<List<Map<String, dynamic>>> history(String kind, String id) async =>
      const [];
  @override
  Future<void> setState(String kind, String id, String op) async {}
  @override
  Future<Map<String, dynamic>> import(String kind,
          {required List<String> header,
          required List<List<String>> lines,
          required String mode,
          required bool dryRun,
          String fileName = '',
          String category = ''}) async =>
      const {};
}

CatalogueItem _item(String id, String category, String name,
        {List<RateLine> rates = const [],
        String state = 'current',
        String destination = ''}) =>
    CatalogueItem(
        id: id,
        state: state,
        postedBy: 'ZZ Rate Desk',
        publishedBy: 'ZZ Owner',
        sourceDept: 'operations',
        publishedAt: '2026-12-10T08:00:00Z',
        content: RateContent(
            category: category,
            name: name,
            destination: destination,
            description: 'A made-up service for the console pictures.',
            rates: rates,
            validFrom: '2026-12-01',
            validTo: '2027-02-28',
            inclusions: const ['Breakfast', 'Airport transfer'],
            exclusions: const ['Visa fee']));

class _CatalogueApi implements CatalogueApi {
  @override
  Future<Catalogue> load() async => Catalogue(
        today: '2026-12-22',
        can: const {'rates.view': true, 'rates.add': true},
        items: [
          _item('a', 'makkahHotels', 'ZZ Makkah Towers Hotel',
              destination: 'Makkah',
              rates: const [
                RateLine(label: 'Quad room', amount: 450, currency: 'SAR', unit: 'per night'),
                RateLine(label: 'Triple room', amount: 520, currency: 'SAR', unit: 'per night'),
              ]),
          _item('b', 'umrahVisa', 'ZZ Umrah Visa', state: 'expired'),
        ],
      );
  @override
  Future<String> save(RateContent content, {String id = ''}) async => id;
  @override
  Future<void> act(String id, String action, {String note = ''}) async {}
  @override
  Future<void> addFile(String id,
      {required String fileName, required String dataUri}) async {}
  @override
  Future<void> removeFile(String id, String fileId) async {}
  @override
  Future<({String dataUri, String name, String mime})> file(
          String id, String fileId) async =>
      (dataUri: '', name: '', mime: '');
  @override
  Future<List<RateVersion>> versions(String id) async => const [];
}

class _Writer implements InvoiceCostWriter {
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async {}
}


// ── Pumping, pictures and the judgement ─────────────────────────────────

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

void _size(WidgetTester t, double w) {
  t.view.physicalSize = Size(w, w >= 600 ? 800 : 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> _pump(WidgetTester t, double w, Widget body) async {
  _size(t, w);
  await t.runAsync(_loadFonts);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWithValue(_fin),
      finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
      partiesProvider.overrideWith((ref) => Stream.value(_parties)),
      finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
      invoicesProvider.overrideWith((ref) => Stream.value(_invoices)),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
      adminPackagesProvider.overrideWith((ref) => Stream.value(_packages)),
      rateOptionsProvider.overrideWith((ref) => Stream.value(_rates)),
      servicesProvider.overrideWith((ref) => Stream.value(_services)),
      serviceCostsProvider.overrideWith((ref) => Stream.value(_costs)),
      hiddenCostingRowsProvider
          .overrideWith((ref) => Stream.value(const <String>{})),
      confirmedBookingsProvider.overrideWith(
          (ref) => Stream.value(const [_bookingOpen, _bookingInvoiced])),
      bookingCostsProvider
          .overrideWith((ref) async => const <String, BookingCosts>{}),
      postingSummaryProvider.overrideWith((ref) async => _summary),
      costingCleanupProvider
          .overrideWithValue(const CostingCleanupApi(_cleanup)),
      bookingCostsApiProvider.overrideWithValue(_CostsApi()),
      vendorNamesProvider.overrideWith((ref) async => const <VendorName>[]),
      vendorCanAddProvider.overrideWith((ref) async => false),
      rateTableProvider
          .overrideWith((ref) => Stream.value(RateTable.fromMap(null))),
      invoiceCostWriterProvider.overrideWithValue(_Writer()),
      serviceRatesProvider.overrideWithValue(_RatesApi()),
      catalogueApiProvider.overrideWithValue(_CatalogueApi()),
    ],
    child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: rootMessengerKey,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: body),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

/// A page with one button that opens the dialog under test, so the
/// dialog gets the real inset and width a staff member's screen gives.
Future<void> _pumpDialog(WidgetTester t, double w,
    void Function(BuildContext context, WidgetRef ref) open) async {
  await _pump(
      t,
      w,
      Consumer(
          builder: (context, ref, _) => Center(
                child: FilledButton(
                    key: const ValueKey('open'),
                    onPressed: () => open(context, ref),
                    child: const Text('Open')),
              )));
  await t.tap(find.byKey(const ValueKey('open')));
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f, warnIfMissed: false);
  await t.pumpAndSettle();
}

Future<void> _shot(WidgetTester t, String screen, double w) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('polish/area4/$screen-$_stage-${w.toInt()}.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// The picture first, then the judgement: a BEFORE run writes down
/// what broke and goes on; the AFTER run must be clean.
Future<void> _check(WidgetTester t, String screen, double w) async {
  await _shot(t, screen, w);
  // POLISH_RAW=1 leaves the error with the framework, which then
  // prints the widget that threw: how an overflow is traced.
  if (Platform.environment['POLISH_RAW'] == '1') return;
  final e = t.takeException();
  if (_stage == 'before') {
    if (e != null) debugPrint('BEFORE $screen at ${w.toInt()}: $e');
    return;
  }
  expect(e, isNull, reason: '$screen at ${w.toInt()} px threw');
}

/// A dialog's way out: a Close or Cancel button, or a close icon.
void _expectWayOut() {
  final doors = find.text('Close').evaluate().length +
      find.text('Cancel').evaluate().length +
      find.text('Close statement').evaluate().length +
      find.byTooltip('Close').evaluate().length;
  expect(doors, greaterThan(0), reason: 'no Close or Cancel on screen');
}

void main() {
  group('Vendors', () {
    for (final w in _allWidths) {
      testWidgets('the vendor list at ${w.toInt()}', (t) async {
        await _pump(t, w, const FinPartiesScreen(type: 'vendor'));
        expect(find.byKey(const ValueKey('vendor-statement-v1')),
            findsOneWidget);
        expect(find.byKey(const ValueKey('vendor-v1-supplies-hotels')),
            findsOneWidget);
        expect(find.byKey(const ValueKey('parties-show-disabled')),
            findsOneWidget);
        // The name keeps a readable width on a phone: it used to be
        // drawn one letter per line beside the balance and the buttons.
        expect(t.getSize(find.text('ZZ Makkah Towers Hotel')).width,
            greaterThan(150));
        await _check(t, 'vendors', w);
      });
    }
    for (final w in _laptopAndPhone) {
      testWidgets('the New Vendor dialog at ${w.toInt()}', (t) async {
        await _pump(t, w, const FinPartiesScreen(type: 'vendor'));
        await _tap(t, find.text('New Vendor'));
        expect(find.text('Supplies'), findsOneWidget);
        _expectWayOut();
        await _check(t, 'vendor-dialog', w);
      });
      testWidgets('the vendor ledger popup at ${w.toInt()}', (t) async {
        await _pump(t, w, const FinPartiesScreen(type: 'vendor'));
        await _tap(t, find.text('ZZ Makkah Towers Hotel'));
        expect(find.textContaining('— Ledger'), findsOneWidget);
        _expectWayOut();
        await _check(t, 'vendor-ledger-popup', w);
      });
      testWidgets('the vendor statement and one entry at ${w.toInt()}',
          (t) async {
        await _pump(t, w, const FinPartiesScreen(type: 'vendor'));
        await _tap(t, find.byKey(const ValueKey('vendor-statement-v1')));
        expect(find.byKey(const ValueKey('statement-close')), findsOneWidget);
        expect(find.byKey(const ValueKey('statement-bill-trail')),
            findsOneWidget);
        await _check(t, 'statement-vendor', w);
        // Every entry opens from its row (AppTable.onOpen); the open
        // icon sits in the last column, off the screen on a phone.
        final row = find.text('Vendor Bill').first;
        await t.ensureVisible(row);
        await _tap(t, row);
        expect(find.byKey(const ValueKey('statement-entry-dialog')),
            findsOneWidget);
        _expectWayOut();
        await _check(t, 'statement-entry-vendor', w);
      });
    }
  });

  group('Service Costing', () {
    for (final w in _allWidths) {
      testWidgets('Missing costs at ${w.toInt()}', (t) async {
        await _pump(t, w, ServiceCostingScreen(onOpenSection: (_) {}));
        expect(find.byKey(const ValueKey('costing-missing-list')),
            findsOneWidget);
        expect(find.byKey(const ValueKey('uncosted-$_invNo')), findsOneWidget);
        await _check(t, 'service-costing-missing', w);
      });
      testWidgets('Standard costs at ${w.toInt()}', (t) async {
        await _pump(t, w, ServiceCostingScreen(onOpenSection: (_) {}));
        await _tap(t, find.text('Standard costs'));
        expect(
            find.byKey(const ValueKey('costing-row-package-umrah-economy-15')),
            findsOneWidget);
        // The name keeps its width beside the figures (it was
        // "Executive Umr…" at 390 and threw at 360), and the pencil
        // says what the row does.
        expect(t.getSize(find.text('Executive Umrah Package')).width,
            greaterThan(150));
        expect(find.byTooltip('Edit costing'), findsWidgets);
        await _check(t, 'service-costing-standard', w);
      });
    }
    for (final w in _allWidths) {
      testWidgets('the costing editor at ${w.toInt()}', (t) async {
        await _pump(t, w, ServiceCostingScreen(onOpenSection: (_) {}));
        await _tap(t, find.text('Standard costs'));
        await _tap(t,
            find.byKey(const ValueKey('costing-row-package-umrah-economy-15')));
        expect(find.text('Add line'), findsOneWidget);
        expect(find.text('Save costing'), findsOneWidget);
        // The name and the vendor field keep a readable width on a
        // phone: the margin sat beside the name and a 170px amount
        // beside the vendor, each squeezing the other to a few letters.
        expect(t.getSize(find.textContaining('Costing — ')).width,
            greaterThan(150));
        final vendor = find.byWidgetPredicate((x) =>
            x is TextField && x.decoration?.hintText == 'Supplier / vendor');
        expect(t.getSize(vendor.first).width, greaterThan(120));
        _expectWayOut();
        await _check(t, 'costing-edit-dialog', w);
      });
    }
    for (final w in _laptopAndPhone) {
      testWidgets('the remove dialog at ${w.toInt()}', (t) async {
        await _pump(t, w, ServiceCostingScreen(onOpenSection: (_) {}));
        await _tap(t, find.text('Standard costs'));
        await _tap(
            t,
            find.byKey(
                const ValueKey('costing-delete-package-umrah-economy-15')));
        expect(find.byKey(const ValueKey('costing-delete-cancel')),
            findsOneWidget);
        await _check(t, 'costing-delete-dialog', w);
      });
      testWidgets('Removed rows at ${w.toInt()}', (t) async {
        await _pump(t, w, ServiceCostingScreen(onOpenSection: (_) {}));
        await _tap(t, find.text('Standard costs'));
        await _tap(t, find.byKey(const ValueKey('costing-removed')));
        expect(find.byKey(const ValueKey('costing-restore-rec-1')),
            findsOneWidget);
        _expectWayOut();
        await _check(t, 'costing-removed-rows', w);
      });
      testWidgets('the costing report at ${w.toInt()}', (t) async {
        await _pump(t, w, ServiceCostingScreen(onOpenSection: (_) {}));
        await _tap(t, find.byKey(const ValueKey('costing-report-open')));
        expect(find.byKey(const ValueKey('costing-report-summary')),
            findsOneWidget);
        _expectWayOut();
        await _check(t, 'costing-report', w);
      });
      testWidgets('the uncosted report at ${w.toInt()}', (t) async {
        await _pumpDialog(t, w, (c, _) => showUncostedReport(c));
        expect(find.byKey(const ValueKey('uncosted-summary')), findsOneWidget);
        _expectWayOut();
        await _check(t, 'uncosted-report', w);
      });
    }
  });

  group('Booking costing', () {
    for (final w in _allWidths) {
      testWidgets('vendor and cost for a service at ${w.toInt()}', (t) async {
        await _pumpDialog(
            t,
            w,
            (c, _) => showBookingCostLink(
                c, _bookingInvoiced, _bookingInvoiced.components.first));
        expect(find.byKey(const ValueKey('cost-link-new-save')), findsOneWidget);
        _expectWayOut();
        await _check(t, 'booking-cost-link', w);
        // The service's vendor is set, so its bills are listed; one
        // picked shows the allocation row.
        final radio = find.byKey(const ValueKey('cost-link-bill-T1'));
        await t.ensureVisible(radio);
        await _tap(t, radio);
        expect(find.byKey(const ValueKey('cost-link-save')), findsOneWidget);
        await _check(t, 'booking-cost-link-picked', w);
      });
    }
    for (final w in _laptopAndPhone) {
      testWidgets('the vendor bill trail at ${w.toInt()}', (t) async {
        await _pumpDialog(t, w, (c, _) => showVendorBillTrail(c));
        expect(find.byKey(const ValueKey('bill-trail-T1')), findsOneWidget);
        _expectWayOut();
        await _check(t, 'vendor-bill-trail', w);
      });
      testWidgets('the booking costing panel at ${w.toInt()}', (t) async {
        await _pump(
            t,
            w,
            const SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: BookingCostingPanel(
                    booking: _bookingInvoiced, canManage: true)));
        expect(find.byKey(const ValueKey('booking-cost-status')),
            findsOneWidget);
        await _check(t, 'booking-costing-panel', w);
      });
    }
  });

  group('Rates and catalogue', () {
    for (final w in _laptopAndPhone) {
      testWidgets('Service Rate Management and Add rate at ${w.toInt()}',
          (t) async {
        await _pump(t, w, const ServiceRateManagementScreen());
        expect(find.byKey(const ValueKey('rate-add')), findsOneWidget);
        expect(find.text('ZZ Makkah Towers Hotel'), findsWidgets);
        await _check(t, 'service-rates', w);
        await _tap(t, find.byKey(const ValueKey('rate-add')));
        expect(find.byKey(const ValueKey('rate-save')), findsOneWidget);
        _expectWayOut();
        await _check(t, 'rate-edit-dialog', w);
      });
      testWidgets('the rate picker at ${w.toInt()}', (t) async {
        await _pumpDialog(
            t, w, (c, _) => showServiceRatePicker(c, kind: 'hotel', b2b: false));
        expect(find.byKey(const ValueKey('rate-pick-h1')), findsOneWidget);
        _expectWayOut();
        await _check(t, 'rate-picker', w);
      });
      testWidgets('the catalogue, a service and a comparison at ${w.toInt()}',
          (t) async {
        await _pump(t, w, const ServiceCatalogueSection(viewer: _ceo));
        expect(find.byKey(const ValueKey('catalogue-card-a')), findsOneWidget);
        await _check(t, 'service-catalogue', w);
        final card = find.byKey(const ValueKey('catalogue-card-a'));
        await t.ensureVisible(card);
        await _tap(t, card);
        expect(find.byKey(const ValueKey('catalogue-quote')), findsOneWidget);
        _expectWayOut();
        await _check(t, 'catalogue-detail', w);
        await _tap(t, find.byTooltip('Close'));
        await _tap(t, find.byType(Checkbox).at(0));
        await _tap(t, find.byType(Checkbox).at(1));
        // The Compare button is in the page header, which the page
        // scrolls away under the cards; bring it back into view.
        final compare = find.byKey(const ValueKey('catalogue-compare'));
        await t.dragUntilVisible(
            compare, find.byType(Scrollable).first, const Offset(0, 200));
        await t.pumpAndSettle();
        await _tap(t, compare);
        expect(find.text('Compare rates'), findsOneWidget);
        _expectWayOut();
        await _check(t, 'catalogue-compare', w);
      });
    }
  });

  group('Procurement settings', () {
    for (final w in _laptopAndPhone) {
      testWidgets('the hub and the glossary at ${w.toInt()}', (t) async {
        await _pumpDialog(
            t,
            w,
            (c, r) => showProcurementSettings(c, r,
                onMargins: () {}, onSheetCodes: () {}));
        expect(find.text('Procurement settings'), findsOneWidget);
        _expectWayOut();
        await _check(t, 'procurement-settings', w);
        await _tap(t, find.text('What the words mean'));
        await _check(t, 'procurement-glossary', w);
      });
      testWidgets('Services registry at ${w.toInt()}', (t) async {
        await _pumpDialog(t, w, (c, r) => showServiceRegistryDialog(c, r));
        expect(find.text('Services registry'), findsOneWidget);
        _expectWayOut();
        await _check(t, 'services-registry', w);
      });
      testWidgets('Vendor pipeline at ${w.toInt()}', (t) async {
        await _pumpDialog(t, w, (c, r) => showVendorPipelineDialog(c, r, null));
        expect(find.text('Vendor pipeline'), findsOneWidget);
        _expectWayOut();
        await _check(t, 'vendor-pipeline', w);
      });
      testWidgets('Notification pipelines at ${w.toInt()}', (t) async {
        await _pumpDialog(
            t, w, (c, r) => showNotificationPipelinesDialog(c, r));
        expect(find.text('Vendor notification pipelines'), findsOneWidget);
        _expectWayOut();
        await _check(t, 'notification-pipelines', w);
      });
    }
  });

  group('Vendor money dialogs', () {
    for (final w in _laptopAndPhone) {
      testWidgets('Vendor spend at ${w.toInt()}', (t) async {
        await _pumpDialog(t, w, (c, _) => showVendorSpend(c));
        _expectWayOut();
        await _check(t, 'vendor-spend', w);
      });
      testWidgets('Costs and vendors of an invoice at ${w.toInt()}',
          (t) async {
        await _pumpDialog(t, w, (c, _) => showInvoiceCosts(c, _inv1));
        _expectWayOut();
        // The intro sentence is read in full on a phone, not a
        // syllable a line beside "Enter all costs at once".
        expect(
            t.getSize(find.textContaining('Cost every service on this')).width,
            greaterThan(200));
        // So is each service line's title, which sat beside its Edit
        // and Remove buttons.
        expect(t.getSize(find.text('Hotel Makkah · 3 nights quad')).width,
            greaterThan(150));
        await _check(t, 'invoice-costs', w);
      });
      testWidgets('Pay a vendor at ${w.toInt()}', (t) async {
        await _pumpDialog(t, w, (c, _) => showVendorPayment(c));
        expect(find.text('Pay a vendor'), findsOneWidget);
        _expectWayOut();
        await _check(t, 'pay-vendor', w);
      });
    }
  });
}
