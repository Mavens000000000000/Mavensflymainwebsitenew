import 'package:flutter/material.dart';

import '../design/tokens.dart';
import 'depth_3d.dart';

/// Wraps a card-like child with a hover micro-interaction:
/// gentle lift, deeper layered shadow, optional gold border reveal.
class HoverLift extends StatefulWidget {
  const HoverLift({
    super.key,
    required this.child,
    this.borderRadius = AppRadius.lg,
    this.goldBorderOnHover = false,
    this.onTap,
    this.tilt = true,
  });

  final Widget child;
  final double borderRadius;
  final bool goldBorderOnHover;
  final VoidCallback? onTap;

  /// Whether the card also leans toward the cursor in perspective. On by
  /// default for tappable cards — package tiles, destinations, services —
  /// because that is where the depth reads. Pass false for anything in a
  /// dense row, where several cards tilting at once is noise.
  ///
  /// Ignored entirely on touch and under reduced motion; see Tilt3D.
  final bool tilt;

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    // When this wrapper is given an onTap it becomes the card's click
    // target — package cards, destination tiles, service cards. As a
    // bare GestureDetector none of those were reachable by keyboard or
    // announced as actionable, so a keyboard user could read a package
    // card and have no way to open it.
    //
    // No label is set: the card's own contents (title, price, duration)
    // already describe it far better than anything this generic wrapper
    // could invent, and they carry through as the node's label.
    //
    // Decorative uses pass no onTap and stay exactly as they were —
    // wrapping those in a button role would add noise for no gain.
    if (widget.onTap == null) return _surface();
    return Semantics(
      button: true,
      child: _tilted(
        FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap!();
              return null;
            },
          ),
        },
          child: GestureDetector(
            onTap: widget.onTap,
            child: _surface(),
          ),
        ),
      ),
    );
  }

  /// The tilt sits OUTSIDE the focus/gesture layer so the perspective
  /// applies to the whole card including its border and shadow, and
  /// inside Semantics so it never introduces a second node.
  Widget _tilted(Widget child) => widget.tilt
      ? Tilt3D(borderRadius: widget.borderRadius, child: child)
      : child;

  Widget _surface() {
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
              // Focus gets the same emphasis as hover, so a keyboard
              // user can see which card they are on.
              color: (widget.goldBorderOnHover && _hovered) || _focused
                  ? AppColors.gold400
                  : AppColors.line,
              width: _focused ? 2 : 1,
            ),
            color: Colors.white,
          ),
          child: ClipRRect(borderRadius: radius, child: widget.child),
        ),
      ),
    );
  }
}
