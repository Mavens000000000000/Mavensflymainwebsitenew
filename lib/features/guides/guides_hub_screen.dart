import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/content/guides_data.dart';

class GuidesHubScreen extends StatelessWidget {
  const GuidesHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final umrahGuides =
        guides.where((g) => g.category == 'umrah').toList(growable: false);
    final travelGuides =
        guides.where((g) => g.category == 'travel').toList(growable: false);
    return Column(
      children: [
        const PageHeader(
          title: 'Travel Guides',
          subtitle: 'Umrah step-by-steps, packing lists and smart travel '
              'advice — written for Pakistani travelers',
        ),
        const SizedBox(height: 48),
        ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                  eyebrow: 'Pilgrimage', title: 'Umrah Guides'),
              const SizedBox(height: AppSpace.lg),
              _GuideGrid(items: umrahGuides),
              const SizedBox(height: AppSpace.xxl),
              const SectionHeader(
                  eyebrow: 'Know before you go', title: 'Travel Guides'),
              const SizedBox(height: AppSpace.lg),
              _GuideGrid(items: travelGuides),
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}

class _GuideGrid extends StatelessWidget {
  const _GuideGrid({required this.items});
  final List items;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 1024
          ? 3
          : constraints.maxWidth >= 680
              ? 2
              : 1;
      final width =
          ((constraints.maxWidth - (columns - 1) * AppSpace.lg) / columns)
              .clamp(0.0, double.infinity);
      return Wrap(
        spacing: AppSpace.lg,
        runSpacing: AppSpace.lg,
        children: [
          for (final g in items)
            SizedBox(
              width: width,
              child: HoverLift(
                goldBorderOnHover: true,
                onTap: () => context.go('/guides/${g.slug}'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Three guides have no photo by design; those cards
                    // lead with the icon tile as they always did.
                    if (g.imageUrl != null)
                      SizedBox(
                        height: 148,
                        width: double.infinity,
                        child: SmartImage(url: g.imageUrl!),
                      ),
                    Padding(
                  padding: const EdgeInsets.all(AppSpace.lg + 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The icon tile was standing in for a photo. Where
                      // there is now a real one it would be a second
                      // thumbnail stacked on the first, so it only shows
                      // on the cards that still have no image.
                      if (g.imageUrl == null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            gradient: AppColors.inkGradient,
                            borderRadius:
                                BorderRadius.circular(AppRadius.md),
                          ),
                          child: Icon(
                            g.category == 'umrah'
                                ? Icons.menu_book_outlined
                                : Icons.explore_outlined,
                            color: AppColors.gold300,
                            size: 24,
                          ),
                        ),
                        const SizedBox(height: AppSpace.md),
                      ],
                      Text(g.title,
                          style: AppType.h3().copyWith(fontSize: 17)),
                      const SizedBox(height: 6),
                      Text(g.tagline, style: AppType.bodySmall()),
                      const SizedBox(height: AppSpace.md),
                      Row(
                        children: [
                          Text('READ GUIDE',
                              style: AppType.eyebrow(
                                      color: AppColors.gold600)
                                  .copyWith(
                                      fontSize: 11, letterSpacing: 1.8)),
                          const SizedBox(width: 6),
                          const Icon(Icons.arrow_forward,
                              size: 14, color: AppColors.gold600),
                        ],
                      ),
                    ],
                  ),
                ),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }
}
