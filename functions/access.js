/**
 * Who may open what: the options of the CEO's Permissions module, and
 * the ONE question the server asks about them.
 *
 * Pure: a staff record in, yes or no out. The console asks the same
 * question of the same list (lib/data/models/access_options.dart, held
 * together by tool/rules/accessparity.test.mjs), so what the CEO sees
 * ticked, what the person's menu shows and what the server serves are
 * one answer.
 *
 * How a record is read (tool/rules/fixtures/access-holds.json has every
 * case):
 *   - the CEO (a listed owner login: the caller of this module knows, no
 *     address stands here): everything;
 *   - not loaded, or switched off: nothing;
 *   - ticked by name: given;
 *   - the Accounts desk (the department, or `accounts.desk`): the desk's
 *     own options without a tick;
 *   - saved by the module (`access.v2`): what is not ticked is not given;
 *   - saved before it: as it was. A new option reads the old key it grew
 *     out of; the Admin (Manager) role carries it, but not vendor
 *     statements and the two totals; an EMPTY list means the usual of the
 *     department.
 *
 * Never ask a new option through a rule that says yes to the Admin
 * (Manager) and to never configured logins for a key it does not know:
 * every new key would be open on the day it is born.
 */
"use strict";

/** "Saved by the module: what is not ticked is not given." */
const MARK = "access.v2";

const DEPARTMENTS = [
  { id: "sales", label: "Sales Department" },
  { id: "operations", label: "Operations Department" },
  { id: "umrah", label: "Umrah Packages" },
  { id: "visas", label: "Visa Department" },
  { id: "hotels", label: "Hotels Department" },
  { id: "transport", label: "Transport Department" },
  { id: "ticketing", label: "Ticketing Department" },
  { id: "groupTickets", label: "Group Tickets" },
  { id: "tours", label: "International Tours" },
  { id: "digitalMarketing", label: "Website & Digital Content" },
  { id: "hr", label: "HR Department" },
  { id: "accounts", label: "Accounts & Finance" },
];

/** Under which heading the module shows an option. */
const GROUPS = [
  { id: "sales", label: "Sales" },
  { id: "operations", label: "Operations" },
  { id: "digitalMarketing", label: "Website & Digital Content" },
  { id: "accounts", label: "Accounts & Finance" },
  { id: "admin", label: "Administration" },
  { id: "all", label: "Every department" },
];

/** The desks that carry bookings out ("operations" is all of them). */
const OPERATIONS = ["operations", "umrah", "visas", "hotels", "transport",
  "ticketing", "groupTickets", "tours"];
/** Sales and the desks that sell: whoever sees invoices by default. */
const SELLING = ["sales", "umrah", "visas", "hotels", "ticketing",
  "groupTickets", "tours"];
const EVERYBODY = ["*"];

/**
 * One option.
 *   department  the heading it stands under
 *   words       what the CEO reads
 *   keys        what a tick writes on the record
 *   sensitive   money, costs, profit, or everybody's records
 *   usual       the departments that have it without a special tick
 *   fallback    a record saved before the module: any of these old keys
 *               gives it; ["*"] everybody, [] nobody
 *   fallbackIn  and only in one of these departments
 *   desk        the Accounts desk has it without a tick
 *   manager     carried by the Admin (Manager) role: true, false, or
 *               "accounts" (only a Manager who works in Accounts)
 *   ceo         of the CEO's own group: nobody opens it for himself
 *               through somebody else's password (functions/staff-login.js)
 */
const option = (id, department, words, usual, more = {}) => Object.freeze({
  id, department, words, keys: [id], sensitive: false, usual, fallback: [],
  isNew: false, desk: false, manager: true, ceo: false, ...more });
const fresh = (id, department, words, usual, more) =>
  option(id, department, words, usual, { isNew: true, ...more });
const cost = (action, words) => option(`costs.${action}`, "accounts", words,
  ["accounts"], { keys: [`costAccess.${action}`], cost: action,
    sensitive: true, manager: false, ceo: true });

const OPTIONS = Object.freeze([
  // ── New with the module (build brief D4) ─────────────────────────
  fresh("statements.agent", "accounts", "Agent statements", SELLING,
    { fallback: ["invoices.view"], desk: true }),
  fresh("statements.customer", "accounts", "Customer statements", SELLING,
    { fallback: ["invoices.view"], desk: true }),
  fresh("statements.vendor", "accounts", "Vendor statements", [],
    { desk: true, sensitive: true, manager: false, ceo: true }),
  fresh("statements.every", "accounts",
    "Statements of every account, not only the person's own", [],
    { desk: true, sensitive: true, ceo: true }),
  // `accounts.post` without the desk (the old "Finance Officer" list) may
  // hand in a payment and import names today, so it still may.
  fresh("receipts.submit", "accounts",
    "Receive a payment (Accounts checks and posts it)", SELLING,
    { fallback: ["invoices.create", "invoices.edit", "accounts.post"],
      desk: true }),
  // Transport and Group Tickets have no `bookings.update` by default and
  // so do not import names today: they are not in the usual either.
  fresh("posting.names", "accounts", "Import names (Posting Center)",
    ["sales", "operations", "umrah", "visas", "hotels", "ticketing", "tours"],
    { fallback: ["bookings.update", "accounts.post"], desk: true }),
  fresh("posting.post", "accounts", "Post service sheets to accounts", [],
    { desk: true, sensitive: true, ceo: true }),
  // Accounts' alone (owner, night of 23 Dec); the CEO may give it to one
  // person. What each invoice still owes stands on its own row.
  fresh("invoices.totals", "accounts",
    "Totals of my invoices (Outstanding, Collected)", [],
    { desk: true, manager: false }),
  fresh("boards.hotels", "operations", "Hotel check-ins", OPERATIONS,
    { fallback: ["bookings.view"], fallbackIn: OPERATIONS }),
  fresh("boards.transport", "operations", "Transport dispatch", OPERATIONS,
    { fallback: ["bookings.view"], fallbackIn: OPERATIONS }),
  // Shown today to the visa desk and Accounts, and answered by the server
  // to those of them who see bookings or post.
  fresh("visas.travel", "operations", "Visa Travel Tracking",
    ["operations", "visas", "accounts"],
    { fallback: ["bookings.view", "bookings.update", "accounts.post"],
      fallbackIn: ["visas", "accounts"] }),
  fresh("reports.view", "all", "Reports", EVERYBODY, { fallback: EVERYBODY }),
  fresh("documents.view", "all", "Documents", EVERYBODY,
    { fallback: EVERYBODY }),

  // ── The keys the server already asked for ────────────────────────
  option("rates.view", "sales", "Service Catalogue",
    [...SELLING, "transport", "operations", "digitalMarketing", "accounts"]),
  option("rates.add", "sales", "Add rates", ["digitalMarketing"]),
  option("rates.edit", "sales", "Change rates", ["digitalMarketing"]),
  option("rates.upload", "sales", "Upload rate files and pictures",
    ["digitalMarketing"]),
  option("rates.submit", "sales", "Send rates for approval", []),
  option("rates.approve", "sales", "Approve rates", []),
  option("rates.publish", "sales", "Publish rates", ["digitalMarketing"]),
  option("rates.archive", "sales", "Archive rates", ["digitalMarketing"]),
  option("rates.manage", "digitalMarketing", "Service Rate Management", [],
    { sensitive: true }),
  option("crm.view", "sales", "Website Leads",
    [...SELLING, "transport", "accounts"]),
  option("crm.edit", "sales", "Take and work leads",
    [...SELLING, "transport"]),
  option("leads.manage", "sales", "Every lead, whoever holds it", [],
    { sensitive: true }),
  option("quotations.view", "sales", "Quotations",
    [...SELLING, "operations", "accounts"]),
  option("quotations.manage", "sales", "Make and send quotations", SELLING),
  option("bookings.view", "operations", "Booking CRM",
    [...SELLING, "transport", "operations"]),
  option("bookings.update", "operations", "Make and change bookings",
    ["sales", "operations", "umrah", "visas", "hotels", "ticketing",
      "tours"]),
  // The key of old: the name goes into the one Vendor Master.
  option("bookings.vendor", "operations", "Add a new vendor's name",
    ["operations", "hotels"], { keys: ["procurement.vendors"] }),
  option("vouchers.issue", "operations", "Issue service vouchers", []),
  option("invoices.view", "sales", "Invoices & Receipts",
    [...SELLING, "accounts"]),
  option("invoices.create", "sales", "Post an invoice",
    [...SELLING, "accounts"]),
  option("invoices.edit", "sales", "Change invoices", ["sales", "accounts"]),
  option("invoices.print", "sales", "Print and send invoices",
    [...SELLING, "accounts"]),
  option("sheets.sync", "digitalMarketing", "Sync Google Sheets", []),
  option("sheets.manage", "digitalMarketing", "Connect Google Sheets", []),
  option("users.view", "admin", "See the users", ["hr"]),
  option("users.create", "admin", "Open a login for a new user", ["hr"]),
  option("users.resetPassword", "admin", "Set a login's password", ["hr"]),
  option("accounts.desk", "accounts", "Accounts desk", ["accounts"],
    { sensitive: true, manager: false, ceo: true }),
  option("accounts.view", "accounts", "Read the finance lists", ["accounts"],
    { sensitive: true }),
  option("accounts.post", "accounts", "Post vouchers and receipts",
    ["accounts"], { sensitive: true, ceo: true }),
  option("accounts.reports", "accounts", "Financial reports", ["accounts"],
    { sensitive: true, manager: "accounts" }),
  option("accounts.costing", "accounts", "Purchase costs, all of them",
    ["accounts"], { sensitive: true, manager: "accounts", ceo: true }),
  option("accounts.profit", "accounts", "Profit", [],
    { sensitive: true, manager: false, ceo: true }),
  cost("add", "Purchase costs: enter"),
  cost("view", "Purchase costs: see"),
  cost("edit", "Purchase costs: change"),
  cost("approve", "Purchase costs: approve"),
  cost("post", "Purchase costs: post to the vendor's account"),
]);

/**
 * Keys the server still asks for that the module does not offer: the
 * archived Procurement Desk, the bell, the owner's own, and two that no
 * screen ever wrote (the currency report, the reports). A record that
 * carries one keeps it at every save.
 */
const KEPT_KEYS = Object.freeze(["procurement.view", "procurement.manage",
  "notifications.view", "users.manage", "fx.manage", "finance.view"]);

const BY_ID = new Map(OPTIONS.map((o) => [o.id, o]));
const permsOf = (staff) => (staff && staff.perms) || {};

/** Has the module saved this record: what is not ticked is not given. */
const isMarked = (staff) => permsOf(staff)[MARK] === true;

/** Accounts by department, or by the CEO's grant to one person. */
const isAccounts = (staff) => !!staff && (staff.department === "accounts" ||
  permsOf(staff)["accounts.desk"] === true);

/**
 * Every department this login works in, the main one first. A further
 * one is `dept.<id>` on a record the module saved; Accounts comes in
 * through `accounts.desk` and never through `dept.accounts`.
 */
function departmentsOf(staff) {
  const perms = permsOf(staff);
  const main = String((staff || {}).department || "");
  const out = main ? [main] : [];
  if (isMarked(staff)) {
    for (const { id } of DEPARTMENTS) {
      if (id !== "accounts" && perms[`dept.${id}`] === true &&
          !out.includes(id)) out.push(id);
    }
  }
  if (perms["accounts.desk"] === true && !out.includes("accounts")) {
    out.push("accounts");
  }
  return out;
}
const worksIn = (staff, id) => departmentsOf(staff).includes(id);
const worksInAny = (staff, ids) =>
  departmentsOf(staff).some((d) => ids.includes(d));
/** At least one department, and none outside [ids]. */
const worksOnlyIn = (staff, ids) => {
  const all = departmentsOf(staff);
  return all.length > 0 && all.every((d) => ids.includes(d));
};

/** The service sheet each desk works on, in the order they are shown. */
const DESK_SERVICE = { visas: "visa", ticketing: "ticket", hotels: "hotel",
  transport: "transport", umrah: "umrah", tours: "tour" };
const SERVICES = Object.freeze(Object.values(DESK_SERVICE));

/**
 * The service sheets these departments open with option [id]: a desk its
 * own, several desks theirs; null is all of them. All is for a department
 * without a sheet that has the option by itself (Sales and Operations;
 * Group Tickets for the traveller register) and for a login none of whose
 * departments has a sheet. Beside a desk that has one, a department which
 * alone would not come in at all (HR, the Website) opens nothing.
 */
const deskServices = (departments, id) => {
  const own = SERVICES.filter((s) =>
    departments.some((d) => DESK_SERVICE[d] === s));
  const all = departments.some((d) => d === "accounts" ||
    (!DESK_SERVICE[d] && BY_ID.get(id).usual.includes(d)));
  return all || !own.length ? null : own;
};

/** The service sheets open to a login; Accounts and the Admin: all. */
const servicesOf = (staff) =>
  (isAccounts(staff) || (staff || {}).role === "systemAdmin"
    ? null : deskServices(departmentsOf(staff), "posting.names")) ||
  [...SERVICES];

/**
 * What the departments of a login give on one quotation. An Operations
 * desk opens everybody's; whoever sells opens his own ([own]), reads its
 * total and raises its invoice. A login in both has both, each on its own
 * quotations: Sales lends nothing to a colleague's quotation the desk
 * opens, and HR or the Website beside a desk lend nothing at all.
 *   sells     the total, and the button that raises the invoice
 *   total     what the customer pays: not an Operations figure, unless the
 *             desk reads invoices ([invoices]: the login does)
 *   confirms  turns it into an invoice, where the login may make one: a
 *             selling desk every quotation, Sales its own, Operations none
 */
function onQuotation(departments, { own, invoices }) {
  const desk = (d) => OPERATIONS.includes(d);
  const atDesk = departments.some(desk);
  const all = departments.filter((d) => !atDesk || desk(d) || d === "sales");
  // An option counts where it belongs; given by hand, in all of them.
  const withOption = (id) => {
    const by = all.filter((d) => BY_ID.get(id).usual.includes(d));
    return by.length ? by : all;
  };
  const sells = own && (!atDesk || all.includes("sales"));
  return { sells,
    total: sells || (invoices && withOption("invoices.view").some(desk)),
    confirms: !all.length || withOption("invoices.create")
      .some((d) => d !== "operations" && (own || desk(d))) };
}

/**
 * Purchase costs have their own switches on the record (`costAccess`),
 * set by the CEO through a route that keeps who changed them. Accounts
 * and the old `accounts.costing` tick hold all five, unless the CEO
 * switched them one by one.
 */
function holdsCost(staff, action) {
  const own = staff.costAccess || {};
  if (own[action] === true) return true;
  return own.custom !== true && (isAccounts(staff) ||
    permsOf(staff)["accounts.costing"] === true);
}

const inDepartments = (staff, ids) => ids.includes("*") ||
  ids.includes(String(staff.department || ""));

/**
 * Does this login hold option [id]? [owner]: the caller has already
 * recognised a listed owner login.
 */
function holds(staff, id, { owner = false } = {}) {
  const o = BY_ID.get(id);
  if (!o) return false;
  if (owner === true) return true;
  if (!staff || staff.enabled !== true) return false;
  if (o.cost) return holdsCost(staff, o.cost);
  const perms = permsOf(staff);
  const accounts = isAccounts(staff);
  if (id === "accounts.desk") return accounts;
  if (o.keys.some((k) => perms[k] === true)) return true;
  if (o.desk && accounts) return true;
  if (o.isNew && (isMarked(staff) || perms[id] === false)) return false;
  if (staff.role === "systemAdmin") {
    return o.manager === true || (o.manager === "accounts" && accounts);
  }
  if (Object.keys(perms).length === 0) return inDepartments(staff, o.usual);
  if (o.fallbackIn && !worksInAny(staff, o.fallbackIn)) return false;
  return o.fallback.includes("*") || o.fallback.some((k) => perms[k] === true);
}

/** One of the options of D4, which only [holds] may answer. */
const isNew = (id) => !!(BY_ID.get(id) || {}).isNew;

/** An option in a sentence: its words up to the explanation, in quotes. */
const nameOf = (id) => {
  const words = (BY_ID.get(id) || { words: "this" }).words;
  return `"${words.split(/ \(|, (?:not|all) |: /)[0]}"`;
};

/** What a person reads when an option is missing: words, never a key. */
const refusal = (ids) => "Your login does not have " +
  `${[].concat(ids).map(nameOf).join(" or ")}. The CEO can give it in ` +
  "User Management.";

/**
 * What login [other] opens of the CEO's own group that [staff] does not:
 * the names, each once. Asked before one sets a password for the other,
 * so a suspended login counts as open. The Accounts desk stands for all
 * it carries, and whoever holds the five cost switches holds the costs.
 */
function beyond(staff, other) {
  const o = { ...other, enabled: true };
  if (isAccounts(o) && !isAccounts(staff)) return [nameOf("accounts.desk")];
  const costs = OPTIONS.filter((x) => x.cost).every((x) => holds(staff, x.id));
  return [...new Set(OPTIONS.filter((x) => x.ceo && holds(o, x.id) &&
    !holds(staff, x.id) && !(costs && x.id === "accounts.costing"))
    .map((x) => nameOf(x.id)))];
}

module.exports = { MARK, DEPARTMENTS, GROUPS, OPTIONS, KEPT_KEYS, OPERATIONS,
  SELLING, isNew, isMarked, isAccounts, departmentsOf, worksIn, worksInAny,
  worksOnlyIn, SERVICES, deskServices, servicesOf, onQuotation, holds, nameOf,
  refusal, beyond };
