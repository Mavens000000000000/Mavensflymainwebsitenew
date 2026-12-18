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
    return { ok: true, next: { ...current, components, fx } };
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
async function readAll(db) {
  const snap = await db.collection(COLLECTION).get();
  const costs = {};
  for (const d of snap.docs) {
    if (!d.id.startsWith("_")) costs[d.id] = clean(d.data());
  }
  return costs;
}

/**
 * Applies [body] to the costs of booking [number], first taking any
 * cost still on the booking document with it, in one transaction.
 * Returns {status, error} or {status: 200, costs}.
 */
/** Which cost permission [body] needs, given what is stored. */
function needs(current, body) {
  const b = body || {};
  if (b.op === "addOther") return "add";
  if (b.op === "component") {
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
    const r = applyOp(current, booking, body);
    if (!r.ok) return { status: 400, error: r.error };
    const at = new Date().toISOString();
    tx.set(costRef, { ...r.next, updatedBy: by, updatedAt: at });
    if (legacy) tx.update(bookingRef, stripped(booking, FieldValue));
    tx.set(bookingRef.collection("timeline").doc(),
      { what: "Costing updated", detail: "", by, at });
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

module.exports = { needs, COLLECTION, clean, hasLegacy, legacyOf, merged, stripped,
  applyOp, readAll, change, moveOne, runBookingCostSweep };
