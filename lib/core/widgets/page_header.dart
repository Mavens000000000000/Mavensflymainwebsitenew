import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../design/typography.dart';
import 'cinematic_grade.dart';
import 'geometric_pattern.dart';
import 'responsive.dart';
import 'section_header.dart';
import 'smart_image.dart';

/// Premium inner-page banner: photography (or ink gradient) under a scrim,
/// star lattice, gold eyebrow, serif headline.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.eyebrow = 'MavensFly',
    this.imageUrl,
  });

  final String title;
  final String subtitle;
  final String eyebrow;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final mobile = context.isMobile;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: AppColors.inkGradient),
      child: Stack(
        children: [
          if (imageUrl != null)
            Positioned.fill(child: SmartImage(url: imageUrl!)),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    AppColors.ink950.withValues(alpha: 0.90),
                    AppColors.ink900.withValues(alpha: 0.65),
                    AppColors.ink900.withValues(alpha: 0.35),
                  ],
                ),
              ),
            ),
          ),
          const Positioned.fill(child: GeometricPattern(opacity: 0.04)),
          // Replaces a GrainOverlay that has rendered nothing since July.
          // This is the highest-leverage place the grade goes: PageHeader
          // opens 32 of the site's pages, so without it the homepage was
          // graded and everything else stayed a flat fill.
          //
          // Reduced intensity because a photograph usually sits beneath —
          // the image is already doing the tonal work, and a full-strength
          // grade over it would flatten the picture rather than grade it.
          const Positioned.fill(
            child: CinematicGrade(
                light: GradeLight.upperLeft, intensity: 0.5, grain: 0.05),
          ),
          Padding(
            padding: EdgeInsets.only(
                top: (mobile ? 56 : 84) + 64, bottom: mobile ? 56 : 84),
            child: ContentContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(
                    eyebrow: eyebrow,
                    title: title,
                    onDark: true,
                    // This is the page's own name, so it is the h1 and
                    // every SectionHeader below it stays at 2.
                    headingLevel: 1,
                  ),
                  const SizedBox(height: AppSpace.sm),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Text(
                      subtitle,
                      style:
                          AppType.body(color: AppColors.textOnDarkMuted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
