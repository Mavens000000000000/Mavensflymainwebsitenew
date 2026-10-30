/// Dashboard content panel — white surface, soft blue-tinted border,
/// e1 elevation, brand-blue eyebrow title, optional trailing action.
///
/// Presentation only. Same title/child contract as the legacy panel.
library;

import 'package:flutter/material.dart';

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
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line, width: 1),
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
                  style: AppType.eyebrow(color: AppColors.gold700).copyWith(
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
          Container(height: 1, color: AppColors.line.withValues(alpha: .6)),
          const SizedBox(height: AppSpace.smd),
          child,
        ],
      ),
    );
  }
}
