import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/brand_images.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/geometric_pattern.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/content/content_models.dart';
import '../../data/content/destinations_data.dart';

class DestinationsHubScreen extends StatelessWidget {
  const DestinationsHubScreen({super.key});

  static const _regions = [
    ('holy-cities', 'The Holy Cities', 'Where every journey should begin'),
    ('middle-east', 'Middle East & Türkiye', 'Close to home, worlds apart'),
    ('asia', 'Asia & Islands', 'Beaches, cities and easy visas'),
    ('europe', 'Europe', 'The grand tour, done right'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageHeader(
          title: 'Destinations',
          subtitle: 'Guides to every place we fly — culture, highlights, '
              'best seasons and visa notes',
          imageUrl: BrandImages.bannerWing,
        ),
        const SizedBox(height: 48),
        for (final (region, title, subtitle) in _regions) ...[
          ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHeader(
                    eyebrow: subtitle, title: title),
                const SizedBox(height: AppSpace.lg),
                _DestinationGrid(items: destinationsByRegion(region)),
              ],
            ),
          ),
          const SizedBox(height: 56),
        ],
      ],
    );
  }
}

class _DestinationGrid extends StatelessWidget {
  const _DestinationGrid({required this.items});
  final List<Destination> items;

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
          for (final d in items)
            SizedBox(
              width: width,
              child: DestinationCard(destination: d),
            ),
        ],
      );
    });
  }
}

class DestinationCard extends StatelessWidget {
  const DestinationCard({super.key, required this.destination});
  final Destination destination;

  @override
  Widget build(BuildContext context) {
    return HoverLift(
      goldBorderOnHover: true,
      onTap: () => context.go('/destinations/${destination.slug}'),
      child: SizedBox(
        height: 210,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (destination.imageUrl != null)
              SmartImage(url: destination.imageUrl!)
            else
              const DecoratedBox(
                decoration: BoxDecoration(gradient: AppColors.inkGradient),
                child: GeometricPattern(opacity: 0.07, cell: 64),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.ink950.withValues(alpha: 0.15),
                    AppColors.ink950.withValues(alpha: 0.78),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(destination.country.toUpperCase(),
                      style: AppType.eyebrow(color: AppColors.gold300)
                          .copyWith(fontSize: 10, letterSpacing: 2)),
                  const SizedBox(height: 4),
                  Text(destination.name,
                      style: AppType.h3(color: Colors.white)
                          .copyWith(fontSize: 20)),
                  const SizedBox(height: 4),
                  Text(destination.tagline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(
                          color: AppColors.textOnDarkMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
