import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/package_card.dart' show PriceText;
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/cms_providers.dart';
import '../../data/content/content_models.dart';

class VisaAssistanceScreen extends ConsumerWidget {
  const VisaAssistanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Live admin/Visa-department data; built-in list as fallback.
    final all = (ref.watch(visaProductsProvider).value ?? const [])
        .where((v) => v.enabled)
        .toList(growable: false);
    final popular = all.where((v) => v.popular).toList();
    final others = all.where((v) => !v.popular).toList();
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
  final List<VisaCountry> items;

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
              child: _VisaCard(visa: v),
            ),
        ],
      );
    });
  }
}

class _VisaCard extends StatelessWidget {
  const _VisaCard({required this.visa});
  final VisaCountry visa;

  @override
  Widget build(BuildContext context) {
    final v = visa;
    return HoverLift(
      goldBorderOnHover: true,
      onTap: () => context.go('/visas/${v.slug}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cover photo with country name over a legibility scrim.
          if (v.imageUrl != null && v.imageUrl!.isNotEmpty)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadius.lg)),
              child: SizedBox(
                height: 110,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SmartImage(url: v.imageUrl!),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            AppColors.ink950.withValues(alpha: .55),
                          ],
                        ),
                      ),
                    ),
                    if (v.popular)
                      Positioned(
                        top: AppSpace.sm,
                        right: AppSpace.sm,
                        child: Container(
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
                                      fontSize: 9, letterSpacing: 1.4)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.md + 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(v.country,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.h3().copyWith(fontSize: 16)),
                const SizedBox(height: 4),
                Text(v.visaType,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
                const SizedBox(height: AppSpace.sm + 2),
                // Admin-controlled rate, multi-currency aware.
                if (v.fromPricePkr != null)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('From ',
                          style: AppType.bodySmall(
                                  color: AppColors.textTertiary)
                              .copyWith(fontSize: 11.5)),
                      PriceText(amount: v.fromPricePkr!, size: 18),
                    ],
                  )
                else
                  Text('Rate quoted on inquiry',
                      style: AppType.bodySmall(
                              color: AppColors.textTertiary)
                          .copyWith(fontSize: 12)),
                const SizedBox(height: AppSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () =>
                            context.go('/apply-visa/${v.slug}'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.ink800,
                          padding: const EdgeInsets.symmetric(
                              vertical: 11),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('Apply Now',
                            style: TextStyle(fontSize: 13)),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Tooltip(
                      message: 'Ask on WhatsApp',
                      child: InkWell(
                        onTap: () => openWhatsApp(
                            message:
                                'Assalam o Alaikum! I want to apply for '
                                'the ${v.country} visa (${v.visaType}). '
                                'Please guide me.'),
                        borderRadius:
                            BorderRadius.circular(AppRadius.sm),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.whatsapp
                                .withValues(alpha: .1),
                            borderRadius:
                                BorderRadius.circular(AppRadius.sm),
                            border: Border.all(
                                color: AppColors.whatsapp
                                    .withValues(alpha: .35)),
                          ),
                          child: const Icon(Icons.chat,
                              size: 18, color: AppColors.whatsapp),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
