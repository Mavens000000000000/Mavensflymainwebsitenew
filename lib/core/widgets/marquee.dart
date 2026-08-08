import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Endless horizontal marquee — drifts its children slowly leftward,
/// looping seamlessly. Used for the destination strip.
///
/// [scrollFactor] links the strip to the PAGE scroll: scrolling down
/// nudges the marquee along its track, so the strip feels physically
/// geared to the user's own movement (desktop and mobile).
class Marquee extends StatefulWidget {
  const Marquee({
    super.key,
    required this.children,
    this.height = 56,
    this.velocity = 28, // logical px per second
    this.spacing = 40,
    this.scrollFactor = 0.35,
  });

  final List<Widget> children;
  final double height;
  final double velocity;
  final double spacing;
  final double scrollFactor;

  @override
  State<Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<Marquee>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  )..repeat();

  final _contentKey = GlobalKey();
  double _contentWidth = 0;
  ScrollPosition? _position;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _position = Scrollable.maybeOf(context)?.position;
      final box =
          _contentKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null) {
        setState(() => _contentWidth = box.size.width);
        // Re-time the loop so speed matches [velocity] for this width.
        _controller.duration = Duration(
            milliseconds:
                (box.size.width / widget.velocity * 1000).round());
        _controller.reset();
        _syncMotion();
      } else {
        setState(() {}); // attach _position to the AnimatedBuilder
      }
    });
  }

  /// A strip that slides on its own, forever, is the single most
  /// literal thing on the page that prefers-reduced-motion is asking to
  /// stop — and it was the one piece of continuous motion with no way to
  /// pause it. Under the preference the destinations simply sit still
  /// and stay readable; none of them are removed.
  void _syncMotion() {
    if (!mounted) return;
    if (AppMotion.reduced(context)) {
      if (_controller.isAnimating) _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _row({Key? key}) => Row(
        key: key,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final child in widget.children)
            Padding(
              padding: EdgeInsets.only(right: widget.spacing),
              child: child,
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      // RepaintBoundary: the drift repaints only this strip, never the
      // surrounding page.
      child: RepaintBoundary(
        child: ClipRect(
        child: AnimatedBuilder(
          animation: _position == null
              ? _controller
              : Listenable.merge([_controller, _position]),
          builder: (context, _) {
            // The scroll gearing has to go too, not just the loop: a
            // strip that slides sideways whenever the page scrolls is
            // still a strip that slides sideways.
            if (AppMotion.reduced(context)) {
              return OverflowBox(
                maxWidth: double.infinity,
                alignment: Alignment.centerLeft,
                child: _row(key: _contentKey),
              );
            }
            // Autonomous drift + scroll-geared nudge, wrapped onto the
            // seamless loop so the strip never shows a seam.
            final scroll = (_position?.hasPixels ?? false)
                ? _position!.pixels * widget.scrollFactor
                : 0.0;
            double dx = 0;
            if (_contentWidth > 0) {
              final travel =
                  _controller.value * _contentWidth + scroll;
              dx = -(((travel % _contentWidth) + _contentWidth) %
                  _contentWidth);
            }
            return OverflowBox(
              maxWidth: double.infinity,
              alignment: Alignment.centerLeft,
              child: Transform.translate(
                offset: Offset(dx, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _row(key: _contentKey),
                    _row(),
                  ],
                ),
              ),
            );
          },
        ),
        ),
      ),
    );
  }
}
