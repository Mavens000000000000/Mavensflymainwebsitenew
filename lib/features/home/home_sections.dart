import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/currency/app_currency.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/i18n/app_lang.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/brand_images.dart';
import '../../core/widgets/cinematic_grade.dart';
import '../../core/widgets/animated_counter.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/geometric_pattern.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/install_app_button.dart';
import '../../core/widgets/marquee.dart';
import '../../core/widgets/parallax.dart';
import '../../core/widgets/premium_details.dart';
import '../../core/widgets/reveal.dart';
import '../../core/widgets/smart_image.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';
import '../../data/cms_providers.dart';
import '../../data/models/cms_models.dart';
import '../../data/content/content_models.dart';
import '../../data/content/destinations_data.dart';
import '../../data/content/info_pages_data.dart';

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

  /// Whether the list actually overflows its viewport.
  ///
  /// The homepage currently shows two featured packages in a 1200px
  /// container that fits three, so maxScrollExtent is zero and both
  /// chevrons were live controls that did nothing when pressed. A
  /// control that cannot act is worse than an absent one — it reads as
  /// broken rather than as finished.
  bool _scrollable = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_sync);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  void _sync() {
    if (!mounted || !_controller.hasClients) return;
    if (!_controller.position.hasContentDimensions) return;
    final can = _controller.position.maxScrollExtent > 1;
    if (can != _scrollable) setState(() => _scrollable = can);
  }

  @override
  void dispose() {
    _controller.removeListener(_sync);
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // The chevrons sit ABOVE the list now, not on top of it.
        //
        // They were 44px discs pinned to the left and right edges of a
        // Stack wrapping the list. With a full row of cards that is the
        // familiar streaming-service pattern; with a container wider
        // than its contents, the left disc landed squarely on the first
        // card and covered its description — "premium comfort" rendered
        // as "premium omfort" with the chevron sitting on the C. The
        // same collision was fixed for phones by hiding them; it was
        // still happening at 1440px, where the cards do not fill the
        // row.
        //
        // Above and right-aligned, they can never cover content at any
        // width, which is why editorial carousels put them there.
        if (_scrollable) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _arrow(Icons.chevron_left, 'Previous packages',
                  () => _by(-380)),
              const SizedBox(width: AppSpace.sm + 2),
              _arrow(Icons.chevron_right, 'Next packages', () => _by(380)),
            ],
          ),
          const SizedBox(height: AppSpace.md),
        ],
        SizedBox(
          // Tall enough for cards that now carry inclusions + hotel chips.
          height: 560,
          child: LayoutBuilder(builder: (context, c) {
            // Two featured packages in a 1200px band left roughly 490px
            // of nothing to the right of the second card. The section
            // read as a three-column grid missing its third column —
            // broken rather than short — and the emptiness is the first
            // thing the eye lands on after the headline.
            //
            // When the cards fit, lay them out as a centred row and let
            // them take some of the slack, capped so two cards do not
            // inflate into slabs. Only when they genuinely overflow does
            // this stay a scrolling carousel with its chevrons.
            const gap = AppSpace.lg;
            final n = widget.children.length;
            final needed = n * _cardWidth + (n - 1) * gap;
            if (n > 0 && needed <= c.maxWidth) {
              final grown =
                  ((c.maxWidth - (n - 1) * gap) / n).clamp(_cardWidth, 420.0);
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < n; i++) ...[
                    if (i > 0) const SizedBox(width: gap),
                    SizedBox(width: grown, child: widget.children[i]),
                  ],
                ],
              );
            }
            return NotificationListener<ScrollMetricsNotification>(
            // Fires when the viewport or content size changes — a resize,
            // a late-arriving CMS list — so the chevrons appear and
            // disappear with the actual overflow rather than with
            // whatever was true on first layout.
            onNotification: (_) {
              WidgetsBinding.instance
                  .addPostFrameCallback((_) => _sync());
              return false;
            },
            child: ListView.separated(
              controller: _controller,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              itemCount: widget.children.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpace.lg),
              itemBuilder: (context, i) =>
                  SizedBox(width: _cardWidth, child: widget.children[i]),
            ),
            );
          }),
        ),
      ],
    );
  }

  /// Card width in the scrolling state, and the floor when they grow.
  static const _cardWidth = 344.0;

  // The label is a parameter rather than derived from the icon: a
  // chevron is the whole of the visual, so without one these announced
  // as two unnamed buttons flanking the carousel.
  Widget _arrow(IconData icon, String label, VoidCallback onTap) => Material(
        shape: const CircleBorder(),
        color: Colors.white,
        elevation: 4,
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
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
        ),
      );
}

/// Trust badges under the hero CTAs: an overlapping traveler-avatar
/// cluster with the star rating (universal social-proof pattern of
/// top-tier travel sites), then the hard credentials.
class HeroTrustStrip extends StatelessWidget {
  const HeroTrustStrip({super.key});

  static const _items = [
    (Icons.verified_outlined, 'Licensed Pvt Ltd'),
    (Icons.support_agent, '24/7 human support'),
  ];

  // (initials, fill) — abstract travelers, no real identities implied.
  static const _avatars = [
    ('AR', AppColors.ink500),
    ('FS', AppColors.gold600),
    ('UK', AppColors.ink700),
    ('MB', AppColors.gold700),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpace.lg,
      runSpacing: AppSpace.sm + 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 34.0 + (_avatars.length - 1) * 22.0,
              height: 34,
              child: Stack(
                children: [
                  for (final (i, (initials, fill)) in _avatars.indexed)
                    Positioned(
                      left: i * 22.0,
                      child: Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: fill,
                          border: Border.all(
                              color: AppColors.ink950, width: 2),
                        ),
                        child: Text(initials,
                            style: AppType.button().copyWith(
                                fontSize: 10.5, color: Colors.white)),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 5; i++)
                      const Icon(Icons.star_rounded,
                          size: 14, color: AppColors.gold300),
                    const SizedBox(width: 5),
                    Text('4.9',
                        style: AppType.button().copyWith(
                            fontSize: 12.5, color: Colors.white)),
                  ],
                ),
                Text('1,200+ pilgrims & travelers served',
                    style: AppType.bodySmall(
                            color: AppColors.textOnDarkFaint)
                        .copyWith(fontSize: 11.5)),
              ],
            ),
          ],
        ),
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
          for (final d in destinations) _MarqueeDestination(d),
        ],
      ),
    );
  }
}

/// One destination in the drifting strip.
///
/// Stateful only so it can draw its own focus ring. These are twenty
/// real links and therefore twenty real tab stops, and they used to
/// take focus with nothing visible happening — on a dark band, with no
/// ink splash reaching through, a keyboard user had no way to tell
/// which one they were on, or that they were in the strip at all.
class _MarqueeDestination extends StatefulWidget {
  const _MarqueeDestination(this.d);

  final Destination d;

  @override
  State<_MarqueeDestination> createState() => _MarqueeDestinationState();
}

class _MarqueeDestinationState extends State<_MarqueeDestination> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.go('/destinations/${widget.d.slug}'),
      onFocusChange: (v) => setState(() => _focused = v),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: AnimatedContainer(
        duration: AppMotion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: _focused ? AppColors.ink700 : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: _focused ? AppColors.gold400 : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.location_on_outlined,
                size: 14,
                color: _focused ? AppColors.gold300 : AppColors.gold400),
            const SizedBox(width: 6),
            Text(widget.d.name,
                style: AppType.eyebrow(
                        color: _focused
                            ? AppColors.textOnDark
                            : AppColors.textOnDarkMuted)
                    .copyWith(fontSize: 11, letterSpacing: 2)),
          ],
        ),
      ),
    );
  }
}

/// Cinematic statistics band — full-bleed photography under a deep
/// scrim with large gold counters. The visual anchor of the mid-page.
/// The evidence band — and deliberately NOT four big numbers in a row.
///
/// It was: 1,200+ / 25+ / 66 / 24/7, each above a gold dash and a small
/// uppercase label. That is the hero-metric template, the most-copied
/// block on any B2B page, and it has a specific failure: four figures
/// given equal weight and no grammar between them read as a scoreboard,
/// so the visitor takes in the shape of the section and none of its
/// content. It also has to shout — 48px digits — to compensate.
///
/// The same four facts as one sentence do the opposite. They are now
/// claims a person makes about their own company, in order, with the
/// figures carrying the emphasis and the words carrying the meaning.
/// Nothing was dropped, invented or softened; the numbers are identical
/// and the count-up survives on the two that can honestly animate.
class StatsBand extends StatelessWidget {
  const StatsBand({super.key});

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.sizeOf(context).width < 760;
    return SizedBox(
      width: double.infinity,
      child: Stack(
        children: [
          const Positioned.fill(
              child: Parallax(
                  child: SmartImage(url: BrandImages.bannerSheikhZayed))),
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
          // The photograph already carries most of the tone here, so the
          // grade runs at reduced intensity — enough for the split-tone
          // and the grain, not enough to flatten the image underneath.
          const Positioned.fill(
            child: CinematicGrade(
                light: GradeLight.upperLeft, intensity: 0.55, grain: 0.045),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
                vertical: mobile ? AppSpace.xl + 8 : AppSpace.section - 16),
            child: ContentContainer(
              child: ConstrainedBox(
                // Held to a reading measure. A sentence set at display
                // size across a 1200px band is a banner, not a sentence.
                constraints: const BoxConstraints(maxWidth: 940),
                child: _StatSentence(mobile: mobile),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatSentence extends StatelessWidget {
  const _StatSentence({required this.mobile});

  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final prose = AppType.h2(color: AppColors.textOnDarkMuted).copyWith(
      fontSize: mobile ? 21 : 31,
      height: 1.5,
      fontWeight: FontWeight.w600,
      letterSpacing: mobile ? -0.2 : -0.4,
    );
    // The figures sit a step up in size and in the accent, so they are
    // the thing you take away — but they sit ON the baseline of the
    // sentence, which is what stops this being a scoreboard again.
    final figure = AppType.price(color: AppColors.gold300).copyWith(
      fontSize: mobile ? 27 : 40,
      height: 1.0,
      letterSpacing: -1,
    );

    // A counting figure has to be a WidgetSpan to live inside running
    // text. Baseline alignment (not middle) is what keeps it sitting on
    // the sentence's own baseline despite being 9pt taller.
    InlineSpan count(int value, String suffix) => WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: AnimatedCounter(
              value: value, suffix: suffix, style: figure),
        );
    TextSpan word(String t) => TextSpan(text: t, style: prose);

    return Text.rich(
      TextSpan(
        children: [
          word('We have served '),
          count(1200, '+'),
          word(' pilgrims and travellers to '),
          count(25, '+'),
          word(' destinations, written '),
          count(66, ''),
          word(' pages of guidance, and kept a desk that answers '),
          // "24/7" must never count up — a screenshot taken mid-
          // animation reads "23/7" and looks fake.
          TextSpan(text: '24/7', style: figure),
          word('.'),
        ],
      ),
    );
  }
}

/// Four-step journey timeline with a connecting gold thread.
/// A numbered stop on the process rail.
class _StepMarker extends StatelessWidget {
  const _StepMarker({required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppColors.goldGradient,
        boxShadow: AppShadows.goldGlow,
      ),
      alignment: Alignment.center,
      child: Text('${index + 1}',
          style: AppType.button().copyWith(
              fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
    );
  }
}

/// The line between stops. Fades out toward the next marker so the rail
/// reads as travel rather than as a table border.
class _Rail extends StatelessWidget {
  const _Rail({this.vertical = false});
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final gradient = LinearGradient(
      begin: vertical ? Alignment.topCenter : Alignment.centerLeft,
      end: vertical ? Alignment.bottomCenter : Alignment.centerRight,
      colors: [
        AppColors.gold400.withValues(alpha: 0.55),
        AppColors.gold400.withValues(alpha: 0.10),
      ],
    );
    return Padding(
      padding: vertical
          ? const EdgeInsets.symmetric(vertical: 6)
          : const EdgeInsets.symmetric(horizontal: 10),
      child: SizedBox(
        width: vertical ? 2 : null,
        height: vertical ? null : 2,
        child: DecoratedBox(decoration: BoxDecoration(gradient: gradient)),
      ),
    );
  }
}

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
              child: Parallax(
                  child: SmartImage(url: BrandImages.bannerWing))),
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
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SectionHeader(
                      eyebrow: L.t(lang, 'home.process.eyebrow'),
                      title: L.t(lang, 'home.process.title'),
                      onDark: true,
                    ),
                  ),
                  const SizedBox(height: AppSpace.xl + 8),
                  // An actual timeline.
                  //
                  // This widget was named ProcessTimeline and rendered as
                  // four disconnected cards in a Wrap — nothing joined
                  // step one to step two, so a sequence was drawn as a
                  // grid and read as four unrelated services. The rail
                  // through the markers is the difference between "these
                  // are the things we do" and "this is the order it
                  // happens in", which is the only reason the section
                  // exists.
                  LayoutBuilder(builder: (context, c) {
                    final wide = c.maxWidth >= 900;
                    if (!wide) {
                      // On a phone the rail runs vertically down the
                      // left, which is how a sequence reads in a column.
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final (i, step) in _steps.indexed)
                            Reveal(
                              delay: Duration(milliseconds: i * 90),
                              offset: 18,
                              child: IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Column(
                                      children: [
                                        _StepMarker(index: i),
                                        if (i != _steps.length - 1)
                                          const Expanded(
                                              child: _Rail(vertical: true)),
                                      ],
                                    ),
                                    const SizedBox(width: AppSpace.md),
                                    Expanded(
                                      child: Padding(
                                        padding: EdgeInsets.only(
                                            bottom: i == _steps.length - 1
                                                ? 0
                                                : AppSpace.lg),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(step.$2,
                                                style: AppType.h3(
                                                        color: Colors.white)
                                                    .copyWith(fontSize: 16)),
                                            const SizedBox(height: 5),
                                            Text(step.$3,
                                                style: AppType.bodySmall(
                                                    color: AppColors
                                                        .textOnDarkMuted)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (i, step) in _steps.indexed)
                          Expanded(
                            child: Reveal(
                              delay: Duration(milliseconds: i * 110),
                              offset: 22,
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      _StepMarker(index: i),
                                      // The rail stops at the last
                                      // marker; a line running off the
                                      // final step implies a fifth.
                                      if (i != _steps.length - 1)
                                        const Expanded(child: _Rail()),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpace.lg),
                                  Padding(
                                    padding: const EdgeInsets.only(
                                        right: AppSpace.lg),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(step.$2,
                                            style: AppType.h3(
                                                    color: Colors.white)
                                                .copyWith(fontSize: 16.5)),
                                        const SizedBox(height: 6),
                                        Text(step.$3,
                                            style: AppType.bodySmall(
                                                color: AppColors
                                                    .textOnDarkMuted)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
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
          // This line is not a kicker — it is the only text in the
          // section, which makes it the section's heading. It was set
          // as 12px uppercase tracked micro-type, which is the styling
          // of a label under something, and it emitted no heading node
          // at all, so the document outline skipped straight from the
          // testimonials to the app band. Set as what it is.
          Semantics(
            headingLevel: 2,
            child: Text(
              L.t(lang, 'home.partners'),
              textAlign: TextAlign.center,
              style: AppType.h3(color: AppColors.textPrimary)
                  .copyWith(fontSize: 20),
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          // Framed logo panel: a crisp white card with a firm border so
          // the partner marks sit on a sharp, deliberate surface instead
          // of floating on faint hairlines.
          Container(
            padding: const EdgeInsets.symmetric(
                vertical: AppSpace.lg, horizontal: AppSpace.lg),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: AppColors.ink200, width: 1.2),
              boxShadow: AppShadows.rest,
            ),
            child: Wrap(
              spacing: AppSpace.xl + 8,
              runSpacing: AppSpace.lg,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final a in airlines) _AirlineMark(airline: a),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One partner mark: the admin-uploaded logo at a small fixed height,
/// or a refined typographic wordmark until a logo exists. Rendered
/// muted; hover restores full ink — the classic "trusted by" treatment.
class _AirlineMark extends StatefulWidget {
  const _AirlineMark({required this.airline});

  final Airline airline;

  @override
  State<_AirlineMark> createState() => _AirlineMarkState();
}

class _AirlineMarkState extends State<_AirlineMark> {
  bool _hovered = false;

  Uint8List? get _logoBytes {
    final data = widget.airline.logoData;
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
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.basic,
      child: AnimatedOpacity(
        duration: AppMotion.fast,
        // Resting marks stay strong (owner: no dim sections) — hover
        // only adds the final snap to full ink.
        opacity: _hovered ? 1 : .85,
        child: logo != null
            // Admin-uploaded logo takes precedence…
            ? Image.memory(logo,
                height: 30,
                fit: BoxFit.contain,
                gaplessPlayback: true)
            // …then the real airline mark bundled with the app…
            : widget.airline.logoAsset != null
                ? Image.asset(widget.airline.logoAsset!,
                    height: 30, fit: BoxFit.contain)
                // …and a refined wordmark until either exists.
                : Text(widget.airline.name.toUpperCase(),
                    style: AppType.h3(color: AppColors.ink800)
                        .copyWith(
                            fontSize: 13,
                            letterSpacing: 3,
                            fontWeight: FontWeight.w700)),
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
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  side: const BorderSide(
                      color: AppColors.ink200, width: 1.2),
                ),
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
  // hero is the master switchboard. That directive is kept: every link
  // below still exists. What changed is their WEIGHT.
  //
  // Fourteen pills at the same visual strength as "Explore Umrah
  // Packages" gave the hero fourteen competing focal points, directly
  // under a booking hub that already offers Umrah/Flights/Hotels/Visas/
  // Tours and a nav that offers most of the rest. Nothing led, so the
  // eye had nowhere to go. They are now a labelled, deliberately quiet
  // utility rail underneath the primary actions — full coverage, clearly
  // secondary.
  static const _chips = [
    ('Umrah', '/umrah-packages', Icons.mosque_outlined),
    ('Hajj', '/hajj-packages', Icons.brightness_2_outlined),
    ('Umrah Visa', '/umrah-visa-assistance', Icons.how_to_reg_outlined),
    ('Tours', '/tours', Icons.travel_explore_outlined),
    ('Visas', '/visas', Icons.approval_outlined),
    ('Hotels', '/hotels', Icons.hotel_outlined),
    ('Air Tickets', '/flights', Icons.flight_takeoff),
    ('Group Tickets', '/group-tickets', Icons.airplane_ticket_outlined),
    ('Transport', '/transport', Icons.airport_shuttle_outlined),
    ('Destinations', '/destinations', Icons.public),
    ('Guides', '/guides', Icons.menu_book_outlined),
    ('Rates & Services', '/services', Icons.grid_view_rounded),
    ('Reviews', '/reviews', Icons.star_border_rounded),
    ('Travel Assistant', '/travel-assistant', Icons.support_agent),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A label turns an undifferentiated pill wall into a named
        // section the eye can skip until it wants it.
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 18,
              height: 1.5,
              color: AppColors.gold400.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 8),
            Text('EVERYTHING WE DO',
                style: AppType.eyebrow(color: AppColors.textOnDarkFaint)
                    .copyWith(fontSize: 9.5, letterSpacing: 2.2)),
          ],
        ),
        const SizedBox(height: AppSpace.sm + 2),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final (label, path, icon) in _chips)
              _HeroChip(label: label, path: path, icon: icon),
          ],
        ),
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
      child: Semantics(
        button: true,
        label: widget.label,
        excludeSemantics: true,
        child: GestureDetector(
        onTap: () => context.go(widget.path),
        child: AnimatedContainer(
          duration: AppMotion.fast,
          // Tighter than before (was 14/9). These are a utility rail, not
          // calls to action — the primary buttons above them keep their
          // size, and the difference in weight is what restores the
          // hierarchy the hero had lost.
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            // At rest these are close to invisible — a hairline on the
            // ink ground. They come forward on hover, which is the only
            // moment they need to.
            color: _hovered
                ? AppColors.gold500.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
                color: _hovered
                    ? AppColors.gold400
                    : Colors.white.withValues(alpha: 0.14)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon,
                  size: 13,
                  color: _hovered
                      ? AppColors.gold300
                      : AppColors.textOnDarkFaint),
              const SizedBox(width: 6),
              Text(widget.label,
                  style: AppType.button().copyWith(
                      fontSize: 12,
                      color: _hovered
                          ? Colors.white
                          : AppColors.textOnDarkFaint)),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

/// Editorial destination showcase: one large feature card beside a
/// stacked pair, then a trio row. A deliberately asymmetric layout
/// family no other section on the page uses. Cards zoom their photo on
/// hover and deep-link into the destination guides.
class DestinationShowcase extends StatelessWidget {
  const DestinationShowcase({super.key});

  static const _feature = 'makkah';
  static const _stacked = ['madinah', 'istanbul'];
  static const _row = ['dubai', 'baku', 'paris'];

  static Destination? _find(String slug) {
    for (final d in destinations) {
      if (d.slug == slug) return d;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final feature = _find(_feature);
    final stacked =
        _stacked.map(_find).whereType<Destination>().toList(growable: false);
    final row =
        _row.map(_find).whereType<Destination>().toList(growable: false);
    if (feature == null) return const SizedBox.shrink();
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth >= 760;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: SectionHeader(
                    eyebrow: 'Destinations',
                    title: 'Where Will We Take You Next?',
                    subtitle: 'From the Haramain to the Bosphorus: guides, '
                        'visas and packages for every route we fly.',
                  ),
                ),
                if (wide)
                  Padding(
                    padding: const EdgeInsets.only(
                        left: AppSpace.lg, bottom: 4),
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/destinations'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink800,
                        side: const BorderSide(
                            color: AppColors.ink300, width: 1.2),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 15),
                      ),
                      icon: const Icon(Icons.public, size: 17),
                      label: const Text('All destinations'),
                    ),
                  ),
              ],
            );
          }),
          const SizedBox(height: AppSpace.xl),
          LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth >= 960;
            if (!wide) {
              return Column(children: [
                for (final d in [feature, ...stacked, ...row])
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.md),
                    child:
                        _DestinationCard(destination: d, height: 210),
                  ),
              ]);
            }
            return Column(children: [
              SizedBox(
                height: 420,
                child: Row(children: [
                  Expanded(
                    flex: 3,
                    child: _DestinationCard(
                        destination: feature,
                        height: 420,
                        featured: true),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    flex: 2,
                    child: Column(children: [
                      Expanded(
                          child: _DestinationCard(
                              destination: stacked[0], height: 202)),
                      const SizedBox(height: AppSpace.md),
                      Expanded(
                          child: _DestinationCard(
                              destination: stacked[1], height: 202)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: AppSpace.md),
              Row(children: [
                for (final (i, d) in row.indexed) ...[
                  if (i > 0) const SizedBox(width: AppSpace.md),
                  Expanded(
                      child:
                          _DestinationCard(destination: d, height: 236)),
                ],
              ]),
            ]);
          }),
          const SizedBox(height: AppSpace.lg),
          // Mobile gets the "all destinations" action below the grid.
          LayoutBuilder(builder: (context, constraints) {
            if (constraints.maxWidth >= 760) {
              return const SizedBox.shrink();
            }
            return Center(
              child: OutlinedButton.icon(
                onPressed: () => context.go('/destinations'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink800,
                  side: const BorderSide(
                      color: AppColors.ink300, width: 1.2),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 15),
                ),
                icon: const Icon(Icons.public, size: 17),
                label: const Text('All destinations'),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _DestinationCard extends StatefulWidget {
  const _DestinationCard({
    required this.destination,
    required this.height,
    this.featured = false,
  });

  final Destination destination;
  final double height;
  final bool featured;

  @override
  State<_DestinationCard> createState() => _DestinationCardState();
}

class _DestinationCardState extends State<_DestinationCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.destination;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => context.go('/destinations/${d.slug}'),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Slow photographic zoom on hover; scale is GPU-cheap.
                AnimatedScale(
                  scale: _hovered ? 1.06 : 1.0,
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  child: d.imageUrl != null
                      ? SmartImage(url: d.imageUrl!)
                      : const DecoratedBox(
                          decoration: BoxDecoration(
                              gradient: AppColors.inkGradient)),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.35, 1.0],
                      colors: [
                        AppColors.ink950.withValues(alpha: 0.04),
                        AppColors.ink950
                            .withValues(alpha: _hovered ? 0.86 : 0.74),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: AppSpace.md + 2,
                  right: AppSpace.md + 2,
                  bottom: AppSpace.md,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.country.toUpperCase(),
                          style: AppType.eyebrow(
                                  color: AppColors.gold300)
                              .copyWith(
                                  fontSize: 10, letterSpacing: 2.2)),
                      const SizedBox(height: 4),
                      Text(d.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: (widget.featured
                                  ? AppType.h2(color: Colors.white)
                                  : AppType.h3(color: Colors.white)
                                      .copyWith(fontSize: 19))
                              .copyWith(height: 1.15)),
                      const SizedBox(height: 3),
                      Text(d.tagline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodySmall(
                                  color: AppColors.textOnDarkFaint)
                              .copyWith(fontSize: 12.5)),
                    ],
                  ),
                ),
                // Corner action chip surfaces on hover (always visible
                // on touch devices via the whole-card tap target).
                Positioned(
                  top: AppSpace.md,
                  right: AppSpace.md,
                  child: AnimatedOpacity(
                    duration: AppMotion.fast,
                    opacity: _hovered ? 1 : 0,
                    child: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                      ),
                      child: const Icon(Icons.north_east,
                          size: 16, color: AppColors.ink800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "One MavensFly, every screen" band: the same account and live rates
/// on the web app today and the Android/iOS apps. The device preview is
/// a genuine miniature of this very landing page built from the same
/// design tokens, not a fake screenshot.
class AppEverywhereBand extends StatelessWidget {
  const AppEverywhereBand({super.key});

  static const _points = [
    (Icons.devices_outlined, 'Book from any device',
        'Phone, tablet or desktop. Your plan follows you.'),
    (Icons.notifications_active_outlined, 'Live rates & updates',
        'Hotel, flight and visa rates refresh in the app the moment '
            'our team publishes them.'),
    (Icons.folder_shared_outlined, 'Documents in your pocket',
        'Quotes, invoices and visa papers, one tap away when you '
            'travel.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: AppColors.inkGradient),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.section - 24),
      child: Stack(
        children: [
          const Positioned.fill(
              child: GeometricPattern(opacity: 0.04, cell: 100)),
          ContentContainer(
            child: LayoutBuilder(builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              final copy = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader(
                    eyebrow: 'Web, Android & iOS',
                    title: 'One MavensFly, Every Screen',
                    onDark: true,
                  ),
                  const SizedBox(height: AppSpace.lg),
                  for (final (icon, title, text) in _points)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: AppSpace.md + 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius:
                                  BorderRadius.circular(AppRadius.sm),
                              border: Border.all(
                                  color: AppColors.gold400
                                      .withValues(alpha: 0.4)),
                            ),
                            child: Icon(icon,
                                size: 20, color: AppColors.gold300),
                          ),
                          const SizedBox(width: AppSpace.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(title,
                                    style: AppType.h3(
                                            color: Colors.white)
                                        .copyWith(fontSize: 16)),
                                const SizedBox(height: 3),
                                Text(text,
                                    style: AppType.bodySmall(
                                        color: AppColors
                                            .textOnDarkMuted)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: AppSpace.sm),
                  Wrap(
                    spacing: AppSpace.md,
                    runSpacing: AppSpace.md,
                    children: [
                      // Real one-tap install where the browser allows
                      // it; WhatsApp app-link fallback elsewhere.
                      const InstallAppButton(),
                      OutlinedButton.icon(
                        // Was '/booking', which has never been a route:
                        // go_router handed it to errorBuilder, so the
                        // button on the homepage that says "carry on
                        // here instead of installing the app" delivered
                        // a 404. /plan is this site's own booking
                        // journey and the target the header CTA uses.
                        onPressed: () => context.go('/plan'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(
                              color: Colors.white38, width: 1.4),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 17),
                        ),
                        icon: const Icon(Icons.language, size: 18),
                        label: const Text('Continue on the Web'),
                      ),
                    ],
                  ),
                ],
              );
              if (!wide) return copy;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 3, child: copy),
                  const SizedBox(width: AppSpace.xxl),
                  const Expanded(flex: 2, child: _PhonePreview()),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// Miniature of the landing page inside a phone frame — same tokens,
/// same hierarchy, purely decorative (excluded from semantics).
class _PhonePreview extends StatelessWidget {
  const _PhonePreview();

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String label) => Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: AppColors.ink600),
              const SizedBox(height: 5),
              Text(label,
                  style: AppType.button().copyWith(
                      fontSize: 8.5, color: AppColors.ink800)),
            ],
          ),
        );

    return ExcludeSemantics(
      child: Center(
        child: Transform.rotate(
          angle: -0.035,
          child: Container(
            width: 250,
            height: 480,
            decoration: BoxDecoration(
              color: AppColors.ink950,
              borderRadius: BorderRadius.circular(38),
              border:
                  Border.all(color: const Color(0x40FFFFFF), width: 1.5),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x66030B18),
                    blurRadius: 48,
                    offset: Offset(0, 22)),
              ],
            ),
            padding: const EdgeInsets.all(9),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(29),
              child: Container(
                color: AppColors.paper,
                child: Column(
                  children: [
                    // Mini hero.
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
                      decoration: const BoxDecoration(
                          gradient: AppColors.inkGradient),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              gradient: AppColors.goldGradient,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text('Where Devotion\nMeets Destination',
                              style: AppType.h3(color: Colors.white)
                                  .copyWith(fontSize: 13, height: 1.25)),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(children: [
                              const Icon(Icons.search,
                                  size: 12, color: AppColors.ink500),
                              const SizedBox(width: 6),
                              Text('Where to?',
                                  style: AppType.bodySmall(
                                          color:
                                              AppColors.textTertiary)
                                      .copyWith(fontSize: 9.5)),
                            ]),
                          ),
                        ],
                      ),
                    ),
                    // Mini service grid.
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            Expanded(
                              child: Row(children: [
                                Expanded(
                                    child: tile(Icons.mosque_outlined,
                                        'Umrah')),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: tile(Icons.flight_takeoff,
                                        'Flights')),
                              ]),
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: Row(children: [
                                Expanded(
                                    child: tile(Icons.hotel_outlined,
                                        'Hotels')),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: tile(
                                        Icons.approval_outlined,
                                        'Visas')),
                              ]),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  vertical: 9),
                              decoration: BoxDecoration(
                                gradient: AppColors.goldGradient,
                                borderRadius:
                                    BorderRadius.circular(999),
                              ),
                              alignment: Alignment.center,
                              child: Text('WhatsApp Us',
                                  style: AppType.button().copyWith(
                                      fontSize: 9.5,
                                      color: Colors.white)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// International-readiness strip: welcomes overseas families and lets
/// them flip the whole site into their currency right here (the same
/// currencyProvider the top bar uses). One tap makes every price on
/// the page theirs — the fastest possible "this site is for me" signal.
class GlobalReachStrip extends ConsumerWidget {
  const GlobalReachStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(currencyProvider);
    return ContentContainer(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.ink200, width: 1.2),
          boxShadow: AppShadows.rest,
        ),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.xl, vertical: AppSpace.lg + 4),
        child: LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 820;
          final copy = Row(
            // Align to the first line, not the middle of the block.
            // Row centres by default, which was fine on desktop where
            // this copy is one or two lines — but at 390px the paragraph
            // wraps to six, so the globe drifted to the vertical middle
            // of the card while the heading started level with the top
            // of it. The heading read as indented around an icon that
            // was nowhere near it.
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(13),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.inkGradient,
                ),
                child: const Icon(Icons.public,
                    color: AppColors.gold300, size: 24),
              ),
              const SizedBox(width: AppSpace.md + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Planning from the UK, USA or the Gulf?',
                        style: AppType.h3().copyWith(fontSize: 17)),
                    const SizedBox(height: 3),
                    Text(
                        'We arrange Umrah and tours for overseas '
                        'families too. See every price in your '
                        'currency, and reach us on WhatsApp in any '
                        'time zone.',
                        style: AppType.bodySmall(
                            color: AppColors.textSecondary)),
                  ],
                ),
              ),
            ],
          );
          final chips = Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final c in AppCurrency.values)
                _CurrencyChip(
                  currency: c,
                  active: c == active,
                  onTap: () =>
                      ref.read(currencyProvider.notifier).set(c),
                ),
            ],
          );
          if (wide) {
            return Row(children: [
              Expanded(child: copy),
              const SizedBox(width: AppSpace.lg),
              chips,
            ]);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              copy,
              const SizedBox(height: AppSpace.md + 4),
              chips,
            ],
          );
        }),
      ),
    );
  }
}

class _CurrencyChip extends StatelessWidget {
  const _CurrencyChip(
      {required this.currency,
      required this.active,
      required this.onTap});

  final AppCurrency currency;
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
          color: active ? null : AppColors.paper,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
              color: active ? AppColors.ink800 : AppColors.line),
        ),
        child: Text(currency.code,
            style: AppType.button().copyWith(
                fontSize: 12.5,
                color: active ? Colors.white : AppColors.ink700)),
      ),
    );
  }
}

/// B2B band: the trade side of the business gets its own premium
/// moment — wholesale rates, the dedicated agents portal, and a join
/// path — so the site clearly serves both B2C families and B2B agents.
class B2bBand extends StatelessWidget {
  const B2bBand({super.key});

  static const _perks = [
    (Icons.sell_outlined, 'Wholesale net rates',
        'Umrah, tickets, hotels and visas at trade pricing.'),
    (Icons.dashboard_customize_outlined, 'Dedicated agent portal',
        'Live inventory, bookings and statements in one login.'),
    (Icons.workspace_premium_outlined, 'Priority group inventory',
        'First access to group seats and near-Haram blocks.'),
  ];

  @override
  Widget build(BuildContext context) {
    return ContentContainer(
      child: Container(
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
                borderRadius:
                    BorderRadius.all(Radius.circular(AppRadius.xl)),
                child: GeometricPattern(opacity: 0.05, cell: 90),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.xl),
              child: LayoutBuilder(builder: (context, constraints) {
                final wide = constraints.maxWidth >= 860;
                final copy = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The "FOR TRAVEL AGENTS · B2B" pill is gone. It was
                    // the last survivor of the kicker-above-a-heading
                    // lockup — the same bordered pill removed from the
                    // hero and from twenty-three section headers — and
                    // it was labelling a heading that already says who
                    // the section is for. The audience is in the words
                    // "Your Agency" and in every bullet beneath it.
                    //
                    // With the pill gone the heading can be the size a
                    // section heading is on this page. It was held down
                    // to 26px because the pill was already taking the
                    // top of the composition.
                    Text('Grow Your Agency With MavensFly',
                        style: AppType.h2(color: Colors.white)),
                    const SizedBox(height: AppSpace.md),
                    for (final (icon, title, text) in _perks)
                      Padding(
                        padding:
                            const EdgeInsets.only(bottom: AppSpace.sm + 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(icon,
                                size: 18, color: AppColors.gold300),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text.rich(
                                TextSpan(children: [
                                  TextSpan(
                                      text: '$title — ',
                                      style: AppType.bodySmall(
                                              color: Colors.white)
                                          .copyWith(
                                              fontWeight:
                                                  FontWeight.w800)),
                                  TextSpan(
                                      text: text,
                                      style: AppType.bodySmall(
                                          color: AppColors
                                              .textOnDarkMuted)),
                                ]),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
                final actions = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GoldButton(
                      label: 'Open Agents Portal',
                      icon: Icons.dashboard_outlined,
                      onPressed: () =>
                          openExternal(AppConstants.b2bPortalUrl),
                    ),
                    const SizedBox(height: AppSpace.sm + 4),
                    OutlinedButton.icon(
                      onPressed: () => openWhatsApp(
                          message:
                              'Assalam o Alaikum! I run a travel agency '
                              'and want to join the MavensFly B2B '
                              'partner program.'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(
                            color: Colors.white38, width: 1.4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 16),
                      ),
                      icon: const Icon(Icons.handshake_outlined,
                          size: 18),
                      label: const Text('Become a Partner'),
                    ),
                  ],
                );
                if (!wide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      copy,
                      const SizedBox(height: AppSpace.md),
                      actions,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(flex: 3, child: copy),
                    const SizedBox(width: AppSpace.xl),
                    SizedBox(width: 280, child: actions),
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}
