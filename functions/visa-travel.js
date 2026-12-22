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
 * The two dates of a visa as every screen shows them. A visa keeps them
 * in two places: typed at posting or in tracking (`travel`), and the
 * row's own travel and return date (`fields`), which come from the
 * sheet and stand in until somebody types them.
 */
function datesOf(row) {
  const t = (row || {}).travel || {};
  const f = (row || {}).fields || {};
  return { departure: t.departure || f.travelDate || "",
    return: t.return || f.returnDate || "" };
}

const given = (v) => String(v == null ? "" : v).trim();

/**
 * The dates a window showed when it was opened (`travelSeen`), or null
 * from a console from before it said so. [read] reads one typed date.
 */
function seenOf(body, read = given) {
  const s = (body || {}).travelSeen;
  return s && typeof s === "object"
    ? { departure: read(s.departure), return: read(s.return) } : null;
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
    const why = String(b.reason || "").trim().slice(0, 300);
    return { ok: true, next: { ...cur, departure: c.departure, return: c.return,
      ...stamp, history: keep(entry("dates",
        (history.length || cur.departure || cur.return
          ? `Travel dates changed from ${was} to ${now}`
          : `Travel dates entered: ${now}`) + (why ? ` — ${why}` : ""),
        who, at)) } };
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
 * What a save does to the two dates of [row]. A window sends both dates
 * with whatever it saves, so a date counts only when somebody CHANGED it
 * in that window: one sent back as the window showed it ([seen], see
 * [seenOf]) leaves what is stored now, whatever that has become since.
 * Without [seen], an older window: a date equal to the row's own field
 * is no change. A date that was not sent ([sent] has it undefined) is
 * none either.
 *
 * Returns `changed` (the row's own fields whose date changed), those two
 * `fields` as they must be saved, and the new tracking record in
 * `travel` (null: leave it). Both places are always written together:
 * written to one alone, a cleared date came back from the other, and a
 * new one was hidden by it. `error` says why the dates cannot be; then
 * `travel` holds none, so the wrong ones in `fields` are what is seen.
 */
function saveDates(row, sent, seen, who, ctx, reason = "") {
  const r = row || {};
  const own = { departure: (r.fields || {}).travelDate || "",
    return: (r.fields || {}).returnDate || "" };
  const now = datesOf(r);
  const want = {};
  for (const k of ["departure", "return"]) {
    const v = (sent || {})[k];
    const untouched = v === undefined ||
      v === (seen ? seen[k] || "" : own[k]);
    want[k] = untouched ? now[k] : v;
  }
  const changed = [["departure", "travelDate"], ["return", "returnDate"]]
    .filter(([k]) => want[k] !== now[k]).map(([, field]) => field);
  if (!changed.length) {
    return { changed, error: "", travel: null,
      fields: { travelDate: own.departure, returnDate: own.return } };
  }
  const fields = { travelDate: want.departure, returnDate: want.return };
  const from = { ...(r.travel || {}), departure: cleanDate(now.departure),
    return: cleanDate(now.return) };
  const done = applyTravelOp(from, { op: "dates", ...want, reason }, who, ctx);
  if (done.ok) return { changed, error: "", travel: done.next, fields };
  const t = r.travel || {};
  return { changed, error: done.error, fields,
    travel: t.departure || t.return
      ? applyTravelOp(from, { op: "dates" }, who, ctx).next : null };
}

/**
 * Dates picked once for many visas, on one of them ([row], as it is at
 * the moment of saving): each fills only what is empty there. A date it
 * has stays, whoever typed it, unless [over] names it ("departure",
 * "return"): that one is meant for every visa, also when it was cleared.
 * A box left empty changes nothing. Returns what [saveDates] says, whose
 * error then names the date that stayed.
 */
function sharedDates(row, sent, over, who, ctx) {
  const now = datesOf(row);
  const free = (k) => over.includes(k) || !now[k];
  const given = (k) => (free(k) && (sent[k] || over.includes(k))
    ? sent[k] || "" : undefined);
  const s = saveDates(row, { departure: given("departure"),
    return: given("return") }, now, who, ctx);
  const stays = ["departure", "return"].find((k) => !free(k));
  return { ...s, error: s.error && stays
    ? `The ${stays} date ${showDate(cleanDate(now[stays])) || now[stays]} ` +
      `is there already. ${s.error}` : s.error };
}

/**
 * The same two dates for many visas in one press ("Apply to all"):
 * [sharedDates], but a visa whose passenger is back is left alone too.
 * `kept` when nothing was empty.
 */
function fillDates(row, sent, who, ctx) {
  const now = datesOf(row);
  const back = !!(((row || {}).travel || {}).returned || {}).actual;
  if (back || (now.departure && now.return)) {
    return { kept: true, changed: [], error: "" };
  }
  return { kept: false, ...sharedDates(row, sent, [], who, ctx) };
}

/**
 * One line of the report, or null for a row that was never posted. A
 * reversed posting is shown as reversed, with the posting it had.
 */
function reportRow(id, row, today) {
  const r = row || {};
  if (r.service !== "visa") return null;
  const live = r.posting && r.posting.invoice ? r.posting : null;
  const revs = Array.isArray(r.reversals) ? r.reversals : [];
  const last = revs[revs.length - 1] || null;
  if (!live && !last) return null;
  const f = r.fields || {};
  const t = { ...(r.travel || {}), ...datesOf(r) };
  return {
    id, posted: !!live,
    nationality: f.nationality || "", country: f.country || "",
    passportExpiry: f.passportExpiry || "", visaNumber: f.visaNumber || "",
    applicationDate: f.applicationDate || "", issueDate: f.issueDate || "",
    visaExpiry: f.visaExpiry || "",
    ref: live ? live.ref || "" : last.ref || "",
    invoice: live ? live.invoice || "" : last.invoice || "",
    postedAt: live ? live.at || "" : last.postedAt || "",
    postedBy: live ? live.byName || live.by || "" : last.postedBy || "",
    reversedAt: live ? "" : last.at || "",
    reversedReason: live ? "" : last.reason || "",
    agentId: r.agentId || "", agentName: r.agentName || "",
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

module.exports = { COMPANY_TZ, STATUS, companyToday, cleanDate, daysBetween,
  showDate, checkDates, datesOf, seenOf, travelStatus, applyTravelOp,
  saveDates, sharedDates, fillDates, reportRow, summarise };
