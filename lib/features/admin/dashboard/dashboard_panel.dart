/// Dashboard content panel — white surface, soft blue-tinted border,
/// e1 elevation, brand-blue eyebrow title, optional trailing action.
///
/// Presentation only. Same title/child contract as the legacy panel.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

class DashboardPanel extends StatelessWidget {
  const DashboardPanel({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      // cc, not AppColors (redesign B3): the palette resolves the same
      // values in light mode and the ConsoleDark set in dark, so the
      // panel follows the console brightness instead of staying a
      // white slab. AppRadius/AppSpace/AppShadows are geometry, not
      // colour, and stay token-static.
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line, width: 1),
        boxShadow: AppShadows.e1,
      ),
      padding: const EdgeInsets.all(AppSpace.md + 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: AppType.eyebrow(color: cc.gold700).copyWith(
                    fontSize: 11,
                    letterSpacing: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailing case final Widget t) t,
            ],
          ),
          const SizedBox(height: AppSpace.smd),
          Container(height: 1, color: cc.line.withValues(alpha: .6)),
          const SizedBox(height: AppSpace.smd),
          child,
        ],
      ),
    );
  }
}
