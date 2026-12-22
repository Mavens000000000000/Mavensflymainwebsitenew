/// The Calendar of Hotel check-ins (D17): one month, weeks from Monday,
/// and on each day how many stays arrive and how many leave, counted as
/// the band counts them. A press opens the day on the board.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../booking_calendar.dart'
    show CalendarSpan, kDayNames, kMonthNames, spanDays;
import '../widgets/admin_ui.dart' show ConsoleTableSkeleton;
import 'hotel_stay_card.dart' show staySpokenDay;
import 'ops_time.dart';
import 'ops_ui.dart';
import 'stay_list_logic.dart';
import 'stay_logic.dart';

class HotelOverview extends StatefulWidget {
  const HotelOverview({
    super.key,
    required this.layout,
    required this.stays,
    required this.todayPk,
    required this.onDay,
  });

  final OpsLayout layout;

  /// Every stay the board read; null while they are on their way.
  final List<StayView>? stays;
  final OpsDay todayPk;
  final ValueChanged<OpsDay> onDay;

  @override
  State<HotelOverview> createState() => _HotelOverviewState();
}

class _HotelOverviewState extends State<HotelOverview> {
  /// The first day of the month chosen, or null for this one: the grid
  /// then follows the Pakistan date over a month's end.
  DateTime? _chosen;

  @override
  Widget build(BuildContext context) {
    final stays = widget.stays;
    if (stays == null) return const ConsoleTableSkeleton(rows: 6);
    final today = widget.todayPk;
    final thisMonth = DateTime(today.year, today.month);
    final chosen = _chosen;
    // Never before this month.
    final first =
        chosen == null || chosen.isBefore(thisMonth) ? thisMonth : chosen;
    final days = [
      for (final d in spanDays(CalendarSpan.month, first))
        OpsDay(d.year, d.month, d.day),
    ];
    final counts = stayDayCounts(stays, days.first, days.last);
    // The board's bookings reach back this far: an earlier day would show
    // only some of its stays, so it shows none, and says so.
    final counted = today.addDays(-kStayRecentDays);
    final hint = AppType.bodySmall(color: cc.textTertiary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(first, back: first.isAfter(thisMonth)),
        const SizedBox(height: AppSpace.sm),
        Row(children: [
          for (final name in kDayNames)
            Expanded(
              child: Text(name,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: AppType.eyebrow(color: cc.textTertiary)),
            ),
        ]),
        const SizedBox(height: AppSpace.xs),
        for (var week = 0; week < days.length; week += 7)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final day in days.sublist(week, week + 7))
                  Expanded(
                    child: _DayCell(
                      day: day,
                      inMonth: day.month == first.month,
                      isToday: day == today,
                      phone: widget.layout.phone,
                      count: day < counted ? null : counts[day],
                      uncounted: day < counted,
                      onPressed: () => widget.onDay(day),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: AppSpace.sm),
        Text('Press a day to open it on the board.', style: hint),
        if (days.first < counted)
          Text(
              'Days before ${shortDate(counted, weekday: false)} are not '
              'counted here; the board counts them when you open one.',
              style: hint),
      ],
    );
  }

  Widget _header(DateTime first, {required bool back}) {
    void show(int months) => setState(
        () => _chosen = DateTime(first.year, first.month + months));
    Widget step(String words, IconData icon, VoidCallback? onPressed) =>
        IconButton(
          tooltip: words,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          icon: Icon(icon),
          onPressed: onPressed,
        );
    return Wrap(
      spacing: AppSpace.xs,
      runSpacing: AppSpace.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        step('Previous month', Icons.chevron_left,
            back ? () => show(-1) : null),
        Text('${kMonthNames[first.month - 1]} ${first.year}',
            style: AppType.h3()),
        step('Next month', Icons.chevron_right, () => show(1)),
        const SizedBox(width: AppSpace.xs),
        OutlinedButton(
          key: const ValueKey('stays-calendar-today'),
          style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(0, 44))),
          onPressed: () => setState(() => _chosen = null),
          child: const Text('Today'),
        ),
      ],
    );
  }
}

/// One day: its number, `3 in` and `1 out`, and nothing when there is
/// nothing.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.isToday,
    required this.phone,
    required this.count,
    required this.uncounted,
    required this.onPressed,
  });

  final OpsDay day;
  final bool inMonth, isToday, phone, uncounted;
  final ({int arriving, int leaving})? count;
  final VoidCallback onPressed;

  /// `Sunday 10 January, 3 arriving, 1 leaving`.
  String get _spoken {
    final c = count;
    return [
      staySpokenDay(day),
      if (c != null && c.arriving > 0) '${c.arriving} arriving',
      if (c != null && c.leaving > 0) '${c.leaving} leaving',
      if (c == null && !uncounted) 'nobody arriving or leaving',
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final c = count;
    final small = phone ? 11.0 : 13.0;
    const figures = [FontFeature.tabularFigures()];
    Widget said(String words, Color color) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(words,
              maxLines: 1,
              style: AppType.bodySmall(color: color).copyWith(
                  fontSize: small,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  fontFeatures: figures)),
        );
    return Semantics(
      container: true,
      button: true,
      label: _spoken,
      excludeSemantics: true,
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: OpsFocusRing(builder: (focused) {
          final shape = RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.xs),
            side: focused
                ? BorderSide(color: cc.ink500, width: 2)
                : isToday
                    ? BorderSide(color: cc.gold700, width: 1.6)
                    : BorderSide(color: cc.line),
          );
          return Material(
            color: inMonth ? cc.surface : cc.paper,
            shape: shape,
            child: InkWell(
              key: ValueKey('stays-day-${day.iso}'),
              customBorder: shape,
              onTap: onPressed,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: phone ? 56 : 84),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                      horizontal: phone ? 5 : AppSpace.sm,
                      vertical: phone ? 3 : AppSpace.xs2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${day.day}',
                          style: AppType.bodySmall(
                                  color: isToday
                                      ? cc.gold700
                                      : inMonth
                                          ? cc.textSecondary
                                          : cc.textTertiary)
                              .copyWith(
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                  fontFeatures: figures)),
                      if (c != null && c.arriving > 0)
                        said('${c.arriving} in', cc.textPrimary),
                      if (c != null && c.leaving > 0)
                        said('${c.leaving} out', cc.textTertiary),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
