import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/brand_logo.dart';
import 'firestore_health.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import '../../data/notifications.dart';
import 'admin_content_cms.dart';
import 'admin_crm_insights.dart';
import 'admin_dashboard_home.dart';
import 'admin_finance.dart';
import 'admin_finance_saas.dart';
import 'admin_group_tickets.dart';
import 'admin_invoices.dart';
import 'admin_booking_crm.dart';
import 'admin_leads.dart';
import 'admin_marketing.dart';
import 'admin_packages.dart';
import '../../data/models/notify_events.dart';
import 'admin_notify_matrix.dart';
import 'booking_detail.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';
import 'admin_services_cms.dart';
import 'admin_settings.dart';
import 'admin_sheets.dart';
import 'admin_staff.dart';
import 'admin_email_ai.dart';
import 'admin_logs.dart';
import 'admin_wa_vendor_templates.dart';
import 'admin_twilio.dart';
import 'admin_whatsapp_templates.dart';
import 'admin_hotel_desk.dart';
import 'admin_journal.dart';
import 'admin_reconcile.dart';
import 'admin_visas.dart';
import 'finance_statement.dart';

class _Section {
  const _Section(this.icon, this.label, this.builder, this.allowed,
      {this.group = ''});
  final IconData icon;
  final String label;
  final Widget Function() builder;
  final bool Function(StaffMember) allowed;

  /// Sidebar group header (e.g. "ACCOUNTING"); '' = main group.
  final String group;
}

/// Gate a sidebar entry on a PERMISSION rather than a department.
///
/// The console used to gate on department predicates and never consulted
/// the permission system at all: `staffCan` — described in
/// permissions.dart as "the central access check" — was referenced in
/// exactly one file, admin_staff.dart, which is the screen where
/// permissions are EDITED. Ten modules and roughly fifty granular
/// actions were configurable per user and changed nothing about what
/// that user could open.
///
/// Meanwhile `_any` meant literally `=> true`. Leads & CRM, Invoices and
/// the Procurement Desk were on it, so every department saw the whole
/// sales pipeline — customer names, phone numbers, vendor pricing — and
/// Group Tickets reached Accounts because `_ticketingDepts` was built on
/// top of `_accountsOnly`. That is how an Accounts & Finance login ended
/// up holding a Procurement Desk.
bool Function(StaffMember) _perm(String permission) =>
    (m) => staffCan(m, permission);

bool _any(StaffMember m) => true;
/// The owner's own screens: Settings, the WhatsApp/Twilio and Email
/// setup, System Logs. firestore.rules gates every write those screens
/// make on isSuperAdmin() — the two owner emails, nothing else — so a
/// staff member promoted to System Admin used to open all of them and
/// have every Save refused. The role still holds every PERMISSION
/// (staffCan), which is what every other section is gated on; what it
/// does not hold is the owner's chair.
bool _superOnly(StaffMember m) => m.department == Department.superAdmin;
/// Storefront catalogue screens: rules admit the service departments
/// and the owner (isServiceDept / isSuperAdmin), by department, not by
/// permission — so the console offers them on the same terms.
bool _serviceDepts(StaffMember m) =>
    _superOnly(m) ||
    m.department == Department.visas ||
    m.department == Department.hotels ||
    m.department == Department.ticketing ||
    m.department == Department.transport;
bool _visaDept(StaffMember m) =>
    _superOnly(m) || m.department == Department.visas;
/// User Management: anyone who HOLDS users.view, resolved through
/// staffCan so department defaults count. The old check required
/// role==deptAdmin AND a raw map read — which hid the section from an
/// HR account whose ONLY module this is, while the server would have
/// allowed every read it needed.
bool _userAdmins(StaffMember m) =>
    _superOnly(m) || staffCan(m, 'users.view');

/// The Accounting group: permission AND department, because that is
/// what the server enforces (fin* rules check department == accounts).
/// Showing 18 finance screens to a sales user holding accounts.view
/// rendered every ledger as silently-empty books — worse than absent.
bool _accountsDept(StaffMember m) =>
    _superOnly(m) ||
    (m.department == Department.accounts && staffCan(m, 'accounts.view'));

final _sections = <_Section>[
  _Section(Icons.dashboard_outlined, 'Dashboard',
      () => const AdminDashboardHome(), _any,
      group: 'OPERATIONS'),
  _Section(Icons.people_alt_outlined, 'Leads & CRM',
      () => const AdminLeadsSection(), _perm('crm.view'),
      group: 'OPERATIONS'),
  _Section(Icons.insights_outlined, 'CRM Insights',
      () => const AdminCrmInsights(), _perm('crm.insights'),
      group: 'OPERATIONS'),
  // The operational board: what is confirmed, and what is about to go
  // wrong. Gated on `bookings.view`, which already exists in the
  // catalog and already sits in eight department defaults.
  _Section(Icons.event_available_outlined, 'Booking CRM',
      () => const AdminBookingCrmSection(), _perm('bookings.view'),
      group: 'OPERATIONS'),
  _Section(Icons.campaign_outlined, 'Marketing Pages',
      // marketing.view was defined and never checked. Viewing campaign
      // performance is not editing campaigns.
      () => const AdminMarketingSection(), _perm('marketing.view'),
      group: 'OPERATIONS'),
  _Section(Icons.table_chart_outlined, 'Google Sheets',
      // `sheets.view` was defined, prerequisite-linked to sheets.manage
      // and sheets.sync, enforced in firestore.rules and granted by the
      // departmentAdmin profile — and never checked here, so the screen
      // was super-admin-only and a holder of sheets.sync could not
      // reach the thing they had been given permission to do. Exactly
      // the marketing.view defect above, on the next row down.
      //
      // The permission, not the department: a super admin holds every
      // key by definition (see staffCan), so nothing is taken away.
      () => const AdminSheetsSection(), _perm('sheets.view'),
      group: 'OPERATIONS'),
  _Section(Icons.receipt_long_outlined, 'Invoices & Receipts',
      () => const AdminInvoicesSection(), _perm('invoices.view'),
      group: 'OPERATIONS'),
  _Section(Icons.card_travel, 'Packages & Services',
      () => const AdminPackagesSection(), _perm('packages.view'),
      group: 'OPERATIONS'),
  _Section(Icons.airplane_ticket_outlined, 'Group Tickets',
      () => const AdminGroupTicketsSection(), _perm('groupTickets.view'),
      group: 'OPERATIONS'),
  _Section(Icons.miscellaneous_services_outlined, 'Services & Rates',
      () => const AdminServicesCms(), _serviceDepts,
      group: 'OPERATIONS'),
  _Section(Icons.approval_outlined, 'Visas',
      () => const AdminVisasScreen(), _visaDept,
      group: 'OPERATIONS'),
  _Section(Icons.hotel_outlined, 'Procurement Desk',
      () => const AdminHotelDesk(), _perm('procurement.view'),
      group: 'OPERATIONS'),
  // ── Accounting: full SaaS finance module, one button per section ──
  _Section(Icons.speed_outlined, 'Finance Dashboard',
      () => const FinanceDashboardScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.account_tree_outlined, 'Chart of Accounts',
      () => const ChartOfAccountsScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.edit_note_outlined, 'Journal Entry',
      () => const JournalEntryScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.fact_check_outlined, 'Bank Reconciliation',
      () => const BankReconcileScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  // There is deliberately no 'Agents' ledger entry here: the business
  // is B2C only (owner decision, Aug 2026). The Party model still
  // understands type 'agent' so any HISTORICAL agent vouchers keep
  // rendering in statements — removing the menu removes the workflow,
  // not the records.
  _Section(Icons.person_outline, 'Customers',
      () => const FinPartiesScreen(type: 'customer'), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.storefront_outlined, 'Vendors',
      () => const FinPartiesScreen(type: 'vendor'), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.description_outlined, 'Statements',
      () => const PartyStatementsScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.point_of_sale_outlined, 'Posting Center',
      () => const PostingCenterScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  // One Vouchers entry, not four: the register carries its own type
  // filter (All / Journal / Receipt / Payment / …), so the three pinned
  // duplicates bought nothing except a 20-item ACCOUNTING group. The
  // VouchersScreen(only:) constructor stays for anything that wants a
  // pinned register — only the duplicate sidebar buttons are gone.
  _Section(Icons.receipt_outlined, 'Vouchers',
      () => const VouchersScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.account_balance_outlined, 'Bank & Cash',
      () => const BankCashScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.folder_open_outlined, 'File Costing',
      () => const FileCostingScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.price_change_outlined, 'Service Costing',
      () => const ServiceCostingScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.assessment_outlined, 'Reports & Statements',
      () => const FinanceReportsScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.percent_outlined, 'Tax & Charges',
      () => const TaxChargesScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.branding_watermark_outlined, 'Document Branding',
      () => const DocBrandingScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  _Section(Icons.manage_accounts_outlined, 'Finance Users',
      () => const FinanceUsersScreen(), _accountsDept,
      group: 'ACCOUNTING'),
  // ── Site management ──
  // Was _superOnly, while firestore.rules' canEditContent() has always
  // allowed a content editor — so the permission was real on the server
  // and unreachable in the UI. Nobody's access widens today: content.edit
  // is in no existing department's defaults.
  _Section(Icons.article_outlined, 'Website Content',
      () => const AdminContentCms(), _perm('content.edit'), group: 'MANAGE'),
  _Section(Icons.badge_outlined, 'User Management',
      () => const AdminStaffSection(), _userAdmins, group: 'MANAGE'),
  _Section(Icons.chat_outlined, 'WhatsApp Templates',
      () => const AdminWhatsAppTemplates(), _superOnly,
      group: 'MANAGE'),
  _Section(Icons.sms_outlined, 'Vendor WA Templates',
      () => const AdminVendorWaTemplates(), _perm('procurement.manage'),
      group: 'MANAGE'),
  _Section(Icons.forum_outlined, 'Twilio / WhatsApp Setup',
      () => const AdminTwilioSetup(), _superOnly,
      group: 'MANAGE'),
  _Section(Icons.mark_email_read_outlined, 'Email & AI Setup',
      () => const AdminEmailAiSetup(), _superOnly,
      group: 'MANAGE'),
  _Section(Icons.receipt_long_outlined, 'System Logs',
      () => const AdminSystemLogs(), _superOnly,
      group: 'MANAGE'),
  _Section(Icons.settings_outlined, 'Settings',
      () => const AdminSettingsSection(), _superOnly, group: 'MANAGE'),
];

class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key});

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  /// Where the operator has been, and where they were going.
  ///
  /// An application has Back. A website has the browser's, which leaves
  /// /admin entirely and drops the operator on the marketing site — so
  /// the console keeps its own trail. Indices into the VISIBLE section
  /// list, which is stable for a given signed-in person.
  final _back = <int>[];
  final _forward = <int>[];

  void _go(int i) {
    if (i == _index) return;
    setState(() {
      _back.add(_index);
      // A new destination ends the forward trail, exactly as a browser
      // does — otherwise Forward walks into a branch nobody took.
      _forward.clear();
      _index = i;
    });
  }

  void _goBack() {
    if (_back.isEmpty) return;
    setState(() {
      _forward.add(_index);
      _index = _back.removeLast();
    });
  }

  void _goForward() {
    if (_forward.isEmpty) return;
    setState(() {
      _back.add(_index);
      _index = _forward.removeLast();
    });
  }

  int _index = 0;
  bool _remindersSent = false;

  @override
  void initState() {
    super.initState();
    // Before the first paint, not lazily on the first `cc` read: a
    // console that renders light for one frame and then flips to dark
    // reads as a rendering fault, not as a remembered preference.
    loadConsoleBrightness();
  }

  @override
  void dispose() {
    // Brightness is global — `cc` has no BuildContext and cannot be —
    // and the console is not the only thing that reads it any more:
    // AppType resolves its colour defaults through the same palette, so
    // a dark console left switched on would follow the operator out to
    // the marketing site when they click "View website" and paint a
    // white page in light-on-white type.
    //
    // Scoping it to this widget's lifetime is what makes the global
    // safe. The preference itself is in localStorage and comes back in
    // initState; what resets here is only the live value.
    consoleBrightness.value = false;
    super.dispose();
  }

  /// The console's root, and the ONE place its brightness is applied.
  ///
  /// Two things happen here and they are not the same thing. The
  /// [ValueListenableBuilder] rebuilds this subtree when the preference
  /// changes, which is what makes the ~850 `cc.*` reads below resolve
  /// against the other palette. The [Theme] handles what `cc` cannot
  /// reach: a dialog's background, a dropdown's sheet, a text field's
  /// cursor — Material paints those from `Theme.of(context)` no matter
  /// what this codebase does, and without this wrapper they would stay
  /// white over a dark console.
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: consoleBrightness,
        builder: (context, _, _) => Theme(
          data: consoleTheme(cc, Theme.of(context)),
          child: _console(context),
        ),
      );

  Widget _console(BuildContext context) {
    final self = ref.watch(staffSelfProvider);
    final me = self.value;
    // Fire follow-up-due reminders once per console session, as soon
    // as the lead pipeline has loaded.
    ref.listen(leadsProvider, (_, next) {
      final leads = next.value;
      if (leads != null && !_remindersSent) {
        _remindersSent = true;
        ref.read(adminRepoProvider).sendFollowUpReminders(leads);
      }
    });
    // Still looking. Rendering the lockout here is how the Super Admin
    // got told they had no access on every cold load: the role read had
    // simply not come back yet, and "no value" is not "no access".
    if (me == null && self.isLoading) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5)),
              SizedBox(height: AppSpace.md),
              Text('Checking your access…'),
            ],
          ),
        ),
      );
    }
    // We asked and could not find out. Also not "no access" — and
    // recoverable, so say so and offer the retry rather than presenting
    // a dead end.
    if (me == null && self.hasError) {
      return Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.xl),  // density: generous
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.cloud_off_outlined,
                        color: cc.gold600, size: 40),
                    const SizedBox(height: AppSpace.md),
                    Text('Could not check your access',
                        style: AppType.h2()),  // density: generous
                    const SizedBox(height: AppSpace.sm),
                    Text(
                      'This is a connection problem, not a permission '
                      'one — your access is unchanged. '
                      '${self.error}',
                      textAlign: TextAlign.center,
                      style: AppType.bodySmall(),
                    ),
                    const SizedBox(height: AppSpace.lg),
                    FilledButton(
                      onPressed: () =>
                          ref.invalidate(staffSelfProvider),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (me == null) {
      // Asked, answered: signed in and not whitelisted staff.
      return Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.xl),  // density: generous
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.hourglass_top,
                        color: cc.gold600, size: 40),
                    const SizedBox(height: AppSpace.md),
                    Text('Awaiting access', style: AppType.h2()),  // density: generous
                    const SizedBox(height: AppSpace.sm),
                    Text(
                      'Your account exists but hasn\'t been assigned a '
                      'department yet. Ask the Super Admin to add '
                      '"${FirebaseAuth.instance.currentUser?.email}" '
                      'under Staff.',
                      textAlign: TextAlign.center,
                      style: AppType.bodySmall(),
                    ),
                    const SizedBox(height: AppSpace.lg),
                    OutlinedButton(
                      onPressed: () => FirebaseAuth.instance.signOut(),
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final visible = _sections
        .where((s) => s.allowed(me))
        .toList(growable: false);
    final index = _index.clamp(0, visible.length - 1);
    final wide = MediaQuery.sizeOf(context).width >= 980;

    final sideNav = _SideNav(
      me: me,
      sections: visible,
      selected: index,
      onSelect: (i) {
        _go(i);
        if (!wide) Navigator.of(context).maybePop(); // close drawer
      },
    );

    return Scaffold(
      backgroundColor: cc.paper,
      drawer: wide ? null : Drawer(width: 264, child: sideNav),
      body: Row(
        children: [
          if (wide) SizedBox(width: 248, child: sideNav),
          Expanded(
            child: Column(
              children: [
                // Loud, persistent warning when THIS TAB's writes are
                // silently dying (wedged Firestore persistence).
                const FirestoreHealthBanner(),
                _TopBar(
                  title: visible[index].label,
                  group: visible[index].group,
                  me: me,
                  showMenu: !wide,
                  onBack: _back.isEmpty ? null : _goBack,
                  onForward: _forward.isEmpty ? null : _goForward,
                  // The breadcrumb's group jumps to the first section in
                  // it — a crumb you cannot click is a label wearing a
                  // navigation costume.
                  onGroup: () {
                    final i = visible
                        .indexWhere((s) => s.group == visible[index].group);
                    if (i >= 0) _go(i);
                  },
                ),
                const Divider(height: 1),
                Expanded(child: visible[index].builder()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// SaaS-grade top bar: breadcrumb trail, notification bell, avatar with
/// name + role chip, website & sign-out actions.
class _TopBar extends ConsumerWidget {
  const _TopBar({
    required this.title,
    required this.group,
    required this.me,
    required this.showMenu,
    this.onBack,
    this.onForward,
    this.onGroup,
  });

  final String title;
  final String group;
  final StaffMember me;
  final bool showMenu;

  /// Null when there is nowhere to go — a disabled control that says so
  /// beats one that looks live and does nothing.
  final VoidCallback? onBack;
  final VoidCallback? onForward;
  final VoidCallback? onGroup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width > 760;
    final isSuper = me.department == Department.superAdmin;
    final notifications = [
      for (final n in ref.watch(notificationsProvider(me)).value ??
          const <AppNotification>[])
        if (n.visibleTo(me)) n
    ];
    final dueCount =
        notifications.where((n) => !n.readFor(me.email)).length;
    return Container(
      // 52, not 62. Ten pixels of chrome on every screen is ten pixels
      // of rows an operator cannot see.
      height: 52,
      color: cc.surface,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.smd),
      child: Row(
        children: [
          if (showMenu)
            IconButton(
              onPressed: () => Scaffold.of(context).openDrawer(),
              icon: Icon(Icons.menu, color: cc.ink800),
            ),
          // ── the trail ───────────────────────────────────────────────
          IconButton(
            tooltip: onBack == null ? 'Nothing to go back to' : 'Back',
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back),
          ),
          IconButton(
            tooltip: onForward == null ? 'Nothing ahead' : 'Forward',
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: onForward,
            icon: const Icon(Icons.arrow_forward),
          ),
          const SizedBox(width: 4),
          // Breadcrumb trail. The group crumb navigates.
          if (wide && group.isNotEmpty) ...[
            InkWell(
              onTap: onGroup,
              borderRadius: BorderRadius.circular(AppRadius.xs),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 6, vertical: 3),
                child: Text(group,
                    style: AppType.labelSmall(color: cc.textTertiary)),
              ),
            ),
            Icon(Icons.chevron_right,
                size: 14, color: cc.textTertiary),
            const SizedBox(width: 2),
          ],
          Flexible(
            child: Text(title,
                overflow: TextOverflow.ellipsis,
                style: AppType.h3().copyWith(fontSize: 14.5)),
          ),
          const Spacer(),
          // Notification center bell with unread badge.
          Stack(children: [
            IconButton(
              tooltip: dueCount == 0
                  ? 'Notifications'
                  : '$dueCount unread notifications',
              onPressed: () => _openNotifications(
                  context, me, notifications),
              icon: Icon(Icons.notifications_none,
                  color: cc.ink800),
            ),
            if (dueCount > 0)
              Positioned(
                right: 9,
                top: 9,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                      color: cc.error, shape: BoxShape.circle),
                  constraints:
                      const BoxConstraints(minWidth: 15, minHeight: 15),
                  child: Text('$dueCount',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: cc.onAccent,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800)),
                ),
              ),
          ]),
          IconButton(
            tooltip: cc.dark ? 'Switch to light' : 'Switch to dark',
            onPressed: () => setConsoleBrightness(!cc.dark),
            icon: Icon(
                cc.dark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                color: cc.ink800),
          ),
          IconButton(
            tooltip: 'View website',
            onPressed: () => context.go('/'),
            icon: Icon(Icons.storefront_outlined,
                color: cc.ink800),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: Icon(Icons.logout, color: cc.ink800),
          ),
          const SizedBox(width: 4),
          // Identity: avatar + name + role chip.
          Container(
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
                child: Text(
                    (me.name.isNotEmpty ? me.name : me.email)[0]
                        .toUpperCase(),
                    style: AppType.h3(color: Colors.white)
                        .copyWith(fontSize: 14)),
              ),
              if (wide) ...[
                const SizedBox(width: 8),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        me.name.isNotEmpty
                            ? me.name
                            : me.email.split('@').first,
                        style: AppType.h3().copyWith(fontSize: 12.5)),
                    Text(isSuper ? 'CEO / SUPER ADMIN' : me.department.label.toUpperCase(),
                        style: AppType.eyebrow(color: cc.gold700)
                            .copyWith(fontSize: 8, letterSpacing: 1.2)),
                  ],
                ),
              ],
            ]),
          ),
        ],
      ),
    );
  }

  /// Notification center: newest first, per-user read state, mark-all.
  ///
  /// Three things a list of notifications has to do that a plain list
  /// does not: separate what is still OUTSTANDING from what has been
  /// read, show which of them are urgent without making everything look
  /// urgent, and open the thing it is about. The third is what turns a
  /// notification from a note into a way in.
  void _openNotifications(BuildContext context, StaffMember me,
      List<AppNotification> items) {
    showDialog<void>(
      context: context,
      builder: (context) => _NotificationCentre(me: me, items: items),
    );
  }
}

class _NotificationCentre extends StatefulWidget {
  const _NotificationCentre({required this.me, required this.items});
  final StaffMember me;
  final List<AppNotification> items;

  @override
  State<_NotificationCentre> createState() => _NotificationCentreState();
}

class _NotificationCentreState extends State<_NotificationCentre> {
  bool _unreadOnly = false;
  String _group = '';

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    // The groups actually present, not all of them: a filter offering
    // "Money" on a list with no money in it is a dead end.
    final groups = <String>{
      for (final n in widget.items) _groupOf(n),
    }.toList()
      ..sort();
    final items = [
      for (final n in widget.items)
        if (!(_unreadOnly && n.readFor(me.email)) &&
            (_group.isEmpty || _groupOf(n) == _group))
          n,
    ];
    final unread =
        widget.items.where((n) => !n.readFor(me.email)).length;

    return AlertDialog(
      title: Row(children: [
        const Expanded(child: Text('Notifications')),
        IconButton(
          tooltip: 'What I get notified about',
          icon: const Icon(Icons.tune, size: 18),
          onPressed: () {
            Navigator.pop(context);
            showMyNotifications(context);
          },
        ),
        TextButton(
          onPressed: unread == 0
              ? null
              : () {
                  for (final n in widget.items) {
                    if (!n.readFor(me.email)) {
                      markNotificationRead(n.id, me.email);
                    }
                  }
                  Navigator.pop(context);
                },
          child: const Text('Mark all read'),
        ),
      ]),
      content: SizedBox(
        width: dialogWidth(context, 520),
        height: 520,
        child: Column(children: [
          SizedBox(
            height: 36,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              FilterChip(
                label: Text(unread == 0 ? 'Unread' : 'Unread ($unread)'),
                selected: _unreadOnly,
                onSelected: (v) => setState(() => _unreadOnly = v),
              ),
              for (final g in groups) ...[
                const SizedBox(width: 6),
                FilterChip(
                  label: Text(g),
                  selected: _group == g,
                  onSelected: (v) => setState(() => _group = v ? g : ''),
                ),
              ],
            ]),
          ),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                        _unreadOnly || _group.isNotEmpty
                            ? 'Nothing matches that filter.'
                            : 'Nothing yet — leads, bookings, deadlines, '
                                'payments and imports appear here.',
                        textAlign: TextAlign.center,
                        style: AppType.bodySmall()))
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) =>
                        _tile(context, items[i], me),
                  ),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }

  static String _groupOf(AppNotification n) =>
      notifyEventById(n.event)?.group ?? 'General';

  Widget _tile(BuildContext context, AppNotification n, StaffMember me) {
    final unread = !n.readFor(me.email);
    final def = notifyEventById(n.event);
    final priority = n.priority.isNotEmpty
        ? n.priority
        : (def?.priority ?? 'normal');
    final loud = priority == 'urgent' || priority == 'high';
    final opens = _opensBooking(n);
    return ListTile(
      dense: true,
      onTap: () {
        markNotificationRead(n.id, me.email);
        if (opens.isNotEmpty) {
          Navigator.pop(context);
          showBookingDetail(context, opens);
        }
      },
      leading: Icon(
        switch (def?.group ?? '') {
          'Leads' => Icons.person_add_alt_outlined,
          'Bookings' => Icons.event_available_outlined,
          'Money' => Icons.payments_outlined,
          'Work' => Icons.checklist_outlined,
          'Procurement' => Icons.storefront_outlined,
          'System' => Icons.settings_outlined,
          _ => switch (n.type) {
              'lead' => Icons.person_add_alt_outlined,
              'assignment' => Icons.assignment_ind_outlined,
              'invoice' => Icons.request_quote_outlined,
              'payment' => Icons.payments_outlined,
              'sheet' => Icons.table_chart_outlined,
              _ => Icons.notifications_none,
            },
        },
        size: 18,
        color: unread
            ? (loud ? notifyPriorityColour(priority) : cc.gold600)
            : cc.textTertiary,
      ),
      title: Row(children: [
        Flexible(
          child: Text(n.title,
              overflow: TextOverflow.ellipsis,
              style: AppType.bodySmall().copyWith(
                  color: cc.textPrimary,
                  fontWeight:
                      unread ? FontWeight.w700 : FontWeight.w500)),
        ),
        // Only the loud ones are labelled. A badge on every row is a
        // badge nobody reads.
        if (loud && unread) ...[
          const SizedBox(width: 6),
          StatusPill(priority.toUpperCase(),
              notifyPriorityColour(priority)),
        ],
      ]),
      subtitle: Text(
          [
            if (n.body.isNotEmpty) n.body,
            if (n.dept.isNotEmpty) Department.byId(n.dept).label,
            if (n.at != null) momentOf(n.at),
            if (opens.isNotEmpty) 'tap to open',
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppType.bodySmall(color: cc.textTertiary)
              .copyWith(fontSize: 10.5)),
      trailing: unread
          ? Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                  color: cc.gold500, shape: BoxShape.circle))
          : null,
    );
  }

  /// The booking number this notification is about, or ''.
  ///
  /// Only bookings today: they are the records with a detail view that
  /// opens from anywhere. A notification about something with no such
  /// view says nothing about tapping, rather than promising it.
  static String _opensBooking(AppNotification n) {
    const prefix = 'confirmedBookings/';
    if (n.refPath.startsWith(prefix)) {
      return n.refPath.substring(prefix.length);
    }
    return '';
  }
}

/// Premium dark sidebar: brand at top, gradient-pill selection, staff
/// identity at the bottom. Used full-height on desktop, as a drawer on
/// tablets/phones.
class _SideNav extends StatefulWidget {
  const _SideNav(
      {required this.me,
      required this.sections,
      required this.selected,
      required this.onSelect});

  final StaffMember me;
  final List<_Section> sections;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  State<_SideNav> createState() => _SideNavState();
}

class _SideNavState extends State<_SideNav> {
  /// Collapsed group names, session-local. The console opens with every
  /// group expanded — exactly the old rail — and collapsing is an
  /// opt-in tidy for accounts that hold many modules. Selection is an
  /// index into the sections list, so hiding rows never moves it.
  final Set<String> _collapsed = {};

  /// What the operator has typed into the rail's search box.
  ///
  /// Thirty-five modules is more than anybody scans. Search is the only
  /// control here that makes a large console feel small, and it filters
  /// which rows are DRAWN — never which exist, because selection is an
  /// index into the full list and a filtered list would move it.
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(int i) =>
      _q.isEmpty ||
      sections[i].label.toLowerCase().contains(_q) ||
      sections[i].group.toLowerCase().contains(_q);

  /// Whether any row under this group survives the search, so an empty
  /// group heading is never left hanging over nothing.
  bool _anyMatch() {
    for (var i = 0; i < sections.length; i++) {
      if (_matches(i)) return true;
    }
    return false;
  }

  bool _groupHasMatch(String group) {
    for (var i = 0; i < sections.length; i++) {
      if (sections[i].group == group && _matches(i)) return true;
    }
    return false;
  }

  StaffMember get me => widget.me;
  List<_Section> get sections => widget.sections;
  int get selected => widget.selected;
  ValueChanged<int> get onSelect => widget.onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.inkGradient),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.md, AppSpace.lg, AppSpace.md, AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Logo on a white card — reads crisp on the dark rail.
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.md, vertical: AppSpace.md),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      boxShadow: AppShadows.rest,
                    ),
                    child: const Center(child: BrandLogo(height: 34)),
                  ),
                  const SizedBox(height: AppSpace.sm2),
                  Center(
                    child: Text('ADMIN CONSOLE',
                        style: AppType.eyebrow(
                                color: AppColors.navGroup)
                            .copyWith(fontSize: 9, letterSpacing: 3)),
                  ),
                ],
              ),
            ),
            Container(
                height: 1,
                margin:
                    const EdgeInsets.symmetric(horizontal: AppSpace.md),
                color: Colors.white.withValues(alpha: .08)),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.md, AppSpace.sm, AppSpace.md, 0),
              child: TextField(
                controller: _search,
                onChanged: (v) =>
                    setState(() => _q = v.trim().toLowerCase()),
                style: AppType.body(color: Colors.white)
                    .copyWith(fontSize: 12.5),
                cursorColor: cc.gold600,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search the console',
                  hintStyle: AppType.bodySmall(color: AppColors.navGroup)
                      .copyWith(fontSize: 12),
                  prefixIcon: const Icon(Icons.search,
                      size: 16, color: AppColors.navGroup),
                  prefixIconConstraints:
                      const BoxConstraints(minWidth: 30, minHeight: 30),
                  suffixIcon: _q.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close,
                              size: 14, color: AppColors.navGroup),
                          tooltip: 'Clear',
                          onPressed: () => setState(() {
                            _search.clear();
                            _q = '';
                          }),
                        ),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: .06),
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 9),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Expanded(
              child: ListView(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                children: [
                  if (_q.isNotEmpty && !_anyMatch())
                    Padding(
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Text(
                          'Nothing here matches "$_q". It may belong to '
                          'a department you do not work in.',
                          style: AppType.bodySmall(
                              color: AppColors.navGroup)),
                    ),
                  for (var i = 0; i < sections.length; i++) ...[
                    if (sections[i].group.isNotEmpty &&
                        _groupHasMatch(sections[i].group) &&
                        (i == 0 ||
                            sections[i - 1].group != sections[i].group))
                      InkWell(
                        onTap: () => setState(() {
                          final g = sections[i].group;
                          if (!_collapsed.remove(g)) _collapsed.add(g);
                        }),
                        borderRadius:
                            BorderRadius.circular(AppRadius.sm),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                              AppSpace.md, AppSpace.md, AppSpace.sm, 6),
                          child: Row(children: [
                            Text(sections[i].group,
                                style: AppType.eyebrow(
                                        color: AppColors.navGroup)
                                    .copyWith(
                                        fontSize: 9, letterSpacing: 2)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Container(
                                  height: 1,
                                  color: Colors.white
                                      .withValues(alpha: .07)),
                            ),
                            Icon(
                                _collapsed.contains(sections[i].group)
                                    ? Icons.expand_more
                                    : Icons.expand_less,
                                size: 14,
                                color: AppColors.navGroup),
                          ]),
                        ),
                      ),
                    // A collapsed group hides its rows — except the one
                    // you are ON, so the rail always shows where you
                    // are. A search overrides the collapse: hiding a
                    // result because its group happens to be shut is
                    // the search failing at its one job.
                    if (_matches(i) &&
                        (_q.isNotEmpty ||
                            !_collapsed.contains(sections[i].group) ||
                            i == selected))
                      _NavItem(
                        icon: sections[i].icon,
                        label: sections[i].label,
                        selected: i == selected,
                        onTap: () => onSelect(i),
                      ),
                  ],
                ],
              ),
            ),
            Container(
                height: 1,
                margin:
                    const EdgeInsets.symmetric(horizontal: AppSpace.md),
                color: Colors.white.withValues(alpha: .08)),
            Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor:
                        Colors.white.withValues(alpha: .12),
                    child: Text(
                        me.email.isEmpty
                            ? '•'
                            : me.email[0].toUpperCase(),
                        style: AppType.h3(color: Colors.white)
                            .copyWith(fontSize: 13)),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(me.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodySmall(
                                    color: AppColors.navIcon)
                                .copyWith(fontSize: 11)),
                        // Which desk this console belongs to. The rail
                        // already shows only that department's modules;
                        // saying so out loud is the difference between
                        // "there is nothing here" and "this is not
                        // mine".
                        Text(me.department.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.eyebrow(
                                    color: AppColors.navGroup)
                                .copyWith(fontSize: 8.5,
                                    letterSpacing: 1.4)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem(
      {required this.icon,
      required this.label,
      required this.selected,
      required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: AppMotion.uiBase,
            // 11 gave a ~46px row. At 7 it is ~38 — four more
            // destinations visible in the same rail, and still well
            // over the 24px hit target with the icon and label inside.
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md, vertical: 7),
            decoration: BoxDecoration(
              gradient: selected ? AppColors.navSelectedGradient : null,
              color: selected
                  ? null
                  : _hovered
                      ? Colors.white.withValues(alpha: .06)
                      : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              boxShadow: selected ? AppShadows.goldGlow : null,
            ),
            child: Row(
              children: [
                Icon(widget.icon,
                    size: 18,
                    color: selected
                        ? Colors.white
                        : AppColors.navIcon),
                const SizedBox(width: AppSpace.sm2),
                Expanded(
                  child: Text(widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.button().copyWith(
                          fontSize: 12.5,
                          letterSpacing: .3,
                          color: selected
                              ? Colors.white
                              : AppColors.navItem)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
