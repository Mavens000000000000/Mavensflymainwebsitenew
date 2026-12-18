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

/// Permissions that are inert without another one.
///
/// ── WHY THIS EXISTS ────────────────────────────────────────────────────
///
/// On production, one account held `bookings.cancel` and NOT
/// `bookings.view`. Cancel without view is a right to press a button on a
/// screen you cannot open — the UI saved it happily and said nothing, and
/// the permission map read as though that person could cancel bookings.
///
/// Every module here has a read action that the write actions are
/// meaningless without. The rule is mechanical and applies to all of
/// them, not just the one that was noticed.
const kPermRequires = <String, String>{
  // Booking CRM — the one that was found.
  'bookings.update': 'bookings.view',
  'bookings.approve': 'bookings.view',
  'bookings.cancel': 'bookings.view',
  // Leads & CRM
  'crm.create': 'crm.view',
  'crm.edit': 'crm.view',
  'crm.delete': 'crm.view',
  'crm.assign': 'crm.view',
  'crm.export': 'crm.view',
  'crm.import': 'crm.view',
  'crm.insights': 'crm.view',
  // Invoices
  'invoices.create': 'invoices.view',
  'invoices.edit': 'invoices.view',
  'invoices.delete': 'invoices.view',
  'invoices.print': 'invoices.view',
  'invoices.export': 'invoices.view',
  // Accounts
  'accounts.post': 'accounts.view',
  'accounts.approve': 'accounts.view',
  'accounts.costing': 'accounts.view',
  'accounts.reports': 'accounts.view',
  'accounts.profit': 'accounts.view',
  // Packages
  'packages.create': 'packages.view',
  'packages.edit': 'packages.view',
  'packages.delete': 'packages.view',
  'packages.publish': 'packages.view',
  'packages.export': 'packages.view',
  // Service catalogue
  'rates.add': 'rates.view',
  'rates.edit': 'rates.view',
  'rates.upload': 'rates.view',
  'rates.submit': 'rates.view',
  'rates.approve': 'rates.view',
  'rates.publish': 'rates.view',
  'rates.archive': 'rates.view',
  'rates.manage': 'rates.view',
  // Group tickets
  'groupTickets.create': 'groupTickets.view',
  'groupTickets.edit': 'groupTickets.view',
  'groupTickets.delete': 'groupTickets.view',
  'groupTickets.export': 'groupTickets.view',
  // Users
  'users.create': 'users.view',
  'users.edit': 'users.view',
  'users.delete': 'users.view',
  'users.suspend': 'users.view',
  'users.resetPassword': 'users.view',
  // Website content
  'content.edit': 'content.view',
  'content.publish': 'content.view',
  // Notifications
  'notifications.manage': 'notifications.view',
  // Procurement
  'procurement.manage': 'procurement.view',
  'procurement.vendors': 'procurement.view',
  // Marketing
  'marketing.manage': 'marketing.view',
  'marketing.publish': 'marketing.view',
  // Vouchers
  'vouchers.issue': 'vouchers.view',
  // Quotations: manage is inert without view. Department defaults
  // and profiles DO grant both (owner decision 2026-12-06: every new
  // staff user gets quotations access by default — nobody should
  // have to ask for the toggle to be switched on per user).
  'quotations.manage': 'quotations.view',
  // Sheets
  'accounts.desk': 'accounts.view',
  'sheets.sync': 'sheets.view',
  'sheets.manage': 'sheets.view',
};

/// What [perm] cannot work without, or null when it stands alone.
String? permRequires(String perm) => kPermRequires[perm];

/// Everything that would become inert if [perm] were removed.
List<String> permDependents(String perm) => [
      for (final e in kPermRequires.entries)
        if (e.value == perm) e.key,
    ];

/// Adds every prerequisite a granted permission needs.
///
/// Applied on SAVE, not only in the editor: validation that lives in a
/// widget is validation the next caller walks straight past. Granting
/// "cancel" quietly grants "view", because that is what the grantor
/// meant — the alternative is refusing the save and making somebody
/// hunt for a second box to tick.
Map<String, bool> withPermPrerequisites(Map<String, bool> perms) {
  final out = Map<String, bool>.from(perms);
  // The Accounts desk is useless without reading and posting.
  if (out['accounts.desk'] == true) {
    out['accounts.view'] = true;
    out['accounts.post'] = true;
  }
  for (final e in kPermRequires.entries) {
    if (out[e.key] == true) out[e.value] = true;
  }
  return out;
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
  PermModule('leads', 'Lead Management', [
    ('manage', 'See every lead, reassign, team performance'),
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
  // Quotations: `view` reads the console list; `manage` saves,
  // changes status, and issues vouchers/PDFs through the gateway.
  // Client create/update stay forbidden by the rule — the server writes
  // the mirror via the Admin SDK. Granted by default in the profiles
  // and department defaults below (owner decision 2026-12-06).
  PermModule('quotations', 'Quotations', [
    ('view', 'View quotations'),
    ('manage', 'Save quotations, change status, issue vouchers & PDFs'),
  ]),
  // The customer's service voucher — the document that carries the
  // supplier's confirmation number, the driver's name and mobile, the
  // property's address and reception line, the check-in times.
  //
  // Issuing one was gated on `procurement.manage`, which is a
  // procurement key doing a delivery job. Two consequences: a Ticketing
  // staffer could not issue a voucher for their own booking, and anyone
  // who could manage procurement could issue one for anything. Neither
  // was decided; both fell out of there being no permission for the
  // thing itself.
  //
  // `procurement.manage` still opens this door — see requireStaffAny in
  // server/app.js — so nobody who could issue a voucher yesterday
  // cannot today.
  PermModule('vouchers', 'Service Vouchers', [
    ('view', 'See issued vouchers'),
    ('issue', 'Issue a voucher to the customer'),
  ]),
  PermModule('accounts', 'Accounts & Finance', [
    ('view', 'View dashboards & ledgers'),
    ('post', 'Post vouchers'),
    ('approve', 'Approve postings'),
    ('costing', 'View & manage costing, enter missing costs'),
    ('reports', 'View reports'),
    // Never a default, for any department: the CEO ticks it by name.
    ('profit', 'View profit & profitability analysis (CEO only grants this)'),
    // Given by the CEO to one person: the whole Accounts desk without
    // moving them out of their own department.
    ('desk', 'Work as Accounts: finance screens, ledgers, receipts'),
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
  PermModule('rates', 'Service Catalogue & Rates', [
    ('view', 'View published rates'),
    ('add', 'Add rates & services'),
    ('edit', 'Edit rates'),
    ('upload', 'Upload PDFs & pictures'),
    ('submit', 'Submit for approval'),
    ('approve', 'Approve rates'),
    ('publish', 'Publish rates'),
    ('archive', 'Archive rates'),
    ('manage', 'Maintain master service rates'),
  ]),
  PermModule('groupTickets', 'Group Tickets', [
    ('view', 'View inventory'),
    ('create', 'Create'),
    ('edit', 'Edit'),
    ('delete', 'Delete'),
    ('export', 'Export & import'),
  ]),
  // `content.view` was defined and checked NOWHERE: the Website Content
  // section was gated on super-admin only, while the server-side rule
  // (canEditContent in firestore.rules) has always allowed a content
  // editor. So the tick box existed, the server honoured it, and the UI
  // ignored it. Now the UI asks for content.edit, which is what the
  // server was already enforcing.
  //
  // `publish` is split out deliberately: writing a post and putting it
  // in front of every customer are different decisions, and after this
  // wave a published post is prerendered into the site for crawlers.
  PermModule('content', 'Website Content', [
    ('view', 'View content'),
    ('edit', 'Edit content'),
    ('publish', 'Publish & unpublish'),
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
    ('manage', 'Create & edit campaigns'),
    // Same split, same reason: a campaign page IS the ad's landing page,
    // and putting one live spends money. Publishing is granted to a
    // person on purpose, never inherited from a department.
    ('publish', 'Publish & pause campaigns'),
  ]),
];

/// System roles. Granular permissions always apply on top — a role is
/// just who administers whom plus a permission preset.
enum StaffRole {
  systemAdmin('systemAdmin', 'Admin (Manager)'),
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
      'sheets.sync', 'quotations.view', 'quotations.manage',
    ]
  ),
  'standardAgent': (
    'Standard Agent — day-to-day CRM and billing',
    [
      'crm.view', 'crm.create', 'crm.edit', 'crm.export',
      'invoices.view', 'invoices.create', 'invoices.print',
      'bookings.view', 'bookings.update', 'packages.view',
      'groupTickets.view', 'notifications.view',
      'quotations.view', 'quotations.manage',
    ]
  ),
  'financeOfficer': (
    'Finance Officer — accounts, invoices and reports',
    [
      'accounts.view', 'accounts.post', 'accounts.reports',
      'invoices.view', 'invoices.create', 'invoices.edit',
      'invoices.print', 'invoices.export', 'crm.view',
      'notifications.view', 'quotations.view',
    ]
  ),
  'viewOnly': (
    'View Only — read access, no changes',
    [
      'crm.view', 'invoices.view', 'bookings.view', 'packages.view',
      'groupTickets.view', 'notifications.view', 'quotations.view',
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
  // Deliberately NOT accounts.approve.
  //
  // Approving a posting is the control on having made it — hand both to
  // everyone in the department by default and the segregation is
  // decorative. This matches the project's own 'financeOfficer' profile,
  // which grants view/post/reports and stops there; approval is a thing
  // to grant one person on purpose, not a departmental birthright.
  //
  // `accounts.costing` IS granted, by later owner directive: costing and
  // accounting are the Accounts department's work and Admin's, and
  // nobody else's. (The Booking CRM's costing panel does not rely on
  // this line alone — it also admits the Accounts department by
  // membership, because the accounts that exist today have saved
  // permission maps written before the panel did.)
  Department.accounts: [
    'accounts.view', 'accounts.post', 'accounts.reports',
    'accounts.costing',
    'invoices.view', 'invoices.create', 'invoices.edit',
    'invoices.print', 'invoices.export',
    'crm.view', 'quotations.view',
    'notifications.view',
    'rates.view',
  ],
  Department.sales: [
    'crm.view', 'crm.create', 'crm.edit', 'crm.assign', 'crm.export',
    'crm.insights',
    'invoices.view', 'invoices.create', 'invoices.edit',
    'invoices.print',
    'bookings.view', 'bookings.update', 'bookings.cancel',
    'packages.view', 'groupTickets.view',
    'quotations.view', 'quotations.manage',
    'notifications.view',
    'rates.view',
  ],
  Department.umrah: [
    'crm.view', 'crm.create', 'crm.edit',
    'bookings.view', 'bookings.update', 'bookings.approve',
    'bookings.cancel',
    'packages.view', 'packages.create', 'packages.edit',
    'packages.publish', 'packages.export',
    'invoices.view', 'invoices.create', 'invoices.print',
    'quotations.view', 'quotations.manage',
    'notifications.view',
    'rates.view',
  ],
  Department.tours: [
    'crm.view', 'crm.create', 'crm.edit',
    'bookings.view', 'bookings.update', 'bookings.cancel',
    'packages.view', 'packages.create', 'packages.edit',
    'packages.publish', 'packages.export',
    'invoices.view', 'invoices.create', 'invoices.print',
    'quotations.view', 'quotations.manage',
    'notifications.view',
    'rates.view',
  ],
  Department.visas: [
    'crm.view', 'crm.create', 'crm.edit',
    'bookings.view', 'bookings.update', 'bookings.approve',
    'bookings.cancel',
    'packages.view',
    'invoices.view', 'invoices.create', 'invoices.print',
    'quotations.view', 'quotations.manage',
    'notifications.view',
    'rates.view',
  ],
  Department.hotels: [
    'crm.view', 'crm.create', 'crm.edit',
    'bookings.view', 'bookings.update', 'bookings.cancel',
    'procurement.view', 'procurement.manage', 'procurement.vendors',
    'packages.view',
    'invoices.view', 'invoices.create', 'invoices.print',
    'quotations.view', 'quotations.manage',
    'notifications.view',
    'rates.view',
  ],
  Department.transport: [
    'crm.view', 'crm.edit',
    'bookings.view',
    'procurement.view', 'procurement.manage',
    'packages.view',
    'notifications.view',
    'rates.view',
  ],
  Department.ticketing: [
    'crm.view', 'crm.create', 'crm.edit',
    'bookings.view', 'bookings.update', 'bookings.cancel',
    'groupTickets.view', 'groupTickets.create', 'groupTickets.edit',
    'groupTickets.export',
    'procurement.view',
    'invoices.view', 'invoices.create', 'invoices.print',
    'quotations.view', 'quotations.manage',
    'notifications.view',
    'rates.view',
  ],
  Department.groupTickets: [
    'crm.view', 'crm.create', 'crm.edit',
    'groupTickets.view', 'groupTickets.create', 'groupTickets.edit',
    'groupTickets.delete', 'groupTickets.export',
    'bookings.view',
    'invoices.view', 'invoices.create', 'invoices.print',
    'quotations.view', 'quotations.manage',
    'notifications.view',
    'rates.view',
  ],
  // A marketing hire needs the content they publish and the leads their
  // spend produced — and nothing else. Deliberately NOT content.publish
  // or marketing.publish: after this wave a published post is
  // prerendered into the site for crawlers and a published campaign is
  // an ad's landing page, so both are decisions to grant a PERSON, not a
  // birthright of the department.
  //
  // crm.view without crm.edit: attribution is read, not rewritten. The
  // precedent is the accounts department above, which is given
  // view/post/reports and withheld accounts.approve.
  Department.digitalMarketing: [
    'content.view', 'content.edit',
    'marketing.view', 'marketing.manage',
    // Website enquiries are Sales' (owner decision 2026-12-14): no
    // crm.view here. The department owns what is published and the
    // master rates the Sales catalogue reads.
    'notifications.view',
    'rates.view', 'rates.add', 'rates.edit', 'rates.upload',
    'rates.publish', 'rates.archive',
    'packages.view', 'packages.create', 'packages.edit', 'packages.publish',
    'groupTickets.view', 'groupTickets.create', 'groupTickets.edit',
  ],
  // HR administers people, not customers. Deliberately no crm.view: an
  // HR account has no business reason to read a pilgrim's phone number.
  Department.operations: [
    'bookings.view',
    'bookings.update',
    'bookings.approve',
    'bookings.cancel',
    'procurement.view',
    'procurement.manage',
    'procurement.vendors',
    'packages.view',
    'groupTickets.view',
    'quotations.view',
    'notifications.view',
    'rates.view',
  ],
  Department.hr: [
    'users.view', 'users.create', 'users.edit', 'users.suspend',
    'users.resetPassword',
    'notifications.view',
  ],
};

/// The permission map a department starts with, as a plain map ready to
/// write onto a staff document.
/// What a new account should hold for its department and role.
///
/// Staff get the department's defaults. A Department Admin gets those,
/// every action in each area the department already works in (an area
/// it only reads stays read-only), and user management. An Admin
/// (Manager) is not governed by the map at all; see [staffCan].
List<String> recommendedPerms(Department d, String roleId) {
  final base = kDepartmentDefaults[d] ?? const <String>[];
  if (roleId != StaffRole.deptAdmin.id) return [...base];
  final out = <String>{...base};
  for (final m in kPermCatalog) {
    final held = base.where((p) => p.startsWith('${m.id}.'));
    if (held.any((p) => p != '${m.id}.view')) {
      out.addAll([for (final (action, _) in m.actions) '${m.id}.$action']);
    }
  }
  out.addAll(const [
    'users.view', 'users.create', 'users.edit', 'users.suspend', //
    'users.resetPassword', 'notifications.view',
  ]);
  if (d != Department.accounts) out.removeAll(kCeoOnlyPermissions);
  // Profit is never recommended: the CEO ticks it for one person.
  out.remove('accounts.profit');
  return out.toList();
}

Map<String, bool> defaultPermsFor(Department d) => {
      for (final p in (kDepartmentDefaults[d] ?? const <String>[])) p: true,
    };

/// Central access check.
///
/// - Super admins (owner emails) and System Admins hold every
///   permission.
/// - Users with a non-empty explicit permission map are checked
///   against it, exactly as saved.
/// - Users with an EMPTY map fall back to [kDepartmentDefaults] —
///   see the note there for why that is neither "everything" nor
///   "nothing", and the M17 note below for why the empty-map case
///   no longer splits on `permsConfigured`.
/// What the Admin (Manager) role does not carry: costs, profit and the
/// financial reports are the CEO's. An Admin who also works in the
/// Accounts department keeps them through that department.
const kCeoOnlyPermissions = {
  'accounts.costing', 'accounts.reports', 'accounts.desk', 'accounts.profit',
};

/// The purchase / vendor cost actions, each granted on its own by the
/// CEO to one login (`staff.costAccess`). None implies another, and
/// none shows profit.
const kCostActions = <(String, String, String)>[
  ('add', 'Add Purchase / Vendor Cost',
      'Enter a cost on a new booking, a new service or a quotation.'),
  ('view', 'View Purchase / Vendor Cost',
      'See the costs already entered.'),
  ('edit', 'Edit Existing Cost',
      'Change or remove a cost already entered. Needs View.'),
  ('approve', 'Approve Cost',
      'Approve a cost posting. Works for logins that work the ledger.'),
  ('post', 'Post Cost to Accounts',
      'Post a cost to the vendor ledger. Works for logins that work '
          'the ledger.'),
];

/// Whether a login holds every cost action without a grant: the CEO,
/// the Accounts desk, and a login ticked `accounts.costing` by name.
///
/// Once the CEO has switched any action for a login by hand
/// (`costAccess.custom`), that login holds exactly what is switched on
/// and nothing by default.
bool holdsAllCostAccess(StaffMember? me) =>
    me != null &&
    me.enabled &&
    (me.department == Department.superAdmin ||
            me.costAccess['custom'] != true) &&
    (me.department == Department.superAdmin ||
        me.worksAccounts ||
        me.perms['accounts.costing'] == true);

/// May [me] do [action] (add, view, edit, approve, post) on a purchase
/// cost. No role and no other department carries any of them.
bool canCost(StaffMember? me, String action) =>
    me != null &&
    me.enabled &&
    (holdsAllCostAccess(me) || me.costAccess[action] == true);

/// Profit beside an entry or on a dashboard: the CEO only.
bool canSeeProfit(StaffMember? me) =>
    me != null &&
    me.enabled &&
    (me.department == Department.superAdmin ||
        me.perms['accounts.profit'] == true);

/// Profit in the reports: the CEO, and whoever the CEO ticked by name.
/// No department and no role carries it.
bool canSeeProfitReports(StaffMember? me) =>
    canSeeProfit(me) ||
    (me != null && me.enabled && me.perms['accounts.profit'] == true);

bool staffCan(StaffMember? me, String perm) {
  if (me == null || !me.enabled) return false;
  if (me.department == Department.superAdmin) return true;
  if (me.role == StaffRole.systemAdmin.id) {
    // …unless the CEO ticked it for this person by name.
    return !kCeoOnlyPermissions.contains(perm) ||
        me.department == Department.accounts ||
        me.perms[perm] == true;
  }
  // M17 (2026-12-06): an EMPTY map falls back to the department
  // defaults, whether or not a human saved it. The create-user
  // editor stamps permsConfigured: true even when no profile was
  // picked and nothing was ticked, which used to land a brand-new
  // user on zero permissions — exactly the per-user toggle
  // friction the owner abolished on 2026-12-06 ("quotations
  // default ON for new users"). No creation path can now yield a
  // zero-permission user. Locking a user out is done by disabling
  // the account (enabled: false, checked above); an empty map no
  // longer means "hold nothing". A NON-empty map still governs
  // exactly as saved, and the super-admin / systemAdmin bypasses
  // above are untouched.
  if (me.perms.isNotEmpty) {
    return me.perms[perm] ?? false;
  }
  return kDepartmentDefaults[me.department]?.contains(perm) ?? false;
}
