// Departures (a view of the Booking CRM): which bookings are listed, what each still needs, and
// the page itself.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/pilgrims.dart';
import 'package:mavensfly/features/admin/booking_departures.dart';

// 9 Dec 2026, 22:00 in Lahore.
final _now = DateTime.utc(2026, 12, 9, 17);

const _done = Pilgrim(
    name: 'Ali Raza',
    passportNumber: 'AB1234567',
    passportExpiry: '2031-04-18',
    visa: PilgrimVisa.issued,
    ticket: PilgrimTicket.issued,
    room: '1');
const _open = Pilgrim(name: 'Sara Raza', passportExpiry: '2027-02-01');

BookingComponent _c(String id, String kind,
        {ComponentStatus status = ComponentStatus.confirmed,
        String ref = 'REF-1',
        String driver = '',
        Map<String, String> fields = const {}}) =>
    BookingComponent(
        id: id,
        kind: kind,
        status: status,
        supplierRef: ref,
        fields: {if (driver.isNotEmpty) 'driverName': driver, ...fields});

ConfirmedBooking _b(String n, String name, DateTime travel,
        {List<Pilgrim> pilgrims = const [],
        List<BookingComponent>? components,
        BookingStage stage = BookingStage.confirmed}) =>
    ConfirmedBooking(
      number: n,
      customerName: name,
      stage: stage,
      travelStartAt: travel,
      components: components ?? [_c('c1', 'umrah')],
      pilgrims: pilgrims,
    );

final _ready = _b('MF-BKG-1', 'Ready Group', DateTime.utc(2026, 12, 12, 4),
    pilgrims: const [_done],
    components: [
      _c('c1', 'umrah'),
      _c('c2', 'hotel'),
      _c('c3', 'transport', driver: 'Naveed Akhtar'),
    ]);
final _gaps = _b('MF-BKG-2', 'Gap Group', DateTime.utc(2026, 12, 10, 4),
    pilgrims: const [_done, _open],
    components: [
      _c('c1', 'hajj'),
      _c('c2', 'hotel', status: ComponentStatus.requested),
      _c('c3', 'hotel'),
      _c('c4', 'transport'),
      _c('c5', 'transport', status: ComponentStatus.cancelled),
    ]);

void main() {
  test('the Pakistan day turns at 19:00 UTC', () {
    expect(pakistanDay(DateTime.utc(2026, 12, 9, 18, 59)),
        DateTime.utc(2026, 12, 9));
    expect(pakistanDay(DateTime.utc(2026, 12, 9, 19)),
        DateTime.utc(2026, 12, 10));
  });

  test('every service that travels from today within the range, soonest '
      'first', () {
    final list = bookingDepartures([
      _ready,
      _gaps,
      _b('MF-BKG-3', 'Yesterday', DateTime.utc(2026, 12, 8, 10)),
      // 19:30 UTC on the 8th is already the 9th in Lahore: today.
      _b('MF-BKG-4', 'Today', DateTime.utc(2026, 12, 8, 19, 30)),
      _b('MF-BKG-5', 'Far', DateTime.utc(2027, 2, 1)),
      _b('MF-BKG-6', 'Cancelled', DateTime.utc(2026, 12, 11),
          stage: BookingStage.cancelled),
      _b('MF-BKG-7', 'Flight only', DateTime.utc(2026, 12, 11),
          components: [_c('c1', 'flight')]),
      _b('MF-BKG-8', 'Every line cancelled', DateTime.utc(2026, 12, 11),
          components: [_c('c1', 'umrah', status: ComponentStatus.cancelled)]),
    ], _now);
    expect(list.map((d) => d.booking.number),
        ['MF-BKG-4', 'MF-BKG-2', 'MF-BKG-7', 'MF-BKG-1']);
    expect(list.map((d) => d.whenText),
        ['Today', 'Tomorrow', 'In 2 days', 'In 3 days']);
    expect(list[1].dateText, '10 Dec 2026');
    expect(
        bookingDepartures(
                [_b('MF-BKG-5', 'Far', DateTime.utc(2027, 2, 1))], _now,
                days: 90)
            .single
            .daysToGo,
        54);
  });

  test('ticketing, visa, hotel and transport bookings have their own checks',
      () {
    // A ticket-only booking: no traveller list is asked for.
    final ticket = Departure(
        _b('MF-BKG-20', 'Ticket', DateTime.utc(2026, 12, 20),
            components: [_c('c1', 'flight')]),
        _now);
    expect(ticket.services, ['Air ticket']);
    expect(ticket.gaps, ['1 air ticket not issued']);
    final ticketed = Departure(
        _b('MF-BKG-21', 'Ticketed', DateTime.utc(2026, 12, 20), components: [
          BookingComponent(
              id: 'c1',
              kind: 'flight',
              status: ComponentStatus.confirmed,
              supplierRef: 'PNR123',
              fields: const {'ticketNumbers': '214-1234567890'}),
        ]),
        _now);
    expect(ticketed.ready, isTrue);
    final expiring = Departure(
        _b('MF-BKG-23', 'Expiring', DateTime.utc(2026, 12, 20), components: [
          _c('c1', 'visa', fields: const {
            'visaNumber': 'V1',
            'visaExpiry': '2026-12-10',
          }),
          _c('c2', 'visa', fields: const {
            'visaNumber': 'V2',
            'visaExpiry': '2027-03-01',
          }),
        ]),
        _now);
    expect(expiring.gaps, contains('1 visa expires before travel'));
    final mixed = Departure(
        _b('MF-BKG-22', 'Mixed', DateTime.utc(2026, 12, 20), components: [
          _c('c1', 'visa'),
          _c('c2', 'hotel', status: ComponentStatus.requested),
          _c('c3', 'transport'),
        ]),
        _now);
    expect(mixed.services, ['Visa', 'Hotel', 'Transport']);
    expect(mixed.gaps, [
      '1 visa service without a visa number',
      '1 hotel not confirmed',
      '1 transfer without a driver',
    ]);
  });

  test('names on a hotel or transport booking owe no visa and no ticket',
      () {
    const guest = Pilgrim(name: 'Hamza Raza', passportNumber: 'EF1');
    final hotel = Departure(
        _b('MF-BKG-30', 'Hotel', DateTime.utc(2026, 12, 20),
            pilgrims: const [guest],
            components: [
              _c('c1', 'hotel'),
              _c('c2', 'transport', driver: 'Naveed Akhtar'),
            ]),
        _now);
    expect(hotel.gaps, isEmpty);
    expect(hotel.ready, isTrue);
    // With an air ticket on the booking, the traveller's ticket counts.
    final flown = Departure(
        _b('MF-BKG-31', 'Flight', DateTime.utc(2026, 12, 20),
            pilgrims: const [guest], components: [_c('c1', 'flight')]),
        _now);
    expect(flown.gaps, ['1 ticket to issue', '1 air ticket not issued']);
  });

  test('a group is ready only when nothing is missing', () {
    final ready = Departure(_ready, _now);
    expect(ready.gaps, isEmpty);
    expect(ready.ready, isTrue);
    final gaps = Departure(_gaps, _now);
    expect(gaps.hotels, hasLength(2));
    expect(gaps.hotelsConfirmed, 1);
    expect(gaps.transfers, hasLength(1));
    expect(gaps.gaps, [
      '1 passport number missing',
      '1 passport problem',
      '1 visa to issue',
      '1 ticket to issue',
      '1 hotel not confirmed',
      '1 transfer without a driver',
    ]);
    expect(
        Departure(_b('MF-BKG-9', 'New', DateTime.utc(2026, 12, 20)), _now)
            .gaps,
        ['No traveller list']);
    // A hotel marked confirmed with no reference is not confirmed.
    expect(
        Departure(
                _b('MF-BKG-10', 'No ref', DateTime.utc(2026, 12, 20),
                    pilgrims: const [_done],
                    components: [_c('c1', 'umrah'), _c('c2', 'hotel', ref: '')]),
                _now)
            .gaps,
        ['1 hotel not confirmed']);
  });

  for (final dark in [false, true]) {
    for (final w in [390.0, 820.0, 1280.0]) {
      testWidgets(
          'the page at W ${w.toInt()}${dark ? ' at night' : ''}: groups, '
          'counts and gaps, nothing overflows', (t) async {
        t.view.physicalSize = Size(w, 1400);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);
        if (dark) {
          setConsoleBrightness(true);
          addTearDown(() => setConsoleBrightness(false));
        }
        await t.pumpWidget(MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: Scaffold(
              body: BookingDepartures(bookings: [_ready, _gaps], now: _now)),
        ));
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        expect(t.takeException(), isNull);
        // A Hajj line still carries the Umrah package form's label.
        expect(find.text('Umrah package · Hotel · Transport'),
            findsNWidgets(2));
        expect(find.text('1 of 2 ready to travel'), findsOneWidget);
        expect(find.text('10 Dec 2026 · Tomorrow'), findsOneWidget);
        expect(find.text('MF-BKG-2 · Gap Group'), findsOneWidget);
        expect(find.textContaining(RegExp('6 to finish', caseSensitive: false)),
            findsOneWidget);
        expect(
            find.textContaining(
                RegExp('^Ready to travel\$', caseSensitive: false)),
            findsOneWidget);
        expect(find.text('Visas 1 of 2'), findsOneWidget);
        expect(find.text('Hotels confirmed 1 of 2'), findsOneWidget);
        expect(find.text('Transfers with driver 1 of 1'), findsOneWidget);
        expect(
            find.text('Still to do: 1 passport number missing · 1 passport '
                'problem · 1 visa to issue · 1 ticket to issue · 1 hotel not '
                'confirmed · 1 transfer without a driver'),
            findsOneWidget);
        await t.tap(find.byKey(const ValueKey('departures-gaps-only')));
        await t.pump();
        expect(find.text('MF-BKG-1 · Ready Group'), findsNothing);
        expect(find.text('MF-BKG-2 · Gap Group'), findsOneWidget);
      });
    }
  }

  testWidgets('no group in range says so', (t) async {
    await t.pumpWidget(MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(body: BookingDepartures(bookings: const [], now: _now)),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('No booking travels in the next 30 days.'),
        findsOneWidget);
  });
}
