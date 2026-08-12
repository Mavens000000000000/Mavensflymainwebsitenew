import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import 'responsive.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Cinematic motion primitives — the living layer of the landing page.
///
/// Hard rules honored throughout (repo history: web compositor bugs):
///  • transform + opacity ONLY — no filters, no repaint-heavy paints
///  • no full-viewport translucent overlays
///  • everything degrades to static on mobile or when animations are
///    disabled at the OS level (reduced motion)
/// ─────────────────────────────────────────────────────────────────────────

/// Slow ambient glow that drifts along a gentle figure-eight — the
/// "living light" behind hero and CTA copy. Reads as depth, never as
/// movement you watch. Static on mobile and under reduced motion.
class DriftingGlow extends StatefulWidget {
  const DriftingGlow({
    super.key,
    this.size = 560,
    this.color = const Color(0xFF3D99EC),
    this.opacity = 0.15,
    this.period = const Duration(seconds: 18),
    this.drift = 42,
    this.phase = 0,
  });

  final double size;
  final Color color;
  final double opacity;
  final Duration period;

  /// Maximum drift distance in px — kept small so the motion is felt,
  /// not noticed.
  final double drift;

  /// Offsets the loop so multiple glows never move in sync.
  final double phase;

  @override
  State<DriftingGlow> createState() => _DriftingGlowState();
}

class _DriftingGlowState extends State<DriftingGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: widget.period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final orb = IgnorePointer(
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              widget.color.withValues(alpha: widget.opacity),
              widget.color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
    if (AppMotion.reduced(context)) return orb;
    // Phones get the same living light at reduced travel.
    final drift =
        context.isMobile ? widget.drift * 0.6 : widget.drift;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        child: orb,
        builder: (context, child) {
          final t = _controller.value * 2 * math.pi + widget.phase;
          return Transform.translate(
            offset: Offset(
              math.sin(t) * drift,
              math.sin(2 * t + 1.1) * drift * 0.6,
            ),
            child: Transform.scale(
              scale: 1 + 0.05 * math.sin(t + 2.2),
              child: child,
            ),
          );
        },
      ),
    );
  }
}

/// Cinematic type entrance: the child rises out of an invisible mask,
/// the way title cards enter in film. Use one per headline line with
/// stepped delays for the sequenced hero open.
class RiseReveal extends StatefulWidget {
  const RiseReveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
  });

  final Widget child;
  final Duration delay;

  @override
  State<RiseReveal> createState() => _RiseRevealState();
}

class _RiseRevealState extends State<RiseReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 760));
  late final CurvedAnimation _curve =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return widget.child;
    return ClipRect(
      child: AnimatedBuilder(
        animation: _curve,
        child: widget.child,
        builder: (context, child) {
          if (_curve.value >= 1) return child!;
          return Opacity(
            opacity: _curve.value.clamp(0.0, 1.0),
            child: FractionalTranslation(
              translation: Offset(0, (1 - _curve.value) * 0.6),
              child: child,
            ),
          );
        },
      ),
    );
  }
}

/// Scroll-linked hero drift: as the page scrolls away, the hero copy
/// slides down slower than the page and gently fades — the layered
/// depth of premium consumer sites. Runs on desktop AND mobile
/// (reduced strength on touch).
class ScrollDrift extends StatefulWidget {
  const ScrollDrift({
    super.key,
    required this.child,
    this.factor = 0.22,
    this.fadeDistance = 640,
  });

  final Widget child;

  /// Fraction of the scroll offset the child lags behind by.
  final double factor;

  /// Scroll distance over which the child fades to its minimum.
  final double fadeDistance;

  @override
  State<ScrollDrift> createState() => _ScrollDriftState();
}

class _ScrollDriftState extends State<ScrollDrift> {
  /// See the note in reveal.dart. build() bailing out is not enough: the
  /// listener below fires on every scroll frame and calls setState, which
  /// rebuilds this subtree to produce byte-identical output. Paying for a
  /// rebuild per frame to render nothing is worse than paying for the
  /// parallax, which at least did something.
  static const _inert = !AppMotion.ambient;

  ScrollPosition? _position;
  double _pixels = 0;

  @override
  void initState() {
    super.initState();
    if (_inert) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _position = Scrollable.maybeOf(context)?.position;
      _position?.addListener(_update);
    });
  }

  void _update() {
    if (!mounted) return;
    if (!(_position?.hasPixels ?? false)) return;
    final pixels = _position!.pixels;
    if ((pixels - _pixels).abs() > 0.5) setState(() => _pixels = pixels);
  }

  @override
  void dispose() {
    _position?.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_inert || AppMotion.reduced(context)) return widget.child;
    final mobile = context.isMobile;
    final factor = mobile ? widget.factor * 0.55 : widget.factor;
    final drift = (_pixels * factor).clamp(0.0, 220.0);
    // The fade is desktop-only. It assumes the drifting block fits inside
    // the viewport, so that fading it out means fading out something the
    // reader has finished with. On a phone the hero column is roughly two
    // and a half screens tall, so at 640px of scroll the CTA row and the
    // service chips — which have not yet reached the top of the screen —
    // arrive already at 35% opacity and unreadable. Caught on a 390×844
    // capture partway down the hero: every control visible, none legible.
    // The drift still runs; only the fade is held back.
    final opacity = mobile
        ? 1.0
        : (1 - _pixels / widget.fadeDistance).clamp(0.35, 1.0).toDouble();
    if (drift == 0) return widget.child;
    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(0, drift),
        child: widget.child,
      ),
    );
  }
}

/// Recurring soft light-sweep that plays across its child every few
/// seconds — the tasteful "spotlight" for ONE featured element per
/// page. Far subtler than a hover sheen: low alpha, slow pass, long
/// rest between passes. Off on mobile and under reduced motion.
class AutoSheen extends StatefulWidget {
  const AutoSheen({
    super.key,
    required this.child,
    this.interval = const Duration(seconds: 7),
    this.borderRadius = 20,
  });

  final Widget child;
  final Duration interval;
  final double borderRadius;

  @override
  State<AutoSheen> createState() => _AutoSheenState();
}

class _AutoSheenState extends State<AutoSheen>
    with SingleTickerProviderStateMixin {
  /// With the kill-switch off the sweep can never play, yet the periodic
  /// timer still woke the isolate every few seconds forever and every
  /// child carried a dead Stack + AnimatedBuilder. Compile-time const:
  /// inert AutoSheen is just its child, and the whole machinery below is
  /// tree-shaken out of the web bundle.
  static const _inert = !AppMotion.ambient;

  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inert) return;
    _timer ??= Timer.periodic(widget.interval, (_) {
      if (!mounted) return;
      if (AppMotion.reduced(context)) return;
      _controller.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    // `late final`: an inert AutoSheen never constructed the controller,
    // and disposing it here would construct it on the way out.
    if (!_inert) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_inert) return widget.child;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                if (_controller.value == 0 || _controller.isCompleted) {
                  return const SizedBox.shrink();
                }
                return ClipRRect(
                  borderRadius:
                      BorderRadius.circular(widget.borderRadius),
                  child: Align(
                    alignment:
                        Alignment(-1.8 + 3.6 * _controller.value, 0),
                    child: Transform.rotate(
                      angle: 0.32,
                      child: Container(
                        width: 60,
                        height: 460,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [
                            Colors.white.withValues(alpha: 0),
                            Colors.white.withValues(alpha: 0.16),
                            Colors.white.withValues(alpha: 0),
                          ]),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
