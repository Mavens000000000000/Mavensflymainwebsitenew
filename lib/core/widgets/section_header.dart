import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../design/typography.dart';
import 'premium_details.dart';

/// Editorial section opener: gold eyebrow, serif headline, muted lede.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.center = false,
    this.onDark = false,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final bool center;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final align =
        center ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final textAlign = center ? TextAlign.center : TextAlign.start;
    return Column(
      crossAxisAlignment: align,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Sharp gradient bar (not a faint hairline) — the section's
            // opening frame, echoed by every band's border treatment.
            Container(
              width: 30,
              height: 3,
              decoration: BoxDecoration(
                gradient: AppColors.goldGradient,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Text(
              eyebrow.toUpperCase(),
              style: AppType.eyebrow(
                  color: onDark ? AppColors.gold300 : AppColors.gold600),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        // Editorial scale: magazine-size titles on desktop, compact on
        // phones. Small headings read "textbook"; scale sells premium.
        Text(
          title,
          textAlign: textAlign,
          style: (MediaQuery.sizeOf(context).width >= 900
                  ? AppType.h1(
                      color: onDark
                          ? AppColors.textOnDark
                          : AppColors.textPrimary)
                  : AppType.h2(
                      color: onDark
                          ? AppColors.textOnDark
                          : AppColors.textPrimary))
              .copyWith(height: 1.12),
        ),
        if (center) ...[
          const SizedBox(height: AppSpace.md),
          GoldFlourish(onDark: onDark),
        ],
        if (subtitle != null) ...[
          const SizedBox(height: AppSpace.sm + 2),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Text(
              subtitle!,
              textAlign: textAlign,
              style: AppType.body(
                  color: onDark
                      ? AppColors.textOnDarkMuted
                      : AppColors.textSecondary),
            ),
          ),
        ],
      ],
    );
  }
}
