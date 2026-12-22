/// The List of Hotel check-ins (D17): every stay in nine groups, each a
/// chip with its number, with a search and seven filters.
///
/// From W 1060 the stays are the console's own table (`AppTable`), with
/// its columns and its export; narrower they are the board's own cards,
/// built as they come on screen, so 300 stays cost a phone no more than
/// the few it shows. The List marks nothing: a row or a card opens the
/// stay, and the marks are there.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/booking_crm.dart' show BookingStage;
import '../booking_line_changes.dart' show stayDayWords;
import '../widgets/admin_ui.dart';
import '../widgets/app_table.dart';
import 'hotel_stay_card.dart';
import 'ops_sources.dart';
import 'ops_time.dart';
import 'ops_ui.dart';
import 'stay_list_logic.dart';
import 'stay_logic.dart';

/// The least a finger needs.
const _touch = 44.0;

/// A dropdown's box: what can be pressed stands inside its border.
const _box = _touch + 2;

// ── The controls ────────────────────────────────────────────────────────

/// The chips, the search, the filters and how many stays they leave.
class HotelListControls extends ConsumerStatefulWidget {
  const HotelListControls({
    super.key,
    required this.layout,
    required this.stays,
    required this.shown,
    required this.todayPk,
  });

  final OpsLayout layout;

  /// Every stay the List read; null while they are on their way.
  final List<StayView>? stays;

  /// How many the chosen group and filters leave, null while loading.
  final int? shown;
  final OpsDay todayPk;

  @override
  ConsumerState<HotelListControls> createState() => _HotelListControlsState();
}

class _HotelListControlsState extends ConsumerState<HotelListControls> {
  late final TextEditingController _search;

  /// The words the List already searches by. The field runs ahead of them
  /// by a quarter of a second, as in the console's tables.
  late String _searched;
  Timer? _debounce;

  /// So the chosen chip can be brought on screen on a phone.
  final _chips = {for (final v in StayListView.values) v: GlobalKey()};
  StayListView? _shownChip;

  @override
  void initState() {
    super.initState();
    _searched = ref.read(hotelListQueryProvider).search;
    _search = TextEditingController(text: _searched);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _show(StayQuery query) =>
      ref.read(hotelListQueryProvider.notifier).show(query);

  void _type(String words) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      _searched = words;
      _show(ref.read(hotelListQueryProvider).copyWith(search: words));
    });
  }

  /// The words in the field and the ones still on their way.
  void _forget() {
    _debounce?.cancel();
    _search.clear();
    _searched = '';
  }

  void _clear() {
    _forget();
    _show(ref.read(hotelListQueryProvider).cleared);
  }

  @override
  Widget build(BuildContext context) {
    final q = ref.watch(hotelListQueryProvider);
    // Cleared, or set by `Show them`: the field says what the List does.
    if (q.search != _searched) {
      _debounce?.cancel();
      _searched = q.search;
      _search.text = q.search;
    }
    final stays = widget.stays;
    final counts =
        stays == null ? null : stayViewCounts(stays, q, widget.todayPk);
    final options = stayFilterOptions(stays ?? const []);
    final phone = widget.layout.phone;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _groups(q, counts, phone),
        const SizedBox(height: AppSpace.sm),
        if (phone) ...[
          _searchField(),
          const SizedBox(height: AppSpace.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              key: const ValueKey('stays-filter-more'),
              visualDensity: VisualDensity.standard,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              avatar: Icon(Icons.tune,
                  size: 15, color: q.hasFilters ? cc.gold700 : null),
              label: Text(q.hasFilters ? 'Filters on' : 'Filters',
                  style: _chipText),
              onPressed: () => _openSheet(options),
            ),
          ),
        ] else
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(width: 380, child: _searchField()),
              ..._filters(q, options),
              if (q.hasFilters) _clearAll(),
            ],
          ),
        const SizedBox(height: AppSpace.sm),
        _count(q),
      ],
    );
  }

  /// Said in full: the night theme gives a chip no lettering of its own.
  static TextStyle get _chipText =>
      AppType.bodySmall(color: cc.textPrimary).copyWith(fontSize: 13);

  // ── The groups ──

  Widget _groups(StayQuery q, Map<StayListView, int>? counts, bool phone) {
    final stays = widget.stays;
    final flagged = q.view == StayListView.mismatch ||
        (counts?[StayListView.mismatch] ?? 0) > 0 ||
        (stays != null && mismatchCount(stays, widget.todayPk) > 0);
    final chips = [
      for (final v in StayListView.values)
        if (v != StayListView.mismatch || flagged) _chip(v, q, counts?[v]),
    ];
    if (!phone) {
      // Each chip already keeps 8 px above and below itself for a finger.
      return Wrap(spacing: AppSpace.sm, children: chips);
    }
    if (_shownChip != q.view) {
      _shownChip = q.view;
      WidgetsBinding.instance.addPostFrameCallback((_) => _bringOnScreen());
    }
    return SingleChildScrollView(
      key: const ValueKey('stays-groups'),
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, chip) in chips.indexed) ...[
            if (i > 0) const SizedBox(width: AppSpace.sm),
            chip,
          ],
        ],
      ),
    );
  }

  /// Only the row of chips moves, never the page.
  void _bringOnScreen() {
    final chip = _chips[_shownChip]?.currentContext;
    final box = chip?.findRenderObject();
    if (chip == null || box == null) return;
    Scrollable.of(chip).position.ensureVisible(box, alignment: .5);
  }

  Widget _chip(StayListView v, StayQuery q, int? count) {
    final chosen = q.view == v;
    final style = _chipText.copyWith(
        fontWeight: chosen ? FontWeight.w700 : FontWeight.w500);
    return ChoiceChip(
      key: _chips[v],
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      showCheckmark: false,
      label: Text.rich(TextSpan(children: [
        TextSpan(text: v.label, style: style),
        if (count != null)
          TextSpan(
              text: '  $count',
              style: style.copyWith(
                  color: v == StayListView.mismatch
                      ? cc.warning
                      : cc.textSecondary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()])),
      ])),
      selected: chosen,
      onSelected: (_) => _show(q.copyWith(view: v)),
    );
  }

  // ── The search ──

  Widget _searchField() => ListenableBuilder(
        listenable: _search,
        builder: (context, _) => TextField(
          key: const ValueKey('stays-search'),
          controller: _search,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Guest, booking, invoice or confirmation no.',
            // Whole on the narrowest phones too.
            hintStyle: widget.layout.w < 350
                ? AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 12.5)
                : null,
            isDense: true,
            constraints: const BoxConstraints(minHeight: _touch),
            prefixIcon: const Icon(Icons.search, size: 18),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    tooltip: 'Clear search',
                    onPressed: () {
                      _forget();
                      _show(ref
                          .read(hotelListQueryProvider)
                          .copyWith(search: ''));
                    },
                  ),
          ),
          onChanged: _type,
        ),
      );

  // ── The filters ──

  Widget _clearAll() => TextButton(
        key: const ValueKey('stays-clear'),
        style: const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size(0, _touch))),
        onPressed: _clear,
        child: const Text('Clear all'),
      );

  /// The seven filters, the same ones beside the search and in the
  /// phone's sheet ([wide]: across it).
  List<Widget> _filters(
    StayQuery q,
    ({
      List<String> hotels,
      List<String> vendors,
      List<String> agents,
      List<String> customers,
    }) options, {
    bool wide = false,
  }) {
    // Always onto what is chosen NOW: the sheet outlives a build.
    void change(StayQuery Function(StayQuery q) next) =>
        _show(next(ref.read(hotelListQueryProvider)));
    return [
      _dates('Check-in dates', q.checkIn,
          (d) => change((q) => q.copyWith(checkIn: () => d))),
      _dates('Check-out dates', q.checkOut,
          (d) => change((q) => q.copyWith(checkOut: () => d))),
      for (final (label, value, names, set) in [
        ('Hotel', q.hotel, options.hotels,
            (StayQuery q, String v) => q.copyWith(hotel: v)),
        ('Vendor', q.vendor, options.vendors,
            (StayQuery q, String v) => q.copyWith(vendor: v)),
        ('Agent', q.agent, options.agents,
            (StayQuery q, String v) => q.copyWith(agent: v)),
        ('Customer', q.customer, options.customers,
            (StayQuery q, String v) => q.copyWith(customer: v)),
      ])
        _NameFilter(
          label: label,
          value: value,
          names: names,
          wide: wide,
          onChanged: (v) => change((q) => set(q, v)),
        ),
      SizedBox(
        height: _box,
        // With an underline to draw, a dropdown stands at the top of a
        // box higher than itself; without one, in its middle.
        child: DropdownButtonHideUnderline(
          child: FilterDropdown<BookingStage?>(
            label: 'Booking status',
            value: q.stage,
            items: const [null, ...BookingStage.values],
            display: (s) => s?.label ?? 'All',
            onChanged: (s) => change((q) => q.copyWith(stage: () => s)),
          ),
        ),
      ),
    ];
  }

  Widget _dates(
      String label, StayDates? dates, ValueChanged<StayDates?> onChanged) {
    return InputChip(
      key: ValueKey('stays-$label'),
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      label: Text('$label: ${dates == null ? 'All' : _dateWords(dates)}',
          style: _chipText),
      deleteButtonTooltipMessage: 'All dates',
      onPressed: () async {
        DateTime local(OpsDay d) => DateTime(d.year, d.month, d.day);
        final picked = await showDateRangePicker(
          context: context,
          helpText: label,
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
          // The Pakistan date, not the device's.
          currentDate: local(widget.todayPk),
          initialDateRange: dates == null
              ? null
              : DateTimeRange(start: local(dates.from), end: local(dates.to)),
        );
        if (picked == null || !mounted) return;
        OpsDay day(DateTime d) => OpsDay(d.year, d.month, d.day);
        onChanged((from: day(picked.start), to: day(picked.end)));
      },
      onDeleted: dates == null ? null : () => onChanged(null),
    );
  }

  /// `10 Jan to 15 Jan 2027`, `10 Jan 2027`, or both years when they
  /// differ.
  static String _dateWords(StayDates d) => d.from == d.to
      ? stayDayWords(d.to.iso)
      : '${d.from.year == d.to.year ? shortDate(d.from, weekday: false) : stayDayWords(d.from.iso)}'
          ' to ${stayDayWords(d.to.iso)}';

  /// On a phone the filters open in a sheet, as the Booking CRM's do, so
  /// the page keeps its height for the stays.
  Future<void> _openSheet(
      ({
        List<String> hotels,
        List<String> vendors,
        List<String> agents,
        List<String> customers,
      }) options) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: cc.surface,
        builder: (sheet) => Consumer(builder: (sheet, ref, _) {
          final q = ref.watch(hotelListQueryProvider);
          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md,
                  AppSpace.md + MediaQuery.viewInsetsOf(sheet).bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, f)
                      in _filters(q, options, wide: true).indexed) ...[
                    if (i > 0) const SizedBox(height: AppSpace.sm),
                    // The two date chips keep their own width.
                    if (i < 2)
                      Align(alignment: Alignment.centerLeft, child: f)
                    else
                      f,
                  ],
                  const SizedBox(height: AppSpace.md),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    children: [
                      if (q.hasFilters) _clearAll(),
                      FilledButton(
                        key: const ValueKey('stays-filter-done'),
                        style: const ButtonStyle(
                            minimumSize:
                                WidgetStatePropertyAll(Size(0, _touch))),
                        onPressed: () => Navigator.of(sheet).pop(),
                        child: const Text('Show stays'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      );

  // ── How many ──

  Widget _count(StayQuery q) {
    final n = widget.shown;
    if (n == null) return const SizedBox.shrink();
    final style = AppType.bodySmall(color: cc.textTertiary);
    final closed =
        q.view == StayListView.completed || q.view == StayListView.closed;
    return Wrap(
      spacing: AppSpace.sm,
      children: [
        Text(n == 1 ? '1 stay' : '$n stays',
            style: style.copyWith(
                color: cc.textSecondary, fontWeight: FontWeight.w600)),
        if (closed && !q.dated)
          Text('The last $kStayRecentDays days. Choose dates to see older '
              'stays.', style: style),
      ],
    );
  }
}

/// A filter of names: `Hotel: All` until one is chosen.
///
/// It looks as the console's `FilterDropdown` does. That one shows the
/// same words in the button and in the menu and is as wide as its longest
/// name; here a name past 32 characters is cut in the button and stands
/// whole in a tooltip in the menu, and the button is as wide as what it
/// says.
class _NameFilter extends StatelessWidget {
  const _NameFilter({
    required this.label,
    required this.value,
    required this.names,
    required this.onChanged,
    required this.wide,
  });

  final String label;

  /// '' is `All`.
  final String value;
  final List<String> names;
  final ValueChanged<String> onChanged;
  final bool wide;

  static String _cut(String name) {
    final letters = name.characters;
    return letters.length <= 32 ? name : '${letters.take(32)}…';
  }

  @override
  Widget build(BuildContext context) {
    final chosen = names.firstWhere(
        (n) => n.toLowerCase() == value.toLowerCase(),
        orElse: () => value);
    final style = AppType.bodySmall().copyWith(color: cc.textPrimary);
    Widget words(String name) => Text(name.isEmpty ? 'All' : _cut(name),
        maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    final items = [
      '',
      // Chosen earlier, and on none of the stays loaded now.
      if (chosen.isNotEmpty && !names.contains(chosen)) chosen,
      ...names,
    ];
    return Tooltip(
      message: chosen == _cut(chosen) ? '' : chosen,
      child: Container(
        key: ValueKey('stays-$label'),
        height: _box,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          border: Border.all(color: cc.lineStrong),
          borderRadius: BorderRadius.circular(AppRadius.xs),
          color: cc.surface,
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: chosen,
            isDense: true,
            isExpanded: wide,
            menuMaxHeight: 420,
            menuWidth: 300,
            borderRadius: BorderRadius.circular(AppRadius.xs),
            selectedItemBuilder: (_) => [
              for (final _ in items)
                Text('$label: ${chosen.isEmpty ? 'All' : _cut(chosen)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style),
            ],
            items: [
              for (final name in items)
                DropdownMenuItem(
                  value: name,
                  child: name == _cut(name)
                      ? words(name)
                      : Tooltip(message: name, child: words(name)),
                ),
            ],
            onChanged: (v) => onChanged(v ?? ''),
          ),
        ),
      ),
    );
  }
}

// ── The stays ───────────────────────────────────────────────────────────

/// Nothing to show: because there is nothing, or because the filters hold
/// it back.
class HotelListEmpty extends StatelessWidget {
  const HotelListEmpty(
      {super.key, required this.query, required this.onClear});

  final StayQuery query;
  final VoidCallback onClear;

  static String _nothing(StayListView view) => switch (view) {
        StayListView.all => 'No hotel stay was found.',
        StayListView.upcomingIn =>
          'No stay is waiting to check in after today.',
        StayListView.todayIn => 'Nobody checks in today.',
        StayListView.inHouse => 'No guest is marked as checked in.',
        StayListView.upcomingOut =>
          'No stay is waiting to check out after today.',
        StayListView.todayOut => 'Nobody checks out today.',
        StayListView.completed =>
          'No stay was checked out in the last $kStayRecentDays days.',
        StayListView.closed =>
          'No stay was cancelled in the last $kStayRecentDays days.',
        StayListView.mismatch => 'Every stay matches its invoice.',
      };

  @override
  Widget build(BuildContext context) {
    return AdminPanel(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: AppSpace.xl),
      child: query.narrowed
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const EmptyState.noMatch(
                    title: 'No stays here',
                    message: 'No stay matches these filters.'),
                const SizedBox(height: AppSpace.smd),
                OutlinedButton(
                  key: const ValueKey('stays-empty-clear'),
                  style: const ButtonStyle(
                      minimumSize: WidgetStatePropertyAll(Size(0, _touch))),
                  onPressed: onClear,
                  child: const Text('Clear all'),
                ),
              ],
            )
          : EmptyState.noneExist(
              icon: Icons.bed_outlined,
              title: 'No stays here',
              message: _nothing(query.view),
            ),
    );
  }
}

/// The stays as the board's own cards, two across, one across on a phone.
/// A sliver: only the cards on screen are built.
class HotelListCards extends StatelessWidget {
  const HotelListCards({
    super.key,
    required this.stays,
    required this.layout,
    required this.now,
    required this.todayPk,
    required this.alarmDay,
    required this.onOpen,
  });

  final List<StayView> stays;
  final OpsLayout layout;
  final DateTime now;
  final OpsDay todayPk, alarmDay;
  final ValueChanged<StayView> onOpen;

  static Future<void> _noPress(
          StayView stay, StayButton button, ValueChanged<bool> busy) async {}

  @override
  Widget build(BuildContext context) {
    Widget card(StayView s) => StayCard(
          key: ValueKey(s.key),
          stay: s,
          tab: StayTab.all,
          layout: layout,
          now: now,
          todayPk: todayPk,
          alarmDay: alarmDay,
          canEdit: false,
          showReason: true,
          onOpen: onOpen,
          onPress: _noPress,
        );
    final across = layout.phone ? 1 : 2;
    return SliverList.builder(
      itemCount: (stays.length / across).ceil(),
      itemBuilder: (context, i) => Padding(
        padding: EdgeInsets.only(top: i == 0 ? 0 : AppSpace.smd),
        child: across == 1
            ? card(stays[i])
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: card(stays[2 * i])),
                  const SizedBox(width: AppSpace.smd),
                  Expanded(
                    child: 2 * i + 1 < stays.length
                        ? card(stays[2 * i + 1])
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The stays as the console's table, from W 1060.
///
/// The eight columns are 1,060 px at their least, so at the narrowest
/// table nothing scrolls sideways until more columns are chosen.
class HotelListTable extends StatelessWidget {
  const HotelListTable({
    super.key,
    required this.stays,
    required this.todayPk,
    required this.alarmDay,
    required this.onOpen,
  });

  final List<StayView> stays;
  final OpsDay todayPk, alarmDay;
  final ValueChanged<StayView> onOpen;

  static String _more(StayView s) => s.guestNames.length > 1
      ? '+${s.guestNames.length - 1} more'
      : '';

  static String _nights(StayView s) => s.nights == null
      ? ''
      : s.nights == 1
          ? '1 night'
          : '${s.nights} nights';

  static String _date(OpsDay? day) =>
      day == null ? '—' : stayDayWords(day.iso);

  static String _said(List<String> parts) =>
      parts.where((p) => p.isNotEmpty).join(' · ');

  @override
  Widget build(BuildContext context) {
    final primary =
        AppType.bodySmall(color: cc.textPrimary).copyWith(fontSize: 13);
    final muted =
        AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 12);
    Widget named(String text, TextStyle style, {String? tip}) => Tooltip(
          message: tip ?? text,
          child: Text(text,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
        );
    Widget whole(String text, TextStyle style) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(text, maxLines: 1, style: style),
        );
    Widget cell(List<Widget> lines) => Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: lines,
          ),
        );
    // A share of the spare width in proportion to the least width, as the
    // Transport list does, so no column falls under its own.
    AppColumn<StayView> flexible(String id, String label, double least,
            String Function(StayView) text,
            {Widget Function(BuildContext, StayView)? build,
            bool hidden = false}) =>
        AppColumn<StayView>(
          id: id,
          label: label,
          minWidth: least,
          flex: least.round(),
          text: text,
          cell: build ?? (_, s) => cell([named(text(s), primary)]),
          hiddenByDefault: hidden,
        );

    return AppTable<StayView>(
      rows: stays,
      rowId: (s) => s.key,
      stateKey: 'hotel-stays-list',
      onOpen: onOpen,
      showSearch: false,
      exportName: 'hotel-stays',
      emptyTitle: 'No stays here',
      dense: false,
      stickyHeader: false,
      columns: [
        flexible('guest', 'Guest', 156,
            (s) => _said([stayGuestName(s), _more(s), s.partyLine]),
            build: (_, s) => cell([
                  Row(children: [
                    Flexible(
                      child: named(
                          stayGuestName(s),
                          primary.copyWith(
                              fontSize: 13.5, fontWeight: FontWeight.w600),
                          tip: s.guestNames.length > 1
                              ? s.guestNames.join('\n')
                              : null),
                    ),
                    if (_more(s).isNotEmpty) ...[
                      const SizedBox(width: AppSpace.xs2),
                      Text(_more(s), maxLines: 1, style: muted),
                    ],
                  ]),
                  if (s.partyLine.isNotEmpty)
                    named(
                        s.partyLine, muted.copyWith(color: cc.textSecondary)),
                ])),
        flexible('hotel', 'Hotel', 140,
            (s) => s.hotel.isEmpty ? '—' : _said([s.hotel, s.city]),
            build: (_, s) => cell([
                  named(s.hotel.isEmpty ? '—' : s.hotel, primary),
                  if (s.city.isNotEmpty) named(s.city, muted),
                ])),
        AppColumn<StayView>(
          id: 'checkIn',
          label: 'Check-in',
          width: 100,
          text: (s) => _date(s.checkIn),
          sortKey: (s) => s.checkIn.iso,
          cell: (_, s) {
            final late = stayCheckInLate(
                stayFlags(s, todayPk: todayPk, alarmDay: alarmDay));
            return cell([
              whole(
                  _date(s.checkIn),
                  late
                      ? primary.copyWith(
                          fontWeight: FontWeight.w600, color: cc.warning)
                      : primary),
            ]);
          },
        ),
        AppColumn<StayView>(
          id: 'checkOut',
          label: 'Check-out',
          width: 100,
          text: (s) => _said([_date(s.checkOut), _nights(s)]),
          sortKey: (s) => s.checkOut?.iso ?? '',
          cell: (_, s) => cell([
            whole(_date(s.checkOut), primary),
            if (_nights(s).isNotEmpty) whole(_nights(s), muted),
          ]),
        ),
        flexible('room', 'Room', 124,
            (s) => _said([s.room.isEmpty ? '—' : s.room, s.occupancy]),
            build: (_, s) => cell([
                  named(s.room.isEmpty ? '—' : s.room, primary),
                  if (s.occupancy.isNotEmpty) named(s.occupancy, muted),
                ])),
        AppColumn<StayView>(
          id: 'booking',
          label: 'Booking and invoice',
          width: 190,
          text: (s) => _said([s.booking.number, s.invoice, s.mismatch]),
          cell: (_, s) => cell([
            whole(s.booking.number, primary),
            if (s.invoice.isNotEmpty) whole(s.invoice, muted),
            if (s.mismatch.isNotEmpty) ...[
              const SizedBox(height: AppSpace.xs),
              StayMismatchFlag(s),
            ],
          ]),
        ),
        flexible('confirmation', 'Confirmation no.', 118,
            (s) => s.confirmation.isEmpty ? 'None yet' : s.confirmation,
            build: (_, s) => cell([
                  if (s.confirmation.isEmpty)
                    const OpsFlag('None yet',
                        tone: OpsTone.amber,
                        icon: Icons.warning_amber_outlined)
                  else
                    named(s.confirmation, primary),
                ])),
        AppColumn<StayView>(
          id: 'status',
          label: 'Status',
          width: 132,
          text: (s) => _said([s.step.label, s.reasonText]),
          cell: (_, s) {
            final f = stayFlags(s, todayPk: todayPk, alarmDay: alarmDay);
            return cell([
              stayStepChip(s.step),
              for (final (words, color) in [
                if (f.flagText != null)
                  (f.flagText!, f.flagIsAmber ? cc.warning : cc.textTertiary),
                if (s.reasonText.isNotEmpty) (s.reasonText, cc.textTertiary),
              ]) ...[
                const SizedBox(height: AppSpace.xs),
                Tooltip(
                  message: words,
                  child: Text(words,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: muted.copyWith(fontSize: 11.5, color: color)),
                ),
              ],
            ]);
          },
        ),
        flexible('vendor', 'Vendor', 140, (s) => s.supplier, hidden: true),
        flexible('meal', 'Meal plan', 110, (s) => s.mealPlan, hidden: true),
        flexible('stage', 'Booking status', 120, (s) => s.booking.stage.label,
            hidden: true),
        flexible('guests', 'All guests', 180, (s) => s.guestNames.join(', '),
            hidden: true),
        flexible('phone', 'Phone', 130, (s) => s.booking.phone, hidden: true),
        flexible('country', 'Country', 110, (s) => s.country, hidden: true),
      ],
    );
  }
}
