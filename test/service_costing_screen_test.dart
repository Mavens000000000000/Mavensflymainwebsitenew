// Service Costing (owner ask, 19 Dec): the CEO alone may take rows off
// Standard costs or delete them everywhere, always after a dry run and
// with a copy kept; Missing costs lists every kind of missing cost.
// Made-up people and data only.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:mavensfly/data/models/travel_package.dart';
import 'package:mavensfly/data/sample_data.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_detail.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/costing_delete_dialog.dart';

// ── Made-up data ────────────────────────────────────────────────────────

TravelPackage _sample(String id) =>
    SampleData.packages.firstWhere((p) => p.id == id);

/// The Executive Umrah package, its price changed since the import.
final _changedExecutive = TravelPackage(
  id: 'umrah-executive-10',
  category: PackageCategory.umrah,
  title: _sample('umrah-executive-10').title,
  subtitle: 'Changed by the Umrah desk',
  pricePkr: 455000,
  nights: 10,
  inclusions: const ['Visa'],
);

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
  _changedExecutive,
  _sample('umrah-vip-7'), // taken off the list already
  _ownPackage,
];

final _hotelA = hotelRates[0];
final _hotelB = hotelRates[1];

final _services = [
  ServiceItem(id: 's-a', categoryId: 'hotels', title: _hotelA.name),
  ServiceItem(id: 's-b', categoryId: 'hotels', title: _hotelB.name),
  const ServiceItem(id: 's-own', categoryId: 'transport', title: 'Ziyarat tour'),
];

final _rates = [
  // As imported.
  RateOption(
      id: 'r1',
      serviceId: 's-a',
      label: 'Per night',
      pricePkr: _hotelA.perNightPkr,
      detail: _hotelA.distance),
  // Imported, its price changed since.
  RateOption(
      id: 'r2',
      serviceId: 's-b',
      label: 'Per night',
      pricePkr: _hotelB.perNightPkr + 500,
      detail: _hotelB.distance),
  // Made by staff, hidden on the website.
  const RateOption(
      id: 'r3',
      serviceId: 's-own',
      label: 'Full day',
      pricePkr: 15000,
      detail: 'Makkah',
      enabled: false),
];

const _ceoHidden = {'package_umrah-vip-7'};

InvoiceDoc _inv(String n, List<InvoiceItem> items) => InvoiceDoc(
    id: n,
    number: n,
    customerName: 'Bilal Traders',
    phone: '0300',
    dept: 'umrah',
    items: items,
    createdAt: DateTime(2026, 12, 10));

const _visa = InvoiceItem(title: 'Umrah visa', unitPkr: 30000);
const _hotel = InvoiceItem(title: 'Hotel Makkah', unitPkr: 50000);

final _invoices = [
  _inv('MF-INV-1', const [_visa, _hotel]), // hotel not costed
  _inv('MF-INV-2', const [_visa]), // costed
];

final _txns = [
  FinTxn(
      id: 'MF-INV-1-COST-1',
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 11),
      debitAccountId: 'cos_umrah',
      creditAccountId: 'ap',
      amountPkr: 25000,
      description: 'Cost of invoice MF-INV-1 — Line 1: Umrah visa — V',
      refNo: 'MF-INV-1-COST-1'),
  FinTxn(
      id: 'MF-INV-2-COST-1',
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 11),
      debitAccountId: 'cos_umrah',
      creditAccountId: 'ap',
      amountPkr: 25000,
      description: 'Cost of invoice MF-INV-2 — Line 1: Umrah visa — V',
      refNo: 'MF-INV-2-COST-1'),
];

final _bookings = [
  // Not invoiced, the hotel has no cost: listed.
  const ConfirmedBooking(
      number: 'MF-BKG-261210-0001',
      customerName: 'Hamza Iqbal',
      components: [
        BookingComponent(id: 'c1', kind: 'hotel', costPkr: 0, sellPkr: 90000),
        BookingComponent(id: 'c2', kind: 'visa', costPkr: 25000, sellPkr: 30000),
      ]),
  // Not invoiced, every cost entered: not listed.
  const ConfirmedBooking(
      number: 'MF-BKG-261210-0002',
      customerName: 'Sana Malik',
      components: [
        BookingComponent(id: 'c1', kind: 'visa', costPkr: 25000, sellPkr: 30000),
      ]),
  // Invoiced already: in the invoice list, not here.
  const ConfirmedBooking(
      number: 'MF-BKG-261210-0003',
      customerName: 'Omar Farooq',
      invoiceNumber: 'MF-INV-2',
      components: [
        BookingComponent(id: 'c1', kind: 'hotel', costPkr: 0, sellPkr: 50000),
      ]),
  // Its only service is cancelled: nothing to cost, not listed.
  const ConfirmedBooking(
      number: 'MF-BKG-261210-0004',
      customerName: 'Asma Tariq',
      components: [
        BookingComponent(
            id: 'c1',
            kind: 'hotel',
            status: ComponentStatus.cancelled,
            costPkr: 0,
            sellPkr: 40000),
      ]),
  // The cancelled service has no cost, the live one has: not listed.
  const ConfirmedBooking(
      number: 'MF-BKG-261210-0005',
      customerName: 'Fahad Ali',
      components: [
        BookingComponent(
            id: 'c1',
            kind: 'hotel',
            status: ComponentStatus.cancelled,
            costPkr: 0,
            sellPkr: 40000),
        BookingComponent(id: 'c2', kind: 'visa', costPkr: 25000, sellPkr: 30000),
      ]),
];

// noVendor (no vendor chosen) and noCost (no cost amount) differ on
// purpose: the tab shows the rows with no vendor cost, noCost.
const _summary = PostingSummary(
  all: PostingCount(total: 10, unposted: 8, noVendor: 5, noCost: 4),
  services: {
    'visa': PostingCount(total: 5, unposted: 4, noVendor: 3, noCost: 2),
    // Costs entered, vendors not chosen yet: no missing cost.
    'ticket': PostingCount(total: 3, unposted: 2, noVendor: 2, noCost: 0),
    // Vendors chosen, no cost entered ("Cost missing"): missing costs.
    'hotel': PostingCount(total: 2, unposted: 2, noVendor: 0, noCost: 2),
  },
  labels: {'visa': 'Visa', 'ticket': 'Tickets', 'hotel': 'Hotel'},
);

StaffMember _ceo() => StaffMember(
    // Read from the source at run time; never printed.
    email: kSuperAdminEmails.first,
    name: 'Owner',
    department: Department.superAdmin);

const _accounts = StaffMember(
  email: 'accounts.desk@example.test',
  name: 'Nida Akram',
  department: Department.accounts,
  perms: {'accounts.view': true, 'accounts.costing': true},
  permsConfigured: true,
);

// ── A made-up server ────────────────────────────────────────────────────

typedef _Call = ({String method, String path, Map<String, dynamic>? body});

class _Server {
  final calls = <_Call>[];
  int realStatus = 200;
  final records = <Map<String, dynamic>>[
    {
      'id': 'rec-1',
      'batchId': 'del_20261218',
      'kind': 'package',
      'docId': 'umrah-vip-7',
      'title': 'VIP Umrah Package',
      'mode': 'costing',
      'reason': 'Website sample nobody added',
      'by': 'owner@example.test',
      // 01:30 on 19 Dec in Lahore.
      'at': '2026-12-18T20:30:00.000Z',
    },
  ];

  static Map<String, dynamic> _where(String type, String id) => switch (id) {
        'umrah-economy-15' => {
            'type': type, 'id': id, 'title': 'Economy Umrah Package',
            'found': true, 'enabled': true, 'category': 'umrah',
            'hasStandardCost': true, 'bookings': 2, 'enquiries': 1,
          },
        _ => {
            'type': type, 'id': id, 'title': id, 'found': true,
            'enabled': true, 'category': type == 'package' ? 'umrah' : '',
            'hasStandardCost': false, 'bookings': 0, 'enquiries': 0,
          },
      };

  Future<({int status, Map<String, dynamic> body})> send(
      String method, String path, Map<String, dynamic>? body) async {
    calls.add((method: method, path: path, body: body));
    if (path == '/admin/costing/removed') {
      return (status: 200, body: {'ok': true, 'records': records});
    }
    if (path == '/admin/costing/restore') {
      records.removeWhere((r) => r['id'] == body!['recordId']);
      return (status: 200, body: <String, dynamic>{'ok': true});
    }
    final items = [for (final i in body!['items'] as List) i as Map];
    if (body['dryRun'] == true) {
      return (
        status: 200,
        body: <String, dynamic>{
          'ok': true,
          'dryRun': true,
          'mode': body['mode'],
          'items': [for (final i in items) _where('${i['type']}', '${i['id']}')],
        }
      );
    }
    if (realStatus != 200) {
      return (status: realStatus, body: <String, dynamic>{'error': 'boom'});
    }
    final everywhere = body['mode'] == 'everywhere';
    return (
      status: 200,
      body: <String, dynamic>{
        'ok': true,
        'batchId': 'del_1',
        'mode': body['mode'],
        'removed': everywhere ? 0 : items.length,
        'deleted': everywhere ? items.length : 0,
        'items': const [],
      }
    );
  }
}

// ── Pumping the screen ──────────────────────────────────────────────────

Future<_Server> _pump(WidgetTester t,
    {required StaffMember me,
    List<String>? opened,
    bool costsVisible = true,
    PostingSummary summary = _summary,
    _Server? server}) async {
  t.view.physicalSize = const Size(1400, 1700);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final s = server ?? _Server();
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      adminPackagesProvider.overrideWith((ref) => Stream.value(_packages)),
      rateOptionsProvider.overrideWith((ref) => Stream.value(_rates)),
      servicesProvider.overrideWith((ref) => Stream.value(_services)),
      serviceCostsProvider.overrideWith((ref) => Stream.value(const [
            ServiceCost(
                id: 'package_umrah-economy-15',
                linkedType: 'package',
                linkedId: 'umrah-economy-15',
                label: 'Economy Umrah Package',
                costPkr: 250000),
            // The marker the server leaves for a row taken off the list.
            ServiceCost(
                id: 'package_umrah-vip-7', linkedType: 'custom',
                linkedId: '', label: ''),
          ])),
      hiddenCostingRowsProvider
          .overrideWith((ref) => Stream.value(_ceoHidden)),
      invoicesProvider.overrideWith((ref) => Stream.value(_invoices)),
      finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
      confirmedBookingsProvider.overrideWith((ref) => Stream.value(_bookings)),
      bookingCostsProvider
          .overrideWith((ref) async => const <String, BookingCosts>{}),
      bookingCostsVisibleProvider.overrideWithValue(costsVisible),
      postingSummaryProvider.overrideWith((ref) async => summary),
      costingCleanupProvider.overrideWithValue(CostingCleanupApi(s.send)),
    ],
    child: MaterialApp(
      scaffoldMessengerKey: rootMessengerKey,
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
          body: ServiceCostingScreen(onOpenSection: opened?.add)),
    ),
  ));
  await t.pumpAndSettle();
  return s;
}

Future<void> _standardCosts(WidgetTester t) async {
  await t.tap(find.text('Standard costs'));
  await t.pumpAndSettle();
}

FilledButton _confirm(WidgetTester t) =>
    t.widget(find.byKey(const ValueKey('costing-delete-confirm')));

void main() {
  group('Standard costs', () {
    testWidgets(
        'the CEO sees delete, website-import and removed rows; a rate shows '
        'its service; a hidden row is gone', (t) async {
      await _pump(t, me: _ceo());
      await _standardCosts(t);
      expect(t.takeException(), isNull);
      expect(
          find.textContaining('Standard costs is a reference price list for '
              'website packages and rates. It does not post to the books.'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('costing-delete-package-umrah-economy-15')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('costing-delete-rate-r1')), findsOneWidget);
      expect(find.byKey(const ValueKey('costing-delete-seed')), findsOneWidget);
      expect(find.byKey(const ValueKey('costing-removed')), findsOneWidget);
      // A rate is named with its service, not "Per night" alone.
      expect(find.text('${_hotelA.name} — Per night'), findsOneWidget);
      expect(find.text('Per night'), findsNothing);
      // Hidden on the website, still on this list.
      expect(find.text('Hidden on website · Website rate · Makkah'),
          findsOneWidget);
      // Taken off the list by the CEO: gone, and the others stay.
      expect(find.byKey(const ValueKey('costing-row-package-umrah-vip-7')),
          findsNothing);
      expect(find.byKey(const ValueKey('costing-row-package-family-umrah-21')),
          findsOneWidget);
      // The margin is of the one costed row (285,000 less 250,000), not
      // the selling price of every row with no cost.
      expect(find.text('1/6 costed · margin Rs 35,000'), findsOneWidget);
    });

    testWidgets('an Accounts login sees none of the CEO controls', (t) async {
      await _pump(t, me: _accounts);
      await _standardCosts(t);
      expect(t.takeException(), isNull);
      expect(find.byKey(const ValueKey('costing-row-package-umrah-economy-15')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('costing-delete-package-umrah-economy-15')),
          findsNothing);
      expect(find.byKey(const ValueKey('costing-delete-seed')), findsNothing);
      expect(find.byKey(const ValueKey('costing-removed')), findsNothing);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
    });

    testWidgets(
        'one row: a dry run first; Delete everywhere needs DELETE typed; the '
        'real call carries the right body', (t) async {
      final s = await _pump(t, me: _ceo());
      await _standardCosts(t);
      await t.tap(
          find.byKey(const ValueKey('costing-delete-package-umrah-economy-15')));
      await t.pumpAndSettle();
      expect(s.calls, hasLength(1));
      expect(s.calls.single.method, 'POST');
      expect(s.calls.single.path, '/admin/costing/delete');
      expect(s.calls.single.body, {
        'items': [
          {'type': 'package', 'id': 'umrah-economy-15'},
        ],
        'mode': 'costing',
        'dryRun': true,
        'reason': '',
      });
      // Where it is used, from the dry run.
      for (final w in [
        'On the website',
        'In the invoice Umrah form',
        'Has a Google page',
        '2 website bookings name it',
        '1 enquiry names it',
      ]) {
        expect(find.text(w), findsOneWidget, reason: w);
      }
      // Remove from Service Costing is the default and needs no word.
      expect(_confirm(t).onPressed, isNotNull);
      expect(find.text('Remove from Service Costing'), findsWidgets);
      await t.tap(find.byKey(const ValueKey('costing-delete-everywhere')));
      await t.pumpAndSettle();
      expect(_confirm(t).onPressed, isNull);
      await t.enterText(find.byKey(const ValueKey('costing-delete-word')), 'delete');
      await t.pump();
      expect(_confirm(t).onPressed, isNull);
      await t.enterText(find.byKey(const ValueKey('costing-delete-word')), 'DELETE');
      await t.enterText(
          find.byKey(const ValueKey('costing-delete-reason')), 'Website sample');
      await t.pump();
      expect(_confirm(t).onPressed, isNotNull);
      expect(s.calls, hasLength(1), reason: 'nothing sent before the press');
      await t.tap(find.byKey(const ValueKey('costing-delete-confirm')));
      await t.pumpAndSettle();
      expect(s.calls, hasLength(2));
      expect(s.calls.last.body, {
        'items': [
          {'type': 'package', 'id': 'umrah-economy-15'},
        ],
        'mode': 'everywhere',
        'dryRun': false,
        'confirm': 'DELETE',
        'reason': 'Website sample',
      });
      expect(find.byType(CostingDeleteDialog), findsNothing);
      expect(find.text('Deleted 1. A copy of each is kept.'), findsOneWidget);
      await t.pump(const Duration(seconds: 4));
    });

    testWidgets(
        'website-import rows: changed rows are listed but not ticked; the '
        'default removes from Service Costing only', (t) async {
      final s = await _pump(t, me: _ceo());
      await _standardCosts(t);
      // Economy and Executive Umrah, and two imported hotel rates. VIP is
      // off the list already; the staff package is not the import's.
      expect(find.text('Remove website-import rows (4)'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('costing-delete-seed')));
      await t.pumpAndSettle();
      expect(
          [for (final i in s.calls.single.body!['items'] as List) (i as Map)['id']],
          ['umrah-economy-15', 'umrah-executive-10', 'r1', 'r2']);
      bool? ticked(String key) =>
          t.widget<Checkbox>(find.byKey(ValueKey('costing-delete-tick-$key'))).value;
      expect(ticked('package-umrah-economy-15'), isTrue);
      expect(ticked('package-umrah-executive-10'), isFalse);
      expect(ticked('rate-r1'), isTrue);
      expect(ticked('rate-r2'), isFalse);
      expect(find.textContaining('Changed since the import'), findsNWidgets(2));
      await t.tap(find.byKey(const ValueKey('costing-delete-confirm')));
      await t.pumpAndSettle();
      expect(s.calls.last.body, {
        'items': [
          {'type': 'package', 'id': 'umrah-economy-15'},
          {'type': 'rate', 'id': 'r1'},
        ],
        'mode': 'costing',
        'dryRun': false,
        'confirm': 'DELETE',
        'reason': '',
      });
      expect(find.text('Removed 2. A copy of each is kept.'), findsOneWidget);
      await t.pump(const Duration(seconds: 4));
    });

    testWidgets('a refused delete is said in plain words and the dialog stays',
        (t) async {
      final s = _Server()..realStatus = 403;
      await _pump(t, me: _ceo(), server: s);
      await _standardCosts(t);
      await t.tap(find.byKey(const ValueKey('costing-delete-rate-r1')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('costing-delete-confirm')));
      await t.pumpAndSettle();
      expect(find.byType(CostingDeleteDialog), findsOneWidget);
      expect(find.text('Only the CEO can do this. Nothing was changed.'),
          findsOneWidget);
    });

    testWidgets('Removed rows lists the server copies and puts one back',
        (t) async {
      final s = await _pump(t, me: _ceo());
      await _standardCosts(t);
      await t.tap(find.byKey(const ValueKey('costing-removed')));
      await t.pumpAndSettle();
      expect(s.calls.single.method, 'GET');
      expect(s.calls.single.path, '/admin/costing/removed');
      expect(find.text('VIP Umrah Package'), findsOneWidget);
      // The day in Lahore, not the UTC day.
      expect(find.textContaining('Removed from Service Costing · 2026-12-19'),
          findsOneWidget);
      await t.tap(find.byKey(const ValueKey('costing-restore-rec-1')));
      await t.pumpAndSettle();
      expect(s.calls[1].path, '/admin/costing/restore');
      expect(s.calls[1].body, {'recordId': 'rec-1'});
      expect(find.text('Nothing has been removed.'), findsOneWidget);
      expect(find.text('Put back: VIP Umrah Package.'), findsOneWidget);
      await t.pump(const Duration(seconds: 4));
    });
  });

  group('Missing costs', () {
    testWidgets(
        'invoices as before, then imported entries and bookings, each with '
        'its own count', (t) async {
      final opened = <String>[];
      await _pump(t, me: _ceo(), opened: opened);
      expect(t.takeException(), isNull);
      // The tab still counts invoices only.
      expect(find.text('Missing costs (1)'), findsOneWidget);
      expect(find.text('Invoices with a missing cost (1)'), findsOneWidget);
      expect(find.byKey(const ValueKey('uncosted-MF-INV-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('uncosted-MF-INV-2')), findsNothing);
      // Rows with no cost amount: a vendor chosen with no cost counts
      // (Hotel), a cost with no vendor does not (Tickets).
      expect(find.text('Imported entries with no vendor cost (4)'),
          findsOneWidget);
      expect(find.text('Visa: 2'), findsOneWidget);
      expect(find.text('Hotel: 2'), findsOneWidget);
      expect(find.textContaining('Tickets'), findsNothing);
      expect(find.text('Bookings not invoiced yet with a missing cost (1)'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('costing-booking-MF-BKG-261210-0001')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('costing-booking-MF-BKG-261210-0002')),
          findsNothing);
      expect(find.byKey(const ValueKey('costing-booking-MF-BKG-261210-0003')),
          findsNothing);
      // Every service cancelled, or the only no-cost one cancelled.
      expect(find.byKey(const ValueKey('costing-booking-MF-BKG-261210-0004')),
          findsNothing);
      expect(find.byKey(const ValueKey('costing-booking-MF-BKG-261210-0005')),
          findsNothing);
      expect(find.text('No cost: Hotel'), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('costing-open-posting')));
      await t.pumpAndSettle();
      expect(opened, ['Posting Center']);

      await t.tap(
          find.byKey(const ValueKey('costing-booking-MF-BKG-261210-0001')));
      await t.pumpAndSettle();
      expect(find.byType(BookingDetailDialog), findsOneWidget);
      expect(
          t.widget<BookingDetailDialog>(find.byType(BookingDetailDialog)).number,
          'MF-BKG-261210-0001');
    });

    testWidgets(
        'an older server that does not count rows with no cost: no number, '
        'a pointer to the Posting Center', (t) async {
      await _pump(t,
          me: _ceo(),
          opened: [],
          // As an older server answers: no noCost.
          summary: PostingSummary(
              all: PostingCount.fromJson(
                  {'total': 3, 'unposted': 3, 'noVendor': 3}),
              services: {
                'visa': PostingCount.fromJson(
                    {'total': 3, 'unposted': 3, 'noVendor': 3}),
              },
              labels: const {'visa': 'Visa'}));
      expect(find.text('Imported entries with no vendor cost'), findsOneWidget);
      expect(
          find.text('This count needs the latest server. Open the Posting '
              'Center to see these entries.'),
          findsOneWidget);
      expect(find.textContaining('Every imported entry'), findsNothing);
    });

    testWidgets('no booking list for a login that may not see booking costs',
        (t) async {
      await _pump(t, me: _accounts, costsVisible: false);
      expect(find.byKey(const ValueKey('costing-missing-bookings')), findsNothing);
      expect(find.byKey(const ValueKey('costing-missing-imported')), findsOneWidget);
      // No menu to open it from: no dead button.
      expect(find.byKey(const ValueKey('costing-open-posting')), findsNothing);
    });
  });

  testWidgets('phone width: both tabs and the dialog lay out', (t) async {
    final s = _Server();
    await _pump(t, me: _ceo(), opened: [], server: s);
    t.view.physicalSize = const Size(390, 1400);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await _standardCosts(t);
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const ValueKey('costing-delete-seed')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('costing-delete-everywhere')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  group('the calls', () {
    test('errors come back in plain words', () async {
      Future<String> fail(int status, [String error = '']) async {
        final api = CostingCleanupApi((m, p, b) async =>
            (status: status, body: <String, dynamic>{'error': error}));
        try {
          await api.delete(const [(type: 'rate', id: 'r1')],
              mode: 'costing', dryRun: false);
        } on CostingCleanupFailure catch (e) {
          return e.message;
        }
        return 'no error';
      }

      expect(await fail(401), 'Sign in again. Nothing was changed.');
      expect(await fail(403), 'Only the CEO can do this. Nothing was changed.');
      expect(await fail(404),
          'This needs the latest server. Ask for the API to be deployed.');
      expect(await fail(400, 'Type DELETE to confirm.'), 'Type DELETE to confirm.');
      final offline = CostingCleanupApi((m, p, b) => throw Exception('offline'));
      await expectLater(
          offline.removed(),
          throwsA(isA<CostingCleanupFailure>().having((e) => e.message,
              'message', 'Could not reach the server. Try again.')));
      final clash = CostingCleanupApi((m, p, b) async =>
          (status: 409, body: <String, dynamic>{'error': 'exists'}));
      await expectLater(
          clash.restore('rec-1'),
          throwsA(isA<CostingCleanupFailure>().having(
              (e) => e.message, 'message', startsWith('It was not put back'))));
    });

    test('the warnings follow the dry run', () {
      const rate = CostingPreview(
          type: 'rate', id: 'r1', found: true, enabled: true);
      expect(rate.warnings, ['On the website rate cards']);
      const hidden = CostingPreview(
          type: 'package', id: 'umrah-economy-15', found: true,
          enabled: false, category: 'umrah');
      // Hidden: not on the website, not in the invoice form; the Google
      // page exists for a sample package all the same.
      expect(hidden.warnings, ['Has a Google page']);
      const gone = CostingPreview(type: 'package', id: 'x');
      expect(gone.gone, isTrue);
      expect(gone.warnings, isEmpty);
      // A prerendered package page that is not a sample package.
      const dubai = CostingPreview(
          type: 'package', id: 'dubai-tour', found: true, enabled: true,
          category: 'tour');
      expect(dubai.warnings, ['On the website', 'Has a Google page']);
      // Stored with no category: the invoice Umrah form offers it.
      const legacy = CostingPreview(
          type: 'package', id: 'legacy-umrah', found: true, enabled: true);
      expect(legacy.warnings, ['On the website', 'In the invoice Umrah form']);
    });

    test('"In the invoice Umrah form" follows the form\'s own rule', () {
      // The form lists enabled packages whose TravelPackage category is
      // Umrah; the warning must agree for every stored category.
      for (final c in ['', 'umrah', 'tour', 'tours', 'hajj', 'Umrah']) {
        final form = TravelPackage.fromMap(
                'p', {'title': 'P', 'enabled': true, if (c.isNotEmpty) 'category': c})
            .category ==
            PackageCategory.umrah;
        final warned = CostingPreview(
                type: 'package', id: 'p', found: true, enabled: true,
                category: c)
            .inUmrahForm;
        expect(warned, form, reason: 'category "$c"');
      }
    });

    test('"Has a Google page" lists every package page routes.mjs prerenders',
        () {
      final src = File('tool/seo/routes.mjs').readAsStringSync();
      final start = src.indexOf('const packages = [');
      final end = src.indexOf('\n];', start);
      expect(start, greaterThan(-1), reason: 'routes.mjs format changed');
      expect(src.contains('for (const p of packages)'), isTrue,
          reason: 'routes.mjs no longer prerenders /package/<id> from '
              'its packages list');
      final ids = {
        for (final m in RegExp(r"^ {4}id: '([^']+)'", multiLine: true)
            .allMatches(src.substring(start, end)))
          m.group(1)!,
      };
      expect(ids, isNotEmpty, reason: 'parsed no package out of routes.mjs');
      expect(kGooglePagePackageIds, ids);
      // The website's sample packages all have one.
      for (final p in SampleData.packages) {
        expect(kGooglePagePackageIds, contains(p.id));
      }
    });

    test('the Posting Center count of rows with no cost is read, or null', () {
      expect(
          PostingCount.fromJson({'noVendor': 3, 'noCost': 2}).noCost, 2);
      expect(PostingCount.fromJson({'noVendor': 3}).noCost, isNull);
      expect(PostingCount.fromJson({'noVendor': 3}).noVendor, 3);
    });
  });
}
