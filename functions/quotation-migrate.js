/**
 * Quotation MIGRATION tooling — the one-time sheet -> web-native data
 * copy (PLAN.md §3, Phase A Batch 5).
 *
 * ── WHAT THIS IS ────────────────────────────────────────────────────────
 *
 * An OFFLINE tool. It reads a sheet EXPORT (files on disk — never a
 * live sheet connection; owner directive 2026-11-26: the Google Sheet
 * is NOT integrated with the web app in any way, the migration is a
 * one-time copy at cutover) and transforms it into the native
 * Firestore shapes Batches 1–2 established. DRY-RUN BY DEFAULT: the
 * transform produces a plan + a written report and writes NOTHING.
 * Apply writes ONLY to a test namespace (hard-refuses production —
 * see assertTestTarget). Nothing in server/ calls this module; the
 * CLI is tool/migrate/quotation-migrate.mjs.
 *
 * ── INPUT CONTRACT (UNVERIFIED — the plan leaves the read route to
 * Phase A, PLAN.md §3) ──────────────────────────────────────────────────
 *
 * One file per workbook tab, named after the tab ("CENTRAL QUOTATION
 * DATABASE.csv"), first row = the verbatim header row documented in
 * S1-WORKBOOK-TABS.md. CSV (the workbook's own per-tab download) or
 * JSON (array of row objects keyed by header). Rows are mapped by
 * header NAME, never by column position. Column inventories below
 * are S1's live reads (2026-11-10); anything in an export that S1
 * does not name is preserved verbatim and reported, never dropped.
 *
 * ── FIDELITY RULES ──────────────────────────────────────────────────────
 *
 * - Nothing is invented: a blank cell stays blank/null, an
 *   unparseable value is carried verbatim + reported as a conflict,
 *   an unknown vocabulary value is kept verbatim + reported.
 * - Every source row is preserved: quotation and booking docs carry
 *   `sheetRow` (the full raw export row) and quotations also carry
 *   `sheetSnapshotRaw` (the Data JSON column verbatim) +
 *   `sheetSnapshot` (parsed, when it parses). The Data JSON schema
 *   itself is UNVERIFIED (V-19), so totals come from the documented
 *   money COLUMNS; the snapshot is preserved for the day the schema
 *   is read (plan §3.2 "Data JSON is authoritative" cannot be
 *   implemented blind — recorded, not guessed).
 * - Duplicates are DETECTED and REPORTED, never merged. The known
 *   case is BKG-0041, present in both booking tabs (S1 §10/§11,
 *   S4 G-20): rows with Booking Status 'Moved' are superseded archive
 *   copies (BKG-0041, resolved 2026-11-28 — BKG-0041-EVIDENCE.md) and are
 *   SKIPPED before duplicate detection (reported moved_booking_skipped);
 *   a duplicated booking id with NO 'Moved' copy is still BLOCKED pending
 *   an owner ruling (plan §3.4).
 * - Payments are never synthesised (plan §3.2): `payments[]` comes
 *   only from actual PAYMENTS-tab rows (the tab is documented
 *   empty); aggregates migrate as the sheet's own stored columns.
 * - Secrets are never read into output: SYSTEM SETTINGS is not
 *   imported at all (machine config; the web has its own) — only
 *   its Rate Version value is recorded in the report (plan §3.1).
 *
 * ── NUMBERING (plan §3.3) ───────────────────────────────────────────────
 *
 * Counters seed from QUOTATION NUMBER CONTROL: native `n` = the
 * sheet's Issued, so the next native issue = the sheet's Next.
 * Missing sequences are detected from the export and recorded in
 * `settings/quotationNumberGaps` with their documented dispositions
 * (S4 G-05: 9 UNKNOWN + 3 suspected-test + 1 deleted). A gap's full
 * MFLY number (with type code) is resolved from _DELETED
 * QUOTATIONS / AUDIT LOG / _HELPERS when the export carries them;
 * unresolved gaps keep seq+year and are reported (the Batch 4
 * integrity job matches gaps by full number, so an unresolved gap
 * will read as unexplained there until the live sheet closes it).
 */

const crypto = require("crypto");
const {
  TYPE_CODES, STATUSES, MASTER_KINDS, VOUCHER_SCOPES,
  parseMflyNumber, computeRateVersion, recomputeRateVersion,
} = require("./quotation-native");

/** The production Firebase project (PLAN.md §1.10) — apply refuses it. */
const PRODUCTION_PROJECT = "mavensfly";

/** Era boundary: the 12 Sep 2026 RESET (S4 G-08). Audit entries
 * before this Karachi date are era-flagged (plan §3.5). */
const ERA_BOUNDARY = "2026-09-12";

/** The 13 documented missing quotation sequences (S4 G-05 / plan
 * §1.2), with their documented dispositions. Anything detected
 * outside this list is reported UNEXPLAINED — never given an
 * invented story. */
const DOCUMENTED_GAPS = {
  quotation: {
    1: "UNKNOWN — issued before save, no audit entry (GS-READ #2); owner dropped deeper investigation (D-19)",
    100: "UNKNOWN — issued before save, no audit entry (GS-READ #2); owner dropped deeper investigation (D-19)",
    109: "UNKNOWN — issued before save, no audit entry (GS-READ #2); owner dropped deeper investigation (D-19)",
    128: "UNKNOWN — issued before save, no audit entry (GS-READ #2); owner dropped deeper investigation (D-19)",
    140: "UNKNOWN — issued before save, no audit entry (GS-READ #2); owner dropped deeper investigation (D-19)",
    142: "UNKNOWN — issued before save, no audit entry (GS-READ #2); owner dropped deeper investigation (D-19)",
    146: "UNKNOWN — issued before save, no audit entry (GS-READ #2); owner dropped deeper investigation (D-19)",
    198: "UNKNOWN — issued before save, no audit entry (GS-READ #2); owner dropped deeper investigation (D-19)",
    244: "Strongly suspected test number — 21 Sep 2026 V3 run (S4 G-05)",
    245: "Strongly suspected test number — 21 Sep 2026 V3 run (S4 G-05)",
    246: "Strongly suspected test number — 21 Sep 2026 V3 run (S4 G-05)",
    275: "UNKNOWN — issued before save, no audit entry (GS-READ #2); owner dropped deeper investigation (D-19)",
  },
};

/* ── CSV parsing (RFC-4180-ish; the Data JSON column needs it) ───── */

/**
 * Parses CSV text into rows of strings. Handles quoted fields,
 * embedded commas/newlines, doubled quotes, CRLF. A trailing empty
 * line is dropped. No header interpretation here.
 */
function parseCsv(text) {
  const rows = [];
  let row = [];
  let field = "";
  let inQuotes = false;
  const s = String(text || "");
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (inQuotes) {
      if (c === '"') {
        if (s[i + 1] === '"') { field += '"'; i++; }
        else inQuotes = false;
      } else field += c;
    } else if (c === '"') {
      inQuotes = true;
    } else if (c === ",") {
      row.push(field); field = "";
    } else if (c === "\n" || c === "\r") {
      if (c === "\r" && s[i + 1] === "\n") i++;
      row.push(field); field = "";
      rows.push(row); row = [];
    } else field += c;
  }
  if (field !== "" || row.length) { row.push(field); rows.push(row); }
  return rows.filter((r) => r.some((v) => String(v).trim() !== ""));
}

/** CSV text -> row objects keyed by the (trimmed) header row. */
function csvToRows(text) {
  const grid = parseCsv(text);
  if (!grid.length) return { headers: [], rows: [] };
  const headers = grid[0].map((h) => String(h || "").trim());
  const rows = grid.slice(1).map((cells) => {
    const o = {};
    headers.forEach((h, i) => { if (h) o[h] = cells[i] === undefined ? "" : cells[i]; });
    return o;
  });
  return { headers, rows };
}

/* ── Value parsers (never invent: unparseable -> raw + conflict) ─── */

/** Trimmed string, "" for null/undefined. */
const txt = (v) => (v === null || v === undefined ? "" : String(v).trim());

/** Number or null. Blank -> null. Thousands commas stripped (the
 * sheet formats money with commas). Non-numeric -> { ok:false }. */
function parseNum(v) {
  const s = txt(v);
  if (s === "") return { value: null, ok: true };
  const n = Number(s.replace(/,/g, "").replace(/\s+/g, ""));
  return Number.isFinite(n) ? { value: n, ok: true } : { value: s, ok: false };
}

/** Boolean or null(unknown). Sheets exports TRUE/FALSE; Yes/No and
 * 1/0 also accepted. Blank -> null. */
function parseBool(v) {
  const s = txt(v).toLowerCase();
  if (s === "") return null;
  if (["true", "yes", "1", "✓", "active"].includes(s)) return true;
  if (["false", "no", "0", "inactive"].includes(s)) return false;
  return null;
}

const MONTHS = { jan: 1, feb: 2, mar: 3, apr: 4, may: 5, jun: 6,
  jul: 7, aug: 8, sep: 9, oct: 10, nov: 11, dec: 12 };
const pad2 = (n) => String(n).padStart(2, "0");
const dayStr = (y, m, d) =>
  (m >= 1 && m <= 12 && d >= 1 && d <= 31)
    ? `${y}-${pad2(m)}-${pad2(d)}` : null;

/**
 * A sheet date -> `yyyy-MM-dd`, or null. Accepted: ISO date,
 * ISO datetime (date part), M/D/YYYY (the workbook locale is en_US,
 * S1 header; D/M only when the first component cannot be a month),
 * "D Mon YYYY" / "Mon D, YYYY". The raw string is always preserved
 * by the caller (sheetRow), so a locale surprise loses nothing.
 */
function parseDay(v) {
  const s = txt(v);
  if (!s) return null;
  let m = s.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (m) return dayStr(+m[1], +m[2], +m[3]);
  m = s.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})/);
  if (m) {
    const a = +m[1]; const b = +m[2]; const y = +m[3];
    // en_US workbook: M/D. Swap only when a cannot be a month.
    return a > 12 ? dayStr(y, b, a) : dayStr(y, a, b);
  }
  m = s.match(/^(\d{1,2})[\s-]+([A-Za-z]{3,9})[\s,]+(\d{4})/);
  if (m && MONTHS[m[2].slice(0, 3).toLowerCase()]) {
    return dayStr(+m[3], MONTHS[m[2].slice(0, 3).toLowerCase()], +m[1]);
  }
  m = s.match(/^([A-Za-z]{3,9})[\s]+(\d{1,2}),?\s+(\d{4})/);
  if (m && MONTHS[m[1].slice(0, 3).toLowerCase()]) {
    return dayStr(+m[3], MONTHS[m[1].slice(0, 3).toLowerCase()], +m[2]);
  }
  return null;
}

/**
 * A sheet timestamp -> ISO. Sheet wall-clock is Asia/Karachi (the
 * workbook timezone, S1 header; PKT is UTC+5, no DST). Date-only
 * values stay date-only (no invented time-of-day). Unparseable ->
 * the raw string (caller reports it).
 */
function parseTimestamp(v) {
  const s = txt(v);
  if (!s) return "";
  const day = parseDay(s);
  if (!day) return s;
  const t = s.match(/(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(AM|PM)?/i);
  if (!t) return day;
  let hh = +t[1];
  const ampm = (t[4] || "").toUpperCase();
  if (ampm === "PM" && hh < 12) hh += 12;
  if (ampm === "AM" && hh === 12) hh = 0;
  const utc = new Date(Date.UTC(
    +day.slice(0, 4), +day.slice(5, 7) - 1, +day.slice(8, 10),
    hh - 5, +t[2], +(t[3] || 0)));
  return utc.toISOString();
}

/** TEST-named record (GS-READ #7: test quotations stay in the DB
 * as TEST-named records; S1 §18/§22/§12 TEST fixtures). */
const isTestName = (name) => /\bTEST\b/i.test(txt(name));

/** Deterministic doc id for id-less rows (audit, rate log):
 * sha256 over the row content + its occurrence index within the
 * export, so re-running the SAME export writes the SAME ids. */
function stableId(prefix, parts) {
  const h = crypto.createHash("sha256")
    .update(parts.map((p) => String(p ?? "")).join("\u0001")).digest("hex");
  return `${prefix}-${h.slice(0, 24)}`;
}

/** Slug for master row ids (rateVersion sorts by id || name). */
const slug = (s) => txt(s).toLowerCase()
  .replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 60) || "row";

/* ── Column maps (S1 live reads, 2026-11-10) ───────────────────────
 *
 * Each entry: sheet header -> native key + value kind. Kinds:
 * text | num | bool | day | ts | raw (verbatim string). A header in
 * the export that is NOT in the map is preserved verbatim under its
 * own name and reported — the maps are the documented columns, the
 * preservation is the safety net (S1 itself notes a possible 17th
 * TRANSPORT column it does not name). */

const MASTER_MAPS = {
  hotel: {
    "Hotel Name": ["name", "text"], "City": ["city", "text"],
    "Stars": ["stars", "text"], "Meters from Haram": ["metersFromHaram", "text"],
    "Room Type": ["roomType", "text"], "B2B Rate": ["b2bAdult", "num"],
    "B2C Rate": ["b2cAdult", "num"], "Currency": ["currency", "text"],
    "Rate Basis": ["basis", "text"], "B2B Child Rate": ["b2bChild", "num"],
    "B2B Infant Rate": ["b2bInfant", "num"], "B2C Child Rate": ["b2cChild", "num"],
    "B2C Infant Rate": ["b2cInfant", "num"],
    "Child Pricing": ["childInfantRule", "text"],
    "Infant Pricing": ["infantPricing", "text"], "Meal Plan": ["mealPlan", "text"],
    "Season": ["season", "text"], "Valid From": ["validFrom", "day"],
    "Valid To": ["validTo", "day"], "Notes": ["notes", "text"],
    "Active": ["active", "bool"], "Extra Bed Rate": ["extraBedRateSar", "num"],
  },
  visa: {
    "Visa Name": ["name", "text"], "Visa Type": ["visaType", "text"],
    "Duration (days)": ["duration", "text"], "BRN Required": ["brnRequired", "text"],
    "B2B Adult Rate": ["b2bAdult", "num"], "B2B Child Rate": ["b2bChild", "num"],
    "B2B Infant Rate": ["b2bInfant", "num"], "B2C Adult Rate": ["b2cAdult", "num"],
    "B2C Child Rate": ["b2cChild", "num"], "B2C Infant Rate": ["b2cInfant", "num"],
    "Child Pricing": ["childInfantRule", "text"],
    "Infant Pricing": ["infantPricing", "text"], "Currency": ["currency", "text"],
    "Valid From": ["validFrom", "day"], "Valid To": ["validTo", "day"],
    "Notes": ["notes", "text"], "Active": ["active", "bool"],
  },
  transport: {
    "Service Name": ["name", "text"], "Category": ["category", "text"],
    "Route / Details": ["route", "text"], "Vehicle Type": ["vehicle", "text"],
    "Capacity": ["capacity", "text"], "Rate Basis": ["basis", "text"],
    "B2B Rate": ["b2bAdult", "num"], "B2C Rate": ["b2cAdult", "num"],
    "Currency": ["currency", "text"], "B2B Child Rate": ["b2bChild", "num"],
    "B2C Child Rate": ["b2cChild", "num"], "B2C Infant Rate": ["b2cInfant", "num"],
    "Child Pricing": ["childInfantRule", "text"],
    "Infant Pricing": ["infantPricing", "text"], "Notes": ["notes", "text"],
    "Active": ["active", "bool"],
  },
  ziyarat: {
    "Service Name": ["name", "text"], "Category": ["category", "text"],
    "Route / Details": ["route", "text"], "Vehicle Type": ["vehicle", "text"],
    "Capacity": ["capacity", "text"], "Rate Basis": ["basis", "text"],
    "B2B Rate": ["b2bAdult", "num"], "B2C Rate": ["b2cAdult", "num"],
    "Currency": ["currency", "text"], "B2B Child Rate": ["b2bChild", "num"],
    "B2C Child Rate": ["b2cChild", "num"], "B2C Infant Rate": ["b2cInfant", "num"],
    "Child Pricing": ["childInfantRule", "text"],
    "Infant Pricing": ["infantPricing", "text"], "Notes": ["notes", "text"],
    "Active": ["active", "bool"],
  },
  service: {
    "Service Name": ["name", "text"], "Category": ["category", "text"],
    "Section": ["section", "text"], "Destination": ["destination", "text"],
    "Details": ["details", "text"], "Rate Basis": ["basis", "text"],
    "B2B Adult Rate": ["b2bAdult", "num"], "B2B Child Rate": ["b2bChild", "num"],
    "B2B Infant Rate": ["b2bInfant", "num"], "B2C Adult Rate": ["b2cAdult", "num"],
    "B2C Child Rate": ["b2cChild", "num"], "B2C Infant Rate": ["b2cInfant", "num"],
    "Child Pricing": ["childInfantRule", "text"],
    "Infant Pricing": ["infantPricing", "text"], "Currency": ["currency", "text"],
    "Unit": ["unit", "text"], "Voucher Category": ["voucherCategory", "text"],
    "Terms": ["terms", "text"], "Display Order": ["displayOrder", "num"],
    "Notes": ["notes", "text"], "Active": ["active", "bool"],
    "Service ID": ["id", "text"],
  },
};

/** Master tab name (workbook) -> native kind (Batch 1 MASTER_KINDS). */
const MASTER_TABS = {
  "HOTEL MASTER": "hotel", "VISA MASTER": "visa",
  "TRANSPORT MASTER": "transport", "ZIYARAT MASTER": "ziyarat",
  "SERVICE CATALOG": "service",
};

/** Converts one value by kind; pushes a conflict when unparseable. */
function convert(kind, value, conflicts, where) {
  if (kind === "num") {
    const p = parseNum(value);
    if (!p.ok) {
      conflicts.push({ kind: "non_numeric_value", where,
        detail: `"${txt(value).slice(0, 40)}" is not a number — carried verbatim` });
    }
    return p.value;
  }
  if (kind === "bool") {
    const b = parseBool(value);
    if (b === null && txt(value) !== "") {
      conflicts.push({ kind: "unknown_boolean", where,
        detail: `"${txt(value).slice(0, 40)}" is not a known Active value — treated as inactive` });
      return false;
    }
    return b === true;
  }
  if (kind === "day") {
    const d = parseDay(value);
    if (!d && txt(value) !== "") {
      conflicts.push({ kind: "unparseable_date", where,
        detail: `"${txt(value).slice(0, 40)}" — carried verbatim` });
      return txt(value);
    }
    return d || "";
  }
  if (kind === "ts") {
    const t = parseTimestamp(value);
    if (t === txt(value) && txt(value) !== "" && !parseDay(value)) {
      conflicts.push({ kind: "unparseable_timestamp", where,
        detail: `"${txt(value).slice(0, 40)}" — carried verbatim` });
    }
    return t;
  }
  return txt(value);
}

/**
 * Maps one export row through a column map. Returns the native
 * object; unmapped headers are preserved verbatim under their own
 * names and collected in `unmapped` (a Set the caller reports).
 */
function mapRow(row, map, conflicts, where, unmapped) {
  const out = {};
  for (const [header, value] of Object.entries(row || {})) {
    const spec = map[header];
    if (!spec) {
      if (txt(value) !== "") { out[header] = txt(value); unmapped.add(header); }
      continue;
    }
    out[spec[0]] = convert(spec[1], value, conflicts, `${where} · ${header}`);
  }
  return out;
}

/** Masters -> `quotationMasters/{kind}` docs ({ rows: [...] },
 * workbook order preserved — Batch 1 readMasters shape). */
function buildMasters(tabs, conflicts) {
  const docs = [];
  const byKind = {};
  const unmapped = new Set();
  const stats = {};
  for (const [tab, kind] of Object.entries(MASTER_TABS)) {
    const rows = tabs[tab] || [];
    const seen = new Map();
    const mapped = rows.map((row, i) => {
      const r = mapRow(row, MASTER_MAPS[kind], conflicts,
        `${tab} row ${i + 2}`, unmapped);
      // Stable id (rateVersion sorts by id || name): slug of the
      // identifying fields, de-duplicated in stored order.
      if (!r.id) {
        const ident = [r.name, r.roomType, r.vehicle, r.duration]
          .filter(Boolean).join(" ");
        let id = `${kind}-${slug(ident)}`;
        const n = (seen.get(id) || 0) + 1;
        seen.set(id, n);
        if (n > 1) id = `${id}-${n}`;
        r.id = id;
      }
      // TEST fixtures import flagged + inactive (plan §3.1).
      if (isTestName(r.name)) { r.isTest = true; r.active = false; }
      return r;
    });
    byKind[kind] = mapped;
    stats[kind] = {
      rows: mapped.length,
      active: mapped.filter((r) => r.active !== false).length,
      test: mapped.filter((r) => r.isTest === true).length,
    };
    if (rows.length) {
      docs.push({ collection: "quotationMasters", id: kind,
        data: { rows: mapped, source: "migrated" } });
    }
  }
  return { docs, byKind, stats, unmapped: [...unmapped] };
}

/** QUOTATION TYPES -> settings/quotationTypes (S1 §36 columns). */
function buildQuotationTypes(tabs, conflicts) {
  const rows = tabs["QUOTATION TYPES"] || [];
  if (!rows.length) return { docs: [], types: [] };
  const types = rows.map((row, i) => {
    const code = txt(row["Code"]);
    if (code && !TYPE_CODES.includes(code)) {
      conflicts.push({ kind: "unknown_type_code",
        where: `QUOTATION TYPES row ${i + 2}`,
        detail: `code "${code}" is outside the known 8 — carried verbatim` });
    }
    return {
      name: txt(row["Quotation Type"]), code,
      documentTitle: txt(row["Document Title"]),
      sections: txt(row["Sections"]), pdfKicker: txt(row["PDF Kicker"]),
      active: parseBool(row["Active"]) === true,
      order: parseNum(row["Order"]).value,
      notes: txt(row["Notes"]),
    };
  });
  return { types, docs: [{ collection: "settings", id: "quotationTypes",
    data: { types, source: "migrated" } }] };
}

/** LISTS -> settings/quotationLists. The tab is column-per-list
 * (S1 §29): transpose, non-empty values in stored order. */
function buildLists(tabs) {
  const rows = tabs["LISTS"] || [];
  if (!rows.length) return { docs: [], lists: {} };
  const lists = {};
  for (const header of Object.keys(rows[0])) {
    if (!header) continue;
    const key = header.toLowerCase().replace(/[^a-z0-9]+(.)/g,
      (_, c) => c.toUpperCase()).replace(/[^a-zA-Z0-9]/g, "");
    lists[key || header] = rows.map((r) => txt(r[header])).filter(Boolean);
  }
  return { lists, docs: [{ collection: "settings", id: "quotationLists",
    data: { lists, source: "migrated" } }] };
}

/** COMPANY SETTINGS aliases -> settings/quotation proven fields
 * (S1 §27 setting names; matched case-insensitively). The full
 * Setting->Value map is preserved verbatim under sheetSettings. */
const SETTING_ALIASES = {
  "default roe": "roeDefault", "default quotation validity": "validityDays",
  "default quotation validity (days)": "validityDays",
  "shared cost allocation": "allocationRule",
  "company name": "companyName", "tagline": "tagline",
  "address": "address", "email": "email", "website": "website",
  "logo url": "logoUrl", "default client type": "defaultClientType",
  "default discount type": "defaultDiscountType",
  "auto-expire quotations": "autoExpire", "pdf folder name": "pdfFolderName",
  "payment note": "paymentNote", "footer text": "footerText",
  "voucher support line": "voucherSupportLine",
  "voucher footer": "voucherFooter",
  "umrah manager phone": "umrahManagerPhone",
  "umrah support phone": "umrahSupportPhone",
  "b2b support phone": "b2bSupportPhone",
};

function buildCompanySettings(tabs, conflicts, sheetRateVersion) {
  const rows = tabs["COMPANY SETTINGS"] || [];
  const sheetSettings = {};
  const out = {};
  for (const row of rows) {
    const name = txt(row["Setting"]);
    if (!name) continue;
    const value = txt(row["Value"]);
    sheetSettings[name] = value;
    const key = SETTING_ALIASES[name.toLowerCase()];
    if (key) out[key] = value;
    const term = name.toLowerCase().match(/^term\s*(\d)$/);
    if (term) {
      out.terms = out.terms || [];
      out.terms[Number(term[1]) - 1] = value;
    }
    const vterm = name.toLowerCase().match(/^voucher term\s*(\d)$/);
    if (vterm) {
      out.voucherTerms = out.voucherTerms || [];
      out.voucherTerms[Number(vterm[1]) - 1] = value;
    }
    if (name.toLowerCase() === "brand primary colour" ||
        name.toLowerCase() === "brand primary color") {
      out.brand = { ...(out.brand || {}), navy: value };
    }
    if (name.toLowerCase() === "brand accent colour" ||
        name.toLowerCase() === "brand accent color") {
      out.brand = { ...(out.brand || {}), gold: value };
    }
  }
  // Numeric proven fields (readQuotationSettings expects numbers).
  for (const k of ["roeDefault", "validityDays"]) {
    if (out[k] !== undefined) {
      const p = parseNum(out[k]);
      if (p.ok && p.value !== null) out[k] = p.value;
      else if (txt(out[k]) !== "") {
        conflicts.push({ kind: "non_numeric_setting",
          where: `COMPANY SETTINGS · ${k}`,
          detail: `"${txt(out[k]).slice(0, 40)}" — carried verbatim` });
      }
    }
  }
  // The allocation conflict (plan §1.1): live "Adults & children"
  // (S1 §27) vs guide default "All travellers". The live value is
  // carried as data; the conflict is flagged for the owner, never
  // silently decided (Batch 1 left it UNSET for exactly this).
  if (out.allocationRule) {
    conflicts.push({ kind: "allocation_rule_conflict",
      where: "COMPANY SETTINGS · Shared Cost Allocation",
      detail: `live value "${out.allocationRule}" carried; guide default is ` +
        `"All travellers" (S2 §(i).3) — confirm before native pricing relies on it` });
  }
  out.sheetSettings = sheetSettings;
  if (sheetRateVersion) out.sheetRateVersion = sheetRateVersion;
  out.source = "migrated";
  return { settings: out, docs: rows.length
    ? [{ collection: "settings", id: "quotation", data: out }] : [] };
}

/** Reads ONLY the Rate Version value from SYSTEM SETTINGS (the
 * sheet fingerprint, recorded alongside — plan §3.1). The tab is
 * otherwise NOT imported and no secret value is ever copied. */
function readSheetRateVersion(tabs) {
  for (const row of (tabs["SYSTEM SETTINGS"] || [])) {
    if (txt(row["Setting"]).toLowerCase() === "rate version") {
      return txt(row["Value"]);
    }
  }
  return "";
}

/* ── Quotations + line items + payments (plan §3.2) ─────────────── */

/** LINE ITEMS columns (S1 §17) -> native line keys. The Dart line
 * buckets take their documented fields; every other column is
 * preserved under a camelCase key (lossless). */
const LINE_MAP = {
  "Section": ["section", "text"], "Category": ["category", "text"],
  "Item": ["item", "text"], "Details": ["details", "text"],
  "City": ["city", "text"], "Stars": ["stars", "text"],
  "Meters": ["metersFromHaram", "text"], "Room Type": ["roomType", "text"],
  "Rooms": ["rooms", "num"], "Persons / Qty": ["qty", "num"],
  "Check-in / Date": ["checkIn", "day"], "Check-out": ["checkOut", "day"],
  "Nights": ["nights", "num"], "Basis": ["basis", "text"],
  "Rate": ["rate", "num"], "Currency": ["currency", "text"],
  "Total (SAR)": ["totalSar", "num"], "Saved At": ["savedAt", "ts"],
  "Master Rate": ["masterRate", "num"], "Rate Note": ["overrideNote", "text"],
  "Original Amount": ["originalAmount", "num"], "ROE Used": ["roeUsed", "num"],
  "Rate (SAR)": ["rateSar", "num"], "Pax Category": ["paxCategory", "text"],
  "Package": ["package", "text"], "Package Name": ["packageName", "text"],
};

/** Which Dart bucket a LINE ITEMS Section belongs to. The Section
 * vocabulary is UNVERIFIED (the form blocks are HOTEL
 * ACCOMMODATION / VISA SERVICES / TRANSPORT & ZIYARAT / FLIGHTS,
 * TOURS & OTHER SERVICES — S1 §4; the catalog Section values are
 * Hotel/Visa/Transport/Other — S2 §(a).5). Unrecognised sections
 * land in `unmapped` verbatim + a conflict — never dropped. */
function lineBucket(section) {
  const s = txt(section).toLowerCase();
  if (s.includes("hotel")) return "hotels";
  if (s.includes("visa")) return "visas";
  if (s.includes("transport") || s.includes("ziyarat")) return "transport";
  if (s.includes("flight") || s.includes("tour") || s.includes("other") ||
      s.includes("service")) return "services";
  return null;
}

/** Shapes one mapped LINE ITEMS row into its Dart bucket form,
 * keeping every preserved extra key alongside. */
function shapeLine(bucket, r) {
  const base = { ...r };
  delete base.section;
  if (bucket === "hotels") {
    // Sheet Per Room lines with a BLANK Rooms cell were priced by
    // the sheet as ONE room (stored line total = rate x nights,
    // e.g. MFLY-UMR-2026-0356). Storing null there makes the
    // builder read rooms as 0 and price the line at 0, disagreeing
    // with the stored quotation total — normalise blank to 1 for
    // Per Room lines only; every other value is carried verbatim.
    const rooms = (r.rooms === null || r.rooms === undefined) &&
        txt(r.basis) === "Per Room" ? 1 : r.rooms;
    return { ...base, rooms, hotel: r.item || "", pax: r.qty ?? null };
  }
  if (bucket === "visas") {
    return { ...base, visaType: r.item || "",
      category: r.paxCategory || r.category || "", pax: r.qty ?? null };
  }
  if (bucket === "transport") {
    return { ...base, service: r.item || "", route: r.details || "",
      date: r.checkIn || "" };
  }
  return { ...base, service: r.item || "", date: r.checkIn || "" };
}

/** Drive file id from a canonical Drive URL, else "" (the sheet's
 * "Last PDF" link format is UNVERIFIED — only the two canonical
 * shapes are extracted, everything else stays a bare URL). */
function driveFileIdFromUrl(url) {
  const s = txt(url);
  const m = s.match(/\/file\/d\/([A-Za-z0-9_-]+)/) ||
    s.match(/[?&]id=([A-Za-z0-9_-]+)/);
  return m ? m[1] : "";
}

/**
 * CENTRAL QUOTATION DATABASE + LINE ITEMS + PAYMENTS ->
 * `quotations/{number}` full docs (Batch 1 shape). Returns docs
 * plus stats (per-type counts, Net PKR sum, TEST count, orphan
 * lines, duplicate numbers).
 */
function buildQuotations(tabs, conflicts, typesByName) {
  const central = tabs["CENTRAL QUOTATION DATABASE"] || [];
  const lineRows = tabs["LINE ITEMS"] || [];
  const paymentRows = tabs["PAYMENTS"] || [];
  const unmappedCols = new Set();

  // Group lines + payments by quotation number.
  const linesByNumber = new Map();
  for (const row of lineRows) {
    const no = txt(row["Quotation No"]);
    if (!linesByNumber.has(no)) linesByNumber.set(no, []);
    linesByNumber.get(no).push(row);
  }
  const paymentsByNumber = new Map();
  for (const row of paymentRows) {
    const no = txt(row["Quotation No"]);
    if (!paymentsByNumber.has(no)) paymentsByNumber.set(no, []);
    paymentsByNumber.get(no).push(row);
  }
  if (paymentRows.length) {
    conflicts.push({ kind: "payments_tab_not_empty",
      where: "PAYMENTS",
      detail: `${paymentRows.length} row(s) found — the plan assumed an empty ` +
        `tab (S1 §16); rows are migrated into payments[] and flagged here` });
  }

  const docs = [];
  const seen = new Set();
  const duplicates = [];
  const perType = {};
  let netPkrSum = 0;
  let testCount = 0;
  let pdfPointers = 0;
  let fileIdsExtracted = 0;
  let snapshotParseFailures = 0;
  let unmappedLineCount = 0;
  const knownNumbers = new Set(central.map((r) => txt(r["Quotation No"])));

  central.forEach((row, i) => {
    const where = `CENTRAL QUOTATION DATABASE row ${i + 2}`;
    const number = txt(row["Quotation No"]);
    if (!number) {
      conflicts.push({ kind: "missing_quotation_number", where,
        detail: "row has no Quotation No — skipped (cannot be keyed)" });
      return;
    }
    if (seen.has(number)) { duplicates.push(number); return; }
    seen.add(number);
    const parsed = parseMflyNumber(number);
    if (!parsed || parsed.series !== "quotation") {
      conflicts.push({ kind: "unrecognised_quotation_number", where,
        detail: `"${number}" is not an MFLY quotation number — migrated verbatim` });
    }

    // Type: code verbatim, or name -> code via QUOTATION TYPES.
    let type = txt(row["Quotation Type"]);
    if (type && !TYPE_CODES.includes(type)) {
      const byName = typesByName.get(type.toLowerCase());
      if (byName) type = byName;
      else {
        conflicts.push({ kind: "unknown_quotation_type", where,
          detail: `"${type}" is neither a known code nor a QUOTATION TYPES ` +
            `name — carried verbatim` });
      }
    }
    if (parsed) type = type || parsed.typeCode;
    perType[type || "(blank)"] = (perType[type || "(blank)"] || 0) + 1;

    const status = txt(row["Status"]);
    if (status && !STATUSES.includes(status)) {
      conflicts.push({ kind: "unknown_status", where,
        detail: `"${status}" is outside the known vocabulary — carried verbatim` });
    }

    const num = (col) => {
      const p = parseNum(row[col]);
      if (!p.ok) {
        conflicts.push({ kind: "non_numeric_value", where: `${where} · ${col}`,
          detail: `"${txt(row[col]).slice(0, 40)}" — carried verbatim` });
      }
      return p.value;
    };
    const day = (col) => convert("day", row[col], conflicts, `${where} · ${col}`);
    const ts = (col) => convert("ts", row[col], conflicts, `${where} · ${col}`);

    const adults = num("Adults") || 0;
    const children = num("Children") || 0;
    const infants = num("Infants") || 0;
    const paxSum = adults + children + infants;
    const paxCol = num("Total Pax");
    const totalPax = paxCol === null ? paxSum : paxCol;
    if (paxCol !== null && paxCol !== paxSum) {
      conflicts.push({ kind: "pax_mismatch", where,
        detail: `Total Pax column ${paxCol} != Adults+Children+Infants ${paxSum} ` +
          `— column value kept` });
    }

    const netTotalPkr = num("Net PKR");
    if (typeof netTotalPkr === "number") netPkrSum += netTotalPkr;
    const paymentReceivedPkr = num("Payment Received");
    const remainingCol = num("Remaining");
    let remainingPkr = remainingCol;
    if (remainingPkr === null && typeof netTotalPkr === "number") {
      remainingPkr = netTotalPkr - (paymentReceivedPkr || 0);
    } else if (typeof remainingPkr === "number" &&
        typeof netTotalPkr === "number" &&
        Math.abs(remainingPkr - (netTotalPkr - (paymentReceivedPkr || 0))) > 0.01) {
      conflicts.push({ kind: "remaining_mismatch", where,
        detail: `Remaining column ${remainingPkr} != Net - Received ` +
          `${netTotalPkr - (paymentReceivedPkr || 0)} — column value kept` });
    }

    // Lines for this quotation.
    const lines = { hotels: [], visas: [], transport: [], services: [] };
    const unmapped = [];
    for (const lr of (linesByNumber.get(number) || [])) {
      const r = mapRow(lr, LINE_MAP, conflicts,
        `LINE ITEMS · ${number}`, unmappedCols);
      const bucket = lineBucket(lr["Section"]);
      if (!bucket) {
        unmapped.push(r);
        unmappedLineCount++;
        conflicts.push({ kind: "unmapped_line_section",
          where: `LINE ITEMS · ${number}`,
          detail: `Section "${txt(lr["Section"])}" not recognised — line kept ` +
            `under lines.unmapped` });
      } else {
        lines[bucket].push(shapeLine(bucket, r));
      }
    }
    if (unmapped.length) lines.unmapped = unmapped;

    // Payments (usually none — the tab is documented empty).
    const payments = (paymentsByNumber.get(number) || []).map((pr) => ({
      date: convert("day", pr["Payment Date"], conflicts,
        `PAYMENTS · ${number}`),
      method: txt(pr["Method"]), reference: txt(pr["Reference"]),
      amountPkr: parseNum(pr["Amount PKR"]).value,
      recordedBy: txt(pr["Recorded By"]), remarks: txt(pr["Remarks"]),
    }));

    // Data JSON snapshot (verbatim + parsed when possible).
    const snapshotRaw = txt(row["Data JSON"]);
    let snapshot = null;
    if (snapshotRaw) {
      try { snapshot = JSON.parse(snapshotRaw); }
      catch {
        snapshotParseFailures++;
        conflicts.push({ kind: "snapshot_parse_failure", where,
          detail: "Data JSON does not parse — raw string preserved" });
      }
    }

    const pdfUrl = txt(row["Last PDF"]);
    const driveFileId = pdfUrl ? driveFileIdFromUrl(pdfUrl) : "";
    if (pdfUrl) pdfPointers++;
    if (driveFileId) fileIdsExtracted++;

    const isTest = isTestName(row["Customer Name"]);
    if (isTest) testCount++;
    const deletedFlag = txt(row["DELETE"]) !== "" &&
      parseBool(row["DELETE"]) !== false;
    if (deletedFlag) {
      conflicts.push({ kind: "delete_flagged_row", where,
        detail: `DELETE column is set ("${txt(row["DELETE"]).slice(0, 30)}") — ` +
          `row migrated and flagged sheetDeleted, never silently dropped` });
    }

    const customer = {
      name: txt(row["Customer Name"]), contact: txt(row["Contact"]),
      whatsapp: txt(row["WhatsApp"]), email: txt(row["Email"]),
      nationality: txt(row["Nationality"]), city: txt(row["Departure City"]),
    };
    const quotation = {
      typeCode: type, clientType: txt(row["Client Type"]), customer,
      trip: {
        adults, children, infants,
        takeOff: day("Travel Date"), return: day("Return Date"),
        preparedBy: txt(row["Prepared By"]),
      },
      lines,
      pricing: {
        roe: num("ROE"), discountType: txt(row["Discount Type"]),
        discountValue: num("Discount Value"),
        grossTotalSar: num("Gross SAR"), grossTotalPkr: num("Gross PKR"),
        netTotalSar: num("Net SAR"), netTotalPkr,
      },
      payments, status,
    };
    const agentCode = txt(row["Agent Code"]);
    const agencyName = txt(row["Agency Name"]);
    if (agentCode || agencyName) {
      quotation.agent = { code: agentCode, name: agencyName };
    }

    const doc = {
      number,
      date: day("Quotation Date"),
      customer: customer.name,
      type,
      clientType: txt(row["Client Type"]),
      totalPax,
      netTotalPkr: netTotalPkr === null ? 0 : netTotalPkr,
      netTotalSar: num("Net SAR"),
      grossTotalPkr: num("Gross PKR"),
      grossTotalSar: num("Gross SAR"),
      status: status || "Draft",
      preparedBy: txt(row["Prepared By"]),
      theme: "premium",
      pdfUrl, driveFileId,
      updatedAt: ts("Last Updated"),
      source: "migrated",
      quotation,
      payments,
      paymentReceivedPkr: paymentReceivedPkr === null ? 0 : paymentReceivedPkr,
      remainingPkr,
      totalsSource: "migrated",
      workspaceCode: txt(row["Workspace Code"]) || "ADMIN",
      isTest,
      validUntil: day("Valid Until"),
      createdBy: txt(row["Staff Name"]) || txt(row["Prepared By"]),
      createdAt: ts("Created At"),
      updatedBy: txt(row["Staff Name"]) || txt(row["Prepared By"]),
      sheetSnapshotRaw: snapshotRaw,
      sheetRow: { ...row },
    };
    if (snapshot !== null) doc.sheetSnapshot = snapshot;
    if (deletedFlag) doc.sheetDeleted = true;
    docs.push({ collection: "quotations", id: number, data: doc });
  });

  for (const d of duplicates) {
    conflicts.push({ kind: "duplicate_quotation_number",
      where: "CENTRAL QUOTATION DATABASE",
      detail: `"${d}" appears more than once — first row migrated, ` +
        `later row(s) reported, never merged` });
  }

  // Orphan lines/payments (numbers with no CENTRAL row — possibly
  // reset-era remnants; reported, never resurrected).
  const orphanLines = [...linesByNumber.keys()]
    .filter((n) => n && !knownNumbers.has(n));
  const orphanLineCount = orphanLines
    .reduce((s, n) => s + linesByNumber.get(n).length, 0);
  if (orphanLineCount) {
    conflicts.push({ kind: "orphan_line_items", where: "LINE ITEMS",
      detail: `${orphanLineCount} line(s) reference ${orphanLines.length} ` +
        `quotation number(s) with no CENTRAL row (${orphanLines.slice(0, 5).join(", ")}` +
        `${orphanLines.length > 5 ? ", …" : ""}) — not migrated (era rule)` });
  }
  const orphanPayments = [...paymentsByNumber.keys()]
    .filter((n) => n && !knownNumbers.has(n));
  if (orphanPayments.length) {
    conflicts.push({ kind: "orphan_payments", where: "PAYMENTS",
      detail: `payment rows reference unknown quotation(s): ` +
        `${orphanPayments.slice(0, 5).join(", ")} — not migrated` });
  }

  return { docs, stats: {
    centralRows: central.length, migrated: docs.length, perType,
    netPkrSum, testCount, duplicates, pdfPointers, fileIdsExtracted,
    snapshotParseFailures, unmappedLineCount,
    lineRows: lineRows.length, orphanLineCount,
    paymentRows: paymentRows.length,
    unmappedColumns: [...unmappedCols],
  } };
}

/* ── Bookings + services + vouchers + agents (plan §3.4) ────────── */

/** BOOKING SERVICES columns (S1 §14) -> Batch 2 service shape.
 * Money-free by construction: the tab has no money columns and
 * none is copied. */
const SERVICE_MAP = {
  "Service No": ["serviceNo", "num"], "Category": ["category", "text"],
  "Service": ["service", "text"], "Details": ["details", "text"],
  "City": ["city", "text"], "Room Type": ["roomType", "text"],
  "Rooms": ["rooms", "num"], "Pax / Qty": ["pax", "num"],
  "Check-in / Date": ["checkIn", "day"], "Check-out": ["checkOut", "day"],
  "Nights": ["nights", "num"], "Vehicle": ["vehicle", "text"],
  "Stars": ["stars", "text"], "Distance": ["distance", "text"],
  "Confirmation No": ["confirmationNo", "text"],
  "Package": ["package", "text"], "Hotel Name": ["hotelName", "text"],
};

/**
 * B2B + B2C CONFIRMED BOOKINGS + BOOKING SERVICES ->
 * `quotationBookings/{number}` (Batch 2 shape, clientType from the
 * tab of origin). A Booking ID present in BOTH tabs (the documented
 * BKG-0041 case) is a BLOCKING conflict: neither row is written —
 * the tool never picks a winner and never merges (plan §3.4
 * precondition; resolution needs V-28 or an owner ruling).
 */
function buildBookings(tabs, conflicts, quotationTest) {
  const serviceRows = tabs["BOOKING SERVICES"] || [];
  const servicesByBooking = new Map();
  const unmapped = new Set();
  for (const row of serviceRows) {
    const id = txt(row["Booking ID"]);
    if (!servicesByBooking.has(id)) servicesByBooking.set(id, []);
    servicesByBooking.get(id).push(row);
  }

  const byId = new Map();
  const movedSkipped = [];
  for (const [tab, clientType] of
    [["B2B CONFIRMED BOOKINGS", "B2B"], ["B2C CONFIRMED BOOKINGS", "B2C"]]) {
    for (const row of (tabs[tab] || [])) {
      const id = txt(row["Booking ID"]);
      if (!id) {
        conflicts.push({ kind: "missing_booking_id", where: tab,
          detail: "row has no Booking ID — skipped (cannot be keyed)" });
        continue;
      }
      // BKG-0041 ruling (2026-11-28): a 'Moved' row is the archived
      // pre-move copy (script bkSyncFromDb_ move branch) — superseded,
      // never written, never counted as a duplicate.
      if (txt(row["Booking Status"]).toLowerCase() === "moved") {
        movedSkipped.push(id);
        conflicts.push({ kind: "moved_booking_skipped", where: tab,
          detail: `"${id}" has Booking Status 'Moved' — archived ` +
            `pre-move copy, superseded by the live row; skipped ` +
            `(BKG-0041-EVIDENCE.md)` });
        continue;
      }
      if (!byId.has(id)) byId.set(id, []);
      byId.get(id).push({ row, clientType, tab });
    }
  }

  const docs = [];
  const blocked = [];
  let serviceCount = 0;
  for (const [id, entries] of byId) {
    if (entries.length > 1) {
      blocked.push(id);
      conflicts.push({ kind: "duplicate_booking_id",
        where: "B2B/B2C CONFIRMED BOOKINGS",
        detail: `"${id}" appears ${entries.length} times ` +
          `(${entries.map((e) => e.tab).join(" + ")}) with no "Moved" ` +
          `archive copy — BLOCKED pending an owner ruling (plan §3.4); ` +
          `neither row written, never merged` });
      continue;
    }
    const { row, clientType } = entries[0];
    const where = `${entries[0].tab} · ${id}`;
    const num = (col) => parseNum(row[col]).value;
    const day = (col) => convert("day", row[col], conflicts, `${where} · ${col}`);
    const ts = (col) => convert("ts", row[col], conflicts, `${where} · ${col}`);
    const quotationNo = txt(row["Quotation No"]);
    const paymentStatus = txt(row["Payment Status"]);
    if (paymentStatus &&
        !["Paid", "Partially Paid", "Pending"].includes(paymentStatus)) {
      conflicts.push({ kind: "unknown_payment_word", where,
        detail: `"${paymentStatus}" is outside Paid/Partially Paid/Pending — ` +
          `carried verbatim` });
    }
    const services = (servicesByBooking.get(id) || []).map((sr) =>
      mapRow(sr, SERVICE_MAP, conflicts, `BOOKING SERVICES · ${id}`, unmapped));
    serviceCount += services.length;
    const doc = {
      number: id,
      quotationNo,
      // The sheet's 'Booking Type' column is the CLIENT type
      // (bkBuildBooking_: 'Booking Type': ctx.type = B2B/B2C); the
      // native doc's `type` is the quotation TYPE CODE (what the
      // Dart bookings list reads) — derive it from the quotation
      // number, never from that column (V-28 pull, 2026-11-28).
      type: (quotationNo.match(/^MFLY-([A-Z]{3})-/) || [])[1] || "",
      clientType,
      customer: txt(row["Customer Name"]),
      customerPhone: txt(row["Customer Phone"]),
      customerWhatsApp: txt(row["Customer WhatsApp"]),
      customerEmail: txt(row["Customer Email"]),
      agentName: txt(row["Agent Name"]),
      agentId: txt(row["Agent ID"]),
      agentCode: txt(row["Agent Code"]),
      passengerNames: txt(row["Passenger Names"]),
      adults: num("Adults") || 0, children: num("Children") || 0,
      infants: num("Infants") || 0, totalPax: num("Total Pax") || 0,
      takeOff: day("Travel Date"), returnDate: day("Return Date"),
      confirmationDate: day("Confirmation Date"),
      status: txt(row["Booking Status"]),
      paymentStatus,
      services,
      voucherStatus: txt(row["Voucher Status"]),
      lastVoucherNo: txt(row["Last Voucher No"]),
      voucherCount: num("Voucher Count") || 0,
      referenceNo: txt(row["Reference No"]),
      specialInstructions: txt(row["Special Instructions"]),
      preparedBy: txt(row["Staff / Prepared By"]),
      workspaceCode: txt(row["Workspace Code"]) || "ADMIN",
      quotationDate: day("Quotation Date"),
      isTest: quotationTest.get(quotationNo) === true ||
        isTestName(row["Customer Name"]),
      createdAt: ts("Created Date"), updatedAt: ts("Last Updated"),
      source: "migrated",
      sheetRow: { ...row },
    };
    docs.push({ collection: "quotationBookings", id, data: doc });
  }

  const knownBookings = new Set(byId.keys());
  const orphanServices = [...servicesByBooking.keys()]
    .filter((id) => id && !knownBookings.has(id));
  const orphanServiceCount = orphanServices
    .reduce((s, id) => s + servicesByBooking.get(id).length, 0);
  if (orphanServiceCount) {
    conflicts.push({ kind: "orphan_booking_services",
      where: "BOOKING SERVICES",
      detail: `${orphanServiceCount} service line(s) reference unknown ` +
        `booking(s) (${orphanServices.slice(0, 5).join(", ")}) — not migrated` });
  }

  return { docs, stats: {
    bookingRows: [...byId.values()].reduce((s, e) => s + e.length, 0) +
      movedSkipped.length,
    uniqueBookings: byId.size, migrated: docs.length, blocked,
    movedSkipped,
    serviceRows: serviceRows.length, serviceCount, orphanServiceCount,
    unmappedColumns: [...unmapped],
  } };
}

/** VOUCHER LOG -> `voucherLog/{number}` (Batch 2 shape; no
 * viewModel — the sheet built it at print time and stored none). */
function buildVouchers(tabs, conflicts, quotationTest) {
  const rows = tabs["VOUCHER LOG"] || [];
  const docs = [];
  const seen = new Set();
  for (const row of rows) {
    const id = txt(row["Voucher No"]);
    if (!id) {
      conflicts.push({ kind: "missing_voucher_number", where: "VOUCHER LOG",
        detail: "row has no Voucher No — skipped (cannot be keyed)" });
      continue;
    }
    if (seen.has(id)) {
      conflicts.push({ kind: "duplicate_voucher_number", where: "VOUCHER LOG",
        detail: `"${id}" appears more than once — first row migrated` });
      continue;
    }
    seen.add(id);
    const scope = txt(row["Scope"]);
    if (scope && !VOUCHER_SCOPES.includes(scope)) {
      conflicts.push({ kind: "unknown_voucher_scope", where: `VOUCHER LOG · ${id}`,
        detail: `"${scope}" is outside the 7 scopes — carried verbatim` });
    }
    const quotationNo = txt(row["Quotation No"]);
    docs.push({ collection: "voucherLog", id, data: {
      number: id,
      bookingNo: txt(row["Booking ID"]),
      quotationNo,
      type: txt(row["Booking Type"]),
      scope,
      document: txt(row["Document"]),
      bookingStatusAtIssue: txt(row["Booking Status At Issue"]),
      stamp: txt(row["Stamp"]),
      issuedBy: txt(row["Issued By"]),
      workspaceCode: txt(row["Workspace"]) || "ADMIN",
      issuedAt: convert("ts", row["Issued At"], conflicts, `VOUCHER LOG · ${id}`),
      pdfUrl: txt(row["PDF URL"]),
      status: txt(row["Voucher Status"]),
      layout: txt(row["Layout"]),
      referenceNo: txt(row["Reference No"]),
      notes: txt(row["Notes"]),
      isTest: quotationTest.get(quotationNo) === true,
      source: "migrated",
      sheetRow: { ...row },
    } });
  }
  return { docs, stats: { rows: rows.length, migrated: docs.length } };
}

/**
 * AGENT MASTER + AGENT REGISTER -> `agents/{code}` (plan §3.4).
 * MASTER rows are the agents (keyed by Agent Code); REGISTER rows
 * attach as `registerRows` via the register's own Agent Code
 * column (S1 §12). The REGISTER-vs-MASTER source of truth is
 * UNVERIFIED (S4 G-21 / V-15): unmatched register rows are
 * reported, never given invented codes; commercial columns import
 * blank, never invented terms.
 */
function buildAgents(tabs, conflicts) {
  const master = tabs["AGENT MASTER"] || [];
  const register = tabs["AGENT REGISTER"] || [];
  const docs = [];
  const byCode = new Map();
  for (const row of master) {
    const code = txt(row["Agent Code"]);
    if (!code) {
      conflicts.push({ kind: "missing_agent_code", where: "AGENT MASTER",
        detail: "row has no Agent Code — skipped (cannot be keyed)" });
      continue;
    }
    if (byCode.has(code)) {
      conflicts.push({ kind: "duplicate_agent_code", where: "AGENT MASTER",
        detail: `"${code}" appears more than once — first row migrated` });
      continue;
    }
    const doc = {
      code,
      agencyName: txt(row["Agency Name"]),
      contactPerson: txt(row["Contact Person"]),
      phone: txt(row["Phone"]), whatsapp: txt(row["WhatsApp"]),
      email: txt(row["Email"]), city: txt(row["City"]),
      country: txt(row["Country"]),
      paymentTerms: txt(row["Payment Terms"]),
      creditLimitPkr: parseNum(row["Credit Limit (PKR)"]).value,
      defaultMarkupPct: parseNum(row["Default Markup %"]).value,
      status: txt(row["Status"]),
      registeredOn: convert("day", row["Registered On"], conflicts,
        `AGENT MASTER · ${code}`),
      notes: txt(row["Notes"]),
      isTest: isTestName(row["Agency Name"]),
      registerRows: [],
      source: "migrated",
      sheetRow: { ...row },
    };
    byCode.set(code, doc);
    docs.push({ collection: "agents", id: code, data: doc });
  }
  let unmatchedRegister = 0;
  for (const row of register) {
    const code = txt(row["Agent Code"]);
    const entry = {
      agentId: txt(row["Agent ID"]), agentName: txt(row["Agent Name"]),
      phone: txt(row["Phone"]), phoneKey: txt(row["Phone Key"]),
      whatsapp: txt(row["WhatsApp"]), email: txt(row["Email"]),
      city: txt(row["City"]),
      firstBooking: convert("day", row["First Booking"], conflicts,
        "AGENT REGISTER"),
      lastBooking: convert("day", row["Last Booking"], conflicts,
        "AGENT REGISTER"),
      bookings: parseNum(row["Bookings"]).value,
      notes: txt(row["Notes"]),
    };
    const target = code ? byCode.get(code) : null;
    if (target) target.registerRows.push(entry);
    else {
      unmatchedRegister++;
      conflicts.push({ kind: "unmatched_register_agent",
        where: "AGENT REGISTER",
        detail: `"${entry.agentName}" (code "${code || "(blank)"}") matches no ` +
          `AGENT MASTER row — reported, never given an invented code ` +
          `(source of truth UNVERIFIED, S4 G-21)` });
    }
  }
  return { docs, stats: {
    masterRows: master.length, registerRows: register.length,
    migrated: docs.length, unmatchedRegister,
    testAgents: docs.filter((d) => d.data.isTest).length,
  } };
}

/* ── Audit + rate-change history (plan §3.5) ────────────────────── */

function buildAudit(tabs, conflicts) {
  const rows = tabs["AUDIT LOG"] || [];
  const docs = [];
  const occurrence = new Map();
  let preReset = 0;
  let unparseable = 0;
  rows.forEach((row, i) => {
    const atRaw = txt(row["Date/Time"]);
    const at = parseTimestamp(atRaw);
    const day = parseDay(atRaw);
    if (atRaw && !day) unparseable++;
    const era = day && day < ERA_BOUNDARY ? "pre-reset" : null;
    if (era) preReset++;
    const base = [atRaw, row["Action"], row["Quotation No"],
      row["Staff Name"], row["Details"]].join("|");
    const occ = (occurrence.get(base) || 0) + 1;
    occurrence.set(base, occ);
    const data = {
      action: txt(row["Action"]),
      number: txt(row["Quotation No"]),
      actor: txt(row["Staff Name"]) || txt(row["Staff ID"]),
      staffId: txt(row["Staff ID"]),
      workspaceCode: txt(row["Workspace"]),
      at, sheetAt: atRaw,
      detail: txt(row["Details"]),
      source: txt(row["Source"]),
      engine: "sheet-migrated",
    };
    if (era) data.era = era;
    docs.push({ collection: "quotationAudit",
      id: stableId("migrated", [base, occ]), data });
    void i;
  });
  if (unparseable) {
    conflicts.push({ kind: "unparseable_audit_dates", where: "AUDIT LOG",
      detail: `${unparseable} entr(ies) have Date/Time values in no recognised ` +
        `format — raw string preserved in sheetAt` });
  }
  return { docs, stats: { rows: rows.length, migrated: docs.length, preReset } };
}

function buildRateLog(tabs) {
  const rows = tabs["RATE CHANGE LOG"] || [];
  const docs = [];
  const occurrence = new Map();
  for (const row of rows) {
    const base = [row["Date/Time"], row["Admin User"], row["Master"],
      row["Service"], row["Column"], row["Old Value"], row["New Value"]]
      .join("|");
    const occ = (occurrence.get(base) || 0) + 1;
    occurrence.set(base, occ);
    docs.push({ collection: "rateChangeLog",
      id: stableId("migrated", [base, occ]),
      data: {
        at: parseTimestamp(row["Date/Time"]),
        sheetAt: txt(row["Date/Time"]),
        actor: txt(row["Admin User"]),
        master: txt(row["Master"]), service: txt(row["Service"]),
        column: txt(row["Column"]),
        oldValue: txt(row["Old Value"]), newValue: txt(row["New Value"]),
        changeType: txt(row["Change Type"]),
        source: "sheet-migrated",
      } });
  }
  return { docs, stats: { rows: rows.length, migrated: docs.length } };
}

/* ── Counters + gaps (plan §3.3) ────────────────────────────────── */

function seriesOf(controlRow) {
  const s = txt(controlRow["Series"]).toLowerCase();
  if (s.includes("quot")) return "quotation";
  if (s.includes("book") || s.includes("bkg")) return "booking";
  if (s.includes("vouch") || s.includes("vch")) return "voucher";
  // The live sheet leaves the QUOTATIONS row's Series cell BLANK (only
  // the BKG/VCH rows are marked — proven on the 2026-11-28 real export).
  // Derive the series from 'Last Issued' instead of guessing.
  const last = parseMflyNumber(txt(controlRow["Last Issued"]));
  return last ? last.series : null;
}

/**
 * QUOTATION NUMBER CONTROL + present docs -> counter seeds +
 * `settings/quotationNumberGaps`. Cross-checks per series+year:
 * Next == Issued + 1; Last Issued seq == Issued; Issued == present
 * docs + detected gaps (the §3.3 gate). Gap full-numbers resolve
 * from _DELETED QUOTATIONS / AUDIT LOG / _HELPERS when available.
 */
function buildCounters(tabs, conflicts, present, now) {
  const control = tabs["QUOTATION NUMBER CONTROL"] || [];
  const deletedRows = tabs["_DELETED QUOTATIONS"] || [];
  const auditRows = tabs["AUDIT LOG"] || [];
  const helperRows = tabs["_HELPERS"] || [];

  // Full-number resolution sources for gap sequences.
  const fullBySeq = new Map(); // "quotation-2026-5" -> "MFLY-HTL-2026-0005"
  const noteFull = (number) => {
    const p = parseMflyNumber(number);
    if (p) fullBySeq.set(`${p.series}-${p.year}-${p.seq}`, txt(number));
  };
  for (const r of deletedRows) noteFull(r["Quotation No"]);
  for (const r of auditRows) noteFull(r["Quotation No"]);
  for (const r of helperRows) {
    for (const v of Object.values(r)) noteFull(v);
  }

  const deleted = deletedRows.map((r) => ({
    number: txt(r["Quotation No"]),
    deletedAt: convert("ts", r["Deleted At"], conflicts, "_DELETED QUOTATIONS"),
    deletedBy: txt(r["Deleted By"]),
    workspaceCode: txt(r["Workspace Code"]),
    customer: txt(r["Customer"]), reason: txt(r["Reason"]),
  }));

  const counterDocs = [];
  const seeds = {};
  const gapsDoc = { quotation: [], booking: [], voucher: [], deleted,
    source: "migrated" };
  const gates = [];

  for (const row of control) {
    const series = seriesOf(row);
    const year = parseNum(row["Year"]).value;
    const issued = parseNum(row["Issued This Year"]).value;
    const next = parseNum(row["Next Number"]).value;
    const lastIssued = txt(row["Last Issued"]);
    if (!series || !year || issued === null) {
      conflicts.push({ kind: "unreadable_counter_row",
        where: "QUOTATION NUMBER CONTROL",
        detail: `series "${txt(row["Series"])}" year "${txt(row["Year"])}" ` +
          `issued "${txt(row["Issued This Year"])}" — row skipped` });
      continue;
    }
    if (next !== null && next !== issued + 1) {
      conflicts.push({ kind: "counter_next_mismatch",
        where: `QUOTATION NUMBER CONTROL · ${series}-${year}`,
        detail: `Next ${next} != Issued ${issued} + 1` });
    }
    const lastParsed = parseMflyNumber(lastIssued);
    if (lastIssued && (!lastParsed || lastParsed.seq !== issued)) {
      conflicts.push({ kind: "counter_last_mismatch",
        where: `QUOTATION NUMBER CONTROL · ${series}-${year}`,
        detail: `Last Issued "${lastIssued}" does not end at Issued ${issued}` });
    }

    const presentSeqs = present[series].get(year) || new Set();
    const gapSeqs = [];
    for (let s = 1; s <= issued; s++) {
      if (!presentSeqs.has(s)) gapSeqs.push(s);
    }
    const gateOk = issued === presentSeqs.size + gapSeqs.length;
    gates.push({ series, year, issued, present: presentSeqs.size,
      gaps: gapSeqs.length, ok: gateOk });

    for (const seq of gapSeqs) {
      const full = fullBySeq.get(`${series}-${year}-${seq}`) || null;
      const documented = (DOCUMENTED_GAPS[series] || {})[seq];
      const deletedEntry = deleted.find((d) => {
        const p = parseMflyNumber(d.number);
        return p && p.series === series && p.year === year && p.seq === seq;
      });
      const disposition = deletedEntry
        ? `Deleted — _DELETED QUOTATIONS tombstone (${deletedEntry.deletedAt}, ` +
          `${deletedEntry.deletedBy}): ${deletedEntry.reason}`
        : (documented ||
          "UNEXPLAINED — detected at migration, not in the documented list");
      if (!documented && !deletedEntry) {
        conflicts.push({ kind: "undocumented_gap",
          where: `${series}-${year}`,
          detail: `sequence ${seq} issued with no document and no documented ` +
            `disposition — recorded UNEXPLAINED` });
      }
      if (!full) {
        conflicts.push({ kind: "gap_number_unresolved",
          where: `${series}-${year}-${seq}`,
          detail: "full MFLY number (type code) not resolvable from the " +
            "export — the integrity job matches gaps by full number, so " +
            "this gap reads unexplained there until resolved from the " +
            "live sheet (_HELPERS issued-numbers list)" });
      }
      gapsDoc[series].push({ number: full, seq, year, disposition });
    }

    seeds[`${series}-${year}`] = { issued, next, lastIssued };
    counterDocs.push({ collection: "counters", id: `${series}-${year}`,
      counterSeed: true,
      data: {
        n: issued, year, updatedAt: now.toISOString(),
        seededFrom: "sheet QUOTATION NUMBER CONTROL",
        sheetIssued: issued, sheetNext: next,
      } });
  }

  const docs = [...counterDocs];
  if (control.length) {
    docs.push({ collection: "settings", id: "quotationNumberGaps",
      data: gapsDoc });
  }
  return { docs, seeds, gapsDoc, gates };
}

/* ── Orchestrator ───────────────────────────────────────────────── */

/** Every tab the tool knows how to read (S1's 37; the rest are
 * reported as present-but-not-imported when an export carries
 * them — plan §3.7). */
const KNOWN_TABS = [
  "CENTRAL QUOTATION DATABASE", "LINE ITEMS", "PAYMENTS",
  "HOTEL MASTER", "VISA MASTER", "TRANSPORT MASTER", "ZIYARAT MASTER",
  "SERVICE CATALOG", "QUOTATION TYPES", "LISTS", "COMPANY SETTINGS",
  "SYSTEM SETTINGS", "QUOTATION NUMBER CONTROL",
  "B2B CONFIRMED BOOKINGS", "B2C CONFIRMED BOOKINGS", "BOOKING SERVICES",
  "VOUCHER LOG", "AGENT MASTER", "AGENT REGISTER", "AUDIT LOG",
  "RATE CHANGE LOG", "_DELETED QUOTATIONS", "_HELPERS",
];

/** Tabs deliberately NOT imported (plan §3.7 + machine config). */
const NOT_IMPORTED_TABS = [
  "SELF-TEST", "_FORM GUARD", "Quotation PDFs", "SYNC CONTROL",
  "ADMIN DASHBOARD", "SALES/PERFORMANCE DASHBOARD", "DAILY REPORT",
  "BOOKING SEARCH", "HOTEL OPERATIONS", "BOOKING", "VOUCHER PRINT",
  "QUOTATION", "STAFF MANAGEMENT", "_BOOKING INDEX", "SYSTEM SETTINGS",
];

/**
 * Builds the full migration plan from an export:
 * `tabs` = { "<TAB NAME>": [row objects keyed by S1 headers] }.
 * Pure transform — writes nothing. Returns { docs, conflicts,
 * stats, gates, seeds, rateVersion, sheetRateVersion }.
 */
function buildMigration(tabs, { now = new Date() } = {}) {
  const conflicts = [];
  const sheetRateVersion = readSheetRateVersion(tabs);

  const masters = buildMasters(tabs, conflicts);
  const types = buildQuotationTypes(tabs, conflicts);
  const typesByName = new Map(types.types
    .filter((t) => t.name && t.code)
    .map((t) => [t.name.toLowerCase(), t.code]));
  const lists = buildLists(tabs);
  const settings = buildCompanySettings(tabs, conflicts, sheetRateVersion);
  const quotations = buildQuotations(tabs, conflicts, typesByName);
  const quotationTest = new Map(quotations.docs
    .map((d) => [d.id, d.data.isTest === true]));
  const bookings = buildBookings(tabs, conflicts, quotationTest);
  const vouchers = buildVouchers(tabs, conflicts, quotationTest);
  const agents = buildAgents(tabs, conflicts);
  const audit = buildAudit(tabs, conflicts);
  const rateLog = buildRateLog(tabs);

  // Stamp bookingNo on quotation docs (Batch 2 lookup checks the
  // stamp first; migrated bookings also carry quotationNo).
  const bookingByQuotation = new Map();
  for (const b of bookings.docs) {
    const q = b.data.quotationNo;
    if (!q) continue;
    if (bookingByQuotation.has(q)) {
      conflicts.push({ kind: "multiple_bookings_for_quotation",
        where: `quotation ${q}`,
        detail: `bookings ${bookingByQuotation.get(q)} and ${b.id} both ` +
          `reference it — stamp keeps the first (by number order)` });
    } else bookingByQuotation.set(q, b.id);
  }
  for (const q of quotations.docs) {
    const b = bookingByQuotation.get(q.id);
    if (b) q.data.bookingNo = b;
  }

  // Present sequences per series+year (counter gate input).
  const present = { quotation: new Map(), booking: new Map(), voucher: new Map() };
  const notePresent = (series, id) => {
    const p = parseMflyNumber(id);
    if (!p || p.series !== series) return;
    if (!present[series].has(p.year)) present[series].set(p.year, new Set());
    present[series].get(p.year).add(p.seq);
  };
  quotations.docs.forEach((d) => notePresent("quotation", d.id));
  bookings.docs.forEach((d) => notePresent("booking", d.id));
  vouchers.docs.forEach((d) => notePresent("voucher", d.id));
  // Blocked duplicate bookings still COUNT as present sequences
  // (the number was issued; the row exists — twice).
  for (const id of bookings.stats.blocked) notePresent("booking", id);

  const counters = buildCounters(tabs, conflicts, present, now);

  const docs = [
    ...masters.docs, ...types.docs, ...lists.docs, ...settings.docs,
    ...quotations.docs, ...bookings.docs, ...vouchers.docs,
    ...agents.docs, ...audit.docs, ...rateLog.docs, ...counters.docs,
  ];

  const presentTabs = Object.keys(tabs).filter((t) => (tabs[t] || []).length);
  const missingTabs = KNOWN_TABS.filter((t) => !(tabs[t] || []).length);
  const notImported = NOT_IMPORTED_TABS
    .filter((t) => (tabs[t] || []).length)
    .map((t) => ({ tab: t, rows: tabs[t].length }));

  return {
    docs, conflicts,
    rateVersion: computeRateVersion(masters.byKind),
    sheetRateVersion,
    seeds: counters.seeds, gates: counters.gates,
    stats: {
      masters: masters.stats, mastersUnmapped: masters.unmapped,
      types: types.types.length,
      quotations: quotations.stats, bookings: bookings.stats,
      vouchers: vouchers.stats, agents: agents.stats,
      audit: audit.stats, rateLog: rateLog.stats,
      presentTabs, missingTabs, notImported,
      totalDocs: docs.length,
    },
    builtAt: now.toISOString(),
  };
}

/* ── Apply (test namespace only) ────────────────────────────────── */

/**
 * Hard production refusal. A target is acceptable ONLY when it is
 * clearly a test/staging/emulator namespace and neither it nor the
 * environment names the production project. Returns { ok } or
 * { ok:false, reason } — the CLI must refuse on !ok.
 */
function assertTestTarget(target, env = process.env) {
  const t = txt(target);
  if (!t) return { ok: false, reason: "no --target given" };
  if (t.toLowerCase() === PRODUCTION_PROJECT) {
    return { ok: false,
      reason: `"${t}" is the PRODUCTION project — refused` };
  }
  for (const k of ["GOOGLE_CLOUD_PROJECT", "GCLOUD_PROJECT",
    "FIREBASE_PROJECT"]) {
    if (txt(env && env[k]).toLowerCase() === PRODUCTION_PROJECT) {
      return { ok: false,
        reason: `${k} names the production project — refused` };
    }
  }
  const emulator = !!(env && env.FIRESTORE_EMULATOR_HOST);
  if (!emulator && !/test|staging|emulator/i.test(t)) {
    return { ok: false,
      reason: `"${t}" does not look like a test/staging/emulator ` +
        `namespace — refused` };
  }
  return { ok: true };
}

/**
 * Writes a built plan into `db` (Firestore-shaped). Idempotent:
 * every doc id is deterministic, so a re-run writes the same docs.
 * Never clobbers a `source: "native"` doc (live native data wins;
 * reported). Counter seeds never lower an existing counter.
 * Returns per-collection counts + skips.
 */
async function applyMigration(db, plan, { now = new Date() } = {}) {
  const written = {};
  const skippedNative = [];
  const counterNotes = [];
  for (const entry of plan.docs) {
    const ref = db.collection(entry.collection).doc(entry.id);
    const existing = await ref.get();
    const prev = (existing.exists && existing.data()) || null;
    if (entry.counterSeed) {
      const prevN = prev ? Number(prev.n || 0) || 0 : 0;
      const n = Math.max(prevN, Number(entry.data.n || 0) || 0);
      if (prevN > Number(entry.data.n || 0)) {
        counterNotes.push(`${entry.id}: existing n=${prevN} is AHEAD of ` +
          `the sheet seed ${entry.data.n} — kept ${prevN} (never lowered)`);
      }
      await ref.set({ ...entry.data, n, updatedAt: now.toISOString() },
        { merge: true });
      written[entry.collection] = (written[entry.collection] || 0) + 1;
      continue;
    }
    if (prev && prev.source === "native") {
      skippedNative.push(`${entry.collection}/${entry.id}`);
      continue;
    }
    await ref.set(entry.data);
    written[entry.collection] = (written[entry.collection] || 0) + 1;
  }
  // Rate version: recompute from the stored masters (stamps
  // settings/quotation.rateVersion; the sheet fingerprint stays
  // recorded alongside as sheetRateVersion).
  let rateVersion = "";
  try { rateVersion = await recomputeRateVersion(db, { now }); }
  catch { /* masters may be absent in a partial apply — reported by caller */ }
  await db.collection("settings").doc("quotationMigration").set({
    at: now.toISOString(), source: "migration-tool",
    builtAt: plan.builtAt, rateVersion,
    sheetRateVersion: plan.sheetRateVersion || "",
    written, skippedNative: skippedNative.length,
    conflicts: plan.conflicts.length,
  });
  return { written, skippedNative, counterNotes, rateVersion };
}

/* ── Dry-run report (plan §3 verification gates) ────────────────── */

function renderReport(plan, { applied = null } = {}) {
  const s = plan.stats;
  const q = s.quotations;
  const b = s.bookings;
  const lines = [];
  const push = (...ls) => lines.push(...ls);
  push("# MavensFLY quotation migration — dry-run report",
    "",
    `- Built: ${plan.builtAt} (TZ=Asia/Karachi)`,
    `- Mode: ${applied ? "APPLIED to a test namespace" : "DRY-RUN — nothing written"}`,
    `- Documents in plan: ${s.totalDocs}`,
    `- Conflicts: ${plan.conflicts.length}`,
    "",
    "## Input inventory",
    "",
    `- Tabs present: ${s.presentTabs.join(", ") || "(none)"}`,
    `- Tabs missing/empty: ${s.missingTabs.join(", ") || "(none)"}`,
    `- Present but deliberately NOT imported (plan §3.7): ` +
      (s.notImported.map((x) => `${x.tab} (${x.rows})`).join(", ") || "(none)"),
    "",
    "## Masters & configuration (plan §3.1)",
    "");
  for (const kind of MASTER_KINDS) {
    const m = s.masters[kind] || { rows: 0, active: 0, test: 0 };
    push(`- ${kind}: ${m.rows} rows (${m.active} active, ${m.test} TEST-flagged)`);
  }
  push(`- Web Rate Version (computed): ${plan.rateVersion}`,
    `- Sheet Rate Version (recorded alongside): ${plan.sheetRateVersion || "(not in export)"}`,
    `- Quotation types: ${s.types}`,
    ...(s.mastersUnmapped.length
      ? [`- Unmapped master columns (preserved verbatim): ${s.mastersUnmapped.join(", ")}`]
      : []),
    "",
    "## Quotations (plan §3.2)",
    "",
    `- CENTRAL rows: ${q.centralRows} · migrated docs: ${q.migrated}` +
      (q.duplicates.length ? ` · duplicate numbers: ${q.duplicates.join(", ")}` : ""),
    `- Per-type: ${Object.entries(q.perType).map(([k, v]) => `${k} ${v}`).join(" · ")}`,
    `- Net PKR sum (migrated): ${q.netPkrSum} — compare against the sheet's ` +
      `Net PKR column sum (must match)`,
    `- TEST-flagged: ${q.testCount} (documented expectation ≈124 at the 2026-11-10 read)`,
    `- Line items: ${q.lineRows} rows · unmapped-section lines: ${q.unmappedLineCount} · orphan lines: ${q.orphanLineCount}`,
    `- PAYMENTS rows: ${q.paymentRows} (documented empty)`,
    `- PDF pointers: ${q.pdfPointers} with a Last PDF link · ${q.fileIdsExtracted} Drive file ids extracted`,
    `- Data JSON parse failures: ${q.snapshotParseFailures}`,
    ...(q.unmappedColumns.length
      ? [`- Unmapped LINE ITEMS columns (preserved): ${q.unmappedColumns.join(", ")}`]
      : []),
    "",
    "## Numbering (plan §3.3)",
    "");
  for (const g of plan.gates) {
    push(`- ${g.series}-${g.year}: Issued ${g.issued} = present ${g.present} + ` +
      `gaps ${g.gaps} — gate ${g.ok ? "PASS" : "FAIL"} · seed n=${g.issued} ` +
      `(next native issue = sheet Next)`);
  }
  push("",
    "## Bookings, vouchers, agents (plan §3.4)",
    "",
    `- Booking rows: ${b.bookingRows} · unique: ${b.uniqueBookings} · migrated: ${b.migrated}` +
      (b.blocked.length ? ` · BLOCKED duplicates: ${b.blocked.join(", ")}` : "") +
      (b.movedSkipped && b.movedSkipped.length ?
        ` · Moved archive copies skipped: ${b.movedSkipped.join(", ")}` : ""),
    `- Booking services: ${b.serviceRows} rows · attached: ${b.serviceCount} · orphan: ${b.orphanServiceCount}`,
    `- Vouchers: ${s.vouchers.rows} rows · migrated: ${s.vouchers.migrated}`,
    `- Agents: MASTER ${s.agents.masterRows} · REGISTER ${s.agents.registerRows} · ` +
      `migrated ${s.agents.migrated} · unmatched register rows: ${s.agents.unmatchedRegister} · ` +
      `TEST agents: ${s.agents.testAgents}`,
    "",
    "## Audit & rate history (plan §3.5)",
    "",
    `- AUDIT LOG: ${s.audit.rows} entries · migrated: ${s.audit.migrated} · pre-reset (era-flagged): ${s.audit.preReset}`,
    `- RATE CHANGE LOG: ${s.rateLog.rows} entries · migrated: ${s.rateLog.migrated}`,
    "");
  if (applied) {
    push("## Applied",
      "",
      `- Written: ${Object.entries(applied.written).map(([k, v]) => `${k} ${v}`).join(" · ")}`,
      `- Skipped (native docs never clobbered): ${applied.skippedNative.length}`,
      ...applied.counterNotes.map((n) => `- Counter: ${n}`),
      "");
  }
  push("## Conflicts (nothing merged, nothing dropped silently)", "");
  if (!plan.conflicts.length) push("- (none)");
  for (const c of plan.conflicts) {
    push(`- [${c.kind}] ${c.where} — ${c.detail}`);
  }
  push("",
    "## Mapping decisions in force (UNVERIFIED items named)",
    "",
    "- Input contract: one CSV/JSON file per tab, S1 headers — the plan leaves " +
      "the read route to Phase A (§3); format UNVERIFIED until the first real export.",
    "- Valid Until lands top-level (`validUntil`) — Batch 4's expire job checks " +
      "it first (also checks two payload spots).",
    "- Totals come from the CENTRAL money columns (totalsSource: migrated); " +
      "Data JSON is preserved verbatim (sheetSnapshotRaw + parsed sheetSnapshot) " +
      "because its schema is UNVERIFIED (V-19).",
    "- Dates parsed as en_US (workbook locale, S1 header) + ISO + text months; " +
      "raw strings preserved in sheetRow/sheetAt.",
    "- TEST flag = word TEST in the customer/agency/service name (GS-READ #7 " +
      "\"TEST-named records\"); every flagged row is countable above.",
    "- Gaps doc: settings/quotationNumberGaps {quotation|booking|voucher: " +
      "[{number, seq, year, disposition}], deleted: [...]} — Batch 4 reads " +
      "quotation[].number.",
    "- Bookings with a duplicated id are BLOCKED (neither row written) pending " +
      "V-28 / owner ruling (plan §3.4).",
    "- SYSTEM SETTINGS is never imported; only its Rate Version value is recorded.",
    "");
  return lines.join("\n");
}

module.exports = {
  PRODUCTION_PROJECT, ERA_BOUNDARY, DOCUMENTED_GAPS,
  KNOWN_TABS, NOT_IMPORTED_TABS, MASTER_TABS, MASTER_MAPS,
  parseCsv, csvToRows, parseNum, parseBool, parseDay, parseTimestamp,
  isTestName, stableId, driveFileIdFromUrl, lineBucket,
  buildMasters, buildQuotationTypes, buildLists, buildCompanySettings,
  readSheetRateVersion, buildQuotations, buildBookings, buildVouchers,
  buildAgents, buildAudit, buildRateLog, buildCounters,
  buildMigration, assertTestTarget, applyMigration, renderReport,
};
