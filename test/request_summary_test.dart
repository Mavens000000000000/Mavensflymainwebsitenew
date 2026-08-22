// The desk's one-line summary, and the typed fields it reads.
//
// ── THE LIVE DEFECT ────────────────────────────────────────────────────
//
// MF-REQ-20260816-9457 was raised as: Hotels, Makkah, check-in
// 2026-09-20, check-out 2026-09-27, 2 rooms, 4 guests, 1 child, BB.
//
// The vendor sheet row was completely correct. The Procurement Desk
// rendered:
//
//     BB · 1 Jan · 1 room · 0 quotes
//
// Wrong date, wrong room count, city missing, and the meal plan standing
// in for the property name.
//
// It was reported as display-side. It was not. The desk dialog wrote
// three composed display strings and a `details` map and nothing else —
// `checkIn`, `checkOut`, `rooms`, `adults` and `children` were never
// written, so every desk request carried the model's defaults. The sheet
// was right because its row builder reads `details`; the desk was
// reading fields nobody had written. "1 Jan" was the epoch and "1 room"
// was a constructor default, both rendered as though they were facts.
//
// Two rules fall out of that and are asserted throughout:
//   - never render a date that was not given;
//   - never render a count that was not given.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/procurement/request_intake.dart';

void main() {
  group('typed fields — the half that was missing', () {
    test('a hotel request carries its real dates, rooms and guests', () {
      final f = composeTypedFields('hotel', {
        'city': 'Makkah',
        'hotelName': 'Swissotel Al Maqam',
        'checkIn': '2026-09-20',
        'checkOut': '2026-09-27',
        'rooms': '2',
        'pax': '4',
        'children': '1',
        'mealPlan': 'BB',
        'roomType': 'Quad',
      });
      expect(DateTime.parse(f['checkIn'] as String),
          DateTime(2026, 9, 20),
          reason: 'this arrived as the epoch and printed "1 Jan"');
      expect(DateTime.parse(f['checkOut'] as String), DateTime(2026, 9, 27));
      expect(f['rooms'], 2, reason: 'this defaulted to 1 and printed "1 room"');
      expect(f['adults'], 4);
      expect(f['children'], 1);
      expect(f['mealPlan'], 'BB');
      expect(f['hotelName'], 'Swissotel Al Maqam');
    });

    test('a blank field is ABSENT, not defaulted', () {
      final f = composeTypedFields('hotel', {'city': 'Makkah'});
      expect(f.containsKey('checkIn'), isFalse,
          reason: 'an absent date must not become a date');
      expect(f.containsKey('rooms'), isFalse,
          reason: 'an absent count must not become 1');
    });

    test('an unparseable date is dropped, never coerced', () {
      final f = composeTypedFields('hotel', {'checkIn': 'next Tuesday'});
      expect(f.containsKey('checkIn'), isFalse);
    });

    test('free text in a pax field still yields a number', () {
      // "2 adults, 1 child" is a reasonable thing to type.
      final f = composeTypedFields('flight', {'pax': '2 adults, 1 child'});
      expect(f['adults'], 2);
    });

    test('every service maps its own date field', () {
      expect(composeTypedFields('flight', {'departDate': '2026-09-15'})
          .containsKey('checkIn'), isTrue);
      expect(composeTypedFields('transport', {'dates': '2026-09-15'})
          .containsKey('checkIn'), isTrue);
      expect(composeTypedFields('tour', {'startDate': '2026-10-10'})
          .containsKey('checkIn'), isTrue);
      expect(composeTypedFields('groupTicket', {'travelDate': '2026-09-15'})
          .containsKey('checkIn'), isTrue);
    });
  });

  group('summary line — one per service', () {
    String hotel() => requestSummaryLine(
          service: 'hotel',
          city: 'Makkah',
          subtitle: 'Swissotel Al Maqam',
          checkIn: DateTime(2026, 9, 20),
          checkOut: DateTime(2026, 9, 27),
          rooms: 2,
          adults: 4,
          children: 1,
        );

    test('the exact live request now reads correctly', () {
      expect(hotel(), 'Makkah · Swissotel Al Maqam · 20 Sep › 27 Sep · '
          '2 rooms · 5 guests');
    });

    test('it leads with the city — the desk triages on where', () {
      expect(hotel().startsWith('Makkah'), isTrue);
    });

    test('the observed wrong output can no longer be produced', () {
      final s = hotel();
      expect(s.contains('1 Jan'), isFalse);
      expect(s.contains('1 room'), isFalse);
      expect(s.startsWith('BB'), isFalse);
    });

    test('a missing date prints nothing, not the epoch', () {
      final s = requestSummaryLine(
          service: 'hotel', city: 'Makkah', subtitle: '', rooms: 2);
      expect(s.contains('Jan'), isFalse);
      expect(s, 'Makkah · 2 rooms');
    });

    test('a missing room count prints nothing, not 1', () {
      final s = requestSummaryLine(
          service: 'hotel', city: 'Makkah', subtitle: '',
          checkIn: DateTime(2026, 9, 20));
      expect(s.contains('room'), isFalse);
    });

    test('flight speaks pax, never rooms', () {
      final s = requestSummaryLine(
          service: 'flight', city: 'Lahore › Jeddah', subtitle: 'Economy',
          checkIn: DateTime(2026, 9, 15), checkOut: DateTime(2026, 9, 25),
          adults: 2, children: 1);
      expect(s, 'Lahore › Jeddah · Economy · 15 Sep › 25 Sep · 3 pax');
      expect(s.contains('room'), isFalse);
    });

    test('group tickets speak pax', () {
      final s = requestSummaryLine(
          service: 'groupTicket', city: 'Lahore › Jeddah',
          subtitle: 'Saudia · Group net', checkIn: DateTime(2026, 9, 15),
          adults: 40);
      expect(s, 'Lahore › Jeddah · Saudia · Group net · 15 Sep · 40 pax');
    });

    test('transport speaks pax', () {
      final s = requestSummaryLine(
          service: 'transport', city: 'Jeddah → Makkah', subtitle: 'GMC',
          checkIn: DateTime(2026, 9, 15), adults: 6);
      expect(s, 'Jeddah → Makkah · GMC · 15 Sep · 6 pax');
      expect(s.contains('room'), isFalse);
    });

    test('visa speaks applicants, and carries no dates it was not given', () {
      final s = requestSummaryLine(
          service: 'visa', city: 'Saudi Arabia', subtitle: 'Umrah visa',
          adults: 4);
      expect(s, 'Saudi Arabia · Umrah visa · 4 applicants');
    });

    test('one applicant is singular', () {
      final s = requestSummaryLine(
          service: 'visa', city: 'Saudi Arabia', subtitle: 'Umrah visa',
          adults: 1);
      expect(s.endsWith('1 applicant'), isTrue);
    });

    test('umrah speaks pax', () {
      final s = requestSummaryLine(
          service: 'umrah', city: 'Makkah · Madinah',
          subtitle: 'Executive · Ramadan', checkIn: DateTime(2027, 3, 1),
          adults: 2, children: 2);
      expect(s, 'Makkah · Madinah · Executive · Ramadan · 1 Mar · 4 pax');
    });

    test('hajj speaks pax', () {
      final s = requestSummaryLine(
          service: 'hajj', city: 'Makkah', subtitle: 'Executive · 2027',
          adults: 2);
      expect(s, 'Makkah · Executive · 2027 · 2 pax');
    });

    test('tours speak pax', () {
      final s = requestSummaryLine(
          service: 'tour', city: 'Istanbul', subtitle: 'Custom · 4-star',
          checkIn: DateTime(2026, 10, 10), adults: 2, children: 1);
      expect(s, 'Istanbul · Custom · 4-star · 10 Oct · 3 pax');
    });

    test('an empty request says so rather than rendering an empty line', () {
      expect(requestSummaryLine(service: 'hotel', city: '', subtitle: ''),
          'No details yet');
    });

    test('the same date twice is not rendered as a range', () {
      final s = requestSummaryLine(
          service: 'transport', city: 'Jeddah', subtitle: '',
          checkIn: DateTime(2026, 9, 15), checkOut: DateTime(2026, 9, 15));
      expect(s.contains('→'), isFalse);
    });
  });

  group('the hotel intake can now name a hotel', () {
    test('there is a field for the vendor column that was being filled '
        'with a meal plan', () {
      final keys =
          (intakeFields['hotel'] ?? []).map((f) => f.key).toList();
      expect(keys, contains('hotelName'),
          reason: 'the vendor sheet has an "Area / Hotel name" column and '
              'the desk had no field for it, so it took the composed '
              'subtype label instead');
      expect(keys.indexOf('hotelName'), lessThan(keys.indexOf('checkIn')),
          reason: 'where before when');
    });

    test('the meal plan is its own field and stays there', () {
      final f = composeTypedFields('hotel',
          {'mealPlan': 'BB', 'hotelName': 'Swissotel'});
      expect(f['mealPlan'], 'BB');
      expect(f['hotelName'], 'Swissotel');
    });
  });

  // ── THE LINE THE OWNER READ OFF PRODUCTION ─────────────────────────
  //
  // "Makkah · BB · 0 quotes". BB is the meal plan, sitting where the
  // property should be. It arrived there through a fallback in the desk:
  // with no hotel name it substituted `serviceType`, which for a hotel
  // is composed as "<category> · <meal plan>", so a request carrying
  // only a board basis composed to exactly "BB".
  //
  // The fix is that there is no substitute for a hotel name. This
  // asserts the whole line the brief asked for, and separately that the
  // meal plan can never occupy that position again.
  group('the hotel summary the brief specified', () {
    String line({
      String hotel = '',
      DateTime? inD,
      DateTime? outD,
      int? rooms,
      int? adults,
      int? children,
    }) =>
        requestSummaryLine(
          service: 'hotel',
          city: 'Makkah',
          subtitle: hotel,
          checkIn: inD,
          checkOut: outD,
          rooms: rooms,
          adults: adults,
          children: children,
          fmt: _dMMM,
        );

    test('City · Hotel · in → out · rooms · guests', () {
      expect(
        line(
          hotel: 'Swissotel Al Maqam',
          inD: DateTime(2026, 9, 20),
          outD: DateTime(2026, 9, 27),
          rooms: 2,
          adults: 4,
          children: 1,
        ),
        'Makkah · Swissotel Al Maqam · 20 Sep › 27 Sep · 2 rooms · 5 guests',
      );
    });

    test('a missing hotel name is OMITTED, never substituted', () {
      final s = line(
        inD: DateTime(2026, 9, 20),
        outD: DateTime(2026, 9, 27),
        rooms: 2,
        adults: 4,
        children: 1,
      );
      expect(s, 'Makkah · 20 Sep › 27 Sep · 2 rooms · 5 guests');
      expect(s.contains('BB'), isFalse);
    });

    test('a meal plan is not a hotel name and is not composed into one', () {
      // composeServiceType is what the fallback used to reach for.
      expect(composeServiceType('hotel', {'mealPlan': 'BB'}), 'BB');
      // ...and the summary must not contain it, because the desk no
      // longer passes serviceType into the subtitle position at all.
      expect(line(hotel: '').contains('BB'), isFalse);
    });

    test('every missing field drops out rather than defaulting', () {
      expect(line(hotel: 'Hilton Suites'), 'Makkah · Hilton Suites');
      expect(line(), 'Makkah');
    });
  });
  // ── AND EVERY SCREEN MUST ACTUALLY CALL IT ─────────────────────────
  //
  // Each test above proves the pure function is right. None of them
  // could catch the defect that was live on 21 Aug 2026, because it was
  // in a CALL SITE: the request-detail dialog in admin_hotel_desk.dart
  // hand-built its own hotel-shaped line and never called this function
  // at all. On air-ticket request MF-REQ-20260817-9526 it read
  //
  //   Economy · Lahore › Jeddah · 3 Sep – 3 Sep 2026 (1 nights)
  //   · 1 rooms · 3A · 0331…
  //
  // "1 nights" and "1 rooms" were not the customer's data — they were
  // the model's defaults, printed unconditionally on a service where
  // neither word means anything.
  //
  // A second copy of a shared decision is the recurring shape of defect
  // in this desk, so this asserts on the SOURCE: the display line must
  // go through requestSummaryLine, and nowhere may format nights or
  // rooms into a sentence itself.
  group('the desk has exactly one summary, and uses it', () {
    final desk =
        File('lib/features/admin/admin_hotel_desk.dart').readAsStringSync();

    test('no screen formats "nights" into a display string itself', () {
      expect(RegExp(r"\$\{[^}]*\bnights\b[^}]*\}\s*nights").hasMatch(desk),
          isFalse,
          reason: 'nights belongs to hotels; requestSummaryLine decides '
              'whether the service has any');
    });

    test('nor "rooms"', () {
      expect(RegExp(r"\$\{[^}]*\brooms\b[^}]*\}\s*rooms").hasMatch(desk),
          isFalse,
          reason: 'a flight has no rooms, and printing 1 is worse than '
              'printing nothing');
    });

    test('and the shared summary is genuinely called — a guard that '
        'matches nothing is not a guard', () {
      expect(desk.contains('requestSummaryLine('), isTrue);
      expect('requestSummaryLine('.allMatches(desk).length, 1,
          reason: 'one definition of the line, one call to build it');
      expect('_requestSummary(r)'.allMatches(desk).length,
          greaterThanOrEqualTo(2),
          reason: 'both the list row and the detail dialog must go '
              'through it');
    });
  });
}

/// The desk's own formatter, without pulling intl into a unit test.
String _dMMM(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep',
    'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]}';
}
