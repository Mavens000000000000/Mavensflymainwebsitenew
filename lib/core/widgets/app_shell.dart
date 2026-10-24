import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/firebase/firebase_bootstrap.dart';
import '../../features/assistant/assistant_widget.dart';
import '../../features/shortlist/shortlist.dart';
import '../constants/app_constants.dart';
import '../currency/app_currency.dart';
import 'focus_ring.dart';
import '../debug_flags.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import '../i18n/app_lang.dart';
import '../seo/page_titles.dart';
import 'brand_logo.dart';
import 'external_links.dart';
import 'floating_actions.dart';
import 'depth_3d.dart';
import 'footer.dart';
import 'responsive.dart';

class _NavItem {
  const _NavItem(this.key, this.path, this.icon);
  final String key;
  final String path;
  final IconData icon;
}

const _navItems = [
  _NavItem('nav.home', '/', Icons.home_outlined),
  _NavItem('nav.umrah', '/umrah-packages', Icons.mosque_outlined),
  _NavItem('nav.tours', '/tours', Icons.tour_outlined),
  _NavItem('nav.destinations', '/destinations', Icons.public_outlined),
  _NavItem('nav.visas', '/visas', Icons.approval_outlined),
  _NavItem('nav.guides', '/guides', Icons.menu_book_outlined),
  _NavItem('nav.about', '/about', Icons.info_outline),
];

/// Extra links shown in the mobile drawer (and reachable from the footer).
const _drawerExtraItems = [
  _NavItem('My Account', '/account', Icons.person_outline),
  _NavItem('Track My Request', '/track', Icons.wifi_tethering),
  _NavItem('Umrah Visa', '/umrah-visa-assistance', Icons.badge_outlined),
  _NavItem(
    'Travel Assistant',
    '/travel-assistant',
    Icons.support_agent_outlined,
  ),
  _NavItem('Contact', '/contact', Icons.call_outlined),
  _NavItem('FAQs', '/faqs', Icons.help_outline),
  _NavItem('Reviews', '/reviews', Icons.star_outline),
];

String _navLabel(AppLang lang, _NavItem item) =>
    item.key.startsWith('nav.') ? L.t(lang, item.key) : item.key;

/// Responsive scaffold with a floating glass navigation bar:
/// transparent over the dark hero, frosted white once the page scrolls.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.child, this.location});

  final Widget child;

  /// Current path, supplied only by the router's `errorBuilder`.
  ///
  /// The shell also wraps the 404 page, where no route is matched and
  /// `GoRouterState.of` throws — which in a release build swaps the
  /// whole subtree for the gray ErrorWidget, turning a 404 into a blank
  /// gray screen. Passing the location in means the lookup is skipped
  /// entirely on that path rather than being caught after the fact.
  final String? location;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final ScrollController _controller = ScrollController();
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      // The controller notifies as soon as a position ATTACHES — before
      // layout has produced pixels. Guard or this crashes the shell.
      if (!_controller.hasClients || !_controller.position.hasPixels) {
        return;
      }
      final scrolled = _controller.offset > 24;
      if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = !context.isMobile;
    final path =
        widget.location ?? GoRouterState.of(context).uri.path;

    // Per-route document title. prerender.mjs already stamps a unique
    // <title> into each route's HTML, but MaterialApp's `title:` used to
    // overwrite it with the brand name alone the moment Flutter booted —
    // so all 94 distinct titles collapsed into one for anything running
    // JavaScript (Googlebot included), and every tab, bookmark and
    // history entry read the same. This Title sits BELOW MaterialApp's,
    // so it wins, and it restores the exact string the crawler was
    // served. Routes with no SEO entry (admin, account) fall back to the
    // brand name.
    return Title(
      title: pageTitle(path),
      color: AppColors.ink800,
      child: Scaffold(
      drawer: wide ? null : _MobileDrawer(path: path),
      bottomNavigationBar: wide ? null : MobileActionBar(path: path),
      body: Stack(
        children: [
          // NO SelectionArea (hidden platform view splits web rendering)
          // and NO full-page gradient DecoratedBox here: a viewport-sized
          // decoration around the scroll content got composited OVER the
          // page on web (uniform pale veil). The scaffold's paper
          // background provides the same light-blue tone safely.
          // Grading for the light half of the page, behind the scroll
          // rather than inside it, so it reads as one lit room instead of
          // a value repeated per section.
          const Positioned.fill(child: AtmosphericGround()),
          Positioned.fill(
            child: SingleChildScrollView(
              controller: _controller,
              child: Column(children: [
                // FAIL-VISIBLE backend banner (Phase B, 2026-10-25):
                // when Firebase never initialised, the package lists
                // below fall back to bundled sample data (see
                // repositories.dart). That fallback is honest only if
                // the visitor can SEE it. This banner is the visibility:
                // it renders on every shell page while
                // FirebaseBootstrap.backendFailed, rebuilds off the
                // bootstrap's state notifier (so it clears the moment a
                // background init or a Retry succeeds), and it sits at
                // the top of the scroll content, where every page load
                // starts. It scrolls away with the page — a fixed overlay
                // would collide with the floating glass nav — but a
                // visitor who never scrolls still sees it first.
                ValueListenableBuilder<int>(
                  valueListenable: FirebaseBootstrap.state,
                  builder: (context, _, __) =>
                      FirebaseBootstrap.backendFailed
                          ? const _BackendOfflineBanner()
                          : const SizedBox.shrink(),
                ),
                widget.child,
                const AppFooter(),
              ]),
            ),
          ),
          if (layerOn('n'))
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _GlassNav(
                  scrolled: _scrolled,
                  wide: wide,
                  path: path,
                  // The 404 page has no dark hero under the header.
                  // `location` is supplied only by the router's
                  // errorBuilder, so its presence IS the signal.
                  overLightTop: widget.location != null),
            ),
          // Gold reading-progress bar.
          if (layerOn('b'))
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _ReadingProgressBar(controller: _controller),
            ),
          if (wide)
            const Positioned(
              right: 28,
              bottom: 28,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AssistantBubble(),
                  SizedBox(height: AppSpace.sm + 4),
                  WhatsAppBubble(),
                ],
              ),
            )
          else
            const Positioned(right: 12, bottom: 12, child: AssistantBubble()),
          // Comparison tray. Mounted app-wide because a shortlist is
          // built across the homepage, the packages list and individual
          // detail pages — scoping it to one screen would drop the
          // selection on the first navigation. It occupies nothing and
          // ignores pointers while the list is empty.
          //
          // Kept clear of the floating bubbles on desktop; on phones the
          // MobileActionBar already owns the bottom edge, so the tray is
          // inset above it rather than layered on top.
          Positioned(
            left: 0,
            right: wide ? 116 : 0,
            bottom: 0,
            // Measured, not guessed: on a 390x844 phone the assistant
            // bubble occupies 700-758 and the tray's full-width Compare
            // button was landing at 658-718, so the bubble was sitting
            // on top of the primary action. 74 lifts the tray clear of
            // the bubble (58px tall at bottom: 12) with a gap left over.
            // A tray that floats a little higher is fine; a Compare
            // button you cannot fully tap is not.
            child: ShortlistTray(bottomInset: wide ? 0 : 74),
          ),
        ],
      ),
      ),
    );
  }
}

/// Banner shown while the live backend is unreachable. Plain words,
/// no jargon: a customer must understand that the prices on screen may
/// not be live before they act on them. Retry re-runs the bootstrap's
/// widening-gap attempts; success clears the banner via the state
/// notifier (see FirebaseBootstrap.backendFailed).
class _BackendOfflineBanner extends StatelessWidget {
  const _BackendOfflineBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0xFFB3261E),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_outlined, color: Colors.white, size: 20),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Live travel-desk connection failed — prices shown may be '
              'sample data. Please confirm on WhatsApp before booking.',
              style: TextStyle(color: Colors.white, fontSize: 13.5, height: 1.4),
            ),
          ),
          const SizedBox(width: 10),
          TextButton(
            onPressed: () => FirebaseBootstrap.retryUntilUp(),
            child: const Text('Retry',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

/// The scroll-progress bar, isolated from the shell.
///
/// It used to be an AnimatedBuilder inline in the shell's Stack: every
/// scroll pixel rebuilt and re-laid-out a FractionallySizedBox gradient
/// on the hot path, and (before the page had repaint boundaries) dirtied
/// the surrounding paint too. Now the value is quantised to 0.5% steps —
/// a 2.5px bar cannot show finer anyway — so scrolling produces at most
/// 200 rebuilds across the whole page instead of one per pixel, and the
/// RepaintBoundary keeps each one inside these 2.5px.
class _ReadingProgressBar extends StatefulWidget {
  const _ReadingProgressBar({required this.controller});

  final ScrollController controller;

  @override
  State<_ReadingProgressBar> createState() => _ReadingProgressBarState();
}

class _ReadingProgressBarState extends State<_ReadingProgressBar> {
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_update);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_update);
    super.dispose();
  }

  void _update() {
    // hasContentDimensions is the ONLY safe gate here: before the first
    // scroll layout, maxScrollExtent/pixels THROW (null-check inside
    // Flutter). That crash replaced this full-viewport subtree with
    // release-mode's gray ErrorWidget — the recurring "page veil".
    double p = 0;
    if (widget.controller.hasClients) {
      final pos = widget.controller.positions.first;
      if (pos.hasContentDimensions &&
          pos.hasPixels &&
          pos.maxScrollExtent > 0) {
        p = (pos.pixels / pos.maxScrollExtent).clamp(0.0, 1.0);
      }
    }
    p = (p * 200).roundToDouble() / 200;
    if (p != _progress) setState(() => _progress = p);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: _progress,
          child: Container(
            height: 2.5,
            decoration:
                const BoxDecoration(gradient: AppColors.goldGradient),
          ),
        ),
      ),
    );
  }
}

class _GlassNav extends ConsumerWidget {
  const _GlassNav({
    required this.scrolled,
    required this.wide,
    required this.path,
    this.overLightTop = false,
  });

  final bool scrolled;
  final bool wide;
  final String path;

  /// True where the page behind the header is LIGHT at the top.
  ///
  /// The header goes white-on-transparent whenever the page is unscrolled,
  /// which is right for every route that opens on a dark hero or a dark
  /// PageHeader — and wrong for the 404 page, which opens on paper.
  /// Measured there, the logo and all seven nav labels sat at 1.07:1
  /// against the ground behind them. Not "low contrast": invisible. A
  /// visitor who follows a dead link arrived at a page with no usable
  /// navigation.
  final bool overLightTop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onDark = !scrolled && !overLightTop;
    final lang = ref.watch(langProvider);
    final currency = ref.watch(currencyProvider);
    // No BackdropFilter: full-width backdrop blur re-rasterizes the whole
    // page every scrolled frame on Flutter web — the main source of jank.
    // A near-opaque fill keeps the frosted look at zero cost.
    return ClipRect(
      child: AnimatedContainer(
        duration: AppMotion.base,
        curve: AppMotion.easeOut,
        height: wide ? 76 : 60,
        padding: EdgeInsets.symmetric(
            horizontal: wide ? AppSpace.md : AppSpace.sm),
        decoration: BoxDecoration(
          color: scrolled
              ? Colors.white.withValues(alpha: 0.97)
              : Colors.transparent,
          border: Border(
            bottom: BorderSide(
              color: scrolled ? AppColors.line : Colors.transparent,
            ),
          ),
        ),
        child: Row(
          children: [
            if (!wide)
              Builder(
                builder: (context) => IconButton(
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  // Icon-only and the only way into navigation on a
                  // phone, so it must announce as something better than
                  // an unnamed button.
                  tooltip: 'Open navigation menu',
                  icon: Icon(
                    Icons.menu,
                    color: onDark ? Colors.white : AppColors.ink900,
                  ),
                ),
              ),
            _Logo(onDark: onDark, wide: wide, onTap: () => context.go('/')),
            const Spacer(),
            if (wide)
              ..._navItems.map(
                (item) => _NavLink(
                  item: item,
                  active: path == item.path,
                  onDark: onDark,
                ),
              ),
            const SizedBox(width: AppSpace.sm),
            // Language picker: eight languages across the Muslim-travel
            // markets (Pakistan, Gulf, Türkiye, Indonesia, Malaysia,
            // Bangladesh, Francophone) — international by design.
            FocusRing(radius: AppRadius.sm,
              child: PopupMenuButton<AppLang>(
              initialValue: lang,
              tooltip: 'Language',
              onSelected: (l) => ref.read(langProvider.notifier).set(l),
              itemBuilder: (context) => [
                for (final l in AppLang.values)
                  PopupMenuItem(value: l, child: Text(l.native)),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.language,
                        size: 17,
                        color: onDark
                            ? AppColors.gold300
                            : AppColors.gold700),
                    const SizedBox(width: 5),
                    Text(
                      lang.name.toUpperCase(),
                      style: AppType.button().copyWith(
                        fontSize: 13,
                        color: onDark
                            ? AppColors.gold300
                            : AppColors.gold700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
            // Currency selector
            FocusRing(radius: AppRadius.sm,
              child: PopupMenuButton<AppCurrency>(
              initialValue: currency,
              tooltip: 'Currency',
              onSelected: (c) => ref.read(currencyProvider.notifier).set(c),
              itemBuilder: (context) => [
                for (final c in AppCurrency.values)
                  PopupMenuItem(value: c, child: Text(c.code)),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      currency.code,
                      style: AppType.button().copyWith(
                        fontSize: 13,
                        color: onDark ? Colors.white : AppColors.ink800,
                      ),
                    ),
                    Icon(
                      Icons.expand_more,
                      size: 16,
                      color: onDark ? Colors.white70 : AppColors.ink800,
                    ),
                  ],
                ),
              ),
            ),
            ),
            const SizedBox(width: AppSpace.sm),
            if (wide) ...[
              // Primary conversion CTA of the whole shell.
              FilledButton.icon(
                onPressed: () => context.go('/plan'),
                style: FilledButton.styleFrom(
                  backgroundColor:
                      onDark ? Colors.white : AppColors.ink800,
                  foregroundColor:
                      onDark ? AppColors.ink900 : Colors.white,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 18, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppRadius.pill)),
                ),
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: Text('Plan My Trip',
                    style: AppType.button().copyWith(fontSize: 13)),
              ),
              const SizedBox(width: AppSpace.sm),
              _WhatsAppPill(compact: false),
            ],
            // Phones: WhatsApp and Plan live in the bottom nav; the top
            // bar stays calm (menu · logo · language · currency).
          ],
        ),
      ),
    );
  }
}

class _NavLink extends ConsumerStatefulWidget {
  const _NavLink({
    required this.item,
    required this.active,
    required this.onDark,
  });
  final _NavItem item;
  final bool active;
  final bool onDark;

  @override
  ConsumerState<_NavLink> createState() => _NavLinkState();
}

class _NavLinkState extends ConsumerState<_NavLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    final highlighted = widget.active || _hovered;
    final Color color;
    if (widget.onDark) {
      color = highlighted ? Colors.white : AppColors.textOnDarkMuted;
    } else {
      color = highlighted ? AppColors.ink900 : AppColors.textSecondary;
    }
    // This is the whole desktop navigation — Home, Umrah, Tours,
    // Destinations, Visas, Guides, About. Every item was a bare
    // GestureDetector, so the primary nav of the site could not be
    // reached or activated from a keyboard at all, and announced no
    // link role. `selected` marks the current page, which is how a
    // screen reader user knows where they already are.
    //
    // The label comes from the child Text, so none is set here — that
    // also keeps it correct as the language switches.
    return Semantics(
      link: true,
      selected: widget.active,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _hovered = v),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              context.go(widget.item.path);
              return null;
            },
          ),
        },
        child: GestureDetector(
        onTap: () => context.go(widget.item.path),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 8),
              AnimatedDefaultTextStyle(
                duration: AppMotion.fast,
                style: AppType.button().copyWith(
                  fontSize: 14,
                  color: color,
                  fontWeight: widget.active ? FontWeight.w700 : FontWeight.w500,
                ),
                child: Text(_navLabel(lang, widget.item)),
              ),
              const SizedBox(height: 6),
              AnimatedContainer(
                duration: AppMotion.fast,
                curve: AppMotion.easeOut,
                height: 2,
                width: highlighted ? 22 : 0,
                decoration: BoxDecoration(
                  gradient: AppColors.goldGradient,
                  borderRadius: BorderRadius.circular(2),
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

class _WhatsAppPill extends ConsumerWidget {
  const _WhatsAppPill({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    return FocusRing(
      child: FilledButton.icon(
      onPressed: () => openWhatsApp(),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.whatsapp,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 14 : 20,
          vertical: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
      icon: const Icon(Icons.chat, size: 17),
      label: Text(L.t(lang, compact ? 'nav.chat' : 'nav.whatsapp')),
      ),
    );
  }
}

class _MobileDrawer extends ConsumerWidget {
  const _MobileDrawer({required this.path});
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);

    Widget tile(_NavItem item) {
      final active = path == item.path;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        child: Material(
          color: active
              ? AppColors.gold100.withValues(alpha: .6)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.sm + 2),
          // The gold fill and the dot on the right are the only signals
          // of the current page in the drawer, and neither reaches a
          // screen reader without this.
          child: Semantics(
            selected: active,
            child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.sm + 2),
            onTap: () {
              Navigator.of(context).pop();
              context.go(item.path);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(item.icon,
                      size: 20,
                      color: active
                          ? AppColors.gold700
                          : AppColors.ink600),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      _navLabel(lang, item),
                      style: AppType.button().copyWith(
                        fontSize: 14,
                        color: active
                            ? AppColors.ink950
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                  if (active)
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppColors.goldGradient,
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

    Widget sectionLabel(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(24, AppSpace.md + 2, 24, 6),
          child: Text(text.toUpperCase(),
              style: AppType.eyebrow(color: AppColors.textTertiary)
                  .copyWith(fontSize: 10, letterSpacing: 2.2)),
        );

    return Drawer(
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.horizontal(right: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Brand header with the primary planner CTA inside.
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: AppColors.inkGradient,
              borderRadius:
                  BorderRadius.only(topRight: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(
                AppSpace.lg, 52, AppSpace.lg, AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandLogo(height: 46, onDark: true),
                const SizedBox(height: AppSpace.sm),
                Text(
                  AppConstants.tagline,
                  style: AppType.bodySmall(
                          color: AppColors.textOnDarkMuted)
                      .copyWith(fontSize: 12),
                ),
                const SizedBox(height: AppSpace.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      context.go('/plan');
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.ink900,
                      padding:
                          const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.pill)),
                    ),
                    icon: const Icon(Icons.auto_awesome, size: 16),
                    label: Text('Plan My Trip',
                        style: AppType.button()
                            .copyWith(fontSize: 13.5)),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: AppSpace.lg),
              children: [
                sectionLabel('Explore'),
                for (final item in _navItems) tile(item),
                sectionLabel('Services & Help'),
                for (final item in _drawerExtraItems) tile(item),
              ],
            ),
          ),
          // Contact rail pinned at the bottom.
          Container(
            padding: const EdgeInsets.all(AppSpace.md),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: openPhone,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.ink800,
                      side: const BorderSide(color: AppColors.ink200),
                      padding:
                          const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.call, size: 16),
                    label: const Text('Call'),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => openWhatsApp(),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.whatsapp,
                      padding:
                          const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.chat, size: 16),
                    label: const Text('WhatsApp'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo(
      {required this.onTap, required this.onDark, required this.wide});
  final VoidCallback onTap;
  final bool onDark;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    // BrandLogo paints the wordmark, so there is no text for the
    // semantics tree to pick up — this was the first tab stop on every
    // page and it announced as an unnamed button.
    return Semantics(
      link: true,
      label: 'MavensFly Travel & Tours — go to homepage',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          // Phones get a compact lockup so the bar breathes; the full-size
          // logo belongs to desktop.
          child: BrandLogo(height: wide ? 52 : 38, onDark: onDark),
        ),
      ),
    );
  }
}

