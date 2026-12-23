/// Every Hotel check-ins rule that is not a widget: how a stay's step is
/// derived, its flags, the four lists and their groups, the four figures,
/// the button on each stay and the presses it offers (design sections
/// 2.3, 2.4, 3.6, 3.7).
///
/// Pure: no Flutter widget, no Firestore. Days are Pakistan calendar
/// days, as the voucher and the register print a stay.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../../data/models/booking_crm.dart';
import '../booking_line_changes.dart';
import 'ops_model.dart';
import 'ops_time.dart';
import 'trip_logic.dart' show OpsFigure;

/// What the server keeps beside a stay an invoice lists
/// (functions/invoice-stays.js). The console reads it, never writes it.
@immutable
class StayLink {
  const StayLink({
    this.invoice = '',
    this.doc = '',
    this.gone = '',
    this.by = '',
    this.kept = '',
    this.twin = '',
    this.says = const {},
  });

  /// The invoice's number, and its document.
  final String invoice, doc;

  /// Why the invoice no longer has this stay: `removed`, `cancelled`,
  /// `deleted` or `moved`; '' while it has it.
  final String gone;

  /// `sync` when the server cancelled the stay itself.
  final String by;

  /// `desk` or `bill`: why the server left the stay standing.
  final String kept;

  /// The service this one is a second record of.
  final String twin;

  /// What the invoice says and the booking does not, by the field names
  /// of booking_line_changes.dart.
  final Map<String, String> says;

  /// Never throws: anything that is not the server's map is nothing.
  static StayLink? of(ConfirmedBooking b, String lineId) {
    final m = b.invoiceStays[lineId];
    if (m is! Map) return null;
    String text(String key) =>
        switch (m[key]) { final String s => s.trim(), _ => '' };
    final says = m['says'];
    return StayLink(
      invoice: text('invoice'),
      doc: text('doc'),
      gone: text('gone'),
      by: text('by'),
      kept: text('kept'),
      twin: text('twin'),
      says: {
        if (says is Map)
          for (final e in says.entries) '${e.key}': '${e.value ?? ''}'.trim(),
      },
    );
  }

  /// `Taken off invoice MF-INV-…`: which way the stay left its invoice.
  String get goneWords => switch (gone) {
        'cancelled' => 'Invoice $invoice was cancelled',
        'deleted' => 'Invoice $invoice was deleted',
        'moved' => 'This sale is on another booking',
        _ => 'Taken off invoice $invoice',
      };
}

/// One stay (a hotel line with a check-in day) as the board shows it.
@immutable
class StayView {
  const StayView({
    required this.booking,
    required this.line,
    required this.ops,
    required this.step,
    required this.checkIn,
    this.checkOut,
    this.nights,
    this.guests,
    this.guest = '',
    this.hotel = '',
    this.city = '',
    this.room = '',
    this.mealPlan = '',
    this.confirmation = '',
    this.supplier = '',
    this.supplierPill = '',
    this.bookingPill = '',
    this.reasonTitle = '',
    this.reasonText = '',
    this.rescheduledFrom,
    this.link,
    this.guestNames = const [],
    this.partyName = '',
    this.partyLine = '',
    this.isAgent = false,
    this.country = '',
    this.occupancy = '',
    this.invoice = '',
    this.mismatch = '',
  });

  final ConfirmedBooking booking;
  final BookingComponent line;
  final LineOps ops;
  final StayStep step;
  final OpsDay checkIn;
  final OpsDay? checkOut;
  final int? nights, guests;

  /// The first guest's name, else the customer's.
  final String guest;

  /// `Triple × 1`, `Room × 2`, `Triple`, or '' when neither is recorded.
  final String hotel, city, room, mealPlan, confirmation, supplier;

  /// `SUPPLIER: DRAFT` or `SUPPLIER: WAITLISTED` only (S22), else ''.
  final String supplierPill;

  /// `BOOKING ON HOLD`, `BOOKING COMPLETED`, `BOOKING CANCELLED`, or ''.
  final String bookingPill;

  /// `No-show`, `Left early`, `Cancelled`, `Booking cancelled` or
  /// `Declined` (else ''), and the recorded reason ('' when none).
  final String reasonTitle, reasonText;

  /// A stored step ignored because it was marked for another check-in
  /// day (C14).
  final ({StayStep step, OpsDay day})? rescheduledFrom;

  /// What the server keeps beside a stay that is on an invoice, or null.
  final StayLink? link;

  /// Everybody staying, names only: never a passport number.
  final List<String> guestNames;

  /// The agency or the customer the stay is sold to, and the line under
  /// the guest: `Agent: …`, `Customer: …`, or '' when it is the guest.
  final String partyName, partyLine;
  final bool isAgent;

  final String country;

  /// `4 adults, 1 child`, `5 guests` when nobody was counted by age, or
  /// ''.
  final String occupancy;

  /// The invoice's number, '' while there is none.
  final String invoice;

  /// How the stay and its invoice disagree, in words; '' when they do
  /// not. Only a stay that stands (not cancelled, not declined) can.
  final String mismatch;

  String get key => '${booking.number}#${line.id}';
}

/// The stay's step (design 2.3), first match wins.
StayStep deriveStayStep(
    ConfirmedBooking b, BookingComponent line, LineOps ops) {
  if (b.stage == BookingStage.cancelled) return StayStep.cancelled;
  if (line.status == ComponentStatus.cancelled) return StayStep.cancelled;
  if (line.status == ComponentStatus.declined) return StayStep.declined;
  if (kStayOpsStatuses.contains(ops.status) &&
      ops.markedOn(stayDays(line).checkIn)) {
    return StayStep.byId(ops.status)!;
  }
  if (line.status == ComponentStatus.confirmed) return StayStep.confirmed;
  return StayStep.reserved;
}

String _text(Object? v) => '${v ?? ''}'.trim();

int _count(Object? v) {
  final n = v is num ? v.toInt() : int.tryParse(_text(v));
  return n != null && n > 0 ? n : 0;
}

/// The services an invoice itself made (functions/invoice-stays.js).
final _madeByInvoice = RegExp(r'^(inv|trvH)\d+$');

/// `4 adults, 1 child`; [pax] speaks only when nobody is counted by age.
String _occupancy(Map<String, dynamic> f, int pax) {
  final byAge = [
    for (final (key, one, many) in const [
      ('adults', 'adult', 'adults'),
      ('children', 'child', 'children'),
      ('infants', 'infant', 'infants'),
    ])
      if (_count(f[key]) case final n when n > 0) '$n ${n == 1 ? one : many}',
  ];
  if (byAge.isNotEmpty) return byAge.join(', ');
  return pax <= 0 ? '' : (pax == 1 ? '1 guest' : '$pax guests');
}

/// The same person, however he is typed.
bool _sameName(String a, String b) {
  String plain(String v) => v.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return plain(a) == plain(b);
}

/// Whether [line] already says what the invoice says about [field].
bool _agrees(BookingComponent line, String field, String said) {
  if (field == 'travellers') {
    String names(Object? v) => guestNamesIn(v).join('\n').toLowerCase();
    return names(line.fields[field]) == names(said);
  }
  return sameStayFact(
      field, stayFact(line, field).toLowerCase(), said.toLowerCase());
}

/// The words of the flag, '' when the stay and its invoice agree.
String _mismatchOf(BookingComponent line, StayStep step, StayLink? link) {
  if (link == null ||
      step == StayStep.cancelled ||
      step == StayStep.declined) {
    return '';
  }
  if (link.gone.isNotEmpty) return link.goneWords;
  final said = <String>[];
  for (final MapEntry(key: field, value: word) in kStayFactWords.entries) {
    final value = link.says[field] ?? '';
    if (value.isEmpty || _agrees(line, field, value)) continue;
    final names = field == 'travellers' ? guestNamesIn(value) : const <String>[];
    said.add('${word.toLowerCase()} '
        '${names.length > 2 ? '${names.first} +${names.length - 1} more' : stayFactValue(field, value)}');
  }
  return said.isEmpty
      ? ''
      : 'Invoice ${link.invoice} now says: ${said.join(' · ')}';
}

/// The stay [line] of [b], or null when it has no check-in day.
StayView? _stayViewOf(ConfirmedBooking b, BookingComponent line) {
  final days = stayDays(line);
  final checkIn = days.checkIn;
  if (checkIn == null) return null;
  final checkOut = days.checkOut;
  final ops = LineOps.of(b, line.id);
  final step = deriveStayStep(b, line, ops);
  final f = line.fields;
  final people = _count(f['adults']) + _count(f['children']);
  final roomType = _text(f['roomType']);
  final rooms = _count(f['rooms']);
  final room = roomType.isNotEmpty
      ? (rooms > 0 ? '$roomType × $rooms' : roomType)
      : (rooms > 0 ? 'Room × $rooms' : '');
  final hotelName = _text(f['hotelName']);

  final typed = guestNamesIn(f['travellers']);
  final names = typed.isNotEmpty
      ? typed
      : [for (final p in b.pilgrims) ...guestNamesIn(p.name)];
  final party = b.customerName.trim();
  final guest = names.isEmpty ? party : names.first;
  final link = StayLink.of(b, line.id);

  ({StayStep step, OpsDay day})? rescheduled;
  final storedDay = ops.day;
  if (kStayOpsStatuses.contains(ops.status) &&
      !ops.markedOn(checkIn) &&
      storedDay != null &&
      step != StayStep.cancelled &&
      step != StayStep.declined) {
    rescheduled = (step: StayStep.byId(ops.status)!, day: storedDay);
  }

  final lastIsCancel = ops.lastChange?.action == 'cancel';
  final (reasonTitle, reasonText) = switch (step) {
    StayStep.cancelled when b.stage == BookingStage.cancelled =>
      ('Booking cancelled', b.cancellation.reason.trim()),
    StayStep.cancelled => (
        'Cancelled',
        lastIsCancel
            ? ops.reason.trim()
            : link?.by != 'sync'
                ? ''
                : link!.twin.isNotEmpty
                    ? 'A second record of the same stay'
                    : link.goneWords,
      ),
    StayStep.noShow => ('No-show', ops.reason.trim()),
    StayStep.leftEarly => ('Left early', ops.reason.trim()),
    StayStep.declined => ('Declined', ''),
    _ => ('', ''),
  };

  return StayView(
    booking: b,
    line: line,
    ops: ops,
    step: step,
    checkIn: checkIn,
    checkOut: checkOut,
    nights: checkOut == null ? null : checkIn.daysUntil(checkOut),
    guests: people > 0 ? people : (line.pax > 0 ? line.pax : null),
    guest: guest,
    hotel: hotelName.isNotEmpty ? hotelName : line.supplierName.trim(),
    city: _text(f['city']),
    room: room,
    mealPlan: _text(f['mealPlan']),
    confirmation: line.supplierRef.trim(),
    supplier: line.supplierName.trim(),
    supplierPill: switch (line.status) {
      // An invoice's stay starts as a draft: nobody was asked yet, and
      // the pill would sit on every one of them.
      ComponentStatus.draft when !_madeByInvoice.hasMatch(line.id) =>
        'SUPPLIER: DRAFT',
      ComponentStatus.waitlisted => 'SUPPLIER: WAITLISTED',
      _ => '',
    },
    bookingPill: switch (b.stage) {
      BookingStage.onHold => 'BOOKING ON HOLD',
      BookingStage.completed => 'BOOKING COMPLETED',
      BookingStage.cancelled => 'BOOKING CANCELLED',
      _ => '',
    },
    reasonTitle: reasonTitle,
    reasonText: reasonText,
    rescheduledFrom: rescheduled,
    link: link,
    guestNames: names,
    partyName: party,
    partyLine: party.isEmpty
        ? ''
        : b.isB2b
            ? 'Agent: $party'
            : _sameName(party, guest)
                ? ''
                : 'Customer: $party',
    isAgent: b.isB2b,
    country: _text(f['country']),
    occupancy: _occupancy(f, line.pax),
    invoice: switch (link?.invoice ?? '') {
      '' => b.invoiceNumber.trim(),
      final number => number,
    },
    mismatch: _mismatchOf(line, step, link),
  );
}

/// Whether [c] only repeats a stay that is on the board itself: the
/// server knows it for a second record of that one, both check in on the
/// same day, and nobody marked this one. When in doubt both rows show.
bool _repeats(ConfirmedBooking b, BookingComponent c) {
  final twin = StayLink.of(b, c.id)?.twin ?? '';
  if (twin.isEmpty ||
      c.status == ComponentStatus.cancelled ||
      LineOps.of(b, c.id).statusText.isNotEmpty) {
    return false;
  }
  final day = stayDays(c).checkIn;
  return day != null &&
      b.components.any((x) =>
          x.id == twin &&
          x.kind == 'hotel' &&
          x.status != ComponentStatus.cancelled &&
          x.status != ComponentStatus.declined &&
          stayDays(x).checkIn == day);
}

/// Every hotel line of [bookings] that has a check-in day, once.
List<StayView> allStays(Iterable<ConfirmedBooking> bookings) => [
      for (final b in bookings)
        for (final c in b.components)
          if (c.kind == 'hotel' && !_repeats(b, c)) ?_stayViewOf(b, c),
    ];

/// Hotel lines on live bookings that have no check-in date, so no day
/// shows them (5.8).
int undatedStayCount(Iterable<ConfirmedBooking> bookings) {
  var n = 0;
  for (final b in bookings) {
    if (!b.stage.alertsLive) continue;
    for (final c in b.components) {
      if (c.kind != 'hotel') continue;
      if (c.status == ComponentStatus.cancelled ||
          c.status == ComponentStatus.declined) {
        continue;
      }
      // A second record of another stay is no stay without a date.
      if (StayLink.of(b, c.id)?.twin.isNotEmpty ?? false) continue;
      if (stayDays(c).checkIn == null) n++;
    }
  }
  return n;
}

/// The flags of one stay, relative to today whatever day is chosen.
@immutable
class StayFlags {
  const StayFlags({
    this.notMarkedArrival = false,
    this.notMarkedDeparture = false,
    this.noConfirmation = false,
    this.overdue = false,
    this.flagText,
  });

  final bool notMarkedArrival, notMarkedDeparture, noConfirmation;

  /// Not marked AND past 03:00 PKT of the next day (data C9).
  final bool overdue;

  /// The not-marked text of 3.6.3, null when none.
  final String? flagText;

  /// The amber edge (table) or outline (card).
  bool get flagged => overdue || noConfirmation;

  /// A not-marked stay before 03:00 PKT carries the same text in grey.
  bool get flagIsAmber => overdue;
}

bool _notMarkedArrival(StayView s, OpsDay todayPk) =>
    s.step.notMarked && s.checkIn < todayPk;

bool _notMarkedDeparture(StayView s, OpsDay todayPk) {
  final out = s.checkOut;
  return s.step == StayStep.checkedIn && out != null && out < todayPk;
}

bool _noConfirmation(StayView s) =>
    s.confirmation.isEmpty &&
    s.step != StayStep.cancelled &&
    s.step != StayStep.declined;

/// The flags of 3.6.3. [alarmDay] is `alarmDay(now)`: the Pakistan date
/// three hours ago.
StayFlags stayFlags(StayView s,
    {required OpsDay todayPk, required OpsDay alarmDay}) {
  final arrival = _notMarkedArrival(s, todayPk);
  final departure = _notMarkedDeparture(s, todayPk);
  final out = s.checkOut;
  final overdue = (arrival && s.checkIn < alarmDay) ||
      (departure && out != null && out < alarmDay);
  String? text;
  if (arrival) {
    text = s.checkIn == todayPk.addDays(-1)
        ? 'Not marked: was due yesterday'
        : 'Not marked: was due on ${shortDate(s.checkIn)}';
  } else if (departure) {
    text = out == todayPk.addDays(-1)
        ? 'Not marked: was due to leave yesterday'
        : 'Not marked: was due to leave on ${shortDate(out!)}';
  }
  return StayFlags(
    notMarkedArrival: arrival,
    notMarkedDeparture: departure,
    noConfirmation: _noConfirmation(s),
    overdue: overdue,
    flagText: text,
  );
}

/// The four lists of the Hotel board.
enum StayTab { arrivals, inHouse, departures, all }

/// The heading of the guests who left on an earlier day and stay on the
/// board with their tag.
const kReturnedGroup = 'Checked out — returned';

/// A titled group of stays inside a list.
@immutable
class StayGroup {
  const StayGroup(this.title, this.stays);
  final String title;
  final List<StayView> stays;
}

bool _closed(StayView s) => s.step.isClosed;

/// A stay that checked in and has gone back: checked out, or left
/// early. Its card stays on the board with its tag (owner, 22 Dec) —
/// a status update must never make the stay disappear.
bool _returned(StayView s) =>
    s.step == StayStep.checkedOut || s.step == StayStep.leftEarly;

/// The day a returned stay actually left.
OpsDay _leftDay(StayView s) => s.ops.leftOn ?? s.checkOut ?? s.checkIn;

int _byLeftDay(StayView a, StayView b) {
  final r = _leftDay(b).compareTo(_leftDay(a)); // most recent first
  return r != 0 ? r : _byPlace(a, b);
}

bool _touches(StayView s, OpsDay d) {
  final out = s.checkOut;
  return s.checkIn <= d && (out == null ? s.checkIn == d : d <= out);
}

int _byPlace(StayView a, StayView b) {
  int c(String x, String y) => x.toLowerCase().compareTo(y.toLowerCase());
  var r = c(a.city, b.city);
  if (r != 0) return r;
  r = c(a.hotel, b.hotel);
  if (r != 0) return r;
  r = c(a.guest, b.guest);
  if (r != 0) return r;
  r = a.booking.number.compareTo(b.booking.number);
  return r != 0 ? r : a.line.id.compareTo(b.line.id);
}

/// City, hotel, guest, booking: the board's order inside a day, for the
/// List too.
int compareStayPlace(StayView a, StayView b) => _byPlace(a, b);

/// The day a not-marked stay is late from: its check-in, or its
/// check-out for a departure.
OpsDay _lateDay(StayView s, OpsDay todayPk) =>
    _notMarkedArrival(s, todayPk) ? s.checkIn : (s.checkOut ?? s.checkIn);

int _byLateDay(StayView a, StayView b, OpsDay todayPk) {
  final r = _lateDay(a, todayPk).compareTo(_lateDay(b, todayPk));
  return r != 0 ? r : _byPlace(a, b);
}

int _arrivingRank(StayView s) {
  if (s.step.notMarked) return s.confirmation.isEmpty ? 0 : 1;
  return 2;
}

int _byArriving(StayView a, StayView b) {
  final ra = _arrivingRank(a), rb = _arrivingRank(b);
  if (ra != rb) return ra.compareTo(rb);
  if (ra == 2) {
    final ta = a.ops.statusAt, tb = b.ops.statusAt;
    if (ta != null || tb != null) {
      if (ta == null) return 1;
      if (tb == null) return -1;
      final c = ta.compareTo(tb);
      if (c != 0) return c;
    }
  }
  return _byPlace(a, b);
}

int _byLeaving(StayView a, StayView b) {
  final ra = a.step.notMarked ? 0 : 1, rb = b.step.notMarked ? 0 : 1;
  return ra != rb ? ra.compareTo(rb) : _byPlace(a, b);
}

/// Whether the band counts [s] on its check-in day, and on its check-out
/// day.
bool countsArriving(StayView s) =>
    s.step != StayStep.cancelled && s.step != StayStep.declined;
bool countsLeaving(StayView s) =>
    countsArriving(s) && s.step != StayStep.noShow;

/// The stays the band's `Arriving`, `In house` and `Leaving` figures
/// count for a day, in the board's order. The List's groups are these
/// same stays, so a figure and its list can never disagree.
List<StayView> arrivingOn(List<StayView> stays, OpsDay day) => [
      for (final s in stays)
        if (s.checkIn == day && countsArriving(s)) s,
    ]..sort(_byArriving);

List<StayView> inHouseOn(List<StayView> stays,
        {required OpsDay day, required OpsDay todayPk}) =>
    [
      for (final g
          in stayGroups(stays, StayTab.inHouse, day: day, todayPk: todayPk))
        ...g.stays,
    ];

List<StayView> leavingOn(List<StayView> stays, OpsDay day) => [
      for (final s in stays)
        if (s.checkOut == day && countsLeaving(s)) s,
    ]..sort(_byLeaving);

/// The groups of one list for day [day] (3.6.4), each in its order;
/// empty groups are left out.
List<StayGroup> stayGroups(List<StayView> stays, StayTab tab,
    {required OpsDay day, required OpsDay todayPk}) {
  final isToday = day == todayPk;
  final words = dayWords(day, todayPk);
  List<StayView> sorted(Iterable<StayView> xs,
          int Function(StayView a, StayView b) by) =>
      [...xs]..sort(by);
  int late(StayView a, StayView b) => _byLateDay(a, b, todayPk);
  final groups = <StayGroup>[];
  void add(String title, List<StayView> xs) {
    if (xs.isNotEmpty) groups.add(StayGroup(title, xs));
  }

  switch (tab) {
    case StayTab.arrivals:
      if (isToday) {
        add('Not marked from an earlier day',
            sorted(stays.where((s) => _notMarkedArrival(s, todayPk)), late));
      }
      add('Arriving $words',
          sorted(stays.where((s) => s.checkIn == day && !_closed(s)),
              _byArriving));
      add('No-show or cancelled',
          sorted(stays.where((s) => s.checkIn == day && _closed(s)), _byPlace));
    case StayTab.inHouse:
      if (isToday) {
        final inHouse = [
          for (final s in stays)
            if (s.step == StayStep.checkedIn) s,
        ];
        add('Not marked: should have left',
            sorted(inHouse.where((s) {
              final out = s.checkOut;
              return out != null && out < day;
            }), _byPlace));
        add('Leaving today',
            sorted(inHouse.where((s) => s.checkOut == day), _byPlace));
        add('Staying on',
            sorted(inHouse.where((s) {
              final out = s.checkOut;
              return out == null || out > day;
            }), _byPlace));
      } else {
        bool stillThere(StayView s) {
          final left = s.ops.leftOn;
          return !_closed(s) &&
              !(s.step == StayStep.leftEarly && left != null && left < day);
        }

        add('Leaving $words',
            sorted(stays.where((s) =>
                s.checkIn < day && s.checkOut == day && stillThere(s)),
                _byPlace));
        add('Staying on',
            sorted(stays.where((s) {
              final out = s.checkOut;
              return s.checkIn < day && out != null && day < out &&
                  stillThere(s);
            }), _byPlace));
      }
    case StayTab.departures:
      if (isToday) {
        add('Not marked from an earlier day',
            sorted(stays.where((s) => _notMarkedDeparture(s, todayPk)), late));
      }
      add('Leaving $words',
          sorted(stays.where((s) =>
              s.checkOut == day &&
              (s.step.notMarked || s.step == StayStep.checkedIn)),
              _byLeaving));
      add('Checked out',
          sorted(
              stays.where((s) => _returned(s) && _leftDay(s) == day),
              _byPlace));
      // Returned on an earlier day: still on the board as cards with
      // their Checked out / Left early tag, never gone (owner, 22 Dec).
      if (day <= todayPk) {
        add(kReturnedGroup,
            sorted(
                stays.where((s) => _returned(s) && _leftDay(s) < day),
                _byLeftDay));
      }
    case StayTab.all:
      final notMarked = <StayView>[];
      final arriving = <StayView>[];
      final inHouse = <StayView>[];
      final leaving = <StayView>[];
      final closed = <StayView>[];
      final returned = <StayView>[];
      for (final s in stays) {
        final flaggedToday = isToday &&
            (_notMarkedArrival(s, todayPk) || _notMarkedDeparture(s, todayPk));
        // A returned stay stays in All with its tag even after its
        // check-out day has passed (owner, 22 Dec).
        if (day <= todayPk && _returned(s) && _leftDay(s) < day) {
          returned.add(s);
          continue;
        }
        if (!flaggedToday && !_touches(s, day)) continue;
        final out = s.checkOut;
        if (flaggedToday) {
          notMarked.add(s);
        } else if (s.checkIn == day && !_closed(s)) {
          arriving.add(s);
        } else if (s.checkIn < day &&
            (out == null || day < out) &&
            !_closed(s) &&
            s.step != StayStep.checkedOut &&
            s.step != StayStep.leftEarly) {
          inHouse.add(s);
        } else if (out == day &&
            s.step != StayStep.cancelled &&
            s.step != StayStep.declined &&
            s.step != StayStep.noShow) {
          leaving.add(s);
        } else {
          closed.add(s);
        }
      }
      add('Not marked from an earlier day', sorted(notMarked, late));
      add('Arriving', sorted(arriving, _byArriving));
      add('In house', sorted(inHouse, _byPlace));
      add('Leaving', sorted(leaving, _byPlace));
      add(kReturnedGroup, sorted(returned, _byLeftDay));
      add('Closed', sorted(closed, _byPlace));
  }
  return groups;
}

/// The day's work in each list. Guests returned on an earlier day stand
/// under their own heading, which carries its own number.
Map<StayTab, int> stayTabCounts(List<StayView> stays,
        {required OpsDay day, required OpsDay todayPk}) =>
    {
      for (final tab in StayTab.values)
        tab: stayGroups(stays, tab, day: day, todayPk: todayPk)
            .where((g) => g.title != kReturnedGroup)
            .fold<int>(0, (n, g) => n + g.stays.length),
    };

/// The four hotel figures for day [day] (3.7).
List<OpsFigure> stayFigures(List<StayView> stays,
    {required OpsDay day, required OpsDay todayPk}) {
  final words = dayWords(day, todayPk);

  final arriving = arrivingOn(stays, day);
  final toArrive = arriving.where((s) => s.step.notMarked).length;
  final arrived = arriving
      .where((s) =>
          s.step == StayStep.checkedIn ||
          s.step == StayStep.checkedOut ||
          s.step == StayStep.leftEarly)
      .length;
  final noShow = arriving.where((s) => s.step == StayStep.noShow).length;
  final arrivingCaption = [
    if (toArrive > 0) '$toArrive still to arrive',
    if (arrived > 0) '$arrived checked in',
    if (noShow > 0) '$noShow no-show',
  ].join(', ');

  final inHouse = inHouseOn(stays, day: day, todayPk: todayPk);
  final leaveThatDay = inHouse.where((s) => s.checkOut == day).length;

  final leaving = leavingOn(stays, day);
  final left = leaving
      .where((s) => s.step == StayStep.checkedOut || s.step == StayStep.leftEarly)
      .length;
  final stillToLeave = leaving.length - left;
  // Both parts as 3.7 writes them ('0 still to leave, 3 checked out'),
  // and no caption at all when both are 0 (lead decision L3).
  final leavingCaption = stillToLeave == 0 && left == 0
      ? ''
      : '$stillToLeave still to leave, $left checked out';

  final all = [
    for (final g in stayGroups(stays, StayTab.all, day: day, todayPk: todayPk))
      if (g.title != kReturnedGroup) ...g.stays,
  ];
  var a = 0, b = 0, c = 0;
  for (final s in all) {
    if (!_noConfirmation(s)) continue;
    final out = s.checkOut;
    if (s.checkIn == day ||
        (day == todayPk && _notMarkedArrival(s, todayPk))) {
      a++;
    } else if (s.checkIn < day && out != null && day < out) {
      b++;
    } else {
      c++;
    }
  }
  final missing = a + b + c;
  final missingCaption = [
    if (a > 0) '$a arriving',
    if (b > 0) '$b in house',
    if (c > 0) '$c leaving',
  ].join(', ');

  return [
    OpsFigure('Arriving $words', '${arriving.length}',
        arrivingCaption.isEmpty ? 'none' : arrivingCaption),
    OpsFigure('In house', '${inHouse.length}',
        leaveThatDay == 0
            ? 'none leave $words'
            : '$leaveThatDay of them leave $words'),
    OpsFigure('Leaving $words', '${leaving.length}', leavingCaption),
    OpsFigure('No confirmation number', '$missing',
        missing == 0 ? 'all stays have one' : missingCaption,
        warn: missing > 0),
  ];
}

/// Every press a stay can offer.
enum StayAction {
  checkIn,
  checkOut,
  noShow,
  cancel,
  leftEarly,
  undoCheckIn,
  undoCheckOut,
  undoNoShow,
  undoLeftEarly,
  undoCancel,
  addNote,
}

/// The one button on a row or card.
@immutable
class StayButton {
  const StayButton(this.text, this.action, {this.dark = false});
  final String text;

  /// A FilledButton; white (an OutlinedButton) otherwise.
  final bool dark;
  final StayAction action;
}

/// The button on a stay in [tab] (3.6.5). [alarmDay] is `alarmDay(now)`,
/// the same value [stayFlags] takes: it decides when an unmarked stay's
/// button turns dark (03:00 PKT, data C9), so the button and the flag
/// always change tone together. Required, so no caller can leave it out.
StayButton? stayButton(StayView s, StayTab tab,
    {required bool canEdit,
    required OpsDay todayPk,
    required OpsDay alarmDay}) {
  if (!canEdit) return null;
  if (s.booking.stage == BookingStage.cancelled) return null;
  final overdue = stayFlags(s, todayPk: todayPk, alarmDay: alarmDay).overdue;
  if (s.step.notMarked) {
    if (tab == StayTab.inHouse || tab == StayTab.departures) return null;
    if (s.checkIn > todayPk) return null;
    return StayButton('Mark checked in', StayAction.checkIn, dark: overdue);
  }
  if (s.step == StayStep.checkedIn) {
    if (tab == StayTab.arrivals) return null;
    return StayButton('Mark checked out', StayAction.checkOut, dark: overdue);
  }
  return null;
}

/// The last day a Left early stay may have left on:
/// min(today, check-out − 1 day), or today with no check-out.
OpsDay leftEarlyLastDay(StayView s, OpsDay todayPk) {
  final out = s.checkOut;
  if (out == null) return todayPk;
  final beforeOut = out.addDays(-1);
  return beforeOut < todayPk ? beforeOut : todayPk;
}

/// The presses a stay offers to this login (2.4).
Set<StayAction> stayActions(StayView s,
    {required bool canEdit, required OpsDay todayPk}) {
  if (!canEdit) return const {};
  if (s.booking.stage == BookingStage.cancelled) return {StayAction.addNote};
  final arrived = s.checkIn <= todayPk;
  return switch (s.step) {
    StayStep.reserved || StayStep.confirmed => {
        if (arrived) StayAction.checkIn,
        if (arrived) StayAction.noShow,
        StayAction.cancel,
        StayAction.addNote,
      },
    StayStep.checkedIn => {
        StayAction.checkOut,
        if (!(leftEarlyLastDay(s, todayPk) < s.checkIn)) StayAction.leftEarly,
        StayAction.undoCheckIn,
        StayAction.addNote,
      },
    StayStep.checkedOut => {StayAction.undoCheckOut, StayAction.addNote},
    StayStep.noShow => {StayAction.undoNoShow, StayAction.addNote},
    StayStep.leftEarly => {StayAction.undoLeftEarly, StayAction.addNote},
    StayStep.cancelled => {
        if (boardCancelUndoable(s.booking, s.line, s.ops)) StayAction.undoCancel,
        StayAction.addNote,
      },
    StayStep.declined => {StayAction.addNote},
  };
}

/// The stamp under a stay's status (4.3.4), in Pakistan time.
String stayStamp(StayView s, {required DateTime now}) {
  final r = s.rescheduledFrom;
  if (r != null) {
    return 'Rescheduled since marked ${r.step.label.toLowerCase()} on '
        '${shortDate(r.day, weekday: false)}';
  }
  final last = s.ops.lastChange;
  final at = last?.at;
  if (last != null && at != null && last.to == s.step.id) {
    return 'by ${shortName(last.byName, last.by)} · '
        '${stampWhen(at, now, OpsZone.pk)}';
  }
  return s.ops.history.isNotEmpty ? 'Changed on the booking' : '';
}

/// Whether the server's morning alert would fire for this stay, rule for
/// rule the JavaScript `stayUnmarkedYesterday`
/// (functions/board-alerts.js): a live stay whose check-in day was
/// yesterday on the Pakistan calendar and that nobody marked for it.
bool stayUnmarkedYesterday(
    ConfirmedBooking b, BookingComponent line, DateTime nowUtc) {
  if (b.stage.isDormant) return false;
  if (line.kind != 'hotel') return false;
  if (line.status == ComponentStatus.cancelled ||
      line.status == ComponentStatus.declined) {
    return false;
  }
  final checkIn = stayDays(line).checkIn;
  final ops = LineOps.of(b, line.id);
  if (kStayOpsStatuses.contains(ops.status) && ops.markedOn(checkIn)) {
    return false;
  }
  return checkIn != null && checkIn == pakistanToday(nowUtc).addDays(-1);
}

/// How far a stay is from its next step, counted from [today]: the days
/// to check-in before the guest arrives, the days to check-out while in
/// house. Empty once the stay is over.
String stayCountdown(StayView s, OpsDay today) {
  String days(int n) => n == 1 ? '1 day' : '$n days';
  switch (s.step) {
    case StayStep.reserved || StayStep.confirmed:
      final n = today.daysUntil(s.checkIn);
      return n == 0
          ? 'Check-in today'
          : n > 0
              ? 'Check-in in ${days(n)}'
              : 'Check-in was ${days(-n)} ago';
    case StayStep.checkedIn:
      final out = s.checkOut;
      if (out == null) return '';
      final n = today.daysUntil(out);
      return n == 0
          ? 'Check-out today'
          : n > 0
              ? 'Check-out in ${days(n)}'
              : 'Check-out was ${days(-n)} ago';
    default:
      return '';
  }
}
