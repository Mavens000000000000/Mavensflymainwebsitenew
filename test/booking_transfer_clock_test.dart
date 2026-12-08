/// The hour on a transfer voucher is the hour the desk picked.
///
/// ── WHY THIS TEST EXISTS ───────────────────────────────────────────────
///
/// A pick-up is stored as an instant, and the voucher is drawn on the
/// server, which read the instant back as a Pakistan clock. From a desk
/// in Lahore that is the hour that was picked. From a phone on Saudi
/// time a 14:30 pick-up printed as 16:30, and a date picked with the
/// time step dismissed printed "at 02:00", an hour nobody chose.
///
/// The two editors now also save the date and hour as they read on the
/// form, as plain text, under the keys the voucher mapper prefers to
/// the instant (functions/booking-voucher.js, DATE_MAP and TIME_MAP).
/// These tests pin the text, and the rule for when a save may write it:
/// a service whose dates were not touched keeps what is stored, so one
/// made before the text existed is not given an hour read off another
/// zone's clock.
///
/// Every date here is built the way the pickers build one: a local
/// wall clock turned into UTC. So the expectations hold on a machine in
/// any zone, which is the point: the text must not depend on it.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/booking_service_form.dart';

/// What the date picker followed by the time picker hands back.
DateTime picked(int y, int m, int d, [int h = 0, int min = 0]) =>
    DateTime(y, m, d, h, min).toUtc();

void main() {
  group('a transfer keeps the clock the desk picked', () {
    test('a picked date and time are written as they read on the form', () {
      final f = pickedClockFields('transport', picked(2026, 8, 12, 14, 30),
          picked(2026, 8, 12, 16, 5));
      expect(f, {
        'serviceDate': '2026-08-12',
        'pickupTime': '14:30',
        'dropoffTime': '16:05',
      });
    });

    test('a date with the time step dismissed writes no hour', () {
      // Both pickers hand back midnight when no time was chosen.
      final f = pickedClockFields('transport', picked(2026, 8, 12), null);
      expect(f, {'serviceDate': '2026-08-12'});
      expect(f.containsKey('pickupTime'), isFalse,
          reason: 'an hour nobody picked must not reach a voucher');
    });

    test('a drop-off with no hour writes nothing at all', () {
      // A transfer voucher has no drop-off date row; without an hour
      // there is nothing true to print beside the drop-off point.
      final f = pickedClockFields(
          'transport', picked(2026, 8, 12, 9, 0), picked(2026, 8, 13));
      expect(f, {'serviceDate': '2026-08-12', 'pickupTime': '09:00'});
    });

    test('a drop-off on another day carries its day', () {
      final f = pickedClockFields('transport', picked(2026, 8, 12, 22, 45),
          picked(2026, 8, 13, 2, 15));
      expect(f['dropoffTime'], '2026-08-13 02:15',
          reason: '"02:15" alone would read as the same night');
      expect(f['serviceDate'], '2026-08-12');
      expect(f['pickupTime'], '22:45');
    });

    test('single digits are padded, so the text sorts and parses', () {
      final f = pickedClockFields(
          'transport', picked(2027, 1, 5, 7, 5), picked(2027, 1, 5, 8, 0));
      expect(f, {
        'serviceDate': '2027-01-05',
        'pickupTime': '07:05',
        'dropoffTime': '08:00',
      });
    });
  });

  group('the text follows the form on every save', () {
    const typed = <String, dynamic>{
      'vehicle': 'GMC',
      'route': 'Jeddah airport to Makkah',
    };

    test('the spec fields are kept and the clock is added', () {
      final f = withPickedClock(
          'transport', typed, picked(2026, 8, 12, 14, 30), null);
      expect(f, {
        ...typed,
        'serviceDate': '2026-08-12',
        'pickupTime': '14:30',
      });
    });

    test('a time that is cleared takes its key with it', () {
      final before = withPickedClock('transport', typed,
          picked(2026, 8, 12, 14, 30), picked(2026, 8, 12, 16, 0));
      expect(before['pickupTime'], '14:30');
      expect(before['dropoffTime'], '16:00');

      // The desk re-picks the pick-up as a date only, and clears the
      // drop-off with the X.
      final after =
          withPickedClock('transport', before, picked(2026, 8, 14), null);
      expect(after, {...typed, 'serviceDate': '2026-08-14'});
    });

    test('clearing the pick-up leaves no date or hour behind', () {
      final before = withPickedClock(
          'transport', typed, picked(2026, 8, 12, 14, 30), null);
      expect(withPickedClock('transport', before, null, null), typed);
    });

    test('nothing is written for a hotel', () {
      const hotel = <String, dynamic>{'hotelName': 'Swissotel Makkah'};
      final start = picked(2026, 8, 12, 14, 0);
      final end = picked(2026, 8, 16, 12, 0);
      expect(pickedClockFields('hotel', start, end), isEmpty);
      expect(withPickedClock('hotel', hotel, start, end), hotel);
    });

    test('nor for any other service whose voucher is left as it was', () {
      final start = picked(2026, 8, 12, 14, 0);
      for (final kind in ['flight', 'visa', 'umrah', 'hajj', 'tour', 'other']) {
        expect(pickedClockFields(kind, start, start), isEmpty, reason: kind);
      }
    });

    test('a group ticket keeps its departure and return the same way', () {
      // The mapper reads departDate / departTime and returnDepartDate /
      // returnDepartTime for a group ticket, each before the instant.
      final f = pickedClockFields('groupTicket', picked(2026, 9, 1, 2, 30),
          picked(2026, 9, 20, 23, 55));
      expect(f, {
        'departDate': '2026-09-01',
        'departTime': '02:30',
        'returnDepartDate': '2026-09-20',
        'returnDepartTime': '23:55',
      });
      // A return picked as a day only keeps the day and invents no hour.
      expect(
          pickedClockFields(
              'groupTicket', picked(2026, 9, 1, 2, 30), picked(2026, 9, 20)),
          {
            'departDate': '2026-09-01',
            'departTime': '02:30',
            'returnDepartDate': '2026-09-20',
          });
    });
  });

  group('a stored service shows the hour that was picked', () {
    test('saved on this device: the stored instants, untouched', () {
      final start = picked(2026, 8, 12, 14, 30);
      final end = picked(2026, 8, 12, 16, 0);
      final shown = pickedClockShown('transport',
          pickedClockFields('transport', start, end), start, end);
      expect(shown.start, same(start));
      expect(shown.end, same(end));
    });

    test('saved before the text was kept: the stored instants', () {
      final start = picked(2026, 8, 12, 14, 30);
      final shown = pickedClockShown(
          'transport', const {'vehicle': 'GMC'}, start, null);
      expect(shown.start, same(start));
      expect(shown.end, isNull);
    });

    test('saved from a desk two hours behind: the hour picked there', () {
      // Jeddah picked 14:30 and 16:00. That moment is 16:30 and 18:00
      // on a Lahore clock, which is what this device would show from
      // the instants alone, and not what the voucher prints.
      const gap = Duration(hours: 2);
      final startAt = picked(2026, 8, 12, 14, 30).add(gap);
      final endAt = picked(2026, 8, 12, 16, 0).add(gap);
      const fields = <String, dynamic>{
        'serviceDate': '2026-08-12',
        'pickupTime': '14:30',
        'dropoffTime': '16:00',
      };
      final shown = pickedClockShown('transport', fields, startAt, endAt);
      expect(shown.start!.toLocal(), DateTime(2026, 8, 12, 14, 30));
      expect(shown.end!.toLocal(), DateTime(2026, 8, 12, 16, 0));

      // Saved again from here without touching a date, the text is the
      // same text: nothing invented, nothing moved.
      expect(pickedClockFields('transport', shown.start, shown.end), fields);
    });

    test('a date-only pick from another zone does not grow an hour', () {
      // Local midnight in Jeddah is 02:00 in Lahore. Read from the
      // instant, a re-save from Lahore would have written "02:00".
      const gap = Duration(hours: 2);
      final startAt = picked(2026, 8, 12).add(gap);
      final endAt = picked(2026, 8, 13).add(gap);
      const fields = <String, dynamic>{'serviceDate': '2026-08-12'};
      final shown = pickedClockShown('transport', fields, startAt, endAt);
      expect(pickedClockFields('transport', shown.start, shown.end), fields);
    });

    test('text that cannot be the same moment is not believed', () {
      final start = picked(2026, 8, 12, 14, 30);
      final shown = pickedClockShown('transport',
          const {'serviceDate': '2026-03-01', 'pickupTime': '09:00'},
          start, null);
      expect(shown.start, same(start));
    });

    test('a hotel is never read through this text', () {
      final start = picked(2026, 8, 12, 14, 0).add(const Duration(hours: 2));
      final shown = pickedClockShown('hotel',
          const {'serviceDate': '2026-08-12', 'pickupTime': '14:00'},
          start, null);
      expect(shown.start, same(start));
    });
  });

  group('what the service editor stores when it saves', () {
    const typed = <String, dynamic>{
      'vehicle': 'GMC',
      'route': 'Jeddah airport to Makkah',
      'driverPhone': '0500000000',
    };
    const clockKeys = ['serviceDate', 'pickupTime', 'dropoffTime'];

    // A save the way the editor makes one: the stored service is
    // opened, the desk changes what [change] changes (nothing, when it
    // is left out), and Save is pressed.
    ({DateTime? startAt, DateTime? endAt, Map<String, dynamic> fields})
        saved(
      String kind, {
      required DateTime? startAt,
      required DateTime? endAt,
      required Map<String, dynamic> fields,
      ({DateTime? start, DateTime? end}) Function(
              ({DateTime? start, DateTime? end}) opened)?
          change,
    }) {
      final opened = pickedClockShown(kind, fields, startAt, endAt);
      final form = change == null ? opened : change(opened);
      return serviceDatesToStore(
        kind: kind,
        typed: typed,
        stored: (startAt: startAt, endAt: endAt, fields: fields),
        opened: opened,
        start: form.start,
        end: form.end,
      );
    }

    // Jeddah picked 14:30 and 16:00; this device is two hours ahead.
    const gap = Duration(hours: 2);
    final jeddahStart = picked(2026, 8, 12, 14, 30).add(gap);
    final jeddahEnd = picked(2026, 8, 12, 16, 0).add(gap);
    const jeddahText = <String, dynamic>{
      'vehicle': 'GMC',
      'serviceDate': '2026-08-12',
      'pickupTime': '14:30',
      'dropoffTime': '16:00',
    };

    test('dates left untouched keep the stored instants and text', () {
      // Lahore opens it to add the driver's number and saves.
      final out = saved('transport',
          startAt: jeddahStart, endAt: jeddahEnd, fields: jeddahText);
      expect(out.startAt, same(jeddahStart),
          reason: 'the transfer must not move by the two hours');
      expect(out.endAt, same(jeddahEnd));
      expect(out.fields, {
        ...typed,
        'serviceDate': '2026-08-12',
        'pickupTime': '14:30',
        'dropoffTime': '16:00',
      });
    });

    test('one changed date stores both as the form shows them', () {
      // Lahore moves the drop-off to 17:15 and leaves the pick-up.
      final newEnd = picked(2026, 8, 12, 17, 15);
      final out = saved('transport',
          startAt: jeddahStart,
          endAt: jeddahEnd,
          fields: jeddahText,
          change: (o) => (start: o.start, end: newEnd));
      // The pick-up row read 14:30 here, so 14:30 on this clock is
      // what is stored now, not the Jeddah instant.
      expect(out.startAt!.toLocal(), DateTime(2026, 8, 12, 14, 30));
      expect(out.endAt, same(newEnd));
      expect(out.fields, {
        ...typed,
        'serviceDate': '2026-08-12',
        'pickupTime': '14:30',
        'dropoffTime': '17:15',
      });
    });

    test('saved before the text was kept, untouched: no text is added', () {
      // A 14:30 pick-up made in Lahore before this release. On a phone
      // on Saudi time it reads 12:30; written down, the voucher would
      // turn from 14:30 to 12:30 with no date changed.
      final startAt = DateTime.utc(2026, 8, 12, 9, 30);
      final endAt = DateTime.utc(2026, 8, 12, 11, 0);
      final out = saved('transport',
          startAt: startAt,
          endAt: endAt,
          fields: const {'vehicle': 'GMC', 'route': 'Jeddah to Makkah'});
      expect(out.startAt, same(startAt));
      expect(out.endAt, same(endAt));
      expect(out.fields, typed);
      for (final k in clockKeys) {
        expect(out.fields.containsKey(k), isFalse, reason: k);
      }
    });

    test('saved before the text was kept, a date changed: text is written',
        () {
      final startAt = picked(2026, 8, 12, 14, 30);
      final newStart = picked(2026, 8, 14, 9, 0);
      final out = saved('transport',
          startAt: startAt,
          endAt: null,
          fields: const {'vehicle': 'GMC'},
          change: (o) => (start: newStart, end: o.end));
      expect(out.startAt, same(newStart));
      expect(out.endAt, isNull);
      expect(out.fields,
          {...typed, 'serviceDate': '2026-08-14', 'pickupTime': '09:00'});
    });

    test('a cleared date is a change: its text goes with it', () {
      final out = saved('transport',
          startAt: jeddahStart,
          endAt: jeddahEnd,
          fields: jeddahText,
          change: (o) => (start: o.start, end: null));
      expect(out.endAt, isNull);
      expect(out.fields.containsKey('dropoffTime'), isFalse);
      expect(out.fields['pickupTime'], '14:30');
    });

    test('untouched text is kept letter for letter, readable or not', () {
      // Something else wrote this date. It is not this save's to
      // rewrite from the instant.
      final startAt = picked(2026, 8, 12, 14, 30);
      final out = saved('transport',
          startAt: startAt,
          endAt: null,
          fields: const {'serviceDate': '12 Aug 2026', 'vehicle': 'GMC'});
      expect(out.startAt, same(startAt));
      expect(out.fields, {...typed, 'serviceDate': '12 Aug 2026'});
    });

    test('a group ticket follows the same rule', () {
      final startAt = DateTime.utc(2026, 9, 1, 21, 30);
      final endAt = DateTime.utc(2026, 9, 20, 18, 55);
      final legacy = saved('groupTicket',
          startAt: startAt, endAt: endAt, fields: const {'pnr': 'ABC123'});
      expect(legacy.startAt, same(startAt));
      expect(legacy.endAt, same(endAt));
      expect(legacy.fields, typed);
    });

    test('a new service stores the form and its text', () {
      final start = picked(2026, 8, 12, 14, 30);
      final out = serviceDatesToStore(
        kind: 'transport',
        typed: typed,
        opened: (start: null, end: null),
        start: start,
        end: null,
      );
      expect(out.startAt, same(start));
      expect(out.endAt, isNull);
      expect(out.fields,
          {...typed, 'serviceDate': '2026-08-12', 'pickupTime': '14:30'});
    });

    test('a hotel stores its dates and no text, changed or not', () {
      final startAt = picked(2026, 8, 12, 14, 0);
      final endAt = picked(2026, 8, 16, 12, 0);
      final kept = saved('hotel',
          startAt: startAt, endAt: endAt, fields: const {'hotelName': 'X'});
      expect(kept.startAt, same(startAt));
      expect(kept.endAt, same(endAt));
      expect(kept.fields, typed);

      final newEnd = picked(2026, 8, 17, 12, 0);
      final moved = saved('hotel',
          startAt: startAt,
          endAt: endAt,
          fields: const {'hotelName': 'X'},
          change: (o) => (start: o.start, end: newEnd));
      expect(moved.startAt, same(startAt));
      expect(moved.endAt, same(newEnd));
      expect(moved.fields, typed);
    });
  });

  test('both editors hand their own date rows to the rule', () {
    // The service editor rebuilds the fields map from the spec's inputs
    // on every save, so an editor that stopped going through the rule
    // would silently strip the text from every transfer it touched.
    final editor =
        File('lib/features/admin/booking_detail.dart').readAsStringSync();
    for (final piece in [
      'serviceDatesToStore(',
      'opened: _opened,',
      'start: _start,',
      'end: _end,',
      'startAt: dates.startAt,',
      'endAt: dates.endAt,',
      'fields: dates.fields,',
    ]) {
      expect(editor, contains(piece), reason: piece);
    }
    // The quick add only ever makes a new service.
    expect(
        File('lib/features/admin/booking_quick_add.dart').readAsStringSync(),
        contains('fields: withPickedClock('));
  });

  test('the text survives the round trip to the stored booking', () {
    // What the voucher mapper reads is the stored component's fields.
    final start = picked(2026, 8, 12, 14, 30);
    final c = BookingComponent(
      id: 'c1',
      kind: 'transport',
      startAt: start,
      fields: withPickedClock('transport',
          const {'vehicle': 'GMC', 'route': 'Jeddah to Makkah'}, start, null),
    );
    final back = BookingComponent.fromMap(c.toMap());
    expect(back.fields['serviceDate'], '2026-08-12');
    expect(back.fields['pickupTime'], '14:30');
    expect(back.fields.containsKey('dropoffTime'), isFalse);
  });
}
