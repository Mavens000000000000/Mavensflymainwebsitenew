import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/brand_images.dart';
import '../../core/design/tokens.dart';
import '../../core/i18n/app_lang.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/geometric_pattern.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/package_card.dart';
import '../../core/widgets/premium_details.dart';
import '../../core/widgets/premium_effects.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/reveal.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/cms_providers.dart';
import '../../data/repositories.dart';
import '../../data/sample_data.dart';
import 'hero_search.dart';
import 'home_sections.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final featured = ref.watch(featuredPackagesProvider);
    final lang = ref.watch(langProvider);
    final gap = context.isMobile ? AppSpace.sectionMobile : AppSpace.section;
    return Column(
      children: [
        const OffersStrip(),
        const _Hero(),
        const DestinationMarquee(),
        const StatsBand(),
        SizedBox(height: gap),
        ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Reveal(
                child: SectionHeader(
                  eyebrow: L.t(lang, 'home.featured.eyebrow'),
                  title: L.t(lang, 'home.featured.title'),
                  subtitle: L.t(lang, 'home.featured.subtitle'),
                ),
              ),
              const SizedBox(height: AppSpace.xl),
              Reveal(
                delay: const Duration(milliseconds: 120),
                child: featured.when(
                  data: (items) => PackageCarousel(children: [
                    for (final p in items) PackageCard(package: p),
                  ]),
                  loading: () => const PackageGridSkeleton(),
                  error: (_, _) => PackageCarousel(children: [
                    for (final p in SampleData.featured)
                      PackageCard(package: p),
                  ]),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: gap),
        const Reveal(child: RatesSection()),
        SizedBox(height: gap),
        const Reveal(child: _ServicesSection()),
        SizedBox(height: gap),
        const Reveal(child: ProcessTimeline()),
        SizedBox(height: gap),
        const _WhyUsBand(),
        SizedBox(height: gap),
        const Reveal(child: PartnersStrip()),
        SizedBox(height: gap),
        const Reveal(child: _Testimonials()),
        SizedBox(height: gap),
        const Reveal(child: FaqPreview()),
        SizedBox(height: gap),
        const ContentContainer(child: Reveal(child: _CtaPanel())),
        SizedBox(height: gap),
      ],
    );
  }
}

class _Hero extends ConsumerStatefulWidget {
  const _Hero();

  @override
  ConsumerState<_Hero> createState() => _HeroState();
}

class _HeroState extends ConsumerState<_Hero> {
  Offset _parallax = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final mobile = context.isMobile;
    return MouseRegion(
      onHover: (e) {
        final size = MediaQuery.sizeOf(context);
        setState(() => _parallax = Offset(
              (e.position.dx / size.width) - 0.5,
              (e.position.dy / size.height) - 0.5,
            ));
      },
      child: Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: AppColors.inkGradient),
      child: Stack(
        children: [
          // Photography backdrop: cinematic zoom + cursor parallax.
          Positioned.fill(
            child: ClipRect(
              child: Transform.translate(
                offset: Offset(_parallax.dx * -16, _parallax.dy * -10),
                child: Transform.scale(
                  scale: 1.03,
                  child: const KenBurns(
                    child: SmartImage(url: BrandImages.heroNabawi),
                  ),
                ),
              ),
            ),
          ),
          // Scrim: keeps the serif headline legible over the photo.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    AppColors.ink950.withValues(alpha: 0.88),
                    AppColors.ink900.withValues(alpha: 0.72),
                    AppColors.ink900.withValues(alpha: 0.30),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.ink950.withValues(alpha: 0.55),
                    Colors.transparent,
                    AppColors.ink950.withValues(alpha: 0.35),
                  ],
                  stops: const [0.0, 0.35, 1.0],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Transform.translate(
              offset: Offset(_parallax.dx * 10, _parallax.dy * 7),
              child: const GeometricPattern(opacity: 0.035),
            ),
          ),
          const Positioned.fill(child: GrainOverlay(opacity: 0.05)),
          const Positioned.fill(child: GoldParticles()),
          Padding(
            padding: EdgeInsets.only(
                top: (mobile ? 72 : 128) + 64,
                bottom: mobile ? 72 : 128),
            child: ContentContainer(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: _heroContent(context)),
                  if (!mobile &&
                      MediaQuery.sizeOf(context).width > 1080) ...[
                    const SizedBox(width: AppSpace.xxl),
                    const Reveal(
                      play: true,
                      delay: Duration(milliseconds: 500),
                      child:
                          SizedBox(width: 316, child: _QuickPlanCard()),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _heroContent(BuildContext context) {
    final lang = ref.watch(langProvider);
    final hero = ref.watch(heroSettingsProvider).value;
    String heroText(String key, String settingKey, String urKey) {
      final override = lang == AppLang.ur
          ? (hero?[urKey] as String?)?.trim()
          : (hero?[settingKey] as String?)?.trim();
      if (override != null && override.isNotEmpty) {
        return override.replaceAll(r'\n', '\n');
      }
      return L.t(lang, key);
    }

    final mobile = context.isMobile;
    final titleLines = heroText('hero.title', 'title', 'titleUr')
        .split('\n');
    final titleStyle = (mobile
            ? AppType.displayMobile(color: Colors.white)
            : AppType.display(color: Colors.white))
        .copyWith(fontSize: mobile ? 36 : 62);
    return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Reveal(
                    play: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.gold500.withValues(alpha: 0.1),
                        borderRadius:
                            BorderRadius.circular(AppRadius.pill),
                        border: Border.all(
                            color:
                                AppColors.gold500.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        AppConstants.tagline.toUpperCase(),
                        style: AppType.eyebrow(color: AppColors.gold300)
                            .copyWith(fontSize: 11, letterSpacing: 2.6),
                      ),
                    ),
                  ),
                  SizedBox(height: mobile ? AppSpace.lg : AppSpace.xl),
                  Reveal(
                    play: true,
                    delay: const Duration(milliseconds: 130),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(titleLines.first, style: titleStyle),
                          if (titleLines.length > 1)
                            LiquidGoldText(
                              titleLines.sublist(1).join(' '),
                              style: titleStyle.copyWith(
                                  fontStyle: FontStyle.italic),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  Reveal(
                    play: true,
                    delay: const Duration(milliseconds: 260),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 540),
                      child: Text(
                        heroText(
                            'hero.subtitle', 'subtitle', 'subtitleUr'),
                        style: AppType.body(
                                color: AppColors.textOnDarkMuted)
                            .copyWith(fontSize: mobile ? 15.5 : 17.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.xl),
                  const Reveal(
                    play: true,
                    delay: Duration(milliseconds: 330),
                    child: HeroSearch(),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  Reveal(
                    play: true,
                    delay: const Duration(milliseconds: 390),
                    child: Wrap(
                      spacing: AppSpace.md,
                      runSpacing: AppSpace.md,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        GoldButton(
                          label: L.t(lang, 'hero.ctaUmrah'),
                          icon: Icons.mosque_outlined,
                          onPressed: () => context.go('/umrah-packages'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.go('/tours'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(
                                color: Colors.white38, width: 1.4),
                          ),
                          icon:
                              const Icon(Icons.travel_explore, size: 19),
                          label: Text(L.t(lang, 'hero.ctaTours')),
                        ),
                        OutlinedButton.icon(
                          onPressed: openPhone,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.gold300,
                            side: const BorderSide(
                                color: AppColors.gold500, width: 1.4),
                          ),
                          icon: const Icon(Icons.call, size: 18),
                          label: Text(L.t(lang, 'bar.call')),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpace.xl),
                  const Reveal(
                    play: true,
                    delay: Duration(milliseconds: 520),
                    child: HeroServiceChips(),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  const Reveal(
                    play: true,
                    delay: Duration(milliseconds: 650),
                    child: HeroTrustStrip(),
                  ),
      ],
    );
  }
}

/// Frosted "plan in 60 seconds" panel floating in the hero (desktop).
class _QuickPlanCard extends ConsumerWidget {
  const _QuickPlanCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget action(IconData icon, String label, VoidCallback onTap) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(children: [
            Icon(icon, size: 18, color: AppColors.gold300),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  style: AppType.button()
                      .copyWith(fontSize: 14, color: Colors.white)),
            ),
            const Icon(Icons.arrow_forward,
                size: 15, color: AppColors.gold400),
          ]),
        ),
      );
    }

    return GlassCard(
      tint: 0.08,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('PLAN IN 60 SECONDS',
              style: AppType.eyebrow(color: AppColors.gold300)
                  .copyWith(fontSize: 10.5, letterSpacing: 2.4)),
          const SizedBox(height: AppSpace.sm),
          const GoldFlourish(width: 120, onDark: true),
          const SizedBox(height: AppSpace.sm),
          action(Icons.mosque_outlined, 'Get an Umrah quote',
              () => context.go('/umrah-packages')),
          Divider(color: Colors.white.withValues(alpha: 0.14), height: 1),
          action(Icons.approval_outlined, 'Check visa rates',
              () => context.go('/visas')),
          Divider(color: Colors.white.withValues(alpha: 0.14), height: 1),
          action(
              Icons.chat,
              'WhatsApp us now',
              () => openWhatsApp(
                  message:
                      'Assalam o Alaikum! I want to plan a trip.')),
          const SizedBox(height: AppSpace.md),
          Row(children: [
            const Icon(Icons.call, size: 15, color: AppColors.gold300),
            const SizedBox(width: 8),
            Text(AppConstants.whatsappDisplay,
                style: AppType.bodySmall(color: Colors.white)
                    .copyWith(fontSize: 13)),
          ]),
        ],
      ),
    );
  }
}

class _ServicesSection extends ConsumerWidget {
  const _ServicesSection();

  static const _services = [
    (Icons.mosque_outlined, 'Umrah Packages',
        'Economy to VIP with visa, flights, hotels and Ziyarat.',
        '/umrah-packages', BrandImages.mosqueBlueDomes),
    (Icons.badge_outlined, 'Umrah Visa',
        'Fast, reliable Umrah e-visa processing.',
        '/umrah-visa-assistance', BrandImages.heroNabawi),
    (Icons.travel_explore_outlined, 'International Tours',
        'Baku, Türkiye, Dubai, Europe and beyond.', '/tours',
        BrandImages.parisDusk),
    (Icons.approval_outlined, 'Visa Assistance',
        '15+ countries — embassy-grade files.', '/visas',
        BrandImages.wingSunset),
    (Icons.hotel_outlined, 'Hotel Reservations',
        'Makkah & Madinah at trade rates.', '/hotels',
        BrandImages.mosqueSheikhZayed),
    (Icons.flight_takeoff, 'Air Tickets',
        'Group fares through IATA partners.', '/flights',
        BrandImages.wingSunset),
    (Icons.airport_shuttle_outlined, 'Saudi Transport',
        'Transfers, intercity and Ziyarat fleets.', '/transport',
        BrandImages.mosqueBlueIstanbul),
    (Icons.support_agent_outlined, 'Travel Assistant',
        '24/7 human support, before to after.', '/travel-assistant',
        BrandImages.heroNabawi),
    (Icons.business_center_outlined, 'B2B Partner Program',
        'Agents: wholesale rates on our portal.',
        AppConstants.b2bPortalUrl, BrandImages.mosqueSheikhZayed),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    // Admin-created categories join the marketplace grid automatically.
    final cmsCategories = (ref.watch(categoriesProvider).value ?? const [])
        .where((c) => c.enabled)
        .toList(growable: false);
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            eyebrow: L.t(lang, 'home.services.eyebrow'),
            title: L.t(lang, 'home.services.title'),
            subtitle: L.t(lang, 'home.services.subtitle'),
          ),
          const SizedBox(height: AppSpace.xl),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth >= 1024
                ? 3
                : constraints.maxWidth >= 680
                    ? 2
                    : 1;
            final width =
                (constraints.maxWidth - (columns - 1) * AppSpace.lg) /
                    columns;
            return Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.lg,
              children: [
                for (final (icon, title, text, target, image)
                    in _services)
                  SizedBox(
                    width: width,
                    child: _MarketTile(
                      icon: icon,
                      title: title,
                      text: text,
                      image: image,
                      onTap: () => target.startsWith('http')
                          ? openExternal(target)
                          : context.go(target),
                    ),
                  ),
                for (final c in cmsCategories)
                  SizedBox(
                    width: width,
                    child: _MarketTile(
                      icon: Icons.miscellaneous_services_outlined,
                      title: c.title,
                      text: c.subtitle.isEmpty
                          ? 'Rates & options inside'
                          : c.subtitle,
                      image: null,
                      onTap: () => context.go('/services/${c.id}'),
                    ),
                  ),
              ],
            );
          }),
          const SizedBox(height: AppSpace.lg),
          Center(
            child: OutlinedButton.icon(
              onPressed: () => context.go('/services'),
              icon: const Icon(Icons.grid_view_rounded, size: 17),
              label: const Text('Browse the full service directory'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Marketplace-style photo tile.
class _MarketTile extends StatelessWidget {
  const _MarketTile(
      {required this.icon,
      required this.title,
      required this.text,
      required this.image,
      required this.onTap});

  final IconData icon;
  final String title;
  final String text;
  final String? image;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TiltHover(
      child: HoverLift(
      goldBorderOnHover: true,
      onTap: onTap,
      child: SizedBox(
        height: 200,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image != null)
              SmartImage(url: image!)
            else
              const DecoratedBox(
                decoration: BoxDecoration(gradient: AppColors.inkGradient),
                child: GeometricPattern(opacity: 0.07, cell: 60),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.ink950.withValues(alpha: 0.30),
                    AppColors.ink950.withValues(alpha: 0.86),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(
                          color: AppColors.gold400
                              .withValues(alpha: 0.6)),
                    ),
                    child:
                        Icon(icon, color: AppColors.gold300, size: 20),
                  ),
                  const Spacer(),
                  Text(title,
                      style: AppType.h3(color: Colors.white)
                          .copyWith(fontSize: 18)),
                  const SizedBox(height: 4),
                  Row(children: [
                    Expanded(
                      child: Text(text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodySmall(
                              color: AppColors.textOnDarkMuted)),
                    ),
                    const Icon(Icons.arrow_forward,
                        size: 16, color: AppColors.gold400),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _WhyUsBand extends ConsumerWidget {
  const _WhyUsBand();

  static const _points = [
    (
      Icons.verified_outlined,
      'Licensed Company',
      'A registered Pvt Ltd — accountable, insured, real.'
    ),
    (
      Icons.support_agent,
      '24/7 Human Support',
      'A real person answers your WhatsApp, day or night.'
    ),
    (
      Icons.price_check,
      'Transparent Pricing',
      'The price we quote is the price you pay.'
    ),
    (
      Icons.groups_outlined,
      'Trusted by Families',
      'Our travelers return — and bring their families.'
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: AppColors.inkGradient),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.section - 16),
      child: Stack(
        children: [
          const Positioned.fill(
              child: GeometricPattern(opacity: 0.04, cell: 110)),
          const Positioned.fill(child: GrainOverlay(opacity: 0.045)),
          Positioned(
            top: -220,
            left: 0,
            right: 0,
            child: Center(child: Spotlight(opacity: 0.12)),
          ),
          ContentContainer(
            child: Column(
              children: [
                SectionHeader(
                  eyebrow: L.t(lang, 'home.why.eyebrow'),
                  title: L.t(lang, 'home.why.title'),
                  center: true,
                  onDark: true,
                ),
                const SizedBox(height: AppSpace.xl + 8),
                LayoutBuilder(builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900 ? 4 : 2;
                  final width = (constraints.maxWidth -
                          (columns - 1) * AppSpace.lg) /
                      columns;
                  return Wrap(
                    spacing: AppSpace.lg,
                    runSpacing: AppSpace.xl,
                    children: [
                      for (final (icon, title, text) in _points)
                        SizedBox(
                          width: width,
                          child: Column(
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.gold500
                                      .withValues(alpha: 0.12),
                                  border: Border.all(
                                      color: AppColors.gold500
                                          .withValues(alpha: 0.45)),
                                ),
                                child: Icon(icon,
                                    color: AppColors.gold300, size: 28),
                              ),
                              const SizedBox(height: AppSpace.md),
                              Text(title,
                                  textAlign: TextAlign.center,
                                  style: AppType.h3(color: Colors.white)
                                      .copyWith(fontSize: 16)),
                              const SizedBox(height: 6),
                              Text(text,
                                  textAlign: TextAlign.center,
                                  style: AppType.bodySmall(
                                      color:
                                          AppColors.textOnDarkFaint)),
                            ],
                          ),
                        ),
                    ],
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Testimonials extends ConsumerWidget {
  const _Testimonials();

  static const _quotes = [
    (
      'From visa to Ziyarat, everything was arranged perfectly. We only had '
      'to focus on our ibadah.',
      'Ahmed R.',
      'Executive Umrah, Lahore'
    ),
    (
      'The Baku trip exceeded every expectation. The itinerary was smooth '
      'and the hotels were excellent.',
      'Fatima S.',
      'Baku Tour, Karachi'
    ),
    (
      'Their travel assistant answered us at 2 AM when our flight changed. '
      'That is service you remember.',
      'Usman K.',
      'Economy Umrah, Islamabad'
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    // Admin-published reviews take over; built-ins otherwise.
    final cmsReviews = (ref.watch(reviewsProvider).value ?? const [])
        .where((r) => r.enabled)
        .toList(growable: false);
    final quotes = cmsReviews.isNotEmpty
        ? [for (final r in cmsReviews) (r.quote, r.name, r.detail)]
        : _quotes;
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            eyebrow: L.t(lang, 'home.reviews.eyebrow'),
            title: L.t(lang, 'home.reviews.title'),
          ),
          const SizedBox(height: AppSpace.xl),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth >= 960 ? 3 : 1;
            final width =
                (constraints.maxWidth - (columns - 1) * AppSpace.lg) /
                    columns;
            return Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.lg,
              children: [
                for (final (quote, name, detail) in quotes.take(6))
                  SizedBox(
                    width: width,
                    child: HoverLift(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpace.lg + 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('“',
                                style: AppType.display(
                                        color: AppColors.gold400)
                                    .copyWith(fontSize: 54, height: 0.6)),
                            const SizedBox(height: AppSpace.sm),
                            Text(quote,
                                style: AppType.body().copyWith(
                                    fontStyle: FontStyle.italic)),
                            const SizedBox(height: AppSpace.lg),
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: AppColors.ink100,
                                  child: Text(name[0],
                                      style: AppType.h3(
                                              color: AppColors.ink800)
                                          .copyWith(fontSize: 15)),
                                ),
                                const SizedBox(width: 12),
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(name,
                                        style: AppType.h3()
                                            .copyWith(fontSize: 14)),
                                    Text(detail,
                                        style: AppType.bodySmall(
                                                color: AppColors
                                                    .textTertiary)
                                            .copyWith(fontSize: 12)),
                                  ],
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
          }),
        ],
      ),
    );
  }
}

class _CtaPanel extends ConsumerWidget {
  const _CtaPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    return GlowBorder(
      radius: AppRadius.xl,
      child: Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: AppColors.inkGradient,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(AppRadius.xl)),
              child: GeometricPattern(opacity: 0.05, cell: 90),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
                vertical: AppSpace.xxl + 8, horizontal: AppSpace.xl),
            child: Column(
              children: [
                Text(L.t(lang, 'home.cta.title'),
                    textAlign: TextAlign.center,
                    style: AppType.h1(color: Colors.white)
                        .copyWith(fontSize: 34)),
                const SizedBox(height: AppSpace.sm + 4),
                Text(L.t(lang, 'home.cta.subtitle'),
                    textAlign: TextAlign.center,
                    style:
                        AppType.body(color: AppColors.textOnDarkMuted)),
                const SizedBox(height: AppSpace.lg + 4),
                GoldButton(
                  label: 'WhatsApp ${AppConstants.whatsappDisplay}',
                  icon: Icons.chat,
                  onPressed: () => openWhatsApp(
                      message:
                          'Assalam o Alaikum! I want to plan a trip with MavensFly.'),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}
