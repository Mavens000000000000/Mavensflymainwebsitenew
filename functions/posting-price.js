/**
 * A price typed in a window of the Posting Center, on top of what the row
 * has: the selling price and the vendor cost, in rupees or in another
 * currency, and for a stay per room, night or person.
 *
 *  - [priced], [noted]: one side of one row, by itself;
 *  - [asTyped]: the posting window, for one ticked row;
 *  - [savedPrice], [savedCost]: the pencil, on a row that is not posted yet;
 *  - [savedPrice], [editedCost]: the entry window, on one that is.
 *
 * All go by the same rules. What a window does not mention stays as it is
 * stored, for as long as it is still true. The server works every sum out
 * itself; a figure in rupees that a window sends beside a price is only
 * compared. Nothing is ever dropped without a word.
 *
 * Nothing here writes, and only [contextOf] reads: `ctx` brings the rest
 * what it needs.
 *   day, today  the rates of exchange of the day (`ratesOn` in
 *               posting-roe.js) and its date;
 *   reasons     what was typed under "Why this rate?", by currency and rate;
 *               undefined from a console that never asks (see posting-roe.js);
 *   reason      one reason for everything in the request;
 *   vendors     the vendor accounts by id.
 */
"use strict";

const fx = require("./fx.js");
const hp = require("./hotel-pricing.js");
const roe = require("./posting-roe.js");
const sp = require("./service-posting.js");
const { companyToday } = require("./visa-travel.js");

const near = (a, b) => Math.abs(a - b) < 0.005;
const NO_BASIS = "Only a hotel row is priced by room, night or person.";
const WORKING = { rate: "Working", cost: "Cost working" };

/** The rate of exchange a stored price, or price note, was made at. */
const keptRate = (pricing, note) => pricing || (note ? { currency:
  note.currency, roe: note.rate, ...sp.marksOn(note) } : null);
const sellingRate = (row) => keptRate(hp.pricingFor(row), sp.pricedAt(row));
const costRate = (row) => keptRate(hp.costPricingFor(row),
  ((row || {}).cost || {}).fx);

/**
 * A price typed for the hotel [row] ([what]: "rate" or "cost"), worked out
 * with the row's own rooms, nights and guests:
 *   { pricing, problem, needsReason, changed }
 * `pricing` is null when no figure was typed or it cannot be read. `problem`
 * says what is wrong, "" when nothing is; `needsReason` when it is only that
 * nobody said why the rate of exchange was changed. `changed`: it is a rate
 * nobody has a record of yet. [kept] is the rate it was stored at. [beside]
 * is what the window made of it in rupees, undefined when it does not say.
 */
function priced(row, typed, { beside, kept, what = "rate" }, ctx) {
  const none = { pricing: null, problem: "", changed: false };
  if (row.service !== "hotel") return { ...none, problem: NO_BASIS };
  const { price, error } = hp.readPrice(typed, what);
  if (!price) return { ...none, problem: error || "" };
  const said = roe.marksFor({ ...price, kept,
    reason: price.roeReason || ctx.reason }, ctx);
  const pricing = hp.workOut({ ...price, ...(said.marks || roe.marksOf(null)) },
    hp.stayOf(row.fields));
  const rupees = beside === undefined ? null : sp.money(beside) || 0;
  // What the window showed is what is saved. A count somebody filled in
  // since, or a sum that went wrong on the way, is looked at again.
  const differs = pricing.qty && rupees != null &&
    Math.abs(rupees - pricing.amountPkr) > 1;
  return { pricing, needsReason: said.needsReason === true,
    changed: !said.kept,
    problem: said.error || hp.sumProblem(pricing) || (differs
      ? hp.doesNotAddUp(pricing, rupees, WORKING[what]) : "") };
}

/**
 * [pkr] rupees with a price in another currency beside them ([typed]):
 * { note, problem, needsReason, changed } in the same sense. A note that does
 * not come to the rupees is a problem, never left out in silence.
 */
function noted(typed, pkr, { kept, what = "rate" }, ctx) {
  const note = sp.cleanFx(typed);
  if (!note || !(pkr > 0)) return { note: null, problem: "", changed: false };
  if (!sp.fxForPkr(note, pkr)) {
    return { note: null, changed: false,
      problem: hp.doesNotAddUp(note, pkr, WORKING[what]) };
  }
  const said = roe.marksFor({ currency: note.currency, roe: note.rate, kept,
    reason: (typed || {}).roeReason || ctx.reason }, ctx);
  // From an older console it is kept as it always was, without the marks.
  return { note: { ...note, ...(ctx.reasons === undefined ? {} : said.marks) },
    problem: said.error || "", needsReason: said.needsReason === true,
    changed: !said.kept };
}

// ── The posting window ──────────────────────────────────────────────────

/** The selling side of [row], on top of what is [stored]; a problem or "". */
function sell(row, stored, { rate, fx: typed, price }, ctx) {
  const kept = sellingRate(stored);
  if (price) {
    const { pricing, problem } = priced(row, price, { beside: rate, kept }, ctx);
    row.fields.salePkr = pricing ? pricing.amountPkr : 0;
    Object.assign(row, { pricing, pricedAt: null });
    return problem;
  }
  if (rate === undefined) return "";
  const was = Number((stored.fields || {}).salePkr) || 0;
  const pkr = sp.money(rate) || 0;
  const said = sp.cleanFx(typed);
  row.fields.salePkr = pkr;
  // Rupees alone, or the price sent back as it is stored: what is kept with
  // the rupees stays while it comes to them.
  if (!said || (near(pkr, was) && sp.sameNote(said, sp.pricedAt(stored)))) {
    return "";
  }
  const { note, problem } = noted(typed, pkr, { kept }, ctx);
  row.pricedAt = note;
  if (row.pricing) row.pricing = null;
  return problem;
}

/** The vendor chosen for a cost, with its bill number. */
function supplier(c, { vendors }) {
  const v = vendors.get(sp.clip(c.vendorId, 80));
  return { vendorId: v ? v.id : "", vendorName: v ? v.name : "",
    billRef: sp.clip(c.billRef, 60) };
}

/** The cost side of [row], in the same way. */
function buy(row, stored, { cost, costFx, costPrice }, ctx) {
  if (cost === undefined && !costPrice) return "";
  const c = (cost === undefined ? stored.cost : cost) || {};
  const who = supplier(c, ctx);
  const kept = costRate(stored);
  /** A cost sent back as it was is none: only its bill number may be new. */
  const asItWas = () => ({ ...stored.cost,
    billRef: who.billRef || (stored.cost || {}).billRef || "" });
  if (costPrice) {
    const { pricing, problem } = priced(row, costPrice, { kept, what: "cost",
      beside: cost === undefined ? undefined : c.costPkr }, ctx);
    const costPkr = pricing ? pricing.amountPkr : 0;
    if (!pricing && !who.vendorId) row.cost = null;
    else if (pricing && sp.sameCost({ ...stored, fields: row.fields },
      who.vendorId, costPkr, hp.priceNote(pricing), pricing)) {
      row.cost = asItWas();
    } else {
      row.cost = { ...who, costPkr, fx: hp.priceNote(pricing),
        ...(pricing ? { pricing } : {}) };
    }
    return problem;
  }
  const costPkr = sp.money(c.costPkr) || 0;
  if (!who.vendorId && !costPkr) {
    row.cost = null;
    return "";
  }
  if (sp.sameCost(stored, who.vendorId, costPkr,
    sp.cleanFx(costFx) || undefined)) {
    row.cost = asItWas();
    return "";
  }
  const { note, problem } = noted(costFx, costPkr, { kept, what: "cost" }, ctx);
  row.cost = { ...who, costPkr, fx: note };
  return problem;
}

/**
 * The [stored] row as it is posted with what the window [said] of it, and why
 * it cannot be: { row, block }. [said]: { agent, rate, fx, price, cost,
 * costFx, costPrice }, each undefined when the window did not mention it. The
 * rate that was just saved is then the rate that is posted.
 */
function asTyped(stored, said, ctx) {
  const row = { ...stored,
    fields: { ...sp.withNights(stored.service, stored.fields) } };
  if (said.agent) {
    row.agentId = said.agent.id;
    row.agentName = said.agent.name;
  }
  const sold = sell(row, stored, said, ctx);
  const bought = buy(row, stored, said, ctx);
  const reasons = sp.postReasons(row);
  // The reasons alone end without a full stop, as on the list.
  if (row.state !== "imported" || !(sold || bought)) {
    return { row, block: reasons.join(". ") };
  }
  return { row, block: [...reasons.filter((r) =>
    !(sold && r === "Rate required") && !(bought && r === "Cost missing"))
    .map((r) => `${r}.`), sold, bought].filter(Boolean).join(" ") };
}

// ── The pencil, and the entry window ────────────────────────────────────

const WHY = "Say why the rate was changed.";
/** Refused in the words of the window it was typed in. */
const refused = ({ problem, needsReason }) =>
  ({ error: needsReason ? WHY : problem });

/**
 * The selling price of [row] after its details became [fields] (`salePkr`,
 * the rupees typed, among them). Of [typed]:
 *   pricing   a price per room, night or person; null takes it off; undefined
 *             when the window says nothing of it;
 *   pricedAt  the price in another currency beside plain rupees, null for
 *             rupees alone, undefined when nothing is said.
 * Answers { error }, or { fields, pricing, pricedAt, changed }.
 */
function savedPrice(row, fields, typed, ctx) {
  const now = { ...row, fields };
  const kept = sellingRate(row);
  const as = (pricing, changed = false) => ({ changed,
    fields: { ...fields, salePkr: pricing ? pricing.amountPkr : 0 },
    pricing, pricedAt: hp.priceNote(pricing) });
  if (typed.pricing) {
    const said = priced(now, typed.pricing, { kept }, { ...ctx, reasons: {} });
    return said.problem ? refused(said) : as(said.pricing, said.changed);
  }
  const before = hp.pricingFor(row);
  if (typed.pricing === undefined && before && !before.qty &&
      !(fields.salePkr > 0)) {
    // A price that waits for a count takes the one that is there now.
    return as(hp.workOut(before, hp.stayOf(fields)));
  }
  const said = typed.pricedAt === undefined ? undefined
    : sp.cleanFx(typed.pricedAt);
  const held = typed.pricing === undefined ? hp.pricingFor(now) : null;
  const note = hp.priceNote(held);
  if (held && (said === undefined || (said ? sp.sameNote(said, note)
    : !note))) {
    return { fields, pricing: held, pricedAt: note, changed: false };
  }
  // Plain rupees. A note stays with them while it comes to them; the one of
  // a price that was taken off goes with that price.
  const own = typed.pricing === undefined ? row.pricedAt : null;
  const rupees = { fields, pricing: null, changed: false };
  if (!said || sp.sameNote(said, own) || !sp.fxForPkr(said, fields.salePkr)) {
    return { ...rupees, pricedAt: sp.pricedAt({ fields,
      pricedAt: said === undefined || sp.sameNote(said, own) ? own : null }) };
  }
  const asks = "roeReason" in typed.pricedAt || ctx.reason !== undefined;
  const told = noted(typed.pricedAt, fields.salePkr, { kept },
    { ...ctx, reasons: asks ? {} : undefined });
  return told.problem ? refused(told)
    : { ...rupees, pricedAt: told.note, changed: told.changed };
}

/**
 * The stored vendor cost of a hotel [row] after its details became [fields]:
 * one that is charged per room, night or person follows the counts, also
 * when the selling amount beside it is agreed and stays. Null when the cost
 * stays as it is.
 */
function savedCost(row, fields) {
  const before = hp.costPricingFor(row);
  if (!before || hp.costPricingFor({ ...row, fields })) return null;
  const pricing = hp.workOut(before, hp.stayOf(fields));
  return { ...row.cost, costPkr: pricing.amountPkr,
    fx: hp.priceNote(pricing), pricing };
}

/**
 * The vendor cost of a posted [row] after its details became [fields], as the
 * entry window sent it: [sent] is { vendorId, costPkr, billRef, pricing }, or
 * null to take it off; undefined keeps it, and one that is charged per room,
 * night or person then follows the counts. [costFx] is its price in another
 * currency, null for a cost in rupees, undefined from a console that does not
 * say. Answers { error }, or { cost, changed, rateChanged }.
 *
 * A cost sent back as it was is no change: it keeps the currency it was
 * entered in, and its bill.
 */
function editedCost(row, fields, sent, costFx, ctx) {
  const was = row.cost && row.cost.vendorId ? row.cost : null;
  const same = { cost: was, changed: false, rateChanged: false };
  if (sent === undefined) {
    // Nobody mentioned it, and it is not true any more: a cost per room,
    // night or person follows them, whatever becomes of the selling amount.
    const now = was && savedCost(row, fields);
    if (!now) return same;
    const [waits] = hp.waitingFor(now.pricing, fields);
    if (waits) return { error: `The vendor cost cannot be worked out. ${waits}.` };
    const { bill, ...cost } = now;
    return { ...same, cost, changed: true };
  }
  if (sent === null) return { ...same, cost: null, changed: !!was };
  const c = sent || {};
  const vendorId = sp.clip(c.vendorId, 80);
  const now = { ...row, fields };
  const kept = costRate(row);
  let costPkr = sp.money(c.costPkr) || 0;
  let said = null;
  if (c.pricing) {
    said = priced(now, c.pricing, { kept, what: "cost" },
      { ...ctx, reasons: {} });
    costPkr = said.pricing ? said.pricing.amountPkr : 0;
    if (!said.problem && said.pricing && sp.sameCost(now, vendorId, costPkr,
      hp.priceNote(said.pricing), said.pricing)) return same;
    if (!said.problem) {
      const [waits] = hp.waitingFor(said.pricing, fields);
      if (waits) return { error: `The vendor cost cannot be worked out. ${waits}.` };
    }
  } else {
    // On a big stay the paisas of every night add up to more than the rupee
    // a note may differ by: the one that is stored is no less the same.
    const note = costFx === undefined ? undefined : sp.cleanFx(costFx);
    if (sp.sameCost(row, vendorId, costPkr, note)) return same;
    // A console from before it asked for a reason sent riyals that did not
    // come to the rupees, and the bill was a rupee bill. It still is.
    const older = ctx.reason === undefined;
    said = noted(older && !sp.fxForPkr(costFx, costPkr) ? null : costFx,
      costPkr, { kept, what: "cost" },
      { ...ctx, reasons: older ? undefined : {} });
  }
  if (said.problem) return refused(said);
  const v = ctx.vendors.get(vendorId);
  if ((costPkr > 0) !== !!v) {
    return { error: v ? "Write the vendor cost, or take the vendor off."
      : "Choose the vendor for this cost, or clear the cost." };
  }
  if (!v) return { ...same, cost: null, changed: !!was };
  return { changed: true, rateChanged: said.changed, cost: {
    vendorId: v.id, vendorName: v.name, costPkr, billRef: sp.clip(c.billRef, 60),
    fx: said.pricing ? hp.priceNote(said.pricing) : said.note || null,
    ...(said.pricing ? { pricing: said.pricing } : {}) } };
}

/** The currencies whose rate of the day these prices need, by code. */
const currenciesOf = (...prices) => prices.map((x) =>
  fx.code((x || {}).currency)).filter((c) => /^[A-Z]{3}$/.test(c));

/**
 * What the prices in a request of the pencil or the entry window ([body])
 * are judged by. Reads the rates of the day of their currencies.
 */
async function contextOf(db, body, vendors) {
  const today = companyToday();
  return { today, reason: body.roeReason, vendors, day: await roe.ratesOn(db,
    currenciesOf(body.pricing, body.pricedAt, (body.cost || {}).pricing,
      body.costFx), today) };
}

module.exports = { sellingRate, costRate, priced, noted, asTyped, savedPrice,
  savedCost, editedCost, currenciesOf, contextOf };
