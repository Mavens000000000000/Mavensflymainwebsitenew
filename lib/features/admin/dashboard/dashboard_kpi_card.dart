/// Dashboard KPI card — premium SaaS stat card.
///
/// Presentation only: renders the label/value/color/icon it is given.
/// Thin navy-to-accent top bar, uppercase eyebrow label, large tabular
/// number, tinted icon chip. No data fetching, no new colors.
library;

import 'package:flutter/material.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

class DashboardKpiCard extends StatelessWidget {
  const DashboardKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      // E1: the card sits ON the page — border + faint brand-tinted
      // shadow separate it from the wash.
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadows.e1,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 4,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.ink800, color],
                ),
              ),
            ),
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.md + 4, AppSpace.md, AppSpace.md + 4, AppSpace.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.eyebrow(
                                  color: AppColors.ink300
                                      .withValues(alpha: .9))
                              .copyWith(fontSize: 10, letterSpacing: 1.2),
                        ),
                        const SizedBox(height: AppSpace.xs2),
                        Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.price().copyWith(fontSize: 32),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          color.withValues(alpha: .16),
                          color.withValues(alpha: .07),
                        ],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: color.withValues(alpha: .30), width: 1),
                    ),
                    child: Icon(icon, size: 20, color: color),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
