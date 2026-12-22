// Owner, 22 Dec: every printing path says the rooms. The invoice PDF's
// per-person row carries the basis sentence with the rooms; the Umrah
// voucher's accommodation table gains a Rooms column; the customer
// statement narrates "in 15 quad rooms"; the vendor statement carries
// the per-person-for-the-stay working.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/core/utils/export/umrah_voucher_pdf.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart'
    show bookingInvoiceLines;

import 'support/test_output.dart';

final _in = DateTime(2027, 1, 10), _out = DateTime(2027, 1, 20);

/// [named] adds two guest names: the vendor statement case needs them;
/// the printed-invoice picture is made without them, like its BEFORE
/// picture from the old code, so the two differ only in the words.
InvoiceItem _zz(HotelRateMode mode, num rate, {bool named = true}) =>
    hotelLine(
        hotel: 'ZZ Test Hotel',
        city: 'Makkah',
        roomType: 'Quad',
        checkIn: _in,
        checkOut: _out,
        rooms: 15,
        guests: 60,
        guestNames: named ? 'Test Traveller One\nTest Traveller Two' : '',
        ratePerNightPkr: rate,
        mode: mode);

ConfirmedBooking _booking() => ConfirmedBooking(
        number: 'MF-BKG-261222-0003',
        customerName: 'ZZ Test Agency',
        components: [
          BookingComponent(
              id: 'c1',
              kind: 'hotel',
              supplierRef: 'HCN-1',
              startAt: DateTime.utc(2027, 1, 10),
              endAt: DateTime.utc(2027, 1, 20),
              pax: 4,
              sellPkr: 300000,
              fields: const {
                'hotelName': 'ZZ Test Makkah Hotel',
                'city': 'Makkah',
                'roomType': 'Double',
                'rooms': '2',
                'adults': '4',
              }),
        ]);

InvoiceDoc _invoice(List<InvoiceItem> items) => InvoiceDoc(
    id: 'id-3',
    number: 'MF-INV-261222-0003',
    customerName: 'ZZ Test Agency',
    phone: '',
    dept: 'hotels',
    partyType: 'b2b',
    createdBy: 'staff@example.test',
    items: items);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the invoice PDF renders the four hotel bases and a booking total, '
      'each saying its rooms', () async {
    final inv = _invoice([
      _zz(HotelRateMode.perPerson, 2500, named: false),
      _zz(HotelRateMode.perPersonStay, 60000, named: false),
      _zz(HotelRateMode.perRoomNight, 9000, named: false),
      _zz(HotelRateMode.total, 1350000, named: false),
      ...bookingInvoiceLines(_booking()),
    ]);
    expect(perPersonCalculation(inv.items[0]),
        'PKR 2,500 per person × 60 persons × 10 nights = PKR 1,500,000 (15 rooms)');
    expect(
        perPersonCalculation(inv.items[1]),
        'PKR 60,000 per person for the stay × 60 persons = PKR 3,600,000 '
        '(15 rooms, 10 nights)');
    // A room rate keeps its room total; the share is the per-person row.
    expect(perPersonCalculation(inv.items[2]),
        startsWith('Per-person share: PKR 22,500 per person × 60 persons'));
    expect(perPersonCalculation(inv.items[3]),
        'Total for the stay: PKR 1,350,000 (10 nights × 15 rooms, 60 persons)');
    expect(perPersonCalculation(inv.items[4]),
        'Total for the stay: PKR 300,000 (10 nights × 2 rooms, 4 persons)');
    for (final item in inv.items.take(4)) {
      final facts = {for (final d in item.cleanDetails) d.label: d.value};
      expect(facts['Rooms'], '15', reason: item.title);
      expect(facts.containsKey('Rate basis'), isTrue, reason: item.title);
    }
    expect(inv.items[4].title, contains('2 rooms × 10 nights · 4 guests'));
    final bytes = await buildInvoicePdfBytes(inv);
    expect(bytes.length, greaterThan(1000));
    final dir = testOutputDir('hotel-rooms');
    File('${dir.path}/invoice-hotel-bases.pdf').writeAsBytesSync(bytes);
  });

  test('the Umrah voucher carries the rooms of a hotel stay, none for a '
      'package stay', () async {
    final v = umrahVoucherFrom(_booking());
    expect(v.stays.single.rooms, 2);
    expect(v.stays.single.nights, 10);
    final bytes =
        await buildUmrahVoucherPdfBytes(v, issued: DateTime(2026, 12, 22));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(3000));
    final package = umrahVoucherFrom(ConfirmedBooking(
        number: 'MF-BKG-261222-0004',
        customerName: 'ZZ Test Agency',
        components: [
          BookingComponent(
              id: 'u1',
              kind: 'umrah',
              startAt: DateTime.utc(2027, 1, 10),
              fields: const {
                'packageName': 'ZZ Test Package',
                'makkahHotel': 'ZZ Test Makkah Hotel',
                'makkahNights': '5',
              }),
        ]));
    expect(package.stays.single.rooms, 0);
    expect(package.stays.single.nights, 5);
  });

  test('the customer statement narrates the room count', () {
    String body(String facts) {
      final (_, b) = statementEntryNarrative([
        'Invoice MF-INV-261222-0003 — ZZ Test Agency',
        'Hotel · Details: ZZ Test Hotel, Makkah · $facts · '
            'Check-in: 10 Jan 2027 · Check-out: 20 Jan 2027 · Nights: 10 · '
            'Travellers: 60 persons',
      ].join('\n'));
      return b;
    }

    expect(body('Room type: Quad · Rooms: 15'), contains('in 15 quad rooms'));
    expect(body('Room type: Quad'), contains('in quad rooms'));
    expect(body('Rooms: 15'), contains('in 15 rooms'));
    expect(body('Room type: Double · Rooms: 1'), contains('in 1 double room'));
  });

  test('the vendor statement carries the per-person-for-the-stay working',
      () {
    final inv = _invoice([_zz(HotelRateMode.perPersonStay, 60000)]);
    const stay = 'PKR 60,000 per person for the stay × 60 persons = '
        'PKR 3,600,000 (15 rooms, 10 nights)';
    final bill = buildCostBill(
        invoice: inv,
        n: 1,
        vendorId: 'VE-ZZ',
        vendorName: 'ZZ Test Hotel Desk',
        service: 'hotels',
        amountPkr: 3600000,
        by: 'accounts@example.test',
        approved: true,
        now: DateTime.utc(2026, 12, 22),
        note: '${costLineTag(0, inv.items.single.title)} — $stay');
    final lines = costStatementDetails(bill, [inv]);
    expect(lines.last, 'Cost: $stay');
    expect(lines.join('\n'), contains('ZZ Test Hotel'));
    expect(lines.join('\n'), contains('Test Traveller One'));
  });
}
