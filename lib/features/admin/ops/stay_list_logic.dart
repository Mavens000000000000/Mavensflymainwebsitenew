/// The List and the Calendar of Hotel check-ins: which stays each group
/// holds and in which order, the filters and the search, the numbers on
/// the chips, the counts of a day, and which bookings the List reads
/// (D17).
///
/// Pure: no Flutter widget, no Firestore. Every day is a day in
/// Pakistan, handed in by the caller, never the device's.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../../data/models/booking_crm.dart' show BookingStage;
import 'ops_model.dart';
import 'ops_time.dart';
import 'stay_logic.dart';

/// How long a stay that is over stays in the two closed groups and in the
/// notice, in days. The board reads bookings just as far back.
const kStayRecentDays = 15;

/// The groups of the List, each a chip with its number.
enum StayListView {
  all('All'),
  upcomingIn('Upcoming check-ins'),
  todayIn('Today\'s check-ins'),
  inHouse('Currently checked in'),
  upcomingOut('Upcoming check-outs'),
  todayOut('Today\'s check-outs'),
  completed('Completed stays'),
  closed('Cancelled or no-show'),

  /// Its chip shows only while there are any.
  mismatch('Does not match its invoice');

  const StayListView(this.label);
  final String label;
}

/// Two days, both included.
typedef StayDates = ({OpsDay from, OpsDay to});

/// What the List shows: its group, its filters, its search. '' and null
/// are `All`.
@immutable
class StayQuery {
  const StayQuery({
    this.view = StayListView.upcomingIn,
    this.checkIn,
    this.checkOut,
    this.hotel = '',
    this.vendor = '',
    this.agent = '',
    this.customer = '',
    this.stage,
    this.search = '',
  });

  final StayListView view;
  final StayDates? checkIn, checkOut;
  final String hotel, vendor, agent, customer;

  /// The stage of the booking, not the step of the stay.
  final BookingStage? stage;
  final String search;

  bool get dated => checkIn != null || checkOut != null;

  /// Something is chosen in the filters.
  bool get hasFilters =>
      dated ||
      hotel.isNotEmpty ||
      vendor.isNotEmpty ||
      agent.isNotEmpty ||
      customer.isNotEmpty ||
      stage != null;

  /// The filters or the search hold stays back.
  bool get narrowed => hasFilters || search.trim().isNotEmpty;

  /// The same group with nothing held back.
  StayQuery get cleared => StayQuery(view: view);

  StayQuery copyWith({
    StayListView? view,
    StayDates? Function()? checkIn,
    StayDates? Function()? checkOut,
    String? hotel,
    String? vendor,
    String? agent,
    String? customer,
    BookingStage? Function()? stage,
    String? search,
  }) =>
      StayQuery(
        view: view ?? this.view,
        checkIn: checkIn == null ? this.checkIn : checkIn(),
        checkOut: checkOut == null ? this.checkOut : checkOut(),
        hotel: hotel ?? this.hotel,
        vendor: vendor ?? this.vendor,
        agent: agent ?? this.agent,
        customer: customer ?? this.customer,
        stage: stage == null ? this.stage : stage(),
        search: search ?? this.search,
      );

  @override
  bool operator ==(Object other) =>
      other is StayQuery &&
      other.view == view &&
      other.checkIn == checkIn &&
      other.checkOut == checkOut &&
      other.hotel == hotel &&
      other.vendor == vendor &&
      other.agent == agent &&
      other.customer == customer &&
      other.stage == stage &&
      other.search == search;

  @override
  int get hashCode => Object.hash(view, checkIn, checkOut, hotel, vendor,
      agent, customer, stage, search);
}

// ── Filters and search ──────────────────────────────────────────────────

bool _within(OpsDay? day, StayDates? dates) =>
    dates == null || (day != null && dates.from <= day && day <= dates.to);

bool _same(String a, String b) => a.toLowerCase() == b.toLowerCase();

/// Every word of [search] stands somewhere in what a clerk may look a
/// stay up by.
bool _found(StayView s, String search) {
  final words = search.trim().toLowerCase();
  if (words.isEmpty) return true;
  final text = [
    s.guest,
    ...s.guestNames,
    s.partyName,
    s.hotel,
    s.booking.number,
    s.invoice,
    s.confirmation,
  ].join('\n').toLowerCase();
  return words.split(RegExp(r'\s+')).every(text.contains);
}

bool _matches(StayView s, StayQuery q) =>
    _within(s.checkIn, q.checkIn) &&
    _within(s.checkOut, q.checkOut) &&
    (q.hotel.isEmpty || _same(s.hotel, q.hotel)) &&
    (q.vendor.isEmpty || _same(s.supplier, q.vendor)) &&
    (q.agent.isEmpty || (s.isAgent && _same(s.partyName, q.agent))) &&
    (q.customer.isEmpty || (!s.isAgent && _same(s.partyName, q.customer))) &&
    (q.stage == null || s.booking.stage == q.stage) &&
    _found(s, q.search);

/// The names the filters offer: each once, whatever its case, in order.
({
  List<String> hotels,
  List<String> vendors,
  List<String> agents,
  List<String> customers,
}) stayFilterOptions(List<StayView> stays) {
  List<String> names(Iterable<String> xs) {
    final byKey = <String, String>{
      for (final x in xs.toList().reversed)
        if (x.isNotEmpty) x.toLowerCase(): x,
    };
    return [for (final k in byKey.keys.toList()..sort()) byKey[k]!];
  }

  return (
    hotels: names(stays.map((s) => s.hotel)),
    vendors: names(stays.map((s) => s.supplier)),
    agents: names([for (final s in stays) if (s.isAgent) s.partyName]),
    customers: names([for (final s in stays) if (!s.isAgent) s.partyName]),
  );
}

// ── The groups ──────────────────────────────────────────────────────────

/// The day a stay ends: the day the guest really left, else its
/// check-out, else its check-in.
OpsDay _endDay(StayView s) {
  final left = s.step == StayStep.leftEarly ? s.ops.leftOn : null;
  return left ?? s.checkOut ?? s.checkIn;
}

bool _recent(StayView s, OpsDay todayPk) =>
    _endDay(s) >= todayPk.addDays(-kStayRecentDays);

int Function(StayView, StayView) _by(OpsDay Function(StayView) day,
        {bool newestFirst = false}) =>
    (a, b) {
      final r = day(a).compareTo(day(b));
      if (r != 0) return newestFirst ? -r : r;
      return compareStayPlace(a, b);
    };

final _byCheckIn = _by((s) => s.checkIn);
final _byCheckOut = _by((s) => s.checkOut ?? s.checkIn);

/// The stays of one group out of [stays], in its order. [dated] lifts the
/// 15 days of the closed groups.
List<StayView> _group(
    List<StayView> stays, StayListView view, bool dated, OpsDay todayPk) {
  List<StayView> where(bool Function(StayView) test,
          int Function(StayView, StayView) order) =>
      stays.where(test).toList()..sort(order);
  bool recent(StayView s) => dated || _recent(s, todayPk);
  bool out(StayView s) =>
      s.step == StayStep.checkedOut || s.step == StayStep.leftEarly;
  return switch (view) {
    StayListView.all => where((_) => true, _byCheckIn),
    StayListView.upcomingIn =>
      where((s) => s.checkIn > todayPk && s.step.notMarked, _byCheckIn),
    StayListView.todayIn => arrivingOn(stays, todayPk),
    StayListView.inHouse =>
      inHouseOn(stays, day: todayPk, todayPk: todayPk)..sort(_byCheckOut),
    StayListView.upcomingOut => where(
        (s) =>
            (s.checkOut ?? todayPk) > todayPk &&
            (s.step.notMarked || s.step == StayStep.checkedIn),
        _byCheckOut),
    StayListView.todayOut => leavingOn(stays, todayPk),
    StayListView.completed =>
      where((s) => out(s) && recent(s), _by(_endDay, newestFirst: true)),
    StayListView.closed => where((s) => s.step.isClosed && recent(s),
        _by((s) => s.checkIn, newestFirst: true)),
    StayListView.mismatch =>
      where((s) => s.mismatch.isNotEmpty && recent(s), _byCheckIn),
  };
}

/// The stays the List shows for [query], in the group's order.
List<StayView> staysFor(
        List<StayView> stays, StayQuery query, OpsDay todayPk) =>
    _group([for (final s in stays) if (_matches(s, query)) s], query.view,
        query.dated, todayPk);

/// How many stays each chip stands for, under the same filters.
Map<StayListView, int> stayViewCounts(
    List<StayView> stays, StayQuery query, OpsDay todayPk) {
  final kept = [for (final s in stays) if (_matches(s, query)) s];
  return {
    for (final v in StayListView.values)
      v: _group(kept, v, query.dated, todayPk).length,
  };
}

/// The stays the notice speaks of: they do not match their invoice and
/// are not over by more than 15 days.
int mismatchCount(List<StayView> stays, OpsDay todayPk) =>
    _group(stays, StayListView.mismatch, false, todayPk).length;

// ── The Calendar ────────────────────────────────────────────────────────

/// How many stays the band counts as arriving and leaving on each day
/// from [from] to [to]. A day with neither is not there.
Map<OpsDay, ({int arriving, int leaving})> stayDayCounts(
    List<StayView> stays, OpsDay from, OpsDay to) {
  final arriving = <OpsDay, int>{}, leaving = <OpsDay, int>{};
  for (final s in stays) {
    if (countsArriving(s)) {
      arriving.update(s.checkIn, (n) => n + 1, ifAbsent: () => 1);
    }
    final out = s.checkOut;
    if (out != null && countsLeaving(s)) {
      leaving.update(out, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  return {
    for (final day in {...arriving.keys, ...leaving.keys})
      if (from <= day && day <= to)
        day: (arriving: arriving[day] ?? 0, leaving: leaving[day] ?? 0),
  };
}

// ── What the List reads ─────────────────────────────────────────────────

/// How far after the last chosen day a booking may still end: its other
/// hotels, its return flight.
const _bookingTailDays = 60;

/// The range key of ops_sources.dart for [query]: the board's own, so the
/// List costs nothing more, unless the chosen dates begin before
/// yesterday; then those dates, 15 days before to 60 days after.
String listRangeKey(StayQuery query, OpsDay todayPk) {
  final yesterday = todayPk.addDays(-1);
  final board = yesterday.addDays(-kStayRecentDays).iso;
  final dates = [?query.checkIn, ?query.checkOut];
  if (dates.isEmpty) return board;
  final from = dates.map((d) => d.from).reduce((a, b) => b < a ? b : a);
  final to = dates.map((d) => d.to).reduce((a, b) => b > a ? b : a);
  if (from >= yesterday) return board;
  return '${from.addDays(-kStayRecentDays).iso}'
      '|${to.addDays(_bookingTailDays).iso}';
}
