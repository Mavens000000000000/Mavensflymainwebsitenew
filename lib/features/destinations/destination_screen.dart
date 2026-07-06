import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/content/destinations_data.dart';

class DestinationScreen extends StatelessWidget {
  const DestinationScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context) {
    final d = destinationBySlug(slug);
    if (d == null) {
      return const Padding(
        padding: EdgeInsets.all(64),
        child: Center(child: Text('Destination not found.')),
      );
    }
    final mobile = context.isMobile;
    return Column(
      children: [
        PageHeader(
          eyebrow: d.country,
          title: d.name,
          subtitle: d.tagline,
          imageUrl: d.imageUrl,
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: Flex(
            direction: mobile ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: mobile ? 0 : 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Overview', style: AppType.h2()),
                    const SizedBox(height: AppSpace.md),
                    Text(d.overview, style: AppType.body()),
                    const SizedBox(height: AppSpace.xl),
                    Text('Highlights', style: AppType.h2()),
                    const SizedBox(height: AppSpace.md),
                    for (final h in d.highlights)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.star_outline,
                                color: AppColors.gold500, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text(h, style: AppType.body())),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                  width: mobile ? 0 : AppSpace.xl,
                  height: mobile ? AppSpace.xl : 0),
              Expanded(
                flex: mobile ? 0 : 1,
                child: Column(
                  children: [
                    _InfoCard(
                      icon: Icons.wb_sunny_outlined,
                      title: 'Best time to visit',
                      body: d.bestTime,
                    ),
                    if (d.visaNote != null) ...[
                      const SizedBox(height: AppSpace.md),
                      _InfoCard(
                        icon: Icons.approval_outlined,
                        title: 'Visa',
                        body: d.visaNote!,
                      ),
                    ],
                    const SizedBox(height: AppSpace.lg),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpace.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Plan a trip to ${d.name}',
                                textAlign: TextAlign.center,
                                style: AppType.h3()),
                            const SizedBox(height: AppSpace.sm),
                            Text(
                              'Custom itineraries, hotels and visas — one '
                              'message away.',
                              textAlign: TextAlign.center,
                              style: AppType.bodySmall(),
                            ),
                            const SizedBox(height: AppSpace.md),
                            GoldButton(
                              label: 'Get a Quote',
                              icon: Icons.chat,
                              onPressed: () => openWhatsApp(
                                  message:
                                      'Assalam o Alaikum! I want to plan a '
                                      'trip to ${d.name}. Please share '
                                      'options.'),
                            ),
                            const SizedBox(height: AppSpace.sm),
                            OutlinedButton(
                              onPressed: () => context.go('/tours'),
                              child: const Text('See Group Tours'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard(
      {required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.gold600, size: 22),
                const SizedBox(width: 10),
                Text(title, style: AppType.h3().copyWith(fontSize: 16)),
              ],
            ),
            const SizedBox(height: AppSpace.sm + 2),
            Text(body, style: AppType.bodySmall()),
          ],
        ),
      ),
    );
  }
}
