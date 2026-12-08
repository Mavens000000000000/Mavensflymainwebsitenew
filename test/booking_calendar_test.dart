// A calendar that draws bookings hides the days that matter.
//
// One Umrah booking is a departure, two check-ins, two check-outs, a
// visa decision, a ticketing limit and six task due dates spread over
// seven weeks. Drawn on "its" travel date, six of those eight weeks
// look empty — and the empty-looking weeks are where the work is.
//
// So these assert the derivation, not the paint: what becomes an event,
// what deliberately does not, and that a month grid is always a
// rectangle of whole Monday-first weeks.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/booking_calendar.dart';

final now = DateTime.utc(2026, 8, 22, 9);

BookingComponent comp({
  String id = 'c1',
  String kind = 'flight',
  ComponentStatus status = ComponentStatus.confirmed,
  String ref = 'PNR1',
  int? startsInDays,
  int? endsInDays,
  List<BookingDeadline> deadlines = const [],
}) =>
    BookingComponent(
      id: id,
      kind: kind,
      status: status,
      supplierRef: ref,
      supplierName: 'PIA',
      startAt:
          startsInDays == null ? null : now.add(Duration(days: startsInDays)),
      endAt: endsInDays == null ? null : now.add(Duration(days: endsInDays)),
      deadlines: deadlines,
    );

ConfirmedBooking bk({
  String number = 'MF-BKG-1',
  BookingStage stage = BookingStage.confirmed,
  List<BookingComponent> components = const [],
  List<BookingTask> tasks = const [],
}) =>
    ConfirmedBooking(
      number: number,
      stage: stage,
      dept: 'ticketing',
      customerName: 'Ayesha Khan',
      components: components.isEmpty ? [comp()] : components,
      tasks: tasks,
      createdAt: now,
    ).rollUp(now: now);

void main() {
  group('one booking is many days', () {
    test('an Umrah booking puts every leg on the calendar', () {
      final b = bk(components: [
        comp(id: 'f', kind: 'flight', startsInDays: 30, endsInDays: 44,
            deadlines: [
              BookingDeadline(
                  kind: DeadlineKind.ticketing,
                  at: now.add(const Duration(days: 3))),
            ]),
        comp(id: 'h1', kind: 'hotel', startsInDays: 30, endsInDays: 35),
        comp(id: 'h2', kind: 'hotel', startsInDays: 35, endsInDays: 44),
        comp(id: 'v', kind: 'visa', startsInDays: 10),
      ]);
      final events = bookingEvents(b, now);
      // 4 starts + 3 ends (visa has no end) + 1 deadline.
      expect(events.length, 8);
      final days = events.map((e) => e.day).toSet();
      expect(days.length, greaterThan(4),
          reason: 'drawn on one day, this booking would hide six weeks '
              'of work');
    });

    test('the wording comes from the SPEC, not from a switch', () {
      final b = bk(components: [
        comp(id: 'h', kind: 'hotel', startsInDays: 2, endsInDays: 6),
        comp(id: 'f', kind: 'flight', startsInDays: 2, endsInDays: 9),
      ]);
      final titles = bookingEvents(b, now).map((e) => e.title).toList();
      expect(titles, contains('Check-in — Hotel'));
      expect(titles, contains('Check-out — Hotel'));
      expect(titles, contains('Departs — Air ticket'));
      expect(titles, contains('Returns — Air ticket'));
    });

    test('a service with no end date produces no end event', () {
      final b = bk(components: [
        comp(kind: 'visa', startsInDays: 4, endsInDays: 20),
      ]);
      final kinds =
          bookingEvents(b, now).map((e) => e.kind).toSet();
      expect(kinds, {BookingEventKind.serviceStart});
    });

    test('deadlines and tasks are their own events', () {
      final b = bk(
        components: [
          comp(startsInDays: 20, deadlines: [
            BookingDeadline(
                kind: DeadlineKind.freeCancel,
                at: now.add(const Duration(days: 5)),
                tzLabel: 'AST'),
          ]),
        ],
        tasks: [
          BookingTask(
              code: 'issue',
              title: 'Ticket issued',
              dueAt: now.add(const Duration(days: 2))),
        ],
      );
      final events = bookingEvents(b, now);
      final deadline = events
          .firstWhere((e) => e.kind == BookingEventKind.deadline);
      expect(deadline.title, 'Free cancellation ends');
      expect(deadline.tzLabel, 'AST',
          reason: 'the clock it was quoted in is load-bearing — a '
              'Makkah deadline is two hours before it reads in Lahore');
      expect(
          events.where((e) => e.kind == BookingEventKind.task).length, 1);
    });

    test('every event carries the booking it came from', () {
      final b = bk(number: 'MF-BKG-77', components: [
        comp(startsInDays: 3, endsInDays: 9),
      ]);
      for (final e in bookingEvents(b, now)) {
        expect(e.bookingNumber, 'MF-BKG-77');
        expect(e.customerName, 'Ayesha Khan');
      }
    });
  });

  group('what the calendar refuses to draw', () {
    test('a cancelled booking contributes nothing', () {
      for (final stage in [BookingStage.cancelled, BookingStage.onHold]) {
        final b = bk(stage: stage, components: [
          comp(startsInDays: 3, endsInDays: 9, deadlines: [
            BookingDeadline(
                kind: DeadlineKind.ticketing,
                at: now.add(const Duration(days: 1))),
          ]),
        ]);
        expect(bookingEvents(b, now), isEmpty, reason: stage.id);
      }
    });

    test('a waived task is not work and does not appear', () {
      final b = bk(tasks: [
        BookingTask(
            code: 'nusuk',
            title: 'Housing documented on Nusuk',
            state: TaskState.waived,
            waivedReason: 'own arrangement',
            dueAt: now.add(const Duration(days: 1))),
      ]);
      expect(
          bookingEvents(b, now)
              .where((e) => e.kind == BookingEventKind.task),
          isEmpty);
    });

    test('but a DONE task still appears, struck through', () {
      // Removing it makes the week look emptier than it was and hides
      // that the work happened at all.
      final b = bk(tasks: [
        BookingTask(
            code: 'issue',
            title: 'Ticket issued',
            state: TaskState.done,
            doneAt: now,
            dueAt: now.add(const Duration(days: 1))),
      ]);
      final e = bookingEvents(b, now)
          .firstWhere((e) => e.kind == BookingEventKind.task);
      expect(e.done, isTrue);
      expect(e.tier, AlertTier.none);
    });

    test('a task with no due date has no day to sit on', () {
      final b = bk(tasks: [
        BookingTask(code: 'x', title: 'Something', dueAt: null),
      ]);
      expect(
          bookingEvents(b, now)
              .where((e) => e.kind == BookingEventKind.task),
          isEmpty);
    });
  });

  group('urgency is a function of the clock', () {
    test('an unconfirmed service start is louder than a confirmed one',
        () {
      final confirmed = bookingEvents(
          bk(components: [comp(startsInDays: 5)]), now).first;
      final pending = bookingEvents(
          bk(components: [
            comp(startsInDays: 5, ref: '', status: ComponentStatus.requested)
          ]),
          now).first;
      expect(confirmed.tier, AlertTier.watch);
      expect(pending.tier, AlertTier.high);
    });

    test('an overdue task is critical', () {
      final b = bk(tasks: [
        BookingTask(
            code: 'issue',
            title: 'Ticket issued',
            dueAt: now.subtract(const Duration(days: 1))),
      ]);
      expect(
          bookingEvents(b, now)
              .firstWhere((e) => e.kind == BookingEventKind.task)
              .tier,
          AlertTier.critical);
    });

    test('a passed deadline is critical and a distant one is not', () {
      final b = bk(components: [
        comp(deadlines: [
          BookingDeadline(
              kind: DeadlineKind.ticketing,
              at: now.subtract(const Duration(hours: 2))),
          BookingDeadline(
              kind: DeadlineKind.payment,
              at: now.add(const Duration(days: 40))),
        ]),
      ]);
      final tiers = bookingEvents(b, now)
          .where((e) => e.kind == BookingEventKind.deadline)
          .map((e) => e.tier)
          .toList();
      expect(tiers, containsAll([AlertTier.critical, AlertTier.watch]));
    });
  });

  group('the whole book, grouped', () {
    test('events come back in time order across bookings', () {
      final all = [
        bk(number: 'B1', components: [comp(startsInDays: 20)]),
        bk(number: 'B2', components: [comp(startsInDays: 2)]),
        bk(number: 'B3', components: [comp(startsInDays: 9)]),
      ];
      final events = calendarEvents(all, now);
      for (var i = 1; i < events.length; i++) {
        expect(events[i - 1].at.isAfter(events[i].at), isFalse);
      }
      expect(events.first.bookingNumber, 'B2');
    });

    test('a kind filter narrows without reordering', () {
      final all = [
        bk(components: [
          comp(startsInDays: 3, endsInDays: 8, deadlines: [
            BookingDeadline(
                kind: DeadlineKind.ticketing,
                at: now.add(const Duration(days: 1))),
          ]),
        ]),
      ];
      final only = calendarEvents(all, now,
          kinds: {BookingEventKind.deadline});
      expect(only.length, 1);
      expect(only.single.kind, BookingEventKind.deadline);
      expect(calendarEvents(all, now, kinds: const {}).length, 3,
          reason: 'an empty filter means everything, not nothing');
    });

    test('grouping by day keeps every event', () {
      final all = [
        bk(number: 'B1', components: [comp(startsInDays: 3, endsInDays: 3)]),
        bk(number: 'B2', components: [comp(startsInDays: 3)]),
      ];
      final events = calendarEvents(all, now);
      final byDay = eventsByDay(events);
      expect(byDay.values.expand((e) => e).length, events.length);
    });
  });

  group('the grid is always a rectangle', () {
    test('a month is whole Monday-first weeks', () {
      for (var m = 1; m <= 12; m++) {
        final days = spanDays(CalendarSpan.month, DateTime(2026, m, 15));
        expect(days.length % 7, 0, reason: 'month $m is ragged');
        expect(days.first.weekday, DateTime.monday, reason: 'month $m');
        expect(days.last.weekday, DateTime.sunday, reason: 'month $m');
        expect(days.length, inInclusiveRange(28, 42));
      }
    });

    test('and it contains every day of the month it names', () {
      final days = spanDays(CalendarSpan.month, DateTime(2026, 2, 10));
      final feb = days.where((d) => d.month == 2).length;
      expect(feb, 28);
    });

    test('a week is seven days starting Monday, whatever day you ask on',
        () {
      for (var d = 17; d <= 23; d++) {
        final days = spanDays(CalendarSpan.week, DateTime(2026, 8, d));
        expect(days.length, 7);
        expect(days.first, DateTime(2026, 8, 17));
        expect(days.last, DateTime(2026, 8, 23));
      }
    });

    test('a day is one day', () {
      expect(spanDays(CalendarSpan.day, DateTime(2026, 8, 22, 17)),
          [DateTime(2026, 8, 22)]);
    });

    test('stepping a month never lands on the 31st of February', () {
      var a = DateTime(2026, 1, 31);
      for (var i = 0; i < 14; i++) {
        a = shiftAnchor(CalendarSpan.month, a, 1);
        expect(spanTitle(CalendarSpan.month, a).contains('Invalid'), isFalse);
      }
      expect(spanTitle(CalendarSpan.month, a), 'March 2027');
    });

    test('stepping a week moves exactly seven days', () {
      final a = shiftAnchor(CalendarSpan.week, DateTime(2026, 8, 22), 1);
      expect(a, DateTime(2026, 8, 29));
      expect(shiftAnchor(CalendarSpan.week, DateTime(2026, 8, 22), -1),
          DateTime(2026, 8, 15));
    });

    test('the header says what you are looking at', () {
      expect(spanTitle(CalendarSpan.month, DateTime(2026, 8, 22)),
          'August 2026');
      expect(spanTitle(CalendarSpan.week, DateTime(2026, 8, 22)),
          '17–23 August 2026');
      expect(spanTitle(CalendarSpan.day, DateTime(2026, 8, 22)),
          'Sat 22 August 2026');
    });

    test('a week spanning two months names both', () {
      expect(spanTitle(CalendarSpan.week, DateTime(2026, 9, 1)),
          '31 August – 6 September 2026');
    });
  });

  group('the view uses the derivation and nothing else', () {
    final view = File('lib/features/admin/booking_calendar_view.dart')
        .readAsStringSync();
    final list =
        File('lib/features/admin/admin_booking_crm.dart').readAsStringSync();

    test('the widget derives no event of its own', () {
      expect(view.contains('calendarEvents('), isTrue);
      for (final own in ['.deadlines', '.tasks', 'startAt', 'endAt']) {
        expect(view.contains(own), isFalse,
            reason: 'the view reaches into a booking for $own — two '
                'derivations is how a month and a week come to disagree');
      }
    });

    test('month and week are the same grid', () {
      expect('_grid('.allMatches(view).length, 2,
          reason: 'one definition, one call site');
    });

    // The screen builds the calendar in exactly one place, and hands it
    // `mine`. Since the layout restructure of 5 Dec the call also
    // carries the Add booking callback, so it no longer sits on one
    // line: the pattern reads across the line break, and still refuses
    // any other list in that argument.
    final drawsMine = RegExp(r'BookingCalendar\(\s*bookings:\s*mine\s*[,)]');

    test('the calendar is reachable from the Booking CRM', () {
      expect('BookingCalendar('.allMatches(list).length, 1);
      expect(drawsMine.hasMatch(list), isTrue);
      // The way in is the List | Calendar switch in the toolbar (it was
      // a segmented button with `label: Text('Calendar')` before the
      // console's own SegmentedFilter replaced it). The option has to
      // exist, pressing it has to set the flag, and the flag has to be
      // what draws the calendar: any one of the three missing and the
      // calendar is on the screen's source but not on the screen.
      expect(list.contains("SegmentedOption('Calendar')"), isTrue);
      expect(
          list.contains(
              'onChanged: (i) => setState(() => _calendar = i == 1)'),
          isTrue);
      expect(
          RegExp(r'if \(_calendar\)\s*Expanded\(\s*child:\s*BookingCalendar\(')
              .hasMatch(list),
          isTrue);
    });

    test('it draws the department-scoped list, not the raw stream', () {
      expect('BookingCalendar('.allMatches(list).length, 1);
      expect(drawsMine.hasMatch(list), isTrue);
      // And `mine` is the department-scoped list, not a name that could
      // be pointed at the whole collection.
      expect(list.contains('final mine = ref.watch(myBookingsProvider);'),
          isTrue);
      expect(view.contains('confirmedBookingsProvider'), isFalse);
    });

    test('clicking an event opens the booking', () {
      expect('showBookingDetail('.allMatches(view).length, 2);
    });
  });
}
