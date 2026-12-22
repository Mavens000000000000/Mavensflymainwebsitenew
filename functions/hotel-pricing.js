/**
 * The price of a hotel stay in the Posting Center, worked out in one place
 * (owner, 22 Dec: "I chose SAR and every row asks for rupees", "the nights
 * are not calculated").
 *
 * Somebody types how the stay is charged, a rate, its currency and the rate
 * of exchange: that is a P, `{ basis, rate, currency, roe, roeReason }`, its
 * figures as text. The rooms, the nights and the guests are the row's own,
 * and nights are never typed: they follow from check-in and check-out. What
 * comes out is a Pricing, for the selling price and for the vendor cost
 * alike:
 *
 *   { basis, rate, currency, roe, roeSource, roeDate, roeReason,
 *     rooms, nights, persons, qty, unitPkr, amountFx, amountPkr }
 *
 * One order of rounding, the console's own (money2): the rate in rupees is
 * rate x ROE to the paisa, the amount is quantity x that. The invoice line
 * is written in the same two figures, so the line, the ledger, the row and
 * the screen never differ by a paisa.
 *
 * A stored Pricing is believed only while it still comes to the rupees
 * beside it ([pricingFor]); a stale sum is never printed next to a new
 * amount. One whose count is missing (rooms not stated) is worth 0 and
 * holds its row back until the count is there: it never becomes a price of
 * its own accord.
 */
"use strict";

const fx = require("./fx.js");

/** The four ways to charge, by the console's names (`HotelRateMode`). */
const BASES = {
  perRoomNight: "Per room per night",
  perPerson: "Per person per night",
  perPersonStay: "Per person for the stay",
  total: "Total",
};
const isBasis = (b) => Object.prototype.hasOwnProperty.call(BASES, b);

/** To the paisa, exactly as the console rounds (money2). */
const round2 = (n) => Math.round(n * 100) / 100;
const near = (a, b) => Math.abs(a - b) < 0.005;
/** No amount in the books is ten digits long. */
const TOO_LARGE = 1e10;

// ── The stay ───────────────────────────────────────────────────────────

/** The day [d] ("2027-01-10") counted from 1970; null when there is none. */
function dayNumber(d) {
  const at = /^\d{4}-\d{2}-\d{2}$/.test(String(d || ""))
    ? Date.parse(`${d}T00:00:00Z`) : NaN;
  return !Number.isNaN(at) && new Date(at).toISOString().startsWith(d)
    ? at / 86400000 : null;
}

/**
 * Nights of a stay: check-out day minus check-in day, never below 0; 0 when
 * one of the two is missing or is not a date. The console's `nightsOf`.
 */
function nightsOf(checkIn, checkOut) {
  const [from, to] = [dayNumber(checkIn), dayNumber(checkOut)];
  return from == null || to == null ? 0 : Math.max(0, to - from);
}

/**
 * The nights a cell says: 4 for "4", "4 nights" and "5D/4N"; null when it
 * says no whole number of nights, 0 included. It is only ever compared with
 * the dates.
 */
function nightsSaid(raw) {
  const s = String(raw == null ? "" : raw).trim();
  const m = /(?:^|[^\d.])(\d+(?:\.\d+)?)\s*-?\s*(?:n|nts?|nights?)\b/i.exec(` ${s}`) ||
    /^(?:n|nts?|nights?)?\s*[:=]?\s*(\d+(?:\.\d+)?)$/i.exec(s);
  const n = m ? Number(m[1]) : 0;
  return Number.isInteger(n) && n > 0 && n < 1000 ? n : null;
}

/** A count, 0 for none: what a sheet reader takes for one, below 1,000. */
const count = (v) => {
  const n = Number(v);
  return Number.isInteger(n) && n > 0 && n < 1000 ? n : 0;
};

/** What a price is multiplied by, from the fields of a hotel row. */
function stayOf(fields) {
  const f = fields || {};
  const [from, to] = [dayNumber(f.checkIn), dayNumber(f.checkOut)];
  const dated = from != null && to != null;
  return { rooms: count(f.rooms), nights: nightsOf(f.checkIn, f.checkOut),
    persons: count(f.guests), dated, backwards: dated && to < from };
}

/** How many times the rate is charged; 0 when a count for it is missing. */
function quantityOf(basis, stay) {
  if (basis === "perRoomNight") return stay.rooms * stay.nights;
  if (basis === "perPerson") return stay.persons * stay.nights;
  if (basis === "perPersonStay") return stay.persons;
  return 1;
}

/** What a price charged by [basis] still needs from the row, in words. */
function lacking(basis, stay) {
  const out = [];
  if (basis === "perRoomNight" && !stay.rooms) {
    out.push("Rooms not stated — needed to price per room per night");
  }
  if (["perPerson", "perPersonStay"].includes(basis) && !stay.persons) {
    out.push("Guests not stated — needed to price per person");
  }
  if (["perRoomNight", "perPerson"].includes(basis) && !stay.nights) {
    out.push(!stay.dated ? "Dates missing — needed to price per night"
      : stay.backwards
        ? "Check-out is before check-in — needed to price per night"
        : "Same-day stay: 0 nights — price it as a total");
  }
  return out;
}

// ── What was typed ─────────────────────────────────────────────────────

/**
 * An amount as a person types one: "470", "36,190.50", "1,23,456"; kept to
 * the paisa. Null when it is not one: a comma is only ever between groups
 * of digits, so "77,5" is a mistake and never 775.
 */
function typedAmount(raw) {
  const s = String(raw).trim().replace(/\s+/g, ",");
  if (!/^\d{1,3}(,\d{2,3})*,\d{3}(\.\d+)?$/.test(s) &&
      !/^(\d+(\.\d*)?|\.\d+)$/.test(s)) return null;
  const n = Number(s.replace(/,/g, ""));
  return n < TOO_LARGE ? round2(n) : null;
}

/**
 * What somebody typed for one side of a stay ([what]: "rate" or "cost"):
 * `{ price }`, `{ blank }` when there is no figure in it, or `{ error }` in
 * words. Rupees need no rate of exchange; whatever stands beside them is
 * left alone.
 */
function readPrice(raw, what = "rate") {
  const p = raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {};
  const said = String(p.rate == null ? "" : p.rate).trim();
  if (!said) return { blank: true };
  const rate = typedAmount(said);
  if (rate == null) {
    return { error: `The ${what} "${said.slice(0, 40)}" is not an amount.` };
  }
  if (!(rate > 0)) return { blank: true };
  if (!isBasis(p.basis)) {
    return { error: `Say how the ${what} is charged: per room per night, ` +
      "per person per night, per person for the stay, or a total." };
  }
  const currency = fx.code(p.currency);
  if (!/^[A-Z]{3}$/.test(currency)) {
    return { error: `Choose the currency of the ${what}.` };
  }
  const price = { basis: p.basis, rate, currency, roe: 1,
    roeReason: String(p.roeReason == null ? "" : p.roeReason).trim()
      .slice(0, 300) };
  if (currency === fx.BASE) return { price };
  const typed = String(p.roe == null ? "" : p.roe).trim();
  if (!typed) {
    return { error: `Enter the rate of exchange (ROE) of ${currency}.` };
  }
  const micro = fx.rateMicro(typed);
  if (micro == null) return { error: fx.rateProblem(typed) };
  return { price: { ...price, roe: Number(fx.rateText(micro)) } };
}

/** The sum: the [price] with the counts of [stay]. */
function workOut(price, stay) {
  const { basis, rate, currency, roe } = price;
  const { rooms, nights, persons } = stay;
  const qty = quantityOf(basis, stay);
  const unitPkr = round2(rate * roe);
  return { basis, rate, currency, roe, roeSource: price.roeSource || "",
    roeDate: price.roeDate || "", roeReason: price.roeReason || "",
    rooms, nights, persons, qty, unitPkr,
    amountFx: round2(rate * qty), amountPkr: round2(qty * unitPkr) };
}

/** "" for a sum the books can hold, else why it is not one. */
const sumProblem = (p) => (p.amountPkr < TOO_LARGE && p.amountFx < TOO_LARGE
  ? "" : `PKR ${amountWords(p.amountPkr)} is not a price. Check the rate.`);

// ── What is stored ─────────────────────────────────────────────────────

/**
 * A stored Pricing worked out again with the row's present [fields], or null
 * when there is none or it does not come to [pkr], the rupees beside it.
 */
function holding(stored, fields, pkr) {
  const p = stored || {};
  if (!isBasis(p.basis) || !(Number(p.rate) > 0) || !(Number(p.roe) > 0) ||
      !/^[A-Z]{3}$/.test(String(p.currency))) return null;
  const now = workOut({ ...p, rate: Number(p.rate), roe: Number(p.roe) },
    stayOf(fields));
  return near(now.amountPkr, Number(pkr) || 0) ? now : null;
}

/** The price behind the selling amount of [row]; null when none holds. */
function pricingFor(row) {
  const r = row || {};
  return r.service === "hotel"
    ? holding(r.pricing, r.fields, (r.fields || {}).salePkr) : null;
}

/** The price behind the vendor cost of [row]; null when none holds. */
function costPricingFor(row) {
  const r = row || {}, c = r.cost || {};
  return r.service === "hotel" ? holding(c.pricing, r.fields, c.costPkr)
    : null;
}

/** What keeps the price [p] from being one yet; nothing when it is one. */
const waitingFor = (p, fields) => (p && !p.qty
  ? lacking(p.basis, stayOf(fields)) : []);

/**
 * True when two prices are the same: basis, rate, currency and rate of
 * exchange. Where the rate of exchange came from is not part of it.
 */
const samePrice = (a, b) => !!a && !!b && ["basis", "rate", "currency", "roe"]
  .every((k) => a[k] === b[k]);

/**
 * The note of the price in another currency, for the whole stay, as a row
 * keeps it (`pricedAt`, `cost.fx`): { currency, amount, rate } and, when it
 * is known, where the rate of exchange came from. Null for rupees.
 */
function priceNote(p) {
  if (!p || p.currency === fx.BASE || !(p.amountFx > 0)) return null;
  return { currency: p.currency, amount: p.amountFx, rate: p.roe,
    ...(p.roeSource ? { roeSource: p.roeSource, roeDate: p.roeDate,
      roeReason: p.roeReason } : {}) };
}

// ── In words ───────────────────────────────────────────────────────────

const grouped = (n, least, most) => n.toLocaleString("en-US",
  { minimumFractionDigits: least, maximumFractionDigits: most });
/** 3,760 and 36,190.50, as the console writes an amount (MoneyFormat). */
function amountWords(v) {
  const n = round2(Number(v) || 0);
  return Number.isInteger(n) ? grouped(n, 0, 0) : grouped(n, 2, 2);
}
/**
 * A rate of exchange as the console writes it: 77 and 77.50. One with more
 * than two places is written in full, or the sum would not add up.
 */
const roeWords = (roe) => (round2(roe) === roe ? amountWords(roe)
  : grouped(roe, 0, 6));
const some = (n, what) => `${n} ${what}${n === 1 ? "" : "s"}`;

/**
 * The sentence a customer checks and a vendor bill carries: to the letter
 * the console's `hotelModeCalculation`, whose readers (invoice_costs.dart)
 * recover a cost from it. Pinned to it by
 * tool/rules/fixtures/hotel-working-words.json. Never a " — " in it: the
 * readers split on that.
 */
function hotelWorking(p) {
  const { currency, rooms, nights, persons } = p;
  const rate = `${currency} ${amountWords(p.rate)}`;
  const sum = `${currency} ${amountWords(p.amountFx)}` +
    (currency === fx.BASE ? "" : ` at ${roeWords(p.roe)} = ` +
      `${fx.BASE} ${amountWords(p.amountPkr)}`);
  const also = (...parts) => {
    const said = parts.filter(Boolean).join(", ");
    return said ? ` (${said})` : "";
  };
  if (p.basis === "perRoomNight") {
    return `${rate} × ${some(rooms, "room")} × ${some(nights, "night")} = ${sum}`;
  }
  if (p.basis === "perPerson") {
    return `${rate} per person × ${some(persons, "person")} × ` +
      `${some(nights, "night")} = ${sum}${also(rooms && some(rooms, "room"))}`;
  }
  if (p.basis === "perPersonStay") {
    return `${rate} per person for the stay × ${some(persons, "person")} = ` +
      `${sum}${also(rooms && some(rooms, "room"),
        nights && some(nights, "night"))}`;
  }
  const size = [nights && some(nights, "night"), rooms && some(rooms, "room")]
    .filter(Boolean).join(" × ");
  return `Total for the stay: ${sum}${also(size,
    persons && some(persons, "person"))}`;
}

/** What the console is shown of a price: with its sentence, made now. */
const shown = (p) => (p ? { ...p, words: hotelWorking(p) } : null);

/** The facts of a price on an invoice line, as the invoice editor names them. */
const priceFacts = (p) => [{ l: "Rate basis", v: BASES[p.basis] },
  { l: "Calculation", v: hotelWorking(p) }];

/**
 * Why rupees sent beside a price are not its own. [p] is a Pricing, or a
 * plain { currency, amount, rate } of the other services; [what] is
 * "Working" or "Cost working".
 */
function doesNotAddUp(p, pkr, what = "Working") {
  const sum = p.basis ? p : { rate: p.amount, currency: p.currency,
    roe: p.rate, amountPkr: round2(p.amount * p.rate) };
  const times = {
    perRoomNight: () => [some(p.rooms, "room"), some(p.nights, "night")],
    perPerson: () => [some(p.persons, "person"), some(p.nights, "night")],
    perPersonStay: () => [some(p.persons, "person")],
  }[p.basis];
  const typed = [`${sum.currency} ${amountWords(sum.rate)}`,
    ...(times ? times() : [])].join(" × ");
  const comesTo = sum.currency !== fx.BASE
    ? `${typed} at ${roeWords(sum.roe)} is PKR ${amountWords(sum.amountPkr)}`
    : times ? `${typed} is PKR ${amountWords(sum.amountPkr)}`
      : `${typed} was typed`;
  return `${what} does not add up: ${comesTo}, not PKR ${amountWords(pkr)}. ` +
    "Open the row again.";
}

module.exports = { BASES, round2, nightsOf, nightsSaid, stayOf, quantityOf,
  lacking, typedAmount, readPrice, workOut, sumProblem, holding, pricingFor,
  costPricingFor, waitingFor, samePrice, priceNote, amountWords, roeWords,
  hotelWorking, shown, priceFacts, doesNotAddUp };
