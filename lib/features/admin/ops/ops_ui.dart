/// The pieces the two operations boards share (Transport dispatch and
/// Hotel check-ins, owner approval 2026-12-08).
///
/// Both boards are built from the console's own widgets. This file
/// holds the few the console did not have, once, so the two boards
/// cannot drift apart: the layout decisions computed from one width
/// ([OpsLayout]), the navy band ([OpsBand]), the status box and its
/// phone legend, the sentence-case flags, the count, clock, notice and
/// header pieces, the note and reason blocks, the keyboard focus edge
/// of a pressable card, the dashed edge painter, and the two small
/// dialogs (a reason, a note).
///
/// Presentation only: no providers, no board logic, no data. Every
/// colour off the band is `cc`, resolved at paint time, so night mode
/// follows; the band itself is `AppColors`, navy in both brightnesses.
/// A widget here that paints `cc` must not be built `const` by its
/// caller, or it keeps its daytime colours after a toggle.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../widgets/admin_ui.dart';
import '../widgets/console_hero.dart';

// ── Tones ─────────────────────────────────────────────────────────────

/// The five tones the boards colour by: time labels, flags, the step
/// circles of the column headers. What a tone MEANS is the board
/// logic's decision; this file only paints it.
enum OpsTone { amber, grey, blue, green, red }

/// A tone's colour, read from `cc` when it is painted: amber is
/// `warning`, grey `textTertiary`, blue `info`, green `success` and
/// red `error`.
Color opsToneColor(OpsTone t) => switch (t) {
      OpsTone.amber => cc.warning,
      OpsTone.grey => cc.textTertiary,
      OpsTone.blue => cc.info,
      OpsTone.green => cc.success,
      OpsTone.red => cc.error,
    };

/// Words and marks on a filled `cc.ink800` or `cc.info` ground (a
/// timeline bar, the "Now" pill): white by day, the night paper at
/// night. White on the night `cc.info` measures 1.73:1; the paper
/// measures 10.7:1. The console flips its navy fills the same way
/// (`ConsoleSelectCard` in admin_ui.dart).
Color onFill() => cc.dark ? cc.paper : Colors.white;

// ── Layout ────────────────────────────────────────────────────────────

/// Every layout decision of both boards, computed ONCE from W and
/// passed down, so no child measures itself to choose a layout.
///
/// W is the content width inside the page padding: the pane less 24 a
/// side when the pane is at least 640 wide, else less 16 a side.
/// Window 1440 gives W 1144, 1366 gives 1070, 1024 (drawer) 976, 820
/// gives 772 and 390 gives 358.
@immutable
class OpsLayout {
  const OpsLayout._({
    required this.w,
    required this.phone,
    required this.bandPhone,
    required this.bandWide,
    required this.timelineFull,
    required this.fourColumns,
    required this.fullDetail,
    required this.staysTable,
    required this.listTable,
  });

  /// Pure: the same W always gives the same layout.
  factory OpsLayout.of(double w) => OpsLayout._(
        w: w,
        phone: w < 608,
        bandPhone: w < 560,
        bandWide: w > 984,
        timelineFull: w > 924,
        fourColumns: w > 1064,
        fullDetail: w > 1124,
        staysTable: w >= 1060,
        listTable: w >= 1060,
      );

  /// The content width the decisions below were taken from.
  final double w;

  /// W < 608 (a pane under 640, the console's narrow breakpoint): the
  /// phone arrangement, one card across.
  final bool phone;

  /// W < 560: the band keeps its heading and day buttons, and the four
  /// figures follow it as white tiles, as on the dashboards.
  final bool bandPhone;

  /// W > 984: the band's heading and figures side by side.
  final bool bandWide;

  /// W > 924: the day timeline's full layout (else stacked lanes).
  final bool timelineFull;

  /// W > 1064: the board's four columns (else two).
  final bool fourColumns;

  /// W > 1124: weekdays in the stays table; trip cards padded 14, not 12.
  final bool fullDetail;

  /// W >= 1060: the stays table (else stay cards).
  final bool staysTable;

  /// W >= 1060: the transport List view's table (else trip cards).
  final bool listTable;

  @override
  bool operator ==(Object other) => other is OpsLayout && other.w == w;

  @override
  int get hashCode => w.hashCode;

  @override
  String toString() => 'OpsLayout(w: $w)';
}

// ── The band ──────────────────────────────────────────────────────────

/// Which of the band's three day buttons is lit.
enum OpsDayButton { today, tomorrow, pick }

/// One navy band per board: the heading, the three day buttons and the
/// four figures, which are always 2 × 2.
///
/// The arrangement comes from [layout] and is never measured here:
/// - [OpsLayout.bandWide] (W > 984): the heading and the day buttons
///   on the left, the figures on the right;
/// - from W 560 to 984: the heading, the figures, then the buttons;
/// - [OpsLayout.bandPhone] (W < 560): the band holds the heading and a
///   row of three stretched buttons, and the figures follow it as four
///   white [StatCard]s, two to a row, their width taken from the
///   band's own box as the dashboards do.
///
/// All three day buttons are [OutlinedButton]s whatever is chosen;
/// only their style changes. One widget type keeps a button's
/// keyboard focus when it is pressed: swapping it for a FilledButton
/// replaced the element and dropped the focus.
class OpsBand extends StatelessWidget {
  const OpsBand({
    super.key,
    required this.layout,
    required this.title,
    required this.subtitle,
    required this.dateLabel,
    required this.figures,
    required this.selected,
    required this.onToday,
    required this.onTomorrow,
    required this.onPickDate,
  });

  final OpsLayout layout;
  final String title;
  final String subtitle;

  /// The chosen day as the band prints it beside the calendar icon,
  /// for example `Tuesday, 8 December 2026 · Saudi date`.
  final String dateLabel;

  /// Exactly four. Before the data arrives each value is `—` and each
  /// caption `Loading…`. [OpsBand] shows a figure's amber dot only
  /// when it asks for one AND its value has loaded AND is above 0. A
  /// caption of '' shows none, and its tile stays as tall as the one
  /// beside it (L3).
  final List<({String label, String value, String caption, bool warn})>
      figures;

  final OpsDayButton selected;
  final VoidCallback onToday;
  final VoidCallback onTomorrow;
  final VoidCallback onPickDate;

  /// The amber dot needs a figure that asks for it, has loaded and is
  /// above 0: `—` has not loaded yet, and `0` needs nobody.
  static bool _showsWarn(
      ({String label, String value, String caption, bool warn}) f) {
    if (!f.warn) return false;
    final n = int.tryParse(f.value.replaceAll(',', '').trim());
    return n != null && n > 0;
  }

  @override
  Widget build(BuildContext context) {
    assert(figures.length == 4, 'the band shows exactly four figures');
    if (layout.bandPhone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ConsoleHero(
            padding: const EdgeInsets.all(AppSpace.md + 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _heading(),
                const SizedBox(height: AppSpace.md),
                _phoneDayButtons(),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.smd),
          LayoutBuilder(builder: (context, constraints) {
            final tile = ((constraints.maxWidth - AppSpace.smd) / 2)
                .clamp(0.0, double.infinity);
            return Wrap(
              spacing: AppSpace.smd,
              runSpacing: AppSpace.smd,
              children: [
                for (final f in figures)
                  StatCard(
                    width: tile,
                    label: f.label,
                    value: f.value,
                    caption: f.caption,
                    warn: _showsWarn(f),
                    textLines: 2,
                  ),
              ],
            );
          }),
        ],
      );
    }
    return ConsoleHero(
      child: layout.bandWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _heading(),
                      const SizedBox(height: AppSpace.lg),
                      _dayButtons(),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.xl),
                Expanded(flex: 6, child: _figureGrid()),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _heading(),
                const SizedBox(height: AppSpace.lg),
                _figureGrid(),
                const SizedBox(height: AppSpace.lg),
                _dayButtons(),
              ],
            ),
    );
  }

  /// The chip, the title, the subtitle and the date, as the
  /// dashboards' band heading.
  Widget _heading() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const HeroChip(
              label: 'Operations', icon: Icons.event_available_outlined),
          const SizedBox(height: AppSpace.md),
          Text(title,
              style: AppType.h1(color: AppColors.textOnDark)
                  .copyWith(fontSize: 28, letterSpacing: -0.6)),
          const SizedBox(height: AppSpace.sm),
          Text(subtitle,
              style: AppType.bodySmall(color: AppColors.textOnDarkMuted)),
          const SizedBox(height: AppSpace.sm),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.calendar_today_outlined,
                  size: 13, color: AppColors.heroAccent),
              const SizedBox(width: AppSpace.xs2),
              Flexible(
                child: Text(
                  dateLabel,
                  style: AppType.bodySmall(color: AppColors.textOnDarkFaint)
                      .copyWith(fontSize: 12.5, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ],
      );

  /// The four figures, two to a row, each tile half of the band's
  /// figure box.
  Widget _figureGrid() {
    Widget tile(({String label, String value, String caption, bool warn}) f) =>
        HeroStat(
          label: f.label,
          value: f.value,
          caption: f.caption,
          warn: _showsWarn(f),
          captionLines: 2,
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < figures.length; i += 2) ...[
          if (i > 0) const SizedBox(height: AppSpace.smd),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: tile(figures[i])),
              const SizedBox(width: AppSpace.smd),
              Expanded(
                child: i + 1 < figures.length
                    ? tile(figures[i + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// A day button that says whether it is the chosen one. The merge
  /// puts the state on the button's own node, which is the one a
  /// screen reader lands on.
  static Widget _announced(bool lit, Widget button) =>
      MergeSemantics(child: Semantics(selected: lit, child: button));

  ButtonStyle _styleFor(bool lit) =>
      lit ? HeroButtons.primary() : HeroButtons.secondary();

  Widget _dayButtons() {
    Widget button(OpsDayButton which, String label, VoidCallback onPressed) {
      final lit = selected == which;
      return _announced(
        lit,
        OutlinedButton(
          style: _styleFor(lit),
          onPressed: onPressed,
          child: Text(label),
        ),
      );
    }

    final pickLit = selected == OpsDayButton.pick;
    return Wrap(
      spacing: AppSpace.sm2,
      runSpacing: AppSpace.sm2,
      children: [
        button(OpsDayButton.today, 'Today', onToday),
        button(OpsDayButton.tomorrow, 'Tomorrow', onTomorrow),
        _announced(
          pickLit,
          OutlinedButton.icon(
            style: _styleFor(pickLit),
            onPressed: onPickDate,
            icon: const Icon(Icons.calendar_today_outlined, size: 16),
            label: const Text('Pick a date'),
          ),
        ),
      ],
    );
  }

  /// The phone row: three stretched buttons in proportion to their
  /// words (67, 94 and 98 px at 14/600 with 12 px side padding), no
  /// calendar icon, each label shrinking a little rather than wrapping
  /// on the narrowest phones.
  Widget _phoneDayButtons() {
    Widget button(OpsDayButton which, String label, VoidCallback onPressed) {
      final lit = selected == which;
      return _announced(
        lit,
        OutlinedButton(
          style: _styleFor(lit).copyWith(
            padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: AppSpace.smd)),
          ),
          onPressed: onPressed,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1),
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
            flex: 7, child: button(OpsDayButton.today, 'Today', onToday)),
        const SizedBox(width: AppSpace.sm),
        Expanded(
            flex: 9,
            child: button(OpsDayButton.tomorrow, 'Tomorrow', onTomorrow)),
        const SizedBox(width: AppSpace.sm),
        Expanded(
            flex: 10,
            child: button(OpsDayButton.pick, 'Pick a date', onPickDate)),
      ],
    );
  }
}

// ── Focus, detail rows ────────────────────────────────────────────────

/// The keyboard focus edge of a pressable card or row, which an
/// [InkWell] does not draw by itself. A [Focus] above the card whose
/// `onFocusChange` calls `setState`, the console's own pattern
/// (`_FocusRing` in admin_ui.dart): reading `Focus.of(context)` in a
/// builder does not rebuild when focus arrives. [builder] draws the
/// 2 px `cc.ink500` edge when `focused` is true.
///
/// The [Focus] here is never a stop of its own: the card's [InkWell]
/// below it takes the focus, and this only hears about it, so a card
/// is one press of Tab and opens on Enter or Space.
///
/// `focused` is true only while the card ITSELF holds the focus: the
/// primary focus sits directly under this ring, which is the card's
/// [InkWell] (`OpsFocusRing › Material › InkWell`). The card's own
/// button inside it is a separate stop with the theme's ring, so the
/// card does not draw its edge then as well. `onFocusChange` hears
/// only focus entering or leaving the ring, not a move from the card
/// to its button, so the ring also listens to the [FocusManager].
class OpsFocusRing extends StatefulWidget {
  const OpsFocusRing({super.key, required this.builder});

  final Widget Function(bool focused) builder;

  @override
  State<OpsFocusRing> createState() => _OpsFocusRingState();
}

class _OpsFocusRingState extends State<OpsFocusRing> {
  final FocusNode _node = FocusNode(debugLabel: 'OpsFocusRing');
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_update);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_update);
    _node.dispose();
    super.dispose();
  }

  void _update() {
    final own = FocusManager.instance.primaryFocus?.parent == _node;
    if (mounted && own != _focused) setState(() => _focused = own);
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _node,
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (_) => _update(),
      child: widget.builder(_focused),
    );
  }
}

/// [DetailRow]'s look with a styled value (an amber `None yet`, a
/// check-in date that nobody marked). [valueStyle] is laid over the
/// row's own value style, so `TextStyle(fontWeight: FontWeight.w600,
/// color: cc.warning)` is enough. An empty value draws nothing, as
/// [DetailRow] does. Without [labelWidth] it IS a [DetailRow]: with a
/// label column of its own, "Driver" and "Check-in" stood 54 px to the
/// right of every other value on a phone. A window whose rows are all
/// this one and that shows long numbers on a phone gives its names less
/// with [labelWidth] (the stay window: 112 on a phone, 150 on a laptop),
/// and the row then draws that column itself.
class OpsDetailRow extends StatelessWidget {
  const OpsDetailRow(this.label, this.value,
      {super.key, this.valueStyle, this.labelWidth});

  final String label;
  final String value;
  final TextStyle? valueStyle;

  /// The width of the name column. Left out, the row is a [DetailRow]
  /// and lines up with every other [DetailRow] of its window.
  final double? labelWidth;

  @override
  Widget build(BuildContext context) {
    final labelWidth = this.labelWidth;
    if (labelWidth == null) {
      return DetailRow(label, value, valueStyle: valueStyle);
    }
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(label,
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 11.5)),
          ),
          Expanded(
            child: SelectableText(value,
                style: AppType.bodySmall()
                    .copyWith(color: cc.textPrimary)
                    .merge(valueStyle)),
          ),
        ],
      ),
    );
  }
}

// ── Status box and legend ─────────────────────────────────────────────

TextStyle _legendWord() => AppType.bodySmall(color: cc.textTertiary)
    .copyWith(fontSize: 12, fontWeight: FontWeight.w600);

/// The step chips with a `›` between each two. The mark is left out of
/// what a screen reader says: the chips' order says it.
List<Widget> _joinedSteps(List<Widget> steps) => [
      for (var i = 0; i < steps.length; i++) ...[
        if (i > 0)
          ExcludeSemantics(
            child: Text('›',
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 15)),
          ),
        steps[i],
      ],
    ];

/// The line under the band that says how the board works, with the
/// status steps under it. [steps] and [whenNeeded] are the boards'
/// `StatusChip`s; the steps are joined by `›` here. The steps are
/// hidden when [showSteps] is false (on a phone, where
/// [OpsLegendCard] shows them at the foot of the page).
class OpsStatusBox extends StatelessWidget {
  const OpsStatusBox({
    super.key,
    required this.sentence,
    required this.steps,
    required this.whenNeeded,
    this.showSteps = true,
  });

  final String sentence;
  final List<Widget> steps;
  final List<Widget> whenNeeded;
  final bool showSteps;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        // ink50, not paper: paper IS the page ground, so the box would
        // show only as its border.
        color: cc.ink50,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: cc.surface,
              shape: BoxShape.circle,
              border: Border.all(color: cc.line),
            ),
            child: Icon(Icons.info_outline, size: 16, color: cc.ink500),
          ),
          const SizedBox(width: AppSpace.smd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  // The sentence's first line (21 px) sits on the
                  // middle of the 28 px circle.
                  padding: const EdgeInsets.only(top: 3.5),
                  child: Text(sentence,
                      style: AppType.bodySmall(color: cc.textPrimary)
                          .copyWith(
                              fontSize: 14, fontWeight: FontWeight.w500)),
                ),
                if (showSteps && steps.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.sm2),
                  Wrap(
                    spacing: AppSpace.xs2,
                    runSpacing: AppSpace.xs2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Status steps', style: _legendWord()),
                      ..._joinedSteps(steps),
                      if (whenNeeded.isNotEmpty) ...[
                        // 4 more than the 6 between chips: 10 px.
                        Padding(
                          padding: const EdgeInsets.only(left: AppSpace.xs),
                          child: Text('When needed', style: _legendWord()),
                        ),
                        ...whenNeeded,
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The status steps at the foot of a phone page, where the status box
/// leaves them out: a white card titled `Status steps` holding the
/// same chips, then `When needed` and its chips.
class OpsLegendCard extends StatelessWidget {
  const OpsLegendCard({
    super.key,
    required this.steps,
    required this.whenNeeded,
  });

  final List<Widget> steps;
  final List<Widget> whenNeeded;

  @override
  Widget build(BuildContext context) {
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Status steps', style: AppType.h3().copyWith(fontSize: 15)),
          const SizedBox(height: AppSpace.sm2),
          Wrap(
            spacing: AppSpace.xs2,
            runSpacing: AppSpace.xs2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: _joinedSteps(steps),
          ),
          if (whenNeeded.isNotEmpty) ...[
            const SizedBox(height: AppSpace.smd),
            Wrap(
              spacing: AppSpace.xs2,
              runSpacing: AppSpace.xs2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('When needed', style: _legendWord()),
                ...whenNeeded,
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ── Flags, pills, clock, notices ──────────────────────────────────────

/// A sentence-case label chip for time labels and flags ("Starts in
/// 1 h 40 min", "Not marked: was due yesterday", "None yet"): 24 px
/// high, the tone at 9 % for its ground (the console's own tint),
/// 12/600 text in the tone, an optional 12 px icon 6 px before it.
/// Never [StatusPill], which upper-cases.
///
/// Never cut: a flag squeezed narrower than its words shrinks them a
/// little instead, and it works in a parent of any width.
/// [semanticsLabel] replaces the words for a screen reader ("Starts in
/// 1 hour 40 minutes").
class OpsFlag extends StatelessWidget {
  const OpsFlag(
    this.text, {
    super.key,
    required this.tone,
    this.icon,
    this.semanticsLabel,
  });

  final String text;
  final OpsTone tone;
  final IconData? icon;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final color = opsToneColor(tone);
    // 24 px, growing with the reader's text size up to one and a half
    // times, as the band's fixed boxes do.
    final height =
        math.min(MediaQuery.textScalerOf(context).scale(24), 24 * 1.5);
    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9),
          child: Center(
            widthFactor: 1,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 12, color: color),
                    const SizedBox(width: AppSpace.xs2),
                  ],
                  Text(
                    text,
                    maxLines: 1,
                    semanticsLabel: semanticsLabel,
                    style: AppType.bodySmall(color: color)
                        .copyWith(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A count beside a title: at least 24 × 22, on `cc.mist`, 12/600
/// tabular figures in `cc.textTertiary`.
class OpsCountPill extends StatelessWidget {
  const OpsCountPill(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) =>
      _CountPill(count: count, ground: cc.mist);
}

class _CountPill extends StatelessWidget {
  const _CountPill({
    required this.count,
    required this.ground,
    this.edge,
    this.minWidth = 24,
    this.minHeight = 22,
  });

  final int count;
  final Color ground;
  final Color? edge;
  final double minWidth;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: minWidth, minHeight: minHeight),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ground,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: edge == null ? null : Border.all(color: edge!),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              '$count',
              maxLines: 1,
              style: AppType.bodySmall(color: cc.textTertiary).copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The transport board's clock: `Saudi time now 14:20 · Lahore 16:20`
/// in a 40 px white pill, the times in tabular figures. [saudi] and
/// [lahore] are `HH:MM`. [plain] is the phone form: the same words and
/// icon on the page ground, without the pill. A screen reader hears
/// `Saudi time 14:20, Lahore time 16:20`.
class OpsClockPill extends StatelessWidget {
  const OpsClockPill({
    super.key,
    required this.saudi,
    required this.lahore,
    this.plain = false,
  });

  final String saudi;
  final String lahore;
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final words = AppType.bodySmall(color: cc.textTertiary)
        .copyWith(fontSize: 13);
    final time = words.copyWith(
      color: cc.textPrimary,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.schedule, size: 16, color: cc.textTertiary),
        const SizedBox(width: AppSpace.sm),
        Text.rich(
          TextSpan(style: words, children: [
            const TextSpan(text: 'Saudi time now '),
            TextSpan(text: saudi, style: time),
            const TextSpan(text: ' · Lahore '),
            TextSpan(text: lahore, style: time),
          ]),
          maxLines: 1,
          semanticsLabel: 'Saudi time $saudi, Lahore time $lahore',
        ),
      ],
    );
    if (plain) return content;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Align(widthFactor: 1, heightFactor: 1, child: content),
        ),
      ),
    );
  }
}

/// A notice under a board's controls: an amber icon, the words at
/// 13 px and, when [actionLabel] and [onAction] are given, a
/// [TextButton] ("Try again", "Show tomorrow"). The button stays
/// beside the words when both fit and moves under them when they do
/// not. Needs a bounded width.
class OpsNoticeRow extends StatelessWidget {
  const OpsNoticeRow(this.text, {super.key, this.actionLabel, this.onAction});

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning_amber_outlined, size: 16, color: cc.warning),
            const SizedBox(width: AppSpace.sm),
            Flexible(
              child: Text(text,
                  style: AppType.bodySmall(color: cc.textSecondary)
                      .copyWith(fontSize: 13)),
            ),
          ],
        ),
        if (actionLabel != null && onAction != null)
          TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ],
    );
  }
}

// ── Headers and group rows ────────────────────────────────────────────

/// A board tier's header ("Open trips"): the title at 15/600, the
/// count in a pill, and the hint at the right (13 px, muted), or on a
/// line of its own under them when [hintBelow] (on a phone).
class OpsTierHeader extends StatelessWidget {
  const OpsTierHeader(
    this.title,
    this.count,
    this.hint, {
    super.key,
    this.hintBelow = false,
  });

  final String title;
  final int count;
  final String hint;
  final bool hintBelow;

  @override
  Widget build(BuildContext context) {
    final titleStyle = AppType.h3().copyWith(fontSize: 15);
    final hintStyle =
        AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 13);
    if (hintBelow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: Text(title, style: titleStyle)),
              const SizedBox(width: AppSpace.sm),
              OpsCountPill(count),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          Text(hint, style: hintStyle),
        ],
      );
    }
    return Row(
      children: [
        Text(title, style: titleStyle),
        const SizedBox(width: AppSpace.sm),
        OpsCountPill(count),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Text(hint, textAlign: TextAlign.end, style: hintStyle),
        ),
      ],
    );
  }
}

/// A board column's header, 36 px high: a 22 px circle in the step's
/// tone at 12 % holding the step [number] (11.5/700) or an [icon]
/// (12 px), the [title] at 14/600, then the count pill.
///
/// The circle grows with the reader's text size, keeping the proportion
/// it has round its number at the normal size (lead decision L5): a
/// circle fixed at 22 px cut off the lower part of its number above
/// about 1.6 times. It never shrinks below 22, and an icon's circle
/// grows with it, so the headers of one row stay level.
class OpsColumnHeader extends StatelessWidget {
  const OpsColumnHeader({
    super.key,
    required this.title,
    required this.count,
    required this.tone,
    this.number,
    this.icon,
  });

  final String title;
  final int count;
  final OpsTone tone;
  final int? number;
  final IconData? icon;

  /// The step number's size and its circle's at the normal text size.
  static const double _numberSize = 11.5, _circle = 22;

  @override
  Widget build(BuildContext context) {
    final color = opsToneColor(tone);
    final grown =
        MediaQuery.textScalerOf(context).scale(_numberSize) / _numberSize;
    final circle = _circle * math.max(1.0, grown);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36),
      child: Row(
        children: [
          Container(
            width: circle,
            height: circle,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .12),
              shape: BoxShape.circle,
            ),
            child: number != null
                ? Text('$number',
                    maxLines: 1,
                    style: AppType.bodySmall(color: color).copyWith(
                        fontSize: _numberSize, fontWeight: FontWeight.w700))
                : icon != null
                    ? Icon(icon, size: 12, color: color)
                    : null,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(title, style: AppType.h3().copyWith(fontSize: 14)),
          ),
          const SizedBox(width: AppSpace.sm),
          OpsCountPill(count),
        ],
      ),
    );
  }
}

/// The quiet 56 px box a board column shows when it holds no trip.
class OpsEmptyColumn extends StatelessWidget {
  const OpsEmptyColumn({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
      ),
      child: Text('No trips',
          style: AppType.bodySmall(color: cc.textTertiary)
              .copyWith(fontSize: 12)),
    );
  }
}

/// A group heading inside a list or table ("Arriving today 8"): the
/// page ground, 7 × 20 padding, the title at 12/600 muted, the count in
/// a white pill with a hairline edge.
class OpsGroupRow extends StatelessWidget {
  const OpsGroupRow(this.title, this.count, {super.key});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: cc.paper,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
      child: Row(
        children: [
          Flexible(
            child: Text(title,
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: AppSpace.sm),
          _CountPill(
            count: count,
            ground: cc.surface,
            edge: cc.line,
            minWidth: 20,
            minHeight: 18,
          ),
        ],
      ),
    );
  }
}

// ── Note and reason blocks ────────────────────────────────────────────

/// The latest staff note, as an amber block across its parent: the
/// [headline] (600, with a 14 px warning icon), the [text] when there
/// is one, and the [stamp] line, `Note by Sana K. · 13:50`. [stamp] is
/// who and when (`Sana K. · 13:50`); the block puts `Note by ` before
/// it, and shows a stamp that already starts with those words as it
/// is.
class OpsNoteBlock extends StatelessWidget {
  const OpsNoteBlock({
    super.key,
    required this.headline,
    required this.text,
    required this.stamp,
  });

  final String headline;
  final String text;
  final String stamp;

  @override
  Widget build(BuildContext context) {
    final amber = cc.warning;
    final who = stamp.trim();
    final stampLine =
        who.isEmpty || who.startsWith('Note by ') ? who : 'Note by $who';
    return _Block(
      tone: amber,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2.5),
              child: Icon(Icons.warning_amber_outlined, size: 14, color: amber),
            ),
            const SizedBox(width: AppSpace.xs2),
            Expanded(
              child: Text(headline,
                  style: AppType.bodySmall(color: amber).copyWith(
                      fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
        if (text.trim().isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(text,
              style: AppType.bodySmall(color: cc.textSecondary)
                  .copyWith(fontSize: 12.5)),
        ],
        if (stampLine.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xs),
          Text(stampLine,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 11.5)),
        ],
      ],
    );
  }
}

/// Why a trip or stay was closed, as a red block across its parent:
/// the [title] (`Cancelled`, `No-show`, `Booking cancelled`) at 600 and
/// the reason under it. The note block's shape, without an icon.
class OpsReasonBlock extends StatelessWidget {
  const OpsReasonBlock({super.key, required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final red = cc.error;
    return _Block(
      tone: red,
      children: [
        Text(title,
            style: AppType.bodySmall(color: red)
                .copyWith(fontSize: 12.5, fontWeight: FontWeight.w600)),
        if (text.trim().isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(text,
              style: AppType.bodySmall(color: cc.textSecondary)
                  .copyWith(fontSize: 12.5)),
        ],
      ],
    );
  }
}

/// The note and reason blocks' shape: padding 9 / 11 / 10, radius 10,
/// the tone at 9 % for the ground, across the parent's width.
class _Block extends StatelessWidget {
  const _Block({required this.tone, required this.children});

  final Color tone;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

// ── Dashed edge ───────────────────────────────────────────────────────

/// A dashed rounded rectangle along the edge of its box: the day
/// timeline's "No driver yet" and "Cancelled or no-show" bars. Paint
/// it as a `CustomPaint.foregroundPainter` over the bar's own ground.
/// The stroke is drawn just inside the box, so nothing spills over.
class DashedRRectPainter extends CustomPainter {
  DashedRRectPainter({
    required this.color,
    this.radius = 8,
    this.dash = 4,
    this.gap = 3,
    this.strokeWidth = 1.2,
  });

  final Color color;
  final double radius;
  final double dash;
  final double gap;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || dash <= 0 || strokeWidth <= 0) return;
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    if (rect.isEmpty) return;
    final r = math.max(
        0.0, math.min(radius, math.min(rect.width, rect.height) / 2));
    final outline = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final step = dash + math.max(0.0, gap);
    for (final metric in outline.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += step) {
        canvas.drawPath(
            metric.extractPath(d, math.min(d + dash, metric.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.radius != radius ||
      oldDelegate.dash != dash ||
      oldDelegate.gap != gap ||
      oldDelegate.strokeWidth != strokeWidth;
}

// ── Dialogs ───────────────────────────────────────────────────────────

/// Asks for the reason a step is taken (cancel, no-show, a step back,
/// an undo) and returns it trimmed, or null when the person goes back.
///
/// One field, `Reason (one short line)`, up to 140 characters, focused
/// when the dialog opens; Enter presses the action. A reason shorter
/// than 3 characters keeps the dialog open with `Write a short reason
/// first.` under the field. The action is red when [destructive].
Future<String?> showOpsReasonDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String actionLabel,
  bool destructive = false,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _OpsReasonDialog(
      title: title,
      message: message,
      actionLabel: actionLabel,
      destructive: destructive,
    ),
  );
}

class _OpsReasonDialog extends StatefulWidget {
  const _OpsReasonDialog({
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.destructive,
  });

  final String title;
  final String message;
  final String actionLabel;
  final bool destructive;

  @override
  State<_OpsReasonDialog> createState() => _OpsReasonDialogState();
}

class _OpsReasonDialogState extends State<_OpsReasonDialog> {
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _reason.text.trim();
    if (reason.length < 3) {
      setState(() => _error = 'Write a short reason first.');
      return;
    }
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(child: SizedBox(
        width: dialogWidth(context, 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.message, style: AppType.body()),
            const SizedBox(height: AppSpace.md),
            TextField(
              controller: _reason,
              autofocus: true,
              maxLength: 140,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Reason (one short line)',
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              // Enter presses the action; a refused reason keeps the
              // focus in the field, where the words under it point.
              onEditingComplete: () {},
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      )),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Go back'),
        ),
        FilledButton(
          style: widget.destructive
              ? FilledButton.styleFrom(
                  backgroundColor: cc.error, foregroundColor: onFill())
              : null,
          onPressed: _submit,
          child: Text(widget.actionLabel),
        ),
      ],
    );
  }
}

/// Asks for a staff note and returns its headline and details,
/// trimmed, or null when the person goes back. The headline is
/// required (up to 80 characters, focused when the dialog opens); the
/// details are optional (three lines, up to 300).
Future<({String headline, String text})?> showOpsNoteDialog(
    BuildContext context) {
  return showDialog<({String headline, String text})>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _OpsNoteDialog(),
  );
}

class _OpsNoteDialog extends StatefulWidget {
  const _OpsNoteDialog();

  @override
  State<_OpsNoteDialog> createState() => _OpsNoteDialogState();
}

class _OpsNoteDialogState extends State<_OpsNoteDialog> {
  final _headline = TextEditingController();
  final _details = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _headline.dispose();
    _details.dispose();
    super.dispose();
  }

  void _submit() {
    final headline = _headline.text.trim();
    if (headline.isEmpty) {
      setState(() => _error = 'Write a headline first.');
      return;
    }
    Navigator.of(context).pop((headline: headline, text: _details.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add a note'),
      content: SingleChildScrollView(child: SizedBox(
        width: dialogWidth(context, 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _headline,
              autofocus: true,
              maxLength: 80,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Headline *',
                hintText: 'For example: Flight delayed',
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: AppSpace.sm),
            TextField(
              controller: _details,
              maxLength: 300,
              minLines: 3,
              maxLines: 3,
              decoration:
                  const InputDecoration(labelText: 'Details (optional)'),
            ),
          ],
        ),
      )),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Go back'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Add note')),
      ],
    );
  }
}

/// L7: while [saving], a tap on [child] does nothing and never reaches the
/// card or row underneath.
Widget swallowWhileSaving({required bool saving, required Widget child}) =>
    saving
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () {},
            child: child,
          )
        : child;
