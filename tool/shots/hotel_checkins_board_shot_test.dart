import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/ops/hotel_checkins.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';

import '../../test/support/ops_sample_days.dart';
import 'hotel_checkins_camera.dart';

/// The Board before and after hotels sold on an invoice come to it by
/// themselves (D17): the same five made-up sales on both pictures, two
/// booked in the Booking CRM and three sold on an invoice.
///
/// `board-after-…`, in this checkout:
///   `OUT=dir flutter test --no-pub tool/shots/hotel_checkins_board_shot_test.dart`
///
/// `board-before-…`: the same command with `LIVE=1`, in a copy of acca2ccd
/// (the code that was live) with this file, hotel_checkins_camera.dart and
/// test/support/ops_sample_days.dart put into it. Nothing else changes, so
/// the old screen shows what the old server had stored.
final _live = (Platform.environment['LIVE'] ?? '').isNotEmpty;

/// A hotel sold on an invoice. The live server keeps its title and nothing
/// else (`bookingOf`, functions/invoice-booking.js in acca2ccd): no days,
/// so no day of the board has it, and no mark the desk could have made.
ConfirmedBooking _onInvoice(
  String number, {
  required String customer,
  required bool agent,
  required String names,
  required String checkIn,
  required String checkOut,
  required int nights,
  String hotel = 'Sample Towers',
  String city = 'Makkah',
  String roomType = 'Quad',
  int rooms = 2,
  String adults = '4',
  String children = '1',
  required String ref,
  Map<String, dynamic>? ops,
}) {
  if (!_live) {
    return invoiceBooking(number,
        customer: customer,
        agent: agent,
        names: names,
        checkIn: checkIn,
        checkOut: checkOut,
        hotel: hotel,
        city: city,
        roomType: roomType,
        rooms: '$rooms',
        adults: adults,
        children: children,
        ref: ref,
        ops: ops);
  }
  final invoice = number.replaceFirst('MF-BKG', 'MF-INV');
  return ConfirmedBooking.fromMap(number, {
    'number': number,
    'stage': 'confirmed',
    'customerName': customer,
    'partyType': agent ? 'b2b' : 'b2c',
    'dept': 'sales',
    'assignedTo': opsEditor.email,
    'createdBy': opsEditor.email,
    'createdAt': '2026-12-22T06:00:00.000Z',
    'updatedAt': '2026-12-22T06:00:00.000Z',
    'confirmedAt': '2026-12-22T06:00:00.000Z',
    'fromInvoice': true,
    'invoiceNumber': invoice,
    'notes': 'Created from invoice $invoice.',
    'components': [
      {
        'id': 'inv1',
        'kind': 'hotel',
        'status': 'draft',
        'supplierRef': ref,
        'tzLabel': 'PKT',
        'pax': nights * rooms,
        'sellPkr': 300000,
        'deadlines': const <Object>[],
        'fields': {'title': 'Hotel · $hotel, $city · $roomType'},
      },
    ],
  });
}

/// A hotel booked in the Booking CRM: on the board today, as after.
ConfirmedBooking _inCrm(String number,
        {required String customer,
        required String checkIn,
        required String checkOut,
        required String hotel,
        required String city,
        required String ref,
        Map<String, dynamic>? ops}) =>
    ConfirmedBooking.fromMap(number, {
      'number': number,
      'stage': 'confirmed',
      'customerName': customer,
      'partyType': 'b2c',
      'dept': 'hotels',
      'createdAt': '2026-12-22T06:00:00.000Z',
      'updatedAt': '2026-12-22T06:00:00.000Z',
      'travelStartAt': '${checkIn}T00:00:00+05:00',
      'travelEndAt': '${checkOut}T00:00:00+05:00',
      'components': [
        {
          'id': 'c1',
          'kind': 'hotel',
          'status': 'confirmed',
          'supplierRef': ref,
          'startAt': '${checkIn}T00:00:00+05:00',
          'endAt': '${checkOut}T00:00:00+05:00',
          'fields': {
            'hotelName': hotel,
            'city': city,
            'roomType': 'Double',
            'rooms': '1',
            'adults': '2',
            'mealPlan': 'Breakfast',
          },
        },
      ],
      'ops': ?(ops == null ? null : {'c1': ops}),
    });

/// Sunday 10 January 2027.
List<ConfirmedBooking> _sales() => [
      _inCrm('MF-BKG-270107-100143',
          customer: 'Fahad Sample',
          checkIn: '2027-01-10',
          checkOut: '2027-01-14',
          hotel: 'Sample Palace',
          city: 'Jeddah',
          ref: 'HCN-1443'),
      _inCrm('MF-BKG-270105-100121',
          customer: 'Nadia Sample',
          checkIn: '2027-01-08',
          checkOut: '2027-01-12',
          hotel: 'Sample Garden',
          city: 'Madinah',
          ref: 'HCN-6612',
          ops: checkedInOps('2027-01-08', DateTime.utc(2027, 1, 8, 10))),
      _onInvoice('MF-BKG-270102-100011',
          customer: 'Sample Agency',
          agent: true,
          names: 'Adeel Sample\nSana Sample',
          checkIn: '2027-01-10',
          checkOut: '2027-01-15',
          nights: 5,
          ref: 'HCN-7781'),
      _onInvoice('MF-BKG-270103-100022',
          customer: 'Bilal Sample',
          agent: false,
          names: 'Bilal Sample',
          checkIn: '2027-01-10',
          checkOut: '2027-01-13',
          nights: 3,
          hotel: 'Sample Garden',
          city: 'Madinah',
          roomType: 'Double',
          rooms: 1,
          adults: '2',
          children: '0',
          ref: ''),
      _onInvoice('MF-BKG-270104-100055',
          customer: 'Kamran Sample',
          agent: false,
          names: 'Kamran Sample\nLaiba Sample',
          checkIn: '2027-01-05',
          checkOut: '2027-01-10',
          nights: 5,
          ref: 'HCN-5511',
          ops: checkedInOps('2027-01-05', DateTime.utc(2027, 1, 5, 12))),
    ];

/// The Hotels desk.
const _desk = StaffMember(
  email: 'hotels.desk@example.test',
  name: 'Mariam Iqbal',
  department: Department.hotels,
  perms: {'bookings.view': true, 'bookings.update': true},
  permsConfigured: true,
);

void main() {
  setUpAll(loadShotFonts);

  for (final window in [1280.0, 390.0]) {
    testWidgets('the Board, ${window.toInt()}', (t) async {
      final sales = _sales();
      await openShot(
        t,
        window,
        900,
        const HotelCheckinsSection(),
        (app) => ProviderScope(
          retry: (_, _) => null,
          overrides: [
            staffSelfProvider.overrideWith((ref) => Stream.value(_desk)),
            staffListProvider
                .overrideWith((ref) => Stream.value(sampleStaff())),
            confirmedBookingsProvider
                .overrideWith((ref) => Stream.value(sales)),
            opsRangeBookingsProvider.overrideWith(
                (ref, key) => Stream.value(OpsRangeResult(sales))),
            opsClockProvider.overrideWithValue(() => kInvoiceNow),
          ],
          child: app,
        ),
      );
      await fitPage(t);
      await shoot(t, 'board-${_live ? 'before' : 'after'}-${window.toInt()}');
    });
  }
}
