/// The booking calendar, as events rather than bookings.
///
/// ── WHY A BOOKING IS NOT A CALENDAR ENTRY ──────────────────────────────
///
/// One Umrah booking is a departure, two hotel check-ins, two
/// check-outs, a visa decision, a ticketing time limit and six task due
/// dates — spread across seven weeks. Drawing it on the day it
/// "travels" hides every one of those, and the days that actually need
/// somebody's attention are precisely the ones with no departure on
/// them.
///
/// So the calendar is built from EVENTS, derived here and nowhere else,
/// and each carries the booking it came from so a click still opens the
/// whole thing.
///
/// The labels come from the [BookingSpec], not from a switch on the
/// service: a hotel's start is "Check-in", a flight's is "Departs", and
/// a service added next year gets correct calendar wording with no code
/// in this file.
library;

import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import 'booking_service_form.dart' show pickedClockShown;

/// What kind of thing is happening on this day.
///
/// Four, not nine — the calendar is scanned, not read, and a legend
/// with nine colours is a legend nobody learns.
enum BookingEventKind {
  /// A service begins: a departure, a check-in, a visa submission.
  serviceStart('start', 'Service starts'),

  /// A service ends: a return flight, a check-out.
  serviceEnd('end', 'Service ends'),

  /// A cliff. Miss it and something is lost.
  deadline('deadline', 'Deadline'),

  /// Work somebody has to do.
  task('task', 'Task due');

  const BookingEventKind(this.id, this.label);
  final String id;
  final String label;
}

/// One thing on one day.
class BookingEvent {
  const BookingEvent({
    required this.at,
    required this.kind,
    required this.title,
    required this.bookingNumber,
    required this.customerName,
    required this.tier,
    this.detail = '',
    this.tzLabel = 'PKT',
    this.done = false,
  });

  /// The grid places it by its LOCAL day.
  final DateTime at;
  final BookingEventKind kind;

  /// What is happening, in the service's own words.
  final String title;

  /// The supplier, the reference, whatever makes it identifiable.
  final String detail;

  final String bookingNumber;
  final String customerName;
  final AlertTier tier;

  /// The clock the instant was quoted in — load-bearing for deadlines,
  /// because Makkah is two hours behind Lahore.
  final String tzLabel;

  /// A task already done still appears, greyed. Removing it makes the
  /// week look emptier than it was and hides that the work happened.
  final bool done;

  /// The local calendar day this belongs on.
  DateTime get day {
    final l = at.toLocal();
    return DateTime(l.year, l.month, l.day);
  }
}

/// Every event one booking puts on the calendar.
///
/// A dormant booking (cancelled, on hold) contributes NOTHING. A
/// cancelled booking still drawing five departures is how a calendar
/// stops being believed.
List<BookingEvent> bookingEvents(ConfirmedBooking b, DateTime now) {
  if (!b.stage.alertsLive) return const [];
  final out = <BookingEvent>[];

  for (final c in b.components) {
    // A cancelled leg's dates are not this booking's travel — the
    // same line rollUp draws. Without it a cancelled hotel kept
    // drawing check-ins nobody was going to make.
    if (c.status == ComponentStatus.cancelled) continue;
    final spec = bookingSpecFor(c.kind);
    final who = [
      if (c.supplierName.isNotEmpty) c.supplierName,
      if (c.supplierRef.isNotEmpty) c.supplierRef,
    ].join(' · ');
    // A transfer or group ticket shows the hour the desk picked, the
    // same hour its service row and its voucher show, on whatever
    // device the calendar is read. A transfer's hour is the local time
    // of the pick-up place, so it is not labelled PKT.
    final at = pickedClockShown(c.kind, c.fields, c.startAt, c.endAt);
    final tz = c.kind == 'transport' ? 'local time' : c.tzLabel;
    if (at.start != null) {
      out.add(BookingEvent(
        at: at.start!,
        kind: BookingEventKind.serviceStart,
        title: '${spec.startLabel} — ${spec.label}',
        detail: who,
        bookingNumber: b.number,
        customerName: b.customerName,
        tzLabel: tz,
        // A service starting with the supplier not confirmed is the
        // event worth a colour. One that is confirmed is just a date.
        tier: c.isConfirmed ? AlertTier.watch : AlertTier.high,
      ));
    }
    if (at.end != null && spec.wantsEnd) {
      out.add(BookingEvent(
        at: at.end!,
        kind: BookingEventKind.serviceEnd,
        title: '${spec.endLabel} — ${spec.label}',
        detail: who,
        bookingNumber: b.number,
        customerName: b.customerName,
        tzLabel: tz,
        tier: AlertTier.watch,
      ));
    }
    for (final d in c.deadlines) {
      out.add(BookingEvent(
        // On the day and hour the supplier named, beside its clock.
        at: d.quoted ? d.shown : d.at,
        kind: BookingEventKind.deadline,
        title: d.kind.label,
        detail: [spec.label, if (d.note.isNotEmpty) d.note].join(' · '),
        bookingNumber: b.number,
        customerName: b.customerName,
        tzLabel: d.tzLabel,
        tier: d.tierAt(now),
      ));
    }
  }

  for (final t in b.tasks) {
    // A waived task is not work; it was explicitly decided against.
    if (t.state == TaskState.waived) continue;
    final due = t.dueAt;
    if (due == null) continue;
    out.add(BookingEvent(
      at: due,
      kind: BookingEventKind.task,
      title: t.title,
      detail: t.owner,
      bookingNumber: b.number,
      customerName: b.customerName,
      done: t.state == TaskState.done,
      tier: t.isOverdue(now)
          ? AlertTier.critical
          : (t.state == TaskState.done ? AlertTier.none : AlertTier.high),
    ));
  }

  return out;
}

/// Every event across every booking, earliest first.
List<BookingEvent> calendarEvents(
  List<ConfirmedBooking> bookings,
  DateTime now, {
  Set<BookingEventKind> kinds = const {},
}) {
  final out = <BookingEvent>[];
  for (final b in bookings) {
    for (final e in bookingEvents(b, now)) {
      if (kinds.isEmpty || kinds.contains(e.kind)) out.add(e);
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

/// Grouped by local day, for a grid.
Map<DateTime, List<BookingEvent>> eventsByDay(List<BookingEvent> events) {
  final out = <DateTime, List<BookingEvent>>{};
  for (final e in events) {
    (out[e.day] ??= <BookingEvent>[]).add(e);
  }
  return out;
}

/// The view the operator is looking at.
enum CalendarSpan {
  day('day', 'Day'),
  week('week', 'Week'),
  month('month', 'Month');

  const CalendarSpan(this.id, this.label);
  final String id;
  final String label;
}

/// The days a span covers, starting from the local day [anchor] sits in.
///
/// Weeks run Monday to Sunday: the Pakistani working week is Monday to
/// Saturday, and a Sunday-first grid splits it across two rows.
/// A month grid is padded to whole weeks so it is always a rectangle —
/// a ragged first row is the commonest calendar rendering bug.
List<DateTime> spanDays(CalendarSpan span, DateTime anchor) {
  final a = anchor.toLocal();
  final d0 = DateTime(a.year, a.month, a.day);
  switch (span) {
    case CalendarSpan.day:
      return [d0];
    case CalendarSpan.week:
      final start = d0.subtract(Duration(days: d0.weekday - 1));
      return [for (var i = 0; i < 7; i++) _addDays(start, i)];
    case CalendarSpan.month:
      final first = DateTime(a.year, a.month, 1);
      final start = first.subtract(Duration(days: first.weekday - 1));
      final nextMonth = DateTime(a.year, a.month + 1, 1);
      final days = <DateTime>[];
      var cur = start;
      // Whole weeks until the month is covered — 28 to 42 cells.
      while (cur.isBefore(nextMonth) || days.length % 7 != 0) {
        days.add(cur);
        cur = _addDays(cur, 1);
      }
      return days;
  }
}

/// Adds days without drifting across a DST boundary.
///
/// Pakistan does not currently observe DST, but this code also runs in
/// a browser set to a timezone that does, and `add(Duration(days: 1))`
/// on a 23-hour day lands on the same date twice.
DateTime _addDays(DateTime d, int n) =>
    DateTime(d.year, d.month, d.day + n);

/// Steps a span forward or backward.
DateTime shiftAnchor(CalendarSpan span, DateTime anchor, int by) {
  final a = anchor.toLocal();
  return switch (span) {
    CalendarSpan.day => DateTime(a.year, a.month, a.day + by),
    CalendarSpan.week => DateTime(a.year, a.month, a.day + by * 7),
    CalendarSpan.month => DateTime(a.year, a.month + by, 1),
  };
}

const kMonthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December',
];

const kDayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// What the header says the operator is looking at.
String spanTitle(CalendarSpan span, DateTime anchor) {
  final a = anchor.toLocal();
  switch (span) {
    case CalendarSpan.day:
      return '${kDayNames[a.weekday - 1]} ${a.day} '
          '${kMonthNames[a.month - 1]} ${a.year}';
    case CalendarSpan.week:
      final days = spanDays(span, anchor);
      final s = days.first, e = days.last;
      if (s.month == e.month) {
        return '${s.day}–${e.day} ${kMonthNames[s.month - 1]} ${s.year}';
      }
      return '${s.day} ${kMonthNames[s.month - 1]} – '
          '${e.day} ${kMonthNames[e.month - 1]} ${e.year}';
    case CalendarSpan.month:
      return '${kMonthNames[a.month - 1]} ${a.year}';
  }
}
