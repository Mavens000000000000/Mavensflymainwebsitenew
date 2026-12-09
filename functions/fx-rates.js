/**
 * The rate table, as the server reads it (multi-currency step 1).
 *
 * `settings/fxRates` holds two numbers for each currency, each with one
 * job: the MARKET rate (what one unit costs us — supplier costs and
 * bills) and the agency ROE (what we charge customers — prices). The
 * owner types them in Settings › Currencies and rates; the console's
 * reader is `RateTable.fromMap` in lib/data/models/rate_table.dart, and
 * this file reads the same document the same way.
 *
 * ── THE SWITCH ─────────────────────────────────────────────────────────
 *
 * The table is LIVE once `firstRatesAt` is a non-empty string. Until
 * then the pull converts exactly as before (the old desk table over the
 * built-in rates, vendor-pull.js); from then on it reads this table
 * only, and the built-in 74/278/76 are never used for a new figure.
 *
 * ── READING A TABLE EDITED BY HAND (design 10.2) ───────────────────────
 *
 * Every stored number is first rounded to the nearest ten-thousandth —
 * `Math.round(v * 10000) / 10000`, exactly Dart's `(v * 10000).round()`
 * for any number above 0 — and only then judged: a currency whose market
 * rate or agency ROE is then at 0 or below is absent, and a rate stored
 * as text makes its currency absent. An absent currency is "no rate
 * yet", exactly as one never typed: never a hidden rate. The cases are
 * the `tableRead` section of tool/rules/fxrates.fixtures.json, which the
 * Dart reader meets too.
 */

const { count } = require("./read-meter.js");

/** Decision 6: the currencies the table holds. PKR is the base. */
const RATE_CURRENCIES = ["SAR", "USD", "AED"];

/** Ten-thousandths: the console counts every rate in these. */
const RATE_UNIT = 10000;

/** The most units a rate may have (11 whole digits and 4 decimals), as
 *  the console caps it: more cannot be counted exactly. */
const MAX_UNITS = 999999999999999;

const isMap = (v) => !!v && typeof v === "object" && !Array.isArray(v);

/** A stored rate rounded to 4 decimals, or null when it is not a rate. */
function storedRate(v) {
  if (typeof v !== "number" || !Number.isFinite(v)) return null;
  const units = Math.round(v * RATE_UNIT);
  if (units <= 0 || units > MAX_UNITS) return null;
  return units / RATE_UNIT;
}

/**
 * `settings/fxRates` as stored → `{ live, market, roe, version }`, where
 * `market` and `roe` are PKR for one unit, with PKR always 1. Pure.
 */
function rateTableFrom(data) {
  const d = isMap(data) ? data : {};
  const live = typeof d.firstRatesAt === "string" && d.firstRatesAt.length > 0;
  const market = { PKR: 1 };
  const roe = { PKR: 1 };
  const m = isMap(d.market) ? d.market : {};
  const a = isMap(d.agency) ? d.agency : {};
  for (const code of RATE_CURRENCIES) {
    const mk = storedRate(m[code]);
    const ag = storedRate(a[code]);
    if (mk === null || ag === null) continue;
    market[code] = mk;
    roe[code] = ag;
  }
  const v = d.version;
  const version =
    typeof v === "number" && Number.isFinite(v) && Math.abs(v) < 1e15
      ? Math.trunc(v) : 0;
  return { live, market, roe, version };
}

/**
 * One get of `settings/fxRates`, metered as "pull:fx-rates". A failed
 * read throws, as the old table's read does: a pull that cannot tell
 * which rates are in force must not price anything. A snapshot that is
 * not a real document (no `exists`, or no data) reads as not live.
 */
async function readRateTable(db) {
  const snap = count("pull:fx-rates", await db.doc("settings/fxRates").get());
  const data = snap && snap.exists === true && typeof snap.data === "function"
    ? snap.data() : null;
  return rateTableFrom(data);
}

/**
 * Decision 8: the currency a supplier's quote is in, and where that came
 * from — the sheet's Currency cell, else the desk's pick, else the
 * supplier's usual currency, else nobody knows (`{ code: "", source: ""
 * }`, which converts to nothing). Codes are trimmed and upper-cased.
 * `quoteCurrency` in lib/data/models/fx.dart is the same rule.
 */
function effectiveCurrency(cell, pick, usual) {
  const norm = (v) => (v === undefined || v === null ? "" : String(v))
    .trim().toUpperCase();
  const c = norm(cell);
  if (c) return { code: c, source: "sheet" };
  const p = norm(pick);
  if (p) return { code: p, source: "desk" };
  const u = norm(usual);
  if (u) return { code: u, source: "supplier" };
  return { code: "", source: "" };
}

module.exports = {
  RATE_CURRENCIES, readRateTable, rateTableFrom, effectiveCurrency,
};
