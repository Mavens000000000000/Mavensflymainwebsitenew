/// Responsive helpers for the admin console — Agent E (2026-10-30).
///
/// The console's shared components (admin_ui.dart: SectionToolbar,
/// dialogWidth, AppTable's horizontal scroll) already handle the common
/// cases. This file covers the remaining ones: dual-pane layouts that
/// must stack on phones, side-by-side editor rows, tabular money text,
/// and adaptive page padding. Presentation only — no data, auth,
/// or permission logic lives here.
///
/// Breakpoint matches SectionToolbar's 640px narrow switch so the whole
/// console flips layout at the same width. Imports only the three
/// canonical token sources (tokens.dart, typography.dart,
/// console_palette.dart) plus flutter/material.dart — per
/// work/admin_design_tokens.dart.
library;

import '../../../core/debug/mobile_before.dart';
import 'app_table.dart';
import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

/// Widths below which the console uses its stacked layouts.
///
/// ── THE TWO SHELL BREAKPOINTS (layout restructure S-4) ─────────────
///
/// The console shell has exactly TWO structural breakpoints. Screens
/// should read pane width (LayoutBuilder) for their internal layout
/// decisions and reserve window-width checks for these two shell
/// behaviours — seven different hand-rolled widths deciding layout
/// was the fragmentation this documents against.
///
///   640 ([narrow]) — STACK. Below it: rows become columns, panes
///     stack, the top bar drops its trail/website controls into the
///     account menu (S-6), SectionToolbar stacks title over actions.
///     At/above it, side-by-side layout is allowed.
///   1100 ([rail]) — RAIL. At/above it the sidebar is a permanent
///     rail (248 expanded / 72 collapsed) beside the content; below
///     it the rail becomes a drawer over full-width content
///     (admin_dashboard.dart). This is a SHELL decision only —
///     screens must not key their own columns off 1100.
abstract final class AdminBreakpoints {
  /// Phone portrait / narrow split: rows become columns, panes stack.
  static const double narrow = 640;

  /// Small phone: page padding tightens one more step.
  static const double compact = 420;

  /// Shell rail breakpoint: permanent sidebar at/above, drawer below.
  static const double rail = 1100;
}

extension AdminResponsiveContext on BuildContext {
  /// True below [AdminBreakpoints.narrow] (matches SectionToolbar).
  bool get isNarrow => MediaQuery.sizeOf(this).width < AdminBreakpoints.narrow;

  /// True on small phones where outer padding should tighten.
  bool get isCompact => MediaQuery.sizeOf(this).width < AdminBreakpoints.compact;
}

/// The console's Theme for the window it stands in: [consoleTheme], and
/// on a phone dialogs that use the screen (the default 40 px side
/// margins left forms a strip 300 px wide).
///
/// One function, because the tests that draw the console's windows use
/// it too. They had margins of their own, so they passed an Add booking
/// form that showed no dates on a real phone (22 Dec 2026).
ThemeData consoleLook(BuildContext context) {
  final theme = consoleTheme(cc, Theme.of(context));
  if (MediaQuery.sizeOf(context).width >= 600) return theme;
  return theme.copyWith(
      dialogTheme: theme.dialogTheme.copyWith(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 16)));
}

/// A [Row] that becomes a [Column] below the narrow breakpoint.
///
/// Children written for the Row keep working in the Column: there an
/// [Expanded] or [Flexible] child takes its own height (a stacked
/// Column in a page scroll has content-driven height, where flex
/// would throw on unbounded constraints). Spacing is applied between
/// children on both axes — do not add your own SizedBox gaps.
///
/// It is ONE [Flex] that turns, not a Row swapped for a Column: the
/// swap built every child afresh, so somebody typing in a form who
/// turned the phone lost the cursor and the keyboard closed.
class AdaptiveRow extends StatelessWidget {
  const AdaptiveRow({
    super.key,
    required this.children,
    this.spacing = AppSpace.md,
    this.crossAxisAlignment = CrossAxisAlignment.start,
    this.mainAxisAlignment = MainAxisAlignment.start,
  });

  final List<Widget> children;
  final double spacing;
  final CrossAxisAlignment crossAxisAlignment;
  final MainAxisAlignment mainAxisAlignment;

  /// The same widget on both axes, so what is typed in it keeps its
  /// cursor: stacked, its flex is 0 and it takes its own height.
  static Widget _child(Widget w, {required bool stacked}) => w is Flexible
      ? Flexible(
          key: w.key, flex: stacked ? 0 : w.flex, fit: w.fit, child: w.child)
      : w;

  @override
  Widget build(BuildContext context) {
    final stacked = context.isNarrow;
    return Flex(
      direction: stacked ? Axis.vertical : Axis.horizontal,
      mainAxisSize: stacked ? MainAxisSize.min : MainAxisSize.max,
      mainAxisAlignment:
          stacked ? MainAxisAlignment.start : mainAxisAlignment,
      crossAxisAlignment:
          stacked ? CrossAxisAlignment.stretch : crossAxisAlignment,
      children: [
        for (final (i, w) in children.indexed) ...[
          if (i > 0)
            SizedBox(
                width: stacked ? null : spacing,
                height: stacked ? spacing : null),
          _child(w, stacked: stacked),
        ],
      ],
    );
  }
}

/// A fixed side pane + main content that stacks on narrow screens.
///
/// Wide: `[side | main]` with a vertical divider. Narrow: side on top
/// (capped at [sideCollapsedHeight] so an internally-scrolling side
/// like a ListView cannot push the main content off a fixed-height
/// dialog), then a divider, then the main content filling the rest.
class DualPane extends StatelessWidget {
  const DualPane({
    super.key,
    required this.side,
    required this.main,
    this.sideWidth = 250,
    this.sideCollapsedHeight = 220,
    this.spacing = AppSpace.md,
  });

  final Widget side;
  final Widget main;
  final double sideWidth;
  final double sideCollapsedHeight;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    if (context.isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: sideCollapsedHeight, child: side),
          SizedBox(height: spacing),
          const Divider(height: 1),
          SizedBox(height: spacing),
          Expanded(child: main),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: sideWidth, child: side),
        const VerticalDivider(width: 1),
        Expanded(child: main),
      ],
    );
  }
}

/// Page-level scaffold padding that tightens on small screens.
///
/// 32px desktop / 24px tablet / 16px phone, content capped at
/// [maxWidth] and top-aligned. Sections already padded by the console
/// shell should not add this on top — it is for top-level pages that
/// own their outer padding.
class ResponsivePage extends StatelessWidget {
  const ResponsivePage({
    super.key,
    required this.child,
    this.maxWidth = 1440,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final pad = context.isCompact
        ? AppSpace.md
        : context.isNarrow
            ? AppSpace.lg
            : AppSpace.xl;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: child,
        ),
      ),
    );
  }
}

/// Small tabular financial figures for rows and table cells.
///
/// Complements [AppType.price] (the 26px hero amount style): same
/// tabular figures at body size, right-aligned by default so columns
/// of amounts stay aligned on narrow screens. Uses the console palette
/// so dark mode follows.
class MoneyText extends StatelessWidget {
  const MoneyText(
    this.value, {
    super.key,
    this.style,
    this.align = TextAlign.right,
    this.color,
  });

  final String value;
  final TextStyle? style;
  final TextAlign align;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      value,
      textAlign: align,
      overflow: TextOverflow.ellipsis,
      style: (style ?? AppType.body()).copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? cc.textPrimary,
      ),
    );
  }
}

/// A page of a header over something that fills the rest and scrolls.
///
/// On a desktop it is a plain [Column]: the header stays pinned and the
/// [Expanded] child scrolls under it. On a phone the header (a title,
/// a row of buttons, the figures, the filters) is most of a screen or
/// more; pinned, it left the list a strip or nothing, and a finger
/// anywhere moved nothing. There the page is one scroller: the header
/// leaves as it is dragged and the list grows into the room.
///
/// A table as the [Expanded] child is laid out whole (it is paged, and
/// a phone gets one card a record), so the page has a single scroller.
class TablePageColumn extends StatelessWidget {
  const TablePageColumn({
    super.key,
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });
  final List<Widget> children;
  final CrossAxisAlignment crossAxisAlignment;

  Widget _column(List<Widget> c, {bool min = false}) => Column(
      crossAxisAlignment: crossAxisAlignment,
      mainAxisSize: min ? MainAxisSize.min : MainAxisSize.max,
      children: c);

  @override
  Widget build(BuildContext context) {
    // A phone on its side is wide and 390px tall: the same pinned
    // header takes the same screenful there.
    final size = MediaQuery.sizeOf(context);
    // A laptop is short too (768 to 864 px, less with the browser's
    // bars or at 125% zoom): a header of buttons, figures and filters
    // left the list two rows, and the wheel anywhere above them moved
    // nothing. Under 900 px the page is one scroller there as well.
    if (kMobileBefore || (size.width >= 600 && size.height >= 900)) {
      return _column(children);
    }
    return LayoutBuilder(builder: (context, box) {
      final at = children.indexWhere((c) => c is Flexible);
      if (!box.hasBoundedHeight) {
        return _column([
          for (final c in children) c is Flexible ? c.child : c,
        ], min: true);
      }
      // Already inside another page's NestedScrollView (the Posting
      // Center's Sheet import tab is a whole page inside its tab):
      // a second NestedScrollView here makes the two scroll
      // controllers adopt each other as parent and detach in a loop
      // until the stack overflows — the console died the moment the
      // tab was clicked. Slivers give the same shape (header scrolls
      // away, list fills what is left) with no second controller to
      // fight the outer one.
      if (at >= 0 &&
          context.findAncestorWidgetOfExactType<NestedScrollView>() !=
              null) {
        return CustomScrollView(slivers: [
          SliverToBoxAdapter(
              child: _column(children.sublist(0, at), min: true)),
          SliverFillRemaining(
            hasScrollBody: true,
            child: _column(children.sublist(at)),
          ),
        ]);
      }
      if (at < 0 || (children[at] as Flexible).child is AppTable) {
        return SingleChildScrollView(
          child: _column([
            for (final c in children) c is Flexible ? c.child : c,
          ], min: true),
        );
      }
      // The header and the list are driven as one: a drag up takes
      // the header away first and then goes on into the rows; a drag
      // down runs the rows back to their top and then brings the
      // header back. The list has the whole screen once the header
      // has left.
      return NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
              child: _column(children.sublist(0, at), min: true)),
        ],
        body: _column(children.sublist(at)),
      );
    });
  }
}
