/// Dashboard progress bar — thin rounded bar with navy→blue fill.
///
/// Purely presentational; the caller computes the 0.0–1.0 ratio from the
/// same numbers it already displays (e.g. staff win ratio).
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';

class DashboardProgressBar extends StatelessWidget {
  const DashboardProgressBar({super.key, required this.value});

  /// 0.0 – 1.0, clamped.
  final double value;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    // cc (redesign B3): same values in light, ConsoleDark in dark —
    // the track and fill follow the console brightness.
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        // The whole width, always: without it the track was only as
        // wide as its own fill, so there was no track behind a part
        // fill and nothing at all at zero.
        width: double.infinity,
        height: 6,
        color: cc.ink100,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: v,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [cc.ink800, cc.ink500],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
