/**
 * Who is a sale agent, and whom a selling entry is credited to.
 *
 * The owner's request of 19 Dec 2026: an invoice that an Accounts &
 * Finance login raises or posts must not count in Sales performance
 * under that login. Accounts is not a sales team; Sales performance
 * belongs to the sale agents, and every selling entry names one.
 *
 * The console's copy of these rules is lib/data/sale_agent.dart. The
 * two lists of selling desks must stay the same.
 *
 * Fields (D1): an invoice or booking carries `saleAgent` (a staff
 * address in lower case; '' is the office's own sale, "No sale agent
 * (office sale)"; absent on documents made before it) and `enteredBy`
 * (the login that typed or posted it). `createdBy` is the sale agent
 * when one is chosen, otherwise the login.
 */
"use strict";

const { SUPER_ADMINS } = require("./staff-scope.js");

/** The desks whose staff sell (owner, 19 Dec 2026). The CEO office,
 * Accounts & Finance, Operations, Website & Digital Content, HR and a
 * missing or unknown department are not. Kept in step with
 * kSaleAgentDepartmentIds in lib/data/sale_agent.dart. */
const SALE_AGENT_DEPARTMENTS = Object.freeze([
  "sales", "umrah", "visas", "hotels", "ticketing", "groupTickets",
  "transport", "tours",
]);

const OFFICE_SALE_LABEL = "No sale agent (office sale)";
/** What a report shows for an invoice nobody is credited with (D4). */
const NOT_SET_LABEL = "Sale agent not set";

/** An address as the sale agent fields store it: trimmed, lower case. */
const normEmail = (v) => (typeof v === "string" ? v.trim().toLowerCase() : "");

const isOwner = (email) => {
  const e = normEmail(email);
  return !!e && SUPER_ADMINS.some((o) => normEmail(o) === e);
};

/**
 * Whether a `staff/{email}` document is a sale agent: enabled, and
 * filed under a selling desk by its stored department id (a missing or
 * unknown id is not read as Umrah here). Pass the address too when it
 * is known, so that an owner login is never one.
 */
function isSaleAgent(staffDoc, email) {
  if (!staffDoc || typeof staffDoc !== "object") return false;
  if (staffDoc.enabled !== true) return false;
  if (email != null && isOwner(email)) return false;
  return SALE_AGENT_DEPARTMENTS.includes(String(staffDoc.department || ""));
}

const NOT_A_SALE_AGENT = "The person chosen as sale agent is not a sale " +
  "agent. Only staff of a selling desk (Sales, Umrah, Visa, Hotels, " +
  "Ticketing, Group tickets, Transport, Tours) can be credited with a " +
  `sale. Choose a sale agent, or "${OFFICE_SALE_LABEL}".`;
const NOT_CHECKED = "The sale agent could not be checked just now. " +
  "Nothing was saved. Try again in a minute.";

/**
 * Whom an entry is credited to (D3). Always await it.
 *
 * - [asked] (what the screen sent): '' is the office sale and is
 *   allowed; a sale agent is taken; anyone else is refused with
 *   `{ error, status: 400 }` (plain words, no address in the text).
 * - [asked] missing (null or undefined, an older console): the first
 *   of [candidates] that is a sale agent today; by default [linked]
 *   (the sale agent the CEO linked to the agent or customer, or the
 *   quotation's maker), then [caller]. When none is, `saleAgent` is
 *   null: nobody chose and nobody applies, so the caller leaves the
 *   key out and the entry reads "Sale agent not set" (D4), where the
 *   CEO can set it. Never '' (that is an explicit office sale) and
 *   never a login that is not a sale agent.
 *
 * [staffOf](email) returns the `staff/{email}` document's data or null,
 * and may return a promise. A failed look-up of [asked] gives
 * `{ error, status: 503 }`; a failed look-up while falling back counts
 * as "not a sale agent".
 *
 * Returns `{ saleAgent }` (lower case, '' for the office sale, null for
 * "not set") or `{ error, status }`.
 */
async function pickSaleAgent({ asked, linked, caller, candidates,
  staffOf } = {}) {
  const lookUp = async (email) => {
    if (!email || !/@/.test(email) || typeof staffOf !== "function") {
      return { doc: null, failed: false };
    }
    try {
      return { doc: (await staffOf(email)) || null, failed: false };
    } catch (_) {
      return { doc: null, failed: true };
    }
  };
  if (asked !== undefined && asked !== null) {
    if (typeof asked !== "string") {
      return { error: NOT_A_SALE_AGENT, status: 400 };
    }
    const e = normEmail(asked);
    if (!e) return { saleAgent: "" };
    const got = await lookUp(e);
    if (got.failed) return { error: NOT_CHECKED, status: 503 };
    if (isSaleAgent(got.doc, e)) return { saleAgent: e };
    return { error: NOT_A_SALE_AGENT, status: 400 };
  }
  const hit = await firstSaleAgent(
    Array.isArray(candidates) ? candidates : [linked, caller], staffOf);
  return { saleAgent: hit.saleAgent };
}

/**
 * The first of [candidates] (addresses, in order) that is a sale agent
 * today: `{ saleAgent, index }`, or `{ saleAgent: null, index: -1 }`
 * when none is. A failed look-up counts as "not a sale agent".
 */
async function firstSaleAgent(candidates, staffOf) {
  const list = Array.isArray(candidates) ? candidates : [];
  for (let i = 0; i < list.length; i += 1) {
    const e = normEmail(list[i]);
    if (!e || !/@/.test(e) || typeof staffOf !== "function") continue;
    let doc = null;
    try {
      // eslint-disable-next-line no-await-in-loop
      doc = (await staffOf(e)) || null;
    } catch (_) {
      doc = null;
    }
    if (isSaleAgent(doc, e)) return { saleAgent: e, index: i };
  }
  return { saleAgent: null, index: -1 };
}

/**
 * May the login [email] (its `staff` document [staffDoc], null for an
 * owner login) choose whom an entry counts for? The CEO office, a
 * system admin, and everyone who is not a sale agent may. A sale agent
 * is locked to themselves (D3). Same rule as mayChooseSaleAgent in
 * lib/data/sale_agent.dart.
 */
function mayChooseSaleAgent(staffDoc, email) {
  if (isOwner(email)) return true;
  const d = staffDoc && typeof staffDoc === "object" ? staffDoc : {};
  if (d.department === "super" || d.role === "systemAdmin") return true;
  return !isSaleAgent(staffDoc, email);
}

/**
 * The sale agents among staff documents, each once, sorted by name then
 * address: `[{ email, name }]`, what a Sale agent box lists. Takes an
 * array of `{ email | id, ...data }` (for example
 * `snap.docs.map((d) => ({ id: d.id, ...d.data() }))`) or an object
 * keyed by address. A nameless record is named by its address, as the
 * console names it.
 */
function saleAgentsOf(staff) {
  const rows = Array.isArray(staff) ? staff
    : Object.entries(staff || {}).map(([id, d]) => ({ id, ...(d || {}) }));
  const seen = new Set();
  const out = [];
  for (const s of rows) {
    const email = normEmail((s || {}).email || (s || {}).id);
    if (!email || seen.has(email) || !isSaleAgent(s, email)) continue;
    seen.add(email);
    const name = typeof s.name === "string" && s.name.trim() ? s.name.trim()
      : email;
    out.push({ email, name });
  }
  return out.sort((a, b) => a.name.toLowerCase().localeCompare(
    b.name.toLowerCase()) || a.email.localeCompare(b.email));
}

/**
 * Whom Sales performance credits with an invoice (D4): its `saleAgent`
 * when the key is present ('' = nobody); on an older invoice, its
 * `createdBy` only if that person is a sale agent today, else ''.
 * [staffByEmail] is an object or Map of `staff` documents keyed by
 * address in lower case. Nothing is written to the invoice.
 */
function effectiveSaleAgent(invoice, staffByEmail) {
  const inv = invoice || {};
  if (Object.prototype.hasOwnProperty.call(inv, "saleAgent") &&
      typeof inv.saleAgent === "string") {
    return normEmail(inv.saleAgent);
  }
  const by = normEmail(inv.createdBy);
  if (!by) return "";
  const get = (k) => (staffByEmail instanceof Map ? staffByEmail.get(k)
    : (staffByEmail || {})[k]);
  return isSaleAgent(get(by), by) ? by : "";
}

/**
 * How a report names whom an invoice counts for: the sale agent's
 * address by the rule above (D4 for older invoices), OFFICE_SALE_LABEL
 * when the invoice was saved as the office's own sale, NOT_SET_LABEL
 * when nobody is credited (an older invoice its maker raised without
 * being a sale agent, or one saved before anybody chose).
 */
function saleAgentLabel(invoice, staffByEmail) {
  const e = effectiveSaleAgent(invoice, staffByEmail);
  if (e) return e;
  const inv = invoice || {};
  return typeof inv.saleAgent === "string" ? OFFICE_SALE_LABEL
    : NOT_SET_LABEL;
}

/**
 * `staff` documents keyed by address in lower case, from an array of
 * `{ id | email, ...data }`: what effectiveSaleAgent looks people up in.
 */
function staffByEmailOf(docs) {
  const out = {};
  for (const s of Array.isArray(docs) ? docs : []) {
    const e = normEmail((s || {}).email || (s || {}).id);
    if (e) out[e] = s;
  }
  return out;
}

module.exports = {
  SALE_AGENT_DEPARTMENTS,
  OFFICE_SALE_LABEL,
  NOT_SET_LABEL,
  normEmail,
  isSaleAgent,
  mayChooseSaleAgent,
  pickSaleAgent,
  firstSaleAgent,
  saleAgentsOf,
  effectiveSaleAgent,
  saleAgentLabel,
  staffByEmailOf,
};
