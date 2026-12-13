/// Premium top bar for the MavensFly console.
///
/// ── DESIGN CONTRACT ─────────────────────────────────────────────────
///
/// Mirrors the existing `_TopBar` in `admin_dashboard.dart` control
/// for control — no invented buttons, no decorative actions. Every
/// control the old bar had is here, wired through callbacks the
/// dashboard supplies:
///
///   back / forward (console's own trail) · clickable group
///   breadcrumb › page title · search pill (Ctrl/Cmd+K; lands on
///   Quotations, where search lives — the command palette is B2) ·
///   date pill · notification bell with amber dot (the count stays
///   in its tooltip) · console brightness toggle · view-website ·
///   account menu (identity header, view website, sign out).
///
/// What the bar shows follows its own width (see `build`): the title
/// always, then the name beside the avatar, the breadcrumb, and last
/// the search pill and the date.
///
/// The notification *dialog* stays in the dashboard (it owns
/// `_NotificationCentre`); this bar only raises `onOpenNotifications`.
/// The avatar is the same navy disc with the initial as on the side
/// menu's user card, and opens a real account menu on tap. Colours
/// from `cc` only; type from `AppType`.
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
    this.showWebsite = true,
    required this.onSignOut,
    this.onHelp,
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

  /// False in the installed app: it is the business console, with no
  /// way out to the public website.
  final bool showWebsite;
  final VoidCallback onSignOut;

  /// Keyboard shortcuts and the update check.
  final VoidCallback? onHelp;

  /// A rail heading ("CONTENT & SYSTEM") as a person writes it
  /// ("Content & system").
  static String _crumb(String g) =>
      g.isEmpty ? g : g[0].toUpperCase() + g.substring(1).toLowerCase();

  /// The narrowest search pill worth showing. Its own icon, padding
  /// and the Ctrl K chip take 109 px, so under 160 the hint is cut to
  /// a word or less and the pill is left out instead.
  static const _minSearchWidth = 160.0;

  /// The least room the title keeps beside the search pill. The title
  /// comes first: a pill that would squeeze it below this is left out,
  /// so "Twilio / WhatsApp Setup" is not cut to make room for a hint.
  static const _minTitleBesideSearch = 120.0;

  @override
  Widget build(BuildContext context) {
    // The bar's OWN width decides what it shows, not the window's.
    // Beside the open side menu the bar is 248 px narrower than the
    // window, and a tablet has no side menu at all: one rule written
    // for the window left the title a few pixels between 761 and
    // about 960 px and pushed the search pill's contents out of it.
    return LayoutBuilder(builder: (context, box) => _bar(box.maxWidth));
  }

  Widget _bar(double width) {
    // Phone width (layout restructure S-6): below 640 the trail
    // buttons and view-website leave the bar for the account menu,
    // so menu + title + bell + brightness + avatar keep the row
    // usable at 390px instead of ellipsising the title to nothing.
    final compact = width < 640;
    // What joins the bar as it widens, the title always first: the
    // name beside the avatar above 760 (where it always was), the
    // breadcrumb from 900, the date from 1000, and the search pill
    // from 1000 once there is room for it. At every step the title
    // keeps at least 120 px, with touch-sized or desktop buttons, the
    // menu button and the longest name (test/console_shell_test.dart).
    final showName = width > 760;
    final showCrumb = width >= 900;
    final showSearchAndDate = width >= 1000;
    final isSuper = me.department == Department.superAdmin;
    // Real context, not decoration: the actual calendar date, so an
    // operator always knows which day the figures on screen belong to.
    final today = DateFormat('EEE, d MMM yyyy').format(DateTime.now());
    return Container(
      // 56px, flat (2026-12-08): the bar sits on the same white plane
      // as the rail, parted from the page by one hairline. A shadow
      // under it made the bar the heaviest thing on a quiet screen.
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        border: Border(bottom: BorderSide(color: cc.line)),
      ),
      child: Row(
        children: [
          if (showMenuButton)
            IconButton(
              onPressed: onMenuPressed,
              icon: Icon(Icons.menu, color: cc.ink800),
              tooltip: 'Open navigation',
            ),
          // Trail buttons: bar controls on wider screens, account-menu
          // items below 640 (S-6) — same callbacks either way.
          if (!compact) ...[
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
          ],
          if (showCrumb) ...[
            // Where you are, in words a person says: the department,
            // then the page. The group crumb stays the clickable step
            // (it jumps to the first screen of its group); it reads in
            // sentence case at a legible size instead of 9 px capitals.
            if (group.isNotEmpty) ...[
              InkWell(
                onTap: onGroup,
                borderRadius: BorderRadius.circular(AppRadius.xs),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6, vertical: 4),
                  child: Text(_crumb(group),
                      style: AppType.bodySmall(color: cc.textTertiary)
                          .copyWith(fontSize: 13)),
                ),
              ),
              Icon(Icons.chevron_right, size: 16, color: cc.textTertiary),
              const SizedBox(width: 4),
            ],
          ],
          // Title and search pill share ONE Expanded, so whatever they
          // do between themselves the bell, the date and the account
          // chip stay against the right edge and never slide when the
          // title changes length.
          Expanded(
            child: LayoutBuilder(builder: (context, slot) {
              final heading = Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3().copyWith(fontSize: 16));
              // On a phone every pixel goes to the title: 4, not 12,
              // is what lets "Finance Dashboard" fit at 390.
              final gap = compact ? 4.0 : 12.0;
              // Title 2 parts, pill 3. A pill that would get less
              // than [_minSearchWidth], or leave the title less than
              // [_minTitleBesideSearch], is left out and the title
              // takes the room: half a pill helps nobody. At 2 to 3
              // the title's rule is the stricter one; both are
              // written down so changing the shares breaks neither.
              final pillWidth = (slot.maxWidth - gap) * 3 / 5;
              final titleWidth = (slot.maxWidth - gap) * 2 / 5;
              if (!showSearchAndDate ||
                  onSearch == null ||
                  pillWidth < _minSearchWidth ||
                  titleWidth < _minTitleBesideSearch) {
                return Padding(
                  padding: EdgeInsets.only(right: gap),
                  child: Align(
                      alignment: Alignment.centerLeft, child: heading),
                );
              }
              return Row(children: [
                Expanded(flex: 2, child: heading),
                SizedBox(width: gap),
                // Search pill (redesign B1): centred in its share,
                // capped at the mockup's 520px.
                Expanded(
                  flex: 3,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: _SearchPill(onTap: onSearch!),
                    ),
                  ),
                ),
              ]);
            }),
          ),
          // Date/context chip — the real date, muted but AA-passing.
          if (showSearchAndDate) ...[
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
                      style: AppType.bodySmall(color: cc.textSecondary)
                          .copyWith(
                              fontSize: 12, fontWeight: FontWeight.w500)),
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
          // The two hairlines are rhythm for a wide bar. On a phone
          // their 26 px are the difference between "Finance Dashboard"
          // and "Finance Dash…", so they stay out.
          if (!compact) _BarDivider(),
          IconButton(
            tooltip: isDark ? 'Switch to light' : 'Switch to dark',
            onPressed: onToggleBrightness,
            icon: Icon(
                isDark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                color: cc.ink800),
          ),
          // View website: a bar button on wider screens; below 640
          // (S-6) it lives only in the account menu, where it already
          // existed — the bar keeps menu + title + bell + brightness
          // + avatar.
          if (!compact && showWebsite)
            IconButton(
              tooltip: 'View website',
              onPressed: onViewWebsite,
              icon: Icon(Icons.storefront_outlined, color: cc.ink800),
            ),
          if (!compact) _BarDivider(),
          const SizedBox(width: 4),
          _AccountMenu(
            me: me,
            isSuper: isSuper,
            showName: showName,
            compact: compact,
            onBack: onBack,
            onForward: onForward,
            onViewWebsite: onViewWebsite,
            showWebsite: showWebsite,
            onSignOut: onSignOut,
            onHelp: onHelp,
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
                    .copyWith(fontSize: 13.5),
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
    required this.showName,
    required this.compact,
    required this.onBack,
    required this.onForward,
    required this.onViewWebsite,
    this.showWebsite = true,
    required this.onSignOut,
    this.onHelp,
  });

  final StaffMember me;
  final bool isSuper;

  /// True where the bar has room for the name and role beside the
  /// avatar; false leaves the avatar alone in its ring.
  final bool showName;

  /// Below 640 (S-6) the trail buttons leave the bar; Back/Forward
  /// appear here instead, enabled exactly when the bar buttons
  /// would have been.
  final bool compact;
  final VoidCallback? onBack;
  final VoidCallback? onForward;
  final VoidCallback onViewWebsite;

  /// False in the installed app: it is the business console, with no
  /// way out to the public website.
  final bool showWebsite;
  final VoidCallback onSignOut;

  /// Keyboard shortcuts and the update check.
  final VoidCallback? onHelp;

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
        if (v == 'back') onBack?.call();
        if (v == 'forward') onForward?.call();
        if (v == 'website') onViewWebsite();
        if (v == 'help') onHelp?.call();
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
        // Compact only (S-6): the trail, moved off the bar. Disabled
        // states mirror the bar buttons' tooltips — nowhere to go is
        // said, not hidden.
        if (compact) ...[
          PopupMenuItem<String>(
            value: 'back',
            enabled: onBack != null,
            child: Row(children: [
              Icon(Icons.arrow_back,
                  size: 18, color: cc.textSecondary),
              const SizedBox(width: 10),
              Text('Back',
                  style: AppType.bodySmall(color: cc.ink800)),
            ]),
          ),
          PopupMenuItem<String>(
            value: 'forward',
            enabled: onForward != null,
            child: Row(children: [
              Icon(Icons.arrow_forward,
                  size: 18, color: cc.textSecondary),
              const SizedBox(width: 10),
              Text('Forward',
                  style: AppType.bodySmall(color: cc.ink800)),
            ]),
          ),
        ],
        if (showWebsite)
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
        if (onHelp != null)
          PopupMenuItem<String>(
            value: 'help',
            child: Row(children: [
              Icon(Icons.keyboard_outlined,
                  size: 18, color: cc.textSecondary),
              const SizedBox(width: 10),
              Text('Shortcuts & updates',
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
        // A pill around avatar + name on a wide bar; a ring around
        // the avatar alone on a phone.
        // 6 around the 30 px avatar plus the border is 44 x 44: on a
        // phone this chip is the only way to Sign out.
        padding: showName
            ? const EdgeInsets.fromLTRB(5, 5, 10, 5)
            : const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: cc.paper,
          border: Border.all(color: cc.line),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
                // The same navy disc as the rail's user card, so the
                // two places a person sees themselves match. onAccent
                // flips with the fill in dark mode.
                color: cc.ink800,
                shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(initialChar,
                style: AppType.h3(color: cc.onAccent)
                    .copyWith(fontSize: 14)),
          ),
          if (showName) ...[
            const SizedBox(width: 8),
            // Capped: a long name or department ("Muhammad Abdullah
            // Rehman", "TRANSPORT DEPARTMENT") used to widen the chip
            // without limit and push the bar's Row past its edge. The
            // full name is one tap away, at the top of the menu.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Column(
                // min, not the default max: a Column that takes all
                // the height it is offered made the chip as tall as
                // the bar, so its pill touched the bar's top and
                // bottom edges.
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.h3().copyWith(fontSize: 12.5)),
                  Text(
                      // The middle dot, as on the side menu's user
                      // card and the dashboard band: one spelling.
                      isSuper
                          ? 'CEO · SUPER ADMIN'
                          : staffBadgeLabel(me).toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.eyebrow(color: cc.textTertiary)
                          .copyWith(fontSize: 10.5, letterSpacing: 0.5)),
                ],
              ),
            ),
            Icon(Icons.expand_more,
                size: 16, color: cc.textTertiary),
          ],
        ]),
      ),
    );
  }
}
