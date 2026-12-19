/**
 * What a booking cost us, kept off the booking.
 *
 * `confirmedBookings/{number}` is readable by every booking desk, so a
 * supplier cost stored on it reaches all of them whatever the console
 * hides. The cost lives in `bookingCosts/{number}`, a collection no
 * Firestore rule opens: the API is its only door, behind costing.
 */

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

/**
 * Does the foreign amount [f] at its rate still come to [pkr]? When
 * the rupees were typed over after the conversion, the SAR or USD
 * figure no longer describes them: it is not saved with them, and not
 * shown with them, so a vendor bill made from it later posts the
 * rupees the booking shows, not the old conversion. The rounding of an
 * amount worked back from rupees (a linked bill, rounded to the cent)
 * is allowed for.
 */
function fxInStep(f, pkr) {
  const rate = Number(f.rate);
  const worked = Math.round(Number(f.amount) * rate * 100) / 100;
  return Math.abs(worked - Number(pkr)) <= Math.max(1, rate / 200 + 0.01);
}

/**
 * A stored costing document as it is shown: a SAR or USD figure that
 * no longer gives the rupees beside it is left out. Only what is
 * served changes; the stored document is not rewritten.
 */
function served(doc) {
  const out = clean(doc);
  if (!out.fx) return out;
  const fx = {};
  for (const [id, f] of Object.entries(out.fx)) {
    if (fxInStep(f, out.components[id])) fx[id] = f;
  }
  const rest = { ...out };
  delete rest.fx;
  return Object.keys(fx).length ? { ...rest, fx } : rest;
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
    // The SAR or USD figure is saved only while it gives the rupees
    // saved with it: rupees typed over a conversion are the cost.
    const f = n > 0 ? fxOf(b.fx) : null;
    if (f && fxInStep(f, n)) fx[id] = f; else delete fx[id];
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

/** Every booking's costs, by booking number. */
/** The invoice line a posted cost bill is for, from its description. */
const billLine = (description) => {
  const m = / — Line (\d+): /.exec(String(description || ""));
  return m ? parseInt(m[1], 10) - 1 : null;
};

/** The service a cost bill was posted as, from its cost account. */
const billService = (t) => {
  const m = /^cos_([a-z]+)$/.exec(String((t || {}).debitAccountId || ""));
  return m ? m[1] : "";
};

/** The service a booking line of [kind] is bought as. */
const KIND_SERVICE = { hotel: "hotels", flight: "ticketing",
  groupTicket: "ticketing", visa: "visas", transport: "transport",
  umrah: "umrah", hajj: "umrah", tour: "tours" };
const PACKAGE_PARTS = ["hotels", "visas", "transport", "ticketing"];

/**
 * May a bill posted as [service] be the cost of booking line [c]? A
 * package (Umrah, a tour) is bought part by part, so it takes the
 * parts too; a line or a bill of no known service takes anything.
 */
function kindFits(c, service) {
  const own = KIND_SERVICE[String((c || {}).kind || "")] || "";
  if (!service || !own || own === service) return true;
  return (own === "umrah" || own === "tours") &&
    PACKAGE_PARTS.includes(service);
}

/** The words a booking service is named by on an invoice line. */
const NAME_FIELDS = ["hotelName", "city", "roomType", "airline", "flightNo",
  "from", "to", "visaType", "country", "packageName", "makkahHotel",
  "madinahHotel", "vehicle", "route", "destination"];

/** The word an invoice line raised from a booking starts with. */
const KIND_LABEL = { flight: "air ticket", hotel: "hotel", visa: "visa",
  umrah: "umrah package", transport: "transport", tour: "tour" };

/** The title of the invoice line a bill is tagged with ("Line n: …"). */
const billLineTitle = (description) => {
  const m = / — Line \d+: (.*?)(?: — |$)/.exec(String(description || ""));
  return m ? m[1].toLowerCase() : "";
};

/**
 * How well the invoice line [title] names service [c]: one for the
 * kind it starts with ("Transport · …"), one for each of the service's
 * own names it carries (the hotel, the city, the route…).
 */
const namedIn = (title, c) => {
  const label = KIND_LABEL[String((c || {}).kind || "")] || "";
  const kind = label && (title === label || title.startsWith(`${label} · `))
    ? 1 : 0;
  return kind + NAME_FIELDS.filter((k) => {
    const v = String(((c || {}).fields || {})[k] || "").trim().toLowerCase();
    return v.length > 1 && title.includes(v);
  }).length;
};

/**
 * The note "Booking BK-…" that a bill posted from a service of booking
 * [number] carries ("Post to <vendor>" on the booking, or Costs and
 * vendors filled from the booking), with the supplier's reference
 * written after it; null when the bill names no such booking.
 */
function postedFrom(t, number) {
  const head = `Booking ${number}`;
  for (const part of String((t || {}).description || "").split(" — ")) {
    const p = part.trim();
    if (p === head) return { ref: "" };
    if (p.startsWith(`${head} · `)) return { ref: p.slice(head.length + 3).trim() };
  }
  return null;
}

/**
 * The words the cost form writes on a bill Accounts posted as "A cost
 * not listed above": a cost of the booking that is no service's, so it
 * is never laid over a service's estimate (lib/data/invoice_costs.dart
 * kNotListedTag).
 */
const NOT_LISTED = "Not for a service on the invoice";
const notListed = (t) => String((t || {}).description || "").split(" — ")
  .some((p) => p.trim() === NOT_LISTED);

/** What the booking's costing shows beside a bill it cannot place. */
const UNMATCHED = "not matched to a service";

/**
 * The service of booking [b] that a bill tagged "Line n" ([i] = n - 1)
 * is the cost of, or null.
 *
 * A booking made from an invoice names its services after the lines
 * (inv1, inv2…), so the line's service is found by its id, cancelled or
 * not: a cancelled service keeps its own bill. Otherwise the n-th
 * service of the booking, whatever the bill was posted as: the cost
 * form chooses the cost account from the line's wording, so a
 * transport whose route names a hotel is posted as a hotel cost and is
 * still the transport's. Only when a cancelled service moves the
 * position are there two services the line can be: the n-th counting
 * the cancelled one (an invoice raised before it was cancelled still
 * lists it) and the n-th live one (one raised after does not). The one
 * whose supplier sent the bill is taken, else the one the line's
 * wording names, else the one of the bill's kind, else the live one,
 * as before.
 */
function lineOfTagged(t, b, i) {
  const all = lines(b);
  const byId = all.find((x) => x && String(x.id) === `inv${i + 1}`);
  if (byId) return byId;
  const live = all.filter((c) => c && c.status !== "cancelled");
  const a = all[i] && all[i].id != null ? all[i] : null;
  const l = live[i] && live[i].id != null ? live[i] : null;
  if (!a || !l || a === l) return l || a;
  const pair = [a, l];
  const vendor = String(t.partyId || "");
  const sent = pair.filter((c) => vendor && String(c.supplierId || "") === vendor);
  if (sent.length === 1) return sent[0];
  const title = billLineTitle(t.description);
  const [x, y] = pair.map((c) => namedIn(title, c));
  if (x !== y) return x > y ? a : l;
  const fits = pair.filter((c) => kindFits(c, billService(t)));
  if (fits.length === 1) return fits[0];
  return l;
}

/**
 * Where the bills of booking [b] posted without a line go: a Map of
 * bill to the service it is the cost of, or to null (counted beside
 * the estimates), and the set of those beside the estimates that were
 * posted for a service and could not be told to be whose.
 *
 * A bill is the cost of a service only when it can be told which.
 * The services it may be are those of its kind that have no bill yet
 * and whose supplier sent it; for a bill posted from this booking
 * ("Booking BK-…" in its note, written by "Post to <vendor>" and by
 * the cost form filled from the booking) also those with no supplier
 * saved. Of those, the one with the supplier's reference its note
 * names, or the one whose estimate it equals; else, for a bill posted
 * from this booking, the one service it may be when no other such
 * bill may be that service's too. Any other bill stays beside the
 * estimates, as before: a cost that is no service's (a courier, an
 * extra night, "A cost not listed above"), or one of several bills that
 * cannot be told apart, which is shown as not matched to a service so
 * Accounts can post it again on its line. A guess is never spread over
 * the other services.
 */
function placeUntagged(bills, b, { taken, estimates }) {
  const all = lines(b);
  const out = new Map();
  const unmatched = new Set();
  const mayBe = (t) => {
    const vendor = String(t.partyId || "");
    const from = postedFrom(t, b.number);
    return all.filter((c) => {
      if (!c || c.id == null || taken.has(String(c.id))) return false;
      if (!kindFits(c, billService(t))) return false;
      const supplier = String(c.supplierId || "").trim();
      return supplier ? !!vendor && supplier === vendor : !!from;
    });
  };
  const place = (t, c) => {
    out.set(t, c);
    taken.add(String(c.id));
  };
  const rest = [];
  for (const t of bills) {
    if (notListed(t)) {
      out.set(t, null);
      continue;
    }
    const may = mayBe(t);
    const from = postedFrom(t, b.number);
    const byRef = from && from.ref ? may.filter((c) =>
      String(c.supplierRef || "").trim() === from.ref) : [];
    const amount = whole(t.amountPkr);
    const same = may.find((c) =>
      Math.abs(whole(estimates[String(c.id)]) - amount) <= 1);
    if (byRef.length === 1) place(t, byRef[0]);
    else if (same) place(t, same);
    else rest.push(t);
  }
  const options = new Map(rest.map((t) =>
    [t, postedFrom(t, b.number) ? mayBe(t) : []]));
  for (const t of rest) {
    const may = options.get(t);
    const alone = may.length === 1 &&
      rest.every((u) => u === t || !options.get(u).includes(may[0]));
    if (alone) {
      place(t, may[0]);
    } else {
      out.set(t, null);
      if (may.length) unmatched.add(t);
    }
  }
  return { out, unmatched };
}

/**
 * The costs of a booking as every desk must see them: what was entered
 * on the booking, AND the vendor bills already posted against its
 * invoice (entered with the sale, in Posting Center or on the invoice).
 * Those are the same ledger entries, read here, never copied: before
 * this a booking whose cost was entered with its invoice showed
 * "Cost pending, Rs 0" to everyone but Accounts.
 *
 * A bill counts once a finance approver has approved it, and until it
 * is voided or taken out by a reversal that still stands: the same
 * rule as the console's own cost figures.
 */
function withPosted(costs, bookings, bills, vendorNames) {
  const reversed = new Set(bills.filter((t) => t.voucher === "journal" &&
    t.voided !== true &&
    String(t.refNo || "").endsWith("-REV")).map((t) => String(t.refNo)));
  const byInvoice = new Map();
  for (const t of bills) {
    if (t.voucher !== "bill" || t.voided === true || t.approved === false) {
      continue;
    }
    const ref = String(t.refNo || "");
    const at = ref.lastIndexOf("-COST-");
    if (at <= 0 || reversed.has(`${ref}-REV`)) continue;
    const inv = ref.slice(0, at);
    if (!byInvoice.has(inv)) byInvoice.set(inv, []);
    byInvoice.get(inv).push(t);
  }
  for (const b of bookings) {
    const posted = byInvoice.get(String(b.invoiceNumber || ""));
    if (!posted || !b.number) continue;
    const doc = costs[b.number] || { components: {}, otherCosts: [] };
    const links = { ...(doc.links || {}) };
    const components = { ...doc.components };
    const fx = { ...(doc.fx || {}) };
    const otherCosts = [...doc.otherCosts];
    const sums = {};
    // Bills tagged with their line first, so a bill without one goes
    // only to a service that has no bill yet.
    const tagged = posted.filter((t) => billLine(t.description) != null);
    const where = new Map(tagged.map((t) =>
      [t, lineOfTagged(t, b, billLine(t.description))]));
    const taken = new Set([...Object.keys(links),
      ...[...where.values()].filter(Boolean).map((c) => String(c.id))]);
    const loose = placeUntagged(
      posted.filter((t) => billLine(t.description) == null), b,
      { taken, estimates: doc.components });
    for (const [t, c] of loose.out) where.set(t, c);
    for (const t of posted) {
      const c = where.get(t);
      const vendorName = vendorNames.get(String(t.partyId || "")) || "";
      const amount = whole(t.amountPkr);
      if (!c) {
        otherCosts.push({ description: `Posted to vendor · ${t.refNo}` +
          (loose.unmatched.has(t) ? ` · ${UNMATCHED}` : ""),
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
    // The ledger is the truth for a service it has a bill for: its
    // bills replace the estimate, and a foreign amount is shown only
    // while it gives the rupees posted.
    for (const [id, v] of Object.entries(sums)) {
      components[id] = v;
      if (fx[id] && !fxInStep(fx[id], v)) delete fx[id];
    }
    costs[b.number] = { ...doc, components, otherCosts, links,
      ...(Object.keys(fx).length ? { fx } : {}) };
  }
  return costs;
}

async function readAll(db) {
  const [snap, bookings, bills, parties] = await Promise.all([
    db.collection(COLLECTION).get(),
    db.collection("confirmedBookings").get(),
    db.collection("finTxns").get(),
    db.collection("parties").get()]);
  const costs = {};
  for (const d of snap.docs) {
    if (!d.id.startsWith("_")) costs[d.id] = served(d.data());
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
const invoiceOfBill = (refNo) => {
  const ref = String(refNo || "");
  const at = ref.lastIndexOf("-COST-");
  return at > 0 ? ref.slice(0, at) : "";
};

const billStatus = (t, allocated) => (t.voided === true ? "Cancelled"
  : t.approved === false ? "Pending approval"
    : allocated <= 0 ? "Unallocated"
      : allocated + 0.5 >= whole(t.amountPkr) ? "Fully allocated"
        : "Partially allocated");

/**
 * One vendor's bills from the ledger, each with what is already
 * allocated to bookings and what is left to allocate.
 */
const billRow = (d, linkedDocs) => {
  const t = d.data() || {};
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
    description: String(t.description || "").slice(0, 240),
    service: String(t.dept || ""), amountPkr: whole(t.amountPkr),
    currency: String(t.currency || "PKR"),
    amountFx: Number(t.amountFx) || 0, fxRate: Number(t.fxRate) || 0,
    posted: t.approved !== false && t.voided !== true,
    status: billStatus(t, allocated), allocatedPkr: allocated,
    remainingPkr: Math.max(0, whole(t.amountPkr) - allocated),
    allocations };
};

async function vendorBills(db, vendorId) {
  const id = text(vendorId, 80);
  if (!id) return [];
  const [tx, linked] = await Promise.all([
    db.collection("finTxns").where("partyId", "==", id).get(),
    db.collection(COLLECTION).where("linkVendors", "array-contains", id).get()]);
  return tx.docs.filter((d) => (d.data() || {}).voucher === "bill")
    .map((d) => billRow(d, linked.docs))
    .sort((a, b) => b.date.localeCompare(a.date));
}

/**
 * Every vendor bill in the ledger with the bookings it is allocated
 * to: the trail read in the Costing report, the vendor statement and
 * Posting Center. [open] keeps only bills with something left.
 */
async function allBills(db, { vendorId = "", open = false } = {}) {
  const id = text(vendorId, 80);
  const [tx, linked, parties] = await Promise.all([
    id ? db.collection("finTxns").where("partyId", "==", id).get()
      : db.collection("finTxns").where("voucher", "==", "bill").get(),
    db.collection(COLLECTION).get(),
    db.collection("parties").get()]);
  const names = new Map(parties.docs.map((d) =>
    [d.id, String((d.data() || {}).name || "")]));
  const withLinks = linked.docs.filter((d) => (d.data() || {}).links);
  return tx.docs.filter((d) => (d.data() || {}).voucher === "bill")
    .map((d) => {
      const r = billRow(d, withLinks);
      return { ...r, vendorName: names.get(r.vendorId) || "" };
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

module.exports = { needs, vendorBills, allBills, withPosted, fxInStep, served, COLLECTION, clean, hasLegacy, legacyOf, merged, stripped,
  applyOp, readAll, change, moveOne, runBookingCostSweep };
