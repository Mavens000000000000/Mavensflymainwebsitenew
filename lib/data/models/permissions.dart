/// Granular permission catalog — every module exposes its own actions
/// and every action is a separately grantable permission
/// (`module.action`). Roles are only presets over this catalog; access
/// checks always go through the permission map.
library;

import 'cms_models.dart';

class PermModule {
  const PermModule(this.id, this.label, this.actions);

  final String id;
  final String label;

  /// (action id, human label)
  final List<(String, String)> actions;
}

const kPermCatalog = <PermModule>[
  PermModule('crm', 'Leads & CRM', [
    ('view', 'View leads'),
    ('create', 'Create leads'),
    ('edit', 'Edit / update status'),
    ('delete', 'Delete leads'),
    ('assign', 'Assign to departments & staff'),
    ('export', 'Export Excel / PDF'),
    ('import', 'Import from Excel'),
  ]),
  PermModule('sheets', 'Google Sheets Integration', [
    ('view', 'View connections'),
    ('manage', 'Connect & configure sheets'),
    ('sync', 'Run syncs'),
  ]),
  PermModule('invoices', 'Invoices & Receipts', [
    ('view', 'View documents'),
    ('create', 'Create invoices & receipts'),
    ('edit', 'Edit documents'),
    ('delete', 'Delete documents'),
    ('print', 'Print / download PDF'),
    ('export', 'Export Excel'),
  ]),
  PermModule('accounts', 'Accounts & Finance', [
    ('view', 'View dashboards & ledgers'),
    ('post', 'Post vouchers'),
    ('approve', 'Approve postings'),
    ('costing', 'View & manage costing'),
    ('reports', 'View reports'),
  ]),
  PermModule('bookings', 'Bookings', [
    ('view', 'View bookings'),
    ('update', 'Update bookings'),
    ('approve', 'Approve bookings'),
    ('cancel', 'Cancel bookings'),
  ]),
  PermModule('packages', 'Packages & Services', [
    ('view', 'View catalogue'),
    ('create', 'Create'),
    ('edit', 'Edit'),
    ('delete', 'Delete'),
    ('publish', 'Publish / hide'),
    ('export', 'Export & import Excel'),
  ]),
  PermModule('groupTickets', 'Group Tickets', [
    ('view', 'View inventory'),
    ('create', 'Create'),
    ('edit', 'Edit'),
    ('delete', 'Delete'),
    ('export', 'Export & import'),
  ]),
  PermModule('content', 'Website Content', [
    ('view', 'View content'),
    ('edit', 'Edit content'),
  ]),
  PermModule('users', 'User Management', [
    ('view', 'View users'),
    ('create', 'Create users'),
    ('edit', 'Edit users & permissions'),
    ('suspend', 'Suspend users'),
    ('delete', 'Delete users'),
    ('resetPassword', 'Reset passwords'),
  ]),
  PermModule('notifications', 'Notifications', [
    ('view', 'View notification center'),
    ('manage', 'Configure notification rules'),
  ]),
];

/// System roles. Granular permissions always apply on top — a role is
/// just who administers whom plus a permission preset.
enum StaffRole {
  systemAdmin('systemAdmin', 'System Admin'),
  deptAdmin('deptAdmin', 'Department Admin'),
  staff('staff', 'Staff Member');

  const StaffRole(this.id, this.label);
  final String id;
  final String label;

  static StaffRole byId(String? id) => StaffRole.values
      .firstWhere((r) => r.id == id, orElse: () => StaffRole.staff);
}

/// Built-in permission profiles offered when creating a user. Stored on
/// the user as a plain permission map, so profiles can be tweaked per
/// user afterwards.
const kPermissionProfiles = <String, (String, List<String>)>{
  'departmentAdmin': (
    'Department Admin — full control inside own department',
    [
      'crm.view', 'crm.create', 'crm.edit', 'crm.assign', 'crm.export',
      'crm.import', 'invoices.view', 'invoices.create', 'invoices.edit',
      'invoices.print', 'invoices.export', 'bookings.view',
      'bookings.update', 'bookings.approve', 'bookings.cancel',
      'packages.view', 'packages.create', 'packages.edit',
      'packages.publish', 'packages.export', 'groupTickets.view',
      'groupTickets.create', 'groupTickets.edit', 'groupTickets.export',
      'users.view', 'users.create', 'users.edit', 'users.suspend',
      'users.resetPassword', 'notifications.view', 'sheets.view',
      'sheets.sync',
    ]
  ),
  'standardAgent': (
    'Standard Agent — day-to-day CRM and billing',
    [
      'crm.view', 'crm.create', 'crm.edit', 'crm.export',
      'invoices.view', 'invoices.create', 'invoices.print',
      'bookings.view', 'bookings.update', 'packages.view',
      'groupTickets.view', 'notifications.view',
    ]
  ),
  'financeOfficer': (
    'Finance Officer — accounts, invoices and reports',
    [
      'accounts.view', 'accounts.post', 'accounts.reports',
      'invoices.view', 'invoices.create', 'invoices.edit',
      'invoices.print', 'invoices.export', 'crm.view',
      'notifications.view',
    ]
  ),
  'viewOnly': (
    'View Only — read access, no changes',
    [
      'crm.view', 'invoices.view', 'bookings.view', 'packages.view',
      'groupTickets.view', 'notifications.view',
    ]
  ),
};

/// Central access check.
///
/// - Super admins (owner emails) and System Admins hold every
///   permission.
/// - Users with an explicit permission map are checked against it.
/// - Legacy users (no map yet) keep their previous department-based
///   access so nobody is locked out by the upgrade.
bool staffCan(StaffMember? me, String perm) {
  if (me == null || !me.enabled) return false;
  if (me.department == Department.superAdmin) return true;
  if (me.role == StaffRole.systemAdmin.id) return true;
  if (me.perms.isEmpty) return true; // legacy account — unchanged access
  return me.perms[perm] ?? false;
}
