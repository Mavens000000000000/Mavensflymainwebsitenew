/**
 * Traveller lists kept under an account (Cash sale, a customer or a
 * travel agent), so names are uploaded once and reused in any booking.
 *
 * Stored in `accountTravellers`, which no Firestore rule opens: only the
 * API server reads and writes it, behind the bookings permissions.
 */
const crypto = require("crypto");

const CASH = { id: "cash", name: "Cash sale", type: "cash" };
const MAX_ROWS = 500;

const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);

/** A real `yyyy-MM-dd` calendar date, or "". */
function isoDate(v) {
  const s = clip(v, 10);
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
  if (!m) return "";
  const d = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3]));
  return d.getUTCFullYear() === +m[1] && d.getUTCMonth() === +m[2] - 1 &&
    d.getUTCDate() === +m[3] ? s : "";
}

/** What makes two rows the same traveller inside one account. */
function travellerKey(row) {
  const passport = clip(row.passportNumber, 20).toUpperCase()
    .replace(/[^A-Z0-9]/g, "");
  if (passport) return `p:${passport}`;
  return `n:${clip(row.name, 80).toLowerCase().replace(/\s+/g, " ")}`;
}

function travellerId(accountId, key) {
  return crypto.createHash("sha1").update(`${accountId}|${key}`)
    .digest("hex").slice(0, 32);
}

/** Checks an upload. Every row is cleaned or the whole upload refused. */
function validateImport(body) {
  const b = body || {};
  const accountId = clip(b.accountId, 80);
  if (!accountId) return { ok: false, error: "Choose the account first." };
  const rows = Array.isArray(b.rows) ? b.rows : [];
  if (!rows.length) return { ok: false, error: "The file has no travellers." };
  if (rows.length > MAX_ROWS) {
    return { ok: false, error:
      `At most ${MAX_ROWS} travellers in one file. Split the file.` };
  }
  const out = [];
  for (let i = 0; i < rows.length; i++) {
    const r = rows[i] || {};
    const name = clip(r.name, 80);
    if (!name) return { ok: false, error: `Row ${i + 1} has no name.` };
    for (const k of ["passportExpiry", "dateOfBirth"]) {
      if (clip(r[k], 20) && !isoDate(r[k])) {
        return { ok: false, error:
          `Row ${i + 1}: the date must be written year-month-day.` };
      }
    }
    out.push({
      name,
      // Stored as compared everywhere else (a sheet row, the register,
      // the same-person check): "sp 100 0001" is SP1000001.
      passportNumber: clip(r.passportNumber, 20).toUpperCase()
        .replace(/[^A-Z0-9]/g, ""),
      passportExpiry: isoDate(r.passportExpiry),
      dateOfBirth: isoDate(r.dateOfBirth),
      nationality: clip(r.nationality, 40),
    });
  }
  return { ok: true, value: { accountId, source: clip(b.source, 120),
    rows: out } };
}

/** Checks a "posted to a booking" request. */
function validatePost(body) {
  const b = body || {};
  const ids = Array.isArray(b.ids)
    ? [...new Set(b.ids.map((i) => clip(i, 40)).filter(Boolean))] : [];
  const booking = clip(b.booking, 40);
  if (!ids.length) return { ok: false, error: "Tick at least one traveller." };
  if (ids.length > MAX_ROWS) {
    return { ok: false, error: "Too many travellers in one press." };
  }
  if (!booking) return { ok: false, error: "The booking is missing." };
  return { ok: true, value: { ids, booking,
    componentId: clip(b.componentId, 60), service: clip(b.service, 40) } };
}

/** What the console is shown of one stored traveller. */
function publicTraveller(id, d) {
  const t = d || {};
  return {
    id,
    name: t.name || "",
    passportNumber: t.passportNumber || "",
    passportExpiry: t.passportExpiry || "",
    dateOfBirth: t.dateOfBirth || "",
    nationality: t.nationality || "",
    source: t.source || "",
    addedAt: t.addedAt || "",
    posted: (Array.isArray(t.posted) ? t.posted : []).map((p) => ({
      booking: p.booking || "", componentId: p.componentId || "",
      service: p.service || "", invoice: p.invoice || "",
      by: p.by || "", at: p.at || "",
    })),
  };
}

module.exports = { CASH, MAX_ROWS, isoDate, travellerKey, travellerId,
  validateImport, validatePost, publicTraveller };
