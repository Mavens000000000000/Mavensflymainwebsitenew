/**
 * The CEO's Full detail import (owner, 22 Dec): one workbook with a tab for
 * each service and every working on it, the selling side and the cost side.
 * The agent and the vendor accounts are the only thing chosen by hand.
 *
 *  1. [readWorkbook] reads the tabs, with columns of its own: a plain "Rate"
 *     is a rupee price to the basic import, and nothing here;
 *  2. [plan] works every row out: which row of the team it completes, both
 *     prices, both accounts, and where it stands;
 *  3. [answerOf] tells it to the check screen, and [digestOf] is what of it
 *     would be posted, in one word: a press posts only what was checked;
 *  4. [toStore] is a row as it is kept.
 *
 * Nothing here reads or writes the database: server/posting-full-import.js
 * does. The sums are those of hotel-pricing.js, the rates of exchange those
 * of posting-roe.js, the accounts those of posting-import.js, so this door
 * and the windows of the Posting Center never work anything out differently.
 *
 * Where a row stands (`status`):
 *   ready      it will post
 *   error      something on the sheet is wrong
 *   held       it waits for a count, for a reason, or for a person
 *   noAccount  nobody said whose it is, or which vendor its cost is for
 *   setAside   the team set it aside, and the box for those is not ticked
 *   posted     it stands on an invoice already
 *   twice      another row of the file is the same booking
 */
"use strict";

const crypto = require("crypto");
const fx = require("./fx.js");
const hp = require("./hotel-pricing.js");
const pi = require("./posting-import.js");
const { costRate, savedCost, sellingRate } = require("./posting-price.js");
const roe = require("./posting-roe.js");
const sp = require("./service-posting.js");
const vt = require("./visa-travel.js");

const { BASE } = fx;
const { NOTHING, clip, norm, flat } = sp;
const own = (o, k) => (o && typeof o === "object" && !Array.isArray(o) &&
  Object.prototype.hasOwnProperty.call(o, k) ? o[k] : undefined);
const sha = (text) => crypto.createHash("sha256").update(text).digest("hex");
/** [v] as one text, whatever the order its keys come in. */
const stable = (v) => JSON.stringify(v, (_, x) =>
  (x && typeof x === "object" && !Array.isArray(x)
    ? Object.fromEntries(Object.entries(x).sort(([a], [b]) => (a < b ? -1 : 1)))
    : x));

// ── The workbook ───────────────────────────────────────────────────────

/** The six tabs, and what else somebody may call them. */
const TABS = [
  ["Visa", "visa", "visas"],
  ["Ticket", "ticket", "tickets", "airticket", "airtickets"],
  ["Hotel", "hotel", "hotels"],
  ["Transport", "transport", "transfer", "transfers"],
  ["Umrah & Hajj", "umrah", "umrahhajj", "umrahandhajj", "hajj", "hajjumrah",
    "hajjandumrah"],
  ["Tour", "tour", "tours"],
].map(([name, service, ...also]) =>
  ({ name, service, names: [norm(name), service, ...also] }));

/** The service a tab is for: "Hotel", "Hotels", a copied "Hotel (2)". */
function serviceOfTab(name) {
  const n = norm(name).replace(/(table)?\d*$/, "");
  return (TABS.find((t) => t.names.includes(n)) || {}).service || "";
}

/**
 * The columns only this import has. Their own heading goes before another
 * name for them. "Agent" is one: a sheet that names the agents in it would
 * otherwise go to one account as a whole.
 */
const OWN = [
  ["agent", "Agent account", "Agent", "Agent name", "Agency"],
  ["sellingRate", "Selling rate"],
  ["sellingCurrency", "Selling currency"],
  ["sellingRoe", "Selling ROE"],
  ["sellingBasis", "Selling basis"],
  ["sellingTotal", "Selling total (check)", "Selling total"],
  ["vendor", "Vendor account"],
  ["costRate", "Cost rate"],
  ["costCurrency", "Cost currency"],
  ["costRoe", "Cost ROE"],
  ["costBasis", "Cost basis"],
  ["costTotal", "Cost total (check)", "Cost total"],
  ["billRef", "Bill ref", "Bill reference", "Bill number", "Bill no"],
  ["roeReason", "ROE reason"],
  ["description", "Description"],
].map(([key, label, ...also]) =>
  ({ key, label, names: [label, ...also].map(norm) }));
const isBasis = (column) => column.key.endsWith("Basis");
/** Those of one service: only a stay is priced by room, night or person. */
const ownColumns = (service) =>
  OWN.filter((c) => service === "hotel" || !isBasis(c));

/**
 * What the basic import reads as its rupee sale, its agent or its free-text
 * supplier. Here such a heading is read by nobody, and the check asks.
 */
const SWITCHED_OFF = new Set(["vendor", ...Object.values(sp.SERVICES)
  .flatMap((s) => s.fields.filter((f) => ["agent", "salePkr"].includes(f.key)))
  .flatMap((f) => f.aliases)]);
/** What somebody may have meant by a heading that nobody reads. */
const MEANT = Object.entries({
  "Selling rate": ["rate", "price", "amount", "fare", "sale", "saleamount",
    "saleamountpkr", "salepkr", "sellingprice", "sellingamount", "selling",
    "salerate", "saleprice"],
  "Selling total (check)": ["total", "saletotal", "totalsale"],
  "Selling currency": ["currency", "salecurrency"],
  "Selling ROE": ["roe", "exchangerate", "rateofexchange"],
  "Vendor account": ["vendor", "vendorname"],
  "Cost rate": ["cost", "costpkr", "costsar", "costprice", "costamount",
    "vendorcost", "netrate"],
  "Agent account": ["account", "party", "b2bagent", "partyaccount"],
  "Selling basis": ["basis", "ratebasis", "sellingbasis", "costbasis"],
});
const ONLY_STAYS = "Only the Hotel tab is priced by room, night or person.";

/** The hint for the unread heading [h], given the [labels] that are read. */
function hintFor(h, service, labels) {
  const [label] = MEANT.find(([, names]) => names.includes(norm(h))) || [];
  if (label === "Selling basis" && service !== "hotel") return ONLY_STAYS;
  return label && !labels.includes(label) ? `Did you mean "${label}"?` : "";
}

const isBlank = (v) => NOTHING.test(clip(v, 200));

/**
 * Reads one tab for [service]: its rows, each { line, cells, fields, own }
 * (`cells` as they stand, `fields` as the basic import cleans them, `own` the
 * columns above), or { why } it has none to read, or { error } in words.
 */
function readTab(service, table) {
  const t = (Array.isArray(table) ? table : [])
    .map((line) => (Array.isArray(line) ? line : []));
  const lines = t.slice(1).filter((line) => line.some((c) => clip(c, 5)));
  if (!lines.length) return { why: "no rows" };
  const heads = t[0].map(norm);
  const mine = Object.fromEntries(ownColumns(service).map(({ key, names }) =>
    [key, names.map((n) => heads.indexOf(n)).find((i) => i >= 0)]));
  const taken = new Set(Object.values(mine).filter((i) => i !== undefined));
  // The basic reader is shown a heading row without them.
  const head = t[0].map((h, i) =>
    (taken.has(i) || SWITCHED_OFF.has(heads[i]) ? "" : h));
  const at = sp.headingsAt(service, head);
  const isExample = (line) => at.name !== undefined &&
    sp.isExampleRow(service, { name: line[at.name] });
  if (lines.every(isExample)) return { why: "example row only" };

  const cells = new Map();
  const read = sp.parseTable(service, [head, ...t.slice(1)], (values, line) => {
    if ("time" in values) values.time = pi.clockTime(values.time);
    cells.set(line, { ...values });
    return [];
  });
  if (!read.ok) return { error: read.error };
  const rows = read.rows.map(({ line, fields }) => ({ line, fields,
    cells: cells.get(t[line - 1]),
    own: Object.fromEntries(OWN.map(({ key }) => [key,
      mine[key] === undefined ? "" : clip(t[line - 1][mine[key]], 500)])) }));
  const labels = ownColumns(service).filter(({ key }) =>
    mine[key] !== undefined).map((c) => c.label);
  return { rows, heads: t[0].map((h) => clip(h, 60)),
    unread: pi.unreadColumns([t[0], ...lines.filter((l) => !isExample(l))],
      new Set([...Object.values(at), ...taken]))
      .map((column) => ({ column, hint: hintFor(column, service, labels) })),
    notes: pi.dayFirst(service, t, at) };
}

/**
 * Reads the workbook the console sent, [tabs] being [{ name, table }]:
 * { tabs, read, skipped, unread, notes } for the file card, or { error } in
 * words when a tab of a service cannot be read at all. A tab whose name is
 * no service is named and left alone.
 */
function readWorkbook(tabs) {
  const given = Array.isArray(tabs) ? tabs : [];
  if (!given.length) return { error: "The file has no tab to read." };
  const out = { tabs: [], read: [], skipped: [], unread: [], notes: [] };
  for (const { name: raw, table } of given.map((t) => t || {})) {
    // To the letter: it is by this name that a tab is asked for and answered.
    const name = typeof raw === "string" ? raw.slice(0, 80) : clip(raw, 80);
    const service = serviceOfTab(name);
    const tab = readTab(service || "visa", table);
    if (tab.why || !service) {
      out.skipped.push({ tab: name, why: tab.why || "its name is no service" });
      continue;
    }
    if (tab.error) return { error: `${name.trim()} tab: ${tab.error}` };
    out.tabs.push({ name, service, ...tab });
    out.read.push({ tab: name, service, rows: tab.rows.length });
    out.unread.push(...tab.unread.map((u) => ({ tab: name, ...u })));
    out.notes.push(...tab.notes.map((text) => ({ tab: name, text })));
  }
  return out.tabs.reduce((n, t) => n + t.rows.length, 0) > sp.MAX_ROWS
    ? { error: `At most ${sp.MAX_ROWS} rows in one file. Split the file.` }
    : out;
}

// ── The template ───────────────────────────────────────────────────────

/** What a tab has beside the basic template: dates after, references late. */
const DATES = { ticket: ["returnDate"] };
const REFERENCES = { visa: ["visaNumber"], ticket: ["flightNumber"] };
/** The example row's selling rate, cost rate and their currency. */
const EXAMPLE_PRICE = { visa: ["45000", "35000", "PKR"],
  ticket: ["145000", "138000", "PKR"], hotel: ["470", "400", "SAR"],
  transport: ["600", "450", "SAR"], umrah: ["285000", "250000", "PKR"],
  tour: ["220000", "190000", "PKR"] };

/** The six tabs of "Full detail template.xlsx", each with an example row. */
function template() {
  return TABS.map(({ name, service }) => {
    const s = sp.serviceOf(service);
    const [heads, examples] = sp.template(service);
    const basic = s.template.map((key, i) => [heads[i], examples[i], key])
      .filter(([, , key]) => key !== "agent");
    const more = (keys, example) => (keys[service] || []).map((key) =>
      [s.fields.find((f) => f.key === key).label, example]);
    const [selling, cost, currency] = EXAMPLE_PRICE[service];
    const stay = service === "hotel";
    const said = Object.fromEntries(basic.map(([, v, key]) => [key, v]));
    const { nights, rooms } = hp.stayOf(said);
    const total = (rate) => String(rate * (stay ? nights * rooms : 1));
    const example = { agent: "AG-0007 or the exact account name",
      sellingRate: selling, sellingCurrency: currency,
      sellingBasis: hp.BASES.perRoomNight, sellingTotal: total(selling),
      vendor: "VN-0003 or the exact account name", costRate: cost,
      costCurrency: currency, costBasis: hp.BASES.perRoomNight,
      costTotal: total(cost), billRef: "B-117",
      description: "Prints on the invoice line" };
    const mine = ownColumns(service).flatMap(({ key, label }) => [
      ...(key === "description" ? more(REFERENCES, "") : []),
      [label, example[key] || ""],
      // Beside the basis; they are only compared with the two dates.
      ...(key === "sellingBasis" ? [["Nights", String(nights)]] : [])]);
    const all = [...basic.map(([h, v]) => [h, v]),
      ...more(DATES, "2027-01-29"), ...mine, ["Note", ""]];
    return { name, service,
      table: [all.map(([h]) => h), all.map(([, v]) => v)] };
  });
}

// ── What a cell says ───────────────────────────────────────────────────

/** The currency a cell says: a code, "" for nothing, null for no currency. */
function currencyOf(raw) {
  const v = clip(raw, 40);
  if (isBlank(v)) return "";
  const code = sp.currencyIn(v) || v.toUpperCase();
  return /^[A-Z]{3}$/.test(code) ? code : null;
}

/** The short forms of the four ways to charge a stay. */
const BASIS_WORDS = {
  perRoomNight: ["perroompernight", "perroomnight", "roomnight",
    "roompernight", "perroom"],
  perPerson: ["perpersonpernight", "perpersonnight", "personnight",
    "personpernight", "ppnight", "pppn", "perpaxpernight", "paxnight"],
  perPersonStay: ["perpersonforthestay", "perpersonperstay", "perpersonstay",
    "personstay", "ppstay", "perpaxforthestay", "paxstay"],
  total: ["total", "totalforthestay", "lumpsum"],
};
/** Read as per night by some and as per stay by others, so by nobody here. */
const PER_PERSON = ["perperson", "person", "pp", "perpax", "pax"];

/**
 * How a stay is charged: { basis } and a `note` when it was written another
 * way, {} when nothing is written, or { error }. [what] is "Selling basis".
 */
function basisOf(raw, what) {
  if (isBlank(raw)) return {};
  const n = norm(raw);
  const said = `${what} "${clip(raw, 40)}"`;
  if (PER_PERSON.includes(n)) {
    return { error: `${said} can mean two things. Write Per person per ` +
      "night, or Per person for the stay." };
  }
  const [basis] = Object.entries(BASIS_WORDS)
    .find(([, words]) => words.includes(n)) || [];
  if (!basis) {
    return { error: `${said} is not known. Write Per room per night, Per ` +
      "person per night, Per person for the stay, or Total." };
  }
  const label = hp.BASES[basis];
  const full = [norm(label), "totalforthestay"].includes(n);
  return { basis, note: full ? "" : `${said.replace(/^Selling b/, "B")} ` +
    `read as ${label}.` };
}

/**
 * The total a "(check)" cell says, in the row's [currency] or in rupees
 * ("PKR 290,000"): { amount, currency }, {} for none, or { error }.
 */
function totalOf(raw, currency, what) {
  const v = clip(raw, 40);
  if (isBlank(v)) return {};
  const [, before = "", figure = "", after = ""] =
    /^([^\d]*)([\d.,\s]*\d)([^\d]*)$/.exec(v) || [];
  const word = `${before} ${after}`.trim();
  const amount = figure ? hp.typedAmount(figure) : null;
  const code = isBlank(word) ? currency : sp.currencyIn(word);
  if (amount == null || !code) {
    return { error: `${what} "${v}" is not an amount.` };
  }
  if (code !== currency && code !== BASE) {
    return { error: `${what} "${v}" is in ${code}, and the rate is in ` +
      `${currency}.` };
  }
  return amount > 0 ? { amount, currency: code } : {};
}

/** Excel keeps fifteen digits of a rate that was worked out; we keep six. */
const sixPlaces = (v) => (/^\d+\.\d{7,}$/.test(v)
  ? String(Number(Number(v).toFixed(6))) : v);

// ── One side of a row ──────────────────────────────────────────────────

const money = (currency, amount) => `${currency} ${hp.amountWords(amount)}`;
/** The sum of a price in words; of one that is no stay without a basis. */
const wordsOf = (service, p) => (service === "hotel" ? hp.hotelWorking(p)
  : money(p.currency, p.rate) + (p.currency === BASE ? ""
    : ` at ${hp.roeWords(p.roe)} = ${money(BASE, p.amountPkr)}`));

/** Rates below this look like riyals or dollars, not like rupees. */
const SMALL = 5000;
/** And nothing that is sold here costs less than this. */
const VERY_SMALL = 1000;

/**
 * The selling side or the cost side of a row, worked out from what stands in
 * its columns with the rooms, nights and guests of [fields]:
 *   price    a Pricing, or null when there is none
 *   sum      the sum that was not used, in words: the sheet has another total
 *   errors, notes
 *   waits    why it cannot post yet, though nothing on the sheet is wrong
 *   asks     its currency is not said, and the figure looks like riyals
 *   changed  the rate of exchange was changed, and the row does not say why
 *   unsaid   nor does anybody else
 * [side] is "selling" or "cost"; [basis] what is written for the basis.
 */
function workOut(side, { service, fields, cells, basis, kept }, ctx) {
  const what = side === "cost" ? "Cost" : "Selling";
  const say = side === "cost" ? "cost" : "price";
  const out = { price: null, sum: "", errors: [], notes: [], waits: [],
    asks: false, changed: null, unsaid: false };
  const cell = (k) => cells[`${side}${k}`];
  const stay = service === "hotel";

  const written = cell("Rate");
  const rate = hp.typedAmount(written);
  if (rate == null) {
    out.errors.push(`${what} rate "${clip(written, 40)}" is not an amount.` +
      `${sp.currencyIn(written) ? " Write the figure alone; its currency " +
        "has a column of its own." : ""}`);
  }
  // "45.000" is 45 here, and may have been meant for 45,000.
  const exact = Number(clip(written, 40).replace(/,/g, ""));
  if (rate != null && (Math.abs(exact - rate) > 1e-9 ||
      /\.\d{3}$/.test(clip(written, 40)))) {
    out.notes.push(`${what} rate "${clip(written, 40)}" read as ${rate}.`);
  }
  const said = currencyOf(cell("Currency"));
  if (said === null) {
    out.errors.push(`${what} currency "${clip(cell("Currency"), 40)}" is ` +
      "not a currency. Write its code, like SAR.");
  }
  const currency = said || ctx.currency || BASE;
  if (basis.error) out.errors.push(basis.error);

  // The rate of exchange: what is typed, else the day's.
  const why = clip(cells.roeReason, 300);
  const typed = isBlank(cell("Roe")) ? "" : sixPlaces(clip(cell("Roe"), 40));
  let price = { basis: basis.basis || "total", rate, currency, roe: 1 };
  if (currency !== BASE) {
    const day = ctx.day[currency] || { rate: "" };
    const micro = typed ? fx.rateMicro(typed) : null;
    if (day.error) out.errors.push(day.error);
    else if (typed && micro == null) {
      out.errors.push(`${what} ROE "${typed}": ${fx.rateProblem(typed)}`);
    } else if (!typed && !day.rate) out.errors.push(ctx.noRate[currency]);
    else {
      price.roe = Number(typed ? fx.rateText(micro) : day.rate);
      const key = roe.reasonKey(currency, price.roe);
      const reason = why || clip(own(ctx.reasons, key), 300);
      // A price that is stored at this rate had its reason then.
      const asked = (withKept) => roe.marksFor({ currency, roe: price.roe,
        reason, kept: withKept ? kept : null },
      { day: ctx.day, today: ctx.today, reasons: {} });
      const marked = asked(reason.length < 3);
      if (marked.needsReason) {
        out.unsaid = true;
        out.waits.push(marked.error);
      }
      if (day.rate && Number(day.rate) !== price.roe && !why && !marked.kept) {
        out.changed = { key, currency, roe: String(price.roe),
          daily: String(Number(day.rate)), reason };
      }
      price = { ...price, ...(marked.marks || {}) };
    }
  }
  const total = totalOf(cell("Total"), currency, `${what} total (check)`);
  if (total.error) out.errors.push(total.error);
  if (out.errors.length) return out;

  const counts = stay ? hp.stayOf(fields) : { rooms: 0, nights: 0, persons: 0 };
  out.price = hp.workOut(price, counts);
  const lacks = hp.lacking(out.price.basis, counts);
  let agreed = !total.amount;
  if (total.amount) {
    // Rupees beside a price in riyals may differ by the paisas of each night.
    const rupees = total.currency !== currency;
    const gives = rupees ? out.price.amountPkr : out.price.amountFx;
    const off = Math.abs(total.amount - gives);
    agreed = !lacks.length && (rupees ? off <= 1 : off < 0.005);
    const its = money(total.currency, total.amount);
    const ours = money(total.currency, gives);
    if (!agreed && ctx.strictTotals) {
      out.errors.push(`${what} total on the sheet is ${its}, and ` +
        (lacks.length ? `it cannot be checked: ${lacks[0]}.`
          : `the working gives ${ours}.`));
    } else if (!agreed) {
      // The check screen counts the rows that say this, by its first words.
      out.notes.push(`Priced at the sheet's total ${side === "cost"
        ? "cost " : ""}${its} (${lacks.length
        ? `${lacks[0].split(" — ")[0].toLowerCase()}, so there is no working`
        : `the working gives ${ours}`})`);
      out.sum = lacks.length ? "" : wordsOf(service, out.price);
      out.price = hp.workOut({ ...price, basis: "total", rate: total.amount,
        ...(rupees ? { currency: BASE, roe: 1, ...roe.marksOf(null) } : {}) },
      counts);
      // Rupees need no rate of exchange, and so no reason for it.
      if (rupees) {
        Object.assign(out, { waits: [], changed: null, unsaid: false });
      }
    }
  }
  const { price: p } = out;
  if (stay && !basis.basis && !out.sum && !(total.amount && agreed)) {
    out.notes.push(`No basis written: ${money(p.currency, p.rate)} is read ` +
      `as the ${say} of the whole stay.`);
  }
  if (p.amountPkr > 0 && p.amountPkr < VERY_SMALL) {
    out.notes.push(Object.values(ctx.day).some((d) => d.rate &&
      Number(d.rate) === rate)
      ? `${what} rate ${rate} is the rate of exchange. Is it really the ${say}?`
      : `${money(BASE, p.amountPkr)} is a very small ${say}. Is it right?`);
  }
  if (currency === BASE && (said || ctx.currency) && rate < SMALL && typed &&
      Number(typed) !== 1) {
    out.notes.push(`${what} ROE ${typed} is not used, because the ${say} is ` +
      "in PKR. Is PKR right?");
  }
  out.waits.unshift(...hp.waitingFor(p, fields));
  const wrong = hp.sumProblem(p);
  if (wrong) out.errors.push(wrong);
  // Without a word about the currency it would be rupees.
  out.asks = !said && !ctx.currency &&
    (rate < SMALL || ctx.foreign || (!!typed && Number(typed) !== 1));
  return out;
}

// ── Which row it is ────────────────────────────────────────────────────

const posted = (row) => !!(row && row.posting && row.posting.invoice);
const isDay = (v) => /^\d{4}-\d\d-\d\d$/.test(v);
const squash = (v) => flat(v).replace(/[^\p{L}\p{N}]+/gu, "");
/** A time of day as minutes, however it is typed: 14:30, 14.30, 2:30 pm. */
function minutes(v) {
  const m = /^(\d{1,2})(?:[:.]?(\d{2}))?(?::\d{2})?\s*([ap])?\.?m?\.?$/i
    .exec(String(v).trim());
  if (!m || (m[2] === undefined && !m[3]) || +m[1] > 23 ||
      +m[2] > 59) return "";
  const hour = m[3] ? (+m[1] % 12) + (/p/i.test(m[3]) ? 12 : 0) : +m[1];
  return `${hour * 60 + (+m[2] || 0)}`;
}
/** One fact of a booking as two rows are compared by it. */
const factOf = (fields, key) => {
  const v = clip(fields[key], 200);
  if (key === "time") return minutes(v) || squash(v);
  return squash(key === "visaType" ? sp.visaKind(v) : v);
};

/**
 * What makes two rows one booking although one of them says more, or says it
 * with other commas: the first facts must be the same, and the others must
 * not contradict each other. The team's row has no confirmation number yet
 * and the CEO's has: raised twice, the agent would be charged twice.
 */
const SAME = {
  // The same passport on another day is a second visa.
  visa: [[["passportNumber", "visaType"], ["travelDate"]]],
  ticket: [[["ticketNumber"], []],
    [["name", "pnr"], ["ticketNumber", "travelDate"]]],
  // Ten guests of a group have one confirmation number.
  hotel: [[["confirmationNumber", "name"], ["checkIn"]],
    [["name", "hotel"], ["checkIn", "confirmationNumber"]]],
  transport: [[["name", "pickup", "dropoff"], ["date", "time"]]],
  umrah: [[["passportNumber", "package"], ["travelDate"]]],
  tour: [[["name", "destination"], ["travelDate", "passportNumber"]]],
};
/** One person on one day: the same on another row is worth a question. */
const ASKED = { ticket: ["name", "travelDate"], hotel: ["name", "checkIn"],
  transport: ["name", "date", "time"],
  umrah: ["passportNumber"], tour: ["name", "travelDate"] };

/** All fields of [service], the missing ones empty, a time as a time. */
function whole(service, fields) {
  const f = Object.fromEntries(sp.serviceOf(service).fields.map(({ key }) =>
    [key, String((fields || {})[key] == null ? "" : fields[key])]));
  return "time" in f ? { ...f, time: pi.clockTime(f.time) } : f;
}

/** The key of a row, from its facts alone. */
const keyOf = (service, fields) =>
  sp.serviceOf(service).key(whole(service, fields));

/**
 * Who the stored [row] is beside a row of the sheet with the fields [f]. The
 * day of a visa is the one tracking has or, when the sheet still says one it
 * had before, that one: it is the same visa.
 */
function whoIs(service, row, f = {}) {
  const theirs = whole(service, row.fields);
  if (service !== "visa") return theirs;
  const days = sp.travelDates(row);
  return { ...theirs, travelDate: days.includes(f.travelDate) ? f.travelDate
    : days[0] || "" };
}

/**
 * Rows of one service by who they are now, whatever they were stored under:
 * `exact` finds the one that is a row [f] of the sheet by its key, `alike`
 * those that are the same booking by [SAME], and `asked` those of the same
 * person on the same day. `came` is the one that said the same when it came
 * in, and was corrected since.
 */
function directory(service) {
  const byId = new Map();
  const by = new Map();
  const file = (key, doc) => by.set(key, [...(by.get(key) || []), doc]);
  const facts = (f, keys) => {
    const list = keys.map((k) => factOf(f, k));
    return list.every(Boolean) ? list.join("|") : "";
  };
  const under = (kind, f, keys) => {
    const said = facts(f, keys);
    return said && `${kind}|${said}`;
  };
  return {
    has: (id) => byId.has(id),
    add: (doc) => {
      const f = whoIs(service, doc.row);
      byId.set(doc.id, doc);
      file(`key|${keyOf(service, f)}`, doc);
      if (doc.row.came) file(`came|${doc.row.came}`, doc);
      SAME[service].forEach(([must], n) => {
        const key = under(`same${n}`, f, must);
        if (key) file(key, doc);
      });
      const who = under("asked", f, ASKED[service] || []);
      if (who) file(who, doc);
    },
    exact: (f) => {
      const all = (by.get(`key|${keyOf(service, f)}`) || [])
        .filter((d) => !sp.isApart(service, d.row, f));
      return all.find((d) => posted(d.row)) ||
        all.find((d) => d.row.state === "imported") || all[0] || null;
    },
    came: (f) => {
      const [own] = by.get(`came|${sp.cameAs(service, f)}`) || [];
      if (own) return own;
      // Stored before `came` was: it had this key when it came in. Its name
      // has to say so too, or somebody else really holds the number now.
      const key = keyOf(service, f);
      const old = byId.get(sp.rowId(service, key));
      const name = flat(f.name);
      return old && !old.row.came && (flat(old.row.fields.name) === name ||
        flat(key).includes(name)) ? old : null;
    },
    /** Best first; [n] is how many of the other facts both say alike. */
    alike: (f) => {
      const found = new Map();
      SAME[service].forEach(([must, rest], i) => {
        for (const doc of by.get(under(`same${i}`, f, must)) || []) {
          const theirs = whoIs(service, doc.row, f);
          const pairs = rest.map((k) => [factOf(f, k), factOf(theirs, k)]);
          if (pairs.some(([a, b]) => a && b && a !== b)) continue;
          const n = must.length + pairs.filter(([a, b]) => a && a === b).length;
          if (!found.has(doc.id) || found.get(doc.id).n < n) {
            found.set(doc.id, { doc, n });
          }
        }
      });
      return [...found.values()].sort((a, b) => b.n - a.n);
    },
    asked: (f) => by.get(under("asked", f, ASKED[service] || [])) || [],
  };
}

const labelOf = (service, key) => sp.serviceOf(service).fields
  .find((f) => f.key === key).label.toLowerCase();
/** The facts that may tell two rows of [service] apart, one left out. */
const telling = (service, a, b) => [...new Set(SAME[service]
  .flatMap(([, rest]) => rest))].filter((k) => !factOf(a, k) !== !factOf(b, k));
const listed = (list, word) => (list.length < 3 ? list.join(` ${word} `)
  : `${list.slice(0, -1).join(", ")} ${word} ${list[list.length - 1]}`);
const orList = (list) => listed(list, "or");
/** What of a booking says which one it is. */
const identity = (service) => [...new Set(SAME[service]
  .flatMap(([must, rest]) => [...must, ...rest]))];

/** Which of two rows of one booking counts: a posted one, a good one, one
 * that failed, one that was set aside. */
const rankOf = ({ row }) => (posted(row) ? 0 : row.state === "imported" ? 1
  : row.state === "rejected" ? 3 : 2);

/** Why a posted row holds one of the sheet back when only one of the two says
 * the facts [lacks]: they may be one booking, or two. */
function onlyOneSays(service, { row }, lacks) {
  const [must] = SAME[service][SAME[service].length - 1];
  const same = must.map((k) => labelOf(service, k)).join(" and ");
  return !lacks.length ? "" : `${row.posting.invoice} has a row with this ` +
    `${same} already, and only one of the two says its ${orList(lacks
      .map((k) => labelOf(service, k)))}. If this is another booking, write ` +
    "that on both.";
}

/**
 * Finds the stored row that the row [f] of the sheet is: { doc }, or { stop }
 * in words when only a person can say, or {} for a new one. With a posted
 * `doc` may come `why`, more than that it is posted. A stored row that waits is
 * taken once ([taken]); a posted one answers for everybody who may be it, for
 * which of two they are is not known here.
 */
function findStored(service, f, stored, taken) {
  const lacks = (doc) => telling(service, f, whoIs(service, doc.row, f));
  const exact = stored.exact(f);
  if (exact && rankOf(exact) < 2) {
    // Where the day tells two bookings of one key apart, it has to be there.
    const day = posted(exact.row) && sp.serviceOf(service).apart
      ? lacks(exact).filter((k) => k === sp.DAY[service]) : [];
    return { doc: exact, why: onlyOneSays(service, exact, day) };
  }
  const all = stored.alike(f);
  const on = all.find(({ doc }) => posted(doc.row));
  if (on) {
    return { doc: on.doc, why: onlyOneSays(service, on.doc, lacks(on.doc)) };
  }
  const free = all.filter(({ doc }) => !taken.has(doc.id));
  const best = Math.min(...free.map(({ doc }) => rankOf(doc)));
  if (exact && !taken.has(exact.id) && rankOf(exact) <= best) {
    return { doc: exact };
  }
  const may = free.filter(({ doc }) => rankOf(doc) === best);
  if (may.length > 1 && may[0].n === may[1].n && best < 3) {
    const apart = lacks(may[0].doc);
    return { stop: `${may.length} rows imported earlier may be this one. ` +
      (apart.length ? `Write its ${orList(apart.map((k) =>
        labelOf(service, k)))}.` : "Set aside the ones that are not needed.") };
  }
  if (may.length) return { doc: may[0].doc };
  // It came in as this one, and somebody has corrected it since: it would be
  // charged twice, or the correction be written over.
  const was = stored.came(f);
  if (!was) return {};
  const theirs = whoIs(service, was.row);
  const now = listed(identity(service).filter((k) => theirs[k] &&
    factOf(f, k) !== factOf(theirs, k)).map((k) => `${labelOf(service, k)} ` +
    `${isDay(theirs[k]) ? pi.dayWords(theirs[k]) : theirs[k]}`), "and");
  return posted(was.row) ? { doc: was, why: "Already imported, corrected " +
    `since${now && ` (${now})`} and posted (${was.row.posting.invoice}).` }
    : { stop: `Imported earlier and corrected since${now && `: ${now}`}. ` +
      "Write the same here, or delete that row if it is another booking." };
}

/**
 * What the stored [row] says of the days and the counts, where the [fields] of
 * the sheet say otherwise: "travel date 12 Jan 2027 and rooms 2", or "".
 */
function otherwise(service, given, row) {
  const was = sp.counted(service, row.fields);
  const fields = sp.counted(service, given);
  if (service === "visa") {
    const { departure, return: back } = vt.datesOf(row);
    Object.assign(was, { travelDate: departure, returnDate: back });
  }
  return listed(sp.serviceOf(service).fields.filter(({ key, type }) =>
    ["date", "int"].includes(type) && fields[key] && was[key] &&
    String(fields[key]) !== String(was[key])).map(({ key, label }) =>
    `${label.toLowerCase()} ${isDay(was[key]) ? pi.dayWords(was[key])
      : was[key]}`), "and");
}

/** The question about another row of the same person on the same day. A second
 * visa is none: it comes in, and [pi.samePassport] says which the first is. */
function questionFor(service, f, others) {
  const other = others.find(({ row }) => row.state !== "rejected" &&
    (service !== "umrah" || !f.travelDate || !row.fields.travelDate));
  if (!other) return "";
  const { fields = {}, posting } = other.row;
  const what = { ticket: "sector", hotel: "hotel",
    transport: "pickup", umrah: "package", tour: "destination" }[service];
  const day = fields[service === "hotel" ? "checkIn"
    : service === "transport" ? "date" : "travelDate"];
  const said = [clip(fields[what], 60),
    isDay(day) ? pi.dayWords(day) : service === "umrah" ? "no travel date" : "",
    posted(other.row) ? `posted on ${posting.invoice}` : ""].filter(Boolean);
  return `This ${labelOf(service, ASKED[service][0])} is on another row ` +
    `already${said.length ? ` (${said.join(", ")})` : ""}. Is this a second ` +
    `${service === "umrah" ? "trip" : "booking"}?`;
}

// ── The plan ───────────────────────────────────────────────────────────

/** "22 Dec", with the year when it is another one. */
const dayOf = (at, today) => {
  const t = Date.parse(at);
  if (Number.isNaN(t)) return "";
  const d = vt.companyToday(t);
  const words = pi.dayWords(d);
  return d.slice(0, 4) === today.slice(0, 4) ? words.slice(0, -5) : words;
};

/** "Completes a row imported on 22 Dec by Hotel Desk; allocated there to …" */
function completesWords(row, agent, { today, nameOf }) {
  const day = dayOf(row.importedAt, today);
  const by = nameOf(row.importedBy);
  const theirs = row.agentId && row.agentId !== (agent || {}).id
    ? row.agentName : "";
  return `Completes a row imported${day ? ` on ${day}` : ""}` +
    `${by ? ` by ${by}` : ""}${row.state === "rejected"
      ? "; it was set aside there" : ""}${theirs
      ? `; allocated there to ${theirs}` : ""}.`;
}

/**
 * The fields of a row: what the sheet says over what is stored, and a blank
 * cell never empties a stored value, nor does a count that cannot be read.
 * With them the tracking record of a visa whose dates changed (`travel`).
 */
function fieldsOf(service, { cells, fields, own: mine }, old, ctx) {
  const kept = old ? old.row.fields || {} : {};
  const values = {};
  const stays = [];
  const [said, had] = [fields, kept].map((f) => sp.counted(service, f));
  for (const { key, type, label } of sp.serviceOf(service).fields) {
    const blank = isBlank(cells[key]);
    const unread = !blank && type === "int" && !said[key] && had[key] > 0;
    values[key] = blank || unread ? kept[key] : cells[key];
    if (unread) {
      stays.push(`${label} "${clip(cells[key], 40)}" not read; the row keeps ` +
        `${kept[key]}.`);
    }
  }
  if ("time" in values) values.time = pi.clockTime(values.time);
  if (!isBlank(mine.agent)) values.agent = mine.agent;
  let travel = null;
  let undated = "";
  if (service === "visa" && old) {
    // Typed in tracking since, a date there would hide the sheet's.
    const said = (k) => (isBlank(cells[k]) ? undefined : fields[k]);
    const dates = vt.saveDates(old.row, { departure: said("travelDate"),
      return: said("returnDate") }, vt.datesOf(old.row), ctx.who,
    { at: ctx.at, today: ctx.today });
    if (dates.changed.length) {
      Object.assign(values, dates.fields);
      travel = dates.travel;
    }
    undated = dates.error;
  }
  // The price has a column of its own; the nights are only compared.
  const cleaned = sp.cleanRow(service, { ...values, salePkr: "",
    ...(service === "hotel" ? { nights: cells.nights } : {}) });
  const { errors } = cleaned;
  return { ...cleaned, travel, notes: [...cleaned.notes, ...stays],
    errors: errors.length || !undated ? errors : [undated] };
}

/**
 * The vendor cost a stored row keeps when the sheet says none, `shown` as a
 * price: at its own rupees, which a price in riyals beside them may miss by
 * a paisa. Its bill is for those rupees.
 */
function keptCost(service, old, fields) {
  const { cost } = old ? old.row : {};
  if (!cost || !(cost.vendorId || Number(cost.costPkr) > 0)) return null;
  const now = savedCost(old.row, fields) || cost;
  const pkr = Number(now.costPkr) || 0;
  const note = sp.cleanFx(now.fx) || { currency: BASE, amount: pkr, rate: 1 };
  return { ...now, bill: "", shown: sp.costPricing({ service, fields,
    cost: now }) || { ...hp.workOut({ basis: "total", rate: note.amount,
    currency: note.currency, roe: note.rate, ...roe.marksOf(now.fx) },
  { rooms: 0, nights: 0, persons: 0 }), amountPkr: pkr } };
}

/**
 * Works out every row of [book] ([readWorkbook]). Answers { rows, agents,
 * vendors, reasons, groups, … } for [answerOf] and [toStore], or { error }
 * when an account that was chosen is not on the list any more.
 *
 * [ctx] is everything it needs to know:
 *   settings   by tab: { currency, strictTotals, includeSetAside }
 *   agents, vendors   { list, others, remembered, choices, tabs }: the
 *              accounts, the direct customers beside them, what was chosen
 *              before, what is chosen now by name, and for a whole tab
 *   reasons    why a rate of exchange was changed, by "SAR|78"
 *   stored     Map of service to [{ id, row }]: every stored row of it
 *   invoices   Map of number to the invoice a stored row is marked with
 *   day, noRate   the rates of the day by currency (`ratesOn`), and the
 *              server's words where there is none
 *   today, at, who, nameOf, source
 */
function plan(book, ctx) {
  const rows = [];
  const stored = new Map();
  const inFile = new Map();
  const taken = new Set();
  for (const tab of book.tabs) {
    const { service, name } = tab;
    if (!stored.has(service)) {
      const known = directory(service);
      for (const d of ctx.stored.get(service) || []) known.add(d);
      stored.set(service, known);
      inFile.set(service, directory(service));
    }
    const how = own(ctx.settings, name) || {};
    const code = fx.code(how.currency);
    const currency = /^[A-Z]{3}$/.test(code) ? code : "";
    const named = tab.rows.flatMap((r) => [r.own.sellingCurrency,
      r.own.costCurrency]).map(currencyOf);
    const side = { ...ctx, currency, strictTotals: how.strictTotals === true,
      foreign: named.some((c) => c && c !== BASE) };
    for (const r of tab.rows) {
      // `facts`: the notes that stay with the row, for whoever looks at it.
      const row = { tab: name, service, line: r.line, own: r.own, notes: [],
        facts: [], status: "", why: [], waits: [], errors: [], selling: null,
        cost: null, sums: {}, changed: [], unsaid: false, asks: false,
        completes: "", invoice: "", old: null };
      rows.push(row);
      const f = whole(service, r.fields);
      const found = findStored(service, f, stored.get(service), taken);
      const { doc } = found;
      const there = doc ? otherwise(service, r.fields, doc.row) : "";
      if (doc && posted(doc.row)) {
        const { invoice } = doc.row.posting;
        Object.assign(row, { id: doc.id, status: "posted", fields: r.fields,
          invoice, old: doc, why: [found.why || "Already imported and posted " +
            `(${invoice})${there && `, there with ${there}`}.`] });
        taken.add(doc.id);
        continue;
      }
      if (doc && doc.row.state === "rejected" && how.includeSetAside !== true) {
        const day = dayOf(doc.row.rejectedAt, ctx.today);
        const by = ctx.nameOf(doc.row.rejectedBy);
        Object.assign(row, { id: doc.id, status: "setAside", old: doc,
          fields: r.fields, why: [`Set aside${day ? ` on ${day}`
            : " earlier"}${by ? ` by ${by}` : ""}.`] });
        continue;
      }
      row.old = doc || null;

      const read = fieldsOf(service, r, row.old, ctx);
      const { fields } = read;
      const was = (row.old || {}).row || {};
      Object.assign(row, { fields, travel: read.travel, facts: read.notes,
        description: isBlank(r.own.description) ? was.description || ""
          : r.own.description });
      row.notes.push(...read.notes, ...(there ? ["The row that is there says " +
        `${there}; what the sheet says is taken.`] : []));
      // A row that says enough to be known is held against the rows of this
      // file first: the second of two is the second, whatever its price.
      const mine = inFile.get(service);
      const now = whole(service, fields);
      row.key = read.errors.length ? "" : keyOf(service, fields);
      const again = row.key && mine.exact(now);
      const [like] = row.key && !again ? mine.alike(now) : [];
      if (again || like) {
        const apart = like ? telling(service, now,
          whole(service, like.doc.row.fields)) : [];
        Object.assign(row, { status: "twice", id: (again || like.doc).id, why: [
          apart.length
            ? "Another row of this file may be the same booking. Write the " +
              `${orList(apart.map((k) => labelOf(service, k)))} on both.`
            : "This row is in the file twice."] });
        continue;
      }
      const errors = [...(found.stop ? [found.stop] : []), ...read.errors];

      const basis = service === "hotel"
        ? basisOf(r.own.sellingBasis, "Selling basis") : {};
      // Left blank it is the selling side's, and that was said there.
      const costBasis = service === "hotel" && !isBlank(r.own.costBasis)
        ? basisOf(r.own.costBasis, "Cost basis") : { ...basis, note: "" };
      const given = (k) => !isBlank(r.own[k]) &&
        hp.typedAmount(r.own[k]) !== 0;
      const work = (which, b) => {
        const kept = !row.old ? null : which === "cost"
          ? costRate(row.old.row) : sellingRate(row.old.row);
        const done = workOut(which, { service, fields, cells: r.own, basis: b,
          kept }, side);
        errors.push(...done.errors);
        row.notes.push(...[b.note, ...done.notes].filter(Boolean));
        row.waits.push(...done.waits);
        if (done.changed) row.changed.push(done.changed);
        if (done.sum) row.sums[which] = done.sum;
        row.unsaid = row.unsaid || done.unsaid;
        row.asks = row.asks || done.asks;
        return done.price;
      };
      if (given("sellingRate")) row.selling = work("selling", basis);
      else errors.push("Selling rate is missing.");
      if (given("costRate")) {
        const pricing = work("cost", costBasis);
        row.cost = pricing && { shown: pricing };
      } else if ([r.own.vendor, r.own.billRef].some((v) => !isBlank(v)) ||
          given("costTotal")) {
        errors.push("Write the vendor cost, or take the vendor off.");
      } else {
        const kept = keptCost(service, row.old, fields);
        row.cost = kept && { kept, shown: kept.shown };
      }
      if (row.selling) fields.salePkr = row.selling.amountPkr;
      row.errors = [...new Set(errors)];
      row.id = row.old ? row.old.id : row.key &&
        sp.freeId(service, now, (id) => stored.get(service).has(id) ||
          mine.has(id));
      if (row.errors.length) {
        Object.assign(row, { status: "error", why: row.errors });
        continue;
      }
      mine.add({ id: row.id, row: { fields, state: "imported" } });
      if (row.old) taken.add(row.old.id);
      if (row.asks) {
        row.waits.unshift("Say which currency the rates of this tab are in.");
      }
      // Somebody of this name is on an invoice; only a person can say.
      const marked = row.old && sp.linkWords(row.old.row,
        ctx.invoices.get((row.old.row.linkCheck || {}).invoice));
      if (marked) row.waits.push(marked);
    }
  }
  const others = new Map([...stored.keys()].map((service) => {
    const docs = ctx.stored.get(service) || [];
    return [service, { group: pi.groupGuests(service, docs),
      visas: pi.samePassport(service, docs) }];
  }));
  for (const row of rows) {
    if (row.status) continue;
    const f = whole(row.service, row.fields);
    const question = questionFor(row.service, f, stored.get(row.service)
      .asked(f).filter((d) => !taken.has(d.id)));
    const { group, visas } = others.get(row.service);
    for (const n of [...(question ? [question] : []),
      ...(row.old ? [] : group.note(row)), ...visas.note(row, row.id)]) {
      row.notes.push(n);
      row.facts.push(n);
    }
    visas.add(row.id, { fields: row.fields, state: "imported", line: row.line,
      source: ctx.source, fullImport: { tab: row.tab } });
  }
  return withAccounts(rows, ctx);
}

/**
 * Whose the [rows] are, and which vendor each cost is for: by the name on the
 * sheet, else the account chosen for the whole tab, else the one the team
 * allocated the row to. A name that means nobody holds its rows back; a name
 * on rows nothing is done with is not asked about.
 */
function withAccounts(rows, ctx) {
  const open = (r) => !["posted", "twice", "setAside"].includes(r.status);
  const settle = (key, { list, others = [], remembered, choices, tabs }) => {
    const parties = [...list, ...others];
    const byId = new Map(parties.map((p) => [p.id, p]));
    const names = rows.map((r) => (open(r) ? r.own[key] : ""))
      .map((n) => (isBlank(n) ? "" : n));
    const accounts = pi.accountsNamed(names, { choices, parties,
      find: pi.accountFinder(list, remembered, others) });
    const gone = [...accounts.values()].find((a) =>
      a.how === "chosen" && !a.party);
    if (gone) return { error: gone.sheet };
    for (const a of accounts.values()) a.tabs = [];
    rows.forEach((r, i) => {
      const { tabs: on = [] } = accounts.get(pi.keyOf(names[i])) || {};
      if (!on.includes(r.tab)) on.push(r.tab);
    });
    const forTab = new Map();
    for (const tab of new Set(rows.map((r) => r.tab))) {
      const id = clip(own(tabs, tab), 80);
      if (id && !byId.has(id)) {
        return { error: `the ${tab.trim()} tab`, tab: true };
      }
      if (id) forTab.set(tab, byId.get(id));
    }
    return { accounts, of: (r, theirs, stays) => (isBlank(r.own[key])
      ? (stays && byId.get(theirs)) || forTab.get(r.tab) ||
        byId.get(theirs) || null
      : (accounts.get(pi.keyOf(r.own[key])) || {}).party || null) };
  };
  const agents = settle("agent", ctx.agents);
  const vendors = settle("vendor", ctx.vendors);
  for (const { error, tab } of [agents, vendors]) {
    if (error) {
      return { error: `The account chosen for ${tab ? error : `"${error}"`} ` +
        "is not on the list any more. Choose it again." };
    }
  }
  const agencies = pi.agencyNames(ctx.agents.list, agents.accounts,
    ctx.agents.remembered);
  const missing = (r, key, what) => (isBlank(r.own[key])
    ? `No ${what} account is named on the row or chosen for the tab.`
    : `No ${what} account is chosen for "${r.own[key]}".`);
  for (const r of rows) {
    const theirs = (r.old || {}).row || {};
    r.agent = agents.of(r, theirs.agentId);
    // The vendor of a cost the team entered stays with that cost.
    r.vendor = vendors.of(r, (theirs.cost || {}).vendorId,
      !!(r.cost && r.cost.kept));
    if (r.status === "error" || !open(r)) continue;
    if (agencies.has(flat(r.fields.name))) {
      const [{ label }] = sp.serviceOf(r.service).fields;
      const asks = `${label} is an agent's name. Is this the traveller?`;
      for (const list of [r.notes, r.facts]) list.push(asks);
    }
    if (r.old) r.completes = completesWords(theirs, r.agent, ctx);
    const lost = [...(r.agent ? [] : [missing(r, "agent", "agent")]),
      ...(r.cost && !r.vendor ? [missing(r, "vendor", "vendor")] : [])];
    r.why = [...lost, ...new Set(r.waits)];
    r.status = lost.length ? "noAccount" : r.waits.length ? "held" : "ready";
    // The gate every posting goes through has the last word: a row that is
    // called ready posts.
    const kept = () => toStore(r, { who: ctx.who, at: ctx.at, batch: "",
      source: "" }).data;
    const stops = r.status !== "ready" ? []
      : sp.postReasons({ ...theirs, ...kept() });
    if (stops.length) Object.assign(r, { status: "held", why: stops });
  }

  const reasons = new Map();
  for (const r of rows) {
    if (!["ready", "held", "noAccount"].includes(r.status)) continue;
    for (const c of new Map(r.changed.map((x) => [x.key, x])).values()) {
      const one = reasons.get(c.key) || { ...c, rows: 0 };
      one.rows++;
      reasons.set(c.key, one);
    }
  }
  return { rows, agents: agents.accounts, vendors: vendors.accounts,
    reasons: [...reasons.values()], groups: groupsOf(rows) };
}

/** The invoices the ready rows go on: one for each service and account, and
 * another for every 200 rows more. */
function groupsOf(rows) {
  const by = new Map();
  for (const r of rows) {
    if (r.status !== "ready") continue;
    const key = `${r.service}|${r.agent.id}`;
    by.set(key, [...(by.get(key) || []), r]);
  }
  return [...by.values()].flatMap((list) => Array.from(
    { length: Math.ceil(list.length / sp.MAX_POST) }, (_, n) => ({
      service: list[0].service, account: list[0].agent,
      rows: list.slice(n * sp.MAX_POST, (n + 1) * sp.MAX_POST) })));
}

/** The currencies whose rate of the day the [book] needs, and riyals: a rate
 * of exchange typed as a price is told by it. */
const currenciesIn = (book, settings) => ["SAR", ...book.tabs.flatMap((t) =>
  [(own(settings, t.name) || {}).currency, ...t.rows.flatMap((r) =>
    [currencyOf(r.own.sellingCurrency), currencyOf(r.own.costCurrency)])])]
  .filter((c) => /^[A-Z]{3}$/.test(c || ""));

// ── What is said of it ─────────────────────────────────────────────────

const round = hp.round2;
const costPkr = (r) => (r.cost ? r.cost.shown.amountPkr : 0);

/** What would be posted, in one word: the rows, their accounts, prices,
 * rates of exchange and facts. Not the order they come in. */
function digestOf({ rows }) {
  const price = (p) => (p ? [p.basis, p.rate, p.currency, p.roe, p.amountPkr]
    : null);
  return sha(rows.filter((r) => r.status === "ready").map((r) => stable([
    r.service, r.id, r.agent.id, price(r.selling), r.cost && r.vendor.id,
    price((r.cost || {}).shown), r.fields, r.description, r.own.billRef]))
    .sort().join("\n"));
}

/** Sums of [prices] by other currency and rate: { currency, amount, roe }. */
function foreign(prices) {
  const by = new Map();
  for (const p of prices) {
    if (!p || p.currency === BASE) continue;
    const key = roe.reasonKey(p.currency, p.roe);
    const one = by.get(key) || { currency: p.currency, amount: 0, roe: p.roe };
    one.amount = round(one.amount + p.amountFx);
    by.set(key, one);
  }
  return [...by.values()];
}

/** The totals of the rows that will post, and how many are left out. */
function totalsOf({ rows, groups }) {
  const ready = rows.filter((r) => r.status === "ready");
  const sums = (list) => ({ rows: list.length,
    bills: list.filter((r) => r.cost).length,
    sellingPkr: round(list.reduce((n, r) => n + r.selling.amountPkr, 0)),
    costPkr: round(list.reduce((n, r) => n + costPkr(r), 0)) });
  const by = (keyOf) => [...ready.reduce((m, r) => {
    const key = keyOf(r);
    return key ? m.set(key, [...(m.get(key) || []), r]) : m;
  }, new Map())];
  const count = (status) => rows.filter((r) => r.status === status).length;
  return { ...sums(ready), invoices: groups.length,
    services: by((r) => r.service).map(([service, list]) => ({ service,
      label: sp.serviceOf(service).label, ...sums(list),
      sellingFx: foreign(list.map((r) => r.selling)),
      costFx: foreign(list.map((r) => (r.cost || {}).shown)) })),
    agents: by((r) => r.agent.id).map(([id, list]) => ({ id,
      name: list[0].agent.name, ...sums(list),
      invoices: groups.filter((g) => g.account.id === id).length })),
    vendors: by((r) => r.cost && r.vendor.id).map(([id, list]) => ({ id,
      name: list[0].vendor.name, rows: list.length, bills: list.length,
      costPkr: sums(list).costPkr,
      costFx: foreign(list.map((r) => r.cost.shown)) })),
    left: { rows: rows.length - ready.length, error: count("error"),
      held: count("held"), noAccount: count("noAccount"),
      setAside: count("setAside"), posted: count("posted"),
      twice: count("twice") } };
}

/** One side of a row as the check screen is told of it. */
function shownPrice(service, p) {
  if (!p) return null;
  const words = wordsOf(service, p);
  if (service === "hotel") return { ...p, words };
  const { currency, rate, roe: at, roeSource, roeDate, roeReason, amountFx,
    amountPkr } = p;
  return { currency, rate, roe: at, roeSource, roeDate, roeReason, amountFx,
    amountPkr, words };
}

/** What the list of a tab shows of a row: whose, what, when, how much. */
function columnsOf(service) {
  const { table, line } = sp.columnsOf(service);
  return [...table, ...line.filter((c) => !table.some((t) => t.key === c.key))];
}

/** The answer of a check: [book] and its [planned] rows. */
function answerOf(book, planned, { source, size, settings }) {
  const names = (accounts) => [...accounts.values()].map((a) => ({
    sheet: a.sheet, key: a.key, tabs: a.tabs, rows: a.rows,
    id: a.party ? a.party.id : "", name: a.party ? a.party.name : "",
    code: a.party ? a.party.code || "" : "", how: a.how, by: a.by, at: a.at }));
  const { rows, groups } = planned;
  const notes = [...book.notes];
  const once = new Set();
  for (const r of rows) {
    for (const text of r.notes.filter((n) => /asis ".*" read as /.test(n))) {
      if (once.has(`${r.tab}|${text}`)) continue;
      once.add(`${r.tab}|${text}`);
      notes.push({ tab: r.tab, text });
    }
  }
  for (const text of [...pi.severalNotes(planned.agents),
    ...pi.severalNotes(planned.vendors)]) notes.push({ tab: "", text });
  for (const g of groups) {
    const all = groups.filter((x) => x.service === g.service &&
      x.account.id === g.account.id);
    if (all.length > 1 && all[0] === g) {
      notes.push({ tab: "", text: `${g.account.name} gets ${all.length} ` +
        `invoices for ${sp.serviceOf(g.service).label}: one invoice holds at ` +
        `most ${sp.MAX_POST} rows, and there are ` +
        `${all.reduce((n, x) => n + x.rows.length, 0)}.` });
    }
  }
  return { ok: true, mode: "check", digest: digestOf(planned),
    file: { source, size, read: book.read, skipped: book.skipped,
      unread: book.unread, notes },
    agents: names(planned.agents), vendors: names(planned.vendors),
    reasons: planned.reasons, totals: totalsOf(planned),
    tabs: book.tabs.map(({ name, service }) => {
      const mine = rows.filter((r) => r.tab === name);
      const chosen = fx.code((own(settings, name) || {}).currency).slice(0, 3);
      const used = [...new Set(mine.flatMap((r) => [r.selling,
        (r.cost || {}).shown]).filter(Boolean).map((p) => p.currency))];
      const currencyAsk = mine.some((r) => r.asks && !r.errors.length);
      return { tab: name, service, currencyAsk,
        currency: chosen || (!currencyAsk && used.length === 1 ? used[0] : ""),
        columns: columnsOf(service), rows: mine.map(shownRow) };
    }) };
}

/** A row of the sheet as the check screen lists it. */
function shownRow(r) {
  const done = ["posted", "setAside", "twice"].includes(r.status);
  // Nothing is done with those: nothing is said of their prices.
  const cost = done || !r.cost ? null : shownPrice(r.service, r.cost.shown);
  return { line: r.line, id: r.id || "", status: r.status, why: r.why,
    notes: done ? [] : r.notes,
    fields: Object.fromEntries(Object.entries(r.fields).filter(([, v]) =>
      v !== "" && v !== 0)),
    agentSheet: isBlank(r.own.agent) ? "" : r.own.agent,
    agentId: r.agent ? r.agent.id : "", agentName: r.agent ? r.agent.name : "",
    vendorSheet: isBlank(r.own.vendor) ? "" : r.own.vendor,
    vendorId: r.vendor && cost ? r.vendor.id : "",
    vendorName: r.vendor && cost ? r.vendor.name : "",
    selling: done ? null : shownPrice(r.service, r.selling), cost,
    completes: r.completes, invoice: r.invoice };
}

// ── What is kept ───────────────────────────────────────────────────────

/** True for a row "Import only" may keep: everything about it is known but
 * its account, a count, or whether somebody is billed already. */
const storable = (r) => ["ready", "held", "noAccount"].includes(r.status) &&
  !r.asks && !r.unsaid;

/**
 * A row as it is kept: { id, old, data }. For a new one `data` is the whole
 * row, as the basic import writes it and with its prices; for one that
 * completes a row of the team ([old]) only what changes.
 */
function toStore(r, { who, at, batch, source }) {
  const { old, agent, vendor, service } = r;
  const stay = service === "hotel";
  const was = old ? old.row : {};
  let cost;
  if (r.cost && r.cost.kept) {
    const { shown, ...kept } = r.cost.kept;
    cost = { ...kept, ...(vendor ? { vendorId: vendor.id,
      vendorName: vendor.name } : {}) };
  } else if (r.cost) {
    const { shown } = r.cost;
    cost = { vendorId: vendor ? vendor.id : "",
      vendorName: vendor ? vendor.name : "", costPkr: shown.amountPkr,
      billRef: clip(r.own.billRef, 60), fx: hp.priceNote(shown),
      ...(stay ? { pricing: shown } : {}) };
  }
  const description = isBlank(r.own.description) ? "" : r.own.description;
  const moved = agent && agent.id !== was.agentId;
  const data = { key: r.key, fields: r.fields, errors: [], notes: r.facts,
    state: "imported",
    ...(moved ? { agentId: agent.id, agentName: agent.name,
      allocatedBy: who.email, allocatedAt: at } : {}),
    pricedAt: hp.priceNote(r.selling), ...(stay ? { pricing: r.selling } : {}),
    ...(cost ? { cost } : {}), ...(r.travel ? { travel: r.travel } : {}),
    ...(description ? { description } : {}),
    // Which import priced it, and the sums that its totals took the place of.
    fullImport: { batch, tab: r.tab, line: r.line, source, at, by: who.email,
      byName: who.name, ...r.sums } };
  return { id: r.id, old, data: old
    ? { ...data, ...(was.postError ? { postError: null } : {}),
      editedBy: who.email, editedAt: at }
    : { service, batch, line: r.line, source, agentId: "", agentName: "",
      came: sp.cameAs(service, whole(service, r.fields)),
      importedBy: who.email, importedAt: at, posting: null, ...data } };
}

/** One row that was left out, for the result and the record. */
const leftRow = (r, status = r.status, why = r.why.join(" ")) => ({
  tab: r.tab, line: r.line, name: clip((r.fields || {}).name, 80), status,
  why });

module.exports = { TABS, OWN, SWITCHED_OFF, ownColumns, serviceOfTab, template,
  readWorkbook, currenciesIn, currencyOf, basisOf, totalOf, plan, answerOf,
  digestOf, totalsOf, storable, toStore, leftRow, stable, sha };
