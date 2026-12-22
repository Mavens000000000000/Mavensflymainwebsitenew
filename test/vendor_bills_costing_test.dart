// Owner, 22 Dec: vendor bills sheet aligned with every fact in chips,
// a bill opens, Excel/PDF export; Service Costing has no Standard
// costs website-packages system, only missing costs + a vendor-wise
// costing report with filters; rates delete for real (not archive);
// a vendor shows only in its own service.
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
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/service_rates.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/service_rate_management.dart';
import 'package:mavensfly/features/admin/vendor_bill_trail.dart';

const _bills = [
  VendorBill({
    'id': 'b1',
    'refNo': 'MF-INV-1-COST-1',
    'vendorId': 'v1',
    'vendorName': 'Shah Sharaz DXB Visas',
    'invoiceNumber': 'MF-INV-1',
    'accountName': 'Gill Travel',
    'accountType': 'b2b',
    'sellingPkr': 135000,
    'serviceTitle': 'Dubai Visa',
    'passengers': 'Ali Raza, Sara Khan, Bilal Ahmed',
    'currency': 'SAR',
    'amountFx': 1350,
    'fxRate': 77,
    'amountPkr': 103950,
    'allocatedPkr': 103950,
    'remainingPkr': 0,
    'status': 'Fully allocated',
    'date': '2026-12-22',
    'description': 'Cost of invoice MF-INV-1 — Line 1: Dubai Visa',
    'allocations': [
      {'booking': 'invoice MF-INV-1', 'amountPkr': 103950}
    ],
  }),
  VendorBill({
    'id': 'b2',
    'refNo': 'MF-INV-2-COST-1',
    'vendorId': 'v2',
    'vendorName': 'Hotel Supplier',
    'invoiceNumber': 'MF-INV-2',
    'accountName': 'Walk-in Customer',
    'sellingPkr': 90000,
    'serviceTitle': 'Hotel Makkah',
    'passengers': 'Hamza Iqbal',
    'currency': 'PKR',
    'amountPkr': 70000,
    'allocatedPkr': 0,
    'remainingPkr': 70000,
    'status': 'Unallocated',
    'date': '2026-12-21',
    'allocations': [],
  }),
];

class _CostsApi implements BookingCostsApi {
  @override
  Future<List<VendorBill>> billTrail(
          {String vendorId = '', bool open = false}) async =>
      [
        for (final v in _bills)
          if (vendorId.isEmpty || v.vendorId == vendorId) v,
      ];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _RatesApi implements ServiceRatesApi {
  final calls = <String>[];
  @override
  Future<RateSheet> sheet(String kind) async => RateSheet.fromMap({
        'canEdit': true,
        'today': '2026-12-22',
        'rows': [
          {
            'id': 'r1',
            'name': 'Lahore to Dubai',
            'category': 'Ticketing',
            'b2cAdult': 95000,
            'currency': 'PKR',
            'standing': 'Current',
            'active': true,
          },
        ],
        'fields': [
          {'key': 'name', 'label': 'Service Name', 'type': 'text', 'required': true},
          {'key': 'category', 'label': 'Category', 'type': 'text', 'required': true},
          {'key': 'b2cAdult', 'label': 'B2C Rate', 'type': 'num', 'rate': true},
        ],
        'imports': [],
      });
  @override
  Future<void> setState(String kind, String id, String op) async =>
      calls.add('$kind $id $op');
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _fonts() async {
  Future<void> load(String f, String file) async {
    final l = FontLoader(f)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await l.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  final icons = File(
      '${Platform.environment['HOME']}/workspace/.flutter-sdk/flutter/'
      'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')
      ..addFont(icons.readAsBytes().then((b) => ByteData.view(b.buffer)));
    await l.load();
  }
}

Future<void> _shot(WidgetTester t, String name) async {
  await t.pump();
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('../screenshots').createSync(recursive: true);
    File('../screenshots/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Widget _app(Widget home, List<dynamic> overrides) => ProviderScope(
      overrides: overrides.cast(),
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: rootMessengerKey,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: Scaffold(body: home),
        ),
      ),
    );

void main() {
  test('a vendor shows only in its own service', () {
    final vendors = [
      (name: 'Shah Sharaz DXB Visas', services: ['visas']),
      (name: 'Ticket Supplier', services: ['ticketing']),
    ];
    expect(
        vendorsForService(vendors, 'visas', servicesOf: (v) => v.services)
            .map((v) => v.name),
        ['Shah Sharaz DXB Visas']);
    expect(
        vendorsForService(vendors, 'ticketing',
                servicesOf: (v) => v.services)
            .map((v) => v.name),
        ['Ticket Supplier']);
    // Dubai visa line on a ticketing invoice is a visa cost.
    expect(
        costChoicesForLine('Dubai Visa', fallback: 'ticketing').services,
        ['visas']);
  });

  test('Shah Sheraz: reversed pair nets, service is Visa not Air ticket',
      () {
    FinTxn bill(String ref, num pkr, num sar) => FinTxn(
          id: ref,
          voucher: VoucherType.bill,
          date: DateTime(2026, 12, 19),
          debitAccountId: cosAccountFor('visas'),
          creditAccountId: 'ap',
          amountPkr: pkr,
          dept: 'ticketing',
          refNo: ref,
          currency: 'SAR',
          amountFx: sar,
          fxRate: 77,
        );
    FinTxn rev(String ref, num pkr, num sar) => FinTxn(
          id: ref,
          voucher: VoucherType.journal,
          date: DateTime(2026, 12, 19),
          debitAccountId: 'ap',
          creditAccountId: cosAccountFor('visas'),
          amountPkr: pkr,
          dept: 'ticketing',
          refNo: ref,
          currency: 'SAR',
          amountFx: sar,
          fxRate: 77,
        );
    const inv = 'MF-INV-20261219-0001';
    final rows = [
      bill('$inv-COST-3', 71610, 930),
      bill('$inv-COST-10', 7315, 95),
      bill('$inv-COST-8', 71610, 930),
      bill('$inv-COST-9', 47740, 620),
      rev('$inv-COST-3-REV', 71610, 930),
      rev('$inv-COST-8-REV', 71610, 930),
    ];
    final refs = {
      for (final t in rows)
        if (t.refNo.endsWith('-REV')) t.refNo,
    };
    final standing = [
      for (final t in rows)
        if (!isReversedCostPair(t, refs)) t,
    ];
    expect(standing.map((t) => t.refNo),
        ['$inv-COST-10', '$inv-COST-9']);
    // Balance unchanged: SAR 620 + 95 = 715; PKR 47,740 + 7,315.
    expect(standing.fold<num>(0, (a, t) => a + t.amountFx), 715);
    expect(standing.fold<num>(0, (a, t) => a + t.amountPkr), 55055);
    for (final t in rows) {
      expect(statementServiceOf(t, 'Air ticket'), 'Visa');
    }
  });

  testWidgets('bills sheet: chips, search, open bill, export buttons',
      (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1366, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const VendorBillTrailDialog(), [
      bookingCostsApiProvider.overrideWithValue(_CostsApi()),
      finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
    ]));
    await t.pumpAndSettle();
    expect(find.textContaining('Shah Sharaz DXB Visas', findRichText: true), findsWidgets);
    expect(find.textContaining('Gill Travel', findRichText: true), findsWidgets);
    expect(find.textContaining('Ali Raza, Sara Khan, Bilal Ahmed', findRichText: true),
        findsWidgets);
    expect(find.textContaining('SAR 1,350', findRichText: true), findsWidgets);
    expect(find.byKey(const ValueKey('bill-trail-excel')), findsOneWidget);
    expect(find.byKey(const ValueKey('bill-trail-pdf')), findsOneWidget);
    await _shot(t, '01-vendor-bills-sheet.png');
    // Search narrows to the hotel bill only.
    await t.enterText(
        find.byKey(const ValueKey('bill-trail-search')), 'Hamza');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bill-trail-b1')), findsNothing);
    expect(find.byKey(const ValueKey('bill-trail-b2')), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('bill-trail-search')), '');
    await t.pumpAndSettle();
    // Not fully allocated keeps the same layout, only the open bill.
    await t.tap(find.text('Not fully allocated'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bill-trail-b1')), findsNothing);
    expect(find.byKey(const ValueKey('bill-trail-b2')), findsOneWidget);
    await t.tap(find.text('All bills'));
    await t.pumpAndSettle();
    // A bill opens its full detail.
    await t.tap(find.byKey(const ValueKey('bill-trail-view-b1')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bill-trail-detail')), findsOneWidget);
    expect(find.textContaining('Dubai Visa', findRichText: true), findsWidgets);
  });

  testWidgets('service costing: no standard costs, vendor-wise report',
      (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1366, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const me = StaffMember(
      email: 'accounts.desk@example.test',
      name: 'Nida Akram',
      department: Department.accounts,
      perms: {'accounts.view': true, 'accounts.costing': true},
      permsConfigured: true,
    );
    await t.pumpWidget(_app(const ServiceCostingScreen(), [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      invoicesProvider.overrideWith((ref) => Stream.value(const [])),
      finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
      confirmedBookingsProvider
          .overrideWith((ref) => Stream.value(const <ConfirmedBooking>[])),
      bookingCostsProvider
          .overrideWith((ref) async => const <String, BookingCosts>{}),
      bookingCostsVisibleProvider.overrideWithValue(true),
      postingSummaryProvider.overrideWith((ref) async => const PostingSummary(
          all: PostingCount(total: 0, noCost: 0), services: {}, labels: {})),
      bookingCostsApiProvider.overrideWithValue(_CostsApi()),
    ]));
    await t.pumpAndSettle();
    expect(find.text('Standard costs'), findsNothing);
    expect(find.textContaining('Missing costs'), findsWidgets);
    await t.tap(find.text('Costing report'));
    await t.pumpAndSettle();
    expect(find.text('Shah Sharaz DXB Visas'), findsOneWidget);
    expect(find.text('Hotel Supplier'), findsOneWidget);
    expect(find.byKey(const ValueKey('costing-report-excel')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('costing-report-pdf')), findsOneWidget);
    expect(find.byKey(const ValueKey('costing-report-vendor')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('costing-report-from')), findsOneWidget);
    await _shot(t, '02-service-costing-report.png');
    await t.tap(find.byKey(
        const ValueKey('costing-vendor-Shah Sharaz DXB Visas')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('costing-bill-b1')), findsOneWidget);
  });

  // The sale side of a bill (its Selling figure) lined up with the cost
  // is the profit: the CEO sees it, and whoever the CEO ticked
  // `accounts.profit` by name; an Accounts clerk with costing does not
  // (owner decision 2026-12-17; audit 28 F9). Nothing else of the sheet
  // or the report changes for the clerk.
  testWidgets('the Selling figure shows to the CEO, not to a costing clerk',
      (t) async {
    t.view.physicalSize = const Size(1366, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const ceo = StaffMember(
      email: 'ceo@example.test',
      name: 'CEO',
      department: Department.superAdmin,
      enabled: true,
      perms: {},
      permsConfigured: true,
    );
    const clerk = StaffMember(
      email: 'accounts.desk@example.test',
      name: 'Accounts Clerk',
      department: Department.accounts,
      enabled: true,
      perms: {'accounts.view': true, 'accounts.costing': true},
      permsConfigured: true,
    );
    List<dynamic> sheet(StaffMember me) => [
          staffSelfProvider.overrideWith((ref) => Stream.value(me)),
          bookingCostsApiProvider.overrideWithValue(_CostsApi()),
          finTxnsProvider
              .overrideWith((ref) => Stream.value(const <FinTxn>[])),
        ];
    await t.pumpWidget(_app(const VendorBillTrailDialog(), sheet(clerk)));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bill-trail-b1')), findsOneWidget);
    expect(find.textContaining('Selling', findRichText: true), findsNothing);
    expect(find.textContaining('135,000', findRichText: true), findsNothing);
    expect(find.textContaining('SAR 1,350', findRichText: true), findsWidgets);
    // A fresh tree each time: a ProviderScope does not swap a stream
    // override in place.
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(_app(const VendorBillTrailDialog(), sheet(ceo)));
    await t.pumpAndSettle();
    expect(find.textContaining('Selling', findRichText: true), findsWidgets);
    expect(find.textContaining('PKR 135,000', findRichText: true),
        findsWidgets);

    List<dynamic> report(StaffMember me) => [
          staffSelfProvider.overrideWith((ref) => Stream.value(me)),
          invoicesProvider.overrideWith((ref) => Stream.value(const [])),
          finTxnsProvider
              .overrideWith((ref) => Stream.value(const <FinTxn>[])),
          confirmedBookingsProvider.overrideWith(
              (ref) => Stream.value(const <ConfirmedBooking>[])),
          bookingCostsProvider
              .overrideWith((ref) async => const <String, BookingCosts>{}),
          bookingCostsVisibleProvider.overrideWithValue(true),
          postingSummaryProvider.overrideWith((ref) async =>
              const PostingSummary(
                  all: PostingCount(total: 0, noCost: 0),
                  services: {},
                  labels: {})),
          bookingCostsApiProvider.overrideWithValue(_CostsApi()),
        ];
    String summary() => t
            .widget<Text>(find.byKey(const ValueKey('costing-report-summary')))
            .data ??
        '';
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(_app(const ServiceCostingScreen(), report(clerk)));
    await t.pumpAndSettle();
    await t.tap(find.text('Costing report'));
    await t.pumpAndSettle();
    expect(summary(), contains('costing PKR 173,950'));
    expect(summary(), isNot(contains('selling')));
    expect(find.textContaining('selling PKR'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(_app(const ServiceCostingScreen(), report(ceo)));
    await t.pumpAndSettle();
    await t.tap(find.text('Costing report'));
    await t.pumpAndSettle();
    expect(summary(), contains('selling PKR 225,000'));
    expect(summary(), contains('costing PKR 173,950'));
  });

  testWidgets('rates: proper delete asks, then deletes (not archive)',
      (t) async {
    t.view.physicalSize = const Size(1366, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _RatesApi();
    await t.pumpWidget(_app(const ServiceRateManagementScreen(), [
      serviceRatesProvider.overrideWithValue(api),
    ]));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('rate-cat-ticketing')));
    await t.pumpAndSettle();
    expect(find.text('Lahore to Dubai'), findsWidgets);
    await t.tap(find.byKey(const ValueKey('rate-delete-r1')));
    await t.pumpAndSettle();
    expect(find.textContaining('not archive'), findsOneWidget);
    expect(api.calls, isEmpty);
    await t.tap(find.byKey(const ValueKey('rate-delete-confirm')));
    await t.pumpAndSettle();
    expect(api.calls, ['service r1 delete']);
  });
}
