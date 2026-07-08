import 'package:flutter/material.dart';

import '../design/tokens.dart';
import 'geometric_pattern.dart';

/// Network image with fade-in and a branded fallback: if the photo cannot
/// load (offline, CDN blocked), it degrades to the ink-gradient pattern art
/// instead of a broken image.
class SmartImage extends StatelessWidget {
  const SmartImage({super.key, required this.url, this.fit = BoxFit.cover});

  final String url;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      frameBuilder: (context, child, frame, wasSync) {
        if (wasSync) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: AppMotion.slow,
          curve: Curves.easeOut,
          child: child,
        );
      },
      errorBuilder: (context, error, stackTrace) => const _PatternFallback(),
    );
  }
}

class _PatternFallback extends StatelessWidget {
  const _PatternFallback();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(gradient: AppColors.inkGradient),
      child: GeometricPattern(opacity: 0.07, cell: 72),
    );
  }
}

/// Slow, subtle zoom (Ken Burns effect) for hero photography.
class KenBurns extends StatefulWidget {
  const KenBurns({super.key, required this.child});

  final Widget child;

  @override
  State<KenBurns> createState() => _KenBurnsState();
}

class _KenBurnsState extends State<KenBurns>
    with SingleTickerProviderStateMixin {
  // One slow cinematic zoom on load, then STOP. An endless loop keeps
  // re-rasterizing the full-viewport photo every frame — the biggest
  // main-thread drain on low-end machines.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Transform.scale(scale: 1.0 + 0.07 * t, child: child);
      },
      child: widget.child,
    );
  }
}
