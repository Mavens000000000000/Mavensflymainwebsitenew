/**
 * Staff scoping — WHO may see WHICH quotation / lead, decided on the
 * server (M7 + M15, 2026-12-07).
 *
 * Until now scoping was presentation only:
 *   - Quotations: the gateway returned every row to any
 *     `quotations.view` holder and the Dart list hid other staff's
 *     rows (`preparedBy == viewer.name`); Firestore rules allowed any
 *     `quotations.view` account to read the whole collection.
 *   - Leads: the Dart screen filtered to the viewer's department;
 *     Firestore rules granted read on `crm.view` across every
 *     department. There was no assignee-level "my leads" anywhere.
 *
 * This module is the ONE server-side definition of the scope. It is
 * consumed by:
 *   - functions/quotation-native.js — `quotationList` and
 *     `quotationBookings` filter their rows through it before the
 *     answer leaves the server (same envelope, same fields — fewer
 *     rows, nothing else changes);
 *   - firestore.rules — the same predicates expressed as
 *     `canSeeQuotationDoc()` / `canSeeLeadDoc()` on single-document
 *     reads (`get`), so opening another staffer's record by id is
 *     refused even when the list was never involved;
 *   - tool/rules/staffscope.test.mjs — the executable proof.
 *
 * THE SCOPE, mirroring the Dart rules it replaces as the enforcement
 * (the Dart filters stay as a second layer and now agree):
 *   - Quotations: a non-admin staffer sees only rows whose
 *     `preparedBy` equals their staff display name — the exact string
 *     the builder stamps from `viewer.name` at save time. Admins
 *     (super-admin email, `super` department, or `systemAdmin` role)
 *     see all. A row with an empty `preparedBy` is visible to admins
 *     only (fail-closed, same as the Dart filter).
 *   - Leads: a non-overseer staffer sees their departments' queue
 *     (`dept` is one of theirs) PLUS anything assigned to them
 *     personally (`assignedTo` == their email) — the
 *     `visibleBookings` precedent in booking_providers.dart. The
 *     department queue must stay visible or unassigned leads become
 *     invisible to the very desk that has to pick them up; the
 *     assignee clause is what makes "my leads" follow a person
 *     across a department move. Overseers (admins + the accounts
 *     department, which works every department's money) see all —
 *     the Dart `_isOverseer` rule.
 *
 * Name matching is deliberately EXACT (no case folding, no trim):
 * `preparedBy` is written from the same `StaffMember.name` the scope
 * reads back, so the two strings come from one source. A renamed
 * staffer's older rows keep the old name and fall out of their scope
 * until an admin reassigns them — the same behaviour the Dart filter
 * always had, now enforced where the data actually leaves.
 *
 * No identity, no filter: callers that pass no viewer (internal
 * server jobs, test rigs) get the unfiltered set, exactly as before.
 * The gateway path always carries a verified identity
 * (server/app.js), so the browser can never reach the unfiltered
 * branch.
 */

const access = require("./access.js");

/** Matches SUPER_ADMINS in server/app.js and isSuperAdmin() in
 * firestore.rules — keep the three in step. */
const SUPER_ADMINS = [
  "m.mukhtar.ali445@gmail.com",
  "mavensflytravelandtours@gmail.com",
];

/**
 * Resolves a viewer scope from a verified email + its `staff/{email}`
 * document (or null when there is none — a super admin needs none).
 * `name` falls back to the email, mirroring StaffMember.fromMap in
 * lib/data/models/cms_models.dart, because that fallback is what the
 * builder stamped into `preparedBy` for a nameless account.
 */
function viewerScope({ email = "", staff = null } = {}) {
  const mail = String(email || "").toLowerCase();
  const s = staff || {};
  const department = String(s.department || "");
  const role = String(s.role || "staff");
  const isAdmin = SUPER_ADMINS.includes(mail) ||
    department === "super" || role === "systemAdmin";
  return {
    email: mail,
    name: String(s.name || mail),
    department,
    // Every department this login works in, the main one first.
    departments: access.departmentsOf(s),
    role,
    // The CEO: a listed owner login, or the owner's own department.
    isOwner: SUPER_ADMINS.includes(mail) || department === "super",
    isAdmin,
    // Leads only: accounts work every department's money (Dart
    // `_isOverseer` in admin_leads.dart).
    worksAccounts: access.isAccounts(s),
    isLeadOverseer: isAdmin || access.isAccounts(s),
    // Sees every lead whoever holds it: the owner, an Admin, and anyone
    // given `leads.manage`.
    isLeadManager: isAdmin || (s.perms || {})["leads.manage"] === true,
    hasIdentity: mail !== "",
  };
}

/** Loads `staff/{email}` and resolves the scope. Never throws: a
 * missing document resolves to a non-admin scope carrying only the
 * email (name = email), which matches nothing a named staffer saved
 * — fail-closed, never fail-open. */
async function loadViewerScope(db, email) {
  const mail = String(email || "").toLowerCase();
  if (!mail) return viewerScope({ email: "" });
  let staff = null;
  try {
    staff = (await db.collection("staff").doc(mail).get()).data() || null;
  } catch { /* scope below stays fail-closed */ }
  return viewerScope({ email: mail, staff });
}

/** The departments of a scope; one made by hand may name only the main. */
const departmentsOf = (scope) => scope.departments ||
  (scope.department ? [scope.department] : []);

/** May this viewer see a quotation row prepared by [preparedBy]? */
function canSeeQuotation(scope, preparedBy) {
  if (!scope || !scope.hasIdentity) return true; // internal callers
  if (scope.isAdmin) return true;
  const by = String(preparedBy || "");
  return by !== "" && by === scope.name;
}

/** Filters quotation list rows (summaries carrying `preparedBy`),
 * preserving order and row shape — filtering only. */
function filterQuotationRows(scope, rows) {
  if (!scope || !scope.hasIdentity || scope.isAdmin) return rows;
  return rows.filter((r) => canSeeQuotation(scope, (r || {}).preparedBy));
}

/** May this viewer see a lead document ({dept, assignedTo})? The
 * assignee comparison is case-insensitive on the email only —
 * addresses are case-insensitive in practice and the assign dropdown
 * stores the staff doc id verbatim; department ids are exact. */
function canSeeLead(scope, doc) {
  if (!scope || !scope.hasIdentity) return true; // internal callers
  if (scope.isLeadManager) return true;
  const d = doc || {};
  // A lead somebody holds is theirs alone (firestore.rules, canSeeLead).
  const owner = String(d.handledBy || d.assignedTo || "").toLowerCase();
  if (owner !== "") return owner === scope.email;
  const status = d.crmStatus !== undefined ? d.crmStatus : d.status;
  const mine = departmentsOf(scope);
  return ["new", "contacted", "quoted"].includes(String(status || "new")) &&
    (mine.includes("sales") || mine.includes(String(d.dept || "")));
}

function canSeeBooking(scope, doc) {
  if (!scope || !scope.hasIdentity) return true; // internal callers
  if (scope.isLeadOverseer) return true;
  const mine = departmentsOf(scope);
  if (mine.includes("hotels") || mine.includes("transport")) return true;
  const d = doc || {};
  if (mine.includes(String(d.dept || ""))) return true;
  for (const field of ["assignedTo", "createdBy"]) {
    const who = String(d[field] || "").toLowerCase();
    if (who !== "" && who === scope.email) return true;
  }
  return false;
}

/** Filters lead documents, preserving order and shape. */
function filterLeadDocs(scope, docs) {
  if (!scope || !scope.hasIdentity || scope.isLeadManager) return docs;
  return docs.filter((d) => canSeeLead(scope, d));
}

module.exports = {
  SUPER_ADMINS,
  viewerScope,
  loadViewerScope,
  canSeeQuotation,
  filterQuotationRows,
  canSeeLead,
  canSeeBooking,
  filterLeadDocs,
};
