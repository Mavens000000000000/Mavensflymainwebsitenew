/**
 * The rate of exchange behind a price of the Posting Center: where it came
 * from, when somebody has to say why it was changed, and the record of it.
 *
 * It asks the one rule every invoice and receipt goes by (`resolve` in
 * fx.js), so a changed rate leaves the same record in `fxOverrides`, a
 * currency that is not switched on is refused, and a rate typed on a day
 * without any is taken as it is.
 *
 *  - A rate typed now that is not the day's needs a reason of three
 *    letters. A console from before 22 December has no box for it and sends
 *    no `roeReasons` at all: nothing is held back then, and the record says
 *    so.
 *  - A price stored earlier never waits for one: the rate that was just
 *    saved is the rate that is posted. Its record says which day's rate it
 *    is.
 *
 * With a price stand its three marks: `roeSource` ("daily", "standing",
 * "typed", "" for rupees or when nobody knows), `roeDate`, the day the price
 * was made, and `roeReason`.
 */
"use strict";

const fx = require("./fx.js");
const { showDate } = require("./visa-travel.js");

const OLDER = "No reason given (older console window).";
/** How a reason is named on the wire: "SAR|77.5". */
const reasonKey = (currency, roe) => `${currency}|${String(Number(roe))}`;
const marksOf = (x) => ({ roeSource: (x || {}).roeSource || "",
  roeDate: (x || {}).roeDate || "", roeReason: (x || {}).roeReason || "" });

/**
 * The rate of the day [date] for each of [currencies], by its code:
 * { rate: "77", source: "daily" | "standing" }, { rate: "" } when there is
 * none, and { rate: "", error } for a currency that is not switched on.
 * Rupees have no entry. Reads the currency list and the daily rates of each
 * currency; writes nothing.
 */
async function ratesOn(db, currencies, date) {
  const list = [...new Set(currencies)].filter((c) => c && c !== fx.BASE);
  const found = await Promise.all(list.map((currency) =>
    fx.resolve(db, { currency, date })));
  return Object.fromEntries(list.map((c, i) => {
    const { ok, value, missingRate, error } = found[i];
    return [c, ok ? { rate: value.fxRate, source: value.rateSource }
      : { rate: "", ...(missingRate ? {} : { error }) }];
  }));
}

const isDays = (of, roe) => !!of.rate && Number(of.rate) === Number(roe);

/**
 * The marks of a price made at [roe] of [currency]: `{ marks }`, or
 * `{ error }` in words when the rate cannot be taken as it is, with
 * `needsReason` when it only wants a reason.
 *
 * [kept] is the stored price it stands in for, if any: { currency, roe, …its
 * marks }. The same rate of the same currency keeps those and asks nothing;
 * the answer then says `kept` too.
 * [reason] is what was typed beside this one price; [day] comes from
 * [ratesOn] and [today] is its date. [reasons] is `roeReasons` of the
 * request, undefined from an older console.
 */
function marksFor({ currency, roe, reason, kept }, { day, today, reasons }) {
  if (currency === fx.BASE) return { marks: marksOf(null) };
  if (kept && kept.currency === currency && Number(kept.roe) === Number(roe)) {
    return { marks: marksOf(kept), kept: true };
  }
  const of = (day || {})[currency] || { rate: "" };
  const older = reasons === undefined;
  if (of.error && !older) return { error: of.error };
  if (isDays(of, roe)) {
    return { marks: { roeSource: of.source, roeDate: today, roeReason: "" } };
  }
  const why = String((reasons || {})[reasonKey(currency, roe)] || reason || "")
    .trim().slice(0, 300);
  if (of.rate && why.length < 3 && !older) {
    return { needsReason: true,
      error: `Say why the rate was changed: ${currency} ${Number(roe)}, ` +
      `${of.source === "standing" ? "the standing rate" : "today's Daily ROE"} ` +
      `is ${Number(of.rate)}.` };
  }
  return { marks: { roeSource: "typed", roeDate: today, roeReason: why } };
}

/** What the record of a rate that is not the day's says by itself. */
function reasonOf({ roeSource, roeDate, roeReason }, of) {
  if (roeReason) return roeReason;
  if (roeDate && roeSource === "daily") {
    return `Priced on ${showDate(roeDate)} at that day's Daily ROE.`;
  }
  if (roeDate && roeSource === "standing") {
    return `Priced on ${showDate(roeDate)} at the standing rate of that day.`;
  }
  // Without a rate of the day it is no change: `resolve` says that.
  return of.rate ? OLDER : "";
}

/** Whether the use of [roe] for [currency] on that [day] leaves a record. */
const isRecorded = (day, currency, roe) => {
  const of = (day || {})[currency] || { rate: "" };
  return currency !== fx.BASE && !of.error && !isDays(of, roe);
};

/**
 * Leaves the record of a rate that is not the day's, on [document]: one for
 * all the prices made at it, whose [marks] these are. Nothing for rupees,
 * for the day's own rate, and for a currency that has been switched off
 * since the price was stored. Writes at most one document, in `fxOverrides`,
 * and answers "" or why there is none.
 */
async function record(db, { currency, roe, marks, day, today, who,
  document }) {
  if (!isRecorded(day, currency, roe)) return "";
  const of = (day || {})[currency] || { rate: "" };
  const reasons = [...new Set(marks.map((m) => reasonOf(m, of)))]
    .filter(Boolean);
  const out = await fx.resolve(db, { currency, date: today,
    override: { rate: String(roe), reason: reasons.join(" ") },
    who, mayOverride: true, document });
  return out.ok ? "" : out.error;
}

module.exports = { OLDER, reasonKey, marksOf, ratesOn, marksFor, reasonOf,
  isRecorded, record };
