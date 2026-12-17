import '../debug/mobile_before.dart';
import 'package:flutter/material.dart';

/// Hands what an inner list cannot scroll to the page around it.
///
/// Flutter gives a drag to the innermost list and keeps it there. Once
/// that list is at its end the finger moves and nothing does; on a
/// phone the list often fills the screen, so there is nowhere else to
/// put the finger and the page reads as stuck. Returns false always,
/// so the notification still reaches whoever else listens.
bool chainOverscroll(OverscrollNotification n, ScrollableState outer) {
  if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
  final p = outer.position;
  if (!p.hasContentDimensions) return false;
  if (n.dragDetails != null) {
    final to = (p.pixels + n.overscroll)
        .clamp(p.minScrollExtent, p.maxScrollExtent)
        .toDouble();
    if (to != p.pixels) p.jumpTo(to);
  } else if (n.velocity.abs() > 80) {
    // A flick that ran into the end carries on in the page.
    final to = (p.pixels + n.velocity * 0.3)
        .clamp(p.minScrollExtent, p.maxScrollExtent)
        .toDouble();
    if ((to - p.pixels).abs() > 1) {
      p.animateTo(
        to,
        duration: const Duration(milliseconds: 420),
        curve: Curves.decelerate,
      );
    }
  }
  return false;
}

/// The app's scrolling: the platform's own, plus chaining for a
/// vertical list that sits inside another.
class ChainedScrollBehavior extends MaterialScrollBehavior {
  const ChainedScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final base = super.buildOverscrollIndicator(context, child, details);
    if (kMobileBefore) return base;
    if (axisDirectionToAxis(details.direction) != Axis.vertical) return base;
    final outer = Scrollable.maybeOf(context, axis: Axis.vertical);
    if (outer == null) return base;
    return NotificationListener<OverscrollNotification>(
      onNotification: (n) => chainOverscroll(n, outer),
      child: base,
    );
  }

  // Inside another list the end must be reported, not bounced against
  // (the iPhone default), or there is nothing to hand on.
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      kMobileBefore || Scrollable.maybeOf(context, axis: Axis.vertical) == null
      ? super.getScrollPhysics(context)
      : const ClampingScrollPhysics();
}
