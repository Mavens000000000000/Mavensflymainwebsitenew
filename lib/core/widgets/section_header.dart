import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../design/typography.dart';
import 'premium_details.dart';

/// Editorial section opener: headline and muted lede, nothing above them.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.center = false,
    this.onDark = false,
    this.headingLevel = 2,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final bool center;
  final bool onDark;

  /// Where this title sits in the document outline. Sections default to
  /// 2; PageHeader passes 1 because its title is the page's own name.
  ///
  /// Flutter web only emits <h1>…<h6> when a Semantics node asks for it,
  /// so without this the running app had no headings at all and a screen
  /// reader user had nothing to jump between — the crawlable <h1> that
  /// tool/seo/prerender.mjs writes is replaced the moment Flutter
  /// hydrates, so it never helped them.
  final int headingLevel;

  @override
  Widget build(BuildContext context) {
    final align =
        center ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final textAlign = center ? TextAlign.center : TextAlign.start;
    return Column(
      crossAxisAlignment: align,
      children: [
        // The eyebrow is gone, and so is the rule that briefly replaced
        // it.
        //
        // Twenty-three sections opened with the identical kicker-above-
        // heading lockup — "DEPARTURES", "BEFORE YOU GO", "ESTIMATE" —
        // the device most responsible for the page reading as a template
        // rather than as a brand, and saying nothing the heading beneath
        // it did not already say.
        //
        // Swapping the kicker for a gold dash was the same mistake in
        // quieter clothes: still a small mark, still a gap, still a
        // two-element lockup before the section could begin. The heading
        // carries the section on its own now, set tighter and heavier to
        // do it. The `eyebrow` parameter stays so callers need not all
        // change at once, and so the string is there if a section ever
        // genuinely needs a second line of orientation.
        // Editorial scale: magazine-size titles on desktop, compact on
        // phones. Small headings read "textbook"; scale sells premium.
        Semantics(
          headingLevel: headingLevel,
          child: Text(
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
              // Tighter leading now that the headline is the whole
              // opening rather than the second element in a lockup.
              // Tracking is left to h1/h2 — those tokens carry Montserrat's
              // own optical correction per size, and overriding both tiers
              // with one number gave the 32px mobile heading the same
              // -0.8 as the 42px desktop one, which is too tight at the
              // small end and not tight enough at the large.
              .copyWith(height: 1.06),
          ),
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
