// What a vendor reads on the papers we send him: his statement on the
// screen, in Excel and as a PDF. No passport, birth date, nationality or
// gender, never our own selling rate, never the customer's account, and
// every traveller by name (review of the 22 December release: PP-1, PP-2,
// PP-3, PP-9, PP-10, PP-11 and MONEY-4). The voucher of his bill keeps
// the customer, the booking and the passports the owner asked for on
// 19 December, but never what we charge (PP-8).
//
// Every line is made by the app's own writer and every cost is posted by
// its own poster; the statement is the real screen, and the files are the
// ones its own buttons hand over.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';
import 'package:mavensfly/core/utils/format.dart' show moneyPkr;
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/pilgrims.dart';
import 'package:mavensfly/data/pricing_basis.dart';
import 'package:mavensfly/data/service_entry_types.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show showVoucherDetail, voucherDetailLines;
import 'package:mavensfly/features/admin/admin_invoices.dart' as invoices;
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart'
    show InvoiceCostWriter, postServiceCostLinks;
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_to_invoice.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart' as bookings;

const _vendor = Party(id: 'VE-1', name: 'ZZ Test Desk', type: 'vendor');

/// The papers staff hand over, caught where the browser would take them.
class _Papers extends FileHandOver {
  final files = <String, Uint8List>{};
  @override
  bool get needsFreshTap => false;
  @override
  Future<void> download(Uint8List bytes, String name, String mime) async =>
      files[name.split('.').last] = bytes;
}

class _Ledger implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(_stored(txn));
}

/// [txn] as the ledger gives it back: one document for each reference.
FinTxn _stored(FinTxn txn) =>
    FinTxn.fromMap(costDocId(txn.refNo), txn.toMap());

InvoiceDoc _invoice(String n, List<InvoiceItem> items) => InvoiceDoc(
      id: 'id-$n',
      number: 'MF-INV-$n',
      customerName: 'Sample Agency',
      phone: '',
      dept: 'umrah',
      partyType: 'b2b',
      bookingNumber: 'MF-BKG-1',
      createdBy: 'staff@example.test',
      items: items,
    );

/// The cost of every line of [inv], as the invoice form posts it: SAR 470
/// for each of [persons], or for the vehicle of a transport line.
Future<List<FinTxn>> _costs(InvoiceDoc inv, {int persons = 2}) async {
  final ledger = _Ledger();
  for (var i = 0; i < inv.items.length; i++) {
    final vehicle = isTransportLine(inv.items[i]);
    final units = vehicle ? 1 : persons;
    await postServiceCostLinks(
      writer: ledger,
      invoice: inv,
      invoiceId: inv.id,
      costs: [
        (
          link: (
            vendorId: _vendor.id,
            vendorName: _vendor.name,
            service: costServiceForLine(inv.items[i].title, fallback: 'visas'),
            currency: 'SAR',
            fxAmount: 470 * units,
            fxRate: 77.0,
            amountPkr: 470 * units * 77,
            persons: units,
            perPersonFx: 470,
            perPersonPkr: 470 * 77,
            perVehicle: vehicle,
            working: '',
          ),
          lineIndex: i,
        ),
      ],
      existingTxns: ledger.posted,
      by: 'acc@example.test',
      approved: true,
      now: DateTime(2026, 12, 22, 9, i),
    );
  }
  return ledger.posted;
}

/// Invoices › Add travellers.
InvoiceItem _addTravellers(String name, String passport) => InvoiceItem(
      title: invoices.travellerLineTitle('Umrah visa', name, passport),
      unitPkr: 50050,
      details: [
        ItemDetail('Traveller', name),
        if (passport.isNotEmpty) ItemDetail('Passport no.', passport),
        const ItemDetail('Gender', 'Male'),
        const ItemDetail('Date of birth', '1990-02-03'),
        const ItemDetail('Nationality', 'Pakistani'),
        const ItemDetail('Passport expiry', '2031-01-01'),
      ],
    );

/// Bookings › Bill travellers.
InvoiceItem _billTravellers(String name, String passport) =>
    bookings.travellerInvoiceLines(
        'Visa',
        [
          Pilgrim(
              name: name,
              passportNumber: passport,
              passportExpiry: '2031-02-02',
              gender: 'Female'),
        ],
        unitPkr: 50050).single;

/// Posting Center › Add entry › Visa.
InvoiceItem _addEntry(String name, String passport) {
  final type = kBuiltInEntryTypes.firstWhere((t) => t.id == 'visa');
  final values = {
    'name': name,
    'passport': passport,
    'nationality': 'Pakistani',
    'passportExpiry': '2031-03-03',
    'visaType': 'Umrah visa',
    'country': 'Saudi Arabia',
    'travelDate': '2026-12-28',
  };
  return InvoiceItem(
      title: entrySummary(type, values),
      unitPkr: 50050,
      details: [
        for (final d in entryDetails(type, values)) ItemDetail(d.l, d.v),
        const ItemDetail('Priced at', 'SAR 650 at ROE 77'),
        ItemDetail('Additional charges', moneyPkr(1500)),
        ItemDetail('Discount', moneyPkr(500)),
      ]);
}

/// A line from Service Rate Management: its rate and ROE are facts of the
/// line, in the words of the rate itself.
final _fromRates = InvoiceItem(
    title: 'Umrah visa 90 days',
    qty: 2,
    unitPkr: 53900,
    details: [
      ItemDetail(
          'Rate',
          '${priceBreakdown(700, pricingBasis('person'), const {
                'persons': 2,
              }, 'SAR')} (per person)'),
      const ItemDetail('ROE', '1 SAR = PKR 77'),
    ]);

/// A confirmed quotation: hotel, visa, transport and another service, each
/// at the rate the customer pays (SAR 666, 555, 444 and 333).
final _quotation = _quoted();

/// With its transport in rupees the invoice is in rupees, and every riyal
/// line of it says its price a second time, as a fact ("Priced in SAR").
List<InvoiceItem> _quoted(
        {String transportIn = 'SAR',
        String hotel = 'Sample Hotel',
        String route = 'JED to Makkah'}) =>
    quotationToInvoicePrefill(
  QuotationDraft(
    type: QuotationType.umrahFullPackage,
    clientType: QuotationClientType.b2b,
    header: const QuotationHeader(customer: 'Sample Agency', contact: ''),
    hotels: [
      HotelLine(
        city: 'Makkah',
        hotel: hotel,
        roomType: 'Double',
        rooms: 2,
        pax: 4,
        checkIn: DateTime(2026, 12, 24),
        checkOut: DateTime(2026, 12, 29),
        rateSar: 666,
        basis: RateBasis.perRoom,
        extraBeds: 1,
        extraBedRatePerNightSar: 51,
      ),
    ],
    visas: const [
      VisaLine(
          visaType: 'Umrah visa', category: 'Adult', pax: 2, rateSar: 555),
    ],
    transport: [
      TransportLine(
          service: 'Airport transfer',
          route: route,
          vehicle: 'GMC',
          qty: 1,
          rate: 444,
          currency: transportIn),
    ],
    services: const [
      ServiceLine(service: 'Guide', details: 'Ziyarat', qty: 2, rate: 333),
    ],
    payments: const [],
    roe: 77,
    discountType: DiscountType.none,
    discountValue: null,
    theme: DocumentTheme.premium,
    language: DocumentLanguage.english,
    preparedBy: 'Test',
  ),
  quotationNo: 'MFLY-UMR-2026-0001',
).items;

/// The service form's visa for the travellers typed or picked in its box.
InvoiceItem _visaForm(String names) => visaLine(
    visaType: 'Umrah Visa',
    country: 'Saudi Arabia',
    travellers: names.split('\n').length,
    travellerNames: names,
    feePkr: 50050);

/// The service form's transfer with two passengers ticked.
final _transportForm = transportLine(
    route: 'JED to Makkah',
    vehicle: 'GMC',
    persons: 2,
    passengers: 'Test Traveller Six · Passport ZZ1000006 · Male\n'
        'Test Traveller Seven · Passport ZZ1000007 · Female',
    ratePkr: 30000);

/// The service form's hotel, priced per person.
final _hotelForm = hotelLine(
    hotel: 'Sample Hotel',
    city: 'Makkah',
    checkIn: DateTime(2026, 12, 24),
    checkOut: DateTime(2026, 12, 29),
    guests: 4,
    ratePerNightPkr: 12000,
    mode: HotelRateMode.perPerson);

/// A booking's hotel, sold per room per night.
final _bookingHotel = bookings
    .bookingInvoiceLines(ConfirmedBooking(number: 'MF-BKG-1', components: [
  BookingComponent(
      id: 'c1',
      kind: 'hotel',
      startAt: DateTime.utc(2026, 12, 24),
      endAt: DateTime.utc(2026, 12, 29),
      sellPkr: 300000,
      fields: const {
        'hotelName': 'Sample Hotel',
        'city': 'Makkah',
        'sellBasis_basis': 'roomNight',
        'sellBasis_rooms': '2',
        'sellBasis_nights': '5',
        'sellBasis_qty': '10',
        'sellBasis_rate': '30000',
        'sellBasis_calc': 'PKR 30,000 × 2 rooms × 5 nights = PKR 300,000',
      }),
]));

/// A booking's visa: its form puts the nationality in the line's title.
/// Priced by age it is one line for the adult and one for the child, and
/// only the first of them carries the facts.
List<InvoiceItem> _bookingVisa({bool byAge = false, bool riyals = false}) =>
    bookings
        .bookingInvoiceLines(ConfirmedBooking(number: 'MF-BKG-1', components: [
      BookingComponent(
          id: 'c1',
          kind: 'visa',
          pax: 1,
          sellPkr: byAge ? 80000 : 50050,
          fields: {
            'visaType': 'Umrah',
            'country': 'Saudi Arabia',
            'nationality': 'Pakistani',
            'passportNumber': 'ZZ1000008',
            'passportExpiry': '2031-04-04',
            'travellers': 'Test Traveller Eight · Passport ZZ1000008 · Male',
            if (riyals) ...{
              'sellCurrency': 'SAR',
              'sellRate': '77',
              'sellFx': '650',
            },
            if (byAge) ...{
              'sellBasis_basis': kPaxTypeBasis.id,
              for (final ((n, rate, _, _), many, price) in [
                (kPaxTypes[0], '1', '50000'),
                (kPaxTypes[1], '1', '30000'),
              ]) ...{'sellBasis_$n': many, 'sellBasis_$rate': price},
            },
          }),
    ]));

Future<_Papers> _statement(
    WidgetTester t, List<InvoiceDoc> loaded, List<FinTxn> txns) async {
  final papers = _Papers();
  fileHandOver = papers;
  addTearDown(() => fileHandOver = const FileHandOver());
  t.view.physicalSize = const Size(1500, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
          email: 'ceo@example.test',
          name: 'CEO',
          department: Department.superAdmin))),
      finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_vendor])),
      invoicesProvider.overrideWith((ref) => Stream.value(loaded)),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: const MaterialApp(
        home: Scaffold(body: StatementBody(fixedParty: _vendor))),
  ));
  await t.pumpAndSettle();
  for (final button in ['Excel', 'Download statement']) {
    await t.runAsync(() async {
      await t.tap(find.text(button));
      await Future<void>.delayed(const Duration(seconds: 3));
    });
    await t.pumpAndSettle(const Duration(seconds: 1));
  }
  expect(papers.files.keys, unorderedEquals(['xlsx', 'pdf']));
  expect(t.takeException(), isNull);
  return papers;
}

/// The voucher of [txn] as "Print voucher" in its own window hands it over.
Future<_Papers> _voucher(WidgetTester t, FinTxn txn, List<InvoiceDoc> loaded,
    List<FinTxn> txns) async {
  final papers = _Papers();
  fileHandOver = papers;
  addTearDown(() => fileHandOver = const FileHandOver());
  t.view.physicalSize = const Size(1500, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
          email: 'ceo@example.test',
          name: 'CEO',
          department: Department.superAdmin))),
      finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_vendor])),
      invoicesProvider.overrideWith((ref) => Stream.value(loaded)),
      finAccountsProvider.overrideWith((ref) => Stream.value(const [])),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () => showVoucherDetail(context, txn),
                    child: const Text('Open'))))),
  ));
  await t.pumpAndSettle();
  await t.tap(find.text('Open'));
  await t.pumpAndSettle();
  await t.runAsync(() async {
    await t.tap(find.byKey(const ValueKey('voucher-detail-download')));
    await Future<void>.delayed(const Duration(seconds: 2));
  });
  await t.pumpAndSettle(const Duration(seconds: 1));
  expect(papers.files.keys, ['pdf']);
  expect(t.takeException(), isNull);
  return papers;
}

/// The Details of every entry in the Excel file, by its reference.
Map<String, String> _excel(_Papers p) => {
      for (final row in readXlsxRows(p.files['xlsx']!))
        if (row.length > 3 && row[2].contains('-COST-')) row[2]: row[3],
    };

/// The words of the PDF on one line, or null where pdftotext is missing.
String? _pdf(_Papers p) {
  final f = File('${Directory.systemTemp.path}/vendor-papers-words.pdf')
    ..writeAsBytesSync(p.files['pdf']!);
  try {
    final r = Process.runSync('pdftotext', ['-raw', f.path, '-']);
    return r.exitCode == 0
        ? '${r.stdout}'.replaceAll(RegExp(r'\s+'), ' ')
        : null;
  } catch (_) {
    return null;
  } finally {
    f.deleteSync();
  }
}

/// The service line of an entry's Details. The Excel file writes the
/// lines of a cell side by side, two spaces around the dot between them.
String _service(String details) => details.split('  ·  ')[1];

void main() {
  testWidgets('no passport, nationality, birth date or gender from the '
      "line's title", (t) async {
    final docs = [
      _invoice('A', [_addTravellers('Test Traveller One', 'ZZ1000001')]),
      _invoice('B', [_billTravellers('Test Traveller Two', 'ZZ1000002')]),
      _invoice('C', [_addEntry('Test Traveller Three', 'ZZ1000003')]),
      _invoice('H', _bookingVisa()),
      _invoice('I', _bookingVisa(byAge: true)),
    ];
    final papers = await _statement(
        t, docs, [for (final d in docs) ...await _costs(d, persons: 1)]);
    final excel = _excel(papers);
    expect(_service(excel['MF-INV-A-COST-1']!),
        'Umrah visa — Test Traveller One');
    expect(_service(excel['MF-INV-B-COST-1']!), 'Visa — Test Traveller Two');
    expect(_service(excel['MF-INV-C-COST-1']!), 'Visa: Test Traveller Three');
    expect(_service(excel['MF-INV-H-COST-1']!),
        'Visa — Umrah, Saudi Arabia · 1 traveller — Test Traveller Eight');
    expect(_service(excel['MF-INV-I-COST-2']!),
        'Visa — Umrah, Saudi Arabia · 1 child (per child)');
    final pdf = _pdf(papers);
    for (final paper in [excel.values.join('\n'), ?pdf]) {
      for (final leak in [
        'ZZ100000', 'Passport', 'Pakistani', '2031-', '1990-', 'Male',
        'Female', 'Priced',
      ]) {
        expect(paper, isNot(contains(leak)), reason: leak);
      }
    }
  });

  testWidgets('Bill travellers, its box filled from the Traveller Register: '
      'the vendor reads the name alone', (t) async {
    // "Pick from Traveller Register" writes each person's whole record on
    // one row, and Bill travellers makes the row the title of his line.
    const picked = [
      TravellerDraft(
          name: 'Test Traveller Eight',
          passportNumber: 'ZZ1000008',
          passportExpiry: '2031-01-01',
          dateOfBirth: '1990-02-03',
          nationality: 'Pakistani',
          gender: 'Male'),
      TravellerDraft(
          name: 'Test Traveller Nine',
          passportNumber: 'ZZ1000009',
          nationality: 'Pakistani'),
    ];
    final booking = ConfirmedBooking(number: 'MF-BKG-1', components: [
      BookingComponent(id: 'c1', kind: 'visa', fields: {
        'visaType': 'Umrah',
        'country': 'Saudi Arabia',
        'travellers': [for (final p in picked) p.detailLine].join('\n'),
      }),
    ]);
    t.view.physicalSize = const Size(1500, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    bookings.BillPick? billed;
    await t.pumpWidget(ProviderScope(
      child: MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                      onPressed: () async => billed =
                          await showDialog<bookings.BillPick>(
                              context: context,
                              builder: (_) => bookings.BillTravellersDialog(
                                  booking: booking, invoice: null)),
                      child: const Text('Bill'))))),
    ));
    await t.tap(find.text('Bill'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('bill-price')), '50050');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('bill-continue')));
    await t.pumpAndSettle();
    expect(billed!.lines.first.title, 'Visa · ${picked.first.detailLine}');
    // The next screen is another page: nothing of this one stays.
    await t.pumpWidget(const SizedBox());

    final doc = _invoice('REG', billed!.lines);
    final txns = await _costs(doc, persons: 1);
    final papers = await _statement(t, [doc], txns);
    final excel = _excel(papers);
    expect(_service(excel['MF-INV-REG-COST-1']!),
        'Visa — Test Traveller Eight');
    expect(
        _service(excel['MF-INV-REG-COST-2']!), 'Visa — Test Traveller Nine');
    expect([for (final x in txns) costPassengerNames(x, [doc])],
        ['Test Traveller Eight', 'Test Traveller Nine']);
    for (final paper in [excel.values.join('\n'), ?_pdf(papers)]) {
      for (final leak in ['ZZ100', 'Passport', 'Male', 'Pakistani', '1990']) {
        expect(paper, isNot(contains(leak)), reason: leak);
      }
      expect(paper, contains('Test Traveller Nine'));
    }
  });

  testWidgets('never the rate we sell at, on any line of a quotation',
      (t) async {
    final doc = _invoice('Q', _quotation);
    final papers = await _statement(t, [doc], await _costs(doc));
    final excel = _excel(papers);
    expect([for (var n = 1; n <= 4; n++) _service(excel['MF-INV-Q-COST-$n']!)], [
      'Hotel: Sample Hotel (Makkah, Double) - 5 nights x 2 rooms (4 pax) '
          '+ 1 extra beds',
      'Visa: Umrah visa - Adult x 2',
      'Transport: Airport transfer - JED to Makkah - GMC x 1',
      'Service: Guide - Ziyarat x 2',
    ]);
    // His own cost stands as it was entered.
    expect(
        excel['MF-INV-Q-COST-2'],
        endsWith('Cost: SAR 470 per person × 2 persons = SAR 940 at 77 '
            '= PKR 72,380'));
    final pdf = _pdf(papers);
    for (final paper in [excel.values.join('\n'), ?pdf]) {
      for (final leak in ['@ SAR', '666', '555', '444', '333', 'SAR 51']) {
        expect(paper, isNot(contains(leak)), reason: leak);
      }
      expect(paper, contains('SAR 470 per person × 2 persons'));
    }
  });

  testWidgets('the PDF says of a bill what the screen says, every traveller '
      'by name', (t) async {
    final docs = [
      _invoice('E', [
        _visaForm('Test Traveller One · Passport ZZ1000001 · Male\n'
            'Test Traveller Two · Passport ZZ1000002 · Female\n'
            'Test Traveller Three · Passport ZZ1000003 · Male'),
      ]),
      _invoice('G', [_transportForm]),
      _invoice('H', _bookingVisa()),
      _invoice('A', [_addTravellers('Test Traveller Four', 'ZZ1000004')]),
    ];
    final papers = await _statement(
        t, docs, [for (final d in docs) ...await _costs(d, persons: 3)]);
    final pdf = _pdf(papers);
    if (pdf == null) return markTestSkipped('pdftotext is not installed');
    for (final MapEntry(key: ref, value: details) in _excel(papers).entries) {
      final [_, service, cost] = details.split('  ·  ');
      expect(pdf, contains('$service. '), reason: ref);
      expect(pdf, contains('$cost.'), reason: ref);
    }
    expect(pdf, contains('— Test Traveller One, Test Traveller Two, '
        'Test Traveller Three.'));
    expect(pdf, isNot(contains('for one traveller')));
    expect(pdf, isNot(contains('the guests')));
  });

  test('the sentence of a bill: its service, then his cost', () {
    (String, String) told(List<String> details) =>
        statementEntryNarrative(details.join('\n'),
            voucherLabel: 'Vendor Bill',
            amount: 72380,
            partyName: 'ZZ Test Desk');
    const head = 'Vendor bill MF-INV-E-COST-1 · Against invoice MF-INV-E';
    const cost = 'Cost: SAR 470 per person × 2 persons = SAR 940 at 77 '
        '= PKR 72,380';
    expect(
        told([
          head,
          'Visa — Umrah Visa · Saudi Arabia — Test Traveller One, '
              'Test Traveller Two',
          cost,
        ]),
        (
          'Visa',
          'Visa — Umrah Visa · Saudi Arabia — Test Traveller One, '
              'Test Traveller Two. $cost.'
        ));
    expect(told([head, 'Visa: Umrah visa - Adult x 2', cost]),
        ('Visa', 'Visa: Umrah visa - Adult x 2. $cost.'));
    // One bill for two lines of the invoice.
    expect(
        told([head, 'Hotel — Sample Hotel, Makkah', 'Visa — Umrah Visa', cost]),
        (
          'Hotel · Visa',
          'Hotel — Sample Hotel, Makkah. Visa — Umrah Visa. $cost.'
        ));
    // The invoice is not loaded: the service is the heading, said once.
    expect(told([head, 'Visa', cost]), ('Visa', '$cost.'));
    expect(
        told([
          'Reversal of vendor bill MF-INV-E-COST-1 · Against invoice MF-INV-E',
          'Visa',
          cost,
        ]),
        ('Reversal — Visa', '$cost.'));
    // What staff wrote on a bill of their own stands as it was written, and
    // an entry with nothing written stays empty.
    expect(told(['Vendor bill for the December group']).$2,
        'Vendor bill for the December group.');
    expect(told(['']), ('Vendor Bill', ''));
  });

  testWidgets('a bill whose invoice is not in the loaded list is told from '
      'the bill alone, never by its raw text', (t) async {
    // The screens hold the newest 250 invoices and receipts; the statement
    // opens on all time.
    final docs = [
      _invoice('OLD', [_addTravellers('Test Traveller One', 'ZZ1000001')]),
      _invoice('OLDQ', _quotation),
    ];
    final txns = [for (final d in docs) ...await _costs(d)];
    // A bill from before the working was written, and one taken back.
    final total = buildCostBill(
        invoice: _invoice('OLDT', [_quotation.first]),
        n: 1,
        vendorId: _vendor.id,
        vendorName: _vendor.name,
        service: 'hotels',
        amountPkr: 240000,
        by: 'acc@example.test',
        approved: true,
        now: DateTime(2026, 12, 22, 10),
        note: costLineTag(0, _quotation.first.title));
    final papers = await _statement(t, const [], [...txns, total]);
    final excel = _excel(papers);
    String bill(String ref, String service, String cost) =>
        'Vendor bill $ref · Against invoice ${ref.split('-COST-').first}'
        '  ·  $service  ·  Cost: $cost';
    const forTwo =
        'SAR 470 per person × 2 persons = SAR 940 at 77 = PKR 72,380';
    expect(excel, {
      'MF-INV-OLD-COST-1': bill('MF-INV-OLD-COST-1', 'Visa', forTwo),
      'MF-INV-OLDQ-COST-1': bill('MF-INV-OLDQ-COST-1', 'Hotel', forTwo),
      'MF-INV-OLDQ-COST-2': bill('MF-INV-OLDQ-COST-2', 'Visa', forTwo),
      'MF-INV-OLDQ-COST-3': bill('MF-INV-OLDQ-COST-3', 'Transport',
          'SAR 470 per vehicle × 1 vehicle = SAR 470 at 77 = PKR 36,190'),
      'MF-INV-OLDQ-COST-4': bill('MF-INV-OLDQ-COST-4', 'Transport', forTwo),
      'MF-INV-OLDT-COST-1':
          bill('MF-INV-OLDT-COST-1', 'Hotel', 'PKR 240,000'),
    });
    final pdf = _pdf(papers);
    for (final paper in [excel.values.join('\n'), ?pdf]) {
      for (final leak in [
        'Sample Agency', 'Customer', 'MF-BKG-1', 'Cost of invoice', 'Line 1',
        'ZZ100000', 'Passport', '@ SAR', '555', '666',
      ]) {
        expect(paper, isNot(contains(leak)), reason: leak);
      }
      expect(paper, contains(forTwo));
      expect(paper, contains('PKR 240,000'));
    }
  });

  test('a cost taken back is told from its own entry in the same way', () {
    final inv = _invoice('OLD', [_quotation[1]]);
    final bill = buildCostBill(
        invoice: inv,
        n: 1,
        vendorId: _vendor.id,
        vendorName: _vendor.name,
        service: 'visas',
        amountPkr: 72380,
        by: 'acc@example.test',
        approved: true,
        now: DateTime(2026, 12, 22),
        currency: 'SAR',
        fxAmount: 940,
        fxRate: 77,
        note: '${costLineTag(0, inv.items.single.title)} — '
            'Customer Sample Agency');
    final back = buildCostReversal(bill,
        by: 'acc@example.test', approved: true, now: DateTime(2026, 12, 23));
    for (final (loaded, service) in [
      (const <InvoiceDoc>[], 'Visa'),
      ([inv], 'Visa: Umrah visa - Adult x 2'),
    ]) {
      expect(statementEntryDetails(back, loaded, fallback: 'Journal'), [
        'Reversal of vendor bill MF-INV-OLD-COST-1 · Against invoice '
            'MF-INV-OLD',
        service,
        'Cost: SAR 940 at 77 = PKR 72,380',
      ]);
    }
    // Only a cost bill is told so: what was written on any other entry is
    // what stands.
    final own = FinTxn(
        voucher: VoucherType.bill,
        date: DateTime(2026, 12, 22),
        debitAccountId: 'cos_hotels',
        creditAccountId: 'ap',
        amountPkr: 5000,
        partyId: _vendor.id,
        refNo: 'MF-VCH-1',
        description: 'Late check-out, room 12');
    expect(statementEntryDetails(own, const [], fallback: 'Vendor Bill'),
        ['Late check-out, room 12']);
  });

  testWidgets('every traveller by name, and a passport typed with a name in '
      'any form stays off', (t) async {
    // The form's box asks for "names and passport numbers"; only its hint
    // shows the dot.
    final typed = _visaForm('Test Traveller One - ZZ1000001\n'
        'Test Traveller Two ZZ1000002\n'
        'Test Traveller Three, Passport ZZ1000003\n'
        'Test Traveller Four (ZZ1000004)\n'
        'Test Traveller Five · Passport ZZ1000005 · Male');
    // "Type the travellers" wants a comma; without one the passport is
    // taken as part of the name, and so stands in the line's title too.
    final [dash, digits] = invoices.parseTypedTravellers(
        'Test Traveller Eight - ZZ1000008\nTest Traveller Nine 123456789');
    final docs = [
      _invoice('F', [typed]),
      _invoice('G', [_transportForm]),
      _invoice('J', [_addTravellers(dash.name, dash.passport)]),
      _invoice('K', [_addEntry(digits.name, 'ZZ1000009')]),
    ];
    final txns = [for (final d in docs) ...await _costs(d, persons: 1)];
    final papers = await _statement(t, docs, txns);
    final excel = _excel(papers);
    expect(
        _service(excel['MF-INV-F-COST-1']!),
        'Visa — Umrah Visa · Saudi Arabia — Test Traveller One, '
        'Test Traveller Two, Test Traveller Three, Test Traveller Four, '
        'Test Traveller Five');
    expect(
        _service(excel['MF-INV-G-COST-1']!),
        'Transport — JED to Makkah · GMC — Test Traveller Six, '
        'Test Traveller Seven');
    expect(_service(excel['MF-INV-J-COST-1']!),
        'Umrah visa — Test Traveller Eight');
    expect(_service(excel['MF-INV-K-COST-1']!), 'Visa: Test Traveller Nine');
    // The Passenger column of the screen says the same names.
    expect([for (final x in txns) costPassengerNames(x, docs)], [
      'Test Traveller One, Test Traveller Two, Test Traveller Three, '
          'Test Traveller Four, Test Traveller Five',
      'Test Traveller Six, Test Traveller Seven',
      'Test Traveller Eight',
      'Test Traveller Nine',
    ]);
    for (final paper in [excel.values.join('\n'), ?_pdf(papers)]) {
      for (final leak in ['ZZ100', '123456789', 'Passport', 'Male']) {
        expect(paper, isNot(contains(leak)), reason: leak);
      }
    }
  });

  testWidgets('the voucher of his bill: all the desk wants on it, and never '
      'what we charge', (t) async {
    final docs = [
      _invoice('R', _quoted(transportIn: 'PKR')),
      _invoice('C', [_addEntry('Test Traveller Three', 'ZZ1000003')]),
      _invoice('S', [_fromRates]),
      _invoice('H', _bookingVisa(riyals: true)),
      _invoice('A', [_addTravellers('Test Traveller One', 'ZZ1000001')]),
      _invoice('F', [_hotelForm]),
      _invoice('P', _bookingHotel),
    ];
    final txns = [for (final d in docs) ...await _costs(d)];
    final bills = {for (final x in txns) x.refNo: x};
    final visa = bills['MF-INV-R-COST-2']!;
    final back = _stored(buildCostReversal(visa,
        by: 'acc@example.test', approved: true, now: DateTime(2026, 12, 23)));
    // As a cost taken back was written before 19 December.
    final oldBack = _stored(FinTxn(
        voucher: VoucherType.journal,
        date: DateTime(2026, 12, 18),
        debitAccountId: kAccountsPayableId,
        creditAccountId: visa.debitAccountId,
        amountPkr: visa.amountPkr,
        partyId: visa.partyId,
        invoiceId: visa.invoiceId,
        description: 'Reversal of ${visa.refNo}',
        refNo: costReversalRef(visa.refNo),
        currency: 'SAR',
        fxRate: 77,
        amountFx: 940));
    List<String> details(FinTxn x) => voucherDetailLines(x, docs, txns: txns);

    // What the customer's invoice says of the line and this voucher does
    // not: our prices, and nothing else.
    Set<String> leftOff(String ref) {
      final line = costLineIndexOf(bills[ref]!.description)!;
      final item = linkedInvoiceOf(bills[ref]!, docs)!.items[line];
      final paper = details(bills[ref]!);
      return {
        for (final row in item.detailRows)
          if (!paper.contains('   $row')) row.split(': ').first,
      };
    }

    expect({for (final ref in bills.keys) ref: leftOff(ref)}, {
      'MF-INV-R-COST-1': {'Priced in SAR'},
      'MF-INV-R-COST-2': {'Priced in SAR', 'Calculation'},
      'MF-INV-R-COST-3': <String>{},
      'MF-INV-R-COST-4': {'Priced in SAR', 'Calculation'},
      'MF-INV-C-COST-1': {'Priced at', 'Additional charges', 'Discount'},
      'MF-INV-S-COST-1': {'Rate', 'ROE'},
      'MF-INV-H-COST-1': {'Rate of exchange'},
      'MF-INV-A-COST-1': <String>{},
      'MF-INV-F-COST-1': {'Calculation'},
      'MF-INV-P-COST-1': {'Calculation'},
    });
    // How a service is counted is no price.
    expect(details(bills['MF-INV-F-COST-1']!),
        contains('   Rate basis: Per person per night'));
    expect(details(bills['MF-INV-P-COST-1']!),
        contains('   Priced: 2 rooms × 5 nights, per room per night'));

    const prices = [
      '@ SAR', '@ PKR', 'Priced at', 'Priced in', 'Additional charges',
      'Discount', 'Rate:', 'Rate of exchange', 'ROE', //
      '666', '555', '444', '333', '650', '700', '1,110', '12,000', '30,000',
    ];
    const stays = ['Customer: Sample Agency', 'Booking: MF-BKG-1'];
    for (final x in [...txns, back, oldBack]) {
      final paper = details(x).join('\n');
      for (final price in prices) {
        expect(paper, isNot(contains(price)), reason: '${x.refNo}: $price');
      }
      expect(paper, stringContainsInOrder(stays), reason: x.refNo);
    }
    expect(details(txns.first),
        contains('Hotel: Sample Hotel (Makkah, Double) - 5 nights x 2 rooms '
            '(4 pax) + 1 extra beds'));
    for (final x in [visa, back, oldBack]) {
      expect(details(x), contains('Visa: Umrah visa - Adult x 2'));
    }
    // The owner's wish of 19 December: the whole register record.
    expect(
        details(bills['MF-INV-A-COST-1']!),
        containsAllInOrder([
          'Umrah visa · Test Traveller One · Passport ZZ1000001',
          '   Traveller: Test Traveller One',
          '   Passport no.: ZZ1000001',
          '   Gender: Male',
          '   Date of birth: 1990-02-03',
        ]));

    // The paper itself, with the entry's own words under Particulars.
    const cost = 'SAR 470 per person × 2 persons = SAR 940 at 77 '
        '= PKR 72,380';
    for (final x in [visa, back, oldBack]) {
      final all = [...txns, if (x.refNo.endsWith('-REV')) x];
      final paper = _pdf(await _voucher(t, x, docs, all));
      if (paper == null) return markTestSkipped('pdftotext is not installed');
      for (final price in prices) {
        expect(paper, isNot(contains(price)), reason: '${x.refNo}: $price');
      }
      expect(paper, stringContainsInOrder(stays));
      expect(
          paper,
          contains('Cost of invoice MF-INV-R — Visa — ZZ Test Desk — Line 2: '
              'Visa: Umrah visa - Adult x 2 — $cost — Booking MF-BKG-1 — '
              'Customer Sample Agency'),
          reason: x.refNo);
      expect(paper, contains('Calculation: $cost'));
    }
  });

  testWidgets('the voucher of an old bill never says what we charge, also '
      'when a route or a hotel was typed with a long dash', (t) async {
    // Before the working was written, a bill ended with its line's title.
    final doc = _invoice(
        'D', _quoted(hotel: 'Sample — Hotel', route: 'Jeddah — Makkah'));
    FinTxn old(int i, String service, {String more = ''}) =>
        _stored(buildCostBill(
            invoice: doc,
            n: i + 1,
            vendorId: _vendor.id,
            vendorName: _vendor.name,
            service: service,
            amountPkr: 36190,
            by: 'acc@example.test',
            approved: true,
            now: DateTime(2026, 11, 1),
            note: '${costLineTag(i, doc.items[i].title)}$more'));
    final transfer = old(2, 'transport');
    expect(doc.items[2].title, endsWith('Jeddah — Makkah - GMC x 1 @ SAR 444'));
    expect(costEntryWords(transfer),
        endsWith('Airport transfer - Jeddah — Makkah - GMC x 1'));
    expect(
        costEntryWords(old(0, 'hotels')),
        endsWith('Hotel: Sample — Hotel (Makkah, Double) - 5 nights x 2 rooms '
            '(4 pax) + 1 extra beds'));
    // A hotel line names its other count in brackets before our rate
    // ("x 2 rooms (4 pax) @ SAR 666", "x 4 pax (2 rooms) @ SAR 666"): the
    // rate stays off an old bill's voucher behind either shape.
    for (final qty in ['x 2 rooms (4 pax)', 'x 4 pax (2 rooms)']) {
      final bill = FinTxn(
          voucher: VoucherType.bill,
          date: DateTime(2026, 11, 1),
          debitAccountId: 'cos_hotels',
          creditAccountId: kAccountsPayableId,
          amountPkr: 36190,
          partyId: _vendor.id,
          invoiceId: doc.id,
          description: 'Cost of invoice MF-INV-D — Hotel — ZZ Test Desk — '
              'Line 1: Hotel: Sample — Hotel (Makkah, Double) - 5 nights '
              '$qty @ SAR 666 + 1 extra beds @ SAR 51/night — Booking '
              'MF-BKG-1',
          refNo: 'MF-INV-D-COST-9');
      expect(
          costEntryWords(bill),
          'Cost of invoice MF-INV-D — Hotel — ZZ Test Desk — Line 1: Hotel: '
          'Sample — Hotel (Makkah, Double) - 5 nights $qty + 1 extra beds — '
          'Booking MF-BKG-1',
          reason: qty);
    }
    // His own rate, and what staff wrote behind, stay as they were written.
    const working = 'SAR 300 per vehicle × 1 vehicle = SAR 300 at 77 '
        '= PKR 23,100';
    expect(costEntryWords(old(2, 'transport', more: ' — $working')),
        endsWith('Jeddah — Makkah - GMC x 1 — $working'));
    const note = ' — HCN12345 — 5 rooms @ SAR 94 — Booking MF-BKG-1';
    expect(costEntryWords(old(1, 'visas', more: note)),
        endsWith('Visa: Umrah visa - Adult x 2$note'));

    final paper = _pdf(await _voucher(t, transfer, [doc], [transfer]));
    if (paper == null) return markTestSkipped('pdftotext is not installed');
    expect(paper, contains('Jeddah — Makkah - GMC x 1'));
    expect(paper, isNot(contains('444')));
    expect(paper, isNot(contains('@ SAR')));
  });
}
