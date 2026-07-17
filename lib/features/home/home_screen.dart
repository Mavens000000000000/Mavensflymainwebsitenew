import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/brand_images.dart';
import '../../core/debug_flags.dart';
import '../../core/design/tokens.dart';
import '../../core/i18n/app_lang.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/geometric_pattern.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/package_card.dart';
import '../../core/widgets/premium_details.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/reveal.dart';
import '../../core/widgets/review_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/cms_providers.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/travel_package.dart';
import '../../data/repositories.dart';
import '../../data/sample_data.dart';
import '../flights/flight_inquiry_section.dart';
import '../umrah/umrah_customizer_section.dart';
import 'booking_hub.dart';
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
        // Owner-ordered flow: Featured Journeys → ALL SERVICES →
        // flight ticket interface → the rest.
        const Reveal(child: _ServicesSection()),
        SizedBox(height: gap),
        const ContentContainer(
            child: Reveal(child: FlightInquirySection())),
        SizedBox(height: gap),
        // The signature lead-gen module from the owner's original
        // site: 5-step Umrah plan customizer on a Nabawi photo band.
        const Reveal(child: UmrahCustomizerBand()),
        SizedBox(height: gap),
        const Reveal(child: DestinationShowcase()),
        SizedBox(height: gap),
        const Reveal(child: RatesSection()),
        SizedBox(height: gap),
        const Reveal(child: ProcessTimeline()),
        SizedBox(height: gap),
        const _WhyUsBand(),
        SizedBox(height: gap),
        const Reveal(child: GlobalReachStrip()),
        SizedBox(height: gap),
        const Reveal(child: PartnersStrip()),
        SizedBox(height: gap),
        const Reveal(child: _Testimonials()),
        SizedBox(height: gap),
        const Reveal(child: AppEverywhereBand()),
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
  // Diagnostic layer switches (?p=0 photo, ?s=0 scrims, ?g=0 pattern) —
  // used to bisect web compositor issues live without rebuilding.
  static bool _on(String k) => layerOn(k);

  @override
  Widget build(BuildContext context) {
    final mobile = context.isMobile;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: AppColors.inkGradient),
      child: Stack(
        children: [
          // Photography backdrop with slow cinematic zoom.
          if (_on('p'))
            const Positioned.fill(
              child: ClipRect(
                child: RepaintBoundary(
                  child: KenBurns(
                    child: SmartImage(url: BrandImages.heroNabawi),
                  ),
                ),
              ),
            ),
          // Scrim: keeps the serif headline legible over the photo.
          if (_on('s')) ...[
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
                      AppColors.ink950.withValues(alpha: 0.58),
                      Colors.transparent,
                      AppColors.ink950.withValues(alpha: 0.48),
                    ],
                    stops: const [0.0, 0.35, 1.0],
                  ),
                ),
              ),
            ),
          ],
          if (_on('g'))
            const Positioned.fill(child: GeometricPattern(opacity: 0.035)),
          // Static ice-blue depth glow behind the headline — premium
          // dimensionality with zero animation/repaint cost.
          if (_on('s'))
            Positioned(
              left: -140,
              top: -60,
              child: IgnorePointer(
                child: Container(
                  width: 640,
                  height: 640,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.gold400.withValues(alpha: 0.16),
                        AppColors.gold400.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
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
                      _on('q') &&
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
                            GradientText(
                              titleLines.sublist(1).join(' '),
                              style: titleStyle,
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
                  Reveal(
                    play: true,
                    delay: const Duration(milliseconds: 330),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: const BookingHub(),
                    ),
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

  // Every service is a PRODUCT: photo, pitch, proof bullets, a live
  // From-price where one exists, and two actions — Book Now (the
  // transactional flow) + View Details (the full one-page service view).
  // (icon, title, tagline, bullet1, bullet2, image, detailsRoute,
  //  bookRoute, bookLabel, priceKey)
  static const _services = [
    (Icons.mosque_outlined, 'Umrah Packages',
        'Complete pilgrimage, planned to perfection.',
        'Visa, flights, hotels & Ziyarat included',
        'Economy · Executive · VIP tiers',
        BrandImages.mosqueBlueDomes, '/umrah-packages',
        '/umrah-packages', 'Book Now', 'umrah'),
    (Icons.badge_outlined, 'Umrah Visa',
        'Fast, reliable Nusuk e-visa processing.',
        'Typically approved in 3–7 working days',
        'Charged as per your days of stay',
        BrandImages.heroNabawi, '/umrah-visa-assistance',
        '/apply-visa/saudi-arabia-umrah', 'Apply Now', 'umrahVisa'),
    (Icons.travel_explore_outlined, 'International Tours',
        'Baku, Türkiye, Dubai, Europe and beyond.',
        'Visa + hotels + guided itineraries',
        'Family groups and honeymoons welcome',
        BrandImages.parisDusk, '/tours', '/tours', 'Book Now',
        'tours'),
    (Icons.approval_outlined, 'Visa Assistance',
        'Embassy-grade files for 15+ countries.',
        'Day-based rates, shown upfront',
        'Apply online in three steps',
        BrandImages.wingSunset, '/visas', '/visas', 'Apply Now',
        'visas'),
    (Icons.hotel_outlined, 'Hotel Reservations',
        'Makkah & Madinah at trade rates.',
        'Near-Haram to five-star Haram view',
        'Live indicative rates on the site',
        BrandImages.mosqueSheikhZayed, '/hotels', '/hotels',
        'Get Rates', ''),
    (Icons.flight_takeoff, 'Air Tickets',
        'Group fares through IATA partners.',
        'One-way, round trip & multi-city',
        'Quote on WhatsApp within 3–4 hours',
        BrandImages.wingSunset, '/flights', '/flights',
        'Get Fare Quote', ''),
    (Icons.airport_shuttle_outlined, 'Saudi Transport',
        'Transfers, intercity and Ziyarat fleets.',
        'Private cars to sharing buses',
        'Jeddah, Makkah & Madinah routes',
        BrandImages.mosqueBlueIstanbul, '/transport', '/transport',
        'Book Transfer', ''),
    (Icons.support_agent_outlined, 'Travel Assistant',
        '24/7 human support, before to after.',
        'Real people, not bots, on WhatsApp',
        'Included free with every booking',
        BrandImages.heroNabawi, '/travel-assistant',
        '/travel-assistant', 'Talk to Us', ''),
    (Icons.business_center_outlined, 'B2B Partner Program',
        'Wholesale rates for travel agents.',
        'Dedicated agent portal access',
        'Priority group inventory',
        BrandImages.mosqueSheikhZayed, AppConstants.b2bPortalUrl,
        AppConstants.b2bPortalUrl, 'Join B2B', ''),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    // Admin-created categories join the marketplace grid automatically —
    // but only when they add a service the built-in photo tiles don't
    // already cover. Repeating "Air Tickets"/"Hotels" as a second flat
    // tile reads as an unfinished merge of two designs.
    final builtInWords = <String>{
      for (final s in _services)
        for (final w in s.$2.toLowerCase().split(RegExp(r'[^a-z]+')))
          if (w.length > 3) w.endsWith('s') ? w.substring(0, w.length - 1) : w,
    };
    bool coveredByBuiltIn(String title) => title
        .toLowerCase()
        .split(RegExp(r'[^a-z]+'))
        .where((w) => w.length > 3)
        .map((w) => w.endsWith('s') ? w.substring(0, w.length - 1) : w)
        .any(builtInWords.contains);
    final cmsCategories = (ref.watch(categoriesProvider).value ?? const [])
        .where((c) => c.enabled && !coveredByBuiltIn(c.title))
        .toList(growable: false);

    // Live From-prices — the grid reads like a product catalog, not a
    // brochure. Falls back to sample data before the CMS loads.
    final pkgs = ref.watch(packagesProvider).value ?? SampleData.packages;
    int? minPrice(PackageCategory cat) {
      int? best;
      for (final p in pkgs) {
        if (p.category != cat) continue;
        if (best == null || p.pricePkr < best) best = p.pricePkr;
      }
      return best;
    }

    final visas = ref.watch(visaProductsProvider).value ?? const [];
    int? visaMin;
    int? umrahVisaMin;
    for (final v in visas) {
      final f = v.fromPricePkr;
      if (f == null) continue;
      if (visaMin == null || f < visaMin) visaMin = f;
      if (v.slug == 'saudi-arabia-umrah') umrahVisaMin = f;
    }
    int? priceFor(String key) => switch (key) {
          'umrah' => minPrice(PackageCategory.umrah),
          'tours' => minPrice(PackageCategory.tour),
          'visas' => visaMin,
          'umrahVisa' => umrahVisaMin,
          _ => null,
        };

    // App-panel band: visible edges + tinted ground so the white
    // product cards read crisp, not washed into the page.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 56),
      decoration: BoxDecoration(
        color: AppColors.ink50.withValues(alpha: 0.55),
        border: const Border(
          top: BorderSide(color: AppColors.ink100),
          bottom: BorderSide(color: AppColors.ink100),
        ),
      ),
      child: ContentContainer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              eyebrow: L.t(lang, 'home.services.eyebrow'),
              title: L.t(lang, 'home.services.title'),
              subtitle:
                  'Every service works like an app: see the details, '
                  'see the price, book in one flow.',
            ),
            const SizedBox(height: AppSpace.xl),
            LayoutBuilder(builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1024
                  ? 3
                  : constraints.maxWidth >= 680
                      ? 2
                      : 1;
              final width =
                  ((constraints.maxWidth - (columns - 1) * AppSpace.lg) /
                          columns)
                      .clamp(0.0, double.infinity);
              return Wrap(
                spacing: AppSpace.lg,
                runSpacing: AppSpace.lg,
                children: [
                  for (final (icon, title, tagline, b1, b2, image,
                          details, book, bookLabel, priceKey)
                      in _services)
                    SizedBox(
                      width: width,
                      child: _ServiceProductCard(
                        icon: icon,
                        title: title,
                        tagline: tagline,
                        bullets: [b1, b2],
                        image: image,
                        fromPrice: priceFor(priceKey),
                        bookLabel: bookLabel,
                        onDetails: () => details.startsWith('http')
                            ? openExternal(details)
                            : context.go(details),
                        onBook: () => book.startsWith('http')
                            ? openExternal(book)
                            : context.go(book),
                      ),
                    ),
                  for (final c in cmsCategories)
                    SizedBox(
                      width: width,
                      child: _ServiceProductCard(
                        icon: Icons.miscellaneous_services_outlined,
                        title: c.title,
                        tagline: c.subtitle.isEmpty
                            ? 'Rates & options inside'
                            : c.subtitle,
                        bullets: const [
                          'Live rates managed by our team',
                          'Instant quote on WhatsApp',
                        ],
                        image: null,
                        fromPrice: null,
                        bookLabel: 'Book Now',
                        onDetails: () =>
                            context.go('/services/${c.id}'),
                        onBook: () => context.go('/services/${c.id}'),
                      ),
                    ),
                ],
              );
            }),
            const SizedBox(height: AppSpace.lg + 4),
            Center(
              child: OutlinedButton.icon(
                onPressed: () => context.go('/services'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink800,
                  side: const BorderSide(
                      color: AppColors.ink300, width: 1.2),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 26, vertical: 16),
                ),
                icon: const Icon(Icons.grid_view_rounded, size: 17),
                label:
                    const Text('Browse the full service directory'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// App-style product card: photo header with icon + From-price chips,
/// pitch and proof bullets, then the two actions the owner mandated —
/// Book Now and View Details — on every service.
class _ServiceProductCard extends StatelessWidget {
  const _ServiceProductCard({
    required this.icon,
    required this.title,
    required this.tagline,
    required this.bullets,
    required this.image,
    required this.fromPrice,
    required this.bookLabel,
    required this.onDetails,
    required this.onBook,
  });

  final IconData icon;
  final String title;
  final String tagline;
  final List<String> bullets;
  final String? image;
  final int? fromPrice;
  final String bookLabel;
  final VoidCallback onDetails;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    return HoverLift(
      goldBorderOnHover: true,
      onTap: onDetails,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Photo header with crisp legibility scrim.
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.lg)),
            child: SizedBox(
              height: 124,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (image != null)
                    SmartImage(url: image!)
                  else
                    const DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: AppColors.inkGradient),
                      child: GeometricPattern(opacity: 0.07, cell: 60),
                    ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.ink950.withValues(alpha: 0.18),
                          AppColors.ink950.withValues(alpha: 0.62),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: AppSpace.sm + 4,
                    top: AppSpace.sm + 4,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius:
                            BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Icon(icon,
                          color: AppColors.ink700, size: 18),
                    ),
                  ),
                  if (fromPrice != null)
                    Positioned(
                      right: AppSpace.sm + 4,
                      top: AppSpace.sm + 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.95),
                          borderRadius:
                              BorderRadius.circular(AppRadius.pill),
                          border:
                              Border.all(color: AppColors.ink100),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('From ',
                                style: AppType.bodySmall(
                                        color: AppColors.textTertiary)
                                    .copyWith(fontSize: 10)),
                            PriceText(amount: fromPrice!, size: 13),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.md + 2, AppSpace.md, AppSpace.md + 2,
                AppSpace.md + 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.h3(color: AppColors.ink950)
                        .copyWith(fontSize: 17)),
                const SizedBox(height: 3),
                Text(tagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall(
                        color: AppColors.textSecondary)),
                const SizedBox(height: AppSpace.sm + 2),
                for (final b in bullets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(Icons.check_circle,
                              size: 13, color: AppColors.gold600),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(b,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.bodySmall(
                                      color: AppColors.textSecondary)
                                  .copyWith(fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpace.sm + 4),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: onBook,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.ink800,
                          padding: const EdgeInsets.symmetric(
                              vertical: 12),
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                  AppRadius.sm + 2)),
                        ),
                        child: Text(bookLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onDetails,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.ink800,
                          side: const BorderSide(
                              color: AppColors.ink200, width: 1.1),
                          padding: const EdgeInsets.symmetric(
                              vertical: 12),
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                  AppRadius.sm + 2)),
                        ),
                        child: const Text('View Details',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700)),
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
                  final width = ((constraints.maxWidth -
                              (columns - 1) * AppSpace.lg) /
                          columns)
                      .clamp(0.0, double.infinity);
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

  static const _builtin = [
    Review(
      quote: 'From visa to Ziyarat, everything was arranged perfectly. We '
          'only had to focus on our ibadah.',
      name: 'Ahmed R.',
      detail: 'Executive Umrah, Lahore',
    ),
    Review(
      quote: 'The Baku trip exceeded every expectation. The itinerary was '
          'smooth and the hotels were excellent.',
      name: 'Fatima S.',
      detail: 'Baku Tour, Karachi',
    ),
    Review(
      quote: 'Their travel assistant answered us at 2 AM when our flight '
          'changed. That is service you remember.',
      name: 'Usman K.',
      detail: 'Economy Umrah, Islamabad',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    // Admin-published reviews take over; built-ins otherwise.
    final cmsReviews = (ref.watch(reviewsProvider).value ?? const [])
        .where((r) => r.enabled)
        .toList(growable: false);
    final reviews = cmsReviews.isNotEmpty ? cmsReviews : _builtin;
    // App-panel band (matching All Services) — deliberate contrast
    // rhythm instead of endless flat white.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 56),
      decoration: BoxDecoration(
        color: AppColors.ink50.withValues(alpha: 0.55),
        border: const Border(
          top: BorderSide(color: AppColors.ink100),
          bottom: BorderSide(color: AppColors.ink100),
        ),
      ),
      child: ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            eyebrow: L.t(lang, 'home.reviews.eyebrow'),
            title: L.t(lang, 'home.reviews.title'),
          ),
          const SizedBox(height: AppSpace.md + 4),
          // Aggregate-rating summary: the strongest single trust signal
          // a travel brand can show above its reviews.
          Row(
            children: [
              Text('4.9',
                  style: AppType.price(color: AppColors.ink950)
                      .copyWith(fontSize: 40, letterSpacing: -1)),
              const SizedBox(width: AppSpace.md),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    for (var i = 0; i < 5; i++)
                      const Icon(Icons.star_rounded,
                          size: 18, color: AppColors.gold500),
                  ]),
                  const SizedBox(height: 2),
                  Text('Rated by 1,200+ pilgrims and travelers',
                      style: AppType.bodySmall(
                          color: AppColors.textSecondary)),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpace.lg + 4),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth >= 960 ? 3 : 1;
            final width =
                ((constraints.maxWidth - (columns - 1) * AppSpace.lg) /
                        columns)
                    .clamp(0.0, double.infinity);
            return Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.lg,
              children: [
                for (final r in reviews.take(6))
                  SizedBox(width: width, child: ReviewCard(review: r)),
              ],
            );
          }),
        ],
      ),
      ),
    );
  }
}

class _CtaPanel extends ConsumerWidget {
  const _CtaPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: AppColors.inkGradient,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
            color: AppColors.gold400.withValues(alpha: 0.35)),
        boxShadow: AppShadows.rest,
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
                Wrap(
                  spacing: AppSpace.md,
                  runSpacing: AppSpace.md,
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    GoldButton(
                      label: 'WhatsApp ${AppConstants.whatsappDisplay}',
                      icon: Icons.chat,
                      onPressed: () => openWhatsApp(
                          message:
                              'Assalam o Alaikum! I want to plan a trip with MavensFly.'),
                    ),
                    OutlinedButton.icon(
                      onPressed: openPhone,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(
                            color: Colors.white38, width: 1.4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 17),
                      ),
                      icon: const Icon(Icons.call, size: 18),
                      label: const Text('Call Us Instead'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.md + 4),
                Wrap(
                  spacing: AppSpace.lg,
                  runSpacing: AppSpace.sm,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final (icon, label) in const [
                      (Icons.bolt_outlined, 'Replies within minutes'),
                      (Icons.verified_outlined, 'Licensed Pvt Ltd'),
                      (Icons.request_quote_outlined,
                          'Free, no-obligation quotes'),
                    ])
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon,
                              size: 15, color: AppColors.gold300),
                          const SizedBox(width: 6),
                          Text(label,
                              style: AppType.bodySmall(
                                      color:
                                          AppColors.textOnDarkFaint)
                                  .copyWith(fontSize: 12.5)),
                        ],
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
