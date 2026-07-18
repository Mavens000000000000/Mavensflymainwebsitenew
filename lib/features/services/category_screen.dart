import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/package_card.dart' show PriceText;
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/cms_providers.dart';
import '../home/marketplace_section.dart';

/// Public hub for all CMS service categories (/services).
class ServiceCategoriesScreen extends ConsumerWidget {
  const ServiceCategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = (ref.watch(categoriesProvider).value ?? const [])
        .where((c) => c.enabled)
        .toList(growable: false);
    return Column(
      children: [
        const PageHeader(
          eyebrow: 'Our services',
          title: 'Service Directory',
          subtitle:
              'Every service, every option, every rate — updated daily by '
              'our team',
        ),
        const SizedBox(height: 48),
        // The full marketplace: category tabs, detailed service cards
        // and live rate listings — the same engine as the landing page,
        // so Explore always shows the complete catalog.
        const MarketplaceSection(),
        const SizedBox(height: 48),
        ContentContainer(
          child: cats.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(AppSpace.xl),
                  child: Column(children: [
                    Text('Detailed service menus are being added.',
                        style: AppType.body()),
                    const SizedBox(height: AppSpace.md),
                    GoldButton(
                        label: 'Ask on WhatsApp',
                        icon: Icons.chat,
                        onPressed: () => openWhatsApp()),
                  ]),
                )
              : LayoutBuilder(builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900 ? 3 : 1;
                  final width = ((constraints.maxWidth -
                              (columns - 1) * AppSpace.lg) /
                          columns)
                      .clamp(0.0, double.infinity);
                  return Wrap(
                    spacing: AppSpace.lg,
                    runSpacing: AppSpace.lg,
                    children: [
                      for (final c in cats)
                        SizedBox(
                          width: width,
                          child: HoverLift(
                            goldBorderOnHover: true,
                            onTap: () =>
                                context.go('/services/${c.id}'),
                            child: Padding(
                              padding:
                                  const EdgeInsets.all(AppSpace.lg + 4),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      gradient: AppColors.inkGradient,
                                      borderRadius:
                                          BorderRadius.circular(
                                              AppRadius.md),
                                    ),
                                    child: const Icon(
                                        Icons
                                            .miscellaneous_services_outlined,
                                        color: AppColors.gold300,
                                        size: 24),
                                  ),
                                  const SizedBox(height: AppSpace.md),
                                  Text(c.title, style: AppType.h3()),
                                  const SizedBox(height: 6),
                                  Text(c.subtitle,
                                      style: AppType.bodySmall()),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                }),
        ),
        const SizedBox(height: 64),
      ],
    );
  }
}

/// One category with its services and rate options
/// (e.g. Umrah Visa → Saudi Umrah Visa → 10/15/28/90-day/1-year).
class CategoryDetailScreen extends ConsumerWidget {
  const CategoryDetailScreen({super.key, required this.categoryId});

  final String categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cat = (ref.watch(categoriesProvider).value ?? const [])
        .where((c) => c.id == categoryId)
        .firstOrNull;
    final services = (ref.watch(servicesProvider).value ?? const [])
        .where((s) => s.categoryId == categoryId && s.enabled)
        .toList(growable: false);
    final rates = ref.watch(rateOptionsProvider).value ?? const [];

    return Column(
            children: [
              PageHeader(
                eyebrow: 'Service rates',
                title: cat?.title ?? 'Service',
                subtitle: cat?.subtitle ?? '',
              ),
              const SizedBox(height: 40),
              ContentContainer(
                maxWidth: 860,
                child: Column(
                  children: [
                    for (final s in services) ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.title, style: AppType.h3()),
                              if (s.description.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(s.description,
                                    style: AppType.bodySmall()),
                              ],
                              const SizedBox(height: AppSpace.sm),
                              for (final r in rates.where((r) =>
                                  r.serviceId == s.id && r.enabled)) ...[
                                const Divider(),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: AppSpace.sm),
                                  child: Row(children: [
                                    const Icon(Icons.check_circle,
                                        size: 18,
                                        color: AppColors.gold500),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(r.label,
                                              style: AppType.body()
                                                  .copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: AppColors
                                                          .textPrimary)),
                                          if (r.detail.isNotEmpty)
                                            Text(r.detail,
                                                style: AppType.bodySmall()
                                                    .copyWith(
                                                        fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                    PriceText(
                                        amount: r.pricePkr, size: 18),
                                    const SizedBox(width: AppSpace.sm),
                                    IconButton(
                                      tooltip: 'Apply on WhatsApp',
                                      onPressed: () => openWhatsApp(
                                          message:
                                              'Assalam o Alaikum! I want to '
                                              'apply: ${s.title} — ${r.label}.'),
                                      icon: const Icon(Icons.chat,
                                          size: 18,
                                          color: AppColors.whatsapp),
                                    ),
                                  ]),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.md),
                    ],
                    const SizedBox(height: AppSpace.md),
                    GoldButton(
                      label: 'Apply Now on WhatsApp',
                      icon: Icons.chat,
                      onPressed: () => openWhatsApp(
                          message:
                              'Assalam o Alaikum! I need ${cat?.title}.'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 64),
            ],
    );
  }
}
