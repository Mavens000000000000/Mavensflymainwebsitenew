/**
 * Days, zones and the voucher clock of a trip, for the server.
 *
 * The JS twin of lib/features/admin/ops/ops_time.dart: the parts the
 * API server needs to decide the two board alerts (functions/
 * board-alerts.js). Both implementations read the same cases in
 * tool/rules/opstime.fixtures.json (tool/rules/opstime.test.mjs here,
 * test/ops_time_test.dart in the console), so a trip is on the same day,
 * at the same moment and in the same zone on the board and in the bell.
 *
 * ── THE CLOCK IS THE VOUCHER'S ─────────────────────────────────────────
 *
 * A trip's day and pick-up hour are exactly what its transport voucher
 * prints (functions/booking-voucher.js): the typed `serviceDate` and
 * `pickupTime` when the line has them, otherwise the Pakistan date and
 * clock of `startAt`. That clock is then read in the pick-up place's
 * zone, so a Jeddah 14:30 is 11:30Z whoever typed it.
 *
 * ── THREE FIXED ZONES ──────────────────────────────────────────────────
 *
 * Pakistan (UTC+5), UAE (UTC+4) and Saudi Arabia (UTC+3). None of the
 * three uses daylight saving, so a fixed offset is exact and no time
 * zone database is involved.
 *
 * Pure: no require, no I/O, and the fixture is never read at run time
 * (the server image carries only functions/*.js).
 */

"use strict";

const HOUR = 3600000;

const ZONE_OFFSET = { PK: 5, AE: 4, SA: 3 };
const ZONE_WORD = { PK: "Pakistan", AE: "UAE", SA: "Saudi" };

/**
 * Place words, lower case. A word may hold spaces; it counts only
 * between non-letters ("Al Aini" is not "al ain").
 *
 * Country names are left out on purpose ("Pakistan House", "Saudi German
 * Hospital" and "UAE Exchange" are names, not places), and so are words
 * that also name places elsewhere. A new word goes into this table, the
 * Dart table and the fixture together.
 */
const ZONE_WORDS = {
  PK: ["lahore", "karachi", "islamabad", "rawalpindi", "peshawar", "multan",
    "sialkot", "faisalabad", "quetta", "gwadar", "sukkur", "gujranwala",
    "bahawalpur", "abbottabad", "murree", "gilgit", "skardu", "sahiwal",
    "sargodha", "mardan", "jhelum", "gujrat", "okara", "kasur",
    "sheikhupura", "rahim yar khan", "dera ghazi khan", "dera ismail khan",
    "hyderabad", "larkana", "nawabshah", "mirpur", "muzaffarabad",
    "chiniot", "jhang", "khanewal", "vehari", "attock", "chakwal",
    "mianwali", "kohat", "bannu", "swat", "mingora", "nowshera",
    "mandi bahauddin", "hafizabad", "wazirabad", "kharian", "pakpattan",
    "taxila", "allama iqbal", "jinnah international", "dha", "gulberg",
    "johar town", "bahria town", "model town", "clifton", "cantt"],
  AE: ["dubai", "abu dhabi", "sharjah", "ajman", "ras al khaimah",
    "fujairah", "al ain", "deira", "bur dubai", "jumeirah"],
  SA: ["jeddah", "jedda", "makkah", "mecca", "makka", "madinah", "medina",
    "madina", "taif", "riyadh", "dammam", "khobar", "abha", "yanbu", "tabuk",
    "alula", "al ula", "aziziyah", "aziziya", "ajyad", "misfalah",
    "al haram", "nabawi", "quba"],
};

/**
 * Airport codes, in capitals. Outside the Airport field a code counts
 * only in capitals, so "med center" is not Madinah; inside it, any case
 * ("isb").
 */
const ZONE_CODES = {
  PK: ["LHE", "KHI", "ISB", "PEW", "MUX", "SKT", "LYP", "UET", "GWD", "SKZ",
    "RYK", "BHV", "DEA", "GIL", "KDU", "TUK", "WNS", "DSK", "CJL", "PJG",
    "MJD"],
  AE: ["DXB", "DWC", "AUH", "SHJ", "RKT", "FJR", "AAN"],
  SA: ["JED", "MED", "TIF", "RUH", "DMM", "AHB", "YNB", "TUU", "ULH", "ELQ"],
};

/** The texts that can name a trip's place, the Airport field first. */
const TEXTS = [
  ["airport", "airport"],
  ["pickupPoint", "pickupPoint"],
  ["route", "route"],
  ["dropPoint", "dropPoint"],
];

/** Between Pakistan and the UAE at one position, Pakistan first. */
const ZONE_ORDER = ["PK", "AE", "SA"];

const CLOCK = /^([01]\d|2[0-3]):[0-5]\d$/;
const DAY_AND_CLOCK = /^(\d{4}-\d{2}-\d{2}) (([01]\d|2[0-3]):[0-5]\d)$/;

const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug",
  "Sep", "Oct", "Nov", "Dec"];

const isObject = (v) => v !== null && typeof v === "object" &&
  !Array.isArray(v);

/** `fields[key]` as trimmed text; absent and null read as "". */
const text = (v) => String(v === undefined || v === null ? "" : v).trim();

const pad = (n, w = 2) => String(n).padStart(w, "0");

/** Milliseconds of Y-M-D h:m in UTC, years below 100 included. */
function utcMs(y, m, d, hh = 0, mm = 0) {
  const at = new Date(0);
  at.setUTCFullYear(y, m - 1, d);
  at.setUTCHours(hh, mm, 0, 0);
  return at.getTime();
}

/**
 * "YYYY-MM-DD" -> { y, m, d }, or null. Only that shape, and only a real
 * calendar date: "2026-02-30" and "2026-1-5" are refused.
 */
function parseDay(s) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(s === undefined ||
    s === null ? "" : s));
  if (!m) return null;
  const y = Number(m[1]); const mo = Number(m[2]); const d = Number(m[3]);
  const at = new Date(utcMs(y, mo, d));
  if (at.getUTCFullYear() !== y || at.getUTCMonth() !== mo - 1 ||
      at.getUTCDate() !== d) {
    return null;
  }
  return { y, m: mo, d };
}

/** The calendar date of an instant, `offsetH` hours east of UTC. */
function civilDateOf(ms, offsetH) {
  const at = new Date(ms + offsetH * HOUR);
  return `${pad(at.getUTCFullYear(), 4)}-${pad(at.getUTCMonth() + 1)}-` +
    `${pad(at.getUTCDate())}`;
}

/** "HH:MM" of an instant, `offsetH` hours east of UTC. */
function clockOf(ms, offsetH) {
  const at = new Date(ms + offsetH * HOUR);
  return `${pad(at.getUTCHours())}:${pad(at.getUTCMinutes())}`;
}

/** The day `n` days after `day` ("" when `day` is not a date). */
function addDays(day, n) {
  const p = parseDay(day);
  if (!p) return "";
  return civilDateOf(utcMs(p.y, p.m, p.d + Number(n || 0)), 0);
}

/** 00:00 of `day` at `offsetH` hours east of UTC, in milliseconds. */
function startUtcOf(day, offsetH) {
  const p = parseDay(day);
  if (!p) return NaN;
  return utcMs(p.y, p.m, p.d) - offsetH * HOUR;
}

/** The instant of a clock on a day, read in a zone. NaN when unreadable. */
function instantAt(day, clock, zone) {
  const p = parseDay(day);
  const c = CLOCK.exec(String(clock === undefined || clock === null
    ? "" : clock));
  const offset = ZONE_OFFSET[zone];
  if (!p || !c || offset === undefined) return NaN;
  const [hh, mm] = c[0].split(":").map(Number);
  return utcMs(p.y, p.m, p.d, hh, mm) - offset * HOUR;
}

/** A stored instant (`startAt`, `endAt`) in milliseconds, or null. */
function instantOf(v) {
  const s = text(v);
  if (!s) return null;
  const ms = Date.parse(s);
  return Number.isFinite(ms) ? ms : null;
}

/** "9 Dec" — the day and month only, as the drop-off text prints them. */
function dayMonth(day) {
  const p = parseDay(day);
  return p ? `${p.d} ${MONTHS[p.m - 1]}` : "";
}

/**
 * "Mon 7 Dec", the board's short date. Fixed English names on the UTC
 * calendar of the civil date, so the bell and the board spell a date
 * the same way whatever locale data the server carries.
 */
function shortDate(day) {
  const p = parseDay(day);
  if (!p) return "";
  const weekday = new Date(utcMs(p.y, p.m, p.d)).getUTCDay();
  return `${WEEKDAYS[weekday]} ${p.d} ${MONTHS[p.m - 1]}`;
}

/** The digits of a phone as typed: "+92 300 0000000" -> "923000000000". */
function phoneDigits(s) {
  return String(s === undefined || s === null ? "" : s)
    .replace(/[^0-9]/g, "");
}

/** A driver phone is at least seven digits; "N/A" and "-" are none. */
function hasDriverPhone(s) {
  return phoneDigits(s).length >= 7;
}

const isAsciiLetter = (ch) => ch !== undefined && /[A-Za-z]/.test(ch);

/** The first index of `needle` in `hay` with no letter on either side. */
function boundedIndexOf(hay, needle) {
  let from = 0;
  for (;;) {
    const i = hay.indexOf(needle, from);
    if (i < 0) return -1;
    const end = i + needle.length;
    if ((i === 0 || !isAsciiLetter(hay[i - 1])) &&
        (end === hay.length || !isAsciiLetter(hay[end]))) {
      return i;
    }
    from = i + 1;
  }
}

/**
 * The place a text names, or null.
 *
 * A Pakistani or UAE place beats a Saudi word in the same text:
 * Pakistani addresses often carry a holy-city name ("Madina Town,
 * Faisalabad", "Hotel Madina, Lahore") while Saudi pick-up texts rarely
 * carry a Pakistani city. Between the others the earliest wins.
 */
function bestPlace(t, codesInAnyCase) {
  const hits = [];
  const lower = t.toLowerCase();
  const codeHay = codesInAnyCase ? t.toUpperCase() : t;
  for (const zone of ZONE_ORDER) {
    for (const w of ZONE_WORDS[zone]) {
      const i = boundedIndexOf(lower, w);
      if (i >= 0) hits.push({ i, zone });
    }
    for (const c of ZONE_CODES[zone]) {
      const i = boundedIndexOf(codeHay, c);
      if (i >= 0) hits.push({ i, zone });
    }
  }
  if (!hits.length) return null;
  const away = hits.filter((h) => h.zone !== "SA");
  const pool = away.length ? away : hits;
  let best = pool[0];
  for (const h of pool) {
    if (h.i < best.i || (h.i === best.i &&
        ZONE_ORDER.indexOf(h.zone) < ZONE_ORDER.indexOf(best.zone))) {
      best = h;
    }
  }
  return best;
}

/**
 * The zone a trip's clock is read in, and which text decided it:
 * { zone: "PK" | "AE" | "SA", source }. Nothing recognised is Saudi,
 * with source "default" — the bell then says the zone was guessed.
 */
function zoneOf(fields) {
  const f = isObject(fields) ? fields : {};
  for (const [key, source] of TEXTS) {
    const t = text(f[key]).replace(/\s+/g, " ");
    if (!t) continue;
    const hit = bestPlace(t, source === "airport");
    if (hit) return { zone: hit.zone, source };
  }
  return { zone: "SA", source: "default" };
}

/**
 * The trip's day and pick-up clock as its voucher prints them:
 * { day, clock, fromText }. A clock of null is "Time not set"; a day of
 * null puts the trip on no day at all.
 *
 * Text that does not read as a date or a clock is ignored, and an older
 * line falls back to the Pakistan date and clock of `startAt` (local
 * midnight is a date with no hour, as on the voucher).
 */
function voucherPickup(line) {
  const l = isObject(line) ? line : {};
  const f = isObject(l.fields) ? l.fields : {};
  const sd = text(f.serviceDate);
  if (parseDay(sd)) {
    const pt = text(f.pickupTime);
    return { day: sd, clock: CLOCK.test(pt) ? pt : null, fromText: true };
  }
  const at = instantOf(l.startAt);
  if (at !== null) {
    const hhmm = clockOf(at, 5);
    return {
      day: civilDateOf(at, 5),
      clock: hhmm === "00:00" ? null : hhmm,
      fromText: false,
    };
  }
  return { day: null, clock: null, fromText: false };
}

/**
 * The drop-off, read in the pick-up's zone by the caller:
 * { day, clock, text } or null. `text` is the clock alone on the
 * pick-up's day, "9 Dec, 02:15" on another.
 */
function voucherDropoff(line, pick) {
  const l = isObject(line) ? line : {};
  const f = isObject(l.fields) ? l.fields : {};
  const p = isObject(pick) ? pick : voucherPickup(l);
  if (p.fromText) {
    const dt = text(f.dropoffTime);
    if (CLOCK.test(dt)) return { day: p.day, clock: dt, text: dt };
    const m = DAY_AND_CLOCK.exec(dt);
    if (m && parseDay(m[1])) {
      return { day: m[1], clock: m[2], text: `${dayMonth(m[1])}, ${m[2]}` };
    }
    return null;
  }
  const end = instantOf(l.endAt);
  if (end === null) return null;
  const d = civilDateOf(end, 5);
  const hh = clockOf(end, 5);
  if (hh === "00:00") return null;
  return { day: d, clock: hh, text: d === p.day ? hh : `${dayMonth(d)}, ${hh}` };
}

/**
 * A stay's check-in and check-out days on the Pakistan calendar, as the
 * voucher and the register print them: { checkIn, checkOut }. A
 * check-out before the check-in is ignored.
 */
function stayDays(line) {
  const l = isObject(line) ? line : {};
  const s = instantOf(l.startAt);
  const e = instantOf(l.endAt);
  const checkIn = s === null ? null : civilDateOf(s, 5);
  let checkOut = e === null ? null : civilDateOf(e, 5);
  if (checkIn && checkOut && checkOut < checkIn) checkOut = null;
  return { checkIn, checkOut };
}

module.exports = {
  ZONE_OFFSET, ZONE_WORD, ZONE_WORDS, ZONE_CODES, zoneOf, phoneDigits,
  hasDriverPhone, parseDay, civilDateOf, clockOf, addDays, startUtcOf,
  voucherPickup, instantAt, voucherDropoff, stayDays, shortDate,
};
