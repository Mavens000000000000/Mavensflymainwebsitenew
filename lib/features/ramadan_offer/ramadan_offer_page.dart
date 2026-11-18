import 'package:flutter/material.dart';

import '../../core/constants/brand_images.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../core/widgets/responsive.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/smart_image.dart';
import '../../features/home/trust_badges_section.dart';
import 'ramadan_enrol_form.dart';
import 'ramadan_offer_models.dart';

/// Ramadan Umrah Installment Offer landing page — route `/ramadan-offer`.
///
/// The offer (owner brief, 2026-11-18): Umrah on installments — 40%
/// advance, the remaining 60% in 6 monthly installments; the first full
/// Ashra (Pehla Ashra, first 10 days) of Ramadan included; 21-day
/// package; 3 hotel-tier packages.
///
/// The page is pre-rendered from the `tool/seo/routes.mjs` manifest
/// (same copy, same prices, same math) and hydrated by this widget.
/// No entrance or looping animation on this page — owner directive
/// (`AppMotion.ambient` is false): feedback only (press states, focus).
class RamadanOfferPage extends StatelessWidget {
  const RamadanOfferPage({super.key});

  static final RamadanOfferPackage _defaultPackage =
      kRamadanOfferPackages[1]; // 4-Star — the balanced choice.

  @override
  Widget build(BuildContext context) {
    final isDesktop = context.isDesktop;
    final heroHeight = isDesktop ? 560.0 : 500.0;
    final packagesKey = GlobalKey();

    void scrollToPackages() {
      final target = packagesKey.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: Duration.zero,
          alignment: 0.0,
        );
      }
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeroWithMathCard(
            context,
            heroHeight: heroHeight,
            isDesktop: isDesktop,
            onSeePackages: scrollToPackages,
          ),
          SizedBox(height: isDesktop ? 72 : 48),
          _buildPackages(context, isDesktop, packagesKey),
          SizedBox(height: isDesktop ? 72 : 48),
          _buildStepsStrip(context, isDesktop),
          SizedBox(height: isDesktop ? 72 : 48),
          _buildDateStrip(context),
          SizedBox(height: isDesktop ? 72 : 48),
          _buildFaqs(context),
          const SizedBox(height: 8),
          const TrustBadgesSection(),
          SizedBox(height: isDesktop ? 72 : 48),
          _buildFinalCta(context),
          const SizedBox(height: 32),
          _buildFootnote(context),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  // ── Hero + installment-math card ────────────────────────────────────────

  Widget _buildHeroWithMathCard(
    BuildContext context, {
    required double heroHeight,
    required bool isDesktop,
    required VoidCallback onSeePackages,
  }) {
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: heroHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              SmartImage(
                url: BrandImages.ramadanHero,
                // Alt text, verified by sight: a daytime aerial view of
                // Tawaf around the Kaaba. (Earlier notes called it a
                // "night" photo — it is not; see IMAGE-CREDITS.md.)
                semanticLabel:
                    'Pilgrims performing Tawaf around the Kaaba in '
                    'Masjid al-Haram, Makkah',
              ),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.ink800.withValues(alpha: 0.30),
                      AppColors.ink800.withValues(alpha: 0.88),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 64,
                child: ContentContainer(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RAMADAN OFFER',
                        style: AppType.eyebrow(
                          color: Colors.white.withValues(alpha: 0.90),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Ramadan Umrah on installments\nfrom Pakistan',
                        style: isDesktop
                            ? AppType.display(color: Colors.white)
                            : AppType.h1(color: Colors.white),
                      ),
                      const SizedBox(height: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: Text(
                          'Pay 40% now. The rest in 6 monthly '
                          'installments. Spend the Pehla Ashra in '
                          'Makkah and Madinah.',
                          style: AppType.body(
                            color: Colors.white.withValues(alpha: 0.92),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          GoldButton(
                            label: 'Enrol now',
                            icon: Icons.arrow_forward,
                            onPressed: () => showRamadanEnrolForm(
                              context,
                              initialPackage: _defaultPackage,
                            ),
                          ),
                          OutlinedButton(
                            onPressed: onSeePackages,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 16,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: const Text('See the packages'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        // The math card sits in normal flow with a top offset of
        // heroHeight − 32, so it overlaps the hero's bottom edge by 32px
        // and the Stack's height is (heroHeight − 32) + the card's own
        // intrinsic height — no fixed card height to overflow at large
        // text scales.
        Padding(
          padding: EdgeInsets.only(top: heroHeight - 32, left: 20, right: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1140),
              child: _buildMathCard(isDesktop),
            ),
          ),
        ),
      ],
    );
  }

  /// The installment math — the offer in three figures. On desktop one
  /// row; on mobile three stacked rows (same figures, same order).
  Widget _buildMathCard(bool isDesktop) {
    final package = kRamadanOfferPackages[0];
    final figures = <({String label, String value, String? note})>[
      (
        label: 'Total package price',
        value: formatPkr(package.pricePkr),
        note: 'per person',
      ),
      (
        label: 'Advance now — 40%',
        value: formatPkr(package.advancePkr),
        note: 'pay by bank transfer',
      ),
      (
        label: 'Then 6 monthly installments',
        value: '${formatPkr(package.monthlyPkr)} / month',
        note: 'no extra charges',
      ),
    ];
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink800.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          isDesktop
          ? Row(
              children: [
                for (var i = 0; i < figures.length; i++) ...[
                  Expanded(child: _figure(figures[i])),
                  if (i < figures.length - 1)
                    Container(
                      width: 1,
                      height: 56,
                      color: AppColors.line,
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                ],
              ],
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < figures.length; i++) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          figures[i].label,
                          style: AppType.body(color: AppColors.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          figures[i].value,
                          textAlign: TextAlign.end,
                          style: AppType.price(color: AppColors.ink800),
                        ),
                      ),
                    ],
                  ),
                  if (i < figures.length - 1)
                    const Divider(height: 24, color: AppColors.line),
                ],
              ],
            ),
          const Divider(height: 32, color: AppColors.line),
          Text(
            'Visa, flights, hotels, transfers and Ziyarat — all included.',
            style: AppType.body(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _figure(({String label, String value, String? note}) figure) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          figure.label,
          style: AppType.bodySmall(color: AppColors.textSecondary)
              .copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(figure.value, style: AppType.price(color: AppColors.ink800)),
        if (figure.note != null) Text(figure.note!, style: AppType.bodyDense()),
      ],
    );
  }

  // ── Packages ────────────────────────────────────────────────────────────

  Widget _buildPackages(
    BuildContext context,
    bool isDesktop,
    GlobalKey packagesKey,
  ) {
    return ContentContainer(
      child: Column(
        key: packagesKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            eyebrow: 'PACKAGES',
            title: 'Choose your package',
            subtitle:
                'Three hotel tiers. Same 21 days, same Pehla Ashra, same '
                'plan.',
          ),
          const SizedBox(height: 24),
          if (isDesktop)
            Row(
              children: kRamadanOfferPackages
                  .map(
                    (package) => Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 16),
                        child: _packageCard(context, package),
                      ),
                    ),
                  )
                  .toList(),
            )
          else
            Column(
              children: kRamadanOfferPackages
                  .map(
                    (package) => Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _packageCard(context, package),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _packageCard(BuildContext context, RamadanOfferPackage package) {
    final featured = package.id == _defaultPackage.id;
    final fg = featured ? Colors.white : AppColors.ink800;
    final fgSecondary = featured
        ? Colors.white.withValues(alpha: 0.85)
        : AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: featured ? AppColors.ink800 : Colors.white,
        border: Border.all(color: featured ? AppColors.ink800 : AppColors.line),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${package.tierName} Umrah',
                  style: AppType.h3(color: fg),
                ),
              ),
              if (featured)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  // §12: gold600, not gold500 — white on gold500 is
                  // ~4.3:1 (below AA for 14.5px text); white on gold600
                  // is 5.95:1 (tokens.dart). Same hue, readable pill.
                  decoration: BoxDecoration(
                    color: AppColors.gold600,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Balanced choice',
                    style: AppType.bodySmall(color: Colors.white)
                        .copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          if (featured)
            Container(width: 32, height: 3, color: AppColors.gold500),
          if (featured) const SizedBox(height: 8),
          Text(package.hotelLabel, style: AppType.body(color: fgSecondary)),
          const SizedBox(height: 16),
          Text(formatPkr(package.pricePkr), style: AppType.h1(color: fg)),
          Text('per person · 21 days', style: AppType.body(color: fgSecondary)),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: GoldButton(
              label: 'Enroll — ${package.tierName}',
              icon: Icons.arrow_forward,
              onPressed: () =>
                  showRamadanEnrolForm(context, initialPackage: package),
            ),
          ),
        ],
      ),
    );
  }

  // ── How it works, as a slim strip ───────────────────────────────────────
  // §12: the four step CARDS are gone — the form itself is the process
  // (details → advance → documents), so the page carries only the
  // three-step reminder, no heading, no cards. Numbers in small navy
  // circles; one line each.

  Widget _buildStepsStrip(BuildContext context, bool isDesktop) {
    const steps = <String>[
      'Share your details',
      'Pay 40% — upload the receipt',
      'CNIC & passport',
    ];
    final items = steps.asMap().entries.map((entry) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              color: AppColors.ink800,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              '${entry.key + 1}',
              style: AppType.bodySmall(color: Colors.white)
                  .copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 10),
          Text(entry.value, style: AppType.body(color: AppColors.ink800)),
        ],
      );
    }).toList();
    // A Wrap, not a Row: the three items are sized by their text, and
    // in a widget test the fallback font renders ~1.9x wider than
    // Montserrat (measured: 1,232px vs ~738px real), which overflowed a
    // Row by 156px. Wrap degrades gracefully to a second line instead
    // of overflowing — on a real device, with Montserrat loaded, it is
    // one centred line.
    return ContentContainer(
      child: isDesktop
          ? Wrap(
              alignment: WrapAlignment.center,
              spacing: 48,
              runSpacing: 16,
              children: items,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  items[i],
                  if (i < items.length - 1) const SizedBox(height: 16),
                ],
              ],
            ),
    );
  }

  // ── Ramadan 2027 dates, as a slim strip ─────────────────────────────────
  // §12: the 280px photo band is gone — it cost a whole band for one
  // date fact, and its Haram photo repeated the hero's. The date now
  // lives in one quiet full-bleed navy line (the season, not this
  // offer's travel dates — the team still confirms dates per enrolment).
  // The band photo (ramadanHaramWide) is no longer used anywhere.

  Widget _buildDateStrip(BuildContext context) {
    return Container(
      color: AppColors.ink800,
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: ContentContainer(
        child: Text(
          'Ramadan 1448 AH runs about 8 February to 9 March 2027, '
          'subject to the sighting of the moon. The first 10 days — the '
          'Pehla Ashra — are included.',
          style: AppType.body(color: Colors.white.withValues(alpha: 0.92)),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  // ── FAQs ────────────────────────────────────────────────────────────────

  Widget _buildFaqs(BuildContext context) {
    const faqs = <({String q, String a})>[
      (
        q: 'How much do I pay first?',
        a:
            '40% now — PKR 220,000. The other 60% in 6 monthly '
            'installments of PKR 55,000.',
      ),
      (
        q: 'What documents do I need?',
        a:
            'Only your CNIC and passport for now. Your Umrah e-visa is '
            'arranged with the package.',
      ),
      (
        q: 'When will I know my travel dates?',
        a: 'Our team confirms your exact dates after you enrol.',
      ),
      (
        q: 'How do I pay?',
        a:
            'By bank transfer to our official accounts, or cash at our '
            'office. No card payments online.',
      ),
    ];
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            eyebrow: 'QUESTIONS',
            title: 'Questions, answered',
          ),
          const SizedBox(height: 24),
          ...faqs.map(
            (faq) => Card(
              // A Card IS a Material: ExpansionTile builds a ListTile,
              // which asserts in debug when its nearest Material is hidden
              // behind a DecoratedBox (a plain white Container). This is
              // the same Card + Theme pattern the site's FAQ screen uses.
              color: Colors.white,
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: AppColors.line),
              ),
              clipBehavior: Clip.antiAlias,
              child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  title: Text(
                    faq.q,
                    style: AppType.h3(color: AppColors.ink800),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Text(faq.a, style: AppType.body()),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Final CTA + footnote ────────────────────────────────────────────────

  Widget _buildFinalCta(BuildContext context) {
    // §12: the closing band carries the site's own ink grading
    // (ink950 → ink800 → ink500) instead of flat navy — the one
    // colour-graded moment on the page; white on its lightest stop
    // (ink500) is 9.91:1, so the text stays AA-clear everywhere.
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.inkGradient),
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: ContentContainer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ready for Ramadan?', style: AppType.h1(color: Colors.white)),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                GoldButton(
                  label: 'Enrol now',
                  icon: Icons.arrow_forward,
                  onPressed: () => showRamadanEnrolForm(
                    context,
                    initialPackage: _defaultPackage,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => openWhatsApp(
                    source: 'ramadan-offer',
                    service: 'umrah',
                    message:
                        'Assalam-o-Alaikum, I want to know more about the '
                        'Ramadan Umrah installment offer.',
                  ),
                  icon: const Icon(Icons.chat),
                  label: const Text('WhatsApp us'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 16,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFootnote(BuildContext context) {
    return ContentContainer(
      child: Text(
        'Prices are per person. Dates and final details are confirmed by '
        'our team after enrolment.',
        style: AppType.bodyDense(),
      ),
    );
  }
}
