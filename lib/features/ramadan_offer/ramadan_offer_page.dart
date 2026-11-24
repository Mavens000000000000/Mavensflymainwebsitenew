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
///
/// Stateful since the S2 sticky Enrol bar (2026-11-23): the bar shows
/// and hides with the shell's scroll position and while the enrolment
/// form is open, so the page owns a scroll listener and an overlay
/// entry. See [_RamadanOfferPageState].
class RamadanOfferPage extends StatefulWidget {
  const RamadanOfferPage({super.key});

  @override
  State<RamadanOfferPage> createState() => _RamadanOfferPageState();
}

class _RamadanOfferPageState extends State<RamadanOfferPage> {
  static final RamadanOfferPackage _defaultPackage =
      kRamadanOfferPackages[1]; // 4-Star — the balanced choice.

  // ── S2 sticky Enrol bar ─────────────────────────────────────────────
  // The shell owns the scroll view (AppShell's SingleChildScrollView);
  // the page's own SingleChildScrollView expands to its content and
  // never scrolls, so a bar pinned inside this page's widget tree
  // would sit at the bottom of the CONTENT, not the viewport. The bar
  // therefore lives in an OverlayEntry, shown and hidden from the
  // shell's scroll position (Scrollable.of here is the shell's — the
  // page's own scroll view is a descendant, not an ancestor).
  //
  // The bar appears once the hero's Enrol button has scrolled out of
  // view (offset past 400 on phones, where the hero is 500 tall), and
  // hides while the enrolment form is open and on its success screen.
  // It sits ABOVE the shell's mobile dock (MobileActionBar: 62px tall
  // + 10px margin + safe area) — the mock drew it at the very bottom
  // edge, but the dock owns that edge in the real build and the bar
  // must not cover it.
  static const double _kStickyBarThreshold = 400.0;
  static const double _kStickyBarBottomInset = 82.0;

  ScrollPosition? _scrollPosition;
  bool _barVisible = false;
  bool _formOpen = false;
  OverlayEntry? _stickyBarEntry;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // maybeOf, not of: in widget tests the page is pumped without a
    // shell scroll view, and `of` would throw with no ancestor.
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _scrollPosition) {
      _scrollPosition?.removeListener(_onScroll);
      _scrollPosition = position;
      _scrollPosition?.addListener(_onScroll);
    }
    _syncStickyBar();
  }

  @override
  void dispose() {
    _scrollPosition?.removeListener(_onScroll);
    _removeStickyBarEntry();
    super.dispose();
  }

  void _onScroll() => _syncStickyBar();

  bool _shouldShowStickyBar() {
    if (_formOpen) return false;
    if (MediaQuery.sizeOf(context).width > 600) return false;
    return (_scrollPosition?.pixels ?? 0) > _kStickyBarThreshold;
  }

  /// The single place that decides whether the bar exists. The bar is
  /// an overlay entry, so its visibility needs no widget rebuild —
  /// only the entry insert/remove.
  void _syncStickyBar() {
    final visible = _shouldShowStickyBar();
    if (visible == _barVisible && (_stickyBarEntry != null) == visible) {
      return;
    }
    _barVisible = visible;
    if (visible) {
      _stickyBarEntry = _buildStickyBarEntry();
      Overlay.of(context).insert(_stickyBarEntry!);
    } else {
      _removeStickyBarEntry();
    }
  }

  void _removeStickyBarEntry() {
    _stickyBarEntry?.remove();
    _stickyBarEntry = null;
  }

  /// Opens the enrolment form and hides the sticky bar while it is
  /// open (the dialog's own Enrol flow owns the screen then).
  Future<void> _openForm(RamadanOfferPackage package) async {
    setState(() => _formOpen = true);
    _syncStickyBar();
    await showRamadanEnrolForm(context, initialPackage: package);
    if (!mounted) return;
    setState(() => _formOpen = false);
    _syncStickyBar();
  }

  /// The S2 sticky bar, pinned to the viewport (overlay) above the
  /// shell's mobile dock. Price + monthly figure on the left, Enrol
  /// on the right — the offer in one line, always one thumb-tap away.
  OverlayEntry _buildStickyBarEntry() {
    return OverlayEntry(
      builder: (overlayContext) => Positioned(
        left: 0,
        right: 0,
        bottom: _kStickyBarBottomInset,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Material(
              // Keyed for the S2 widget test: the bar lives in the
              // overlay, outside the page tree, so tests find it here.
              key: const ValueKey('ramadan-sticky-enrol-bar'),
              color: Colors.white,
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.line),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'PKR 550,000',
                            style: AppType.bodySmall(color: AppColors.ink800)
                                .copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            '6 × PKR 55,000 / month',
                            style: AppType.bodyDense(),
                          ),
                        ],
                      ),
                    ),
                    GoldButton(
                      label: 'Enrol now',
                      icon: Icons.arrow_forward,
                      compact: true,
                      onPressed: () => _openForm(_defaultPackage),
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
          SizedBox(height: isDesktop ? 40 : 28),
          _buildTrustCards(),
          SizedBox(height: isDesktop ? 56 : 36),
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
          // S2: room for the sticky Enrol bar above the mobile dock,
          // so it never covers the footnote at the bottom of the page.
          // Same ≤600px width as the bar itself.
          if (MediaQuery.sizeOf(context).width <= 600)
            const SizedBox(height: 84),
        ],
      ),
    );
  }

  // ── S6 trust cards (refined by the owner, 2026-11-23) ──────────────────
  //
  // Three SMALL cards with logos — one each for IATA, SECP and DTS —
  // in a compact row under the math card. Logo on top, name below.
  // Only these three: Serene Air PSA and PIA PSA stay in the full
  // five-badge section at the bottom. Same bundled assets the homepage
  // TrustBadgesSection uses, same tokens, no new claims.
  Widget _buildTrustCards() {
    const cards = [
      (asset: 'assets/images/trust/iata.png', name: 'IATA'),
      (asset: 'assets/images/trust/secp.png', name: 'SECP'),
      (asset: 'assets/images/trust/dts.png', name: 'DTS'),
    ];
    return ContentContainer(
      child: Column(
        children: [
          Text(
            'AUTHORIZED BY',
            style: AppType.eyebrow(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final card in cards)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: AppColors.line),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          SizedBox(
                            height: 40,
                            child: Image.asset(
                              card.asset,
                              height: 40,
                              semanticLabel: '${card.name} logo',
                              errorBuilder: (context, error, stackTrace) =>
                                  const SizedBox(height: 40),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            card.name,
                            textAlign: TextAlign.center,
                            style: AppType.bodySmall(color: AppColors.ink800)
                                .copyWith(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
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
                // Alt text, verified by sight: a NIGHT aerial view of
                // Tawaf around the Kaaba — starry sky above, floodlit
                // Mataaf below. (Earlier notes called it "daytime" —
                // wrong; the visible band is the floodlit Mataaf,
                // which reads bright. The alt text claims neither.)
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
                            onPressed: () => _openForm(_defaultPackage),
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
                      // S3: the monthly price where the eye lands —
                      // the chip makes the installment the hero's
                      // takeaway, not a detail to hunt for.
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'PKR 55,000 / month · after a PKR 220,000 '
                          'advance',
                          style: AppType.bodySmall(color: Colors.white),
                        ),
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
          const SizedBox(height: 12),
          // S4: the one line that makes the choice simple — only the
          // hotel class changes; everything else is identical.
          Text(
            'Only the hotel class changes — the flights, visa, transfers, '
            'Ziyarat and installment plan are the same for all three.',
            style: AppType.body(color: AppColors.textSecondary),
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

  /// S1 + S4: image-led, tier-first package card.
  ///
  /// S1 — a Makkah photo header: the featured 4-Star card gets the
  /// golden-hour Haram photo; 3-Star and 5-Star get different crops of
  /// the licensed Tawaf photo (crowd vs Kaaba + crowd). The photos are
  /// Makkah imagery — the card never captions them as the hotel.
  /// S4 — the tier leads: stars + tier name at h2, price one step
  /// smaller (AppType.price). The stars row and the 'Balanced choice'
  /// pill share a row; the tier name gets its own full-width row (a
  /// Row of h2 + pill would overflow at 390px).
  Widget _packageCard(BuildContext context, RamadanOfferPackage package) {
    final featured = package.id == _defaultPackage.id;
    final fg = featured ? Colors.white : AppColors.ink800;
    final fgSecondary = featured
        ? Colors.white.withValues(alpha: 0.85)
        : AppColors.textSecondary;
    // S1: which Makkah photo, and how many stars, per tier.
    final String photoUrl;
    final String photoLabel;
    final int stars;
    if (package.id == 'ramadan-4-star') {
      photoUrl = BrandImages.ramadanCardHaram;
      photoLabel = 'Masjid al-Haram at golden hour, Makkah';
      stars = 4;
    } else if (package.id == 'ramadan-5-star') {
      photoUrl = BrandImages.ramadanCardTawafKaaba;
      photoLabel = 'Pilgrims performing Tawaf around the Kaaba in '
          'Masjid al-Haram, Makkah';
      stars = 5;
    } else {
      photoUrl = BrandImages.ramadanCardTawafCrowd;
      photoLabel = 'Pilgrims performing Tawaf in Masjid al-Haram, Makkah';
      stars = 3;
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: featured ? AppColors.ink800 : Colors.white,
        border: Border.all(color: featured ? AppColors.ink800 : AppColors.line),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 150,
            width: double.infinity,
            child: SmartImage(url: photoUrl, semanticLabel: photoLabel),
          ),
          Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Stars + pill share a line; a Wrap, not a Row — in the
                // widget-test font every glyph is a square, so the pill
                // is ~240px wide and stars + pill do not fit one line
                // (29px overflow at 1440 desktop). On real fonts the
                // pill is ~130px and the line holds; the Wrap only ever
                // breaks the line where a Row would clip.
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < stars; i++)
                          const Icon(
                            Icons.star,
                            size: 18,
                            color: AppColors.gold500,
                          ),
                      ],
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
                const SizedBox(height: 8),
                Text(
                  '${package.tierName} Umrah',
                  style: AppType.h2(color: fg),
                ),
                const SizedBox(height: 4),
                if (featured)
                  Container(width: 32, height: 3, color: AppColors.gold500),
                if (featured) const SizedBox(height: 8),
                Text(
                  package.hotelLabel,
                  style: AppType.body(color: fgSecondary),
                ),
                const SizedBox(height: 16),
                Text(
                  formatPkr(package.pricePkr),
                  style: AppType.price(color: fg),
                ),
                Text(
                  'per person · 21 days',
                  style: AppType.body(color: fgSecondary),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: GoldButton(
                    label: 'Enroll — ${package.tierName}',
                    icon: Icons.arrow_forward,
                    onPressed: () => _openForm(package),
                  ),
                ),
              ],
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
            const SizedBox(height: 8),
            // S3: the same monthly figure as the hero chip — the last
            // thing the eye reads before the button.
            Text(
              'PKR 55,000 a month after a PKR 220,000 advance.',
              style: AppType.body(
                color: Colors.white.withValues(alpha: 0.92),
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
                  onPressed: () => _openForm(_defaultPackage),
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
