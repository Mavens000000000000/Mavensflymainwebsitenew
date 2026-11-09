import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/build_when_near.dart';
import '../flights/saudia_promo_strip.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/brand_images.dart';
import '../../core/debug_flags.dart';
import '../../core/design/tokens.dart';
import '../../core/i18n/app_lang.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/cinematic_grade.dart';
import '../../core/widgets/depth_3d.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/geometric_pattern.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/motion_effects.dart';
import '../../core/widgets/package_card.dart';
import '../../core/widgets/premium_details.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/reveal.dart';
import '../../core/widgets/review_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/cms_providers.dart';
import '../../data/models/cms_models.dart';
import '../../data/repositories.dart';
import '../../data/sample_data.dart';
import '../flights/flight_inquiry_section.dart';
import '../umrah/umrah_customizer_section.dart';
import '../umrah/umrah_estimator.dart';
import 'booking_hub.dart';
import 'discovery_sections.dart';
import 'home_sections.dart';
import 'marketplace_section.dart';
import 'premium_sections.dart';
import 'share_journey.dart';
import 'trust_badges_section.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final featured = ref.watch(featuredPackagesProvider);
    final lang = ref.watch(langProvider);
    final gap = context.isMobile ? AppSpace.sectionMobile : AppSpace.section;
    // Every section sits behind its own RepaintBoundary (staged
    // sections get theirs inside StagedSection). The page is one Column
    // under one viewport layer: without boundaries, any repaint
    // anywhere re-records the paint of all ~25 sections — every
    // multi-layer card shadow included. With them, each section
    // rasters once and is merely translated while scrolling.
    return Column(
      children: [
        const RepaintBoundary(child: OffersStrip()),
        const RepaintBoundary(child: _Hero()),
        const RepaintBoundary(child: DestinationMarquee()),
        // The "why an agency at all?" objection is formed in the first
        // three seconds — answer it before the visitor scrolls to an
        // OTA tab, not twelve sections later.
        const RepaintBoundary(child: BookDirectRail()),
        const RepaintBoundary(child: StatsBand()),
        SizedBox(height: gap),
        // Orientation before inventory: this site serves pilgrims,
        // holiday families, visa applicants, groups and trade agents
        // through one nav. Letting the visitor self-identify collapses
        // a long homepage into one relevant next click.
        const RepaintBoundary(child: Reveal(child: PlanByIntentGrid())),
        SizedBox(height: gap),
        RepaintBoundary(
            child: ContentContainer(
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
                scaleFrom: 0.97,
                child: featured.when(
                  // The lead package carries the page's single recurring
                  // spotlight: a slow light-sweep every few seconds.
                  data: (items) => PackageCarousel(children: [
                    for (final (i, p) in items.indexed)
                      i == 0
                          ? AutoSheen(
                              child: PackageCard(
                                  package: p, highlight: true))
                          : PackageCard(package: p),
                  ]),
                  loading: () => const PackageGridSkeleton(),
                  error: (_, _) => PackageCarousel(children: [
                    for (final (i, p) in SampleData.featured.indexed)
                      i == 0
                          ? AutoSheen(
                              child: PackageCard(
                                  package: p, highlight: true))
                          : PackageCard(package: p),
                  ]),
                ),
              ),
            ],
          ),
        )),
        SizedBox(height: gap),
        // Owner-ordered flow: Featured Journeys → MARKETPLACE →
        // flight ticket interface → the rest. Sections rise into place;
        // they no longer slide in from alternating sides. See the note
        // in reveal.dart for why that read as a plugin rather than as
        // choreography, and where the choreography lives instead.
        const RepaintBoundary(child: Reveal(child: MarketplaceSection())),
        SizedBox(height: gap),
        // The running campaign, above the general flight module — a
        // promotion nobody scrolls to is not a promotion.
        const RepaintBoundary(
            child: ContentContainer(
                child: Reveal(child: SaudiaPromoStrip()))),
        SizedBox(height: gap),
        // One flight module, and it is the REAL one: the inquiry form
        // that lands in the CRM and fans out to the procurement desk's
        // vendor network. Its predecessor here — the "search live
        // fares" panel — quoted indicative numbers and handed the
        // visitor to competitor metasearch sites; removed on the
        // owner's directive against keeping fake functionality.
        const RepaintBoundary(
            child: ContentContainer(
                child: Reveal(child: FlightInquirySection()))),
        SizedBox(height: gap),
        // ── Below the fold: staged builds (see build_when_near.dart) ──
        // Everything from here down builds one batch per frame AFTER
        // first paint instead of taxing it. Reserved heights hold the
        // layout, so nothing shifts and the scrollbar does not jump.
        // The signature lead-gen module from the owner's original
        // site: 5-step Umrah plan customizer on a Nabawi photo band.
        // Full-bleed bands settle with a soft scale where a plain rise
        // would look like the band had been nudged; the finale rises
        // further. Everything else simply arrives.
        StagedSection(stage: 1, reservedHeight: 640, child: Reveal(scaleFrom: 0.98, child: UmrahCustomizerBand())),
        SizedBox(height: gap),
        // Straight after the customiser, because the customiser collects
        // exactly these inputs and then hands them to a human. This
        // answers the question it raises — "so what does that cost?" —
        // before the visitor leaves to go and ask a competitor.
        StagedSection(stage: 2, reservedHeight: 620, child: Reveal(child: UmrahEstimatorSection())),
        SizedBox(height: gap),
        StagedSection(stage: 2, reservedHeight: 640, child: Reveal(child: DestinationShowcase())),
        SizedBox(height: gap),
        // ── One chapter: how we work → why us → how that compares ────
        // These three are full-bleed bands that each carry their own
        // generous vertical padding. Separating them with the standard
        // section gap put an 88px sliver of empty paper between them —
        // which reads as a seam rather than a decision, and stacked up
        // to ~180px of dead scroll. Butting them together makes the
        // dark → dark → light run read as deliberate banding, and the
        // alternating grounds do the separating instead of whitespace.
        StagedSection(stage: 3, reservedHeight: 560, child: Reveal(scaleFrom: 0.98, child: ProcessTimeline())),
        StagedSection(stage: 3, reservedHeight: 620, child: _WhyUsBand()),
        // The comparison every traveler runs privately against an OTA,
        // run out loud and without rubbishing the alternative.
        StagedSection(stage: 3, reservedHeight: 620, child: CompareBand()),
        SizedBox(height: gap),
        StagedSection(stage: 4, reservedHeight: 420, child: Reveal(child: GlobalReachStrip())),
        SizedBox(height: gap),
        StagedSection(stage: 4, reservedHeight: 320, child: Reveal(scaleFrom: 0.97, child: PartnersStrip())),
        SizedBox(height: gap),
        StagedSection(stage: 4, reservedHeight: 560, child: Reveal(child: _Testimonials())),
        SizedBox(height: gap),
        StagedSection(stage: 5, reservedHeight: 560, child: Reveal(scaleFrom: 0.98, child: AppEverywhereBand())),
        SizedBox(height: gap),
        // The site's departure-city pages and guide library were
        // unreachable from the homepage — a visitor who wanted "from
        // Multan" had no way to say so, and a crawler that never sees an
        // internal link treats a page as an orphan whatever the sitemap
        // claims. Placed before the FAQ because both answer questions,
        // and these two answer them with a page rather than a paragraph.
        StagedSection(stage: 5, reservedHeight: 560, child: DiscoveryBand()),
        SizedBox(height: gap),
        StagedSection(stage: 6, reservedHeight: 620, child: Reveal(child: FaqPreview())),
        SizedBox(height: gap),
        // The last unanswered question before someone transfers money
        // to a travel company they found online — answered where the
        // hesitation actually happens, immediately above the CTA.
        StagedSection(stage: 6, reservedHeight: 380, child: Reveal(child: PaymentAssuranceStrip())),
        const SizedBox(height: AppSpace.xl),
        StagedSection(stage: 6, reservedHeight: 480, child: ContentContainer(
            child: Reveal(
                offset: 44, scaleFrom: 0.97, child: _CtaPanel()))),
        SizedBox(height: gap),
        // The five authorisations the owner ordered onto the end of the
        // homepage (2026-11-10): IATA, SECP, DTS, Serene Air PSA, PIA
        // PSA. Last section before the footer — the final trust signal
        // before a visitor leaves or books. Reserved height is
        // responsive: one stacked column on phones is ~3x the desktop
        // row, and a too-short placeholder shifts the footer.
        StagedSection(
            stage: 6,
            reservedHeight: _trustBadgesReserve(context),
            child: const Reveal(child: TrustBadgesSection())),
        SizedBox(height: gap),
      ],
    );
  }

  /// Placeholder height for the trust badges while stage 6 is pending.
  /// Desktop: header + one row of cards (~420). Tablet: three rows
  /// (~900). Phones: five stacked cards (~1400). Generous on purpose —
  /// a too-tall placeholder corrects invisibly below the fold; a
  /// too-short one shifts the footer.
  static double _trustBadgesReserve(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= Breakpoints.desktop) return 420;
    if (w >= Breakpoints.mobile) return 900;
    return 1400;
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
                    child: SmartImage(
                        url: BrandImages.heroNabawiFullBleed),
                  ),
                ),
              ),
            ),
          // Scrim: keeps the headline legible over the photo.
          //
          // Reported as "the hero section is very blurry". It is not
          // blurry — the photograph is sharp, and at this point it was
          // simply not visible. Compositing what was actually stacked
          // over it, at the brightest point of the frame:
          //
          //   horizontal scrim  0.57      vertical scrim   0.11
          //   CinematicGrade    0.52      vignette         0.09
          //   → about 17% of the photograph survived to the screen
          //
          // Seventeen percent of a photograph is a smudge, and a smudge
          // is what "blurry" describes. Every one of those layers was
          // added for a real reason and each was reasonable alone; the
          // total was never measured.
          //
          // So the scrims now do only their actual job — hold the copy
          // column, which ends around 58% of the width — and let go of
          // the right side, where the minarets are and where nothing but
          // the QuickPlan card (which carries its own ground) sits.
          // tool/audit/hero.mjs measures both halves of the trade.
          if (_on('s')) ...[
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      AppColors.ink950.withValues(alpha: 0.84),
                      AppColors.ink900.withValues(alpha: 0.66),
                      AppColors.ink900.withValues(alpha: 0.08),
                    ],
                    stops: const [0.0, 0.50, 1.0],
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
                      AppColors.ink950.withValues(alpha: 0.40),
                      Colors.transparent,
                      AppColors.ink950.withValues(alpha: 0.30),
                    ],
                    stops: const [0.0, 0.35, 1.0],
                  ),
                ),
              ),
            ),
          ],
          // ── Depth planes ────────────────────────────────────────────
          // Only the hero COPY used to drift on scroll, which means
          // nothing moved relative to anything else and the scene had no
          // depth — a flat picture sliding under a flat picture.
          //
          // Each layer now scrolls at its own rate: the pattern is
          // furthest away and barely moves, the graded pools sit mid-
          // ground, the copy is nearest and lags most (its own
          // ScrollDrift below). Parallax between planes is what the eye
          // actually reads as three-dimensional, and unlike the hover
          // tilt it is visible on a phone and without a pointer.
          //
          // fadeDistance is set far beyond the hero's height so the
          // background planes translate without fading; the fade belongs
          // to the copy, which should hand over to the content below.
          if (_on('s'))
            const Positioned.fill(
              child: ScrollDrift(
                factor: 0.10,
                fadeDistance: 100000,
                // Intensity and grain are now passed rather than left at
                // their defaults, which is what CinematicGrade's own doc
                // asks for: "Bands that carry photography want less,
                // because the photograph is already doing the tonal
                // work." The hero is the one band that carries a
                // photograph and it was the one place running the full
                // 1.0 — a near-opaque indigo field over a picture nobody
                // could see. The grain goes with it: film grain is what
                // stops a flat gradient banding, and a photograph does
                // not band. Laid over one it is just dirt on the lens.
                child: CinematicGrade(
                  light: GradeLight.upperLeft,
                  intensity: 0.42,
                  grain: 0.026,
                ),
              ),
            ),
          if (_on('g'))
            const Positioned.fill(
              child: ScrollDrift(
                factor: 0.04,
                fadeDistance: 100000,
                // Halved. The lattice is a ground for the bands that have
                // no photograph; printed over the minarets it read as a
                // texture on the glass rather than as depth behind it.
                child: GeometricPattern(opacity: 0.018),
              ),
            ),
          // Living light: two ambient glows drifting on slow, offset
          // loops behind the headline — depth you feel, not motion you
          // watch. Static on mobile / reduced motion.
          if (_on('s')) ...[
            const Positioned(
              left: -140,
              top: -60,
              child: DriftingGlow(
                size: 640,
                color: AppColors.gold400,
                opacity: 0.16,
              ),
            ),
            const Positioned(
              right: -180,
              bottom: -160,
              child: DriftingGlow(
                size: 520,
                color: AppColors.gold500,
                opacity: 0.10,
                period: Duration(seconds: 23),
                phase: 2.6,
              ),
            ),
          ],
          Padding(
            padding: EdgeInsets.only(
                top: (mobile ? 72 : 128) + 64,
                bottom: mobile ? 72 : 128),
            child: ContentContainer(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Scroll-linked depth: the hero copy lags behind the
                  // page and fades as you scroll into the content.
                  Expanded(
                      child: ScrollDrift(child: _heroContent(context))),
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
                  // The hero's kicker pill is gone, for the same reason
                  // the 23 section eyebrows went: it is a label above a
                  // headline that already says it, and a bordered pill
                  // at the top of a composition is the most template-ish
                  // shape a hero can open with. The tagline survives —
                  // it is in the footer, the schema and the <title>.
                  //
                  // An editorial hero opens on the headline. Nothing
                  // above it earns the position — including the spacer
                  // that used to sit under the pill, which would now
                  // just push the copy off the vertical centre it
                  // shares with the quick-plan card beside it.
                  //
                  // Film-title entrance: each headline line rises out
                  // of its own mask on a stepped delay.
                  // The headline is split across two Texts so the second
                  // half can carry the gold gradient. Collapsing them
                  // into one heading node keeps it a single h1 instead
                  // of two unrelated fragments — the line break is a
                  // typographic choice, not a semantic one.
                  Semantics(
                    headingLevel: 1,
                    label: titleLines.join(' '),
                    excludeSemantics: true,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RiseReveal(
                            delay: const Duration(milliseconds: 140),
                            child: Text(titleLines.first, style: titleStyle),
                          ),
                          if (titleLines.length > 1)
                            RiseReveal(
                              delay: const Duration(milliseconds: 280),
                              child: GradientText(
                                titleLines.sublist(1).join(' '),
                                style: titleStyle,
                              ),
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
                  const SizedBox(height: AppSpace.md),
                  // "Is anyone actually there right now?" — the question
                  // behind every abandoned enquiry, answered live.
                  const Reveal(
                    play: true,
                    delay: Duration(milliseconds: 760),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SupportStatusPill(),
                    ),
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

class _WhyUsBand extends ConsumerWidget {
  const _WhyUsBand();

  /// The lead claim, carried at full weight.
  ///
  /// Four equal cards said all four things equally, which means the band
  /// said nothing in particular. Hierarchy is the argument: this is the
  /// one that actually separates a travel agency from a booking site, and
  /// it is verifiable — anyone can message the number and see.
  ///
  /// Deliberately NOT "Licensed Company". That claim is the one flagged
  /// in docs/COMPLIANCE.md as needing a licence number behind it.
  /// PREMISE CHANGE 2026-11-09 (owner, 06:22 PKT): the owner confirmed
  /// the company IS government-registered, so the supporting point
  /// below now reads the confirmed status "Government Registered"
  /// (AppConstants.trustRegistered — no number, no department).
  /// The "licensed" claim itself stays removed: restore it only as a
  /// verifiable "DTS Licence #`<number>`" via
  /// lib/core/constants/credentials.dart when the real number arrives.
  static const _lead = (
    Icons.support_agent,
    '24/7 human support',
    'A real person answers your WhatsApp, day or night — not a bot, not '
        'a ticket queue, and not office hours in a timezone you do not '
        'live in. It is the whole reason to use an agency instead of a '
        'booking site.'
  );

  static const _points = [
    (
      Icons.verified_outlined,
      AppConstants.trustRegistered,
      'A registered company — accountable and insurable.'
    ),
    (
      Icons.price_check,
      'Transparent pricing',
      'The price we quote is the price you pay.'
    ),
    (
      Icons.groups_outlined,
      'Trusted by families',
      'Our travelers return — and bring their families.'
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: AppColors.inkGradient,
        // This band now butts directly against the dark ProcessTimeline
        // above it. A hairline keeps the seam legible — without it the
        // two gradients merge into one undifferentiated dark mass and
        // the sections stop reading as separate chapters.
        border: Border(top: BorderSide(color: AppColors.lineOnDark)),
      ),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.section - 16),
      child: Stack(
        children: [
          // Desktop only: at opacity 0.04 UNDER the grade the lattice is
          // invisible on a phone screen, but it is still a full-band
          // texture the GPU alpha-blends — pure fill-rate cost on the
          // devices with the least of it.
          if (!context.isMobile)
            const Positioned.fill(
                child: GeometricPattern(opacity: 0.04, cell: 110)),
          // Replaces a fixed Spotlight plus a GrainOverlay that has been
          // a no-op since July. One graded field with the split-tone and
          // real grain does what both were meant to.
          const Positioned.fill(
            child: CinematicGrade(light: GradeLight.upperLeft),
          ),
          // A second, live pool that tracks the cursor across the band.
          // The fixed Spotlight above sets the composition; this one
          // makes the surface respond, so the dark section stops being
          // a backdrop and starts being a room you are moving through.
          const Positioned.fill(
            child: CursorSpotlight(opacity: 0.10, child: SizedBox.expand()),
          ),
          ContentContainer(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SectionHeader(
                    eyebrow: L.t(lang, 'home.why.eyebrow'),
                    title: L.t(lang, 'home.why.title'),
                    onDark: true,
                  ),
                ),
                const SizedBox(height: AppSpace.xl + 8),
                // Asymmetric on purpose. Four identical centred cards
                // gave every claim the same weight, so the band asserted
                // nothing — the reader had no way to know which of the
                // four was the actual argument. One lead at full size,
                // three supporting beside it.
                LayoutBuilder(builder: (context, c) {
                  final wide = c.maxWidth >= 900;
                  final lead = _LeadPoint(point: _lead, wide: wide);
                  final rest = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, p) in _points.indexed) ...[
                        if (i > 0) const SizedBox(height: AppSpace.lg),
                        _SupportPoint(point: p),
                      ],
                    ],
                  );
                  if (!wide) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        lead,
                        const SizedBox(height: AppSpace.xl),
                        rest,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: lead),
                      const SizedBox(width: AppSpace.xxl),
                      Expanded(flex: 4, child: rest),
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

/// The band's argument, at full weight.
class _LeadPoint extends StatelessWidget {
  const _LeadPoint({required this.point, required this.wide});

  final (IconData, String, String) point;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final (icon, title, text) = point;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.gold500.withValues(alpha: 0.16),
            border:
                Border.all(color: AppColors.gold400.withValues(alpha: 0.6)),
            boxShadow: AppShadows.goldGlow,
          ),
          child: Icon(icon, color: AppColors.gold300, size: 34),
        ),
        const SizedBox(height: AppSpace.lg),
        Text(title,
            style: AppType.h2(color: Colors.white)
                .copyWith(fontSize: wide ? 30 : 24, height: 1.1)),
        const SizedBox(height: AppSpace.sm + 4),
        Text(text,
            style: AppType.body(color: AppColors.textOnDarkMuted)
                .copyWith(height: 1.65)),
      ],
    );
  }
}

/// Everything the lead is not. Compact rows rather than cards, so they
/// read as support for the claim above rather than three rivals to it.
class _SupportPoint extends StatelessWidget {
  const _SupportPoint({required this.point});

  final (IconData, String, String) point;

  @override
  Widget build(BuildContext context) {
    final (icon, title, text) = point;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, color: AppColors.gold400, size: 21),
        ),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title,
                  style: AppType.h3(color: Colors.white)
                      .copyWith(fontSize: 15.5)),
              const SizedBox(height: 3),
              Text(text,
                  style:
                      AppType.bodySmall(color: AppColors.textOnDarkFaint)),
            ],
          ),
        ),
      ],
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
      decoration: const BoxDecoration(
        gradient: AppColors.bandGradient,
        border: Border(
          top: BorderSide(color: AppColors.ink300, width: 1.2),
          bottom: BorderSide(color: AppColors.ink300, width: 1.2),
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
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: AppSpace.sm + 4,
            spacing: AppSpace.md,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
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
              // Public review submission — approved in admin before it
              // appears here.
              const ShareJourneyButton(),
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
          // Ambient light drifting behind the closing message — the
          // panel stays alive while the user decides.
          const Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(AppRadius.xl)),
              child: Stack(
                children: [
                  Positioned(
                    right: -130,
                    top: -150,
                    child: DriftingGlow(
                      size: 480,
                      color: AppColors.gold400,
                      opacity: 0.13,
                      period: Duration(seconds: 21),
                      phase: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
                vertical: AppSpace.xxl + 8, horizontal: AppSpace.xl),
            child: Column(
              children: [
                Semantics(
                  headingLevel: 2,
                  child: Text(L.t(lang, 'home.cta.title'),
                      textAlign: TextAlign.center,
                      style: AppType.h1(color: Colors.white)
                          .copyWith(fontSize: 34)),
                ),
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
                      // 2026-11-09 (owner): registration status confirmed —
                      // this chip now reads "Government Registered" (no
                      // number). The "licensed" claim stays removed pending
                      // a real DTS number (credentials.dart).
                      (Icons.verified_outlined, AppConstants.trustRegistered),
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
