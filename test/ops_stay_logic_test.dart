// Every Hotel check-ins rule that is not a widget (design 2.3, 2.4,
// 3.6, 3.7): the step, the flags and their 03:00 PKT turn, the four
// lists and their groups, order, counts, figures, the button on each
// stay, the presses a stay offers, its stamp, and parity with the
// server's morning alert.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/ops/invoice_link.dart';
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/stay_logic.dart';

import 'support/ops_sample_days.dart';

const _today = OpsDay(2026, 12, 8);
const _tomorrow = OpsDay(2026, 12, 9);

/// 14:10 Lahore on 8 Dec: past 03:00, so the alarm day is today.
final _now = DateTime.utc(2026, 12, 8, 9, 10);

var _serial = 0;

ConfirmedBooking _b(
  String guest, {
  required String inDay,
  String outDay = '',
  ComponentStatus status = ComponentStatus.confirmed,
  String ref = 'REF-1',
  String city = 'Makkah',
  String hotel = 'Anjum',
  Map<String, dynamic>? ops,
  BookingStage stage = BookingStage.confirmed,
  DateTime? updatedAt,
  Map<String, dynamic> fields = const {},
  int pax = 0,
}) {
  final inD = OpsDay.tryParse(inDay)!;
  final outD = OpsDay.tryParse(outDay);
  return ConfirmedBooking(
    number: 'MF-BKG-261208-1234${(_serial++).toString().padLeft(2, '0')}',
    stage: stage,
    customerName: guest,
    updatedAt: updatedAt ?? DateTime.utc(2026, 12, 7, 9),
    components: [
      BookingComponent(
        id: 'c1',
        kind: 'hotel',
        status: status,
        supplierName: 'Supplier $hotel',
        supplierRef: ref,
        startAt: inD.startUtc(5),
        endAt: outD?.startUtc(5),
        pax: pax,
        fields: {'hotelName': hotel, 'city': city, ...fields},
      ),
    ],
    ops: ops == null ? const {} : {'c1': ops},
  );
}

Map<String, dynamic> _marked(String status, String day, DateTime at,
        {Map<String, dynamic> more = const {}}) =>
    {
      'status': status,
      'day': day,
      'statusAt': at.toIso8601String(),
      'statusBy': 'sana.khalid@example.test',
      'statusByName': 'Sana Khalid',
      ...more,
      'history': [
        {
          'action': status == 'checkedIn' ? 'checkIn' : status,
          'from': 'confirmed',
          'to': status,
          'at': at.toIso8601String(),
          'by': 'sana.khalid@example.test',
          'byName': 'Sana Khalid',
        },
      ],
    };

/// Twenty invented stays around 8 Dec.
List<StayView> _stays() {
  _serial = 0;
  final at = DateTime.utc(2026, 12, 8, 8, 40);
  return allStays([
    _b('Aamir', inDay: '2026-12-08', outDay: '2026-12-10'),
    _b('Bushra', inDay: '2026-12-08', outDay: '2026-12-11',
        status: ComponentStatus.requested, ref: ''),
    _b('Chand', inDay: '2026-12-08', outDay: '2026-12-09',
        ops: _marked('checkedIn', '2026-12-08', at)),
    _b('Danish', inDay: '2026-12-08', outDay: '2026-12-12',
        ops: _marked('noShow', '2026-12-08', at)),
    _b('Erum', inDay: '2026-12-08', outDay: '2026-12-12',
        status: ComponentStatus.cancelled, ref: ''),
    _b('Fawad', inDay: '2026-12-07', outDay: '2026-12-10'),
    _b('Ghazala', inDay: '2026-12-05', outDay: '2026-12-09',
        status: ComponentStatus.draft),
    _b('Haris', inDay: '2026-12-05', outDay: '2026-12-10',
        ops: _marked('checkedIn', '2026-12-05', DateTime.utc(2026, 12, 5, 9))),
    _b('Iram', inDay: '2026-12-04', outDay: '2026-12-08',
        ops: _marked('checkedIn', '2026-12-04', DateTime.utc(2026, 12, 4, 9))),
    _b('Junaid', inDay: '2026-12-03', outDay: '2026-12-07', ref: '',
        ops: _marked('checkedIn', '2026-12-03', DateTime.utc(2026, 12, 3, 9))),
    _b('Kiran', inDay: '2026-12-01', outDay: '2026-12-05',
        ops: _marked('checkedIn', '2026-12-01', DateTime.utc(2026, 12, 1, 9))),
    _b('Laila', inDay: '2026-12-06', outDay: '2026-12-08',
        ops: _marked('checkedOut', '2026-12-06', DateTime.utc(2026, 12, 8, 6))),
    _b('Mansoor', inDay: '2026-12-05', outDay: '2026-12-08',
        ops: _marked('leftEarly', '2026-12-05', DateTime.utc(2026, 12, 7, 6),
            more: {'leftOn': '2026-12-07', 'reason': 'Family emergency.'})),
    _b('Nida', inDay: '2026-12-06', outDay: '2026-12-08'),
    _b('Omer', inDay: '2026-12-09', outDay: '2026-12-12'),
    _b('Parveen', inDay: '2026-12-09', outDay: '2026-12-10',
        status: ComponentStatus.waitlisted, ref: ''),
    _b('Qasim', inDay: '2026-12-10', outDay: '2026-12-12'),
    _b('Rubina', inDay: '2026-12-08'),
    _b('Saad', inDay: '2026-12-07', outDay: '2026-12-09',
        ops: _marked('checkedIn', '2026-12-05', DateTime.utc(2026, 12, 5, 9))),
    _b('Tania', inDay: '2026-12-07', outDay: '2026-12-09',
        status: ComponentStatus.declined),
  ]);
}

Map<String, List<String>> _groups(List<StayView> stays, StayTab tab, OpsDay day) =>
    {
      for (final g in stayGroups(stays, tab, day: day, todayPk: _today))
        g.title: [for (final s in g.stays) s.guest],
    };

StayView _guest(List<StayView> stays, String name) =>
    stays.firstWhere((s) => s.guest == name);

void main() {
  group('the step (2.3), first match wins', () {
    StayStep step(ConfirmedBooking b) =>
        deriveStayStep(b, b.components.single, LineOps.of(b, 'c1'));
    final at = DateTime.utc(2026, 12, 8, 8);
    test('booking cancelled, line cancelled, declined', () {
      expect(
          step(_b('x', inDay: '2026-12-08', stage: BookingStage.cancelled,
              ops: _marked('checkedIn', '2026-12-08', at))),
          StayStep.cancelled);
      expect(
          step(_b('x', inDay: '2026-12-08', status: ComponentStatus.cancelled,
              ops: _marked('checkedIn', '2026-12-08', at))),
          StayStep.cancelled);
      expect(step(_b('x', inDay: '2026-12-08', status: ComponentStatus.declined)),
          StayStep.declined);
    });
    test('a stored step on the check-in day beats the supplier status', () {
      for (final s in kStayOpsStatuses) {
        expect(step(_b('x', inDay: '2026-12-08', ops: _marked(s, '2026-12-08', at))).id,
            s);
      }
    });
    test('a stored step for another check-in day is ignored (C14)', () {
      final stays = _stays();
      final saad = _guest(stays, 'Saad');
      expect(saad.step, StayStep.confirmed);
      expect(saad.rescheduledFrom?.step, StayStep.checkedIn);
      expect(saad.rescheduledFrom?.day, const OpsDay(2026, 12, 5));
    });
    test('confirmed, else reserved', () {
      expect(step(_b('x', inDay: '2026-12-08')), StayStep.confirmed);
      for (final s in [
        ComponentStatus.draft,
        ComponentStatus.requested,
        ComponentStatus.waitlisted,
      ]) {
        expect(step(_b('x', inDay: '2026-12-08', status: s)), StayStep.reserved);
      }
    });
    test('a trip word means nothing on a stay', () {
      expect(step(_b('x', inDay: '2026-12-08', ops: {'status': 'onTheWay'})),
          StayStep.confirmed);
    });
  });

  group('what a stay view carries', () {
    test('only lines with a check-in day are stays', () {
      final b = ConfirmedBooking(number: 'MF-BKG-261208-123499', components: [
        const BookingComponent(id: 'c1', kind: 'hotel'),
        BookingComponent(
            id: 'c2', kind: 'hotel', startAt: DateTime.utc(2026, 12, 7, 19)),
        BookingComponent(
            id: 'c3', kind: 'transport', startAt: DateTime.utc(2026, 12, 7, 19)),
      ]);
      expect([for (final s in allStays([b])) s.line.id], ['c2']);
      expect(undatedStayCount([b]), 1);
      expect(
          undatedStayCount([
            ConfirmedBooking(
                number: 'x',
                stage: BookingStage.cancelled,
                components: b.components),
          ]),
          0);
    });
    test('room, guests, nights, hotel and pills', () {
      _serial = 0;
      final s = allStays([
        _b('Imtiaz Rana', inDay: '2026-12-07', outDay: '2026-12-12',
            hotel: 'Dar Al Noor',
            fields: {'roomType': 'Triple', 'rooms': 1, 'adults': '3',
              'mealPlan': 'Breakfast'}),
      ]).single;
      expect(s.room, 'Triple × 1');
      expect(s.guests, 3);
      expect(s.nights, 5);
      expect(s.hotel, 'Dar Al Noor');
      expect(s.mealPlan, 'Breakfast');
      expect(s.key, 'MF-BKG-261208-123400#c1');
      String room(Map<String, dynamic> f) =>
          allStays([_b('x', inDay: '2026-12-08', fields: f)]).single.room;
      expect(room({'rooms': 2}), 'Room × 2');
      expect(room({'roomType': 'Triple'}), 'Triple');
      expect(room(const {}), '');
      final noHotel = allStays([
        _b('x', inDay: '2026-12-08', fields: {'hotelName': ''}),
      ]).single;
      expect(noHotel.hotel, 'Supplier Anjum', reason: 'as the voucher');
      final byPax = allStays([_b('x', inDay: '2026-12-08', pax: 4)]).single;
      expect(byPax.guests, 4);
      expect(allStays([_b('x', inDay: '2026-12-08')]).single.guests, isNull);
    });
    test('the supplier pill only for Draft and Waitlisted (S22)', () {
      String pill(ComponentStatus s) =>
          allStays([_b('x', inDay: '2026-12-08', status: s)]).single.supplierPill;
      expect(pill(ComponentStatus.draft), 'SUPPLIER: DRAFT');
      expect(pill(ComponentStatus.waitlisted), 'SUPPLIER: WAITLISTED');
      expect(pill(ComponentStatus.requested), '');
      expect(pill(ComponentStatus.confirmed), '');
    });
  });

  group('flags (3.6.3)', () {
    test('both texts, yesterday and older', () {
      final stays = _stays();
      StayFlags f(String n) =>
          stayFlags(_guest(stays, n), todayPk: _today, alarmDay: _today);
      expect(f('Fawad').flagText, 'Not marked: was due yesterday');
      expect(f('Ghazala').flagText, 'Not marked: was due on Sat 5 Dec');
      expect(f('Junaid').flagText, 'Not marked: was due to leave yesterday');
      expect(f('Kiran').flagText, 'Not marked: was due to leave on Sat 5 Dec');
      expect(f('Aamir').flagText, isNull);
      expect(f('Bushra').noConfirmation, isTrue);
      expect(f('Bushra').flagged, isTrue);
      expect(f('Bushra').flagIsAmber, isFalse);
      expect(f('Erum').noConfirmation, isFalse, reason: 'cancelled');
      expect(f('Junaid').notMarkedDeparture, isTrue);
      expect(f('Fawad').notMarkedArrival, isTrue);
      expect(f('Fawad').overdue, isTrue);
    });

    test('grey and white at 02:59 PKT, amber and dark at 03:00 (data C9)', () {
      // A stay due on 8 Dec, seen just after midnight on 9 Dec in Lahore.
      _serial = 0;
      final b = _b('Late Guest', inDay: '2026-12-08', outDay: '2026-12-10');
      final s = allStays([b]).single;
      final before = DateTime.utc(2026, 12, 8, 21, 59); // 02:59 PKT, 9 Dec
      final after = DateTime.utc(2026, 12, 8, 22); // 03:00 PKT, 9 Dec
      for (final (now, amber) in [(before, false), (after, true)]) {
        final todayPk = pakistanToday(now);
        expect(todayPk, _tomorrow);
        final flags =
            stayFlags(s, todayPk: todayPk, alarmDay: alarmDay(now));
        expect(flags.flagText, 'Not marked: was due yesterday');
        expect(flags.flagIsAmber, amber);
        expect(flags.flagged, amber);
        final button = stayButton(s, StayTab.arrivals,
            canEdit: true, todayPk: todayPk, alarmDay: alarmDay(now));
        expect(button!.text, 'Mark checked in');
        expect(button.dark, amber);
        // List membership does not change at 03:00.
        final groups = stayGroups([s], StayTab.arrivals,
            day: todayPk, todayPk: todayPk);
        expect(groups.single.title, 'Not marked from an earlier day');
      }
    });
  });

  group('lists and groups (3.6.4)', () {
    final stays = _stays();
    test('Arrivals today', () {
      expect(_groups(stays, StayTab.arrivals, _today), {
        'Not marked from an earlier day': ['Ghazala', 'Nida', 'Fawad', 'Saad'],
        'Arriving today': ['Bushra', 'Aamir', 'Rubina', 'Chand'],
        'No-show or cancelled': ['Danish', 'Erum'],
      });
    });
    test('In house today', () {
      expect(_groups(stays, StayTab.inHouse, _today), {
        'Not marked: should have left': ['Junaid', 'Kiran'],
        'Leaving today': ['Iram'],
        'Staying on': ['Chand', 'Haris'],
      });
    });
    test('Departures today', () {
      expect(_groups(stays, StayTab.departures, _today), {
        'Not marked from an earlier day': ['Kiran', 'Junaid'],
        'Leaving today': ['Nida', 'Iram'],
        'Checked out': ['Laila'],
        'Checked out — returned': ['Mansoor'],
      });
    });
    test('All today', () {
      expect(_groups(stays, StayTab.all, _today), {
        'Not marked from an earlier day': [
          'Ghazala', 'Kiran', 'Nida', 'Fawad', 'Junaid', 'Saad',
        ],
        'Arriving': ['Bushra', 'Aamir', 'Rubina', 'Chand'],
        'In house': ['Haris'],
        'Leaving': ['Iram', 'Laila'],
        'Checked out — returned': ['Mansoor'],
        'Closed': ['Danish', 'Erum', 'Tania'],
      });
    });
    test('a returned stay never disappears from the board (owner, 22 Dec)',
        () {
      // Mansoor checked in, left early on 7 Dec and went back: on
      // 8 Dec his card is still in Departures and in All, tagged.
      final dep = _groups(stays, StayTab.departures, _today);
      expect(dep['Checked out — returned'], ['Mansoor']);
      final all = _groups(stays, StayTab.all, _today);
      expect(all['Checked out — returned'], ['Mansoor']);
      expect(_guest(stays, 'Mansoor').step, StayStep.leftEarly);
      // Laila checked out today: still there, in Checked out.
      expect(dep['Checked out'], ['Laila']);
    });
    test('another day: tomorrow', () {
      expect(_groups(stays, StayTab.arrivals, _tomorrow), {
        'Arriving tomorrow': ['Parveen', 'Omer'],
      });
      expect(_groups(stays, StayTab.inHouse, _tomorrow), {
        'Leaving tomorrow': ['Chand', 'Ghazala', 'Saad'],
        'Staying on': ['Aamir', 'Bushra', 'Fawad', 'Haris'],
      });
      expect(_groups(stays, StayTab.departures, _tomorrow), {
        'Leaving tomorrow': ['Ghazala', 'Saad', 'Chand'],
      });
      expect(_groups(stays, StayTab.all, _tomorrow), {
        'Arriving': ['Parveen', 'Omer'],
        'In house': ['Aamir', 'Bushra', 'Fawad', 'Haris'],
        'Leaving': ['Chand', 'Ghazala', 'Saad'],
        'Closed': ['Danish', 'Erum', 'Tania'],
      });
    });
    test('another day: a past one, and a left-early stay already gone', () {
      const d = OpsDay(2026, 12, 7);
      expect(_groups(stays, StayTab.arrivals, d)['Arriving yesterday'],
          ['Fawad', 'Saad']);
      final inHouse = _groups(stays, StayTab.inHouse, d);
      expect(inHouse['Leaving yesterday'], ['Junaid']);
      expect(inHouse['Staying on'],
          ['Ghazala', 'Haris', 'Iram', 'Laila', 'Mansoor', 'Nida']);
      final later = _groups(stays, StayTab.inHouse, const OpsDay(2026, 12, 8));
      expect(later.values.expand((x) => x), isNot(contains('Mansoor')),
          reason: 'left on 7 Dec');
      expect(
          _groups(stays, StayTab.arrivals, const OpsDay(2026, 12, 10)),
          {'Arriving on 10 Dec': ['Qasim']});
    });
    test('tab counts', () {
      expect(stayTabCounts(stays, day: _today, todayPk: _today), {
        StayTab.arrivals: 10,
        StayTab.inHouse: 5,
        // Mansoor returned yesterday: he stands under his own heading
        // with its own number, and is no work of today.
        StayTab.departures: 5,
        StayTab.all: 16,
      });
    });
    test('order ignores case and goes city, hotel, guest', () {
      _serial = 0;
      final xs = allStays([
        _b('zara', inDay: '2026-12-08', city: 'madinah', hotel: 'a'),
        _b('Yasir', inDay: '2026-12-08', city: 'Makkah', hotel: 'B'),
        _b('Ali', inDay: '2026-12-08', city: 'Makkah', hotel: 'b'),
        _b('Bilal', inDay: '2026-12-08', city: 'Makkah', hotel: 'a'),
      ]);
      expect(_groups(xs, StayTab.arrivals, _today)['Arriving today'],
          ['zara', 'Bilal', 'Ali', 'Yasir']);
    });
    test('arrived stays go last, by the time they were marked', () {
      _serial = 0;
      final xs = allStays([
        _b('Late', inDay: '2026-12-08',
            ops: _marked('checkedIn', '2026-12-08', DateTime.utc(2026, 12, 8, 9))),
        _b('Early', inDay: '2026-12-08',
            ops: _marked('checkedIn', '2026-12-08', DateTime.utc(2026, 12, 8, 5))),
        _b('Waiting', inDay: '2026-12-08'),
      ]);
      expect(_groups(xs, StayTab.arrivals, _today)['Arriving today'],
          ['Waiting', 'Early', 'Late']);
    });
  });

  group('figures (3.7)', () {
    final stays = _stays();
    test('today', () {
      final f = stayFigures(stays, day: _today, todayPk: _today);
      expect([for (final x in f) x.label],
          ['Arriving today', 'In house', 'Leaving today', 'No confirmation number']);
      expect([for (final x in f) x.value], ['5', '5', '4', '2']);
      expect([for (final x in f) x.caption], [
        '3 still to arrive, 1 checked in, 1 no-show',
        '1 of them leave today',
        '2 still to leave, 2 checked out',
        '1 arriving, 1 leaving',
      ]);
      expect([for (final x in f) x.warn], [false, false, false, true]);
    });
    test('tomorrow', () {
      final f = stayFigures(stays, day: _tomorrow, todayPk: _today);
      expect([for (final x in f) x.label], [
        'Arriving tomorrow',
        'In house',
        'Leaving tomorrow',
        'No confirmation number',
      ]);
      expect([for (final x in f) x.value], ['2', '7', '3', '2']);
      // The Leaving caption is `<y> still to leave, <x> checked out` with
      // both parts, a part of 0 included (3.7, L3).
      expect([for (final x in f) x.caption], [
        '2 still to arrive',
        '3 of them leave tomorrow',
        '3 still to leave, 0 checked out',
        '1 arriving, 1 in house',
      ]);
    });
    test('nothing', () {
      final f = stayFigures(const [], day: _today, todayPk: _today);
      expect([for (final x in f) x.value], ['0', '0', '0', '0']);
      // Nobody leaves: the Leaving figure has no caption (L3).
      expect([for (final x in f) x.caption], [
        'none',
        'none leave today',
        '',
        'all stays have one',
      ]);
      expect(f.last.warn, isFalse);
    });
    test('the Leaving caption: both parts, and none when both are 0 (L3)',
        () {
      _serial = 0;
      final at = DateTime.utc(2026, 12, 8, 6);
      String leaving(List<ConfirmedBooking> bookings) {
        final f = stayFigures(allStays(bookings), day: _today, todayPk: _today);
        expect(f[2].label, 'Leaving today');
        return '${f[2].value} | ${f[2].caption}';
      }

      // 0 still to leave, 0 checked out: nobody leaves today. A stay
      // cancelled and a no-show that would have left today count for
      // neither part, and the other figures keep their captions.
      final quiet = [
        _b('Aamir', inDay: '2026-12-08', outDay: '2026-12-10'),
        _b('Erum', inDay: '2026-12-06', outDay: '2026-12-08',
            status: ComponentStatus.cancelled),
        _b('Danish', inDay: '2026-12-06', outDay: '2026-12-08',
            ops: _marked('noShow', '2026-12-06', at)),
      ];
      expect(leaving(quiet), '0 | ');
      expect(
          stayFigures(allStays(quiet), day: _today, todayPk: _today)
              .first
              .caption,
          '1 still to arrive');

      // 0 still to leave, 3 checked out: Left early counts as checked out.
      expect(
          leaving([
            _b('Laila', inDay: '2026-12-06', outDay: '2026-12-08',
                ops: _marked('checkedOut', '2026-12-06', at)),
            _b('Hina', inDay: '2026-12-07', outDay: '2026-12-08',
                ops: _marked('checkedOut', '2026-12-07', at)),
            _b('Mansoor', inDay: '2026-12-05', outDay: '2026-12-08',
                ops: _marked('leftEarly', '2026-12-05',
                    DateTime.utc(2026, 12, 7, 6),
                    more: {'leftOn': '2026-12-07', 'reason': 'Family emergency.'})),
          ]),
          '3 | 0 still to leave, 3 checked out');

      // 3 still to leave, 0 checked out: checked in, or not marked yet.
      expect(
          leaving([
            _b('Haris', inDay: '2026-12-05', outDay: '2026-12-08',
                ops: _marked('checkedIn', '2026-12-05',
                    DateTime.utc(2026, 12, 5, 9))),
            _b('Nida', inDay: '2026-12-06', outDay: '2026-12-08'),
            _b('Bushra', inDay: '2026-12-06', outDay: '2026-12-08',
                status: ComponentStatus.requested),
          ]),
          '3 | 3 still to leave, 0 checked out');
    });
    test('the sample day', () {
      final f = stayFigures(allStays(sampleHotelDay(kHotelNow)),
          day: _today, todayPk: _today);
      expect(f.first.value, '8');
      expect(f.first.caption, '6 still to arrive, 2 checked in');
      expect(f.last.value, '1');
      expect(f.last.caption, '1 arriving');
    });
  });

  group('the button on each stay (3.6.5)', () {
    final stays = _stays();
    StayButton? button(String n, StayTab tab,
            {bool canEdit = true, OpsDay todayPk = _today}) =>
        stayButton(_guest(stays, n), tab,
            canEdit: canEdit, todayPk: todayPk, alarmDay: todayPk);
    test('Mark checked in: dark when overdue, white otherwise', () {
      expect(button('Fawad', StayTab.arrivals)!.text, 'Mark checked in');
      expect(button('Fawad', StayTab.arrivals)!.dark, isTrue);
      expect(button('Fawad', StayTab.arrivals)!.action, StayAction.checkIn);
      expect(button('Aamir', StayTab.arrivals)!.dark, isFalse);
      expect(button('Bushra', StayTab.arrivals)!.dark, isFalse,
          reason: 'no confirmation number alone stays white');
      expect(button('Aamir', StayTab.all)!.text, 'Mark checked in');
    });
    test('Mark checked out: dark when overdue', () {
      expect(button('Chand', StayTab.inHouse)!.text, 'Mark checked out');
      expect(button('Chand', StayTab.inHouse)!.dark, isFalse);
      expect(button('Junaid', StayTab.inHouse)!.dark, isTrue);
      expect(button('Junaid', StayTab.departures)!.dark, isTrue);
      expect(button('Haris', StayTab.all)!.action, StayAction.checkOut);
    });
    test('none where it cannot apply', () {
      expect(button('Chand', StayTab.arrivals), isNull,
          reason: 'already arrived');
      expect(button('Nida', StayTab.departures), isNull,
          reason: 'never checked in: closed from its dialog (S13)');
      expect(button('Nida', StayTab.arrivals)!.text, 'Mark checked in');
      expect(button('Aamir', StayTab.inHouse), isNull);
      expect(button('Omer', StayTab.arrivals), isNull,
          reason: 'a future check-in day');
      for (final n in ['Danish', 'Erum', 'Laila', 'Mansoor', 'Tania']) {
        expect(button(n, StayTab.all), isNull, reason: n);
      }
      expect(button('Fawad', StayTab.arrivals, canEdit: false), isNull);
    });
  });

  group('presses (2.4)', () {
    final stays = _stays();
    Set<StayAction> actions(String n, {bool canEdit = true}) =>
        stayActions(_guest(stays, n), canEdit: canEdit, todayPk: _today);
    test('per step, with the day gates', () {
      expect(actions('Aamir'), {
        StayAction.checkIn,
        StayAction.noShow,
        StayAction.cancel,
        StayAction.addNote,
      });
      expect(actions('Omer'), {StayAction.cancel, StayAction.addNote},
          reason: 'check-in and no-show only from the check-in day');
      expect(actions('Chand'), {
        StayAction.checkOut,
        StayAction.leftEarly,
        StayAction.undoCheckIn,
        StayAction.addNote,
      });
      expect(actions('Laila'), {StayAction.undoCheckOut, StayAction.addNote});
      expect(actions('Mansoor'), {StayAction.undoLeftEarly, StayAction.addNote});
      expect(actions('Danish'), {StayAction.undoNoShow, StayAction.addNote});
      expect(actions('Erum'), {StayAction.addNote},
          reason: 'cancelled on the booking: no undo');
      expect(actions('Tania'), {StayAction.addNote});
      expect(actions('Aamir', canEdit: false), isEmpty);
    });
    test('Left early is not offered when no leaving day fits', () {
      _serial = 0;
      final s = allStays([
        _b('Same Day', inDay: '2026-12-08', outDay: '2026-12-08',
            ops: _marked('checkedIn', '2026-12-08', DateTime.utc(2026, 12, 8, 6))),
      ]).single;
      expect(stayActions(s, canEdit: true, todayPk: _today),
          isNot(contains(StayAction.leftEarly)));
      expect(leftEarlyLastDay(_guest(stays, 'Chand'), _today), _today);
      expect(leftEarlyLastDay(_guest(stays, 'Haris'), _today), _today);
      expect(leftEarlyLastDay(_guest(stays, 'Haris'), const OpsDay(2026, 12, 20)),
          const OpsDay(2026, 12, 9));
    });
    test('Undo cancel only for a board cancel nothing saved since', () {
      final at = DateTime.utc(2026, 12, 8, 6, 30);
      Map<String, dynamic> cancel() => {
            'reason': 'Customer changed hotel.',
            'history': [
              {'action': 'cancel', 'from': 'confirmed', 'to': 'cancelled',
                'at': at.toIso8601String(), 'prevLineStatus': 'confirmed'},
            ],
          };
      _serial = 0;
      final ok = allStays([
        _b('x', inDay: '2026-12-08', status: ComponentStatus.cancelled,
            ops: cancel(), updatedAt: at),
      ]).single;
      expect(stayActions(ok, canEdit: true, todayPk: _today),
          {StayAction.undoCancel, StayAction.addNote});
      final saved = allStays([
        _b('x', inDay: '2026-12-08', status: ComponentStatus.cancelled,
            ops: cancel(), updatedAt: at.add(const Duration(seconds: 1))),
      ]).single;
      expect(stayActions(saved, canEdit: true, todayPk: _today),
          {StayAction.addNote});
      expect(ok.reasonTitle, 'Cancelled');
      expect(ok.reasonText, 'Customer changed hotel.');
    });
    test('a cancelled booking offers only a note', () {
      _serial = 0;
      final s = allStays([
        _b('x', inDay: '2026-12-08', stage: BookingStage.cancelled),
      ]).single;
      expect(stayActions(s, canEdit: true, todayPk: _today),
          {StayAction.addNote});
      expect(s.bookingPill, 'BOOKING CANCELLED');
      expect(
          stayButton(s, StayTab.all,
              canEdit: true, todayPk: _today, alarmDay: _today),
          isNull);
    });
  });

  group('the stamp (4.3.4)', () {
    final stays = _stays();
    test('by whom and when, when the board made the current state', () {
      expect(stayStamp(_guest(stays, 'Chand'), now: _now), 'by Sana K. · 13:40');
      expect(stayStamp(_guest(stays, 'Haris'), now: _now),
          'by Sana K. · 5 Dec, 14:00');
    });
    test('rescheduled since it was marked (C14)', () {
      expect(stayStamp(_guest(stays, 'Saad'), now: _now),
          'Rescheduled since marked checked in on 5 Dec');
    });
    test('changed on the booking, or nothing (data C1)', () {
      _serial = 0;
      final s = allStays([
        _b('x', inDay: '2026-12-08', status: ComponentStatus.cancelled,
            ops: _marked('checkedIn', '2026-12-08', DateTime.utc(2026, 12, 8, 6))),
      ]).single;
      expect(stayStamp(s, now: _now), 'Changed on the booking');
      expect(stayStamp(_guest(stays, 'Aamir'), now: _now), '');
    });
  });

  group('who is staying (D17)', () {
    StayView one(ConfirmedBooking b) => allStays([b]).single;
    StayView agents({String names = 'Adeel Sample\nSana Sample'}) =>
        one(invoiceBooking('MF-BKG-270101-100011',
            checkIn: '2027-01-10', checkOut: '2027-01-15', names: names));
    StayView direct({String customer = 'Adeel Sample',
            String names = 'Adeel Sample\nSana Sample'}) =>
        one(invoiceBooking('MF-BKG-270101-100011',
            customer: customer,
            agent: false,
            names: names,
            checkIn: '2027-01-10',
            checkOut: '2027-01-15'));

    test('an agent\'s stay: the guest first, the agent under him', () {
      final s = agents();
      expect(s.guest, 'Adeel Sample');
      expect(s.guestNames, ['Adeel Sample', 'Sana Sample']);
      expect(s.isAgent, isTrue);
      expect(s.partyName, 'Sample Agency');
      expect(s.partyLine, 'Agent: Sample Agency');
    });

    test('no names yet: the agency stands for the guest, and still says it '
        'is an agent', () {
      final s = agents(names: '');
      expect(s.guest, 'Sample Agency');
      expect(s.guestNames, isEmpty);
      expect(s.partyLine, 'Agent: Sample Agency');
    });

    test('a customer is named only when he is not the guest shown', () {
      expect(direct().partyLine, '');
      expect(direct(customer: 'ADEEL  SAMPLE').partyLine, '');
      final other = direct(customer: 'Omar Sample');
      expect(other.guest, 'Adeel Sample');
      expect(other.isAgent, isFalse);
      expect(other.partyLine, 'Customer: Omar Sample');
      final none = direct(names: '');
      expect(none.guest, 'Adeel Sample');
      expect(none.partyLine, '');
    });

    test('names typed on the travellers list serve when the stay has none',
        () {
      final b = ConfirmedBooking.fromMap('B1', {
        'number': 'B1',
        'customerName': 'Sample Agency',
        'partyType': 'b2b',
        'pilgrims': [
          {'name': 'Bilal Sample', 'passportNumber': 'ZZ0000001'},
          {'name': 'Hina Sample ZZ0000002'},
        ],
        'components': [
          {
            'id': 'c1',
            'kind': 'hotel',
            'status': 'confirmed',
            'startAt': '2027-01-09T19:00:00.000Z',
          },
        ],
      });
      expect(one(b).guestNames, ['Bilal Sample', 'Hina Sample']);
      expect(one(b).guest, 'Bilal Sample');
    });

    test('a passport number typed beside a name is never on the board', () {
      final s = agents(names: 'Adeel Sample · Passport ZZ0000001 · Male\n'
          'Sana Sample, ZZ0000002');
      expect(s.guestNames, ['Adeel Sample', 'Sana Sample']);
    });

    test('who sleeps there, in words', () {
      for (final (adults, children, infants, pax, words) in [
        ('4', '1', '0', 0, '4 adults, 1 child'),
        ('1', '2', '1', 0, '1 adult, 2 children, 1 infant'),
        ('3', '', '', 9, '3 adults'),
        ('', '', '', 5, '5 guests'),
        ('0', '0', '0', 1, '1 guest'),
        ('', '', '', 0, ''),
      ]) {
        final s = one(invoiceBooking('MF-BKG-270101-100011',
            checkIn: '2027-01-10',
            adults: adults,
            children: children,
            infants: infants,
            pax: pax));
        expect(s.occupancy, words);
      }
    });

    test('the invoice: the one the stay came from, else the booking\'s', () {
      expect(agents().invoice, 'MF-INV-270101-100011');
      final s = one(_b('Adeel Sample', inDay: '2026-12-08')
          .copyWith(invoiceNumber: 'MF-INV-261201-100022'));
      expect(s.invoice, 'MF-INV-261201-100022');
      expect(s.link, isNull);
      expect(one(_b('Adeel Sample', inDay: '2026-12-08')).invoice, '');
    });

    test('the country', () {
      expect(
          one(invoiceBooking('MF-BKG-270101-100011',
                  checkIn: '2027-01-10', country: 'Saudi Arabia'))
              .country,
          'Saudi Arabia');
    });
  });

  group('a stay and its invoice (D17)', () {
    StayView stay({
      Map<String, dynamic> kept = const {},
      ComponentStatus status = ComponentStatus.draft,
      String id = 'inv1',
      String checkOut = '2027-01-15',
      String rooms = '2',
      Map<String, dynamic>? ops,
      BookingStage stage = BookingStage.confirmed,
      String names = 'Adeel Sample\nSana Sample',
    }) =>
        allStays([
          invoiceBooking('MF-BKG-270101-100011',
              id: id,
              checkIn: '2027-01-10',
              checkOut: checkOut,
              rooms: rooms,
              status: status,
              stage: stage,
              names: names,
              kept: kept,
              ops: ops),
        ]).single;

    test('nothing kept, nothing said', () {
      expect(stay().mismatch, '');
      expect(stay().link!.invoice, 'MF-INV-270101-100011');
      expect(stay().link!.doc, 'doc-MF-INV-270101-100011');
      expect(allStays([_b('x', inDay: '2026-12-08')]).single.mismatch, '');
    });

    test('odd shapes in what the server keeps read as nothing', () {
      for (final odd in ['text', 7, const ['x'], null]) {
        final b = ConfirmedBooking.fromMap('B1', {
          'number': 'B1',
          'components': [
            {'id': 'c1', 'kind': 'hotel', 'startAt': '2027-01-09T19:00:00Z'},
          ],
          'invoiceStays': {'c1': odd},
        });
        expect(InvoiceLink.of(b, 'c1'), isNull);
        expect(allStays([b]).single.mismatch, '');
      }
      final b = ConfirmedBooking.fromMap('B1', {
        'invoiceStays': {
          'c1': {'invoice': 7, 'says': 'x', 'gone': null},
        },
      });
      expect(InvoiceLink.of(b, 'c1')!.says, isEmpty);
      expect(InvoiceLink.of(b, 'c1')!.gone, '');
    });

    test('the line is gone: which way it went', () {
      for (final (gone, words) in [
        ('removed', 'Taken off invoice MF-INV-270101-100011'),
        ('cancelled', 'Invoice MF-INV-270101-100011 was cancelled'),
        ('deleted', 'Invoice MF-INV-270101-100011 was deleted'),
        ('moved', 'This sale is on another booking'),
      ]) {
        final s = stay(kept: {'gone': gone, 'kept': 'desk'});
        expect(s.mismatch, words);
        expect(s.link!.kept, 'desk');
      }
    });

    test('the invoice says something else, in the order a guest checks it',
        () {
      expect(
          stay(kept: {
            'says': {'rooms': '3', 'checkOut': '2027-01-17'},
          }).mismatch,
          'Invoice MF-INV-270101-100011 now says: check-out 17 Jan 2027'
          ' · rooms 3');
      expect(
          stay(kept: {
            'says': {'hotelName': 'Sample Garden', 'hcn': 'HCN-9'},
          }).mismatch,
          'Invoice MF-INV-270101-100011 now says: hotel Sample Garden'
          ' · confirmation no. HCN-9');
    });

    test('it goes when the desk types what the invoice says', () {
      const says = {
        'says': {'checkOut': '2027-01-17'},
      };
      expect(stay(kept: says).mismatch, isNotEmpty);
      expect(stay(kept: says, checkOut: '2027-01-17').mismatch, '');
      // One of two typed: the other is still said.
      expect(
          stay(kept: const {
            'says': {'checkOut': '2027-01-17', 'rooms': '3'},
          }, checkOut: '2027-01-17').mismatch,
          'Invoice MF-INV-270101-100011 now says: rooms 3');
      expect(
          stay(kept: const {
            'says': {'travellers': 'ADEEL SAMPLE\nSana Sample'},
          }, names: 'Adeel Sample, ZZ0000001\nSana Sample').mismatch,
          '');
    });

    test('many names are not poured into a flag', () {
      final names = [for (var i = 1; i <= 40; i++) 'Guest $i'].join('\n');
      expect(
          stay(kept: {
            'says': {'travellers': names},
          }).mismatch,
          'Invoice MF-INV-270101-100011 now says: guest names Guest 1 +39 '
          'more');
    });

    test('a cancelled or declined stay is flagged for nothing', () {
      for (final status in [
        ComponentStatus.cancelled,
        ComponentStatus.declined,
      ]) {
        expect(stay(kept: {'gone': 'removed'}, status: status).mismatch, '');
      }
      expect(
          stay(kept: {'gone': 'removed'}, stage: BookingStage.cancelled)
              .mismatch,
          '');
    });

    test('a guest in house stays in house, and is flagged', () {
      final s = stay(
          kept: {'gone': 'removed', 'kept': 'desk'},
          ops: checkedInOps('2027-01-10', kInvoiceNow));
      expect(s.step, StayStep.checkedIn);
      expect(s.mismatch, 'Taken off invoice MF-INV-270101-100011');
      const today = OpsDay(2027, 1, 10);
      expect(inHouseOn([s], day: today, todayPk: today), [s]);
    });

    test('cancelled by the sync: the reason stands beside Cancelled', () {
      for (final (kept, why) in [
        (
          {'gone': 'removed', 'by': 'sync'},
          'Taken off invoice MF-INV-270101-100011'
        ),
        (
          {'gone': 'cancelled', 'by': 'sync'},
          'Invoice MF-INV-270101-100011 was cancelled'
        ),
        (
          {'gone': 'moved', 'by': 'sync'},
          'This sale is on another booking'
        ),
        (
          {'gone': 'removed', 'by': 'sync', 'twin': 'inv2'},
          'A second record of the same stay'
        ),
      ]) {
        final s = stay(kept: kept, status: ComponentStatus.cancelled);
        expect(s.reasonTitle, 'Cancelled');
        expect(s.reasonText, why);
      }
    });

    test('a cancel by the desk keeps the desk\'s own reason', () {
      final s = stay(
        kept: {'gone': 'removed', 'by': 'sync'},
        status: ComponentStatus.cancelled,
        ops: {
          'day': '2027-01-10',
          'reason': 'Guest asked.',
          'history': [
            {
              'action': 'cancel',
              'from': 'reserved',
              'to': 'cancelled',
              'at': '2027-01-09T09:00:00.000Z',
              'by': 'sana.khalid@example.test',
              'byName': 'Sana Khalid',
              'reason': 'Guest asked.',
            },
          ],
        },
      );
      expect(s.reasonText, 'Guest asked.');
      // Not the sync's: no reason of the invoice is made up.
      expect(
          stay(status: ComponentStatus.cancelled, kept: {'gone': 'removed'})
              .reasonText,
          '');
      // The booking's own cancel wins over both.
      expect(
          stay(
                  kept: {'gone': 'removed', 'by': 'sync'},
                  status: ComponentStatus.cancelled,
                  stage: BookingStage.cancelled)
              .reasonTitle,
          'Booking cancelled');
    });

    test('SUPPLIER: DRAFT is not said of a stay an invoice made', () {
      expect(stay().supplierPill, '');
      expect(stay(id: 'trvH2').supplierPill, '');
      expect(stay(id: 'c1').supplierPill, 'SUPPLIER: DRAFT');
      expect(stay(status: ComponentStatus.waitlisted).supplierPill,
          'SUPPLIER: WAITLISTED');
    });
  });

  group('one stay, one row (D17)', () {
    /// An older booking with two records of one stay: the invoice's own
    /// line and the travel box row the desk worked on.
    ConfirmedBooking older({
      String lineDay = '',
      String rowDay = '2027-01-10',
      String rowStatus = 'confirmed',
      Map<String, dynamic>? lineOps,
      String twin = 'trvH1',
    }) =>
        ConfirmedBooking.fromMap('MF-BKG-270101-100011', {
          'number': 'MF-BKG-270101-100011',
          'customerName': 'Adeel Sample',
          'components': [
            for (final (id, day, status) in [
              ('inv1', lineDay, 'draft'),
              ('trvH1', rowDay, rowStatus),
            ])
              {
                'id': id,
                'kind': 'hotel',
                'status': status,
                if (day.isNotEmpty)
                  'startAt': OpsDay.tryParse(day)!.startUtc(5).toIso8601String(),
                'fields': {'hotelName': 'Sample Towers'},
              },
          ],
          'invoiceStays': {
            'inv1': {
              'invoice': 'MF-INV-270101-100011',
              if (twin.isNotEmpty) 'twin': twin,
            },
            'trvH1': {'invoice': 'MF-INV-270101-100011'},
          },
          'ops': ?(lineOps == null ? null : {'inv1': lineOps}),
        });
    List<String> ids(ConfirmedBooking b) =>
        [for (final s in allStays([b])) s.line.id];

    test('a second record without a date is no undated stay', () {
      expect(undatedStayCount([older()]), 0);
      expect(ids(older()), ['trvH1']);
      expect(undatedStayCount([older(twin: '')]), 1);
    });

    test('a second record of the same day shows once', () {
      expect(ids(older(lineDay: '2027-01-10')), ['trvH1']);
    });

    test('two rows stay when the second record may be the real one', () {
      // Another day, the first one cancelled, or marks of the desk.
      expect(ids(older(lineDay: '2027-01-12')), ['inv1', 'trvH1']);
      expect(ids(older(lineDay: '2027-01-10', rowStatus: 'cancelled')),
          ['inv1', 'trvH1']);
      expect(
          ids(older(
              lineDay: '2027-01-10',
              lineOps: checkedInOps('2027-01-10', kInvoiceNow))),
          ['inv1', 'trvH1']);
    });

    test('several hotels, rooms and guests are each their own stay', () {
      final b = ConfirmedBooking.fromMap('MF-BKG-270101-100011', {
        'number': 'MF-BKG-270101-100011',
        'customerName': 'Adeel Sample',
        'components': [
          for (final (id, type, rooms, adults) in [
            ('inv1', 'Quad', '2', '4'),
            ('inv2', 'Triple', '1', '2'),
            ('inv3', 'Triple', '1', '2'),
          ])
            {
              'id': id,
              'kind': 'hotel',
              'status': 'draft',
              'startAt': '2027-01-09T19:00:00.000Z',
              'endAt': '2027-01-14T19:00:00.000Z',
              'fields': {
                'hotelName': 'Sample Towers',
                'roomType': type,
                'rooms': rooms,
                'adults': adults,
              },
            },
        ],
      });
      final stays = allStays([b]);
      expect([for (final s in stays) s.room],
          ['Quad × 2', 'Triple × 1', 'Triple × 1']);
      expect({for (final s in stays) s.key}, hasLength(3));
    });
  });

  group('the band\'s figures and the lists count the same stays (D17)', () {
    final stays = _stays();
    test('arriving, in house and leaving, today and another day', () {
      for (final day in [_today, _tomorrow, _today.addDays(-1)]) {
        final figures = stayFigures(stays, day: day, todayPk: _today);
        expect('${arrivingOn(stays, day).length}', figures[0].value);
        expect(
            '${inHouseOn(stays, day: day, todayPk: _today).length}',
            figures[1].value);
        expect('${leavingOn(stays, day).length}', figures[2].value);
      }
    });
    test('in the order the board shows them', () {
      expect([for (final s in arrivingOn(stays, _today)) s.guest].first,
          'Bushra');
      expect([for (final s in arrivingOn(stays, _today)) s.guest].last,
          'Danish');
      expect([for (final s in leavingOn(stays, _today)) s.guest],
          ['Nida', 'Iram', 'Laila', 'Mansoor']);
    });
  });

  group('the server\'s morning alert, case for case', () {
    final fixture = jsonDecode(
            File('tool/rules/opstime.fixtures.json').readAsStringSync())
        as Map<String, dynamic>;
    for (final c in (fixture['unmarked'] as List).cast<Map<String, dynamic>>()) {
      test(c['name'] as String, () {
        final bk = Map<String, dynamic>.from(c['booking'] as Map);
        final b = ConfirmedBooking.fromMap(bk['number'] as String, {
          ...bk,
          'components': [c['line']],
        });
        expect(
            stayUnmarkedYesterday(
                b, b.components.single, DateTime.parse(c['now'] as String)),
            c['expected']);
      });
    }
  });
}
