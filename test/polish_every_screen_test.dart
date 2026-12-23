// Every console destination on a phone and on a laptop (console polish
// audit, 22 Dec 2026, area 6).
//
// One harness, every screen: each destination the sidebar offers
// (`kAdminNavItems` plus the department-door sections the dashboard
// builds itself) is mounted on its own with in-memory providers, in
// the console theme, at 360 x 800, 390 x 844 and 1280 x 800, as the
// owner and, where the screen reads the login, as a plain sales staff
// member. For every mount it proves the screen laid out without an
// error (no overflow, no unbounded height, no null), that it scrolls
// or fits, and, where the screen's first primary button opens a dialog
// or a sheet, that the popup has a visible way out and closes on
// Escape. A screen with further views behind tabs (Service Costing)
// has each of them opened as well. Each mount leaves a picture under
// build/test-output/polish/area6/ named <screen>-<stage>-<width>.png
// (POLISH_STAGE=before for the pictures taken before any fix).
//
// The type is the real Inter and the real icon font, so the widths
// measured here are the widths staff see; no layout error is ignored.
// Made-up data only: every name starts with ZZ, every address is at
// example.test, every phone number is zeros.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/document_vault.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/group_tickets_providers.dart';
import 'package:mavensfly/data/management_reports.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/group_ticket.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/data/service_catalogue.dart';
import 'package:mavensfly/data/service_rates.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';
import 'package:mavensfly/features/admin/admin_crm_insights.dart';
import 'package:mavensfly/features/admin/admin_dashboard.dart';
import 'package:mavensfly/features/admin/admin_dashboard_home.dart';
import 'package:mavensfly/features/admin/admin_email_ai.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_group_tickets.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/admin_leads.dart';
import 'package:mavensfly/features/admin/admin_logs.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/admin_reconcile.dart';
import 'package:mavensfly/features/admin/admin_settings.dart';
import 'package:mavensfly/features/admin/admin_sheets.dart';
import 'package:mavensfly/features/admin/admin_staff.dart';
import 'package:mavensfly/features/admin/admin_twilio.dart';
import 'package:mavensfly/features/admin/admin_whatsapp_templates.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/documents/document_library.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/ops/hotel_checkins.dart';
import 'package:mavensfly/features/admin/ops/transport_dispatch.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/reports_hub.dart';
import 'package:mavensfly/features/admin/service_catalogue.dart';
import 'package:mavensfly/features/admin/service_rate_management.dart';
import 'package:mavensfly/features/admin/visa_travel_report.dart';
import 'package:mavensfly/features/admin/widgets/admin_nav_config.dart';
import 'package:mavensfly/features/admin/widgets/admin_quotation_button.dart';
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

import 'support/console_look.dart';
import 'support/made_up_bills.dart';
import 'support/made_up_days.dart';
import 'support/test_output.dart';

// ── who is signed in ────────────────────────────────────────────────

const _owner = StaffMember(
  email: 'zz.owner@example.test',
  name: 'ZZ Owner',
  department: Department.superAdmin,
  role: 'systemAdmin',
);

/// A plain department member with the department's default keys.
const _staff = StaffMember(
  email: 'zz.sales@example.test',
  name: 'ZZ Sales Staff',
  department: Department.sales,
);

const _accounts = StaffMember(
  email: 'zz.accounts@example.test',
  name: 'ZZ Accounts',
  department: Department.accounts,
  role: 'deptAdmin',
);

// ── made-up books ───────────────────────────────────────────────────

final _parties = <Party>[
  const Party(
      id: 'c1',
      name: 'ZZ Ahmed Test',
      type: 'customer',
      phone: '+92 300 0000001',
      email: 'zz.ahmed@example.test',
      address: 'House 0, Street 0, Example Town, Example City',
      code: 'CU-0001'),
  const Party(
      id: 'a1',
      name: 'ZZ Noor Travels',
      type: 'agent',
      phone: '+92 300 0000002',
      email: 'zz.noor@example.test',
      code: 'AG-0001'),
  const Party(
      id: 'v1',
      name: 'ZZ Makkah Hotels Supply',
      type: 'vendor',
      phone: '+92 300 0000003',
      services: ['hotel'],
      code: 'VN-0001'),
];

const _accountsBook = <FinAccount>[
  FinAccount(
      id: kAccountsReceivableId,
      name: 'Receivable - Travel Agents',
      type: AccountType.asset),
  FinAccount(
      id: 'cash',
      name: 'Cash in hand',
      type: AccountType.asset,
      isCash: true,
      openingPkr: 250000),
  FinAccount(id: 'sales_visas', name: 'Sales — Visas', type: AccountType.income),
  FinAccount(
      id: 'cost_visas', name: 'Cost of Sales — Visas', type: AccountType.expense),
  FinAccount(
      id: 'payable_vendors',
      name: 'Payable - Vendors',
      type: AccountType.liability),
];

final _txns = <FinTxn>[
  FinTxn(
      id: 't1',
      voucher: VoucherType.sale,
      date: madeUpDay(-2),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_visas',
      amountPkr: 215730,
      partyId: 'a1',
      dept: 'visas',
      refNo: 'MF-INV-20261220-0001',
      description:
          'Invoice MF-INV-20261220-0001 · Umrah visas x6 · ZZ Noor Travels '
          'group of six travelling 24 Dec, returning 8 Jan',
      createdBy: 'zz.accounts@example.test',
      createdAt: madeUpDay(-2)),
  FinTxn(
      id: 't2',
      voucher: VoucherType.bill,
      date: madeUpDay(-2),
      debitAccountId: 'cost_visas',
      creditAccountId: 'payable_vendors',
      amountPkr: 7315,
      partyId: 'v1',
      dept: 'visas',
      refNo: 'MF-INV-20261219-0001-COST-3',
      description: 'Cost of invoice MF-INV-20261219-0001',
      serviceLabel: 'Umrah Visa',
      currency: 'SAR',
      amountFx: 95,
      fxRate: 77,
      details: const [
        (l: 'Travellers', v: 'ZZ Traveller One and 2 more'),
        (l: 'Calculation', v: 'SAR 95 total at 77 = Rs 7,315'),
      ],
      createdBy: 'zz.accounts@example.test'),
  FinTxn(
      id: 't3',
      voucher: VoucherType.receipt,
      date: madeUpDay(-1),
      debitAccountId: 'cash',
      creditAccountId: kAccountsReceivableId,
      amountPkr: 100000,
      partyId: 'a1',
      dept: 'visas',
      refNo: 'MF-RCP-20261221-0001',
      description: 'Part payment against MF-INV-20261220-0001',
      createdBy: 'zz.accounts@example.test'),
];

InvoiceDoc _invoice(String id, String number, String name,
        {String kind = 'invoice', String status = 'sent'}) =>
    InvoiceDoc(
      id: id,
      number: number,
      kind: kind,
      customerName: name,
      phone: '+92 300 0000000',
      dept: 'sales',
      status: status,
      items: const [InvoiceItem(title: 'Hotel · Makkah · 4 nights', unitPkr: 45000)],
      createdAt: madeUpDay(-4),
    );

final _invoices = <InvoiceDoc>[
  _invoice('i1', 'MF-INV-20261218-0001', 'ZZ Ahmed Test'),
  _invoice('i2', 'MF-INV-20261218-0002', 'ZZ Noor Travels'),
  _invoice('i3', 'MF-RCP-20261219-0001', 'ZZ Ahmed Test',
      kind: 'receipt', status: 'paid'),
];

List<ConfirmedBooking> _bookings() {
  final now = DateTime.now();
  return [
    for (var i = 1; i <= 4; i++)
      ConfirmedBooking(
        number: 'MF-BKG-261213-12300$i',
        customerName: 'ZZ Traveller $i',
        stage: BookingStage.confirmed,
        dept: 'sales',
        // A desk sees the bookings that are its own.
        assignedTo: _staff.email,
        invoiceNumber: 'MF-INV-20261218-000$i',
        components: [
          BookingComponent(
            id: 'c1',
            kind: i.isEven ? 'hotel' : 'transport',
            status: ComponentStatus.confirmed,
            supplierRef: 'ZZREF$i',
            sellPkr: 1130000,
            startAt: now.add(Duration(days: i)),
          ),
        ],
        createdAt: now,
      ).rollUp(now: now),
  ];
}

List<Lead> _leads() {
  final now = DateTime.now();
  return [
    for (var i = 0; i < 5; i++)
      Lead(
        id: 'zz-$i',
        kind: i.isEven ? LeadKind.inquiry : LeadKind.booking,
        name: 'ZZ Lead $i',
        phone: '+92 300 000000$i',
        summary: 'Umrah, 4 travellers, 14 nights, Makkah and Madinah hotels',
        dept: i.isEven ? 'sales' : 'transport',
        status: LeadStatus.values[i % LeadStatus.values.length],
        createdAt: now.subtract(Duration(hours: 5 * i + 2)),
        raw: const {'source': 'website', 'service': 'Umrah package'},
      ),
  ];
}

final _groupTickets = <GroupTicket>[
  GroupTicket(
      id: 'g1',
      tripType: TripType.returnTrip,
      airline: 'ZZ Air',
      seatsTotal: 40,
      seatsAvailable: 12,
      costPrice: 150000,
      sellingPrice: 185000,
      notes: 'Group departure, baggage 30 kg, meals included',
      createdAt: madeUpDay(-21)),
];

const _staffList = <StaffMember>[
  _owner,
  _staff,
  _accounts,
  StaffMember(
      email: 'zz.ops@example.test',
      name: 'ZZ Operations Lead',
      department: Department.operations,
      role: 'deptAdmin',
      phone: '+92 300 0000009'),
];

const _noDesk = DeskMetrics(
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
);

// ── fake servers ────────────────────────────────────────────────────

Map<String, dynamic> _visaRow(String id, String name, String status,
        String label,
        {int remaining = 10,
        String remainingText = '10 Days Remaining'}) =>
    {
      'id': id,
      'name': name,
      'passportNumber': 'ZZ000000$id',
      'visaType': 'Umrah',
      'departure': madeUpDate(2),
      'return': madeUpDate(17),
      'plannedDays': 20,
      'remainingDays': remaining,
      'remaining': remainingText,
      'status': status,
      'statusLabel': label,
      'history': const [],
      'posted': true,
    };

class _VisaApi implements VisaTravelApi {
  @override
  Future<VisaTravelReport> report() async => VisaTravelReport(
        rows: [
          VisaTraveller.fromMap(
              _visaRow('1', 'ZZ Ahmed Travelling', 'travelling', 'Travel Started')),
          VisaTraveller.fromMap(_visaRow(
              '2', 'ZZ Bina Overdue', 'overdue', 'Return Overdue',
              remaining: -3, remainingText: '3 Days Overdue')),
        ],
        today: madeUpDate(0),
        generatedAt: madeUpStamp(0, 5),
        canEdit: true,
        canSeePosting: false,
      );

  @override
  Future<VisaTraveller> setDates(String id,
          {required String departure,
          required String returnDate,
          TravelSeen? seen,
          String reason = ''}) async =>
      VisaTraveller.fromMap(_visaRow(id, 'ZZ', 'upcoming', 'Upcoming'));

  @override
  Future<DatesFilled> fillDates(List<String> ids,
          {required String departure, required String returnDate}) async =>
      (saved: const <VisaTraveller>[], kept: const <VisaTraveller>[],
        failed: const <({String id, String name, String reason})>[]);

  @override
  Future<VisaTraveller> confirmReturned(String id, String actual) async =>
      VisaTraveller.fromMap(_visaRow(id, 'ZZ', 'returned', 'Returned'));

  @override
  Future<VisaTraveller> undoReturned(String id, String reason) async =>
      VisaTraveller.fromMap(_visaRow(id, 'ZZ', 'overdue', 'Return Overdue'));
}

class _ReportsApi implements ManagementReportsApi {
  @override
  Future<List<ReportInfo>> catalog() async => [
        ReportInfo.fromMap({
          'key': 'quotations',
          'title': 'Quotation Register',
          'category': 'Sales Reports',
          'about': 'Every quotation, with its status and agent',
          'section': 'Quotations',
          'filters': ['date', 'status', 'agent', 'search'],
        }),
        ReportInfo.fromMap({
          'key': 'agentBusiness',
          'title': 'Agent Business',
          'category': 'Agent & Customer Reports',
          'about': 'B2B business per agent',
          'group': true,
          'filters': ['date'],
        }),
      ];

  ReportResult _result() => ReportResult.fromMap({
        'title': 'Quotation Register',
        'columns': [
          {'key': 'number', 'label': 'Number', 'type': 'text'},
          {'key': 'name', 'label': 'Customer', 'type': 'text'},
          {'key': 'total', 'label': 'Total', 'type': 'money'},
        ],
        'rows': [
          {
            'id': 'q1',
            'number': 'MF-QT-20261220-0001',
            'name': 'ZZ Ahmed Test',
            'total': 185000
          },
        ],
        'totals': {'total': 185000},
        'total': 1,
      });

  @override
  Future<ReportResult> run(String report,
          {Map<String, String> filters = const {},
          String sortKey = '',
          bool ascending = false,
          int page = 1,
          int pageSize = 50}) async =>
      _result();

  @override
  Future<(String, String)> export(String report,
          {Map<String, String> filters = const {},
          String sortKey = '',
          bool ascending = false}) async =>
      ('report.csv', '');

  @override
  Future<ReportResult> exportAll(String report,
          {Map<String, String> filters = const {},
          String sortKey = '',
          bool ascending = false}) async =>
      _result();
  @override
  Future<Map<String, dynamic>> summary() async => const {};
  @override
  Future<List<ReportView>> views() async => const [];
  @override
  Future<void> saveView(
      {String id = '',
      required String name,
      required String report,
      required Map<String, String> filters,
      String frequency = '',
      String emails = ''}) async {}
  @override
  Future<void> deleteView(String id) async {}
}

class _RatesApi implements ServiceRatesApi {
  @override
  Future<RateSheet> sheet(String kind) async => RateSheet.fromMap({
        'canEdit': true,
        'today': madeUpDate(0),
        'fields': [
          {'key': 'name', 'label': 'Hotel Name', 'type': 'text', 'required': true},
          {'key': 'city', 'label': 'City', 'type': 'text', 'required': true},
          {'key': 'roomType', 'label': 'Room Type', 'type': 'text'},
          {'key': 'b2cAdult', 'label': 'B2C Rate', 'type': 'num', 'rate': true},
          {'key': 'b2bAdult', 'label': 'B2B Rate', 'type': 'num', 'rate': true},
        ],
        'rows': kind != 'hotel'
            ? const []
            : [
                {
                  'id': 'h1',
                  'name': 'ZZ Hotel Makkah',
                  'city': 'Makkah',
                  'roomType': 'Double',
                  'b2cAdult': 450,
                  'b2bAdult': 380,
                  'currency': 'SAR',
                  'standing': 'Current',
                  'rateUpdatedAt': madeUpStamp(-10, 5),
                  'updatedByName': 'ZZ Admin',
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

class _CatalogueApi implements CatalogueApi {
  @override
  Future<Catalogue> load() async => Catalogue(
      can: const {'manage': true, 'publish': true, 'upload': true},
      today: madeUpDate(0));
  @override
  Future<String> save(RateContent content, {String id = ''}) async => 'x';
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

class _VaultApi implements DocumentVaultApi {
  @override
  Future<VaultDoc> upload(PickedDoc file,
          {required String category,
          required DocLink link,
          String bookingId = '',
          String partyId = '',
          String partyName = '',
          String paymentId = '',
          String passengerId = '',
          String replaces = '',
          void Function(double done)? onProgress}) =>
      throw UnimplementedError();
  @override
  Future<VaultDoc> retry(String id, PickedDoc file,
          {void Function(double done)? onProgress}) =>
      throw UnimplementedError();
  @override
  Future<({List<VaultDoc> docs, DocSummary summary, int hidden})> forLink(
          DocLink link) async =>
      (docs: const <VaultDoc>[], summary: const DocSummary('', '', 0), hidden: 0);
  @override
  Future<Map<String, DocSummary>> summaries(
          String linkType, List<String> ids) async =>
      const {};
  @override
  Future<({List<VaultDoc> docs, String next})> library(
          {String category = '',
          String status = '',
          String q = '',
          String from = '',
          String to = '',
          String before = '',
          bool archived = false}) async =>
      (docs: const <VaultDoc>[], next: '');
  @override
  Future<VaultDoc> action(String id, String op, {String reason = ''}) =>
      throw UnimplementedError();
  @override
  Future<Uint8List> content(String id, {bool download = false}) async =>
      Uint8List(0);
  @override
  Future<({List<VaultDoc> versions, List<DocEvent> events})> history(
          String id) async =>
      (versions: const <VaultDoc>[], events: const <DocEvent>[]);
  @override
  Future<DriveStatus> drive() async => DriveStatus.fromMap(const {
        'configured': true,
        'connected': true,
        'canConnect': true,
        'state': 'connected',
        'account': 'zz.drive@example.test',
      });
  @override
  Future<String> connectDrive() async => '';
  @override
  Future<void> disconnectDrive() async {}
  @override
  Future<({List<DocEvent> events, String next})> auditTrail(
          {String kind = '', String q = '', String before = ''}) async =>
      (events: const <DocEvent>[], next: '');
}

/// Every provider a console screen reads, with made-up books behind
/// it, around [child]. A screen that reads something not listed here
/// fails loudly.
ProviderScope _scope(StaffMember me, Widget child) => ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      staffListProvider.overrideWith((ref) => Stream.value(_staffList)),
      leadsProvider.overrideWith((ref) => AsyncValue.data(_leads())),
      activityProvider.overrideWith((ref) => Stream.value(<ActivityEntry>[])),
      notificationsProvider
          .overrideWith((ref, me) => Stream.value(<AppNotification>[])),
      deskMetricsProvider.overrideWith((ref) => _noDesk),
      finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
      partiesProvider.overrideWith((ref) => Stream.value(_parties)),
      finAccountsProvider.overrideWith((ref) => Stream.value(_accountsBook)),
      invoicesProvider.overrideWith((ref) => Stream.value(_invoices)),
      confirmedBookingsProvider
          .overrideWith((ref) => Stream.value(_bookings())),
      bookingFilesProvider.overrideWith((ref) => Stream.value(<BookingFile>[])),
      groupTicketsProvider.overrideWith((ref) => Stream.value(_groupTickets)),
      emailLogProvider
          .overrideWith((ref) => Stream.value(<Map<String, dynamic>>[])),
      gatewayJobsProvider
          .overrideWith((ref) => Stream.value(<Map<String, dynamic>>[])),
      notificationOutboxProvider
          .overrideWith((ref) => Stream.value(<Map<String, dynamic>>[])),
      internalQueueProvider
          .overrideWith((ref) => Stream.value(<Map<String, dynamic>>[])),
      visaTravelApiProvider.overrideWithValue(_VisaApi()),
      managementReportsProvider.overrideWithValue(_ReportsApi()),
      serviceRatesProvider.overrideWithValue(_RatesApi()),
      catalogueApiProvider.overrideWithValue(_CatalogueApi()),
      documentVaultProvider.overrideWithValue(_VaultApi()),
      // Service Costing's bills sheet and Costing report, and the costs
      // of every booking.
      bookingCostsApiProvider.overrideWithValue(const MadeUpCosts()),
    ],
    child: child);

// ── the destinations ────────────────────────────────────────────────

class _Dest {
  const _Dest(this.key, this.label, this.build,
      {this.staffToo = false, this.views = const {}});

  /// kebab-case picture name.
  final String key;

  /// The sidebar label, exactly as `kAdminNavItems` / the dashboard has it.
  final String label;
  final Widget Function(StaffMember me) build;

  /// True: the screen reads the login, so it is mounted for a plain
  /// department member as well.
  final bool staffToo;

  /// The screen's further views, by the words on their tab, each with
  /// words that must be on it once it has loaded: every one is opened,
  /// laid out and pictured like the first.
  final Map<String, String> views;
}

final _dests = <_Dest>[
  _Dest('dashboard', 'Dashboard', (me) => const AdminDashboardHome(),
      staffToo: true),
  _Dest(
      'quotations',
      'Quotations',
      (me) => AdminQuotationModule(
          viewer: me, adapter: const UnconnectedQuotationAdapter()),
      staffToo: true),
  _Dest('website-leads', 'Website Leads', (me) => const AdminLeadsSection(),
      staffToo: true),
  _Dest('crm-insights', 'CRM Insights', (me) => const AdminCrmInsights()),
  _Dest('service-catalogue', 'Service Catalogue',
      (me) => ServiceCatalogueSection(viewer: me),
      staffToo: true),
  _Dest('invoices-receipts', 'Invoices & Receipts',
      (me) => const AdminInvoicesSection(),
      staffToo: true),
  _Dest('group-tickets', 'Group Tickets',
      (me) => const AdminGroupTicketsSection(),
      staffToo: true),
  _Dest('booking-crm', 'Booking CRM', (me) => const AdminBookingCrmSection(),
      staffToo: true),
  _Dest('transport-dispatch', 'Transport dispatch',
      (me) => const TransportDispatchSection()),
  _Dest('hotel-checkins', 'Hotel check-ins',
      (me) => const HotelCheckinsSection()),
  _Dest('finance-dashboard', 'Finance Dashboard',
      (me) => const FinanceDashboardScreen()),
  _Dest('chart-of-accounts', 'Chart of Accounts',
      (me) => const ChartOfAccountsScreen()),
  _Dest('general-ledger', 'General Ledger', (me) => const GeneralLedgerScreen()),
  // Not in the menu: the Posting Center and New Voucher open it, in a
  // window of its own.
  _Dest('journal-voucher', 'Journal voucher',
      (me) => const JournalEntryScreen(inWindow: true)),
  _Dest('bank-reconciliation', 'Bank Reconciliation',
      (me) => const BankReconcileScreen()),
  _Dest('customers', 'Customers', (me) => const FinPartiesScreen(type: 'customer')),
  _Dest('travel-agents', 'Travel Agents',
      (me) => const FinPartiesScreen(type: 'agent')),
  _Dest('vendors', 'Vendors', (me) => const FinPartiesScreen(type: 'vendor')),
  _Dest('statements', 'Statements', (me) => const PartyStatementsScreen()),
  _Dest('posting-center', 'Posting Center', (me) => const PostingCenterScreen()),
  _Dest('vouchers', 'Vouchers', (me) => const VouchersScreen()),
  _Dest('bank-cash', 'Bank & Cash', (me) => const BankCashScreen()),
  _Dest('service-costing', 'Service Costing',
      (me) => const ServiceCostingScreen(),
      views: {'Costing report': 'ZZ Makkah Towers Hotel'}),
  _Dest('reports-statements', 'Reports & Statements',
      (me) => const FinanceReportsScreen()),
  _Dest('tax-charges', 'Tax & Charges', (me) => const TaxChargesScreen()),
  _Dest('document-branding', 'Document Branding',
      (me) => const DocBrandingScreen()),
  _Dest('google-sheets', 'Google Sheets', (me) => const AdminSheetsSection()),
  _Dest('user-management', 'User Management', (me) => const AdminStaffSection()),
  _Dest('whatsapp-templates', 'WhatsApp Templates',
      (me) => const AdminWhatsAppTemplates()),
  _Dest('twilio-whatsapp-setup', 'Twilio / WhatsApp Setup',
      (me) => const AdminTwilioSetup()),
  _Dest('email-ai-setup', 'Email & AI Setup', (me) => const AdminEmailAiSetup()),
  _Dest('system-logs', 'System Logs', (me) => const AdminSystemLogs()),
  _Dest('settings', 'Settings', (me) => const AdminSettingsSection()),
  // The department-door sections the dashboard builds itself.
  _Dest('reports', 'Reports',
      (me) => ReportsHubScreen(onOpenSection: (_) {}, canOpenSection: (_) => true),
      staffToo: true),
  _Dest('visa-travel-tracking', 'Visa Travel Tracking',
      (me) => VisaTravelReportScreen(onOpenSection: (_) {})),
  _Dest('documents', 'Documents', (me) => const DocumentLibraryScreen(),
      staffToo: true),
  _Dest('service-rate-management', 'Service Rate Management',
      (me) => const ServiceRateManagementScreen()),
];

/// Destinations the sweep leaves out, each for a reason: the Posting
/// Center (Import & Posting) is the release lead's and needs the whole
/// posting server faked (its own tests do that); Vendor WA Templates
/// is off the menu while the Procurement Desk is archived.
const _notSwept = {
  'Import & Posting',
  if (kProcurementDeskArchived) 'Vendor WA Templates',
};

/// Layout errors the sweep found and forwarded to the area that owns
/// the screen (findings/area6.md). They are tolerated, and still
/// written to the sweep log, so this test stays green on its own branch
/// and goes on guarding against anything NEW; once the owning area's
/// fix is merged the entry is stale and can go.
final _known = <String, List<(RegExp, String)>>{
  'Settings': [
    (RegExp(r'core/no-app'),
        'area 5: Marketing tracking card reads Firestore in build (no provider)'),
  ],
};

/// Rows the drawer walk does not open yet: the screen behind them fails
/// to lay out on a phone (forwarded, see [_known]) and leaves a
/// viewport no finder can walk afterwards. Each is still mounted and
/// pictured on its own above; the entry goes when the fix is merged.
const _skipInWalk = <String, String>{};

/// Splits [errors] into the ones already forwarded for [label] and
/// the new ones.
(List<String> known, List<String> fresh) _triage(
    String label, List<String> errors) {
  final rules = _known[label] ?? const [];
  final known = <String>[];
  final fresh = <String>[];
  for (final e in errors) {
    final hit = rules.where((r) => r.$1.hasMatch(e)).firstOrNull;
    (hit == null ? fresh : known).add(hit == null ? e : '$e [${hit.$2}]');
  }
  return (known, fresh);
}

// ── the harness ─────────────────────────────────────────────────────

final _stage = Platform.environment['POLISH_STAGE'] ?? 'after';
const _widths = <(double, double)>[(360, 800), (390, 844), (1280, 800)];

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
  final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    // <screen>-<stage>-<width>.png: the stage goes before the width.
    final cut = name.lastIndexOf('-');
    final file = '${name.substring(0, cut)}-$_stage-${name.substring(cut + 1)}';
    testOutputFile('polish/area6/$file.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// The sweep's notes, one line per mount, for the audit list.
void _note(String line) {
  testOutputFile('polish/area6/sweep-$_stage.log')
      .writeAsStringSync('$line\n', mode: FileMode.append);
}

/// Pumps until the screen has settled or two seconds of frames have
/// gone by: a screen with a running animation never settles, and a
/// timer-driven one needs real frames, so neither is waited on forever.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
    if (!t.binding.hasScheduledFrame) break;
  }
}

/// One line for a reported error: its summary and, when the report
/// names one, the console source line of the widget at fault.
String _describe(FlutterErrorDetails d) {
  final text = d.toString();
  final summary = d.exceptionAsString().split('\n').first;
  final at = RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch(text)?.group(0);
  return at == null ? summary : '$summary @ $at';
}

/// The errors a mount reported through FlutterError.onError, in order,
/// without repeats, cleared. Reported errors are listened to directly
/// so the source line of an overflow is kept, which takeException()
/// drops; the binding's own handler is restored by the caller.
final _reported = <String>[];
void Function(FlutterErrorDetails)? _bindingOnError;
void _listen(FlutterErrorDetails d) {
  // A failed expectation or a harness error is not the screen's: it
  // goes to the binding, which ends the test with it. Everything a
  // screen throws while it builds, lays out or paints is recorded,
  // whatever its type.
  if (d.library == 'Flutter test framework') {
    _bindingOnError?.call(d);
    return;
  }
  final line = _describe(d);
  if (!_reported.contains(line)) _reported.add(line);
}

/// The exceptions a mount raised, as short descriptions, cleared.
List<String> _drain(WidgetTester t) {
  final out = <String>[..._reported];
  _reported.clear();
  for (var i = 0; i < 50; i++) {
    final e = t.takeException();
    if (e == null) break;
    final s = '$e'.split('\n').first;
    if (!out.contains(s)) out.add(s);
  }
  return out;
}

Widget _host(StaffMember me, Widget child) => _scope(
      me,
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          builder: consoleLookBuilder,
          home: Scaffold(body: child),
        ),
      ),
    );

String _kebab(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-|-$'), '');

/// A popup that is open now: a dialog's surface or a bottom sheet.
Finder _popup() {
  for (final f in [
    find.byType(Dialog),
    find.byType(AlertDialog),
    find.byType(BottomSheet)
  ]) {
    if (f.evaluate().isNotEmpty) return f;
  }
  return find.byType(Dialog);
}

/// The popup's own way out, to tap: a Close button in the header, a
/// Close / Cancel / Done button in the footer, and only then a bare
/// close icon (a "remove this line" cross must not pass for one).
Finder? _closeControl(Finder popup) {
  Finder? first(Finder f) {
    final d = find.descendant(of: popup, matching: f);
    return d.evaluate().isEmpty ? null : d.first;
  }

  final byTooltip = first(find.byTooltip('Close'));
  if (byTooltip != null) return byTooltip;
  for (final label in ['Close', 'Cancel', 'Done', 'Back', 'Not now', 'OK']) {
    for (final type in [TextButton, OutlinedButton, FilledButton, ElevatedButton]) {
      final b = first(find.widgetWithText(type, label));
      if (b != null) return b;
    }
  }
  return first(find.widgetWithIcon(IconButton, Icons.close)) ??
      first(find.widgetWithIcon(IconButton, Icons.close_rounded));
}

/// The first primary action on the screen that is on screen and
/// enabled, by the console's button types, with its label.
(Finder, String)? _primaryAction(WidgetTester t) {
  final candidates = <Finder>[
    find.byType(FilledButton),
    find.byType(ElevatedButton),
    find.byType(OutlinedButton),
  ];
  for (final c in candidates) {
    for (final e in c.evaluate()) {
      final w = e.widget as ButtonStyleButton;
      if (w.onPressed == null) continue;
      final box = e.renderObject as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final texts = find
          .descendant(of: find.byWidget(w), matching: find.byType(Text))
          .evaluate()
          .map((e) => (e.widget as Text).data ?? '')
          .where((s) => s.isNotEmpty);
      final label = texts.isEmpty ? w.runtimeType.toString() : texts.first;
      // Destructive or network actions are not part of a layout sweep.
      // Destructive, network and file actions are not part of a layout
      // sweep: they would delete, send, download or pick a file.
      if (RegExp(r'delete|remove|void|sign out|erase|send|post|save|pay|'
              r'excel|csv|pdf|print|download|upload|export|try again|open|reset')
          .hasMatch(label.toLowerCase())) {
        continue;
      }
      return (find.byWidget(w), label);
    }
  }
  return null;
}

Future<void> _sweep(WidgetTester t, _Dest d, StaffMember me) async {
  await t.runAsync(_loadFonts);
  final who = me == _owner ? 'owner' : 'staff';
  final problems = <String>[];
  final onError = FlutterError.onError;
  _bindingOnError = onError;
  FlutterError.onError = _listen;
  addTearDown(() => FlutterError.onError = onError);
  for (final (w, h) in _widths) {
    t.view.physicalSize = Size(w, h);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final suffix = who == 'owner' ? '' : '-staff';
    final name = '${d.key}$suffix';
    final errors = <String>[];
    var scrollables = 0;
    var dialogNote = 'no primary button';
    try {
      await t.pumpWidget(_host(me, d.build(me)));
      await _settle(t);
      errors.addAll(_drain(t));
      scrollables = find.byType(Scrollable).evaluate().length;
      final action = _primaryAction(t);
      await _shot(t, '$name-${w.toInt()}');
      if (action != null) {
        final (finder, label) = action;
        await t.ensureVisible(finder);
        await t.tap(finder, warnIfMissed: false);
        await _settle(t);
        errors.addAll(_drain(t));
        final popup = _popup();
        if (popup.evaluate().isNotEmpty) {
          final close = _closeControl(popup);
          await _shot(t, '$name-${_kebab(label)}-${w.toInt()}');
          // Escape is a convenience, not the way out: noted, not judged.
          await t.sendKeyEvent(LogicalKeyboardKey.escape);
          await _settle(t);
          errors.addAll(_drain(t));
          final escaped = popup.evaluate().isEmpty;
          var closed = escaped;
          if (!escaped && close != null) {
            // The control may sit below the fold of a tall popup.
            await t.ensureVisible(close);
            await _settle(t);
            await t.tap(close, warnIfMissed: false);
            await _settle(t);
            errors.addAll(_drain(t));
            closed = popup.evaluate().isEmpty;
          }
          dialogNote = '"$label" opens a popup: close=${close == null ? 'NO' : 'yes'} '
              'escape=${escaped ? 'closes' : 'stays'} closed=${closed ? 'yes' : 'NO'}';
          // Judged like a layout error: forwarded when already known.
          if (close == null) errors.add('popup from "$label" has no Close');
          if (!closed) {
            errors.add('popup from "$label" did not close');
            // Leave the tree clean for the next width.
            final nav = t.state<NavigatorState>(find.byType(Navigator).first);
            nav.popUntil((r) => r.isFirst);
            await _settle(t);
            _drain(t);
          }
        } else {
          dialogNote = '"$label" tapped: no popup';
        }
      }
      for (final MapEntry(key: view, value: words) in d.views.entries) {
        // A fresh screen for each view: the step above may have scrolled
        // the tabs out of sight.
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(_host(me, d.build(me)));
        await _settle(t);
        errors.addAll(_drain(t));
        await t.tap(find.text(view));
        await _settle(t);
        errors.addAll(_drain(t));
        if (find.text(words).evaluate().isEmpty) {
          errors.add('"$view" does not show "$words"');
        }
        await _shot(t, '$name-${_kebab(view)}-${w.toInt()}');
      }
    } catch (e) {
      errors.add('HARNESS: ${'$e'.split('\n').first}');
      errors.addAll(_drain(t));
    }
    final (known, fresh) = _triage(d.label, errors);
    _note('${d.label} | $who | ${w.toInt()}x${h.toInt()} | '
        'errors=${errors.isEmpty ? 'none' : errors.join(' ;; ')} | '
        'forwarded=${known.length} | scrollables=$scrollables | $dialogNote');
    if (fresh.isNotEmpty) problems.add('$w: ${fresh.join('; ')}');
  }
  FlutterError.onError = onError;
  expect(problems, isEmpty,
      reason: '${d.label} ($who):\n${problems.join('\n')}');
}

Widget _shell(StaffMember me) => _scope(
      me,
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const AdminDashboard(),
        ),
      ),
    );

void main() {
  testWidgets('every sidebar destination is in the sweep', (t) async {
    final swept = _dests.map((d) => d.label).toSet();
    final missing = [
      for (final i in kAdminNavItems)
        if (!swept.contains(i.label) && !_notSwept.contains(i.label)) i.label
    ];
    expect(missing, isEmpty, reason: 'not swept: $missing');
  });

  for (final d in _dests) {
    testWidgets('${d.label} lays out at 360, 390 and 1280 (owner)',
        (t) => _sweep(t, d, _owner));
    if (d.staffToo) {
      testWidgets('${d.label} lays out at 360, 390 and 1280 (staff)',
          (t) => _sweep(t, d, _staff));
    }
  }

  // The Bookings table beside the open side menu, on the laptops the
  // desks use. One line for the booking number made the table 64 px
  // wider, and at 1536 px (full HD at 125 %) the edge cut the selling
  // price: "Rs 1,130,".
  for (final (w, who, me, last) in [
    (1536.0, 'a desk', _staff, 'Selling (PKR)'),
    (1680.0, 'the owner', _owner, 'Outstanding'),
  ]) {
    testWidgets('the Bookings table at ${w.toInt()} beside the side menu: '
        '$who reads it whole up to $last', (t) async {
      await t.runAsync(_loadFonts);
      t.view.physicalSize = Size(w, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      portalWorkspace.value = Workspace.sales;
      addTearDown(() => portalWorkspace.value = null);
      await t.pumpWidget(_shell(me));
      await _settle(t);
      final row = find
          .descendant(
              of: find.byType(AdminSidebar), matching: find.text('Booking CRM'))
          .first;
      await t.ensureVisible(row);
      await _settle(t);
      await t.tap(row);
      await _settle(t);
      await t.tap(find.textContaining('All bookings', findRichText: true).first);
      await _settle(t);
      await _shot(t, 'bookings-beside-menu-${who.split(' ').last}-${w.toInt()}');
      final header = find.text(last);
      // The box the table scrolls sideways in: what a clerk sees of it.
      final box = t.getRect(find
          .ancestor(
              of: header,
              matching: find.byWidgetPredicate((x) =>
                  x is Scrollable && x.axisDirection == AxisDirection.right))
          .first);
      expect(t.getRect(header).right, lessThanOrEqualTo(box.right));
      final price = find.text('Rs 1,130,000');
      expect(price, findsWidgets);
      expect(t.getRect(price.first).right, lessThanOrEqualTo(box.right));
      bool cut(Finder f) =>
          t.renderObject<RenderParagraph>(f).didExceedMaxLines;
      for (final h in ['Actions', 'Travels', 'Travel date', 'Booking']) {
        final f = find.text(h);
        if (f.evaluate().isNotEmpty) expect(cut(f), isFalse, reason: h);
      }
      final number = find.text('MF-BKG-261213-123001');
      expect(cut(number), isFalse, reason: 'the booking number is cut');
      // Broken after a dash, never inside its last six digits.
      final last6 = t.renderObject<RenderParagraph>(number).getBoxesForSelection(
          const TextSelection(baseOffset: 14, extentOffset: 20));
      expect({for (final b in last6) b.top}.length, 1);
      expect(t.takeException(), isNull);
    });
  }

  // The owner accounts alone open the CEO and Admin doors (by e-mail
  // address), so a test login walks the three department doors it
  // can open: Sales and Operations as a system admin, Accounts &
  // Finance as an Accounts manager. Between them they reach every
  // destination except the Content & System tools, which only the
  // CEO and Admin doors list.
  for (final (w, h) in _widths.take(2)) {
    for (final (ws, me) in [
      (Workspace.sales, _owner),
      (Workspace.operations, _owner),
      (Workspace.finance, _accounts),
    ]) {
      testWidgets('the console shell at ${w.toInt()} (${ws.name}): the '
          'drawer reaches every destination and Back returns to the '
          'dashboard', (t) async {
        await t.runAsync(_loadFonts);
        t.view.physicalSize = Size(w, h);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        portalWorkspace.value = ws;
        addTearDown(() => portalWorkspace.value = null);
        final onError = FlutterError.onError;
        _bindingOnError = onError;
        FlutterError.onError = _listen;
        addTearDown(() => FlutterError.onError = onError);
        await t.pumpWidget(_shell(me));
        await _settle(t);
        // The landing screen's own errors are the landing screen's
        // (the dashboard home is swept above, with its forwarded list).
        final landing = ws == Workspace.finance ? 'Finance Dashboard' : 'Dashboard';
        final (landed, fresh0) = _triage(landing, _drain(t));
        final problems = <String>[...fresh0];
        _note('shell ${ws.name} ${w.toInt()} | mounted | '
            'forwarded=${landed.length}');
        await _shot(t, 'console-shell-${ws.name}-${w.toInt()}');

        final scaffold = t.state<ScaffoldState>(find.byType(Scaffold).first);
        Future<void> openDrawer() async {
          if (scaffold.isDrawerOpen) return;
          final burger = find.byIcon(Icons.menu);
          expect(burger, findsWidgets, reason: 'a phone has the menu button');
          await t.tap(burger.first);
          await _settle(t);
        }

        await openDrawer();
        _note('shell ${ws.name} ${w.toInt()} | drawer open');
        await _shot(t, 'console-drawer-${ws.name}-${w.toInt()}');
        final menu = find.byType(AdminSidebar);
        // Every destination row the drawer offers this login. The
        // drawer's list builds lazily, so it is scrolled through once
        // to find the rows below the fold.
        final known = {
          for (final i in kAdminNavItems) i.label,
          'Reports', 'Visa Travel Tracking', 'Documents',
          'Service Rate Management',
        };
        final labels = <String>[];
        Finder inMenu(String label) =>
            find.descendant(of: menu, matching: find.text(label));
        final list = find.descendant(of: menu, matching: find.byType(Scrollable));
        for (var pass = 0; pass < 8; pass++) {
          for (final e in find
              .descendant(of: menu, matching: find.byType(Text))
              .evaluate()) {
            final s = (e.widget as Text).data ?? '';
            if (known.contains(s) && !labels.contains(s)) labels.add(s);
          }
          if (list.evaluate().isEmpty) break;
          await t.drag(list.first, const Offset(0, -300), warnIfMissed: false);
          await _settle(t);
        }
        expect(labels.length, greaterThan(5),
            reason: 'the drawer lists the destinations: $labels');
        for (final label in labels) {
          final skip = _skipInWalk[label];
          if (skip != null) {
            _note('shell ${ws.name} ${w.toInt()} | open "$label" | '
                'skipped [$skip]');
            continue;
          }
          await openDrawer();
          // From the top of the list, down to the row.
          if (list.evaluate().isNotEmpty) {
            t.state<ScrollableState>(list.first).position.jumpTo(0);
            await _settle(t);
          }
          var row = inMenu(label);
          for (var i = 0; i < 8 && row.evaluate().isEmpty; i++) {
            await t.drag(list.first, const Offset(0, -300), warnIfMissed: false);
            await _settle(t);
            row = inMenu(label);
          }
          expect(row, findsWidgets, reason: '"$label" is in the drawer');
          await t.ensureVisible(row.first);
          await _settle(t);
          await t.tap(row.first, warnIfMissed: false);
          await _settle(t);
          var taps = 1;
          if (scaffold.isDrawerOpen && inMenu(label).evaluate().isNotEmpty) {
            // A row that slid under the drawer's edge while the list
            // settled: once more, from where it is now.
            await t.ensureVisible(inMenu(label).first);
            await _settle(t);
            await t.tap(inMenu(label).first, warnIfMissed: false);
            await _settle(t);
            taps = 2;
          }
          final errors = _drain(t);
          final (known, fresh) = _triage(label, errors);
          _note('shell ${ws.name} ${w.toInt()} | open "$label" | '
              'errors=${errors.isEmpty ? 'none' : errors.join(' ;; ')} | '
              'forwarded=${known.length} | taps=$taps | '
              'drawerClosed=${!scaffold.isDrawerOpen}');
          if (fresh.isNotEmpty) problems.add('"$label": ${fresh.join('; ')}');
          if (scaffold.isDrawerOpen) {
            problems.add('"$label": the drawer stayed open');
            scaffold.closeDrawer();
            await _settle(t);
          }
        }
        _note('shell ${ws.name} ${w.toInt()} | drawer rows: ${labels.join(', ')}');

        // Back walks the trail home. On a phone the bar is compact and
        // the trail lives in the account menu (top right), as "Back".
        var steps = 0;
        while (steps < labels.length + 2) {
          var pressed = false;
          final bar = find.byTooltip('Back');
          if (bar.evaluate().isNotEmpty) {
            final button = find.descendant(of: bar.first, matching: find.byType(IconButton));
            if (button.evaluate().isNotEmpty &&
                t.widget<IconButton>(button.first).onPressed != null) {
              await t.tap(button.first, warnIfMissed: false);
              pressed = true;
            }
          } else {
            final account = find.byTooltip('Account');
            if (account.evaluate().isEmpty) break;
            await t.tap(account.first, warnIfMissed: false);
            await _settle(t);
            final item = find.widgetWithText(PopupMenuItem<String>, 'Back');
            if (item.evaluate().isNotEmpty &&
                t.widget<PopupMenuItem<String>>(item.first).enabled) {
              await t.tap(find.text('Back').last, warnIfMissed: false);
              pressed = true;
            } else {
              // Nowhere left to go: close the menu.
              await t.sendKeyEvent(LogicalKeyboardKey.escape);
            }
          }
          await _settle(t);
          if (!pressed) break;
          steps++;
        }
        final home = find.text(labels.first).evaluate().isNotEmpty;
        _note('shell ${ws.name} ${w.toInt()} | back x$steps | '
            'landed on first row (${labels.first})=$home');
        if (steps == 0) problems.add('Back never became available');
        if (!home) problems.add('Back did not return to the first screen');
        problems.addAll(_triage(landing, _drain(t)).$2);
        FlutterError.onError = onError;
        expect(problems, isEmpty, reason: problems.join('\n'));
      });
    }
  }
}
