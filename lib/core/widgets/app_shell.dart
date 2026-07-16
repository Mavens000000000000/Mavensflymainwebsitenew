import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/assistant/assistant_widget.dart';
import '../constants/app_constants.dart';
import '../currency/app_currency.dart';
import '../debug_flags.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import '../i18n/app_lang.dart';
import 'brand_logo.dart';
import 'external_links.dart';
import 'floating_actions.dart';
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
  const AppShell({super.key, required this.child});

  final Widget child;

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
    final path = GoRouterState.of(context).uri.path;

    return Scaffold(
      drawer: wide ? null : _MobileDrawer(path: path),
      bottomNavigationBar: wide ? null : const MobileActionBar(),
      body: Stack(
        children: [
          // NO SelectionArea (hidden platform view splits web rendering)
          // and NO full-page gradient DecoratedBox here: a viewport-sized
          // decoration around the scroll content got composited OVER the
          // page on web (uniform pale veil). The scaffold's paper
          // background provides the same light-blue tone safely.
          Positioned.fill(
            child: SingleChildScrollView(
              controller: _controller,
              child: Column(children: [widget.child, const AppFooter()]),
            ),
          ),
          if (layerOn('n'))
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _GlassNav(scrolled: _scrolled, wide: wide, path: path),
            ),
          // Gold reading-progress bar.
          if (layerOn('b'))
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  // hasContentDimensions is the ONLY safe gate here:
                  // before the first scroll layout, maxScrollExtent/pixels
                  // THROW (null-check inside Flutter). That crash replaced
                  // this full-viewport subtree with release-mode's gray
                  // ErrorWidget — the recurring "page veil".
                  double progress = 0;
                  if (_controller.hasClients) {
                    final pos = _controller.positions.first;
                    if (pos.hasContentDimensions &&
                        pos.hasPixels &&
                        pos.maxScrollExtent > 0) {
                      progress = (pos.pixels / pos.maxScrollExtent).clamp(
                        0.0,
                        1.0,
                      );
                    }
                  }
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: progress,
                      child: Container(
                        height: 2.5,
                        decoration: const BoxDecoration(
                          gradient: AppColors.goldGradient,
                        ),
                      ),
                    ),
                  );
                },
              ),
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
        ],
      ),
    );
  }
}

class _GlassNav extends ConsumerWidget {
  const _GlassNav({
    required this.scrolled,
    required this.wide,
    required this.path,
  });

  final bool scrolled;
  final bool wide;
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onDark = !scrolled;
    final lang = ref.watch(langProvider);
    final currency = ref.watch(currencyProvider);
    // No BackdropFilter: full-width backdrop blur re-rasterizes the whole
    // page every scrolled frame on Flutter web — the main source of jank.
    // A near-opaque fill keeps the frosted look at zero cost.
    return ClipRect(
      child: AnimatedContainer(
        duration: AppMotion.base,
        curve: AppMotion.easeOut,
        height: 76,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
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
                  icon: Icon(
                    Icons.menu,
                    color: onDark ? Colors.white : AppColors.ink900,
                  ),
                ),
              ),
            _Logo(onDark: onDark, onTap: () => context.go('/')),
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
            // Language toggle
            TextButton(
              onPressed: () => ref.read(langProvider.notifier).toggle(),
              style: TextButton.styleFrom(
                foregroundColor: onDark ? Colors.white : AppColors.ink800,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: Text(
                lang == AppLang.en ? 'اردو' : 'EN',
                style: AppType.button().copyWith(
                  fontSize: 13,
                  color: onDark ? AppColors.gold300 : AppColors.gold700,
                ),
              ),
            ),
            // Currency selector
            PopupMenuButton<AppCurrency>(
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
            const SizedBox(width: AppSpace.sm),
            if (wide)
              IconButton(
                tooltip: 'Call ${AppConstants.whatsappDisplay}',
                onPressed: openPhone,
                icon: Icon(
                  Icons.call,
                  size: 20,
                  color: onDark ? Colors.white : AppColors.ink800,
                ),
              ),
            _WhatsAppPill(compact: !wide),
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
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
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
    );
  }
}

class _WhatsAppPill extends ConsumerWidget {
  const _WhatsAppPill({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    return FilledButton.icon(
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
    );
  }
}

class _MobileDrawer extends ConsumerWidget {
  const _MobileDrawer({required this.path});
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    return Drawer(
      backgroundColor: Colors.white,
      child: ListView(
        children: [
          Container(
            decoration: const BoxDecoration(gradient: AppColors.inkGradient),
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              56,
              AppSpace.lg,
              AppSpace.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandLogo(height: 64, onDark: true),
                const SizedBox(height: AppSpace.sm),
                Text(
                  AppConstants.tagline,
                  style: AppType.bodySmall(color: AppColors.textOnDarkMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          for (final item in [..._navItems, ..._drawerExtraItems])
            ListTile(
              leading: Icon(
                item.icon,
                color: path == item.path ? AppColors.gold600 : AppColors.ink800,
              ),
              title: Text(
                _navLabel(lang, item),
                style: AppType.button().copyWith(
                  color: path == item.path
                      ? AppColors.ink900
                      : AppColors.textSecondary,
                ),
              ),
              selected: path == item.path,
              selectedTileColor: AppColors.gold100.withValues(alpha: .5),
              onTap: () {
                Navigator.of(context).pop();
                context.go(item.path);
              },
            ),
        ],
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({required this.onTap, required this.onDark});
  final VoidCallback onTap;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: BrandLogo(height: 52, onDark: onDark),
      ),
    );
  }
}
