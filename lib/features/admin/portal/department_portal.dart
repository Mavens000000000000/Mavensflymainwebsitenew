/// The department entrance to the staff console (owner brief, 2026-12-08).
///
/// The console is ONE system on ONE database. A "department" here is a
/// working view over it — which sections the rail offers and which
/// dashboard opens first — never a second copy of the data.
///
/// What this file is NOT: the access control. Who may read or write a
/// record is decided by firestore.rules and the API's staff checks, and
/// nothing here loosens or replaces them. The Accounting screens stay
/// gated on the Accounts department exactly as before (`_accountsDept`
/// in admin_dashboard.dart, `isAccounts()` in the rules). This file only
/// decides which door a login may use, from the SAME staff record those
/// checks read, so the door can never offer more than the server allows.
library;

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/theme/app_theme.dart' show AppTheme;
import '../../../core/storage/local_store_stub.dart'
    if (dart.library.js_interop) '../../../core/storage/local_store_web.dart';
import '../../../core/utils/page_reload_stub.dart'
    if (dart.library.js_interop) '../../../core/utils/page_reload_web.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../data/firebase/firebase_bootstrap.dart';
import '../../../data/models/cms_models.dart';
import '../../../data/models/permissions.dart';
import '../admin_providers.dart' show kSuperAdminEmails;
import '../widgets/console_hero.dart';
import 'install_console_button.dart';

/// The doors into the console: the two working departments, and the
/// CEO door for the Super Admin accounts, in the order the owner listed
/// them (8 Dec 2026): Accounts & Finance, Sales & Operations, CEO.
enum Workspace {
  finance(
    'finance',
    'Accounts & Finance',
    'Ledgers, receipts and payments, bank and cash, statements and '
        'financial reports.',
    Icons.account_balance_outlined,
  ),
  sales(
    'sales',
    'Sales Department',
    'Service catalogue and rates, leads, quotations, customer '
        'confirmations and sales invoices.',
    Icons.storefront_outlined,
  ),
  operations(
    'operations',
    'Operations Department',
    'Confirmed bookings, travellers and documents, visas, hotels, '
        'transport, tickets and supplier confirmations.',
    Icons.travel_explore_outlined,
  ),

  /// Website & Digital Content: everything that is published on the
  /// public website, and nothing else. Its own door, so no other
  /// department carries website tools in its menu.
  website(
    'website',
    'Website & Digital Content',
    'Website pages and packages, brochures and media, marketing pages '
        'and the rates Sales sells from.',
    Icons.language_outlined,
  ),

  /// The manager's door: every operation of the company, for a login
  /// with the Admin role. Profit, costs and financial reports are not
  /// behind it; they stay with the CEO.
  admin(
    'admin',
    'Admin',
    'Every operation of the company: sales, bookings, staff accounts '
        'and settings. Profit and financial reports stay with the CEO.',
    Icons.admin_panel_settings_outlined,
  ),

  /// Not a third department: the whole console in one menu, as the
  /// Super Admin accounts have always been able to see it.
  ceo(
    'ceo',
    'CEO',
    'The whole business in one place: both departments, staff '
        'accounts and settings.',
    Icons.workspace_premium_outlined,
  );

  const Workspace(this.id, this.label, this.blurb, this.icon);

  final String id;
  final String label;
  final String blurb;
  final IconData icon;

  static Workspace? byId(String? id) {
    // The door remembered from before Sales and Operations were split.
    if (id == 'salesOps') return Workspace.sales;
    for (final w in Workspace.values) {
      if (w.id == id) return w;
    }
    return null;
  }
}

/// The department this browser is working in, or null when none has
/// been chosen yet. A [ValueNotifier] so the console root can rebuild
/// when it changes, exactly as it does for brightness.
final portalWorkspace = ValueNotifier<Workspace?>(null);

const _workspaceKey = 'mf.console.workspace';

/// Reads the remembered department. Best-effort: a private window or
/// blocked site data simply means the choice is asked again.
void loadPortalWorkspace() {
  try {
    portalWorkspace.value = Workspace.byId(readLocal(_workspaceKey));
  } catch (_) {}
}

/// Sets the department and remembers it for the next visit.
void setPortalWorkspace(Workspace? w) {
  portalWorkspace.value = w;
  try {
    writeLocal(_workspaceKey, w?.id ?? '');
  } catch (_) {}
}

/// Whether [m] may work in [w].
///
/// Accounts & Finance: the Accounts department and the owner accounts —
/// the same two the finance rules admit (`isAccounts()`), so the door
/// and the server agree. Sales & Operations: everyone else, and the
/// owner accounts. An Accounts login keeps the sales records it could
/// already read (invoices, quotations, leads) inside its own
/// department's view; it is not offered the Sales & Operations door.
/// CEO: the owner accounts and nobody else. The server knows an owner
/// by ADDRESS, not by a department on a staff record
/// (`isSuperAdmin()` in firestore.rules lists the same addresses as
/// [kSuperAdminEmails]), so the door asks the same question. A staff
/// record that merely says "Super Admin" is not an owner to the server
/// and is not let through here either; it keeps the two departments it
/// could already open.
/// The departments that execute bookings. The service desks sold and
/// executed before Sales and Operations were separated (11 Dec 2026),
/// so they keep both doors; the Operations department has only its own.
const kOperationsDesks = {
  Department.operations,
  Department.umrah,
  Department.visas,
  Department.hotels,
  Department.ticketing,
  Department.groupTickets,
  Department.transport,
  Department.tours,
};

bool canEnterWorkspace(StaffMember m, Workspace w) {
  final owner = m.department == Department.superAdmin;
  return switch (w) {
    Workspace.finance => owner || m.department == Department.accounts,
    Workspace.sales => owner ||
        (m.department != Department.accounts &&
            m.department != Department.operations &&
            m.department != Department.digitalMarketing),
    // The website team (today's Digital Marketing staff), and anyone
    // the CEO has given website editing to by name.
    Workspace.website => owner ||
        m.department == Department.digitalMarketing ||
        (m.perms.isNotEmpty &&
            (staffCan(m, 'content.edit') || staffCan(m, 'marketing.manage'))),
    Workspace.operations => owner || kOperationsDesks.contains(m.department),
    Workspace.admin => !owner && m.role == StaffRole.systemAdmin.id,
    Workspace.ceo => owner && kSuperAdminEmails.contains(m.email),
  };
}

/// Signs the console out, for whoever uses this browser next.
///
/// Three things, in this order. The sign-in session ends. The
/// remembered door is forgotten, so the next person is never met by the
/// last person's door. And on the web the page is loaded afresh, so
/// nothing the last session loaded (leads, ledgers, that person's own
/// staff record) is left in the tab's memory for the next sign-in to be
/// shown or judged on. Every console sign-out button calls this.
///
/// The door is forgotten AFTER the session ends, not before: clearing
/// it first repainted the console for a moment, and an owner pressing
/// Sign out was shown "SIGNED IN, Welcome" on the way out.
Future<void> signOutOfConsole() async {
  try {
    if (FirebaseBootstrap.initialized) {
      await FirebaseAuth.instance.signOut();
    }
  } finally {
    setPortalWorkspace(null);
    try {
      reloadPage();
    } catch (_) {
      // A browser that refuses the reload still signed out above.
    }
  }
}

/// Every department [m] may enter, in display order.
List<Workspace> workspacesFor(StaffMember m) => [
      for (final w in Workspace.values)
        if (canEnterWorkspace(m, w)) w,
    ];

// ───────────────────────────── signed-out entrance ─────────────────────

/// The first screen of the console: choose a department, then sign in.
class DepartmentGateway extends StatelessWidget {
  const DepartmentGateway({super.key});

  Future<void> _open(BuildContext context, Workspace w) async {
    await showDialog<void>(
      context: context,
      builder: (_) => DepartmentSignInDialog(workspace: w),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _PortalFrame(
      eyebrow: 'STAFF PORTAL',
      title: 'Choose your department',
      subtitle: 'Sign in to the department you work in. Your account '
          'opens only the work assigned to it.',
      workspaces: const [
        Workspace.finance,
        Workspace.sales,
        Workspace.operations,
        Workspace.website,
        Workspace.ceo,
      ],
      action: 'Sign in',
      onOpen: (w) => _open(context, w),
      onAdmin: () => _open(context, Workspace.admin),
      footer: 'Accounts are created by an administrator. There is no '
          'public sign-up. If you need access, ask your department admin '
          'or the CEO office. Sales and HR sign in through Sales; the '
          'booking desks through Operations; the website team through '
          'Website & Digital Content. The CEO door is '
          'for the Super Admin accounts, which can also sign in through '
          'any department.',
    );
  }
}

/// The signed-in chooser: shown to a login that may work in more than
/// one department (the owner accounts) before a department is picked.
class DepartmentChooser extends StatelessWidget {
  const DepartmentChooser({super.key, required this.me, this.onSignOut});

  final StaffMember me;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final name = me.name.isNotEmpty ? me.name : me.email.split('@').first;
    final open = workspacesFor(me);
    return _PortalFrame(
      eyebrow: 'SIGNED IN',
      title: 'Welcome, $name',
      subtitle: open.contains(Workspace.ceo)
          ? 'Your account opens both departments and the CEO view. '
              'Choose where to start. You can switch at any time from '
              'the side menu.'
          : 'Your account can work in more than one department. Choose '
              'where to start. You can switch at any time from the side '
              'menu.',
      workspaces: open,
      action: 'Open',
      onOpen: setPortalWorkspace,
      footer: '',
      // On the band, so the band's own outline button: its keyboard
      // focus is a solid white edge (a text button's was a faint tint).
      trailing: onSignOut == null
          ? null
          : OutlinedButton(
              onPressed: onSignOut,
              style: HeroButtons.secondary(),
              child: const Text('Sign out'),
            ),
    );
  }
}

/// Shown when the signed-in account does not belong to the department
/// it tried to open. It names the right department and opens it; the
/// account is never left at a dead end.
class WrongDepartment extends StatelessWidget {
  const WrongDepartment({
    super.key,
    required this.me,
    required this.asked,
    required this.onSignOut,
  });

  final StaffMember me;
  final Workspace asked;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final allowed = workspacesFor(me);
    // A staff record marked Super Admin whose address is not an owner's
    // opens both departments and not the CEO door (canEnterWorkspace).
    // "Not a Super Admin account, assigned to Accounts & Finance" would
    // be untrue of it twice over, so it is told what it can open.
    final ownersOnly = asked == Workspace.ceo && allowed.length > 1;
    // The console's own light theme, whatever brightness the console
    // was left in: these screens paint fixed light surfaces, and a
    // dark console theme would put light-blue button text on white.
    return Theme(
      data: AppTheme.console,
      child: Scaffold(
      backgroundColor: AppColors.paper,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.info_outline,
                      size: 30, color: AppColors.ink400),
                  const SizedBox(height: AppSpace.md),
                  Text(
                      ownersOnly
                          ? 'The CEO door is for the owner accounts'
                          : asked == Workspace.ceo
                          ? 'This is not a Super Admin account'
                          : 'This account is not in ${asked.label}',
                      textAlign: TextAlign.center,
                      style: AppType.h3(color: AppColors.textPrimary)),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    allowed.isEmpty
                        ? 'It has not been given a department yet. Ask '
                            'an administrator to assign one.'
                        : ownersOnly
                            ? 'This account can open '
                                '${allowed.map((w) => w.label).join(' and ')}. '
                                'The CEO view was not opened.'
                        : asked == Workspace.ceo
                            ? 'It is assigned to ${allowed.first.label}. '
                                'The CEO view was not opened.'
                            : 'It is assigned to ${allowed.first.label}. '
                                'Nothing was opened in ${asked.label}.',
                    textAlign: TextAlign.center,
                    style: AppType.bodySmall(
                        color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  // Which login this is about: on a shared computer the
                  // person reading may not be the one who signed in.
                  Text(
                    'Signed in as ${me.name.isNotEmpty ? me.name : me.email}',
                    textAlign: TextAlign.center,
                    style: AppType.bodySmall(color: AppColors.textTertiary),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  for (final w in allowed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.sm),
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: () => setPortalWorkspace(w),
                          style: _navyButton(),
                          child: Text('Open ${w.label}'),
                        ),
                      ),
                    ),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: onSignOut,
                      // No edge of its own: the console theme's edge
                      // turns navy and 2 px under keyboard focus, and
                      // a fixed one here hid that.
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink800,
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.sm)),
                      ),
                      child: const Text('Sign out'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// The navy button of the two white cards (the refusal screen and the
/// sign-in popup).
///
/// The console theme marks keyboard focus with a navy ring, which on a
/// navy button cannot be seen. This one is bright blue and 3 px: it
/// shows against the navy fill and against the white around it.
ButtonStyle _navyButton() => FilledButton.styleFrom(
      backgroundColor: AppColors.ink800,
      disabledBackgroundColor: AppColors.ink300,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm)),
    ).copyWith(
      side: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.focused)
              ? const BorderSide(color: AppColors.gold400, width: 3)
              : BorderSide.none),
    );

// ───────────────────────────── shared frame ────────────────────────────

class _PortalFrame extends StatelessWidget {
  const _PortalFrame({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.workspaces,
    required this.action,
    required this.onOpen,
    required this.footer,
    this.trailing,
    this.onAdmin,
  });

  /// The manager's door, offered under the department cards.
  final VoidCallback? onAdmin;

  final String eyebrow;
  final String title;
  final String subtitle;

  /// The doors to offer, in display order.
  final List<Workspace> workspaces;

  /// The verb on each card's button: 'Sign in' or 'Open'.
  final String action;
  final ValueChanged<Workspace> onOpen;
  final String footer;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // sizeOf / paddingOf, not MediaQuery.of: the entrance should not
    // rebuild for every other change to the media (the keyboard, say).
    final width = MediaQuery.sizeOf(context).width;
    final safe = MediaQuery.paddingOf(context);
    final wide = width >= 760;
    // Five or more doors sit three to a row.
    final perRow = workspaces.length > 4 ? 3 : workspaces.length;
    final three = perRow >= 3;
    final four = perRow >= 4;
    // Side by side only while every card keeps a readable measure:
    // each further card needs more room.
    final sideBySide = width >= (four ? 1240 : three ? 1000 : 760);
    final gutter = wide ? 32.0 : 16.0;
    final maxWidth = four ? 1360.0 : three ? 1080.0 : 880.0;
    // How far the cards rise into the band.
    final overlap = wide ? 64.0 : 40.0;
    // Three doors on a window too narrow for three columns (760 to
    // 999 px): one row per door. The phone's stacked card, stretched
    // that wide, was mostly a 700 px button.
    final shape = sideBySide
        ? _CardShape.column
        : (wide ? _CardShape.row : _CardShape.stacked);
    final cards = [
      for (final w in workspaces)
        _DepartmentCard(
          workspace: w,
          action: action,
          shape: shape,
          onTap: () => onOpen(w),
        ),
    ];
    // Fixed surfaces (a navy band, white cards), so the console's light
    // theme regardless of the brightness the console was left in (see
    // WrongDepartment).
    return Theme(
      data: AppTheme.console,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The entrance's one brand surface: the logo, the Lahore
              // clock and the question. It runs edge to edge, and its
              // colour runs on below its own box (the overhang) so the
              // cards that follow sit half on it.
              ConsoleHero(
                overhang: overlap,
                padding: EdgeInsets.fromLTRB(
                    gutter, safe.top, gutter, wide ? 44 : 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // In the same centred column as the heading and the
                    // cards, so the logo and the heading start on one
                    // left edge however wide the window is.
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxWidth),
                        child: SizedBox(
                          height: 72,
                          child: Row(
                            children: [
                              const SizedBox(
                                  width: 122,
                                  height: 45,
                                  child: BrandLogo(height: 45, onDark: true)),
                              const Spacer(),
                              // With a Sign out button beside it the clock
                              // needs more room, or large text pushes the
                              // row off a phone.
                              if (trailing == null && width >= 720) ...[
                                const InstallConsoleButton(),
                                const SizedBox(width: AppSpace.md),
                              ],
                              if (width >= (trailing == null ? 360 : 480))
                                const _LahoreClock(),
                              if (trailing != null) ...[
                                const SizedBox(width: AppSpace.sm),
                                trailing!,
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: wide ? 28 : 8),
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxWidth),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(eyebrow,
                                  style: AppType.eyebrow(
                                          color: AppColors.heroAccent)
                                      .copyWith(
                                          fontSize: 11,
                                          letterSpacing: 2.2)),
                              const SizedBox(height: AppSpace.sm),
                              // The page's heading, to a screen reader
                              // as well as to the eye.
                              Semantics(
                                header: true,
                                child: Text(title,
                                    style: AppType.h1(
                                            color: AppColors.textOnDark)
                                        .copyWith(
                                            fontSize: wide ? 38 : 27,
                                            letterSpacing:
                                                wide ? -1.1 : -0.6)),
                              ),
                              const SizedBox(height: AppSpace.sm2),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 620),
                                child: Text(subtitle,
                                    style: AppType.body(
                                        color:
                                            AppColors.textOnDarkMuted)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // The cards lay out normally, straight after the band,
              // and paint over its overhang.
              Padding(
                  padding: EdgeInsets.symmetric(horizontal: gutter),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxWidth),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (sideBySide)
                            for (var r = 0; r < cards.length; r += perRow) ...[
                              if (r > 0) const SizedBox(height: 20),
                              IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (var i = r; i < r + perRow; i++) ...[
                                      if (i > r) const SizedBox(width: 20),
                                      Expanded(
                                          child: i < cards.length
                                              ? cards[i]
                                              : const SizedBox.shrink()),
                                    ],
                                  ],
                                ),
                              ),
                            ]
                          else
                            for (var i = 0; i < cards.length; i++) ...[
                              if (i > 0) const SizedBox(height: 12),
                              cards[i],
                            ],
                          if (onAdmin != null) ...[
                            const SizedBox(height: 16),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                key: const ValueKey('portal-admin-door'),
                                onPressed: onAdmin,
                                icon: Icon(Workspace.admin.icon, size: 18),
                                label: const Text(
                                    'Company manager: open the Admin door'),
                              ),
                            ),
                          ],
                          if (footer.isNotEmpty) ...[
                            const SizedBox(height: 24),
                            Row(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.shield_outlined,
                                    size: 15,
                                    color: AppColors.textTertiary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(footer,
                                      style: AppType.bodySmall(
                                              color:
                                                  AppColors.textTertiary)
                                          .copyWith(
                                              fontSize: 12.5,
                                              height: 1.5)),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              SizedBox(height: 32 + safe.bottom),
            ],
          ),
        ),
      ),
    );
  }
}

/// How a door card arranges itself.
enum _CardShape {
  /// Side by side on a desktop: a tall card with the three points and
  /// the button at its foot.
  column,

  /// One under another on a tablet-width window: each door is one row,
  /// with the button at its end.
  row,

  /// One under another on a phone: the icon and the title share a
  /// line, the button runs the full width.
  stacked,
}

class _DepartmentCard extends StatefulWidget {
  const _DepartmentCard({
    required this.workspace,
    required this.action,
    required this.onTap,
    required this.shape,
  });

  final Workspace workspace;
  final String action;
  final VoidCallback onTap;
  final _CardShape shape;

  @override
  State<_DepartmentCard> createState() => _DepartmentCardState();
}

class _DepartmentCardState extends State<_DepartmentCard> {
  bool _hover = false;
  bool _focus = false;

  static const _points = <Workspace, List<String>>{
    Workspace.sales: [
      'Service catalogue and approved rates',
      'Leads, quotations and follow-ups',
      'Bookings and sales invoices',
    ],
    Workspace.operations: [
      'Confirmed bookings and travellers',
      'Visas, hotels, transport and tickets',
      'Supplier confirmations',
    ],
    Workspace.finance: [
      'Customer and supplier ledgers',
      'Receipts, payments, bank and cash',
      'Statements and reports',
    ],
    Workspace.website: [
      'Website pages, packages and marketing pages',
      'Brochures, PDFs and media',
      'Rates and services published to Sales',
    ],
    Workspace.admin: [
      'All sales and operations of every department',
      'Staff accounts and permissions',
      'Settings and website content',
    ],
    Workspace.ceo: [
      'Sales, operations and accounts together',
      'Staff accounts and permissions',
      'Settings and website content',
    ],
  };

  @override
  Widget build(BuildContext context) {
    final w = widget.workspace;
    final lit = _hover || _focus;
    final shape = widget.shape;
    // A smaller tile on a phone, where it shares a line with the title.
    final tileSize = shape == _CardShape.stacked ? 40.0 : 48.0;
    final tile = Container(
      width: tileSize,
      height: tileSize,
      decoration: BoxDecoration(
        color: AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Icon(w.icon,
          size: tileSize / 2, color: AppColors.ink500),
    );
    // Who the CEO door is for, said on the door.
    final pill = w != Workspace.ceo
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.ink50,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text('SUPER ADMIN',
                style: AppType.eyebrow(color: AppColors.ink500)
                    .copyWith(fontSize: 10.5, letterSpacing: 0.9)),
          );
    final title = Text(w.label,
        style: AppType.h3(color: AppColors.textPrimary)
            .copyWith(fontSize: 20));
    final blurb = Text(w.blurb,
        style: AppType.bodySmall(color: AppColors.textSecondary));
    // The title with the pill on its line. A Wrap, so that with large
    // text the pill drops under the title instead of squeezing it. On a
    // phone the pill goes to the end of the line; in a row it follows
    // the title.
    final heading = Wrap(
      alignment: shape == _CardShape.stacked
          ? WrapAlignment.spaceBetween
          : WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpace.smd,
      runSpacing: AppSpace.xs2,
      children: [title, ?pill],
    );
    final button = Container(
      height: 46,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
      decoration: BoxDecoration(
        color: lit ? AppColors.ink700 : AppColors.ink800,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      // Shrinks rather than overflows when very large text meets the
      // fixed-width button of a row.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.action,
                style: AppType.button()
                    .copyWith(fontSize: 14.5, color: Colors.white)),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right, size: 18, color: Colors.white),
          ],
        ),
      ),
    );
    // Half of what a point's first line (13 px text, 1.5 line height)
    // has over its 15 px tick; never below zero with very small text.
    final tickSlack =
        MediaQuery.textScalerOf(context).scale(13) * 1.5 - 15;
    final tickTop = tickSlack > 0 ? tickSlack / 2 : 0.0;
    final Widget content = switch (shape) {
      _CardShape.column => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [tile, const Spacer(), ?pill]),
            const SizedBox(height: 18),
            title,
            const SizedBox(height: 6),
            blurb,
            const SizedBox(height: 16),
            for (final p in _points[w]!)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  // The tick stays on the first line of a point that
                  // wraps, centred on that line. The line grows with
                  // the reader's text size and the 15 px tick does not,
                  // so the gap above it is worked out, not fixed.
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: tickTop),
                      child: const Icon(Icons.check_circle_outline,
                          size: 15, color: AppColors.ink400),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(p,
                          style: AppType.bodySmall(
                                  color: AppColors.textTertiary)
                              .copyWith(fontSize: 13)),
                    ),
                  ],
                ),
              ),
            // Side by side the cards are stretched to one height; the
            // spacer sends each button to the bottom, so the three
            // stay in one line whatever each card's text wraps to.
            const Spacer(),
            const SizedBox(height: 14),
            button,
          ],
        ),
      // The two stacked shapes leave the three points out: they repeat
      // the line above them. Their cards are as tall as their content.
      _CardShape.row => Row(
          children: [
            tile,
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  heading,
                  const SizedBox(height: AppSpace.xs),
                  blurb,
                ],
              ),
            ),
            const SizedBox(width: AppSpace.md),
            SizedBox(width: 160, child: button),
          ],
        ),
      // The tile shares the title's line: on its own line it cost every
      // card 62 px, and the third door began at the bottom of a phone.
      _CardShape.stacked => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                tile,
                const SizedBox(width: AppSpace.smd),
                Expanded(child: heading),
              ],
            ),
            const SizedBox(height: AppSpace.sm2),
            blurb,
            const SizedBox(height: AppSpace.md),
            button,
          ],
        ),
    };
    // One button to a screen reader: its name, what it opens, and (from
    // the focus node below, which is why the card's insides are left
    // out further down and not here) that it can take the keyboard
    // focus and whether it has it.
    return Semantics(
      button: true,
      // A screen reader's "activate" reaches the card too.
      onTap: widget.onTap,
      label: widget.action == 'Open'
          ? 'Open ${w.label}'
          : 'Sign in to ${w.label}',
      hint: w.blurb,
      child: FocusableActionDetector(
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        mouseCursor: SystemMouseCursors.click,
        // Both: Space is ActivateIntent everywhere, and on the web
        // Enter is ButtonActivateIntent. A card that answers to one
        // and not the other is a button that half works.
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => widget.onTap()),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
              onInvoke: (_) => widget.onTap()),
        },
        child: ExcludeSemantics(
          child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: EdgeInsets.all(switch (shape) {
              _CardShape.column => 26,
              _CardShape.row => 20,
              _CardShape.stacked => 18,
            }),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              // One width in every state, so focus changes the colour
              // and never nudges the content.
              border: Border.all(
                color: _focus
                    ? AppColors.gold500
                    : (lit ? AppColors.ink400 : AppColors.line),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink800
                      .withValues(alpha: lit ? 0.12 : 0.05),
                  blurRadius: lit ? 28 : 14,
                  offset: Offset(0, lit ? 10 : 4),
                ),
              ],
            ),
            child: content,
          ),
          ),
        ),
      ),
    );
  }
}

/// Lahore time, ticking each half minute. Staff work shifts; the clock
/// is information, not decoration.
class _LahoreClock extends StatefulWidget {
  const _LahoreClock();

  @override
  State<_LahoreClock> createState() => _LahoreClockState();
}

class _LahoreClockState extends State<_LahoreClock> {
  Timer? _tick;
  DateTime _pkt = DateTime.now().toUtc().add(const Duration(hours: 5));

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() =>
            _pkt = DateTime.now().toUtc().add(const Duration(hours: 5)));
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hh = _pkt.hour.toString().padLeft(2, '0');
    final mm = _pkt.minute.toString().padLeft(2, '0');
    return Text('$hh:$mm Lahore',
        semanticsLabel: 'Lahore time $hh:$mm',
        // On the entrance band, so the band's muted white.
        style: AppType.bodySmall(color: AppColors.textOnDarkMuted)
            .copyWith(
                fontSize: 13,
                fontFeatures: const [FontFeature.tabularFigures()]));
  }
}

// ───────────────────────────── sign-in popup ───────────────────────────

/// The department sign-in popup. The sign-in itself is the console's
/// existing Firebase email-and-password sign-in, unchanged; the chosen
/// department is recorded first so the console opens there.
class DepartmentSignInDialog extends StatefulWidget {
  const DepartmentSignInDialog({super.key, required this.workspace});

  final Workspace workspace;

  @override
  State<DepartmentSignInDialog> createState() =>
      _DepartmentSignInDialogState();
}

class _DepartmentSignInDialogState extends State<DepartmentSignInDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _notice;

  /// useAuthEmulator throws if called twice on one instance.
  static bool _emulatorWired = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  /// Firebase's raw strings are unusable at a login box. The worst is
  /// `invalid-credential`, which Firebase returns for BOTH a wrong
  /// password AND an account that does not exist (deliberately, so the
  /// form cannot be used to list staff emails). Say what to do next
  /// instead, without revealing which of the two it was.
  static String friendlyAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'Email or password is incorrect. If your account was just '
            'created, use “Forgot password?” below to set your own.';
      case 'invalid-email':
        return 'That does not look like an email address.';
      case 'user-disabled':
        return 'This account has been suspended. Contact the CEO office.';
      case 'too-many-requests':
        return 'Too many attempts from this device. Wait a few minutes, '
            'or reset your password with “Forgot password?”.';
      case 'network-request-failed':
        return 'Could not reach the server. Check your connection and '
            'try again.';
      case 'operation-not-allowed':
        return 'Email sign-in is switched off for this project. Enable it '
            'in Firebase Console › Authentication › Sign-in method › '
            'Email/Password.';
      default:
        return e.message ?? e.code;
    }
  }

  Future<void> _signIn() async {
    if (_busy) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your work email and your password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final navigator = Navigator.of(context);
    // This popup's own route: on success it is the one removed, never
    // "whatever is on top" (a browser Back mid sign-in can change that).
    final route = ModalRoute.of(context);
    // A failed sign-in must leave the department as it was: the popup
    // can sit above a console that is already open.
    final prior = portalWorkspace.value;
    try {
      // Only ever set in an emulator build (see FirebaseBootstrap).
      if (FirebaseBootstrap.authEmulator.isNotEmpty && !_emulatorWired) {
        final parts = FirebaseBootstrap.authEmulator.split(':');
        await FirebaseAuth.instance
            .useAuthEmulator(parts.first, int.tryParse(parts.last) ?? 9099);
        _emulatorWired = true;
      }
      // The department first, so the console that appears the moment
      // the sign-in lands already knows where to open.
      setPortalWorkspace(widget.workspace);
      await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _email.text.trim(), password: _password.text);
      if (route != null && route.isActive) {
        if (route.isCurrent) {
          navigator.pop();
        } else {
          navigator.removeRoute(route);
        }
      }
    } on FirebaseAuthException catch (e) {
      setPortalWorkspace(prior);
      if (mounted) setState(() => _error = friendlyAuthError(e));
    } catch (_) {
      setPortalWorkspace(prior);
      if (mounted) {
        setState(() => _error = 'Could not sign in. Check your connection '
            'and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() {
        _notice = null;
        _error = 'Enter your email above, then tap “Forgot password?”.';
      });
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      // With email-enumeration protection on, this call succeeds even
      // when no such account exists, so "email sent" is a claim we
      // cannot make. Say the honest version.
      setState(() {
        _error = null;
        _notice = 'If an account exists for $email, a reset link is on '
            'its way. Check the spam folder too.';
      });
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = friendlyAuthError(e));
    }
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    bool obscure = false,
    bool autofocus = false,
    TextInputType? keyboard,
    List<String>? autofill,
    Widget? trailing,
    FocusNode? focusNode,
    TextInputAction? action,
    VoidCallback? onSubmit,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: AppType.labelSmall(color: AppColors.textSecondary)
                .copyWith(fontSize: 12.5)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          focusNode: focusNode,
          textInputAction: action,
          obscureText: obscure,
          autofocus: autofocus,
          enabled: !_busy,
          keyboardType: keyboard,
          autofillHints: autofill,
          onSubmitted: (_) => (onSubmit ?? _signIn)(),
          style: AppType.body(color: AppColors.textPrimary)
              .copyWith(fontSize: 15),
          decoration: InputDecoration(
            prefixIcon: Icon(icon, size: 19, color: AppColors.ink400),
            suffixIcon: trailing,
            filled: true,
            fillColor: AppColors.paper,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            // lineStrong, not line: an input's edge must be seen
            // (3:1), which the hairline token is not (tokens.dart).
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: const BorderSide(color: AppColors.lineStrong),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: const BorderSide(color: AppColors.lineStrong),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide:
                  const BorderSide(color: AppColors.gold500, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _banner(String text, {required bool error}) {
    final colour = error ? AppColors.error : AppColors.success;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: colour.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(error ? Icons.error_outline : Icons.mark_email_read_outlined,
              size: 17, color: colour),
          const SizedBox(width: 9),
          Expanded(
            child: Text(text,
                style: AppType.bodySmall(color: colour)
                    .copyWith(height: 1.45)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.workspace;
    final size = MediaQuery.sizeOf(context);
    final phone = size.width < 520;
    final p = phone ? 20.0 : 28.0;
    return PopScope(
      // A sign-in in flight is not interrupted by Esc or a stray tap.
      canPop: !_busy,
      child: Dialog(
        backgroundColor: AppColors.surface,
        insetPadding: EdgeInsets.symmetric(
            horizontal: phone ? 12 : 40, vertical: phone ? 12 : 24),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            // Less at the bottom: the last thing in the popup is a
            // 48 px tall text button, which brings its own space.
            padding: EdgeInsets.fromLTRB(p, p, p, phone ? 10 : 14),
            child: AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.ink50,
                          borderRadius:
                              BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Icon(w.icon,
                            size: 22, color: AppColors.ink500),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        // The popup's name and heading to a screen
                        // reader, said once ("Sign in to Accounts &
                        // Finance"): a bare Dialog opens without one.
                        child: Semantics(
                          namesRoute: true,
                          header: true,
                          label: 'Sign in to ${w.label}',
                          excludeSemantics: true,
                          child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Sign in',
                                style: AppType.bodySmall(
                                    color: AppColors.textTertiary)),
                            Text(w.label,
                                style: AppType.h3(
                                        color: AppColors.textPrimary)
                                    .copyWith(fontSize: 20)),
                          ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, size: 20),
                        color: AppColors.textTertiary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  _field(
                    label: 'Work email',
                    controller: _email,
                    icon: Icons.alternate_email,
                    autofocus: true,
                    keyboard: TextInputType.emailAddress,
                    autofill: const [
                      AutofillHints.username,
                      AutofillHints.email,
                    ],
                    // A phone's keyboard key moves on to the password
                    // instead of submitting half a form.
                    action: TextInputAction.next,
                    onSubmit: () => _passwordFocus.requestFocus(),
                  ),
                  const SizedBox(height: AppSpace.md),
                  _field(
                    label: 'Password',
                    controller: _password,
                    icon: Icons.lock_outline,
                    obscure: !_showPassword,
                    autofill: const [AutofillHints.password],
                    focusNode: _passwordFocus,
                    action: TextInputAction.done,
                    trailing: IconButton(
                      onPressed: () =>
                          setState(() => _showPassword = !_showPassword),
                      icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 19),
                      color: AppColors.ink400,
                      tooltip:
                          _showPassword ? 'Hide password' : 'Show password',
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpace.md),
                    _banner(_error!, error: true),
                  ],
                  if (_notice != null) ...[
                    const SizedBox(height: AppSpace.md),
                    _banner(_notice!, error: false),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 50,
                    child: FilledButton(
                      onPressed: _busy ? null : _signIn,
                      style: _navyButton(),
                      child: _busy
                          ? const SizedBox(
                              width: 19,
                              height: 19,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2.2, color: Colors.white),
                            )
                          : Text('Sign in to ${w.label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.button()
                                  .copyWith(fontSize: 14.5)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.center,
                    child: TextButton(
                      onPressed: _busy ? null : _forgotPassword,
                      // Keyboard focus draws an edge; the default tint
                      // behind a text button is too faint to find.
                      style: ButtonStyle(
                        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.sm))),
                        side: WidgetStateProperty.resolveWith((states) =>
                            states.contains(WidgetState.focused)
                                ? const BorderSide(
                                    color: AppColors.gold700, width: 2)
                                : BorderSide.none),
                      ),
                      child: Text('Forgot password?',
                          style: AppType.button().copyWith(
                              fontSize: 13.5, color: AppColors.gold700)),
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
}
