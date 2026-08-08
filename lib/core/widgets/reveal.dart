import 'package:flutter/material.dart';

import '../debug_flags.dart';
import '../design/tokens.dart';

/// Fades and slides its child up when it scrolls into the viewport —
/// the entrance choreography used by editorial/luxury sites.
///
/// [delay] staggers siblings; [play] can force immediate playback for
/// above-the-fold content.
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = 28,
    this.scaleFrom = 1.0,
    this.play = false,
  });

  final Widget child;
  final Duration delay;
  final double offset;

  /// Starting scale for a settle-into-place entrance (e.g. 0.96).
  /// 1.0 disables the scale channel entirely.
  final double scaleFrom;

  // There is no horizontal channel, deliberately.
  //
  // A `dx` used to slide each section in sideways, alternating direction
  // down the page, on the theory that this was "layered choreography".
  // It is not. Twenty-four full-width slabs sliding in from alternating
  // sides is one entrance repeated twenty-four times with the sign
  // flipped — the most recognisable scroll-reveal-library signature
  // there is, and it reads as a page with an animation plugin rather
  // than a page with motion design. It also moves content along the
  // horizontal axis the reader uses to hold their place, which is the
  // axis motion should leave alone.
  //
  // The vertical rise stays, and what carries the choreography now is
  // STAGGER: rows inside a section arriving in sequence rather than the
  // section arriving as one board. That is the difference between a slab
  // and a composition, and it costs the same transform+opacity.

  final bool play;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 640),
  );
  late final CurvedAnimation _curve =
      CurvedAnimation(parent: _controller, curve: AppMotion.easeOut);

  ScrollPosition? _position;
  bool _played = false;

  @override
  void initState() {
    super.initState();
    if (widget.play) {
      _start();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _attach());
    }
  }

  void _attach() {
    if (!mounted || _played) return;
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) {
      _start();
      return;
    }
    _position = scrollable.position;
    _position!.addListener(_check);
    _check();
    // Fail-open: if the scroll trigger never fires (detached listener,
    // replaced position, missed layout), a section must NEVER stay
    // invisible — that reads as a broken blank gap in the page.
    Future.delayed(const Duration(milliseconds: 2500), () {
      if (mounted && !_played) _start();
    });
  }

  void _check() {
    if (_played || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    // viewportDimension throws before the scrollable's first layout.
    if (!(_position?.hasViewportDimension ?? false)) return;
    final viewportHeight = _position!.viewportDimension;
    final top = box.localToGlobal(Offset.zero).dy;
    if (top < viewportHeight * 0.92) _start();
  }

  void _start() {
    if (_played) return;
    _played = true;
    _position?.removeListener(_check);
    Future.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Diagnostic kill-switch: load any page with ?r=0 to bypass every
    // Reveal (no Opacity layer at all) while hunting compositor bugs.
    if (!layerOn('r')) return widget.child;
    // Reduced motion. This widget wraps 75 places, so it is very nearly
    // "the page moves" — under prefers-reduced-motion the whole document
    // rose and faded past the reader section by section, which is exactly
    // the effect the setting exists to switch off. Content appears in
    // place instead: nothing is hidden, nothing is delayed.
    if (AppMotion.reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) {
        // Fully revealed → return the child directly: no Opacity
        // saveLayer lingers after the entrance finishes.
        if (_curve.value >= 1.0) return child!;
        final t = 1 - _curve.value;
        Widget inner = Transform.translate(
          offset: Offset(0, t * widget.offset),
          child: child,
        );
        if (widget.scaleFrom < 1.0) {
          inner = Transform.scale(
            scale: widget.scaleFrom + (1 - widget.scaleFrom) * _curve.value,
            child: inner,
          );
        }
        return Opacity(opacity: _curve.value, child: inner);
      },
      child: widget.child,
    );
  }
}
