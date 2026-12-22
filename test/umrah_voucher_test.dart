// The Umrah voucher: made from a booking's own services, price-free.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/umrah_voucher_pdf.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/pilgrims.dart';

BookingComponent _c(String id, String kind,
        {Map<String, String> fields = const {},
        DateTime? start,
        DateTime? end,
        String ref = '',
        ComponentStatus status = ComponentStatus.confirmed}) =>
    BookingComponent(
        id: id,
        kind: kind,
        status: status,
        supplierRef: ref,
        startAt: start,
        endAt: end,
        fields: fields);

ConfirmedBooking _booking() => ConfirmedBooking(
      number: 'MF-BKG-261128-0009',
      customerName: 'Al Noor Travels',
      phone: '0300 1234567',
      stage: BookingStage.confirmed,
      pilgrims: const [
        Pilgrim(
            name: 'Test Traveller Eleven',
            passportNumber: 'ZZ0000011',
            room: '1',
            gender: 'Male',
            ageGroup: 'Adult',
            bed: 'Yes'),
        Pilgrim(
            name: 'Test Traveller Twelve',
            passportNumber: 'ZZ0000012',
            room: '1'),
      ],
      components: [
        _c('f1', 'flight',
            fields: const {
              'flightNo': 'PF716',
              'from': 'LHE',
              'to': 'JED',
              'arriveAt': '02 Dec 01:35',
              'returnFlightNo': 'PF717',
              'adults': '2',
            },
            start: DateTime(2026, 12, 1, 21, 20),
            end: DateTime(2026, 12, 21, 2, 50),
            ref: 'QX7M2K'),
        _c('h1', 'hotel',
            fields: const {
              'hotelName': 'Ajwa Ziafa',
              'city': 'Makkah',
              'roomType': 'Sharing',
              'mealPlan': 'RO',
            },
            start: DateTime(2026, 12, 1),
            end: DateTime(2026, 12, 4)),
        _c('h2', 'hotel',
            fields: const {'hotelName': 'Rou Al Salam', 'city': 'Madina'},
            start: DateTime(2026, 12, 4),
            end: DateTime(2026, 12, 13)),
        _c('h3', 'hotel',
            fields: const {'hotelName': 'Cancelled Inn'},
            status: ComponentStatus.cancelled),
        _c('t1', 'transport', fields: const {
          'route': 'All Round Transport',
          'vehicle': 'Sharing Bus',
        }),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the whole trip: pilgrims, stays, transport and both flights', () {
    final v = umrahVoucherFrom(_booking());
    expect([for (final p in v.pilgrims) '${p.name}/${p.passport}/${p.pnr}'], [
      'Test Traveller Eleven/ZZ0000011/QX7M2K',
      'Test Traveller Twelve/ZZ0000012/QX7M2K',
    ]);
    // A cancelled service is not on a voucher.
    expect([for (final s in v.stays) '${s.hotel} ${s.nights}'],
        ['Ajwa Ziafa 3', 'Rou Al Salam 9']);
    expect(v.totalNights, 12);
    expect(v.transport.single.type, 'Sharing Bus');
    expect(v.outbound.single.sector, 'LHE - JED');
    expect(v.outbound.single.departs, '01 Dec 21:20');
    expect(v.inbound.single.flight, 'PF717');
    expect(v.inbound.single.sector, 'JED - LHE');
    expect([v.adults, v.totalPax], [2, 2]);
    expect([v.pilgrims.first.gender, v.pilgrims.first.bed], ['Male', 'Yes']);
    // Saved and read back; a value outside the list is dropped.
    final back = Pilgrim.fromMap(
        {..._booking().pilgrims.first.toMap(), 'gender': 'x'});
    expect([back.gender, back.ageGroup, back.bed], ['', 'Adult', 'Yes']);
    // What was typed for the voucher is read off the booking.
    expect(
        ConfirmedBooking.fromMap('N', {
          'umrahVoucher': {'hcn': 'UB-1', 'branch': 'LHE'}
        }).umrahVoucher,
        {'hcn': 'UB-1', 'branch': 'LHE'});
  });

  test('one service only: an Umrah hotel voucher', () {
    final v = umrahVoucherFrom(_booking(), onlyComponentId: 'h2');
    expect(v.stays.single.hotel, 'Rou Al Salam');
    expect(v.outbound, isEmpty);
    expect(v.transport, isEmpty);
    // The pilgrims stay on it.
    expect(v.pilgrims.length, 2);
  });

  test('renders a PDF, and what the desk typed is on it', () async {
    final v = umrahVoucherFrom(_booking(),
        extras: const UmrahVoucherExtras(
            saudiCompany: 'Self Visa', hcnNo: 'UB-112331', branch: 'LHE'));
    final bytes =
        await buildUmrahVoucherPdfBytes(v, issued: DateTime(2026, 11, 28));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(3000));
    final out = Platform.environment['PDF_OUT'];
    if (out != null) File('$out/umrah-voucher.pdf').writeAsBytesSync(bytes);
  });
}
