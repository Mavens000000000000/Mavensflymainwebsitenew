/// Premium top bar for the MavensFly console.
///
/// ── DESIGN CONTRACT ─────────────────────────────────────────────────
///
/// Mirrors the existing `_TopBar` in `admin_dashboard.dart` control
/// for control — no invented buttons, no decorative actions. Every
/// control the old bar had is here, wired through callbacks the
/// dashboard supplies:
///
///   back / forward (console's own trail) · CONSOLE › clickable group
///   breadcrumb + page title · search pill (Ctrl/Cmd+K; lands on
///   Quotations, where search lives — the command palette is B2) ·
///   date pill · notification bell with amber dot (the count stays
///   in its tooltip) · console brightness toggle · view-website ·
///   account menu (identity header, view website, sign out).
///
/// The notification *dialog* stays in the dashboard (it owns
/// `_NotificationCentre`); this bar only raises `onOpenNotifications`.
/// The avatar keeps the existing gradient + initial + name + role chip
/// identity, and gains a real account menu on tap. Colours from `cc`
/// only; type from `AppType` (brand Montserrat/Nunito).
library;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';

/// Console top bar. All actions are callbacks — the dashboard owns
/// the behaviour, exactly as before.
class AdminTopBar extends StatelessWidget {
  const AdminTopBar({
    super.key,
    required this.title,
    required this.group,
    required this.me,
    required this.showMenuButton,
    required this.onMenuPressed,
    this.onBack,
    this.onForward,
    this.onGroup,
    this.onSearch,
    required this.dueCount,
    required this.onOpenNotifications,
    required this.isDark,
    required this.onToggleBrightness,
    required this.onViewWebsite,
    required this.onSignOut,
  });

  final String title;
  final String group;
  final StaffMember me;

  /// True on narrow screens: show the drawer hamburger.
  final bool showMenuButton;
  final VoidCallback onMenuPressed;

  /// Null when there is nowhere to go — a disabled control that says
  /// so beats one that looks live and does nothing.
  final VoidCallback? onBack;
  final VoidCallback? onForward;

  /// Jumps to the first section of the current group. Null hides the
  /// group crumb's tap target (the crumb still reads as a label).
  final VoidCallback? onGroup;

  /// The search pill's tap (redesign B1). Null hides the pill — a
  /// search box that goes nowhere is worse than none.
  final VoidCallback? onSearch;

  final int dueCount;
  final VoidCallback onOpenNotifications;

  final bool isDark;
  final VoidCallback onToggleBrightness;
  final VoidCallback onViewWebsite;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 760;
    final isSuper = me.department == Department.superAdmin;
    // Real context, not decoration: the actual calendar date, so an
    // operator always knows which day the figures on screen belong to.
    final today = DateFormat('EEE, d MMM yyyy').format(DateTime.now());
    return Container(
      // 52px: ten pixels of chrome on every screen is ten pixels of
      // rows an operator cannot see.
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.surface,
        // E1 separation: the bar sits ON the page, and the shadow only
        // separates it from the wash.
        border: Border(bottom: BorderSide(color: cc.line)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F004577),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          if (showMenuButton)
            IconButton(
              onPressed: onMenuPressed,
              icon: Icon(Icons.menu, color: cc.ink800),
              tooltip: 'Open navigation',
            ),
          _TrailButton(
            icon: Icons.arrow_back,
            tooltip: onBack == null ? 'Nothing to go back to' : 'Back',
            onPressed: onBack,
          ),
          _TrailButton(
            icon: Icons.arrow_forward,
            tooltip: onForward == null ? 'Nothing ahead' : 'Forward',
            onPressed: onForward,
          ),
          const SizedBox(width: 4),
          if (wide) ...[
            // The console root of the breadcrumb (redesign B1). A
            // label, not a button: the group crumb beside it is the
            // clickable step.
            Text('CONSOLE',
                style: AppType.labelSmall(color: cc.textTertiary)),
            Icon(Icons.chevron_right, size: 14, color: cc.textTertiary),
            const SizedBox(width: 2),
            if (group.isNotEmpty) ...[
              InkWell(
                onTap: onGroup,
                borderRadius: BorderRadius.circular(AppRadius.xs),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6, vertical: 3),
                  child: Text(group,
                      style:
                          AppType.labelSmall(color: cc.textTertiary)),
                ),
              ),
              Icon(Icons.chevron_right, size: 14, color: cc.textTertiary),
              const SizedBox(width: 2),
            ],
          ],
          Flexible(
            child: Text(title,
                overflow: TextOverflow.ellipsis,
                style: AppType.h3().copyWith(fontSize: 15)),
          ),
          // Search pill (redesign B1): centred, capped at the
          // mockup's 520px. Hidden on narrow bars, where the title
          // and the controls need the room more.
          if (wide && onSearch != null)
            Flexible(
              flex: 2,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: _SearchPill(onTap: onSearch!),
                ),
              ),
            ),
          // Date/context chip — the real date, muted but AA-passing.
          if (wide) ...[
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: cc.surface,
                border: Border.all(color: cc.line),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.calendar_today_outlined,
                      size: 13, color: cc.ink700),
                  const SizedBox(width: 6),
                  Text(today,
                      style: AppType.labelSmall(color: cc.ink800)
                          .copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
          const SizedBox(width: 8),
          // Notification bell with amber dot (dialog owned by the
          // dashboard — this bar only raises the callback).
          Stack(children: [
            IconButton(
              tooltip: dueCount == 0
                  ? 'Notifications'
                  : '$dueCount unread notifications',
              onPressed: onOpenNotifications,
              icon: Icon(Icons.notifications_none, color: cc.ink800),
            ),
            if (dueCount > 0)
              Positioned(
                right: 10,
                top: 10,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    // Amber dot (redesign B1, per the mockup): the
                    // count itself stays in the bell's tooltip.
                    color: cc.warning,
                    shape: BoxShape.circle,
                    border: Border.all(color: cc.surface, width: 2),
                  ),
                ),
              ),
          ]),
          _BarDivider(),
          IconButton(
            tooltip: isDark ? 'Switch to light' : 'Switch to dark',
            onPressed: onToggleBrightness,
            icon: Icon(
                isDark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                color: cc.ink800),
          ),
          IconButton(
            tooltip: 'View website',
            onPressed: onViewWebsite,
            icon: Icon(Icons.storefront_outlined, color: cc.ink800),
          ),
          _BarDivider(),
          const SizedBox(width: 4),
          _AccountMenu(
            me: me,
            isSuper: isSuper,
            wide: wide,
            onViewWebsite: onViewWebsite,
            onSignOut: onSignOut,
          ),
        ],
      ),
    );
  }
}

/// The top bar's search pill (redesign B1). A real control, not a
/// picture of one: tapping it (or Ctrl/Cmd+K, wired by the
/// dashboard) goes to Quotations, where search lives. The command
/// palette replaces this landing in B2.
class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: cc.paper,
          border: Border.all(color: cc.line),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          children: [
            Icon(Icons.search, size: 16, color: cc.textTertiary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Search quotations, customers, bookings…',
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(
                        fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: cc.surface,
                border: Border.all(color: cc.line),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Ctrl K',
                style: AppType.bodySmall(color: cc.textSecondary)
                    .copyWith(
                        fontSize: 11, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hairline vertical divider between top-bar control groups — quiet
/// rhythm, not decoration.
class _BarDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 24,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: cc.line,
    );
  }
}

class _TrailButton extends StatelessWidget {
  const _TrailButton(
      {required this.icon, required this.tooltip, this.onPressed});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      onPressed: onPressed,
      // Explicit console icon colour like the bell beside it — the
      // theme default is a shade off on this bar and the two controls
      // sat at different strengths.
      icon: Icon(icon, color: cc.ink800),
    );
  }
}

/// Identity chip (avatar + name + role) that opens the account menu.
/// The menu holds only real actions: an identity header (not a
/// button), View website, Sign out.
class _AccountMenu extends StatelessWidget {
  const _AccountMenu({
    required this.me,
    required this.isSuper,
    required this.wide,
    required this.onViewWebsite,
    required this.onSignOut,
  });

  final StaffMember me;
  final bool isSuper;
  final bool wide;
  final VoidCallback onViewWebsite;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final displayName =
        me.name.isNotEmpty ? me.name : me.email.split('@').first;
    // Same guard as the sidebar user card: `[0]` on an empty string
    // throws, so the initial degrades to '?' instead of the menu.
    final initial = (me.name.isNotEmpty ? me.name : me.email);
    final initialChar = initial.isNotEmpty ? initial[0].toUpperCase() : '?';
    return PopupMenuButton<String>(
      tooltip: 'Account',
      offset: const Offset(0, 44),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm)),
      color: cc.surface,
      onSelected: (v) {
        if (v == 'website') onViewWebsite();
        if (v == 'signout') onSignOut();
      },
      itemBuilder: (_) => [
        // Identity header — information, not an action.
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(displayName,
                  style: AppType.bodySmall(color: cc.ink800)),
              const SizedBox(height: 2),
              Text(me.email,
                  style: AppType.labelSmall(color: cc.textTertiary)),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'website',
          child: Row(children: [
            Icon(Icons.storefront_outlined,
                size: 18, color: cc.textSecondary),
            const SizedBox(width: 10),
            Text('View website',
                style: AppType.bodySmall(color: cc.ink800)),
          ]),
        ),
        PopupMenuItem<String>(
          value: 'signout',
          child: Row(children: [
            Icon(Icons.logout, size: 18, color: cc.error),
            const SizedBox(width: 10),
            Text('Sign out',
                style: AppType.bodySmall(color: cc.error)),
          ]),
        ),
      ],
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: cc.mist,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(
                gradient: AppColors.goldGradient,
                shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(initialChar,
                style:
                    AppType.h3(color: Colors.white).copyWith(fontSize: 14)),
          ),
          if (wide) ...[
            const SizedBox(width: 8),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(displayName,
                    style: AppType.h3().copyWith(fontSize: 12.5)),
                Text(
                    isSuper
                        ? 'CEO / SUPER ADMIN'
                        : me.department.label.toUpperCase(),
                    style: AppType.eyebrow(color: cc.gold700)
                        .copyWith(fontSize: 8, letterSpacing: 1.2)),
              ],
            ),
            Icon(Icons.expand_more,
                size: 16, color: cc.textTertiary),
          ],
        ]),
      ),
    );
  }
}
