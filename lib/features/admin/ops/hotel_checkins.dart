/// Hotel check-ins: who arrives, who is in house and who leaves (owner
/// approval 2026-12-08; design sections 5.5-5.8).
///
/// One page: the navy band with the day's four figures and the day
/// buttons, and under it one of three views (D17). The Board: the status
/// box, the four lists (Arrivals, In house, Departures, All), the
/// notices, and the stays of the chosen list, grouped: a table from
/// W 1060 up, cards below it, two across, one across on a phone. The
/// List: every stay by group, search and filter (hotel_stays_list.dart).
/// The Calendar: a month of arrivals and departures (hotel_overview.dart).
///
/// Every layout decision is taken ONCE from W, the width inside the page
/// padding ([OpsLayout]). Days are Pakistan calendar days; the flags
/// are relative to today whatever day is chosen, and turn amber at
/// 03:00 PKT (data C9). A 30-second timer keeps them current.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import 'hotel_dialogs.dart';
import 'hotel_overview.dart';
import 'hotel_stay_card.dart';
import 'hotel_stays_list.dart';
import 'hotel_stays_table.dart';
import 'ops_model.dart';
import 'ops_sources.dart';
import 'ops_time.dart';
import 'ops_ui.dart';
import 'ops_writer.dart';
import 'stay_list_logic.dart';
import 'stay_logic.dart';

/// The Hotel check-ins section of the console.
class HotelCheckinsSection extends ConsumerStatefulWidget {
  const HotelCheckinsSection({super.key});

  @override
  ConsumerState<HotelCheckinsSection> createState() =>
      _HotelCheckinsSectionState();
}

/// The steps of a stay, in the order they happen (5.1.2).
List<Widget> _legendSteps() => [
      for (final s in [
        StayStep.reserved,
        StayStep.confirmed,
        StayStep.checkedIn,
        StayStep.checkedOut,
      ])
        stayStepChip(s),
    ];

/// The steps only some stays need.
List<Widget> _legendWhenNeeded() => [
      for (final s in [
        StayStep.noShow,
        StayStep.cancelled,
        StayStep.leftEarly,
      ])
        stayStepChip(s),
    ];

const _title = 'Hotel check-ins';
const _subtitle = 'Who arrives today, who is in house and who leaves today.';
const _sentence = 'A status changes only when a member of staff presses '
    'the button, or takes the stay off its invoice. Nothing changes by '
    'itself when a date passes.';
const _hint = 'Stays that need attention come first.';
const _viewOnly = 'View only — changes need "bookings.update".';

class _HotelCheckinsSectionState extends ConsumerState<HotelCheckinsSection> {
  Timer? _tick;

  /// Cards instead of the table, on a window wide enough for either.
  bool _asCards = false;

  /// The List's cards stand in another kind of scroll view than the rest:
  /// this keeps the page where it is when the view changes.
  final _scroll = TrackingScrollController();

  /// The view switch keeps the keyboard's focus when a press on it changes
  /// what is under it.
  final _viewsKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // The flags, their tones and the buttons follow the clock (03:00
    // PKT, midnight): no animation, a rebuild.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _pickDate(OpsDay chosen, OpsDay todayPk) async {
    DateTime local(OpsDay d) => DateTime(d.year, d.month, d.day);
    final first = todayPk.addDays(-60);
    final last = todayPk.addDays(365);
    final initial = chosen < first
        ? first
        : chosen > last
            ? last
            : chosen;
    // The picker rings the board's today, the Pakistan date, not the
    // device's (S22); the day picked is read as a calendar date.
    final picked = await showDatePicker(
      context: context,
      initialDate: local(initial),
      currentDate: local(todayPk),
      firstDate: local(first),
      lastDate: local(last),
    );
    if (picked == null || !mounted) return;
    ref
        .read(hotelDayProvider.notifier)
        .pick(OpsDay(picked.year, picked.month, picked.day), todayPk);
  }

  void _open(StayView s) => showStayDialog(context, s.key);

  /// The stays the notice speaks of, in the List, with nothing held back.
  void _showMismatches() {
    ref
        .read(hotelListQueryProvider.notifier)
        .show(const StayQuery(view: StayListView.mismatch));
    ref.read(hotelViewProvider.notifier).show(HotelView.list);
  }

  /// A day pressed in the Calendar, on the Board, from its top.
  void _openDay(OpsDay day, OpsDay todayPk) {
    ref.read(hotelDayProvider.notifier).pick(day, todayPk);
    ref.read(hotelViewProvider.notifier).show(HotelView.board);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _press(StayView s, StayButton button, ValueChanged<bool> busy) {
    // The board's own context runs the press: a row or a card can leave
    // its list when its stay changes, the board stays (Y33).
    return runStayAction(
      context,
      writer: ref.read(opsWriterProvider),
      clock: ref.read(opsClockProvider),
      stay: s,
      action: button.action,
      onBusy: busy,
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(opsClockProvider)();
    final todayPk = pakistanToday(now);
    final alarm = alarmDay(now);
    final pick = ref.watch(hotelDayProvider);
    final day = pick.resolve(todayPk);
    final key = rangeKey(day, todayPk);
    final tab = ref.watch(hotelTabProvider);
    final async = ref.watch(opsBookingsProvider((key, Department.hotels)));
    final me = ref.watch(staffSelfProvider).value;
    final canEdit = staffCan(me, 'bookings.update');
    final data = async.value;
    // EVERY stay, scoped: the lists choose the day themselves, and the
    // not-marked groups need the earlier days (Y23).
    final stays = data == null ? null : allStays(data.bookings);

    final view = ref.watch(hotelViewProvider);
    final query = ref.watch(hotelListQueryProvider);
    // The board's own listener, unless older dates are chosen (D17).
    final listKey = listRangeKey(query, todayPk);
    final list = view == HotelView.list
        ? ref.watch(opsBookingsProvider((listKey, Department.hotels)))
        : null;
    final listData = list?.value;
    // Other dates' stays never stand in for the chosen ones.
    final listStays = listData == null || listData.rangeLoading
        ? null
        : identical(listData, data)
            ? stays
            : allStays(listData.bookings);
    final shown =
        listStays == null ? null : staysFor(listStays, query, todayPk);

    return LayoutBuilder(builder: (context, constraints) {
      final pane = constraints.maxWidth;
      final narrow = pane < AdminBreakpoints.narrow;
      final pad = narrow ? AppSpace.md : AppSpace.lg;
      final layout = OpsLayout.of(pane - 2 * pad);
      final phone = layout.phone;
      final gap = phone ? AppSpace.md : 20.0;

      final figures = stays == null
          ? _loadingFigures(day, todayPk)
          : [
              for (final f in stayFigures(stays, day: day, todayPk: todayPk))
                (
                  label: f.label,
                  value: f.value,
                  caption: f.caption,
                  warn: f.warn,
                ),
            ];
      final counts = stays == null
          ? null
          : stayTabCounts(stays, day: day, todayPk: todayPk);

      final children = <Widget>[
        OpsBand(
          layout: layout,
          title: _title,
          subtitle: _subtitle,
          dateLabel: longDate(day),
          figures: figures,
          selected: switch (pick.kind) {
            OpsDayKind.today => OpsDayButton.today,
            OpsDayKind.tomorrow => OpsDayButton.tomorrow,
            OpsDayKind.picked => OpsDayButton.pick,
          },
          onToday: () => ref.read(hotelDayProvider.notifier).showToday(),
          onTomorrow: () =>
              ref.read(hotelDayProvider.notifier).showTomorrow(),
          onPickDate: () => _pickDate(day, todayPk),
        ),
        SizedBox(height: gap),
        // Straight under the band, so it stands still under the finger
        // whichever view is chosen.
        _views(view),
        const SizedBox(height: AppSpace.smd),
        ...switch (view) {
          HotelView.board => [
              OpsStatusBox(
                sentence: _sentence,
                steps: _legendSteps(),
                whenNeeded: _legendWhenNeeded(),
                showSteps: !phone,
              ),
              SizedBox(height: gap),
              ..._controls(layout, tab, counts),
              ..._lines(data, me, canEdit, key),
              ..._mismatches(stays, todayPk),
              SizedBox(height: gap),
              _body(
                layout: layout,
                async: async,
                stays: stays,
                tab: tab,
                day: day,
                todayPk: todayPk,
                alarm: alarm,
                now: now,
                canEdit: canEdit,
                scoped: data?.scoped ?? false,
                key: key,
              ),
              if (data != null) ..._undated(data),
              if (phone) ...[
                const SizedBox(height: AppSpace.md),
                OpsLegendCard(
                    steps: _legendSteps(), whenNeeded: _legendWhenNeeded()),
              ],
            ],
          HotelView.list => [
              // Keyed: a notice that comes or goes above it must not take
              // the words being typed.
              HotelListControls(
                key: const ValueKey('stays-list'),
                layout: layout,
                stays: listStays,
                shown: shown?.length,
                todayPk: todayPk,
              ),
              ..._lines(listData, me, true, listKey, list: true),
              if (query.view != StayListView.mismatch)
                ..._mismatches(stays, todayPk),
              const SizedBox(height: AppSpace.smd),
              if (list!.hasError && !list.hasValue)
                _failed(list, listKey)
              else if (shown == null)
                const ConsoleTableSkeleton(rows: 6)
              else if (shown.isEmpty)
                HotelListEmpty(
                  query: query,
                  onClear: () => ref
                      .read(hotelListQueryProvider.notifier)
                      .show(query.cleared),
                )
              else if (layout.staysTable)
                HotelListTable(
                  stays: shown,
                  todayPk: todayPk,
                  alarmDay: alarm,
                  onOpen: (s) =>
                      showStayDialog(context, s.key, rangeKey: listKey),
                ),
            ],
          HotelView.calendar => [
              ..._lines(data, me, true, key),
              const SizedBox(height: AppSpace.sm),
              if (async.hasError && !async.hasValue)
                _failed(async, key)
              else
                HotelOverview(
                  key: const ValueKey('stays-calendar'),
                  layout: layout,
                  stays: stays,
                  todayPk: todayPk,
                  onDay: (d) => _openDay(d, todayPk),
                ),
            ],
        },
      ];

      final edge = narrow
          ? const EdgeInsets.all(AppSpace.md)
          : const EdgeInsets.all(AppSpace.lg); // density: generous
      final page = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
      if (view != HotelView.list || layout.staysTable) {
        return SingleChildScrollView(
            controller: _scroll, padding: edge, child: page);
      }
      // The List's cards are a sliver: only the ones on screen are built,
      // so 300 stays do not weigh on a phone. The same scroll view when
      // there are none, or the words being typed would lose their field.
      final cards = shown != null && shown.isNotEmpty;
      return CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverPadding(
            padding: cards ? edge.copyWith(bottom: 0) : edge,
            sliver: SliverToBoxAdapter(child: page),
          ),
          if (cards)
            SliverPadding(
              padding: edge.copyWith(top: 0),
              sliver: HotelListCards(
                stays: shown,
                layout: layout,
                now: now,
                todayPk: todayPk,
                alarmDay: alarm,
                onOpen: (s) =>
                    showStayDialog(context, s.key, rangeKey: listKey),
              ),
            ),
        ],
      );
    });
  }

  /// Board, List or Calendar, as on the Transport board.
  Widget _views(HotelView view) => Align(
        alignment: Alignment.centerLeft,
        child: SegmentedFilter(
          key: _viewsKey,
          options: const [
            SegmentedOption('Board', icon: Icons.view_kanban_outlined),
            SegmentedOption('List', icon: Icons.view_list_outlined),
            SegmentedOption('Calendar', icon: Icons.calendar_today_outlined),
          ],
          selectedIndex: view.index,
          onChanged: (i) =>
              ref.read(hotelViewProvider.notifier).show(HotelView.values[i]),
        ),
      );

  /// How many stays do not match their invoice (D17).
  List<Widget> _mismatches(List<StayView>? stays, OpsDay todayPk) {
    final n = stays == null ? 0 : mismatchCount(stays, todayPk);
    if (n == 0) return const [];
    return [
      const SizedBox(height: AppSpace.sm),
      OpsNoticeRow(
        n == 1
            ? '1 stay does not match its invoice.'
            : '$n stays do not match their invoice.',
        actionLabel: 'Show them',
        onAction: _showMismatches,
      ),
    ];
  }

  /// The bookings themselves could not be loaded.
  Widget _failed(AsyncValue<OpsBookings> async, String key) =>
      AsyncSection<OpsBookings>(
        value: async,
        what: 'the stays',
        onRetry: () {
          ref.invalidate(confirmedBookingsProvider);
          ref.invalidate(opsRangeBookingsProvider(key));
        },
        builder: (_) => const SizedBox.shrink(),
      );

  /// The four figures before the data has arrived: their own labels,
  /// `—` and `Loading…` (Y16), never 0.
  static List<({String label, String value, String caption, bool warn})>
      _loadingFigures(OpsDay day, OpsDay todayPk) {
    final words = dayWords(day, todayPk);
    return [
      for (final label in [
        'Arriving $words',
        'In house',
        'Leaving $words',
        'No confirmation number',
      ])
        (label: label, value: '—', caption: 'Loading…', warn: false),
    ];
  }

  /// The four lists and the hint. On a phone the lists share the width
  /// in the compact filter, so all four show whole (UX S10).
  List<Widget> _controls(
      OpsLayout layout, StayTab tab, Map<StayTab, int>? counts) {
    final filter = SegmentedFilter(
      compact: layout.phone,
      options: [
        SegmentedOption('Arrivals', count: counts?[StayTab.arrivals]),
        SegmentedOption('In house', count: counts?[StayTab.inHouse]),
        SegmentedOption('Departures', count: counts?[StayTab.departures]),
        SegmentedOption('All', count: counts?[StayTab.all]),
      ],
      selectedIndex: tab.index,
      onChanged: (i) =>
          ref.read(hotelTabProvider.notifier).show(StayTab.values[i]),
    );
    final hint = Text(_hint,
        style:
            AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 13));
    if (layout.phone) {
      return [filter, const SizedBox(height: AppSpace.sm), hint];
    }
    final view = layout.staysTable
        ? SegmentedButton<bool>(
            key: const ValueKey('stays-view'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                  value: false,
                  icon: Icon(Icons.table_rows_outlined, size: 16),
                  label: Text('Table')),
              ButtonSegment(
                  value: true,
                  icon: Icon(Icons.grid_view_outlined, size: 16),
                  label: Text('Cards')),
            ],
            selected: {_asCards},
            onSelectionChanged: (v) => setState(() => _asCards = v.first),
          )
        : null;
    return [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpace.md,
        runSpacing: AppSpace.sm,
        children: [filter, ?view, hint],
      ),
    ];
  }

  /// The quiet lines under the controls: view only, the scoped login,
  /// and the notices of the range listener (5.8). The view-only line
  /// waits for the login: while it loads, nobody is known to lack the
  /// permission yet.
  ///
  /// The List has its own words for its own dates ([list]).
  List<Widget> _lines(
      OpsBookings? data, StaffMember? me, bool canEdit, String key,
      {bool list = false}) {
    final quiet = AppType.bodySmall(color: cc.textSecondary);
    final lastEnd = data?.rangeLastEnd;
    final rangeError = data?.rangeError;
    return [
      if (me != null && !canEdit) ...[
        const SizedBox(height: AppSpace.sm),
        Text(_viewOnly, style: quiet),
      ],
      if (data != null && data.scoped && me != null) ...[
        const SizedBox(height: AppSpace.sm),
        Text(
          'You see the bookings of ${me.department.label} and the ones '
          'assigned to you. The figures count these only.',
          style: quiet,
        ),
      ],
      if (rangeError != null) ...[
        const SizedBox(height: AppSpace.sm),
        OpsNoticeRow(
          'Could not load the stays of older bookings: '
          '${_shortError(rangeError)}. The ${list ? 'list' : 'board'} shows '
          'only the bookings changed most recently.',
          actionLabel: 'Try again',
          onAction: () => ref.invalidate(opsRangeBookingsProvider(key)),
        ),
      ],
      if (data != null && data.rangeFull && lastEnd != null) ...[
        const SizedBox(height: AppSpace.sm),
        OpsNoticeRow(
          list
              ? 'The list loaded its limit of $kOpsRangeLimit bookings. '
                  'Choose shorter dates to see every stay.'
              : 'The board loaded its limit of $kOpsRangeLimit bookings. '
                  'Stays of bookings that end after ${_endDay(lastEnd)} may '
                  'be missing, including long packages travelling now. '
                  'Search the Booking CRM if a stay is missing.',
        ),
      ],
    ];
  }

  /// `14 Feb`: the Pakistan date of the latest end the range loaded.
  static String _endDay(DateTime lastEnd) => shortDate(
      OpsDay.ofInstant(lastEnd, OpsZone.pk.offsetHours),
      weekday: false);

  /// The first line of an error, as the range notice names it.
  static String _shortError(Object error) {
    final line = '$error'.trim().split('\n').first.trim();
    return line.endsWith('.') ? line.substring(0, line.length - 1) : line;
  }

  Widget _body({
    required OpsLayout layout,
    required AsyncValue<OpsBookings> async,
    required List<StayView>? stays,
    required StayTab tab,
    required OpsDay day,
    required OpsDay todayPk,
    required OpsDay alarm,
    required DateTime now,
    required bool canEdit,
    required bool scoped,
    required String key,
  }) {
    if (async.hasError && !async.hasValue) return _failed(async, key);
    if (stays == null) return const ConsoleTableSkeleton(rows: 6);
    final groups = stayGroups(stays, tab, day: day, todayPk: todayPk);
    if (groups.isEmpty) return _empty(tab, day, todayPk, scoped);
    if (layout.staysTable && !_asCards) {
      return StaysTable(
        layout: layout,
        tab: tab,
        day: day,
        todayPk: todayPk,
        alarmDay: alarm,
        now: now,
        canEdit: canEdit,
        groups: groups,
        onOpen: _open,
        onPress: _press,
      );
    }
    return _cards(layout, groups, tab, todayPk, alarm, now, canEdit);
  }

  /// The stays as cards under their group headers, two across, one
  /// across on a phone, then the foot hint (5.5.2, 5.5.4).
  ///
  /// A key only matches among siblings, so every card is a keyed child
  /// of one parent: the page's column on a phone, its group's [Wrap]
  /// two across, each [Wrap] keyed by its group's title. When a stay
  /// before a card leaves the list (a colleague marks it), the card
  /// keeps its state, a press still `Saving…` and the keyboard focus,
  /// as a table row does, instead of being built again in a new place.
  Widget _cards(OpsLayout layout, List<StayGroup> groups, StayTab tab,
      OpsDay todayPk, OpsDay alarm, DateTime now, bool canEdit) {
    Widget card(StayView s, {Key? key}) => StayCard(
          key: key,
          stay: s,
          tab: tab,
          layout: layout,
          now: now,
          todayPk: todayPk,
          alarmDay: alarm,
          canEdit: canEdit,
          onOpen: _open,
          onPress: _press,
        );
    // Two across: half the width each, 12 between them.
    final half = (layout.w - AppSpace.smd) / 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var g = 0; g < groups.length; g++) ...[
          if (g > 0) const SizedBox(height: 20),
          _GroupHeader(groups[g].title, groups[g].stays.length),
          const SizedBox(height: AppSpace.sm),
          if (layout.phone)
            for (var i = 0; i < groups[g].stays.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpace.smd),
              card(groups[g].stays[i],
                  key: ValueKey(groups[g].stays[i].key)),
            ]
          else
            Wrap(
              key: ValueKey(groups[g].title),
              spacing: AppSpace.smd,
              runSpacing: AppSpace.smd,
              children: [
                for (final s in groups[g].stays)
                  SizedBox(
                      key: ValueKey(s.key), width: half, child: card(s)),
              ],
            ),
        ],
        const SizedBox(height: AppSpace.smd),
        Text(kStayFootHint,
            style: AppType.bodySmall(color: cc.textTertiary)
                .copyWith(fontSize: 12.5)),
      ],
    );
  }

  /// A list with nothing in it on the chosen day (5.8).
  Widget _empty(StayTab tab, OpsDay day, OpsDay todayPk, bool scoped) {
    final named = stayLongDay(day);
    final nobody = scoped ? 'No hotel stay you can see' : 'No hotel stay';
    final (title, message) = switch (tab) {
      StayTab.arrivals => (
          'No arrivals on this day',
          '$nobody checks in on $named, and no earlier stay is waiting to '
              'be marked.',
        ),
      StayTab.inHouse => (
          'Nobody is in house',
          day == todayPk
              ? 'No guest is marked as checked in.'
              : 'No stay covers $named.',
        ),
      StayTab.departures => (
          'No departures on this day',
          '$nobody checks out on $named.',
        ),
      StayTab.all => ('No hotel stays on this day', '$nobody touches $named.'),
    };
    return AdminPanel(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: AppSpace.xl),
      child: EmptyState.noneExist(
        icon: Icons.bed_outlined,
        title: title,
        message: message,
      ),
    );
  }

  /// Hotel lines on live bookings with no check-in date: no day shows
  /// them, so the board says how many there are (5.8, Y18).
  static List<Widget> _undated(OpsBookings data) {
    final n = undatedStayCount(data.bookings);
    if (n == 0) return const [];
    return [
      const SizedBox(height: AppSpace.smd),
      Text(
        n == 1
            ? '1 hotel stay on live bookings has no check-in date, so no day '
                'shows it. Add the date in the Booking CRM.'
            : '$n hotel stays on live bookings have no check-in date, so no '
                'day shows them. Add the date in the Booking CRM.',
        style:
            AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 12),
      ),
    ];
  }
}

/// A group's title and count above its cards (5.5.2).
class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.title, this.count);

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: Text(title, style: AppType.h3().copyWith(fontSize: 14)),
        ),
        const SizedBox(width: AppSpace.sm),
        OpsCountPill(count),
      ],
    );
  }
}
