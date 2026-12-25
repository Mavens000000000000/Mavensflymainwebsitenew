/**
 * Visa travel and return tracking.
 *
 * Optional going and coming-back dates live on the visa's own row
 * (`postingRows/{id}.travel`), beside the posting they belong to and
 * apart from it: nothing here reads or writes an invoice, a voucher or
 * a ledger line. Days remaining are never stored; they are counted from
 * today's date in the company's timezone each time they are asked for.
 */
"use strict";

const COMPANY_TZ = "Asia/Karachi";
const MAX_HISTORY = 100;

/** Today's calendar date where the company is, as YYYY-MM-DD. */
function companyToday(now = Date.now(), tz = COMPANY_TZ) {
  const p = new Intl.DateTimeFormat("en-CA", { timeZone: tz,
    year: "numeric", month: "2-digit", day: "2-digit" }).format(new Date(now));
  return p.slice(0, 10);
}

/** A real calendar date written YYYY-MM-DD, or "". */
function cleanDate(raw) {
  const s = String(raw == null ? "" : raw).trim().slice(0, 10);
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
  if (!m) return "";
  const [y, mo, d] = [Number(m[1]), Number(m[2]), Number(m[3])];
  const t = new Date(Date.UTC(y, mo - 1, d));
  return t.getUTCFullYear() === y && t.getUTCMonth() === mo - 1 &&
    t.getUTCDate() === d && y >= 2000 && y <= 2100 ? s : "";
}

/** Calendar days from [a] to [b]. */
const daysBetween = (a, b) =>
  Math.round((Date.parse(`${b}T00:00:00Z`) - Date.parse(`${a}T00:00:00Z`)) / 86400000);

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep",
  "Oct", "Nov", "Dec"];
/** 15 Dec 2026. */
const showDate = (d) => (d ? `${d.slice(8, 10)} ${MONTHS[Number(d.slice(5, 7)) - 1]} ${d.slice(0, 4)}` : "");

const STATUS = {
  upcoming: "Upcoming", travelling: "Travel Started",
  returningToday: "Returning Today", overdue: "Return Overdue",
  returned: "Returned", incomplete: "Dates Incomplete",
  none: "No Travel Dates", reversed: "Posting Reversed",
};

/**
 * The two dates as typed: `{ok, departure, return}` or the reason they
 * are refused. Either may be empty; a typed date must be a real one,
 * and the return cannot be before the departure.
 */
function checkDates(body) {
  const b = body || {};
  const out = {};
  for (const k of ["departure", "return"]) {
    const raw = String(b[k] == null ? "" : b[k]).trim();
    out[k] = cleanDate(raw);
    if (raw && !out[k]) {
      return { ok: false, error: `The ${k === "return" ? "return" : "departure"} date is not a valid date.` };
    }
  }
  if (out.departure && out.return && out.return < out.departure) {
    return { ok: false, error: "The return date cannot be before the departure date." };
  }
  return { ok: true, ...out };
}

/**
 * Where a traveller stands on [today]. A return date that has passed is
 * Return Overdue until somebody confirms the return; it never becomes
 * Returned by itself.
 */
function travelStatus(travel, today, { posted = true } = {}) {
  const t = travel || {};
  const dep = cleanDate(t.departure);
  const ret = cleanDate(t.return);
  const returned = t.returned && t.returned.actual ? t.returned : null;
  const plannedDays = dep && ret ? daysBetween(dep, ret) : null;
  const remainingDays = ret && !returned ? daysBetween(today, ret) : null;
  let status;
  if (!posted) status = "reversed";
  else if (returned) status = "returned";
  else if (!dep && !ret) status = "none";
  else if (!dep || !ret) status = "incomplete";
  else if (dep > today) status = "upcoming";
  else if (ret === today) status = "returningToday";
  else if (ret < today) status = "overdue";
  else status = "travelling";
  let remaining = "";
  if (returned) remaining = "Returned";
  else if (remainingDays == null) remaining = "";
  else if (remainingDays === 0) remaining = "Return Today";
  else if (remainingDays < 0) {
    remaining = `${-remainingDays} Day${remainingDays === -1 ? "" : "s"} Overdue`;
  } else remaining = `${remainingDays} Day${remainingDays === 1 ? "" : "s"} Remaining`;
  return { departure: dep, return: ret, plannedDays, remainingDays, remaining,
    status, statusLabel: STATUS[status],
    daysToDeparture: dep ? daysBetween(today, dep) : null };
}

const entry = (action, text, who, at) =>
  ({ action, text, by: who.email, byName: who.name, at });

/**
 * One change to a row's travel record: `dates`, `returned` or
 * `undoReturned`. Returns `{ok, next}`; the history only grows.
 */
function applyTravelOp(travel, body, who, { at, today }) {
  const cur = travel || {};
  const b = body || {};
  const history = Array.isArray(cur.history) ? cur.history : [];
  const stamp = { updatedAt: at, updatedBy: who.email, updatedByName: who.name };
  const keep = (h) => [...history, h].slice(-MAX_HISTORY);
  if (b.op === "dates") {
    const c = checkDates(b);
    if (!c.ok) return c;
    const was = `${showDate(cleanDate(cur.departure)) || "—"} to ${showDate(cleanDate(cur.return)) || "—"}`;
    const now = `${showDate(c.departure) || "—"} to ${showDate(c.return) || "—"}`;
    if (was === now) return { ok: true, next: null };
    return { ok: true, next: { ...cur, departure: c.departure, return: c.return,
      ...stamp, history: keep(entry("dates",
        history.length || cur.departure || cur.return
          ? `Travel dates changed from ${was} to ${now}`
          : `Travel dates entered: ${now}`, who, at)) } };
  }
  if (b.op === "returned") {
    if (cur.returned && cur.returned.actual) {
      return { ok: false, error: "The return is already confirmed." };
    }
    const actual = cleanDate(b.actual);
    if (!actual) return { ok: false, error: "Enter the date the passenger actually returned." };
    if (actual > today) return { ok: false, error: "The actual return date cannot be in the future." };
    const dep = cleanDate(cur.departure);
    if (dep && actual < dep) {
      return { ok: false, error: "The actual return date cannot be before the departure date." };
    }
    return { ok: true, next: { ...cur,
      returned: { actual, at, by: who.email, byName: who.name }, ...stamp,
      history: keep(entry("returned",
        `Return confirmed: passenger returned on ${showDate(actual)}`, who, at)) } };
  }
  if (b.op === "undoReturned") {
    if (!(cur.returned && cur.returned.actual)) {
      return { ok: false, error: "No return has been confirmed on this passenger." };
    }
    const reason = String(b.reason || "").trim().slice(0, 300);
    if (reason.length < 3) return { ok: false, error: "Say why the confirmation is being corrected." };
    return { ok: true, next: { ...cur, returned: null, ...stamp,
      history: keep(entry("undoReturned",
        `Return confirmation of ${showDate(cur.returned.actual)} ` +
        `(by ${cur.returned.byName || cur.returned.by}) withdrawn — ${reason}`,
        who, at)) } };
  }
  return { ok: false, error: "unknown change" };
}

/**
 * One line of the report, or null for a row that was never posted. A
 * reversed posting is shown as reversed, with the posting it had.
 */
function reportRow(id, row, today, invoice) {
  const r = row || {};
  if (r.service !== "visa") return null;
  const live = r.posting && r.posting.invoice ? r.posting : null;
  const revs = Array.isArray(r.reversals) ? r.reversals : [];
  const last = revs[revs.length - 1] || null;
  if (!live && !last) return null;
  // A visa linked through an invoice (picked into it, or posted by the
  // traveller register) may never have had the account stamped on the
  // row — it lives on the invoice, exactly as the Posting Center's
  // publicRow resolves it. Resolve the same way here so a posted visa
  // never shows a blank agent in tracking while its invoice carries
  // the account. Nothing is invented: no account anywhere stays blank.
  const inv = invoice || {};
  const account = r.agentName ||
    (r.customer ? `${r.customer} (customer)` : "") ||
    String(inv.customerName || inv.agencyName || "").trim();
  const f = r.fields || {};
  // The dates typed at posting win; the row's own travel and return
  // dates stand in until somebody types them.
  const typed = r.travel || {};
  const t = { ...typed,
    departure: typed.departure || f.travelDate || "",
    return: typed.return || f.returnDate || "" };
  return {
    id, posted: !!live,
    nationality: f.nationality || "", country: f.country || "",
    passportExpiry: f.passportExpiry || "", visaNumber: f.visaNumber || "",
    applicationDate: f.applicationDate || "", issueDate: f.issueDate || "",
    visaExpiry: f.visaExpiry || "",
    ref: live ? live.ref || inv.postingRef ||
      (live.via === "invoice" ? "Posted via invoice" : "") : last.ref || "",
    invoice: live ? live.invoice || "" : last.invoice || "",
    postedAt: live ? live.at || "" : last.postedAt || "",
    postedBy: live ? live.byName || live.by || "" : last.postedBy || "",
    reversedAt: live ? "" : last.at || "",
    reversedReason: live ? "" : last.reason || "",
    agentId: r.agentId || inv.agentId || "", agentName: account,
    // The visa vendor / Shirka: the costing vendor chosen for the row
    // wins, then a vendor named on the row itself. Nothing invented.
    vendorId: (r.cost && r.cost.vendorId) || "",
    vendorName: String((r.cost && r.cost.vendorName) || f.vendor ||
      f.supplier || f.shirka || "").trim(),
    name: f.name || "", passportNumber: f.passportNumber || "",
    visaType: f.visaType || "", nationality: f.nationality || "",
    ...travelStatus(t, today, { posted: !!live }),
    returnedActual: t.returned ? t.returned.actual || "" : "",
    returnedAt: t.returned ? t.returned.at || "" : "",
    returnedBy: t.returned ? t.returned.byName || t.returned.by || "" : "",
    updatedAt: t.updatedAt || "", updatedBy: t.updatedByName || t.updatedBy || "",
    history: Array.isArray(t.history) ? t.history : [],
  };
}

/** The summary cards, from the rows of the report. */
function summarise(rows) {
  const live = rows.filter((r) => r.posted);
  const within = (n) => live.filter((r) => r.status !== "returned" &&
    r.remainingDays != null && r.remainingDays >= 0 && r.remainingDays <= n).length;
  return {
    total: live.length,
    upcoming: live.filter((r) => r.status === "upcoming").length,
    travelling: live.filter((r) => r.status === "travelling" ||
      r.status === "returningToday").length,
    within7: within(7), within15: within(15), within30: within(30),
    returningToday: live.filter((r) => r.status === "returningToday").length,
    overdue: live.filter((r) => r.status === "overdue").length,
    returned: live.filter((r) => r.status === "returned").length,
    missing: live.filter((r) => r.status === "none" ||
      r.status === "incomplete").length,
    reversed: rows.length - live.length,
  };
}

/**
 * Report sequence (owner, 26 Dec): earliest travel (departure) date at
 * the top, later dates below; rows without a departure date stand last,
 * then return date, then posting moment, then name.
 */
function sortRows(rows) {
  const key = (r) => [r.departure || "9999-12-31", r.return || "9999-12-31",
    r.postedAt || "", String(r.name || "").toLowerCase()];
  return [...rows].sort((a, b) => {
    const ka = key(a), kb = key(b);
    for (let i = 0; i < ka.length; i++) {
      const c = String(ka[i]).localeCompare(String(kb[i]));
      if (c) return c;
    }
    return 0;
  });
}

module.exports = { COMPANY_TZ, STATUS, companyToday, cleanDate, daysBetween,
  showDate, checkDates, travelStatus, applyTravelOp, reportRow, summarise,
  sortRows };
