/// Who is a sale agent, whom a selling entry is credited to, and who
/// may open Sales performance.
///
/// The owner's request of 19 Dec 2026: an invoice that an Accounts &
/// Finance login raises must not count in Sales performance under that
/// login. Accounts is not a sales team; Sales performance belongs to the
/// sale agents. Every selling entry names its sale agent, and the report
/// link sits in the sale agent's own console.
///
/// The server's copy of these rules is `functions/sale-agent.js`. The
/// two lists of selling desks must stay the same.
library;

import '../features/admin/admin_providers.dart' show kSuperAdminEmails;
import 'models/cms_models.dart';
import 'models/permissions.dart';

/// The desks whose staff sell (owner, 19 Dec 2026). Anyone filed under
/// another department (the CEO office, Accounts & Finance, Operations,
/// Website & Digital Content, HR) is not a sale agent.
///
/// Kept in step with SALE_AGENT_DEPARTMENTS in functions/sale-agent.js.
const kSaleAgentDepartmentIds = <String>{
  'sales',
  'umrah',
  'visas',
  'hotels',
  'ticketing',
  'groupTickets',
  'transport',
  'tours',
};

/// What the Sale agent box offers for "nobody": the sale is the
/// office's own and counts for no one.
const kOfficeSaleLabel = 'No sale agent (office sale)';

/// The Sales performance row for invoices nobody is credited with.
const kSaleAgentNotSetLabel = 'Sale agent not set';

/// An address as the sale agent fields store it: trimmed, lower case.
String saleAgentKey(String? email) => (email ?? '').trim().toLowerCase();

/// Whether a stored department id is a selling desk.
///
/// Takes the raw id on purpose: [Department.byId] reads a missing or
/// unknown id as Umrah, and a staff record with no department is not a
/// sale agent.
bool isSaleAgentDepartmentId(String? id) =>
    kSaleAgentDepartmentIds.contains(id);

/// Whether [m] is a sale agent: an enabled staff member of a selling
/// desk. The owner logins never are.
///
/// Reads the department id the staff record stores
/// ([StaffMember.departmentId]), not [StaffMember.department]: a record
/// with no department, or an unknown one such as 'Sales', reaches the
/// console as Umrah and is not a sale agent, as on the server
/// (functions/sale-agent.js).
bool isSaleAgent(StaffMember? m) {
  if (m == null || !m.enabled) return false;
  final email = saleAgentKey(m.email);
  if (email.isEmpty || _isOwnerAddress(email)) return false;
  return isSaleAgentDepartmentId(m.departmentId);
}

bool _isOwnerAddress(String email) {
  for (final o in kSuperAdminEmails) {
    if (saleAgentKey(o) == email) return true;
  }
  return false;
}

/// The CEO office: an owner login or the Super Admin department.
bool _isCeo(StaffMember me) =>
    me.department == Department.superAdmin ||
    _isOwnerAddress(saleAgentKey(me.email));

/// Staff by address, keys trimmed and in lower case: what
/// [defaultSaleAgent] and [effectiveSaleAgent] look people up in.
Map<String, StaffMember> staffByEmailOf(Iterable<StaffMember> staff) => {
      for (final s in staff)
        if (saleAgentKey(s.email).isNotEmpty) saleAgentKey(s.email): s,
    };

/// The sale agents among [staff], each once, sorted by name (then by
/// address). What every Sale agent box lists, besides [kOfficeSaleLabel].
List<StaffMember> saleAgentsOf(Iterable<StaffMember> staff) {
  final seen = <String>{};
  final out = <StaffMember>[
    for (final s in staff)
      if (isSaleAgent(s) && seen.add(saleAgentKey(s.email))) s,
  ];
  out.sort((a, b) {
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return byName != 0
        ? byName
        : saleAgentKey(a.email).compareTo(saleAgentKey(b.email));
  });
  return out;
}

/// May [me] choose the sale agent on an entry?
///
/// The CEO office, a system admin, Accounts and every desk that does not
/// sell may choose. A sale agent is locked to themselves.
bool mayChooseSaleAgent(StaffMember? me) =>
    me != null &&
    me.enabled &&
    (_isCeo(me) ||
        me.role == StaffRole.systemAdmin.id ||
        !isSaleAgent(me));

/// The sale agent a new entry starts with, or null when nobody is
/// chosen yet (Save then asks for a sale agent or [kOfficeSaleLabel]).
///
/// - A sale agent who may not choose is credited themselves, even for a
///   travel agent or customer the CEO linked to a colleague.
/// - Anyone who may choose starts on the sale agent the CEO linked to
///   the chosen B2B agent or B2C customer ([linkedEmail], the party's
///   `salesAgent`), when that person is a sale agent today.
/// - Otherwise nothing is chosen. The default is never the office sale
///   and never a login that is not a sale agent.
String? defaultSaleAgent(StaffMember? me, String? linkedEmail,
    Map<String, StaffMember> staffByEmail) {
  if (me == null || !me.enabled) return null;
  if (!mayChooseSaleAgent(me)) {
    return isSaleAgent(me) ? saleAgentKey(me.email) : null;
  }
  final linked = saleAgentKey(linkedEmail);
  if (linked.isNotEmpty && isSaleAgent(_find(staffByEmail, linked))) {
    return linked;
  }
  return null;
}

StaffMember? _find(Map<String, StaffMember> staffByEmail, String key) {
  final hit = staffByEmail[key];
  if (hit != null) return hit;
  for (final s in staffByEmail.values) {
    if (saleAgentKey(s.email) == key) return s;
  }
  return null;
}

/// The sale agent of a record, as stored or by the rule for old records.
///
/// [stored] is the record's `saleAgent` (null when the key is absent).
/// A stored value always wins, '' (the office sale) included. Without
/// one, [fallback] (the record's `createdBy`) keeps the credit only if
/// that person is a sale agent today; anyone else gives ''.
String resolveSaleAgent(String? stored, String? fallback,
    Map<String, StaffMember> staffByEmail) {
  if (stored != null) return saleAgentKey(stored);
  final by = saleAgentKey(fallback);
  if (by.isEmpty) return '';
  return isSaleAgent(_find(staffByEmail, by)) ? by : '';
}

/// Whom Sales performance credits with invoice [i]: its `saleAgent`
/// when the key is present; for an older invoice, its `createdBy` if
/// that person is a sale agent today. '' means no one: the invoice falls
/// under [kSaleAgentNotSetLabel] in the team view.
///
/// Computed when read; nothing is written to the old invoice.
String effectiveSaleAgent(InvoiceDoc i, Map<String, StaffMember> staffByEmail) =>
    resolveSaleAgent(i.saleAgent, i.createdBy, staffByEmail);

/// Whether [i] was saved as the office's own sale ([kOfficeSaleLabel]),
/// as opposed to an older invoice that never named a sale agent.
bool isOfficeSale(InvoiceDoc i) =>
    i.saleAgent != null && saleAgentKey(i.saleAgent).isEmpty;

/// The team view of Sales performance (every sale agent and the
/// [kSaleAgentNotSetLabel] row): the CEO office, a system admin, and the
/// head of the Sales department.
bool canSeeTeamSalesPerformance(StaffMember? me) =>
    me != null &&
    me.enabled &&
    (_isCeo(me) ||
        me.role == StaffRole.systemAdmin.id ||
        isSalesHead(me));

/// The head of the Sales department (role deptAdmin, department
/// 'sales' as stored). Their team view is built from the invoices their
/// login can open: the Sales department's and their own (no other desk's
/// until the rules publish), and says so on the screen.
bool isSalesHead(StaffMember? me) =>
    me != null &&
    me.enabled &&
    me.role == StaffRole.deptAdmin.id &&
    me.departmentId == Department.sales.id;

/// "My sales performance": every sale agent, for their own figures.
bool canSeeOwnSalesPerformance(StaffMember? me) => isSaleAgent(me);
