// Every Transport dispatch rule that is not a widget (design 2.1, 2.2,
// 2.7, 3.1-3.5): the step, chips, order, the first-card rule, figures,
// the day timeline, the presses a trip offers, its stamp, the driver
// options and parity with the server's no-driver alert.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/transport_card.dart';
import 'package:mavensfly/features/admin/ops/trip_logic.dart';

import 'support/ops_sample_days.dart';

const _day = '2026-12-08';
const _today = OpsDay(2026, 12, 8);

/// 14:20 Saudi time on 8 Dec.
final _now = DateTime.utc(2026, 12, 8, 11, 20);

BookingComponent _line({
  String id = 'c1',
  String day = _day,
  String time = '16:00',
  ComponentStatus status = ComponentStatus.confirmed,
  Map<String, dynamic> fields = const {},
}) =>
    BookingComponent(
      id: id,
      kind: 'transport',
      status: status,
      startAt: DateTime.utc(2026, 12, 8, 5),
      fields: {
        'serviceDate': day,
        if (time.isNotEmpty) 'pickupTime': time,
        'pickupPoint': 'Jeddah Airport',
        'dropPoint': 'Makkah · Al Safa Heights',
        ...fields,
      },
    );

ConfirmedBooking _booking(
  List<BookingComponent> lines, {
  String number = 'MF-BKG-261208-123450',
  BookingStage stage = BookingStage.confirmed,
  Map<String, dynamic> ops = const {},
  String dept = 'sales',
  DateTime? updatedAt,
  DateTime? createdAt,
  BookingCancellation cancellation = const BookingCancellation(),
}) =>
    ConfirmedBooking(
      number: number,
      stage: stage,
      customerName: 'Tariq Mahmood',
      dept: dept,
      components: lines,
      ops: ops,
      createdBy: 'omar.farooq@example.test',
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.utc(2026, 12, 7, 9),
      cancellation: cancellation,
    );

TripView _trip({
  String time = '16:00',
  String day = _day,
  ComponentStatus status = ComponentStatus.confirmed,
  Map<String, dynamic> fields = const {},
  Map<String, dynamic>? ops,
  BookingStage stage = BookingStage.confirmed,
  DateTime? createdAt,
  BookingCancellation cancellation = const BookingCancellation(),
  DateTime? updatedAt,
}) {
  final b = _booking(
    [_line(time: time, day: day, status: status, fields: fields)],
    stage: stage,
    ops: ops == null ? const {} : {'c1': ops},
    createdAt: createdAt,
    cancellation: cancellation,
    updatedAt: updatedAt,
  );
  return tripViewOf(b, b.components.single);
}

const _named = {'driverName': 'Naveed Akhtar', 'driverContact': '+92 312 0000000'};
const _phoneOnly = {'driverContact': '+92 300 0000000'};

Map<String, dynamic> _entry(String action, String from, String to, DateTime at,
        [Map<String, dynamic> extra = const {}]) =>
    {
      'action': action,
      'from': from,
      'to': to,
      'at': at.toIso8601String(),
      'by': 'sana.khalid@example.test',
      'byName': 'Sana Khalid',
      ...extra,
    };

void main() {
  group('the step (2.1), first match wins', () {
    test('booking cancelled beats everything', () {
      final t = _trip(
          stage: BookingStage.cancelled,
          fields: _named,
          ops: {'status': 'onTheWay'});
      expect(t.step, TripStep.cancelled);
      expect(t.reasonTitle, 'Booking cancelled');
      expect(t.bookingPill, 'BOOKING CANCELLED');
    });
    test('a cancelled line beats a stored step', () {
      final t = _trip(
          status: ComponentStatus.cancelled, ops: {'status': 'pickedUp'});
      expect(t.step, TripStep.cancelled);
    });
    test('a declined line', () {
      expect(_trip(status: ComponentStatus.declined).step, TripStep.declined);
      expect(_trip(status: ComponentStatus.declined).reasonTitle, 'Declined');
    });
    test('a stored step beats the driver', () {
      for (final s in kTripOpsStatuses) {
        expect(_trip(fields: _named, ops: {'status': s}).step.id, s);
      }
    });
    test('an unknown stored word is ignored', () {
      expect(_trip(ops: {'status': 'bogus'}).step, TripStep.requested);
      expect(_trip(ops: {'status': 'checkedIn'}).step, TripStep.requested,
          reason: 'a hotel word means nothing on a trip');
    });
    test('a named driver', () {
      final t = _trip(fields: _named);
      expect(t.step, TripStep.driverAssigned);
      expect(t.driverPhoneOnly, isFalse);
      expect(t.driverKey, 'naveed akhtar|923120000000');
    });
    test('a driver phone only is a driver (C9)', () {
      final t = _trip(fields: _phoneOnly);
      expect(t.step, TripStep.driverAssigned);
      expect(t.driverPhoneOnly, isTrue);
      expect(tripIsUrgent(t, DateTime.utc(2026, 12, 8, 12, 30)), isFalse);
    });
    test('a contact that is no phone is no driver', () {
      expect(_trip(fields: {'driverContact': 'N/A'}).step, TripStep.requested);
      expect(_trip(fields: {'driverContact': '300-000'}).step,
          TripStep.requested);
      expect(_trip(fields: {'driverName': '   '}).step, TripStep.requested);
    });
    test('otherwise Requested', () {
      expect(_trip().step, TripStep.requested);
    });
    test('a stored step marked on another day is ignored and said so (C14)',
        () {
      final t = _trip(fields: _named, ops: {
        'status': 'noShow',
        'day': '2026-12-07',
        'reason': 'Nobody came.',
      });
      expect(t.step, TripStep.driverAssigned);
      expect(t.rescheduledFrom?.step, TripStep.noShow);
      expect(t.rescheduledFrom?.day, const OpsDay(2026, 12, 7));
      expect(t.reasonTitle, '', reason: 'the old reason is not shown');
    });
    test('the same step marked on the trip\'s day counts', () {
      final t = _trip(ops: {'status': 'noShow', 'day': _day, 'reason': 'x y z'});
      expect(t.step, TripStep.noShow);
      expect(t.rescheduledFrom, isNull);
      expect(t.reasonTitle, 'No-show');
      expect(t.reasonText, 'x y z');
    });
  });

  group('what a trip view carries', () {
    test('pills', () {
      expect(_trip(status: ComponentStatus.requested).supplierPill,
          'COMPANY: ON REQUEST');
      expect(_trip(status: ComponentStatus.draft).supplierPill, 'COMPANY: DRAFT');
      expect(_trip(status: ComponentStatus.waitlisted).supplierPill,
          'COMPANY: WAITLISTED');
      expect(_trip().supplierPill, '');
      expect(_trip(stage: BookingStage.onHold).bookingPill, 'BOOKING ON HOLD');
      expect(_trip(stage: BookingStage.completed).bookingPill,
          'BOOKING COMPLETED');
      expect(_trip(stage: BookingStage.travelling).bookingPill, '');
    });
    test('the reason of a board cancel, and none for a form cancel', () {
      final board = _trip(status: ComponentStatus.cancelled, ops: {
        'reason': 'Customer moved the trip to 10 Dec.',
        'history': [
          _entry('cancel', 'requested', 'cancelled',
              DateTime.utc(2026, 12, 8, 7)),
        ],
      });
      expect(board.reasonTitle, 'Cancelled');
      expect(board.reasonText, 'Customer moved the trip to 10 Dec.');
      final form = _trip(
          status: ComponentStatus.cancelled,
          ops: {'reason': 'an old no-show reason'});
      expect(form.reasonText, '');
    });
    test('passengers: the field, else the line count, else unknown', () {
      expect(_trip(fields: {'pax': '6'}).passengers, 6);
      expect(_trip(fields: {'pax': 'six'}).passengers, isNull);
      final b = _booking([
        BookingComponent(
            id: 'c1', kind: 'transport', pax: 3, fields: const {'pax': ''}),
      ]);
      expect(tripViewOf(b, b.components.single).passengers, 3);
    });
    test('the key is the register\'s Row Key', () {
      expect(_trip().key, 'MF-BKG-261208-123450#c1');
    });
    test('the name a booking edit removed (S10)', () {
      final t = _trip(fields: _phoneOnly, ops: {
        'history': [
          _entry('assignDriver', 'requested', 'driverAssigned',
              DateTime.utc(2026, 12, 7, 12), {'driverName': 'Kamran Ali'}),
        ],
      });
      expect(t.driverNameRemoved, isTrue);
      expect(t.removedDriverName, 'Kamran Ali');
      final removedByBoard = _trip(ops: {
        'history': [
          _entry('assignDriver', 'requested', 'driverAssigned',
              DateTime.utc(2026, 12, 7, 12), {'driverName': 'Kamran Ali'}),
          _entry('unassignDriver', 'driverAssigned', 'requested',
              DateTime.utc(2026, 12, 7, 13)),
        ],
      });
      expect(removedByBoard.driverNameRemoved, isFalse);
    });
  });

  group('the flight row (3.1.6)', () {
    String row(Map<String, dynamic> f) => _trip(fields: f).flightRow;
    FlightGap gap(Map<String, dynamic> f) => _trip(fields: f).flightGap;
    test('arrives when the trip starts at the airport', () {
      expect(
          row({'flightNo': 'SV 9739', 'flightTime': '15:30', 'terminal': '1'}),
          'SV 9739 · arrives 15:30 · Terminal 1');
    });
    test('departs when it ends there', () {
      expect(
          row({
            'pickupPoint': 'Makkah hotel',
            'dropPoint': 'Jeddah Airport',
            'flightNo': 'SV 3102',
            'flightTime': '9:05',
          }),
          'SV 3102 · departs 09:05');
    });
    test('no word when both or neither mention an airport', () {
      expect(
          row({
            'pickupPoint': 'Jeddah Airport',
            'dropPoint': 'Madinah Airport',
            'flightNo': 'SV 1',
            'flightTime': '15:30',
          }),
          'SV 1 · 15:30');
    });
    test('a time that is not H:MM is shown as typed; a terminal word too', () {
      expect(row({'flightNo': 'PK 744', 'flightTime': '3pm', 'terminal': 'North'}),
          'PK 744 · arrives 3pm · North');
      expect(row({'flightNo': 'PK 744', 'terminal': '2B'}), 'PK 744 · Terminal 2B');
    });
    test('the Airport field\'s text counts as a mention', () {
      expect(
          row({
            'pickupPoint': 'KJIA gate 4',
            'dropPoint': 'Makkah hotel',
            'airport': 'KJIA',
            'flightNo': 'SV 9',
            'flightTime': '12:00',
          }),
          'SV 9 · arrives 12:00');
    });
    test('the gaps', () {
      expect(gap({'flightNo': 'SV 1'}), FlightGap.none);
      expect(
          gap({'pickupPoint': 'Makkah hotel', 'dropPoint': 'Madinah hotel'}),
          FlightGap.noFlight);
      expect(
          gap({
            'pickupPoint': 'Makkah hotel',
            'dropPoint': 'Madinah hotel',
            'airport': 'MED',
          }),
          FlightGap.numberMissing);
      expect(
          gap({'pickupPoint': 'Arrivals hall', 'dropPoint': 'Madinah hotel'}),
          FlightGap.numberMissing);
      expect(
          gap({'pickupPoint': 'Hotel', 'dropPoint': 'Hotel', 'route': 'JED - MED'}),
          FlightGap.numberMissing);
    });
  });

  group('the board day (C10)', () {
    test('a 00:30 PKT pick-up sits on the previous Saudi day', () {
      final b = _booking([
        _line(day: '2026-12-09', time: '00:30', fields: {'airport': 'LHE'}),
      ]);
      expect(tripsOn([b], _today), hasLength(1));
      expect(tripsOn([b], const OpsDay(2026, 12, 9)), isEmpty);
      final t = tripsOn([b], _today).single;
      expect(t.day, const OpsDay(2026, 12, 9), reason: 'the voucher day stays');
    });
    test('L8: the spoken summary carries the label\'s date and the phone',
        () {
      final b = _booking([
        _line(day: '2026-12-09', time: '00:30',
            fields: {'airport': 'LHE', ..._named}),
      ]);
      final t = tripsOn([b], _today).single;
      expect(tripPickupLabel(t), 'Pick-up · Pakistan time · Wed 9 Dec');
      final spoken = tripSpokenSummary(t, _now);
      expect(spoken, startsWith('00:30 pick-up, Pakistan time, Wed 9 Dec'));
      expect(spoken,
          contains(', driver Naveed Akhtar, phone +92 312 0000000'));
      final phoneOnly = tripSpokenSummary(_trip(fields: _phoneOnly), _now);
      expect(phoneOnly, contains(', driver phone +92 300 0000000'));
      expect(tripSpokenSummary(_trip(), _now), startsWith('16:00 pick-up, '));
    });
    test('a trip with no time stays on its voucher day', () {
      final b = _booking([_line(time: '')]);
      expect(tripsOn([b], _today).single.pickupAt, isNull);
    });
    test('a transfer that names nobody shows the names of its booking', () {
      ConfirmedBooking of(Map<String, dynamic> fields) =>
          ConfirmedBooking.fromMap('MF-BKG-1', {
            'number': 'MF-BKG-1',
            'stage': 'confirmed',
            'customerName': 'Al Noor Travels',
            'partyType': 'b2b',
            'pilgrims': [
              {'name': 'Adeel Sample', 'passportNumber': 'ZZ0000001'},
              {'name': 'Sana Sample ZZ0000002'},
            ],
            'components': [_line(fields: fields).toMap()],
          });
      final whole = tripsOn([of(const {})], _today).single;
      expect(whole.names, ['Adeel Sample', 'Sana Sample']);
      expect(whole.leadPassenger, 'Adeel Sample');
      expect(whole.partyLine, 'Agent: Al Noor Travels');
      expect(whole.passengers, isNull, reason: 'nobody counted who drives');
      final own =
          tripsOn([of(const {'travellers': 'Umar Sample'})], _today).single;
      expect(own.names, ['Umar Sample']);
    });
    test('only transport lines are trips', () {
      final b = _booking([
        const BookingComponent(id: 'h1', kind: 'hotel'),
        _line(id: 'c2'),
      ]);
      expect([for (final t in tripsOn([b], _today)) t.line.id], ['c2']);
    });
    test('tomorrow\'s urgent trips, for the after-midnight notice', () {
      final b = _booking([
        _line(id: 'c1', day: '2026-12-09', time: '00:20'),
        _line(id: 'c2', day: '2026-12-09', time: '03:00'),
        _line(id: 'c3', day: '2026-12-09', time: '00:10', fields: _named),
      ]);
      final at2230 = DateTime.utc(2026, 12, 8, 19, 30);
      expect(
          [
            for (final t in crossMidnightUrgent([b], now: at2230, todaySa: _today))
              t.line.id,
          ],
          ['c1']);
      expect(crossMidnightUrgent([b], now: _now, todaySa: _today), isEmpty);
      // The transfer of a cancelled invoice alarms nobody.
      final sold = _booking([_line(id: 'inv1', day: '2026-12-09', time: '00:20')])
          .copyWith(invoiceNumber: 'MF-INV-1');
      List<TripView> urgent(Set<String> cancelled) =>
          crossMidnightUrgent([sold],
              now: at2230, todaySa: _today, cancelledInvoices: cancelled);
      expect(urgent(const {}), hasLength(1));
      expect(urgent({'MF-INV-1'}), isEmpty);
    });
    test('undated trips on live bookings stand in a list of their own', () {
      final b = _booking([
        const BookingComponent(id: 'c1', kind: 'transport'),
        const BookingComponent(
            id: 'c2', kind: 'transport', status: ComponentStatus.cancelled),
        _line(id: 'c3'),
      ]);
      List<String> asked(ConfirmedBooking b, OpsDay today) =>
          [for (final t in undatedTrips(allTrips([b]), today)) t.line.id];
      expect(asked(b, _today), ['c1']);
      expect(
          asked(_booking(b.components, stage: BookingStage.cancelled), _today),
          isEmpty);
      // The last day of the booking is that of c3, then of its hotel; 15 days
      // later the journey is over and nobody is asked any more.
      expect(asked(b, _today.addDays(15)), ['c1']);
      expect(asked(b, _today.addDays(16)), isEmpty);
      final hotel = b.copyWith(travelEndAt: DateTime.utc(2026, 12, 14, 19));
      expect(asked(hotel, _today.addDays(22)), ['c1']);
      expect(asked(hotel, _today.addDays(23)), isEmpty);
      final alone = _booking([const BookingComponent(id: 'c1', kind: 'transport')]);
      expect(asked(alone, _today.addDays(300)), ['c1'],
          reason: 'nothing says it is over');
    });
  });

  group('chips (3.2)', () {
    // The pick-up is 16:00 Saudi = 13:00Z; now moves around it.
    DateTime minutesBefore(int m) =>
        DateTime.utc(2026, 12, 8, 13).subtract(Duration(minutes: m));
    TripChip? chip(TripView t, int m) => tripChip(t, minutesBefore(m));

    test('Requested and Driver assigned', () {
      for (final t in [_trip(), _trip(fields: _named)]) {
        expect(chip(t, -1)!.text, 'Pick-up was 1 min ago');
        expect(chip(t, -1)!.tone, ChipTone.amber);
        expect(chip(t, 0)!.text, 'Starts in less than 1 min');
        expect(chip(t, 0)!.tone, ChipTone.amber);
        expect(chip(t, 120)!.text, 'Starts in 2 h 00 min');
        expect(chip(t, 120)!.tone, ChipTone.amber);
        expect(chip(t, 121)!.tone, ChipTone.grey);
        expect(chip(t, 1439)!.text, 'Starts in 23 h 59 min');
        expect(chip(t, 1439)!.tone, ChipTone.grey);
        expect(chip(t, 1440), isNull);
      }
      expect(chip(_trip(), 100)!.spoken, 'Starts in 1 hour 40 minutes');
      expect(chip(_trip(), -65)!.text, 'Pick-up was 1 h 05 min ago');
      // What a screen reader says beside the chip, in plain English (L3).
      expect(chip(_trip(), -65)!.spoken, 'Pick-up was 1 hour 5 minutes ago');
      expect(chip(_trip(), -1)!.spoken, 'Pick-up was 1 minute ago');
      expect(chip(_trip(), 0)!.spoken, 'Starts in less than a minute');
      expect(chip(_trip(), 120)!.spoken, 'Starts in 2 hours');
      expect(chip(_trip(), 121)!.spoken, 'Starts in 2 hours 1 minute');
    });
    test('On the way, before and after the pick-up', () {
      final t = _trip(fields: _named, ops: {'status': 'onTheWay'});
      expect(chip(t, 30)!.text, 'Pick-up in 30 min');
      expect(chip(t, 30)!.tone, ChipTone.blue);
      expect(chip(t, -5)!.text, 'Pick-up was 5 min ago');
      expect(chip(t, -5)!.tone, ChipTone.amber);
    });
    test('Picked up, before and after its drop-off', () {
      final t = _trip(
          fields: {..._named, 'dropoffTime': '2026-12-09 02:15'},
          ops: {'status': 'pickedUp'});
      // The drop-off is 02:15 Saudi on 9 Dec = 23:15Z on 8 Dec.
      expect(tripChip(t, DateTime.utc(2026, 12, 8, 23, 15))!.text,
          'Drop-off about 9 Dec, 02:15');
      expect(tripChip(t, DateTime.utc(2026, 12, 8, 23, 15))!.tone,
          ChipTone.blue);
      final late = tripChip(t, DateTime.utc(2026, 12, 8, 23, 16))!;
      expect(late.text, 'Drop-off was due 9 Dec, 02:15');
      expect(late.tone, ChipTone.amber);
      expect(tripChip(_trip(ops: {'status': 'pickedUp'}), _now), isNull,
          reason: 'no drop-off, no chip');
    });
    test('no chip for a finished or closed trip, or with no time', () {
      for (final s in ['dropped', 'completed', 'noShow']) {
        expect(chip(_trip(ops: {'status': s}), 30), isNull, reason: s);
      }
      expect(chip(_trip(status: ComponentStatus.cancelled), 30), isNull);
      expect(chip(_trip(time: ''), 30), isNull);
    });
    test('urgent: Requested with a pick-up two hours away or less, or past',
        () {
      expect(tripIsUrgent(_trip(), minutesBefore(120)), isTrue);
      expect(tripIsUrgent(_trip(), minutesBefore(121)), isFalse);
      expect(tripIsUrgent(_trip(), minutesBefore(-300)), isTrue);
      expect(tripIsUrgent(_trip(fields: _named), minutesBefore(10)), isFalse);
      expect(tripIsUrgent(_trip(time: ''), minutesBefore(10)), isFalse);
    });
  });

  group('order (3.3)', () {
    test('a column: urgent, then open with no time, then by moment', () {
      final b = _booking([
        _line(id: 'c1', time: '20:00'),
        _line(id: 'c2', time: ''),
        _line(id: 'c3', time: '15:00'),
        _line(id: 'c10', time: '20:00'),
        _line(id: 'c4', time: '12:00'),
      ]);
      final trips = tripsOn([b], _today)
        ..sort((x, y) => compareForColumn(x, y, _now));
      // 12:00 is past (urgent), 15:00 within 2 hours (urgent).
      expect([for (final t in trips) t.line.id], ['c4', 'c3', 'c2', 'c1', 'c10']);
    });
    test('the list: urgent, open no time, open, dropped, the rest', () {
      final b = _booking([
        _line(id: 'c1', time: '09:00', fields: _named),
        _line(id: 'c2', time: '08:00', fields: _named),
        _line(id: 'c3', time: '15:00'),
        _line(id: 'c4', time: '', fields: _named),
        _line(id: 'c5', time: '07:00', fields: _named),
        _line(id: 'c6', time: '06:00', status: ComponentStatus.cancelled),
      ], ops: {
        'c1': {'status': 'dropped'},
        'c2': {'status': 'completed'},
        'c5': {'status': 'onTheWay'},
      });
      final trips = tripsOn([b], _today)
        ..sort((x, y) => compareForList(x, y, _now));
      expect([for (final t in trips) t.line.id],
          ['c3', 'c4', 'c5', 'c1', 'c6', 'c2']);
    });
    test('ties break on the booking number, then the line number', () {
      final a = _booking([_line(id: 'c2')], number: 'MF-BKG-261208-123451');
      final b = _booking([_line(id: 'c10'), _line(id: 'c9')],
          number: 'MF-BKG-261208-123450');
      final trips = tripsOn([a, b], _today)
        ..sort((x, y) => compareForColumn(x, y, _now));
      expect([for (final t in trips) t.key], [
        'MF-BKG-261208-123450#c9',
        'MF-BKG-261208-123450#c10',
        'MF-BKG-261208-123451#c2',
      ]);
    });
    test('the eight columns, declined inside Cancelled', () {
      final b = _booking([
        _line(id: 'c1'),
        _line(id: 'c2', status: ComponentStatus.declined),
        _line(id: 'c3', status: ComponentStatus.cancelled),
      ]);
      final cols = tripColumns(tripsOn([b], _today), _now);
      expect(cols.keys, [
        TripStep.requested,
        TripStep.driverAssigned,
        TripStep.onTheWay,
        TripStep.pickedUp,
        TripStep.dropped,
        TripStep.completed,
        TripStep.cancelled,
        TripStep.noShow,
      ]);
      expect([for (final t in cols[TripStep.cancelled]!) t.line.id],
          ['c2', 'c3'],
          reason: 'same moment and booking: by line number');
    });
  });

  group('the first card on the board is the earliest urgent trip (3.3.2)', () {
    const zones = [
      {'pickupPoint': 'Jeddah Airport'},
      {'airport': 'LHE'},
      {'airport': 'DXB'},
      {'pickupPoint': 'Makkah hotel'},
    ];
    const statuses = [
      ComponentStatus.confirmed,
      ComponentStatus.requested,
      ComponentStatus.cancelled,
      ComponentStatus.declined,
    ];
    test('200 generated days, now spread over each day', () {
      final rnd = Random(20261208);
      var urgentDays = 0;
      for (var n = 0; n < 200; n++) {
        final base = const OpsDay(2026, 12, 1).addDays(n);
        final lines = <BookingComponent>[];
        final ops = <String, dynamic>{};
        for (var i = 0; i < 4 + rnd.nextInt(12); i++) {
          final id = 'c${i + 1}';
          final day = base.addDays(rnd.nextInt(3) - 1).iso;
          final time = rnd.nextInt(10) == 0
              ? ''
              : '${rnd.nextInt(24).toString().padLeft(2, '0')}:'
                  '${(rnd.nextInt(12) * 5).toString().padLeft(2, '0')}';
          final fields = <String, dynamic>{
            ...zones[rnd.nextInt(zones.length)],
            if (rnd.nextBool()) ..._named,
            if (rnd.nextInt(6) == 0) ..._phoneOnly,
          };
          lines.add(BookingComponent(
            id: id,
            kind: 'transport',
            status: statuses[rnd.nextInt(10) < 7 ? 0 : rnd.nextInt(4)],
            fields: {
              'serviceDate': day,
              if (time.isNotEmpty) 'pickupTime': time,
              ...fields,
            },
          ));
          if (rnd.nextInt(4) == 0) {
            ops[id] = {
              'status': kTripOpsStatuses.elementAt(rnd.nextInt(5)),
            };
          }
        }
        final bookings = [_booking(lines, ops: ops)];
        // Now: spread over the day, plus the two hours before Saudi
        // midnight and the hours around Pakistan midnight.
        final dayStart = base.startUtc(3);
        final nows = [
          for (var h = 0; h < 24; h += 3)
            dayStart.add(Duration(hours: h, minutes: rnd.nextInt(60))),
          dayStart.add(Duration(hours: 22, minutes: rnd.nextInt(120))),
          dayStart.add(Duration(hours: 21, minutes: rnd.nextInt(120))),
          dayStart.add(Duration(hours: 1, minutes: rnd.nextInt(60))),
        ];
        for (final now in nows) {
          final todaySa = saudiToday(now);
          final shown = tripsOn(bookings, todaySa);
          final cols = tripColumns(shown, now);
          final first = [for (final c in cols.values) ...c].firstOrNull;
          final anyUrgent = shown.any((t) => tripIsUrgent(t, now));
          if (anyUrgent) {
            urgentDays++;
            expect(tripIsUrgent(first!, now), isTrue,
                reason: '${base.iso} at $now');
            final earliest = shown.where((t) => tripIsUrgent(t, now)).reduce(
                (a, b) => a.pickupAt!.isBefore(b.pickupAt!) ? a : b);
            expect(first.pickupAt, earliest.pickupAt);
          }
          // Every upcoming urgent trip before Saudi midnight is on Today.
          for (final b in bookings) {
            for (final c in b.components) {
              final t = tripViewOf(b, c);
              final p = t.pickupAt;
              if (!tripIsUrgent(t, now) || p == null || p.isBefore(now)) {
                continue;
              }
              final onToday = OpsDay.ofInstant(p, 3) == todaySa;
              expect(t.boardDay == todaySa, onToday);
            }
          }
          // And the notice shows exactly when a trip of tomorrow is urgent.
          final tomorrow = todaySa.addDays(1);
          final expected = [
            for (final b in bookings)
              for (final c in b.components)
                if (tripViewOf(b, c).boardDay == tomorrow &&
                    tripIsUrgent(tripViewOf(b, c), now))
                  c.id,
          ];
          expect(
              [
                for (final t in crossMidnightUrgent(bookings,
                    now: now, todaySa: todaySa))
                  t.line.id,
              ]..sort(),
              expected..sort());
        }
      }
      expect(urgentDays, greaterThan(100), reason: 'the property was tried');
    });
  });

  group('figures (3.4)', () {
    test('the picture\'s day: 12, 2, 3, 2', () {
      final trips = tripsOn(sampleTransportDay(kTransportNow), _today);
      final f = tripFigures(trips,
          now: kTransportNow, day: _today, todaySa: _today);
      expect([for (final x in f) x.label],
          ['Trips today', 'Not assigned', 'On the road', 'Completed']);
      expect([for (final x in f) x.value], ['12', '2', '3', '2']);
      expect([for (final x in f) x.caption], [
        '1 cancelled, 1 no-show',
        '1 within 2 hours',
        '2 on the way, 1 picked up',
        '1 dropped, still to close',
      ]);
      expect([for (final x in f) x.warn], [false, true, false, false]);
    });
    test('nothing on the day', () {
      final f =
          tripFigures(const [], now: _now, day: _today, todaySa: _today);
      expect([for (final x in f) x.value], ['0', '0', '0', '0']);
      expect([for (final x in f) x.caption], [
        'none cancelled',
        'every trip has a driver',
        'nobody on the road',
        'none waiting to close',
      ]);
      expect(f[1].warn, isFalse, reason: 'the dot only above 0');
    });
    test('each part, singular and plural', () {
      final b = _booking([
        _line(id: 'c1', time: '09:00'),
        _line(id: 'c2', time: '10:00'),
        _line(id: 'c3', time: '15:00'),
        _line(id: 'c4', time: '20:00'),
        _line(id: 'c5', status: ComponentStatus.cancelled),
        _line(id: 'c6', status: ComponentStatus.cancelled),
        _line(id: 'c7', status: ComponentStatus.declined),
        _line(id: 'c8', fields: _named),
        _line(id: 'c9', fields: _named),
        _line(id: 'c10', fields: _named),
      ], ops: {
        'c8': {'status': 'pickedUp'},
        'c9': {'status': 'dropped'},
        'c10': {'status': 'dropped'},
      });
      final f = tripFigures(tripsOn([b], _today),
          now: _now, day: _today, todaySa: _today);
      expect(f[0].caption, '2 cancelled, 1 declined');
      expect(f[1].value, '4');
      expect(f[1].caption, '2 past pick-up time, 1 within 2 hours');
      expect(f[2].caption, '1 picked up');
      expect(f[3].caption, '2 dropped, still to close');
    });
    test('another day', () {
      final tomorrow = _today.addDays(1);
      final b = _booking([
        _line(id: 'c1', day: '2026-12-09', time: '09:15'),
        _line(id: 'c2', day: '2026-12-09', time: '02:40'),
      ]);
      final f = tripFigures(tripsOn([b], tomorrow),
          now: _now, day: tomorrow, todaySa: _today);
      expect(f[0].label, 'Trips tomorrow');
      expect(f[1].caption, 'first pick-up at 02:40');
      final noTimes = _booking([_line(day: '2026-12-10', time: '')]);
      final later = const OpsDay(2026, 12, 10);
      final g = tripFigures(tripsOn([noTimes], later),
          now: _now, day: later, todaySa: _today);
      expect(g[0].label, 'Trips on 10 Dec');
      expect(g[1].caption, 'no pick-up times set');
      expect(
          tripFigures(const [],
                  now: _now, day: _today.addDays(-1), todaySa: _today)
              .first
              .label,
          'Trips yesterday');
    });
    test('today with no urgent part', () {
      final f = tripFigures(tripsOn([_booking([_line(time: '20:00')])], _today),
          now: _now, day: _today, todaySa: _today);
      expect(f[1].caption, 'none within 2 hours');
    });
  });

  group('the day timeline (3.5)', () {
    test('the picture\'s day: No driver first, then drivers by first pick-up',
        () {
      final trips = tripsOn(sampleTransportDay(kTransportNow), _today);
      final tl = timelineDay(trips, sampleSavedDrivers, _today);
      expect([for (final l in tl.lanes) l.title], [
        'No driver',
        'Imran Yousaf',
        'Naveed Akhtar',
        'Fahad Iqbal',
        'Usman Tariq',
        'Asif Javed',
      ]);
      expect(tl.lanes.first.isNoDriver, isTrue);
      expect(tl.lanes.first.caption, '2 trips to assign');
      expect(tl.lanes.first.phoneCaption, '2 to assign · 16:00, 20:25');
      expect(tl.lanes.first.tripCount, 3,
          reason: 'the cancelled trip without a driver is drawn there too');
      expect(tl.lanes[1].caption, 'Hyundai Staria · 1 trip');
      expect(tl.lanes[2].caption, 'Toyota HiAce · 3 trips');
      expect(tl.lanes[2].phoneCaption, '3 trips · 06:30');
      expect(tl.lanes[4].caption, 'Kia Carnival · 2 trips');
      expect(tl.lanes[5].caption, 'Toyota HiAce · 1 trip',
          reason: 'the vehicle of the board\'s own assignment');
      expect(tl.noTime, isEmpty);
      expect(tl.axisStart, DateTime.utc(2026, 12, 7, 21));
      for (final lane in tl.lanes) {
        for (final bar in lane.bars) {
          expect(bar.start.isBefore(tl.axisStart), isFalse);
          expect(bar.end.isAfter(tl.axisStart.add(const Duration(hours: 24))),
              isFalse);
          expect(bar.end.isAfter(bar.start), isTrue);
        }
      }
      final kinds = {
        for (final l in tl.lanes)
          for (final b in l.bars) b.trip.step: b.kind,
      };
      expect(kinds[TripStep.requested], BarKind.noDriver);
      expect(kinds[TripStep.driverAssigned], BarKind.assigned);
      expect(kinds[TripStep.onTheWay], BarKind.onRoad);
      expect(kinds[TripStep.pickedUp], BarKind.onRoad);
      expect(kinds[TripStep.dropped], BarKind.done);
      expect(kinds[TripStep.completed], BarKind.done);
      expect(kinds[TripStep.cancelled], BarKind.closed);
      expect(kinds[TripStep.noShow], BarKind.closed);
    });
    test('overlapping bars take sub-rows; a drop-off after midnight is cut',
        () {
      final b = _booking([
        _line(id: 'c1', time: '10:00', fields: {..._named, 'dropoffTime': '12:00'}),
        _line(id: 'c2', time: '11:00', fields: _named),
        _line(id: 'c3', time: '12:00', fields: _named),
        _line(id: 'c4', time: '23:30',
            fields: {..._named, 'dropoffTime': '2026-12-09 01:00'}),
        _line(id: 'c5', time: '', fields: _named),
      ]);
      final tl = timelineDay(tripsOn([b], _today), const [], _today);
      final lane = tl.lanes.single;
      expect(lane.title, 'Naveed Akhtar');
      expect(lane.subRows, 2);
      expect({for (final bar in lane.bars) bar.trip.line.id: bar.subRow},
          {'c1': 0, 'c2': 1, 'c3': 0, 'c4': 0});
      final late = lane.bars.firstWhere((x) => x.trip.line.id == 'c4');
      expect(late.end, tl.axisStart.add(const Duration(hours: 24)));
      expect([for (final t in tl.noTime) t.line.id], ['c5']);
      expect(lane.caption, '4 trips', reason: 'no vehicle known: left out');
    });
    test('a phone-only lane: the saved driver with those digits, else the phone',
        () {
      final b = _booking([
        _line(id: 'c1', time: '10:00', fields: {'driverContact': '+92 312 0000000'}),
        _line(id: 'c2', time: '12:00',
            fields: {'driverContact': '0300 0000009', 'vehicle': 'GMC Yukon XL'}),
      ]);
      final tl = timelineDay(tripsOn([b], _today), sampleSavedDrivers, _today);
      expect([for (final l in tl.lanes) l.title],
          ['Naveed Akhtar', '0300 0000009']);
      expect(tl.lanes.last.caption, 'GMC Yukon XL · 1 trip · name not entered',
          reason: 'the most common vehicle of its trips');
    });
    test('L10: a phone-only trip of a saved driver joins the named lane', () {
      final b = _booking([
        _line(id: 'c1', time: '10:00', fields: _named),
        _line(id: 'c2', time: '10:30', fields: {'driverContact': '+92 312 0000000'}),
        _line(id: 'c3', time: '12:00', fields: {'driverName': 'naveed akhtar ', 'driverContact': '+92 312 0000000'}),
      ]);
      final tl = timelineDay(tripsOn([b], _today), sampleSavedDrivers, _today);
      expect([for (final l in tl.lanes) l.title], ['Naveed Akhtar']);
      final lane = tl.lanes.single;
      expect(lane.tripCount, 3);
      expect([for (final bar in lane.bars) bar.trip.line.id], ['c1', 'c2', 'c3'],
          reason: 'time order inside the lane');
      expect(lane.subRows, 2, reason: 'the clash shows in one lane');
      expect(lane.caption, isNot(contains('name not entered')));
    });

    test('the lane name: the saved spelling, else the most frequent one', () {
      final b = _booking([
        _line(id: 'c1', time: '10:00',
            fields: {'driverName': 'fahad iqbal', 'driverContact': '+92 345 0000000'}),
        _line(id: 'c2', time: '12:00',
            fields: {'driverName': 'Fahad Iqbal', 'driverContact': '+92 345 0000000'}),
        _line(id: 'c3', time: '14:00',
            fields: {'driverName': 'Fahad  Iqbal', 'driverContact': '+92 345 0000000'}),
        _line(id: 'c4', time: '16:00',
            fields: {'driverName': 'Fahad Iqbal', 'driverContact': '+92 345 0000000'}),
      ]);
      final tl = timelineDay(tripsOn([b], _today), const [], _today);
      expect(tl.lanes.single.title, 'Fahad Iqbal');
      expect(tl.lanes.single.tripCount, 4);
    });
    test('No driver with nothing to assign', () {
      final b = _booking([_line(status: ComponentStatus.cancelled)]);
      final tl = timelineDay(tripsOn([b], _today), const [], _today);
      expect(tl.lanes.single.caption, '1 without a driver');
    });
    test('short routes', () {
      expect(shortRoute(_trip()), 'Jeddah › Makkah',
          reason: 'the first known city word of each place');
      expect(
          shortRoute(_trip(fields: {
            'pickupPoint': 'Hilton Suites',
            'dropPoint': 'Al Safa Heights · Tower 2',
          })),
          'Hilton Suites › Al Safa Height',
          reason: 'the text before the first separator, clipped to 14');
      expect(
          shortRoute(_trip(fields: {
            'pickupPoint': 'Hotel Pearl Continental, Lahore',
            'dropPoint': 'Allama Iqbal International Airport',
          })),
          'Lahore › Allama Iqbal');
      expect(
          shortRoute(_trip(fields: {'pickupPoint': '', 'dropPoint': 'Madinah'})),
          '');
      expect(
          shortRoute(_trip(fields: {
            'pickupPoint': 'Swissotel Al Maqam Grand Tower',
            'dropPoint': 'Makkah',
          })),
          'Swissotel Al M › Makkah');
      for (final (route, short) in const [
        ('Jeddah Airport › Makkah hotel', 'Jeddah › Makkah'),
        ('Jeddah Airport to Makkah', 'Jeddah › Makkah'),
        ('Makkah ziyarat', ''),
        ('Jeddah › Makkah › Madinah', ''),
      ]) {
        expect(
            shortRoute(_trip(fields: {
              'pickupPoint': '',
              'dropPoint': '',
              'route': route,
            })),
            short);
      }
    });
  });

  group('presses (2.2, 2.7)', () {
    // Today at 14:20 Saudi; tomorrow's trips at 02:00 Saudi (< 6 h from
    // 22:00) and 12:00 (> 6 h); a past day.
    final late = DateTime.utc(2026, 12, 8, 19); // 22:00 Saudi
    const tomorrow = '2026-12-09';

    Set<TripAction> actions(TripView t, DateTime now, {bool canEdit = true}) =>
        tripActions(t, canEdit: canEdit, now: now, todaySa: saudiToday(now));

    const movement = {
      TripAction.markOnTheWay,
      TripAction.markPickedUp,
      TripAction.markDropped,
      TripAction.noShow,
    };
    final full = <String, Set<TripAction>>{
      'requested': {TripAction.assignDriver, TripAction.cancel, TripAction.addNote},
      'driverAssigned': {
        TripAction.changeDriver,
        TripAction.removeDriver,
        TripAction.markOnTheWay,
        TripAction.noShow,
        TripAction.cancel,
        TripAction.addNote,
      },
      'onTheWay': {
        TripAction.changeDriver,
        TripAction.markPickedUp,
        TripAction.backToDriverAssigned,
        TripAction.noShow,
        TripAction.cancel,
        TripAction.addNote,
      },
      'pickedUp': {
        TripAction.markDropped,
        TripAction.backToOnTheWay,
        TripAction.addNote,
      },
      'dropped': {
        TripAction.markCompleted,
        TripAction.backToPickedUp,
        TripAction.addNote,
      },
      'completed': {TripAction.backToDropped, TripAction.addNote},
      'noShow': {TripAction.undoNoShow, TripAction.addNote},
    };
    TripView at(String step, String day, String time) => _trip(
        day: day,
        time: time,
        fields: step == 'requested' ? const {} : _named,
        ops: step == 'requested' || step == 'driverAssigned'
            ? null
            : {'status': step});

    for (final step in full.keys) {
      test('$step: today, past, tomorrow in under and over 6 hours', () {
        final today = at(step, _day, '16:00');
        expect(actions(today, _now), full[step], reason: 'today');
        final past = at(step, '2026-12-05', '16:00');
        expect(actions(past, _now), full[step], reason: 'a past day');
        final soon = at(step, tomorrow, '02:00');
        expect(actions(soon, late), full[step], reason: 'tomorrow, 4 h away');
        final far = at(step, tomorrow, '12:00');
        expect(actions(far, _now), full[step]!.difference(movement),
            reason: 'tomorrow, 21 h away');
        for (final t in [today, past, soon, far]) {
          expect(actions(t, _now, canEdit: false), isEmpty);
          expect(
              cardAction(t, canEdit: false, now: _now, todaySa: _today), isNull);
        }
      });
    }

    test('the card button', () {
      TripAction? card(TripView t, [DateTime? now]) => cardAction(t,
          canEdit: true, now: now ?? _now, todaySa: saudiToday(now ?? _now));
      expect(card(at('requested', _day, '16:00')), TripAction.assignDriver);
      expect(card(at('requested', tomorrow, '12:00')), TripAction.assignDriver,
          reason: 'assigning is allowed any day');
      expect(card(at('driverAssigned', _day, '16:00')), TripAction.markOnTheWay);
      expect(card(at('driverAssigned', tomorrow, '12:00')), isNull,
          reason: 'no movement button on a future day');
      expect(card(at('driverAssigned', tomorrow, '02:00'), late),
          TripAction.markOnTheWay);
      expect(card(at('onTheWay', _day, '16:00')), TripAction.markPickedUp);
      expect(card(at('pickedUp', _day, '16:00')), TripAction.markDropped);
      expect(card(at('dropped', tomorrow, '12:00')), TripAction.markCompleted,
          reason: 'Mark completed is always allowed');
      expect(card(at('completed', _day, '16:00')), isNull);
      expect(card(at('noShow', _day, '16:00')), isNull);
      expect(card(_trip(status: ComponentStatus.cancelled)), isNull);
    });

    test('a phone-only trip offers the driver\'s name (Change driver)', () {
      final t = _trip(fields: _phoneOnly);
      expect(actions(t, _now), contains(TripAction.changeDriver));
      expect(actions(t, _now), contains(TripAction.removeDriver));
    });

    test('a cancelled booking offers only a note', () {
      expect(actions(_trip(stage: BookingStage.cancelled, fields: _named), _now),
          {TripAction.addNote});
    });

    test('a declined line offers only a note', () {
      expect(actions(_trip(status: ComponentStatus.declined), _now),
          {TripAction.addNote});
    });

    test('Undo cancel only for a board cancel nothing saved since (data C2)',
        () {
      final at = DateTime.utc(2026, 12, 8, 7, 40);
      Map<String, dynamic> cancelOps(String prev) => {
            'reason': 'Moved.',
            'history': [
              _entry('cancel', 'requested', 'cancelled', at,
                  {'prevLineStatus': prev}),
            ],
          };
      final ok = _trip(
          status: ComponentStatus.cancelled,
          ops: cancelOps('confirmed'),
          updatedAt: at);
      expect(actions(ok, _now), {TripAction.undoCancel, TripAction.addNote});
      final saved = _trip(
          status: ComponentStatus.cancelled,
          ops: cancelOps('confirmed'),
          updatedAt: at.add(const Duration(minutes: 1)));
      expect(actions(saved, _now), {TripAction.addNote});
      final form = _trip(status: ComponentStatus.cancelled, updatedAt: at);
      expect(actions(form, _now), {TripAction.addNote});
    });
  });

  group('the stamp (3.3.4)', () {
    final names = {'omar.farooq@example.test': 'Omar Farooq'};
    String stamp(TripView t) =>
        tripStamp(t, now: _now, namesByEmail: names);
    final today = DateTime.utc(2026, 12, 8, 11, 15); // 14:15 Saudi
    final yesterday = DateTime.utc(2026, 12, 7, 15, 15); // 7 Dec, 18:15

    test('every verb, when the board made the current state', () {
      final cases = <(String, String, String, Map<String, dynamic>, String?), String>{
        ('assignDriver', 'requested', 'driverAssigned',
            {'driverName': 'Naveed Akhtar'}, null): 'Assigned',
        ('changeDriver', 'driverAssigned', 'driverAssigned',
            {'driverName': 'Naveed Akhtar'}, null): 'Driver changed',
        ('advance', 'driverAssigned', 'onTheWay', {}, 'onTheWay'):
            'Marked on the way',
        ('advance', 'onTheWay', 'pickedUp', {}, 'pickedUp'): 'Marked picked up',
        ('advance', 'pickedUp', 'dropped', {}, 'dropped'): 'Marked dropped',
        ('advance', 'dropped', 'completed', {}, 'completed'): 'Completed',
        ('back', 'pickedUp', 'onTheWay', {}, 'onTheWay'): 'Moved back',
        ('noShow', 'onTheWay', 'noShow', {}, 'noShow'): 'Marked no-show',
        ('undo', 'noShow', 'onTheWay', {}, 'onTheWay'): 'No-show undone',
      };
      for (final e in cases.entries) {
        final (action, from, to, extra, status) = e.key;
        final t = _trip(fields: _named, ops: {
          'status': ?status,
          'history': [_entry(action, from, to, today, extra)],
        });
        expect(stamp(t), '${e.value} by Sana K. · 14:15', reason: action);
      }
      final removed = _trip(ops: {
        'history': [
          _entry('unassignDriver', 'driverAssigned', 'requested', yesterday),
        ],
      });
      expect(stamp(removed), 'Driver removed by Sana K. · 7 Dec, 18:15');
      final cancelled = _trip(status: ComponentStatus.cancelled, ops: {
        'history': [_entry('cancel', 'requested', 'cancelled', today)],
      });
      expect(stamp(cancelled), 'Cancelled by Sana K. · 14:15');
      final undone = _trip(ops: {
        'history': [_entry('undoCancel', 'cancelled', 'requested', today)],
      });
      expect(stamp(undone), 'Cancel undone by Sana K. · 14:15');
    });

    test('a history stamp only when its to is the current step (data C1)', () {
      final t = _trip(
          fields: _named,
          status: ComponentStatus.cancelled,
          ops: {
            'history': [
              _entry('advance', 'driverAssigned', 'onTheWay', today),
            ],
          });
      expect(stamp(t), 'Cancelled on the booking');
    });

    test('a driver the booking changed after the board named one', () {
      final t = _trip(fields: {
        'driverName': 'Bilal Ahmed',
        'driverContact': '+92 300 0000001',
      }, ops: {
        'history': [
          _entry('assignDriver', 'requested', 'driverAssigned', today,
              {'driverName': 'Naveed Akhtar'}),
        ],
      });
      expect(stamp(t), 'Driver changed on the booking');
    });

    test('rescheduled since it was marked (C14)', () {
      final t = _trip(fields: _named, ops: {
        'status': 'noShow',
        'day': '2026-12-07',
        'history': [_entry('noShow', 'driverAssigned', 'noShow', yesterday)],
      });
      expect(stamp(t), 'Rescheduled since marked no-show on 7 Dec');
    });

    test('the two removed-name stamps (S10)', () {
      final history = [
        _entry('assignDriver', 'requested', 'driverAssigned', yesterday,
            {'driverName': 'Kamran Ali'}),
      ];
      // The name went and the phone stayed: still Driver assigned.
      expect(stamp(_trip(fields: _phoneOnly, ops: {'history': history})),
          'Driver name removed by a booking edit');
      // Name and phone went: back to Requested.
      final noDriver = _trip(ops: {
        'history': [
          ...history,
        ],
      });
      // The last entry's `to` (driverAssigned) is not the step (requested),
      // so the booking-made-it branch speaks.
      expect(stamp(noDriver), 'Driver removed by a booking edit');
    });

    test('each step the booking made, with no board history', () {
      expect(stamp(_trip(createdAt: DateTime.utc(2026, 12, 6, 11, 5))),
          'Booking made by Omar F. · 6 Dec, 14:05');
      expect(stamp(_trip()), '', reason: 'no creation time, no stamp');
      expect(stamp(_trip(fields: _named)), 'Driver set on the booking');
      expect(
          stamp(_trip(
              stage: BookingStage.cancelled,
              cancellation: BookingCancellation(
                  at: today, by: 'omar.farooq@example.test', reason: 'x'))),
          'Booking cancelled by Omar F. · 14:15');
      expect(stamp(_trip(status: ComponentStatus.cancelled)),
          'Cancelled on the booking');
      expect(stamp(_trip(status: ComponentStatus.declined)),
          'Declined by the supplier');
      expect(stamp(_trip(fields: _named, ops: {'status': 'onTheWay'})),
          'Changed on the booking');
    });
  });

  group('driver options (4.3.3)', () {
    TripView forTrip() =>
        tripsOn(sampleTransportDay(kTransportNow), _today)
            .firstWhere((t) => t.key == kUrgentTrip);

    test('saved active drivers first, then recent ones with a phone', () {
      final recent = _booking([
        _line(id: 'c1', day: '2026-12-01',
            fields: {'driverName': 'Rashid Mir', 'driverContact': '+92 300 0000011'}),
        _line(id: 'c2', day: '2026-12-02', fields: {'driverName': 'No Phone'}),
        _line(id: 'c3', day: '2026-12-03',
            fields: {'driverName': 'naveed akhtar', 'driverContact': '+92 300 0000012'}),
        _line(id: 'c4', day: '2026-12-04',
            fields: {'driverName': 'Someone Else', 'driverContact': '+92 333 0000000'}),
        _line(id: 'c5', day: '2026-12-05',
            fields: {'driverName': 'Rashid  MIR', 'driverContact': '+92 300 0000013'}),
        _line(id: 'c6', day: '2026-12-06',
            fields: {'driverName': 'Imran Yousaf', 'driverContact': '+92 301 0000000'}),
      ], number: 'MF-BKG-261201-123499');
      final options = driverOptions(
        saved: sampleSavedDrivers,
        bookings: [recent],
        dayTrips: const [],
        forTrip: forTrip(),
      );
      expect([for (final o in options) o.choice.name],
          ['Naveed Akhtar', 'Usman Tariq', 'Rashid  MIR']);
      expect([for (final o in options) o.choice.source],
          [DriverSource.saved, DriverSource.saved, DriverSource.recent]);
      expect(options.first.choice.savedId, 'd_m3x8k2');
      for (final o in options) {
        expect(hasDriverPhone(o.choice.phone), isTrue,
            reason: 'every option carries a phone (S9)');
      }
    });

    test('at most 8 recent drivers', () {
      final lines = [
        for (var i = 1; i <= 12; i++)
          _line(id: 'c$i', fields: {
            'driverName': 'Driver Number$i',
            'driverContact': '+92 300 00000${i.toString().padLeft(2, '0')}',
          }),
      ];
      final options = driverOptions(
        saved: const [],
        bookings: [_booking(lines)],
        dayTrips: const [],
        forTrip: forTrip(),
      );
      expect(options, hasLength(8));
    });

    test('the search filter', () {
      final options = driverOptions(
        saved: sampleSavedDrivers,
        bookings: const [],
        dayTrips: const [],
        forTrip: forTrip(),
        query: 'usm',
      );
      expect([for (final o in options) o.choice.name], ['Usman Tariq']);
      final byPhone = driverOptions(
        saved: sampleSavedDrivers,
        bookings: const [],
        dayTrips: const [],
        forTrip: forTrip(),
        query: '312',
      );
      expect([for (final o in byPhone) o.choice.name], ['Naveed Akhtar']);
    });

    test('L9: a phone search needs no letters and at least 3 digits', () {
      const saved = [
        SavedDriver(id: 'd1', name: 'Driver 3', phone: '+92 300 1110001'),
        SavedDriver(id: 'd2', name: 'Number3 Khan', phone: '+92 300 1110002'),
        SavedDriver(id: 'd3', name: 'H1 Transport', phone: '+92 300 1110003'),
        SavedDriver(id: 'd4', name: 'Bilal Ahmed', phone: '0300 1110004'),
      ];
      List<String> find(String q) => [
            for (final o in driverOptions(
              saved: saved,
              bookings: const [],
              dayTrips: const [],
              forTrip: forTrip(),
              query: q,
            ))
              o.choice.name,
          ];
      expect(find('Driver 3'), ['Driver 3']);
      expect(find('Number3'), ['Number3 Khan']);
      expect(find('H1'), ['H1 Transport']);
      expect(find('1110003'), ['H1 Transport']);
      expect(find('0300 111'), ['Bilal Ahmed']);
      expect(find('(0300)-111'), ['Bilal Ahmed']);
      expect(find('03'), isEmpty, reason: 'two digits are no phone search');
    });

    test('busy at 89 minutes, free at 91, counting every department (S23)', () {
      // The urgent trip is at 16:00 Saudi.
      TripView other(String time, String dept) {
        final b = _booking([
          _line(time: time, fields: {
            'driverName': 'Naveed Akhtar',
            'driverContact': '+92 312 0000000',
          }),
        ], number: 'MF-BKG-261208-12345$time', dept: dept);
        return tripViewOf(b, b.components.single);
      }

      final near = other('17:29', 'transport');
      final far = other('17:31', 'transport');
      DriverOption naveed(List<TripView> day) => driverOptions(
            saved: sampleSavedDrivers,
            bookings: const [],
            dayTrips: day,
            forTrip: forTrip(),
          ).first;
      expect(naveed([near]).busyAt, '17:29');
      expect(naveed([near]).tripsThatDay, hasLength(1));
      expect(naveed([far]).busyAt, isNull);
      expect(naveed([far]).tripsThatDay, hasLength(1));
      final cancelled = _booking([
        _line(time: '16:30', status: ComponentStatus.cancelled, fields: _named),
      ], number: 'MF-BKG-261208-123498');
      expect(
          naveed([tripViewOf(cancelled, cancelled.components.single)])
              .tripsThatDay,
          isEmpty,
          reason: 'a cancelled trip does not keep a driver busy');
    });
  });

  group('the server\'s no-driver alert, case for case', () {
    final fixture = jsonDecode(
            File('tool/rules/opstime.fixtures.json').readAsStringSync())
        as Map<String, dynamic>;
    for (final c
        in (fixture['needsDriver'] as List).cast<Map<String, dynamic>>()) {
      test(c['name'] as String, () {
        final bk = Map<String, dynamic>.from(c['booking'] as Map);
        final b = ConfirmedBooking.fromMap(bk['number'] as String, {
          ...bk,
          'components': [c['line']],
        });
        expect(tripNeedsDriverAlert(b, b.components.single), c['expected']);
      });
    }
  });
}
