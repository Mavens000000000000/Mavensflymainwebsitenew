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
/// content builder. The 35 keys below match the 35 sections in
/// `admin_dashboard.dart::_sections` one-for-one; `'quotations'` is
/// the owner-ordered addition (every user gets a quotation button —
/// permissionKey 'any') and is wired by the coordinator to the
/// quotation-module screen built from the Sheets-system study.
library;

import 'package:flutter/material.dart';

/// One destination in the console navigation.
@immutable
class AdminNavItem {
  const AdminNavItem({
    required this.icon,
    required this.label,
    required this.builderKey,
    required this.permissionKey,
    required this.group,
  });

  final IconData icon;
  final String label;

  /// Coordinator-mapped content key (e.g. 'dashboard', 'leads', …).
  final String builderKey;

  /// Permission gate, resolved by the dashboard (see contract above).
  final String permissionKey;

  /// One of 'OPERATIONS', 'ACCOUNTING', 'MANAGE'.
  final String group;
}

/// Sidebar group order. Matches the dashboard's grouping exactly.
const kAdminNavGroups = <String>['OPERATIONS', 'ACCOUNTING', 'MANAGE'];

/// All 35 existing console destinations, in dashboard order, plus the
/// owner-ordered 'Quotations' entry (wired by the coordinator).
///
/// Icons and labels are copied verbatim from
/// `admin_dashboard.dart::_sections` — the sidebar must not rename,
/// reorder, or drop anything on its own.
const kAdminNavItems = <AdminNavItem>[
  // ── OPERATIONS ────────────────────────────────────────────────────
  AdminNavItem(
      icon: Icons.dashboard_outlined,
      label: 'Dashboard',
      builderKey: 'dashboard',
      permissionKey: 'any',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.people_alt_outlined,
      label: 'Leads & CRM',
      builderKey: 'leads',
      permissionKey: 'crm.view',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.insights_outlined,
      label: 'CRM Insights',
      builderKey: 'crmInsights',
      permissionKey: 'crm.insights',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.event_available_outlined,
      label: 'Booking CRM',
      builderKey: 'bookingCrm',
      permissionKey: 'bookings.view',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.campaign_outlined,
      label: 'Marketing Pages',
      builderKey: 'marketing',
      permissionKey: 'marketing.view',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.table_chart_outlined,
      label: 'Google Sheets',
      builderKey: 'sheets',
      permissionKey: 'sheets.view',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.receipt_long_outlined,
      label: 'Invoices & Receipts',
      builderKey: 'invoices',
      permissionKey: 'invoices.view',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.card_travel,
      label: 'Packages & Services',
      builderKey: 'packages',
      permissionKey: 'packages.view',
      group: 'OPERATIONS'),
  AdminNavItem(
      icon: Icons.airplane_ticket_outlined,
      label: 'Group Tickets',
      builderKey: 'groupTickets',
      permissionKey: 'groupTickets.view',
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
      icon: Icons.hotel_outlined,
      label: 'Procurement Desk',
      builderKey: 'procurementDesk',
      permissionKey: 'procurement.view',
      group: 'OPERATIONS'),
  // Owner directive 2026-10-30: every console user gets a quotation
  // button. Mirrors the Sheets quotation system (see quotation agent);
  // wired by the coordinator.
  AdminNavItem(
      icon: Icons.request_quote_outlined,
      label: 'Quotations',
      builderKey: 'quotations',
      permissionKey: 'any',
      group: 'OPERATIONS'),
  // ── ACCOUNTING ────────────────────────────────────────────────────
  AdminNavItem(
      icon: Icons.speed_outlined,
      label: 'Finance Dashboard',
      builderKey: 'financeDashboard',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.account_tree_outlined,
      label: 'Chart of Accounts',
      builderKey: 'chartOfAccounts',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.edit_note_outlined,
      label: 'Journal Entry',
      builderKey: 'journalEntry',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.fact_check_outlined,
      label: 'Bank Reconciliation',
      builderKey: 'bankReconcile',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.person_outline,
      label: 'Customers',
      builderKey: 'finCustomers',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.storefront_outlined,
      label: 'Vendors',
      builderKey: 'finVendors',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.description_outlined,
      label: 'Statements',
      builderKey: 'statements',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.point_of_sale_outlined,
      label: 'Posting Center',
      builderKey: 'postingCenter',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.receipt_outlined,
      label: 'Vouchers',
      builderKey: 'vouchers',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.account_balance_outlined,
      label: 'Bank & Cash',
      builderKey: 'bankCash',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.folder_open_outlined,
      label: 'File Costing',
      builderKey: 'fileCosting',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.price_change_outlined,
      label: 'Service Costing',
      builderKey: 'serviceCosting',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.assessment_outlined,
      label: 'Reports & Statements',
      builderKey: 'financeReports',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.percent_outlined,
      label: 'Tax & Charges',
      builderKey: 'taxCharges',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.branding_watermark_outlined,
      label: 'Document Branding',
      builderKey: 'docBranding',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  AdminNavItem(
      icon: Icons.manage_accounts_outlined,
      label: 'Finance Users',
      builderKey: 'financeUsers',
      permissionKey: 'accountsDept',
      group: 'ACCOUNTING'),
  // ── MANAGE ────────────────────────────────────────────────────────
  AdminNavItem(
      icon: Icons.article_outlined,
      label: 'Website Content',
      builderKey: 'contentCms',
      permissionKey: 'content.edit',
      group: 'MANAGE'),
  AdminNavItem(
      icon: Icons.badge_outlined,
      label: 'User Management',
      builderKey: 'userManagement',
      permissionKey: 'userAdmins',
      group: 'MANAGE'),
  AdminNavItem(
      icon: Icons.chat_outlined,
      label: 'WhatsApp Templates',
      builderKey: 'waTemplates',
      permissionKey: 'superOnly',
      group: 'MANAGE'),
  AdminNavItem(
      icon: Icons.sms_outlined,
      label: 'Vendor WA Templates',
      builderKey: 'vendorWaTemplates',
      permissionKey: 'procurement.manage',
      group: 'MANAGE'),
  AdminNavItem(
      icon: Icons.forum_outlined,
      label: 'Twilio / WhatsApp Setup',
      builderKey: 'twilioSetup',
      permissionKey: 'superOnly',
      group: 'MANAGE'),
  AdminNavItem(
      icon: Icons.mark_email_read_outlined,
      label: 'Email & AI Setup',
      builderKey: 'emailAiSetup',
      permissionKey: 'superOnly',
      group: 'MANAGE'),
  AdminNavItem(
      icon: Icons.receipt_long_outlined,
      label: 'System Logs',
      builderKey: 'systemLogs',
      permissionKey: 'superOnly',
      group: 'MANAGE'),
  AdminNavItem(
      icon: Icons.settings_outlined,
      label: 'Settings',
      builderKey: 'settings',
      permissionKey: 'superOnly',
      group: 'MANAGE'),
];
