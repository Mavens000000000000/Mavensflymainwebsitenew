/// Premium navy command rail for the MavensFly console.
///
/// ── DESIGN CONTRACT ─────────────────────────────────────────────────
///
/// The rail is a BRAND surface: `AppColors.inkGradient` (the logo's own
/// navy #102748 → blue #004577), deliberately resolved through
/// `AppColors` and NOT through `cc` — exactly like the dashboard's
/// greeting hero. It is dark navy in both console brightnesses, so it
/// never inverts against its own white type.
///
/// Every text/background pair on the rail is contrast-measured in
/// `tokens.dart` against ink500 (the gradient's lightest = worst stop):
/// navItem 7.85:1, navIcon 6.14:1, navGroup 5.25:1, white on
/// navSelected 5.95:1 — all PASS AA.
///
/// * Renders ONLY the items it is given (dashboard pre-filters through
///   its permission predicates) — it can never leak a destination.
/// * Type from `AppType` (brand Montserrat/Nunito).
/// * Expanded 248 / collapsed 72 icon rail / mobile drawer mode.
/// * Hover: 160ms tint fade, never a layout shift. Active: the
///   navSelectedGradient fill — the rail's one bold moment.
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
    required this.collapsed,
    required this.onToggleCollapse,
    this.isDrawer = false,
    this.me,
  });

  /// Pre-filtered, permission-visible destinations in nav order.
  final List<AdminNavItem> items;

  /// Index into [items] of the active destination.
  final int selected;

  final ValueChanged<int> onSelect;

  /// True → icon rail (72px). False → full labels (248px).
  final bool collapsed;

  final VoidCallback onToggleCollapse;

  /// True when hosted inside a mobile Drawer (hides the toggle).
  final bool isDrawer;

  /// Signed-in staff, for the identity card at the foot of the rail.
  /// Null-safe: the card simply hides when identity is unavailable.
  final StaffMember? me;

  static const _railDivider =
      Divider(height: 1, color: Color(0x1FFFFFFF)); // white 12%

  @override
  Widget build(BuildContext context) {
    final rail = collapsed && !isDrawer;
    final width = rail ? 72.0 : 248.0;
    return Container(
      width: width,
      decoration: const BoxDecoration(gradient: AppColors.inkGradient),
      child: Column(
        children: [
          _BrandHeader(collapsed: rail),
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
/// Mark renders 40px on desktop (console adaptation of the §12 rule:
/// prominent, measured, never a hint).
class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.collapsed});
  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 76,
      padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 16),
      alignment: collapsed ? Alignment.center : Alignment.centerLeft,
      // The bundled logo IS the full lockup ("Mavens FLY / TRAVEL AND
      // TOURS"), so no duplicate wordmark text next to it — the image
      // (white-tinted for the dark rail) plus the CONSOLE eyebrow is
      // the whole brand moment.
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
                  width: 92,
                  height: 34,
                  child: BrandLogo(height: 34, onDark: true),
                ),
                const SizedBox(height: 6),
                Text('CONSOLE',
                    style: AppType.eyebrow(color: AppColors.navGroup)
                        .copyWith(fontSize: 11, letterSpacing: 2.2)),
              ],
            ),
    );
  }
}

/// One destination row. Active = navSelectedGradient fill + white
/// label/icon + soft shadow: the rail's single bold moment. Inactive =
/// navItem/navIcon on navy. Hover fades a white 6% tint over 160ms —
/// never a size or font change.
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
    final row = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      height: 44,
      margin: const EdgeInsets.only(bottom: 2),
      decoration: BoxDecoration(
        gradient: widget.active ? AppColors.navSelectedGradient : null,
        color: widget.active
            ? null
            : _hover
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        boxShadow: widget.active
            ? const [
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Row(
          children: [
            SizedBox(width: rail ? 0 : 12),
            Icon(widget.item.icon,
                size: 20,
                color:
                    widget.active ? Colors.white : AppColors.navIcon),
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
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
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
