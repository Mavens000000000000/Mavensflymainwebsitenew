/// The day timeline of Transport dispatch (design 3.5, 5.3.3): one row
/// per driver across 00:00-24:00 Saudi time, a bar per trip, the trips
/// with no time in a strip above the axis, and a now line on today.
///
/// The Board view shows it compact under the tiers; the Calendar view
/// shows it large (taller bars, a grid line every hour). From W 924 down
/// it is stacked: each lane is its name and caption on one wrapping line
/// over a 40 px track of bars without text, and the whole lane is one
/// tap target that opens the lane's trips in a sheet (S21).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../widgets/admin_ui.dart';
import 'ops_model.dart';
import 'ops_time.dart';
import 'ops_ui.dart';
import 'transport_card.dart';
import 'trip_logic.dart';

String _plural(num n, String one) => n == 1 ? '1 $one' : '$n ${one}s';

/// `›` and `·` in words, for what a screen reader hears.
String _spoken(String s) => s
    .replaceAll(' › ', ' to ')
    .replaceAll(' · ', ', ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// The name column of the full layout.
const double _nameColumn = 176;

/// A lane's key. Titles repeat (a named lane and a phone-only lane of
/// the same saved driver, or two saved drivers who share a name), so a
/// driver's lane is keyed by its first trip, which no other lane holds.
ValueKey<String> _laneKey(TimelineLane lane) => ValueKey(
    'timeline-lane-${lane.isNoDriver ? 'No driver' : lane.bars.first.trip.key}');

/// How one kind of bar is painted (5.3.3).
({Color fill, Color text, Color? edge, Color? dashed, bool struck}) _paintOf(
        BarKind k) =>
    switch (k) {
      BarKind.noDriver => (
          fill: cc.warning.withValues(alpha: .09),
          text: cc.warning,
          edge: null,
          dashed: cc.warning,
          struck: false,
        ),
      BarKind.assigned => (
          fill: cc.ink800,
          text: onFill(),
          edge: null,
          dashed: null,
          struck: false,
        ),
      BarKind.onRoad => (
          fill: cc.info,
          text: onFill(),
          edge: null,
          dashed: null,
          struck: false,
        ),
      BarKind.done => (
          fill: cc.success.withValues(alpha: .12),
          text: cc.success,
          edge: cc.success.withValues(alpha: .45),
          dashed: null,
          struck: false,
        ),
      BarKind.closed => (
          fill: cc.surface,
          text: cc.textTertiary,
          edge: null,
          dashed: cc.lineStrong,
          struck: true,
        ),
    };

double _textWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final w = painter.width;
  painter.dispose();
  return w;
}

/// The day timeline card of one board day.
class DayTimelineCard extends StatelessWidget {
  const DayTimelineCard({
    super.key,
    required this.trips,
    required this.saved,
    required this.day,
    required this.env,
    this.large = false,
  });

  /// The day's trips (`tripsOn`).
  final List<TripView> trips;

  /// The saved drivers: a lane takes a saved driver's name and vehicle.
  final List<SavedDriver> saved;
  final OpsDay day;
  final TripBoardEnv env;

  /// The Calendar view's version: bars 36 px, lanes 58, a grid line every
  /// hour.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final tl = timelineDay(trips, saved, day);
    final layout = env.layout;
    final stacked = !layout.timelineFull;
    return AdminPanel(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: 20),
      child: Column(
        key: const ValueKey('day-timeline'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _head(),
          if (tl.noTime.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            _strip(tl.noTime),
          ],
          if (tl.lanes.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            LayoutBuilder(
              builder: (context, box) => stacked
                  ? _stacked(context, tl, box.maxWidth)
                  : _full(context, tl, box.maxWidth),
            ),
          ],
        ],
      ),
    );
  }

  Widget _head() {
    final subtitle = 'One row per driver, 00:00 to 24:00, Saudi time.'
        '${large && env.layout.timelineFull ? ' Press a bar to open the trip.' : ''}';
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.start,
      spacing: AppSpace.md,
      runSpacing: AppSpace.smd,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Day timeline', style: AppType.h3().copyWith(fontSize: 15)),
            const SizedBox(height: 2),
            Text(subtitle,
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 13)),
          ],
        ),
        Wrap(
          spacing: 14,
          runSpacing: AppSpace.sm,
          children: [
            _legend(BarKind.assigned, 'Driver assigned'),
            _legend(BarKind.onRoad, 'On the road'),
            _legend(BarKind.done, 'Dropped or completed'),
            _legend(BarKind.noDriver, 'No driver yet'),
            _legend(BarKind.closed, 'Cancelled or no-show'),
          ],
        ),
      ],
    );
  }

  Widget _legend(BarKind k, String label) {
    final p = _paintOf(k);
    final dashed = p.dashed;
    final edge = p.edge;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          foregroundPainter: dashed == null
              ? null
              : DashedRRectPainter(
                  color: dashed, radius: 3, dash: 3, gap: 2, strokeWidth: 1),
          child: Container(
            width: 16,
            height: 10,
            decoration: BoxDecoration(
              color: p.fill,
              borderRadius: BorderRadius.circular(3),
              border: edge == null ? null : Border.all(color: edge),
            ),
          ),
        ),
        const SizedBox(width: AppSpace.xs2),
        Text(label,
            style: AppType.bodySmall(color: cc.textSecondary)
                .copyWith(fontSize: 12)),
      ],
    );
  }

  /// `No time set: <n> trip(s)` and a chip per trip, each opening it.
  Widget _strip(List<TripView> noTime) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('No time set: ${_plural(noTime.length, 'trip')}',
            style: AppType.bodySmall(color: cc.textSecondary)
                .copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final t in noTime)
              OpsFocusRing(builder: (focused) {
                final shape = StadiumBorder(
                    side: focused
                        ? BorderSide(color: cc.ink500, width: 2)
                        : BorderSide.none);
                return Material(
                  type: MaterialType.transparency,
                  shape: shape,
                  child: InkWell(
                    customBorder: shape,
                    onTap: () => env.onOpen(t),
                    // L11: a 44 px tap height on phones; the chip is unchanged.
                    child: ConstrainedBox(
                      key: ValueKey('no-time-chip-${t.key}'),
                      constraints: BoxConstraints(
                          minHeight: env.layout.phone ? 44 : 0),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: OpsFlag(
                            'No time ${t.leadPassenger.isEmpty ? '—' : t.leadPassenger}',
                            tone: OpsTone.amber),
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ],
    );
  }

  bool get _today => day == env.todaySa;

  /// Where an instant sits on a track [width] wide.
  double _x(DateTime at, DateTime axisStart, double width) =>
      at.difference(axisStart).inMicroseconds /
      const Duration(hours: 24).inMicroseconds *
      width;

  List<int> get _hours => env.layout.phone
      ? const [0, 6, 12, 18, 24]
      : const [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24];

  /// The hour labels over a track (`00:00` … `24:00`; on a phone `00`,
  /// `06`, `12`, `18`, `24`, 3.5), and the `Now` pill above them on
  /// today. A label within 22 px of the now line is left out. [inside]
  /// keeps the first and last labels inside the track (stacked).
  Widget _axis(BuildContext context, DateTime axisStart, double trackW,
      {required bool inside, required double leftRoom}) {
    final nowX = _today ? _x(env.now, axisStart, trackW) : null;
    final labelStyle =
        AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 11.5);
    const box = 40.0;
    final labels = <Widget>[];
    for (final h in _hours) {
      final x = trackW * h / 24;
      if (nowX != null && (x - nowX).abs() < 22) continue;
      final hour = h.toString().padLeft(2, '0');
      final text = env.layout.phone ? hour : '$hour:00';
      if (inside && h == 0) {
        labels.add(Positioned(
            left: 0,
            top: 0,
            child: Text(text, maxLines: 1, style: labelStyle)));
      } else if (inside && h == 24) {
        labels.add(Positioned(
            right: 0,
            top: 0,
            child: Text(text, maxLines: 1, style: labelStyle)));
      } else {
        labels.add(Positioned(
          left: x - box / 2,
          width: box,
          top: 0,
          child: Text(text,
              maxLines: 1, textAlign: TextAlign.center, style: labelStyle),
        ));
      }
    }
    final nowLine = nowX == null
        ? null
        : Positioned(
            left: nowX - 1,
            top: 0,
            bottom: 0,
            child: Container(width: 2, color: cc.info),
          );
    Widget? pill;
    if (nowX != null) {
      const pillBox = 80.0;
      final left = (nowX - pillBox / 2)
          .clamp(-leftRoom, math.max(-leftRoom, trackW - pillBox))
          .toDouble();
      pill = Positioned(
        left: left,
        width: pillBox,
        top: 0,
        height: 20,
        child: Center(
          child: Container(
            key: const ValueKey('timeline-now-pill'),
            height: 20,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: cc.info,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text('Now ${clockOf(env.now, OpsZone.sa.offsetHours)}',
                maxLines: 1,
                style: AppType.bodySmall(color: onFill()).copyWith(
                    fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.2)),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (pill != null)
          SizedBox(
            height: 24,
            child: Stack(clipBehavior: Clip.none, children: [pill]),
          ),
        SizedBox(
          height: 20,
          child: Stack(
            clipBehavior: Clip.none,
            children: [?nowLine, ...labels],
          ),
        ),
      ],
    );
  }

  // ── Full layout (W > 924) ──────────────────────────────────────────

  Widget _full(BuildContext context, TimelineDay tl, double width) {
    final trackW = math.max(0.0, width - _nameColumn);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const SizedBox(width: _nameColumn),
            SizedBox(
              width: trackW,
              child: _axis(context, tl.axisStart, trackW,
                  inside: false, leftRoom: _nameColumn),
            ),
          ],
        ),
        for (final lane in tl.lanes)
          Row(
            key: _laneKey(lane),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: _nameColumn, child: _laneName(lane)),
              SizedBox(
                width: trackW,
                child: _track(context, tl.axisStart, lane, trackW),
              ),
            ],
          ),
      ],
    );
  }

  Widget _laneName(TimelineLane lane) {
    final amber = cc.warning;
    final nameStyle = AppType.bodySmall(
            color: lane.isNoDriver ? amber : cc.textPrimary)
        .copyWith(fontSize: 13, fontWeight: FontWeight.w600, height: 1.4);
    final caption = env.layout.phone ? lane.phoneCaption : lane.caption;
    return Padding(
      padding: const EdgeInsets.only(top: 9, right: AppSpace.smd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (lane.isNoDriver) ...[
                Icon(Icons.warning_amber_outlined, size: 14, color: amber),
                const SizedBox(width: AppSpace.xs),
              ],
              Flexible(
                child: Tooltip(
                  message: lane.title,
                  child: Text(lane.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: nameStyle),
                ),
              ),
            ],
          ),
          Text(caption,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 12, height: 1.35)),
        ],
      ),
    );
  }

  /// A lane's track: the grid, its bars and the now line.
  Widget _track(BuildContext context, DateTime axisStart, TimelineLane lane,
      double trackW) {
    final barH = large ? 36.0 : 28.0;
    final pitch = barH + 6;
    final height = 10 + pitch * lane.subRows + (large ? 6 : 4);
    final nowX = _today ? _x(env.now, axisStart, trackW) : null;
    final children = <Widget>[];
    for (final bar in lane.bars) {
      final left = _x(bar.start, axisStart, trackW);
      final right = _x(bar.end, axisStart, trackW);
      final w = math.max(2.0, right - left);
      final top = 10 + pitch * bar.subRow;
      final label = _labelFor(context, bar, w);
      children.add(Positioned(
        key: ValueKey('timeline-bar-${bar.trip.key}'),
        left: left,
        top: top,
        width: w,
        height: barH,
        child: _bar(bar, inside: label.inside ? label.text : null,
            centred: !env.layout.fourColumns),
      ));
      if (!label.inside) {
        final style = _outsideStyle();
        final tw = _textWidth(context, label.text, style);
        final afterRight = left + w + 6;
        final x = afterRight + tw <= trackW ? afterRight : left - 6 - tw;
        children.add(Positioned(
          left: x,
          top: top,
          height: barH,
          child: ExcludeSemantics(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(label.text, maxLines: 1, style: style),
            ),
          ),
        ));
      }
    }
    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _GridPainter(
            color: cc.line, everyHours: large ? 1 : 2, top: 0, bottom: 0),
        foregroundPainter: nowX == null
            ? null
            : _NowLinePainter(x: nowX, color: cc.info),
        child: Stack(clipBehavior: Clip.none, children: children),
      ),
    );
  }

  TextStyle _outsideStyle() => AppType.bodySmall(color: cc.textTertiary)
      .copyWith(fontSize: 11.5, fontWeight: FontWeight.w600);

  TextStyle _insideStyle(BarKind k) {
    final p = _paintOf(k);
    return AppType.bodySmall(color: p.text).copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      height: 1.2,
      decoration: p.struck ? TextDecoration.lineThrough : null,
      decorationColor: p.text,
    );
  }

  /// The words of a bar (3.5): `<clock> <shortRoute>` in a bar of 170 px
  /// or more when W > 1064, `<clock>` in one of 46 px or more, else the
  /// clock outside the bar; never a label that does not fit.
  ({String text, bool inside}) _labelFor(
      BuildContext context, TimelineBar bar, double w) {
    final clock = clockOf(bar.start, OpsZone.sa.offsetHours);
    final style = _insideStyle(bar.kind);
    const pad = 16.0;
    final route = shortRoute(bar.trip);
    if (env.layout.fourColumns && w >= 170 && route.isNotEmpty) {
      final text = '$clock $route';
      if (_textWidth(context, text, style) + pad <= w) {
        return (text: text, inside: true);
      }
    }
    if (w >= 46 && _textWidth(context, clock, style) + pad <= w) {
      return (text: clock, inside: true);
    }
    return (text: clock, inside: false);
  }

  String _driverWords(TripView t) => t.driverName.isNotEmpty
      ? t.driverName
      : t.driverPhoneOnly
          ? t.driverPhone
          : '';

  /// One pressable bar of the full layout.
  Widget _bar(TimelineBar bar, {String? inside, required bool centred}) {
    final t = bar.trip;
    final p = _paintOf(bar.kind);
    final driver = _driverWords(t);
    final tooltip = [
      t.clock == null ? tripTimeWords(t) : '${t.clock} ${t.zone.word} time',
      tripRouteLine(t),
      tripLead(t),
      driver.isEmpty ? 'No driver' : driver,
    ].join(' · ');
    final spoken = [
      clockOf(bar.start, OpsZone.sa.offsetHours),
      driver.isEmpty ? 'no driver' : driver,
      _spoken(tripRouteLine(t)),
      t.step.label,
    ].join(', ');
    final radius = BorderRadius.circular(8);
    final dashed = p.dashed;
    final edge = p.edge;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: OpsFocusRing(builder: (focused) {
        final shape = RoundedRectangleBorder(
          borderRadius: radius,
          side: focused
              ? BorderSide(color: cc.ink500, width: 2)
              : edge == null
                  ? BorderSide.none
                  : BorderSide(color: edge),
        );
        return Material(
          color: p.fill,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: () => env.onOpen(t),
            child: Semantics(
              button: true,
              label: spoken,
              excludeSemantics: true,
              child: CustomPaint(
                foregroundPainter: dashed == null || focused
                    ? null
                    : DashedRRectPainter(color: dashed, radius: 8),
                child: SizedBox.expand(
                  child: inside == null
                      ? null
                      : Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                          child: Align(
                            alignment: centred
                                ? Alignment.center
                                : Alignment.centerLeft,
                            child: Text(inside,
                                maxLines: 1, style: _insideStyle(bar.kind)),
                          ),
                        ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  // ── Stacked layout (W <= 924) ──────────────────────────────────────

  Widget _stacked(BuildContext context, TimelineDay tl, double width) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _axis(context, tl.axisStart, width, inside: true, leftRoom: 0),
        const SizedBox(height: AppSpace.xs),
        for (var i = 0; i < tl.lanes.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.sm),
          _stackedLane(context, tl.axisStart, tl.lanes[i], width),
        ],
      ],
    );
  }

  /// A whole lane as one tap target of at least 44 px: its name and
  /// caption on one wrapping line, then a 40 px track of bars without
  /// text. It opens the lane's trips in a sheet.
  Widget _stackedLane(BuildContext context, DateTime axisStart,
      TimelineLane lane, double width) {
    final amber = cc.warning;
    final caption = env.layout.phone ? lane.phoneCaption : lane.caption;
    final nowX = _today ? _x(env.now, axisStart, width) : null;
    const barH = 26.0;
    const pitch = 40.0;
    final bars = <Widget>[
      for (final bar in lane.bars)
        Positioned(
          key: ValueKey('timeline-bar-${bar.trip.key}'),
          left: _x(bar.start, axisStart, width),
          width: math.max(
              2.0,
              _x(bar.end, axisStart, width) -
                  _x(bar.start, axisStart, width)),
          top: 7 + pitch * bar.subRow,
          height: barH,
          child: _quietBar(bar.kind),
        ),
    ];
    final radius = BorderRadius.circular(AppRadius.xs);
    return OpsFocusRing(builder: (focused) {
      final shape = RoundedRectangleBorder(
        borderRadius: radius,
        side: focused
            ? BorderSide(color: cc.ink500, width: 2)
            : BorderSide.none,
      );
      return Material(
        key: _laneKey(lane),
        type: MaterialType.transparency,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: () => showTimelineLaneSheet(context, lane, env),
          child: Semantics(
            button: true,
            label: '${lane.title}, ${_spoken(caption)}',
            excludeSemantics: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(children: [
                        if (lane.isNoDriver)
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Padding(
                              padding: const EdgeInsets.only(right: AppSpace.xs),
                              child: Icon(Icons.warning_amber_outlined,
                                  size: 14, color: amber),
                            ),
                          ),
                        TextSpan(
                          text: lane.title,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: lane.isNoDriver ? amber : cc.textPrimary),
                        ),
                        TextSpan(text: '  $caption'),
                      ]),
                      style: AppType.bodySmall(color: cc.textTertiary)
                          .copyWith(fontSize: 12),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    SizedBox(
                      height: pitch * lane.subRows,
                      child: CustomPaint(
                        painter: _GridPainter(
                            color: cc.line,
                            everyHours: env.layout.phone ? 6 : 2,
                            top: 0,
                            bottom: 0),
                        foregroundPainter: nowX == null
                            ? null
                            : _NowLinePainter(x: nowX, color: cc.info),
                        child: Stack(clipBehavior: Clip.none, children: bars),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  /// A bar of the stacked layout: 26 px, radius 6, no text.
  Widget _quietBar(BarKind k) {
    final p = _paintOf(k);
    final dashed = p.dashed;
    final edge = p.edge;
    return CustomPaint(
      foregroundPainter: dashed == null
          ? null
          : DashedRRectPainter(color: dashed, radius: 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.fill,
          borderRadius: BorderRadius.circular(6),
          border: edge == null ? null : Border.all(color: edge),
        ),
      ),
    );
  }
}

/// The grid lines of a track: one every [everyHours] hours from 00:00
/// to 24:00, the right edge included.
class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.color,
    required this.everyHours,
    required this.top,
    required this.bottom,
  });

  final Color color;
  final int everyHours;
  final double top;
  final double bottom;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var h = 0; h <= 24; h += everyHours) {
      final x = (size.width * h / 24)
          .clamp(0.5, math.max(0.5, size.width - 0.5))
          .toDouble();
      canvas.drawLine(Offset(x, top), Offset(x, size.height - bottom), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.color != color ||
      old.everyHours != everyHours ||
      old.top != top ||
      old.bottom != bottom;
}

/// The 2 px now line through a track, today only.
class _NowLinePainter extends CustomPainter {
  _NowLinePainter({required this.x, required this.color});

  final double x;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
  }

  @override
  bool shouldRepaint(_NowLinePainter old) => old.x != x || old.color != color;
}

/// The trips of one lane in a sheet (5.2.4): `<Driver> · <n> trips`, or
/// `No driver · <n> trips`, then their cards; a card opens the trip.
Future<void> showTimelineLaneSheet(
    BuildContext context, TimelineLane lane, TripBoardEnv env) {
  final trips = [for (final b in lane.bars) b.trip];
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) {
      final inSheet = TripBoardEnv(
        layout: env.layout,
        now: env.now,
        todaySa: env.todaySa,
        canEdit: env.canEdit,
        namesByEmail: env.namesByEmail,
        onOpen: (t) {
          Navigator.of(sheet).pop();
          env.onOpen(t);
        },
        onAction: env.onAction,
      );
      return FractionallySizedBox(
        heightFactor: .82,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Text(
                      '${lane.title} · ${_plural(trips.length, 'trip')}',
                      style: AppType.h3().copyWith(fontSize: 15)),
                ),
                // Swiping the sheet down was the only way out; a
                // Close is the console's own door.
                IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(sheet).pop(),
                    icon: const Icon(Icons.close, size: 20)),
              ]),
              const SizedBox(height: AppSpace.smd),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < trips.length; i++) ...[
                        if (i > 0) const SizedBox(height: AppSpace.smd),
                        TripCard(trip: trips[i], env: inSheet, compact: true),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
