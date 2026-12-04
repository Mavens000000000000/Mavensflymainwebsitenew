/// Responsive helpers for the admin console — Agent E (2026-10-30).
///
/// The console's shared components (admin_ui.dart: SectionToolbar,
/// dialogWidth, AppTable's horizontal scroll) already handle the common
/// cases. This file covers the remaining ones: dual-pane layouts that
/// must stack on phones and side-by-side editor rows. Presentation
/// only — no data, auth, or permission logic lives here.
///
/// Breakpoint matches SectionToolbar's 640px narrow switch so the whole
/// console flips layout at the same width. Imports only the canonical
/// token source (tokens.dart) plus flutter/material.dart — per
/// work/admin_design_tokens.dart.
library;

import 'package:flutter/material.dart';

import '../../../core/design/tokens.dart';

/// Widths below which the console uses its stacked layouts.
abstract final class AdminBreakpoints {
  /// Phone portrait / narrow split: rows become columns, panes stack.
  static const double narrow = 640;

  /// Small phone: page padding tightens one more step.
  static const double compact = 420;
}

extension AdminResponsiveContext on BuildContext {
  /// True below [AdminBreakpoints.narrow] (matches SectionToolbar).
  bool get isNarrow => MediaQuery.sizeOf(this).width < AdminBreakpoints.narrow;

  /// True on small phones where outer padding should tighten.
  bool get isCompact => MediaQuery.sizeOf(this).width < AdminBreakpoints.compact;
}

/// A [Row] that becomes a [Column] below the narrow breakpoint.
///
/// Children written for the Row keep working in the Column: [Expanded]
/// and [Flexible] are unwrapped to their inner widgets (a stacked
/// Column in a page scroll has content-driven height, where flex
/// would throw on unbounded constraints). Spacing is applied between
/// children on both axes — do not add your own SizedBox gaps.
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

  List<Widget> _spaced(Axis axis, {bool unflex = false}) {
    final out = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        out.add(axis == Axis.horizontal
            ? SizedBox(width: spacing)
            : SizedBox(height: spacing));
      }
      out.add(unflex ? _unflex(children[i]) : children[i]);
    }
    return out;
  }

  /// Flex only makes sense on the Row axis. In the stacked Column the
  /// height is content-driven (often inside a page scroll), so an
  /// [Expanded] child would throw on unbounded height — unwrap to the
  /// inner widget, which then sizes naturally at full width.
  static Widget _unflex(Widget w) {
    if (w is Expanded) return _unflex(w.child);
    if (w is Flexible) return _unflex(w.child);
    return w;
  }

  @override
  Widget build(BuildContext context) {
    if (context.isNarrow) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _spaced(Axis.vertical, unflex: true),
      );
    }
    return Row(
      crossAxisAlignment: crossAxisAlignment,
      mainAxisAlignment: mainAxisAlignment,
      children: _spaced(Axis.horizontal),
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
