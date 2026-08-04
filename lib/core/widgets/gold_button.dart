import 'package:flutter/material.dart';

import '../design/tokens.dart';
import 'depth_3d.dart';
import '../design/typography.dart';
import 'premium_details.dart';

/// Signature champagne-gradient CTA with hover glow.
class GoldButton extends StatefulWidget {
  const GoldButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;

  @override
  State<GoldButton> createState() => _GoldButtonState();
}

class _GoldButtonState extends State<GoldButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    // This is the site's primary call to action — "Explore Umrah
    // Packages", "WhatsApp us", "Register your interest for Hajj". It was
    // a bare GestureDetector, which means it had none of the things a
    // button needs: no role or label for a screen reader (it announced
    // nothing at all), no keyboard focus, and no way to activate it
    // without a pointer. Anyone navigating by keyboard could tab through
    // the whole page and never reach the main action on it.
    //
    // FocusableActionDetector is the framework's answer for a custom
    // control: it supplies focus, hover and the Enter/Space activation
    // that Flutter maps to ActivateIntent, while leaving the painting to
    // us. Semantics then declares what the thing actually is.
    return Semantics(
      button: true,
      label: widget.label,
      onTap: widget.onPressed,
      // The label above already IS the button's text. Without this the
      // inner Text produces a second semantics node underneath, so the
      // tree carried "Explore Umrah Packages" twice and a screen reader
      // read it twice.
      excludeSemantics: true,
      // The primary CTA leans toward an approaching cursor. Kept to a
      // fraction of the pointer's offset so the target never slides out
      // from under the click — the pull is felt before the press, and
      // that anticipation is the whole effect.
      child: Magnetic(
        child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
        onTap: widget.onPressed,
        // Physical push feedback: the button compresses under the
        // finger/cursor, then springs back on release.
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.965 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: Sheen(
          child: AnimatedContainer(
          duration: AppMotion.fast,
          curve: AppMotion.easeOut,
          padding:
              const EdgeInsets.symmetric(horizontal: 30, vertical: 18),
          decoration: BoxDecoration(
            gradient: AppColors.goldGradient,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            // Focus ring drawn outside the box so it is unmistakable on
            // a gradient fill, where a tint change would be invisible.
            boxShadow: _focused
                ? [
                    BoxShadow(
                      color: AppColors.ink900.withValues(alpha: 0.55),
                      spreadRadius: 3,
                    ),
                  ]
                : _hovered
                    ? AppShadows.goldGlow
                    : const [],
          ),
          transform:
              Matrix4.translationValues(0, _hovered ? -2 : 0, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 19, color: Colors.white),
                const SizedBox(width: AppSpace.sm + 2),
              ],
              Text(
                widget.label,
                style: AppType.button().copyWith(
                    color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          ),
          ),
        ),
        ),
      ),
      ),
    );
  }
}
