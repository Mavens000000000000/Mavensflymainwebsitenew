/// Premium navy command rail for the MavensFly console.
///
/// ── DESIGN CONTRACT ─────────────────────────────────────────────────
///
/// The rail is a BRAND surface: a vertical ink900 → ink800 → ink700
/// gradient (the logo's own navy family, redesign B1), deliberately
/// resolved through `AppColors` and NOT through `cc` — exactly like
/// the dashboard's greeting hero. It is dark navy in both console
/// brightnesses, so it never inverts against its own white type.
///
/// Every text/background pair on the rail is contrast-measured in
/// `tokens.dart` against the gradient's lightest stop (ink700 since
/// B1; ink500 before it, a lighter stop, so the measured ratios only
/// improve): navItem 7.85:1, navIcon 6.14:1, navGroup 5.25:1 — all
/// PASS AA. The active row's ice tint (gold500 at 22% over the rail)
/// keeps white type above 10:1; the "+ New quotation" CTA is gold600
/// so its white label clears AA (gold500 would not).
///
/// * Renders ONLY the items it is given (dashboard pre-filters through
///   its permission predicates) — it can never leak a destination.
/// * Type from `AppType` (brand Montserrat/Nunito).
/// * Expanded 248 / collapsed 72 icon rail / mobile drawer mode.
/// * Hover: 160ms tint fade, never a layout shift. Active: ice tint
///   + ice left bar + white type (B1; the bar's space is reserved on
///   every row so selection never moves the label).
library;

import 'package:flutter/material.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../data/models/cms_models.dart';
import 'admin_nav_config.dart';

/// Console sidebar: brand lockup, grouped destinations, user card,
/// collapse rail.
class AdminSidebar extends StatelessWidget {
  const AdminSidebar({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
    required this.onNewQuotation,
    required this.collapsed,
    required this.onToggleCollapse,
    this.isDrawer = false,
    this.me,
    this.workspaceLabel,
    this.onSwitchWorkspace,
    this.showNewQuotation = true,
  });

  /// Pre-filtered, permission-visible destinations in nav order.
  final List<AdminNavItem> items;

  /// Index into [items] of the active destination.
  final int selected;

  final ValueChanged<int> onSelect;

  /// The pinned "+ New quotation" action under the brand lockup.
  /// The dashboard owns the behaviour (the same popup-guided flow
  /// the Quotations screen's button opens); the rail only raises it.
  final VoidCallback onNewQuotation;

  /// True → icon rail (72px). False → full labels (248px).
  final bool collapsed;

  final VoidCallback onToggleCollapse;

  /// True when hosted inside a mobile Drawer (hides the toggle).
  final bool isDrawer;

  /// Signed-in staff, for the identity card at the foot of the rail.
  /// Null-safe: the card simply hides when identity is unavailable.
  final StaffMember? me;

  /// The department this rail belongs to ("Sales & Operations"). Shown
  /// under the brand in place of the generic STAFF CONSOLE line; null
  /// keeps that line.
  final String? workspaceLabel;

  /// Opens the department chooser. Null for a login with one
  /// department, which then sees no switch at all.
  final VoidCallback? onSwitchWorkspace;

  /// The pinned "+ New quotation" action. Off in Accounts & Finance.
  final bool showNewQuotation;

  static const _railDivider =
      Divider(height: 1, color: Color(0x1FFFFFFF)); // white 12%

  /// The rail's ground (redesign B1): vertical ink900 → ink800 →
  /// ink700, composed from the existing ink tokens. Darker at its
  /// lightest stop than the old diagonal `inkGradient` (ink500), so
  /// every measured rail contrast ratio improves.
  static const _railGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.ink900, AppColors.ink800, AppColors.ink700],
    stops: [0.0, 0.55, 1.0],
  );

  @override
  Widget build(BuildContext context) {
    final rail = collapsed && !isDrawer;
    final width = rail ? 72.0 : 248.0;
    return Container(
      width: width,
      decoration: const BoxDecoration(gradient: _railGradient),
      child: Column(
        children: [
          _BrandHeader(collapsed: rail, workspaceLabel: workspaceLabel),
          if (onSwitchWorkspace != null)
            _SwitchDepartment(collapsed: rail, onTap: onSwitchWorkspace!),
          if (showNewQuotation)
            _NewQuotationButton(collapsed: rail, onTap: onNewQuotation),
          _railDivider,
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: rail ? 8 : 12,
                vertical: 10,
              ),
              children: _groupedItems(rail),
            ),
          ),
          if (me != null && !rail) _UserCard(me: me!),
          if (!isDrawer) ...[
            _railDivider,
            _CollapseToggle(
              collapsed: rail,
              onToggle: onToggleCollapse,
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _groupedItems(bool rail) {
    final out = <Widget>[];
    var firstGroup = true;
    for (final group in kAdminNavGroups) {
      final inGroup = <int>[];
      for (var i = 0; i < items.length; i++) {
        if (items[i].group == group) inGroup.add(i);
      }
      if (inGroup.isEmpty) continue;
      if (!firstGroup) {
        out.add(const Padding(
          padding: EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          child: Divider(
              height: 1, color: Color(0x14FFFFFF)), // white 8%
        ));
      }
      firstGroup = false;
      if (!rail) {
        out.add(Padding(
          // Stepped rhythm: 14 above / 6 below separates groups
          // without the uniform-gap template look.
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Text(
            group,
            style: AppType.eyebrow(color: AppColors.navGroup).copyWith(
              fontSize: 11,
              letterSpacing: 1.4,
            ),
          ),
        ));
      }
      for (final i in inGroup) {
        out.add(_NavRow(
          item: items[i],
          active: i == selected,
          collapsed: rail,
          onTap: () => onSelect(i),
        ));
      }
    }
    return out;
  }
}

/// Brand lockup at the top of the rail. Collapsed → mark only.
/// The lockup renders at the mockup's size (168 wide, redesign B1):
/// prominent, measured, never a hint.
class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.collapsed, this.workspaceLabel});
  final bool collapsed;
  final String? workspaceLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: collapsed ? 76 : 112,
      padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 18),
      alignment: collapsed ? Alignment.center : Alignment.centerLeft,
      // The bundled logo IS the full lockup ("Mavens FLY / TRAVEL AND
      // TOURS"), so no duplicate wordmark text next to it — the image
      // (white-tinted for the dark rail) plus the STAFF CONSOLE
      // eyebrow is the whole brand moment.
      child: collapsed
          // onDark: the rail is deep navy — the mark must be
          // white-tinted to read on it (BrandLogo's own dark-surface API).
          // Constrained to the rail width; contain keeps the aspect.
          ? const SizedBox(
              width: 52,
              height: 36,
              child: BrandLogo(height: 36, onDark: true),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // SizedBox pins the width: Image.asset with only a height
                // resolves to zero width inside this Column (measured),
                // and the lockup's aspect is 1200:443.
                const SizedBox(
                  width: 168,
                  height: 62,
                  child: BrandLogo(height: 62, onDark: true),
                ),
                const SizedBox(height: 6),
                Text((workspaceLabel ?? 'Staff console').toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.eyebrow(color: AppColors.navGroup)
                        .copyWith(
                            fontSize: 11,
                            letterSpacing:
                                workspaceLabel == null ? 2.2 : 1.2)),
              ],
            ),
    );
  }
}

/// "Switch department": only on a rail whose login may work in more
/// than one department. Quiet on purpose — it is a way out, not the
/// rail's main action.
class _SwitchDepartment extends StatelessWidget {
  const _SwitchDepartment({required this.collapsed, required this.onTap});

  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = Text('Switch department',
        style: AppType.bodySmall(color: AppColors.textOnDarkMuted)
            .copyWith(fontSize: 12.5, fontWeight: FontWeight.w600));
    return Padding(
      padding: EdgeInsets.fromLTRB(collapsed ? 8 : 12, 0, collapsed ? 8 : 12, 8),
      child: Tooltip(
        message: collapsed ? 'Switch department' : '',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.xs),
            child: Container(
              height: 44,
              padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.xs),
                color: const Color(0x0FFFFFFF), // white 6%
                border: Border.all(
                    color: const Color(0x52FFFFFF)), // white 32%
              ),
              alignment: Alignment.center,
              child: collapsed
                  ? const Icon(Icons.swap_horiz,
                      size: 18, color: AppColors.textOnDarkMuted)
                  : Row(
                      children: [
                        const Icon(Icons.swap_horiz,
                            size: 18, color: AppColors.textOnDarkMuted),
                        const SizedBox(width: 10),
                        Expanded(child: label),
                        const Icon(Icons.chevron_right,
                            size: 16, color: AppColors.textOnDarkMuted),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The pinned "+ New quotation" action (redesign B1) — the rail's
/// one primary button, directly under the brand lockup. Gold600,
/// not gold500: white type on gold500 measures 4.32:1 at this size,
/// under AA; gold600 clears it at 5.95:1 (see tokens.dart).
/// Collapsed → icon only, with the rail's styled tooltip.
class _NewQuotationButton extends StatefulWidget {
  const _NewQuotationButton({required this.collapsed, required this.onTap});

  final bool collapsed;
  final VoidCallback onTap;

  @override
  State<_NewQuotationButton> createState() => _NewQuotationButtonState();
}

class _NewQuotationButtonState extends State<_NewQuotationButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final rail = widget.collapsed;
    final button = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        hoverColor: Colors.transparent,
        splashColor: Colors.white.withValues(alpha: 0.12),
        highlightColor: Colors.white.withValues(alpha: 0.08),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          height: 44,
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          decoration: BoxDecoration(
            color: _hover ? AppColors.gold700 : AppColors.gold600,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            boxShadow: [
              BoxShadow(
                color: AppColors.gold500.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.add, size: 18, color: Colors.white),
              if (!rail) ...[
                const SizedBox(width: 8),
                Text(
                  'New quotation',
                  style: AppType.button()
                      .copyWith(color: Colors.white, fontSize: 14),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!rail) return button;
    return Tooltip(
      message: 'New quotation',
      decoration: BoxDecoration(
        color: AppColors.ink900,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      textStyle:
          AppType.bodySmall(color: Colors.white).copyWith(fontSize: 12.5),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      waitDuration: const Duration(milliseconds: 300),
      child: button,
    );
  }
}

/// One destination row. Active = ice tint + ice left bar + white
/// label/icon (redesign B1). Inactive = navItem/navIcon on navy.
/// Hover fades a white 6% tint over 160ms — never a size or font
/// change, and the bar's 3px are reserved on every row so selection
/// never shifts the label.
class _NavRow extends StatefulWidget {
  const _NavRow({
    required this.item,
    required this.active,
    required this.collapsed,
    required this.onTap,
  });

  final AdminNavItem item;
  final bool active;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  State<_NavRow> createState() => _NavRowState();
}

class _NavRowState extends State<_NavRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final rail = widget.collapsed;
    final hasBadge = (widget.item.badge ?? 0) > 0;
    final icon = Icon(widget.item.icon,
        size: 20,
        color: widget.active ? Colors.white : AppColors.navIcon);
    final row = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      height: 44,
      margin: const EdgeInsets.only(bottom: 2),
      decoration: BoxDecoration(
        // B1: ice tint, not the old gradient fill. White type on
        // gold500-at-22% over the rail's lightest stop (ink700)
        // measures above 10:1.
        color: widget.active
            ? AppColors.gold500.withValues(alpha: 0.22)
            : _hover
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Row(
          children: [
            if (!rail) ...[
              // The active bar's 3px are reserved on every row (the
              // old leading inset was 12 = 3 + 9), so selection
              // never shifts the icon or the label.
              Container(
                width: 3,
                height: 26,
                decoration: BoxDecoration(
                  color: widget.active
                      ? AppColors.gold400
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 9),
            ],
            if (rail && hasBadge)
              Stack(
                clipBehavior: Clip.none,
                children: [
                  icon,
                  Positioned(
                    right: -3,
                    top: -3,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: widget.item.badgeAmber
                            ? ConsoleDark.warning
                            : AppColors.gold400,
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: AppColors.ink800, width: 1.5),
                      ),
                    ),
                  ),
                ],
              )
            else
              icon,
            if (!rail) ...[
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.item.label,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(
                    color: widget.active
                        ? Colors.white
                        : AppColors.navItem,
                  ).copyWith(
                    fontSize: 13.5,
                    fontWeight: widget.active
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
              if (hasBadge)
                _NavBadge(
                    count: widget.item.badge!,
                    amber: widget.item.badgeAmber),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
    final tappable = InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      hoverColor: Colors.transparent,
      splashColor: Colors.white.withValues(alpha: 0.08),
      highlightColor: Colors.white.withValues(alpha: 0.05),
      child: rail
          ? Center(child: SizedBox(width: 48, child: row))
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: row),
    );
    if (rail) {
      // A label you cannot read is a guess — the collapsed rail gets
      // a styled tooltip, not the platform default.
      return Tooltip(
        message: widget.item.label,
        decoration: BoxDecoration(
          color: AppColors.ink900,
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        textStyle: AppType.bodySmall(color: Colors.white)
            .copyWith(fontSize: 12.5),
        padding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        waitDuration: const Duration(milliseconds: 300),
        child: tappable,
      );
    }
    return tappable;
  }
}

/// A count pill on a nav row (redesign B1). Quiet = white at 14%
/// with white type; amber = attention (ConsoleDark.warning ground,
/// ink950 type — the dark-surface warning token, 10:1). Tabular
/// figures so the pill does not jitter as the count moves.
class _NavBadge extends StatelessWidget {
  const _NavBadge({required this.count, required this.amber});

  final int count;
  final bool amber;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: amber
            ? ConsoleDark.warning
            : Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        count > 999 ? '999+' : '$count',
        style: AppType.bodySmall(
          color: amber ? AppColors.ink950 : Colors.white,
        ).copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Identity card at the foot of the rail — who is signed in, at a
/// glance. Informational (the account menu lives in the top bar), so
/// it is not tappable: a control that does nothing is worse than a
/// label that tells the truth.
class _UserCard extends StatelessWidget {
  const _UserCard({required this.me});
  final StaffMember me;

  @override
  Widget build(BuildContext context) {
    final name =
        me.name.isNotEmpty ? me.name : me.email.split('@').first;
    // An account with neither name nor email must not take the card
    // down: `name[0]` on an empty string throws, and a foot-of-rail
    // crash is the worst place to have one.
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final role = me.department == Department.superAdmin
        ? 'CEO · SUPER ADMIN'
        : me.department.label.toUpperCase();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
            color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
              // Gold600, not gold500: the white initial on gold500
              // measures 4.32:1 at this size (under AA); gold600
              // clears it at 5.95:1.
              color: AppColors.gold600,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initial,
              style: AppType.h3(color: Colors.white)
                  .copyWith(fontSize: 15),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall(color: Colors.white)
                        .copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(role,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.eyebrow(
                            color: AppColors.navGroup)
                        .copyWith(fontSize: 9, letterSpacing: 1.2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom toggle: expand ↔ collapse the rail. Hidden in drawers.
class _CollapseToggle extends StatefulWidget {
  const _CollapseToggle({required this.collapsed, required this.onToggle});
  final bool collapsed;
  final VoidCallback onToggle;

  @override
  State<_CollapseToggle> createState() => _CollapseToggleState();
}

class _CollapseToggleState extends State<_CollapseToggle> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: InkWell(
        onTap: widget.onToggle,
        hoverColor: Colors.transparent,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          color: _hover
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.transparent,
          child: Row(
            children: [
              Icon(
                widget.collapsed
                    ? Icons.chevron_right
                    : Icons.chevron_left,
                color: AppColors.navIcon,
                size: 20,
              ),
              if (!widget.collapsed) ...[
                const SizedBox(width: 10),
                Text('Collapse',
                    style: AppType.labelSmall(
                        color: AppColors.navItem)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
