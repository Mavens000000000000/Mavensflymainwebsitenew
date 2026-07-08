import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Premium detail primitives — the finishing layer: gradient type, glass
/// surfaces, film grain, spotlights and gold flourishes.
/// ─────────────────────────────────────────────────────────────────────────

/// Text filled with the champagne-gold gradient (for emphasis words).
class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => const LinearGradient(
        colors: [AppColors.gold300, AppColors.gold500, AppColors.gold300],
      ).createShader(bounds),
      child: Text(text, style: style.copyWith(color: Colors.white)),
    );
  }
}

/// Frosted glass panel with a hairline gradient border — for overlays on
/// photography and dark bands.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.lg),
    this.radius = AppRadius.lg,
    this.tint = 0.10,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.gold300.withValues(alpha: 0.55),
            Colors.white.withValues(alpha: 0.12),
            AppColors.gold500.withValues(alpha: 0.35),
          ],
        ),
      ),
      padding: const EdgeInsets.all(1.2), // gradient hairline border
      // No BackdropFilter (very expensive on Flutter web) — a deep navy
      // translucent fill gives the same glass read over photography.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 1),
        child: Container(
          padding: padding,
          color: AppColors.ink900.withValues(alpha: 0.55 + tint),
          child: child,
        ),
      ),
    );
  }
}

/// Subtle photographic film grain for dark sections — kills the "flat
/// digital" look.
class GrainOverlay extends StatelessWidget {
  const GrainOverlay({super.key, this.opacity = 0.05});

  final double opacity;

  @override
  Widget build(BuildContext context) {
    // RepaintBoundary: without it the grain (up to 4000 circles) repaints
    // on every frame of any animating sibling (KenBurns etc.) — a major
    // scroll-jank source on web.
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _GrainPainter(opacity: opacity),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  _GrainPainter({required this.opacity});
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: opacity);
    final count = (size.width * size.height / 900).clamp(400, 4000).toInt();
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(
        Offset(rnd.nextDouble() * size.width,
            rnd.nextDouble() * size.height),
        rnd.nextDouble() * 0.7 + 0.2,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GrainPainter oldDelegate) =>
      opacity != oldDelegate.opacity;
}

/// Warm radial spotlight — placed behind headings on dark bands.
class Spotlight extends StatelessWidget {
  const Spotlight({super.key, this.diameter = 620, this.opacity = 0.16});

  final double diameter;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              AppColors.gold500.withValues(alpha: opacity),
              Colors.transparent,
            ],
          ),
        ),
      ),
    );
  }
}

/// Ornamental divider: line — diamond — line, in gold.
class GoldFlourish extends StatelessWidget {
  const GoldFlourish({super.key, this.width = 160, this.onDark = false});

  final double width;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final color = onDark ? AppColors.gold300 : AppColors.gold500;
    return SizedBox(
      width: width,
      child: Row(
        children: [
          Expanded(
              child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [
            color.withValues(alpha: 0),
            color,
          ])))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Transform.rotate(
              angle: math.pi / 4,
              child: Container(width: 6, height: 6, color: color),
            ),
          ),
          Expanded(
              child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [
            color,
            color.withValues(alpha: 0),
          ])))),
        ],
      ),
    );
  }
}

/// Diagonal light-sweep that plays across its child on hover (buttons,
/// badges). Wrap a fixed-size child.
class Sheen extends StatefulWidget {
  const Sheen({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<Sheen> createState() => _SheenState();
}

class _SheenState extends State<Sheen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return MouseRegion(
      onEnter: (_) => _controller.forward(from: 0),
      child: Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  if (_controller.value == 0 ||
                      _controller.isCompleted) {
                    return const SizedBox.shrink();
                  }
                  return ClipRRect(
                    borderRadius:
                        BorderRadius.circular(AppRadius.sm),
                    child: Align(
                      alignment: Alignment(
                          -1.6 + 3.2 * _controller.value, 0),
                      child: Transform.rotate(
                        angle: 0.35,
                        child: Container(
                          width: 36,
                          height: 120,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [
                              Colors.white.withValues(alpha: 0),
                              Colors.white.withValues(alpha: 0.45),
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
      ),
    );
  }
}
