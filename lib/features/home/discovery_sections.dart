import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/depth_3d.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/reveal.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/content/city_data.dart';
import '../../data/content/content_models.dart';
import '../../data/content/guides_data.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Discovery — the two sections that make the rest of the site reachable.
///
/// The site has a dozen departure-city pages and twenty-six guides, and
/// until now the homepage linked to none of them individually. That is a
/// problem twice over: a visitor who wants "from Multan" has no way to
/// say so, and a crawler that never sees an internal link to a page
/// treats it as an orphan no matter what the sitemap says.
///
/// Both sections are therefore navigation first and decoration second.
/// ─────────────────────────────────────────────────────────────────────────

/// "Where are you flying from?" — the first question the desk asks, and
/// the one the homepage never used to.
///
/// Airport codes carry the tile rather than city names alone, because
/// the code is the fact that disambiguates: a traveler in Rawalpindi who
/// sees ISB immediately understands the page they are about to open, and
/// one in Gujranwala learns that SKT is their airport before they click.
class DepartureCityGrid extends StatelessWidget {
  const DepartureCityGrid({super.key});

  @override
  Widget build(BuildContext context) {
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            eyebrow: 'Departures',
            title: 'Where are you flying from?',
            subtitle:
                'Every city has its own page — the airport you actually '
                'leave from, who flies the Saudi sectors, and what happens '
                'when your city has no airport of its own.',
          ),
          const SizedBox(height: AppSpace.xl),
          // A departure board, not a grid of tiles.
          //
          // These twelve are links and nothing else — their whole job is
          // "find your city, click it". A card is far too much container
          // for that: twelve bordered white boxes with twelve gradient
          // badges is a lot of furniture around what amounts to a list
          // of place names, and it is the same shape as every other
          // card grid on the page.
          //
          // What a list of cities with airport codes actually IS, is a
          // departure board. So it is set as one: hairline rows, the
          // code first because the code is the fact that disambiguates,
          // the name carrying the row, and the province or the "via"
          // note hanging right. It reuses the index vocabulary the
          // intent section introduced, which is how a page acquires a
          // structural signature rather than a set of unrelated blocks.
          //
          // It also fixes the truncation for free: a full-width row has
          // room for "Rawalpindi" where a half-width tile had room for
          // "Rawalp…".
          const _DepartureBoard(),
        ],
      ),
    );
  }
}

class _DepartureBoard extends StatelessWidget {
  const _DepartureBoard();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        // Twelve rows in one column is a tall, thin ribbon on a desktop
        // page that is 1200px wide. Two columns of six reads as a board.
        final twoUp = c.maxWidth >= 900;
        // Staggered arrival, indexed by VISUAL row so the two columns
        // fill across together rather than the right column trailing the
        // left by six steps. A board fills in; it does not slide in.
        Widget row(CityInfo city, int visualIndex) => Reveal(
              offset: 12,
              delay: Duration(milliseconds: visualIndex * 45),
              child: _CityRow(city: city),
            );
        if (!twoUp) {
          return Column(children: [
            const _BoardRule(),
            for (final (n, city) in cities.indexed) row(city, n),
          ]);
        }
        final half = (cities.length / 2).ceil();
        Widget column(Iterable<CityInfo> items) => Column(children: [
              const _BoardRule(),
              for (final (n, city) in items.indexed) row(city, n),
            ]);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: column(cities.take(half))),
            const SizedBox(width: AppSpace.xxl),
            Expanded(child: column(cities.skip(half))),
          ],
        );
      },
    );
  }
}

class _BoardRule extends StatelessWidget {
  const _BoardRule();

  // Explicit width: a Column constrains its children loosely on the
  // cross axis, so a height-only SizedBox around a ColoredBox measures
  // zero wide and the rule silently does not draw.
  @override
  Widget build(BuildContext context) => const SizedBox(
      height: 1, width: double.infinity, child: ColoredBox(color: AppColors.line));
}

class _CityRow extends StatefulWidget {
  const _CityRow({required this.city});
  final CityInfo city;

  @override
  State<_CityRow> createState() => _CityRowState();
}

class _CityRowState extends State<_CityRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final city = widget.city;
    final active = _hovered || _focused;
    final note = city.departsLocally
        // Saying "via Islamabad" on the Rawalpindi row answers the
        // question before the click instead of after it.
        ? city.province
        : 'via ${city.nearestHubCode}';
    return Semantics(
      button: true,
      label: '${city.name}, ${city.airportCode}. $note.',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: InkWell(
          onTap: () => context.go('/umrah-packages/${city.slug}'),
          onFocusChange: (v) => setState(() => _focused = v),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: active ? AppColors.gold100 : Colors.transparent,
              // See _IntentRow: the hover tint is not a focus indicator,
              // and these rows replaced tiles that had a real one. The
              // transparent-when-unfocused left border holds its 3px in
              // both states so the row never shifts when focus lands.
              border: Border(
                bottom: const BorderSide(color: AppColors.line),
                left: BorderSide(
                  color: _focused ? AppColors.gold600 : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: AnimatedPadding(
              duration: AppMotion.fast,
              curve: AppMotion.easeOut,
              padding: EdgeInsets.fromLTRB(
                  active ? AppSpace.sm + 4 : 0, 13, AppSpace.sm, 13),
              child: Row(
                children: [
                  // Fixed-width code column. Ragged codes would make the
                  // names start at twelve different x positions, which is
                  // the one thing a board must not do.
                  SizedBox(
                    width: 52,
                    child: Text(
                      city.airportCode,
                      style: AppType.button().copyWith(
                        fontSize: 13,
                        letterSpacing: 1.4,
                        // ink500, not ink400. This is 13px text, so it
                        // needs 4.5:1, and ink400 measures 3.50:1 against
                        // the deep end of the paper grade and 3.89:1
                        // against the cooler part of it — under the line
                        // on exactly the rows nearest the bottom of the
                        // viewport. ink500 is 6.12:1 at worst and is one
                        // of the two brand-locked logo colours.
                        color:
                            active ? AppColors.gold700 : AppColors.ink500,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      city.name,
                      style: AppType.h3(color: AppColors.textPrimary)
                          .copyWith(fontSize: 16),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Text(
                    note,
                    style: AppType.bodySmall(color: AppColors.textTertiary)
                        .copyWith(fontSize: 12.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(width: AppSpace.sm),
                  AnimatedSlide(
                    offset: active ? const Offset(0.3, 0) : Offset.zero,
                    duration: AppMotion.fast,
                    curve: AppMotion.easeOut,
                    child: Icon(
                      Icons.arrow_forward,
                      size: 15,
                      // textTertiary, not ink300: ink300 measures
                      // 1.97:1 against the deepest part of the paper
                      // grade and 3.18:1 against plain white, so it
                      // failed the 3:1 floor for a meaningful icon on
                      // every ground the page has. This clears it at
                      // 4.02:1 worst case and is still quiet.
                      color: active
                          ? AppColors.gold700
                          : AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The guide library, surfaced. Twenty-six guides existed and the
/// homepage linked to none of them, which meant the single largest body
/// of genuinely useful content on the site was three clicks deep.
///
/// The selection is fixed rather than random: these are the ones the
/// desk answers by hand most often, and a homepage that reshuffles on
/// every visit is a homepage nobody can recommend a link from.
class GuideLibraryStrip extends StatelessWidget {
  const GuideLibraryStrip({super.key});

  static const _featured = [
    'how-to-perform-umrah',
    'rawdah-permit',
    'umrah-visa-requirements-pakistan',
    'best-time-for-umrah',
    'umrah-health-and-vaccinations',
    'makkah-hotel-distance-explained',
  ];

  @override
  Widget build(BuildContext context) {
    // Null-aware spread: a slug that no longer resolves is skipped
    // rather than crashing the homepage. Guides get renamed; the
    // homepage should degrade to five cards, not to a red screen.
    final picked = [for (final s in _featured) ?guideBySlug(s)];

    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            eyebrow: 'Before you go',
            title: 'Read the things people wish they had read',
            subtitle:
                'Free guides written for Pakistani pilgrims and travelers — '
                '${guides.length} of them, covering the questions our desk '
                'answers by hand every week.',
          ),
          const SizedBox(height: AppSpace.xl),
          LayoutBuilder(
            builder: (context, c) {
              final cols = c.maxWidth >= 1000
                  ? 3
                  : c.maxWidth >= 640
                      ? 2
                      : 1;
              final w = (c.maxWidth - (cols - 1) * AppSpace.lg) / cols;
              return Wrap(
                spacing: AppSpace.lg,
                runSpacing: AppSpace.lg,
                children: [
                  for (final g in picked)
                    SizedBox(width: w, child: _GuideCard(guide: g)),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpace.lg),
          Center(
            child: TextButton.icon(
              onPressed: () => context.go('/guides'),
              icon: const Icon(Icons.arrow_forward, size: 16),
              label: Text('Browse all ${guides.length} guides'),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({required this.guide});
  final Guide guide;

  @override
  Widget build(BuildContext context) {
    final umrah = guide.category == 'umrah';
    return HoverLift(
      goldBorderOnHover: true,
      onTap: () => context.go('/guides/${guide.slug}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Three guides carry no photo on purpose — see BrandImages.
          // Those cards simply start at the category chip rather than
          // showing a placeholder that means nothing.
          if (guide.imageUrl != null)
            SizedBox(
              height: 132,
              width: double.infinity,
              child: SmartImage(url: guide.imageUrl!),
            ),
          Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.gold100,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    umrah ? 'UMRAH' : 'TRAVEL',
                    style: AppType.eyebrow(color: AppColors.gold700)
                        .copyWith(fontSize: 9.5, letterSpacing: 1.6),
                  ),
                ),
                const Spacer(),
                Icon(
                  umrah ? Icons.mosque_outlined : Icons.public,
                  size: 18,
                  color: AppColors.textTertiary,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Text(guide.title,
                style: AppType.h3().copyWith(fontSize: 16.5),
                maxLines: 3,
                overflow: TextOverflow.ellipsis),
            const SizedBox(height: AppSpace.sm),
            Text(guide.tagline,
                style: AppType.bodySmall(color: AppColors.textSecondary),
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
            const SizedBox(height: AppSpace.md),
            Row(
              children: [
                Text('${guide.sections.length} sections',
                    style: AppType.bodySmall(color: AppColors.textTertiary)
                        .copyWith(fontSize: 12)),
                const Spacer(),
                const Icon(Icons.arrow_forward,
                    size: 16, color: AppColors.gold600),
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

/// A dark band that pulls the two together on wide screens without
/// costing another full section of scroll — used as the ground the two
/// strips sit against so they read as one chapter rather than two more
/// items in a long list.
class DiscoveryBand extends StatelessWidget {
  const DiscoveryBand({super.key});

  @override
  Widget build(BuildContext context) {
    final gap =
        context.isMobile ? AppSpace.sectionMobile : AppSpace.section;
    return CursorSpotlight(
      opacity: 0.07,
      child: Container(
        width: double.infinity,
        color: AppColors.paper,
        padding: EdgeInsets.symmetric(vertical: gap),
        child: const Column(
          children: [
            DepartureCityGrid(),
            SizedBox(height: AppSpace.section),
            GuideLibraryStrip(),
          ],
        ),
      ),
    );
  }
}
