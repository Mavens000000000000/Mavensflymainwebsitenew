import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Wraps a card-like child with a hover micro-interaction:
/// gentle lift, deeper layered shadow, optional gold border reveal.
class HoverLift extends StatefulWidget {
  const HoverLift({
    super.key,
    required this.child,
    this.borderRadius = AppRadius.lg,
    this.goldBorderOnHover = false,
    this.onTap,
  });

  final Widget child;
  final double borderRadius;
  final bool goldBorderOnHover;
  final VoidCallback? onTap;

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.borderRadius);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor:
          widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppMotion.base,
          curve: AppMotion.easeOut,
          // iOS-style hover physics: lift + a whisper of scale. The
          // transform originates at center via the alignment below.
          transformAlignment: Alignment.center,
          transform: _hovered
              ? (Matrix4.identity()
                ..translateByDouble(0, -5, 0, 1)
                ..scaleByDouble(1.015, 1.015, 1, 1))
              : Matrix4.identity(),
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: _hovered ? AppShadows.hover : AppShadows.rest,
            border: Border.all(
              color: widget.goldBorderOnHover && _hovered
                  ? AppColors.gold400
                  : AppColors.line,
            ),
            color: Colors.white,
          ),
          child: ClipRRect(borderRadius: radius, child: widget.child),
        ),
      ),
    );
  }
}
