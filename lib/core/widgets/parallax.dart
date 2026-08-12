import 'package:flutter/material.dart';

import '../design/tokens.dart';
import 'responsive.dart';

/// Scroll parallax for full-bleed section photography: the image drifts
/// slightly slower than the page, giving the depth of premium consumer
/// sites. GPU-cheap by design — the child is over-scaled once and only
/// TRANSLATED per frame (transform-only, no re-rasterizing, honoring
/// this app's hard rule against filters and repaint-heavy effects).
/// On phones the effect runs at reduced strength (owner directive:
/// motion on BOTH desktop and mobile) — transform-only stays smooth
/// on touch scroll.
class Parallax extends StatefulWidget {
  const Parallax({
    super.key,
    required this.child,
    this.factor = 0.14,
    this.maxShift = 46,
  });

  final Widget child;

  /// How much slower the image moves than the page (0–1).
  final double factor;

  /// Clamp so extreme scroll positions never expose edges.
  final double maxShift;

  @override
  State<Parallax> createState() => _ParallaxState();
}

class _ParallaxState extends State<Parallax> {
  /// This was the only motion primitive reading neither `AppMotion.ambient`
  /// nor `AppMotion.reduced` — its scroll listener did a localToGlobal
  /// ancestor walk + setState effectively every scroll frame, repainting a
  /// full-bleed photo at 1.16x overscale. Compile-time const, so the whole
  /// listener path tree-shakes while the kill-switch is off.
  static const _inert = !AppMotion.ambient;

  ScrollPosition? _position;
  double _shift = 0;

  @override
  void initState() {
    super.initState();
    if (_inert) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _attach());
  }

  void _attach() {
    if (!mounted) return;
    _position = Scrollable.maybeOf(context)?.position;
    _position?.addListener(_update);
    _update();
  }

  void _update() {
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    if (!(_position?.hasViewportDimension ?? false)) return;
    final mobile = context.isMobile;
    final factor = mobile ? widget.factor * 0.55 : widget.factor;
    final maxShift = mobile ? widget.maxShift * 0.55 : widget.maxShift;
    final viewport = _position!.viewportDimension;
    final center = box.localToGlobal(Offset.zero).dy + box.size.height / 2;
    final shift =
        ((viewport / 2 - center) * factor).clamp(-maxShift, maxShift);
    if ((shift - _shift).abs() > 0.5) setState(() => _shift = shift);
  }

  @override
  void dispose() {
    _position?.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_inert || AppMotion.reduced(context)) return widget.child;
    return ClipRect(
      child: Transform.translate(
        offset: Offset(0, _shift),
        // Over-scale once so the drifting image never shows gaps. The
        // boundary keeps the per-frame translation from re-recording the
        // photo's paint if parallax is ever switched back on.
        child: Transform.scale(
          scale: 1.16,
          child: RepaintBoundary(child: widget.child),
        ),
      ),
    );
  }
}
