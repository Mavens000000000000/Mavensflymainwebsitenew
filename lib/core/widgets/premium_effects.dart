import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Cinematic effects layer: particles, liquid-gold text, 3D tilt,
/// animated borders. All GPU-cheap, all subtle.
/// ─────────────────────────────────────────────────────────────────────────

/// Slow-drifting golden light specks for dark hero sections.
class GoldParticles extends StatefulWidget {
  const GoldParticles({super.key, this.count = 36});

  final int count;

  @override
  State<GoldParticles> createState() => _GoldParticlesState();
}

class _GoldParticlesState extends State<GoldParticles>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  )..repeat();

  late final List<_Particle> _particles = List.generate(
    widget.count,
    (i) {
      final rnd = math.Random(i * 7 + 3);
      return _Particle(
        x: rnd.nextDouble(),
        y: rnd.nextDouble(),
        speed: 0.35 + rnd.nextDouble() * 0.8,
        size: 0.8 + rnd.nextDouble() * 1.9,
        phase: rnd.nextDouble() * math.pi * 2,
      );
    },
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _ParticlePainter(_particles, _controller.value),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _Particle {
  _Particle(
      {required this.x,
      required this.y,
      required this.speed,
      required this.size,
      required this.phase});
  final double x, y, speed, size, phase;
}

class _ParticlePainter extends CustomPainter {
  _ParticlePainter(this.particles, this.t);
  final List<_Particle> particles;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final y = (p.y - t * p.speed) % 1.0;
      final twinkle =
          0.25 + 0.55 * (0.5 + 0.5 * math.sin(t * math.pi * 6 + p.phase));
      final paint = Paint()
        ..color = AppColors.gold300.withValues(alpha: twinkle * 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
      canvas.drawCircle(
        Offset(p.x * size.width,
            (y < 0 ? y + 1 : y) * size.height),
        p.size,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter oldDelegate) => true;
}

/// Headline text with a slowly sweeping "liquid gold" shimmer.
class LiquidGoldText extends StatefulWidget {
  const LiquidGoldText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  State<LiquidGoldText> createState() => _LiquidGoldTextState();
}

class _LiquidGoldTextState extends State<LiquidGoldText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) {
          final dx = (_controller.value * 2 - 1) * bounds.width * 1.5;
          return LinearGradient(
            colors: const [
              AppColors.gold400,
              AppColors.gold200,
              AppColors.gold500,
              AppColors.gold400,
            ],
            stops: const [0.0, 0.45, 0.55, 1.0],
            transform: GradientTranslation(dx, 0),
          ).createShader(bounds);
        },
        child: Text(widget.text,
            style: widget.style.copyWith(color: Colors.white)),
      ),
    );
  }
}

class GradientTranslation extends GradientTransform {
  const GradientTranslation(this.dx, this.dy);
  final double dx;
  final double dy;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(dx, dy, 0);
}

/// 3D perspective tilt that follows the cursor — wrap cards for a
/// premium interactive depth effect.
class TiltHover extends StatefulWidget {
  const TiltHover({super.key, required this.child, this.maxTilt = 0.012});

  final Widget child;
  final double maxTilt;

  @override
  State<TiltHover> createState() => _TiltHoverState();
}

class _TiltHoverState extends State<TiltHover> {
  double _rx = 0;
  double _ry = 0;

  void _update(PointerEvent e, Size size) {
    final dx = (e.localPosition.dx / size.width) - 0.5;
    final dy = (e.localPosition.dy / size.height) - 0.5;
    setState(() {
      _ry = -dx * widget.maxTilt * 30;
      _rx = dy * widget.maxTilt * 30;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => MouseRegion(
        onHover: (e) => _update(
            e, Size(constraints.maxWidth, constraints.maxHeight)),
        onExit: (_) => setState(() {
          _rx = 0;
          _ry = 0;
        }),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: AppMotion.fast,
          builder: (context, _, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0016)
              ..rotateX(_rx)
              ..rotateY(_ry),
            child: child,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Slow rotating gold glow border — wrap panels that must feel alive.
class GlowBorder extends StatefulWidget {
  const GlowBorder(
      {super.key, required this.child, this.radius = AppRadius.xl});

  final Widget child;
  final double radius;

  @override
  State<GlowBorder> createState() => _GlowBorderState();
}

class _GlowBorderState extends State<GlowBorder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => CustomPaint(
        foregroundPainter: _GlowBorderPainter(
            progress: _controller.value, radius: widget.radius),
        child: child,
      ),
      child: widget.child,
    );
  }
}

class _GlowBorderPainter extends CustomPainter {
  _GlowBorderPainter({required this.progress, required this.radius});
  final double progress;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final angle = progress * math.pi * 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        transform: GradientRotation(angle),
        colors: [
          AppColors.gold500.withValues(alpha: 0.05),
          AppColors.gold300,
          AppColors.gold500.withValues(alpha: 0.05),
          AppColors.gold500.withValues(alpha: 0.05),
        ],
        stops: const [0.0, 0.15, 0.35, 1.0],
      ).createShader(rect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          rect.deflate(0.8), Radius.circular(radius)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_GlowBorderPainter oldDelegate) =>
      progress != oldDelegate.progress;
}
