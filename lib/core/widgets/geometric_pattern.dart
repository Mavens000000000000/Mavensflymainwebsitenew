import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Subtle eight-point-star lattice — a quiet nod to Islamic geometry,
/// drawn as thin strokes for use over dark gradients.
class GeometricPattern extends StatelessWidget {
  const GeometricPattern({
    super.key,
    this.opacity = 0.05,
    this.cell = 96,
    this.color = Colors.white,
  });

  final double opacity;
  final double cell;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      // RepaintBoundary, because this is expensive to paint and used 16
      // times across the site at full-bleed size: each pass walks a grid
      // of cells and strokes a 16-point star in every one — hundreds of
      // path operations per frame.
      //
      // Without its own layer it shares one with its siblings, so it
      // repainted whenever anything next to it moved: a section entering
      // on a Reveal transform, the marquee scrolling, the reading
      // progress bar advancing on every scroll pixel. Isolated, the
      // lattice is rasterised once and then only composited.
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _StarLatticePainter(
            color: color.withValues(alpha: opacity),
            cell: cell,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _StarLatticePainter extends CustomPainter {
  _StarLatticePainter({required this.color, required this.cell});

  final Color color;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (double y = 0; y < size.height + cell; y += cell) {
      for (double x = 0; x < size.width + cell; x += cell) {
        _drawStar(canvas, Offset(x, y), cell * 0.38, paint);
      }
    }
  }

  void _drawStar(Canvas canvas, Offset center, double r, Paint paint) {
    final path = Path();
    const points = 8;
    for (var i = 0; i <= points * 2; i++) {
      final angle = i * math.pi / points - math.pi / 2;
      final radius = i.isEven ? r : r * 0.45;
      final p = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_StarLatticePainter oldDelegate) =>
      color != oldDelegate.color || cell != oldDelegate.cell;
}
