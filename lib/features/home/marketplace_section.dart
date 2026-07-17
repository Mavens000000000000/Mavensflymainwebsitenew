import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/brand_images.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/i18n/app_lang.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/geometric_pattern.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/package_card.dart' show PriceText;
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/cms_providers.dart';
import '../../data/content/services_data.dart';
import '../../data/models/travel_package.dart';
import '../../data/repositories.dart';
import '../../data/sample_data.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// The Marketplace: every category and service of the business, explained
/// and listed with real detail on the landing page itself.
///
/// Layout: category tab rail → detailed service product cards (filtered)
/// → a live-listings panel for the active category (actual hotel/flight/
/// transport/visa rate rows pulled from the same data the vertical pages
/// use), so a visitor can compare real options without leaving the page.
/// ─────────────────────────────────────────────────────────────────────────

class _Category {
  const _Category(this.key, this.label, this.icon);
  final String key;
  final String label;
  final IconData icon;
}

class _Service {
  const _Service({
    required this.category,
    required this.icon,
    required this.title,
    required this.tagline,
    required this.bullets,
    required this.image,
    required this.detailsRoute,
    required this.bookRoute,
    required this.bookLabel,
    required this.priceKey,
  });

  final String category;
  final IconData icon;
  final String title;
  final String tagline;
  final List<String> bullets;
  final String? image;
  final String detailsRoute;
  final String bookRoute;
  final String bookLabel;
  final String priceKey;
}

class MarketplaceSection extends ConsumerStatefulWidget {
  const MarketplaceSection({super.key});

  @override
  ConsumerState<MarketplaceSection> createState() =>
      _MarketplaceSectionState();
}

class _MarketplaceSectionState extends ConsumerState<MarketplaceSection> {
  String _category = 'all';

  static const _categories = [
    _Category('all', 'All Services', Icons.grid_view_rounded),
    _Category('pilgrimage', 'Pilgrimage', Icons.mosque_outlined),
    _Category('tours', 'Tours', Icons.travel_explore_outlined),
    _Category('visas', 'Visas', Icons.approval_outlined),
    _Category('flights', 'Flights', Icons.flight_takeoff),
    _Category('hotels', 'Hotels', Icons.hotel_outlined),
    _Category('transport', 'Transport', Icons.airport_shuttle_outlined),
    _Category('support', 'Support & B2B', Icons.support_agent_outlined),
  ];

  static const _services = [
    _Service(
      category: 'pilgrimage',
      icon: Icons.mosque_outlined,
      title: 'Umrah Packages',
      tagline: 'Complete pilgrimage, planned to perfection.',
      bullets: [
        'Visa, flights, hotels & Ziyarat included',
        'Economy · Executive · VIP tiers',
        'Group departures every month',
      ],
      image: BrandImages.mosqueBlueDomes,
      detailsRoute: '/umrah-packages',
      bookRoute: '/umrah-packages',
      bookLabel: 'Book Now',
      priceKey: 'umrah',
    ),
    _Service(
      category: 'pilgrimage',
      icon: Icons.badge_outlined,
      title: 'Umrah Visa',
      tagline: 'Fast, reliable Nusuk e-visa processing.',
      bullets: [
        'Typically approved in 3 to 7 working days',
        'Charged as per your days of stay',
        'Documents checked before submission',
      ],
      image: BrandImages.heroNabawi,
      detailsRoute: '/umrah-visa-assistance',
      bookRoute: '/apply-visa/saudi-arabia-umrah',
      bookLabel: 'Apply Now',
      priceKey: 'umrahVisa',
    ),
    _Service(
      category: 'tours',
      icon: Icons.travel_explore_outlined,
      title: 'International Tours',
      tagline: 'Baku, Türkiye, Dubai, Europe and beyond.',
      bullets: [
        'Visa + hotels + guided itineraries',
        'Family groups and honeymoons welcome',
        'Fixed departures and custom plans',
      ],
      image: BrandImages.parisDusk,
      detailsRoute: '/tours',
      bookRoute: '/tours',
      bookLabel: 'Book Now',
      priceKey: 'tours',
    ),
    _Service(
      category: 'visas',
      icon: Icons.approval_outlined,
      title: 'Visa Assistance',
      tagline: 'Embassy-grade files for 15+ countries.',
      bullets: [
        'Day-based rates, shown upfront',
        'Apply online in three steps',
        'File preparation by specialists',
      ],
      image: BrandImages.wingSunset,
      detailsRoute: '/visas',
      bookRoute: '/visas',
      bookLabel: 'Apply Now',
      priceKey: 'visas',
    ),
    _Service(
      category: 'hotels',
      icon: Icons.hotel_outlined,
      title: 'Hotel Reservations',
      tagline: 'Makkah & Madinah at trade rates.',
      bullets: [
        'Near-Haram to five-star Haram view',
        'Live indicative rates on this page',
        'Room-only or with transport bundles',
      ],
      image: BrandImages.mosqueSheikhZayed,
      detailsRoute: '/hotels',
      bookRoute: '/hotels',
      bookLabel: 'Get Rates',
      priceKey: '',
    ),
    _Service(
      category: 'flights',
      icon: Icons.flight_takeoff,
      title: 'Air Tickets',
      tagline: 'Group fares through IATA partners.',
      bullets: [
        'One-way, round trip & multi-city',
        'Quote on WhatsApp within hours',
        'Umrah group-fare inventory',
      ],
      image: BrandImages.wingSunset,
      detailsRoute: '/flights',
      bookRoute: '/flights',
      bookLabel: 'Get Fare Quote',
      priceKey: '',
    ),
    _Service(
      category: 'transport',
      icon: Icons.airport_shuttle_outlined,
      title: 'Saudi Transport',
      tagline: 'Transfers, intercity and Ziyarat fleets.',
      bullets: [
        'Private cars to sharing buses',
        'Jeddah, Makkah & Madinah routes',
        'Fixed rates, no airport haggling',
      ],
      image: BrandImages.mosqueBlueIstanbul,
      detailsRoute: '/transport',
      bookRoute: '/transport',
      bookLabel: 'Book Transfer',
      priceKey: '',
    ),
    _Service(
      category: 'support',
      icon: Icons.support_agent_outlined,
      title: 'Travel Assistant',
      tagline: '24/7 human support, before to after.',
      bullets: [
        'Real people, not bots, on WhatsApp',
        'Included free with every booking',
        'Help in English and Urdu',
      ],
      image: BrandImages.heroNabawi,
      detailsRoute: '/travel-assistant',
      bookRoute: '/travel-assistant',
      bookLabel: 'Talk to Us',
      priceKey: '',
    ),
    _Service(
      category: 'support',
      icon: Icons.business_center_outlined,
      title: 'B2B Partner Program',
      tagline: 'Wholesale rates for travel agents.',
      bullets: [
        'Dedicated agent portal access',
        'Priority group inventory',
        'Settlement statements & credit terms',
      ],
      image: BrandImages.mosqueSheikhZayed,
      detailsRoute: AppConstants.b2bPortalUrl,
      bookRoute: AppConstants.b2bPortalUrl,
      bookLabel: 'Join B2B',
      priceKey: '',
    ),
  ];

  void _open(BuildContext context, String route) => route.startsWith('http')
      ? openExternal(route)
      : context.go(route);

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);

    // Live From-prices so the marketplace reads like a catalog with real
    // numbers, not a brochure. Sample data covers the pre-CMS state.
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

    // Admin-created categories appear under All Services when they add
    // something the built-in catalog doesn't already cover.
    final builtInWords = <String>{
      for (final s in _services)
        for (final w in s.title.toLowerCase().split(RegExp(r'[^a-z]+')))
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

    final visible = _category == 'all'
        ? _services
        : [
            for (final s in _services)
              if (s.category == _category) s
          ];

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
              subtitle: 'Browse the marketplace: pick a category, compare '
                  'real rates, and book in one flow.',
            ),
            const SizedBox(height: AppSpace.lg),
            // Category rail — scrolls horizontally on phones.
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final c in _categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _CategoryPill(
                        category: c,
                        active: c.key == _category,
                        onTap: () => setState(() => _category = c.key),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.lg + 4),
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
                  for (final s in visible)
                    SizedBox(
                      width: width,
                      child: _ServiceProductCard(
                        icon: s.icon,
                        title: s.title,
                        tagline: s.tagline,
                        bullets: s.bullets,
                        image: s.image,
                        fromPrice: priceFor(s.priceKey),
                        bookLabel: s.bookLabel,
                        onDetails: () => _open(context, s.detailsRoute),
                        onBook: () => _open(context, s.bookRoute),
                      ),
                    ),
                  if (_category == 'all')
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
            // Live listings for the active category — the marketplace
            // moment: real options and real rates on the landing page.
            ..._listingsFor(_category),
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
                icon: const Icon(Icons.storefront_outlined, size: 17),
                label:
                    const Text('Browse the full service directory'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _listingsFor(String category) {
    switch (category) {
      case 'hotels':
        return [
          _ListingsPanel(
            title: 'Tonight\'s indicative hotel rates',
            note: 'Per room per night. Tap a row for an exact quote.',
            targetLabel: 'All hotels & seasons',
            target: '/hotels',
            rows: [
              for (final h in hotelRates)
                _ListingRow(
                  icon: Icons.hotel_outlined,
                  title: h.name,
                  subtitle: '${h.city} · ${h.distance}',
                  tag: h.category,
                  pricePkr: h.perNightPkr,
                  priceSuffix: '/night',
                  route: '/hotels',
                ),
            ],
          ),
        ];
      case 'flights':
        return [
          _ListingsPanel(
            title: 'Return fares our travelers book most',
            note: 'Indicative round-trip fares. Final quote on WhatsApp '
                'within hours.',
            targetLabel: 'All routes & dates',
            target: '/flights',
            rows: [
              for (final f in flightRoutes)
                _ListingRow(
                  icon: Icons.flight_takeoff,
                  title: '${f.from} → ${f.to}',
                  subtitle: f.airlineHint,
                  tag: f.tag,
                  pricePkr: f.fromPkr,
                  route: '/flights',
                ),
            ],
          ),
        ];
      case 'transport':
        return [
          _ListingsPanel(
            title: 'Saudi transfer fleet & fixed rates',
            note: 'Private vehicles with licensed drivers. Rates per '
                'vehicle, not per seat.',
            targetLabel: 'Full fleet & routes',
            target: '/transport',
            rows: [
              for (final t in transportOptions)
                _ListingRow(
                  icon: switch (t.icon) {
                    'bus' => Icons.directions_bus_outlined,
                    'van' => Icons.airport_shuttle_outlined,
                    'suv' => Icons.directions_car_filled_outlined,
                    _ => Icons.directions_car_outlined,
                  },
                  title: t.vehicle,
                  subtitle: t.route,
                  tag: t.capacity,
                  pricePkr: t.fromPkr,
                  route: '/transport',
                ),
            ],
          ),
        ];
      case 'visas':
        return [
          _ListingsPanel(
            title: 'Visa service fees, shown upfront',
            note: 'Processing times are typical, not guaranteed. '
                'Embassy fees included where applicable.',
            targetLabel: 'All 15+ countries',
            target: '/visas',
            rows: [
              for (final v in visaRates)
                _ListingRow(
                  icon: Icons.approval_outlined,
                  title: v.country,
                  subtitle: v.type,
                  tag: v.days,
                  pricePkr: v.fromPkr,
                  route: '/visas',
                ),
            ],
          ),
        ];
      case 'pilgrimage':
        return [
          _ListingsPanel(
            title: 'Choose your Umrah tier',
            note: 'Every tier includes visa, return flights, hotels and '
                'ground transport. Prices vary by season and hotel '
                'distance.',
            targetLabel: 'All Umrah packages',
            target: '/umrah-packages',
            rows: const [
              _ListingRow(
                icon: Icons.workspace_premium_outlined,
                title: 'Economy Umrah',
                subtitle: 'Solid hotels within walking distance, '
                    'sharing transport',
                tag: 'Best value',
                pricePkr: null,
                route: '/umrah-packages',
              ),
              _ListingRow(
                icon: Icons.workspace_premium_outlined,
                title: 'Executive Umrah',
                subtitle: 'Premium hotels near the Haram, private '
                    'transfers',
                tag: 'Most booked',
                pricePkr: null,
                route: '/umrah-packages',
              ),
              _ListingRow(
                icon: Icons.workspace_premium_outlined,
                title: 'VIP Umrah',
                subtitle: 'Five-star Haram-view stays, full private '
                    'service',
                tag: 'Luxury',
                pricePkr: null,
                route: '/umrah-packages',
              ),
            ],
          ),
        ];
      case 'tours':
        return [
          _ListingsPanel(
            title: 'Where our groups are heading',
            note: 'Visa, hotels and guided days included on every tour.',
            targetLabel: 'All tours',
            target: '/tours',
            rows: const [
              _ListingRow(
                icon: Icons.place_outlined,
                title: 'Baku, Azerbaijan',
                subtitle: 'Flame Towers, Old City, Gabala day trips',
                tag: 'Visa-easy',
                pricePkr: null,
                route: '/destinations/baku',
              ),
              _ListingRow(
                icon: Icons.place_outlined,
                title: 'Istanbul & Türkiye',
                subtitle: 'Bosphorus, Blue Mosque, Cappadocia add-ons',
                tag: 'Family favorite',
                pricePkr: null,
                route: '/destinations/istanbul',
              ),
              _ListingRow(
                icon: Icons.place_outlined,
                title: 'Dubai, UAE',
                subtitle: 'City lights, desert safari, family parks',
                tag: 'Quick getaway',
                pricePkr: null,
                route: '/destinations/dubai',
              ),
              _ListingRow(
                icon: Icons.place_outlined,
                title: 'Europe',
                subtitle: 'Paris, London and Schengen circuits',
                tag: 'Honeymoon',
                pricePkr: null,
                route: '/destinations/paris',
              ),
            ],
          ),
        ];
      default:
        return const [];
    }
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill(
      {required this.category, required this.active, required this.onTap});

  final _Category category;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: AnimatedContainer(
        duration: AppMotion.fast,
        padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          gradient: active ? AppColors.inkGradient : null,
          color: active ? null : Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
              color: active ? AppColors.ink800 : AppColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(category.icon,
                size: 16,
                color: active ? AppColors.gold300 : AppColors.ink600),
            const SizedBox(width: 7),
            Text(category.label,
                style: AppType.button().copyWith(
                    fontSize: 13,
                    color: active ? Colors.white : AppColors.ink700)),
          ],
        ),
      ),
    );
  }
}

/// White panel of live listing rows under the service cards.
class _ListingsPanel extends StatelessWidget {
  const _ListingsPanel({
    required this.title,
    required this.note,
    required this.rows,
    required this.target,
    required this.targetLabel,
  });

  final String title;
  final String note;
  final List<_ListingRow> rows;
  final String target;
  final String targetLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.lg + 4),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
          boxShadow: AppShadows.rest,
        ),
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: AppType.h3().copyWith(fontSize: 17)),
                      const SizedBox(height: 2),
                      Text(note,
                          style: AppType.bodySmall(
                                  color: AppColors.textTertiary)
                              .copyWith(fontSize: 12.5)),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                TextButton.icon(
                  onPressed: () => context.go(target),
                  icon: Text(targetLabel,
                      style:
                          AppType.button().copyWith(fontSize: 13)),
                  label: const Icon(Icons.arrow_forward, size: 15),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            LayoutBuilder(builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900 ? 2 : 1;
              final width = ((constraints.maxWidth -
                          (columns - 1) * AppSpace.lg) /
                      columns)
                  .clamp(0.0, double.infinity);
              return Wrap(
                spacing: AppSpace.lg,
                runSpacing: 0,
                children: [
                  for (final r in rows) SizedBox(width: width, child: r),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _ListingRow extends StatelessWidget {
  const _ListingRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.route,
    this.tag,
    this.pricePkr,
    this.priceSuffix,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String route;
  final String? tag;
  final int? pricePkr;
  final String? priceSuffix;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.go(route),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.sm + 4),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppColors.ink50,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(icon, size: 18, color: AppColors.ink600),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.body().copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary)),
                      ),
                      if (tag != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.gold100,
                            borderRadius:
                                BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(tag!,
                              style: AppType.eyebrow(
                                      color: AppColors.gold700)
                                  .copyWith(
                                      fontSize: 8.5,
                                      letterSpacing: 1.1)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall()
                          .copyWith(fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            if (pricePkr != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('from ',
                          style: AppType.bodySmall(
                                  color: AppColors.textTertiary)
                              .copyWith(fontSize: 10)),
                      PriceText(amount: pricePkr!, size: 15),
                    ],
                  ),
                  if (priceSuffix != null)
                    Text(priceSuffix!,
                        style: AppType.bodySmall(
                                color: AppColors.textTertiary)
                            .copyWith(fontSize: 10)),
                ],
              )
            else
              const Icon(Icons.arrow_forward,
                  size: 16, color: AppColors.gold600),
          ],
        ),
      ),
    );
  }
}

/// App-style product card: photo header with icon + From-price chips,
/// pitch and proof bullets, then Book Now + View Details.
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
