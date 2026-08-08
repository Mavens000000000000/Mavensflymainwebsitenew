import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/brand_images.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/depth_3d.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/reveal.dart';
import '../../core/widgets/section_header.dart';
import '../../data/content/city_data.dart';
import '../info/not_found_screen.dart';

/// City landing page — `/umrah-packages/<city>` and
/// `/travel-agency-in-<city>`.
///
/// These twelve-odd URLs previously rendered the generic packages screen,
/// which meant a dozen addresses serving identical content under
/// different titles. Search engines treat that as duplicate content and
/// keep one at most; worse, a traveler who clicks "Umrah packages from
/// Multan" and lands on a page that never says the word Multan bounces.
///
/// So the page answers the questions someone in that city actually has:
/// which airport they leave from, who flies the route, what happens if
/// their city has no airport, and how the paperwork reaches them when the
/// office is in Lahore.
///
/// The two route families share this screen but not their framing: the
/// packages URL leads with departures, the agency URL leads with how we
/// serve the city. Same facts, different first question.
class CityLandingScreen extends StatelessWidget {
  const CityLandingScreen({
    super.key,
    required this.slug,
    this.variant = CityPageVariant.packages,
  });

  final String slug;
  final CityPageVariant variant;

  @override
  Widget build(BuildContext context) {
    final city = cityBySlug(slug);
    // Routes are generated from this same list, so a miss means the list
    // and the router have drifted apart. Fail visibly rather than
    // rendering an empty shell.
    if (city == null) {
      return NotFoundScreen(location: '/umrah-packages/$slug');
    }

    final packages = variant == CityPageVariant.packages;
    return Column(
      children: [
        PageHeader(
          eyebrow: city.name.toUpperCase(),
          title: packages
              ? 'Umrah Packages from ${city.name}'
              : 'Travel Agency for ${city.name}',
          subtitle: packages
              ? 'Departures via ${city.airportName} (${city.airportCode}) — '
                  'visa, flights, hotels, transport and Ziyarat handled end '
                  'to end.'
              : 'Umrah, international tours, air tickets and visa assistance '
                  'for travelers in ${city.name} and across '
                  '${city.province}.',
          imageUrl: BrandImages.bannerMosqueDomes,
        ),
        const SizedBox(height: AppSpace.section),
        ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Reveal(child: _DepartureCard(city: city)),
              const SizedBox(height: AppSpace.section),
              Reveal(child: _CatchmentBand(city: city)),
              const SizedBox(height: AppSpace.section),
              Reveal(child: _HowWeServe(city: city)),
              const SizedBox(height: AppSpace.section),
              Reveal(child: _CityFaqs(city: city)),
              const SizedBox(height: AppSpace.section),
              Reveal(scaleFrom: 0.98, child: _CityCta(city: city)),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.section),
      ],
    );
  }
}

enum CityPageVariant { packages, agency }

/// The single most useful fact on the page: where your flight actually
/// leaves from. Cities without their own international airport get the
/// honest version rather than a vague "we serve your area".
class _DepartureCard extends StatelessWidget {
  const _DepartureCard({required this.city});
  final CityInfo city;

  @override
  Widget build(BuildContext context) {
    final mobile = context.isMobile;
    return Tilt3D(
      maxTilt: 0.022,
      child: Container(
        decoration: BoxDecoration(
          gradient: AppColors.inkGradient,
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        padding: EdgeInsets.all(mobile ? AppSpace.lg : AppSpace.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // No "YOUR DEPARTURE AIRPORT" kicker. The code badge and
            // the airport's name directly beneath it are unambiguous,
            // the page title one screen up already says "from Lahore",
            // and this was the last kicker-above-a-heading lockup left
            // anywhere on the site.
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.md,
              runSpacing: AppSpace.sm,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: AppColors.goldGradient,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Text(city.airportCode,
                      style: AppType.h3().copyWith(
                          color: Colors.white,
                          fontSize: 22,
                          letterSpacing: 2)),
                ),
                Text(city.airportName,
                    style: AppType.h2(color: Colors.white)
                        .copyWith(fontSize: mobile ? 22 : 28)),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            if (!city.departsLocally)
              Container(
                margin: const EdgeInsets.only(bottom: AppSpace.md),
                padding: const EdgeInsets.all(AppSpace.md),
                decoration: BoxDecoration(
                  color: AppColors.gold500.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.gold400),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline,
                        size: 19, color: AppColors.gold300),
                    const SizedBox(width: AppSpace.sm + 2),
                    Expanded(
                      child: Text(
                        '${city.name} has no international airport of its '
                        'own. Departures are from ${city.nearestHubName}.',
                        style: AppType.body(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Text(city.note,
                  style: AppType.body(color: AppColors.textOnDarkMuted)),
            ),
            const SizedBox(height: AppSpace.lg),
            Text('AIRLINES ON THE SAUDI SECTORS',
                style: AppType.eyebrow(color: AppColors.gold300)
                    .copyWith(fontSize: 10.5)),
            const SizedBox(height: AppSpace.sm + 2),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (final a in city.airlines)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(color: AppColors.lineOnDark),
                    ),
                    child: Text(a,
                        style: AppType.bodySmall(color: Colors.white)),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            // Frequencies and fares are deliberately absent: they move
            // weekly, and a stale timetable on a landing page becomes a
            // promise the desk has to honor.
            Text(
              'Routes and frequencies change by season. Ask us for live '
              'options on your dates rather than working from a timetable '
              'that may already have moved.',
              style: AppType.bodySmall(color: AppColors.textOnDarkFaint),
            ),
          ],
        ),
      ),
    );
  }
}

class _CatchmentBand extends StatelessWidget {
  const _CatchmentBand({required this.city});
  final CityInfo city;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          eyebrow: 'Coverage',
          title: 'Also serving travelers around ${city.name}',
          subtitle:
              'Documents move by tracked courier and everything else happens '
              'on WhatsApp, so where you live changes the logistics — not '
              'the service.',
        ),
        const SizedBox(height: AppSpace.xl),
        Wrap(
          spacing: AppSpace.sm + 2,
          runSpacing: AppSpace.sm + 2,
          children: [
            for (final t in city.catchment)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.mist,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.place_outlined,
                        size: 15, color: AppColors.gold600),
                    const SizedBox(width: 6),
                    Text(t, style: AppType.bodySmall()),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _HowWeServe extends StatelessWidget {
  const _HowWeServe({required this.city});
  final CityInfo city;

  @override
  Widget build(BuildContext context) {
    final steps = <(IconData, String, String)>[
      (
        Icons.chat_outlined,
        'Tell us your dates',
        'One WhatsApp message with your travel window, headcount and '
            'budget. No form to fill and no account to create.'
      ),
      (
        Icons.receipt_long_outlined,
        'Get a written quote',
        'Itemised: visa, airfare from ${city.airportCode}, each hotel with '
            'its distance from the Haram, transport and Ziyarat. You see '
            'what each part costs, not one lump sum.'
      ),
      (
        Icons.local_shipping_outlined,
        'Passports by courier',
        'We send a tracked pickup and return. You never travel to hand '
            'over a document — the office is in Lahore, the service is not.'
      ),
      (
        Icons.flight_takeoff,
        'Fly and be met',
        'Airport transfers in Jeddah or Madinah are part of the package, '
            'and a real person is reachable on WhatsApp the whole time you '
            'are away.'
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          eyebrow: 'How it works',
          title: 'Booking from ${city.name}, step by step',
        ),
        const SizedBox(height: AppSpace.xl),
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 1000
                ? 4
                : c.maxWidth >= 640
                    ? 2
                    : 1;
            return Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.lg,
              children: [
                for (final (i, s) in steps.indexed)
                  SizedBox(
                    width:
                        (c.maxWidth - (cols - 1) * AppSpace.lg) / cols,
                    child: HoverLift(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpace.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(s.$1,
                                    size: 22, color: AppColors.gold600),
                                const Spacer(),
                                Text('0${i + 1}',
                                    style: AppType.h2(
                                            color: AppColors.gold200)
                                        .copyWith(fontSize: 26)),
                              ],
                            ),
                            const SizedBox(height: AppSpace.md),
                            Text(s.$2, style: AppType.h3()),
                            const SizedBox(height: AppSpace.sm),
                            Text(s.$3,
                                style: AppType.bodySmall(
                                    color: AppColors.textSecondary)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CityFaqs extends StatelessWidget {
  const _CityFaqs({required this.city});
  final CityInfo city;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          eyebrow: 'Questions',
          title: 'Asked most often from ${city.name}',
        ),
        const SizedBox(height: AppSpace.xl),
        for (final f in city.faqs)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm + 4),
            child: Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                side: const BorderSide(color: AppColors.ink200, width: 1.2),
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
                  title: Text(f.q,
                      style: AppType.h3().copyWith(fontSize: 15.5)),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(f.a, style: AppType.body()),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CityCta extends StatelessWidget {
  const _CityCta({required this.city});
  final CityInfo city;

  @override
  Widget build(BuildContext context) {
    return CursorSpotlight(
      opacity: 0.12,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: AppColors.inkGradient,
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        padding: const EdgeInsets.symmetric(
            vertical: AppSpace.xxl, horizontal: AppSpace.xl),
        child: Column(
          children: [
            Semantics(
              headingLevel: 2,
              child: Text(
                'Plan your Umrah from ${city.name}',
                textAlign: TextAlign.center,
                style: AppType.h1(color: Colors.white).copyWith(fontSize: 30),
              ),
            ),
            const SizedBox(height: AppSpace.sm + 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Text(
                'Send us your dates and headcount and we will come back '
                'with live options from ${city.airportCode} — itemised, so '
                'you can see what each part costs.',
                textAlign: TextAlign.center,
                style: AppType.body(color: AppColors.textOnDarkMuted),
              ),
            ),
            const SizedBox(height: AppSpace.lg + 4),
            Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.md,
              alignment: WrapAlignment.center,
              children: [
                GoldButton(
                  label: 'Get a quote on WhatsApp',
                  icon: Icons.chat,
                  onPressed: () => openWhatsApp(
                    source: 'city-${city.slug}',
                    message:
                        'Assalam o Alaikum! I am in ${city.name} and would '
                        'like Umrah options departing from '
                        '${city.airportCode}.',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.go('/umrah-packages'),
                  icon: const Icon(Icons.grid_view, size: 17),
                  label: const Text('See all packages'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: AppColors.lineOnDark),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 20),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
