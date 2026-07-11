import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/content/visa_countries_data.dart';

class VisaAssistanceScreen extends StatelessWidget {
  const VisaAssistanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final popular = visaCountries.where((v) => v.popular).toList();
    final others = visaCountries.where((v) => !v.popular).toList();
    return Column(
      children: [
        const PageHeader(
          title: 'Visa Assistance',
          subtitle:
              'Embassy-grade file preparation for every major destination — '
              'tap a country for requirements and timelines',
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Most requested', style: AppType.h2()),
              const SizedBox(height: AppSpace.lg),
              _VisaGrid(items: popular),
              const SizedBox(height: AppSpace.xl),
              Text('All destinations', style: AppType.h2()),
              const SizedBox(height: AppSpace.lg),
              _VisaGrid(items: others),
              const SizedBox(height: AppSpace.xl),
              Center(
                child: FilledButton.icon(
                  onPressed: () => openWhatsApp(
                      message:
                          'Assalam o Alaikum! I need visa assistance. My '
                          'destination: '),
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.whatsapp),
                  icon: const Icon(Icons.chat),
                  label: const Text('Ask About Your Destination'),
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

class _VisaGrid extends StatelessWidget {
  const _VisaGrid({required this.items});
  final List items;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 1024
          ? 4
          : constraints.maxWidth >= 680
              ? 2
              : 1;
      final width =
          ((constraints.maxWidth - (columns - 1) * AppSpace.md) / columns)
              .clamp(0.0, double.infinity);
      return Wrap(
        spacing: AppSpace.md,
        runSpacing: AppSpace.md,
        children: [
          for (final v in items)
            SizedBox(
              width: width,
              child: HoverLift(
                goldBorderOnHover: true,
                onTap: () => context.go('/visas/${v.slug}'),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.approval_outlined,
                              color: AppColors.ink800, size: 24),
                          const Spacer(),
                          if (v.popular)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.gold100,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                              child: Text('POPULAR',
                                  style: AppType.eyebrow(
                                          color: AppColors.gold700)
                                      .copyWith(
                                          fontSize: 9,
                                          letterSpacing: 1.4)),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.md),
                      Text(v.country,
                          style: AppType.h3().copyWith(fontSize: 16)),
                      const SizedBox(height: 4),
                      Text(v.visaType,
                          style: AppType.bodySmall(
                              color: AppColors.textTertiary)),
                      const SizedBox(height: AppSpace.sm),
                      Row(
                        children: [
                          const Icon(Icons.schedule,
                              size: 14, color: AppColors.gold600),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(v.processingTime,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.bodySmall()
                                    .copyWith(fontSize: 12)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}
