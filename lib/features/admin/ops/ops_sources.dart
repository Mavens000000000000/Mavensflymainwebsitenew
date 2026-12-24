/// Where the two boards' data comes from, and what each login sees
/// (design 3.10, C3, C4, C11).
///
/// The boards read the Booking CRM's 300-booking window plus ONE extra
/// realtime range query on `travelEndAt` (one field, both directions of
/// one order, no composite index), merged by booking number. One
/// listener serves today, tomorrow and every future day of BOTH boards;
/// only a past day opens a second one, and while a new range loads the
/// previous result stays on screen, so a board never blanks.
///
/// Department scoping is the CRM's own `visibleBookings`, composed here
/// (booking_providers.dart stays as it is), with one difference: each
/// desk sees its own board in full (C11).
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/dept_scope.dart';
import '../../../data/firebase/firebase_bootstrap.dart';
import '../../../data/models/booking_crm.dart';
import '../../../data/models/cms_models.dart';
import '../../../data/models/permissions.dart';
import '../admin_providers.dart';
import '../booking_providers.dart';
import 'ops_model.dart';
import 'ops_time.dart';
import 'stay_list_logic.dart' show StayQuery;
import 'stay_logic.dart' show StayTab;
import 'trip_logic.dart' show asksItsInvoice;

/// The range listener's cap (L7). When it is reached the board says so
/// and names the date from which bookings may be missing (5.8).
const kOpsRangeLimit = 600;

/// How far before the earliest day shown the range reaches back.
const kOpsRangeLookbackDays = 15;

/// "Now", for every board rule. Tests pin it.
final opsClockProvider =
    Provider<DateTime Function()>((ref) => () => DateTime.now().toUtc());

/// The range listener's key for a chosen day (C4): one key for today,
/// tomorrow and every later day of EITHER board, so they share one
/// listener; only a past day gets another.
String rangeKey(OpsDay chosen, OpsDay todayPk) {
  final yesterday = todayPk.addDays(-1);
  final from = chosen < yesterday ? chosen : yesterday;
  return from.addDays(-kOpsRangeLookbackDays).iso;
}

/// 00:00 Pakistan time of the key's first day, as the ISO string
/// `travelEndAt` is compared with.
String rangeLowerBoundIso(String key) {
  final day = OpsDay.tryParse(key.split('|').first);
  final start =
      day == null ? DateTime.utc(1970) : day.startUtc(OpsZone.pk.offsetHours);
  return start.toIso8601String();
}

/// Where a key of two days (`listRangeKey`, the Hotel List's older dates)
/// ends: 00:00 of the day after its second one. Null for a board's key,
/// which has no end.
String? rangeUpperBoundIso(String key) =>
    OpsDay.tryParse(key.split('|').elementAtOrNull(1))
        ?.addDays(1)
        .startUtc(OpsZone.pk.offsetHours)
        .toIso8601String();

/// One result of the range listener.
@immutable
class OpsRangeResult {
  const OpsRangeResult(this.bookings, {this.full = false, this.lastEnd});

  final List<ConfirmedBooking> bookings;

  /// The cap was reached: the bookings that end latest may be missing.
  final bool full;

  /// `travelEndAt` of the last document, for the range-full notice.
  final DateTime? lastEnd;
}

/// The last range result that arrived for a board, whatever its key: what
/// a board shows while a new key loads (C4).
class LastOpsRangeNotifier extends Notifier<OpsRangeResult?> {
  @override
  OpsRangeResult? build() => null;

  void record(OpsRangeResult result) => state = result;
}

final lastOpsRangeProvider =
    NotifierProvider<LastOpsRangeNotifier, OpsRangeResult?>(
        LastOpsRangeNotifier.new);

/// The bookings whose travel ends on or after the key's day (3.10), and
/// by its second day when it has one. Kept alive 10 minutes after the
/// last board is left, so going back and forth costs nothing.
final opsRangeBookingsProvider =
    StreamProvider.autoDispose.family<OpsRangeResult, String>((ref, key) {
  final link = ref.keepAlive();
  Timer? release;
  ref.onCancel(() {
    release?.cancel();
    release = Timer(const Duration(minutes: 10), link.close);
  });
  ref.onResume(() => release?.cancel());
  ref.onDispose(() => release?.cancel());

  // Each result is remembered, in the stream and never during a build;
  // the List's older dates never, they are no board's days.
  OpsRangeResult remember(OpsRangeResult r) {
    if (rangeUpperBoundIso(key) == null) {
      ref.read(lastOpsRangeProvider.notifier).record(r);
    }
    return r;
  }

  if (!FirebaseBootstrap.initialized) {
    return Stream.value(const OpsRangeResult([])).map(remember);
  }
  // A department's window already holds every booking it may read, so
  // it has no wider range to ask for (and the server would refuse it).
  final scope = ref.watch(viewScopeProvider);
  if (scope == null || !readsEveryBooking(scope)) {
    return Stream.value(const OpsRangeResult([])).map(remember);
  }
  return FirebaseFirestore.instance
      .collection('confirmedBookings')
      .where('travelEndAt',
          isGreaterThanOrEqualTo: rangeLowerBoundIso(key),
          isLessThan: rangeUpperBoundIso(key))
      .orderBy('travelEndAt')
      .limit(kOpsRangeLimit)
      .snapshots()
      .map((s) => remember(OpsRangeResult(
            [for (final d in s.docs) ConfirmedBooking.fromMap(d.id, d.data())],
            full: s.docs.length >= kOpsRangeLimit,
            lastEnd: s.docs.isEmpty
                ? null
                : DateTime.tryParse('${s.docs.last.data()['travelEndAt'] ?? ''}')
                    ?.toUtc(),
          )));
});

/// The newest of `updatedAt` and every board stamp of a booking (C3):
/// a board press does not move `updatedAt`, so two copies of one booking
/// can share it and still differ.
DateTime? opsFreshness(ConfirmedBooking b) {
  DateTime? best = b.updatedAt;
  for (final raw in b.ops.values) {
    final t = LineOps.fromMap(raw).freshness;
    if (t != null && (best == null || t.isAfter(best))) best = t;
  }
  return best;
}

/// The window and the range as one list by number; the fresher copy of a
/// booking wins, the range's on a tie.
List<ConfirmedBooking> mergeBookingSources(
    List<ConfirmedBooking> window, List<ConfirmedBooking> range) {
  final byNumber = <String, ConfirmedBooking>{};
  for (final b in [...window, ...range]) {
    final old = byNumber[b.number];
    if (old == null) {
      byNumber[b.number] = b;
      continue;
    }
    final fb = opsFreshness(b), fo = opsFreshness(old);
    if (fo == null || (fb != null && !fb.isBefore(fo))) byNumber[b.number] = b;
  }
  return byNumber.values.toList()
    ..sort((a, b) => a.number.compareTo(b.number));
}

/// The three logins that see every booking in the CRM: an owner
/// department login, a System Admin, and Accounts.
bool seesAllBookings(StaffMember? me) =>
    me != null &&
    (me.department == Department.superAdmin ||
        me.role == StaffRole.systemAdmin.id ||
        me.worksAccounts);

/// An owner login: the Super Admin department AND one of the owner
/// addresses, the same test as the CEO door (C7). A staff record that
/// only says "Super Admin" is not an owner.
bool isOwnerLogin(StaffMember? me) =>
    me != null &&
    me.department == Department.superAdmin &&
    kSuperAdminEmails.contains(me.email);

/// What a login sees on [desk]'s board: the desk sees its own board in
/// full (C11, lead decision); everyone else exactly what the Booking CRM
/// shows (L12).
List<ConfirmedBooking> opsVisibleBookings(
        List<ConfirmedBooking> all, StaffMember? me,
        {required Department desk}) =>
    me?.department == desk
        ? all
        : visibleBookings(all, me, salesOwnOnly: false);

/// What a board reads.
@immutable
class OpsBookings {
  const OpsBookings({
    this.bookings = const [],
    this.all = const [],
    this.rangeError,
    this.rangeFull = false,
    this.scoped = false,
    this.rangeLastEnd,
    this.rangeLoading = false,
  });

  /// Merged and scoped ([opsVisibleBookings]).
  final List<ConfirmedBooking> bookings;

  /// Merged and NOT scoped: ONLY for the driver busy hint, which shows
  /// times and counts and never a customer, a route or a number (S23).
  final List<ConfirmedBooking> all;

  /// The range listener failed; the board shows the window only.
  final Object? rangeError;
  final bool rangeFull;

  /// The login sees only its department's bookings and its own (S15).
  final bool scoped;
  final DateTime? rangeLastEnd;

  /// The key's own bookings are still on their way: until then the last
  /// range that arrived, of whatever dates, stands in for them (C4).
  final bool rangeLoading;
}

/// The cancelled invoices the trips of [bookings] must know of.
Set<String> cancelledFor(WidgetRef ref, Iterable<ConfirmedBooking> bookings) =>
    bookings.any(asksItsInvoice)
        ? ref.watch(cancelledInvoicesProvider)
        : const {};

/// The bookings of one board for one range key (3.10).
final opsBookingsProvider = Provider.autoDispose
    .family<AsyncValue<OpsBookings>, (String, Department)>((ref, arg) {
  final (key, desk) = arg;
  final window = ref.watch(confirmedBookingsProvider);
  final range = ref.watch(opsRangeBookingsProvider(key));
  final last = ref.watch(lastOpsRangeProvider);
  final me = ref.watch(staffSelfProvider).value;
  // C4: never blank while a new key loads.
  final rangeNow = range.value ?? (range.isLoading ? last : null);
  if (window.hasError && !window.hasValue) {
    return AsyncValue.error(
        window.error!, window.stackTrace ?? StackTrace.empty);
  }
  final windowValue = window.value;
  if (windowValue == null || (range.isLoading && rangeNow == null)) {
    return const AsyncValue.loading();
  }
  final merged = mergeBookingSources(
      windowValue, rangeNow?.bookings ?? const <ConfirmedBooking>[]);
  return AsyncValue.data(OpsBookings(
    bookings: opsVisibleBookings(merged, me, desk: desk),
    all: merged,
    rangeError: range.hasError ? range.error : null,
    rangeFull: rangeNow?.full ?? false,
    scoped: !seesAllBookings(me) && me?.department != desk,
    rangeLastEnd: rangeNow?.lastEnd,
    rangeLoading: range.isLoading && !range.hasValue,
  ));
});

/// The numbers of the cancelled invoices this login may see, from the list
/// the console holds anyway. Transport dispatch asks only while it shows a
/// trip an invoice made ([asksItsInvoice]); a login that may read no
/// invoice gets an empty answer, and its board is as it was.
final cancelledInvoicesProvider = Provider.autoDispose<Set<String>>((ref) => {
      for (final i in ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[])
        if (i.status == 'cancelled') i.number.trim(),
    });

/// `settings/transportDrivers`; a missing document is an empty list.
final transportDriversProvider = StreamProvider<List<SavedDriver>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('settings')
      .doc('transportDrivers')
      .snapshots()
      .map((d) => SavedDriver.listFrom(d.data()));
});

enum OpsDayKind { today, tomorrow, picked }

/// The day chosen on a board's band.
@immutable
class OpsDayPick {
  const OpsDayPick.today()
      : kind = OpsDayKind.today,
        day = null;
  const OpsDayPick.tomorrow()
      : kind = OpsDayKind.tomorrow,
        day = null;
  const OpsDayPick.picked(OpsDay this.day) : kind = OpsDayKind.picked;

  final OpsDayKind kind;
  final OpsDay? day;

  /// The calendar date this choice means, given the board's [today].
  OpsDay resolve(OpsDay today) => switch (kind) {
        OpsDayKind.today => today,
        OpsDayKind.tomorrow => today.addDays(1),
        OpsDayKind.picked => day ?? today,
      };

  @override
  bool operator ==(Object other) =>
      other is OpsDayPick && other.kind == kind && other.day == day;

  @override
  int get hashCode => Object.hash(kind, day);
}

/// A board's day buttons. Kept for the console session: leaving a board
/// and coming back keeps its day.
class OpsDayPickNotifier extends Notifier<OpsDayPick> {
  @override
  OpsDayPick build() => const OpsDayPick.today();

  void showToday() => state = const OpsDayPick.today();

  void showTomorrow() => state = const OpsDayPick.tomorrow();

  /// A picked day that is today or tomorrow lights that button instead.
  void pick(OpsDay day, OpsDay today) => state = day == today
      ? const OpsDayPick.today()
      : day == today.addDays(1)
          ? const OpsDayPick.tomorrow()
          : OpsDayPick.picked(day);
}

final transportDayProvider =
    NotifierProvider<OpsDayPickNotifier, OpsDayPick>(OpsDayPickNotifier.new);
final hotelDayProvider =
    NotifierProvider<OpsDayPickNotifier, OpsDayPick>(OpsDayPickNotifier.new);

/// The Transport board's three views.
enum TransportView { board, list, calendar }

class TransportViewNotifier extends Notifier<TransportView> {
  @override
  TransportView build() => TransportView.board;

  void show(TransportView view) => state = view;
}

final transportViewProvider =
    NotifierProvider<TransportViewNotifier, TransportView>(
        TransportViewNotifier.new);

/// Hotel check-ins' three views.
enum HotelView { board, list, calendar }

class HotelViewNotifier extends Notifier<HotelView> {
  @override
  HotelView build() => HotelView.board;

  void show(HotelView view) => state = view;
}

final hotelViewProvider =
    NotifierProvider<HotelViewNotifier, HotelView>(HotelViewNotifier.new);

/// The List's group, filters and search. Kept for the console session,
/// like the chosen day.
class HotelListQueryNotifier extends Notifier<StayQuery> {
  @override
  StayQuery build() => const StayQuery();

  void show(StayQuery query) => state = query;
}

final hotelListQueryProvider =
    NotifierProvider<HotelListQueryNotifier, StayQuery>(
        HotelListQueryNotifier.new);

/// The Hotel board's list.
class StayTabNotifier extends Notifier<StayTab> {
  @override
  StayTab build() => StayTab.arrivals;

  void show(StayTab tab) => state = tab;
}

final hotelTabProvider =
    NotifierProvider<StayTabNotifier, StayTab>(StayTabNotifier.new);
