// What a vendor may read about their own entries.
//
// From 19 to 22 December 2026 a vendor's statement (PDF, Excel, e-mail
// and WhatsApp) printed the whole invoice line behind each bill: the
// customer's name, the booking number, our selling price and rate, the
// travellers' passports and the desk's notes. These tests hold the two
// halves apart: the paper says the service and the vendor's own cost,
// our screen keeps the customer, the booking and the passports, and our
// selling price stands on neither.
//
// The lines and the cost notes come from the console's own writers
// wherever one can be called: two reviewers found eleven leaks that
// facts typed by hand into a test had not shown.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/service_entry_types.dart';
import 'package:mavensfly/data/traveller_lists.dart' show ListedTraveller;
import 'package:mavensfly/data/vendor_paper.dart';
import 'package:mavensfly/data/vendor_payables.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show voucherDetailLines;
import 'package:mavensfly/features/admin/traveller_invoice.dart'
    show bookingInvoiceLines;

import 'support/pdf_text.dart';

const _no = 'MF-INV-261210-0042';

InvoiceDoc _invoice(List<InvoiceItem> items) => InvoiceDoc(
      id: 'inv42',
      number: _no,
      customerName: 'Sample Customer Xen',
      phone: '0300 0000003',
      dept: 'visas',
      bookingNumber: 'MF-BKG-261210-0007',
      items: items,
      createdAt: DateTime(2026, 12, 10),
    );

/// The line functions/service-posting.js writes for a riyal-priced visa.
const _posted = InvoiceItem(
    title: 'Umrah visa — Sample Traveller One',
    unitPkr: 45000,
    details: [
      ItemDetail('Passenger name', 'Sample Traveller One'),
      ItemDetail('Passport number', 'ZZ1000001'),
      ItemDetail('Nationality', 'Pakistani'),
      ItemDetail('Visa type', 'Umrah'),
      ItemDetail('Travel date', '2026-12-24'),
      ItemDetail('Return date', '2027-01-08'),
      ItemDetail('Priced at', 'SAR 600 at ROE 75'),
      ItemDetail('Description', 'Group leader is his brother'),
    ]);

/// A line of the invoice form with the rate sheet's price.
const _sheet = InvoiceItem(
    title: 'Umrah visa sheet rate',
    unitPkr: 49125,
    details: [
      ItemDetail('Rate', 'SAR 655'),
      ItemDetail('ROE', '1 SAR = PKR 75'),
    ]);

/// A booking's hotel, priced in riyals.
const _hotel = InvoiceItem(
    title: 'Hotel · Sample Inn · Makkah',
    unitPkr: 53250,
    details: [
      ItemDetail('Hotel', 'Sample Inn'),
      ItemDetail('City', 'Makkah'),
      ItemDetail('Check-in', '24 Dec 2026'),
      ItemDetail('Check-out', '28 Dec 2026'),
      ItemDetail('Nights', '4'),
      ItemDetail('Room type', 'Double'),
      ItemDetail('Hotel confirmation number', 'HCN123456789'),
      ItemDetail('Guests', 'Sample Traveller One (ZZ1000001), '
          'Sample Traveller Two'),
      ItemDetail('Calculation', 'SAR 710 per stay'),
      ItemDetail('Rate of exchange', 'SAR 1 = PKR 75 (SAR 710 = PKR 53,250)'),
      ItemDetail('Additional charges', 'PKR 1,500'),
      ItemDetail('Discount', 'PKR 500'),
      ItemDetail('Rupee price (not printed)', '53250|710'),
    ]);

/// Lines from before facts were kept: everything stands in the title.
const _old = InvoiceItem(
    title: 'Umrah Visa · Traveller 1 Sample Traveller Six · PP: ZZ1000006 · '
        'Gender: Male · DOB: 01 Jan 1990 · 15 days · Rs 45,000 (per person)',
    unitPkr: 45000);
const _typed =
    InvoiceItem(title: 'Umrah visa 3 pax Rs 45000 each', unitPkr: 135000);
const _sign =
    InvoiceItem(title: 'Umrah visa · 3 pax · \u20A8 45000', unitPkr: 135000);

FinTxn _bill(InvoiceItem item, int line, num sar, {String note = ''}) =>
    buildCostBill(
      invoice: _invoice(const []),
      n: line,
      vendorId: 'VN1',
      vendorName: 'Sample Vendor Zed',
      service: item.title.toLowerCase().contains('hotel') ? 'hotels' : 'visas',
      amountPkr: sar * 77,
      by: 'accounts@example.test',
      approved: true,
      now: DateTime(2026, 12, 11),
      currency: 'SAR',
      fxAmount: sar,
      fxRate: 77,
      invoiceId: 'inv42',
      note: [
        costLineTag(line - 1, item.title),
        'SAR $sar per person × 1 person = SAR $sar at 77 = PKR ${sar * 77}',
        if (note.isNotEmpty) note,
      ].join(' — '),
    );

/// Whatever must never reach a vendor.
const _secret = [
  'Sample Customer Xen', 'MF-BKG', '0300 0000003', // the customer
  'SAR 600', 'SAR 655', 'SAR 710', '53,250', '53250', '45,000', '45000',
  'ROE', 'Rate', 'Priced', 'Discount', 'Additional charges', 'per stay',
  'Calculation', // our price
  'ZZ1000001', 'ZZ1000006', 'Passport', 'PP:', 'Pakistani', 'Gender',
  'Male', 'DOB', '1990', // the passport
  'brother', 'Description', 'our margin', // the desk's notes
];

void _clean(String paper) {
  for (final s in _secret) {
    expect(paper, isNot(contains(s)), reason: '"$s" is on the paper:\n$paper');
  }
}

String _paper(FinTxn t, InvoiceDoc? inv) =>
    vendorPaperDetails(t, voucherLabel: 'Vendor Bill', invoice: inv);

// --- the console's own writers

const _one = ListedTraveller(
    id: 't1',
    name: 'Sample Traveller One',
    passportNumber: 'ZZ1000001',
    passportExpiry: '2031-04-18',
    dateOfBirth: '1984-02-09',
    nationality: 'Pakistani',
    gender: 'Male');
const _two = ListedTraveller(
    id: 't2',
    name: 'Sample Traveller Two',
    passportNumber: 'ZZ1000002',
    passportExpiry: '2030-01-01',
    dateOfBirth: '1990-07-30',
    nationality: 'Afghan',
    gender: 'Female');

/// Two people picked from the Traveller Register, as it writes them.
final _picked = '${_one.detailLine}\n${_two.detailLine}';

/// What stands on a passport.
const _personal = [
  'ZZ10', 'Male', 'Female', 'DOB', '1984', '1990', 'Pakistani', 'Afghan',
  '2031', '2030', 'expiry', 'Passport', //
];

const _zed = Party(id: 'VN1', name: 'Sample Vendor Zed', type: 'vendor');
final _in = DateTime(2026, 12, 24), _out = DateTime(2026, 12, 28);

InvoiceItem _stay(String hotel, String city, String who) => hotelLine(
    hotel: hotel,
    city: city,
    roomType: 'Double',
    checkIn: _in,
    checkOut: _out,
    rooms: 2,
    guests: 2,
    guestNames: who,
    confirmationNo: 'HCN123456789',
    ratePerNightPkr: 26250);
InvoiceItem _umrahVisa(String who, {int travellers = 1}) => visaLine(
    visaType: 'Umrah Visa',
    country: 'Saudi Arabia',
    duration: '15 Days',
    travellers: travellers,
    travellerNames: who,
    feePkr: 45000);

/// A cost as the cost window posts it: the line, the working, the note.
FinTxn _cost(InvoiceDoc doc, int line, String service,
    {int n = 1, String note = '', String? working}) {
  final item = doc.items[line];
  final units = costUnitsOnInvoiceLine(item) < 1
      ? 1
      : costUnitsOnInvoiceLine(item);
  return buildCostBill(
    invoice: doc,
    n: n,
    vendorId: 'VN1',
    vendorName: _zed.name,
    service: service,
    amountPkr: 500 * units * 77,
    by: 'accounts@example.test',
    approved: true,
    now: DateTime(2026, 12, 11),
    currency: 'SAR',
    fxAmount: 500 * units,
    fxRate: 77,
    note: [
      costLineTag(line, item.title),
      working ??
          perPersonCostWords(
              currency: 'SAR',
              perPersonFx: 500,
              persons: units,
              fxAmount: 500 * units,
              fxRate: 77,
              amountPkr: 500 * units * 77),
      if (note.isNotEmpty) note,
    ].join(' — '),
  );
}

/// A bill from before 22 December: the same words, without the names of
/// the travellers it was entered for.
FinTxn _before(FinTxn t) =>
    FinTxn.fromMap(t.refNo, {...t.toMap()}..remove('billedFor'));

FinTxn _entry(VoucherType kind, String words,
        {num amount = 38000, String ref = 'MF-VCH-261213-000001'}) =>
    FinTxn(
        id: ref,
        voucher: kind,
        date: DateTime(2026, 12, 13),
        debitAccountId: switch (kind) {
          VoucherType.bill => 'cos_visas',
          VoucherType.receipt => 'bank',
          _ => 'ap',
        },
        creditAccountId:
            kind == VoucherType.bill || kind == VoucherType.receipt
                ? 'ap'
                : 'bank',
        amountPkr: amount,
        partyId: 'VN1',
        refNo: ref,
        description: words);

/// What the vendor reads of [t], with every cost of the invoice at hand,
/// as each window and file asks for it.
String _reads(FinTxn t, List<InvoiceDoc> docs, [List<FinTxn>? costs]) =>
    VendorBook(docs, costs ?? [t], parties: const [
      _zed,
      Party(id: 'c1', name: 'Sample Customer Xen', type: 'customer'),
    ]).paperWords(_zed, t);

/// The same entry on his PDF.
String _pdf(String paper, {num amount = 38500, String label = 'Vendor Bill'}) {
  final (title, body) = statementEntryNarrative(paper,
      voucherLabel: label,
      amount: amount,
      partyName: _zed.name,
      toVendor: true);
  return '$title\n$body';
}

void _none(String paper, Iterable<String> words) {
  for (final w in words) {
    expect(paper, isNot(contains(w)), reason: '"$w" is on the paper:\n$paper');
  }
}

void _all(String paper, Iterable<String> words) {
  for (final w in words) {
    expect(paper, contains(w));
  }
}

void main() {
  final inv = _invoice(const [_posted, _sheet, _hotel, _old, _typed]);

  test('a bill on paper: the service and the vendor\'s own cost, nothing of '
      'ours', () {
    final visa = _paper(_bill(_posted, 1, 500, note: 'our margin 7000'), inv);
    _clean(visa);
    expect(visa, contains('Against invoice $_no'));
    expect(visa, contains('Umrah visa — Sample Traveller One'));
    expect(visa, contains('Travel date: 2026-12-24'));
    expect(visa, contains('Return date: 2027-01-08'));
    expect(visa, contains('Cost: SAR 500 per person × 1 person = SAR 500 at '
        '77 = PKR 38500'));

    final hotel = _paper(_bill(_hotel, 3, 520), inv);
    _clean(hotel);
    for (final s in [
      'Hotel: Sample Inn', 'City: Makkah', 'Check-in: 24 Dec 2026',
      'Check-out: 28 Dec 2026', 'Nights: 4', 'Room type: Double',
      'Confirmation: HCN123456789', // the vendor's own number stays
      'Sample Traveller One, Sample Traveller Two', 'Cost: SAR 520',
    ]) {
      expect(hotel, contains(s));
    }

    final sheet = _paper(_bill(_sheet, 2, 510), inv);
    _clean(sheet);
    expect(sheet, contains('Umrah visa sheet'));
  });

  test('older lines keep their facts in the title: names and days go out, '
      'passport and price do not', () {
    final old = _paper(_bill(_old, 4, 470), inv);
    _clean(old);
    expect(old, contains('Sample Traveller Six'));
    expect(old, contains('15 days'));

    final typed = _paper(_bill(_typed, 5, 480), inv);
    _clean(typed);
    expect(typed, contains('Umrah visa 3 pax'));

    final sign = _paper(_bill(_sign, 1, 480), _invoice(const [_sign]));
    _clean(sign);
    expect(sign, contains('3 pax'));
  });

  test('a fact nobody has named for the vendor stays in the house', () {
    const later = InvoiceItem(title: 'Umrah visa', unitPkr: 1, details: [
      ItemDetail('Visa type', 'Umrah'),
      ItemDetail('Commission agreed', '12 percent'),
      ItemDetail('Customer mobile', '0300 0000009'),
    ]);
    final paper = _paper(_bill(later, 1, 500), _invoice(const [later]));
    expect(paper, contains('Umrah visa'));
    expect(paper, isNot(contains('Commission')));
    expect(paper, isNot(contains('0300')));
  });

  test('the bill is matched by title: after a line was taken off, nobody '
      'else\'s service is printed', () {
    const other = InvoiceItem(
        title: 'Umrah visa — Sample Traveller Nine',
        unitPkr: 1,
        details: [ItemDetail('Passenger name', 'Sample Traveller Nine')]);
    // The bill was entered for line 1; line 1 is another traveller now.
    final bill = _bill(_posted, 1, 500);
    final moved = _paper(bill, _invoice(const [other, _posted]));
    expect(moved, contains('Sample Traveller One'));
    expect(moved, isNot(contains('Nine')));
    // Taken off altogether: the service as the bill names it, no name.
    final gone = _paper(bill, _invoice(const [other]));
    expect(gone, isNot(contains('Nine')));
    expect(gone, contains('Umrah visa'));
    expect(gone, contains('Cost: SAR 500'));
    // No invoice at hand at all.
    final none = _paper(bill, null);
    _clean(none);
    expect(none, contains('Against invoice $_no'));
    expect(none, contains('Umrah visa'));
  });

  test('a reversal, a bill of the Posting Center\'s correction, and the '
      'vendor\'s own bill number', () {
    final bill = _bill(_posted, 1, 500);
    final back = buildCostReversal(bill,
        by: 'accounts@example.test',
        approved: true,
        now: DateTime(2026, 12, 12),
        reason: 'our margin was wrong');
    final paper = _paper(back, inv);
    _clean(paper);
    expect(paper, contains('Reversal of ${bill.refNo}'));
    expect(paper, contains('Sample Traveller One'));

    final corrected = FinTxn(
        voucher: VoucherType.bill,
        date: DateTime(2026, 12, 12),
        debitAccountId: 'cos_visas',
        creditAccountId: 'ap',
        amountPkr: 38000,
        partyId: 'VN1',
        invoiceId: _no,
        refNo: '$_no-COST-Eabc123',
        description: 'Cost of invoice $_no — ${_posted.title} — '
            'Sample Vendor Zed — PKR 38000 per person × 1 person = PKR 38000 '
            '— Bill ZED-889');
    final p = _paper(corrected, inv);
    _clean(p);
    expect(p, contains('Travel date: 2026-12-24'));
    expect(p, contains('Bill ZED-889'));
    expect(p, contains('Cost: PKR 38000 per person × 1 person'));
  });

  test('a payment says which bill, how much, how and under what reference; '
      'the remark typed with it stays here', () {
    final bill = _cost(_invoice([_umrahVisa(_one.detailLine)]), 0, 'visas');
    FinTxn paid(num amount, String reference, String remarks) =>
        buildVendorPayment(
            group: 'MF-VPV-261213-0001',
            vendorId: 'VN1',
            vendorName: _zed.name,
            shares: [
              (
                bill: VendorPayable(
                    bill: bill, paid: 0, earlier: 0, shares: const []),
                amount: amount,
              )
            ],
            cashAccountId: 'bank',
            date: DateTime(2026, 12, 13),
            method: 'Bank Transfer',
            by: 'accounts@example.test',
            approved: true,
            payRate: 75,
            reference: reference,
            remarks: remarks).first;
    const remark = 'Sample Customer Xen paid us 90,000 for this, booking '
        'MF-BKG-261210-0007, 0300 0000003';
    expect(
        _reads(paid(500, 'TX1234567', remark), const []),
        'Payment to Sample Vendor Zed against $_no-COST-1 · SAR 500 at 75 · '
        'settled · via Bank Transfer · Ref: TX1234567');
    expect(_reads(paid(200, '', remark), const []),
        endsWith('SAR 200 at 75 · SAR 300 still outstanding · via Bank Transfer'));
    // Every kind of bank reference (some look like a passport number).
    for (final ref in [
      'AB1234567', '123456789', 'PP-1234567', 'FT26345ABCDE',
      'cheque 00451234', //
    ]) {
      expect(_reads(paid(500, ref, remark), const []), endsWith('Ref: $ref'));
    }
    // A payment typed by hand: its kind and its reference.
    expect(
        _reads(
            _entry(VoucherType.payment,
                'Advance, passport no. ZZ1000001, $remark · via Cash · Ref: 77'),
            const []),
        'Vendor Payment\nvia Cash · Ref: 77');
    expect(_reads(_entry(VoucherType.payment, ''), const []), 'Vendor Payment');
    expect(
        _reads(
            _entry(VoucherType.receipt, 'Refund, $remark · Ref: 78'), const []),
        'Refund received\nRef: 78');
  });

  test('a journal and a note: the kind, the number and the reference; the '
      'reason typed is ours', () {
    const reason = 'visa of Sample Traveller Two refused, customer Sample '
        'Customer Xen refunded 45,000';
    expect(
        _reads(
            _entry(VoucherType.journal,
                'Debit note MF-DN-261209-101500 — Sample Vendor Zed: $reason '
                '· Ref: 4521'),
            const []),
        'Debit note MF-DN-261209-101500\nRef: 4521');
    expect(
        _reads(
            _entry(VoucherType.journal,
                'Sample Customer Xen paid the vendor directly for booking '
                'MF-BKG-261210-0007, sale 45,000 — Sample Vendor Zed (Accounts '
                'Payable) — Ref 889 — (compound MF-JV-261208-0001)'),
            const []),
        'Journal\nRef: 889');
  });

  test('a bill typed by hand: the service in the desk\'s words, without the '
      'customer, his booking and our price', () {
    expect(
        _reads(
            _entry(VoucherType.bill,
                'Visa of Sample Traveller Two, sold to Sample Customer Xen at '
                '45,000 · Ref: 4530'),
            const []),
        'Vendor Bill\nVisa of Sample Traveller Two\nRef: 4530');
    expect(
        _reads(
            _entry(VoucherType.bill,
                'Two visas for Sample Customer Xen, booking '
                'MF-BKG-261112-0004, sold at Rs 45,000 each'),
            const []),
        'Vendor Bill\nTwo visas');
    // The hotel desk writes its own: the request the vendor was sent, and
    // his quotation.
    expect(
        _reads(
            _entry(VoucherType.bill,
                'Sample Vendor Zed — MF-REQ-20261210-0004 (Makkah) — SAR 1400 '
                '@ 75.5'),
            const []),
        'Vendor Bill\nRequest MF-REQ-20261210-0004 (Makkah)\n'
        'Cost: SAR 1,400 at 75.50');
  });

  test('an exchange difference is called one: not a gain of ours, and not at '
      'which rates', () {
    final fx = _entry(
        VoucherType.journal,
        'Exchange gain on MF-VPV-261207-0001: SAR 1000 booked at 77.0, paid '
        'at 75.0 ($_no-COST-1)',
        ref: 'FXD-MF-VPV-261207-0001-1');
    expect(_reads(fx, const []),
        'Exchange rate difference on payment MF-VPV-261207-0001');
    expect(
        _reads(
            _entry(VoucherType.journal,
                'Exchange loss on Sample Vendor Zed, 2026-12-01 to 2026-12-21',
                ref: 'FXD-VN1-20261201-20261221'),
            const []),
        'Exchange rate difference, 2026-12-01 to 2026-12-21');
  });

  test('our own screen keeps customer, booking and passport, and never '
      'shows our selling price', () {
    for (final (item, line) in [(_posted, 1), (_sheet, 2), (_hotel, 3)]) {
      final screen = costStatementDetails(_bill(item, line, 500), [inv])
          .join('\n');
      expect(screen, contains('Sample Customer Xen'));
      expect(screen, contains('Booking MF-BKG-261210-0007'));
      for (final s in ['SAR 600', 'SAR 655', 'SAR 710', '53,250', 'ROE',
        'Discount', 'Additional charges', '53250|710']) {
        expect(screen, isNot(contains(s)), reason: screen);
      }
    }
    final visa = costStatementDetails(_bill(_posted, 1, 500), [inv]).join('\n');
    expect(visa, contains('Passport: ZZ1000001'));
    expect(visa, contains('Description: Group leader is his brother'));
  });

  test('the bill\'s own voucher keeps passengers, customer and booking '
      '(owner, 19 Dec), at the cost', () {
    final lines = voucherDetailLines(_bill(_posted, 1, 500), [inv]).join('\n');
    expect(lines, contains('Customer: Sample Customer Xen'));
    expect(lines, contains('Booking: MF-BKG-261210-0007'));
    expect(lines, contains('Passport number: ZZ1000001'));
    expect(lines, contains('Calculation: SAR 500 per person'));
    // Every fact (19 December): also the desk's note. Only the price goes.
    expect(lines, contains('Description: Group leader is his brother'));
    for (final s in ['SAR 600', 'Priced']) {
      expect(lines, isNot(contains(s)));
    }
    final old = _bill(_old, 4, 470, note: 'Bill ZED-890');
    expect(voucherDetailLines(old, [inv]).join('\n'),
        isNot(contains('45,000')));
    final said = costNarration(old);
    expect(said, isNot(contains('45,000')));
    expect(said, contains('PP: ZZ1000006'));
    expect(said, contains('SAR 470 per person × 1 person'));
    expect(said, contains('Bill ZED-890'));
  });

  test('the PDF says what the Excel file says: the service as the title, its '
      'facts under it, and no sentence around a guess', () {
    final hotel = _pdf(_paper(_bill(_hotel, 3, 520), inv));
    _clean(hotel);
    expect(hotel, startsWith('Hotel\nAgainst invoice $_no\nHotel: Sample Inn · '
        'City: Makkah · Check-in: 24 Dec 2026'));

    // A ride to a hotel is no stay at one, a tourist visa no Umrah visa,
    // three travellers are not one, and room 1204 is one room.
    for (final (item, service, says) in [
      (
        const InvoiceItem(
            title: 'GMC Jeddah Airport to Makkah hotel — Sample Traveller Six',
            unitPkr: 45000,
            details: [
              ItemDetail('Date', '2026-12-24'),
              ItemDetail('Time', '14:30'),
            ]),
        'transport',
        [
          'GMC Jeddah Airport to Makkah hotel — Sample Traveller Six',
          'Date: 2026-12-24', 'Time: 14:30', //
        ],
      ),
      (
        visaLine(
            visaType: 'Tourist',
            country: 'United Arab Emirates',
            duration: '30 days',
            travellers: 3,
            feePkr: 32000),
        'visas',
        [
          '3 × Visa', 'Visa type: Tourist', 'Country: United Arab Emirates',
          'Travellers: 3', //
        ],
      ),
      (
        const InvoiceItem(
            title: 'Hotel Sample Inn Makkah room 1204', unitPkr: 45000),
        'hotels',
        ['Hotel Sample Inn Makkah room 1204'],
      ),
      (
        airTicketLine(
            passenger: 'Sample Traveller Four',
            airline: 'Saudia (SV)',
            from: 'LHE Lahore',
            to: 'JED Jeddah',
            depart: _in,
            pnr: 'QX7PLM',
            ticketNo: '0651234567890',
            flightNo: 'SV 739',
            farePkr: 165000),
        'ticketing',
        [
          'Air ticket', 'Sample Traveller Four', 'Lahore (LHE) › Jeddah (JED)',
          'SV 739', 'Departure: 24 Dec 2026', 'PNR: QX7PLM',
          'Ticket no.: 0651234567890', //
        ],
      ),
    ]) {
      final doc = _invoice([item]);
      final paper = _reads(_cost(doc, 0, service), [doc]);
      final pdf = _pdf(paper);
      _all(pdf, says);
      _none(pdf, ['stayed', 'Umrah', 'one traveller', '1204 rooms']);
      // Not a word of the file is missing on the PDF.
      for (final line in paper.split('\n').skip(1)) {
        for (final w in line.trim().split(' · ')) {
          expect(pdf, contains(w));
        }
      }
    }

    expect(
        _pdf('Payment to Sample Vendor Zed against $_no-COST-1 · settled',
            amount: -38000, label: 'Vendor Payment'),
        'Payment made\n'
        'Payment to Sample Vendor Zed against $_no-COST-1 · settled');
  });

  test('a customer\'s and an agent\'s statement is what it was', () {
    (String, String) says(String details, String label, {num amount = 1}) =>
        statementEntryNarrative(details,
            voucherLabel: label,
            amount: amount,
            partyName: 'Sample Customer Xen');
    final (title, body) = says(
        'Payment received — Sample Bank · Ref: 77', 'Receipt', amount: -5000);
    expect(title, 'Payment received');
    expect(body, contains('was received'));
    // The selling desk's receipt that has a document (the server's words).
    expect(
        says('Receipt\nAgainst invoice $_no\nMethod: Bank transfer', 'Receipt',
                amount: -5000)
            .$1,
        'Against invoice $_no · Method: Bank transfer');
    // A service of ours that begins with "Bill".
    expect(says('Invoice $_no\nBill clearance service', 'Sale Invoice').$1,
        'Bill clearance service');
  });

  test('every statement names the hotel, and a ride to one is no stay', () {
    String says(String line) => statementEntryNarrative('Invoice $_no\n$line',
            voucherLabel: 'Invoice', amount: 1, partyName: 'x')
        .$2;
    // functions/agent-statement.js: the first fact stands in the heading.
    expect(
        says('8 x Hotel - Hotel: Sample Inn · City: Makkah · Room type: '
            'Double · Check-in: 24 Dec 2026 · Check-out: 28 Dec 2026'),
        contains('stayed at Sample Inn in Makkah in double rooms'));
    // Posting Center, Add entry: from Accounts and from the selling desk.
    const entry = 'Hotel: Sample Traveller Three, Sample Inn, Makkah, '
        '2026-12-24';
    for (final facts in [
      ' · Guest name: Sample Traveller Three · Hotel: Sample Inn · '
          'City: Makkah',
      ' - Check-out: 2026-12-28 · Rooms: 1',
    ]) {
      expect(says('$entry$facts'), contains('stayed at Sample Inn in Makkah'));
    }
    final ride = says('GMC Jeddah Airport to Makkah hotel — Sample Traveller '
        'Three · Date: 2026-12-24');
    expect(ride, isNot(contains('stayed')));
    expect(ride, contains('GMC Jeddah Airport to Makkah hotel'));
    expect(ride, contains('Sample Traveller Three'));
  });

  test('the e-mail to a vendor says what we owe', () {
    final mail = defaultDocEmailMessage(DocEmailKind.customerStatement,
        customerName: 'Sample Vendor Zed',
        dueText: 'Rs 38,500',
        dueLabel: 'Balance we owe you');
    expect(mail, contains('Balance we owe you: Rs 38,500.'));
    expect(mail, isNot(contains('Balance due')));
    expect(
        defaultDocEmailMessage(DocEmailKind.customerStatement,
            dueText: 'Rs 1'),
        contains('Balance due: Rs 1.'));
  });

  test('the note box: the vendor\'s own bill number goes out, and nothing '
      'else of the note', () {
    final doc = _invoice([_umrahVisa(_one.detailLine)]);
    for (final (typed, prints) in const [
      ('4521', 'Bill 4521'),
      ('INV-4521', 'Bill INV-4521'),
      ('Invoice 4521', 'Bill 4521'),
      ('bill 4521', 'Bill 4521'),
      ('Bill 4521', 'Bill 4521'),
      ('Bill ZED-889', 'Bill ZED-889'),
      ('Bill no. INV/2026/45', 'Bill INV/2026/45'),
      ('Ref 4521 Sample Traveller One', 'Ref 4521'),
      ('Bill 4521 - customer Sample Customer Xen, sold 45,000', 'Bill 4521'),
      ('Bill 4521, customer Sample Customer Xen paid 45,000, our margin 7,000',
          'Bill 4521'),
      // The reference the booking brought along.
      ('Booking MF-BKG-261210-0007 · HCN-A1', 'Ref HCN-A1'),
      // No number of his.
      ('Bill paid by Sample Customer Xen in cash, margin 7000', ''),
      ('our margin 7000', ''),
      ('Booking MF-BKG-261210-0007', ''),
      ('0300 0000003', ''),
      ('03000000003', ''),
      ('ZZ1000001', ''),
      ('Bill 45,000', ''),
      ('Bill 45000', ''), // our own price
      ('Bill SAR500', ''),
      ('45k', ''),
    ]) {
      final paper = _reads(_cost(doc, 0, 'visas', note: typed), [doc]);
      final after = paper.split('\n').skipWhile((l) => !l.startsWith('Cost: '));
      expect(after.skip(1).join('\n'), prints, reason: typed);
      _none(_pdf(paper), ['Customer', 'margin', '45,000', 'cash']);
    }
    // Add entry writes no working; the line's own title says where it ends.
    final group = _invoice(const [
      InvoiceItem(title: 'Umrah visa — Group 45012', unitPkr: 45000),
    ]);
    final bill = buildCostBill(
        invoice: group,
        n: 1,
        vendorId: 'VN1',
        vendorName: _zed.name,
        service: 'visas',
        amountPkr: 38500,
        by: 'accounts@example.test',
        approved: true,
        now: DateTime(2026, 12, 11),
        note: '${costLineTag(0, group.items.first.title)} — 4521');
    // Without a working the paper carries the figure our screen derives.
    expect(_reads(bill, [group]),
        endsWith('Umrah visa — Group 45012\nCost: PKR 38,500\nBill 4521'));
  });

  test('a traveller picked from the register: his name goes out, and nothing '
      'else that stands on his passport', () {
    final lines = [
      (_stay('Sample Inn', 'Makkah', _picked), 'hotels'),
      (_umrahVisa(_picked, travellers: 2), 'visas'),
      (
        packageLine(
            title: '15 days Umrah',
            nights: 14,
            makkahHotel: 'Sample Inn',
            madinahHotel: 'Other Inn',
            travellers: 2,
            travellerNames: _picked,
            pricePerPersonPkr: 250000),
        'umrah',
      ),
      for (final i in bookingInvoiceLines(ConfirmedBooking(
          number: 'MF-BKG-261210-0007',
          customerName: 'Sample Customer Xen',
          components: [
            for (final (kind, fields) in [
              ('hotel', {'hotelName': 'Sample Inn', 'city': 'Makkah'}),
              ('flight', {'airline': 'Saudia', 'from': 'LHE', 'to': 'JED'}),
              ('tour', {'destination': 'Baku'}),
              ('other', {'description': 'Ziyarat Makkah'}),
            ])
              BookingComponent(
                  id: kind,
                  kind: kind,
                  startAt: _in,
                  endAt: _out,
                  sellPkr: 90000,
                  fields: {...fields, 'adults': '2', 'travellers': _picked}),
          ])))
        (i, i.title.startsWith('Hotel') ? 'hotels' : 'tours'),
    ];
    expect(lines, hasLength(7));
    for (final (item, service) in lines) {
      final doc = _invoice([item]);
      final paper = _reads(_cost(doc, 0, service), [doc]);
      for (final p in [paper, _pdf(paper)]) {
        _none(p, _personal);
        _all(p, ['Sample Traveller One', 'Sample Traveller Two']);
      }
    }
    // The same record typed by hand, and names in the form's own hint.
    for (final typed in [
      'Sample Traveller One, ZZ1000001, Female, 3 Feb 1984, Pakistani',
      'Sample Traveller One · ZZ1000001',
      'Sample Traveller One (ZZ1000001)',
      'Sample Traveller One - Male - DOB 09-02-1984',
    ]) {
      final doc = _invoice([_umrahVisa(typed)]);
      final paper = _reads(_cost(doc, 0, 'visas'), [doc]);
      _none(paper, _personal);
      expect(paper, contains('Traveller 1: Sample Traveller One'));
    }
  });

  test('a customer who travels himself is a traveller; a customer "Sample" '
      'leaves the name "Sample Traveller One" whole', () {
    for (final customer in ['Sample Traveller One', 'Sample']) {
      final doc = InvoiceDoc(
          id: 'inv42',
          number: _no,
          customerName: customer,
          phone: '',
          dept: 'visas',
          items: [_umrahVisa(_one.detailLine)]);
      expect(_reads(_cost(doc, 0, 'visas'), [doc]),
          contains('Traveller 1: Sample Traveller One'));
    }
  });

  group('after a line was taken off the invoice nobody else\'s service is '
      'printed: on the paper, on our screen, on the bill\'s own voucher', () {
    void onlyHis(FinTxn bill, InvoiceDoc now, List<FinTxn> costs,
        {required List<String> says, required List<String> not}) {
      final everywhere = [
        _reads(bill, [now], costs),
        VendorBook([now], costs).screenWords(bill).join('\n'),
        voucherDetailLines(bill, [now], txns: costs).join('\n'),
      ];
      for (final p in everywhere) {
        _none(p, not);
        _all(p, says);
        expect(p, contains('SAR 500 per person'));
      }
    }

    test('another hotel moved into its place', () {
      final before = _invoice([
        _stay('Sample Inn', 'Makkah', _one.detailLine),
        _stay('Other Inn', 'Madinah', 'Sample Traveller Nine'),
      ]);
      final bill = _cost(before, 0, 'hotels');
      final now = _invoice([before.items.last]);
      for (final b in [bill, _before(bill)]) {
        onlyHis(b, now, [b],
            says: ['Sample Inn, Makkah'],
            not: ['Other Inn', 'Madinah', 'Nine']);
      }
      // The names it was entered for are kept with the bill.
      expect(_reads(FinTxn.fromMap('x', bill.toMap()), [now]),
          contains('Sample Traveller One'));
    });

    test('two families with the same words on the form', () {
      final before = _invoice([
        _umrahVisa(_one.detailLine),
        _umrahVisa('Sample Traveller Nine'),
      ]);
      expect(before.items.first.title, before.items.last.title);
      final his = _cost(before, 0, 'visas');
      final hers = _cost(before, 1, 'visas', n: 2);
      final now = _invoice([before.items.last]);
      onlyHis(his, now, [his, hers],
          says: ['Umrah Visa', 'Sample Traveller One'], not: ['Nine']);
      onlyHis(hers, now, [his, hers],
          says: ['Sample Traveller Nine'], not: ['Traveller One']);
      // Bills of before: two for one line, so neither is trusted.
      final old = [_before(his), _before(hers)];
      for (final b in old) {
        onlyHis(b, now, old, says: ['Umrah Visa'], not: ['Nine', 'One']);
      }
      // While both lines stand, each has its own.
      expect(_reads(old.first, [before], old), contains('Traveller One'));
      expect(_reads(old.last, [before], old), contains('Traveller Nine'));
      // One bill of before and one line left, of another size.
      final group = _invoice([_umrahVisa('Sample Traveller Nine', travellers: 4)]);
      onlyHis(_before(his), group, [_before(his)],
          says: ['Umrah Visa'], not: ['Nine']);
    });

    test('the hotel corrected on its line is still that line', () {
      final before = _invoice([_stay('Sample Inn', 'Makkah', _one.detailLine)]);
      final longer = hotelLine(
          hotel: 'Sample Inn',
          city: 'Makkah',
          roomType: 'Double',
          checkIn: _in,
          checkOut: DateTime(2026, 12, 29),
          rooms: 2,
          guests: 2,
          guestNames: _one.detailLine,
          ratePerNightPkr: 26250);
      final bill = _cost(before, 0, 'hotels');
      for (final b in [bill, _before(bill)]) {
        expect(_reads(b, [_invoice([longer])]), contains('29 Dec 2026'));
      }
    });
  });

  test('the title Add entry writes: the kind of service, then the facts by '
      'name; for every kind, and for one the office added', () {
    const added = EntryType('insurance', 'Travel insurance', '', [
      EntryField('name', 'Insured person', 'text'),
      EntryField('cnic', 'ID card', 'text'),
      EntryField('phone', 'Phone', 'text'),
      EntryField('dob', 'Date of birth', 'date'),
      EntryField('plan', 'Plan', 'text'),
    ], custom: true);
    const personal = {
      'passport': 'ZZ1000001', 'nationality': 'Pakistani',
      'passportExpiry': '2031-04-18', 'cnic': '00000-0000000-0',
      'phone': '0300 0000003', 'dob': '1984-02-09', 'plan': 'Gold', //
    };
    for (final type in [...kBuiltInEntryTypes, added]) {
      final values = {
        for (final f in type.fields)
          f.key: personal[f.key] ??
              switch (f.type) {
                'int' => '2',
                'date' => '2026-12-24',
                _ when f.key == 'name' => 'Sample Traveller One',
                _ => 'Sample ${f.key}',
              },
      };
      final doc = _invoice([
        InvoiceItem(
            title: entrySummary(type, values),
            unitPkr: 45000,
            details: [
              for (final d in entryDetails(type, values)) ItemDetail(d.l, d.v),
            ]),
      ]);
      final kind = switch (type.id) {
        // Costed as a visa: one part of the trip.
        'umrah' => 'Visa, part of an Umrah package',
        'hajj' => 'Visa, part of a Hajj package',
        'tour' => 'Visa, part of a tour',
        _ => type.label,
      };
      final bill = _cost(doc, 0, 'visas');
      final paper = _reads(bill, [doc]);
      expect(paper.split('\n')[2], anyOf(kind, startsWith('$kind · ')));
      _none(paper, personal.values);
      // Without the invoice there are no names to go by: the kind alone.
      final alone = _reads(_before(bill), const []);
      expect(alone.split('\n')[2], kind);
      _none(alone, [...personal.values, 'Sample Traveller']);
    }
    // A visa whole: the names the vendor needs, nothing of the passport.
    final visa = kBuiltInEntryTypes.firstWhere((t) => t.id == 'visa');
    final values = {
      'name': 'Sample Traveller One', ...personal, 'visaType': 'Umrah visa',
      'country': 'Saudi Arabia', 'visaNumber': '6041234567', //
    };
    final doc = _invoice([
      InvoiceItem(
          title: entrySummary(visa, values),
          unitPkr: 45000,
          details: [
            for (final d in entryDetails(visa, values)) ItemDetail(d.l, d.v),
          ]),
    ]);
    expect(
        _reads(_cost(doc, 0, 'visas'), [doc]).split('\n').sublist(2, 4),
        [
          'Visa',
          '   Traveller name: Sample Traveller One · Visa type: Umrah visa · '
              'Visa country: Saudi Arabia · Visa number: 6041234567',
        ]);
  });

  test('free text of a quotation and of a booking stays in the house', () {
    const quoted = InvoiceItem(
        title: 'Service: Ziyarat - Makkah - Friday 24 Dec, father in '
            'wheelchair, 0300 0000009 x 1 @ SAR 200',
        unitPkr: 15000,
        details: [
          ItemDetail('Service', 'Ziyarat'),
          ItemDetail('Sector', 'Makkah'),
          ItemDetail(
              'Details', 'Friday 24 Dec, father in wheelchair, 0300 0000009'),
          ItemDetail('Quantity', '1'),
          ItemDetail('Priced in SAR', 'SAR 200 at ROE 75'),
        ]);
    final booked = bookingInvoiceLines(ConfirmedBooking(
        number: 'MF-BKG-261210-0007',
        customerName: 'Sample Customer Xen',
        components: [
          BookingComponent(
              id: 'c1',
              kind: 'other',
              startAt: _in,
              endAt: _out,
              sellPkr: 20000,
              supplierRef: 'GH-1',
              fields: const {
                'description': 'Ziyarat Makkah',
                'detail': 'Customer pays at the end, father DOB 1950, male',
                'pax': '2',
              }),
        ])).single;
    for (final (item, says) in [
      (quoted, 'Service: Ziyarat · Sector: Makkah'),
      (booked, 'What was booked: Ziyarat Makkah'),
    ]) {
      final doc = _invoice([item]);
      final paper = _reads(_cost(doc, 0, 'tours'), [doc]);
      expect(paper, contains(says));
      _none(paper, ['wheelchair', '0300', 'SAR 200', 'pays', '1950', 'male']);
    }
  });

  test('our price goes out in no way it can be typed: not in rupees, riyals '
      'or Urdu, with "each", "k" or nothing beside it', () {
    for (final (title, left) in const [
      ('Umrah visa 3 pax 45000 each', 'Umrah visa 3 pax'),
      ('Umrah visa 3 pax price 45000', 'Umrah visa 3 pax'),
      ('Umrah visa 3 pax SR 600', 'Umrah visa 3 pax'),
      ('Umrah visa 3 pax 600 SR per person', 'Umrah visa 3 pax'),
      ('Umrah visa 45000 per person', 'Umrah visa'),
      ('Umrah visa PKR: 45000', 'Umrah visa'),
      ('Umrah visa 45k', 'Umrah visa'),
      ('Umrah visa 3 pax @45000', 'Umrah visa 3 pax'),
      ('Umrah visa 3 pax 45000', 'Umrah visa 3 pax'), // the line's own price
      ('Umrah visa · 3 pax · 45000 each', 'Umrah visa · 3 pax'),
      ('Umrah visa · 3 pax · 45,000/-', 'Umrah visa · 3 pax'),
      ('Umrah visa · SAR 600 per person × 3 persons', 'Umrah visa · 3 persons'),
      ('Umrah visa 3 pax S.R 600', 'Umrah visa 3 pax'),
      ('Umrah visa 3 pax S.A.R. 600', 'Umrah visa 3 pax'),
      ('Umrah visa 600 Saudi Riyal', 'Umrah visa'),
      // Any other price than the line's own: nothing says what the number
      // is, so it stays here.
      ('Umrah visa 38500', 'Umrah visa'),
      ('Umrah visa 600', 'Umrah visa'),
      ('Umrah visa 3x600', 'Umrah visa'),
      ('Umrah visa 38500x3', 'Umrah visa'),
      ('Umrah visa 3 pax x 38500 = 115500', 'Umrah visa 3 pax'),
      ('Umrah visa 3 pax 38.500', 'Umrah visa 3 pax'),
      ('Umrah visa 3 pax 38 500', 'Umrah visa 3 pax'),
      ('Umrah visa 38500/=', 'Umrah visa'),
      ('Umrah visa 38500/person', 'Umrah visa'),
      ('Umrah visa group 38500/-', 'Umrah visa group'),
      ('Umrah visa group 38500/=', 'Umrah visa group'),
      ('Umrah visa group 38500/person', 'Umrah visa group'),
      ('Umrah visa adult-38500 child-30000', 'Umrah visa adult child'),
      ('Umrah visa 45 thousand each', 'Umrah visa'),
      ('Umrah visa 1 lac 85 thousand', 'Umrah visa'),
      ('Hotel Sample Inn double room 350', 'Hotel Sample Inn double room'),
      ('\u0648\u06CC\u0632\u0627 45000 \u0631\u0648\u067E\u06D2',
          '\u0648\u06CC\u0632\u0627'),
      ('\u0648\u06CC\u0632\u0627 600 \u0631\u06CC\u0627\u0644',
          '\u0648\u06CC\u0632\u0627'),
      ('\u0648\u06CC\u0632\u0627 \u0641\u06CC \u06A9\u0633 45,000 '
          '\u0631\u0648\u067E\u06D2', '\u0648\u06CC\u0632\u0627'),
    ]) {
      final doc = _invoice([InvoiceItem(title: title, unitPkr: 45000)]);
      final bill = _cost(doc, 0, 'visas');
      expect(_reads(bill, [doc]).split('\n')[2], left, reason: title);
      // A price typed with the words of a working is not the vendor's cost.
      expect(_reads(bill, [doc]),
          contains('Cost: SAR 500 per person × 1 person'));
    }
  });

  test('a title with the customer, a phone, the booking or a passport in it: '
      'the service and the traveller are left, and no crumbs', () {
    for (final (title, left) in const [
      (
        'Umrah visa Sample Traveller One, passport ZZ1000001, Pakistani, '
            'customer Sample Customer Xen 0300-0000003',
        'Umrah visa Sample Traveller One'
      ),
      (
        'Umrah visa Sample Traveller One (0300 0000003) booking '
            'MF-BKG-261210-0007',
        'Umrah visa Sample Traveller One'
      ),
      (
        'Umrah visa · Group 45012 Sample Traveller One ZZ1000001',
        'Umrah visa · Group 45012 Sample Traveller One'
      ),
      (
        'Umrah visa · Sample Traveller One · ZZ1000001 · Male · Pakistani',
        'Umrah visa · Sample Traveller One'
      ),
      (
        'Umrah visa - Sample Traveller One - ZZ1000001 - Male - DOB 09-02-1984',
        'Umrah visa - Sample Traveller One'
      ),
      (
        'Umrah visa Sample Traveller One (M) P# ZZ1000001 exp 2031, age 34',
        'Umrah visa Sample Traveller One'
      ),
      ('Umrah visa 300-0000003 Sample Traveller One 2031',
          'Umrah visa Sample Traveller One'),
      ('Umrah visa 3 pax c/o Mr. Sample Customer Xen', 'Umrah visa 3 pax'),
      // A bullet pasted from Word stopped the whole statement.
      ('\uF0B7 Umrah visa \uF0B7 Sample Traveller One',
          'Umrah visa Sample Traveller One'),
    ]) {
      final doc = _invoice([InvoiceItem(title: title, unitPkr: 45000)]);
      expect(_reads(_cost(doc, 0, 'visas'), [doc]).split('\n')[2], left);
    }
    // A nationality no list knows, repeated in the title.
    final doc = _invoice(const [
      InvoiceItem(title: 'Visa · Sampleland · 15 Days', unitPkr: 45000, details: [
        ItemDetail('Traveller 1', 'Sample Traveller One (M)'),
        ItemDetail('Nationality', 'Sampleland'),
      ]),
    ]);
    expect(_reads(_cost(doc, 0, 'visas'), [doc]).split('\n')[2],
        'Visa · Details: 15 Days · Traveller 1: Sample Traveller One');
  });

  test('the numbers a supplier needs are not taken for a price, a phone or a '
      'passport', () {
    // The console's own label for the hotel's number, from the form, a
    // quotation and functions/hcn-link.js.
    final stay = _invoice([_stay('Sample Inn', 'Makkah', _one.detailLine)]);
    expect(_reads(_cost(stay, 0, 'hotels'), [stay]),
        contains('Confirmation: HCN123456789'));
    for (final title in const [
      'Hotel Sample Inn Makkah room 1204, 2x double, conf HCN123456789',
      'Hotel conf. no. AB1234567',
      'Group 450123456 Umrah visa',
      'Umrah visa · Group 45012 · Maktab 75',
      'Hotel · Sample Inn · HCN123456789',
      'Hotel · Sample Inn · Nusuk NSK4411223',
      'Umrah visa · application E123456789',
      'Umrah visa · contract AB1234567',
      'Air ticket SV 739 LHE JED 24 Dec @ 14:30 ticket 0651234567890',
      'Transport GMC JED airport pick up @ 14:30, Group 45012',
      'Air ticket · departs @ 14:30',
      'Air ticket flight 741,742 PNR QX7PLM',
      'Air ticket · RS 741 ICN',
      'Hotel · 24,25 Dec · 2x double',
      'Sample Resort · Male · Double',
      'Hotel · Sample Inn, Male · room 1204 · conf 123456789',
      'Transfer Male airport',
      'Ticket no 065-1234567890 Sample Traveller Four',
      'Transport pick up 10.30 am, 24.12.2026',
      'Transport pick up 1030 hrs, 24/12/26',
      'Umrah visa 24.12.2026 to 08.01.2027, 365 days',
      'Umrah visa 1447H · 2 adults 1 child',
      'Hotel Sample Inn Makkah 300m from Haram, 24-28 Dec, 2 rooms',
      'Air ticket SV739 LHE-JED 0340 0725',
    ]) {
      final doc = _invoice([InvoiceItem(title: title, unitPkr: 45000)]);
      expect(_reads(_cost(doc, 0, 'tours'), [doc]).split('\n')[2], title);
    }
    for (final (label, value) in const [
      ('Flight number', '739,740'),
      ('Room', '204,205'),
      ('Visa number', '923456789012'),
      ('Ticket number', '0651234567890'),
      ('Booking reference', 'ZED-H-4521'),
      ('Hotels', 'Sample Inn Makkah, Other Inn Madinah'),
      ('Maktab or category', 'Maktab 75'),
      ('Group', 'GRP 450123'),
      // A number is not said by another number in the title.
      ('Rooms', '2'),
      ('Children', '1'),
      ('Guests', '5'),
      // The four dates.
      ('Starts', '24 Dec 2026'),
      ('Ends', '26 Dec 2026'),
      ('Flight date', '2026-12-24'),
      ('Must enter by', '2027-01-13'),
      // Numbers in a fact, which has its own label, are his own.
      ('Route', 'Jeddah 10.30 am to Makkah'),
      ('Vehicle', 'GMC 2023, LEA-4521'),
      ('Accommodation', 'Sample Inn, 24.12.2026 to 28.12.2026'),
    ]) {
      final doc = _invoice([
        InvoiceItem(
            title: 'Service · 12 pax, 15 days, room 25',
            unitPkr: 45000,
            details: [ItemDetail(label, value)]),
      ]);
      expect(_reads(_cost(doc, 0, 'tours'), [doc]), contains('$label: $value'));
    }
    // The console's own booking number is not the supplier's reference.
    final ours = _invoice(const [
      InvoiceItem(title: 'Hotel', unitPkr: 1, details: [
        ItemDetail('Booking reference', 'MF-BKG-261210-0007'),
      ]),
    ]);
    expect(_reads(_cost(ours, 0, 'hotels'), [ours]), isNot(contains('MF-BKG')));
  });

  test('a hotel\'s cost keeps its working, in each of the three ways it is '
      'agreed: on the paper and on the bill\'s own voucher', () {
    final doc = _invoice([_stay('Sample Inn', 'Makkah', _one.detailLine)]);
    for (final (mode, says) in const [
      (HotelRateMode.perPerson, 'SAR 500 per person × 2 persons × 4 nights = '
          'SAR 4,000 at 77 = PKR 308,000'),
      (HotelRateMode.perRoomNight, 'SAR 500 × 2 rooms × 4 nights = SAR 4,000 '
          'at 77 = PKR 308,000'),
      (HotelRateMode.total, 'Total cost for the stay: SAR 500 (4 nights × 2 '
          'rooms, 2 persons) at 77 = PKR 38,500'),
    ]) {
      // As the invoice form writes it (invoice_service_form.dart).
      final sum = hotelModeCalculation(mode, 'SAR', 500,
              persons: 2, rooms: 2, nights: 4)
          .replaceFirst('Total for the stay:', 'Total cost for the stay:');
      final bill = _cost(doc, 0, 'hotels',
          working: '$sum at 77 = PKR '
              '${mode == HotelRateMode.total ? '38,500' : '308,000'}');
      expect(_reads(bill, [doc]), contains('Cost: $says'));
      expect(voucherDetailLines(bill, [doc], txns: [bill]),
          contains('Calculation: $says'));
      expect(costNarration(bill), contains(says));
    }
    // "Total for the stay", as the cost window calls it.
    final total = _cost(doc, 0, 'hotels',
        working: 'Total for the stay: SAR 500 (4 nights × 2 rooms) at 77 = '
            'PKR 38,500');
    expect(_reads(total, [doc]), contains('Cost: Total for the stay: SAR 500'));
  });

  test('a package bought part by part: each supplier reads his own part, and '
      'none the hotel of another', () {
    final doc = _invoice([
      packageLine(
          title: '15 days Umrah',
          nights: 14,
          makkahHotel: 'Sample Inn',
          madinahHotel: 'Other Inn',
          travellers: 2,
          travellerNames: _picked,
          pricePerPersonPkr: 250000),
    ]);
    for (final (service, says) in const [
      ('visas', 'Visa, part of an Umrah package'),
      ('hotels', 'Hotel, part of an Umrah package'),
      ('transport', 'Transport, part of an Umrah package'),
      ('ticketing', 'Air ticket, part of an Umrah package'),
    ]) {
      final paper = _reads(_cost(doc, 0, service), [doc]);
      expect(paper.split('\n')[2], says);
      _none(paper, ['Sample Inn', 'Other Inn', '×  Umrah']);
      expect(paper, contains('Traveller 1: Sample Traveller One'));
    }
    // One supplier for all of it reads all of it.
    _all(_reads(_cost(doc, 0, 'umrah'), [doc]),
        ['2 × Umrah package', 'Makkah hotel: Sample Inn', 'Other Inn']);
    // The one hotel there is may be named to its supplier.
    final single = _invoice([
      packageLine(
          title: '7 days Umrah',
          nights: 6,
          makkahHotel: 'Sample Inn',
          travellers: 2,
          pricePerPersonPkr: 120000),
    ]);
    expect(_reads(_cost(single, 0, 'hotels'), [single]),
        contains('Makkah hotel: Sample Inn'));
  });

  test('a posting moved to another account\'s invoice prints that invoice and '
      'its service', () {
    final bill = _before(_cost(_invoice(const [_posted]), 0, 'visas'));
    // The server changes invoiceId and nothing else.
    final moved = FinTxn.fromMap(
        bill.refNo, {...bill.toMap(), 'invoiceId': 'inv99'});
    final old = _invoice(const [
      InvoiceItem(title: 'Umrah visa — Sample Traveller Nine', unitPkr: 1),
    ]);
    final now = InvoiceDoc(
        id: 'inv99',
        number: 'MF-INV-261215-0099',
        customerName: 'Sample Customer Yar',
        phone: '',
        dept: 'visas',
        items: const [_posted]);
    final docs = [old, now];
    final paper = _reads(moved, docs);
    _all(paper, ['Against invoice MF-INV-261215-0099', 'Travel date: 2026-12-24']);
    _none(paper, ['Nine', 'Sample Customer Yar']);
    expect(VendorBook(docs, [moved]).screenWords(moved).first,
        contains('Against invoice MF-INV-261215-0099 · Sample Customer Yar'));
  });

  test('small truths: no working status, no multiplied nights, a list of '
      'tickets in one piece', () {
    final stay = _invoice([
      hotelLine(
          hotel: 'Sample Inn',
          checkIn: _in,
          checkOut: _out,
          rooms: 2,
          guests: 2,
          ratePerNightPkr: 26250),
    ]);
    expect(stay.items.single.qty, 8);
    final hotel = _reads(_cost(stay, 0, 'hotels'), [stay]);
    expect(hotel.split('\n')[2], startsWith('Hotel'));
    _all(hotel, ['Nights: 4', 'Rooms: 2']);
    final doc = _invoice(const [
      InvoiceItem(title: 'Air ticket', unitPkr: 45000, details: [
        ItemDetail('Traveller', 'Sample Traveller One'),
        ItemDetail('Visa', 'Not applied'),
        ItemDetail('Ticket number(s)', '0651234567890\n0651234567891'),
      ]),
    ]);
    final paper = _reads(_cost(doc, 0, 'ticketing'), [doc]);
    expect(paper, contains('0651234567890, 0651234567891'));
    expect(paper, isNot(contains('Not applied')));
  });

  test('every label the console writes is a decision: it goes to the vendor, '
      'or it is named here as staying in the house', () {
    const stays = {
      // The passport.
      'Passport number', 'Passport expiry', 'Nationality', 'Gender',
      'Date of birth',
      // Ours: the customer's side, the desk's words, our price.
      'Agent', 'Note', 'Details', 'Supplier', 'Sale amount (PKR)',
      'Driver name', 'Driver contact', 'Special requests',
      'Special requests (meals, wheelchair)', 'Cancellation policy',
      'Inclusions', 'Exclusions', 'Visa included', 'Flights included',
      'Transport included', 'Ziyarat included', 'Decision expected',
      'Documents still missing',
    };
    final labels = {
      for (final t in kBuiltInEntryTypes)
        for (final f in t.fields) f.label,
      for (final s in kBookingSpecs.values) ...[
        s.refLabel, s.startLabel, s.endLabel, //
        for (final f in s.fields) f.label,
      ],
      // The Posting Center's own forms, on the server.
      for (final m in RegExp(r'F\("\w+", "([^"]+)"').allMatches(
          File('functions/service-posting.js').readAsStringSync()))
        m[1]!,
      // A quotation's line, from its source.
      for (final m in RegExp(r"^\s+\('([^']+)', ", multiLine: true).allMatches(
          File('lib/features/admin/quotation/quotation_to_invoice.dart')
              .readAsStringSync()))
        m[1]!,
      // The invoice form.
      for (final i in [
        _stay('Sample Inn', 'Makkah', 'Sample Traveller One'),
        _umrahVisa('Sample Traveller One'),
        airTicketLine(
            passenger: 'Sample Traveller One',
            airline: 'Saudia (SV)',
            from: 'LHE Lahore',
            to: 'JED Jeddah',
            depart: _in,
            returnOn: _out,
            pnr: 'QX7PLM',
            ticketNo: '0651234567890',
            flightNo: 'SV 739',
            bookingClass: 'Economy',
            baggage: '23 kg',
            farePkr: 1),
        transportLine(
            route: 'JED › Makkah',
            vehicle: 'GMC',
            date: _in,
            vehicles: 2,
            persons: 7,
            passengers: 'Sample Traveller One',
            ratePkr: 1),
        packageLine(
            title: '15 days Umrah',
            nights: 14,
            makkahHotel: 'Sample Inn',
            madinahHotel: 'Other Inn',
            travellers: 2,
            travellerNames: 'Sample Traveller One',
            pricePerPersonPkr: 1),
      ])
        for (final d in i.details) d.label,
    }..removeAll(const ['Calculation', 'Rate basis']); // our price
    expect(labels, containsAll(['Hotel confirmation no. (HCN)', 'Category']));
    final undecided = [
      for (final l in labels)
        if (vendorMayRead(l) == stays.contains(l)) l,
    ];
    expect(undecided, isEmpty);
  });

  test('our own screen and the bill\'s own voucher keep every fact, an amount '
      'in it too; only what the line is sold for goes', () {
    const line = InvoiceItem(
        title: 'Hotel · Sample Inn, Makkah',
        unitPkr: 26250,
        unitFx: 350,
        qty: 8,
        details: [
          ItemDetail('Hotel', 'Sample Inn'),
          ItemDetail('Rooms', '101,102'),
          ItemDetail('Cancellation policy',
              'Free until 20 Dec, then SAR 200 per night'),
          ItemDetail('Special requests',
              'Extra bed SAR 50 paid at the desk by the guest'),
          ItemDetail('Description', 'Courier Rs 500, stay Rs 26,250 a night'),
          ItemDetail('Note', 'Call before arrival'),
          ItemDetail('Agent', 'Sample Agency Qom'),
          ItemDetail('Rate', 'SAR 350'),
          ItemDetail('Calculation', 'SAR 350 × 2 rooms × 4 nights = SAR 2,800'),
        ]);
    final doc = _invoice(const [line]);
    final bill = _cost(doc, 0, 'hotels');
    for (final words in [
      VendorBook([doc], [bill]).screenWords(bill).join('\n'),
      voucherDetailLines(bill, [doc], txns: [bill]).join('\n'),
    ]) {
      _all(words, [
        'Rooms: 101,102', 'Free until 20 Dec, then SAR 200 per night',
        'Extra bed SAR 50 paid at the desk', 'Courier Rs 500',
        'Note: Call before arrival', 'Agent: Sample Agency Qom', //
      ]);
      _none(words, ['26,250', '26250', 'SAR 350', '2,800']);
    }
    _none(_reads(bill, [doc]),
        ['Courier', 'Call before', 'Agency', 'Extra bed', 'SAR 200']);
    // A price in the title with nothing beside it is known by its value;
    // every other number of the desk's stays.
    for (final (typed, left) in const [
      ('Umrah visa 45000 batch 38500', 'Umrah visa batch 38500'),
      ('Umrah visa 45000x3', 'Umrah visa'),
      ('Umrah visa 45,000/person', 'Umrah visa'),
      ('Umrah visa sale 41000', 'Umrah visa'),
    ]) {
      final doc = _invoice([InvoiceItem(title: typed, unitPkr: 45000)]);
      final bill = _cost(doc, 0, 'visas');
      final book = VendorBook([doc], [bill]);
      expect(book.screenWords(bill)[1], left);
      expect(voucherDetailLines(bill, [doc], txns: [bill]), contains(left));
      for (final note in [book.narration(bill), costNarration(bill, docs: [doc])]) {
        expect(note, contains(' — Line 1: $left — SAR 500 per person'));
      }
    }
  });

  test('an entry corrected in the Posting Center shows its service on our '
      'screen and on its own voucher too', () {
    final corrected = FinTxn(
        id: 'e1',
        voucher: VoucherType.bill,
        date: DateTime(2026, 12, 12),
        debitAccountId: 'cos_visas',
        creditAccountId: 'ap',
        amountPkr: 38000,
        partyId: 'VN1',
        invoiceId: 'inv42',
        refNo: '$_no-COST-Eabc123',
        description: 'Cost of invoice $_no — ${_posted.title} — '
            'Sample Vendor Zed — PKR 38000 per person × 1 person = PKR 38000');
    expect(VendorBook([inv], [corrected]).screenWords(corrected).join('\n'),
        contains('Travel date: 2026-12-24'));
    expect(voucherDetailLines(corrected, [inv], txns: [corrected]).join('\n'),
        contains('Travel date: 2026-12-24'));
  });

  test('the vendor\'s PDF itself: a balance beside every entry, an advance and '
      'a refund called so, and none of our terms or accounts', () async {
    final entries = [
      _entry(VoucherType.payment, 'Advance · via Cash',
          amount: 50000, ref: 'MF-VPV-261202-000002'),
      _entry(VoucherType.receipt, 'Refund · Ref: 77',
          amount: 12000, ref: 'MF-CRV-261203-000003'),
    ];
    num balance = 0;
    Future<String> print(Party party) async => pdfText(
        await buildPartyStatementPdfBytes(
            party: party,
            from: DateTime(2026, 12),
            to: DateTime(2026, 12, 21),
            scopeLabel: 'All services',
            opening: 0,
            subHead: 'Suppliers of visas',
            aging: const [0, 0, 0, 0],
            lines: [
          for (final t in entries)
            StatementLine(
                date: t.date,
                voucherLabel: statementVoucherLabel(party, t),
                ref: t.refNo,
                details: t.description,
                paperOf: () => _reads(t, const []),
                debit: partySignedAmount(_zed, t) > 0 ? t.amountPkr : 0,
                credit: partySignedAmount(_zed, t) < 0 ? t.amountPkr : 0,
                balance: balance += partySignedAmount(_zed, t)),
        ]));
    TestWidgetsFlutterBinding.ensureInitialized();
    final paper = await print(_zed);
    expect(paper, contains('Balance Rs (50,000)'));
    expect(paper, contains('Balance Rs (38,000)'));
    expect(paper, contains('Rs 38,000 advance with Sample Vendor Zed'));
    expect(paper, contains('Advance with Sample Vendor Zed: Rs 38,000'));
    expect(paper, contains('BILLED Rs 0 REFUNDED Rs 12,000 PAID Rs 50,000'));
    _none(paper, ['TERMS', 'refund policy', 'Chart of Accounts', 'payable to']);
    // A long reference stands whole beside the text.
    expect(paper, contains('MF-VPV-261202-000002 Payment made'));
    // A customer's paper keeps both.
    _all(await print(const Party(id: 'c1', name: 'Xen', type: 'customer')),
        ['TERMS', 'Chart of Accounts: Suppliers of visas']);
  });

  test('an entry of three hundred travellers goes over to the next page', () {
    final body = [
      'Against invoice $_no',
      'Travellers: ${[for (var i = 0; i < 300; i++) 'Sample Traveller $i'].join(', ')}',
      'Bill 4521',
    ].join('\n');
    final blocks = statementBlocks(body);
    expect(blocks.length, greaterThan(10));
    expect(blocks.every((b) => b.length <= 440), isTrue);
    expect(blocks.join(' ').replaceAll(RegExp(r'\s+'), ' '),
        body.replaceAll(RegExp(r'\s+'), ' '));
  });
}
