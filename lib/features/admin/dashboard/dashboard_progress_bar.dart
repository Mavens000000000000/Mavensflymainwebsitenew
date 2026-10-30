/// Dashboard progress bar — thin rounded bar with navy→blue fill.
///
/// Purely presentational; the caller computes the 0.0–1.0 ratio from the
/// same numbers it already displays (e.g. staff win ratio).
library;

import 'package:flutter/material.dart';

import '../../../core/design/tokens.dart';

class DashboardProgressBar extends StatelessWidget {
  const DashboardProgressBar({super.key, required this.value});

  /// 0.0 – 1.0, clamped.
  final double value;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        height: 6,
        color: AppColors.ink100,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: v,
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.ink800, AppColors.ink500],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
