import 'package:flutter/material.dart';

import '../design/tokens.dart';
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

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Sheen(
          child: AnimatedContainer(
          duration: AppMotion.fast,
          curve: AppMotion.easeOut,
          padding:
              const EdgeInsets.symmetric(horizontal: 30, vertical: 18),
          decoration: BoxDecoration(
            gradient: AppColors.goldGradient,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            boxShadow: _hovered ? AppShadows.goldGlow : const [],
          ),
          transform:
              Matrix4.translationValues(0, _hovered ? -2 : 0, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 19, color: AppColors.ink950),
                const SizedBox(width: AppSpace.sm + 2),
              ],
              Text(
                widget.label,
                style: AppType.button().copyWith(
                    color: AppColors.ink950, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}
