import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Counts up from 0 when scrolled into view — the classic premium-site
/// stats animation. [value] is the target; [suffix] renders after it
/// ("+", "★", "/7"…).
class AnimatedCounter extends StatefulWidget {
  const AnimatedCounter({
    super.key,
    required this.value,
    this.suffix = '',
    this.style,
    this.duration = const Duration(milliseconds: 950),
  });

  final int value;
  final String suffix;
  final TextStyle? style;
  final Duration duration;

  @override
  State<AnimatedCounter> createState() => _AnimatedCounterState();
}

class _AnimatedCounterState extends State<AnimatedCounter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: widget.duration);
  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);

  ScrollPosition? _position;
  bool _played = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _attach());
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
  }

  void _check() {
    if (_played || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    // viewportDimension throws before the scrollable's first layout.
    if (!(_position?.hasViewportDimension ?? false)) return;
    final top = box.localToGlobal(Offset.zero).dy;
    if (top < _position!.viewportDimension * 0.95) _start();
  }

  void _start() {
    if (_played) return;
    _played = true;
    _position?.removeListener(_check);
    _controller.forward();
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, _) {
        final current = (_curve.value * widget.value).round();
        return Text(
          '${_format(current)}${widget.suffix}',
          // Tabular figures, always. This number changes ~60 times a
          // second while counting up, and with proportional digits every
          // change is a different width — the whole stats row shuffles
          // sideways for the duration of the animation. Applied here
          // rather than left to callers so no stat band can miss it.
          style: (widget.style ??
                  const TextStyle(
                      color: AppColors.gold400, fontSize: 30))
              .copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()]),
        );
      },
    );
  }

  String _format(int n) {
    final s = n.toString();
    if (n < 1000) return s;
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}
