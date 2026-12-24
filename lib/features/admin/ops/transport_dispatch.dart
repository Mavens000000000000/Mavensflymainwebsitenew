/// Transport dispatch: every transfer of the day on one board, so that
/// no trip is missed (owner approval 2026-12-08; design sections 2, 3
/// and 5).
///
/// One navy band with the four figures and the day buttons, the status
/// line, the view switch (Board, List, Calendar) with the Saudi and
/// Lahore clocks, the notices that apply, the next days that have
/// transfers, the transfers nobody entered a day for, then the chosen
/// view. The
/// board reads the bookings the Booking CRM reads plus the range query
/// of ops_sources.dart, department-scoped like the CRM except that the
/// Transport desk sees every trip (C11). Every layout decision is taken
/// once from W, the width inside the page padding (5.1), and a 30 s
/// timer keeps the clocks, the chips and the urgent outline current.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';
import '../../../data/models/permissions.dart';
import '../admin_providers.dart';
import '../booking_providers.dart';
import '../widgets/admin_responsive.dart';
import '../widgets/admin_ui.dart';
import '../widgets/console_components.dart';
import 'drivers_dialog.dart';
import 'ops_model.dart';
import 'ops_plan.dart';
import 'ops_press.dart';
import 'ops_sources.dart';
import 'ops_time.dart';
import 'ops_ui.dart';
import 'ops_writer.dart';
import 'transport_board.dart';
import 'transport_card.dart';
import 'transport_dialogs.dart';
import 'transport_list.dart';
import 'transport_timeline.dart';
import 'transport_undated.dart';
import 'trip_logic.dart';

typedef _Figure = ({String label, String value, String caption, bool warn});

/// What one build of the board read from its providers.
@immutable
class _BoardRead {
  const _BoardRead({
    required this.now,
    required this.todaySa,
    required this.pick,
    required this.day,
    required this.key,
    required this.async,
    required this.me,
    required this.names,
    required this.saved,
    required this.view,
    required this.cancelled,
  });

  /// The board's "now" (opsClockProvider).
  final DateTime now;

  /// Today in Saudi Arabia, the board's calendar.
  final OpsDay todaySa;

  /// The day buttons' choice, and the day it means.
  final OpsDayPick pick;
  final OpsDay day;

  /// The range listener's key of [day] (C4).
  final String key;
  final AsyncValue<OpsBookings> async;
  final StaffMember? me;

  /// Staff address to name, for the stamps.
  final Map<String, String> names;
  final List<SavedDriver> saved;
  final TransportView view;

  /// The invoices that no longer stand ([cancelledFor]).
  final Set<String> cancelled;
}

/// The Transport dispatch section of the console.
class TransportDispatchSection extends ConsumerStatefulWidget {
  const TransportDispatchSection({super.key});

  @override
  ConsumerState<TransportDispatchSection> createState() =>
      _TransportDispatchSectionState();
}

class _TransportDispatchSectionState
    extends ConsumerState<TransportDispatchSection> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // The clock pill, the chips and the urgent outline follow the time
    // (5.1). No looping animation anywhere.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Every provider is watched here, in build itself. A watch made in
    // the LayoutBuilder below would run after build has closed the
    // subscriptions of the previous build, so each rebuild (every 30 s,
    // every change of a booking) would drop and open them all again.
    final now = ref.watch(opsClockProvider)();
    final todaySa = saudiToday(now);
    final pick = ref.watch(transportDayProvider);
    final day = pick.resolve(todaySa);
    final key = rangeKey(day, pakistanToday(now));
    final async = ref.watch(opsBookingsProvider((key, Department.transport)));
    final read = _BoardRead(
      now: now,
      todaySa: todaySa,
      pick: pick,
      day: day,
      key: key,
      async: async,
      cancelled: cancelledFor(ref, async.value?.bookings ?? const []),
      me: ref.watch(staffSelfProvider).value,
      names: {
        for (final s
            in ref.watch(staffListProvider).value ?? const <StaffMember>[])
          s.email: s.name,
      },
      saved:
          ref.watch(transportDriversProvider).value ?? const <SavedDriver>[],
      view: ref.watch(transportViewProvider),
    );
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= AdminBreakpoints.narrow;
      final padding = wide
          ? const EdgeInsets.all(AppSpace.lg) // density: generous
          : const EdgeInsets.all(AppSpace.md);
      final layout = OpsLayout.of(box.maxWidth - padding.horizontal);
      return SingleChildScrollView(
        padding: padding,
        child: _page(context, layout, read),
      );
    });
  }

  /// A card or row button: `Assign driver` opens the Assign dialog, a
  /// movement step writes at once, with no question (5.3.1).
  Future<void> _onAction(TripView t, TripAction a) async {
    if (a == TripAction.assignDriver) {
      await showAssignDriverDialog(context, t);
      return;
    }
    final pressedAt = ref.read(opsClockProvider)();
    final writer = ref.read(opsWriterProvider);
    await runBoardPress(
      context,
      () => writer.run(tripCommand(t, a)),
      success: tripMoveSuccess(a, pressedAt) ?? '',
    );
  }

  /// `Pick a date`: the picker rings the Saudi today, not the device's
  /// (S22), from 60 days back to a year ahead.
  Future<void> _pickDate(OpsDay chosen) async {
    final todaySa = saudiToday(ref.read(opsClockProvider)());
    DateTime local(OpsDay d) => DateTime(d.year, d.month, d.day);
    final first = todaySa.addDays(-60);
    final last = todaySa.addDays(365);
    final initial = chosen < first
        ? first
        : chosen > last
            ? last
            : chosen;
    final picked = await showDatePicker(
      context: context,
      initialDate: local(initial),
      currentDate: local(todaySa),
      firstDate: local(first),
      lastDate: local(last),
    );
    if (picked == null || !mounted) return;
    ref
        .read(transportDayProvider.notifier)
        .pick(OpsDay(picked.year, picked.month, picked.day), todaySa);
  }

  Widget _page(BuildContext context, OpsLayout layout, _BoardRead read) {
    final now = read.now;
    final todaySa = read.todaySa;
    final pick = read.pick;
    final day = read.day;
    final key = read.key;
    final async = read.async;
    final me = read.me;
    final canEdit = staffCan(me, 'bookings.update');
    final owner = isOwnerLogin(me);
    final names = read.names;
    final saved = read.saved;
    final view = read.view;
    final ops = async.value;
    final all = ops == null
        ? const <TripView>[]
        : allTrips(ops.bookings, cancelledInvoices: read.cancelled);
    final trips = [for (final t in all) if (t.boardDay == day) t];
    final undated = undatedTrips(all, todaySa);
    final others = [
      for (final d in tripDays(all, todaySa))
        if (d.day != day) d,
    ];
    final env = TripBoardEnv(
      layout: layout,
      now: now,
      todaySa: todaySa,
      canEdit: canEdit,
      namesByEmail: names,
      onOpen: (t) => showTripDialog(context, t),
      onAction: _onAction,
    );
    final gap = layout.phone ? AppSpace.md : 20.0;
    final List<_Figure> figures = ops == null
        ? [
            (
              label: 'Trips ${dayWords(day, todaySa)}',
              value: '—',
              caption: 'Loading…',
              warn: false
            ),
            (label: 'Not assigned', value: '—', caption: 'Loading…', warn: false),
            (label: 'On the road', value: '—', caption: 'Loading…', warn: false),
            (label: 'Completed', value: '—', caption: 'Loading…', warn: false),
          ]
        : [
            for (final f
                in tripFigures(trips, now: now, day: day, todaySa: todaySa))
              (label: f.label, value: f.value, caption: f.caption, warn: f.warn),
          ];
    final quiet = AppType.bodySmall(color: cc.textSecondary);
    final scoped = ops != null && ops.scoped && me != null;
    final afterMidnight = ops != null && day == todaySa
        ? crossMidnightUrgent(ops.bookings,
            now: now, todaySa: todaySa, cancelledInvoices: read.cancelled)
        : const <TripView>[];
    final rangeError = ops?.rangeError;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpsBand(
          layout: layout,
          title: 'Transport dispatch',
          subtitle:
              'Every transfer of the day in one place, so that no trip is '
              'missed.',
          dateLabel: '${longDate(day)} · Saudi date',
          figures: figures,
          selected: switch (pick.kind) {
            OpsDayKind.today => OpsDayButton.today,
            OpsDayKind.tomorrow => OpsDayButton.tomorrow,
            OpsDayKind.picked => OpsDayButton.pick,
          },
          onToday: () => ref.read(transportDayProvider.notifier).showToday(),
          onTomorrow: () =>
              ref.read(transportDayProvider.notifier).showTomorrow(),
          onPickDate: () => _pickDate(day),
        ),
        SizedBox(height: gap),
        OpsStatusBox(
          sentence: 'Every change is made by a staff member and is stamped '
              'with who and when.',
          steps: _legendSteps(),
          whenNeeded: _legendWhenNeeded(),
          showSteps: !layout.phone,
        ),
        SizedBox(height: gap),
        _controls(context, layout, view, owner, now),
        if (!canEdit) ...[
          const SizedBox(height: AppSpace.sm),
          Text('View only — changes need "bookings.update".', style: quiet),
        ],
        if (scoped) ...[
          const SizedBox(height: AppSpace.sm),
          Text(
              'You see the bookings of ${me.department.label} and the ones '
              'assigned to you. The figures count these only.',
              style: quiet),
        ],
        if (afterMidnight.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          OpsNoticeRow(
            afterMidnight.length == 1
                ? '1 trip after midnight starts within 2 hours and has no '
                    'driver.'
                : '${afterMidnight.length} trips after midnight start within '
                    '2 hours and have no driver.',
            actionLabel: 'Show tomorrow',
            onAction: () =>
                ref.read(transportDayProvider.notifier).showTomorrow(),
          ),
        ],
        if (rangeError != null) ...[
          const SizedBox(height: AppSpace.sm),
          OpsNoticeRow(
            'Could not load the trips of older bookings: '
            '${_shortError(rangeError)}. The board shows only the bookings '
            'changed most recently.',
            actionLabel: 'Try again',
            onAction: () => ref.invalidate(opsRangeBookingsProvider(key)),
          ),
        ],
        if (ops != null && ops.rangeFull) ...[
          const SizedBox(height: AppSpace.sm),
          OpsNoticeRow(_rangeFullText(ops.rangeLastEnd)),
        ],
        if (others.isNotEmpty) ...[
          const SizedBox(height: AppSpace.smd),
          NextTransferDays(
            days: others,
            layout: layout,
            onDay: (d) =>
                ref.read(transportDayProvider.notifier).pick(d, todaySa),
          ),
        ],
        if (undated.isNotEmpty) ...[
          SizedBox(height: gap),
          UndatedTransfers(trips: undated, env: env),
        ],
        SizedBox(height: gap),
        _body(context, async, ops, trips, saved, day, view, env, key, scoped),
        if (layout.phone) ...[
          SizedBox(height: gap),
          OpsLegendCard(
              steps: _legendSteps(), whenNeeded: _legendWhenNeeded()),
        ],
      ],
    );
  }

  /// The step chips with their numbers (5.1.2).
  List<Widget> _legendSteps() => [
        tripStepChip(TripStep.requested, text: '1 Requested'),
        tripStepChip(TripStep.driverAssigned, text: '2 Driver assigned'),
        tripStepChip(TripStep.onTheWay, text: '3 On the way'),
        tripStepChip(TripStep.pickedUp, text: '4 Picked up'),
        tripStepChip(TripStep.dropped, text: '5 Dropped'),
        tripStepChip(TripStep.completed, text: '6 Completed'),
      ];

  List<Widget> _legendWhenNeeded() => [
        tripStepChip(TripStep.cancelled),
        tripStepChip(TripStep.noShow),
      ];

  /// The view switch, the clock and (owners only) `Manage drivers`.
  Widget _controls(BuildContext context, OpsLayout layout, TransportView view,
      bool owner, DateTime now) {
    final filter = SegmentedFilter(
      options: const [
        SegmentedOption('Board', icon: Icons.view_kanban_outlined),
        SegmentedOption('List', icon: Icons.view_list_outlined),
        SegmentedOption('Calendar', icon: Icons.calendar_today_outlined),
      ],
      selectedIndex: view.index,
      onChanged: (i) => ref
          .read(transportViewProvider.notifier)
          .show(TransportView.values[i]),
    );
    final saudi = clockOf(now, OpsZone.sa.offsetHours);
    final lahore = clockOf(now, OpsZone.pk.offsetHours);
    final manage = OutlinedButton.icon(
      icon: const Icon(Icons.badge_outlined, size: 17),
      label: const Text('Manage drivers'),
      onPressed: () => showManageDriversDialog(context),
    );
    if (layout.phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          filter,
          const SizedBox(height: AppSpace.sm),
          OpsClockPill(saudi: saudi, lahore: lahore, plain: true),
          if (owner) ...[
            const SizedBox(height: AppSpace.sm),
            SizedBox(height: 44, child: manage),
          ],
        ],
      );
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpace.smd,
      runSpacing: AppSpace.sm,
      children: [
        filter,
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OpsClockPill(saudi: saudi, lahore: lahore),
            if (owner) manage,
          ],
        ),
      ],
    );
  }

  /// The chosen view, or the state that stands in its place (5.8).
  Widget _body(
    BuildContext context,
    AsyncValue<OpsBookings> async,
    OpsBookings? ops,
    List<TripView> trips,
    List<SavedDriver> saved,
    OpsDay day,
    TransportView view,
    TripBoardEnv env,
    String key,
    bool scoped,
  ) {
    if (ops == null) {
      if (async.hasError) {
        return AsyncSection<OpsBookings>(
          value: async,
          what: 'the trips',
          onRetry: () {
            ref.invalidate(confirmedBookingsProvider);
            ref.invalidate(opsRangeBookingsProvider(key));
          },
          builder: (_) => const SizedBox.shrink(),
        );
      }
      return ConsoleTableSkeleton(rows: 6);
    }
    final layout = env.layout;
    if (view == TransportView.list && layout.listTable) {
      return TransportList(trips: trips, env: env, day: day);
    }
    if (trips.isEmpty) return _empty(day, scoped);
    return switch (view) {
      TransportView.board => TransportBoard(
          trips: trips,
          env: env,
          timeline:
              DayTimelineCard(trips: trips, saved: saved, day: day, env: env),
        ),
      TransportView.list => TransportList(trips: trips, env: env, day: day),
      TransportView.calendar => DayTimelineCard(
          trips: trips, saved: saved, day: day, env: env, large: true),
    };
  }

  /// No trip on the chosen day: the band, the status line and the
  /// controls stay, and one panel says so (5.8).
  Widget _empty(OpsDay day, bool scoped) {
    final date = DateFormat('EEEE, d MMMM').format(day.asUtcDate);
    return AdminPanel(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: AppSpace.xl),
      child: EmptyState.noneExist(
        icon: Icons.directions_bus_outlined,
        title: 'No transfers on this day',
        message: scoped
            ? 'No booking you can see has a transport line with a pick-up on '
                '$date.'
            : 'No booking has a transport line with a pick-up on $date.',
      ),
    );
  }

  /// The range-full notice (5.8, S5), naming the latest end date loaded.
  static String _rangeFullText(DateTime? lastEnd) {
    const head = 'The board loaded its limit of $kOpsRangeLimit bookings.';
    const tail = 'Search the Booking CRM if a trip is missing.';
    if (lastEnd == null) return '$head $tail';
    final date = shortDate(OpsDay.ofInstant(lastEnd, OpsZone.pk.offsetHours),
        weekday: false);
    return '$head Trips of bookings that end after $date may be missing, '
        'including long packages travelling now. $tail';
  }

  /// The first line of an error, short enough for a notice.
  static String _shortError(Object error) {
    var s = '$error'.split('\n').first.trim();
    if (s.length > 120) s = '${s.substring(0, 120).trimRight()}…';
    while (s.endsWith('.')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }
}
