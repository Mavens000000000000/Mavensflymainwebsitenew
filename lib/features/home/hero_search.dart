import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/cms_providers.dart';
import '../../data/content/destinations_data.dart';
import '../../data/content/guides_data.dart';
import '../../data/content/visa_countries_data.dart';
import '../../data/repositories.dart';

class _Hit {
  const _Hit(this.icon, this.title, this.subtitle, this.path);
  final IconData icon;
  final String title;
  final String subtitle;
  final String path;
}

/// Marketplace-style hero search: one field that finds packages, tours,
/// destinations, visas, guides and CMS services — with live suggestions.
class HeroSearch extends ConsumerStatefulWidget {
  const HeroSearch({super.key, this.elevated = true});

  /// True (default): white pill with a deep drop shadow, for use directly
  /// on the hero photo. False: quiet bordered field for use INSIDE a white
  /// panel (the booking hub), where a floating pill would double-stack.
  final bool elevated;

  @override
  ConsumerState<HeroSearch> createState() => _HeroSearchState();
}

class _HeroSearchState extends ConsumerState<HeroSearch> {
  final _controller = TextEditingController();
  // The field's own borders are all InputBorder.none, so the only cue
  // that keyboard focus had landed on the homepage's search box was a
  // 1px blinking caret — which is invisible for half of every blink and
  // easy to miss against a hint line that starts right beside it. The
  // ring is drawn on the surrounding pill instead.
  final _focus = FocusNode();
  bool _focused = false;
  List<_Hit> _hits = const [];

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus != _focused) {
        setState(() => _focused = _focus.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _search(String raw) {
    final q = raw.trim().toLowerCase();
    if (q.length < 2) {
      setState(() => _hits = const []);
      return;
    }
    final hits = <_Hit>[];
    bool m(String s) => s.toLowerCase().contains(q);

    final packages = ref.read(packagesProvider).value ?? const [];
    for (final p in packages) {
      if (m(p.title) || m(p.subtitle)) {
        hits.add(_Hit(Icons.card_travel, p.title,
            'Package · ${p.durationLabel}', '/package/${p.id}'));
      }
    }
    for (final d in destinations) {
      if (m(d.name) || m(d.country)) {
        hits.add(_Hit(Icons.place_outlined, d.name,
            'Destination · ${d.country}', '/destinations/${d.slug}'));
      }
    }
    for (final v in visaCountries) {
      if (m(v.country)) {
        hits.add(_Hit(Icons.approval_outlined, '${v.country} Visa',
            'Visa · ${v.processingTime}', '/visas/${v.slug}'));
      }
    }
    for (final g in guides) {
      if (m(g.title)) {
        hits.add(_Hit(
            Icons.menu_book_outlined, g.title, 'Guide', '/guides/${g.slug}'));
      }
    }
    final cats = ref.read(categoriesProvider).value ?? const [];
    for (final c in cats.where((c) => c.enabled)) {
      if (m(c.title) || m(c.subtitle)) {
        hits.add(_Hit(Icons.miscellaneous_services_outlined, c.title,
            'Service · rate options inside', '/services/${c.id}'));
      }
    }
    // Vertical shortcuts.
    for (final (kw, hit) in [
      ('hotel', const _Hit(Icons.hotel_outlined, 'Makkah & Madinah Hotels',
          'Rates per night', '/hotels')),
      ('ticket', const _Hit(Icons.flight_takeoff, 'Air Tickets',
          'Return fares', '/flights')),
      ('flight', const _Hit(Icons.flight_takeoff, 'Air Tickets',
          'Return fares', '/flights')),
      ('transport', const _Hit(Icons.airport_shuttle_outlined,
          'Saudi Transport', 'Fixed-rate fleet', '/transport')),
      ('umrah', const _Hit(Icons.mosque_outlined, 'Umrah Packages',
          'Complete packages', '/umrah-packages')),
    ]) {
      if (q.contains(kw)) hits.add(hit);
    }
    // De-dup by path, cap at 6.
    final seen = <String>{};
    setState(() => _hits = [
          for (final h in hits)
            if (seen.add(h.path)) h
        ].take(6).toList(growable: false));
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Crystal-solid app search bar — the old translucent pill
          // read "blurry" against the photo (owner feedback).
          Container(
            decoration: widget.elevated
                ? BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    boxShadow: [
                      if (_focused)
                        BoxShadow(
                          color: AppColors.gold500.withValues(alpha: 0.5),
                          spreadRadius: 3,
                        ),
                      const BoxShadow(
                          color: Color(0x4D030B18),
                          blurRadius: 26,
                          offset: Offset(0, 12)),
                    ],
                  )
                : BoxDecoration(
                    color: AppColors.paper,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                        color: _focused ? AppColors.gold500 : AppColors.line,
                        width: _focused ? 2 : 1),
                    boxShadow: _focused
                        ? [
                            BoxShadow(
                              color: AppColors.gold500.withValues(alpha: 0.35),
                              spreadRadius: 2,
                            ),
                          ]
                        : const [],
                  ),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(children: [
              Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.all(7),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.inkGradient,
                ),
                child: const Icon(Icons.search,
                    color: Colors.white, size: 16),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  focusNode: _focus,
                  controller: _controller,
                  onChanged: _search,
                  style: AppType.body(color: AppColors.ink900)
                      .copyWith(
                          fontSize: 15, fontWeight: FontWeight.w600),
                  cursorColor: AppColors.ink500,
                  decoration: InputDecoration(
                    hintText:
                        'Where to? Try “Umrah”, “Baku”, “Dubai visa”, “hotel”…',
                    hintStyle: AppType.body(
                            color: AppColors.textTertiary)
                        .copyWith(fontSize: 14.5),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 17),
                  ),
                ),
              ),
            ]),
          ),
          if (_hits.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.md),
                boxShadow: AppShadows.hover,
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (final h in _hits)
                  InkWell(
                    onTap: () => context.go(h.path),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.md,
                          vertical: AppSpace.sm + 3),
                      child: Row(children: [
                        Icon(h.icon,
                            size: 18, color: AppColors.gold600),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text(h.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.h3()
                                      .copyWith(fontSize: 14)),
                              Text(h.subtitle,
                                  style: AppType.bodySmall()
                                      .copyWith(fontSize: 11.5)),
                            ],
                          ),
                        ),
                        const Icon(Icons.north_east,
                            size: 14, color: AppColors.textTertiary),
                      ]),
                    ),
                  ),
              ]),
            ),
        ],
      ),
    );
  }
}
