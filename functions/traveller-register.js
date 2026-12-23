/**
 * The one Traveller Register: every traveller the company holds, from
 * the saved traveller lists (`accountTravellers`) and from the sheets
 * imported in Posting Center (`postingRows`), one line a person.
 *
 * A person is one register key: `P:<passport>` for anyone with a
 * passport; without one, `R:<postingRows id>` for a sheet row and
 * `L:<accountTravellers id>` for a saved-list record, so two people
 * with the same name are never merged and a key never changes when a
 * row is allocated. The key groups the person's records (`row:<id>`,
 * `list:<id>`): the existing documents, never a copy.
 *
 * Every status is worked out when it is read, from what is stored: the
 * link on the record, the invoice, the sale in the ledger and the
 * release history. Nothing here is stored, so old records read in the
 * same seven words and nothing is migrated.
 */
"use strict";

const text = (v, n = 120) => String(v == null ? "" : v).trim().slice(0, n);
// How long a link may wait for its invoice to be saved (the same as
// traveller-allocation.js).
const GRACE_MS = 3 * 60 * 1000;
const passportOf = (v) => text(v, 40).toUpperCase().replace(/[^A-Z0-9]/g, "");

/** The owner's seven words, lowest first. */
const IMPORTED = "Imported";
const UNPOSTED = "Unposted";
const RELEASED = "Cancelled or Reversed";
const DRAFT = "Selected in Draft";
const ALLOCATED = "Allocated to Invoice";
const POSTED_AGENT = "Posted to Agent";
const POSTED_CUSTOMER = "Posted to B2C Customer";
const STATES = [IMPORTED, UNPOSTED, RELEASED, DRAFT, ALLOCATED,
  POSTED_AGENT, POSTED_CUSTOMER];
const RANK = { [IMPORTED]: 0, [UNPOSTED]: 1, [RELEASED]: 2, [DRAFT]: 3,
  [ALLOCATED]: 4, [POSTED_AGENT]: 5, [POSTED_CUSTOMER]: 5 };
/** The states in which an invoice or a booking holds the record. */
const HOLDING = [DRAFT, ALLOCATED, POSTED_AGENT, POSTED_CUSTOMER];

/**
 * The register key of a record: its passport, else the record itself
 * ([ref] is `row:<id>` or `list:<id>`); "" when it has neither.
 */
function keyOf(passport, ref) {
  const p = passportOf(passport);
  if (p) return `P:${p}`;
  const r = text(ref, 120);
  if (r.startsWith("row:") && r.length > 4) return `R:${r.slice(4)}`;
  if (r.startsWith("list:") && r.length > 5) return `L:${r.slice(5)}`;
  return "";
}

/** The key the register gave before 19 Dec 2026 (name and account). */
function legacyKeyOf(passport, name, account) {
  const p = passportOf(passport);
  return p ? `P:${p}`
    : `N:${text(name).toLowerCase()}|${text(account).toLowerCase()}`;
}

const SERVICE_KEYS = ["visa", "ticket", "hotel", "transport", "umrah", "tour"];
// An invoice's department as the service it bills (the console's
// kServiceOfInvoiceDept, imported_traveller_picker.dart).
const DEPT_SERVICE = { visas: "visa", ticketing: "ticket",
  groupTickets: "ticket", hotels: "hotel", transport: "transport",
  umrah: "umrah", tours: "tour", sales: "other" };

/**
 * visa, ticket, hotel, transport, umrah, tour or other, from a Posting
 * Center service ("visa"), an invoice department ("visas") or a label
 * ("Air ticket", "Umrah & Hajj"); "" for nothing.
 */
function serviceKeyOf(x) {
  const raw = text(x, 80);
  if (!raw) return "";
  if (SERVICE_KEYS.includes(raw)) return raw;
  if (DEPT_SERVICE[raw]) return DEPT_SERVICE[raw];
  const t = raw.toLowerCase().replace(/[^a-z]+/g, " ").trim();
  if (SERVICE_KEYS.includes(t)) return t;
  if (/^visas?\b/.test(t)) return "visa";
  if (/^(air )?tickets?\b|^ticketing\b|^group tickets?\b|^flights?\b|^airline/
    .test(t)) return "ticket";
  if (/^hotels?\b/.test(t)) return "hotel";
  if (/^transport/.test(t)) return "transport";
  if (/^(umrah|hajj)\b/.test(t)) return "umrah";
  if (/^tours?\b/.test(t)) return "tour";
  return "other";
}

const get = (m, k) => (m == null || !k ? undefined
  : m instanceof Map ? m.get(k) : m[k]);

/** A sheet row's link ({...}) or null: Posting Center or the editor. */
function rowLink(r) {
  const p = r.posting;
  if (!p || !text(p.invoice)) return null;
  const via = p.via === "invoice" ? "invoice" : "posting";
  return { invoice: text(p.invoice, 80), via,
    reserved: via === "invoice" && !!p.reserved,
    account: p.account === "customer" ? "customer"
      : p.account === "agent" ? "agent" : "",
    ref: text(p.ref, 60), txn: text(p.txn, 80), at: text(p.at, 30),
    by: text(p.byName || p.by, 80), booking: "",
    partyId: text(p.partyId, 80), partyName: text(p.partyName),
    reason: reasonOf(p) };
}

/**
 * The reason kept on a link: Accounts letting the person stand on a
 * second live invoice for the same service (owner decision D1).
 */
const reasonOf = (p) => {
  const allowed = p.allowed && text(p.allowed.reason, 300);
  return allowed ? `Allowed on a second invoice: ${allowed}`
    : text(p.reason, 300);
};

/**
 * The service a saved-list entry holds the traveller for. A booking tag
 * added to the booking itself (no component: "Add from traveller list",
 * service "Traveller list") names no service, so it holds none ("") and
 * stands in nobody's way; the booking's own invoice still takes it over
 * (owner decision D3).
 */
function holdKeyOf(p) {
  if (!p) return "";
  const k = text(p.serviceKey, 20) || serviceKeyOf(p.service);
  if (p.via !== "invoice" && !text(p.componentId, 60) &&
      (!k || k === "other")) return "";
  return k;
}

/** A saved-list record's links and booking tags, one per entry. */
function listLinks(t) {
  return (Array.isArray(t.posted) ? t.posted : [])
    .filter((p) => p && (text(p.invoice) || text(p.booking)))
    .map((p) => {
      const via = p.via === "invoice" ? "invoice" : "booking";
      return { invoice: text(p.invoice, 80), via,
        reserved: via === "invoice" && !!p.reserved, account: "",
        ref: "", txn: "", at: text(p.at, 30), by: text(p.byName || p.by, 80),
        booking: text(p.booking, 80), service: text(p.service, 40),
        serviceKey: holdKeyOf(p),
        partyId: "", partyName: text(p.partyName), reason: reasonOf(p) };
    });
}

const live = (sale) => !!sale && sale.voided !== true;
const partyTypeOf = (inv, link, sale, accounts) => {
  if (inv && inv.partyType) return inv.partyType === "b2b" ? "agent" : "customer";
  if (link.account) return link.account;
  const p = sale && get(accounts, sale.partyId);
  return p && p.type === "customer" ? "customer" : "agent";
};

/**
 * The status of one link: a sheet row's `posting`, or one entry of a
 * saved-list record's `posted[]`.
 *
 *   [invoice] the invoice document the link names, or null when none
 *             was found.
 *   [sale]    the sale entry for that number ({id, date, partyId,
 *             voided}), null when the ledger has none, or undefined
 *             when the ledger was not looked up (Posting Center's rows
 *             list): then the stored facts stand in for it (a Posting
 *             Center posting writes its sale with the row; an invoice
 *             carries its own ledger flags).
 *   [more]    { booking: the booking document of a booking tag,
 *               accounts: party id -> party,
 *               now: the time it is (ms); given, a hold the server
 *                 itself treats as dead reads as freed, as
 *                 traveller-allocation.js dead() decides,
 *               held: the invoice numbers with a discount request
 *                 open or approved (a Set),
 *               ref: the record's own ref (`row:…` / `list:…`) }
 *
 * Posted needs a live link to an invoice that is not cancelled and a
 * live sale in the ledger; Agent or B2C Customer comes from the
 * invoice. A held link `live: true`; `live: false` is history (the
 * invoice was cancelled, the booking cancelled, the sale voided).
 */
function travellerState(link, invoice, sale, more = {}) {
  const inv = invoice || null;
  const accounts = more.accounts || {};
  const out = { live: true, state: DRAFT, invoice: link.invoice || "",
    booking: link.booking || "", partyId: link.partyId || "", partyName: "",
    partyType: "", postedAt: "", postingRef: "", reason: link.reason || "",
    at: link.at || "", by: link.by || "" };
  if (link.via === "booking") {
    const b = more.booking;
    if (b && String(b.stage || "") === "cancelled") {
      return { ...out, live: false, state: RELEASED, invoice: "",
        reason: "Booking cancelled",
        at: text(b.cancelledAt || b.updatedAt, 30) || out.at };
    }
    // Held for the booking (owner decision D3); its own invoice, once
    // it is in the ledger, says how far it has got.
    if (!link.invoice) return { ...out, invoice: "" };
    const byInvoice = travellerState({ ...link, via: "invoice" }, inv, sale,
      { ...more, now: undefined });
    return byInvoice.live && byInvoice.state !== DRAFT
      ? { ...byInvoice, booking: out.booking }
      : { ...out, invoice: "", reason: "" };
  }
  const posted = () => {
    const type = partyTypeOf(inv, link, sale, accounts);
    const party = sale && get(accounts, sale.partyId);
    return { ...out,
      state: type === "customer" ? POSTED_CUSTOMER : POSTED_AGENT,
      partyType: type,
      partyId: text(sale && sale.partyId, 80) || (type === "agent"
        ? text((inv || {}).agentId, 80) : "") || out.partyId,
      partyName: text((party || {}).name) || link.partyName ||
        text((inv || {}).customerName),
      postedAt: text(sale ? sale.date || sale.createdAt : "", 30) || out.at,
      // A Posting Center posting's own reference (MF-PST-…); an invoice
      // posted from the editor is quoted by its number, already shown.
      postingRef: link.ref || text((inv || {}).postingRef, 60) };
  };
  if (inv && inv.status === "cancelled") {
    if (link.via === "posting") {
      // Owner decision D4: a Posting Center invoice is corrected only by
      // the reversal there, which voids its sale and frees the rows.
      // Cancelled elsewhere, the row is still held, and the ledger says
      // whether the agent is still charged.
      const why = "Cancelled in Invoices & Receipts: reverse it in " +
        "Posting Center";
      if (live(sale) || sale === undefined) return { ...posted(), reason: why };
      return { ...out, state: ALLOCATED, reason: why,
        partyName: text(inv.customerName) || link.partyName,
        partyType: partyTypeOf(inv, link, null, accounts) };
    }
    return { ...out, live: false, state: RELEASED,
      reason: text(inv.cancelReason, 300) || "Invoice cancelled",
      at: text(inv.cancelledAt, 30) || out.at,
      by: text(inv.cancelledBy, 80) || out.by,
      partyName: text(inv.customerName), partyType: partyTypeOf(inv, link,
        null, accounts) };
  }
  // A hold the server frees at the next save or sweep is not shown as
  // held (traveller-allocation.js dead(): the same rule).
  if (more.now !== undefined && link.via === "invoice") {
    const old = more.now - (Date.parse(link.at) || 0) > GRACE_MS;
    if (link.reserved) {
      const open = !!more.held && more.held.has(link.invoice);
      const items = inv && Array.isArray(inv.items) ? inv.items : [];
      const on = !!more.ref && items.some((i) => i && (i.rowId === more.ref ||
        (Array.isArray(i.travellers) &&
          i.travellers.some((t) => t && t.ref === more.ref))));
      if (!open && !on && old) {
        return { ...out, live: false, state: RELEASED,
          reason: "Discount not approved", at: link.at };
      }
    } else if (!inv && old) {
      return { ...out, live: false, state: RELEASED,
        reason: "Invoice never saved", at: link.at };
    }
  }
  if (link.reserved) {
    return { ...out, reason: out.reason || "Waiting for discount approval",
      partyName: text((inv || {}).customerName) || link.partyName,
      partyType: link.account };
  }
  if (live(sale)) return posted();
  if (sale === undefined) {
    // The ledger was not read here. A Posting Center posting writes its
    // sale with the row and only the reversal voids it (and clears the
    // row); an invoice saved from the editor carries its ledger flags.
    if (link.via === "posting") return posted();
    if (inv && (inv.kind || "invoice") === "invoice" &&
        (inv.ledgerPostedAt || inv.ledgerPending !== true)) {
      return posted();
    }
  }
  if (!inv) {
    if (sale && sale.voided === true) {
      return { ...out, live: false, state: RELEASED,
        reason: text(sale.voidReason, 300) || "Sale entry voided",
        at: text(sale.voidedAt, 30) || out.at };
    }
    return { ...out, reason: out.reason || "Invoice not saved yet",
      partyName: link.partyName, partyType: link.account };
  }
  const type = partyTypeOf(inv, link, null, accounts);
  return { ...out, state: ALLOCATED,
    partyName: text(inv.customerName) || link.partyName,
    partyType: type,
    partyId: (type === "agent" ? text(inv.agentId, 80) : "") || out.partyId,
    reason: out.reason || (sale && sale.voided === true
      ? "Sale entry voided" : text(inv.ledgerError, 300)) };
}

/** The newest of the release entries given (by `at`), or null. */
const newest = (list) => list.filter(Boolean).reduce((a, b) =>
  (!a || String(b.at || "") >= String(a.at || "") ? b : a), null);

const releaseOf = (x) => ({ invoice: text(x.invoice, 80),
  booking: text(x.booking, 80), reason: text(x.reason, 300),
  at: text(x.at, 30), by: text(x.byName || x.by, 80),
  service: text(x.service, 40), serviceKey: text(x.serviceKey, 20) });

/**
 * The status of one sheet row (one rule for the register and Posting
 * Center): its link's while the link holds; else Cancelled or Reversed
 * when the newest step was a release or reversal (and it was not
 * allocated again since); else Unposted with an account, Imported
 * without. [invoice], [sale], [more] as for travellerState.
 */
function rowState(r, invoice, sale, more = {}) {
  const link = rowLink(r);
  const s = link ? travellerState(link, invoice || null, sale, more) : null;
  if (s && s.live) return s;
  const last = newest([
    ...(Array.isArray(r.reversals) ? r.reversals : []).map(releaseOf),
    s ? releaseOf(s) : null]);
  const free = { live: false, invoice: "", booking: "", partyName: "",
    partyType: "", postedAt: "", postingRef: "", reason: "", by: "" };
  if (last && !(r.allocatedAt && String(r.allocatedAt) > last.at)) {
    return { ...free, state: RELEASED, invoice: last.invoice,
      booking: last.booking, reason: last.reason, at: last.at, by: last.by };
  }
  return { ...free, state: r.agentId || text(r.customer) ? UNPOSTED : IMPORTED,
    at: text(r.allocatedAt || r.importedAt, 30) };
}

/**
 * The register, one line a person.
 *   [listed]   accountTravellers documents, each with its `id`
 *   [rows]     postingRows documents, each with its `id`
 *   [accounts] party id -> party ({name, type, code})
 *   [labels]   Posting Center service -> label
 *   [invoices] number -> invoice document (Map or object); a number
 *              not in it has no saved invoice
 *   [sales]    number -> its sale entry (Map or object), or undefined
 *              when the ledger was not read
 *   [bookings] booking id -> booking document, for booking tags
 * A document without an `id` still reads (as before 19 Dec), keyed on
 * passport, else name and account.
 */
function buildRegister({ listed = [], accounts = {}, rows = [], labels = {},
  invoices, sales, bookings, now, held } = {}) {
  const out = new Map();
  const add = (list, v) => { if (v && !list.includes(v)) list.push(v); };
  const saleOf = (n) => (sales === undefined ? undefined
    : get(sales, n) || null);
  const stateOf = (link, ref) => travellerState(link,
    get(invoices, link.invoice) || null, saleOf(link.invoice), { accounts,
      booking: get(bookings, link.booking), now, held, ref });
  const put = (key, base, rec, link) => {
    const cur = out.get(key) || { key, name: "", passportNumber: "",
      passportExpiry: "", dateOfBirth: "", nationality: "", account: "",
      accountType: "", services: [], batches: [], invoices: [],
      bookings: [], status: IMPORTED, warning: "", addedAt: "",
      sources: [], records: [] };
    for (const f of ["name", "passportNumber", "passportExpiry",
      "dateOfBirth", "nationality", "account", "accountType"]) {
      if (!cur[f] && base[f]) cur[f] = base[f];
    }
    if (base.addedAt && (!cur.addedAt || base.addedAt < cur.addedAt)) {
      cur.addedAt = base.addedAt;
    }
    add(cur.services, rec.service);
    add(cur.batches, link.batch);
    add(cur.sources, link.source);
    if (HOLDING.includes(rec.state)) {
      add(cur.invoices, rec.invoice);
      add(cur.bookings, rec.booking);
    }
    cur.records.push(rec);
    out.set(key, cur);
  };

  for (const t of listed) {
    const acc = get(accounts, t.accountId) || {};
    const base = { name: text(t.name), passportNumber: text(t.passportNumber, 40),
      passportExpiry: text(t.passportExpiry, 20),
      dateOfBirth: text(t.dateOfBirth, 20), nationality: text(t.nationality, 40),
      account: text(acc.name || t.accountName),
      accountType: acc.type || text(t.accountType, 20),
      addedAt: text(t.addedAt, 30) };
    if (!base.name) continue;
    const ref = t.id ? `list:${t.id}` : "";
    const key = keyOf(base.passportNumber, ref) ||
      legacyKeyOf(base.passportNumber, base.name, base.account);
    const rec0 = { ref, source: "list", service: "", serviceKey: "",
      importRef: "", file: text(t.source, 80), account: base.account,
      accountId: text(t.accountId, 80), accountType: base.accountType,
      // The list it is saved in, kept when an invoice files it under
      // the party it bills.
      listAccountId: text(t.accountId, 80),
      agentCode: base.accountType === "agent" ? text(acc.code, 40) : "",
      state: UNPOSTED, invoice: "", booking: "", partyName: "",
      partyType: "", postedAt: "", postingRef: "", reason: "",
      at: base.addedAt, by: "" };
    const from = { source: "Traveller list", batch: text(t.source, 80) };
    const held = [];
    const gone = (Array.isArray(t.released) ? t.released : []).map(releaseOf);
    for (const link of listLinks(t)) {
      const s = stateOf(link, ref);
      const rec = { ...rec0, service: link.service, serviceKey: link.serviceKey,
        ...pick(s) };
      // While an invoice holds it, the record is under the party that
      // invoice is made out to (agent or B2C customer), not under the
      // list it was saved in, as a sheet row is.
      if (s.live && s.invoice && (s.partyType === "agent" ||
          s.partyType === "customer")) {
        const party = s.partyId ? get(accounts, s.partyId) || {} : {};
        rec.account = s.partyName || text(party.name) || rec.account;
        rec.accountType = s.partyType;
        rec.accountId = text(s.partyId, 80);
        rec.agentCode = s.partyType === "agent" ? text(party.code, 40) : "";
      }
      if (s.live) held.push(rec);
      else gone.push({ ...releaseOf(s), service: link.service,
        serviceKey: link.serviceKey });
    }
    if (held.length) {
      for (const rec of held) put(key, base, rec, from);
      continue;
    }
    const last = newest(gone);
    put(key, base, last ? { ...rec0, service: last.service,
      serviceKey: last.serviceKey || serviceKeyOf(last.service),
      state: RELEASED, invoice: last.invoice, booking: last.booking,
      reason: last.reason, at: last.at, by: last.by } : rec0, from);
  }

  for (const r of rows) {
    if (r.state === "failed" || r.state === "rejected") continue;
    const f = r.fields || {};
    const link = rowLink(r);
    const s = rowState(r, link ? get(invoices, link.invoice) || null : null,
      link ? saleOf(link.invoice) : undefined,
      { accounts, booking: undefined, now, held,
        ref: r.id ? `row:${r.id}` : "" });
    const party = r.agentId ? get(accounts, r.agentId) || {} : null;
    // On an invoice made out to a customer, the row belongs to that
    // customer while the link holds; otherwise to whoever it was
    // allocated to (a customer's id when Posting Center posted it B2C).
    let account = "";
    let accountType = "";
    let accountId = "";
    if (link && link.via === "invoice" && link.account === "customer") {
      account = text(r.customer) || s.partyName;
      accountType = "customer";
    } else if (party) {
      account = text(r.agentName || party.name);
      accountType = party.type === "customer" ? "customer" : "agent";
      accountId = text(r.agentId, 80);
    } else if (text(r.customer)) {
      account = text(r.customer);
      accountType = "customer";
    }
    const base = { name: text(f.name || f.passenger || f.guest),
      passportNumber: text(f.passportNumber || f.passport, 40),
      passportExpiry: text(f.passportExpiry || f.expiry, 20),
      dateOfBirth: text(f.dateOfBirth || f.dob, 20),
      nationality: text(f.nationality, 40), account, accountType,
      addedAt: text(r.importedAt, 30) };
    if (!base.name) continue;
    const ref = r.id ? `row:${r.id}` : "";
    const key = keyOf(base.passportNumber, ref) ||
      legacyKeyOf(base.passportNumber, base.name, base.account);
    const rec = { ref, source: "sheet",
      service: get(labels, r.service) || text(r.service, 40),
      serviceKey: serviceKeyOf(r.service), importRef: text(r.batch, 60),
      // What the sheet sells it for, so a line made for this traveller
      // is priced as the sheet says (the invoice editor's own step).
      salePkr: Math.round((Number(f.salePkr) || 0) * 100) / 100,
      file: text(r.source, 80), account, accountId, accountType,
      agentCode: accountType === "agent" ? text((party || {}).code, 40) : "",
      ...pick(s) };
    put(key, base, rec, { source: "Imported sheet",
      batch: text(r.source || r.batch, 80) });
  }

  for (const t of out.values()) {
    const top = t.records.reduce((a, b) => (!a || RANK[b.state] > RANK[a.state]
      || (RANK[b.state] === RANK[a.state] &&
        String(b.postedAt || b.at) > String(a.postedAt || a.at)) ? b : a),
    null);
    if (top) {
      t.status = top.state;
      if (top.account) {
        t.account = top.account;
        t.accountType = top.accountType;
      }
    }
    t.warning = [...new Set(t.records.filter((x) => HOLDING.includes(x.state))
      .map(warningOf))].join("; ");
  }
  return [...out.values()].sort(byName);
}

const pick = (s) => ({ state: s.state, invoice: s.invoice,
  booking: s.booking, partyName: s.partyName, partyType: s.partyType,
  postedAt: s.postedAt, postingRef: s.postingRef, reason: s.reason,
  at: s.at, by: s.by });

/** "On MF-INV-12 for Al Noor Travels (Visa)" for a held record. */
function warningOf(rec) {
  const what = rec.service ? ` (${rec.service})` : "";
  const party = rec.partyName || rec.account;
  if (rec.invoice) {
    return `On ${rec.invoice}${party ? ` for ${party}` : ""}` +
      `${rec.state === DRAFT ? ", not saved yet" : ""}${what}`;
  }
  return rec.booking ? `On booking ${rec.booking}${what}` : "";
}

const byName = (a, b) => a.name.localeCompare(b.name) ||
  (a.key < b.key ? -1 : a.key > b.key ? 1 : 0);

/**
 * The lines that match: [q] every word somewhere in the name, passport,
 * key, record ref, import reference, file, account or agent and its
 * code, invoice, booking or status; [status] one of the seven words;
 * [service] a service key or label (a saved-list record no invoice or
 * booking holds serves any); [account] an account id or name.
 */
function filterRegister(lines, { q = "", status = "", service = "",
  account = "" } = {}) {
  const words = text(q, 200).toLowerCase().split(/\s+/).filter(Boolean);
  const pp = passportOf(q);
  const st = text(status, 40).toLowerCase();
  const sk = serviceKeyOf(service);
  const acc = text(account, 120).toLowerCase();
  return lines.filter((t) => {
    if (st && t.status.toLowerCase() !== st) return false;
    if (sk && !t.records.some((r) => r.serviceKey === sk ||
      (r.source === "list" && !HOLDING.includes(r.state)))) return false;
    if (acc && !t.records.some((r) => r.accountId.toLowerCase() === acc ||
      r.account.toLowerCase() === acc)) return false;
    if (!words.length) return true;
    const hay = [t.name, t.passportNumber, t.key, t.status, t.account,
      ...t.records.flatMap((r) => [r.ref, r.ref.replace(/^\w+:/, ""),
        r.importRef, r.file, r.account, r.agentCode, r.partyName,
        r.invoice, r.booking, r.state, r.service])]
      .join("\n").toLowerCase();
    return words.every((w) => hay.includes(w)) ||
      (pp.length >= 4 && passportOf(t.passportNumber).includes(pp));
  });
}

/**
 * One page of [lines] (in register order) after the cursor [after]
 * (the `next` of the page before); `next` is "" on the last page. No
 * [limit]: every line, as before paging.
 */
function pageRegister(lines, { limit, after = "" } = {}) {
  const n = Math.floor(Number(limit));
  if (!(n > 0)) return { lines, next: "" };
  const size = Math.min(n, 500);
  let from = 0;
  const cur = String(after || "");
  if (cur) {
    const cut = cur.indexOf("|");
    const at = { key: cut < 0 ? cur : cur.slice(0, cut),
      name: cut < 0 ? "" : cur.slice(cut + 1) };
    from = lines.findIndex((t) => byName(t, at) > 0);
    if (from < 0) from = lines.length;
  }
  const page = lines.slice(from, from + size);
  const last = page[page.length - 1];
  return { lines: page, next: from + size < lines.length && last
    ? `${last.key}|${last.name}` : "" };
}

/**
 * True when record [r] (a postingRows or accountTravellers document
 * with its id; [kind] "row" or "list") belongs to register key [key].
 * Old keys (`N:<name>|<account>`) still match, with and without the
 * account a row was allocated to after it was imported.
 */
function matchesKey(key, kind, r, account = "") {
  const k = text(key, 200);
  const f = kind === "row" ? r.fields || {} : r;
  const pp = f.passportNumber || f.passport;
  const ref = r.id ? `${kind}:${r.id}` : "";
  if (k.startsWith("P:")) return keyOf(pp, "") === k;
  if (k.startsWith("R:") || k.startsWith("L:")) {
    return !!ref && keyOf("", ref) === k;
  }
  if (!k.startsWith("N:")) return false;
  const name = text(kind === "row" ? f.name || f.passenger || f.guest : r.name);
  return legacyKeyOf(pp, name, account) === k ||
    (kind === "row" && legacyKeyOf(pp, name, "") === k);
}

module.exports = { buildRegister, keyOf, legacyKeyOf, serviceKeyOf,
  travellerState, rowState, rowLink, listLinks, filterRegister, pageRegister,
  matchesKey, warningOf, holdKeyOf, STATES, HOLDING, RANK, GRACE_MS };
