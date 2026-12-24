/**
 * What a booking cost us, kept off the booking.
 *
 * `confirmedBookings/{number}` is readable by every booking desk, so a
 * supplier cost stored on it reaches all of them whatever the console
 * hides. The cost lives in `bookingCosts/{number}`, a collection no
 * Firestore rule opens: the API is its only door, behind costing.
 */

const { costsByInvoice, costPlaces, invoiceCosts, invoiceOf, namesItsLine } =
  require("./cost-places.js");

const COLLECTION = "bookingCosts";
const MARKER = "_sweep";
const FX_KEYS = ["costCurrency", "costFx", "costRate"];

const whole = (v) => {
  const n = Math.round(Number(v) * 100) / 100;
  return Number.isFinite(n) && n > 0 ? n : 0;
};

const text = (v, max) => String(v == null ? "" : v).trim().slice(0, max);

const costLine = (l) => ({
  description: text((l || {}).description, 200),
  vendor: text((l || {}).vendor, 120),
  amountPkr: whole((l || {}).amountPkr),
});

const sameLine = (a, b) => a.description === b.description &&
  a.vendor === b.vendor && a.amountPkr === b.amountPkr;

/** A stored costing document as {components: {id: pkr}, otherCosts}. */
function clean(doc) {
  const d = doc || {};
  const components = {};
  for (const [id, v] of Object.entries(d.components || {})) {
    if (whole(v) > 0) components[id] = whole(v);
  }
  const otherCosts = (Array.isArray(d.otherCosts) ? d.otherCosts : [])
    .map(costLine).filter((l) => l.amountPkr > 0);
  // The cost as it was typed in SAR or USD, with the rate used.
  const fx = {};
  for (const [id, v] of Object.entries(d.fx || {})) {
    const f = fxOf(v);
    if (f && components[id]) fx[id] = f;
  }
  // A cost that IS a vendor bill already in the ledger: the service
  // points at the bill, it is not a second copy of it.
  const links = {};
  for (const [id, v] of Object.entries(d.links || {})) {
    if (v && v.txnId && components[id]) {
      links[id] = { txnId: String(v.txnId), refNo: text(v.refNo, 80),
        vendorId: text(v.vendorId, 80), vendorName: text(v.vendorName, 120),
        amountPkr: whole(v.amountPkr) };
    }
  }
  if (Object.keys(links).length) {
    const out = { components, otherCosts, links,
      linkIds: [...new Set(Object.values(links).map((l) => l.txnId))],
      linkVendors: [...new Set(Object.values(links).map((l) => l.vendorId))] };
    if (Object.keys(fx).length) out.fx = fx;
    return out;
  }
  return Object.keys(fx).length ? { components, otherCosts, fx }
    : { components, otherCosts };
}

/** {currency, amount, rate} of a foreign cost, or null. */
function fxOf(v) {
  const currency = text((v || {}).currency, 3).toUpperCase();
  const amount = Number((v || {}).amount);
  const rate = Number((v || {}).rate);
  if (!/^[A-Z]{3}$/.test(currency) || currency === "PKR") return null;
  if (!(amount > 0) || !(rate > 0)) return null;
  return { currency, amount: String((v || {}).amount).slice(0, 20),
    rate: String((v || {}).rate).slice(0, 20) };
}

const lines = (booking) => Array.isArray((booking || {}).components)
  ? booking.components : [];

/** Does the booking document itself still carry a cost? */
function hasLegacy(booking) {
  const b = booking || {};
  return Object.prototype.hasOwnProperty.call(b, "otherCosts") ||
    lines(b).some((c) => c &&
      (Object.prototype.hasOwnProperty.call(c, "costPkr") ||
        FX_KEYS.some((k) => c.fields &&
          Object.prototype.hasOwnProperty.call(c.fields, k))));
}

/** The costs still on the booking document, in the costing shape. */
function legacyOf(booking) {
  const components = {};
  const fx = {};
  for (const c of lines(booking)) {
    if (c && c.id && whole(c.costPkr) > 0) {
      components[String(c.id)] = whole(c.costPkr);
    }
    const f = (c && c.fields) || {};
    if (c && c.id && f.costCurrency) {
      fx[String(c.id)] = { currency: f.costCurrency, amount: f.costFx,
        rate: f.costRate };
    }
  }
  return clean({ components, fx, otherCosts: (booking || {}).otherCosts });
}

/** [current] with what was found on the booking document added. */
function merged(current, legacy) {
  const otherCosts = [...current.otherCosts];
  for (const l of legacy.otherCosts) {
    if (!otherCosts.some((x) => sameLine(x, l))) otherCosts.push(l);
  }
  const components = { ...current.components, ...legacy.components };
  const fx = {};
  for (const [id, f] of Object.entries({ ...(legacy.fx || {}),
    ...(current.fx || {}) })) {
    if (components[id]) fx[id] = f;
  }
  return { ...current, components, otherCosts, fx };
}

/** The update that takes every cost off the booking document. */
function stripped(booking, FieldValue) {
  return {
    components: lines(booking).map((c) => {
      const { costPkr, ...rest } = c || {};
      if (rest.fields && FX_KEYS.some((k) => k in rest.fields)) {
        rest.fields = Object.fromEntries(Object.entries(rest.fields)
          .filter(([k]) => !FX_KEYS.includes(k)));
      }
      return rest;
    }),
    otherCosts: FieldValue.delete(),
  };
}

/**
 * One change to a booking's costs. Returns {ok: true, next} or
 * {ok: false, error} in words a staff member can act on.
 */
function applyOp(current, booking, body) {
  const b = body || {};
  if (b.op === "component") {
    const id = text(b.id, 40);
    if (!lines(booking).some((c) => c && String(c.id) === id)) {
      return { ok: false, error: "This service is no longer on the " +
        "booking. Nothing was saved." };
    }
    const n = Math.round(Number(b.costPkr) * 100) / 100;
    if (!Number.isFinite(n) || n < 0) {
      return { ok: false, error: "The cost must be an amount in " +
        "rupees." };
    }
    const components = { ...current.components };
    if (n > 0) components[id] = n; else delete components[id];
    const fx = { ...(current.fx || {}) };
    const f = n > 0 ? fxOf(b.fx) : null;
    if (f) fx[id] = f; else delete fx[id];
    // A cost typed by hand is no longer the linked vendor bill.
    const links = { ...(current.links || {}) };
    delete links[id];
    return { ok: true, next: clean({ ...current, components, fx, links }) };
  }
  if (b.op === "addOther") {
    const l = costLine(b.line);
    if (l.amountPkr <= 0) return { ok: false, error: "Write the cost." };
    return { ok: true,
      next: { ...current, otherCosts: [...current.otherCosts, l] } };
  }
  if (b.op === "removeOther") {
    const l = costLine(b.line);
    const i = current.otherCosts.findIndex((x) => sameLine(x, l));
    if (i < 0) {
      return { ok: false, error: "This cost was already removed. " +
        "Nothing was saved." };
    }
    return { ok: true, next: { ...current,
      otherCosts: current.otherCosts.filter((_, at) => at !== i) } };
  }
  return { ok: false, error: "Unknown change." };
}

/**
 * The services of booking [b] in the place of its invoice's lines. One
 * made from the invoice has a service for each line, `inv1`, `inv2`…, with
 * the title the line had; one the invoice was raised from has its live
 * services in their order.
 */
function servicesByLine(b) {
  const all = lines(b).filter(Boolean);
  const at = all.map((c) => Number((/^inv(\d+)$/.exec(String(c.id)) || [])[1]));
  if (!at.some((n) => n > 0)) return all.filter((c) => c.status !== "cancelled");
  const out = Array.from({ length: Math.max(...at.filter((n) => n > 0)) });
  all.forEach((c, i) => { if (at[i] > 0) out[at[i] - 1] = c; });
  return out;
}

/**
 * The costs of a booking as every desk must see them: what was entered
 * on the booking, AND the vendor bills already posted against its
 * invoice (entered with the sale, in Posting Center or on the invoice).
 * Those are the same ledger entries, read here, never copied: before
 * this a booking whose cost was entered with its invoice showed
 * "Cost pending, Rs 0" to everyone but Accounts.
 */
function withPosted(costs, bookings, bills, vendorNames) {
  // A voided reversal brings the cost back. One still waiting for
  // approval counts as done here: the corrected cost waits beside it, and
  // the two together would double the booking's cost (costsByInvoice).
  const byInvoice = costsByInvoice(bills);
  for (const b of bookings) {
    const all = byInvoice.get(String(b.invoiceNumber || "")) || [];
    const posted = all.filter((x) => x.stands).map((x) => x.t);
    if (!posted.length || !b.number) continue;
    const doc = costs[b.number] || { components: {}, otherCosts: [] };
    const services = servicesByLine(b);
    const on = costPlaces(services.map((c) =>
      String((((c || {}).fields || {}).title) || (c || {}).kind || "")),
    String(b.dept || ""), all);
    const links = { ...(doc.links || {}) };
    const components = { ...doc.components };
    const fx = { ...(doc.fx || {}) };
    const otherCosts = [...doc.otherCosts];
    const sums = {};
    for (const t of posted) {
      const c = services[on.get(String(t.refNo || ""))[0]];
      const vendorName = vendorNames.get(String(t.partyId || "")) || "";
      const amount = whole(t.amountPkr);
      if (!c || c.status === "cancelled") {
        otherCosts.push({ description: `Posted to vendor · ${t.refNo}`,
          vendor: vendorName, amountPkr: amount });
        continue;
      }
      const id = String(c.id);
      sums[id] = (sums[id] || 0) + amount;
      links[id] = { txnId: String(t.id || ""), refNo: String(t.refNo || ""),
        vendorId: String(t.partyId || ""), vendorName, amountPkr: sums[id],
        posted: true };
      const rate = Number(t.fxRate) || 0;
      const f = t.currency && t.currency !== "PKR" && rate > 0
        ? fxOf({ currency: t.currency, amount: String(t.amountFx || ""),
          rate: String(rate) }) : null;
      if (f) fx[id] = f; else delete fx[id];
    }
    // The ledger is the truth for a service it has a bill for.
    for (const [id, v] of Object.entries(sums)) components[id] = v;
    costs[b.number] = { ...doc, components, otherCosts, links,
      ...(Object.keys(fx).length ? { fx } : {}) };
  }
  return costs;
}

/** Every booking's costs, by booking number. */
async function readAll(db) {
  const [snap, bookings, bills, parties] = await Promise.all([
    db.collection(COLLECTION).get(),
    db.collection("confirmedBookings").get(),
    db.collection("finTxns").get(),
    db.collection("parties").get()]);
  const costs = {};
  for (const d of snap.docs) {
    if (!d.id.startsWith("_")) costs[d.id] = clean(d.data());
  }
  return withPosted(costs,
    bookings.docs.map((d) => ({ number: d.id, ...(d.data() || {}) })),
    bills.docs.map((d) => ({ id: d.id, ...(d.data() || {}) })),
    new Map(parties.docs.map((d) => [d.id, String((d.data() || {}).name || "")])));
}

/**
 * Applies [body] to the costs of booking [number], first taking any
 * cost still on the booking document with it, in one transaction.
 * Returns {status, error} or {status: 200, costs}.
 */
const allocationsOf = (docs, txnId) => {
  const out = [];
  for (const d of docs) {
    for (const [componentId, l] of Object.entries((d.data() || {}).links || {})) {
      if (l && String(l.txnId) === txnId) {
        out.push({ booking: d.id, componentId, amountPkr: whole(l.amountPkr) });
      }
    }
  }
  return out;
};

/** The invoice a cost bill was posted against, or "". */
const invoiceOfBill = (refNo) => invoiceOf({ refNo });

const billStatus = (t, allocated, reversed = false) =>
  (reversed ? "Reversed" : t.voided === true ? "Cancelled"
  : t.approved === false ? "Pending approval"
    : allocated <= 0 ? "Unallocated"
      : allocated + 0.5 >= whole(t.amountPkr) ? "Fully allocated"
        : "Partially allocated");

/**
 * One vendor's bills from the ledger, each with what is already
 * allocated to bookings and what is left to allocate.
 */
/**
 * What a sheet or a report that may reach a vendor says of an invoice
 * line. Its title can hold a passport number, a birth date or a
 * nationality ("Umrah visa · Name · Passport X"), and a line from a
 * quotation our own selling rate ("@ SAR 555"): none of them goes out.
 * lib/data/invoice_costs.dart keeps the same rule for the vendor's
 * statement. Both sides are tested against one table,
 * tool/rules/fixtures/costed-line-words.json: change the two together.
 */
const PRIVATE_LABEL = /passport|national|birth|expiry|gender|\bsex\b|dob|cnic/i;
const PRIVATE_PART = /^(?:(?:passport|gender|dob|date of birth|nationality|cnic)\b|(?:fe)?male$)/i;
const PASSPORT_LIKE = /^[a-z]{1,3}\d{5,}$/i;
// "Male" is a city too, and "Passport renewal" a service.
const CITY_OR_SERVICE = /^(?:(?:fe)?male$|(?:passport|cnic|nationality|gender) [a-z])/i;
// The Posting Center's visa entry when its facts are gone: "Visa: name,
// passport, nationality, expiry".
const VISA_ENTRY = /^(Visa: [^,·]+), [a-z]{0,3}[ \-]?\d{5,}, [^,·]+, \d{4}-\d{2}-\d{2}\b/i;
const OUR_RATE = /\s*@\s*[A-Z]{3}\s*[\d,.]+(?:\/night)?/g;
const PERSON_LABEL = /traveller|passenger|pilgrim|guest|^\s*name\s*$/i;
// "ZZ 1000001": a passport's two letters typed apart from its seven digits.
// "Bo 1000001" is a name and a number, "conf no 1000001" is no passport.
const APART = /\b(?!(?:no|NO|id|ID)\b)([A-Z]{2}|[a-z]{2})[ \-](\d{7})\b/g;

// The pieces of the rules below, word for word the same on both sides.
// "Passport no.", "PP#" and "PPT" before a number.
const WORD = String.raw`\b(?:passport|ppt?|cnic)\b[\s.:#\-]*(?:(?:no|number)\b[\s.:#\-]*)?`;
// A number typed with a name: a passport, a CNIC, a phone.
const NUMBER = String.raw`(?:${WORD}[a-z]*\d{4,}|\b(?:\d{4,5}-\d{7}(?:-\d)?|[a-z]{0,3}\d{5,})\b)`;
// A passport by its letters. One letter and five digits is a PNR.
const LETTERED = String.raw`\b(?:[a-z]\d{6,}|[a-z]{2,3}\d{5,})\b`;
// A date typed with a name is a birth or an expiry date.
const DATE = String.raw`(?:\b(?:dob|date of birth)\b[\s.:#\-]*)?\b(?:\d{4}[/.\-]\d{1,2}[/.\-]\d{1,2}|\d{1,2}[/.\-]\d{1,2}[/.\-]\d{2,4}|\d{1,2}[\s\-]?(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)[\s,.\-]*\d{2,4})\b`;
// What a count counts.
const COUNTED = "adults?|child(?:ren)?|kids?|infants?|guests?|persons?|people|pax|travell?ers?|passengers?|pilgrims?|members?|famil(?:y|ies)|rooms?|beds?|seat(?:s|er)?|nights?|days?";
// The nationalities the desk meets, as a register writes them.
const NATION = "pakistani?|afghani?|indian|bangladeshi|iranian|irani|iraqi|saudi|emirati|omani|qatari|kuwaiti|bahraini|yemeni|egyptian|sudanese|somali|syrian|jordanian|lebanese|palestinian|turkish|british|irish|american|canadian|australian|german|french|italian|spanish|dutch|swedish|norwegian|danish|chinese|malaysian|indonesian|filipino|sri lankan|nepali|uzbek|tajik|south african|kenyan|nigerian|moroccan";
// "Male", "Gender: Male", "Pakistani", "Nationality Pakistani".
const FACT = String.raw`(?:(?:gender|nationality)\b[\s.:\-]*)?(?:(?:fe)?male|${NATION})`;

const rule = (text, flags = "i") => new RegExp(text, flags);
// A passport typed inside a part: "Name - X", "Name (Passport no. X)".
const PASSPORT_INSIDE = rule(String.raw`[\s,\-–—(]*(?:(?:${WORD})?\b\d{5}-\d{7}-\d\b|${WORD}[a-z]*\d{5,}\b|${LETTERED})\)?`, "gi");
// What was typed before the name, and what after it, to the end.
const HEAD = rule(String.raw`^[\s(]*(?:(?:${DATE}|${NUMBER})[\s,;:|/)\-–—\u060C]*)+`);
const TAIL = rule(String.raw`[\s,;:|/(\-–—\u060C]*(?:${DATE}|${NUMBER}).*$`);
// The number of a row in a pasted list: "1. Name", "2) Name", "3 Name".
const ROW_NUMBER = rule(String.raw`^\(?\d{1,3}(?:\s*[.):\-]\s*|\s+)(?=[^\d\s]|\d{5}|\d{4}-)(?!(?:${COUNTED})\b)`);
// A count and nothing else: "2", "4 adults (4 in all)".
const COUNT = rule(String.raw`\d+\s*(?:(?:${COUNTED}|in all|(?:fe)?males?)\b)?|\band\b|[\s,;:.+&()/\-]`, "gi");
// A gender or a nationality on its own beside a name: "Name, Male",
// "Name (Pakistani)". "Male Khan" and "Pakistani Begum" are names.
const FACTS = rule(String.raw`(?:\s*[,;|/(\t\u060C]|\s[\-–—])\s*(?:${FACT}|passport|gender|nationality|dob|cnic)(?:\)|(?=\s*(?:[,;|/)\t\u060C]|[\-–—]\s|$)))|\s*\([mf]\)`, "gi");
// "Name Male ZZ1000001": the last word is a fact only where a number or a
// date stood behind it.
const LAST_FACT = /(?:(?:[\s,;|/(]|\s[\-–—])+(?:(?:gender|nationality)\b[\s.:\-]*)?(?:(?:fe)?male|pakistani))+$/i;
const NATIONALITY = rule(`^(?:${NATION})$`);
const ONLY_FACTS = rule(String.raw`^(?:(?:passport|gender|nationality|dob|cnic|expiry|exp|${FACT})\b[\s,;:.|/\-]*)+$`);
// Two people on one row: "A ZZ1000001, B ZZ1000002", "ZZ1000001 A, ZZ1000002
// B". A number alone makes no person: "A ZZ1000001, paid 45000".
const NEXT = String.raw`\s*(?:[,;&|]|\s/|\band\b)\s*`;
const HIS = String.raw`(?:${LETTERED}|\b(?:[a-z]{2}[ \-]\d{7}|\d{5}-\d{7}-\d|\d{9})\b)`;
const NO_NAME = String.raw`(?:(?:${FACT}|passport|ppt?|cnic)\b[\s.:#,;\-]*${HIS}|[^\d,;&|\n]*\b(?:visa|pnr|ticket|ref|phone|mobile|booking)\b)`;
const NEXT_NAME = rule(String.raw`(\d{5}[^\n]*?)${NEXT}(?!${NO_NAME})(?=(?:\d{1,3}\s*[.)]\s*)?[^\s\d,;/&|()\n](?:[^\d,;/&|\n]|\b/\b)*(?:[,;]\s*(?:${WORD})?)?${HIS})`, "gi");
const NEXT_NUMBER = rule(String.raw`([^\s,;/&|])${NEXT}(?=(?:${WORD})?${HIS}[\s,;:)\-–—]*[^\s\d,;/&|()\n])`, "gi");

/** The facts of a line as [label, value]; they are stored as {l, v}. */
const factsOf = (item) => {
  const list = (item || {}).details;
  return (Array.isArray(list) ? list : []).filter(Boolean)
    .map((x) => [String(x.l ?? x.label ?? ""), String(x.v ?? x.value ?? "")]);
};

/** The facts behind line [i]. A service priced by age is one line for the
 * adults and one for the children, and only the first carries the facts. */
const factsBehind = (items, i) => {
  const sold = (x) => String((x || {}).title || "")
    .split(" · ").slice(0, 2).join(" · ");
  for (let k = i; k >= 0 && sold(items[k]) === sold(items[i]); k--) {
    if (factsOf(items[k]).length) return items[k].details;
  }
  return [];
};

/** What was typed or picked for each traveller, a row for each. */
const personRows = (item) => factsOf(item)
  .filter(([l]) => PERSON_LABEL.test(l))
  .flatMap(([, v]) => v.split("\n"))
  .flatMap((row) => row.replace(HEAD.test(row.replace(APART, "$1$2")
    .replace(ROW_NUMBER, "")) ? NEXT_NUMBER : NEXT_NAME, "$1\n").split("\n"));

/** The part of each row that holds the name: up to the first dot. */
const typedNames = (item) =>
  personRows(item).map((row) => row.split(" · ")[0].trim());

/** The name in what was typed for a traveller; "" for a passport alone and
 * for a count ("2", "4 adults"). */
const nameIn = (typed) => {
  const nobody = (s) => !s.replace(COUNT, "");
  if (nobody(typed)) return "";
  const text = typed.replace(APART, "$1$2").replace(FACTS, "");
  const told = TAIL.test(text);
  // "31 Jan 1990" is a date, not row 31.
  const row = HEAD.test(text) ? text : text.replace(ROW_NUMBER, "");
  const open = row.replace(HEAD, "");
  if (/^passport\b/i.test(open)) return "";
  const cut = open.replace(TAIL, "");
  const name = (told ? cut.replace(LAST_FACT, "") : cut).trim();
  return nobody(name) || /^(?:fe)?male$/i.test(name)
    || (open !== row && ONLY_FACTS.test(name)) ? "" : name;
};

/** The title of a sold line, without its private parts and our rate. */
function costedWords(item) {
  const values = (wanted) => new Set(factsOf(item).filter(([l]) => wanted(l))
    .map(([, v]) => v.trim().toLowerCase()).filter(Boolean));
  const known = values((l) => PRIVATE_LABEL.test(l));
  let title = String((item || {}).title || "").replace(OUR_RATE, "")
    .replace(VISA_ENTRY, "$1");
  // What the line says openly: its other facts, and the title's first
  // words, the service itself. "Details" only repeats the title.
  const open = values((l) => !PRIVATE_LABEL.test(l) && !PERSON_LABEL.test(l)
    && !/^\s*details\s*$/i.test(l));
  const first = (words) => words.split(/ · |, /)[0].trim().toLowerCase();
  for (const words of [...open]) open.add(first(words));
  if (!ONLY_FACTS.test(first(title))) open.add(first(title));
  // "Name · Passport X · Male · DOB ... · Pakistani", a row picked from the
  // register, is the whole title of a billed traveller: what follows the
  // name is private too, unless another fact of the line says the same.
  const behind = new Set(personRows(item)
    .flatMap((row) => row.split(" · ").slice(1))
    .map((p) => p.trim().toLowerCase()).filter((p) => !open.has(p)));
  // The city of a hotel and the name of a service stay when the line says
  // them openly and no number or date is in them.
  const secret = (part) => {
    const t = part.trim().toLowerCase();
    const stays = CITY_OR_SERVICE.test(t) && open.has(first(t))
      && !/\d{3}/.test(t) && !TAIL.test(t);
    return known.has(t) || PASSPORT_LIKE.test(t)
      || (PRIVATE_PART.test(t) && !stays);
  };
  // With its facts gone a nationality is told by its place: beside a
  // passport or after one. "Saudi" may be the visa's country elsewhere.
  const nation = (part) => {
    const t = part.trim().toLowerCase();
    return NATIONALITY.test(t) && !open.has(t);
  };
  const cutOut = (part) => {
    const cut = part.replace(PASSPORT_INSIDE, "");
    return cut === part ? part
      : cut.replace(LAST_FACT, "").replace(/[\s:]+$/, "");
  };
  // The end of a bracket goes with the passport: "(Name, passport X)".
  const closed = (was, now) => {
    const left = (s) => s.split("(").length - s.split(")").length;
    return left(now) > left(was) ? `${now})` : now;
  };
  // What was typed with a name stands the same way in the title.
  for (const typed of typedNames(item)) {
    const name = nameIn(typed);
    if (name ? name !== typed : TAIL.test(typed)) {
      title = title.replaceAll(typed, () => name);
    }
  }
  let near = false;
  return title.replace(APART, "$1$2").split(" · ").map((part, i) => {
    if (secret(part) || (near && nation(part))
      || (i && behind.has(part.trim().toLowerCase()))) {
      near = true;
      return "";
    }
    const fields = part.split(", ");
    near = near || fields.some((f) => secret(f) || cutOut(f) !== f);
    return closed(part, fields.filter((f) => !secret(f) && !(near && nation(f)))
      .map(cutOut).filter((f) => f.trim()).join(", "));
  }).filter(Boolean).join(" · ").trim();
}

/** The travellers a sold line names. A fact is written "Name · Passport
 * X · Gender", one person to a row. */
const costedNames = (item) =>
  [...new Set(typedNames(item).map(nameIn).filter(Boolean))];

/** A cost bill's own text with the invoice line's words in it cleaned the
 * same way: they follow "Line N: ", or stand before the vendor's name on
 * a posted entry. The vendor's working, his bill number, the booking and
 * a clerk's note stay as written. [line] is the line it is for (from 0),
 * undefined for the whole invoice. */
function billWords(t, invoice, vendorName, line) {
  const items = Array.isArray((invoice || {}).items) ? invoice.items : [];
  // A bill that names no line may be for any: every private fact counts.
  const at = / — Line \d+: /.test(String(t.description || "")) ? line : -1;
  const details = items[at] ? factsBehind(items, at)
    : items.flatMap((x) => factsOf(x).map(([l, v]) => ({ l, v })));
  const parts = String(t.description || "").split(" — ");
  const vendorAt = parts.indexOf(vendorName);
  return parts.map((part, i) => {
    const tag = (/^Line \d+: /.exec(part) || [""])[0];
    return tag || i < vendorAt
      ? tag + costedWords({ title: part.slice(tag.length), details }) : part;
  }).filter(Boolean).join(" — ");
}

/** Invoice facts a bill row carries so the sheet can show, in one
 * place, whose sale it costed: account, selling amount, service and
 * passengers (names only). Read from the invoice the bill names, and of
 * it [line] (from 0), undefined for the whole invoice;
 * never invented: a line that names nobody has no passengers. */
function invoiceFacts(t, invoices, line) {
  const own = invoiceOfBill(t.refNo);
  const inv = own ? invoices.get(own) : null;
  if (!inv) return { invoiceNumber: own, accountName: "",
    accountType: "", sellingPkr: 0, invoiceTotalPkr: 0, line: 0,
    serviceTitle: "", passengers: "" };
  const items = Array.isArray(inv.items) ? inv.items : [];
  const item = items[line];
  // A cancelled invoice sold nothing; its vendor's bill may still stand.
  const sale = (x) => (inv.status === "cancelled" ? 0
    : whole((Number(x.qty) || 1) * (Number(x.unitPkr) || 0)));
  const total = items.reduce((sum, x) => sum + sale(x), 0);
  return { invoiceNumber: own,
    accountName: String(inv.agencyName || inv.customerName || ""),
    accountType: String(inv.partyType || ""),
    sellingPkr: item ? sale(item) : total,
    invoiceTotalPkr: total,
    // The line as it stands now, from 1; 0 for the whole invoice. The
    // report's total counts each line's sale once by it.
    line: item ? line + 1 : 0,
    serviceTitle: item ? costedWords({ title: item.title,
      details: factsBehind(items, line) }) : "",
    passengers: item ? costedNames(item).join(", ") : "" };
}

const billRow = (d, linkedDocs, invoices = new Map(), vendorName = "",
    reversedRefs = new Set(), on = new Map()) => {
  const t = d.data() || {};
  const [line] = on.get(String(t.refNo || "")) || [];
  // A bill posted as the cost of an invoice belongs to that
  // invoice whole: it is not free to give to another booking.
  const own = invoiceOfBill(t.refNo);
  const allocations = own
    ? [{ booking: `invoice ${own}`, componentId: "", amountPkr: whole(t.amountPkr) }]
    : allocationsOf(linkedDocs, d.id);
  const allocated = allocations.reduce((s, a) => s + a.amountPkr, 0);
  return { id: d.id, refNo: String(t.refNo || ""),
    vendorId: String(t.partyId || ""),
    date: String(t.date && t.date.toDate ? t.date.toDate().toISOString()
      : t.date || "").slice(0, 10),
    description: (own ? billWords(t, invoices.get(own), vendorName, line)
      : String(t.description || "")).slice(0, 240),
    service: String(t.dept || ""), amountPkr: whole(t.amountPkr),
    currency: String(t.currency || "PKR"),
    amountFx: Number(t.amountFx) || 0, fxRate: Number(t.fxRate) || 0,
    ...invoiceFacts(t, invoices, line),
    posted: t.approved !== false && t.voided !== true,
    status: billStatus(t, allocated,
      reversedRefs.has(`${String(t.refNo || "")}-REV`)),
    allocatedPkr: allocated,
    remainingPkr: reversedRefs.has(`${String(t.refNo || "")}-REV`)
      ? 0 : Math.max(0, whole(t.amountPkr) - allocated),
    allocations };
};

/** The reversals that take a bill out. A voided one brings the bill back;
 * one waiting for approval counts as done, as everywhere in the console:
 * the corrected cost waits beside it, and the two would add up. */
const reversalsIn = (journals) => new Set(journals.docs
  .map((d) => d.data() || {})
  .filter((t) => t.voided !== true)
  .map((t) => String(t.refNo || "")).filter((r) => r.endsWith("-REV")));

/**
 * The lines (from 0) of its invoice each cost bill of [docs] is for, by
 * its reference (cost-places.js). When [docs] are one vendor's only, the
 * other costs of an invoice are read too where one of his does not say its
 * line by itself: the bill whose place it took may be another vendor's.
 */
async function linesOfBills(db, docs, journals, invoices, hisOnly) {
  const bills = new Map(docs.map((d) => [d.id, d.data() || {}])
    .filter(([, t]) => t.voucher === "bill" && invoices.has(invoiceOf(t))));
  if (hisOnly) {
    const titles = (t) => (invoices.get(invoiceOf(t)).items || [])
      .map((x) => (x || {}).title);
    const unclear = new Set([...bills.values()]
      .filter((t) => !namesItsLine(titles(t), t)).map(invoiceOf));
    const more = await Promise.all([...unclear].map((n) =>
      db.collection("finTxns").where("refNo", ">=", `${n}-COST-`)
        .where("refNo", "<", `${n}-COST-\uf8ff`).get()));
    for (const s of more) for (const d of s.docs) bills.set(d.id, d.data() || {});
  }
  const on = new Map();
  for (const [n, costs] of costsByInvoice([...bills.values(),
    ...journals.docs.map((d) => d.data() || {})])) {
    for (const [ref, at] of invoiceCosts(invoices.get(n), costs).on) {
      on.set(ref, at);
    }
  }
  return on;
}

async function vendorBills(db, vendorId) {
  const id = text(vendorId, 80);
  if (!id) return [];
  const [tx, linked, inv, party, journals] = await Promise.all([
    db.collection("finTxns").where("partyId", "==", id).get(),
    db.collection(COLLECTION).where("linkVendors", "array-contains", id).get(),
    db.collection("invoices").get(),
    db.collection("parties").doc(id).get(),
    db.collection("finTxns").where("voucher", "==", "journal").get()]);
  const invoices = new Map(inv.docs.map((d) =>
    [String((d.data() || {}).number || d.id), d.data() || {}]));
  const vendorName = party.exists
    ? String((party.data() || {}).name || "") : "";
  const reversedRefs = reversalsIn(journals);
  const on = await linesOfBills(db, tx.docs, journals, invoices, true);
  return tx.docs.filter((d) => (d.data() || {}).voucher === "bill")
    .map((d) => ({ ...billRow(d, linked.docs, invoices, vendorName,
      reversedRefs, on), vendorName }))
    .sort((a, b) => b.date.localeCompare(a.date));
}

/**
 * Every vendor bill in the ledger with the bookings it is allocated
 * to: the trail read in the Costing report, the vendor statement and
 * Posting Center. [open] keeps only bills with something left.
 */
async function allBills(db, { vendorId = "", open = false } = {}) {
  const id = text(vendorId, 80);
  const [tx, linked, parties, inv, journals] = await Promise.all([
    id ? db.collection("finTxns").where("partyId", "==", id).get()
      : db.collection("finTxns").where("voucher", "==", "bill").get(),
    db.collection(COLLECTION).get(),
    db.collection("parties").get(),
    db.collection("invoices").get(),
    db.collection("finTxns").where("voucher", "==", "journal").get()]);
  const invoices = new Map(inv.docs.map((d) =>
    [String((d.data() || {}).number || d.id), d.data() || {}]));
  const names = new Map(parties.docs.map((d) =>
    [d.id, String((d.data() || {}).name || "")]));
  const withLinks = linked.docs.filter((d) => (d.data() || {}).links);
  const reversedRefs = reversalsIn(journals);
  const on = await linesOfBills(db, tx.docs, journals, invoices, id !== "");
  return tx.docs.filter((d) => (d.data() || {}).voucher === "bill")
    .map((d) => {
      const vendorName = names.get(String((d.data() || {}).partyId || "")) || "";
      const r = billRow(d, withLinks, invoices, vendorName, reversedRefs, on);
      return { ...r, vendorName };
    })
    .filter((r) => !open || (r.status !== "Cancelled" && r.remainingPkr > 0))
    .sort((a, b) => b.date.localeCompare(a.date));
}

/** Which cost permission [body] needs, given what is stored. */
function needs(current, body) {
  const b = body || {};
  if (b.op === "addOther") return "add";
  if (b.op === "component" || b.op === "link") {
    const had = Number((current.components || {})[text(b.id, 40)]) > 0;
    return had ? "edit" : "add";
  }
  return "edit";
}

async function change(db, number, body, { FieldValue, by, can }) {
  const bookingRef = db.collection("confirmedBookings").doc(number);
  const costRef = db.collection(COLLECTION).doc(number);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(bookingRef);
    if (!snap.exists) {
      return { status: 404, error: "This booking no longer exists." };
    }
    const booking = snap.data() || {};
    const stored = await tx.get(costRef);
    let current = clean(stored.exists ? stored.data() : {});
    const legacy = hasLegacy(booking);
    if (legacy) current = merged(current, legacyOf(booking));
    if (can && can[needs(current, body)] !== true) {
      return { status: 403, error: needs(current, body) === "add"
        ? "Your account cannot add a purchase cost. Ask the CEO office."
        : "A cost is already entered here. Changing or removing it " +
          "needs the Edit Existing Cost permission from the CEO office." };
    }
    const at = new Date().toISOString();
    const b = body || {};
    const cid = text(b.id, 40);
    let r;
    let what = "Costing updated";
    let detail = "";
    let vendor = null;
    let audit = "";
    if (b.op === "link") {
      // The service takes its cost from a bill already in the vendor's
      // ledger. Nothing is posted and no second bill is made.
      if (!lines(booking).some((c) => c && String(c.id) === cid)) {
        return { status: 400, error: "This service is no longer on the " +
          "booking. Nothing was saved." };
      }
      const txnId = text(b.txnId, 120);
      const billSnap = txnId
        ? await tx.get(db.collection("finTxns").doc(txnId)) : null;
      const bill = billSnap && billSnap.exists ? billSnap.data() || {} : null;
      if (!bill || bill.voucher !== "bill") {
        return { status: 400, error: "That vendor bill was not found." };
      }
      if (bill.voided === true) {
        return { status: 400, error: `Bill ${bill.refNo || ""} was ` +
          "cancelled and cannot be allocated." };
      }
      if (invoiceOfBill(bill.refNo)) {
        return { status: 400, error: `Bill ${bill.refNo} is the cost of ` +
          `invoice ${invoiceOfBill(bill.refNo)} and is fully allocated to ` +
          "it. It already shows on that invoice's booking." };
      }
      const others = allocationsOf((await tx.get(db.collection(COLLECTION)
        .where("linkIds", "array-contains", txnId))).docs, txnId)
        .filter((a) => !(a.booking === number && a.componentId === cid));
      const used = others.reduce((s, a) => s + a.amountPkr, 0);
      const left = Math.max(0, whole(bill.amountPkr) - used);
      const amount = whole(b.amountPkr) > 0 ? whole(b.amountPkr) : left;
      const before = (current.links || {})[cid];
      const reason = text(b.reason, 240);
      if (before && reason.length < 3) {
        return { status: 400, error: "This service is already linked to " +
          `bill ${before.refNo}. Write the reason for changing it.` };
      }
      if (amount <= 0 || amount > left + 0.5) {
        return { status: 400, error: `Bill ${bill.refNo || ""} is PKR ` +
          `${whole(bill.amountPkr)}; PKR ${used} is already allocated to ` +
          `${[...new Set(others.map((a) => a.booking))].join(", ") || "other bookings"}` +
          `, so PKR ${left} is left. Nothing was saved.` };
      }
      const partySnap = bill.partyId
        ? await tx.get(db.collection("parties").doc(String(bill.partyId)))
        : null;
      vendor = { id: String(bill.partyId || ""),
        name: text(partySnap && partySnap.exists
          ? (partySnap.data() || {}).name : b.vendorName, 120) };
      const fx = { ...(current.fx || {}) };
      delete fx[cid];
      const rate = Number(bill.fxRate) || 0;
      if (bill.currency && bill.currency !== "PKR" && rate > 0) {
        const f = fxOf({ currency: bill.currency,
          amount: String(Math.round((amount / rate) * 100) / 100),
          rate: String(rate) });
        if (f) fx[cid] = f;
      }
      r = { ok: true, next: clean({ ...current,
        components: { ...current.components, [cid]: amount }, fx,
        links: { ...(current.links || {}), [cid]: { txnId,
          refNo: String(bill.refNo || ""), vendorId: vendor.id,
          vendorName: vendor.name, amountPkr: amount } } }) };
      what = before ? "Vendor bill link changed" : "Vendor bill linked";
      detail = `${bill.refNo || txnId} · ${vendor.name} · PKR ${amount}` +
        (before ? ` (was ${before.refNo} · PKR ${before.amountPkr}) · ` +
          `Reason: ${reason}` : "");
      audit = before ? "booking cost link to vendor bill changed"
        : "booking cost linked to vendor bill";
    } else if (b.op === "unlink") {
      const before = (current.links || {})[cid];
      if (!before) {
        return { status: 400, error: "This service is not linked to a " +
          "vendor bill. Nothing was saved." };
      }
      const reason = text(b.reason, 240);
      if (reason.length < 3) {
        return { status: 400, error: "Write the reason for removing " +
          "the link." };
      }
      // Only the link goes: the bill stays in the vendor's ledger,
      // free again for the amount this booking held.
      const components = { ...current.components };
      delete components[cid];
      r = { ok: true, next: clean({ ...current, components }) };
      what = "Vendor bill unlinked";
      detail = `${before.refNo || before.txnId} · ${before.vendorName} · ` +
        `PKR ${before.amountPkr} · Reason: ${reason}`;
      audit = "booking cost unlinked from vendor bill";
    } else {
      r = applyOp(current, booking, body);
      if (b.op === "component" && r.ok && text(b.vendorId, 80)) {
        vendor = { id: text(b.vendorId, 80), name: text(b.vendorName, 120) };
      }
    }
    if (!r.ok) return { status: 400, error: r.error };
    tx.set(costRef, { ...r.next, updatedBy: by, updatedAt: at });
    if (legacy || vendor) {
      // The vendor chosen with the cost is the service's supplier.
      const upd = legacy ? stripped(booking, FieldValue) : {};
      if (vendor) {
        upd.components = (upd.components || lines(booking)).map((c) =>
          (c && String(c.id) === cid
            ? { ...c, supplierId: vendor.id, supplierName: vendor.name } : c));
      }
      tx.update(bookingRef, upd);
    }
    tx.set(bookingRef.collection("timeline").doc(), { what, detail, by, at });
    if (audit) {
      tx.set(db.collection("activity").doc(), { user: by,
        action: audit,
        target: `${number}/${cid}`, detail, at });
    }
    return { status: 200, costs: r.next };
  });
}

/** Moves the costs of one booking document, if it still carries any. */
async function moveOne(db, number, { FieldValue }) {
  const bookingRef = db.collection("confirmedBookings").doc(number);
  const costRef = db.collection(COLLECTION).doc(number);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(bookingRef);
    const booking = snap.exists ? snap.data() || {} : null;
    if (!booking || !hasLegacy(booking)) return false;
    const legacy = legacyOf(booking);
    if (Object.keys(legacy.components).length || legacy.otherCosts.length) {
      const stored = await tx.get(costRef);
      tx.set(costRef, {
        ...merged(clean(stored.exists ? stored.data() : {}), legacy),
        movedAt: new Date().toISOString(),
      }, { merge: true });
    }
    tx.update(bookingRef, stripped(booking, FieldValue));
    return true;
  });
}

/**
 * Takes supplier costs off every booking document that still carries
 * one. The first run reads every booking once; later runs read only
 * bookings changed since the last run, so a console tab still on an
 * old version cannot leave a cost behind for long.
 */
async function runBookingCostSweep(db, { FieldValue, log }) {
  let moved = 0;
  try {
    const markerRef = db.collection(COLLECTION).doc(MARKER);
    const marker = (await markerRef.get()).data() || {};
    const started = new Date().toISOString();
    const col = db.collection("confirmedBookings");
    const snap = marker.lastAt
      ? await col.where("updatedAt", ">=", marker.lastAt).get()
      : await col.get();
    for (const d of snap.docs) {
      if (!hasLegacy(d.data())) continue;
      // eslint-disable-next-line no-await-in-loop
      if (await moveOne(db, d.id, { FieldValue })) moved++;
    }
    await markerRef.set({ lastAt: started });
  } catch (e) {
    log.error("booking cost sweep failed", { error: String(e), moved });
    return { moved, ok: false };
  }
  if (moved) log.info("booking cost sweep", { moved });
  return { moved, ok: true };
}

module.exports = { needs, vendorBills, allBills, withPosted, costedWords,
  costedNames, COLLECTION, clean, hasLegacy, legacyOf, merged, stripped,
  applyOp, readAll, change, moveOne, runBookingCostSweep };
