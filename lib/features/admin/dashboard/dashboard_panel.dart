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
    this.compact = false,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  /// Secondary-zone variant (slice-09 §2.1): the main split's panels
  /// take the full 24px padding; detail panels below take 20px with a
  /// smaller title and tighter header gaps, so the page reads
  /// band → work → detail. Default false = main-split weight.
  final bool compact;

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
        // e1, the resting tier every tile and table on the console
        // uses: a hairline plus a wide, faint, navy-tinted penumbra.
        boxShadow: AppShadows.e1,
      ),
      padding: EdgeInsets.all(compact ? AppSpace.md + 4 : AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                // Sentence case at reading weight (2026-12-08): a
                // panel title is a name, not a shout. Blue capitals on
                // every panel were the loudest thing on the page.
                child: Text(
                  title,
                  style: AppType.h3(color: cc.textPrimary).copyWith(
                    fontSize: compact ? 14 : 15,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
              if (trailing case final Widget t) t,
            ],
          ),
          SizedBox(height: compact ? AppSpace.sm : AppSpace.smd),
          Container(height: 1, color: cc.line.withValues(alpha: .6)),
          SizedBox(height: compact ? AppSpace.sm : AppSpace.smd),
          child,
        ],
      ),
    );
  }
}
