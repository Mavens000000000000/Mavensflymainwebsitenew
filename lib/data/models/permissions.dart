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
    ('insights', 'CRM Insights dashboard'),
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
  // The Procurement Desk had no module at all, which is why it was gated
  // on `_any` — there was nothing to gate it on. It carries customer
  // contact details and vendor pricing, so it needs one.
  PermModule('procurement', 'Procurement Desk', [
    ('view', 'View requests & quotes'),
    ('manage', 'Distribute to vendors, approve quotes'),
    ('vendors', 'Add & edit vendors'),
  ]),
  PermModule('marketing', 'Marketing Pages', [
    ('view', 'View campaigns & stats'),
    ('manage', 'Create, edit, publish & pause campaigns'),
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

/// What each department can do when no explicit permission map is set.
///
/// ── WHY THIS EXISTS ─────────────────────────────────────────────────────
///
/// `staffCan` used to end with `if (me.perms.isEmpty) return true;` —
/// commented as "legacy account, unchanged access", which is exactly what
/// it did and also rather more: an account with no permission map held
/// EVERY permission, including users.delete and accounts.approve. Every
/// user created without picking a profile was, in effect, a system admin
/// anywhere the check was consulted.
///
/// The obvious repair — return false — is worse. It logs out every
/// existing member of staff the moment it deploys, on a portal the
/// business runs on. So an empty map now falls back to what the
/// department plausibly needs, which is what the old comment claimed was
/// happening all along. Nobody is locked out, and nobody holds
/// permissions their job never implied.
///
/// This is a bridge, not the destination. Admin → Users → "Apply
/// department defaults" writes these onto the staff documents; once every
/// account has an explicit map, this table stops being consulted and the
/// matching fallback in firestore.rules goes inert on its own.
const kDepartmentDefaults = <Department, List<String>>{
  // Owner directive: accounting, invoices, and leads READ-ONLY — the
  // desk needs a customer's details to raise an invoice against them,
  // and needs nothing else about the sales pipeline. No procurement, no
  // group ticket inventory, no editing anyone's leads.
  // Deliberately NOT accounts.approve, and not accounts.costing.
  //
  // Approving a posting is the control on having made it — hand both to
  // everyone in the department by default and the segregation is
  // decorative. This matches the project's own 'financeOfficer' profile,
  // which grants view/post/reports and stops there; approval is a thing
  // to grant one person on purpose, not a departmental birthright.
  Department.accounts: [
    'accounts.view', 'accounts.post', 'accounts.reports',
    'invoices.view', 'invoices.create', 'invoices.edit',
    'invoices.print', 'invoices.export',
    'crm.view',
    'notifications.view',
  ],
  Department.sales: [
    'crm.view', 'crm.create', 'crm.edit', 'crm.assign', 'crm.export',
    'crm.insights',
    'invoices.view', 'invoices.create', 'invoices.print',
    'bookings.view', 'bookings.update',
    'packages.view', 'groupTickets.view',
    'notifications.view',
  ],
  Department.umrah: [
    'crm.view', 'crm.create', 'crm.edit',
    'bookings.view', 'bookings.update', 'bookings.approve',
    'packages.view', 'packages.create', 'packages.edit',
    'packages.publish', 'packages.export',
    'invoices.view', 'invoices.create', 'invoices.print',
    'notifications.view',
  ],
  Department.tours: [
    'crm.view', 'crm.create', 'crm.edit',
    'bookings.view', 'bookings.update',
    'packages.view', 'packages.create', 'packages.edit',
    'packages.publish', 'packages.export',
    'invoices.view', 'invoices.create', 'invoices.print',
    'notifications.view',
  ],
  Department.visas: [
    'crm.view', 'crm.create', 'crm.edit',
    'bookings.view', 'bookings.update', 'bookings.approve',
    'packages.view',
    'invoices.view', 'invoices.create', 'invoices.print',
    'notifications.view',
  ],
  Department.hotels: [
    'crm.view', 'crm.create', 'crm.edit',
    'bookings.view', 'bookings.update',
    'procurement.view', 'procurement.manage', 'procurement.vendors',
    'packages.view',
    'invoices.view', 'invoices.create', 'invoices.print',
    'notifications.view',
  ],
  Department.transport: [
    'crm.view', 'crm.edit',
    'bookings.view',
    'procurement.view', 'procurement.manage',
    'packages.view',
    'notifications.view',
  ],
  Department.ticketing: [
    'crm.view', 'crm.create', 'crm.edit',
    'bookings.view', 'bookings.update',
    'groupTickets.view', 'groupTickets.create', 'groupTickets.edit',
    'groupTickets.export',
    'procurement.view',
    'invoices.view', 'invoices.create', 'invoices.print',
    'notifications.view',
  ],
  Department.groupTickets: [
    'crm.view', 'crm.create', 'crm.edit',
    'groupTickets.view', 'groupTickets.create', 'groupTickets.edit',
    'groupTickets.delete', 'groupTickets.export',
    'bookings.view',
    'invoices.view', 'invoices.create', 'invoices.print',
    'notifications.view',
  ],
  // HR administers people, not customers. Deliberately no crm.view: an
  // HR account has no business reason to read a pilgrim's phone number.
  Department.hr: [
    'users.view', 'users.create', 'users.edit', 'users.suspend',
    'users.resetPassword',
    'notifications.view',
  ],
};

/// The permission map a department starts with, as a plain map ready to
/// write onto a staff document.
Map<String, bool> defaultPermsFor(Department d) => {
      for (final p in (kDepartmentDefaults[d] ?? const <String>[])) p: true,
    };

/// Central access check.
///
/// - Super admins (owner emails) and System Admins hold every
///   permission.
/// - Users with an explicit permission map are checked against it.
/// - Users without one fall back to [kDepartmentDefaults] — see the note
///   there for why that is neither "everything" nor "nothing".
bool staffCan(StaffMember? me, String perm) {
  if (me == null || !me.enabled) return false;
  if (me.department == Department.superAdmin) return true;
  if (me.role == StaffRole.systemAdmin.id) return true;
  // `permsConfigured`, not `perms.isNotEmpty` — see the note in
  // firestore.rules. An admin who un-ticks every box has configured this
  // account to hold nothing, and that must mean nothing. Reading it as
  // "not configured yet" is how an empty map came to grant everything on
  // the server.
  if (me.permsConfigured || me.perms.isNotEmpty) {
    return me.perms[perm] ?? false;
  }
  return kDepartmentDefaults[me.department]?.contains(perm) ?? false;
}
