"use strict";

/**
 * Management reports: each report is a pure function over records the
 * server already holds. Filtering, sorting, totals and paging happen
 * here, never in the browser.
 */

const clip = (v, n = 200) => String(v == null ? "" : v).trim().slice(0, n);
const num = (v) => Number(v) || 0;
const saleAgentRules = require("./sale-agent.js");

/**
 * A stored date (string, Timestamp, Date, millis) as the Pakistan day
 * `YYYY-MM-DD`. Every stored instant is turned into the Pakistan day
 * first: a date picked as 1 Dec in a Lahore browser is stored as
 * 2026-11-30T19:00:00.000Z, and slicing that string put it on 30 Nov
 * (in November's statement and totals). A date-only string, or a time
 * written with no zone, is already a Pakistan day and is read as it is.
 */
function dayOf(v) {
  if (!v) return "";
  if (typeof v === "string") {
    const s = v.trim();
    // An instant: a time with a zone (Z or +hh:mm).
    if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:?\d{2})$/i
      .test(s)) {
      const ms = Date.parse(s);
      if (!Number.isNaN(ms)) {
        return new Date(ms + 5 * 3600 * 1000).toISOString().slice(0, 10);
      }
    }
    return s.slice(0, 10);
  }
  const d = typeof v.toDate === "function" ? v.toDate()
    : (v instanceof Date ? v : new Date(v));
  if (Number.isNaN(d.getTime())) return "";
  // Karachi has no daylight saving: UTC+5 all year.
  return new Date(d.getTime() + 5 * 3600 * 1000).toISOString().slice(0, 10);
}

/** Rupees to the paisa: a total is added up first and rounded once. */
const paisa = (v) => Math.round((Number(v) || 0) * 100) / 100;

/**
 * The rows that are listed but never totalled: a voided or unapproved
 * voucher, a cancelled invoice. Kept off the row itself, so the search
 * box (which reads every value of a row) never matches it.
 */
const NOT_TOTALLED = new WeakSet();
const listedOnly = (row, yes) => {
  if (yes) NOT_TOTALLED.add(row);
  return row;
};

function invoiceTotal(d) {
  const sub = (Array.isArray(d.items) ? d.items : []).reduce((s, i) =>
    s + (Number((i || {}).qty == null ? 1 : i.qty) || 0) *
      num((i || {}).unitPkr), 0);
  const disc = Math.round(sub * num(d.discountPct) / 100) + num(d.discountPkr);
  return Math.round((sub - disc + num(d.marginPkr) + num(d.taxPkr)) * 100) / 100;
}

const C = (key, label, type = "text") => ({ key, label, type });

/**
 * who sees what:
 *   sales   — the desks that hold `quotations.view`: all rows for an
 *             Admin or Accounts, their own rows for anyone else.
 *   billing — `invoices.view`: all rows for an Admin or Accounts, the
 *             department's and the login's own for anyone else.
 *   finance — the CEO, an Admin and the Accounts department only.
 */
const REPORTS = {
  quotations: { title: "Quotation Register", category: "Sales Reports",
    about: "Every quotation with its service, client, value and status",
    access: "sales", needs: ["quotations"], section: "Quotations",
    filters: ["date", "status", "clientType", "service", "staff", "agent",
      "search"],
    columns: [C("date", "Date", "day"), C("number", "Quotation"),
      C("customer", "Customer"), C("service", "Service"),
      C("clientType", "Client"), C("agent", "Agent"),
      C("pax", "Pax", "int"), C("status", "Status"),
      C("staff", "Prepared by"), C("valuePkr", "Value PKR", "money")],
    totals: ["pax", "valuePkr"] },
  bookings: { title: "Booking Register", category: "Operational Reports",
    about: "Confirmed bookings, received and remaining amounts",
    access: "sales", needs: ["bookings", "quotations"],
    section: "Quotations",
    filters: ["date", "status", "clientType", "service", "agent", "search"],
    columns: [C("date", "Confirmed", "day"), C("number", "Booking"),
      C("quotationNo", "Quotation"), C("customer", "Customer"),
      C("service", "Service"), C("clientType", "Client"),
      C("agent", "Agent"), C("travel", "Travel date", "day"),
      C("pax", "Pax", "int"), C("status", "Status"),
      C("payment", "Payment"),
      C("valuePkr", "Value PKR", "money"),
      C("receivedPkr", "Received PKR", "money"),
      C("remainingPkr", "Remaining PKR", "money")],
    totals: ["pax", "valuePkr", "receivedPkr", "remainingPkr"] },
  invoices: { title: "Invoice Register", category: "Accounts & Finance",
    about: "Invoices by date, department and status with paid and balance",
    // `staff`: whom an older invoice counts for depends on whether its
    // maker is a sale agent today (owner, 19 Dec 2026).
    access: "billing", needs: ["invoices", "staff"],
    section: "Invoices & Receipts",
    filters: ["date", "status", "department", "staff", "search"],
    columns: [C("date", "Date", "day"), C("number", "Invoice"),
      C("customer", "Customer"), C("department", "Department"),
      C("service", "Service"), C("status", "Status"),
      C("staff", "Sale agent"), C("valuePkr", "Total PKR", "money"),
      C("receivedPkr", "Paid PKR", "money"),
      C("remainingPkr", "Balance PKR", "money")],
    totals: ["valuePkr", "receivedPkr", "remainingPkr"] },
  receivables: { title: "Outstanding Receivables",
    category: "Outstanding Reports",
    about: "Unpaid and partly paid invoices, oldest first, with age in days",
    access: "billing", needs: ["invoices", "staff"],
    section: "Invoices & Receipts",
    filters: ["date", "department", "staff", "search"],
    columns: [C("date", "Date", "day"), C("number", "Invoice"),
      C("customer", "Customer"), C("department", "Department"),
      C("ageDays", "Age (days)", "int"),
      C("valuePkr", "Total PKR", "money"),
      C("receivedPkr", "Paid PKR", "money"),
      C("remainingPkr", "Balance PKR", "money")],
    totals: ["valuePkr", "receivedPkr", "remainingPkr"],
    sort: { key: "date", dir: "asc" } },
  collections: { title: "Collections", category: "Accounts & Finance",
    about: "Customer receipts posted to the books. Voided receipts and " +
      "those awaiting approval are listed but not totalled",
    access: "finance", needs: ["txns", "parties"], section: "Journal",
    filters: ["date", "department", "staff", "search"],
    columns: [C("date", "Date", "day"), C("number", "Receipt"),
      C("customer", "Received from"), C("department", "Department"),
      C("status", "Status"), C("staff", "Posted by"),
      C("valuePkr", "Amount PKR", "money")],
    totals: ["valuePkr"] },
  vendorPayments: { title: "Vendor Bills & Payments",
    category: "Vendor Reports",
    about: "Vendor bills booked and payments made, each totalled on " +
      "its own",
    access: "finance", needs: ["txns", "parties"], section: "Journal",
    filters: ["date", "status", "department", "search"],
    // A bill and a payment are not added together: one is what is
    // owed, the other what was paid, so each has its own column.
    columns: [C("date", "Date", "day"), C("number", "Voucher"),
      C("customer", "Vendor"), C("status", "Type"),
      C("department", "Department"), C("staff", "Posted by"),
      C("billPkr", "Bill PKR", "money"),
      C("paidPkr", "Payment PKR", "money")],
    totals: ["billPkr", "paidPkr"] },
  agentBusiness: { title: "Agent Business", category:
    "Agent & Customer Reports",
    about: "B2B quotations, confirmations and value for each agent",
    access: "sales", needs: ["quotations"], group: true,
    drill: { report: "quotations", filter: "agent" },
    filters: ["date", "service", "search"],
    columns: [C("name", "Agent"), C("count", "Quotations", "int"),
      C("confirmed", "Confirmed", "int"),
      C("conversion", "Conversion %", "pct"),
      C("valuePkr", "Quoted PKR", "money"),
      C("confirmedPkr", "Confirmed PKR", "money")],
    totals: ["count", "confirmed", "valuePkr", "confirmedPkr"],
    sort: { key: "confirmedPkr", dir: "desc" } },
  staffSales: { title: "Sales by Employee", category: "Employee Performance",
    about: "Quotations made, confirmed and their value for each employee",
    access: "sales", needs: ["quotations"], group: true,
    drill: { report: "quotations", filter: "staff" },
    filters: ["date", "service", "clientType", "search"],
    columns: [C("name", "Employee"), C("count", "Quotations", "int"),
      C("confirmed", "Confirmed", "int"),
      C("conversion", "Conversion %", "pct"),
      C("valuePkr", "Quoted PKR", "money"),
      C("confirmedPkr", "Confirmed PKR", "money")],
    totals: ["count", "confirmed", "valuePkr", "confirmedPkr"],
    sort: { key: "confirmedPkr", dir: "desc" } },
  serviceMix: { title: "Sales by Service", category: "Service Reports",
    about: "Quotations and confirmed value for each service",
    access: "sales", needs: ["quotations"], group: true,
    drill: { report: "quotations", filter: "service" },
    filters: ["date", "clientType", "staff"],
    columns: [C("name", "Service"), C("count", "Quotations", "int"),
      C("confirmed", "Confirmed", "int"),
      C("conversion", "Conversion %", "pct"),
      C("valuePkr", "Quoted PKR", "money"),
      C("confirmedPkr", "Confirmed PKR", "money")],
    totals: ["count", "confirmed", "valuePkr", "confirmedPkr"],
    sort: { key: "confirmedPkr", dir: "desc" } },
};

const SERVICE_LABEL = { UMR: "Umrah Package", HAJ: "Hajj Package",
  HTL: "Hotel", VSA: "Umrah Visa", TRN: "Transport & Ziyarat",
  TUR: "Tour Package", VIS: "Visit Visa", TKT: "Air Ticket",
  GRP: "Group Ticket", OTH: "Other" };
const CONFIRMED = ["Confirmed", "Partially Paid", "Fully Paid",
  "Paid Closed"];

/** May [scope] open a report of this access class? [perms]: the map. */
function canOpen(access, scope, perms = {}) {
  if (!scope || !scope.hasIdentity) return false;
  const wide = scope.isAdmin || (scope.worksAccounts === true || scope.department === "accounts");
  if (access === "finance") return wide;
  if (wide) return true;
  if (access === "sales") {
    return perms["quotations.view"] === true ||
      perms["quotations.manage"] === true;
  }
  return perms["invoices.view"] === true;
}

function catalog(scope, perms) {
  return Object.entries(REPORTS)
    .filter(([, r]) => canOpen(r.access, scope, perms))
    .map(([key, r]) => ({ key, title: r.title, category: r.category,
      about: r.about, filters: r.filters, columns: r.columns,
      group: r.group === true, section: r.section || "",
      drill: r.drill || null }));
}

function quotationRow(d) {
  const q = d.quotation || {};
  return { id: clip(d.number), date: dayOf(d.date || d.createdAt),
    number: clip(d.number), customer: clip(d.customer),
    service: SERVICE_LABEL[clip(d.type)] || clip(d.type) || "Other",
    clientType: clip(d.clientType).toUpperCase(),
    agent: /b2b/i.test(clip(d.clientType))
      ? clip((q.agent || {}).name) : "",
    pax: num(d.totalPax), status: clip(d.status) || "Draft",
    staff: clip(d.preparedBy), by: clip(d.createdBy).toLowerCase(),
    valuePkr: Math.round(num(d.netTotalPkr)) };
}

function bookingRow(d, id, quotes) {
  // A booking carries no money of its own: its quotation does.
  const q = quotes[clip(d.quotationNo)] || {};
  return { id: clip(d.number || id),
    date: dayOf(d.confirmationDate || d.createdAt),
    travel: dayOf(d.takeOff), payment: clip(d.paymentStatus),
    number: clip(d.number || id), quotationNo: clip(d.quotationNo),
    customer: clip(d.customer),
    service: SERVICE_LABEL[clip(d.type)] || clip(d.type) || "Other",
    clientType: clip(d.clientType).toUpperCase(),
    agent: clip(d.agentName), pax: num(d.totalPax),
    status: clip(d.status), staff: clip(d.preparedBy),
    by: clip(d.createdBy).toLowerCase(),
    valuePkr: Math.round(num(q.netTotalPkr)),
    receivedPkr: Math.round(num(q.paymentReceivedPkr)),
    remainingPkr: Math.round(num(q.remainingPkr)) };
}

/**
 * Whom an invoice counts for (owner, 19 Dec 2026), by the same rule as
 * Sales performance (functions/sale-agent.js): its sale agent when the
 * invoice names one ("No sale agent (office sale)" for ''); on an older
 * invoice, its maker only if that person is a sale agent today, else
 * "Sale agent not set". [staffByEmail]: `staff` documents keyed by
 * address in lower case.
 */
function invoiceStaff(d, staffByEmail) {
  return clip(saleAgentRules.saleAgentLabel(d, staffByEmail || {}));
}

function invoiceRow(d, today, staffByEmail) {
  const total = invoiceTotal(d);
  const paid = num(d.paidPkr);
  const date = dayOf(d.createdAt);
  const age = date && today
    ? Math.max(0, Math.round((Date.parse(`${today}T00:00:00Z`) -
      Date.parse(`${date}T00:00:00Z`)) / 86400000)) : 0;
  // A cancelled invoice is listed, never totalled.
  return listedOnly({ id: clip(d.number), date, number: clip(d.number),
    kind: clip(d.kind) || "invoice",
    customer: clip(d.customerName || d.agencyName),
    department: clip(d.dept), service: clip(d.serviceCategory),
    status: clip(d.status) || "unpaid", staff: invoiceStaff(d, staffByEmail),
    // Who may read the row: unchanged. A chosen sale agent is createdBy.
    by: clip(d.createdBy).toLowerCase(), ageDays: age, valuePkr: total,
    receivedPkr: paid, remainingPkr: paisa(total - paid) },
  clip(d.status) === "cancelled");
}

function txnRow(d, parties) {
  // Only a posted voucher (not voided, not awaiting approval) is
  // totalled; the others are listed and marked.
  return listedOnly({ id: clip(d.refNo), date: dayOf(d.date),
    number: clip(d.refNo),
    voucher: clip(d.voucher),
    customer: clip((parties[clip(d.partyId)] || {}).name) ||
      clip(d.description, 80),
    department: clip(d.dept),
    status: d.voided === true ? "Voided"
      : (d.approved === false ? "Awaiting approval" : "Posted"),
    staff: clip(d.createdBy), by: clip(d.createdBy).toLowerCase(),
    // To the paisa, as the ledger holds it: rounding each voucher to
    // whole rupees made the total drift from the cash book.
    valuePkr: paisa(d.amountPkr) },
  d.voided === true || d.approved === false);
}

/** The rows of [key] this login may read, before any filter. */
function baseRows(key, data, scope, today) {
  const def = REPORTS[key];
  const wide = scope.isAdmin || (scope.worksAccounts === true || scope.department === "accounts");
  const mineQ = (r) => wide || (r.staff !== "" && r.staff === scope.name) ||
    (r.by !== "" && r.by === scope.email);
  const quotes = () => (data.quotations || []).map((d) => quotationRow(d))
    .filter(mineQ);
  if (key === "quotations") return quotes();
  if (key === "bookings") {
    const byNo = Object.fromEntries((data.quotations || [])
      .map((d) => [clip(d.number), d]));
    return (data.bookings || []).map((d) => bookingRow(d, d.id, byNo))
      .filter(mineQ);
  }
  if (key === "invoices" || key === "receivables") {
    return (data.invoices || []).map((d) => invoiceRow(d, today, data.staff))
      // A service desk reads its department's; a salesperson their own.
      .filter((r) => wide || r.by === scope.email ||
        (scope.department !== "sales" && r.department === scope.department))
      .filter((r) => r.kind !== "receipt")
      .filter((r) => key === "invoices" ||
        (r.status !== "cancelled" && r.remainingPkr > 0));
  }
  if (key === "collections" || key === "vendorPayments") {
    const parties = data.parties || {};
    const want = key === "collections" ? ["receipt"] : ["bill", "payment"];
    return (data.txns || []).filter((d) => want.includes(clip(d.voucher)))
      .map((d) => {
        const r = txnRow(d, parties);
        if (key === "vendorPayments") {
          r.status = r.status === "Posted"
            ? (r.voucher === "bill" ? "Vendor Bill" : "Vendor Payment")
            : r.status;
          r.billPkr = r.voucher === "bill" ? r.valuePkr : 0;
          r.paidPkr = r.voucher === "bill" ? 0 : r.valuePkr;
        }
        return r;
      });
  }
  if (def && def.group) return quotes();
  return [];
}

function applyFilters(rows, f = {}) {
  const from = clip(f.from, 10);
  const to = clip(f.to, 10);
  const eq = (k, v) => {
    const want = clip(v).toLowerCase();
    return want ? (r) => clip(r[k]).toLowerCase() === want : null;
  };
  const tests = [
    from ? (r) => r.date !== "" && r.date >= from : null,
    to ? (r) => r.date !== "" && r.date <= to : null,
    eq("status", f.status), eq("clientType", f.clientType),
    eq("service", f.service), eq("staff", f.staff), eq("agent", f.agent),
    eq("department", f.department),
  ].filter(Boolean);
  const q = clip(f.search).toLowerCase();
  if (q) {
    tests.push((r) => Object.values(r).some((v) =>
      String(v).toLowerCase().includes(q)));
  }
  return rows.filter((r) => tests.every((t) => t(r)));
}

function groupRows(key, rows) {
  const by = key === "agentBusiness" ? "agent"
    : (key === "staffSales" ? "staff" : "service");
  const out = new Map();
  for (const r of rows) {
    if (key === "agentBusiness" && r.clientType !== "B2B") continue;
    if (r.status === "Cancelled") continue;
    const name = r[by] || (by === "agent" ? "(agent not named)"
      : "(not named)");
    const g = out.get(name) || { id: name, name, count: 0, confirmed: 0,
      valuePkr: 0, confirmedPkr: 0 };
    g.count += 1;
    g.valuePkr += r.valuePkr;
    if (CONFIRMED.includes(r.status)) {
      g.confirmed += 1;
      g.confirmedPkr += r.valuePkr;
    }
    out.set(name, g);
  }
  return [...out.values()].map((g) => ({ ...g,
    conversion: g.count ? Math.round(g.confirmed * 1000 / g.count) / 10
      : 0 }));
}

function sortRows(rows, columns, sort) {
  const key = sort && columns.some((c) => c.key === sort.key)
    ? sort.key : "";
  if (!key) return rows;
  const dir = sort.dir === "asc" ? 1 : -1;
  const type = columns.find((c) => c.key === key).type;
  const numeric = ["int", "money", "pct"].includes(type);
  return [...rows].sort((a, b) => (numeric
    ? num(a[key]) - num(b[key])
    : String(a[key] || "").localeCompare(String(b[key] || ""))) * dir);
}

/**
 * Runs [key] for [scope]. Answers { ok, columns, rows, totals, total,
 * page, pageSize, options } or { ok:false, status, error }.
 */
function run(key, data, scope, perms, { filters = {}, sort = null, page = 1,
  pageSize = 50, today = "", all = false } = {}) {
  const def = REPORTS[key];
  if (!def) return { ok: false, status: 400, error: "Unknown report." };
  if (!canOpen(def.access, scope, perms)) {
    return { ok: false, status: 403,
      error: "Your login cannot open this report." };
  }
  const f = {};
  for (const k of ["from", "to", "status", "clientType", "service", "staff",
    "agent", "department", "search"]) {
    const allowed = k === "from" || k === "to"
      ? def.filters.includes("date") : def.filters.includes(k);
    if (allowed && filters[k]) f[k] = filters[k];
  }
  const base = baseRows(key, data, scope, today);
  // The choices each filter offers come from the rows this login may
  // read, not from the filtered ones.
  const options = {};
  for (const k of ["status", "clientType", "service", "staff", "agent",
    "department"]) {
    if (def.filters.includes(k)) {
      options[k] = [...new Set(base.map((r) => r[k]).filter(Boolean))]
        .sort().slice(0, 300);
    }
  }
  let rows = applyFilters(base, def.group ? { ...f, search: "" } : f);
  if (def.group) {
    rows = groupRows(key, rows);
    if (f.search) rows = applyFilters(rows, { search: f.search });
  }
  rows = sortRows(rows, def.columns,
    sort || def.sort || { key: "date", dir: "desc" });
  // Totals count what is live only (a voided or unapproved voucher, a
  // cancelled invoice is listed but not added), and are added up
  // first and rounded once.
  const totals = {};
  for (const k of def.totals || []) {
    totals[k] = paisa(rows.reduce((s, r) =>
      s + (NOT_TOTALLED.has(r) ? 0 : num(r[k])), 0));
  }
  const size = Math.min(Math.max(Number(pageSize) || 50, 1), 500);
  const pages = Math.max(1, Math.ceil(rows.length / size));
  const p = Math.min(Math.max(Number(page) || 1, 1), pages);
  const shown = all ? rows : rows.slice((p - 1) * size, p * size);
  const keys = ["id", ...def.columns.map((c) => c.key)];
  return { ok: true, key, title: def.title, columns: def.columns,
    rows: shown.map((r) => Object.fromEntries(keys.map((k) => [k, r[k]]))),
    totals, total: rows.length, page: p, pages, pageSize: size, options,
    filters: f, group: def.group === true, drill: def.drill || null,
    section: def.section || "" };
}

/**
 * The figures above the report cards. A block is present only when the
 * login may open the report behind it, and counts only its rows.
 */
function summary(data, scope, perms, today) {
  const out = { today };
  if (!scope || !scope.hasIdentity || !today) return out;
  const month = presetRange("thisMonth", today);
  const last = presetRange("lastMonth", today);
  const d90 = { from: new Date(Date.parse(`${today}T00:00:00Z`) -
    89 * 86400000).toISOString().slice(0, 10), to: today };
  const within = (r, range) => r.date !== "" && r.date >= range.from &&
    r.date <= range.to;
  const sum = (rows, k = "valuePkr") =>
    paisa(rows.reduce((t, r) => t + num(r[k]), 0));
  if (canOpen("sales", scope, perms)) {
    const live = baseRows("quotations", data, scope, today)
      .filter((r) => r.status !== "Cancelled");
    const part = (range) => {
      const rows = live.filter((r) => within(r, range));
      const won = rows.filter((r) => CONFIRMED.includes(r.status));
      return { quotedPkr: sum(rows), confirmedPkr: sum(won),
        count: rows.length, confirmed: won.length,
        conversion: rows.length
          ? Math.round(won.length * 1000 / rows.length) / 10 : 0 };
    };
    out.sales = { thisMonth: part(month), lastMonth: part(last),
      range: month };
    const won90 = live.filter((r) => within(r, d90) &&
      CONFIRMED.includes(r.status));
    const top = (key, only) => {
      const m = new Map();
      for (const r of won90) {
        if (only && !only(r)) continue;
        const name = r[key] || "(not named)";
        m.set(name, (m.get(name) || 0) + r.valuePkr);
      }
      return [...m.entries()].map(([name, valuePkr]) => ({ name, valuePkr }))
        .sort((x, y) => y.valuePkr - x.valuePkr).slice(0, 5);
    };
    out.byService = { rows: top("service"), range: d90 };
    out.topAgents = { rows: top("agent", (r) => r.clientType === "B2B"),
      range: d90 };
  }
  if (canOpen("billing", scope, perms)) {
    const rows = baseRows("receivables", data, scope, today);
    const bucket = (lo, hi) => sum(rows.filter((r) => r.ageDays >= lo &&
      r.ageDays <= hi), "remainingPkr");
    out.receivables = { totalPkr: sum(rows, "remainingPkr"),
      count: rows.length, ageing: [
        { name: "0-30 days", valuePkr: bucket(0, 30) },
        { name: "31-60 days", valuePkr: bucket(31, 60) },
        { name: "61-90 days", valuePkr: bucket(61, 90) },
        { name: "Over 90 days", valuePkr: bucket(91, 1e9) }] };
  }
  if (canOpen("finance", scope, perms)) {
    const rows = baseRows("collections", data, scope, today)
      .filter((r) => r.status === "Posted");
    out.collections = {
      thisMonthPkr: sum(rows.filter((r) => within(r, month))),
      lastMonthPkr: sum(rows.filter((r) => within(r, last))),
      range: month };
  }
  return out;
}

function csvCell(v) {
  const s = String(v == null ? "" : v);
  // A cell a spreadsheet would run as a formula is written as text.
  const safe = /^[=+\-@\t\r]/.test(s) ? `'${s}` : s;
  return /[",\n\r]/.test(safe) ? `"${safe.replace(/"/g, '""')}"` : safe;
}

function toCsv(result) {
  const head = result.columns.map((c) => csvCell(c.label)).join(",");
  const lines = result.rows.map((r) =>
    result.columns.map((c) => csvCell(r[c.key])).join(","));
  const tot = Object.keys(result.totals || {}).length
    ? [result.columns.map((c, i) => csvCell(
      result.totals[c.key] !== undefined ? result.totals[c.key]
        : (i === 0 ? "TOTAL" : ""))).join(",")] : [];
  return [head, ...lines, ...tot].join("\r\n");
}

const FREQUENCIES = ["none", "daily", "weekly", "monthly"];

/** A saved view, cleaned; { ok, view } or { ok:false, error }. */
function cleanView(input = {}) {
  const name = clip(input.name, 60);
  const report = clip(input.report, 40);
  if (!name) return { ok: false, error: "Give the view a name." };
  if (!REPORTS[report]) return { ok: false, error: "Unknown report." };
  const filters = {};
  for (const k of ["from", "to", "preset", "status", "clientType", "service",
    "staff", "agent", "department", "search"]) {
    const v = clip((input.filters || {})[k], 80);
    if (v) filters[k] = v;
  }
  const frequency = FREQUENCIES.includes(input.frequency)
    ? input.frequency : "none";
  const emails = [...new Set((Array.isArray(input.emails) ? input.emails
    : String(input.emails || "").split(/[,;\s]+/))
    .map((e) => clip(e, 120).toLowerCase())
    .filter((e) => /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(e)))].slice(0, 10);
  if (frequency !== "none" && !emails.length) {
    return { ok: false,
      error: "Name at least one staff email to send the report to." };
  }
  return { ok: true, view: { name, report, filters, frequency, emails } };
}

/** The date range a saved preset means on [today] (`YYYY-MM-DD`). */
function presetRange(preset, today) {
  const t = new Date(`${today}T00:00:00Z`);
  const iso = (d) => d.toISOString().slice(0, 10);
  const back = (n) => iso(new Date(t.getTime() - n * 86400000));
  const y = t.getUTCFullYear();
  const m = t.getUTCMonth();
  switch (preset) {
    case "today": return { from: today, to: today };
    case "yesterday": return { from: back(1), to: back(1) };
    case "last7": return { from: back(6), to: today };
    case "last15": return { from: back(14), to: today };
    case "last30": return { from: back(29), to: today };
    case "thisMonth": return { from: iso(new Date(Date.UTC(y, m, 1))),
      to: today };
    case "lastMonth": return { from: iso(new Date(Date.UTC(y, m - 1, 1))),
      to: iso(new Date(Date.UTC(y, m, 0))) };
    case "thisQuarter": return {
      from: iso(new Date(Date.UTC(y, m - (m % 3), 1))), to: today };
    case "thisYear": return { from: `${y}-01-01`, to: today };
    default: return null;
  }
}

/** Is a scheduled view due on [today], given the day it last went? */
function isDue(view, today) {
  if (!view || !FREQUENCIES.includes(view.frequency) ||
      view.frequency === "none") return false;
  if (clip(view.lastSentDay) === today) return false;
  const d = new Date(`${today}T00:00:00Z`);
  if (view.frequency === "weekly") return d.getUTCDay() === 1;
  if (view.frequency === "monthly") return d.getUTCDate() === 1;
  return true;
}

module.exports = { REPORTS, SERVICE_LABEL, FREQUENCIES, canOpen, catalog,
  summary, run, toCsv, cleanView, presetRange, isDue, dayOf, invoiceTotal };
