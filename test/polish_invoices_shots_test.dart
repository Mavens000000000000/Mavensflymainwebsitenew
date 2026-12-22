// Console polish audit, area 2 (22 Dec 2026): Invoices & Receipts,
// Quotations and Documents, every screen and dialog on a laptop (1280)
// and a phone (390; 360 where it matters). Each picture test also
// proves the screen lays out without overflow and that a dialog can be
// closed from a visible button.
//
// Pictures go to build/test-output/polish/area2/<screen>-<stage>-<width>.png
// where <stage> is POLISH_STAGE ('before' for the audit, 'after' by
// default). All data is made up: ZZ names, example.test addresses.
import 'dart:async';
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
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/document_vault.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/pilgrims.dart';
import 'package:mavensfly/data/quotation_agents.dart';
import 'package:mavensfly/data/quotation_link.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';
import 'package:mavensfly/features/admin/documents/document_library.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/invoice_duplicates_dialog.dart';
import 'package:mavensfly/features/admin/invoice_service_form.dart';
import 'package:mavensfly/features/admin/invoice_travel_details.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_masters.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/new_agent_dialog.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_agent_picker.dart';
import 'package:mavensfly/features/admin/quotation/quotation_confirm.dart';
import 'package:mavensfly/features/admin/quotation/quotation_conversion.dart';
import 'package:mavensfly/features/admin/quotation/quotation_detail.dart';
import 'package:mavensfly/features/admin/quotation/quotation_new_flow.dart';
import 'package:mavensfly/features/admin/quotation/quotation_pdf_actions.dart';
import 'package:mavensfly/features/admin/quotation/quotation_profit.dart';
import 'package:mavensfly/features/admin/quotation/quotation_to_invoice.dart';
import 'package:mavensfly/features/admin/receipt_edit_dialog.dart';
import 'package:mavensfly/features/admin/receive_payment_dialog.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart';
import 'package:mavensfly/features/admin/widgets/bulk_send_email_dialog.dart';
import 'package:mavensfly/features/admin/widgets/file_viewer.dart';
import 'package:mavensfly/features/admin/widgets/pdf_menu_button.dart';
import 'package:mavensfly/features/admin/widgets/send_email_dialog.dart';

import 'support/console_look.dart';
import 'support/made_up_days.dart';
import 'support/test_output.dart';

// ── Pictures ───────────────────────────────────────────────────────────

final _stage = Platform.environment['POLISH_STAGE'] ?? 'after';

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

Future<void> _shot(WidgetTester t, String screen, double width) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('polish/area2/$screen-$_stage-${width.toInt()}.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// The first layout fault (overflow, unbounded height) raised while the
/// screen was on show. Read after the picture is taken, so a broken
/// screen is still pictured and then reported.
void _noFaults(WidgetTester t, String where) {
  final fault = t.takeException();
  expect(fault, isNull, reason: '$where: $fault');
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

void _size(WidgetTester t, double width) {
  t.view.physicalSize = Size(width, width < 700 ? 844 : 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Widget _app(Widget home, {List overrides = const []}) =>
    ProviderScope(
      overrides: [...overrides],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: rootMessengerKey,
          navigatorKey: rootNavigatorKey,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          builder: consoleLookBuilder,
          home: home,
        ),
      ),
    );

/// A screen hosting a button that opens the dialog under test.
Widget _opener(void Function(BuildContext) open) => Scaffold(
    body: Builder(
        builder: (c) => Center(
            child: TextButton(
                key: const ValueKey('open'),
                onPressed: () => open(c),
                child: const Text('open')))));

Future<void> _open(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('open')));
  await _settle(t);
}

/// The dialog on show can be closed from a visible button.
void _expectClose(
    {List<String> labels = const [
      'Close', 'Cancel', 'Go back', 'Not yet', 'Done' //
    ]}) {
  final found = labels.any((l) => find.text(l).evaluate().isNotEmpty) ||
      find.byTooltip('Close').evaluate().isNotEmpty;
  expect(found, isTrue,
      reason: 'a visible Close/Cancel button or Close icon is needed');
}

// ── Made-up data ───────────────────────────────────────────────────────

const _ceo = StaffMember(
  email: 'zz.owner@example.test',
  name: 'ZZ Owner',
  department: Department.superAdmin,
  enabled: true,
);

const _agent = Party(
    id: 'ag1',
    name: 'ZZ Noor Travels',
    type: 'agent',
    code: 'AG-0001',
    phone: '+92 300 0000000',
    email: 'zz.noor@example.test');
const _customer = Party(
    id: 'cu1',
    name: 'ZZ Ahmed Test',
    type: 'customer',
    code: 'CU-0001',
    phone: '+92 300 0000001');
const _vendor = Party(
    id: 'vn1',
    name: 'ZZ Makkah Hotels Vendor',
    type: 'vendor',
    code: 'VN-0001',
    services: ['hotels', 'visas']);

final _invoice = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-20261220-0001',
  customerName: 'ZZ Ahmed Test',
  phone: '+92 300 0000001',
  email: 'zz.ahmed@example.test',
  dept: 'umrah',
  serviceCategory: 'Umrah package, 14 nights, quad room',
  items: const [
    InvoiceItem(
        title: 'Hotel · ZZ Makkah Towers · 7 nights · Quad · '
            '20 Dec 2026 to 27 Dec 2026 · 2 rooms',
        qty: 12,
        unitPkr: 1465000),
    InvoiceItem(
        title: 'Umrah visa · ZZ Ahmed Test · Passport ZZ0000001',
        unitPkr: 45000),
    InvoiceItem(
        title: 'Transport · Jeddah airport to Makkah hotel, Makkah to '
            'Madinah, Madinah to Madinah airport · GMC',
        unitPkr: 60000),
  ],
  discountPkr: 5000,
  paidPkr: 100000,
  status: 'partial',
  notes: 'Second instalment is due before the visa is applied for. The '
      'customer asked for rooms on the same floor and a late check-out on '
      'the Madinah leg; confirm both with the hotel desk before travel.',
  terms: 'Payment in full 10 days before departure.',
  createdAt: madeUpDay(-2, 9),
  paymentMethod: 'Bank Transfer',
  quotationNumber: 'MFLY-UMR-2026-0007',
  travel: {
    'hotel': [
      {
        'name': 'ZZ Makkah Towers',
        'city': 'Makkah',
        'checkIn': madeUpDate(-2),
        'checkOut': madeUpDate(5)
      }
    ],
  },
);

final _agentInvoice = InvoiceDoc(
  id: 'inv2',
  number: 'MF-INV-20261219-0002',
  partyType: 'b2b',
  agentId: 'ag1',
  customerName: 'ZZ Noor Travels',
  agencyName: 'ZZ Noor Travels',
  phone: '+92 300 0000000',
  dept: 'visas',
  items: const [
    InvoiceItem(title: 'Umrah visa · ZZ Bilal Test · ZZ0000002', unitPkr: 45000),
    InvoiceItem(title: 'Umrah visa · ZZ Sara Test · ZZ0000003', unitPkr: 45000),
  ],
  status: 'unpaid',
  createdAt: madeUpDay(-3, 11),
);

final _paidInvoice = InvoiceDoc(
  id: 'inv3',
  number: 'MF-INV-20261218-0003',
  customerName: 'ZZ Hira Test',
  phone: '+92 300 0000002',
  dept: 'ticketing',
  items: const [InvoiceItem(title: 'Air ticket · LHE-JED-LHE', unitPkr: 185000)],
  paidPkr: 185000,
  status: 'paid',
  paidAt: madeUpDay(-4, 15),
  paymentMethod: 'Cash',
  createdAt: madeUpDay(-4, 10),
);

final _receipt = InvoiceDoc(
  id: 'rcp3',
  number: 'MF-RCP-20261218-0003',
  kind: 'receipt',
  customerName: 'ZZ Hira Test',
  phone: '+92 300 0000002',
  dept: 'ticketing',
  items: const [InvoiceItem(title: 'Air ticket · LHE-JED-LHE', unitPkr: 185000)],
  paidPkr: 185000,
  status: 'paid',
  paidAt: madeUpDay(-4, 15),
  paymentMethod: 'Cash',
  relatedNumber: 'MF-INV-20261218-0003',
  createdAt: madeUpDay(-4, 15),
);

final _cancelled = InvoiceDoc(
  id: 'inv4',
  number: 'MF-INV-20261217-0004',
  customerName: 'ZZ Omar Test',
  phone: '+92 300 0000003',
  dept: 'hotels',
  items: const [InvoiceItem(title: 'Hotel · 3 nights', unitPkr: 90000)],
  status: 'cancelled',
  createdAt: madeUpDay(-5, 10),
);

final _sarInvoice = InvoiceDoc(
  id: 'inv5',
  number: 'MF-INV-20261216-0005',
  partyType: 'b2b',
  agentId: 'ag1',
  customerName: 'ZZ Noor Travels',
  agencyName: 'ZZ Noor Travels',
  phone: '+92 300 0000000',
  dept: 'hotels',
  items: const [
    InvoiceItem(title: 'Hotel · ZZ Madinah Palace · 4 nights', unitPkr: 77000, unitFx: 1000),
  ],
  status: 'unpaid',
  currency: 'SAR',
  fxRate: '77',
  totalFx: 1000,
  createdAt: madeUpDay(-6, 10),
);

final _docs = [
  _invoice, _agentInvoice, _paidInvoice, _receipt, _cancelled, _sarInvoice //
];

final _txns = [
  FinTxn(
    id: 't1',
    voucher: VoucherType.receipt,
    date: madeUpDay(-3),
    debitAccountId: kBankId,
    creditAccountId: 'accounts_receivable',
    amountPkr: 150000,
    partyId: 'ag1',
    refNo: 'JV-100',
    description: 'Payment received into bank, on account',
  ),
];

const _finAccounts = [
  FinAccount(id: kBankId, name: 'Bank', type: AccountType.asset, isCash: true),
  FinAccount(id: kCashId, name: 'Cash', type: AccountType.asset, isCash: true),
  FinAccount(
      id: 'accounts_receivable',
      name: 'Accounts Receivable',
      type: AccountType.asset),
];

class _EmailApi implements DocumentEmailApi {
  @override
  Future<Set<String>?> sentNumbers(DocEmailKind kind) async =>
      {_paidInvoice.number};

  @override
  Future<List<DocEmailRecord>?> history(DocEmailKind k, String n) async =>
      const [];

  @override
  Future<MailboxStatus?> mailboxes() async => (company: true, gmail: true);

  @override
  Future<void> send(DocumentEmailRequest request) async {}
}

class _Fx extends FxApi {
  const _Fx();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      currency == 'PKR'
          ? const FxStamp()
          : FxStamp(
              currency: currency,
              rate: '77',
              source: 'daily',
              canOverride: true);
}

class _CostWriter implements InvoiceCostWriter {
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async {}
}

VaultDoc _vaultDoc(String id, String name, String category, String status,
        {String link = 'MF-INV-20261220-0001'}) =>
    VaultDoc.fromMap({
      'id': id,
      'fileName': name,
      'mime': name.endsWith('.pdf') ? 'application/pdf' : 'image/jpeg',
      'size': 245000,
      'category': category,
      'categoryLabel': kDocCategories[category],
      'linkType': 'invoice',
      'linkId': link,
      'linkLabel': '$link · ZZ Ahmed Test',
      'partyName': 'ZZ Ahmed Test',
      'uploadedByName': 'ZZ Nida Test',
      'dept': 'accounts',
      'createdAt': madeUpStamp(-2, 9),
      'status': status,
      'statusLabel': status == 'uploaded' ? 'Uploaded' : 'Upload Pending',
      'canManage': true,
    });

class _Vault implements DocumentVaultApi {
  final docs = [
    _vaultDoc('d1', 'passport-zz0000001.jpg', 'passport', 'uploaded'),
    _vaultDoc('d2', 'MF-INV-20261220-0001.pdf', 'invoice', 'uploaded'),
    _vaultDoc('d3', 'payment-proof-bank.pdf', 'paymentProof', 'pending'),
  ];

  @override
  Future<({List<VaultDoc> docs, String next})> library(
          {String category = '',
          String status = '',
          String q = '',
          String from = '',
          String to = '',
          String before = '',
          bool archived = false}) async =>
      (docs: docs, next: '');

  @override
  Future<DriveStatus> drive() async => DriveStatus.fromMap({
        'configured': true,
        'connected': true,
        'canConnect': false,
        'state': 'ok',
        'pending': 0,
        'account': 'zz.drive@example.test',
        'usage': 2 * 1024 * 1024 * 1024,
        'limit': 15 * 1024 * 1024 * 1024,
      });

  @override
  Future<({List<VaultDoc> docs, DocSummary summary, int hidden})> forLink(
          DocLink link) async =>
      (
        docs: <VaultDoc>[],
        summary: const DocSummary('none', 'Not attached', 0),
        hidden: 0
      );

  @override
  Future<Map<String, DocSummary>> summaries(
          String linkType, List<String> ids) async =>
      {for (final id in ids) id: const DocSummary('none', 'Not attached', 0)};

  @override
  Future<({List<DocEvent> events, String next})> auditTrail(
          {String kind = '', String q = '', String before = ''}) async =>
      (
        events: [
          DocEvent.fromMap({
            'kind': 'file',
            'action': 'Downloaded',
            'refLabel': 'passport-zz0000001.jpg',
            'byName': 'ZZ Nida Test',
            'at': madeUpStamp(-2, 10),
          }),
        ],
        next: ''
      );

  @override
  Future<({List<VaultDoc> versions, List<DocEvent> events})> history(
          String id) async =>
      (versions: <VaultDoc>[], events: <DocEvent>[]);

  @override
  Future<Uint8List> content(String id, {bool download = false}) async =>
      Uint8List(0);

  @override
  Future<VaultDoc> action(String id, String op, {String reason = ''}) async =>
      docs.first;

  @override
  Future<String> connectDrive() async => '';

  @override
  Future<void> disconnectDrive() async {}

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
          void Function(double done)? onProgress}) async =>
      docs.first;

  @override
  Future<VaultDoc> retry(String id, PickedDoc file,
          {void Function(double done)? onProgress}) async =>
      docs.first;
}

List _invoiceOverrides({StaffMember me = _ceo}) => [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      invoicesProvider.overrideWith((ref) => Stream.value(_docs)),
      finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
      partiesProvider.overrideWith(
          (ref) => Stream.value(const [_agent, _customer, _vendor])),
      finAccountsProvider.overrideWith((ref) => Stream.value(_finAccounts)),
      docSettingsProvider.overrideWith((ref) => Stream.value(null)),
      paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
      documentEmailApiProvider.overrideWithValue(_EmailApi()),
      documentVaultProvider.overrideWithValue(_Vault()),
      fxApiProvider.overrideWithValue(const _Fx()),
      invoiceCostWriterProvider.overrideWithValue(_CostWriter()),
    ];

// ── Quotation fakes ────────────────────────────────────────────────────

QuotationRow _qRow(String number, QuotationStatus status,
        {String customer = 'ZZ Noor Travels',
        QuotationClientType client = QuotationClientType.b2b,
        String pdf = ''}) =>
    QuotationRow(
        number: number,
        date: madeUpDay(-21),
        customer: customer,
        type: QuotationType.umrahFullPackage,
        clientType: client,
        totalPax: 4,
        netTotalPkr: 500000,
        status: status,
        preparedBy: 'ZZ Sana Test',
        pdfUrl: pdf);

class _QAdapter extends UnconnectedQuotationAdapter {
  const _QAdapter();

  @override
  Future<List<QuotationRow>> listQuotations() async => [
        _qRow('MFLY-UMR-2026-0007', QuotationStatus.confirmed,
            pdf: 'https://drive.example.test/q7.pdf'),
        _qRow('MFLY-UMR-2026-0008', QuotationStatus.sent,
            customer: 'ZZ Ahmed Test', client: QuotationClientType.b2c),
        _qRow('MFLY-UMR-2026-0009', QuotationStatus.draft),
      ];

  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) async => [
        MasterRow(
            kind: kind,
            name: switch (kind) {
              MasterKind.hotel => 'ZZ Makkah Towers',
              MasterKind.visa => 'Umrah Visa',
              MasterKind.transport => 'Jeddah to Makkah',
              MasterKind.service => 'Ziyarat Madinah',
            },
            city: 'Makkah',
            stars: '5',
            roomType: 'Quad',
            duration: '30 days',
            route: 'JED-MAK',
            vehicle: 'GMC',
            rateB2CAdult: 450,
            rateB2BAdult: 420,
            basis: 'Per Room'),
      ];

  @override
  Future<List<AdminBooking>> listBookings() async => [
        AdminBooking(
            number: 'MFLY-BKG-2026-0003',
            quotationNo: 'MFLY-UMR-2026-0007',
            customer: 'ZZ Noor Travels',
            type: QuotationType.umrahFullPackage,
            clientType: QuotationClientType.b2b,
            totalPax: 4,
            takeOff: madeUpDay(-2),
            returnDate: madeUpDay(5),
            status: QuotationStatus.confirmed),
      ];
}

Map<String, dynamic> _qDetail({bool accounts = false, bool ceo = false}) => {
      'ok': true,
      'quotation': {
        'number': 'MFLY-UMR-2026-0007',
        'status': 'Confirmed',
        'customer': 'ZZ Noor Travels',
        'clientType': 'B2B',
        'date': madeUpDate(-21),
        'preparedBy': 'ZZ Sana Test',
        'netTotalPkr': 500000,
        'totalPax': 4,
        'agent': 'ZZ Noor Travels',
        'agentCode': 'AG-0001',
      },
      'lines': [
        {'key': 'h1', 'category': 'HOTEL', 'title': 'ZZ Makkah Towers, Quad'},
        {'key': 'v1', 'category': 'VISA', 'title': 'Umrah Visa, 30 days'},
      ],
      'badges': {
        'quotation': 'Confirmed',
        'invoice': 'Invoiced',
        'payment': 'Partially paid',
        'operations': 'Booked',
        if (accounts) 'vendor': 'Cost entered',
        if (accounts) 'posting': 'Accounts posted',
        if (accounts) 'reconciliation': 'Pending',
      },
      'invoices': [
        {
          'number': 'MF-INV-20261220-0001',
          'createdAt': madeUpStamp(-18, 5),
          'createdBy': 'zz.sana@example.test',
          'status': {
            'invoice': 'MF-INV-20261220-0001',
            'totalPkr': 500000,
            'paidPkr': 100000,
            'pendingPkr': 50000,
            'outstandingPkr': 400000,
            'badges': {'invoice': 'Accounts posted', 'payment': 'Partially paid'},
            if (accounts) 'costPkr': 0,
            if (accounts) 'profitPkr': 500000,
          },
        },
      ],
      'payments': [
        {
          'id': 'PS-1',
          'invoice': 'MF-INV-20261220-0001',
          'amountPkr': 50000,
          'paidOn': madeUpDate(-17),
          'method': 'Bank Transfer',
          'reference': 'TRX-9',
          'status': 'pending',
          'submittedByName': 'ZZ Sana Test',
        },
      ],
      'costs': accounts
          ? [
              {
                'id': 'QC-AAAA000001',
                'lineKey': 'h1',
                'lineTitle': 'ZZ Makkah Towers, Quad',
                'vendorId': 'V1',
                'vendorName': 'ZZ Makkah Hotels Vendor',
                'service': 'hotels',
                'currency': 'SAR',
                'amount': 4000,
                'rate': 75,
                'amountPkr': 300000,
                'status': 'entered',
                'reference': 'HCN-88',
                'enteredBy': 'ZZ Omar Test',
                'enteredAt': madeUpStamp(-17, 6),
              },
            ]
          : null,
      'vendors': accounts
          ? [
              {
                'vendor': 'ZZ Makkah Hotels Vendor',
                'enteredPkr': 300000,
                'postedPkr': 0,
                'entries': 1
              },
            ]
          : null,
      'booking': {
        'number': 'MFLY-BKG-2026-0003',
        'status': 'Confirmed',
        'voucherStatus': 'Not issued',
        'takeOff': madeUpDate(-2),
        'returnDate': madeUpDate(5),
        'services': [
          {
            'category': 'HOTEL',
            'service': 'ZZ Makkah Towers',
            'checkIn': madeUpDate(-2),
            'checkOut': madeUpDate(5),
            'confirmationNo': ''
          },
        ],
      },
      'emails': [
        {
          'at': madeUpStamp(-18, 6),
          'kind': 'invoice',
          'number': 'MF-INV-20261220-0001',
          'to': 'zz.noor@example.test',
          'by': 'ZZ Sana Test'
        },
      ],
      'timeline': [
        {
          'at': madeUpStamp(-21, 4),
          'what': 'Quotation: saved',
          'by': 'zz.sana@example.test',
          'dept': 'Sales',
          'ref': 'MFLY-UMR-2026-0007',
          'note': ''
        },
        {
          'at': madeUpStamp(-18, 5),
          'what': 'Invoice created',
          'by': 'zz.sana@example.test',
          'dept': 'Sales',
          'ref': 'MF-INV-20261220-0001',
          'note': 'Raised from the confirmed quotation at the agreed rate.'
        },
      ],
      if (ceo)
        'profit': {
          'invoicedPkr': 500000,
          'collectedPkr': 100000,
          'postedCostPkr': 200000,
          'waitingCostPkr': 300000,
          'profitPkr': 300000,
          'marginPct': 60,
          'expectedProfitPkr': 0,
          'state': 'Costs waiting',
        },
      'can': {
        'enterCost': accounts,
        'postCost': accounts,
        'invoice': true,
        'money': true
      },
    };

class _LinkApi implements QuotationLinkApi {
  _LinkApi({this.accounts = false, this.ceo = false});
  final bool accounts;
  final bool ceo;

  @override
  Future<({List<QuotationProfitRow> rows, QuotationProfit total, List<String> people})>
      profit({String from = '', String to = '', String by = ''}) async => (
            people: const ['ZZ Bilal Test', 'ZZ Sana Test'],
            rows: [
              (
                number: 'MFLY-UMR-2026-0007',
                customer: 'ZZ Noor Travels',
                date: madeUpDate(-21),
                preparedBy: 'ZZ Sana Test',
                invoiceNumber: 'MF-INV-20261220-0001',
                profit: const QuotationProfit(
                    invoicedPkr: 500000,
                    postedCostPkr: 200000,
                    profitPkr: 300000,
                    marginPct: 60,
                    state: 'Profit'),
              ),
              (
                number: 'MFLY-UMR-2026-0009',
                customer: 'ZZ Madinah Travel',
                date: madeUpDate(-20),
                preparedBy: 'ZZ Bilal Test',
                invoiceNumber: 'MF-INV-20261220-0009',
                profit: const QuotationProfit(
                    invoicedPkr: 100000,
                    postedCostPkr: 125000,
                    profitPkr: -25000,
                    marginPct: -25,
                    state: 'Loss'),
              ),
            ],
            total: const QuotationProfit(
                invoicedPkr: 600000,
                postedCostPkr: 325000,
                profitPkr: 275000,
                marginPct: 45.8,
                waitingCostPkr: 0),
          );

  @override
  Future<Map<String, QuotationBadges>> badges(List<String> numbers) async => {
        'MFLY-UMR-2026-0007': const QuotationBadges({
          'quotation': 'Confirmed',
          'invoice': 'Invoiced',
          'payment': 'Partially paid',
          'operations': 'Booked',
        }, invoiceNumber: 'MF-INV-20261220-0001'),
        'MFLY-UMR-2026-0008': const QuotationBadges({
          'quotation': 'Sent',
          'invoice': 'Not invoiced',
          'payment': 'No invoice',
          'operations': 'Not booked',
        }),
      }..removeWhere((k, _) => !numbers.contains(k));

  @override
  Future<QuotationDetail> detail(String number) async =>
      QuotationDetail.fromMap(_qDetail(accounts: accounts || ceo, ceo: ceo));

  @override
  Future<List<QuotationVendor>> vendors() async => const [
        (id: 'V1', name: 'ZZ Makkah Hotels Vendor', services: ['hotels']),
        (id: 'V2', name: 'ZZ Transport Vendor', services: <String>[]),
      ];

  @override
  Future<String> saveCost(
          {required String quotation,
          required String lineKey,
          required String vendorId,
          required String service,
          required String currency,
          required num amount,
          double rate = 1,
          String reference = '',
          String note = ''}) async =>
      'QC-NEW';

  @override
  Future<({bool posted, bool needsPosting})> costAction(
          String id, String action) async =>
      (posted: false, needsPosting: false);

  @override
  Future<List<QuotationWorkRow>> work() async => [
        (
          number: 'MFLY-UMR-2026-0007',
          customer: 'ZZ Noor Travels',
          type: 'UMR',
          date: madeUpDate(-21),
          takeOff: madeUpDate(-2),
          preparedBy: 'ZZ Sana Test',
          invoiceNumber: 'MF-INV-20261220-0001',
          badges: const QuotationBadges(
              {'invoice': 'Invoiced', 'vendor': 'Cost entered'}),
          lines: [
            (
              ref: const QuotationLineRef(
                  'k1', 'HOTEL', 'ZZ Makkah Towers', 'hotels'),
              costs: <QuotationCost>[],
            ),
          ],
          otherCosts: <QuotationCost>[],
        ),
      ];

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
              name: 'ZZ Sana Test',
              quotations: 2,
              sent: 1,
              confirmed: 1,
              invoiced: 1,
              quotedPkr: 590000,
              invoicedPkr: 500000,
              collectedPkr: 100000,
              conversionPct: 50),
        ],
        everyone: false,
      );
}

final _qAgents = [
  const QuotationAgent(
      id: 'ag1',
      name: 'ZZ Noor Travels',
      code: 'AG-0001',
      phone: '+92 300 0000000',
      city: 'Lahore'),
  const QuotationAgent(
      id: 'ag2', name: 'ZZ Gill Test Travel', code: 'AG-0002', city: 'Karachi'),
];

const _prefill = QuotationInvoicePrefill(
  partyType: 'b2b',
  customerName: 'ZZ Noor Travels',
  agencyName: 'ZZ Noor Travels',
  agentId: 'ag1',
  phone: '+92 300 0000000',
  email: 'zz.noor@example.test',
  dept: 'umrah',
  serviceCategory: 'Umrah Full Package',
  items: [
    InvoiceItem(title: 'Hotel · ZZ Makkah Towers · Quad · 7 nights', unitPkr: 330000),
    InvoiceItem(title: 'Umrah Visa · 4 travellers', unitPkr: 180000),
  ],
  discountPkr: 10000,
  notes: 'From quotation MFLY-UMR-2026-0007',
  subtotalPkr: 510000,
  totalPkr: 500000,
  quotationNetPkr: 500000,
);

List _quotationOverrides({bool accounts = false, bool ceo = false}) =>
    [
      quotationLinkApiProvider.overrideWithValue(_LinkApi(accounts: accounts, ceo: ceo)),
      invoicesProvider.overrideWith((ref) => Stream.value(_docs)),
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
    ];

final _booking = ConfirmedBooking(
  number: 'MF-BKG-0001',
  customerName: 'ZZ Noor Travels',
  phone: '+92 300 0000000',
  dept: 'sales',
  invoiceNumber: 'MF-INV-20261219-0002',
  travelStartAt: madeUpDay(19),
  components: const [
    BookingComponent(
        id: 'c1',
        kind: 'flight',
        fields: {'travellers': 'ZZ Bilal Test\nZZ Sara Test'}),
    BookingComponent(id: 'c2', kind: 'hotel'),
  ],
  pilgrims: const [
    Pilgrim(name: 'ZZ Bilal Test', passportNumber: 'ZZ0000002'),
    Pilgrim(name: 'ZZ Sara Test', passportNumber: 'ZZ0000003'),
    Pilgrim(name: 'ZZ Omar Test'),
  ],
);

// A real picture for the file viewer: the company mark from the assets.
final _png = File('assets/images/logo.png').readAsBytesSync();

final _pdf = Uint8List.fromList('%PDF-1.4 sample'.codeUnits);

// ── The tests ──────────────────────────────────────────────────────────

void main() {
  setUpAll(() async {
    await _loadFonts();
  });

  // The field moves from beside its invoice to under it where the window
  // gets as narrow as a phone: turned, resized or zoomed while a clerk is
  // typing, it lost the cursor and the next keys went nowhere.
  testWidgets('Receive payment: the share being typed keeps the cursor when '
      'the window crosses the phone width', (t) async {
    _size(t, 700);
    await t.pumpWidget(_app(
        _opener((c) => showCombinedReceipt(c, startWith: _agentInvoice)),
        overrides: _invoiceOverrides()));
    await _open(t);
    final share = find.byKey(const ValueKey('combined-share-inv2'));
    await t.ensureVisible(share);
    await t.enterText(share, '5,000');
    await t.pump();
    final number = find.text('MF-INV-20261219-0002');
    final places = <bool>[];
    for (final width in [700.0, 620.0, 700.0]) {
      _size(t, width);
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      final typing = t.state<EditableTextState>(
          find.descendant(of: share, matching: find.byType(EditableText)));
      expect(typing.widget.focusNode.hasFocus, isTrue, reason: 'at $width');
      expect(typing.textEditingValue.text, '5,000', reason: 'at $width');
      places.add(t.getRect(share).top > t.getRect(number).bottom);
    }
    expect(places, [false, true, false], reason: 'the field never moved');
    _noFaults(t, 'receive payment across the phone width');
  });

  group('Invoices & Receipts', () {
    // The price stood under the title up to 420 px only. On the big
    // iPhones it was beside it, and a hotel line was a thin column of
    // single words.
    for (final (width, text) in const [
      (360.0, 1.0), (390.0, 1.0), (430.0, 1.0), (440.0, 1.0), //
      (360.0, 1.3), (390.0, 1.3), (430.0, 1.3), //
    ]) {
      testWidgets('an invoice line has room for its words at $width, text at '
          '$text', (t) async {
        _size(t, width);
        t.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.pumpWidget(_app(const Scaffold(body: AdminInvoicesSection()),
            overrides: _invoiceOverrides()));
        await _settle(t);
        final open = find.descendant(
            of: find.byKey(ValueKey('phone-card-${_invoice.id}')),
            matching: find.text('Open'));
        await t.ensureVisible(open);
        await _settle(t);
        await t.tap(open);
        await _settle(t);
        for (final item in _invoice.items) {
          final title = find.descendant(
              of: find.byType(AlertDialog), matching: find.text(item.title));
          expect(t.getSize(title).width, greaterThan(200),
              reason: '"${item.title}" at $width');
          // And its price under it is all there, inside the window.
          final price = find.descendant(
              of: find.byKey(ValueKey('invoice-line-price-${item.title}')),
              matching: find.byType(RichText));
          final p = t.renderObject<RenderParagraph>(price);
          expect(p.size.width,
              greaterThan(p.getMaxIntrinsicWidth(double.infinity) - 1),
              reason: 'the price of "${item.title}" is cut at $width');
          expect(t.getRect(price).left,
              greaterThan(t.getRect(title).left - 1),
              reason: 'the price of "${item.title}" at $width');
        }
        await _shot(t, 'invoice-lines${text == 1 ? '' : '-large-text'}', width);
        _noFaults(t, 'invoice lines $width');
      });
    }

    for (final width in const [1280.0, 390.0, 360.0]) {
      testWidgets('invoice list lays out at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(const Scaffold(body: AdminInvoicesSection()),
            overrides: _invoiceOverrides()));
        await _settle(t);
        await _shot(t, 'invoices-list', width);
        _noFaults(t, 'invoice list $width');
        expect(find.text('Invoices & Receipts'), findsOneWidget);
        expect(find.text('New Invoice'), findsOneWidget);
      });
    }

    for (final width in const [1280.0, 390.0]) {
      testWidgets('invoice detail dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(const Scaffold(body: AdminInvoicesSection()),
            overrides: _invoiceOverrides()));
        await _settle(t);
        final open = find.byTooltip('Open').evaluate().isNotEmpty
            ? find.byTooltip('Open').first
            : find.text('Open').first;
        await t.ensureVisible(open);
        await _settle(t);
        await t.tap(open);
        await _settle(t);
        expect(find.text('Invoice'), findsWidgets);
        await _shot(t, 'invoice-detail', width);
        _noFaults(t, 'invoice detail $width');
        _expectClose();
        // The list opens with the newest invoice on top, and that is the
        // one opened here (SALES-E8: it used to be the oldest).
        final window = find.byType(AlertDialog);
        expect(find.descendant(of: window, matching: find.text(_invoice.number)),
            findsWidgets);
        // The status pill in the title reads like the list's.
        expect(find.text('partial'), findsNothing,
            reason: 'the title pill shows a lower-case raw status');
        expect(find.descendant(of: window, matching: find.text('PARTIAL')),
            findsOneWidget);
        // The icon tools share lines instead of stacking one per line.
        expect(find.byKey(const ValueKey('invoice-detail-tools')),
            findsOneWidget);
        final tools = t.getSize(find.byKey(const ValueKey('invoice-detail-tools')));
        expect(tools.height, lessThan(120),
            reason: 'the icon tools should take at most two lines');
        expect(find.byKey(const ValueKey('invoice-detail-actions')),
            findsOneWidget);
        // The DetailRow value keeps the invoice number on one line: on a
        // phone the label column gives way.
        final number = find.descendant(
            of: find.byType(DetailRow),
            matching: find.textContaining(RegExp(r'^MF-INV-\d{8}-\d{4}$')));
        expect(number, findsWidgets);
        expect(t.getSize(number.first).height, lessThan(24),
            reason: 'the number broke in two beside a 150 px label');
        // A line item's price is never broken across lines; on a phone
        // it sits under the title.
        for (final line in _invoice.items) {
          expect(
              t
                  .getSize(find
                      .byKey(ValueKey('invoice-line-price-${line.title}')))
                  .height,
              lessThan(24));
        }
        // The Status filter's choices read in sentence case, never the
        // raw status key (checked last: the picture comes first).
        await t.tap(find.text('Close'));
        await _settle(t);
        final status = find.byType(FilterDropdown<String>).at(1);
        await t.ensureVisible(status);
        await t.tap(status);
        await _settle(t);
        expect(find.text('Status: Unpaid'), findsOneWidget);
        expect(find.text('Status: unpaid'), findsNothing);
      });

      testWidgets('receipt detail dialog at $width', (t) async {
        _size(t, width);
        // Open the receipt through the invoice list's receipt filter.
        await t.pumpWidget(_app(const Scaffold(body: AdminInvoicesSection()),
            overrides: _invoiceOverrides()));
        await _settle(t);
        final type = find.byKey(const ValueKey('invoice-type-filter'));
        await t.ensureVisible(type);
        await t.tap(type);
        await _settle(t);
        await t.tap(find.text('Type: Receipts').last);
        await _settle(t);
        final open = find.byTooltip('Open').evaluate().isNotEmpty
            ? find.byTooltip('Open').first
            : find.text('Open').first;
        await t.ensureVisible(open);
        await _settle(t);
        await t.tap(open);
        await _settle(t);
        expect(find.text('Official Receipt'), findsOneWidget);
        await _shot(t, 'receipt-detail', width);
        _noFaults(t, 'receipt detail $width');
        _expectClose();
        // The title pill reads RECEIPT like the list, and the icon tools
        // share lines instead of stacking one per line.
        expect(
            find.descendant(
                of: find.byType(AlertDialog), matching: find.text('RECEIPT')),
            findsOneWidget);
        expect(find.text('receipt'), findsNothing);
        expect(find.byKey(const ValueKey('invoice-detail-tools')),
            findsOneWidget);
        expect(find.byKey(const ValueKey('receipt-detail-edit')),
            findsOneWidget);
      });

      testWidgets('invoice editor at $width', (t) async {
        _size(t, width);
        late ProviderContainer container;
        await t.pumpWidget(ProviderScope(
          overrides: [..._invoiceOverrides()],
          child: RepaintBoundary(
            key: const ValueKey('shot'),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              scaffoldMessengerKey: rootMessengerKey,
              theme: consoleTheme(ConsolePalette.light, AppTheme.console),
              builder: consoleLookBuilder,
              home: Scaffold(
                body: Builder(builder: (c) {
                  container = ProviderScope.containerOf(c);
                  return Center(
                      child: TextButton(
                          key: const ValueKey('open'),
                          onPressed: () => showInvoiceEditor(c, container,
                              existing: _invoice, partyType: 'b2c'),
                          child: const Text('open')));
                }),
              ),
            ),
          ),
        ));
        await _settle(t);
        await _open(t);
        await _shot(t, 'invoice-editor', width);
        _noFaults(t, 'invoice editor $width');
        _expectClose(labels: const ['Cancel']);
      });

      testWidgets('receive payment dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(_opener((c) => askInvoicePayment(c, _invoice)),
            overrides: _invoiceOverrides()));
        await _open(t);
        await _shot(t, 'receive-payment', width);
        _noFaults(t, 'receive payment $width');
        _expectClose();
      });

      testWidgets('receipt edit dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(_opener((c) => showDialog<void>(
            context: c,
            builder: (_) => ReceiptEditDialog(
                receipt: _receipt,
                load: () async => (
                      amountPkr: 185000,
                      totalPkr: 185000,
                      paidPkr: 185000,
                      fixed: null
                    ),
                save: (
                    {required amountPkr,
                    required method,
                    required paidAt,
                    required reference}) async {})))));
        await _open(t);
        await _shot(t, 'receipt-edit', width);
        _noFaults(t, 'receipt edit $width');
        _expectClose();
      });

      testWidgets('combined receipt dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            _opener((c) => showCombinedReceipt(c, startWith: _agentInvoice)),
            overrides: _invoiceOverrides()));
        await _open(t);
        await _shot(t, 'combined-receipt', width);
        _noFaults(t, 'combined receipt $width');
        _expectClose();
        // The invoice number is never broken mid-word beside the field.
        final number = find.text('MF-INV-20261219-0002');
        expect(number, findsOneWidget);
        expect(t.getSize(number).height, lessThan(24));
      });

      testWidgets('excess allocation dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            _opener((c) => showExcessAllocation(c, _agentInvoice)),
            overrides: _invoiceOverrides()));
        await _open(t);
        await _shot(t, 'excess-allocation', width);
        _noFaults(t, 'excess allocation $width');
        _expectClose();
      });

      testWidgets('shared numbers dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(_opener((c) => showInvoiceDuplicates(c,
            load: () async => [
                  {
                    'number': 'MF-INV-20261210-0002',
                    'invoices': [
                      {
                        'id': 'r1',
                        'partyType': 'b2c',
                        'customerName': 'ZZ Ahmed Test',
                        'totalPkr': 300000,
                        'status': 'unpaid',
                        'createdAt': madeUpStamp(-12, 6),
                        'createdBy': 'zz.sana@example.test',
                        'postingRef': '',
                        'hasSale': false
                      },
                      {
                        'id': 'MF-INV-20261210-0002',
                        'partyType': 'b2b',
                        'customerName': 'ZZ Noor Travels',
                        'totalPkr': 45000,
                        'status': 'unpaid',
                        'createdAt': madeUpStamp(-12, 7),
                        'createdBy': 'zz.nida@example.test',
                        'postingRef': 'MF-PST-20261210-0001',
                        'hasSale': true
                      },
                    ],
                    'entries': [
                      {
                        'id': 'e1',
                        'voucher': 'sale',
                        'amountPkr': 45000,
                        'date': madeUpDate(-12),
                        'partyName': 'ZZ Noor Travels',
                        'description': 'Umrah visa · ZZ Bilal Test',
                        'invoiceId': 'MF-INV-20261210-0002',
                      }
                    ],
                  }
                ]))));
        await _open(t);
        await _shot(t, 'shared-numbers', width);
        _noFaults(t, 'shared numbers $width');
        _expectClose();
        expect(find.textContaining('null'), findsNothing,
            reason: 'a missing field must not print as null');
        expect(find.textContaining('· Unpaid ·'), findsWidgets);
      });

      testWidgets('invoice costs dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(_opener((c) => showInvoiceCosts(c, _invoice)),
            overrides: _invoiceOverrides()));
        await _open(t);
        await _shot(t, 'invoice-costs', width);
        _noFaults(t, 'invoice costs $width');
        _expectClose();
        final blurb = find.textContaining('Cost every service on this invoice');
        expect(blurb, findsOneWidget);
        expect(t.getSize(blurb).width, greaterThan(200),
            reason: 'the sentence sat one letter to a line beside the button');
      });

      testWidgets('service form (visa) at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            _opener((c) => showInvoiceServiceForm(c, InvoiceService.visa,
                airports: const [], customerName: 'ZZ Ahmed Test')),
            overrides: _invoiceOverrides()));
        await _open(t);
        await _shot(t, 'service-form-visa', width);
        _noFaults(t, 'service form $width');
        _expectClose();
      });

      testWidgets('bill travellers dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            _opener((c) => showDialog<void>(
                context: c,
                builder: (_) => BillTravellersDialog(
                    booking: _booking, invoice: _agentInvoice))),
            overrides: _invoiceOverrides()));
        await _open(t);
        await _shot(t, 'bill-travellers', width);
        _noFaults(t, 'bill travellers $width');
        _expectClose();
      });

      testWidgets('travel details editor at $width', (t) async {
        _size(t, width);
        final travel = travelDraft(_invoice.travel);
        await t.pumpWidget(_app(Scaffold(
            body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: InvoiceTravelDetails(travel: travel)))));
        await _settle(t);
        await _shot(t, 'travel-details', width);
        _noFaults(t, 'travel details $width');
      });
    }
  });

  group('Quotations', () {
    for (final width in const [1280.0, 390.0, 360.0]) {
      testWidgets('quotation list at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            Scaffold(
                body: AdminQuotationList(
                    viewer: _ceo,
                    adapter: const _QAdapter(),
                    linkApi: _LinkApi())),
            overrides: _quotationOverrides()));
        await _settle(t);
        await _shot(t, 'quotation-list', width);
        _noFaults(t, 'quotation list $width');
        expect(find.textContaining('MFLY-UMR-2026-0007'), findsWidgets);
      });
    }

    for (final width in const [1280.0, 390.0]) {
      testWidgets('bookings & vouchers tab at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            Scaffold(
                body: AdminQuotationBookings(
                    viewer: _ceo, adapter: const _QAdapter())),
            overrides: _quotationOverrides()));
        await _settle(t);
        await _shot(t, 'quotation-bookings', width);
        _noFaults(t, 'bookings tab $width');
        expect(find.text('Issue voucher'), findsOneWidget);
        expect(find.text('Open quotation'), findsOneWidget);
        expect(find.text('Costs and progress'), findsOneWidget);
        // The buttons print in the console's typeface, not the browser's
        // default: a bare TextStyle(fontSize: 12.5) had dropped the family.
        final issue = t.widget<FilledButton>(find.ancestor(
            of: find.text('Issue voucher'),
            matching: find.byType(FilledButton)));
        expect(issue.style?.textStyle?.resolve(const {})?.fontFamily,
            isNotNull);
        if (width < 640) {
          // On a phone card the buttons wrap; nothing scales them down.
          expect(
              find.ancestor(
                  of: find.text('Issue voucher'),
                  matching: find.byType(FittedBox)),
              findsNothing,
              reason: 'the row buttons must not be scaled down');
        }
      });

      testWidgets('masters screen at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            Scaffold(
                body: AdminQuotationMasters(
                    viewer: _ceo, adapter: const _QAdapter())),
            overrides: _quotationOverrides()));
        await _settle(t);
        await _shot(t, 'quotation-masters', width);
        _noFaults(t, 'masters $width');
        expect(find.textContaining('1 row in this system'), findsOneWidget);
        expect(find.textContaining('1 rows'), findsNothing);
      });

      testWidgets('quotation builder at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            Scaffold(
                body: AdminQuotationBuilder(
                    viewer: _ceo,
                    header: QuotationHeader(
                        customer: 'ZZ Ahmed Test',
                        contact: '+92 300 0000001',
                        adults: 2,
                        takeOff: madeUpDay(-2),
                        returnDate: madeUpDay(5),
                        preparedBy: 'ZZ Owner'),
                    adapter: const _QAdapter(),
                    loadAgents: () async => _qAgents)),
            overrides: _quotationOverrides()));
        await _settle(t);
        await _shot(t, 'quotation-builder', width);
        _noFaults(t, 'builder $width');
        final typeName = find.byWidgetPredicate((w) =>
            w is Text && w.data == 'Umrah Full Package' && w.maxLines == 2);
        expect(typeName, findsOneWidget,
            reason: 'the quotation type name must be allowed two lines');
      });

      testWidgets('quotation detail at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            _opener((c) => showQuotationDetail(c, 'MFLY-UMR-2026-0007')),
            overrides: _quotationOverrides(ceo: true)));
        await _open(t);
        await _shot(t, 'quotation-detail', width);
        _noFaults(t, 'quotation detail $width');
        _expectClose();
      });

      testWidgets('confirm quotation dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            _opener((c) => showConfirmQuotation(c,
                number: 'MFLY-UMR-2026-0007',
                prefill: _prefill,
                confirm: (n, p) async => const QuotationConfirmResult(
                    invoiceNumber: 'MF-INV-20261220-0001', existing: false))),
            overrides: _quotationOverrides()));
        await _open(t);
        await _shot(t, 'quotation-confirm', width);
        _noFaults(t, 'confirm $width');
        _expectClose();
      });

      testWidgets('new quotation flow at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            _opener((c) => showNewQuotationFlow(c,
                viewer: _ceo, loadAgents: () async => _qAgents)),
            overrides: _quotationOverrides()));
        await _open(t);
        await _shot(t, 'quotation-new-flow', width);
        _noFaults(t, 'new flow $width');
        _expectClose();
      });

      testWidgets('new agent dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(_opener((c) => showNewAgentDialog(c,
            prefillName: 'ZZ New Agency',
            create: (
                    {required String name,
                    String phone = '',
                    String email = '',
                    String city = '',
                    String company = ''}) async =>
                QuotationAgent(name: name, id: 'new')))));
        await _open(t);
        await _shot(t, 'new-agent', width);
        _noFaults(t, 'new agent $width');
        _expectClose();
      });

      testWidgets('quotation PDF actions at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(Scaffold(
            body: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: const [
                  QuotationPdfActions(
                      number: 'MFLY-UMR-2026-0007',
                      customer: 'ZZ Noor Travels',
                      pdfUrl: 'https://drive.example.test/q7.pdf'),
                  SizedBox(height: 16),
                  QuotationPdfActions(
                      number: 'MFLY-UMR-2026-0008',
                      customer: 'ZZ Ahmed Test',
                      pdfUrl: 'https://drive.example.test/q8.pdf',
                      compact: true),
                ])))));
        await _settle(t);
        await _shot(t, 'quotation-pdf-actions', width);
        _noFaults(t, 'pdf actions $width');
      });
    }

    testWidgets('vendor costs to post (work) dialog at 1280', (t) async {
      _size(t, 1280);
      await t.pumpWidget(_app(_opener((c) => showQuotationWork(c)),
          overrides: _quotationOverrides(accounts: true)));
      await _open(t);
      await _shot(t, 'quotation-work', 1280);
      _noFaults(t, 'work 1280');
      _expectClose();
    });

    testWidgets('quotation profit dialog at 1280', (t) async {
      _size(t, 1280);
      await t.pumpWidget(_app(_opener((c) => showQuotationProfit(c)),
          overrides: _quotationOverrides(ceo: true)));
      await _open(t);
      await _shot(t, 'quotation-profit', 1280);
      _noFaults(t, 'profit 1280');
      _expectClose();
    });

    testWidgets('quotation conversion (sales performance) at 1280',
        (t) async {
      _size(t, 1280);
      await t.pumpWidget(_app(
          _opener((c) => showQuotationConversion(c)),
          overrides: _quotationOverrides(ceo: true)));
      await _open(t);
      await _shot(t, 'quotation-conversion', 1280);
      _noFaults(t, 'conversion 1280');
      _expectClose();
    });

    testWidgets('agent picker at 1280', (t) async {
      _size(t, 1280);
      await t.pumpWidget(_app(Scaffold(
          body: Padding(
              padding: const EdgeInsets.all(16),
              child: QuotationAgentPicker(
                  agentId: '',
                  agentName: '',
                  agentCode: '',
                  onPicked: (_) {},
                  onCleared: () {},
                  loadAgents: () async => _qAgents)))));
      await _settle(t);
      await _shot(t, 'quotation-agent-picker', 1280);
      _noFaults(t, 'agent picker 1280');
    });
  });

  group('Shared rows', () {
    for (final width in const [1280.0, 390.0, 280.0]) {
      testWidgets('DetailRow lays out inside IntrinsicWidth at $width',
          (t) async {
        _size(t, width);
        await t.pumpWidget(_app(const Scaffold(
            body: Padding(
                padding: EdgeInsets.all(16),
                child: IntrinsicWidth(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  DetailRow('Number', 'MF-INV-20261220-0001'),
                  DetailRow('Customer name', 'ZZ Ahmed Test'),
                ]))))));
        await _settle(t);
        _noFaults(t, 'DetailRow in IntrinsicWidth $width');
        final label = t.getTopLeft(find.text('Number'));
        final value = t.getTopLeft(find.text('MF-INV-20261220-0001'));
        if (width < 300) {
          // The smallest phones: the label sits above the value.
          expect(value.dy, greaterThan(label.dy));
        } else {
          // Side by side: 96 px for the label on a phone, 150 on a laptop
          // and in the desktop quick-view panel.
          expect(value.dy, label.dy);
          expect(value.dx - label.dx, width < 420 ? 96 : 150);
        }
      });
    }
  });

  group('Documents', () {
    for (final width in const [1280.0, 390.0]) {
      testWidgets('document library at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(const Scaffold(body: DocumentLibraryScreen()),
            overrides: [
              documentVaultProvider.overrideWithValue(_Vault()),
              staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
            ]));
        await _settle(t);
        await _shot(t, 'document-library', width);
        _noFaults(t, 'document library $width');
        expect(find.textContaining('passport-zz0000001.jpg'), findsWidgets);
        expect(find.text('2.0 GB of 15.0 GB used'), findsOneWidget);
        expect(find.textContaining('ZZ Ahmed Test · ZZ Ahmed Test'),
            findsNothing,
            reason: 'the party is said once on a row');
        // The file name may take two lines on a phone, one on a laptop.
        expect(t.widget<Text>(find.text('passport-zz0000001.jpg')).maxLines,
            width < 640 ? 2 : 1);
        // The audit trail: on a phone the time, the name and the words
        // stack; on a laptop they share a line.
        await t.tap(find.byKey(const ValueKey('doc-trail')));
        await _settle(t);
        await _shot(t, 'document-trail', width);
        _noFaults(t, 'document trail $width');
        final who = t.getTopLeft(find.text('ZZ Nida Test').first).dy;
        final what =
            t.getTopLeft(find.textContaining('Downloaded: passport').first).dy;
        if (width < 640) {
          expect(what, greaterThan(who));
        } else {
          expect(what, who);
        }
      });

      testWidgets('send by email dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            _opener((c) => showSendDocumentEmail(c,
                kind: DocEmailKind.invoice,
                number: 'MF-INV-20261220-0001',
                to: 'zz.ahmed@example.test',
                customerName: 'ZZ Ahmed Test',
                amountText: 'PKR 440,000',
                dueText: 'PKR 340,000',
                buildPdf: () async => _pdf)),
            overrides: [documentEmailApiProvider.overrideWithValue(_EmailApi())]));
        await _open(t);
        await _shot(t, 'send-email', width);
        _noFaults(t, 'send email $width');
        _expectClose();
        final scroll = find
            .descendant(
                of: find.byType(AlertDialog),
                matching: find.byType(SingleChildScrollView))
            .first;
        final label = find.text('To *');
        expect(label, findsOneWidget);
        expect(t.getTopLeft(label).dy,
            greaterThanOrEqualTo(t.getTopLeft(scroll).dy),
            reason: 'the To label was clipped by the scroll view');
      });

      testWidgets('bulk send by email dialog at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(
            _opener((c) => showBulkSendEmail(c, [
                  BulkEmailItem(
                      kind: DocEmailKind.invoice,
                      number: 'MF-INV-20261220-0001',
                      to: 'zz.ahmed@example.test',
                      customerName: 'ZZ Ahmed Test',
                      amountText: 'PKR 440,000',
                      dueText: 'PKR 340,000',
                      buildPdf: () async => _pdf),
                  BulkEmailItem(
                      kind: DocEmailKind.invoice,
                      number: 'MF-INV-20261219-0002',
                      to: '',
                      customerName: 'ZZ Noor Travels',
                      amountText: 'PKR 90,000',
                      dueText: 'PKR 90,000',
                      buildPdf: () async => _pdf),
                ])),
            overrides: [documentEmailApiProvider.overrideWithValue(_EmailApi())]));
        await _open(t);
        await _shot(t, 'bulk-send-email', width);
        _noFaults(t, 'bulk send $width');
        _expectClose();
      });

      testWidgets('file viewer (picture) at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(_opener((c) => showFileViewer(c,
            name: 'passport-zz0000001.png',
            bytes: _png,
            onWhatsApp: () async {}))));
        await _open(t);
        await _shot(t, 'file-viewer', width);
        _noFaults(t, 'file viewer $width');
        _expectClose();
      });

      testWidgets('file ready sheet at $width', (t) async {
        _size(t, width);
        await t.pumpWidget(_app(_opener((c) => showDialog<void>(
            context: c,
            builder: (_) => FileReadySheet(
                bytes: _pdf,
                name: 'MF-INV-20261220-0001.pdf',
                mime: 'application/pdf',
                shareText: 'Invoice MF-INV-20261220-0001')))));
        await _open(t);
        await _shot(t, 'file-ready-sheet', width);
        _noFaults(t, 'file ready $width');
        _expectClose();
      });
    }

    testWidgets('PDF menu button open at 1280', (t) async {
      _size(t, 1280);
      await t.pumpWidget(_app(Scaffold(
          body: Center(
              child: PdfMenuButton(
                  title: 'Statement', bytes: () async => _pdf)))));
      await _settle(t);
      await t.tap(find.byType(PdfMenuButton));
      await _settle(t);
      await _shot(t, 'pdf-menu-button', 1280);
      _noFaults(t, 'pdf menu 1280');
      expect(find.text('Download PDF'), findsOneWidget);
    });
  });
}
