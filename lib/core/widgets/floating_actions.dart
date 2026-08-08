import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../design/tokens.dart';
import '../design/typography.dart';
import 'external_links.dart';

/// Desktop: pulsing WhatsApp bubble bottom-right.
class WhatsAppBubble extends StatefulWidget {
  const WhatsAppBubble({super.key});

  @override
  State<WhatsAppBubble> createState() => _WhatsAppBubbleState();
}

class _WhatsAppBubbleState extends State<WhatsAppBubble>
    with SingleTickerProviderStateMixin {
  // Started in didChangeDependencies, not here: whether it should run at
  // all depends on MediaQuery, which is not readable from a field
  // initializer.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The ring expands out of the button and fades, forever, on every
    // page. Nothing stops it and there is no control to pause it, so
    // under reduced motion it must not start at all.
    if (AppMotion.reduced(context)) {
      if (_pulse.isAnimating) _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Box size is unchanged so the desktop stack does not reflow — only
    // the ring stops being painted.
    final still = AppMotion.reduced(context);
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (!still)
            AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              final t = _pulse.value;
              return Container(
                width: 58 + 26 * t,
                height: 58 + 26 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.whatsapp.withValues(alpha: (1 - t) * 0.55),
                    width: 2,
                  ),
                ),
              );
            },
          ),
          Material(
            color: AppColors.whatsapp,
            shape: const CircleBorder(),
            elevation: 6,
            // Icon-only, so nothing here describes the action — a
            // screen reader announced a bare button. The label has to
            // be spelled out.
            child: Semantics(
              button: true,
              label: 'Chat with us on WhatsApp',
              excludeSemantics: true,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => openWhatsApp(
                  message:
                      'Assalam o Alaikum! I\'m visiting your website and '
                      'need assistance.',
                ),
                child: const SizedBox(
                  width: 58,
                  height: 58,
                  child: Icon(Icons.chat, color: Colors.white, size: 26),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mobile: sticky bottom conversion bar — Call, WhatsApp, Book.
/// Premium app-style bottom navigation for phones: one calm white
/// surface, five destinations, and a raised gradient "Plan" button in
/// the center — the pattern of world-class consumer travel apps, in
/// place of the old three loud color blocks.
class MobileActionBar extends ConsumerWidget {
  const MobileActionBar({super.key, required this.path});

  /// Current path, passed down by AppShell. Read from the shell rather
  /// than via GoRouterState.of here, because this bar also renders on
  /// the 404 page where no route is matched and the lookup throws.
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {

    Widget tab(
      IconData icon,
      IconData activeIcon,
      String label,
      String? route, {
      Color? tint,
      VoidCallback? onTap,
    }) {
      final active = route != null && path == route;
      return Expanded(
        // The label Text below already reads out, but nothing told a
        // screen reader which tab is the current page — the gold pill
        // and scale-up are purely visual.
        child: Semantics(
          selected: active,
          child: InkWell(
          onTap: onTap ?? () => context.go(route!),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.only(top: 9, bottom: 7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Active tab breathes: a tinted pill grows behind the
                // icon while it scales with a springy curve — the
                // micro-motion of premium consumer apps.
                AnimatedContainer(
                  duration: AppMotion.base,
                  curve: AppMotion.easeOut,
                  padding: EdgeInsets.symmetric(
                      horizontal: active ? 14 : 0, vertical: 2),
                  decoration: BoxDecoration(
                    color: active
                        ? AppColors.gold100.withValues(alpha: 0.8)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: AnimatedScale(
                    scale: active ? 1.15 : 1.0,
                    duration: AppMotion.base,
                    curve: Curves.easeOutBack,
                    child: Icon(
                      active ? activeIcon : icon,
                      size: 23,
                      color: active
                          ? AppColors.ink800
                          : tint ?? AppColors.textTertiary,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: AppType.button().copyWith(
                    fontSize: 10,
                    letterSpacing: 0.1,
                    color: active ? AppColors.ink800 : AppColors.textTertiary,
                  ),
                ),
                const SizedBox(height: 3),
                AnimatedContainer(
                  duration: AppMotion.fast,
                  height: 3,
                  width: active ? 16 : 0,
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

    // Floating dock: detached from the edges, fully rounded, deep soft
    // shadow — the premium travel-app pattern instead of a flat strip.
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.line),
          boxShadow: [
            BoxShadow(
              color: AppColors.ink950.withValues(alpha: 0.16),
              blurRadius: 30,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        clipBehavior: Clip.none,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 62,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                tab(Icons.home_outlined, Icons.home_rounded, 'Home', '/'),
                tab(
                  Icons.storefront_outlined,
                  Icons.storefront_rounded,
                  'Explore',
                  '/services',
                ),
                // Center: raised Plan button.
                Expanded(
                  child: Center(
                    // The raised centre button in the mobile dock — the
                    // most prominent control on a phone, and the only one
                    // here that was a bare GestureDetector while its five
                    // siblings are InkWells. It announced nothing and had
                    // no keyboard path.
                    child: Semantics(
                      button: true,
                      label: 'Plan my trip',
                      child: GestureDetector(
                      onTap: () => context.go('/plan'),
                      child: Transform.translate(
                        offset: const Offset(0, -12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                gradient: AppColors.inkGradient,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.ink800.withValues(
                                      alpha: 0.35,
                                    ),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.auto_awesome,
                                color: AppColors.gold300,
                                size: 22,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Plan Trip',
                              style: AppType.button().copyWith(
                                fontSize: 9.5,
                                color: AppColors.ink800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ),
                    ),
                  ),
                ),
                tab(
                  Icons.chat_bubble_outline,
                  Icons.chat_bubble,
                  'WhatsApp',
                  null,
                  tint: AppColors.whatsapp,
                  onTap: () => openWhatsApp(),
                ),
                tab(
                  Icons.grid_view_outlined,
                  Icons.grid_view_rounded,
                  'Menu',
                  null,
                  onTap: () => Scaffold.of(context).openDrawer(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
