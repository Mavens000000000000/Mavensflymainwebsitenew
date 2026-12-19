/**
 * One currency list and one daily rate of exchange for the whole ERP.
 *
 * `fxCurrencies/{CODE}` is the list. `fxDailyRates/{date}_{FROM}_{TO}`
 * is one rate for one pair from one day on; a later day's rate never
 * rewrites an earlier one, and a transaction keeps the rate it was
 * posted at. `fxOverrides` is every rate a person typed over the daily
 * one. No Firestore rule opens these: only the API reads and writes.
 *
 * Rates are kept as text and worked in whole millionths, and money in
 * whole minor units, so nothing here is floating-point arithmetic.
 */
"use strict";

const BASE = "PKR";
const MICRO = 1000000n;
const DEFAULTS = [
  { code: "PKR", name: "Pakistani Rupee", symbol: "Rs", decimals: 0 },
  { code: "SAR", name: "Saudi Riyal", symbol: "SAR", decimals: 2 },
  { code: "USD", name: "US Dollar", symbol: "$", decimals: 2 },
];

const code = (v) => String(v == null ? "" : v).trim().toUpperCase();
const isCode = (c) => /^[A-Z]{3}$/.test(c);
const isDate = (d) => /^\d{4}-\d{2}-\d{2}$/.test(String(d || "")) &&
  !Number.isNaN(Date.parse(`${d}T00:00:00Z`));

/**
 * A typed rate with its thousands commas taken out ("1,234.5"), or null
 * when a comma is not one: "77,5" is a decimal comma, never 775.
 */
function rateDigits(v) {
  const s = String(v == null ? "" : v).trim();
  if (!s.includes(",")) return s;
  return /^\d{1,3}(,\d{3})+(\.\d+)?$/.test(s) ? s.replace(/,/g, "") : null;
}

/** Why a typed rate is not one, in words for whoever typed it. */
function rateProblem(v) {
  const s = rateDigits(v);
  if (s != null && /\s/.test(s)) {
    return "Write the rate without spaces, e.g. 77.5 " +
      "(77 5 is not read as a rate).";
  }
  if (s == null) {
    return "Write the rate with a full stop for the decimals, e.g. 77.5 " +
      "(77,5 is not read as a rate).";
  }
  if (/^\d+\.\d{7,}$/.test(s)) {
    return "Write the rate with at most six decimal places.";
  }
  return "The rate typed is not a number above 0.";
}

/** "77", "77.5", "0.01299" -> millionths as BigInt; null when not a rate. */
function rateMicro(v) {
  const s = rateDigits(v);
  if (s == null || !/^\d{1,9}(\.\d{1,6})?$/.test(s)) return null;
  const [whole, frac = ""] = s.split(".");
  const m = BigInt(whole) * MICRO + BigInt(frac.padEnd(6, "0"));
  return m > 0n ? m : null;
}

/** Millionths back to the shortest text: 77000000n -> "77". */
function rateText(m) {
  const whole = m / MICRO;
  const frac = (m % MICRO).toString().padStart(6, "0").replace(/0+$/, "");
  return frac ? `${whole}.${frac}` : `${whole}`;
}

/**
 * a / b to the nearest whole, a half rounding up. Right for an [a] of
 * zero or more only: BigInt division cuts towards zero, so a negative
 * [a] that is not a whole half comes out one too high (-1.4 gives 0,
 * not -1; -1.6 gives -1, not -2).
 */
const divRound = (a, b) => (a + b / 2n) / b;

/**
 * An amount typed in a currency -> whole minor units; null when not
 * money. A negative amount is not money here: it answers null.
 */
function toMinor(amount, decimals) {
  const s = String(amount == null ? "" : amount).trim().replace(/,/g, "");
  if (!/^\d{1,12}(\.\d+)?$/.test(s)) return null;
  const [whole, frac = ""] = s.split(".");
  if (frac.length > decimals && /[1-9]/.test(frac.slice(decimals))) return null;
  return BigInt(whole) * 10n ** BigInt(decimals) +
    BigInt((frac.slice(0, decimals) || "").padEnd(decimals, "0") || "0");
}

/**
 * Minor units of a currency at a rate -> whole rupees, a half rupee
 * rounding up. For an amount of zero or more: a negative one is cut
 * towards zero (see divRound), so -1,999 halalas at 74.85 give -1,495
 * where 1,999 give 1,496.
 *
 * Not used by any live path today (only tool/rules/fx.test.mjs calls
 * it). Every screen of the console, and the posting it does, converts
 * with money2(amount x rate), to the paisa: USD 1,234.56 at 280.35 is
 * PKR 346,108.90 there and 346,109 here. Anything that starts using
 * this must first settle which of the two is the rule.
 */
function toBasePkr(minor, decimals, rate) {
  const m = rateMicro(rate);
  if (m == null) return null;
  return Number(divRound(BigInt(minor) * m, MICRO * 10n ** BigInt(decimals)));
}

/**
 * Rupees (to the paisa) -> minor units of a currency at a rate, for
 * reports. The sign is put back after rounding, so a negative amount
 * rounds the same way as a positive one. Not used by any live path
 * today (only tool/rules/fx.test.mjs calls it).
 */
function fromBasePkr(pkr, decimals, rate) {
  const m = rateMicro(rate);
  if (m == null) return null;
  const neg = Number(pkr) < 0;
  const abs = BigInt(Math.abs(Math.round((Number(pkr) || 0) * 100)));
  const out = Number(divRound(abs * MICRO * 10n ** BigInt(decimals),
    m * 100n));
  return neg ? -out : out;
}

/** The reverse of a rate, to six places: 77 -> "0.012987". */
function inverse(rate) {
  const m = rateMicro(rate);
  if (m == null) return null;
  const inv = divRound(MICRO * MICRO, m);
  return inv > 0n ? rateText(inv) : null;
}

function validateCurrency(body) {
  const b = body || {};
  const c = code(b.code);
  if (!isCode(c)) return { ok: false, error: "The code is three letters, like SAR." };
  const name = String(b.name || "").trim().slice(0, 60);
  if (!name) return { ok: false, error: "Enter the currency name." };
  const decimals = Number(b.decimals);
  if (!Number.isInteger(decimals) || decimals < 0 || decimals > 4) {
    return { ok: false, error: "Decimal places are 0 to 4." };
  }
  if (c === BASE && b.active === false) {
    return { ok: false, error: "PKR is the accounting currency and stays on." };
  }
  return { ok: true, value: { code: c, name,
    symbol: String(b.symbol || c).trim().slice(0, 6) || c, decimals,
    active: b.active !== false, reporting: b.reporting !== false } };
}

function validateRate(body, currencies) {
  const b = body || {};
  const from = code(b.from);
  const to = code(b.to || BASE);
  const known = (c) => currencies.some((x) => x.code === c && x.active);
  if (!isDate(b.date)) return { ok: false, error: "Choose the effective date." };
  if (!known(from) || !known(to)) {
    return { ok: false, error: "Choose two currencies that are switched on." };
  }
  if (from === to) return { ok: false, error: "Choose two different currencies." };
  const m = rateMicro(b.rate);
  if (m == null) {
    const digits = rateDigits(b.rate);
    return { ok: false, error: digits == null || /\s/.test(digits)
      ? rateProblem(b.rate)
      : "Enter the rate as a number above 0, up to six decimal places. " +
        "Zero is not a rate." };
  }
  return { ok: true, value: { date: String(b.date), from, to,
    rate: rateText(m), remarks: String(b.remarks || "").trim().slice(0, 300) } };
}

const rateId = (r) => `${r.date}_${r.from}_${r.to}`;
const live = (r) => r.status !== "withdrawn";

/**
 * The rate of one unit of [currency] in rupees on [date], from the
 * rates given: the latest day on or before it, the pair itself first,
 * its reverse second. Null when there is none; never zero.
 */
function pickRate(rates, currency, date) {
  const c = code(currency);
  if (c === BASE) return { rate: "1", source: "base", date: "" };
  const on = (from, to) => rates
    .filter((r) => live(r) && r.from === from && r.to === to && r.date <= date)
    .sort((a, b) => b.date.localeCompare(a.date))[0];
  const direct = on(c, BASE);
  const reverse = on(BASE, c);
  if (direct && (!reverse || direct.date >= reverse.date)) {
    return { rate: direct.rate, source: "daily", date: direct.date,
      id: rateId(direct) };
  }
  if (reverse) {
    const inv = inverse(reverse.rate);
    if (inv) return { rate: inv, source: "daily", date: reverse.date,
      id: rateId(reverse), inverted: true };
  }
  return null;
}

async function listCurrencies(db) {
  const snap = await db.collection("fxCurrencies").get();
  const saved = snap.docs.map((d) => ({ code: d.id, ...(d.data() || {}) }));
  const out = [...saved];
  for (const d of DEFAULTS) {
    if (!out.some((x) => x.code === d.code)) {
      out.push({ ...d, active: true, reporting: true });
    }
  }
  return out.map((c) => ({ code: c.code, name: String(c.name || c.code),
    symbol: String(c.symbol || c.code), decimals: Number(c.decimals) || 0,
    active: c.active !== false, reporting: c.reporting !== false }))
    .sort((a, b) => (a.code === BASE ? -1 : b.code === BASE ? 1
      : a.code.localeCompare(b.code)));
}

async function ratesFor(db, currency) {
  const c = code(currency);
  const [a, b] = await Promise.all([
    db.collection("fxDailyRates").where("from", "==", c).get(),
    db.collection("fxDailyRates").where("to", "==", c).get()]);
  return [...a.docs, ...b.docs].map((d) => d.data() || {});
}

/** The standing table of Settings, Currencies and rates, if it has one. */
async function standingRate(db, currency) {
  const snap = await db.doc("settings/fxRates").get();
  const row = ((snap.data() || {}).rows || {})[code(currency)] || {};
  const m = rateMicro(row.agency);
  return m == null ? null : rateText(m);
}

/**
 * The rate a transaction in [currency] on [date] is posted at.
 * `override` is a rate a person typed; it needs `mayOverride` and a
 * reason, is written to `fxOverrides`, and never changes the daily
 * rate. No rate found and none typed: refused, never zero.
 */
async function resolve(db, { currency, date, override, who, mayOverride,
  document = "" }) {
  const c = code(currency || BASE);
  if (c === BASE) {
    return { ok: true, value: { currency: BASE, fxRate: "1", rateSource: "base" } };
  }
  const cur = (await listCurrencies(db)).find((x) => x.code === c && x.active);
  if (!cur) return { ok: false, status: 400, error: `${c} is not switched on.` };
  const day = isDate(date) ? String(date) : "";
  if (!day) return { ok: false, status: 400, error: "The date is missing." };
  let auto = pickRate(await ratesFor(db, c), c, day);
  if (!auto) {
    const s = await standingRate(db, c);
    if (s) auto = { rate: s, source: "standing", date: "" };
  }
  const typed = override && override.rate != null && override.rate !== ""
    ? rateMicro(override.rate) : null;
  if (override && override.rate != null && override.rate !== "" &&
      typed == null) {
    return { ok: false, status: 400, error: rateProblem(override.rate) };
  }
  if (typed != null && (!auto || rateText(typed) !== auto.rate)) {
    if (!mayOverride) {
      return { ok: false, status: 403, error: "Your login may not change " +
        "the rate of exchange on a transaction." };
    }
    const reason = String(override.reason || "").trim().slice(0, 300);
    if (reason.length < 3) {
      return { ok: false, status: 400, error: "Say why the rate was changed." };
    }
    const at = new Date().toISOString();
    await db.collection("fxOverrides").add({ currency: c, date: day,
      autoRate: auto ? auto.rate : "", autoSource: auto ? auto.source : "missing",
      appliedRate: rateText(typed), reason, by: who.email,
      byName: who.name, at, document });
    return { ok: true, value: { currency: c, fxRate: rateText(typed),
      rateSource: "override", autoRate: auto ? auto.rate : "",
      overrideBy: who.name, overrideAt: at, overrideReason: reason,
      decimals: cur.decimals } };
  }
  if (!auto) {
    return { ok: false, status: 409, missingRate: true, error:
      `There is no ${c} to PKR rate for ${day}. Add it in Daily ROE ` +
      "Management, or enter an approved rate for this transaction." };
  }
  return { ok: true, value: { currency: c, fxRate: auto.rate,
    rateSource: auto.source, rateDate: auto.date, decimals: cur.decimals } };
}

module.exports = { BASE, DEFAULTS, code, isDate, rateMicro, rateProblem,
  rateText, toMinor,
  toBasePkr, fromBasePkr, inverse, validateCurrency, validateRate, rateId,
  pickRate, listCurrencies, ratesFor, standingRate, resolve };
