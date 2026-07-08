import 'package:flutter/material.dart';

/// Endless horizontal marquee — drifts its children slowly leftward,
/// looping seamlessly. Used for the destination strip.
class Marquee extends StatefulWidget {
  const Marquee({
    super.key,
    required this.children,
    this.height = 56,
    this.velocity = 28, // logical px per second
    this.spacing = 40,
  });

  final List<Widget> children;
  final double height;
  final double velocity;
  final double spacing;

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box =
          _contentKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && mounted) {
        setState(() => _contentWidth = box.size.width);
        // Re-time the loop so speed matches [velocity] for this width.
        _controller.duration = Duration(
            milliseconds:
                (box.size.width / widget.velocity * 1000).round());
        _controller
          ..reset()
          ..repeat();
      }
    });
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
          animation: _controller,
          builder: (context, _) {
            final dx = _contentWidth == 0
                ? 0.0
                : -_controller.value * _contentWidth;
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
