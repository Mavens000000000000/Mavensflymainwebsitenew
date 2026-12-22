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

/** Every booking's costs, by booking number. */
/** The invoice line a posted cost bill is for, from its description. */
const billLine = (description) => {
  const m = / — Line (\d+): /.exec(String(description || ""));
  return m ? parseInt(m[1], 10) - 1 : null;
};

/**
 * The costs of a booking as every desk must see them: what was entered
 * on the booking, AND the vendor bills already posted against its
 * invoice (entered with the sale, in Posting Center or on the invoice).
 * Those are the same ledger entries, read here, never copied: before
 * this a booking whose cost was entered with its invoice showed
 * "Cost pending, Rs 0" to everyone but Accounts.
 */
function withPosted(costs, bookings, bills, vendorNames) {
  const reversed = new Set(bills.filter((t) => t.voucher === "journal" &&
    String(t.refNo || "").endsWith("-REV")).map((t) => String(t.refNo)));
  const byInvoice = new Map();
  for (const t of bills) {
    if (t.voucher !== "bill" || t.voided === true) continue;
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
    const live = lines(b).filter((c) => c && c.status !== "cancelled");
    const links = { ...(doc.links || {}) };
    const components = { ...doc.components };
    const fx = { ...(doc.fx || {}) };
    const otherCosts = [...doc.otherCosts];
    const sums = {};
    for (const t of posted) {
      const i = billLine(t.description);
      const c = i == null ? null
        : live.find((x) => String(x.id) === `inv${i + 1}`) || live[i];
      const vendorName = vendorNames.get(String(t.partyId || "")) || "";
      const amount = whole(t.amountPkr);
      if (!c) {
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
const invoiceOfBill = (refNo) => {
  const ref = String(refNo || "");
  const at = ref.lastIndexOf("-COST-");
  return at > 0 ? ref.slice(0, at) : "";
};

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
/** The name part of a traveller fact. A fact is written "Name ·
 * Passport X · Gender" (the service form and the import both do), so
 * only its first part is the name: a passport number or a gender is
 * never a passenger, and neither goes out on a vendor's sheet, report
 * or statement (8b73a488). */
const passengerName = (value) => {
  const first = String(value || "").split(" · ")[0].trim();
  if (!first || /^\d+$/.test(first) || /^passport/i.test(first)) return "";
  return first;
};

/** Invoice facts a bill row carries so the sheet can show, in one
 * place, whose sale it costed: account, selling amount, service and
 * passengers (names only). Read from the invoice the bill names;
 * never invented. */
function invoiceFacts(t, invoices, vendorName) {
  const own = invoiceOfBill(t.refNo);
  const inv = own ? invoices.get(own) : null;
  if (!inv) return { invoiceNumber: own, accountName: "",
    accountType: "", sellingPkr: 0, invoiceTotalPkr: 0,
    serviceTitle: "", passengers: "" };
  const items = Array.isArray(inv.items) ? inv.items : [];
  const i = billLine(t.description);
  const item = i == null ? null : items[i];
  const selling = item
    ? whole((Number(item.qty) || 1) * (Number(item.unitPkr) || 0))
    : items.reduce((sum, x) =>
        sum + whole((Number(x.qty) || 1) * (Number(x.unitPkr) || 0)), 0);
  let passengers = "";
  if (item && Array.isArray(item.details)) {
    passengers = item.details
      .filter((x) => x && /traveller|passenger|guest|name/i.test(
        String(x.label || "")))
      .map((x) => passengerName(x.value)).filter(Boolean).join(", ");
  }
  if (!passengers) {
    // "Cost of invoice X — Line 1: Umrah Visa — Sample Person — Vendor — SAR…"
    const parts = String(t.description || "").split(" — ");
    const at = parts.findIndex((x) => /^Line \d+:/.test(x));
    if (at >= 0) {
      const rest = parts.slice(at + 1)
        // A part written like a traveller fact keeps its name only.
        .map((x) => (x.includes(" · ") ? passengerName(x) : x))
        .filter((x) =>
          x && x !== vendorName && !/^(SAR|USD|AED|PKR) [\d,]+/.test(x) &&
          !/^Passport\b/i.test(x));
      passengers = rest.join(" · ");
    }
  }
  return { invoiceNumber: own,
    accountName: String(inv.agencyName || inv.customerName || ""),
    accountType: String(inv.partyType || ""),
    sellingPkr: selling,
    invoiceTotalPkr: items.reduce((sum, x) =>
      sum + whole((Number(x.qty) || 1) * (Number(x.unitPkr) || 0)), 0),
    serviceTitle: item ? String(item.title || "") : "",
    passengers };
}

const billRow = (d, linkedDocs, invoices = new Map(), vendorName = "",
    reversedRefs = new Set()) => {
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
    ...invoiceFacts(t, invoices, vendorName),
    posted: t.approved !== false && t.voided !== true,
    status: billStatus(t, allocated,
      reversedRefs.has(`${String(t.refNo || "")}-REV`)),
    allocatedPkr: allocated,
    remainingPkr: reversedRefs.has(`${String(t.refNo || "")}-REV`)
      ? 0 : Math.max(0, whole(t.amountPkr) - allocated),
    allocations };
};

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
  const reversedRefs = new Set(journals.docs
    .map((d) => String((d.data() || {}).refNo || ""))
    .filter((r) => r.endsWith("-REV")));
  return tx.docs.filter((d) => (d.data() || {}).voucher === "bill")
    .map((d) => ({ ...billRow(d, linked.docs, invoices, vendorName,
      reversedRefs), vendorName }))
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
  return tx.docs.filter((d) => (d.data() || {}).voucher === "bill")
    .map((d) => {
      const vendorName = names.get(String((d.data() || {}).partyId || "")) || "";
      const reversedRefs = new Set(journals.docs
        .map((x) => String((x.data() || {}).refNo || ""))
        .filter((r) => r.endsWith("-REV")));
      const r = billRow(d, withLinks, invoices, vendorName, reversedRefs);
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

module.exports = { needs, vendorBills, allBills, withPosted, COLLECTION, clean, hasLegacy, legacyOf, merged, stripped,
  applyOp, readAll, change, moveOne, runBookingCostSweep };
