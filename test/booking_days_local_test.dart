// Booking days are the desk's own calendar days.
//
// Run with TZ=Asia/Karachi as well as plainly. The pipeline's clock is
// UTC, and on a UTC clock the local day and the UTC day are the same
// day, so a plain run cannot tell the two apart: it passes on the old
// code too. Run as a Lahore computer, every day test below fails on the
// old code and passes on this one.
//
// ── WHAT WENT WRONG ────────────────────────────────────────────────────
//
// The form stores a date picked with no hour as LOCAL midnight, and the
// booking model reads every stored moment back as UTC. In Lahore (five
// hours ahead, no daylight saving) "10 Dec" is therefore 19:00 on 9 Dec
// in UTC. Counted and printed in UTC days:
//
//   - the booking stood under "Departing today" on the 9th and read
//     "gone" on the 10th, and so did every night flight before 05:00;
//   - a hotel check-in picked as a date counted under "Check-ins today"
//     a day early (and the dashboard's "Operations today" strip, which
//     counts through the same applyLens, said the same);
//   - the Travel date column listed it as "9 Dec 2026".
//
// Two more things ride in this file because they went out in the same
// release: the copy of a transfer opens on the hour that was picked (a
// safeguard: see that group for what staff can and cannot meet today),
// and the Status cell holds its two pills at the column's width.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/tokens.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';
import 'package:mavensfly/features/admin/booking_service_form.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

/// "Now" on the desk's own clock: half past nine on the morning of
/// 10 Dec. Built local on purpose, so it is that morning in whatever
/// zone the test runs in.
final _now = DateTime(2026, 12, 10, 9, 30);

/// A date picked on the form, written and read back the way the product
/// does it: the form hands over `DateTime(y, m, d[, h, min]).toUtc()`,
/// the model writes it as an ISO string and parses it back with
/// `.toUtc()`. In Lahore a day picked with no hour comes back as 19:00
/// the evening before.
ConfirmedBooking _saved(String kind, DateTime picked,
    {String number = 'MF-BKG-261210-0001'}) {
  final typed = ConfirmedBooking(
    number: number,
    customerName: 'Ayesha Khan',
    components: [
      BookingComponent(id: 'c1', kind: kind, startAt: picked.toUtc()),
    ],
  ).rollUp(now: _now);
  return ConfirmedBooking.fromMap(typed.number, typed.toMap());
}

String _column(String id, ConfirmedBooking b, {DateTime? now}) =>
    bookingCrmColumns(now ?? _now, const <InvoiceDoc>[])
        .firstWhere((c) => c.id == id)
        .text(b);

List<String> _lens(BookingLens lens, List<ConfirmedBooking> all) =>
    [for (final b in applyLens(all, lens, _now)) b.number];

void main() {
  setUpAll(() async {
    // The Status cell test at the end measures real widths. The test
    // font draws every letter one em wide; registering the bundled
    // Inter files under the names google_fonts asks for is what makes
    // the pills as wide here as they are in the browser.
    Future<void> load(String variant, String file) async {
      final bytes = await File('assets/google_fonts/$file').readAsBytes();
      final loader = FontLoader('Inter_$variant')
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    }

    await load('regular', 'Inter-Regular.ttf');
    await load('500', 'Inter-Medium.ttf');
    await load('600', 'Inter-SemiBold.ttf');
    await load('700', 'Inter-Bold.ttf');
    await load('800', 'Inter-ExtraBold.ttf');
  });

  group('what the database holds for a picked day', () {
    test('it is the same moment, kept in UTC', () {
      final b = _saved('flight', DateTime(2026, 12, 10));
      expect(b.travelStartAt!.isUtc, isTrue);
      expect(b.travelStartAt!.isAtSameMomentAs(DateTime(2026, 12, 10)),
          isTrue);
      expect(b.components.single.startAt, b.travelStartAt);
    });

    test('and it sits this computer\'s distance from UTC before the '
        'picked midnight: 19:00 the evening before, in Lahore', () {
      final picked = DateTime(2026, 12, 10);
      final stored = _saved('flight', picked).travelStartAt!;
      expect(stored,
          DateTime.utc(2026, 12, 10).subtract(picked.timeZoneOffset));
      // Run as a Lahore computer this is the line that says so. On a
      // UTC clock the stored moment IS the picked midnight, which is
      // why a plain run cannot see the fault the tests below guard.
      if (picked.timeZoneOffset == const Duration(hours: 5)) {
        expect(stored, DateTime.utc(2026, 12, 9, 19));
      }
    });
  });

  group('a departure picked as a date, with no hour', () {
    final today = _saved('flight', DateTime(2026, 12, 10));

    test('today is 0 days away', () {
      expect(today.daysToTravel(_now), 0);
      // The screen takes its "now" in UTC; the answer is the same.
      expect(today.daysToTravel(_now.toUtc()), 0);
    });

    test('it is under Departing today, and not under Departing tomorrow',
        () {
      expect(_lens(BookingLens.departingToday, [today]), [today.number]);
      expect(_lens(BookingLens.departingTomorrow, [today]), isEmpty);
    });

    test('the In column reads 0, not gone', () {
      expect(_column('days', today), 'Today');
    });

    test('the Travel date column and dayOf print the day that was picked',
        () {
      expect(dayOf(today.travelStartAt), '10 Dec 2026');
      expect(_column('travel', today), '10 Dec 2026');
    });

    test('it is inside Next 7 days and outside Already travelled', () {
      expect(TravelWindow.week.matches(today, _now), isTrue);
      expect(TravelWindow.past.matches(today, _now), isFalse);
    });
  });

  group('a night flight', () {
    // 02:30 tomorrow morning. In Lahore that is 21:30 today in UTC.
    final night = _saved('flight', DateTime(2026, 12, 11, 2, 30));

    test('02:30 tomorrow is 1 day away', () {
      expect(night.daysToTravel(_now), 1);
      expect(_column('days', night), 'Tomorrow');
    });

    test('it is under Departing tomorrow, and not under Departing today',
        () {
      expect(_lens(BookingLens.departingTomorrow, [night]), [night.number]);
      expect(_lens(BookingLens.departingToday, [night]), isEmpty);
    });

    test('its Travel date is tomorrow', () {
      expect(_column('travel', night), '11 Dec 2026');
    });
  });

  group('yesterday', () {
    test('a departure picked as yesterday reads gone', () {
      final b = _saved('flight', DateTime(2026, 12, 9));
      expect(b.daysToTravel(_now), -1);
      expect(_column('days', b), 'Travelled');
      expect(TravelWindow.past.matches(b, _now), isTrue);
    });

    test('at 02:00 a flight that left at 06:00 yesterday has gone', () {
      // In Lahore both moments fall on 9 Dec in UTC, so the old count
      // said 0: still "Departing today", twenty hours after take-off.
      final b = _saved('flight', DateTime(2026, 12, 9, 6));
      final small = DateTime(2026, 12, 10, 2);
      expect(b.daysToTravel(small), -1);
      expect(_column('days', b, now: small), 'Travelled');
      expect([
        for (final x in applyLens([b], BookingLens.departingToday, small))
          x.number,
      ], isEmpty);
    });
  });

  group('hotel check-ins', () {
    final today = _saved('hotel', DateTime(2026, 12, 10));
    final tomorrow = _saved('hotel', DateTime(2026, 12, 11),
        number: 'MF-BKG-261210-0002');

    test('a check-in picked as today is under Check-ins today', () {
      expect(_lens(BookingLens.checkInsToday, [today, tomorrow]),
          [today.number]);
    });

    test('one picked as tomorrow is not', () {
      expect(_lens(BookingLens.checkInsToday, [tomorrow]), isEmpty);
    });
  });

  group('dayOf and momentOf', () {
    // 02:30 on the morning of 10 Dec, handed over in UTC the way the
    // booking model hands every date over.
    final utc = DateTime(2026, 12, 10, 2, 30).toUtc();

    test('given a UTC value they print the local day and the local hour',
        () {
      expect(utc.isUtc, isTrue);
      expect(dayOf(utc), '10 Dec 2026');
      expect(momentOf(utc), '10 Dec, 02:30');
    });

    test('a local value comes through unchanged', () {
      expect(dayOf(DateTime(2026, 12, 10)), '10 Dec 2026');
      expect(momentOf(DateTime(2026, 12, 10, 23, 45)), '10 Dec, 23:45');
    });

    test('nothing is still a dash', () {
      expect(dayOf(null), '—');
      expect(momentOf(null), '—');
    });
  });

  group('the copy of a transfer opens on the hour that was picked', () {
    // A pick-up saved as 14:30 on a desk two hours behind this one (the
    // Jeddah desk, seen from Lahore). The picked clock is kept as text;
    // the stored moment is the same moment, which on this clock reads
    // 16:30.
    const fields = <String, dynamic>{
      'serviceDate': '2026-12-10',
      'pickupTime': '14:30',
      'dropoffTime': '15:45',
      'route': 'Jeddah Airport to Makkah hotel',
    };
    final startAt = DateTime(2026, 12, 10, 16, 30).toUtc();
    final endAt = DateTime(2026, 12, 10, 17, 45).toUtc();

    // A SAFEGUARD, NOT A REPAIRED FAULT. Today the form only offers a
    // copy of a booking saved in the same sitting on the same computer.
    // There the kept hour and the stored moment agree, pickedClockShown
    // hands the moments back as they are, and no voucher was ever
    // printed two hours late through this path. The values below are
    // the case the form cannot meet yet: a booking saved on another
    // desk.
    //
    // WHAT THIS PROVES: opened through pickedClockShown, such a copy
    // shows 14:30 and would save "14:30" again; opened on the stored
    // moments, it would save "16:30", and the voucher prints that text.
    //
    // WHAT IT DOES NOT PROVE: that pressing "Duplicate" on the form
    // goes through it. The form is not pumped here (a copy is only
    // offered after a save, which needs the database). The last test
    // reads the form's source for that, and nothing more than that.
    test('pickedClockShown gives back the picked hour, and the end moves '
        'with it', () {
      final at = pickedClockShown('transport', fields, startAt, endAt);
      expect(at.start!.toLocal(), DateTime(2026, 12, 10, 14, 30));
      expect(at.end!.toLocal(), DateTime(2026, 12, 10, 15, 45));
    });

    test('saved again from there, the text is the hour that was picked',
        () {
      final at = pickedClockShown('transport', fields, startAt, endAt);
      final again = withPickedClock('transport', fields, at.start, at.end);
      expect(again['serviceDate'], '2026-12-10');
      expect(again['pickupTime'], '14:30');
      expect(again['dropoffTime'], '15:45');
      expect(again['route'], fields['route']);
    });

    test('saved from the stored moments, it would be two hours late', () {
      // What the old line would have written, kept here so the
      // difference is on the page.
      final wrong = withPickedClock('transport', fields, startAt, endAt);
      expect(wrong['pickupTime'], '16:30');
    });

    test('the form opens its copy that way (read from the source)', () {
      final src = File('lib/features/admin/booking_quick_add.dart')
          .readAsStringSync();
      final from = src.indexOf('void _duplicateFrom(ConfirmedBooking b)');
      expect(from, greaterThan(-1));
      final body = src.substring(from, src.indexOf('\n  }\n', from));
      expect(
          body.contains(
              'pickedClockShown(c.kind, c.fields, c.startAt, c.endAt)'),
          isTrue);
      expect(body.contains('_start = at.start;'), isTrue);
      expect(body.contains('_end = at.end;'), isTrue);
      expect(body.contains('_start = c.startAt'), isFalse);
      expect(body.contains('_end = c.endAt'), isFalse);
    });
  });

  group('the Status cell holds its two pills', () {
    // The widest pair the column can be asked to show: a booking whose
    // stage is "Travel completed" with nothing left open, so READY
    // stands beside it.
    const done = ConfirmedBooking(
      number: 'MF-BKG-261210-0003',
      customerName: 'Bilal Ahmed',
      stage: BookingStage.travelled,
    );

    Future<void> pump(WidgetTester t,
        {double textScale = 1,
        double density = 1,
        List<ConfirmedBooking> rows = const [done]}) async {
      t.view.physicalSize = Size(1440 * density, 900 * density);
      t.view.devicePixelRatio = density;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AppTable<ConfirmedBooking>(
              rows: rows,
              rowId: (b) => b.number,
              columns: bookingCrmColumns(_now, const <InvoiceDoc>[]),
            ),
          ),
        ),
      ));
      await t.pump();
    }

    /// The Status cell as the table lays it out: the fixed-width box.
    Finder cell() => find.ancestor(
        of: find.text('READY'),
        matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.width == 228 && w.height == null));

    /// The row of pills inside it.
    Finder pills() => find
        .ancestor(of: find.text('READY'), matching: find.byType(Row))
        .at(1);

    double natural(WidgetTester t, String label) => t
        .renderObject<RenderParagraph>(find.text(label))
        .getMaxIntrinsicWidth(double.infinity);

    testWidgets('the column is 228 wide and the booking shows both pills',
        (t) async {
      final col = bookingCrmColumns(_now, const <InvoiceDoc>[])
          .firstWhere((c) => c.id == 'stage');
      expect(col.width, 228);
      expect(done.isTravelReady, isTrue);
      expect(done.stage.label.toUpperCase(), 'TRAVEL COMPLETED');
    });

    // Measured, not counted. Inter is a proportional font: READY FOR
    // TRAVEL and TRAVEL COMPLETED are both sixteen letters and are six
    // pixels apart. So every stage is drawn beside READY with the real
    // font and each name must come out whole. A stage added later with
    // a name too wide for the column fails here, at normal text size,
    // at three common screen densities.
    for (final density in const [1.0, 1.25, 1.5]) {
      testWidgets('every stage is whole beside READY at the column\'s '
          'width (screen density $density)', (t) async {
        // A cancelled booking is never READY (audit 29, BOOKINGS-E12).
        final stages = [
          for (final s in BookingStage.values)
            if (s != BookingStage.cancelled) s,
        ];
        final rows = [
          for (final s in stages)
            ConfirmedBooking(
              number: 'MF-BKG-261210-1${s.index}',
              customerName: 'Bilal Ahmed',
              stage: s,
            ),
        ];
        expect(rows.every((b) => b.isTravelReady), isTrue);
        await pump(t, density: density, rows: rows);
        expect(t.takeException(), isNull);
        expect(find.text('READY'), findsNWidgets(rows.length));

        final room = 228 - 2 * AppSpace.sm;
        final pairs = <BookingStage, double>{};
        for (final s in stages) {
          final label = find.text(s.label.toUpperCase());
          expect(label, findsOneWidget, reason: s.label);
          final drawn = t.renderObject<RenderParagraph>(label);
          expect(drawn.size.width,
              moreOrLessEquals(natural(t, s.label.toUpperCase()),
                  epsilon: 0.01),
              reason: '${s.label} is cut short');
          expect(drawn.didExceedMaxLines, isFalse, reason: s.label);

          // The cell's own row: the stage pill, the gap, READY.
          final pair =
              find.ancestor(of: label, matching: find.byType(Row)).at(1);
          expect(t.widget<Row>(pair).children.length, 3, reason: s.label);
          pairs[s] = t.getSize(pair).width;
          expect(pairs[s], lessThanOrEqualTo(room), reason: s.label);
        }

        // The other tests in this group pump the widest pair. This is
        // what makes that true; if a new stage takes its place, pump
        // that one there and correct the comment on the column.
        for (final s in stages) {
          expect(pairs[s], lessThanOrEqualTo(pairs[done.stage]!),
              reason: '${s.label} beside READY is now the widest pair');
        }
      });
    }

    testWidgets('at normal text size both pills are whole and inside the '
        'cell: nothing overflows', (t) async {
      await pump(t);
      // No overflow is ignored in this file: a row of pills that ran
      // past its edge fails the test on this line.
      expect(t.takeException(), isNull);

      // The real Inter is in use. The test font would draw this label
      // about 170 px wide; Inter draws it near 108.
      final stage = natural(t, 'TRAVEL COMPLETED');
      expect(stage, greaterThan(95));
      expect(stage, lessThan(120));

      // Neither label is cut short.
      expect(t.getSize(find.text('TRAVEL COMPLETED')).width,
          moreOrLessEquals(stage, epsilon: 0.01));
      expect(t.getSize(find.text('READY')).width,
          moreOrLessEquals(natural(t, 'READY'), epsilon: 0.01));

      // The pair is as wide as it was measured, and ends where the
      // cell's own 8 px of clear space begins.
      expect(cell(), findsOneWidget);
      final box = t.getRect(cell());
      final row = t.getRect(pills());
      expect(box.width, 228);
      expect(row.width, greaterThan(211));
      expect(row.width, lessThanOrEqualTo(228 - 2 * AppSpace.sm));
      expect(row.left, box.left + AppSpace.sm);
      expect(row.right, lessThanOrEqualTo(box.right - AppSpace.sm));
    });

    for (final scale in const [1.1, 1.3, 2.0]) {
      testWidgets('at a browser text size of $scale the stage pill gives '
          'way and READY stays whole: nothing overflows', (t) async {
        await pump(t, textScale: scale);
        expect(t.takeException(), isNull);

        final box = t.getRect(cell());
        final row = t.getRect(pills());
        expect(row.right, lessThanOrEqualTo(box.right - AppSpace.sm));

        // READY is whole; the stage name ends in an ellipsis, on one
        // line, and is still there to read.
        expect(t.getSize(find.text('READY')).width,
            moreOrLessEquals(natural(t, 'READY'), epsilon: 0.01));
        final stage = find.text('TRAVEL COMPLETED');
        expect(t.getSize(stage).width,
            lessThan(natural(t, 'TRAVEL COMPLETED')));
        expect(t.getSize(stage).width, greaterThan(40));
        expect(t.getSize(stage).height,
            t.getSize(find.text('READY')).height);
      });
    }
  });
}
