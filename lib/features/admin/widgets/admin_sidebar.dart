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

import '../../../core/design/console_palette.dart';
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

  /// A hairline in the rail's own palette (not const: `cc` follows
  /// the console brightness).
  static Widget get _railDivider => Divider(height: 1, color: cc.line);

  /// The rail's ground (redesign B1): vertical ink900 → ink800 →
  /// ink700, composed from the existing ink tokens. Darker at its
  /// lightest stop than the old diagonal `inkGradient` (ink500), so
  /// every measured rail contrast ratio improves.
  // 2026-12-08 (owner brief: "avoid an interface that is entirely dark
  // blue; white and neutral surfaces with controlled blue accents"):
  // the rail is a white surface with a hairline edge. Navy is kept for
  // the type, the one primary button and the active row's tint. Every
  // colour below reads `cc`, so the rail follows dark mode instead of
  // staying one fixed slab.

  @override
  Widget build(BuildContext context) {
    final rail = collapsed && !isDrawer;
    final width = rail ? 72.0 : 248.0;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: cc.surface,
        border: Border(right: BorderSide(color: cc.line)),
      ),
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
        // Space separates the groups; the headings name them. No
        // rule between: one fewer line on a quiet surface.
        out.add(const SizedBox(height: 14));
      }
      firstGroup = false;
      if (!rail) {
        out.add(Padding(
          // Stepped rhythm: 14 above / 6 below separates groups
          // without the uniform-gap template look.
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Text(
            group,
            style: AppType.eyebrow(color: cc.textTertiary).copyWith(
              fontSize: 11,
              letterSpacing: 0.9,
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
          ? SizedBox(
              width: 52,
              height: 36,
              child: BrandLogo(height: 36, onDark: cc.dark),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // SizedBox pins the width: Image.asset with only a height
                // resolves to zero width inside this Column (measured),
                // and the lockup's aspect is 1200:443.
                SizedBox(
                  width: 150,
                  height: 55,
                  child: BrandLogo(height: 55, onDark: cc.dark),
                ),
                const SizedBox(height: 6),
                Text((workspaceLabel ?? 'Staff console').toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.eyebrow(color: cc.ink500).copyWith(
                        fontSize: 11,
                        letterSpacing:
                            workspaceLabel == null ? 1.6 : 0.9)),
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
        style: AppType.bodySmall(color: cc.textSecondary)
            .copyWith(fontSize: 13, fontWeight: FontWeight.w500));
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
                color: cc.paper,
                border: Border.all(color: cc.line),
              ),
              alignment: Alignment.center,
              child: collapsed
                  ? Icon(Icons.swap_horiz,
                      size: 18, color: cc.textTertiary)
                  : Row(
                      children: [
                        Icon(Icons.swap_horiz,
                            size: 18, color: cc.textTertiary),
                        const SizedBox(width: 10),
                        Expanded(child: label),
                        Icon(Icons.chevron_right,
                            size: 16, color: cc.textTertiary),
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
          // Navy, the brand's primary, and flat: the rail's one filled
          // button. `cc.ink800` with `cc.onAccent` type holds in both
          // brightnesses (navy and white; near-white and ink).
          decoration: BoxDecoration(
            color: _hover ? cc.ink700 : cc.ink800,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add, size: 18, color: cc.onAccent),
              if (!rail) ...[
                const SizedBox(width: 8),
                Text(
                  'New quotation',
                  style: AppType.button()
                      .copyWith(color: cc.onAccent, fontSize: 14),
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
        size: 19,
        color: widget.active ? cc.ink500 : cc.textTertiary);
    final row = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      height: 40,
      // 2 above and below: a 44 px pitch for a thumb, with the pill
      // itself still 40 px tall.
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        // Active = a soft blue tint with navy type (ink800 on ink50
        // measures above 12:1); hover = the neutral fill. No bar and
        // no gradient: the tint alone says where you are.
        color: widget.active
            ? cc.ink50
            : _hover
                ? cc.paper
                : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.xs),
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
              const SizedBox(width: 12),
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
                            ? cc.warning
                            : cc.gold500,
                        shape: BoxShape.circle,
                        border:
                            Border.all(color: cc.surface, width: 1.5),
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
                        ? cc.ink800
                        : cc.textSecondary,
                  ).copyWith(
                    fontSize: 13.5,
                    fontWeight: widget.active
                        ? FontWeight.w600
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
      borderRadius: BorderRadius.circular(AppRadius.xs),
      hoverColor: Colors.transparent,
      splashColor: cc.ink500.withValues(alpha: 0.08),
      highlightColor: cc.ink500.withValues(alpha: 0.05),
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
        // Amber = needs a person: the warning colour as type on its
        // own 14% tint. Quiet = the neutral fill with secondary type.
        // Blended onto the surface, not laid over the row: over the
        // active or hovered row the same tint fell under 4.5:1.
        color: amber
            ? Color.alphaBlend(
                cc.warning.withValues(alpha: 0.14), cc.surface)
            : cc.mist,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        count > 999 ? '999+' : '$count',
        style: AppType.bodySmall(
          color: amber ? cc.warning : cc.textSecondary,
        ).copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w700,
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
        color: cc.paper,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              // Navy with the accent-on type: holds in both
              // brightnesses (white on navy; ink on near-white).
              color: cc.ink800,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initial,
              style: AppType.h3(color: cc.onAccent)
                  .copyWith(fontSize: 14),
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
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(role,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.eyebrow(color: cc.textTertiary)
                        .copyWith(fontSize: 10.5, letterSpacing: 0.6)),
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
          color: _hover ? cc.mist : Colors.transparent,
          child: Row(
            children: [
              Icon(
                widget.collapsed
                    ? Icons.chevron_right
                    : Icons.chevron_left,
                color: cc.textTertiary,
                size: 20,
              ),
              if (!widget.collapsed) ...[
                const SizedBox(width: 10),
                Text('Collapse',
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 12.5)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
