import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/brand_images.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/reveal.dart';
import '../../core/widgets/section_header.dart';

/// Hajj information and registration-interest page.
///
/// DELIBERATELY NOT A PRICE LIST. Hajj from Pakistan is regulated by the
/// Ministry of Religious Affairs (MoRA): seats are split between the
/// Government Scheme and licensed private Hajj Group Organisers, quotas
/// and fares are set under the Hajj Policy 2027–2030, announced on
/// 29 July 2026. Publishing invented prices or implying an
/// operator licence the company may not hold would be a compliance
/// problem, not just an inaccuracy — so this page explains how Hajj
/// actually works and collects intent, and the desk quotes each pilgrim
/// against the current season.
///
/// See docs/OWNER-TODO.md: the owner supplies the HGO licence number and
/// the season's package tiers, and those replace the placeholders here.
class HajjPackagesScreen extends StatelessWidget {
  const HajjPackagesScreen({super.key});

  /// The two routes a Pakistani pilgrim can take. Facts here are the
  /// stable mechanics of the scheme, not season-specific numbers.
  static const _routes = [
    (
      Icons.account_balance_outlined,
      'Government Hajj Scheme',
      'Run by the Ministry of Religious Affairs. Applications open for a '
          'short window each season through the Pak Hajj App, the Hajj portal '
          'and designated banks, and seats are allocated first-come, '
          'first-served on a digital waiting list. Usually the lower-cost '
          'route.',
      [
        'Applications through designated branches',
        'First-come, first-served — no ballot in 2027',
        'Fare and dates set by MoRA',
      ],
    ),
    (
      Icons.groups_2_outlined,
      'Private Hajj Group Organisers',
      'Licensed private operators receive a share of Pakistan\'s quota and '
          'sell packages directly. Costs more than the government scheme, '
          'with shorter walking distances, better hotels and smaller '
          'groups.',
      [
        'No ballot — subject to operator quota',
        'Tiered packages (proximity, hotel, duration)',
        'Book early; quota sells out',
      ],
    ),
  ];

  /// What changes the price. Every item is a lever a pilgrim can
  /// actually pull, which is what people are really asking when they
  /// search "Hajj package price".
  static const _costFactors = [
    (
      Icons.pin_drop_outlined,
      'Distance from the Haram',
      'The single biggest lever. Aziziyah costs far less than a walking-'
          'distance Makkah hotel, at the price of a daily bus ride.',
    ),
    (
      Icons.hotel_outlined,
      'Mina & Arafat tent category',
      'Standard versus upgraded camps in Mina change the price materially '
          'for five days that define the Hajj.',
    ),
    (
      Icons.calendar_month_outlined,
      'Short or long stay',
      'A shorter Hajj costs less in hotel nights; a longer one gives more '
          'time in Madinah and a gentler schedule.',
    ),
    (
      Icons.flight_takeoff,
      'Departure city & airline',
      'Direct flights from your own city cost more than a connection or a '
          'departure from Lahore, Karachi or Islamabad.',
    ),
  ];

  static const _faqs = [
    (
      'How much does Hajj cost from Pakistan?',
      'For Hajj 2027 the government scheme is PKR 1,200,000 for the '
          'long package (about 38–42 days) and PKR 1,300,000 for the '
          'short package (about 20–25 days), as announced by the Ministry '
          'of Religious Affairs in August 2026. Private packages announced '
          'by the Ministry range from PKR 1.4 million to PKR 3.75 million '
          'across 16 basic packages, depending on hotel proximity, Mina camp '
          'category and length of stay. These are the national scheme prices, '
          'not ours — tell us your city and preferences and we will quote '
          'against the current season in writing.',
    ),
    (
      'When should I register for Hajj?',
      'Now — the Hajj Policy 2027–2030 was announced on 29 July 2026 '
          'and registration has been open since 22 June 2026. Government '
          'applications opened in mid-August 2026 and seats are allocated '
          'first-come, first-served, not by ballot; the government quota was '
          'reported full in September 2026. The private scheme '
          'selection-and-payment deadline is Friday 20 November 2026, so if '
          'you are considering a private package, register your interest now '
          'rather than after that window closes.',
    ),
    (
      'What is the difference between Hajj and Umrah?',
      'Hajj is the obligatory pilgrimage performed once in a lifetime by '
          'those able, on fixed dates in Dhul Hijjah, and includes Mina, '
          'Arafat and Muzdalifah. Umrah can be performed at almost any time '
          'of year, takes a few hours of rites, and is far less expensive. '
          'If you are waiting for a Hajj seat, many pilgrims perform Umrah '
          'in the meantime.',
    ),
    (
      'Do I need a mahram for Hajj?',
      'Under Pakistan\'s Hajj Policy, a mahram is not required for women, '
          'provided she submits an affidavit confirming her parents\' or '
          'husband\'s permission, that she will travel with a group of '
          'trustworthy women, and that there is no threat to her dignity '
          'or safety. The exact form and conditions are set in that '
          'season\'s Hajj Policy. We confirm the current position for your '
          'specific case before you commit to anything.',
    ),
    (
      'Can you arrange Hajj if I live outside Pakistan?',
      'Hajj quota is allocated by country of residence, so if you live in '
          'the UK, Gulf or elsewhere you generally apply through an operator '
          'there rather than through Pakistan. We will tell you straight '
          'whether we can help rather than take a booking we cannot fulfil.',
    ),
    (
      'What is a private Hajj package from Pakistan?',
      'A private Hajj package is sold directly by a licensed private Hajj '
          'Group Organiser from that operator\'s share of Pakistan\'s quota — '
          'there is no ballot, but seats are limited to the operator\'s quota. '
          'It costs more than the government scheme, and the price depends on '
          'hotel proximity to the Haram, Mina camp category and length of '
          'stay. For Hajj 2027 the Ministry announced 16 basic private '
          'packages priced from PKR 1.4 million to PKR 3.75 million, and the '
          'private scheme selection-and-payment deadline is Friday 20 November '
          '2026 — tell us your city and preferences and we will quote in '
          'writing against the current season.',
    ),
    (
      'Can I get a Hajj package from Lahore?',
      'Lahore is one of the main departure cities for Hajj from Pakistan, '
          'alongside Karachi and Islamabad, and a direct flight from your own '
          'city is one of the things that moves the price. The Hajj Policy '
          '2027–2030 was announced on 29 July 2026, so the national scheme '
          'prices are published — the government scheme is PKR 1,200,000 for '
          'the long package and PKR 1,300,000 for the short package, and '
          'private packages range from PKR 1.4 million to PKR 3.75 million. '
          'Tell us you are travelling from Lahore, how many are travelling '
          'and your preferences, and we will quote in writing against the '
          'current season.',
    ),
    (
      'Is there a 15-day Hajj package from Pakistan?',
      'No fixed 15-day package is published. Under the announced Hajj Policy '
          '2027–2030 the government scheme offers a long package of about '
          '38–42 days and a short package of about 20–25 days, and private '
          'package lengths vary — so length of stay is one of the things that '
          'moves the price. A shorter stay costs less in hotel nights, while '
          'a longer one gives more time in Madinah and a gentler schedule. '
          'Tell us how many days you have in mind and we will quote in '
          'writing against the current season.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final gap = context.isMobile ? AppSpace.sectionMobile : AppSpace.section;
    return Column(
      children: [
        const PageHeader(
          eyebrow: 'Hajj',
          title: 'Hajj Packages from Pakistan',
          subtitle: 'How the scheme works, what actually drives the price, '
              'and a written quote against the current season',
          imageUrl: BrandImages.bannerMosqueDomes,
        ),
        SizedBox(height: gap),
        const Reveal(child: _HonestNotice()),
        SizedBox(height: gap),
        const Reveal(child: _RoutesSection()),
        SizedBox(height: gap),
        const Reveal(child: _CostFactors()),
        SizedBox(height: gap),
        const Reveal(child: _Faqs()),
        SizedBox(height: gap),
        const Reveal(scaleFrom: 0.98, child: _RegisterCta()),
        SizedBox(height: gap),
      ],
    );
  }
}

/// The page's opening position: we are not going to invent a price.
///
/// Stating this plainly outperforms a fake "from PKR X" figure — it is
/// the honest answer to the question everyone actually arrives with, and
/// it is the reason to trust the quote that follows.
class _HonestNotice extends StatelessWidget {
  const _HonestNotice();

  @override
  Widget build(BuildContext context) {
    return ContentContainer(
      child: Container(
        padding: const EdgeInsets.all(AppSpace.lg),
        decoration: BoxDecoration(
          gradient: AppColors.bandGradient,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.verified_outlined,
                    size: 20, color: AppColors.ink600),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Why there is no price list on this page',
                    style: AppType.h3(color: AppColors.textPrimary)
                        .copyWith(fontSize: 17),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm + 2),
            Text(
              'Hajj from Pakistan is regulated by the Ministry of Religious '
              'Affairs. Quotas and fares are set under the Hajj Policy '
              '2027–2030, announced on 29 July 2026, and the national scheme '
              'prices for 2027 are published — the government scheme is '
              'PKR 1,200,000 for the long package and PKR 1,300,000 for the '
              'short package, and private packages range from PKR 1.4 million '
              'to PKR 3.75 million. Plenty of sites print a figure of their '
              'own anyway. We would rather register your interest now and put '
              'a real number in writing against your city, your dates and '
              'your preferences.',
              style: AppType.body(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoutesSection extends StatelessWidget {
  const _RoutesSection();

  @override
  Widget build(BuildContext context) {
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            eyebrow: 'Two ways to go',
            title: 'Government scheme or private operator',
            subtitle:
                'Pakistan\'s Hajj quota is split between the two. They suit '
                'very different budgets and tolerances for uncertainty.',
          ),
          const SizedBox(height: AppSpace.xl),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 860;
              final width = wide
                  ? (constraints.maxWidth - AppSpace.lg) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: AppSpace.lg,
                runSpacing: AppSpace.lg,
                children: [
                  for (final (icon, title, body, points)
                      in HajjPackagesScreen._routes)
                    SizedBox(
                      width: width,
                      child: Container(
                        padding: const EdgeInsets.all(AppSpace.lg),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius:
                              BorderRadius.circular(AppRadius.lg),
                          border: Border.all(color: AppColors.line),
                          boxShadow: AppShadows.rest,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AppColors.gold100,
                                borderRadius: BorderRadius.circular(
                                    AppRadius.sm),
                              ),
                              child: Icon(icon,
                                  size: 23, color: AppColors.gold700),
                            ),
                            const SizedBox(height: AppSpace.md),
                            Text(title,
                                style: AppType.h3(
                                        color: AppColors.textPrimary)
                                    .copyWith(fontSize: 18)),
                            const SizedBox(height: AppSpace.sm),
                            Text(body,
                                style: AppType.bodySmall(
                                    color: AppColors.textSecondary)),
                            const SizedBox(height: AppSpace.md),
                            for (final p in points)
                              Padding(
                                padding:
                                    const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding:
                                          EdgeInsets.only(top: 2),
                                      child: Icon(
                                          Icons.check_circle,
                                          size: 15,
                                          color: AppColors.gold600),
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(p,
                                          style: AppType.bodySmall(
                                                  color: AppColors
                                                      .textTertiary)
                                              .copyWith(
                                                  fontSize: 13)),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CostFactors extends StatelessWidget {
  const _CostFactors();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: AppColors.inkGradient),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.section - 24),
      child: ContentContainer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              eyebrow: 'What you are actually paying for',
              title: 'The four things that move a Hajj price',
              subtitle:
                  'Two packages can differ by a large margin and both be '
                  'fairly priced. This is where the difference sits.',
              onDark: true,
            ),
            const SizedBox(height: AppSpace.xl),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900 ? 4 : 2;
                final width = (constraints.maxWidth -
                        (columns - 1) * AppSpace.lg) /
                    columns;
                return Wrap(
                  spacing: AppSpace.lg,
                  runSpacing: AppSpace.xl,
                  children: [
                    for (final (icon, title, body)
                        in HajjPackagesScreen._costFactors)
                      SizedBox(
                        width: width,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(icon,
                                size: 26, color: AppColors.gold300),
                            const SizedBox(height: AppSpace.md),
                            Text(title,
                                style: AppType.h3(color: Colors.white)
                                    .copyWith(fontSize: 15)),
                            const SizedBox(height: 6),
                            Text(body,
                                style: AppType.bodySmall(
                                        color:
                                            AppColors.textOnDarkFaint)
                                    .copyWith(height: 1.5)),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Faqs extends StatelessWidget {
  const _Faqs();

  @override
  Widget build(BuildContext context) {
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            eyebrow: 'Straight answers',
            title: 'Hajj questions Pakistani pilgrims ask',
          ),
          const SizedBox(height: AppSpace.xl),
          for (final (q, a) in HajjPackagesScreen._faqs)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(q,
                      style: AppType.h3(color: AppColors.textPrimary)
                          .copyWith(fontSize: 16)),
                  const SizedBox(height: 6),
                  Text(a,
                      style: AppType.body(
                          color: AppColors.textSecondary)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RegisterCta extends StatelessWidget {
  const _RegisterCta();

  @override
  Widget build(BuildContext context) {
    return ContentContainer(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
            vertical: AppSpace.xxl, horizontal: AppSpace.xl),
        decoration: BoxDecoration(
          gradient: AppColors.inkGradient,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border:
              Border.all(color: AppColors.gold400.withValues(alpha: 0.35)),
          boxShadow: AppShadows.rest,
        ),
        child: Column(
          children: [
            Semantics(
              headingLevel: 2,
              child: Text('Register your interest for Hajj 2027',
                  textAlign: TextAlign.center,
                  style: AppType.h1(color: Colors.white)
                      .copyWith(fontSize: 30)),
            ),
            const SizedBox(height: AppSpace.sm + 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Text(
                'Hajj Policy 2027–2030 was announced on 29 July 2026. '
                'Saudi Arabia has allocated Pakistan 179,210 places for Hajj '
                '2027 — 107,526 under the government scheme and 71,684 under '
                'the private scheme. The private-scheme selection-and-payment '
                'deadline is Friday 20 November 2026. Send us your city, how '
                'many are travelling and whether you are considering the '
                'government scheme or a private package. We will come back '
                'with the current position for your case, and no obligation.',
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
                  label: 'Register on WhatsApp',
                  icon: Icons.chat,
                  onPressed: () => openWhatsApp(service: 'hajj',
                    source: 'hajj_register',
                    message:
                        'Assalam o Alaikum! I want to register my interest '
                        'for Hajj. My city is: ',
                  ),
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
                  label: Text('Call ${AppConstants.whatsappDisplay}'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
