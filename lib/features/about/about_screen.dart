import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/brand_images.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/geometric_pattern.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/premium_details.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/reveal.dart';
import '../../core/widgets/section_header.dart';
import '../../core/i18n/app_lang.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  // Isolated: in Urdu these rendered as "+10", "+10K" and "+25" — the
  // trailing plus jumping to the front, which reads as a different claim
  // on the page whose whole job is establishing how long this company has
  // been doing this. "24/7" survives on its own because the slash sits
  // between two digits rather than at an edge.
  static final _stats = <(String, String)>[
    (ltr('10+'), 'Years of Expertise'),
    (ltr('10K+'), 'Happy Travelers'),
    (ltr('25+'), 'Global Destinations'),
    (ltr('24/7'), 'Personal Support'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageHeader(
          title: 'About MavensFly',
          subtitle: AppConstants.tagline,
          imageUrl: BrandImages.bannerSheikhZayed,
        ),
        const SizedBox(height: 48),
        // The whole of this page's copy is English and has no Urdu
        // translation, so in Urdu it was being laid out right-to-left and
        // its sentences ended on the wrong side: "…spiritual and
        // unforgettable." rendered as ".unforgettable", "…safe return
        // home." as ".home". English prose belongs in an English
        // paragraph whatever the surrounding locale.
        //
        // Scoped to the page body on purpose — the header, footer and
        // navigation around it are translated and must stay RTL.
        Directionality(
          textDirection: TextDirection.ltr,
          child: ContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Reveal(
                  child: SectionHeader(
                    eyebrow: 'Trusted since 2014',
                    title: 'Your Trusted Travel Partner',
                    subtitle:
                        'At MavensFly Travel & Tours, we believe every '
                        'journey should be smooth, spiritual and '
                        'unforgettable.',
                  ),
                ),
                const SizedBox(height: AppSpace.md + 4),
                const Reveal(
                  delay: Duration(milliseconds: 100),
                  child: Text(
                    'We specialize in Umrah & Hajj packages, international '
                    'tours — Dubai, Türkiye, Azerbaijan, Malaysia and beyond '
                    '— visa services and flight bookings, all tailored to '
                    'your comfort and needs.\n\n'
                    'With a focus on transparency, care and personalized '
                    'service, we handle every detail so you can travel with '
                    'peace of mind. Whether it\'s a once-in-a-lifetime '
                    'spiritual trip or a dream family vacation, MavensFly '
                    'guides you every step of the way — from your first '
                    'inquiry to your safe return home.',
                    style: TextStyle(height: 1.7, fontSize: 15),
                  ),
                ),
                const SizedBox(height: AppSpace.xl),
                // Stats strip.
                Reveal(
                  delay: const Duration(milliseconds: 160),
                  scaleFrom: 0.97,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpace.lg,
                      horizontal: AppSpace.md,
                    ),
                    decoration: BoxDecoration(
                      gradient: AppColors.inkGradient,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 640 ? 4 : 2;
                        final width =
                            ((constraints.maxWidth -
                                        (columns - 1) * AppSpace.md) /
                                    columns)
                                .clamp(0.0, double.infinity);
                        return Wrap(
                          spacing: AppSpace.md,
                          runSpacing: AppSpace.lg,
                          children: [
                            for (final (value, label) in _stats)
                              SizedBox(
                                width: width,
                                child: Column(
                                  children: [
                                    Text(
                                      value,
                                      style: AppType.price(
                                        color: AppColors.gold300,
                                      ).copyWith(fontSize: 30),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      label.toUpperCase(),
                                      textAlign: TextAlign.center,
                                      style:
                                          AppType.eyebrow(
                                            color: AppColors.textOnDarkMuted,
                                          ).copyWith(
                                            fontSize: 10,
                                            letterSpacing: 1.8,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.xxl),
                // Mission & vision.
                Reveal(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 760;
                      Widget card(IconData icon, String title, String body) =>
                          Container(
                            padding: const EdgeInsets.all(AppSpace.lg + 4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                              border: Border.all(
                                color: AppColors.ink200,
                                width: 1.2,
                              ),
                              boxShadow: AppShadows.rest,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    gradient: AppColors.inkGradient,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.sm,
                                    ),
                                  ),
                                  child: Icon(
                                    icon,
                                    size: 22,
                                    color: AppColors.gold300,
                                  ),
                                ),
                                const SizedBox(height: AppSpace.md),
                                Text(title, style: AppType.h3()),
                                const SizedBox(height: AppSpace.sm),
                                Text(
                                  body,
                                  style: AppType.body(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          );
                      final mission = card(
                        Icons.flag_outlined,
                        'Our Mission',
                        'To make your travel easy, affordable and '
                            'stress-free — whether it\'s Umrah, Hajj or an '
                            'international trip. We focus on trust, comfort '
                            'and personalized service to make every journey '
                            'unforgettable.',
                      );
                      final vision = card(
                        Icons.visibility_outlined,
                        'Our Vision',
                        'To be the region\'s most trusted travel partner: '
                            'seamless visa assistance, curated spiritual '
                            'packages and luxury tours — crafted with care, '
                            'delivered with excellence, for every traveler.',
                      );
                      if (!wide) {
                        return Column(
                          children: [
                            mission,
                            const SizedBox(height: AppSpace.md),
                            vision,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: mission),
                          const SizedBox(width: AppSpace.lg),
                          Expanded(child: vision),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: AppSpace.xxl),
                // CEO message.
                Reveal(
                  scaleFrom: 0.98,
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: AppColors.inkGradient,
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      border: Border.all(
                        color: AppColors.gold400.withValues(alpha: 0.35),
                      ),
                      boxShadow: AppShadows.rest,
                    ),
                    child: Stack(
                      children: [
                        const Positioned.fill(
                          child: ClipRRect(
                            borderRadius: BorderRadius.all(
                              Radius.circular(AppRadius.xl),
                            ),
                            child: GeometricPattern(opacity: 0.05, cell: 90),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(AppSpace.xl),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.format_quote_rounded,
                                size: 40,
                                color: AppColors.gold400,
                              ),
                              const SizedBox(height: AppSpace.sm),
                              Text(
                                'At MavensFly, our mission is to make every '
                                'journey — whether for spiritual devotion, '
                                'leisure or business — seamless and '
                                'memorable. We are committed to '
                                'transparency, care and complete support '
                                'across visas, flights, tours and Umrah '
                                'services. Thank you for trusting us with '
                                'your travel dreams.',
                                style: AppType.body(color: Colors.white)
                                    .copyWith(
                                      fontSize: 17,
                                      height: 1.7,
                                      fontStyle: FontStyle.italic,
                                    ),
                              ),
                              const SizedBox(height: AppSpace.lg),
                              const GoldFlourish(width: 140, onDark: true),
                              const SizedBox(height: AppSpace.md),
                              Text(
                                'Mukhtar Ali',
                                style: AppType.h3(color: Colors.white),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Founder & CEO — MavensFly Travel & Tours',
                                style: AppType.bodySmall(
                                  color: AppColors.textOnDarkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.xxl),
                // How we work.
                const Reveal(
                  child: SectionHeader(
                    eyebrow: 'How we work',
                    title: 'Personal Planning, Professional Delivery',
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                const Reveal(
                  delay: Duration(milliseconds: 100),
                  child: Text(
                    'Once we receive your query, our team collects every '
                    'detail — destination, travel dates, budget and '
                    'preferences — and designs a customized plan with '
                    'flights, hotels, visa support and transfers for your '
                    'confirmation.\n\n'
                    'After approval, we handle the complete booking process '
                    'with professionalism, transparency and dedicated '
                    'support. Corporate clients can choose advance payment '
                    'or an approved 15-day credit facility with dedicated '
                    'account management.',
                    style: TextStyle(height: 1.7, fontSize: 15),
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
                Reveal(
                  delay: const Duration(milliseconds: 160),
                  child: Wrap(
                    spacing: AppSpace.md,
                    runSpacing: AppSpace.md,
                    children: [
                      GoldButton(
                        label: 'Plan Your Journey',
                        icon: Icons.route_outlined,
                        onPressed: () => context.go('/plan'),
                      ),
                      OutlinedButton.icon(
                        onPressed: openPhone,
                        icon: const Icon(Icons.call, size: 18),
                        label: const Text('Call an Expert'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.xxl),
                // B2B invitation (kept from the original page).
                Reveal(
                  scaleFrom: 0.98,
                  child: Card(
                    color: BrandColors.navy,
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Are you a travel agent?',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Join the MavensFly B2B Partner Program for '
                            'wholesale rates and dedicated agent support.',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () =>
                                openExternal(AppConstants.b2bPortalUrl),
                            style: FilledButton.styleFrom(
                              backgroundColor: BrandColors.gold,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Visit Partner Portal'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}
