// Days, zones and clocks of the two operations boards (design 3.1-3.3).
//
// tool/rules/opstime.fixtures.json holds the shared cases; the server's
// JavaScript twin (functions/ops-time.js) is checked against the same
// rows by tool/rules/opstime.test.mjs. Neither runtime invokes the
// other, and either drifting fails its own suite.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';

OpsZone _zone(String id) => switch (id) {
      'PK' => OpsZone.pk,
      'AE' => OpsZone.ae,
      'SA' => OpsZone.sa,
      _ => throw ArgumentError(id),
    };

String? _iso(DateTime? t) => t?.toUtc().toIso8601String();

void main() {
  final fixture = jsonDecode(
          File('tool/rules/opstime.fixtures.json').readAsStringSync())
      as Map<String, dynamic>;
  List<Map<String, dynamic>> rows(String key) =>
      (fixture[key] as List).cast<Map<String, dynamic>>();

  group('the place tables are the fixture\'s, both ways', () {
    final tokens = fixture['tokens'] as Map<String, dynamic>;
    for (final id in ['PK', 'AE', 'SA']) {
      test(id, () {
        final t = tokens[id] as Map<String, dynamic>;
        expect(kOpsZoneWords[_zone(id)], (t['words'] as List).cast<String>());
        expect(kOpsZoneCodes[_zone(id)], (t['codes'] as List).cast<String>());
      });
    }
    test('no zone beyond the three', () {
      expect(tokens.keys.toSet(), {'PK', 'AE', 'SA'});
      expect(kOpsZoneWords.keys.toSet(), OpsZone.values.toSet());
      expect(kOpsZoneCodes.keys.toSet(), OpsZone.values.toSet());
    });
  });

  group('zoneOf', () {
    for (final c in rows('zone')) {
      test(c['name'] as String, () {
        final z = zoneOf(Map<String, dynamic>.from(c['fields'] as Map));
        expect(z.zone, _zone(c['zone'] as String));
        expect(z.source, c['source']);
      });
    }
  });

  group('today on each board', () {
    for (final c in rows('today')) {
      test(c['now'] as String, () {
        final now = DateTime.parse(c['now'] as String);
        expect(saudiToday(now).iso, c['saudi']);
        expect(pakistanToday(now).iso, c['pakistan']);
      });
    }
  });

  group('a trip: voucher clock, zone, moments and board day', () {
    for (final c in rows('trip')) {
      test(c['name'] as String, () {
        final line = BookingComponent.fromMap(c['line'] as Map);
        final pick = voucherPickup(line);
        expect(pick.day?.iso, c['day']);
        expect(pick.clock, c['clock']);
        expect(pick.fromText, c['fromText']);
        final z = zoneOf(line.fields);
        expect(z.zone, _zone(c['zone'] as String));
        expect(z.source, c['zoneSource']);
        final pickupAt = pick.day == null || pick.clock == null
            ? null
            : instantAt(pick.day!, pick.clock!, z.zone);
        expect(_iso(pickupAt), c['pickupAt']);
        final drop = voucherDropoff(line, pick);
        final dropoffAt =
            drop == null ? null : instantAt(drop.day, drop.clock, z.zone);
        expect(_iso(dropoffAt), c['dropoffAt']);
        expect(drop?.text, c['dropoffText']);
        // 3.1.7: the Saudi date of the pick-up moment, else the voucher
        // day (C10).
        final boardDay =
            pickupAt != null ? OpsDay.ofInstant(pickupAt, 3) : pick.day;
        expect(boardDay?.iso, c['boardDay']);
      });
    }
  });

  group('a stay: check-in, check-out and nights', () {
    for (final c in rows('stay')) {
      test(c['name'] as String, () {
        final line = BookingComponent.fromMap(c['line'] as Map);
        final d = stayDays(line);
        expect(d.checkIn?.iso, c['checkIn']);
        expect(d.checkOut?.iso, c['checkOut']);
        final nights = d.checkIn != null && d.checkOut != null
            ? d.checkIn!.daysUntil(d.checkOut!)
            : null;
        expect(nights, c['nights']);
      });
    }
  });

  group('durations', () {
    test('words', () {
      expect(durationWords(0), 'less than 1 min');
      expect(durationWords(1), '1 min');
      expect(durationWords(59), '59 min');
      expect(durationWords(60), '1 h 00 min');
      expect(durationWords(61), '1 h 01 min');
      expect(durationWords(100), '1 h 40 min');
      expect(durationWords(365), '6 h 05 min');
      expect(durationWords(1439), '23 h 59 min');
    });
    test('spoken, for screen readers, in plain English (L3)', () {
      // One minute and one hour are singular; the minutes after the
      // hours are left out when there are none and never take a leading
      // zero. The chip beside it keeps its own form ('1 h 05 min').
      expect(durationSpoken(0), 'less than a minute');
      expect(durationSpoken(1), '1 minute');
      expect(durationSpoken(2), '2 minutes');
      expect(durationSpoken(59), '59 minutes');
      expect(durationSpoken(60), '1 hour');
      expect(durationSpoken(61), '1 hour 1 minute');
      expect(durationSpoken(62), '1 hour 2 minutes');
      expect(durationSpoken(100), '1 hour 40 minutes');
      expect(durationSpoken(120), '2 hours');
      expect(durationSpoken(121), '2 hours 1 minute');
      expect(durationSpoken(365), '6 hours 5 minutes');
      expect(durationSpoken(1439), '23 hours 59 minutes');
    });
    test('minutes count from the current minute, and go negative', () {
      final at = DateTime.utc(2026, 12, 8, 13);
      expect(minutesUntil(at, DateTime.utc(2026, 12, 8, 11, 20, 59)), 100);
      expect(minutesUntil(at, DateTime.utc(2026, 12, 8, 13, 0, 30)), 0);
      expect(minutesUntil(at, DateTime.utc(2026, 12, 8, 13, 1)), -1);
      expect(minutesUntil(at, DateTime.utc(2026, 12, 8, 14, 5, 59)), -65);
    });
  });

  group('day words and dates', () {
    const today = OpsDay(2026, 12, 8);
    test('dayWords', () {
      expect(dayWords(today, today), 'today');
      expect(dayWords(const OpsDay(2026, 12, 9), today), 'tomorrow');
      expect(dayWords(const OpsDay(2026, 12, 7), today), 'yesterday');
      expect(dayWords(const OpsDay(2026, 12, 10), today), 'on 10 Dec');
      expect(dayWords(const OpsDay(2026, 11, 30), today), 'on 30 Nov');
    });
    test('longDate and shortDate', () {
      expect(longDate(today), 'Tuesday, 8 December 2026');
      expect(longDate(const OpsDay(2027, 1, 1)), 'Friday, 1 January 2027');
      expect(shortDate(const OpsDay(2026, 12, 7)), 'Mon 7 Dec');
      expect(shortDate(const OpsDay(2026, 12, 7), weekday: false), '7 Dec');
      expect(shortDate(const OpsDay(2026, 12, 30)), 'Wed 30 Dec');
    });
  });

  group('stamps', () {
    test('the same day shows the clock only', () {
      expect(
          stampWhen(DateTime.utc(2026, 12, 8, 11, 15),
              DateTime.utc(2026, 12, 8, 11, 20), OpsZone.sa),
          '14:15');
    });
    test('another day adds the date', () {
      expect(
          stampWhen(DateTime.utc(2026, 12, 7, 15, 15),
              DateTime.utc(2026, 12, 8, 11, 20), OpsZone.sa),
          '7 Dec, 18:15');
    });
    test('across midnight the zone decides which day it is', () {
      // 20:30Z on 8 Dec is 23:30 in Makkah and 01:30 on 9 Dec in Lahore.
      final at = DateTime.utc(2026, 12, 8, 20, 30);
      final now = DateTime.utc(2026, 12, 8, 21, 30);
      expect(stampWhen(at, now, OpsZone.sa), '8 Dec, 23:30');
      expect(stampWhen(at, now, OpsZone.pk), '01:30');
    });
    test('the tooltip: Saudi and UAE name Lahore\'s clock, Pakistan does '
        'not repeat it (L3)', () {
      final at = DateTime.utc(2026, 12, 8, 11, 15);
      expect(fullStamp(at, OpsZone.sa),
          'Tue 8 Dec 2026, 14:15 Saudi time (16:15 Lahore)');
      expect(fullStamp(at, OpsZone.ae),
          'Tue 8 Dec 2026, 15:15 UAE time (16:15 Lahore)');
      expect(fullStamp(at, OpsZone.pk), 'Tue 8 Dec 2026, 16:15 Pakistan time');
      // Just after Lahore's midnight each zone keeps its own date.
      final late = DateTime.utc(2026, 12, 8, 19, 30);
      expect(fullStamp(late, OpsZone.sa),
          'Tue 8 Dec 2026, 22:30 Saudi time (00:30 Lahore)');
      expect(fullStamp(late, OpsZone.ae),
          'Tue 8 Dec 2026, 23:30 UAE time (00:30 Lahore)');
      expect(fullStamp(late, OpsZone.pk), 'Wed 9 Dec 2026, 00:30 Pakistan time');
    });
  });

  group('names', () {
    test('shortName', () {
      expect(shortName('Sana Khalid', 'x@example.test'), 'Sana K.');
      expect(shortName('Muhammad Abdullah Khan', ''), 'Muhammad K.');
      expect(shortName('  sana   khalid ', ''), 'sana K.');
      expect(shortName('CEO', 'owner@example.test'), 'CEO');
      expect(shortName('Omar', ''), 'Omar');
      expect(shortName('', 'omar.farooq@example.test'), 'omar.farooq');
      expect(shortName('', ''), 'someone');
    });
    test('normName', () {
      expect(normName('  Naveed   AKHTAR '), 'naveed akhtar');
    });
  });

  group('OpsDay', () {
    test('accepts only YYYY-MM-DD naming a real date', () {
      expect(OpsDay.tryParse('2026-12-08'), const OpsDay(2026, 12, 8));
      expect(OpsDay.tryParse('2028-02-29'), const OpsDay(2028, 2, 29));
      expect(OpsDay.tryParse('2026-02-30'), isNull);
      expect(OpsDay.tryParse('2026-1-5'), isNull);
      expect(OpsDay.tryParse('2026-13-01'), isNull);
      expect(OpsDay.tryParse('tomorrow'), isNull);
      expect(OpsDay.tryParse(' 2026-12-08'), isNull);
      expect(OpsDay.tryParse('2026-12-08T00:00'), isNull);
      expect(OpsDay.tryParse(''), isNull);
      expect(OpsDay.tryParse(null), isNull);
    });
    test('addDays across months and years', () {
      expect(const OpsDay(2026, 12, 31).addDays(1), const OpsDay(2027, 1, 1));
      expect(const OpsDay(2027, 1, 1).addDays(-1), const OpsDay(2026, 12, 31));
      expect(const OpsDay(2028, 2, 28).addDays(1), const OpsDay(2028, 2, 29));
      expect(const OpsDay(2026, 2, 28).addDays(1), const OpsDay(2026, 3, 1));
      expect(const OpsDay(2026, 11, 30).addDays(15), const OpsDay(2026, 12, 15));
    });
    test('order, distance, iso and the start of the day in a zone', () {
      const a = OpsDay(2026, 12, 8), b = OpsDay(2027, 1, 2);
      expect(a < b, isTrue);
      expect(b >= a, isTrue);
      expect(a.daysUntil(b), 25);
      expect(b.daysUntil(a), -25);
      expect(a.iso, '2026-12-08');
      expect('$a', '2026-12-08');
      expect(a.startUtc(5), DateTime.utc(2026, 12, 7, 19));
      expect(a.startUtc(3), DateTime.utc(2026, 12, 7, 21));
      expect(OpsDay.ofInstant(DateTime.utc(2026, 12, 7, 21), 3), a);
      expect(OpsDay.ofInstant(DateTime.utc(2026, 12, 7, 20, 59), 3),
          const OpsDay(2026, 12, 7));
    });
  });

  group('driver phone (C9) and the driver key', () {
    test('hasDriverPhone', () {
      expect(hasDriverPhone('N/A'), isFalse);
      expect(hasDriverPhone('-'), isFalse);
      expect(hasDriverPhone(''), isFalse);
      expect(hasDriverPhone(null), isFalse);
      expect(hasDriverPhone('300-000'), isFalse, reason: '6 digits');
      expect(hasDriverPhone('300-0000'), isTrue, reason: '7 digits');
      expect(hasDriverPhone('+92 300 0000000'), isTrue);
      // Two numbers in one stored contact: still a driver phone (A-2).
      expect(hasDriverPhone('0300-0000000 / 0321-0000000'), isTrue);
    });
    test('isDriverName: 2 to 60 characters once trimmed', () {
      expect(isDriverName(''), isFalse);
      expect(isDriverName('   '), isFalse);
      expect(isDriverName(' A '), isFalse);
      expect(isDriverName('Al'), isTrue);
      expect(isDriverName('Naveed Akhtar'), isTrue);
      expect(isDriverName('x' * 60), isTrue);
      expect(isDriverName('x' * 61), isFalse);
      expect(isDriverName('  ${'x' * 60}  '), isTrue);
    });
    test('driverKey compares the name loosely and the phone by digits', () {
      expect(driverKey(' Naveed  Akhtar', '+92 312 0000000'),
          'naveed akhtar|923120000000');
      expect(driverKey('', 'N/A'), '|');
      expect(driverKey('naveed akhtar', '0092-312-0000000'),
          isNot(driverKey('Naveed Akhtar', '+92 312 0000000')));
      expect(driverKey('NAVEED AKHTAR', '(92) 312 0000000'),
          driverKey('Naveed Akhtar', '+92 312 0000000'));
    });
  });

  group('the not-marked alarm turns at 03:00 PKT (data C9)', () {
    test('02:59 PKT is still the day before', () {
      // 02:59 PKT on 9 Dec = 21:59Z on 8 Dec.
      expect(alarmDay(DateTime.utc(2026, 12, 8, 21, 59)),
          const OpsDay(2026, 12, 8));
    });
    test('03:00 PKT is the day itself', () {
      expect(alarmDay(DateTime.utc(2026, 12, 8, 22)),
          const OpsDay(2026, 12, 9));
    });
  });
}
