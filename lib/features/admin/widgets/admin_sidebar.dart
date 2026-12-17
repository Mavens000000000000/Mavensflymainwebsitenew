/// Side menu for the MavensFly console.
///
/// ── DESIGN CONTRACT ─────────────────────────────────────────────────
///
/// A white surface with a hairline edge (2026-12-08, owner brief:
/// "white and neutral surfaces with controlled blue accents"). Navy is
/// kept for the type, the one primary button and the current row.
/// Every colour reads `cc`, so the menu follows the console's
/// brightness.
///
/// * Renders ONLY the items it is given (dashboard pre-filters through
///   its permission predicates) — it can never leak a destination.
/// * Type from `AppType`.
/// * Expanded 248 / collapsed 72 icon rail / mobile drawer mode.
/// * Group headings fold and unfold their rows. Every group starts
///   open, the group of the open screen cannot be folded, and the
///   choice is remembered in the browser ([navFoldedGroups]).
/// * Hover: 160ms tint fade, never a layout shift. Current screen: a
///   soft tint, a 3px bar and navy type (the bar's space is reserved
///   on every row so selection never moves the label).
library;

import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/storage/local_store_stub.dart'
    if (dart.library.js_interop) '../../../core/storage/local_store_web.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../data/models/cms_models.dart';
import 'admin_nav_config.dart';

const _foldedKey = 'mf.console.navFolded';

/// The menu groups this browser has folded, by heading. Empty until
/// somebody folds one: every group starts open. A [ValueNotifier],
/// like the department and the brightness, so the drawer and the rail
/// always agree; read from the browser the first time it is used.
final navFoldedGroups = ValueNotifier<Set<String>>(_readFoldedGroups());

/// Best-effort, like the remembered department: a private window or
/// blocked site data simply means every group starts open. A heading
/// that no longer exists is dropped rather than kept for ever.
Set<String> _readFoldedGroups() {
  try {
    final raw = readLocal(_foldedKey);
    if (raw == null || raw.isEmpty) return const {};
    final saved = jsonDecode(raw);
    if (saved is! List) return const {};
    return {
      for (final g in saved)
        if (g is String && kAdminNavGroups.contains(g)) g,
    };
  } catch (_) {
    return const {};
  }
}

/// True once this browser has folded or unfolded a group itself.
bool navFoldsChosen = _foldsSaved();

bool _foldsSaved() {
  try {
    return (readLocal(_foldedKey) ?? '').isNotEmpty;
  } catch (_) {
    return false;
  }
}

/// The groups a long menu (the CEO's, an Admin's) starts with folded
/// until the browser has made its own choice: the two longest, which
/// are opened least. A short menu starts fully open.
const kNavFoldedAtFirst = {'FINANCE', 'CONTENT & SYSTEM'};

Set<String> navFoldsFor(int itemCount, Set<String> saved) =>
    !navFoldsChosen && itemCount > 24 ? kNavFoldedAtFirst : saved;

/// Folds or unfolds one group and remembers it for the next visit.
/// [from] is what the menu is showing now, which is the first-visit
/// default until a choice has been made.
void setNavGroupFolded(String group, bool folded, {Set<String>? from}) {
  final next = {...(from ?? navFoldedGroups.value)};
  navFoldsChosen = true;
  if (folded) {
    next.add(group);
  } else {
    next.remove(group);
  }
  navFoldedGroups.value = next;
  try {
    writeLocal(_foldedKey, jsonEncode(next.toList()));
  } catch (_) {}
}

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

  /// True: icon rail (72px). False: full labels (248px).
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
      child: LayoutBuilder(builder: (context, box) {
        final head = <Widget>[
          _BrandHeader(collapsed: rail, workspaceLabel: workspaceLabel),
          if (onSwitchWorkspace != null)
            _SwitchDepartment(collapsed: rail, onTap: onSwitchWorkspace!),
          if (showNewQuotation)
            _NewQuotationButton(collapsed: rail, onTap: onNewQuotation),
          _railDivider,
        ];
        final foot = <Widget>[
          if (me != null && !rail) _UserCard(me: me!),
          if (!isDrawer) ...[
            _railDivider,
            _CollapseToggle(
              collapsed: rail,
              onToggle: onToggleCollapse,
            ),
          ],
        ];
        final pad = EdgeInsets.fromLTRB(
            rail ? 8 : 12, rail ? 10 : 0, rail ? 8 : 12, 10);
        // A phone on its side has 390px of height: the logo, the two
        // buttons and the account card took all but a strip of it,
        // and the menu scrolled in that strip. There the whole
        // sidebar is one list.
        if (box.hasBoundedHeight && box.maxHeight < 520) {
          return ValueListenableBuilder<Set<String>>(
            valueListenable: navFoldedGroups,
            builder: (context, folded, _) => ListView(
              padding: EdgeInsets.zero,
              children: [
                ...head,
                Padding(
                  padding: pad,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: _groupedItems(
                          rail, navFoldsFor(items.length, folded))),
                ),
                ...foot,
              ],
            ),
          );
        }
        return Column(
          children: [
            ...head,
            Expanded(
              child: ValueListenableBuilder<Set<String>>(
                valueListenable: navFoldedGroups,
                builder: (context, folded, _) => ListView(
                  // No top inset under the headings: each heading row
                  // brings its own space above its label.
                  padding: pad,
                  children:
                      _groupedItems(rail, navFoldsFor(items.length, folded)),
                ),
              ),
            ),
            ...foot,
          ],
        );
      }),
    );
  }

  List<Widget> _groupedItems(bool rail, Set<String> folded) {
    final out = <Widget>[];
    var firstGroup = true;
    final openGroup = selected >= 0 && selected < items.length
        ? items[selected].group
        : null;
    for (final group in kAdminNavGroups) {
      final inGroup = <int>[];
      for (var i = 0; i < items.length; i++) {
        if (items[i].group == group) inGroup.add(i);
      }
      if (inGroup.isEmpty) continue;
      // The icon rail has no headings, so nothing to unfold a group
      // with: it always shows every icon. The group of the open screen
      // stays open too, or the menu would hide where you are.
      final canFold = !rail && group != openGroup;
      final isFolded = canFold && folded.contains(group);
      if (rail) {
        // Space separates the groups on the icon rail.
        if (!firstGroup) out.add(const SizedBox(height: 14));
      } else {
        out.add(_GroupHeading(
          group: group,
          folded: isFolded,
          // A folded group must not hide that something in it is
          // waiting for a person (the amber counts).
          needsAttention: isFolded &&
              inGroup.any((i) =>
                  items[i].badgeAmber && (items[i].badge ?? 0) > 0),
          onToggle:
              canFold
                  ? () => setNavGroupFolded(group, !isFolded,
                      // Only the first-visit default is carried over;
                      // after that the saved set is the truth.
                      from: navFoldsChosen ? null : folded)
                  : null,
        ));
      }
      firstGroup = false;
      if (isFolded) continue;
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

/// A group heading ("FINANCE") that folds and unfolds its rows.
///
/// The whole row is the target, 44 px tall for a thumb, and it works
/// from the keyboard (Enter or Space) and for a screen reader, which
/// hears a button and whether the group is open. The label sits low in
/// its row: 24 px under the group above, 10 px over its own first row,
/// so a heading still reads as belonging to what is below it.
class _GroupHeading extends StatefulWidget {
  const _GroupHeading({
    required this.group,
    required this.folded,
    required this.needsAttention,
    required this.onToggle,
  });

  final String group;
  final bool folded;

  /// True when the folded rows hide an amber count.
  final bool needsAttention;

  /// Null for the group that holds the open screen. It cannot be
  /// folded, so its heading is a plain label with no chevron: a
  /// control that does nothing is worse than none.
  final VoidCallback? onToggle;

  @override
  State<_GroupHeading> createState() => _GroupHeadingState();
}

class _GroupHeadingState extends State<_GroupHeading> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final canFold = widget.onToggle != null;
    final ink = _hover && canFold ? cc.textPrimary : cc.textSecondary;
    final row = Container(
      height: 44,
      padding: const EdgeInsets.fromLTRB(12, 0, 10, 8),
      alignment: Alignment.bottomLeft,
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.group,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.eyebrow(color: ink).copyWith(
                fontSize: 11,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (widget.needsAttention) ...[
            Semantics(
              label: 'needs attention',
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                    color: cc.warning, shape: BoxShape.circle),
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (canFold)
            Icon(
                widget.folded ? Icons.chevron_right : Icons.expand_more,
                size: 16,
                color: ink),
        ],
      ),
    );
    if (!canFold) return Semantics(header: true, child: row);
    return Semantics(
      button: true,
      expanded: !widget.folded,
      // Material: the keyboard focus highlight needs one to paint on
      // (the menu's own ground is a plain coloured box).
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onToggle,
          onHover: (h) => setState(() => _hover = h),
          borderRadius: BorderRadius.circular(AppRadius.xs),
          hoverColor: Colors.transparent,
          splashColor: cc.ink500.withValues(alpha: 0.08),
          highlightColor: cc.ink500.withValues(alpha: 0.05),
          child: row,
        ),
      ),
    );
  }
}

/// Brand lockup at the top of the rail. Collapsed: mark only.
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
      // plus the eyebrow under it is the whole brand moment.
      child: collapsed
          // onDark follows the brightness: the mark is white-tinted
          // only on the night surface (BrandLogo's own dark-surface
          // API). Constrained to the rail width; contain keeps the
          // aspect.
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
/// one primary button, directly under the brand lockup: navy with
/// `cc.onAccent` type. Collapsed: icon only, with the rail's styled
/// tooltip.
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

/// One destination row. Current screen = a soft blue tint, a 3px bar
/// at the row's left edge and navy type. Hover fades the neutral fill
/// in over 160ms — never a size change, and the bar's space is
/// reserved on every row so selection never shifts the label.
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
    final tag = widget.item.tag;
    final icon = Icon(widget.item.icon,
        size: 19,
        color: widget.active ? cc.onAccent : cc.textTertiary);
    final row = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      height: 40,
      // 2 above and below: a 44 px pitch for a thumb, with the pill
      // itself still 40 px tall.
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        // Active = a soft blue tint with navy type (ink800 on ink50
        // measures above 12:1); hover = the neutral fill. The tint is
        // only 1.15:1 against the menu, so the bar below, not the
        // tint, is what marks the row for an eye that cannot tell
        // the two grounds apart.
        color: widget.active
            ? cc.ink800
            : _hover
                ? cc.paper
                : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Row(
          // The icon rail centres its one icon in the pill; it sat
          // against the pill's left edge.
          mainAxisAlignment:
              rail ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            if (!rail) ...[
              // The active bar's 3px sit in this inset, which every
              // row has, so selection never shifts the icon or the
              // label.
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
                  // With a tag the row is read as one name,
                  // "Transport dispatch, New"; the pill itself is
                  // left out of the semantics so it is not read twice.
                  semanticsLabel:
                      tag == null ? null : '${widget.item.label}, $tag',
                  style: AppType.bodySmall(
                    color: widget.active
                        ? cc.onAccent
                        : cc.textSecondary,
                  ).copyWith(
                    fontSize: 13.5,
                    fontWeight: widget.active
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
              if (tag != null) ...[
                _NavTag(text: tag),
                const SizedBox(width: 6),
              ],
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
    // The open screen's mark: a 3 px bar at the pill's left edge, in
    // the full menu and on the icon rail alike. ink500 on the tint:
    // 8.6:1 by day, 8.5:1 at night. The Stack is there on every row,
    // marked or not, so the pill's tint still fades when the open
    // screen changes.
    final marked = Stack(
      alignment: Alignment.centerLeft,
      children: [
        row,
        if (widget.active)
          Container(
            width: 3,
            height: 20,
            decoration: BoxDecoration(
              color: cc.gold500,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    );
    // selected: a screen reader says which row is the open screen;
    // the tint and the bar say it only to the eye.
    final tappable = Semantics(
      selected: widget.active,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        hoverColor: Colors.transparent,
        splashColor: cc.ink500.withValues(alpha: 0.08),
        highlightColor: cc.ink500.withValues(alpha: 0.05),
        child: rail
            ? Center(child: SizedBox(width: 48, child: marked))
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: marked),
      ),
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

/// A count pill on a nav row (redesign B1). Quiet = the neutral fill
/// with secondary type; amber = attention (the warning colour on its
/// own tint). Tabular figures so the pill does not jitter as the
/// count moves.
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

/// A word in a pill after a nav row's label ('New' on the operations
/// boards, design 5.11.2): the `StatusChip.sent` pair, gold on its own
/// pale ground, which measures at least 4.7:1. Full menu only; the
/// row's label already says it to a screen reader.
class _NavTag extends StatelessWidget {
  const _NavTag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(
          color: cc.gold100,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          text,
          style: AppType.bodySmall(color: cc.gold600).copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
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
        : staffBadgeLabel(me).toUpperCase();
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

/// Bottom toggle: expand or collapse the rail. Hidden in drawers.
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
