/// Every Transport dispatch rule that is not a widget: how a trip's step
/// is derived, its chips, its order, the four figures, the day timeline,
/// which presses a trip offers, its stamp and the driver options
/// (design sections 2.1, 2.2, 2.7, 3.1-3.5).
///
/// Pure: no Flutter widget, no Firestore. The screens (stream B) read a
/// [TripView] and never reach into a line's `fields` themselves.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../../data/models/booking_crm.dart';
import '../booking_line_changes.dart' show kTripFacts;
import 'invoice_link.dart';
import 'ops_model.dart';
import 'ops_time.dart';
import 'trip_words.dart';

/// What a dispatcher needs of a transfer and nobody entered yet.
enum TripFact { day, time, route, vehicle, passengers }

/// What the card shows where a flight would be.
enum FlightGap {
  /// A flight number is entered: the flight row is shown.
  none,

  /// No airport is set or mentioned: `Hotel to hotel · no flight`, or `No
  /// flight` when only a route is known.
  noFlight,

  /// An airport is set or mentioned but no flight number:
  /// `Flight number not entered yet`.
  numberMissing,

  /// Nobody entered where the trip goes, so nothing is said about a
  /// flight.
  unknown,
}

/// One trip (a transport line) as the board shows it.
@immutable
class TripView {
  const TripView({
    required this.booking,
    required this.line,
    required this.ops,
    required this.step,
    this.day,
    this.boardDay,
    this.driverPhoneOnly = false,
    this.driverNameRemoved = false,
    this.removedDriverName = '',
    this.rescheduledFrom,
    this.driverKey = '|',
    this.clock,
    this.clockFromText = false,
    this.zone = OpsZone.sa,
    this.zoneSource = 'default',
    this.pickupAt,
    this.dropoffAt,
    this.dropoffText,
    this.driverName = '',
    this.driverPhone = '',
    this.from = '',
    this.to = '',
    this.route = '',
    this.vehicle = '',
    this.leadPassenger = '',
    this.passengers,
    this.flightRow = '',
    this.flightGap = FlightGap.noFlight,
    this.supplierPill = '',
    this.bookingPill = '',
    this.reasonTitle = '',
    this.reasonText = '',
    this.names = const [],
    this.partyLine = '',
    this.invoice = '',
    this.words = '',
    this.dayFromWords = false,
    this.timeWords = '',
    this.mismatch = '',
    this.sold = true,
    this.link,
  });

  final ConfirmedBooking booking;
  final BookingComponent line;
  final LineOps ops;
  final TripStep step;

  /// The voucher day (L6), else the day the words of its invoice name.
  /// Null: nobody entered one, and no day of the board shows the trip.
  final OpsDay? day;

  /// The Saudi date of [pickupAt], else [day] (3.1.7, C10).
  final OpsDay? boardDay;

  /// A driver phone and no name (C9).
  final bool driverPhoneOnly;

  /// The board's history named a driver whose name a booking edit has
  /// since removed (S10).
  final bool driverNameRemoved;

  /// That name, '' unless [driverNameRemoved].
  final String removedDriverName;

  /// A stored step ignored because it was marked on another day (C14).
  final ({TripStep step, OpsDay day})? rescheduledFrom;

  /// `driverKey(driverName, driverPhone)`, for [OpsCommand].
  final String driverKey;

  /// The voucher clock; null = Time not set.
  final String? clock;

  /// False for a line saved before 8 Dec 2026: the voucher reads startAt.
  final bool clockFromText;

  final OpsZone zone;

  /// `airport`, `pickupPoint`, `route`, `dropPoint` or `default`.
  final String zoneSource;

  final DateTime? pickupAt, dropoffAt;

  /// `17:30`, or `9 Dec, 02:15` on another day; null when none.
  final String? dropoffText;

  final String driverName, driverPhone, from, to, route, vehicle,
      leadPassenger;

  /// Null when unknown.
  final int? passengers;

  /// `SV 9739 · arrives 15:30 · Terminal 1`; '' when none.
  final String flightRow;
  final FlightGap flightGap;

  /// `COMPANY: ON REQUEST`, `COMPANY: DRAFT`, `COMPANY: WAITLISTED`, or ''.
  final String supplierPill;

  /// `BOOKING ON HOLD`, `BOOKING COMPLETED`, `BOOKING CANCELLED`, or ''.
  final String bookingPill;

  /// The red block of a closed trip: `Cancelled`, `No-show`,
  /// `Booking cancelled` or `Declined` (else ''); [reasonText] is the
  /// recorded reason, '' when none was recorded.
  final String reasonTitle, reasonText;

  /// Everybody travelling, names only: never a passport number. The
  /// booking's own list where the transfer names nobody.
  final List<String> names;

  /// Whom the trip is sold to, under the passenger: `Agent: …`,
  /// `Customer: …`, or '' when it is the passenger.
  final String partyLine;

  /// The invoice's number, '' while there is none.
  final String invoice;

  /// The line as the invoice says it, without its price; '' for a service
  /// the desk entered itself.
  final String words;

  /// [day] was read in [words]: the voucher does not print it yet.
  final bool dayFromWords;

  /// A pick-up time that is no clock (`after Zuhr`), as it was entered.
  final String timeWords;

  /// How the trip and its invoice disagree, in words; '' when they do
  /// not. Only a trip that stands (not cancelled, not declined) can.
  final String mismatch;

  /// Its invoice still has the trip: false turns [mismatch] red.
  final bool sold;

  /// What the server keeps beside a trip that is on an invoice, or null.
  final InvoiceLink? link;

  /// Nobody entered where the trip goes.
  bool get noWay => from.isEmpty && to.isEmpty && route.isEmpty;

  /// What nobody entered yet, in the order the dispatcher asks for it.
  Set<TripFact> get missing => {
        if (day == null) TripFact.day,
        if (clock == null) TripFact.time,
        if (noWay) TripFact.route,
        if (vehicle.isEmpty) TripFact.vehicle,
        if (passengers == null) TripFact.passengers,
      };

  /// `<number>#<cid>`, as the register's Row Key.
  String get key => '${booking.number}#${line.id}';
}

/// The services an invoice itself made (functions/invoice-booking.js).
final _madeByInvoice = RegExp(r'^(inv|trvT)\d+$');

/// The day and the hour of a trip: the voucher's ([voucherPickup]), else
/// the day its words name, with no hour. An invoice's service holds its
/// line as one sentence until somebody or the server gives it its facts.
({OpsDay? day, String? clock, bool fromText}) tripPickup(
    BookingComponent line) {
  final pick = voucherPickup(line);
  if (pick.day != null) return pick;
  final title = _text(line.fields['title']);
  return title.isEmpty
      ? pick
      : (day: tripWordsOf(title).day, clock: null, fromText: false);
}

/// The trip's step (design 2.1), first match wins.
TripStep deriveTripStep(
    ConfirmedBooking b, BookingComponent line, LineOps ops) {
  if (b.stage == BookingStage.cancelled) return TripStep.cancelled;
  if (line.status == ComponentStatus.cancelled) return TripStep.cancelled;
  if (line.status == ComponentStatus.declined) return TripStep.declined;
  if (kTripOpsStatuses.contains(ops.status) &&
      ops.markedOn(tripPickup(line).day)) {
    return TripStep.byId(ops.status)!;
  }
  if ('${line.fields['driverName'] ?? ''}'.trim().isNotEmpty) {
    return TripStep.driverAssigned;
  }
  if (hasDriverPhone(line.fields['driverContact'])) {
    return TripStep.driverAssigned;
  }
  return TripStep.requested;
}

String _text(Object? v) => '${v ?? ''}'.trim();

int? _positiveInt(Object? v) {
  final n = v is num ? v.toInt() : int.tryParse(_text(v));
  return n != null && n > 0 ? n : null;
}

final _hourMinute = RegExp(r'^(\d{1,2}):(\d{2})$');
final _terminalRe = RegExp(r'^\d+[A-Za-z]?$');

/// Whether a place's text mentions an airport (design 3.1.6).
bool _mentionsAirport(String text, String airport) {
  if (text.isEmpty) return false;
  final lower = text.toLowerCase();
  for (final w in const ['airport', 'arrivals', 'terminal']) {
    if (boundedIndexOf(lower, w) >= 0) return true;
  }
  final a = airport.toLowerCase();
  if (a.isNotEmpty && boundedIndexOf(lower, a) >= 0) return true;
  for (final codes in kOpsZoneCodes.values) {
    for (final c in codes) {
      if (boundedIndexOf(text, c) >= 0) return true;
    }
  }
  return false;
}

({String row, FlightGap gap}) _flight(Map<String, dynamic> f) {
  final airport = _text(f['airport']);
  final pickup = _text(f['pickupPoint']);
  final drop = _text(f['dropPoint']);
  final route = _text(f['route']);
  final flightNo = _text(f['flightNo']);
  final atPickup = _mentionsAirport(pickup, airport);
  final atDrop = _mentionsAirport(drop, airport);
  final direction = atPickup && !atDrop
      ? 'arrives'
      : atDrop && !atPickup
          ? 'departs'
          : null;
  var time = _text(f['flightTime']);
  final hm = _hourMinute.firstMatch(time);
  if (hm != null) time = '${hm[1]!.padLeft(2, '0')}:${hm[2]}';
  final terminal = _text(f['terminal']);
  final row = [
    flightNo,
    if (time.isNotEmpty) direction == null ? time : '$direction $time',
    if (terminal.isNotEmpty)
      _terminalRe.hasMatch(terminal) ? 'Terminal $terminal' : terminal,
  ].where((s) => s.isNotEmpty).join(' · ');
  final FlightGap gap;
  if (flightNo.isNotEmpty) {
    gap = FlightGap.none;
  } else if (airport.isEmpty &&
      pickup.isEmpty &&
      drop.isEmpty &&
      route.isEmpty) {
    gap = FlightGap.unknown;
  } else if (airport.isNotEmpty ||
      atPickup ||
      atDrop ||
      _mentionsAirport(route, airport)) {
    gap = FlightGap.numberMissing;
  } else {
    gap = FlightGap.noFlight;
  }
  return (row: row, gap: gap);
}

/// How many travel. An invoice's own service was given the quantity of its
/// line, which is vehicles and never people.
int? _passengersOf(BookingComponent line, TripWords words) {
  final f = line.fields;
  final byAge = [
    for (final k in const ['adults', 'children', 'infants'])
      _positiveInt(f[k]) ?? 0,
  ].reduce((a, b) => a + b);
  return _positiveInt(f['pax']) ??
      (byAge > 0
          ? byAge
          : !_madeByInvoice.hasMatch(line.id) && line.pax > 0
              ? line.pax
              : words.persons);
}

/// The vehicle, and how many: entered, else the words'. The invoice form
/// counts the vehicles in the quantity of the line, which its service
/// keeps; the old form priced by person counted people there.
String _vehicleOf(BookingComponent line, TripWords words, String title) {
  final entered = _text(line.fields['vehicle']);
  if (entered.isNotEmpty || words.vehicle.isEmpty) return entered;
  final counted = _madeByInvoice.hasMatch(line.id) &&
      !words.vehicle.contains(' × ') &&
      !title.toLowerCase().contains('(per person)');
  return vehiclesWords(words.vehicle, counted ? line.pax : 1);
}

/// The trip [line] of [b] as the board shows it: its own facts first, and
/// what they leave out from the words of its invoice (trip_words.dart).
///
/// The server follows the invoice of a trip it has linked to it
/// ([InvoiceLink]). For any other, [cancelledInvoices] are the numbers of
/// the invoices that no longer stand: a trip such an invoice made is off
/// the board, unless a driver is on it. Then it stays where it is and says
/// so, because he would drive.
TripView tripViewOf(ConfirmedBooking b, BookingComponent line,
    {Set<String> cancelledInvoices = const {}}) {
  final ops = LineOps.of(b, line.id);
  final link = InvoiceLink.ofTrip(b, line.id);
  final invoice = switch (link?.invoice ?? '') {
    '' => b.invoiceNumber.trim(),
    final number => number,
  };
  final off = link == null &&
      _madeByInvoice.hasMatch(line.id) &&
      cancelledInvoices.contains(invoice);
  final marked = deriveTripStep(b, line, ops);
  final step =
      off && marked == TripStep.requested ? TripStep.cancelled : marked;
  final offWords = 'Invoice $invoice was cancelled';
  final title = _text(line.fields['title']);
  final words = tripWordsOf(title);
  final placed = const ['route', 'pickupPoint', 'dropPoint']
      .any((k) => _text(line.fields[k]).isNotEmpty);
  final f = placed ? line.fields : {...line.fields, 'route': words.route};
  final pick = tripPickup(line);
  // The people on the transfer, else everybody on the booking, as on Hotel
  // check-ins: the driver holds up a name.
  final own = passengerNames(f['travellers']);
  final names = own.isNotEmpty
      ? own
      : passengerNames([for (final p in b.pilgrims) p.name].join('\n'));
  final party = b.customerName.trim();
  final lead = names.isEmpty ? party : names.first;
  final z = zoneOf(f);
  final pickDay = pick.day, pickClock = pick.clock;
  final pickupAt = pickDay == null || pickClock == null
      ? null
      : instantAt(pickDay, pickClock, z.zone);
  final drop = voucherDropoff(line, pick);
  final dropoffAt =
      drop == null ? null : instantAt(drop.day, drop.clock, z.zone);
  final driverName = _text(f['driverName']);
  final driverPhone = _text(f['driverContact']);

  // S10: the board named a driver and a booking edit took the name off.
  var removed = '';
  if (driverName.isEmpty) {
    OpsHistoryEntry? lastDriver;
    for (final e in ops.history) {
      final at = e.at;
      if (at == null) continue;
      if (e.action != 'assignDriver' &&
          e.action != 'changeDriver' &&
          e.action != 'unassignDriver') {
        continue;
      }
      if (lastDriver == null || !at.isBefore(lastDriver.at!)) lastDriver = e;
    }
    if (lastDriver != null &&
        lastDriver.action != 'unassignDriver' &&
        lastDriver.driverName.trim().isNotEmpty) {
      removed = lastDriver.driverName.trim();
    }
  }

  // C14: a stored step marked on another day is ignored, and said so.
  ({TripStep step, OpsDay day})? rescheduled;
  final storedDay = ops.day;
  if (kTripOpsStatuses.contains(ops.status) &&
      !ops.markedOn(pickDay) &&
      storedDay != null &&
      step != TripStep.cancelled &&
      step != TripStep.declined) {
    rescheduled = (step: TripStep.byId(ops.status)!, day: storedDay);
  }

  final flight = _flight(f);
  final supplierPill = switch (line.status) {
    ComponentStatus.requested => 'COMPANY: ON REQUEST',
    // An invoice's trip starts as a draft: nobody was asked yet, and the
    // pill would sit on every one of them (as on Hotel check-ins).
    ComponentStatus.draft when !_madeByInvoice.hasMatch(line.id) =>
      'COMPANY: DRAFT',
    ComponentStatus.waitlisted => 'COMPANY: WAITLISTED',
    _ => '',
  };
  final lastIsCancel = ops.lastChange?.action == 'cancel';
  final (reasonTitle, reasonText) = switch (step) {
    TripStep.cancelled when b.stage == BookingStage.cancelled =>
      ('Booking cancelled', b.cancellation.reason.trim()),
    TripStep.cancelled => (
        'Cancelled',
        lastIsCancel
            ? ops.reason.trim()
            : off
                ? offWords
                : link?.selfCancelReason('transfer') ?? ''
      ),
    TripStep.noShow => ('No-show', ops.reason.trim()),
    TripStep.declined => ('Declined', ''),
    _ => ('', ''),
  };
  return TripView(
    booking: b,
    line: line,
    ops: ops,
    step: step,
    day: pickDay,
    boardDay: pickupAt != null ? OpsDay.ofInstant(pickupAt, 3) : pickDay,
    driverPhoneOnly: driverName.isEmpty && hasDriverPhone(driverPhone),
    driverNameRemoved: removed.isNotEmpty,
    removedDriverName: removed,
    rescheduledFrom: rescheduled,
    driverKey: driverKey(driverName, driverPhone),
    clock: pickClock,
    clockFromText: pick.fromText,
    zone: z.zone,
    zoneSource: z.source,
    pickupAt: pickupAt,
    dropoffAt: dropoffAt,
    dropoffText: drop?.text,
    driverName: driverName,
    driverPhone: driverPhone,
    from: _text(f['pickupPoint']),
    to: _text(f['dropPoint']),
    route: _text(f['route']),
    vehicle: _vehicleOf(line, words, title),
    leadPassenger: lead,
    passengers: _passengersOf(line, words),
    flightRow: flight.row,
    flightGap: flight.gap,
    supplierPill: supplierPill,
    bookingPill: switch (b.stage) {
      BookingStage.onHold => 'BOOKING ON HOLD',
      BookingStage.completed => 'BOOKING COMPLETED',
      BookingStage.cancelled => 'BOOKING CANCELLED',
      _ => '',
    },
    reasonTitle: reasonTitle,
    reasonText: reasonText,
    names: names,
    partyLine: party.isEmpty
        ? ''
        : b.isB2b
            ? 'Agent: $party'
            : normName(party) == normName(lead)
                ? ''
                : 'Customer: $party',
    invoice: invoice,
    mismatch: step == TripStep.cancelled || step == TripStep.declined
        ? ''
        : off
            ? offWords
            : link?.mismatchOf(line, kTripFacts) ?? '',
    sold: !off && (link?.gone ?? '').isEmpty,
    link: link,
    words: wordsWithoutPrice(title),
    dayFromWords: pickDay != null && voucherPickup(line).day == null,
    timeWords: pickClock == null ? _text(f['pickupTime']) : '',
  );
}

/// Whether [c] only repeats a trip that is on the board itself: the server
/// knows it for a second record of that one (`Transport` and a price beside
/// the rows of the travel box), and nobody gave it a driver, a mark or a
/// day of its own. When in doubt both show.
bool _repeats(ConfirmedBooking b, BookingComponent c) {
  final twin = InvoiceLink.ofTrip(b, c.id)?.twin ?? '';
  if (twin.isEmpty ||
      c.status == ComponentStatus.cancelled ||
      LineOps.of(b, c.id).statusText.isNotEmpty ||
      _text(c.fields['driverName']).isNotEmpty ||
      hasDriverPhone(c.fields['driverContact'])) {
    return false;
  }
  final day = tripPickup(c).day;
  return b.components.any((x) =>
      x.id == twin &&
      x.kind == 'transport' &&
      x.status != ComponentStatus.cancelled &&
      x.status != ComponentStatus.declined &&
      (day == null || tripPickup(x).day == day));
}

/// Every trip of [bookings], once. A line that bills one person by name and
/// passport is no trip.
List<TripView> allTrips(Iterable<ConfirmedBooking> bookings,
        {Set<String> cancelledInvoices = const {}}) =>
    [
      for (final b in bookings)
        for (final c in b.components)
          if (c.kind == 'transport' && !_billsOnePerson(c) && !_repeats(b, c))
            tripViewOf(b, c, cancelledInvoices: cancelledInvoices),
    ];

/// Whether the board must ask if an invoice still stands: a live trip that
/// an invoice made and the server does not follow yet.
bool asksItsInvoice(ConfirmedBooking b) =>
    b.invoiceNumber.trim().isNotEmpty &&
    b.stage.alertsLive &&
    b.components.any((c) =>
        c.kind == 'transport' &&
        c.status != ComponentStatus.cancelled &&
        _madeByInvoice.hasMatch(c.id) &&
        InvoiceLink.ofTrip(b, c.id) == null);

bool _billsOnePerson(BookingComponent c) =>
    wordsBillOnePerson(_text(c.fields['title'])) &&
    const ['route', 'pickupPoint', 'dropPoint', 'vehicle', 'serviceDate']
        .every((k) => _text(c.fields[k]).isEmpty);

/// The trips whose board day is [day] (3.1.7): a trip is on the Saudi
/// date of its pick-up moment, or on its voucher day when it has no time.
List<TripView> tripsOn(Iterable<ConfirmedBooking> bookings, OpsDay day,
        {Set<String> cancelledInvoices = const {}}) =>
    [
      for (final t in allTrips(bookings, cancelledInvoices: cancelledInvoices))
        if (t.boardDay == day) t,
    ];

/// How many days after the last day of its booking a trip without a day is
/// still asked for: as far back as the board reads (ops_sources.dart).
const kUndatedDays = 15;

/// The open trips of live bookings that have no day, the sale made last
/// first. No day of the board shows them, so they stand in a list of their
/// own above it, until [today] is [kUndatedDays] past the last day the
/// booking names: then the journey is over. [trips] are all of them, the
/// dated ones too.
List<TripView> undatedTrips(Iterable<TripView> trips, OpsDay today) {
  final ends = <String, OpsDay>{};
  for (final t in trips) {
    final end = t.booking.travelEndAt;
    for (final d in [
      t.day,
      if (end != null) OpsDay.ofInstant(end, OpsZone.pk.offsetHours),
    ]) {
      final last = ends[t.booking.number];
      if (d != null && (last == null || last < d)) ends[t.booking.number] = d;
    }
  }
  final oldest = today.addDays(-kUndatedDays);
  return [
    for (final t in trips)
      if (t.day == null &&
          t.step.isOpen &&
          t.booking.stage.alertsLive &&
          !((ends[t.booking.number] ?? today) < oldest))
        t,
  ]..sort((a, b) {
      final x = a.booking.createdAt, y = b.booking.createdAt;
      final sold = x == null || y == null
          ? (x == null ? 1 : 0) - (y == null ? 1 : 0)
          : y.compareTo(x);
      if (sold != 0) return sold;
      final n = b.booking.number.compareTo(a.booking.number);
      return n != 0 ? n : _cidNumber(a.line.id).compareTo(_cidNumber(b.line.id));
    });
}

/// The days from [from] on that have trips still to happen, each with how
/// many, the nearest first: what an empty day says about the others.
List<({OpsDay day, int trips})> tripDays(
    Iterable<TripView> trips, OpsDay from) {
  final byDay = <OpsDay, int>{};
  for (final t in trips) {
    final d = t.boardDay;
    if (d == null || d < from || !t.step.isOpen) continue;
    byDay[d] = (byDay[d] ?? 0) + 1;
  }
  return [
    for (final d in byDay.keys.toList()..sort()) (day: d, trips: byDay[d]!),
  ];
}

/// Tomorrow's trips that are urgent now, for the after-midnight notice on
/// Today (3.3.2).
List<TripView> crossMidnightUrgent(Iterable<ConfirmedBooking> bookings,
        {required DateTime now,
        required OpsDay todaySa,
        Set<String> cancelledInvoices = const {}}) =>
    [
      for (final t in tripsOn(bookings, todaySa.addDays(1),
          cancelledInvoices: cancelledInvoices))
        if (tripIsUrgent(t, now)) t,
    ];

enum ChipTone { amber, grey, blue }

/// The time chip of a card: what it says, what a screen reader says, and
/// its tone.
@immutable
class TripChip {
  const TripChip(this.text, this.spoken, this.tone);
  final String text, spoken;
  final ChipTone tone;
}

/// The chip of design 3.2, or null.
TripChip? tripChip(TripView t, DateTime now) {
  final p = t.pickupAt;
  switch (t.step) {
    case TripStep.requested || TripStep.driverAssigned:
      if (p == null) return null;
      final m = minutesUntil(p, now);
      if (m < 0) {
        return TripChip('Pick-up was ${durationWords(-m)} ago',
            'Pick-up was ${durationSpoken(-m)} ago', ChipTone.amber);
      }
      if (m <= 120) {
        return TripChip('Starts in ${durationWords(m)}',
            'Starts in ${durationSpoken(m)}', ChipTone.amber);
      }
      if (m < 24 * 60) {
        return TripChip('Starts in ${durationWords(m)}',
            'Starts in ${durationSpoken(m)}', ChipTone.grey);
      }
      return null;
    case TripStep.onTheWay:
      if (p == null) return null;
      final m = minutesUntil(p, now);
      if (m >= 0) {
        return TripChip('Pick-up in ${durationWords(m)}',
            'Pick-up in ${durationSpoken(m)}', ChipTone.blue);
      }
      return TripChip('Pick-up was ${durationWords(-m)} ago',
          'Pick-up was ${durationSpoken(-m)} ago', ChipTone.amber);
    case TripStep.pickedUp:
      final e = t.dropoffAt;
      final text = t.dropoffText;
      if (e == null || text == null) return null;
      if (!now.toUtc().isAfter(e)) {
        return TripChip(
            'Drop-off about $text', 'Drop-off about $text', ChipTone.blue);
      }
      return TripChip(
          'Drop-off was due $text', 'Drop-off was due $text', ChipTone.amber);
    default:
      return null;
  }
}

/// Requested, with a pick-up two hours away or less, or already passed.
/// The 120-minute boundary is inclusive.
bool tripIsUrgent(TripView t, DateTime now) {
  final p = t.pickupAt;
  return t.step == TripStep.requested &&
      p != null &&
      minutesUntil(p, now) <= 120;
}

int _cidNumber(String cid) {
  final m = RegExp(r'(\d+)$').firstMatch(cid);
  return m == null ? 1 << 30 : int.parse(m[1]!);
}

int _compareTail(TripView a, TripView b) {
  final pa = a.pickupAt, pb = b.pickupAt;
  if (pa != null || pb != null) {
    if (pa == null) return 1;
    if (pb == null) return -1;
    final c = pa.compareTo(pb);
    if (c != 0) return c;
  }
  final n = a.booking.number.compareTo(b.booking.number);
  if (n != 0) return n;
  final ca = _cidNumber(a.line.id), cb = _cidNumber(b.line.id);
  if (ca != cb) return ca.compareTo(cb);
  return a.line.id.compareTo(b.line.id);
}

int _columnRank(TripView t, DateTime now) => tripIsUrgent(t, now)
    ? 0
    : (t.step.isOpen && t.pickupAt == null)
        ? 1
        : 2;

/// Inside a board column: urgent first, then open trips with no time,
/// then by pick-up moment, booking number and line id (3.3.1).
int compareForColumn(TripView a, TripView b, DateTime now) {
  final r = _columnRank(a, now).compareTo(_columnRank(b, now));
  return r != 0 ? r : _compareTail(a, b);
}

int _listRank(TripView t, DateTime now) {
  if (tripIsUrgent(t, now)) return 0;
  if (t.step.isOpen && t.pickupAt == null) return 1;
  if (t.step.isOpen) return 2;
  if (t.step == TripStep.dropped) return 3;
  return 4;
}

/// The List view's initial order (3.3.3).
int compareForList(TripView a, TripView b, DateTime now) {
  final r = _listRank(a, now).compareTo(_listRank(b, now));
  return r != 0 ? r : _compareTail(a, b);
}

/// The eight board columns in order, each sorted by [compareForColumn].
/// Declined trips sit in the Cancelled column.
Map<TripStep, List<TripView>> tripColumns(List<TripView> trips, DateTime now) {
  final out = <TripStep, List<TripView>>{
    TripStep.requested: [],
    TripStep.driverAssigned: [],
    TripStep.onTheWay: [],
    TripStep.pickedUp: [],
    TripStep.dropped: [],
    TripStep.completed: [],
    TripStep.cancelled: [],
    TripStep.noShow: [],
  };
  for (final t in trips) {
    final column =
        t.step == TripStep.declined ? TripStep.cancelled : t.step;
    out[column]!.add(t);
  }
  for (final list in out.values) {
    list.sort((a, b) => compareForColumn(a, b, now));
  }
  return out;
}

/// One of the four figures in a board's band. A [caption] of '' is no
/// caption at all (the hotel band's Leaving figure when both its parts
/// are 0, lead decision L3).
@immutable
class OpsFigure {
  const OpsFigure(this.label, this.value, this.caption, {this.warn = false});
  final String label, value, caption;

  /// The amber dot; the band shows it only when the figure has loaded.
  final bool warn;
}

String _plural(num n, String one, [String? many]) =>
    n == 1 ? '1 $one' : '$n ${many ?? '${one}s'}';

/// The four transport figures for day [day] (3.4).
List<OpsFigure> tripFigures(List<TripView> trips,
    {required DateTime now, required OpsDay day, required OpsDay todaySa}) {
  int count(TripStep s) => trips.where((t) => t.step == s).length;
  final cancelled = count(TripStep.cancelled);
  final declined = count(TripStep.declined);
  final noShow = count(TripStep.noShow);
  final tripsCaption = [
    if (cancelled > 0) '$cancelled cancelled',
    if (declined > 0) '$declined declined',
    if (noShow > 0) '$noShow no-show',
  ].join(', ');

  final requested = [for (final t in trips) if (t.step == TripStep.requested) t];
  String notAssignedCaption;
  if (requested.isEmpty) {
    notAssignedCaption = 'every trip has a driver';
  } else if (day == todaySa) {
    var past = 0, soon = 0;
    for (final t in requested) {
      final p = t.pickupAt;
      if (p == null) continue;
      final m = minutesUntil(p, now);
      if (m < 0) {
        past++;
      } else if (m <= 120) {
        soon++;
      }
    }
    notAssignedCaption = [
      if (past > 0) '$past past pick-up time',
      if (soon > 0) '$soon within 2 hours',
    ].join(', ');
    if (notAssignedCaption.isEmpty) notAssignedCaption = 'none within 2 hours';
  } else {
    TripView? first;
    for (final t in requested) {
      final p = t.pickupAt;
      if (p == null) continue;
      if (first == null || p.isBefore(first.pickupAt!)) first = t;
    }
    notAssignedCaption = first == null
        ? 'no pick-up times set'
        : 'first pick-up at ${first.clock}';
  }

  final onTheWay = count(TripStep.onTheWay);
  final pickedUp = count(TripStep.pickedUp);
  final onRoadCaption = [
    if (onTheWay > 0) '$onTheWay on the way',
    if (pickedUp > 0) '$pickedUp picked up',
  ].join(', ');
  final dropped = count(TripStep.dropped);

  return [
    OpsFigure('Trips ${dayWords(day, todaySa)}', '${trips.length}',
        tripsCaption.isEmpty ? 'none cancelled' : tripsCaption),
    OpsFigure('Not assigned', '${requested.length}', notAssignedCaption,
        warn: requested.isNotEmpty),
    OpsFigure('On the road', '${onTheWay + pickedUp}',
        onRoadCaption.isEmpty ? 'nobody on the road' : onRoadCaption),
    OpsFigure('Completed', '${count(TripStep.completed)}',
        dropped == 0 ? 'none waiting to close' : '$dropped dropped, still to close'),
  ];
}

/// How a timeline bar is drawn.
enum BarKind { noDriver, assigned, onRoad, done, closed }

/// One trip on the day timeline.
@immutable
class TimelineBar {
  const TimelineBar(this.trip, this.start, this.end, this.kind, this.subRow);
  final TripView trip;

  /// Clipped to the day: a drop-off after midnight ends at 24:00.
  final DateTime start, end;
  final BarKind kind;

  /// Which row of its lane the bar sits in, so overlaps do not hide.
  final int subRow;
}

/// One row of the day timeline: `No driver` or one driver.
@immutable
class TimelineLane {
  const TimelineLane({
    required this.title,
    required this.isNoDriver,
    required this.caption,
    required this.phoneCaption,
    required this.tripCount,
    required this.subRows,
    required this.bars,
  });

  /// `No driver`, or the driver's name (or phone, when no name is known).
  final String title;
  final bool isNoDriver;

  /// Wide layouts and phones.
  final String caption, phoneCaption;

  /// Every bar drawn in the lane, closed trips included.
  final int tripCount;
  final int subRows;
  final List<TimelineBar> bars;
}

/// The day timeline of one board day (3.5).
@immutable
class TimelineDay {
  const TimelineDay({
    required this.lanes,
    required this.noTime,
    required this.axisStart,
  });
  final List<TimelineLane> lanes;

  /// The strip `No time set`.
  final List<TripView> noTime;

  /// 00:00 Saudi time of the day. Every timed trip lies inside the day's
  /// 24 hours, because a trip is on the Saudi date of its pick-up.
  final DateTime axisStart;
}

BarKind _barKind(TripStep s) => switch (s) {
      TripStep.requested => BarKind.noDriver,
      TripStep.driverAssigned => BarKind.assigned,
      TripStep.onTheWay || TripStep.pickedUp => BarKind.onRoad,
      TripStep.dropped || TripStep.completed => BarKind.done,
      _ => BarKind.closed,
    };

String _mostCommon(Iterable<String> values) {
  final counts = <String, int>{};
  for (final v in values) {
    if (v.isEmpty) continue;
    counts[v] = (counts[v] ?? 0) + 1;
  }
  var best = '';
  var bestN = 0;
  for (final e in counts.entries) {
    if (e.value > bestN) {
      best = e.key;
      bestN = e.value;
    }
  }
  return best;
}

/// The lanes, bars and the no-time strip of day [day] (3.5).
TimelineDay timelineDay(
    List<TripView> trips, List<SavedDriver> saved, OpsDay day) {
  final axisStart = day.startUtc(3);
  final axisEnd = axisStart.add(const Duration(hours: 24));
  final noTime = <TripView>[];
  final noDriver = <TripView>[];
  final byName = <String, List<TripView>>{};
  final byPhone = <String, List<TripView>>{};
  for (final t in trips) {
    if (t.pickupAt == null) {
      noTime.add(t);
    } else if (t.driverName.isNotEmpty) {
      byName.putIfAbsent(normName(t.driverName), () => []).add(t);
    } else if (hasDriverPhone(t.driverPhone)) {
      byPhone.putIfAbsent(phoneDigits(t.driverPhone), () => []).add(t);
    } else {
      noDriver.add(t);
    }
  }

  ({List<TimelineBar> bars, int subRows}) barsOf(List<TripView> lane) {
    final sorted = [...lane]
      ..sort((a, b) {
        final c = a.pickupAt!.compareTo(b.pickupAt!);
        return c != 0 ? c : _compareTail(a, b);
      });
    final rowEnds = <DateTime>[];
    final bars = <TimelineBar>[];
    for (final t in sorted) {
      final s = t.pickupAt!;
      var e = t.dropoffAt ?? s.add(const Duration(minutes: 60));
      if (!e.isAfter(s)) e = s.add(const Duration(minutes: 30));
      final end = e.isAfter(axisEnd) ? axisEnd : e;
      var row = rowEnds.indexWhere((last) => !last.isAfter(s));
      if (row < 0) {
        row = rowEnds.length;
        rowEnds.add(end);
      } else {
        rowEnds[row] = end;
      }
      bars.add(TimelineBar(t, s, end, _barKind(t.step), row));
    }
    return (bars: bars, subRows: rowEnds.isEmpty ? 1 : rowEnds.length);
  }

  String clocks(Iterable<TimelineBar> bars) =>
      [for (final b in bars) clockOf(b.start, 3)].join(', ');

  final lanes = <TimelineLane>[];
  if (noDriver.isNotEmpty) {
    final laid = barsOf(noDriver);
    final toAssign = [
      for (final b in laid.bars)
        if (b.trip.step == TripStep.requested) b,
    ];
    final r = toAssign.length;
    lanes.add(TimelineLane(
      title: 'No driver',
      isNoDriver: true,
      caption: r == 0
          ? '${laid.bars.length} without a driver'
          : '${_plural(r, 'trip')} to assign',
      phoneCaption: r == 0
          ? '${laid.bars.length} without a driver'
          : '$r to assign · ${clocks(toAssign)}',
      tripCount: laid.bars.length,
      subRows: laid.subRows,
      bars: laid.bars,
    ));
  }

  final driverLanes = <(DateTime, String, TimelineLane)>[];
  String vehicleOf(List<TripView> lane, SavedDriver? s) {
    if (s != null && s.vehicle.trim().isNotEmpty) return s.vehicle.trim();
    OpsHistoryEntry? newest;
    for (final t in lane) {
      for (final e in t.ops.history) {
        final at = e.at;
        if (at == null || e.driverVehicle.trim().isEmpty) continue;
        if (e.action != 'assignDriver' && e.action != 'changeDriver') continue;
        if (newest == null || !at.isBefore(newest.at!)) newest = e;
      }
    }
    if (newest != null) return newest.driverVehicle.trim();
    return _mostCommon([for (final t in lane) t.vehicle]);
  }

  void addDriverLane(List<TripView> lane, String title, SavedDriver? s,
      {bool nameMissing = false}) {
    final laid = barsOf(lane);
    final k = laid.bars.length;
    final vehicle = vehicleOf(lane, s);
    final caption = [
      if (vehicle.isNotEmpty) vehicle,
      _plural(k, 'trip'),
      if (nameMissing) 'name not entered',
    ].join(' · ');
    driverLanes.add((
      laid.bars.first.start,
      title,
      TimelineLane(
        title: title,
        isNoDriver: false,
        caption: caption,
        phoneCaption: '${_plural(k, 'trip')} · ${clockOf(laid.bars.first.start, 3)}',
        tripCount: k,
        subRows: laid.subRows,
        bars: laid.bars,
      ),
    ));
  }

  // L10: lanes whose titles agree (trimmed, any case) are one lane.
  final pending = <String,
      ({String title, SavedDriver? saved, List<TripView> trips, bool missing})>{};
  void pend(List<TripView> trips, String title, SavedDriver? s,
      {bool nameMissing = false}) {
    final k = title.trim().toLowerCase();
    final had = pending[k];
    pending[k] = had == null
        ? (title: title, saved: s, trips: [...trips], missing: nameMissing)
        : (
            title: had.title,
            saved: had.saved ?? s,
            trips: [...had.trips, ...trips],
            missing: had.missing && nameMissing,
          );
  }

  for (final entry in byName.entries) {
    SavedDriver? match;
    for (final s in saved) {
      if (normName(s.name) == entry.key) {
        match = s;
        break;
      }
    }
    final title = match?.name.trim() ??
        _mostCommon([for (final t in entry.value) t.driverName]);
    pend(entry.value, title, match);
  }
  for (final entry in byPhone.entries) {
    final matches = [
      for (final s in saved)
        if (phoneDigits(s.phone) == entry.key) s,
    ];
    if (matches.length == 1) {
      pend(entry.value, matches.single.name.trim(), matches.single);
    } else {
      pend(entry.value, entry.value.first.driverPhone, null,
          nameMissing: true);
    }
  }
  for (final p in pending.values) {
    addDriverLane(p.trips, p.title, p.saved, nameMissing: p.missing);
  }
  driverLanes.sort((a, b) {
    final c = a.$1.compareTo(b.$1);
    return c != 0 ? c : a.$2.toLowerCase().compareTo(b.$2.toLowerCase());
  });
  lanes.addAll([for (final l in driverLanes) l.$3]);
  noTime.sort(_compareTail);
  return TimelineDay(lanes: lanes, noTime: noTime, axisStart: axisStart);
}

String _titleCase(String words) => words
    .split(' ')
    .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
    .join(' ');

String _shortPlace(String text) {
  final t = text.trim();
  if (t.isEmpty) return '';
  final lower = t.toLowerCase();
  var bestI = -1;
  var best = '';
  for (final words in kOpsZoneWords.values) {
    for (final w in words) {
      final i = boundedIndexOf(lower, w);
      if (i < 0) continue;
      if (bestI < 0 || i < bestI || (i == bestI && w.length > best.length)) {
        bestI = i;
        best = w;
      }
    }
  }
  if (bestI >= 0) return _titleCase(best);
  var cut = t.length;
  for (final sep in const ['·', ',', ' - ']) {
    final i = t.indexOf(sep);
    if (i >= 0 && i < cut) cut = i;
  }
  final head = t.substring(0, cut).trim();
  return head.length <= 14 ? head : head.substring(0, 14).trimRight();
}

/// `Makkah › Madinah` for a bar label; '' when either place is unknown.
/// A trip that has no places of its own has them in its route.
String shortRoute(TripView t) {
  final legs = t.from.isEmpty && t.to.isEmpty
      ? t.route.split(RegExp(r'\s*›\s*|\s+to\s+'))
      : [t.from, t.to];
  if (legs.length != 2) return '';
  final a = _shortPlace(legs.first), b = _shortPlace(legs.last);
  if (a.isEmpty || b.isEmpty) return '';
  return '$a › $b';
}

/// Every press a trip can offer.
enum TripAction {
  assignDriver,
  changeDriver,
  removeDriver,
  markOnTheWay,
  markPickedUp,
  markDropped,
  markCompleted,
  backToDriverAssigned,
  backToOnTheWay,
  backToPickedUp,
  backToDropped,
  noShow,
  undoNoShow,
  cancel,
  undoCancel,
  addNote,
}

/// The movement steps and `Mark no-show` wait for the trip's day: its
/// board day is today or earlier in Saudi Arabia, or the pick-up is less
/// than 6 hours away (2.7).
bool _dayAllowsMovement(TripView t, DateTime now, OpsDay todaySa) {
  final d = t.boardDay;
  if (d != null && d <= todaySa) return true;
  final p = t.pickupAt;
  return p != null && p.difference(now.toUtc()) < const Duration(hours: 6);
}

/// The presses a trip offers to this login on this day (2.2, 2.7).
Set<TripAction> tripActions(TripView t,
    {required bool canEdit, required DateTime now, required OpsDay todaySa}) {
  if (!canEdit) return const {};
  if (t.booking.stage == BookingStage.cancelled) return {TripAction.addNote};
  final moves = _dayAllowsMovement(t, now, todaySa);
  return switch (t.step) {
    TripStep.requested => {
        TripAction.assignDriver,
        TripAction.cancel,
        TripAction.addNote,
      },
    TripStep.driverAssigned => {
        TripAction.changeDriver,
        TripAction.removeDriver,
        if (moves) TripAction.markOnTheWay,
        if (moves) TripAction.noShow,
        TripAction.cancel,
        TripAction.addNote,
      },
    TripStep.onTheWay => {
        TripAction.changeDriver,
        if (moves) TripAction.markPickedUp,
        TripAction.backToDriverAssigned,
        if (moves) TripAction.noShow,
        TripAction.cancel,
        TripAction.addNote,
      },
    TripStep.pickedUp => {
        if (moves) TripAction.markDropped,
        TripAction.backToOnTheWay,
        TripAction.addNote,
      },
    TripStep.dropped => {
        TripAction.markCompleted,
        TripAction.backToPickedUp,
        TripAction.addNote,
      },
    TripStep.completed => {TripAction.backToDropped, TripAction.addNote},
    TripStep.noShow => {TripAction.undoNoShow, TripAction.addNote},
    TripStep.cancelled => {
        if (boardCancelUndoable(t.booking, t.line, t.ops)) TripAction.undoCancel,
        TripAction.addNote,
      },
    TripStep.declined => {TripAction.addNote},
  };
}

/// The card's one button: `Assign driver` (dark) or the next movement
/// step (white); none on a closed trip, or a movement on a day that does
/// not allow it yet.
TripAction? cardAction(TripView t,
    {required bool canEdit, required DateTime now, required OpsDay todaySa}) {
  final allowed = tripActions(t, canEdit: canEdit, now: now, todaySa: todaySa);
  final candidate = switch (t.step) {
    TripStep.requested => TripAction.assignDriver,
    TripStep.driverAssigned => TripAction.markOnTheWay,
    TripStep.onTheWay => TripAction.markPickedUp,
    TripStep.pickedUp => TripAction.markDropped,
    TripStep.dropped => TripAction.markCompleted,
    _ => null,
  };
  return candidate != null && allowed.contains(candidate) ? candidate : null;
}

String? _verb(OpsHistoryEntry e) => switch (e.action) {
      'assignDriver' => 'Assigned',
      'changeDriver' => 'Driver changed',
      'unassignDriver' => 'Driver removed',
      'advance' => switch (e.to) {
          'onTheWay' => 'Marked on the way',
          'pickedUp' => 'Marked picked up',
          'dropped' => 'Marked dropped',
          'completed' => 'Completed',
          _ => null,
        },
      'back' => 'Moved back',
      'noShow' => 'Marked no-show',
      'undo' => 'No-show undone',
      'cancel' => 'Cancelled',
      'undoCancel' => 'Cancel undone',
      _ => null,
    };

/// The stamp under a trip's booking number (3.3.4), in Saudi time.
String tripStamp(TripView t,
    {required DateTime now, required Map<String, String> namesByEmail}) {
  final r = t.rescheduledFrom;
  if (r != null) {
    return 'Rescheduled since marked ${r.step.label.toLowerCase()} on '
        '${shortDate(r.day, weekday: false)}';
  }
  final last = t.ops.lastChange;
  final lastAt = last?.at;
  if (last != null && lastAt != null && last.to == t.step.id) {
    final driverEntry =
        last.action == 'assignDriver' || last.action == 'changeDriver';
    if (driverEntry && normName(last.driverName) != normName(t.driverName)) {
      // A booking edit changed the driver the board named. When it only
      // took the name off (S10), the step's own words below say so.
      if (!t.driverNameRemoved) return 'Driver changed on the booking';
    } else {
      final verb = _verb(last);
      if (verb != null) {
        return '$verb by ${shortName(last.byName, last.by)} · '
            '${stampWhen(lastAt, now, OpsZone.sa)}';
      }
    }
  }
  switch (t.step) {
    case TripStep.requested:
      if (t.driverNameRemoved) return 'Driver removed by a booking edit';
      final created = t.booking.createdAt;
      if (created == null) return '';
      final by = t.booking.createdBy;
      return 'Booking made by ${shortName(namesByEmail[by] ?? '', by)} · '
          '${stampWhen(created, now, OpsZone.sa)}';
    case TripStep.driverAssigned:
      return t.driverNameRemoved
          ? 'Driver name removed by a booking edit'
          : 'Driver set on the booking';
    case TripStep.cancelled:
      if (t.booking.stage == BookingStage.cancelled) {
        final c = t.booking.cancellation;
        final at = c.at;
        final who = shortName(namesByEmail[c.by] ?? '', c.by);
        return at == null
            ? 'Booking cancelled by $who'
            : 'Booking cancelled by $who · ${stampWhen(at, now, OpsZone.sa)}';
      }
      return 'Cancelled on the booking';
    case TripStep.declined:
      return 'Declined by the supplier';
    default:
      return 'Changed on the booking';
  }
}

/// One driver offered by the Assign dialog.
@immutable
class DriverOption {
  const DriverOption(this.choice,
      {this.tripsThatDay = const [], this.busyAt});
  final DriverChoice choice;

  /// The driver's other trips on the day (every department's, S23).
  final List<TripView> tripsThatDay;

  /// `HH:MM` of one of them within 90 minutes of this trip, else null.
  final String? busyAt;
}

/// The Assign dialog's list (4.3.3): saved active drivers first, then up
/// to 8 recent drivers not already saved (by name or by phone digits),
/// taken ONLY from lines that hold both a name and a driver phone (S9),
/// so every option carries a phone. Every option passes the two rules
/// `planOps` applies to a choice ([isDriverName], [hasDriverPhone]), so
/// an offered driver is never refused. [bookings] and [dayTrips] are the
/// UNSCOPED lists: the busy hint counts every department's trips and
/// shows only times (S23).
List<DriverOption> driverOptions({
  required List<SavedDriver> saved,
  required Iterable<ConfirmedBooking> bookings,
  required List<TripView> dayTrips,
  required TripView forTrip,
  String query = '',
}) {
  final q = normName(query);
  final qDigits = phoneDigits(query);
  // L9: a phone search has no letters and at least 3 digits.
  final byPhone =
      !RegExp(r'\p{L}', unicode: true).hasMatch(query) && qDigits.length >= 3;
  bool matches(String name, String phone, String vehicle) {
    if (q.isEmpty) return true;
    if (byPhone) return phoneDigits(phone).contains(qDigits);
    if (normName(name).contains(q)) return true;
    return normName(vehicle).contains(q);
  }

  final choices = <DriverChoice>[];
  final savedNames = <String>{};
  final savedPhones = <String>{};
  for (final s in saved) {
    // Inactive, or (in a hand-edited list) one planOps would refuse.
    if (!s.active || !isDriverName(s.name) || !hasDriverPhone(s.phone)) {
      continue;
    }
    savedNames.add(normName(s.name));
    savedPhones.add(phoneDigits(s.phone));
    if (!matches(s.name, s.phone, s.vehicle)) continue;
    choices.add(DriverChoice(
      name: s.name,
      phone: s.phone,
      vehicle: s.vehicle,
      source: DriverSource.saved,
      savedId: s.id,
    ));
  }
  // An inactive saved driver is still a saved driver: never offered
  // again as a "recent" one.
  for (final s in saved) {
    savedNames.add(normName(s.name));
    savedPhones.add(phoneDigits(s.phone));
  }

  final candidates = [
    for (final t in allTrips(bookings))
      if (isDriverName(t.driverName) && hasDriverPhone(t.driverPhone)) t,
  ]..sort((a, b) {
      final ma = a.pickupAt ?? a.line.startAt;
      final mb = b.pickupAt ?? b.line.startAt;
      if (ma == null && mb == null) return _compareTail(a, b);
      if (ma == null) return 1;
      if (mb == null) return -1;
      final c = mb.compareTo(ma);
      return c != 0 ? c : _compareTail(a, b);
    });
  final seenNames = <String>{...savedNames};
  final seenPhones = <String>{...savedPhones};
  var recent = 0;
  for (final t in candidates) {
    if (recent >= 8) break;
    final n = normName(t.driverName);
    final p = phoneDigits(t.driverPhone);
    if (seenNames.contains(n) || seenPhones.contains(p)) continue;
    seenNames.add(n);
    seenPhones.add(p);
    if (!matches(t.driverName, t.driverPhone, t.vehicle)) continue;
    recent++;
    choices.add(DriverChoice(
      name: t.driverName,
      phone: t.driverPhone,
      vehicle: t.vehicle,
      source: DriverSource.recent,
    ));
  }

  return [
    for (final c in choices) _optionFor(c, dayTrips, forTrip),
  ];
}

DriverOption _optionFor(
    DriverChoice c, List<TripView> dayTrips, TripView forTrip) {
  final name = normName(c.name);
  final digits = phoneDigits(c.phone);
  final mine = [
    for (final t in dayTrips)
      if (t.key != forTrip.key &&
          t.step != TripStep.cancelled &&
          t.step != TripStep.declined &&
          ((t.driverName.isNotEmpty && normName(t.driverName) == name) ||
              (digits.isNotEmpty && phoneDigits(t.driverPhone) == digits)))
        t,
  ]..sort(_compareTail);
  String? busy;
  final at = forTrip.pickupAt;
  if (at != null) {
    for (final t in mine) {
      final p = t.pickupAt;
      if (p == null) continue;
      if (p.difference(at).abs() <= const Duration(minutes: 90)) {
        busy = t.clock;
        break;
      }
    }
  }
  return DriverOption(c, tripsThatDay: mine, busyAt: busy);
}

/// The service of [t] as it is saved when the desk fills in what was
/// missing: what the window showed goes with it, so the words the board
/// read become facts of the booking, and its voucher prints them.
///
/// The day and the hour stand as the booking form writes them: the clock
/// text the voucher prints, and the same moment on a Lahore desk.
BookingComponent filledIn(TripView t,
    {OpsDay? day,
    String clock = '',
    String route = '',
    String vehicle = '',
    int? passengers}) {
  final d = day ?? t.day;
  final at = clock.isEmpty ? t.clock ?? '' : clock;
  String known(String typed, String shown) =>
      typed.trim().isEmpty ? shown : typed.trim();
  final way = known(route, t.route), car = known(vehicle, t.vehicle);
  final people = passengers ?? t.passengers;
  return t.line.copyWith(
    startAt: d == null
        ? null
        : at.isEmpty
            ? d.startUtc(OpsZone.pk.offsetHours)
            : instantAt(d, at, OpsZone.pk),
    fields: {
      ...t.line.fields,
      if (way.isNotEmpty) 'route': way,
      if (car.isNotEmpty) 'vehicle': car,
      if (people != null) 'pax': '$people',
      if (d != null) 'serviceDate': d.iso,
      if (at.isNotEmpty) 'pickupTime': at,
    },
  );
}

/// Whether the server's no-driver alert would fire for this trip, rule
/// for rule the JavaScript `tripNeedsDriver` (functions/board-alerts.js):
/// a live booking, a live transport line, no driver name, no driver
/// phone and no stored step marked on the trip's day.
bool tripNeedsDriverAlert(ConfirmedBooking b, BookingComponent line) {
  if (b.stage.isDormant) return false;
  if (line.kind != 'transport') return false;
  if (line.status == ComponentStatus.cancelled ||
      line.status == ComponentStatus.declined) {
    return false;
  }
  if (_text(line.fields['driverName']).isNotEmpty) return false;
  if (hasDriverPhone(line.fields['driverContact'])) return false;
  final ops = LineOps.of(b, line.id);
  return !(kTripOpsStatuses.contains(ops.status) &&
      ops.markedOn(voucherPickup(line).day));
}
