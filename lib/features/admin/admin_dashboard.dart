import 'vendor_bill_trail.dart';
import 'documents/document_library.dart';
import 'service_rate_management.dart';
import '../../core/utils/speed_log.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseFirestore;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import '../../core/utils/app_messenger.dart' show showRootSnack;
import '../../core/utils/export/file_ready_sheet.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import 'firestore_health.dart';
import 'portal/department_portal.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_access.dart';
import '../../data/models/permissions.dart';
import '../../data/notifications.dart';
import 'admin_crm_insights.dart';
import 'admin_dashboard_home.dart';
import 'admin_finance.dart';
import 'admin_finance_saas.dart';
import 'admin_group_tickets.dart';
import 'admin_invoices.dart';
import 'admin_booking_crm.dart';
import 'admin_leads.dart';
import '../../data/models/notify_events.dart';
import 'admin_notify_matrix.dart';
import 'booking_detail.dart';
import 'booking_providers.dart';
import 'daily_roe.dart';
import 'admin_providers.dart';
import 'desktop_alerts.dart';
import 'desktop_alerts_toggle.dart';
import 'portal/launch_shortcut.dart';
import 'service_posting_screen.dart';
import 'safeguards.dart' show showApprovals;
import 'staff_access_problem.dart';
import 'transaction_panel.dart' show showPaymentQueue, showTransaction;
import 'widgets/admin_ui.dart';
import 'widgets/unsaved_work.dart';
import 'admin_settings.dart';
import 'admin_sheets.dart';
import 'admin_staff.dart';
import 'admin_email_ai.dart';
import 'admin_logs.dart';
import 'admin_wa_vendor_templates.dart';
import 'admin_twilio.dart';
import 'admin_whatsapp_templates.dart';
import 'admin_hotel_desk.dart';
import 'admin_reconcile.dart';
import 'general_ledger.dart';
import 'uncosted_report.dart';
import 'finance_statement.dart';
import 'ops/hotel_checkins.dart';
import 'ops/transport_dispatch.dart';
import '../../core/pwa/pwa_install.dart';
import 'console_help.dart';
import 'reports_hub.dart';
import 'visa_travel_report.dart';
import 'widgets/admin_nav_config.dart';
import 'widgets/admin_responsive.dart';
import 'service_catalogue.dart';
import 'widgets/admin_quotation_button.dart';
import 'quotation/quotation_adapter.dart' show warmQuotationPdf;
import 'quotation/admin_quotation_builder.dart';
import 'quotation/admin_quotation_list.dart' show askQuotationSearch;
import 'quotation/quotation_detail.dart' show showQuotationWork;
import 'quotation/quotation_new_flow.dart';
import 'widgets/admin_sidebar.dart';
import 'widgets/admin_topbar.dart';

class _Section {
  const _Section(this.icon, this.label, this.builder, this.allowed,
      {this.group = ''});
  final IconData icon;
  final String label;
  final Widget Function() builder;
  final bool Function(StaffMember) allowed;

  /// Sidebar group header (e.g. "FINANCE"); '' = main group.
  final String group;

  /// The same destination under another rail heading. Used by the
  /// department views, which re-file a section without touching its
  /// builder or its gate.
  _Section inGroup(String g) =>
      _Section(icon, label, builder, allowed, group: g);
}

/// The Sales rail: the catalogue to sell from, then the customer's
/// path from enquiry to invoice, then the booking's progress.
const kSalesRail = <(String, List<String>)>[
  ('OVERVIEW', ['Dashboard']),
  ('SALES', ['Service Catalogue', 'Website Leads', 'Quotations', 'CRM Insights']),
  // Sales reads where its own bookings stand. The transport and hotel
  // boards are the Operations team's and live behind its door only
  // (owner decision 2026-12-12).
  ('BOOKINGS & BILLING', ['Booking CRM', 'Invoices & Receipts', 'Group Tickets']),
  ('REPORTS', ['Reports']),
];

/// The Operations rail: confirmed bookings and their execution, then
/// the supplier side and the rates Operations uploads.
const kOperationsRail = <(String, List<String>)>[
  ('OVERVIEW', ['Dashboard']),
  // What is published on the website (visa pages, packages, the
  // public services list) is edited behind the Website door only
  // (owner decision 2026-12-14).
  ('BOOKINGS', ['Booking CRM']),
  ('VISA DESK', ['Visa Travel Tracking']),
  ('HOTEL DESK', ['Hotel check-ins']),
  ('TRANSPORT DESK', ['Transport dispatch']),
  ('TICKETING DESK', ['Group Tickets']),
  // 'Procurement Desk' sat here until it was archived
  // (kProcurementDeskArchived).
  ('RATES (READ ONLY)', ['Service Catalogue']),
  ('REPORTS', ['Reports']),
];

/// The Website & Digital Content rail: what is published, the files
/// it publishes, and the enquiries the website brings in.
const kWebsiteRail = <(String, List<String>)>[
  ('OVERVIEW', ['Dashboard']),
  // Website editing left the Console (owner request 2026-12-16):
  // only the Google Sheets link stays; website leads go to Sales.
  ('WEBSITE', ['Google Sheets']),
  ('RATES FOR SALES', ['Group Tickets']),
  // Website enquiries are not here: every lead goes to Sales.
  ('BROCHURES & MEDIA', ['Service Catalogue', 'Documents']),
];

/// The only "Content & System" tools a working department keeps in
/// its own menu. Website and marketing tools live behind the Website
/// door, staff accounts and settings behind Admin and CEO. This is
/// what put Marketing Pages and Website Content in an Accounts menu:
/// every door used to append the whole group.
const kDeskSystemTools = {
  'Google Sheets', 'User Management', 'Documents', 'Service Rate Management',
};

/// The sections a department's rail offers, from the full list.
///
/// A VIEW over the same sections, never a new gate: every entry keeps
/// its own `allowed` predicate, which the caller still applies, so a
/// department view can only ever hide a destination — it cannot grant
/// one. What the server allows is unchanged either way.
///
/// - CEO (Super Admin accounts only): everything, unfiltered.
/// - Sales & Operations: everything except the Accounting group.
/// - Accounts & Finance: the Accounting group first, with Invoices &
///   Receipts filed beside the Finance Dashboard; then, for an Accounts
///   login, the sales records it could already read (dashboard,
///   quotations, bookings, leads) under one "SALES RECORDS" heading, so
///   nobody loses a screen they had. The owner accounts get those in
///   the Sales & Operations department instead, one switch away.
List<_Section> _sectionsForWorkspace(
    List<_Section> all, Workspace ws, StaffMember me) {
  // The CEO door: the whole menu under its own headings, exactly as
  // the Super Admin accounts saw it before there were departments.
  if (ws == Workspace.ceo) return all;
  if (ws == Workspace.admin) {
    return [
      for (final s in all)
        if (s.group != 'FINANCE' || kPartyBookSections.contains(s.label)) s,
    ];
  }
  // Sales sells; Operations executes. Each door files the same
  // sections under its own headings, in the order of its day.
  if (ws == Workspace.sales ||
      ws == Workspace.operations ||
      ws == Workspace.website) {
    final plan = ws == Workspace.sales
        ? kSalesRail
        : ws == Workspace.operations
            ? kOperationsRail
            : kWebsiteRail;
    _Section? named(String label) {
      for (final s in all) {
        if (s.label == label) return s;
      }
      return null;
    }

    return [
      for (final (group, labels) in plan)
        for (final l in labels)
          if (named(l) != null) named(l)!.inGroup(group),
      if (ws != Workspace.website)
        for (final s in all)
          if (s.group == 'CONTENT & SYSTEM' &&
              kDeskSystemTools.contains(s.label))
            s,
    ];
  }
  final finance = [
    for (final s in all)
      if (s.group == 'FINANCE') s,
  ];
  final invoices = [
    for (final s in all)
      if (s.label == 'Invoices & Receipts') s.inGroup('FINANCE'),
  ];
  final owner = me.department == Department.superAdmin;
  return [
    if (finance.isNotEmpty) finance.first,
    ...invoices,
    ...finance.skip(1),
    for (final s in all)
      if (s.group == 'REPORTS') s,
    if (!owner)
      for (final s in all)
        if (s.group != 'FINANCE' &&
            s.group != 'CONTENT & SYSTEM' &&
            kAccountsReference.contains(s.label))
          s.inGroup('SALES RECORDS'),
    // Accounts carries no website, marketing or staff-account tools;
    // receipts and payment proofs are its documents.
    for (final s in all)
      if (s.label == 'Documents') s,
  ];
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
const kPartyBookSections = {'Customers', 'Travel Agents', 'Vendors'};

bool _superOnly(StaffMember m) => m.department == Department.superAdmin;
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
    (m.worksAccounts && staffCan(m, 'accounts.view'));

/// Agent, customer and vendor accounts: Accounts, the CEO, and the
/// company manager (who keeps the accounts without the ledger).
bool _partyBook(StaffMember m) => _accountsDept(m) || isPartyBookOnly(m);

/// A desk that may update bookings and is not Accounts (who have the
/// same screen inside the Posting Center).
bool _importDesk(StaffMember m) =>
    !_accountsDept(m) && staffCan(m, 'bookings.update');

/// What the Accounts & Finance rail keeps of the other departments:
/// the references accounting needs, nothing of their working screens.
// Service Catalogue: the Accounts manager uploads brochures there.
const kAccountsReference = [
  'Dashboard', 'Quotations', 'Booking CRM', 'Service Catalogue',
];

final _sections = <_Section>[
  _Section(Icons.dashboard_outlined, 'Dashboard',
      () => const AdminDashboardHome(), _any,
      group: 'OVERVIEW'),
  _Section(Icons.people_alt_outlined, 'Website Leads',
      () => const AdminLeadsSection(), _perm('crm.view'),
      group: 'OVERVIEW'),
  _Section(Icons.insights_outlined, 'CRM Insights',
      () => const AdminCrmInsights(), _perm('crm.insights'),
      group: 'SALES'),
  // The operational board: what is confirmed, and what is about to go
  // wrong. Gated on `bookings.view`, which already exists in the
  // catalog and already sits in eight department defaults.
  _Section(Icons.event_available_outlined, 'Booking CRM',
      () => const AdminBookingCrmSection(), _perm('bookings.view'),
      group: 'OPERATIONS'),
  // The two operations boards (owner approval 2026-12-08): the day's
  // transfers and hotel stays, read from the same bookings as the
  // Booking CRM and gated the same way.
  _Section(Icons.directions_bus_outlined, 'Transport dispatch',
      () => const TransportDispatchSection(), _perm('bookings.view'),
      group: 'OPERATIONS'),
  _Section(Icons.bed_outlined, 'Hotel check-ins',
      () => const HotelCheckinsSection(), _perm('bookings.view'),
      group: 'OPERATIONS'),
  // The Console no longer edits the public website: its packages,
  // service rates, visa rates, marketing pages and page content left
  // the menu (owner request 2026-12-16). Their data is untouched and
  // the website keeps reading it; leads and Google Sheets stay.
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
      group: 'CONTENT & SYSTEM'),
  _Section(Icons.receipt_long_outlined, 'Invoices & Receipts',
      () => const AdminInvoicesSection(), _perm('invoices.view'),
      group: 'SALES'),
  _Section(Icons.airplane_ticket_outlined, 'Group Tickets',
      () => const AdminGroupTicketsSection(), _perm('groupTickets.view'),
      group: 'SALES'),
  // Service sheets (visa, ticket, hotel, transport): a desk imports and
  // allocates here; Accounts posts from the Posting Center.
  _Section(Icons.upload_file_outlined, 'Import & Posting',
      () => const ServicePostingScreen(), _importDesk,
      group: 'OPERATIONS'),
  if (!kProcurementDeskArchived)
    _Section(Icons.hotel_outlined, 'Procurement Desk',
        () => const AdminHotelDesk(), _perm('procurement.view'),
        group: 'OPERATIONS'),
  // ── Finance: full SaaS finance module, one button per section ──
  _Section(Icons.speed_outlined, 'Finance Dashboard',
      () => const FinanceDashboardScreen(), _accountsDept,
      group: 'FINANCE'),
  _Section(Icons.account_tree_outlined, 'Chart of Accounts',
      () => const ChartOfAccountsScreen(), _accountsDept,
      group: 'FINANCE'),
  _Section(Icons.menu_book_outlined, 'General Ledger',
      () => const GeneralLedgerScreen(), _accountsDept,
      group: 'FINANCE'),
  _Section(Icons.fact_check_outlined, 'Bank Reconciliation',
      () => const BankReconcileScreen(), _accountsDept,
      group: 'FINANCE'),
  _Section(Icons.person_outline, 'Customers',
      () => const FinPartiesScreen(type: 'customer'), _partyBook,
      group: 'FINANCE'),
  // B2B agent accounts are back (owner, 2026-12-14): Accounts and
  // Admin open and maintain them here.
  _Section(Icons.handshake_outlined, 'Travel Agents',
      () => const FinPartiesScreen(type: 'agent'), _partyBook,
      group: 'FINANCE'),
  _Section(Icons.storefront_outlined, 'Vendors',
      () => const FinPartiesScreen(type: 'vendor'), _partyBook,
      group: 'FINANCE'),
  // One Statements screen for customers and agents (owner,
  // 2026-12-19): the separate Agent Statements entry was a duplicate.
  _Section(Icons.description_outlined, 'Statements',
      () => const PartyStatementsScreen(), _accountsDept,
      group: 'FINANCE'),
  _Section(Icons.point_of_sale_outlined, 'Posting Center',
      () => const PostingCenterScreen(), _accountsDept,
      group: 'FINANCE'),
  // One Vouchers entry, not four: the register carries its own type
  // filter (All / Journal / Receipt / Payment / …), so the three pinned
  // duplicates bought nothing except a 20-item ACCOUNTING group. The
  // VouchersScreen(only:) constructor stays for anything that wants a
  // pinned register — only the duplicate sidebar buttons are gone.
  _Section(Icons.receipt_outlined, 'Vouchers',
      () => const VouchersScreen(), _accountsDept,
      group: 'FINANCE'),
  _Section(Icons.account_balance_outlined, 'Bank & Cash',
      () => const BankCashScreen(), _accountsDept,
      group: 'FINANCE'),
  // File Costing is no longer on the menu (owner decision, Dec 2026):
  // actual costs are entered per service under an invoice's "Costs and
  // vendors", and a second place that also posts sales to the ledger
  // invited double posting. The screen and its records are untouched.
  _Section(Icons.price_change_outlined, 'Service Costing',
      // Costing and reports are their own ticks: a person the CEO gave
      // the Accounts desk does not get them with it.
      () => const ServiceCostingScreen(),
      (m) => _accountsDept(m) && staffCan(m, 'accounts.costing'),
      group: 'FINANCE'),
  _Section(Icons.assessment_outlined, 'Reports & Statements',
      () => const FinanceReportsScreen(),
      (m) => _accountsDept(m) && staffCan(m, 'accounts.reports'),
      group: 'FINANCE'),
  _Section(Icons.percent_outlined, 'Tax & Charges',
      () => const TaxChargesScreen(), _accountsDept,
      group: 'FINANCE'),
  _Section(Icons.branding_watermark_outlined, 'Document Branding',
      () => const DocBrandingScreen(), _accountsDept,
      group: 'FINANCE'),
  // Off the menu (2026-12-14): accounts are created in User Management,
  // and a second "users" screen read as a duplicate. The finance roles
  // already saved in `financeUsers` still apply; kFinanceUsersMenu puts
  // the screen back.
  if (kFinanceUsersMenu)
    _Section(Icons.manage_accounts_outlined, 'Finance Users',
        () => const FinanceUsersScreen(), _accountsDept,
        group: 'FINANCE'),
  _Section(Icons.badge_outlined, 'User Management',
      () => const AdminStaffSection(), _userAdmins, group: 'CONTENT & SYSTEM'),
  _Section(Icons.chat_outlined, 'WhatsApp Templates',
      () => const AdminWhatsAppTemplates(), _superOnly,
      group: 'CONTENT & SYSTEM'),
  if (!kProcurementDeskArchived)
    _Section(Icons.sms_outlined, 'Vendor WA Templates',
      () => const AdminVendorWaTemplates(), _perm('procurement.manage'),
      group: 'CONTENT & SYSTEM'),
  _Section(Icons.forum_outlined, 'Twilio / WhatsApp Setup',
      () => const AdminTwilioSetup(), _superOnly,
      group: 'CONTENT & SYSTEM'),
  _Section(Icons.mark_email_read_outlined, 'Email & AI Setup',
      () => const AdminEmailAiSetup(), _superOnly,
      group: 'CONTENT & SYSTEM'),
  // Was receipt_long_outlined — the same glyph as Invoices &
  // Receipts, so two destinations in different groups were
  // indistinguishable by icon (2026-12-07 audit).
  _Section(Icons.list_alt_outlined, 'System Logs',
      () => const AdminSystemLogs(), _superOnly,
      group: 'CONTENT & SYSTEM'),
  _Section(Icons.settings_outlined, 'Settings',
      () => const AdminSettingsSection(), _superOnly, group: 'CONTENT & SYSTEM'),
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

  Future<void> _go(int i) async {
    if (i == _index || !await mayLeaveScreen(context) || !mounted) return;
    setState(() {
      _back.add(_index);
      // A new destination ends the forward trail, exactly as a browser
      // does — otherwise Forward walks into a branch nobody took.
      _forward.clear();
      _index = i;
    });
  }

  Future<void> _goBack() async {
    if (_back.isEmpty || !await mayLeaveScreen(context) || !mounted) return;
    setState(() {
      _forward.add(_index);
      _index = _back.removeLast();
    });
  }

  Future<void> _goForward() async {
    if (_forward.isEmpty || !await mayLeaveScreen(context) || !mounted) {
      return;
    }
    setState(() {
      _back.add(_index);
      _index = _forward.removeLast();
    });
  }

  /// The sidebar's "+ New quotation" (redesign B1): the SAME entry
  /// the Quotations screen's button uses — the popup-guided flow,
  /// then the builder. Nothing here numbers or saves; the builder
  /// owns that, exactly as when opened from the list.
  ///
  /// Landing: after the builder route pops, go to Quotations. A
  /// section switch rebuilds the list, so a just-saved quotation is
  /// there from the real refetch. (Starting from the Quotations
  /// screen itself, the list behind keeps its rows until its own
  /// refresh — its optimistic insert is list-internal.)
  Future<void> _openNewQuotation(
    BuildContext context,
    StaffMember me,
    List<_Section> visible, {
    required bool drawer,
  }) async {
    // Captured before the await: `context` here is the caller's,
    // and using it after the async gap is what the analyzer flagged
    // (use_build_context_synchronously) — the State's `mounted`
    // check does not guard somebody else's context.
    final navigator = Navigator.of(context);
    if (drawer) navigator.maybePop(); // close drawer
    final choice = await showNewQuotationFlow(context, viewer: me);
    if (choice == null || !mounted) return;
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => AdminQuotationBuilder(
          viewer: me,
          type: choice.type,
          header: choice.header,
        ),
      ),
    );
    if (!mounted) return;
    final qi = visible.indexWhere((s) => s.label == 'Quotations');
    if (qi >= 0) _go(qi);
  }

  int _index = 0;
  final _alerts = DesktopAlerts();

  /// The department the trail above belongs to. Indices are positions
  /// in one department's rail, so a switch starts a fresh trail.
  Workspace? _trailWorkspace;

  /// The names of the menu's screens as last built. When a login's
  /// rights change, the places move; the open screen is found again by
  /// its name.
  List<String> _labels = const [];
  bool _navCollapsed = false;
  bool _remindersSent = false;

  /// The console Scaffold's key. The top bar's menu button opens the
  /// drawer through this key, NOT Scaffold.of(context): the callback
  /// is created in _console with the ValueListenableBuilder's context,
  /// which sits ABOVE this Scaffold — Scaffold.of from there throws
  /// "does not contain a Scaffold" (live crash, 2026-11-26).
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    // Before the first paint, not lazily on the first `cc` read: a
    // console that renders light for one frame and then flips to dark
    // reads as a rendering fault, not as a remembered preference.
    loadConsoleBrightness();
    // The department chosen at the entrance is already set when the
    // console opens straight after a sign-in; on a reload it comes
    // back from the browser, like the brightness.
    if (portalWorkspace.value == null) loadPortalWorkspace();
    // Once the console has drawn, fetch what a PDF needs so the first
    // Print or Download of the session does not wait for it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) warmQuotationPdf();
    });
    // A save or print that took five seconds or more is written to
    // the activity log, so the CEO sees slow spots on any desk.
    onSlowAction = (e) {
      if (!mounted) return;
      ref.read(adminRepoProvider).logSlow(
          '${e.what} took ${speedLabel(e.ms)}${e.ok ? '' : ' and failed'}');
    };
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
    fileReadyTheme = null;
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
  Widget build(BuildContext context) {
    // Fire follow-up-due reminders once per console session, as soon
    // as the lead pipeline has loaded. This listen lives in build —
    // NOT in _console, which runs inside the ValueListenableBuilder's
    // builder below: ref.listen from there is outside this element's
    // build phase and asserts in debug ("ref.listen can only be used
    // within the build method of a ConsumerWidget"), and in release
    // it re-registers a listener on every brightness rebuild.
    ref.listen(leadsProvider, (_, next) {
      final leads = next.value;
      if (leads != null && !_remindersSent) {
        _remindersSent = true;
        ref.read(adminRepoProvider).sendFollowUpReminders(leads);
      }
    });
    // Brightness and department both repaint the console and nothing
    // else.
    return ListenableBuilder(
      listenable: Listenable.merge([consoleBrightness, portalWorkspace]),
      builder: (context, _) {
        final look = consoleLook(context);
        // The "Your file is ready" sheet opens on the app's root
        // navigator, outside this Theme: it takes the console's look
        // from here.
        fileReadyTheme = look;
        return Theme(
          data: look,
          child: _console(context),
        );
      },
    );
  }

  Widget _console(BuildContext context) {
    // NEVER DECIDE ON A KEPT RECORD. When the signed-in account
    // changes, Riverpod re-runs staffSelfProvider, and until the new
    // person's record arrives (or for good, if the server refuses it)
    // `.value` still holds the PREVIOUS person's record. Read that way,
    // an owner signs out on the office computer, the next person
    // presses the CEO door, and it opens on the owner's record with the
    // owner's name on it. unwrapPrevious() drops the kept record, so
    // this says "Checking your access…" until the record is theirs.
    final self = ref.watch(staffSelfProvider).unwrapPrevious();
    final me = self.value;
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
      return StaffAccessProblem(
        error: self.error!,
        email: ref.read(authStateProvider).value?.email ?? 'This login',
        onRetry: () => ref.invalidate(staffSelfProvider),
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
                      'This login is not an active staff member: it '
                      'has not been added, or it is switched off. Ask '
                      'the CEO to add or switch on '
                      // currentUser can be null mid-sign-out; the
                      // interpolation used to print the word "null"
                      // as the address to add.
                      '${FirebaseAuth.instance.currentUser?.email ?? 'your account'} '
                      'in User Management.',
                      textAlign: TextAlign.center,
                      style: AppType.bodySmall(),
                    ),
                    const SizedBox(height: AppSpace.lg),
                    OutlinedButton(
                      onPressed: signOutOfConsole,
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

    // ── Department (owner brief 2026-12-08) ─────────────────────────
    // A login with one department opens it, whatever was asked for at
    // the entrance is checked against the staff record, and a login
    // with both (the owner accounts) chooses. None of this is the
    // access control: every section below keeps its own gate and the
    // server keeps its rules. See portal/department_portal.dart.
    final allowedWorkspaces = workspacesFor(me);
    final asked = portalWorkspace.value;
    if (asked != null && !canEnterWorkspace(me, asked)) {
      return WrongDepartment(
        me: me,
        asked: asked,
        onSignOut: signOutOfConsole,
      );
    }
    final workspace =
        asked ?? (allowedWorkspaces.length == 1 ? allowedWorkspaces.first : null);
    if (workspace == null) {
      return DepartmentChooser(
        me: me,
        onSignOut: signOutOfConsole,
      );
    }
    if (_trailWorkspace != workspace) {
      // A different department is a different rail: start at its first
      // screen with an empty trail. Plain assignment — this runs during
      // build, before anything reads the index.
      _trailWorkspace = workspace;
      _labels = const [];
      _index = 0;
      _back.clear();
      _forward.clear();
    }

    // Quotations for EVERY console user (owner order 2026-10-30): the
    // entry sits right after Dashboard in OVERVIEW. The gate is `_any`;
    // the screens it opens are role-aware (ADMIN sees all, STAFF sees
    // their own — see the quotation module). `_sections` itself is left
    // untouched so the procurement desk and every other entry keep
    // their exact predicates.
    // Section jumps by label (redesign B1.1): the dashboard home's
    // Review buttons and its post-builder Quotations landing ask by
    // exact sidebar label. Resolution runs against `visible` — the
    // same permission-filtered list the sidebar renders — so a label
    // this login cannot see resolves to nothing and no jump happens;
    // `canOpenSection` lets the home hide a Review button instead of
    // offering a dead one. `visible` is assigned just below, before
    // either function can be called (both fire from button taps,
    // after this build completes).
    late final List<_Section> visible;
    void openSection(String label) {
      final i = visible.indexWhere((s) => s.label == label);
      if (i >= 0) _go(i);
    }

    bool canOpenSection(String label) =>
        visible.any((s) => s.label == label);

    final allSections = <_Section>[
      // Dashboard is rebuilt here rather than taken as
      // `_sections.first` because its builder needs this state's
      // jump callbacks; the `_sections` entry stays so `skip(1)`
      // below still means "everything after Dashboard", and its
      // builder is never reached.
      _Section(Icons.dashboard_outlined, 'Dashboard',
          () => AdminDashboardHome(
                onOpenSection: openSection,
                canOpenSection: canOpenSection,
              ), _any,
          group: 'OVERVIEW'),
      // Reports: the hub of every report this login can open, and the
      // visa travellers' report (it opens the visa entry from a row).
      _Section(Icons.assessment_outlined, 'Reports',
          () => ReportsHubScreen(
              onOpenSection: openSection, canOpenSection: canOpenSection),
          _any,
          group: 'REPORTS'),
      _Section(Icons.flight_takeoff_outlined, 'Visa Travel Tracking',
          () => VisaTravelReportScreen(
              canOpenSection: canOpenSection,
              onOpenSection: (l) {
                if (canOpenSection(l)) openSection(l);
              }),
          (m) =>
              _superOnly(m) ||
              m.role == StaffRole.systemAdmin.id ||
              m.department == Department.visas ||
              m.worksAccounts,
          group: 'REPORTS'),
      // Files in the company Google Drive, for every desk; what a
      // login may open is decided by the server.
      _Section(Icons.folder_copy_outlined, 'Documents',
          () => const DocumentLibraryScreen(), _any,
          group: 'CONTENT & SYSTEM'),
      // The rates quotations are priced from: Admin's, never Accounts'.
      _Section(Icons.price_change_outlined, 'Service Rate Management',
          () => const ServiceRateManagementScreen(),
          (m) =>
              _superOnly(m) ||
              staffCan(m, 'rates.manage') ||
              (m.role == StaffRole.systemAdmin.id &&
                  m.department != Department.accounts),
          group: 'CONTENT & SYSTEM'),
      _Section(Icons.request_quote_outlined, 'Quotations',
          () => AdminQuotationModule(
              key: const ValueKey('quotations-module'), viewer: me), _any,
          group: 'OVERVIEW'),
      // Bookings & Vouchers (redesign B6, spec §2/§4.4): a daily
      // driver gets its own door into the same module, landing on
      // the BOOKINGS & VOUCHERS tab. Same `_any` gate as Quotations
      // — the module screens are role-aware internally, so nobody
      // gains or loses access. The distinct keys matter: the body
      // is `visible[index].builder()`, so without them switching
      // between the two entries would reuse the mounted module and
      // the initial tab would never change.
      // Bookings & Vouchers is no longer its own menu entry (owner
      // decision, Dec 2026): it was the Quotations screen opened on
      // its second tab, and read as a second booking system beside
      // Booking CRM. The tab is still there inside Quotations.
      _Section(Icons.storefront_outlined, 'Service Catalogue',
          () => ServiceCatalogueSection(
              key: const ValueKey('service-catalogue'), viewer: me),
          // Accounts reads it too: the vendor and who sourced an offer.
          (m) => staffCan(m, 'rates.view') || _accountsDept(m),
          group: 'SALES'),
      for (final s in _sections.skip(1))
        // Service Costing opens the Posting Center from its Missing
        // costs tab: rebuilt here, in its own place, for the jump.
        if (s.label == 'Service Costing')
          _Section(
              s.icon,
              s.label,
              () => ServiceCostingScreen(onOpenSection: (l) {
                    if (canOpenSection(l)) openSection(l);
                  }),
              s.allowed,
              group: s.group)
        // A desk imports and allocates; Accounts posts.
        else if (s.label == 'Import & Posting')
          _Section(
              s.icon,
              s.label,
              () => ServicePostingScreen(
                  mayPost: showsFinance(me, FinanceOption.postSheets)),
              s.allowed,
              group: s.group)
        else
          s,
    ];
    visible = _sectionsForWorkspace(allSections, workspace, me)
        .where((s) => s.allowed(me))
        .toList(growable: false);
    final labels = [for (final s in visible) s.label];
    if (_labels.isNotEmpty && !listEquals(labels, _labels)) {
      int moved(int i) => i < _labels.length ? labels.indexOf(_labels[i]) : -1;
      final open = _labels[_index.clamp(0, _labels.length - 1)];
      final at = labels.indexOf(open);
      final back = [for (final i in _back) if (moved(i) >= 0) moved(i)];
      final forward = [for (final i in _forward) if (moved(i) >= 0) moved(i)];
      _back
        ..clear()
        ..addAll(back);
      _forward
        ..clear()
        ..addAll(forward);
      _index = at < 0 ? 0 : at;
      if (at < 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) => showRootSnack(
            'Your access was changed: "$open" is no longer open to you.',
            error: true));
      }
    }
    _labels = labels;
    final index = _index.clamp(0, visible.length - 1);
    // 1100 (redesign B1, matching the approved mockup): below this
    // the rail becomes a drawer so the content keeps the full width.
    final wide = MediaQuery.sizeOf(context).width >= 1100;

    // Sidebar badges (redesign B1 + layout restructure S-7): NEW
    // enquiries on Leads & CRM and QUOTED leads on Quotations,
    // counted from the same leadsProvider the dashboard home reads
    // and scoped the same way (super/accounts see all; a department
    // sees its own) so the badges and the home's 'New leads' /
    // 'Awaiting decision' tiles agree. Null while the stream has no
    // value yet — unknown is not zero, and the rail renders no
    // badge for null.
    final leadsValue = ref.watch(leadsProvider).value;
    final scopedLeads = leadsValue == null
        ? null
        : (me.department == Department.superAdmin ||
                me.worksAccounts
            ? leadsValue
            : leadsValue
                .where((l) => l.dept == me.department.id)
                .toList(growable: false));
    final int? newLeadsBadge = scopedLeads
        ?.where((l) => l.status == LeadStatus.fresh)
        .length;
    final int? quotationsBadge = scopedLeads
        ?.where((l) => l.status == LeadStatus.quoted)
        .length;
    // Bookings badge (S-7): ACTIVE confirmed bookings on Booking
    // CRM, from the existing confirmedBookingsProvider, scoped by
    // the same visibleBookings() the Booking CRM screen itself
    // uses. "Active" = the stage can still shout (alertsLive) —
    // cancelled/completed/on-hold bookings are not work waiting.
    // Null while loading or on a permission error (`.value` is
    // null in both), so the rail shows nothing rather than a
    // wrong zero. The quotation module's Bookings & Vouchers tab
    // has no provider count (it loads via its adapter), so it
    // carries no badge — inventing one would need a new read.
    final bookingsValue = ref.watch(confirmedBookingsProvider).value;
    final int? bookingsBadge = bookingsValue == null
        ? null
        : visibleBookings(bookingsValue, me)
            .where((b) => b.stage.alertsLive)
            .length;
    final quotationsIndex =
        visible.indexWhere((s) => s.label == 'Quotations');

    // Notifications feed the top bar's bell (same source the old
    // _TopBar read — moved here because AdminTopBar is stateless).
    final notifications = [
      for (final n in ref.watch(notificationsProvider(me)).value ??
          const <AppNotification>[])
        if (n.visibleTo(me)) n
    ];
    final dueCount =
        notifications.where((n) => !n.readFor(me.email)).length;
    if (ref.watch(notificationsProvider(me)).hasValue) {
      _alerts.offer(notifications, me.email);
    }
    // The desktop icon's shortcut, once, when the console first opens.
    final open = takeLaunchShortcut();
    if (open.isNotEmpty) {
      final label =
          shortcutSection(open, [for (final s in visible) s.label]);
      if (label != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (open == 'new-quotation') {
            _openNewQuotation(context, me, visible, drawer: false);
          } else {
            _go(visible.indexWhere((s) => s.label == label));
          }
        });
      }
    }

    // New premium chrome (Agent B). The sidebar renders only the
    // pre-filtered visible list, so it can never leak a gated
    // destination; the dashboard keeps owning the permission logic.
    final navItems = <AdminNavItem>[
      for (final s in visible)
        AdminNavItem(
          icon: s.icon,
          label: s.label,
          builderKey: s.label,
          permissionKey: '',
          group: s.group,
          // Badges from existing provider counts only (S-7): Leads =
          // fresh enquiries, Quotations = quoted leads awaiting a
          // decision, Booking CRM = active confirmed bookings.
          // Amber = needs a human (fresh/quoted); bookings are a
          // quiet work-in-progress count. Bookings & Vouchers has
          // no provider count (adapter-loaded), so no badge there.
          badge: switch (s.label) {
            'Website Leads' => newLeadsBadge,
            'Quotations' => quotationsBadge,
            'Booking CRM' => bookingsBadge,
            _ => null,
          },
          badgeAmber:
              s.label == 'Website Leads' || s.label == 'Quotations',
          tag: navTagFor(s.label, DateTime.now().toUtc()),
        ),
    ];
    // Alt+letter jumps, offered only for screens this login has.
    final shortcuts = <ConsoleShortcut>[
      for (final (key, letter, label) in const [
        (LogicalKeyboardKey.keyD, 'D', 'Dashboard'),
        (LogicalKeyboardKey.keyQ, 'Q', 'Quotations'),
        (LogicalKeyboardKey.keyB, 'B', 'Booking CRM'),
        (LogicalKeyboardKey.keyI, 'I', 'Invoices & Receipts'),
        (LogicalKeyboardKey.keyR, 'R', 'Reports'),
        (LogicalKeyboardKey.keyF, 'F', 'Documents'),
      ])
        if (canOpenSection(label))
          ConsoleShortcut(SingleActivator(key, alt: true), 'Alt + $letter',
              'Open $label', () => openSection(label)),
      if (quotationsIndex >= 0)
        ConsoleShortcut(
            const SingleActivator(LogicalKeyboardKey.keyN, alt: true),
            'Alt + N',
            'New quotation',
            () => _openNewQuotation(context, me, visible, drawer: false)),
    ];
    // On a phone the drawer closes FIRST, and only then does _go ask
    // "Leave without saving?". The other way round, the close meant for
    // the drawer took the question away in the same moment it opened,
    // and the menu was dead once something was typed on the page behind
    // it (release 23 review, major 1; it was the journal, then a page).
    Future<void> closeDrawer() async {
      await Navigator.of(context).maybePop();
    }
    AdminSidebar buildSideNav({required bool drawer}) => AdminSidebar(
          items: navItems,
          selected: index,
          onSelect: (i) async {
            if (drawer) await closeDrawer();
            if (mounted) await _go(i);
          },
          onNewQuotation: () =>
              _openNewQuotation(context, me, visible, drawer: drawer),
          collapsed: _navCollapsed,
          onToggleCollapse: () =>
              setState(() => _navCollapsed = !_navCollapsed),
          isDrawer: drawer,
          me: me, // identity card at the foot of the rail (display only)
          workspaceLabel: workspace == Workspace.ceo
              ? 'CEO · Super Admin'
              : workspace.label,
          // Offered only to a login that has somewhere else to go. It
          // asks about typed work like every other way off a screen.
          onSwitchWorkspace: allowedWorkspaces.length > 1
              ? () async {
                  if (drawer) await closeDrawer();
                  if (!context.mounted) return;
                  if (await mayLeaveScreen(context)) setPortalWorkspace(null);
                }
              : null,
          // Raising a quotation is Sales & Operations work; the CEO
          // view holds that work too.
          showNewQuotation: workspace != Workspace.finance &&
              workspace != Workspace.operations &&
              workspace != Workspace.website,
        );

    // The top bar's search pill (redesign B1): lands on Quotations,
    // where search lives, with the cursor in its search box, also when
    // that list is open already. The command palette itself is B2.
    Future<void> openSearch() async {
      if (quotationsIndex < 0) return;
      await _go(quotationsIndex);
      if (mounted && _index == quotationsIndex) askQuotationSearch();
    }

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: cc.paper,
      drawer: wide
          ? null
          // 248 = the rail's own width; 264 left a 16px strip of
          // drawer background beside it.
          : Drawer(width: 248, child: buildSideNav(drawer: true)),
      // Ctrl/Cmd+K (redesign B1): the search pill's shortcut. The
      // builder route has its own shortcuts and focus, so this never
      // fires inside it.
      body: CallbackShortcuts(
        // Search lands on Quotations, so it is offered only on a rail
        // that has Quotations: a pill that goes nowhere is a dead
        // control (the owner's Accounts & Finance view has none).
        bindings: {
          if (quotationsIndex >= 0) ...{
            const SingleActivator(LogicalKeyboardKey.keyK, control: true):
                openSearch,
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
                openSearch,
          },
          for (final s in shortcuts) s.keys: s.run,
          const SingleActivator(LogicalKeyboardKey.slash, control: true): () =>
              showConsoleHelp(context, shortcuts),
        },
        child: Focus(
          autofocus: true,
          child: Row(
            children: [
              if (wide) buildSideNav(drawer: false),
              Expanded(
                child: Column(
                  children: [
                    // Loud, persistent warning when THIS TAB's writes
                    // are silently dying (wedged Firestore persistence).
                    const FirestoreHealthBanner(),
                    AdminTopBar(
                      title: visible[index].label,
                      group: visible[index].group,
                      me: me,
                      showMenuButton: !wide,
                      onMenuPressed: () =>
                          _scaffoldKey.currentState?.openDrawer(),
                      onBack: _back.isEmpty ? null : _goBack,
                      onForward: _forward.isEmpty ? null : _goForward,
                      // The breadcrumb's group jumps to the first
                      // section in it — a crumb you cannot click is a
                      // label wearing a navigation costume.
                      onGroup: () {
                        final i = visible.indexWhere(
                            (s) => s.group == visible[index].group);
                        if (i >= 0) _go(i);
                      },
                      onSearch: quotationsIndex >= 0 ? openSearch : null,
                      dueCount: dueCount,
                      onOpenNotifications: () =>
                          _openNotifications(context, me, notifications),
                      isDark: cc.dark,
                      onToggleBrightness: () =>
                          setConsoleBrightness(!cc.dark),
                      onViewWebsite: () async {
                        if (await mayLeaveScreen(context) && context.mounted) {
                          context.go('/');
                        }
                      },
                      showWebsite: !pwaStandalone(),
                      onSignOut: () async {
                        if (await mayLeaveScreen(context)) signOutOfConsole();
                      },
                      onHelp: () => showConsoleHelp(context, shortcuts),
                    ),
                    const Divider(height: 1),
                    Expanded(
                        child: KeyedSubtree(
                            key: ValueKey(visible[index].label),
                            child: visible[index].builder())),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Notification center launcher (moved out of the old _TopBar so the
/// new stateless AdminTopBar can raise it via callback).
void _openNotifications(BuildContext context, StaffMember me,
    List<AppNotification> items) {
  showDialog<void>(
    context: context,
    builder: (_) => _NotificationCentre(from: context, me: me, items: items),
  );
}

class _NotificationCentre extends StatefulWidget {
  const _NotificationCentre(
      {required this.from, required this.me, required this.items});

  /// The console behind this window. What a row opens stands on it: this
  /// window is closed by then, and a slow read outlives it.
  final BuildContext from;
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

    // Mark all read sits in the footer beside Close: in the title row
    // it left the word "Notifications" two letters wide on a phone.
    final markAllRead = TextButton(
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
    );
    return AlertDialog(
      title: Row(children: [
        const Expanded(child: Text('Notifications')),
        const DesktopAlertsToggle(),
        IconButton(
          tooltip: 'What I get notified about',
          icon: const Icon(Icons.tune, size: 18),
          onPressed: () {
            Navigator.pop(context);
            showMyNotifications(context);
          },
        ),
      ]),
      content: SizedBox(
        width: dialogWidth(context, 520),
        // Capped to the viewport like the notify-matrix dialog: a
        // fixed 520 + title + actions overflowed short windows
        // (a 640px-tall laptop) instead of scrolling the list.
        height: (MediaQuery.sizeOf(context).height * .7)
            .clamp(280.0, 520.0),
        child: Column(children: [
          // 44, not 36: the filter chips are tap targets and 36px
          // sat under the console's 44px floor (2026-12-07 audit).
          SizedBox(
            height: 44,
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
        markAllRead,
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }

  static String _groupOf(AppNotification n) =>
      notifyEventById(n.event)?.group ?? 'General';

  Widget _tile(BuildContext context, AppNotification n, StaffMember me) {
    final unread = !n.readFor(me.email) && !_justRead.contains(n.id);
    final def = notifyEventById(n.event);
    final priority = n.priority.isNotEmpty
        ? n.priority
        : (def?.priority ?? 'normal');
    final loud = priority == 'urgent' || priority == 'high';
    final opens = _opensBooking(n);
    final door = _door(n, me);
    return ListTile(
      dense: true,
      onTap: () {
        markNotificationRead(n.id, me.email);
        setState(() => _justRead.add(n.id));
        if (door != null) {
          Navigator.pop(context);
          door(widget.from);
        } else if (opens.isNotEmpty) {
          Navigator.pop(context);
          showBookingDetail(context, opens);
        } else if (n.refPath == 'reports/uncosted') {
          // The daily reminder for Accounts opens the list it counts.
          Navigator.pop(context);
          showUncostedReport(context);
        } else if (n.refPath == 'vendor-bills/unallocated') {
          Navigator.pop(context);
          showVendorBillTrail(context, onlyOpen: true);
        } else if (n.refPath == 'fx/daily-roe') {
          // The morning reminder opens where the rate is entered.
          Navigator.pop(context);
          showDailyRoe(context);
        } else if (n.refPath == 'quotations/work') {
          // The Operations manager's daily count opens the work list.
          Navigator.pop(context);
          showQuotationWork(context);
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
      // A Wrap with room for three lines, not a one-line Row: the title
      // is the sentence that says what happened, and beside its pill a
      // phone cut it after three words.
      title: Wrap(
          spacing: 6,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
        Text(n.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodySmall().copyWith(
                color: cc.textPrimary,
                fontWeight: unread ? FontWeight.w700 : FontWeight.w500)),
        // Only the loud ones are labelled. A badge on every row is a
        // badge nobody reads.
        if (loud && unread)
          StatusPill(priority.toUpperCase(),
              notifyPriorityColour(priority)),
      ]),
      subtitle: Text(
          [
            if (n.body.isNotEmpty) n.body,
            if (n.dept.isNotEmpty) Department.byId(n.dept).label,
            if (n.at != null) momentOf(n.at),
            if (door != null ||
                opens.isNotEmpty ||
                n.refPath == 'reports/uncosted' ||
                n.refPath == 'fx/daily-roe' ||
                n.refPath == 'vendor-bills/unallocated' ||
                n.refPath == 'quotations/work')
              'tap to open',
          ].join(' · '),
          // No line cap: for most notifications this is the only
          // place the sentence can be read, and a phone cut it.
          // 11.5, not 10.5: the smallest readable caption step the
          // rest of this dialog already uses for secondary text.
          style: AppType.bodySmall(color: cc.textTertiary)
              .copyWith(fontSize: 11.5)),
      trailing: unread
          ? Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                  color: cc.gold500, shape: BoxShape.circle))
          : null,
    );
  }

  /// Read here a moment ago: the row turns quiet at once, not when the
  /// answer comes back.
  final _justRead = <String>{};

  /// What the row of a payment, an invoice, a lead or an approval opens.
  Future<void> Function(BuildContext)? _door(
      AppNotification n, StaffMember me) {
    // The CEO and the manager answer there; the person who asked reads
    // the answer and applies the change there.
    if (n.refPath.startsWith('approvals/')) return showApprovals;
    final id = n.refPath.split('/').last;
    if (n.refPath.startsWith('invoices/')) {
      if (n.event == 'payment.submitted' && me.worksAccounts) {
        return showPaymentQueue;
      }
      return (context) async {
        final Map<String, dynamic>? m;
        try {
          m = (await FirebaseFirestore.instance.doc('invoices/$id').get())
              .data();
        } catch (e) {
          showRootSnack(
              '$e'.contains('permission-denied')
                  ? 'Your login may not open this invoice. Ask Accounts.'
                  : 'The invoice could not be read. Check your connection '
                      'and try again.',
              error: true);
          return;
        }
        if (m == null) {
          showRootSnack('That invoice is no longer there.', error: true);
          return;
        }
        if (context.mounted) {
          await showTransaction(context, InvoiceDoc.fromMap(id, m));
        }
      };
    }
    if (n.refPath.startsWith('inquiries/') ||
        n.refPath.startsWith('bookings/')) {
      return (context) async {
        final leads = ProviderScope.containerOf(context, listen: false)
                .read(leadsProvider)
                .value ??
            const <Lead>[];
        final lead = leads.where((l) => l.id == id).firstOrNull;
        if (lead == null) {
          showRootSnack('That lead is not in your list.', error: true);
          return;
        }
        await showDialog<void>(
            context: context, builder: (_) => LeadDetailDialog(lead: lead));
      };
    }
    return null;
  }

  /// The booking number this notification is about, or ''. A booking has
  /// its own detail view, which opens from anywhere.
  static String _opensBooking(AppNotification n) {
    const prefix = 'confirmedBookings/';
    if (n.refPath.startsWith(prefix)) {
      return n.refPath.substring(prefix.length);
    }
    return '';
  }
}
