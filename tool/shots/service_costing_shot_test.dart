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
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/cms_providers.dart';
import 'package:mavensfly/data/content/services_data.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/sample_data.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/costing_delete_dialog.dart';

/// Pictures of Service Costing for the owner (made-up data only). Run:
///   `OUT=dir flutter test --no-pub tool/shots/service_costing_shot_test.dart`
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

// ── Made-up data ────────────────────────────────────────────────────────

/// The CEO login. The address is made up: the screen only asks for the
/// CEO department.
const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'Owner',
    department: Department.superAdmin);

final _services = [
  for (final (i, h) in hotelRates.take(3).indexed)
    ServiceItem(id: 'h$i', categoryId: 'hotels', title: h.name),
  for (final (i, f) in flightRoutes.take(2).indexed)
    ServiceItem(id: 'f$i', categoryId: 'flights', title: '${f.from} › ${f.to}'),
  for (final (i, v) in visaRates.take(2).indexed)
    ServiceItem(id: 'v$i', categoryId: 'visas', title: v.country),
  const ServiceItem(id: 'own', categoryId: 'transport', title: 'Ziyarat tour'),
];

final _rates = [
  for (final (i, h) in hotelRates.take(3).indexed)
    RateOption(
        id: 'rh$i',
        serviceId: 'h$i',
        label: 'Per night',
        pricePkr: h.perNightPkr,
        detail: h.distance),
  // Islamabad › Jeddah was deleted everywhere (picture 5).
  for (final (i, f) in flightRoutes.take(1).indexed)
    RateOption(
        id: 'rf$i',
        serviceId: 'f$i',
        label: 'Return fare from',
        pricePkr: f.fromPkr,
        detail: f.tag ?? ''),
  for (final (i, v) in visaRates.take(2).indexed)
    RateOption(
        id: 'rv$i',
        serviceId: 'v$i',
        label: v.type,
        pricePkr: v.fromPkr,
        detail: 'Processing ${v.days}'),
  const RateOption(
      id: 'rown',
      serviceId: 'own',
      label: 'Full day',
      pricePkr: 15000,
      detail: 'Makkah',
      enabled: false),
];

const _costs = [
  ServiceCost(
      linkedType: 'package',
      linkedId: 'umrah-economy-15',
      label: 'Economy Umrah Package',
      costPkr: 248000),
  ServiceCost(
      linkedType: 'rate',
      linkedId: 'rh0',
      label: 'Per night',
      costPkr: 7800),
];

InvoiceDoc _inv(String n, String who, List<InvoiceItem> items, int day) =>
    InvoiceDoc(
        id: n,
        number: n,
        customerName: who,
        phone: '0300 0000000',
        dept: 'umrah',
        items: items,
        createdAt: DateTime(2026, 12, day));

final _invoices = [
  _inv('MF-INV-0412', 'Bilal Traders', const [
    InvoiceItem(title: 'Umrah visa', unitPkr: 30000, qty: 4),
    InvoiceItem(title: 'Hotel Makkah, 5 nights', unitPkr: 210000),
  ], 12),
  _inv('MF-INV-0415', 'Ayesha Khan', const [
    InvoiceItem(title: 'Air ticket Lahore › Jeddah', unitPkr: 118000),
  ], 14),
  _inv('MF-INV-0419', 'Hamza Iqbal', const [
    InvoiceItem(title: 'Transport Makkah › Madinah', unitPkr: 35000),
  ], 16),
];

final _txns = [
  FinTxn(
      id: 'MF-INV-0412-COST-1',
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 13),
      debitAccountId: 'cos_umrah',
      creditAccountId: 'ap',
      amountPkr: 100000,
      description: 'Cost of invoice MF-INV-0412 — Line 1: Umrah visa — V',
      refNo: 'MF-INV-0412-COST-1'),
];

final _bookings = [
  const ConfirmedBooking(
      number: 'MF-BKG-261215-0007',
      customerName: 'Sana Malik',
      components: [
        BookingComponent(id: 'c1', kind: 'hotel', costPkr: 0, sellPkr: 180000),
        BookingComponent(id: 'c2', kind: 'visa', costPkr: 0, sellPkr: 30000),
      ]),
  const ConfirmedBooking(
      number: 'MF-BKG-261216-0002',
      customerName: 'Omar Farooq',
      components: [
        BookingComponent(id: 'c1', kind: 'flight', costPkr: 0, sellPkr: 118000),
        BookingComponent(id: 'c2', kind: 'visa', costPkr: 25000, sellPkr: 30000),
      ]),
];

// noCost: unposted rows with no cost amount (what the tab shows);
// noVendor: no vendor chosen (the Posting Center badge).
const _summary = PostingSummary(
  all: PostingCount(total: 26, unposted: 14, noVendor: 9, noCost: 8),
  services: {
    'visa': PostingCount(total: 12, unposted: 7, noVendor: 5, noCost: 4),
    'ticket': PostingCount(total: 8, unposted: 4, noVendor: 3, noCost: 2),
    'hotel': PostingCount(total: 6, unposted: 3, noVendor: 1, noCost: 2),
  },
  labels: {'visa': 'Visa', 'ticket': 'Tickets', 'hotel': 'Hotel'},
);

Future<({int status, Map<String, dynamic> body})> _server(
    String method, String path, Map<String, dynamic>? body) async {
  if (path == '/admin/costing/removed') {
    return (
      status: 200,
      body: <String, dynamic>{
        'ok': true,
        'records': [
          {
            'id': 'rec-2',
            'kind': 'package',
            'docId': 'umrah-vip-7',
            'title': 'VIP Umrah Package',
            'mode': 'costing',
            'reason': 'Website sample package, nobody added it',
            'by': 'ceo@example.test',
            'at': '2026-12-19T09:12:00.000Z',
          },
          {
            'id': 'rec-1',
            'kind': 'rate',
            'docId': 'rf1',
            'title': 'Islamabad › Jeddah — Return fare from',
            'mode': 'everywhere',
            'reason': 'Old rate card',
            'by': 'ceo@example.test',
            'at': '2026-12-18T16:40:00.000Z',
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
      'mode': 'costing',
      'items': [
        for (final i in items)
          {
            'type': i['type'],
            'id': i['id'],
            'title': 'Economy Umrah Package',
            'found': true,
            'enabled': true,
            'category': 'umrah',
            'hasStandardCost': true,
            'bookings': 2,
            'enquiries': 3,
          },
      ],
    }
  );
}

// ── Camera ──────────────────────────────────────────────────────────────

final _frame = GlobalKey();

Future<void> _open(WidgetTester t, {double height = 1000}) async {
  final size = Size(1440, height);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      adminPackagesProvider
          .overrideWith((ref) => Stream.value(SampleData.packages)),
      rateOptionsProvider.overrideWith((ref) => Stream.value(_rates)),
      servicesProvider.overrideWith((ref) => Stream.value(_services)),
      serviceCostsProvider.overrideWith((ref) => Stream.value(_costs)),
      // VIP Umrah was taken off this list (picture 5).
      hiddenCostingRowsProvider.overrideWith(
          (ref) => Stream.value(const {'package_umrah-vip-7'})),
      invoicesProvider.overrideWith((ref) => Stream.value(_invoices)),
      finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
      confirmedBookingsProvider.overrideWith((ref) => Stream.value(_bookings)),
      bookingCostsProvider
          .overrideWith((ref) async => const <String, BookingCosts>{}),
      bookingCostsVisibleProvider.overrideWithValue(true),
      postingSummaryProvider.overrideWith((ref) async => _summary),
      costingCleanupProvider
          .overrideWithValue(const CostingCleanupApi(_server)),
    ],
    child: RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: rootMessengerKey,
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
            backgroundColor: cc.paper,
            body: ServiceCostingScreen(onOpenSection: (_) {})),
      ),
    ),
  ));
  await GoogleFonts.pendingFonts();
  await t.pumpAndSettle();
}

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

Future<void> _standardCosts(WidgetTester t) async {
  await t.tap(find.text('Standard costs'));
  await t.pumpAndSettle();
}

Future<void> _deleteEconomy(WidgetTester t) async {
  await _standardCosts(t);
  await t.tap(
      find.byKey(const ValueKey('costing-delete-package-umrah-economy-15')));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
  });

  testWidgets('1 standard costs, the CEO view', (t) async {
    await _open(t);
    await _standardCosts(t);
    expect(find.byKey(const ValueKey('costing-delete-seed')), findsOneWidget);
    await _shoot(t, 'costing-1-standard-costs');
  });

  testWidgets('2 the check before removing an Umrah package', (t) async {
    await _open(t);
    await _deleteEconomy(t);
    expect(find.text('Has a Google page'), findsOneWidget);
    await _shoot(t, 'costing-2-delete-preview');
  });

  testWidgets('3 delete everywhere, DELETE typed', (t) async {
    await _open(t);
    await _deleteEconomy(t);
    await t.tap(find.byKey(const ValueKey('costing-delete-everywhere')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('costing-delete-word')), 'DELETE');
    await t.enterText(find.byKey(const ValueKey('costing-delete-reason')),
        'Website sample package, nobody added it');
    await t.pumpAndSettle();
    await _shoot(t, 'costing-3-delete-everywhere');
  });

  testWidgets('4 missing costs, all three parts', (t) async {
    await _open(t, height: 1200);
    expect(find.byKey(const ValueKey('costing-missing-bookings')), findsOneWidget);
    await _shoot(t, 'costing-4-missing-costs');
  });

  testWidgets('5 removed rows', (t) async {
    await _open(t);
    await _standardCosts(t);
    await t.tap(find.byKey(const ValueKey('costing-removed')));
    await t.pumpAndSettle();
    expect(find.text('VIP Umrah Package'), findsOneWidget);
    await _shoot(t, 'costing-5-removed-rows');
  });
}
