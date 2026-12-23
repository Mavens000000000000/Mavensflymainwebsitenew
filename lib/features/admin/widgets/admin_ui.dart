/// Shared premium admin components — stat cards, toolbars, pills,
/// filters, empty states and table chrome. Every admin section composes
/// these so the whole console reads as one product.
library;


import '../../../core/debug/mobile_before.dart';
import '../../../core/utils/format.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

/// What a KPI delta MEANS, so its colour is a decision about meaning
/// rather than a token the call site picked (same grammar as
/// [StatusTone]).
enum KpiDeltaTone {
  /// Moving the way it should — green.
  up,

  /// Needs a human's attention — amber.
  warn,

  /// No judgement attached — grey.
  flat;

  Color get color => switch (this) {
        KpiDeltaTone.up => cc.success,
        KpiDeltaTone.warn => cc.warning,
        KpiDeltaTone.flat => cc.textTertiary,
      };
}

/// KPI stat card for dashboard headers (the redesign spec's KpiTile).
///
/// The console's ONE KPI tile (layout restructure S-10): label +
/// tabular value + delta/caption. Width comes from the PARENT — wrap
/// in Expanded/SizedBox/Grid cell, or pass [width] explicitly. In an
/// unbounded parent (a Wrap or horizontal Row) it falls back to the
/// historical 190px so existing Wrap call sites keep their layout
/// until their screens adopt parent-driven widths.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.color,
    this.caption,
    this.delta,
    this.deltaTone = KpiDeltaTone.flat,
    this.onTap,
    this.width,
    this.warn = false,
    this.textLines = 1,
  });

  final String label;
  final String value;

  /// Optional since the redesign: the spec's tile is label + value +
  /// delta, and an icon on every tile turns a KPI row into a row of
  /// logos. Existing call sites that pass one are unaffected.
  final IconData? icon;

  /// Nullable so the DEFAULT can be resolved at build time. A default
  /// parameter value must be a compile-time constant, and the accent is
  /// no longer one — it depends on which brightness the console is in.
  final Color? color;
  final String? caption;

  /// The change line under the value ("+12% vs last week"), coloured
  /// by [deltaTone]. Null hides it.
  final String? delta;
  final KpiDeltaTone deltaTone;
  final VoidCallback? onTap;

  /// Explicit tile width. Null (the default) = parent-driven: fill a
  /// bounded parent, fall back to 190 in an unbounded one (Wrap/Row).
  final double? width;

  /// An 8 px amber dot: this figure needs a person. Off by default.
  /// [color] cannot carry it — it paints only the icon, and most tiles
  /// have none. The dot hangs in the tile's left padding, centred on
  /// the label's first line, so the label keeps its full width and
  /// "NO CONFIRMATION NUMBER" still takes two whole lines on a 360 px
  /// phone. Decoration only, so it is left out of what a screen
  /// reader says; the label and figure say it.
  final bool warn;

  /// How many lines the label and the caption may each take. 1, the
  /// default, is the one ellipsised line every tile has always had. 2
  /// lets "NO CONFIRMATION NUMBER" wrap once on a phone tile instead
  /// of ending in "…", each in a box of fixed height, so the tiles in
  /// a row stay level whatever their words.
  final int textLines;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? cc.gold600;
    final multi = textLines > 1;
    final labelStyle = AppType.eyebrow(color: cc.textTertiary)
        .copyWith(fontSize: 10.5, letterSpacing: 1.1);
    // A box of fixed height needs a stated line height; at the default
    // of one line the label keeps the face's own, as it always has.
    final multiLabelStyle = labelStyle.copyWith(height: 1.3);
    final captionStyle =
        AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 10.5);
    double grown(double h) =>
        MediaQuery.textScalerOf(context).scale(h).clamp(0.0, h * 1.5);
    final labelText = Text(label.toUpperCase(),
        maxLines: textLines,
        overflow: TextOverflow.ellipsis,
        style: multi ? multiLabelStyle : labelStyle);
    // One long word has no space to break at: on two lines it read
    // "OUTSTANDIN" over a lone "G" at 360 px. It keeps to one line and
    // is made smaller where the tile is too narrow for it.
    final labelInBox = label.trim().contains(' ')
        ? labelText
        : FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topLeft,
            child: labelText);
    // The boxes of fixed height stop growing at one and a half times
    // the text size; so does the text inside them, or its second line
    // would paint over the figure below.
    Widget clamped(Widget text) =>
        MediaQuery.withClampedTextScaling(maxScaleFactor: 1.5, child: text);
    final labelRow = Row(
        // Two lines start at the top, beside the icon; one line stays
        // centred on it, as always.
        crossAxisAlignment:
            multi ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
      if (icon != null) ...[
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Icon(icon, size: 17, color: color),
        ),
        const SizedBox(width: AppSpace.sm),
      ],
      Expanded(
        child: multi
            ? SizedBox(
                height: grown(10.5 * 1.3 * textLines),
                child: clamped(labelInBox))
            : labelText,
      ),
    ]);
    return LayoutBuilder(builder: (context, constraints) {
      final tileWidth = width ??
          (constraints.hasBoundedWidth ? constraints.maxWidth : 190.0);
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          width: tileWidth,
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
            // e1 — resting tile (S-1). `rest` is the public site's
            // marketing shadow; on the console it made every tile
            // float at the same height as everything else.
            boxShadow: AppShadows.e1,
          ),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (warn)
              // The dot hangs in the 16 px left padding, centred in it,
              // outside the label's room: the label keeps its full
              // width. One line is centred on the row, so the dot is
              // centred on it too; two lines start at the top, and the
              // dot sits on the middle of the first.
              Stack(
                clipBehavior: Clip.none,
                children: [
                  labelRow,
                  Positioned(
                    left: -(AppSpace.md + 8) / 2,
                    top: 0,
                    bottom: multi ? null : 0,
                    height: multi ? grown(10.5 * 1.3) : null,
                    child: Center(
                      widthFactor: 1,
                      child: ExcludeSemantics(
                        key: const ValueKey('warn-dot'),
                        child: SizedBox.square(
                          dimension: 8,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                                color: cc.warning, shape: BoxShape.circle),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            else
              labelRow,
            const SizedBox(height: AppSpace.sm2),
            // One line, always: a large figure ("Rs 120,813,000")
            // wrapping inside its tile breaks the KPI row's rhythm —
            // the same defect class as the quotations-list Net Total
            // wrap. And never cut short: on a phone a seven-digit
            // rupee figure used to end in an ellipsis, which on a money
            // tile is a wrong number. It shrinks to fit instead, in a
            // box of fixed height so every tile in a row stays level.
            // The box grows with the reader's text size, up to one and
            // a half times; at a fixed 24 px a larger text setting was
            // shrunk straight back.
            SizedBox(
              height: MediaQuery.textScalerOf(context)
                  .scale(28)
                  .clamp(0.0, 28 * 1.5),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    softWrap: false,
                    style: AppType.h2().copyWith(
                        fontSize: 28,
                        height: 1,
                        fontFeatures: const [
                          FontFeature.tabularFigures()
                        ])),
              ),
            ),
            if (delta != null) ...[
              const SizedBox(height: 3),
              Text(delta!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: deltaTone.color)
                      .copyWith(
                          fontSize: 11.5, fontWeight: FontWeight.w600)),
            ],
            if (caption != null) ...[
              const SizedBox(height: 3),
              if (multi)
                // 10.5 px at a line height of 1.5 is 15.75 px a line;
                // the box holds every line the caption may take.
                SizedBox(
                  height: grown(10.5 * 1.5 * textLines),
                  child: clamped(Text(caption!,
                      maxLines: textLines,
                      overflow: TextOverflow.ellipsis,
                      style: captionStyle)),
                )
              else
                Text(caption!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: captionStyle),
            ],
            ],
          ),
        ),
      );
    });
  }
}

/// What a status MEANS, so that every screen colours it the same way.
///
/// Four screens each kept their own status→colour switch. They mostly
/// agreed, and the places they did not were the ones that mattered:
/// "needs review" on the hotel desk was gold700 while "fresh" on the
/// leads board was gold600 — two different blues for two different
/// meanings that a glance reads as one. And `cc.warning`, added
/// precisely so that "awaiting a human" would stop borrowing a colour
/// that means something else, was defined and then never used by
/// anything.
///
/// A screen maps its own vocabulary onto a tone; the tone owns the
/// colour. A new status is then a one-line decision about MEANING, not
/// a fresh guess at a token.
enum StatusTone {
  /// Raised, and nobody has touched it yet.
  waiting,

  /// Somebody is working on it — moving, but not finished.
  working,

  /// Stopped, and waiting on a person to decide something.
  needsReview,

  /// Finished the way it was supposed to finish.
  good,

  /// Finished the way it was not supposed to finish.
  bad,

  /// Closed, cancelled, switched off — not a result, just over.
  idle;

  Color get color => switch (this) {
        StatusTone.waiting => cc.gold600,
        StatusTone.working => cc.ink500,
        StatusTone.needsReview => cc.warning,
        StatusTone.good => cc.success,
        StatusTone.bad => cc.error,
        StatusTone.idle => cc.textTertiary,
      };
}

/// Compact colored status pill.
class StatusPill extends StatelessWidget {
  const StatusPill(this.text, this.color,
      {super.key, this.showDot = false, this.backgroundColor});

  /// The same pill, coloured by what the status means rather than by a
  /// token the call site picked.
  StatusPill.tone(this.text, StatusTone tone,
      {super.key, this.showDot = false, this.backgroundColor})
      : color = tone.color;

  final String text;
  final Color color;

  /// A filled dot in [color] before the label — the redesign spec's
  /// StatusChip grammar. Off by default so existing pills are
  /// unchanged.
  final bool showDot;

  /// Overrides the default 9%-of-[color] tint when a spec pair names
  /// an exact background token (see StatusChip in
  /// console_components.dart).
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: .4)),
      ),
      // ── ONE LINE, ALWAYS ──────────────────────────────────────────
      //
      // "READY FOR TRAVEL" wrapped to two lines inside its pill, and a
      // table row sizes to its tallest cell — so ONE long status made
      // that row visibly taller than the six around it and the whole
      // list lost its rhythm. Nothing was broken and it read as sloppy,
      // which on the screen a desk works in all day is the same thing.
      //
      // `softWrap: false` with ellipsis rather than a shorter
      // vocabulary: the words are the status names the rest of the
      // system uses, and renaming them here to fit would put the pill
      // and the glossary out of step.
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration:
                  BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            fit: FlexFit.loose,
            child: Text(text.toUpperCase(),
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                // 10 px (was 8.5): in Inter the capitals of an 8.5 px
                // label stand 6.5 px tall. The tracking comes down from
                // 1 to 0.6 with it, so a lead's CONTACTED and DUE side
                // by side still fit the 150 px Status column.
                style: AppType.eyebrow(color: color)
                    .copyWith(fontSize: 10, letterSpacing: 0.6)),
          ),
        ],
      ),
    );
  }
}

/// How far through something is, as a bar and a figure.
///
/// A progress column that renders "40%" as plain text is a number the
/// eye has to read and compare one row at a time. The same value as a
/// short bar is comparable down a column at a glance, which is the
/// entire job of a progress column in a list.
///
/// The figure stays beside the bar rather than being replaced by it —
/// "roughly two fifths" is not good enough when the question is whether
/// a booking is at 95 or 100.
class AppMeter extends StatelessWidget {
  const AppMeter(this.percent, {super.key, this.width = 44, this.tone});

  /// 0–100. Clamped, because a caller computing a ratio from a total
  /// that turned out to be zero should not paint outside its own cell.
  final int percent;
  final double width;

  /// Overrides the automatic colour. Use it where the meaning is not
  /// "more is better".
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final p = percent.clamp(0, 100);
    final c = tone ??
        (p >= 100
            ? cc.success
            : p >= 50
                ? cc.ink500
                : cc.warning);
    // ── THE BAR YIELDS, THE NUMBER NEVER DOES ─────────────────────────
    //
    // A table column is as wide as the caller made it, and this one
    // landed in a 46px cell against a 44px bar plus its figure — a
    // RenderFlex overflow, which Flutter paints as a yellow-and-black
    // hazard stripe through the middle of the list.
    //
    // So the bar is `Flexible` and the figure is not. Squeezed, the bar
    // shrinks and eventually disappears; "60%" is still on screen. The
    // other way round leaves a decorative bar where the answer used to
    // be, and a progress column whose progress you cannot read is worse
    // than the plain text it replaced.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: LinearProgressIndicator(
                value: p / 100,
                minHeight: 5,
                backgroundColor: cc.line,
                valueColor: AlwaysStoppedAnimation(c),
              ),
            ),
          ),
        ),
        const SizedBox(width: 7),
        Text('$p%',
            style: AppType.labelSmall(color: cc.textPrimary)
                .copyWith(fontFeatures: const [
              FontFeature.tabularFigures(),
            ])),
      ],
    );
  }
}

/// Section header row: title, count, then right-aligned actions.
class SectionToolbar extends StatelessWidget {
  const SectionToolbar({
    super.key,
    required this.title,
    this.subtitle,
    this.count,
    this.control,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final int? count;

  /// An optional navigation control (the module tab bar) rendered in
  /// the header row between the title and the actions, so module
  /// switching sits with the page header instead of floating in its
  /// own strip above it. Stacks under the title on narrow widths.
  final Widget? control;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Flexible(
              child: Text(title,
                  // Two lines on a phone: with ellipsis alone the
                  // engine keeps ONE line, and "Visa Travel & Return
                  // Tracking" ended in dots at 390.
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  // h2 is 32px — a hero size, and it sat at the top of
                  // every section in the console pushing the first row
                  // of actual data down the page. h2Page is 24 and was
                  // already in the scale for exactly this.
                  style: AppType.h2Page())),
          if (count != null) ...[
            const SizedBox(width: AppSpace.sm2),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: cc.gold100,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text('$count',
                  style: AppType.h3(color: cc.gold700)
                      .copyWith(fontSize: 12)),
            ),
          ],
        ]),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(subtitle!,
                style: AppType.bodySmall(color: cc.textTertiary)),
          ),
      ],
    );
    // A Row hands non-flex children unbounded width, so a Wrap inside
    // one can never wrap — four action buttons overflowed every
    // toolbar below ~640px. Narrow layouts stack title above actions,
    // where the Wrap finally has a real width to wrap within.
    return LayoutBuilder(builder: (context, constraints) {
      final narrow = constraints.maxWidth < 640;
      // Wide: the actions sit against the right edge and wrap from
      // there, so a second line lines up under the first instead of
      // starting in the middle of the page.
      final actionsWrap = Wrap(
          alignment: narrow ? WrapAlignment.start : WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.sm, runSpacing: AppSpace.sm,
          children: actions);
      if (narrow) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            titleBlock,
            if (control != null) ...[
              const SizedBox(height: AppSpace.sm),
              control!,
            ],
            // Many buttons wrapped into a screenful before the first
            // row of data (Invoices: fourteen). Past five, the last —
            // the page's main action — keeps its own line and the rest
            // slide sideways on one.
            if (actions.length > 5 && !kMobileBefore) ...[
              const SizedBox(height: AppSpace.sm),
              SingleChildScrollView(
                key: const ValueKey('toolbar-actions-strip'),
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final a in actions.take(actions.length - 1))
                    Padding(
                        padding:
                            const EdgeInsets.only(right: AppSpace.sm),
                        child: a),
                ]),
              ),
              const SizedBox(height: AppSpace.sm),
              actions.last,
            ] else if (actions.isNotEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              actionsWrap,
            ],
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 2, child: titleBlock),
          const SizedBox(width: AppSpace.md),
          if (control != null) ...[
            control!,
            const SizedBox(width: AppSpace.sm),
          ],
          Flexible(
            flex: 3,
            child: Align(
                alignment: Alignment.topRight, child: actionsWrap),
          ),
        ],
      );
    });
  }
}

/// One consistent loading/error treatment for a provider-backed screen:
/// spinner while loading, plain-words error + Retry on failure, and the
/// builder only ever runs with real data. The finance module shipped
/// seventeen screens with neither state — a slow connection rendered
/// every ledger as convincingly empty books.
class AsyncSection<T> extends StatelessWidget {
  const AsyncSection({
    super.key,
    required this.value,
    required this.builder,
    this.onRetry,
    this.what = 'this section',
  });

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  final String what;

  @override
  Widget build(BuildContext context) {
    return value.when(
      // Skeleton shimmer instead of a bare spinner: the page keeps its
      // shape while data loads, so the layout never jumps. Keyed so
      // tests can find the loading state without reaching into the
      // private class (see console_states_test.dart).
      loading: () => const _ConsoleSkeleton(key: ValueKey('console-skeleton')),
      error: (e, _) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_outlined,
                size: 36, color: cc.textTertiary),
            const SizedBox(height: AppSpace.md),
            Text('Could not load $what', style: AppType.h3()),
            const SizedBox(height: 4),
            Text(
                e.toString().contains('permission-denied')
                    ? 'Your account does not have access to this data. '
                        'Ask an admin to grant it under User Management.'
                    : 'A connection problem, not lost data. $e',
                textAlign: TextAlign.center,
                style: AppType.bodySmall()),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpace.md),
              FilledButton(
                  onPressed: onRetry, child: const Text('Try again')),
            ],
          ]),
        ),
      ),
      data: builder,
    );
  }
}

/// Skeleton loading shimmer for console sections — pulsing placeholder
/// blocks that hold the page's shape while data loads, so content never
/// jumps when it arrives. Respects reduced motion by rendering static.
class _ConsoleSkeleton extends StatefulWidget {
  const _ConsoleSkeleton({super.key});

  @override
  State<_ConsoleSkeleton> createState() => _ConsoleSkeletonState();
}

class _ConsoleSkeletonState extends State<_ConsoleSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Reduced motion: render the placeholders statically, in place.
    final reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    Widget bar(double width, double height) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: cc.mist,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
        );
    final body = Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar(220, 18),
          const SizedBox(height: AppSpace.md),
          Row(
            children: [
              Expanded(child: bar(double.infinity, 86)),
              const SizedBox(width: AppSpace.md),
              Expanded(child: bar(double.infinity, 86)),
              const SizedBox(width: AppSpace.md),
              Expanded(child: bar(double.infinity, 86)),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          bar(double.infinity, 120),
        ],
      ),
    );
    if (reduceMotion) return body;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) => Opacity(
        opacity: 0.45 + 0.35 * _ctrl.value,
        child: child,
      ),
      child: body,
    );
  }
}

/// Row-shaped table skeleton for console lists — a header bar and
/// [rows] placeholder rows that hold the table's shape while data
/// loads, so rows never jump when they arrive. Appears only after
/// [delay] (default 200ms) so a fast load never flashes it, pulses
/// like [_ConsoleSkeleton], and respects reduced motion by
/// rendering static (Console UX Phase 1, item 4). Keyed
/// `console-table-skeleton` so the loading state stays findable.
class ConsoleTableSkeleton extends StatefulWidget {
  const ConsoleTableSkeleton({
    super.key,
    this.rows = 8,
    this.delay = const Duration(milliseconds: 200),
  });

  final int rows;
  final Duration delay;

  @override
  State<ConsoleTableSkeleton> createState() => _ConsoleTableSkeletonState();
}

class _ConsoleTableSkeletonState extends State<ConsoleTableSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Timer? _delayTimer;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _delayTimer = Timer(widget.delay, () {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.shrink();
    // Reduced motion: render the placeholders statically, in place.
    final reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    Widget bar(double height) => Container(
          height: height,
          decoration: BoxDecoration(
            color: cc.mist,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
        );
    Widget row({bool header = false}) => Row(
          children: [
            Expanded(flex: 3, child: bar(header ? 16 : 14)),
            const SizedBox(width: AppSpace.md),
            Expanded(flex: 2, child: bar(header ? 16 : 14)),
            const SizedBox(width: AppSpace.md),
            Expanded(flex: 2, child: bar(header ? 16 : 14)),
            const SizedBox(width: AppSpace.md),
            Expanded(flex: 1, child: bar(header ? 16 : 14)),
            const SizedBox(width: AppSpace.md),
            SizedBox(width: 32, child: bar(header ? 16 : 14)),
          ],
        );
    final body = Padding(
      key: const ValueKey('console-table-skeleton'),
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row(header: true),
          const SizedBox(height: AppSpace.md),
          for (var i = 0; i < widget.rows; i++) ...[
            row(),
            if (i < widget.rows - 1) const SizedBox(height: AppSpace.sm),
          ],
        ],
      ),
    );
    if (reduceMotion) return body;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) => Opacity(
        opacity: 0.45 + 0.35 * _ctrl.value,
        child: child,
      ),
      child: body,
    );
  }
}

/// A dialog width that respects the viewport: the ideal width on
/// desktop, never wider than the screen minus a margin on phones.
double dialogWidth(BuildContext context, double ideal) {
  final w = MediaQuery.sizeOf(context).width;
  return ideal.clamp(0, (w - 48).clamp(280, ideal)).toDouble();
}

/// Bordered dropdown filter used across list toolbars.
class FilterDropdown<T> extends StatelessWidget {
  const FilterDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.display,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) display;
  final void Function(T) onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        // lineStrong + xs, the console field frame (inputDecoration
        // Theme): this control sat beside themed text fields wearing
        // the marketing hairline (cc.line, 1.46:1) at a larger radius,
        // so one toolbar held two different field grammars.
        border: Border.all(color: cc.lineStrong),
        borderRadius: BorderRadius.circular(AppRadius.xs),
        color: cc.surface,
      ),
      child: DropdownButton<T>(
        value: value,
        underline: const SizedBox(),
        isDense: true,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        hint: Text(label),
        items: [
          for (final item in items)
            DropdownMenuItem(
                value: item,
                child: Text('$label: ${display(item)}',
                    style: AppType.bodySmall()
                        .copyWith(color: cc.textPrimary))),
        ],
        onChanged: (v) => onChanged(v as T),
      ),
    );
  }
}

/// Search field for list toolbars.
class ToolbarSearch extends StatelessWidget {
  const ToolbarSearch(
      {super.key, required this.hint, required this.onChanged,
      this.width = 230});

  final String hint;
  final double width;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: TextField(
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search, size: 18),
          isDense: true,
        ),
        onChanged: onChanged,
      ),
    );
  }
}

/// Considered empty state with a friendly prompt and optional CTA.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  }) : _filtered = false;

  /// "None exist" — the list is genuinely empty, so a create action
  /// belongs here (redesign spec §3, S2 rule).
  const EmptyState.noneExist({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  }) : _filtered = false;

  /// "None match" — rows exist but the current search or filter hides
  /// them. Deliberately NO action parameter: offering "create" here
  /// invites duplicates of records that already exist (S2 rule). The
  /// icon disc also goes quiet (mist, not the accent tint) so the two
  /// states do not read as the same event.
  const EmptyState.noMatch({
    super.key,
    this.icon = Icons.search_off,
    this.title = 'No matches',
    this.message = 'Nothing matches the current search or filter. '
        'Try a different search, or clear the filter.',
  })  : action = null,
        _filtered = true;

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  /// True when rows exist but are hidden by search/filter.
  final bool _filtered;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _filtered ? cc.mist : cc.gold100,
                shape: BoxShape.circle,
              ),
              child: Icon(icon,
                  size: 34,
                  color: _filtered ? cc.textTertiary : cc.gold600),
            ),
            const SizedBox(height: AppSpace.md),
            Text(title, style: AppType.h3(), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(message,
                textAlign: TextAlign.center,
                style:
                    AppType.bodySmall(color: cc.textTertiary)),
            if (action != null) ...[
              const SizedBox(height: AppSpace.md),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// White card shell for tables and panels.
class AdminPanel extends StatelessWidget {
  const AdminPanel({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        // e1 — resting panel (S-1), same level as DashboardPanel and
        // the table card. `rest` is the public site's shadow.
        boxShadow: AppShadows.e1,
      ),
      // The panel's own Material: a ListTile or an InkWell inside the
      // panel paints its hover and pressed ink on the nearest Material,
      // and without this that was the page under the panel's white, so
      // a row looked dead under the pointer on every screen that lists
      // rows in a panel (console polish audit, 22 Dec 2026).
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

/// Simple confirmation dialog; resolves true when confirmed.
///
/// Premium chrome (close-out): icon-chip title in the console's
/// dialog grammar, e3 via the theme dialogTheme (both
/// brightnesses), destructive = error FilledButton + warning
/// icon, non-destructive = accent FilledButton + help icon.
/// Cancel stays a TextButton; the two actions are the only
/// primaries in the region. API and return value unchanged.
///
/// [maxWidth] keeps a [message] of several sentences from making the
/// dialog as wide as the screen. [cancelLabel] is the first button: where
/// the question is asked by a Cancel button, "Cancel" would be two things.
/// [note] is one sentence in bold under the message: what stays behind
/// after a deletion, which must not be read over.
/// Below this screen width a dialog is a phone's, and an entry's reference
/// in its title gets a line of its own ([entryDialogTitle]).
const double kEntryTitlePhoneWidth = 480;

/// A dialog title with an entry's reference on its own line on a phone
/// (Release 3, screens review SCR-7): "Void MF-RCP-261220-001?" broke after
/// "MF-" at 360 px and read as two references. Wider, the one text as
/// before. The screen's width decides, not the title's own room: a dialog
/// measures its title's intrinsic size, which a LayoutBuilder cannot give.
Widget entryDialogTitle(String title) => Builder(
      builder: (context) {
        final parts = splitTitleAtReference(title);
        if (parts == null ||
            MediaQuery.sizeOf(context).width >= kEntryTitlePhoneWidth) {
          return Text(title);
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final p in parts)
              if (isEntryReference(p))
                // A reference longer than its line (a receipt number with
                // its instalment, large letters) shrinks to fit the line
                // rather than break inside the number.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(p),
                )
              else
                Text(p),
          ],
        );
      },
    );

final _entryReference = RegExp(r'^[A-Z]{2,4}-[A-Z0-9][A-Za-z0-9-]*[?:.,]?$');

/// Whether [word] is an entry's reference (MF-RCP-…, JV-…, FXD-…), with or
/// without the punctuation a title puts after it.
bool isEntryReference(String word) => _entryReference.hasMatch(word);

/// [title] cut around its first reference: the words before it, the
/// reference with its punctuation, the words after. Null when the title
/// holds no reference, or nothing but one.
List<String>? splitTitleAtReference(String title) {
  final words = title.split(' ');
  final at = words.indexWhere(isEntryReference);
  if (at < 0 || words.length == 1) return null;
  return [
    if (at > 0) words.sublist(0, at).join(' '),
    words[at],
    if (at + 1 < words.length) words.sublist(at + 1).join(' '),
  ];
}

/// [titleBuilder] draws the title ([entryDialogTitle] for an entry's
/// question); the plain text otherwise.
Future<bool> confirmDialog(BuildContext context,
    {required String title,
    required String message,
    String? note,
    String confirmLabel = 'Delete',
    String cancelLabel = 'Cancel',
    bool destructive = true,
    double maxWidth = double.infinity,
    Widget Function(String title)? titleBuilder}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: destructive
                ? cc.error.withValues(alpha: .1)
                : cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(
              destructive
                  ? Icons.warning_amber_outlined
                  : Icons.help_outline,
              size: 17,
              color: destructive ? cc.error : cc.gold600),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
            child: titleBuilder == null ? Text(title) : titleBuilder(title)),
      ]),
      // A long question scrolls; it used to be cut without a sign.
      content: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message, style: AppType.body()),
              if (note != null) ...[
                const SizedBox(height: 8),
                Text(note,
                    key: const ValueKey('confirm-note'),
                    style: AppType.body()
                        .copyWith(fontWeight: FontWeight.w600)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(cancelLabel)),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: cc.error)
              : FilledButton.styleFrom(
                  backgroundColor: cc.ink800,
                  foregroundColor: cc.onAccent),
          // Enter confirms a plain question; a deletion is never one
          // keystroke away.
          autofocus: !destructive,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// A refusal that says what to do next, in a window that stays until it
/// has been read: it may give amounts to type somewhere else.
Future<void> showRefusal(BuildContext context,
        {required String title, required String message}) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('refusal'),
        title: Text(title),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(child: Text(message)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    );

/// What a denial by the database means to the person.
const deniedWords = 'Your account does not have permission for this action. '
    'Ask an admin to grant it under User Management.';

/// What went wrong, as the operator reads it: a denial by the database as
/// what to do about it, a refusal in its own words without Dart's "Bad
/// state: " before it, a lost connection in plain words, and anything else
/// as it came. The database's own text ("[cloud_firestore/…]") never
/// reaches a window.
String failureText(Object e, {String? denied}) {
  final raw = e.toString();
  if (raw.contains('permission-denied')) return denied ?? deniedWords;
  if (e is StateError) return e.message;
  if (connectionFailed(e)) {
    return 'The connection failed. Check the connection, then look whether '
        'the change went through before trying again.';
  }
  return raw;
}

/// Whether there was no answer: what was sent may have landed all the same.
bool connectionFailed(Object e) {
  final raw = e.toString();
  return e is TimeoutException ||
      e is! StateError &&
          (raw.contains('unavailable') ||
              raw.contains('deadline-exceeded') ||
              raw.contains('SocketException') ||
              raw.contains('Failed host lookup'));
}

/// How long a failure stays on the screen: a refusal says what to do next,
/// and it takes time to read.
Duration failureTime(Object e) => Duration(seconds: e is StateError ? 10 : 4);

/// The red bar at the bottom of the page, with letters that read on it
/// by day and at night ([ConsolePalette.onAlert]).
SnackBar failureBar(String message, {Duration? duration}) => SnackBar(
      backgroundColor: cc.error,
      duration: duration ?? const Duration(seconds: 10),
      content: Text(message, style: TextStyle(color: cc.onAlert)),
    );

/// The green bar, the same way.
SnackBar successBar(String message, {Duration? duration}) => SnackBar(
      backgroundColor: cc.success,
      duration: duration ?? const Duration(seconds: 4),
      content: Text(message, style: TextStyle(color: cc.onAlert)),
    );

/// True inside a window (a dialog or any other route that pops up over
/// the page): a bar at the bottom of the page would lie behind it.
bool inWindow(BuildContext context) => ModalRoute.of(context) is PopupRoute;

/// Says why something was not done, where the person is looking. Inside a
/// window the words come in a small window on top, with one OK button:
/// the bar at the bottom of the page lay behind the open window, unseen
/// on a phone and dimmed on a laptop. On a page they are the red bar, as
/// before. [context] may be gone by now (a window that closed mid-write):
/// then the bar, through [messenger].
Future<void> showFailure(BuildContext? context, String message,
    {ScaffoldMessengerState? messenger, Duration? duration}) async {
  if (context != null && context.mounted && inWindow(context)) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('refusal'),
        title: const Text('Not done'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(child: Text(message)),
        ),
        actions: [
          FilledButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context),
              child: const Text('OK')),
        ],
      ),
    );
  }
  final m = messenger ??
      (context != null && context.mounted
          ? ScaffoldMessenger.maybeOf(context)
          : null);
  m?.showSnackBar(failureBar(message, duration: duration));
}

/// Runs a write with honest feedback: success is quiet, a permission
/// denial names the missing right in plain words, and any other
/// failure surfaces instead of dying as an unhandled async exception,
/// where the person is looking ([showFailure]).
/// Returns whether the write went through, so callers can skip their
/// optimistic follow-ups when it did not.
Future<bool> runGuarded(
  BuildContext context,
  Future<void> Function() op, {
  String? denied,
  String? success,
  ScaffoldMessengerState? messenger,
}) async {
  // A messenger captured before the write still shows the result after
  // the caller's context is gone (a dialog closed mid-write).
  ScaffoldMessengerState? to() => messenger ??
      (context.mounted ? ScaffoldMessenger.of(context) : null);
  try {
    await op();
    if (success != null) {
      to()?.showSnackBar(SnackBar(content: Text(success)));
    }
    return true;
  } catch (e) {
    final words = failureText(e, denied: denied);
    if (context.mounted && inWindow(context)) {
      await showFailure(context, words);
    } else {
      // On a page the bar keeps its words. A denial is said as it is, as
      // it always was: its sentence already says what did not happen.
      final denial = '$e'.contains('permission-denied');
      to()?.showSnackBar(failureBar(denial ? words : 'Failed: $words',
          duration: failureTime(e)));
    }
    return false;
  }
}

/// Small "i" affordance for features whose behaviour is not obvious
/// from the label alone. Hover (or long-press) explains; it never
/// blocks the action it sits beside.
class InfoHint extends StatelessWidget {
  const InfoHint(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: message,
      waitDuration: const Duration(milliseconds: 250),
      constraints: const BoxConstraints(maxWidth: 340),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 4),
        child: Icon(Icons.info_outline,
            size: 15, color: cc.textTertiary),
      ),
    );
  }
}

/// A sentence that has to be read before the rows of a window: what stands
/// below is not all of it. Nothing at all when [text] is empty.
class ReadFirst extends StatelessWidget {
  const ReadFirst(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => text.isEmpty
      ? const SizedBox.shrink()
      : Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: AppSpace.smd),
          padding: const EdgeInsets.all(AppSpace.smd),
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Text(text, style: AppType.bodySmall(color: cc.textPrimary)),
        );
}

/// A sum of money on one line, at the right of the place it has. Where
/// large letters make it too long it is drawn smaller: cut off, "PKR
/// 20,041,9" is a wrong figure.
class WholeFigure extends StatelessWidget {
  const WholeFigure(this.figure,
      {super.key, this.style, this.alignment = Alignment.centerRight});

  final String figure;
  final TextStyle? style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Align(
        alignment: alignment,
        heightFactor: 1,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(figure, softWrap: false, style: style),
        ),
      );
}

/// [window] as it is; on a low window (a small phone, a phone held
/// sideways, large letters) all of it in one scroll, the buttons with the
/// content. Held at the bottom, the buttons and totals of a window that has
/// many left the content no height at all: nobody could reach it.
Widget inOneScrollWhenLow(BuildContext context, AlertDialog window) {
  final size = MediaQuery.sizeOf(context);
  final height = size.height / MediaQuery.textScalerOf(context).scale(1);
  if (height >= (size.width < 600 ? 700 : 480)) return window;
  return AlertDialog(
    key: window.key,
    scrollable: true,
    title: window.title,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?window.content,
        const SizedBox(height: AppSpace.sm),
        OverflowBar(
          alignment: MainAxisAlignment.end,
          overflowAlignment: OverflowBarAlignment.end,
          children: window.actions ?? const [],
        ),
      ],
    ),
  );
}

/// An invoice line in a window: its title, and beside it what it comes to.
/// On a phone the sum stands under the title: side by side the title was
/// left a strip of 60 px, a few letters to the line.
class LineItemHeading extends StatelessWidget {
  const LineItemHeading(this.title, this.sum, {super.key});

  final String title;
  final String sum;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    final heading = Text(title,
        style: AppType.bodySmall().copyWith(
            color: cc.textPrimary, fontWeight: FontWeight.w700));
    final figures = AppType.bodySmall()
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: phone
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [heading, SelectableText(sum, style: figures)])
          : Row(children: [
              Expanded(child: heading),
              Text(sum, softWrap: false, style: figures),
            ]),
    );
  }
}

/// Label/value pair used in detail dialogs.
class DetailRow extends StatelessWidget {
  const DetailRow(this.label, this.value, {super.key, this.valueStyle});

  final String label;
  final String value;

  /// Laid over the value's own style (an amber "None yet").
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    // The label column takes 150 px on a laptop and in the desktop
    // quick-view panel. On a phone (the window under
    // AdminBreakpoints.compact, 420) that left a dialog's value 110 px
    // and broke an invoice number in two, so the label narrows to 96;
    // on the smallest phones (under 300) it sits above the value. The
    // WINDOW is read, not the box: a LayoutBuilder here would have no
    // intrinsic size, and this row lives inside IntrinsicWidth dialogs.
    final window = MediaQuery.sizeOf(context).width;
    final labelStyle =
        AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 11.5);
    final valueStyle = AppType.bodySmall()
        .copyWith(color: cc.textPrimary)
        .merge(this.valueStyle);
    if (window < 300) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: labelStyle),
            SelectableText(value, style: valueStyle),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: window < 420 ? 96 : 150,
            child: Text(label, style: labelStyle),
          ),
          Expanded(child: SelectableText(value, style: valueStyle)),
        ],
      ),
    );
  }
}

/// Premium selectable-button card — the console's single "selection"
/// grammar. Replaces checkbox / radio / checkmark-mark selectors with
/// full selectable buttons: selected = navy fill + white label (the fill
/// IS the state, never a tick), unselected = white card + ring border.
/// When [onSelected] is null the card is a display-only status button
/// (computed state, e.g. the readiness checklist — tapping would do
/// nothing, so there is deliberately no tap target); otherwise it is a
/// genuine 44px+ selector with a 160ms transition. Same radius, fill and
/// typography as the quotation type chips.
class ConsoleSelectCard extends StatelessWidget {
  const ConsoleSelectCard({
    super.key,
    required this.label,
    required this.selected,
    this.onSelected,
    this.leading,
    this.stretch = true,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final IconData? leading;
  final bool stretch;

  @override
  Widget build(BuildContext context) {
    final interactive = onSelected != null;
    // The selected fill is cc.ink800 — navy in light, near-white in
    // dark (the ramp inverts). White type on the dark fill measured
    // 1.16:1: the selected card's label was invisible in dark mode.
    // The foreground flips with the fill, the same pattern AppTable's
    // page button already uses: white on navy, paper on near-white
    // (15.98:1).
    final selectedFg = cc.dark ? cc.paper : Colors.white;
    final labelStyle = AppType.bodySmall(
      color: selected ? selectedFg : cc.textSecondary,
    ).copyWith(
      fontSize: 13,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
    );
    Widget card = _FocusRing(
      enabled: interactive,
      focused: cc.ink500,
      // Focus outline lives on an OUTER container (not on the
      // AnimatedContainer): animating the card's padding while the ring
      // paints would make the ring breathe on every hover/keyboard tick.
      // 2px ink500 matches the console's other focus rings; it sits on
      // the quiet side of the pill so it reads at every brightness.
      builder: (focused) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? cc.ink800 : cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
              color: focused
                  ? cc.ink500
                  : (selected ? cc.ink800 : cc.line),
              width: focused ? 2 : 1),
          boxShadow: selected ? AppShadows.e1 : const <BoxShadow>[],
        ),
        child: Row(
          mainAxisSize:
              stretch ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (leading != null) ...[
              Icon(leading,
                  size: 18,
                  color: selected ? selectedFg : cc.textTertiary),
              const SizedBox(width: 10),
            ],
            if (stretch)
              Expanded(child: Text(label, style: labelStyle))
            else
              Flexible(child: Text(label, style: labelStyle)),
            if (!interactive) ...[
              const SizedBox(width: 10),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 18,
                color: selected ? selectedFg : cc.textTertiary,
              ),
            ],
          ],
        ),
      ),
    );
    // Screen readers get the button-ness and the selection STATE —
    // "navy fill" is meaningless to an ear, so the state is said
    // explicitly rather than inferred from the paint.
    card = Semantics(
      label: label,
      button: interactive,
      selected: selected,
      enabled: true,
      child: card,
    );
    if (!interactive) return card;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        onTap: () => onSelected!(!selected),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: card,
      ),
    );
  }
}

/// Keyboard focus ring for one interactive card. A [Focus] whose
/// [onFocusChange] is wired to `setState` is what makes the ring show
/// up at all — reading `Focus.of(context).hasFocus` in a stateless
/// builder does NOT rebuild when focus arrives, so the ring would have
/// painted only if some unrelated rebuild happened to catch it.
class _FocusRing extends StatefulWidget {
  const _FocusRing({
    required this.enabled,
    required this.focused,
    required this.builder,
  });

  final bool enabled;
  final Color focused;
  final Widget Function(bool focused) builder;

  @override
  State<_FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<_FocusRing> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: widget.enabled,
      onFocusChange: (f) => setState(() => _focused = f),
      child: widget.builder(_focused),
    );
  }
}

// ── One rupee, one shape. One timestamp, one shape. ───────────────────
//
// The console printed the SAME RUPEE three ways, one click apart:
//
//   Dashboard   45,000        (bare — no unit at all, the currency
//                              pushed into a 9px uppercase label)
//   Finance     Rs 45,000     and (Rs 45,000) for a negative
//   Desk        PKR 45,000
//
// Three private `_rs` helpers in three files, two of them disagreeing
// on the prefix. An operator reading a receivable on the dashboard and
// the same receivable in Finance had to decide, each time, whether they
// were looking at the same kind of number.
//
// This is the one. `Rs` because sixteen accounting screens already say
// it and because it is what a Pakistani customer reads on a receipt;
// parentheses for negatives because that is the accounting convention
// the ledger screens already follow and a leading minus is the thing
// people miss.

final _rsFmt = MoneyFormat();

/// `Rs 45,000` — and `(Rs 45,000)` when it is negative.
String rs(num v) =>
    v < 0 ? '(Rs ${_rsFmt.format(-v)})' : 'Rs ${_rsFmt.format(v)}';

/// The number alone, for a cell whose column header already carries the
/// unit. Still parenthesises a negative.
String rsBare(num v) =>
    v < 0 ? '(${_rsFmt.format(-v)})' : _rsFmt.format(v);

// Dates ran to NINE formats across the console, on both 12- and 24-hour
// clocks — `d MMM h:mm a`, `d MMM HH:mm`, `d MMM HH:mm:ss`, `d MMM yy`,
// `d MMM y`, `d MMM yyyy`, `d MMM`, `HH:mm`, `yyMMdd` — plus a raw ISO
// string rendered straight into the notification centre. Two shapes are
// enough: a date, and a moment.

final _dayFmt = DateFormat('d MMM yyyy');
final _momentFmt = DateFormat('d MMM, HH:mm');

/// `21 Aug 2026`. Four-digit year: a voucher dated "21 Aug 26" is one
/// support call per customer who reads it as 2026-vs-2126 nonsense, and
/// two characters is not a layout problem.
///
/// The day on THIS computer's calendar. The booking model reads every
/// stored moment as UTC, and a date picked with no hour is stored as
/// Lahore's midnight, 19:00 the evening before in UTC: printed as it
/// was handed over, a departure picked as 10 Dec was listed as 9 Dec.
/// A value that is already local comes through unchanged.
String dayOf(DateTime? d) =>
    d == null ? '—' : _dayFmt.format(d.toLocal());

/// `21 Aug, 14:30`. 24-hour, because the console is a work tool and
/// half of it was already on a 24-hour clock. On this computer's
/// clock, for the same reason as [dayOf].
String momentOf(DateTime? d) =>
    d == null ? '—' : _momentFmt.format(d.toLocal());

/// The same, from whatever the database happened to store — an ISO
/// string, a Timestamp already converted, or nothing.
String momentOfRaw(Object? v) {
  if (v == null) return '—';
  if (v is DateTime) return momentOf(v);
  final parsed = DateTime.tryParse('$v');
  // A value that will not parse is shown as it is rather than as an
  // em-dash: "—" would claim there is no timestamp when there is one
  // this function simply could not read.
  return parsed == null ? '$v' : momentOf(parsed.toLocal());
}


/// One thing a row can do: an icon on a desktop, a menu line on a phone.
class RowAction {
  const RowAction(this.label, this.icon, this.onPressed,
      {this.id, this.color, this.iconSize = 18});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? id;
  final Color? color;
  final double iconSize;
}

/// The actions at the end of a list row.
///
/// Four or five icons beside a name left the name a few letters wide
/// on a phone, and the icons too close to hit. Under 600px they fold
/// into one menu with their names written out.
class RowActions extends StatelessWidget {
  const RowActions(this.actions, {super.key});
  final List<RowAction> actions;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    if (kMobileBefore || MediaQuery.sizeOf(context).width >= 600) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        for (final a in actions)
          IconButton(
            key: a.id == null ? null : ValueKey<String>(a.id!),
            tooltip: a.label,
            iconSize: a.iconSize,
            onPressed: a.onPressed,
            icon: Icon(a.icon, color: a.color),
          ),
      ]);
    }
    return PopupMenuButton<int>(
      tooltip: 'Actions',
      icon: const Icon(Icons.more_vert),
      onSelected: (i) => actions[i].onPressed?.call(),
      itemBuilder: (_) => [
        for (var i = 0; i < actions.length; i++)
          PopupMenuItem<int>(
            key: actions[i].id == null
                ? null
                : ValueKey<String>(actions[i].id!),
            value: i,
            enabled: actions[i].onPressed != null,
            child: Row(children: [
              Icon(actions[i].icon, size: 18, color: actions[i].color),
              const SizedBox(width: AppSpace.sm2),
              Flexible(
                  child: Text(actions[i].label.split(':').first,
                      style: actions[i].color == null
                          ? null
                          : TextStyle(color: actions[i].color))),
            ]),
          ),
      ],
    );
  }
}
