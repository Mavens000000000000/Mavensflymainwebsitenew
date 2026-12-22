"use strict";

/**
 * Service Rate Management: the rates quotations are priced from, kept
 * in this system's own database (`quotationMasters/{kind}`) and
 * maintained by Admin. No spreadsheet is read. A rate that changes
 * keeps its earlier value in `serviceRateHistory`; a quotation keeps
 * the price it was saved with.
 */
const T = (key, label, extra = {}) => ({ key, label, type: "text", ...extra });
const N = (key, label, extra = {}) => ({ key, label, type: "num", ...extra });
const D = (key, label) => ({ key, label, type: "day" });

const RATES = [
  N("b2cAdult", "B2C Rate", { rate: true }),
  N("b2bAdult", "B2B Rate", { rate: true }),
  N("b2cChild", "B2C Child Rate", { rate: true }),
  N("b2bChild", "B2B Child Rate", { rate: true }),
  N("b2cInfant", "B2C Infant Rate", { rate: true }),
  N("b2bInfant", "B2B Infant Rate", { rate: true }),
  // What the supplier charges us: never sent to the selling desks.
  N("costAdult", "Cost Rate (supplier)", { rate: true, internal: true }),
];
const TAIL = [
  T("currency", "Currency"), D("validFrom", "Valid From"),
  D("validTo", "Valid To"), T("vendor", "Supplier", { internal: true }),
  T("notes", "Internal Notes", { internal: true }),
];

/** The fields of each kind of rate, in the order of its import sheet. */
const KINDS = {
  hotel: { label: "Hotel Rates", fields: [
    T("name", "Hotel Name", { required: true }),
    T("city", "City", { required: true }), T("country", "Country"),
    T("location", "Location"), T("stars", "Stars"),
    T("metersFromHaram", "Meters from Haram"),
    T("roomType", "Room Type", { required: true }),
    T("roomCategory", "Room Category"), T("mealPlan", "Meal Plan"),
    T("basis", "Rate Basis"), T("season", "Season"), ...RATES,
    N("extraBedRateSar", "Extra Bed Rate", { rate: true }),
    N("additionalCharges", "Additional Charges", { rate: true }), ...TAIL],
  identity: ["name", "city", "roomType", "roomCategory", "mealPlan", "basis",
    "season", "validFrom"] },
  visa: { label: "Visa Rates", fields: [
    T("name", "Visa Name", { required: true }), T("visaType", "Visa Type"),
    T("duration", "Duration (days)"), T("brnRequired", "BRN Required"),
    ...RATES, ...TAIL],
  identity: ["name", "visaType", "duration", "validFrom"] },
  transport: { label: "Transport Rates", fields: [
    T("name", "Service Name", { required: true }), T("category", "Category"),
    T("route", "Route / Details"), T("vehicle", "Vehicle Type"),
    T("capacity", "Capacity"), T("basis", "Rate Basis"), ...RATES, ...TAIL],
  identity: ["name", "route", "vehicle", "validFrom"] },
  ziyarat: { label: "Ziyarat Rates", fields: [
    T("name", "Service Name", { required: true }), T("category", "Category"),
    T("route", "Route / Details"), T("vehicle", "Vehicle Type"),
    T("capacity", "Capacity"), T("basis", "Rate Basis"), ...RATES, ...TAIL],
  identity: ["name", "route", "vehicle", "validFrom"] },
  service: { label: "Service Rates", fields: [
    T("name", "Service Name", { required: true }),
    T("category", "Category", { required: true }), T("section", "Section"),
    T("destination", "Destination"), T("details", "Details"),
    T("basis", "Rate Basis"), T("unit", "Unit"), ...RATES,
    T("terms", "Terms"), ...TAIL],
  identity: ["name", "category", "destination", "validFrom"] },
};

/** The categories Admin sees; the last six are the service catalogue. */
const CATEGORIES = [
  { key: "hotel", label: "Hotel Rates", kind: "hotel" },
  { key: "transport", label: "Transport Rates", kind: "transport" },
  { key: "ziyarat", label: "Ziyarat Rates", kind: "ziyarat" },
  { key: "visa", label: "Visa Rates", kind: "visa" },
  { key: "umrah", label: "Umrah Package Rates", kind: "service",
    category: "Umrah Package" },
  { key: "hajj", label: "Hajj Package Rates", kind: "service",
    category: "Hajj Package" },
  { key: "ticketing", label: "Ticketing Rates", kind: "service",
    category: "Ticketing" },
  { key: "groupTicket", label: "Group Ticket Rates", kind: "service",
    category: "Group Ticket" },
  { key: "tour", label: "Tour Rates", kind: "service", category: "Tour" },
  { key: "other", label: "Other Service Rates", kind: "service",
    category: "" },
];

const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);
const isDay = (s) => /^\d{4}-\d{2}-\d{2}$/.test(s) &&
  !Number.isNaN(Date.parse(`${s}T00:00:00Z`)) &&
  new Date(`${s}T00:00:00Z`).toISOString().slice(0, 10) === s;

/** `05/12/2026`, `5 Dec 2026`, `2026-12-05` or Excel's day number →
 * `2026-12-05`; else ''. */
function toDay(v) {
  const s = clip(v, 30);
  if (!s) return "";
  if (isDay(s.slice(0, 10))) return s.slice(0, 10);
  const m = /^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$/.exec(s);
  if (m) {
    const d = `${m[3]}-${m[2].padStart(2, "0")}-${m[1].padStart(2, "0")}`;
    return isDay(d) ? d : "";
  }
  // A date cell of an Excel sheet arrives as its day number.
  if (/^\d{5}(\.\d+)?$/.test(s)) {
    const n = Math.floor(Number(s));
    return n >= 36526 && n <= 73050
      ? new Date(Date.UTC(1899, 11, 30) + n * 86400000).toISOString()
        .slice(0, 10) : "";
  }
  // `5 Dec 2026`: a month has to be named, or a bare number would read
  // as a date.
  if (!/[a-z]{3}/i.test(s) || !/\d{4}/.test(s)) return "";
  const t = Date.parse(`${s} UTC`);
  return Number.isNaN(t) ? "" : new Date(t).toISOString().slice(0, 10);
}

const norm = (v) => String(v == null ? "" : v).trim().toLowerCase()
  .replace(/\s+/g, " ");
/** Two rows with the same identity are the same rate. */
const identityOf = (kind, row) =>
  KINDS[kind].identity.map((k) => norm(row[k])).join("|");
const rateKeys = (kind) => KINDS[kind].fields.filter((f) => f.rate)
  .map((f) => f.key);

/** Checks one typed or imported row. `input` is keyed by field key. */
function validateRow(kind, input) {
  const spec = KINDS[kind];
  const errors = [];
  const row = {};
  for (const f of spec.fields) {
    const raw = (input || {})[f.key];
    if (f.type === "num") {
      const s = clip(raw, 30).replace(/,/g, "");
      if (!s) continue;
      const n = Number(s);
      if (!Number.isFinite(n) || n < 0) {
        errors.push(`${f.label}: "${clip(raw, 20)}" is not an amount`);
      } else row[f.key] = n;
    } else if (f.type === "day") {
      const s = clip(raw, 30);
      if (!s) continue;
      const d = toDay(s);
      if (!d) errors.push(`${f.label}: "${s}" is not a date`);
      else row[f.key] = d;
    } else {
      const s = clip(raw, f.key === "notes" || f.key === "terms" ? 600 : 160);
      if (s) row[f.key] = s;
      else if (f.required) errors.push(`${f.label} is missing`);
    }
  }
  if (row.validFrom && row.validTo && row.validTo < row.validFrom) {
    errors.push("Valid To is before Valid From");
  }
  if (!rateKeys(kind).some((k) => row[k] > 0)) {
    errors.push("At least one rate is needed");
  }
  if (!row.currency) row.currency = "SAR";
  return { ok: errors.length === 0, row, errors };
}

const slug = (s) => norm(s).replace(/[^a-z0-9]+/g, "-")
  .replace(/^-|-$/g, "").slice(0, 60);
function newId(kind, row, rows) {
  const base = `${kind}-${slug([row.name, row.roomType || row.vehicle ||
    row.duration || row.category].filter(Boolean).join(" ")) || "rate"}`;
  const used = new Set(rows.map((r) => r.id));
  let id = base;
  for (let n = 2; used.has(id); n++) id = `${base}-${n}`;
  return id;
}

/** The rates of a row as text, for the history. */
const ratesText = (kind, row) => rateKeys(kind)
  .filter((k) => row[k] != null && row[k] !== "")
  .map((k) => `${KINDS[kind].fields.find((f) => f.key === k).label} ` +
    `${row[k]}`).join(", ");
const rateChanged = (kind, a, b) => rateKeys(kind)
  .some((k) => Number(a[k] || 0) !== Number(b[k] || 0)) ||
  norm(a.currency) !== norm(b.currency);

/**
 * Adds a rate, or changes the one with `input.id`. Answers the new
 * list and what to write in the history; `rateUpdatedAt` moves only
 * when a rate itself changed.
 */
function applySave(kind, rows, input, who, at) {
  const v = validateRow(kind, input);
  if (!v.ok) return { ok: false, error: v.errors.join(". ") + "." };
  const id = clip((input || {}).id, 120);
  const at0 = rows.findIndex((r) => r.id === id);
  if (id && at0 < 0) return { ok: false, error: "That rate was not found." };
  const twin = rows.find((r) => r.id !== id && r.archived !== true &&
    identityOf(kind, r) === identityOf(kind, v.row));
  if (twin) {
    return { ok: false, error: "The same rate already exists " +
      `(${twin.name}). Change that one, or give this one its own validity ` +
      "dates." };
  }
  const stamp = { updatedAt: at, updatedBy: who.email,
    updatedByName: who.name };
  if (at0 < 0) {
    const row = { ...v.row, id: newId(kind, v.row, rows), active: true,
      archived: false, createdAt: at, rateUpdatedAt: at, ...stamp,
      source: "admin" };
    return { ok: true, rows: [...rows, row], row, event: { action: "added",
      before: "", after: ratesText(kind, row) } };
  }
  const prev = rows[at0];
  const moved = rateChanged(kind, prev, v.row);
  const row = { ...v.row, id: prev.id, active: prev.active !== false,
    archived: prev.archived === true, createdAt: prev.createdAt || "",
    source: prev.source || "migrated",
    rateUpdatedAt: moved ? at : (prev.rateUpdatedAt || ""), ...stamp,
    ...(prev.isTest ? { isTest: true } : {}) };
  const next = rows.slice();
  next[at0] = row;
  return { ok: true, rows: next, row, event: {
    action: moved ? "rate changed" : "details changed",
    before: moved ? ratesText(kind, prev) : "",
    after: moved ? ratesText(kind, row) : "" } };
}

/** Switch a rate off or on, archive, restore, or delete it for good.
 * Delete removes the row itself (owner, 22 Dec: archive is not
 * delete); the history event the route writes is what remains. */
function applyState(kind, rows, id, op, who, at) {
  const i = rows.findIndex((r) => r.id === id);
  if (i < 0) return { ok: false, error: "That rate was not found." };
  if (op === "delete") {
    const row = rows[i];
    return { ok: true, rows: rows.filter((r) => r.id !== id), row,
      event: { action: "deleted", before: ratesText(kind, row),
        after: "" } };
  }
  const change = { deactivate: { active: false }, activate: { active: true },
    archive: { archived: true, active: false },
    restore: { archived: false, active: true } }[op];
  if (!change) return { ok: false, error: "Unknown action." };
  const row = { ...rows[i], ...change, updatedAt: at, updatedBy: who.email,
    updatedByName: who.name };
  const next = rows.slice();
  next[i] = row;
  return { ok: true, rows: next, row, event: { action: {
    deactivate: "switched off", activate: "switched on",
    archive: "archived", restore: "restored" }[op], before: "", after: "" } };
}

/** Is this rate on offer on `today` (YYYY-MM-DD)? */
const isCurrent = (row, today) => !!row && row.active !== false &&
  row.archived !== true && (!row.validFrom || row.validFrom <= today) &&
  (!row.validTo || row.validTo >= today);

/** Why a rate is not on offer, or 'Current'. */
function standing(row, today) {
  if (row.archived === true) return "Archived";
  if (row.active === false) return "Inactive";
  if (row.validTo && row.validTo < today) return "Expired";
  if (row.validFrom && row.validFrom > today) return "Not yet valid";
  return "Current";
}

/** A rate as the quotation desk receives it: nothing internal. */
function publicRow(kind, row) {
  const out = { ...row };
  for (const k of ["notes", "vendor", "costAdult", "updatedAt", "updatedBy",
    "updatedByName", "rateUpdatedAt", "createdAt", "source", "archived",
    "standing"]) delete out[k];
  return out;
}

/** Sheet headings → field keys, forgiving of case and spacing. */
function mapHeader(kind, header) {
  const by = {};
  for (const f of KINDS[kind].fields) {
    by[norm(f.label)] = f.key;
    by[norm(f.key)] = f.key;
  }
  Object.assign(by, { "valid until": "validTo", "hotel": "name",
    "rate per night": "b2cAdult", "selling rate": "b2cAdult",
    "supplier/vendor": "vendor", "vendor": "vendor", "notes": "notes",
    "star rating": "stars", "occupancy": "basis" });
  return header.map((h) => by[norm(h)] || "");
}

/**
 * What an import would do, without doing it. `mode`: add (new rows
 * only; a row already here is a conflict), update (a row already here
 * takes the sheet's values), skip (a row already here is left).
 */
function planImport(kind, rows, header, lines, mode, who, at, category = "") {
  const keys = mapHeader(kind, header);
  const unknown = header.filter((h, i) => !keys[i] && clip(h, 60));
  const missing = KINDS[kind].fields.filter((f) => f.required &&
    !keys.includes(f.key)).map((f) => f.label);
  const out = { add: [], update: [], skip: [], conflict: [], error: [],
    unknown, missing, rows };
  if (missing.length) return out;
  let next = rows.slice();
  const seen = new Map();
  lines.forEach((cells, n) => {
    const line = n + 2;
    if (!cells.some((c) => clip(c, 5))) return;
    const input = {};
    keys.forEach((k, i) => { if (k) input[k] = cells[i]; });
    // Imported into a named tab (Ticketing, Tour…): the row belongs
    // to that tab whatever the sheet's Category column says, or it
    // lands where the picker never looks (owner, 22 Dec).
    if (category && KINDS[kind].fields.some((f) => f.key === "category")) {
      input.category = category;
    }
    const v = validateRow(kind, input);
    const name = clip(input.name, 80) || `row ${line}`;
    if (!v.ok) {
      out.error.push({ line, name, why: v.errors.join(". ") });
      return;
    }
    const ident = identityOf(kind, v.row);
    if (seen.has(ident)) {
      out.error.push({ line, name, why:
        `the same rate is on line ${seen.get(ident)} of this sheet` });
      return;
    }
    seen.set(ident, line);
    const twin = next.find((r) => r.archived !== true &&
      identityOf(kind, r) === ident);
    if (!twin) {
      const r = applySave(kind, next, v.row, who, at);
      next = r.rows;
      out.add.push({ line, name, row: { ...r.row, source: "import" },
        after: r.event.after });
      next[next.length - 1] = { ...r.row, source: "import" };
      return;
    }
    if (mode === "skip") {
      out.skip.push({ line, name });
    } else if (mode === "update") {
      const r = applySave(kind, next, { ...v.row, id: twin.id }, who, at);
      if (r.event.action === "details changed" &&
          JSON.stringify(publicRow(kind, twin)) ===
          JSON.stringify(publicRow(kind, r.row))) {
        out.skip.push({ line, name });
        return;
      }
      next = r.rows;
      out.update.push({ line, name, id: twin.id, before: r.event.before,
        after: r.event.after, action: r.event.action });
    } else {
      out.conflict.push({ line, name, why: "already in the rate list" });
    }
  });
  out.rows = next;
  return out;
}

/** The headings of a kind's import sheet, with one example line. */
function template(kind) {
  const f = KINDS[kind].fields;
  return { header: f.map((x) => x.label) };
}

module.exports = { KINDS, CATEGORIES, validateRow, identityOf, applySave,
  applyState, isCurrent, standing, publicRow, mapHeader, planImport,
  template, toDay, rateKeys, ratesText, clip };
