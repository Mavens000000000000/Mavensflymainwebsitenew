import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import 'hero_search.dart';

/// OTA-style booking hub for the hero: one solid white panel with the
/// universal search on top and five product tabs beneath — each tab
/// exposing its most-booked shortcuts and a primary action. This is the
/// "booking engine" moment of the landing page: visitors start a real
/// flow in one click instead of hunting through the nav.
class BookingHub extends StatefulWidget {
  const BookingHub({super.key});

  @override
  State<BookingHub> createState() => _BookingHubState();
}

class _Product {
  const _Product(this.icon, this.label, this.hint, this.chips, this.ctaLabel,
      this.ctaRoute);

  final IconData icon;
  final String label;
  final String hint;

  /// (chip label, route) — the tab's most-booked shortcuts.
  final List<(String, String)> chips;
  final String ctaLabel;
  final String ctaRoute;
}

class _BookingHubState extends State<BookingHub> {
  int _index = 0;

  static const _products = [
    _Product(
      Icons.mosque_outlined,
      'Umrah',
      'Complete packages: visa, flights, hotels & Ziyarat.',
      [
        ('Economy', '/umrah-packages'),
        ('Executive', '/umrah-packages'),
        ('VIP', '/umrah-packages'),
        ('Visa only', '/umrah-visa-assistance'),
      ],
      'Build My Umrah',
      '/umrah-packages',
    ),
    _Product(
      Icons.flight_takeoff,
      'Flights',
      'Group fares through IATA partners, quoted in hours.',
      [
        ('LHE \u203a JED', '/flights'),
        ('KHI \u203a JED', '/flights'),
        ('ISB \u203a MED', '/flights'),
        ('Multi-city', '/flights'),
      ],
      'Get Fare Quote',
      '/flights',
    ),
    _Product(
      Icons.hotel_outlined,
      'Hotels',
      'Makkah & Madinah at trade rates, near-Haram to 5-star.',
      [
        ('Makkah near Haram', '/hotels'),
        ('Madinah near Haram', '/hotels'),
        ('Haram view 5-star', '/hotels'),
      ],
      'See Room Rates',
      '/hotels',
    ),
    _Product(
      Icons.approval_outlined,
      'Visas',
      'Embassy-grade files for 15+ countries, rates upfront.',
      [
        ('Saudi Umrah', '/visas/saudi-arabia-umrah'),
        ('UAE', '/visas/uae'),
        ('Türkiye', '/visas/turkey'),
        ('Schengen', '/visas/schengen'),
        ('UK', '/visas/united-kingdom'),
      ],
      'Check Visa Rates',
      '/visas',
    ),
    _Product(
      Icons.travel_explore_outlined,
      'Tours',
      'Baku, Türkiye, Dubai, Europe: visa, hotels & guides.',
      [
        ('Baku', '/destinations/baku'),
        ('Istanbul', '/destinations/istanbul'),
        ('Dubai', '/destinations/dubai'),
        ('Europe', '/destinations/paris'),
      ],
      'Browse Tours',
      '/tours',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = _products[_index];
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: const [
          BoxShadow(
              color: Color(0x59030B18),
              blurRadius: 34,
              offset: Offset(0, 16)),
        ],
      ),
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Product tabs — horizontally scrollable on phones, with a
          // fade at the right edge so the cut-off pill reads as "more
          // to scroll", not as a layout bug.
          ShaderMask(
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Colors.white, Colors.white, Colors.transparent],
              stops: [0.0, 0.92, 1.0],
            ).createShader(bounds),
            blendMode: BlendMode.dstIn,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (i, product) in _products.indexed)
                    Padding(
                      padding: EdgeInsets.only(
                          right: i == _products.length - 1 ? 18 : 6),
                      child: _TabPill(
                        icon: product.icon,
                        label: product.label,
                        active: i == _index,
                        onTap: () => setState(() => _index = i),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpace.md),
          const HeroSearch(elevated: false),
          const SizedBox(height: AppSpace.md),
          Text(p.hint,
              style: AppType.bodySmall(color: AppColors.textTertiary)
                  .copyWith(fontSize: 12.5)),
          const SizedBox(height: AppSpace.sm + 2),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (label, route) in p.chips)
                _QuickChip(label: label, onTap: () => context.go(route)),
              FilledButton.icon(
                onPressed: () => context.go(p.ctaRoute),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.ink800,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 13),
                  shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppRadius.pill)),
                ),
                icon: Text(p.ctaLabel,
                    style: AppType.button().copyWith(fontSize: 13)),
                label: const Icon(Icons.arrow_forward, size: 16),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatefulWidget {
  const _TabPill(
      {required this.icon,
      required this.label,
      required this.active,
      required this.onTap});

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_TabPill> createState() => _TabPillState();
}

class _TabPillState extends State<_TabPill> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    // Tabs are a single-select group: announce the selected state so a
    // screen-reader user knows which product panel is showing, and keep
    // every pill at the 44px minimum touch target.
    final active = widget.active;
    return Semantics(
      selected: active,
      button: true,
      label: '${widget.label} packages',
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        // These five pills are the FIRST five tab stops on the homepage,
        // and they drew nothing at all when focused — a keyboard user
        // pressed Tab five times into an unchanged screen before the
        // first ring appeared, on the price chips below. The ink splash
        // paints on the ancestor Material, behind the pill's opaque
        // fill, so the ring has to be drawn here. Same ring as
        // _QuickChip, which sits directly beneath these and already had
        // it.
        onFocusChange: (v) => setState(() => _focused = v),
        child: AnimatedContainer(
          duration: AppMotion.fast,
          constraints: const BoxConstraints(minHeight: 44),
          padding:
              const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          decoration: BoxDecoration(
            gradient: active ? AppColors.inkGradient : null,
            color: active ? null : AppColors.mist,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            boxShadow: _focused
                ? [
                    BoxShadow(
                      color: AppColors.gold500.withValues(alpha: 0.5),
                      spreadRadius: 3,
                    ),
                  ]
                : const [],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon,
                  size: 16,
                  color: active ? AppColors.gold300 : AppColors.ink600),
              const SizedBox(width: 7),
              Text(widget.label,
                  style: AppType.button().copyWith(
                      fontSize: 13,
                      color: active ? Colors.white : AppColors.ink700)),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickChip extends StatefulWidget {
  const _QuickChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_QuickChip> createState() => _QuickChipState();
}

class _QuickChipState extends State<_QuickChip> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    // InkWell, not GestureDetector: these shortcuts are real navigation
    // and must be reachable and activatable from the keyboard. The ink
    // splash paints on the ancestor Material — behind this chip's opaque
    // fill — so focus is drawn here as an outer ring instead.
    final active = _hovered || _focused;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onFocusChange: (v) => setState(() => _focused = v),
        child: AnimatedContainer(
          duration: AppMotion.fast,
          constraints: const BoxConstraints(minHeight: 44),
          padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: active ? AppColors.gold100 : Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
                color: active ? AppColors.gold400 : AppColors.line),
            boxShadow: _focused
                ? [
                    BoxShadow(
                      color: AppColors.gold500.withValues(alpha: 0.5),
                      spreadRadius: 3,
                    ),
                  ]
                : const [],
          ),
          child: Text(widget.label,
              style: AppType.bodySmall(
                      color: active ? AppColors.gold700 : AppColors.ink700)
                  .copyWith(fontSize: 12.5, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }
}
