import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/i18n/app_lang.dart';
import '../../core/constants/brand_images.dart';
import '../../core/widgets/animated_counter.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/marquee.dart';
import '../../core/widgets/premium_details.dart';
import '../../core/widgets/smart_image.dart';
import '../../core/widgets/package_card.dart' show PriceText;
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';
import '../../data/cms_providers.dart';
import '../../data/models/cms_models.dart';
import '../../data/content/content_models.dart';
import '../../data/content/destinations_data.dart';
import '../../data/content/info_pages_data.dart';
import '../../data/content/services_data.dart';

/// Promotions strip — appears only when the admin publishes offers.
class OffersStrip extends ConsumerWidget {
  const OffersStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offers = (ref.watch(offersProvider).value ?? const [])
        .where((o) => o.enabled)
        .toList(growable: false);
    if (offers.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: AppColors.gold100,
      padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
      child: ContentContainer(
        child: Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.sm,
          children: [
            for (final o in offers.take(3))
              InkWell(
                onTap: () => context.go(o.targetPath),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        gradient: AppColors.goldGradient,
                        borderRadius:
                            BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(o.badge,
                          style: AppType.eyebrow(color: AppColors.ink950)
                              .copyWith(
                                  fontSize: 9, letterSpacing: 1.2)),
                    ),
                    const SizedBox(width: 8),
                    Text('${o.title} — ${o.detail}',
                        style: AppType.bodySmall(
                                color: AppColors.textPrimary)
                            .copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_forward,
                        size: 14, color: AppColors.gold700),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal marketplace carousel of package cards with edge arrows.
class PackageCarousel extends StatefulWidget {
  const PackageCarousel({super.key, required this.children});

  final List<Widget> children;

  @override
  State<PackageCarousel> createState() => _PackageCarouselState();
}

class _PackageCarouselState extends State<PackageCarousel> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _by(double dx) => _controller.animateTo(
        (_controller.offset + dx)
            .clamp(0, _controller.position.maxScrollExtent),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(
          height: 470,
          child: ListView.separated(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            itemCount: widget.children.length,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AppSpace.lg),
            itemBuilder: (context, i) =>
                SizedBox(width: 344, child: widget.children[i]),
          ),
        ),
        Positioned(
          left: 0,
          child: _arrow(Icons.chevron_left, () => _by(-380)),
        ),
        Positioned(
          right: 0,
          child: _arrow(Icons.chevron_right, () => _by(380)),
        ),
      ],
    );
  }

  Widget _arrow(IconData icon, VoidCallback onTap) => Material(
        shape: const CircleBorder(),
        color: Colors.white,
        elevation: 4,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.gold400),
            ),
            child: Icon(icon, color: AppColors.ink800, size: 22),
          ),
        ),
      );
}

/// Trust badges under the hero CTAs.
class HeroTrustStrip extends StatelessWidget {
  const HeroTrustStrip({super.key});

  static const _items = [
    (Icons.verified_outlined, 'Licensed Pvt Ltd'),
    (Icons.star, '4.9★ traveler rated'),
    (Icons.groups_outlined, '1,200+ pilgrims served'),
    (Icons.support_agent, '24/7 human support'),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpace.lg,
      runSpacing: AppSpace.sm,
      children: [
        for (final (icon, label) in _items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: AppColors.gold300),
              const SizedBox(width: 6),
              Text(label,
                  style: AppType.bodySmall(
                          color: AppColors.textOnDarkMuted)
                      .copyWith(fontSize: 12.5)),
            ],
          ),
      ],
    );
  }
}

/// Auto-drifting destination strip between hero and content.
class DestinationMarquee extends StatelessWidget {
  const DestinationMarquee({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.ink950,
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Marquee(
        height: 44,
        children: [
          for (final d in destinations)
            InkWell(
              onTap: () => context.go('/destinations/${d.slug}'),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.location_on_outlined,
                      size: 14, color: AppColors.gold400),
                  const SizedBox(width: 6),
                  Text(d.name,
                      style: AppType.eyebrow(
                              color: AppColors.textOnDarkMuted)
                          .copyWith(fontSize: 11, letterSpacing: 2)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Cinematic statistics band — full-bleed photography under a deep
/// scrim with large gold counters. The visual anchor of the mid-page.
class StatsBand extends StatelessWidget {
  const StatsBand({super.key});

  static const _stats = [
    (1200, '+', 'Pilgrims Served'),
    (25, '+', 'Destinations'),
    (66, '', 'Pages of Guidance'),
    (24, '/7', 'Human Support'),
  ];

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.sizeOf(context).width < 760;
    return SizedBox(
      width: double.infinity,
      child: Stack(
        children: [
          const Positioned.fill(
              child: SmartImage(url: BrandImages.bannerSheikhZayed)),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.ink950.withValues(alpha: 0.92),
                    AppColors.ink900.withValues(alpha: 0.78),
                    AppColors.ink950.withValues(alpha: 0.92),
                  ],
                ),
              ),
            ),
          ),
          const Positioned.fill(child: GrainOverlay(opacity: 0.04)),
          Padding(
            padding: EdgeInsets.symmetric(
                vertical: mobile ? AppSpace.xl + 8 : AppSpace.section - 16),
            child: ContentContainer(
              child: LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 760 ? 4 : 2;
                // Mid-route-transition the incoming page can measure ~0
                // wide; unclamped this goes negative and crashes layout.
                final width = ((constraints.maxWidth -
                            (columns - 1) * AppSpace.lg) /
                        columns)
                    .clamp(0.0, double.infinity);
                return Wrap(
                  spacing: AppSpace.lg,
                  runSpacing: AppSpace.xl,
                  children: [
                    for (final (value, suffix, label) in _stats)
                      SizedBox(
                        width: width,
                        child: Column(
                          children: [
                            // "24/7" must never count up — a screenshot
                            // mid-animation reads "23/7" and looks fake.
                            if (suffix == '/7')
                              Text('$value$suffix',
                                  style: AppType.price(
                                          color: AppColors.gold300)
                                      .copyWith(
                                          fontSize: mobile ? 34 : 48,
                                          letterSpacing: -1))
                            else
                              AnimatedCounter(
                                value: value,
                                suffix: suffix,
                                style: AppType.price(
                                        color: AppColors.gold300)
                                    .copyWith(
                                        fontSize: mobile ? 34 : 48,
                                        letterSpacing: -1),
                              ),
                            const SizedBox(height: 6),
                            Container(
                                width: 26,
                                height: 2,
                                decoration: const BoxDecoration(
                                    gradient: AppColors.goldGradient)),
                            const SizedBox(height: 8),
                            Text(label.toUpperCase(),
                                textAlign: TextAlign.center,
                                style: AppType.eyebrow(
                                        color:
                                            AppColors.textOnDarkMuted)
                                    .copyWith(
                                        fontSize: 11,
                                        letterSpacing: 2.4)),
                          ],
                        ),
                      ),
                  ],
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Today's indicative rates" — hotels · flights · visas, three columns of
/// compact premium rate rows, each deep-linking to its vertical.
class RatesSection extends ConsumerWidget {
  const RatesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            eyebrow: L.t(lang, 'home.rates.eyebrow'),
            title: L.t(lang, 'home.rates.title'),
            subtitle: L.t(lang, 'home.rates.subtitle'),
          ),
          const SizedBox(height: AppSpace.xl),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth >= 1024 ? 3 : 1;
            final width =
                ((constraints.maxWidth - (columns - 1) * AppSpace.lg) /
                        columns)
                    .clamp(0.0, double.infinity);
            return Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.lg,
              children: [
                SizedBox(
                  width: width,
                  child: _RateColumn(
                    icon: Icons.hotel_outlined,
                    title: 'Haram Hotels / night',
                    target: '/hotels',
                    rows: [
                      for (final h in hotelRates.take(4))
                        (h.name, h.distance, h.perNightPkr),
                    ],
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _RateColumn(
                    icon: Icons.flight_takeoff,
                    title: 'Return Airfares',
                    target: '/flights',
                    rows: [
                      for (final f in flightRoutes.take(4))
                        ('${f.from} → ${f.to}', f.airlineHint, f.fromPkr),
                    ],
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _RateColumn(
                    icon: Icons.approval_outlined,
                    title: 'Visa Services',
                    target: '/visas',
                    rows: [
                      for (final v in visaRates.take(4))
                        (v.country, '${v.type} · ${v.days}', v.fromPkr),
                    ],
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

class _RateColumn extends StatelessWidget {
  const _RateColumn(
      {required this.icon,
      required this.title,
      required this.target,
      required this.rows});

  final IconData icon;
  final String title;
  final String target;
  final List<(String, String, int)> rows;

  @override
  Widget build(BuildContext context) {
    return HoverLift(
      goldBorderOnHover: true,
      onTap: () => context.go(target),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: AppColors.inkGradient,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(icon, color: AppColors.gold300, size: 20),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                  child: Text(title,
                      style: AppType.h3().copyWith(fontSize: 16))),
              const Icon(Icons.arrow_forward,
                  size: 16, color: AppColors.gold600),
            ]),
            const SizedBox(height: AppSpace.md),
            for (final (name, detail, price) in rows) ...[
              const Divider(),
              Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: AppSpace.sm + 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.body().copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary)),
                          Text(detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.bodySmall()
                                  .copyWith(fontSize: 11.5)),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    PriceText(amount: price, size: 16),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Four-step journey timeline with a connecting gold thread.
class ProcessTimeline extends ConsumerWidget {
  const ProcessTimeline({super.key});

  static const _steps = [
    (Icons.chat_outlined, 'Tell Us Your Plan',
        'WhatsApp, call or the booking form — share dates and wishes.'),
    (Icons.fact_check_outlined, 'Get a Written Quote',
        'Exact hotels, flights and price — confirmed in writing.'),
    (Icons.account_balance_outlined, 'Pay Securely',
        'Bank transfer with receipt verification. Cards coming soon.'),
    (Icons.flight_takeoff, 'Fly With Support',
        'Documents in hand, our travel assistant one message away.'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    // Full-bleed cinematic band: wing-over-clouds photography under a
    // deep scrim — breaks the long light stretch of the mid-page.
    return SizedBox(
      width: double.infinity,
      child: Stack(
        children: [
          const Positioned.fill(
              child: SmartImage(url: BrandImages.bannerWing)),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.ink950.withValues(alpha: 0.94),
                    AppColors.ink900.withValues(alpha: 0.82),
                    AppColors.ink950.withValues(alpha: 0.94),
                  ],
                ),
              ),
            ),
          ),
          const Positioned.fill(child: GrainOverlay(opacity: 0.04)),
          Padding(
            padding: const EdgeInsets.symmetric(
                vertical: AppSpace.section - 16),
            child: ContentContainer(
              child: Column(
                children: [
                  SectionHeader(
                    eyebrow: L.t(lang, 'home.process.eyebrow'),
                    title: L.t(lang, 'home.process.title'),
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
                        for (final (i, step) in _steps.indexed)
                          SizedBox(
                            width: width,
                            child: Column(
                              children: [
                                Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Container(
                                      width: 72,
                                      height: 72,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white
                                            .withValues(alpha: .06),
                                        border: Border.all(
                                            color: AppColors.gold400
                                                .withValues(alpha: .5)),
                                        boxShadow: AppShadows.goldGlow,
                                      ),
                                      child: Icon(step.$1,
                                          color: AppColors.gold300,
                                          size: 30),
                                    ),
                                    Positioned(
                                      top: 0,
                                      right: width / 2 - 48,
                                      child: Container(
                                        width: 24,
                                        height: 24,
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient:
                                              AppColors.goldGradient,
                                        ),
                                        alignment: Alignment.center,
                                        child: Text('${i + 1}',
                                            style: AppType.button()
                                                .copyWith(
                                                    fontSize: 12,
                                                    fontWeight:
                                                        FontWeight.w800,
                                                    color:
                                                        Colors.white)),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpace.md),
                                Text(step.$2,
                                    textAlign: TextAlign.center,
                                    style: AppType.h3(
                                            color: Colors.white)
                                        .copyWith(fontSize: 16)),
                                const SizedBox(height: 6),
                                Text(step.$3,
                                    textAlign: TextAlign.center,
                                    style: AppType.bodySmall(
                                        color: AppColors
                                            .textOnDarkMuted)),
                              ],
                            ),
                          ),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Airline partners — elegant floating glass cards, admin-managed via the
/// `airlines` collection (name marks only: no logos, no trademark risk).
class PartnersStrip extends ConsumerWidget {
  const PartnersStrip({super.key});

  // Real airline marks bundled as assets (assets/airlines/, 64px PNGs)
  // so the trust strip never shows placeholder monograms; admin-managed
  // airlines with uploaded logos take priority when present.
  static const _builtin = [
    ('SAUDIA', 'assets/airlines/sv.png'),
    ('PIA', 'assets/airlines/pk.png'),
    ('EMIRATES', 'assets/airlines/ek.png'),
    ('QATAR AIRWAYS', 'assets/airlines/qr.png'),
    ('TURKISH AIRLINES', 'assets/airlines/tk.png'),
    ('FLYNAS', 'assets/airlines/xy.png'),
    ('FLYDUBAI', 'assets/airlines/fz.png'),
    ('SERENE AIR', 'assets/airlines/er.png'),
    ('AZAL', 'assets/airlines/j2.png'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    final cms = (ref.watch(airlinesProvider).value ?? const <Airline>[])
        .where((a) => a.enabled && a.name.trim().isNotEmpty)
        .toList(growable: false);
    final airlines = cms.isNotEmpty
        ? cms
        : [
            for (final (n, asset) in _builtin)
              Airline(name: n, logoAsset: asset)
          ];
    return ContentContainer(
      child: Column(
        children: [
          Text(L.t(lang, 'home.partners').toUpperCase(),
              style: AppType.eyebrow(color: AppColors.textTertiary)),
          const SizedBox(height: AppSpace.xl),
          _FloatingAirlineCards(airlines: airlines),
        ],
      ),
    );
  }
}

/// Wrap of glass airline cards drifting on a gentle staggered sine wave.
class _FloatingAirlineCards extends StatefulWidget {
  const _FloatingAirlineCards({required this.airlines});

  final List<Airline> airlines;

  @override
  State<_FloatingAirlineCards> createState() => _FloatingAirlineCardsState();
}

class _FloatingAirlineCardsState extends State<_FloatingAirlineCards>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(seconds: 6))
    ..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value * 2 * math.pi;
          return Wrap(
            spacing: AppSpace.md + 2,
            runSpacing: AppSpace.md + 2,
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < widget.airlines.length; i++)
                Transform.translate(
                  offset: Offset(0, math.sin(t + i * .8) * 5),
                  child: _AirlineCard(airline: widget.airlines[i]),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AirlineCard extends StatelessWidget {
  const _AirlineCard({required this.airline});

  final Airline airline;

  /// "QATAR AIRWAYS" → "QA"; "PIA" → "PI".
  String get _monogram {
    final words = airline.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '✈';
    if (words.length == 1) {
      return words.first
          .substring(0, math.min(2, words.first.length))
          .toUpperCase();
    }
    return (words[0][0] + words[1][0]).toUpperCase();
  }

  Uint8List? get _logoBytes {
    final data = airline.logoData;
    if (data == null || !data.contains(',')) return null;
    try {
      return base64Decode(data.split(',').last);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final logo = _logoBytes;
    return HoverLift(
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg, vertical: AppSpace.md),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white,
              AppColors.gold100.withValues(alpha: .55),
            ],
          ),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
              color: AppColors.gold300.withValues(alpha: .55)),
          boxShadow: const [
            BoxShadow(
                color: Color(0x14104577),
                blurRadius: 22,
                offset: Offset(0, 10)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (logo != null)
              // Real airline logo, admin-uploaded.
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(logo,
                    width: 36,
                    height: 36,
                    fit: BoxFit.contain,
                    gaplessPlayback: true),
              )
            else if (airline.logoAsset != null)
              // Real airline mark bundled with the app.
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(airline.logoAsset!,
                    width: 36, height: 36, fit: BoxFit.contain),
              )
            else
              // Premium monogram roundel until a logo is uploaded.
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.inkGradient,
                ),
                child: Center(
                  child: Text(_monogram,
                      style: AppType.h3(color: Colors.white).copyWith(
                          fontSize: 13,
                          letterSpacing: 1,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            const SizedBox(width: AppSpace.sm + 2),
            Text(airline.name.toUpperCase(),
                style: AppType.h3(color: AppColors.ink800).copyWith(
                    fontSize: 14.5,
                    letterSpacing: 1.8,
                    fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

/// Top-4 FAQ accordion with link to the full page.
class FaqPreview extends ConsumerWidget {
  const FaqPreview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    // CMS FAQs take over when published.
    final cms = (ref.watch(faqsProvider).value ?? const [])
        .where((f) => f.enabled)
        .toList(growable: false);
    final top = cms.isNotEmpty
        ? [
            for (final f in cms.take(4))
              FaqItem(f.question, f.answer, category: f.category)
          ]
        : faqs.take(4).toList(growable: false);
    return ContentContainer(
      maxWidth: 860,
      child: Column(
        children: [
          SectionHeader(
            eyebrow: L.t(lang, 'home.faq.eyebrow'),
            title: L.t(lang, 'home.faq.title'),
            center: true,
          ),
          const SizedBox(height: AppSpace.xl),
          for (final f in top)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm + 4),
              child: Card(
                child: Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.lg, vertical: 4),
                    childrenPadding: const EdgeInsets.fromLTRB(
                        AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
                    iconColor: AppColors.gold600,
                    collapsedIconColor: AppColors.textTertiary,
                    title: Text(f.question,
                        style: AppType.h3().copyWith(fontSize: 15.5)),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(f.answer, style: AppType.body()),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: AppSpace.sm),
          TextButton.icon(
            onPressed: () => context.go('/faqs'),
            icon: const Icon(Icons.arrow_forward, size: 16),
            label: const Text('See all FAQs'),
          ),
        ],
      ),
    );
  }
}

/// Quick-access service chips inside the hero.
class HeroServiceChips extends StatelessWidget {
  const HeroServiceChips({super.key});

  // One button for EVERY section of the site (owner directive) — the
  // hero is the master switchboard.
  static const _chips = [
    ('Umrah', '/umrah-packages', Icons.mosque_outlined),
    ('Umrah Visa', '/umrah-visa-assistance', Icons.how_to_reg_outlined),
    ('Tours', '/tours', Icons.travel_explore_outlined),
    ('Visas', '/visas', Icons.approval_outlined),
    ('Hotels', '/hotels', Icons.hotel_outlined),
    ('Air Tickets', '/flights', Icons.flight_takeoff),
    ('Transport', '/transport', Icons.airport_shuttle_outlined),
    ('Destinations', '/destinations', Icons.public),
    ('Guides', '/guides', Icons.menu_book_outlined),
    ('Rates & Services', '/services', Icons.grid_view_rounded),
    ('Reviews', '/reviews', Icons.star_border_rounded),
    ('Travel Assistant', '/travel-assistant', Icons.support_agent),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpace.sm + 2,
      runSpacing: AppSpace.sm + 2,
      children: [
        for (final (label, path, icon) in _chips)
          _HeroChip(label: label, path: path, icon: icon),
      ],
    );
  }
}

class _HeroChip extends StatefulWidget {
  const _HeroChip(
      {required this.label, required this.path, required this.icon});
  final String label;
  final String path;
  final IconData icon;

  @override
  State<_HeroChip> createState() => _HeroChipState();
}

class _HeroChipState extends State<_HeroChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => context.go(widget.path),
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: _hovered
                ? AppColors.gold500.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
                color: _hovered
                    ? AppColors.gold400
                    : Colors.white.withValues(alpha: 0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon,
                  size: 15,
                  color:
                      _hovered ? AppColors.gold300 : Colors.white70),
              const SizedBox(width: 7),
              Text(widget.label,
                  style: AppType.button().copyWith(
                      fontSize: 13,
                      color: _hovered ? Colors.white : Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }
}
