// SAMPLE data for the populated pictures (batch 0.1b, D3-Q2 (a)).
//
// Everything here is invented and says so:
//   * names read "SAMPLE Customer 01", "SAMPLE Vendor A", "SAMPLE Staff 03";
//   * e-mail addresses are in the reserved `.invalid` domain, so none
//     can ever be a real mailbox;
//   * every phone number is 00000000000;
//   * amounts are round numbers;
//   * reference numbers keep the real format but sit in a reserved range
//     dated 31 Dec 2099 (MF-REQ-20991231-0001, MF-BKG-991231-0001,
//     MFLY-UMR-2099-0001), which no real record can reach;
//   * URLs, credentials and IDs are empty or obviously fake.
// The camera also draws a "SAMPLE DATA · test harness" band BELOW every
// populated picture, outside the app's frame.
//
// Hazards this file avoids on purpose (offline-camera.md 5.2):
//   * no lead has a `followUpAt`, and no raw map carries follow-up keys:
//     the shell's follow-up reminder writes to Firestore for due leads.
//     The overrides are constant values, which never fire the listener,
//     and there is nothing due either way;
//   * `finAccountsProvider` is the app's own default chart, never an
//     empty list (Finance Dashboard seeds the chart when it is empty);
//   * nothing has an image URL, so no picture tries the network.
//
// Dates are fixed (anchored on [kSampleAnchor]), not relative to the
// run, so the same data draws the same rows on every run. The top bar's
// date and the Dashboard greeting still follow the real clock.
//
// tool/shots only. Nothing in lib/ imports this file, so none of it can
// reach the bundle.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:mavensfly/data/cms_providers.dart'
    show
        categoriesProvider,
        pricingSettingsProvider,
        rateOptionsProvider,
        reviewsProvider,
        servicesProvider;
import 'package:mavensfly/data/finance_providers.dart'
    show
        bookingFilesProvider,
        docSettingsProvider,
        finTxnsProvider,
        financeUsersProvider,
        partiesProvider,
        serviceCostsProvider;
import 'package:mavensfly/data/group_tickets_providers.dart'
    show groupTicketsProvider;
import 'package:mavensfly/data/models/booking_crm.dart'
    show BookingStage, ConfirmedBooking;
import 'package:mavensfly/data/models/cms_models.dart'
    show
        ActivityEntry,
        Department,
        InvoiceDoc,
        InvoiceItem,
        Lead,
        LeadKind,
        LeadStatus,
        RateOption,
        Review,
        ServiceCategory,
        ServiceItem,
        StaffMember;
import 'package:mavensfly/data/models/finance_models.dart'
    show
        BookingFile,
        CostLine,
        FinTxn,
        FinanceUser,
        Party,
        ServiceCost,
        VoucherType;
import 'package:mavensfly/data/models/group_ticket.dart'
    show FlightSegment, GroupTicket, TripType;
import 'package:mavensfly/data/models/hotel_procurement.dart' show HotelRequest;
import 'package:mavensfly/data/models/marketing_page.dart' show MarketingPage;
import 'package:mavensfly/data/models/notification_templates.dart'
    show kNotificationEvents;
import 'package:mavensfly/data/models/procurement.dart' show RequestStatus;
import 'package:mavensfly/data/models/sheet_connection.dart'
    show SheetConnection;
import 'package:mavensfly/data/models/travel_package.dart'
    show PackageCategory, TravelPackage;
import 'package:mavensfly/data/models/vendor.dart' show Vendor;
import 'package:mavensfly/data/notifications.dart'
    show notificationSettingsProvider, waTemplatesProvider;
import 'package:mavensfly/data/sheets/sheets_sync.dart'
    show sheetConnectionsProvider;
import 'package:mavensfly/features/admin/admin_hotel_desk.dart'
    show hotelRequestsProvider, vendorsProvider;
import 'package:mavensfly/features/admin/admin_logs.dart' show emailLogProvider;
import 'package:mavensfly/features/admin/admin_marketing.dart'
    show marketingPagesProvider;
import 'package:mavensfly/features/admin/admin_providers.dart'
    show
        activityProvider,
        adminPackagesProvider,
        invoicesProvider,
        leadsProvider,
        staffListProvider;
import 'package:mavensfly/features/admin/admin_wa_vendor_templates.dart'
    show vendorWaTemplatesProvider;
import 'package:mavensfly/features/admin/booking_providers.dart'
    show confirmedBookingsProvider;
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart'
    show AdminBooking;
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart'
    show QuotationRow;
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart'
    show QuotationClientType, QuotationStatus, QuotationType;

import 'demo_staff.dart';
import 'sections.dart' show defaultAccountsOverride;

/// Every SAMPLE date is counted from here.
final DateTime kSampleAnchor = DateTime(2026, 12, 1, 9);

/// The one phone number every SAMPLE record carries.
const kSamplePhone = '00000000000';

/// How many rows the long lists get: more than one screen holds, so the
/// "cannot scroll past the first screen" defect (G04-P1, G04-P2) shows.
const kSampleLongList = 40;

String _n2(int i) => i.toString().padLeft(2, '0');
String _n4(int i) => i.toString().padLeft(4, '0');
String _letter(int i) => String.fromCharCode(0x41 + (i % 26));
DateTime _daysBefore(int d) => kSampleAnchor.subtract(Duration(days: d));
DateTime _daysAfter(int d) => kSampleAnchor.add(Duration(days: d));

const _depts = ['umrah', 'visas', 'hotels', 'ticketing', 'tours', 'transport'];
const _services = [
  'Umrah package',
  'Visit visa',
  'Hotel stay',
  'Air ticket',
  'Tour package',
  'Airport transfer',
];

String sampleCustomer(int i) => 'SAMPLE Customer ${_n2(i)}';
String sampleCustomerEmail(int i) => 'sample.customer${_n2(i)}@example.invalid';
String sampleStaffEmail(int i) => 'sample.staff${_n2(i)}@example.invalid';

// ── People ────────────────────────────────────────────────────────────

/// Six SAMPLE staff (User Management, CRM assignment).
List<StaffMember> sampleStaff() => [
  kDemoStaff,
  for (var i = 1; i <= 6; i++)
    StaffMember(
      email: sampleStaffEmail(i),
      name: 'SAMPLE Staff ${_n2(i)}',
      department: const [
        Department.sales,
        Department.umrah,
        Department.visas,
        Department.hotels,
        Department.accounts,
        Department.ticketing,
      ][i - 1],
      phone: kSamplePhone,
      jobTitle: 'SAMPLE role',
      createdAt: _daysBefore(200 + i),
    ),
];

// ── Sales ─────────────────────────────────────────────────────────────

/// 40 leads, none with a follow-up date (see the file header).
List<Lead> sampleLeads() => [
  for (var i = 1; i <= kSampleLongList; i++)
    Lead(
      id: 'sample-lead-${_n2(i)}',
      kind: i.isEven ? LeadKind.booking : LeadKind.inquiry,
      name: sampleCustomer(i),
      phone: kSamplePhone,
      summary: 'SAMPLE enquiry: ${_services[i % _services.length]}',
      dept: _depts[i % _depts.length],
      status: const [
        LeadStatus.fresh,
        LeadStatus.contacted,
        LeadStatus.quoted,
        LeadStatus.fresh,
        LeadStatus.won,
      ][i % 5],
      createdAt: kSampleAnchor.subtract(Duration(hours: i * 9)),
      raw: <String, dynamic>{
        'email': sampleCustomerEmail(i),
        'city': 'SAMPLE City',
        'service': _services[i % _services.length],
        'source': i % 3 == 0 ? 'sample-campaign' : 'website',
        'requestRef': 'MF-REQ-20991231-${_n4(i)}',
        'assignedTo': sampleStaffEmail(1 + i % 3),
        'valuePkr': 100000 * (1 + i % 5),
      },
    ),
];

/// Activity feed (Dashboard, CRM Insights).
List<ActivityEntry> sampleActivity() => [
  for (var i = 1; i <= 12; i++)
    ActivityEntry(
      id: 'sample-activity-${_n2(i)}',
      byEmail: sampleStaffEmail(1 + i % 3),
      dept: _depts[i % _depts.length],
      action: const ['status', 'note', 'assign'][i % 3],
      summary: 'SAMPLE activity ${_n2(i)} on ${sampleCustomer(i)}',
      requestRef: 'MF-REQ-20991231-${_n4(i)}',
      at: kSampleAnchor.subtract(Duration(hours: i * 3)),
    ),
];

/// 40 confirmed bookings (Booking CRM).
List<ConfirmedBooking> sampleConfirmedBookings() => [
  for (var i = 1; i <= kSampleLongList; i++)
    ConfirmedBooking(
      number: 'MF-BKG-991231-${_n4(i)}',
      stage: const [
        BookingStage.confirmed,
        BookingStage.processing,
        BookingStage.ready,
        BookingStage.processing,
      ][i % 4],
      customerName: sampleCustomer(i),
      phone: kSamplePhone,
      email: sampleCustomerEmail(i),
      dept: _depts[i % _depts.length],
      assignedTo: sampleStaffEmail(1 + i % 3),
      requestRef: 'MF-REQ-20991231-${_n4(i)}',
      createdBy: sampleStaffEmail(1),
      createdAt: _daysBefore(30 + i),
      confirmedAt: _daysBefore(29 + i),
      updatedAt: _daysBefore(i),
      travelStartAt: _daysAfter(20 + i),
      travelEndAt: _daysAfter(34 + i),
    ),
];

/// 40 invoices and receipts.
List<InvoiceDoc> sampleInvoices() => [
  for (var i = 1; i <= kSampleLongList; i++)
    InvoiceDoc(
      id: 'sample-invoice-${_n2(i)}',
      number: 'MF-INV-991231-${_n4(i)}',
      kind: i % 5 == 0 ? 'receipt' : 'invoice',
      customerName: sampleCustomer(i),
      phone: kSamplePhone,
      email: sampleCustomerEmail(i),
      dept: _depts[i % _depts.length],
      serviceCategory: _services[i % _services.length],
      items: [
        InvoiceItem(
          title: 'SAMPLE ${_services[i % _services.length]}',
          qty: 1 + i % 3,
          unitPkr: 50000,
        ),
      ],
      paidPkr: i % 3 == 0 ? 50000 : 0,
      status: const ['unpaid', 'partial', 'paid', 'unpaid'][i % 4],
      createdBy: sampleStaffEmail(1),
      createdAt: _daysBefore(i),
    ),
];

/// Campaign pages (Marketing Pages).
List<MarketingPage> sampleMarketingPages() => [
  for (var i = 0; i < 6; i++)
    MarketingPage(
      id: 'sample-campaign-${_letter(i).toLowerCase()}',
      slug: 'sample-campaign-${_letter(i).toLowerCase()}',
      internalName: 'SAMPLE Campaign ${_letter(i)}',
      status: const [
        'published',
        'draft',
        'scheduled',
        'paused',
        'expired',
        'archived',
      ][i],
      views: 1000 * (i + 1),
      waClicks: 100 * (i + 1),
      leads: 10 * (i + 1),
      createdBy: sampleStaffEmail(1),
      updatedAt: _daysBefore(i + 1),
    ),
];

/// Connected sheets (Google Sheets).
List<SheetConnection> sampleSheetConnections() => [
  for (var i = 0; i < 4; i++)
    SheetConnection(
      id: 'sample-sheet-${_letter(i).toLowerCase()}',
      name: 'SAMPLE Leads sheet ${_letter(i)}',
      tabName: 'SAMPLE tab',
      campaign: 'sample-campaign-${_letter(i).toLowerCase()}',
      dept: 'sales',
      autoSync: i.isEven,
      lastSyncAt: _daysBefore(i),
      importedCount: 100 * (i + 1),
      lastImported: 10,
      createdAt: _daysBefore(60 + i),
    ),
];

/// Packages (Packages & Services, Service Costing).
List<TravelPackage> samplePackages() => [
  for (var i = 0; i < 8; i++)
    TravelPackage(
      id: 'sample-package-${_letter(i).toLowerCase()}',
      category: i < 5 ? PackageCategory.umrah : PackageCategory.tour,
      title: 'SAMPLE ${i < 5 ? 'Umrah' : 'Tour'} Package ${_letter(i)}',
      subtitle: 'SAMPLE subtitle',
      pricePkr: 100000 * (i + 2),
      nights: 7 + i,
      inclusions: const ['SAMPLE hotel', 'SAMPLE transfer'],
      order: i,
    ),
];

/// Group fares (Group Tickets).
List<GroupTicket> sampleGroupTickets() => [
  for (var i = 0; i < 8; i++)
    GroupTicket(
      id: 'sample-group-${_letter(i).toLowerCase()}',
      tripType: i.isEven ? TripType.returnTrip : TripType.oneWay,
      segments: [
        FlightSegment(
          airline: 'SAMPLE Air',
          flightNo: 'XX ${_n4(i)}',
          fromCity: 'SAMPLE City A',
          toCity: 'SAMPLE City B',
          departDate: '31 Dec 2099',
          departTime: '09:00',
          arriveTime: '13:00',
        ),
      ],
      airline: 'SAMPLE Air',
      seatsTotal: 40,
      seatsAvailable: 40 - 5 * i,
      costPrice: 100000,
      sellingPrice: 120000,
      order: i,
      createdAt: _daysBefore(10 + i),
    ),
];

/// Storefront catalogue (Services & Rates).
List<ServiceCategory> sampleCategories() => [
  for (var i = 0; i < 3; i++)
    ServiceCategory(
      id: 'sample-category-${_letter(i).toLowerCase()}',
      title: 'SAMPLE Category ${_letter(i)}',
      dept: const ['visas', 'hotels', 'transport'][i],
      order: i,
    ),
];

List<ServiceItem> sampleServiceItems() => [
  for (var i = 0; i < 6; i++)
    ServiceItem(
      id: 'sample-service-${_n2(i)}',
      categoryId: 'sample-category-${_letter(i % 3).toLowerCase()}',
      title: 'SAMPLE Service ${_n2(i)}',
      order: i,
    ),
];

List<RateOption> sampleRates() => [
  for (var i = 0; i < 6; i++)
    RateOption(
      id: 'sample-rate-${_n2(i)}',
      serviceId: 'sample-service-${_n2(i)}',
      label: 'SAMPLE rate ${_n2(i)}',
      pricePkr: 10000 * (i + 1),
      order: i,
    ),
];

// ── Procurement ───────────────────────────────────────────────────────

/// Supplier requests (Procurement Desk).
List<HotelRequest> sampleHotelRequests() => [
  for (var i = 1; i <= 12; i++)
    HotelRequest(
      id: 'sample-request-${_n2(i)}',
      service: const ['hotel', 'hotel', 'transport', 'visa'][i % 4],
      number: 'MF-REQ-20991231-${_n4(i)}',
      customerName: sampleCustomer(i),
      phone: kSamplePhone,
      email: sampleCustomerEmail(i),
      city: i.isEven ? 'Makkah' : 'Madinah',
      hotelName: 'SAMPLE Hotel ${_letter(i)}',
      checkIn: _daysAfter(20 + i),
      checkOut: _daysAfter(27 + i),
      rooms: 1 + i % 2,
      adults: 2,
      stars: 3 + i % 3,
      budgetPkr: 100000,
      status: const [
        RequestStatus.newRequest,
        RequestStatus.sentToVendors,
        RequestStatus.waitingForResponse,
        RequestStatus.quotationsReceived,
        RequestStatus.rateSelected,
        RequestStatus.confirmed,
      ][i % 6],
      createdAt: kSampleAnchor.subtract(Duration(hours: i * 5)),
    ),
];

/// Suppliers (Procurement Desk).
List<Vendor> sampleVendors() => [
  for (var i = 0; i < 4; i++)
    Vendor(
      id: 'sample-vendor-${_letter(i).toLowerCase()}',
      service: 'hotel',
      services: const ['hotel'],
      name: 'SAMPLE Vendor ${_letter(i)}',
      contact: 'SAMPLE Contact ${_letter(i)}',
      phone: kSamplePhone,
      email: 'sample.vendor.${_letter(i).toLowerCase()}@example.invalid',
      priority: i,
    ),
];

// ── Accounting ────────────────────────────────────────────────────────

/// Customers and vendors (Customers, Vendors, Statements).
List<Party> sampleParties() => [
  for (var i = 1; i <= 6; i++)
    Party(
      id: 'sample-customer-${_n2(i)}',
      name: sampleCustomer(i),
      type: 'customer',
      phone: kSamplePhone,
      email: sampleCustomerEmail(i),
      order: i,
    ),
  for (var i = 0; i < 4; i++)
    Party(
      id: 'sample-vendor-${_letter(i).toLowerCase()}',
      name: 'SAMPLE Vendor ${_letter(i)}',
      type: 'vendor',
      phone: kSamplePhone,
      order: 10 + i,
    ),
];

/// Vouchers against the app's default chart of accounts.
List<FinTxn> sampleFinTxns() {
  final out = <FinTxn>[];
  for (var i = 1; i <= 6; i++) {
    final customer = 'sample-customer-${_n2(i)}';
    final vendor = 'sample-vendor-${_letter(i % 4).toLowerCase()}';
    final dept = _depts[i % _depts.length];
    out
      ..add(
        FinTxn(
          id: 'sample-txn-sale-${_n2(i)}',
          voucher: VoucherType.sale,
          date: _daysBefore(30 - i),
          debitAccountId: 'ar',
          creditAccountId: 'sales_umrah',
          amountPkr: 200000,
          partyId: customer,
          dept: dept,
          description: 'SAMPLE sale ${_n2(i)}',
          refNo: 'MF-INV-991231-${_n4(i)}',
          createdBy: sampleStaffEmail(5),
          createdAt: _daysBefore(30 - i),
        ),
      )
      ..add(
        FinTxn(
          id: 'sample-txn-receipt-${_n2(i)}',
          voucher: VoucherType.receipt,
          date: _daysBefore(20 - i),
          debitAccountId: i.isEven ? 'bank' : 'cash',
          creditAccountId: 'ar',
          amountPkr: 100000,
          partyId: customer,
          dept: dept,
          description: 'SAMPLE receipt ${_n2(i)}',
          createdBy: sampleStaffEmail(5),
          createdAt: _daysBefore(20 - i),
        ),
      )
      ..add(
        FinTxn(
          id: 'sample-txn-bill-${_n2(i)}',
          voucher: VoucherType.bill,
          date: _daysBefore(25 - i),
          debitAccountId: 'cos_umrah',
          creditAccountId: 'ap',
          amountPkr: 150000,
          partyId: vendor,
          dept: dept,
          description: 'SAMPLE supplier bill ${_n2(i)}',
          createdBy: sampleStaffEmail(5),
          createdAt: _daysBefore(25 - i),
        ),
      )
      ..add(
        FinTxn(
          id: 'sample-txn-payment-${_n2(i)}',
          voucher: VoucherType.payment,
          date: _daysBefore(15 - i),
          debitAccountId: 'ap',
          creditAccountId: 'bank',
          amountPkr: 100000,
          partyId: vendor,
          dept: dept,
          description: 'SAMPLE supplier payment ${_n2(i)}',
          createdBy: sampleStaffEmail(5),
          createdAt: _daysBefore(15 - i),
        ),
      );
  }
  out.sort((a, b) => b.date.compareTo(a.date));
  return out;
}

/// Booking files (File Costing).
List<BookingFile> sampleBookingFiles() => [
  for (var i = 1; i <= 8; i++)
    BookingFile(
      id: 'sample-file-${_n2(i)}',
      fileNo: 'SAMPLE-FILE-${_n4(i)}',
      customerName: sampleCustomer(i),
      phone: kSamplePhone,
      dept: _depts[i % _depts.length],
      packageTitle: 'SAMPLE package',
      sellPkr: 300000,
      costs: [
        CostLine(
          description: 'SAMPLE hotel',
          vendor: 'SAMPLE Vendor ${_letter(i % 4)}',
          amountPkr: 150000,
        ),
        const CostLine(
          description: 'SAMPLE transfer',
          vendor: 'SAMPLE Vendor B',
          amountPkr: 50000,
        ),
      ],
      status: i % 3 == 0 ? 'closed' : 'open',
      createdAt: _daysBefore(i * 2),
    ),
];

/// Backend costs (Service Costing).
List<ServiceCost> sampleServiceCosts() => [
  for (var i = 0; i < 4; i++)
    ServiceCost(
      id: 'sample-cost-${_n2(i)}',
      linkedType: 'custom',
      linkedId: 'sample-cost-${_n2(i)}',
      label: 'SAMPLE cost ${_letter(i)}',
      costPkr: 50000 * (i + 1),
      items: const [CostLine(description: 'SAMPLE line', amountPkr: 50000)],
    ),
];

/// Finance sub-users (Finance Users).
List<FinanceUser> sampleFinanceUsers() => [
  FinanceUser(email: sampleStaffEmail(5), role: 'accountant'),
  FinanceUser(email: sampleStaffEmail(1), role: 'viewOnly'),
];

// ── Settings and content ──────────────────────────────────────────────

/// Website reviews (Website Content, first tab).
List<Review> sampleReviews() => [
  for (var i = 1; i <= 6; i++)
    Review(
      id: 'sample-review-${_n2(i)}',
      name: sampleCustomer(i),
      detail: 'SAMPLE ${_services[i % _services.length]}',
      quote:
          'SAMPLE review text ${_n2(i)}. Invented for the test '
          'harness.',
      stars: 4 + i % 2,
      order: i,
    ),
];

/// settings/pricing (Tax & Charges).
Map<String, dynamic> samplePricingSettings() => <String, dynamic>{
  'taxPct': 5,
  'discountPct': 0,
  'charges': <Map<String, dynamic>>[
    <String, dynamic>{'name': 'SAMPLE Service Fee', 'pct': 2},
    <String, dynamic>{'name': 'SAMPLE Bank Charges', 'pct': 1},
  ],
};

/// settings/docs (Document Branding).
Map<String, dynamic> sampleDocSettings() => <String, dynamic>{
  'terms': 'SAMPLE terms and conditions. Invented for the test harness.',
  'invoiceFooter': 'SAMPLE invoice footer',
  'receiptFooter': 'SAMPLE receipt footer',
  'signatureLabel': 'SAMPLE signature',
  'quotationTerms': 'SAMPLE quotation terms.',
  'quotationFooter': 'SAMPLE quotation footer',
  'quotationValidity': '3 days',
  'footerAddressLine': 'SAMPLE address line',
  'footerContactLine': 'SAMPLE contact line · $kSamplePhone',
};

/// settings/notifications (Twilio / WhatsApp Setup, Email & AI Setup).
/// Credentials stay unconfigured: no SID, no SMTP user, no key.
Map<String, dynamic> sampleNotificationSettings() => <String, dynamic>{
  'ceoWhatsApp': kSamplePhone,
  'twilioConfigured': false,
  'smtpConfigured': false,
  'aiConfigured': false,
};

/// settings/waTemplates (WhatsApp Templates): one edited template.
Map<String, dynamic> sampleWaTemplates() => <String, dynamic>{
  'events': <String, dynamic>{
    kNotificationEvents.first.id: <String, dynamic>{
      'template': 'SAMPLE template: {title} · {body} · {date}',
      'enabled': true,
    },
  },
};

/// vendorWaTemplates (Vendor WA Templates). The SIDs are all zeros.
List<Map<String, dynamic>> sampleVendorWaTemplates() => [
  <String, dynamic>{
    'id': 'sample-template-a',
    'name': 'SAMPLE new request',
    'service': '',
    'event': 'newRequest',
    'sid': 'HX00000000000000000000000000000000',
    'language': 'en',
    'enabled': true,
    'check': <String, dynamic>{'status': 'approved'},
  },
  <String, dynamic>{
    'id': 'sample-template-b',
    'name': 'SAMPLE quotation approved',
    'service': 'hotel',
    'event': 'quoteApproved',
    'sid': 'HX00000000000000000000000000000001',
    'language': 'en',
    'enabled': true,
    'check': <String, dynamic>{'status': 'pending'},
  },
  <String, dynamic>{
    'id': 'sample-template-c',
    'name': 'SAMPLE request cancelled',
    'service': '',
    'event': 'requestCancelled',
    'sid': 'HX00000000000000000000000000000002',
    'language': 'en',
    'enabled': false,
  },
];

/// emailLog tail (System Logs, first tab). `at` is an ISO string, as the
/// server writes it.
List<Map<String, dynamic>> sampleEmailLog() => [
  for (var i = 1; i <= 8; i++)
    <String, dynamic>{
      'id': 'sample-email-${_n2(i)}',
      'to': sampleCustomerEmail(i),
      'subject': 'SAMPLE subject ${_n2(i)}',
      'via': 'smtp',
      'at': kSampleAnchor
          .subtract(Duration(hours: i * 2))
          .toUtc()
          .toIso8601String(),
      'ok': i % 4 != 0,
      if (i % 4 == 0) 'error': 'SAMPLE delivery failure',
    },
];

// ── Quotations (composed frame, through ShotQuotationAdapter) ─────────

/// 40 quotations: more than one screen, for the S1 scroll defect.
List<QuotationRow> sampleQuotationRows() => [
  for (var i = 1; i <= kSampleLongList; i++)
    QuotationRow(
      number: 'MFLY-UMR-2099-${_n4(i)}',
      date: _daysBefore(i),
      customer: sampleCustomer(i),
      type: QuotationType.values[i % QuotationType.values.length],
      clientType: i % 4 == 0
          ? QuotationClientType.b2b
          : QuotationClientType.b2c,
      totalPax: 1 + i % 5,
      netTotalPkr: 100000.0 * (1 + i % 6),
      status: const [
        QuotationStatus.draft,
        QuotationStatus.sent,
        QuotationStatus.followUp,
        QuotationStatus.confirmed,
        QuotationStatus.partiallyPaid,
      ][i % 5],
      preparedBy: kDemoStaff.name,
    ),
];

/// 40 quotation-module bookings (the second tab; for S1's pictures).
List<AdminBooking> sampleQuotationBookings() => [
  for (var i = 1; i <= kSampleLongList; i++)
    AdminBooking(
      number: 'MFLY-BKG-2099-${_n4(i)}',
      quotationNo: 'MFLY-UMR-2099-${_n4(i)}',
      customer: sampleCustomer(i),
      type: QuotationType.umrahFullPackage,
      clientType: QuotationClientType.b2c,
      totalPax: 1 + i % 5,
      takeOff: _daysAfter(20 + i),
      returnDate: _daysAfter(34 + i),
      status: QuotationStatus.confirmed,
    ),
];

// ── The SAMPLE world ──────────────────────────────────────────────────

/// Every override the populated pictures use, for every section.
///
/// One coherent world rather than one set per section: the Dashboard,
/// the CRM and the ledgers then show the same invented business.
/// Visas has no fixture: its populated picture is the built-in list.
List<Override> samplePopulatedOverrides() => [
  leadsProvider.overrideWithValue(AsyncValue.data(sampleLeads())),
  activityProvider.overrideWithValue(AsyncValue.data(sampleActivity())),
  staffListProvider.overrideWithValue(AsyncValue.data(sampleStaff())),
  confirmedBookingsProvider.overrideWithValue(
    AsyncValue.data(sampleConfirmedBookings()),
  ),
  invoicesProvider.overrideWithValue(AsyncValue.data(sampleInvoices())),
  marketingPagesProvider.overrideWithValue(
    AsyncValue.data(sampleMarketingPages()),
  ),
  sheetConnectionsProvider.overrideWithValue(
    AsyncValue.data(sampleSheetConnections()),
  ),
  adminPackagesProvider.overrideWithValue(AsyncValue.data(samplePackages())),
  groupTicketsProvider.overrideWithValue(AsyncValue.data(sampleGroupTickets())),
  categoriesProvider.overrideWithValue(AsyncValue.data(sampleCategories())),
  servicesProvider.overrideWithValue(AsyncValue.data(sampleServiceItems())),
  rateOptionsProvider.overrideWithValue(AsyncValue.data(sampleRates())),
  hotelRequestsProvider.overrideWithValue(
    AsyncValue.data(sampleHotelRequests()),
  ),
  vendorsProvider.overrideWithValue(AsyncValue.data(sampleVendors())),
  defaultAccountsOverride(),
  partiesProvider.overrideWithValue(AsyncValue.data(sampleParties())),
  finTxnsProvider.overrideWithValue(AsyncValue.data(sampleFinTxns())),
  bookingFilesProvider.overrideWithValue(AsyncValue.data(sampleBookingFiles())),
  serviceCostsProvider.overrideWithValue(AsyncValue.data(sampleServiceCosts())),
  financeUsersProvider.overrideWithValue(AsyncValue.data(sampleFinanceUsers())),
  reviewsProvider.overrideWithValue(AsyncValue.data(sampleReviews())),
  pricingSettingsProvider.overrideWithValue(
    AsyncValue.data(samplePricingSettings()),
  ),
  docSettingsProvider.overrideWithValue(AsyncValue.data(sampleDocSettings())),
  notificationSettingsProvider.overrideWithValue(
    AsyncValue.data(sampleNotificationSettings()),
  ),
  waTemplatesProvider.overrideWithValue(AsyncValue.data(sampleWaTemplates())),
  vendorWaTemplatesProvider.overrideWithValue(
    AsyncValue.data(sampleVendorWaTemplates()),
  ),
  emailLogProvider.overrideWithValue(AsyncValue.data(sampleEmailLog())),
];

/// The same world by name, for the manifest's `overrides` column.
const kSamplePopulatedOverrideNames = <String>[
  'leadsProvider=SAMPLE(40)',
  'activityProvider=SAMPLE(12)',
  'staffListProvider=SAMPLE(7)',
  'confirmedBookingsProvider=SAMPLE(40)',
  'invoicesProvider=SAMPLE(40)',
  'marketingPagesProvider=SAMPLE(6)',
  'sheetConnectionsProvider=SAMPLE(4)',
  'adminPackagesProvider=SAMPLE(8)',
  'groupTicketsProvider=SAMPLE(8)',
  'categoriesProvider=SAMPLE(3)',
  'servicesProvider=SAMPLE(6)',
  'rateOptionsProvider=SAMPLE(6)',
  'hotelRequestsProvider=SAMPLE(12)',
  'vendorsProvider=SAMPLE(4)',
  'finAccountsProvider=data(kDefaultAccounts)',
  'partiesProvider=SAMPLE(10)',
  'finTxnsProvider=SAMPLE(24)',
  'bookingFilesProvider=SAMPLE(8)',
  'serviceCostsProvider=SAMPLE(4)',
  'financeUsersProvider=SAMPLE(2)',
  'reviewsProvider=SAMPLE(6)',
  'pricingSettingsProvider=SAMPLE',
  'docSettingsProvider=SAMPLE',
  'notificationSettingsProvider=SAMPLE',
  'waTemplatesProvider=SAMPLE',
  'vendorWaTemplatesProvider=SAMPLE(3)',
  'emailLogProvider=SAMPLE(8)',
];
