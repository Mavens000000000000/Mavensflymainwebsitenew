/// The single source of truth for the MavensFly console's navigation
/// structure — which destinations exist, in what order, under which
/// group, and behind which permission gate.
///
/// ── WHY THIS FILE EXISTS ──────────────────────────────────────────────
///
/// `admin_dashboard.dart` owns the permission *logic* (the `_perm`,
/// `_superOnly`, `_accountsDept`, … predicates) and keeps owning it:
/// permission semantics are security-critical and must live in exactly
/// one place. This file owns the navigation *shape*: the ordered list
/// of destinations the sidebar renders. The dashboard resolves each
/// item's `permissionKey` to its existing predicate and hands the
/// sidebar only the already-visible list — so the sidebar can never
/// show something the user may not open, and the permission mapping
/// cannot drift between two copies.
///
/// ── CONTRACT WITH THE DASHBOARD ───────────────────────────────────────
///
/// `permissionKey` values are the exact keys the dashboard already
/// understands:
///   'any'                → `_any` (every signed-in staff member)
///   'superOnly'          → `_superOnly`
///   'userAdmins'         → `_userAdmins`
///   'accountsDept'       → `_accountsDept`
///   'serviceDepts'       → `_serviceDepts`
///   'visaDept'           → `_visaDept`
///   `'module.action'`  → `_perm('module.action')`
///
/// `builderKey` is the key the coordinator maps to the section's
/// content builder. The 38 keys below match the 38 sections in
/// `admin_dashboard.dart::_sections` one-for-one; `'quotations'` is
/// the owner-ordered addition (every user gets a quotation button —
/// permissionKey 'any') and is wired by the coordinator to the
/// quotation-module screen (the native quotation system).
/// `'bookingsVouchers'` (redesign B6) is a second door into that
/// same module, landing on its BOOKINGS & VOUCHERS tab — same
/// 'any' gate, so no login gains or loses a destination.
library;

import 'package:flutter/material.dart';

/// One destination in the console navigation.
/// The Procurement Desk is archived (2026-12-14): off every menu, rail,
/// dashboard card and quick action, replaced by Website Leads. Its
/// screens, data (`hotelRequests`, `hotelVendors`, `requestFanout`),
/// rules and server pipeline are all still in place; setting this to
/// false puts the desk back exactly as it was. See
/// docs/ARCHIVED_MODULES.md.
const kProcurementDeskArchived = true;

/// The Finance Users screen: off the menu, users are managed in User
/// Management. Saved finance roles still apply.
const kFinanceUsersMenu = false;

@immutable
class AdminNavItem {
  const AdminNavItem({
    required this.icon,
    required this.label,
    required this.builderKey,
    required this.permissionKey,
    required this.group,
    this.badge,
    this.badgeAmber = false,
    this.tag,
  });

  final IconData icon;
  final String label;

  /// Coordinator-mapped content key (e.g. 'dashboard', 'leads', …).
  final String builderKey;

  /// Permission gate, resolved by the dashboard (see contract above).
  final String permissionKey;

  /// One of 'OVERVIEW', 'SALES', 'OPERATIONS', 'FINANCE',
  /// 'CONTENT & SYSTEM' (redesign Batch B1 grouping).
  final String group;

  /// Optional count badge (e.g. new enquiries on Leads & CRM).
  /// Null or 0 renders nothing — a badge that shows 0 is noise, and a
  /// badge shown before its count has loaded would be a lie.
  final int? badge;

  /// True → the badge is an attention badge (amber); false → the
  /// quiet count badge. Only meaningful when [badge] is set.
  final bool badgeAmber;

  /// Optional word in a small pill after the label ('New'), full menu
  /// only. Null, the default, draws nothing. See [navTagFor].
  final String? tag;
}

/// Shown through 22 Dec 2026 in Pakistan; gone from 00:00 PKT on 23 Dec.
final kOpsNewTagUntil = DateTime.utc(2026, 12, 22, 19);

/// The menu tag of a destination at [nowUtc]: 'New' on the two
/// operations boards (owner approval 2026-12-08) until
/// [kOpsNewTagUntil], otherwise none. It reads the device clock, so a
/// wrong clock shows or hides it wrongly, which is harmless.
String? navTagFor(String label, DateTime nowUtc) =>
    (label == 'Transport dispatch' || label == 'Hotel check-ins') &&
            nowUtc.isBefore(kOpsNewTagUntil)
        ? 'New'
        : null;

/// Sidebar group order (redesign Batch B1). Matches the dashboard's
/// grouping exactly.
const kAdminNavGroups = <String>[
  'OVERVIEW',
  'SALES',
  // Sales door only: the booking's progress and its billing.
  'BOOKINGS & BILLING',
  'OPERATIONS',
  // Operations door only (see kOperationsRail in admin_dashboard.dart):
  // one department, a heading per desk.
  'BOOKINGS',
  'VISA DESK',
  'HOTEL DESK',
  'TRANSPORT DESK',
  'TICKETING DESK',
  'RATES (READ ONLY)',
  'SUPPLIERS',
  'RATES & SERVICES',
  'FINANCE',
  // Accounts & Finance department view only: the sales records an
  // Accounts login may read, filed under one heading (see
  // _sectionsForWorkspace in admin_dashboard.dart).
  'SALES RECORDS',
  // Website & Digital Content door only (kWebsiteRail).
  'WEBSITE',
  'RATES FOR SALES',
  'PACKAGES & SERVICES',
  'BROCHURES & MEDIA',
  'REPORTS',
  'CONTENT & SYSTEM',
];

/// All 40 console destinations (the 38 dashboard sections plus the
/// owner-ordered 'Quotations' entry and its B6 sibling 'Bookings &
/// Vouchers', both wired by the coordinator), listed in sidebar
/// group order; within a group, dashboard order.
///
/// Icons and labels are copied verbatim from
/// `admin_dashboard.dart::_sections` — the sidebar must not rename,
/// reorder, or drop anything on its own. (Batch B1 regrouped the
/// destinations into five sections; no destination was added,
/// dropped, renamed, or re-gated.)
const kAdminNavItems = <AdminNavItem>[
  // ── OVERVIEW ───────────────────────────────────────────────────────
  AdminNavItem(
      icon: Icons.dashboard_outlined,
      label: 'Dashboard',
      builderKey: 'dashboard',
      permissionKey: 'any',
      group: 'OVERVIEW'),
  // Owner directive 2026-10-30: every console user gets a quotation
  // button. The native quotation system (see quotation agent);
  // wired by the coordinator.
  AdminNavItem(
      icon: Icons.request_quote_outlined,
      label: 'Quotations',
      builderKey: 'quotations',
      permissionKey: 'any',
      group: 'OVERVIEW'),
  // Redesign B6 (spec §2): the bookings register + voucher desk get
  // their own sidebar door, landing on the quotation module's
  // BOOKINGS & VOUCHERS tab. Same module, same 'any' gate.
  AdminNavItem(
      icon: Icons.people_alt_outlined,
      label: 'Website Leads',
      builderKey: 'leads',
      permissionKey: 'crm.view',
      group: 'OVERVIEW'),
  // ── SALES ──────────────────────────────────────────────────────────
  AdminNavItem(
      icon: Icons.insights_outlined,
      label: 'CRM Insights',
      builderKey: 'crmInsights',
      permissionKey: 'crm.insights',
      group: 'SALES'),
  AdminNavItem(
      icon: Icons.storefront_outlined,
      label: 'Service Catalogue',
      builderKey: 'serviceCatalogue',
      permissionKey: 'rates.view',
      group: 'SALES'),
  AdminNavItem(
      icon: Icons.receipt_long_outlined,
      label: 'Invoices & Receipts',
      builderKey: 'invoices',
      permissionKey: 'invoices.view',
      group: 'SALES'),
  AdminNavItem(
      icon: Icons.airplane_ticket_outlined,
      label: 'Group Tickets',
      builderKey: 'groupTickets',
      permissionKey: 'groupTickets.view',
      group: 'SALES'),
  // ── OPERATIONS ─────────────────────────────────────────────────────
  AdminNavItem(
      icon: Icons.event_available_outlined,
      label: 'Booking CRM',
      builderKey: 'bookingCrm',
      permissionKey: 'bookings.view',
      group: 'OPERATIONS'),
  // The two operations boards (owner approval 2026-12-08), gated like
  // the Booking CRM they read from.
  AdminNavItem(
      icon: Icons.directions_bus_outlined,
      label: 'Transport dispatch',
      builderKey: 'transportDispatch',
      permissionKey: 'bookings.view',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.bed_outlined,
      label: 'Hotel check-ins',
      builderKey: 'hotelCheckins',
      permissionKey: 'bookings.view',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.card_travel,
      label: 'Packages & Services',
      builderKey: 'packages',
      permissionKey: 'packages.view',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.miscellaneous_services_outlined,
      label: 'Services & Rates',
      builderKey: 'services',
      permissionKey: 'serviceDepts',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.approval_outlined,
      label: 'Visas',
      builderKey: 'visas',
      permissionKey: 'visaDept',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.upload_file_outlined,
      label: 'Import & Posting',
      builderKey: 'importPosting',
      permissionKey: 'bookings.update',
      group: 'OPERATIONS'),
  if (!kProcurementDeskArchived)
    AdminNavItem(
        icon: Icons.hotel_outlined,
        label: 'Procurement Desk',
        builderKey: 'procurementDesk',
        permissionKey: 'procurement.view',
        group: 'OPERATIONS'),
  // ── FINANCE ────────────────────────────────────────────────────────
  AdminNavItem(
      icon: Icons.speed_outlined,
      label: 'Finance Dashboard',
      builderKey: 'financeDashboard',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.account_tree_outlined,
      label: 'Chart of Accounts',
      builderKey: 'chartOfAccounts',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.menu_book_outlined,
      label: 'General Ledger',
      builderKey: 'generalLedger',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.edit_note_outlined,
      label: 'Journal Entry',
      builderKey: 'journalEntry',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.fact_check_outlined,
      label: 'Bank Reconciliation',
      builderKey: 'bankReconcile',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.person_outline,
      label: 'Customers',
      builderKey: 'finCustomers',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.handshake_outlined,
      label: 'Travel Agents',
      builderKey: 'finAgents',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.storefront_outlined,
      label: 'Vendors',
      builderKey: 'finVendors',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.description_outlined,
      label: 'Statements',
      builderKey: 'statements',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.point_of_sale_outlined,
      label: 'Posting Center',
      builderKey: 'postingCenter',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.receipt_outlined,
      label: 'Vouchers',
      builderKey: 'vouchers',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.account_balance_outlined,
      label: 'Bank & Cash',
      builderKey: 'bankCash',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.price_change_outlined,
      label: 'Service Costing',
      builderKey: 'serviceCosting',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.assessment_outlined,
      label: 'Reports & Statements',
      builderKey: 'financeReports',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.percent_outlined,
      label: 'Tax & Charges',
      builderKey: 'taxCharges',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.branding_watermark_outlined,
      label: 'Document Branding',
      builderKey: 'docBranding',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  if (kFinanceUsersMenu)
    AdminNavItem(
      icon: Icons.manage_accounts_outlined,
      label: 'Finance Users',
      builderKey: 'financeUsers',
      permissionKey: 'accountsDept',
      group: 'FINANCE'),
  // ── CONTENT & SYSTEM ───────────────────────────────────────────────
  AdminNavItem(
      icon: Icons.campaign_outlined,
      label: 'Marketing Pages',
      builderKey: 'marketing',
      permissionKey: 'marketing.view',
      group: 'CONTENT & SYSTEM'),
  AdminNavItem(
      icon: Icons.table_chart_outlined,
      label: 'Google Sheets',
      builderKey: 'sheets',
      permissionKey: 'sheets.view',
      group: 'CONTENT & SYSTEM'),
  AdminNavItem(
      icon: Icons.article_outlined,
      label: 'Website Content',
      builderKey: 'contentCms',
      permissionKey: 'content.edit',
      group: 'CONTENT & SYSTEM'),
  AdminNavItem(
      icon: Icons.badge_outlined,
      label: 'User Management',
      builderKey: 'userManagement',
      permissionKey: 'userAdmins',
      group: 'CONTENT & SYSTEM'),
  AdminNavItem(
      icon: Icons.chat_outlined,
      label: 'WhatsApp Templates',
      builderKey: 'waTemplates',
      permissionKey: 'superOnly',
      group: 'CONTENT & SYSTEM'),
  AdminNavItem(
      icon: Icons.sms_outlined,
      label: 'Vendor WA Templates',
      builderKey: 'vendorWaTemplates',
      permissionKey: 'procurement.manage',
      group: 'CONTENT & SYSTEM'),
  AdminNavItem(
      icon: Icons.forum_outlined,
      label: 'Twilio / WhatsApp Setup',
      builderKey: 'twilioSetup',
      permissionKey: 'superOnly',
      group: 'CONTENT & SYSTEM'),
  AdminNavItem(
      icon: Icons.mark_email_read_outlined,
      label: 'Email & AI Setup',
      builderKey: 'emailAiSetup',
      permissionKey: 'superOnly',
      group: 'CONTENT & SYSTEM'),
  AdminNavItem(
      icon: Icons.receipt_long_outlined,
      label: 'System Logs',
      builderKey: 'systemLogs',
      permissionKey: 'superOnly',
      group: 'CONTENT & SYSTEM'),
  AdminNavItem(
      icon: Icons.settings_outlined,
      label: 'Settings',
      builderKey: 'settings',
      permissionKey: 'superOnly',
      group: 'CONTENT & SYSTEM'),
];
