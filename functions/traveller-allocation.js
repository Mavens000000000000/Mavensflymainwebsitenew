/**
 * Travellers held by an invoice or a booking.
 *
 * The records are the rows of the imported sheets (`postingRows`) and
 * the saved traveller lists (`accountTravellers`); the Traveller
 * Register (traveller-register.js) groups them by person. Saving an
 * invoice links the same records to it: no traveller is copied or
 * imported again. Every link is checked, made and freed inside one
 * transaction that re-reads what it decides on, so two people saving at
 * once cannot both take one traveller, and a late release never wipes a
 * newer link.
 *
 * One person may be on two live invoices for different services; for
 * the same service the second is refused, naming the invoice and its
 * party, unless Accounts allows it with a reason kept on the link (owner
 * decision D1). A booking's tag holds the traveller for that booking's
 * service until the booking's own invoice takes it or the booking is
 * cancelled (D3). A link made through an invoice is released when that
 * invoice is cancelled or deleted, or was never saved.
 */
"use strict";

const sp = require("./service-posting.js");

const GRACE_MS = 3 * 60 * 1000;
const MAX_REFS = 500;
const text = (v, n = 120) => String(v == null ? "" : v).trim().slice(0, n);
const passportOf = (v) => text(v, 40).toUpperCase().replace(/[^A-Z0-9]/g, "");
// The register's service words: visa, ticket, hotel, transport, umrah,
// tour, other ("" when nothing says).
// eslint-disable-next-line global-require
const serviceKeyOf = (v) => require("./traveller-register.js").serviceKeyOf(v);
// The service a saved-list entry holds ("" for a booking tag added to
// the booking itself, which holds none).
// eslint-disable-next-line global-require
const holdKeyOf = (p) => require("./traveller-register.js").holdKeyOf(p);
const isList = (id) => String(id).startsWith("list:");
const chunks = (list, n = 30) => {
  const out = [];
  for (let i = 0; i < list.length; i += n) out.push(list.slice(i, i + n));
  return out;
};
const labelOf = (k) => (sp.SERVICES[k] ? sp.SERVICES[k].label
  : k === "other" ? "Other services" : k);

/** Reads outside a transaction. */
const plainReader = () => ({
  get: (q) => q.get(),
  getAll: (refs) => Promise.all(refs.map((r) => r.get())),
});
/** Reads inside transaction [tx]; getAll is one round trip. */
const txReader = (tx) => ({
  get: (q) => tx.get(q),
  getAll: (refs) => (!refs.length ? Promise.resolve([])
    : typeof tx.getAll === "function" ? tx.getAll(...refs)
      : Promise.all(refs.map((r) => tx.get(r)))),
});

/** The document behind `row:<id>` (or a bare row id) or `list:<id>`. */
const recordRef = (db, id) => (isList(id)
  ? db.collection("accountTravellers").doc(id.slice(5))
  : db.collection("postingRows").doc(id.replace(/^row:/, "")));

/** Who a record is: name, passport as stored and as compared. */
function personOf(id, d) {
  const f = isList(id) ? d : d.fields || {};
  const raw = text(isList(id) ? d.passportNumber
    : f.passportNumber || f.passport, 40);
  return { name: text(isList(id) ? d.name : f.name || f.passenger || f.guest)
    || id, rawPassport: raw, passport: passportOf(raw) };
}

async function invoiceByNumber(db, number) {
  if (!number) return null;
  const q = await db.collection("invoices")
    .where("number", "==", number).limit(1).get();
  if (!q.empty) return q.docs[0].data() || {};
  const d = await db.collection("invoices").doc(number).get();
  return d.exists ? d.data() || {} : null;
}

/**
 * The invoices named [numbers], by number. Looked up 30 numbers a query,
 * all at once; only a number no invoice carries is then tried as a
 * document id.
 */
async function invoicesByNumber(db, numbers, rd = plainReader()) {
  const want = [...new Set(numbers.map((n) => text(n, 80)).filter(Boolean))];
  const out = new Map();
  if (!want.length) return out;
  const found = await Promise.all(chunks(want).map((c) =>
    rd.get(db.collection("invoices").where("number", "in", c))));
  for (const q of found) {
    for (const d of q.docs) {
      const x = d.data() || {};
      if (!out.has(String(x.number))) out.set(String(x.number), x);
    }
  }
  const rest = want.filter((n) => !out.has(n));
  const byId = await rd.getAll(rest.map((n) =>
    db.collection("invoices").doc(n)));
  byId.forEach((s, i) => { if (s.exists) out.set(rest[i], s.data() || {}); });
  return out;
}

/** The numbers of [numbers] with a discount request open or approved. */
async function openApprovals(db, numbers, rd = plainReader()) {
  const want = [...new Set(numbers.filter(Boolean))];
  const held = new Set();
  const qs = await Promise.all(chunks(want).map((c) =>
    rd.get(db.collection("approvals").where("number", "in", c))));
  for (const q of qs) {
    for (const a of q.docs) {
      const x = a.data() || {};
      if (["pending", "approved"].includes(x.status)) {
        held.add(String(x.number || ""));
      }
    }
  }
  return held;
}

/**
 * True when a link to invoice [inv] no longer holds traveller [id].
 * A reserved link (the invoice waits for discount approval) holds while
 * the request is open, or once the saved invoice lists the traveller,
 * on a line's `rowId` or among its `travellers`.
 */
function dead(inv, p, id, held, now) {
  if (p.reserved) {
    if (held.has(p.invoice)) return false;
    const on = inv && inv.status !== "cancelled" &&
      (Array.isArray(inv.items) ? inv.items : []).some((i) => i &&
        (i.rowId === id || (Array.isArray(i.travellers) &&
          i.travellers.some((t) => t && t.ref === id))));
    return !on && now - (Date.parse(p.at) || 0) > GRACE_MS;
  }
  return inv ? inv.status === "cancelled"
    : now - (Date.parse(p.at) || 0) > GRACE_MS;
}

/**
 * The links a record keeps, one per hold: on a sheet row its invoice
 * link or its Posting Center posting; on a saved-list record each invoice
 * link and each booking tag. `keys` are the services a hold is for.
 */
function linksOf(id, d) {
  if (isList(id)) {
    return (Array.isArray(d.posted) ? d.posted : [])
      .filter((p) => p && (text(p.invoice) || text(p.booking)))
      .map((p) => ({ id, entry: p,
        kind: p.via === "invoice" ? "invoice" : "booking",
        invoice: text(p.invoice, 80), booking: text(p.booking, 80),
        // A booking tag with no service holds none: it stands in nobody's
        // way, and only its own booking's invoice takes it over.
        keys: p.via !== "invoice" && !holdKeyOf(p) ? [] : [holdKeyOf(p)],
        reserved: p.via === "invoice" && !!p.reserved, at: text(p.at, 40),
        partyName: text(p.partyName) }));
  }
  const p = d.posting;
  if (!p || !text(p.invoice)) return [];
  const editor = p.via === "invoice";
  const keys = Array.isArray(p.serviceKeys) && p.serviceKeys.length
    ? p.serviceKeys.map((k) => text(k, 20))
    : [text(p.serviceKey, 20) || serviceKeyOf(d.service)];
  return [{ id, entry: p, kind: editor ? "invoice" : "posting",
    invoice: text(p.invoice, 80), booking: "", keys,
    reserved: editor && !!p.reserved, at: text(p.at, 40),
    partyName: text(p.partyName) ||
      text(p.account === "customer" ? d.customer : d.agentName) }];
}

/**
 * Which of [links] still hold. A Posting Center posting holds until it
 * is reversed there (owner decision D4); an invoice link until its
 * invoice is cancelled, deleted or never saved (dead() above); a booking
 * tag while its booking stands. Marks a booking tag `own` when it is the
 * booking of invoice [number] ([booking] is the invoice's booking when
 * the caller knows it). Reads the invoices, approvals and bookings named,
 * together.
 */
async function resolve(db, rd, links, { number = "", booking = "",
  now = Date.now() } = {}) {
  if (!links.length) return links;
  const editor = links.filter((l) => l.kind === "invoice");
  const tags = links.filter((l) => l.kind === "booking" && l.booking);
  const ids = [...new Set(tags.map((l) => l.booking))];
  const [invoices, held, bookingSnaps] = await Promise.all([
    invoicesByNumber(db, editor.map((l) => l.invoice), rd),
    openApprovals(db, editor.filter((l) => l.reserved).map((l) => l.invoice),
      rd),
    rd.getAll(ids.map((b) => db.collection("confirmedBookings").doc(b)))]);
  const bookings = new Map();
  bookingSnaps.forEach((s, i) => {
    if (s.exists) bookings.set(ids[i], s.data() || {});
  });
  for (const l of links) {
    if (l.kind === "posting") {
      l.live = true;
    } else if (l.kind === "invoice") {
      const inv = invoices.get(l.invoice) || null;
      l.live = !dead(inv, l.entry, l.id, held, now);
      l.why = l.reserved ? "Discount not approved" : "Invoice cancelled";
      if (inv) {
        l.partyName = text(inv.agencyName || inv.customerName) || l.partyName;
      }
    } else {
      const b = bookings.get(l.booking) || null;
      l.live = !!b && String(b.stage || "") !== "cancelled";
      l.why = "Booking cancelled";
      l.own = (!!number && (l.invoice === number ||
        (!!b && text(b.invoiceNumber, 80) === number))) ||
        (!!booking && l.booking === booking);
      if (b) l.partyName = text(b.customerName) || l.partyName;
    }
  }
  return links;
}

/**
 * The other records of the people [recs] ({id, passport, rawPassport}),
 * found by passport, 30 a query, all at once. [skip]: record ids left out.
 */
async function sameRecords(db, rd, recs, skip) {
  const want = [...new Set(recs.flatMap((r) => [r.passport, r.rawPassport])
    .filter(Boolean))];
  if (!want.length) return [];
  const qs = await Promise.all(chunks(want).flatMap((c) => [
    rd.get(db.collection("postingRows").where("fields.passportNumber", "in", c)),
    rd.get(db.collection("accountTravellers").where("passportNumber", "in", c))]));
  const out = new Map();
  qs.forEach((q, i) => {
    for (const s of q.docs) {
      const id = `${i % 2 ? "list" : "row"}:${s.id}`;
      if (!skip.has(id) && !out.has(id)) out.set(id, { id, d: s.data() || {} });
    }
  });
  return [...out.values()];
}

/**
 * The holds of other records of the same people (D1) that could stand
 * in the way of [recs] ({id, d, passport, keys}) on invoice [number]:
 * the same passport, for one of the same services, on another invoice
 * or booking. Not yet resolved.
 */
async function personCandidates(db, rd, recs, number) {
  const people = new Map();
  for (const r of recs) {
    if (!r.passport) continue;
    people.set(r.passport, [...(people.get(r.passport) || []), r]);
  }
  if (!people.size) return [];
  const others = await sameRecords(db, rd, recs,
    new Set(recs.map((r) => r.id)));
  const out = [];
  for (const o of others) {
    const mine = people.get(personOf(o.id, o.d).passport);
    if (!mine) continue;
    if (!isList(o.id) && (o.d.state === "failed" || o.d.state === "rejected")) {
      continue;
    }
    for (const l of linksOf(o.id, o.d)) {
      if (l.kind !== "booking" && number && l.invoice === number) continue;
      const rec = mine.find((r) => l.keys.some((k) => r.keys.includes(k)));
      if (rec) out.push({ rec, l, same: false });
    }
  }
  return out;
}

/** A row freed: back to the agent it had before the link. */
function freeRow(FieldValue, p, reason, who = null) {
  return { posting: FieldValue.delete(), customer: FieldValue.delete(),
    agentId: p.prevAgentId || "", agentName: p.prevAgentName || "",
    reversals: FieldValue.arrayUnion({ invoice: p.invoice || "",
      by: who ? who.by : p.by || "", byName: who ? who.byName : p.byName || "",
      at: new Date().toISOString(), reason }) };
}

/** What a saved-list record keeps of a link it lost. */
const releasedEntry = (p, reason, who, at) => ({
  invoice: text(p.invoice, 80), booking: text(p.booking, 80),
  service: text(p.service, 40),
  serviceKey: text(p.serviceKey, 20) || serviceKeyOf(p.service),
  via: p.via === "invoice" ? "invoice" : "booking",
  linkedBy: text(p.by, 120), linkedAt: text(p.at, 40),
  by: who ? who.by : text(p.by, 120),
  byName: who ? who.byName : text(p.byName || p.by, 120), at, reason });

/**
 * A saved-list record's update that drops the entries [gone]
 * ({entry, why}, entries of [d].posted itself) into its `released`
 * history. `invoiceNumbers` is rebuilt from what is left, so a number
 * kept after an earlier release is cleared too.
 */
function listRelease(d, gone, at, who = null) {
  const drop = new Set(gone.map((g) => g.entry));
  const posted = (Array.isArray(d.posted) ? d.posted : [])
    .filter((p) => !drop.has(p));
  return { posted,
    invoiceLinked: posted.some((p) => p.via === "invoice"),
    invoiceNumbers: [...new Set(posted
      .filter((p) => p.via === "invoice" && text(p.invoice))
      .map((p) => p.invoice))],
    released: [...(Array.isArray(d.released) ? d.released : []),
      ...gone.map((g) => releasedEntry(g.entry, g.why, who, at))] };
}

/**
 * Frees the links [byRecord] (record id -> links) if they are still what
 * was read: same invoice, same time. Another user's newer link is left
 * alone. One transaction for up to 400 records, re-read together.
 */
async function freeIfUnchanged(db, FieldValue, byRecord) {
  const same = (p, l) => !!p && p.via === "invoice" &&
    text(p.invoice, 80) === l.invoice && text(p.at, 40) === l.at;
  const counts = await Promise.all(chunks([...byRecord], 400).map((part) =>
    db.runTransaction(async (tx) => {
      const refs = part.map(([id]) => recordRef(db, id));
      const snaps = await txReader(tx).getAll(refs);
      const at = new Date().toISOString();
      let freed = 0;
      snaps.forEach((snap, i) => {
        if (!snap.exists) return;
        const [id, gone] = part[i];
        const d = snap.data() || {};
        if (!isList(id)) {
          const p = d.posting || null;
          if (!same(p, gone[0])) return;
          tx.update(refs[i], freeRow(FieldValue, p, gone[0].why));
          freed++;
          return;
        }
        const still = [];
        for (const p of Array.isArray(d.posted) ? d.posted : []) {
          const l = gone.find((g) => same(p, g));
          if (l) still.push({ entry: p, why: l.why });
        }
        if (!still.length) return;
        tx.update(refs[i], listRelease(d, still, at));
        freed += still.length;
      });
      return freed;
    })));
  return counts.reduce((a, b) => a + b, 0);
}

/**
 * Frees every traveller held by an invoice that is cancelled, deleted
 * or was never saved. A link made in the last few minutes is left: its
 * invoice may be being saved right now. Each free re-reads the record
 * in its own transaction first.
 */
async function releaseStale(db, FieldValue, now = Date.now()) {
  const [rows, listed] = await Promise.all([
    db.collection("postingRows").where("posting.via", "==", "invoice").get(),
    db.collection("accountTravellers").where("invoiceLinked", "==", true).get()]);
  const links = [];
  for (const d of rows.docs) links.push(...linksOf(`row:${d.id}`, d.data() || {}));
  for (const d of listed.docs) {
    links.push(...linksOf(`list:${d.id}`, d.data() || {}));
  }
  const old = links.filter((l) => l.kind === "invoice" &&
    now - (Date.parse(l.at) || 0) > GRACE_MS);
  if (!old.length) return 0;
  await resolve(db, plainReader(), old, { now });
  const byRecord = new Map();
  for (const l of old.filter((x) => !x.live)) {
    byRecord.set(l.id, [...(byRecord.get(l.id) || []), l]);
  }
  return byRecord.size ? freeIfUnchanged(db, FieldValue, byRecord) : 0;
}

/** What the picker is shown of one imported row. */
function publicRow(id, r) {
  const f = r.fields || {};
  const s = sp.serviceOf(r.service);
  const item = sp.invoiceItem(r.service, r);
  return { id: `row:${id}`, source: "sheet", service: r.service,
    serviceLabel: s.label, name: text(f.name), passport: text(f.passportNumber, 40),
    nationality: text(f.nationality, 40),
    type: text(f.visaType || f.sector || f.hotel || f.route || f.package, 80),
    batch: text(r.source || r.batch, 80), importedAt: text(r.importedAt, 30),
    account: text(r.agentName), note: text(f.note, 200),
    status: r.state && r.state !== "imported" ? "Needs checking"
      : r.agentId ? "Agent linked" : "Unallocated",
    salePkr: Number(f.salePkr) || 0, title: item.title,
    details: item.details };
}

/**
 * What an older console's invoice picker offers, read from the register
 * itself: every record no invoice, booking or posting holds, in the
 * picker's own shape, with the register's status word. [lines]: the
 * register (buildRegister) of [rows] and [listed], the records the login
 * may pick from, each with its id. [browsed]: the refs it sees when
 * browsing; of anyone else's traveller no more shows than the register
 * shows.
 */
function eligible({ lines = [], rows = [], listed = [], browsed = null }) {
  // eslint-disable-next-line global-require
  const { HOLDING } = require("./traveller-register.js");
  const stateOf = new Map();
  const held = new Set();
  for (const t of lines) {
    for (const r of t.records || []) {
      if (!r.ref) continue;
      if (HOLDING.includes(r.state)) held.add(r.ref);
      else if (!stateOf.has(r.ref)) stateOf.set(r.ref, r.state);
    }
  }
  const free = (ref) => stateOf.has(ref) && !held.has(ref);
  const out = [];
  for (const r of rows) {
    const ref = `row:${r.id}`;
    if (!free(ref) || !sp.serviceOf(r.service)) continue;
    if (r.state === "failed" || r.state === "rejected") continue;
    // A Posting Center posting holds until it is reversed there (D4).
    if (r.posting && r.posting.invoice && r.posting.via !== "invoice") continue;
    if (!text((r.fields || {}).name)) continue;
    out.push({ ...publicRow(r.id, r), status: stateOf.get(ref) });
  }
  for (const t of listed) {
    const ref = `list:${t.id}`;
    if (!free(ref) || !text(t.name)) continue;
    out.push({ id: ref, source: "list", service: "",
      serviceLabel: "Saved list", name: text(t.name),
      passport: text(t.passportNumber, 40),
      nationality: browsed && !browsed.has(ref) ? ""
        : text(t.nationality, 40),
      type: "", batch: text(t.source, 80), importedAt: text(t.addedAt, 30),
      account: text(t.accountName), note: "", status: stateOf.get(ref),
      salePkr: 0, title: "", details: [] });
  }
  return out.sort((a, b) => a.name.localeCompare(b.name));
}

/**
 * Makes the records of [v.lines] ({ref, serviceKey, amountPkr}; from an
 * older console [v.ids] and [v.amounts]) the travellers of invoice
 * [v.number], and frees the ones it held before that are no longer on
 * it. One transaction: a record another invoice took in the meantime,
 * or the same person on another live invoice for the same service,
 * refuses the whole request and nothing is written. A booking's tag is
 * taken over by that booking's own invoice ([v.booking] names it when
 * the invoice is not linked to the booking yet). [v.allow] ({reason}):
 * Accounts lets the same person stand on two invoices for one service;
 * the reason is kept on the link.
 */
async function link(db, FieldValue, v) {
  const number = text(v.number, 80);
  if (!number) return { status: 400, error: "The invoice has no number." };
  const own = serviceKeyOf(v.service);
  const given = Array.isArray(v.lines) && v.lines.length ? v.lines
    : (Array.isArray(v.ids) ? v.ids : []).map((id) => ({ ref: id,
      amountPkr: (v.amounts || {})[text(id, 80)] }));
  const want = new Map();
  for (const l of given) {
    const ref = text(l && l.ref, 80);
    if (!ref) continue;
    const key = text(l.serviceKey, 30) ? serviceKeyOf(l.serviceKey) : own;
    const w = want.get(ref) || { keys: [], amountPkr: 0 };
    if (!w.keys.includes(key)) w.keys.push(key);
    w.amountPkr = Math.round((w.amountPkr + (Number(l.amountPkr) || 0)) * 100)
      / 100;
    want.set(ref, w);
  }
  if (want.size > MAX_REFS) {
    return { status: 400, error: `One invoice can link at most ${MAX_REFS} ` +
      `travellers; this one has ${want.size}. Split it into two invoices.` };
  }
  const ids = [...want.keys()];
  const at = new Date().toISOString();
  const now = Date.now();
  const b2b = v.partyType === "b2b";
  const reserved = v.kind !== "invoice";
  const partyName = text(b2b ? v.agentName || v.customerName : v.customerName);
  const who = { by: text(v.by, 120), byName: text(v.byName || v.by, 120) };
  const allow = v.allow && text(v.allow.reason, 300).length >= 4
    ? { reason: text(v.allow.reason, 300), by: who.by, at } : null;
  return db.runTransaction(async (tx) => {
    const rd = txReader(tx);
    const [snaps, heldRows, heldList] = await Promise.all([
      rd.getAll(ids.map((id) => recordRef(db, id))),
      rd.get(db.collection("postingRows").where("posting.invoice", "==", number)),
      rd.get(db.collection("accountTravellers")
        .where("invoiceNumbers", "array-contains", number))]);
    const taken = [];
    const recs = [];
    snaps.forEach((s, i) => {
      const id = ids[i];
      const d = s.exists ? s.data() || {} : null;
      if (!d) {
        taken.push({ id, name: id, service: "", invoice: "", partyName: "",
          reason: "no longer exists", samePerson: false });
        return;
      }
      const person = personOf(id, d);
      if (!isList(id) && (d.state === "failed" || d.state === "rejected")) {
        taken.push({ id, name: person.name, service: "", invoice: "",
          partyName: "", reason: "was set aside", samePerson: false });
        return;
      }
      // A sheet row with no service named is taken for its own service.
      const keys = want.get(id).keys.map((k) => (k || isList(id) ? k
        : serviceKeyOf(d.service)));
      recs.push({ id, d, ref: recordRef(db, id), ...person, keys,
        amountPkr: want.get(id).amountPkr });
    });
    const freeOn = new Map();
    const takeOver = new Map();
    const over = new Map();
    const add = (m, k, x) => m.set(k, [...(m.get(k) || []), x]);
    // One passport twice on this invoice for one service (two records of
    // one person: two visa-type spellings, a sheet row and a list entry)
    // is refused like a second invoice, unless Accounts allows it. Two
    // records the invoice already held as saved stay as they were.
    const onThis = (r, k) => (isList(r.id)
      ? (Array.isArray(r.d.posted) ? r.d.posted : []).some((p) =>
        p && p.via === "invoice" && p.invoice === number &&
        (text(p.serviceKey, 20) || serviceKeyOf(p.service)) === k)
      : !!(r.d.posting && r.d.posting.invoice === number));
    const firstOf = new Map();
    for (const r of recs) {
      if (!r.passport) continue;
      for (const k of r.keys) {
        const first = firstOf.get(`${r.passport}|${k}`);
        if (!first) {
          firstOf.set(`${r.passport}|${k}`, r);
          continue;
        }
        if (onThis(first, k) && onThis(r, k)) continue;
        if (allow) {
          add(over, r.id, number);
          continue;
        }
        taken.push({ id: r.id, name: r.name, service: labelOf(k),
          invoice: "", booking: "", partyName: "", samePerson: true,
          reason: `is on this invoice twice for ${labelOf(k)} (two ` +
            `records of passport ${r.passport})` });
      }
    }
    // What holds each record now: a sheet row holds one invoice whatever
    // the service; a saved-list record one per service. A booking tag is
    // looked at whatever its service: the booking's own invoice takes it.
    const cands = [];
    for (const r of recs) {
      for (const l of linksOf(r.id, r.d)) {
        if (l.kind !== "booking" && l.invoice === number) continue;
        const overlap = !isList(r.id) || l.keys.some((k) => r.keys.includes(k));
        if (!overlap && l.kind !== "booking") continue;
        cands.push({ rec: r, l, same: true, overlap });
      }
    }
    cands.push(...await personCandidates(db, rd, recs, number));
    await resolve(db, rd, cands.map((c) => c.l), { number,
      booking: text(v.booking, 80), now });
    for (const c of cands) {
      const { l } = c;
      if (!l.live) {
        // Held by a cancelled invoice or booking: freed by this save.
        if (c.same && c.overlap !== false) add(freeOn, c.rec.id, l);
        continue;
      }
      if (l.kind === "booking" && l.own) {
        if (c.same) add(takeOver, c.rec.id, l);
        continue;
      }
      // A tag for another service, or for none: no clash.
      if (c.overlap === false) continue;
      // Accounts may let one person stand twice for one service; one
      // sheet row is never on two invoices.
      if (allow && (isList(c.rec.id) || !c.same)) {
        add(over, c.rec.id, l.invoice || `booking ${l.booking}`);
        continue;
      }
      const k = l.keys.find((x) => c.rec.keys.includes(x));
      taken.push({ id: c.rec.id, name: c.rec.name,
        service: labelOf(k === undefined ? l.keys[0] : k),
        invoice: l.invoice, booking: l.booking, partyName: l.partyName,
        reason: "", samePerson: !c.same });
    }
    if (taken.length) {
      const seen = new Set();
      return { status: 409, taken: taken.filter((t) => {
        const k = `${t.id}|${t.invoice}|${t.booking || ""}`;
        if (seen.has(k)) return false;
        seen.add(k);
        return true;
      }) };
    }
    const allowedOf = (id) => (over.has(id)
      ? { allowed: { ...allow, over: [...new Set(over.get(id))] } } : {});
    for (const r of recs) {
      const gone = freeOn.get(r.id) || [];
      if (isList(r.id)) {
        const tags = takeOver.get(r.id) || [];
        const drop = new Set([...gone, ...tags].map((l) => l.entry));
        const posted = Array.isArray(r.d.posted) ? r.d.posted : [];
        const mine = posted.filter((p) => p.via === "invoice" &&
          p.invoice === number);
        const keyOfEntry = (p) => text(p.serviceKey, 20) ||
          serviceKeyOf(p.service);
        const next = [
          ...posted.filter((p) => !drop.has(p) && !mine.includes(p)),
          ...r.keys.map((k) => {
            const old = mine.find((p) => keyOfEntry(p) === k);
            const tag = tags.find((t) => t.keys.includes(k)) ||
              tags.find((t) => !t.keys.length);
            return { booking: tag ? tag.booking : text((old || {}).booking, 80),
              componentId: text(((tag || {}).entry || old || {}).componentId,
                60),
              service: k === own ? text(v.service, 40) : labelOf(k),
              serviceKey: k, invoice: number, via: "invoice", reserved,
              partyName, by: who.by,
              at: old && (!old.reserved || reserved) ? old.at : at,
              ...allowedOf(r.id) };
          })];
        tx.update(r.ref, { posted: next, invoiceLinked: true,
          invoiceNumbers: [...new Set(next
            .filter((p) => p.via === "invoice" && text(p.invoice))
            .map((p) => p.invoice))],
          ...(gone.length ? { released: [
            ...(Array.isArray(r.d.released) ? r.d.released : []),
            ...gone.map((l) => releasedEntry(l.entry, l.why, null, at))] }
            : {}) });
        continue;
      }
      const cur = r.d.posting || null;
      const old = cur && cur.invoice === number ? cur : null;
      // A row a cancelled invoice still held: that link ends here, kept
      // in its history, and the row starts from the agent it had then.
      const prev = old || (gone[0] ? gone[0].entry : null);
      const prevAgentId = prev ? prev.prevAgentId || "" : r.d.agentId || "";
      const prevAgentName = prev ? prev.prevAgentName || ""
        : r.d.agentName || "";
      const posting = { invoice: number, via: "invoice", reserved,
        account: b2b ? "agent" : "customer", ref: "",
        amountPkr: r.amountPkr, serviceKey: r.keys[0],
        ...(r.keys.length > 1 ? { serviceKeys: r.keys } : {}),
        partyName, by: who.by, byName: who.byName,
        // A reservation that becomes the invoice's own starts afresh.
        at: old && (!old.reserved || reserved) ? old.at : at,
        prevAgentId, prevAgentName, ...allowedOf(r.id) };
      const upd = { posting };
      if (gone[0]) {
        const p = gone[0].entry;
        upd.reversals = [...(Array.isArray(r.d.reversals) ? r.d.reversals : []),
          { invoice: p.invoice || "", by: p.by || "", byName: p.byName || "",
            at, reason: gone[0].why }];
        upd.agentId = prevAgentId;
        upd.agentName = prevAgentName;
      }
      if (b2b && v.agentId) {
        upd.agentId = text(v.agentId, 80);
        upd.agentName = text(v.agentName);
        upd.customer = FieldValue.delete();
      } else {
        upd.customer = text(v.customerName);
      }
      tx.update(r.ref, upd);
    }
    // Taken off this invoice since it was last saved: free again.
    const keepRows = new Set(ids.filter((i) => !isList(i))
      .map((i) => i.replace(/^row:/, "")));
    for (const h of heldRows.docs) {
      if (keepRows.has(h.id)) continue;
      const p = (h.data() || {}).posting || {};
      if (p.via === "invoice") {
        tx.update(h.ref, freeRow(FieldValue, p, "Taken off the invoice", who));
      }
    }
    for (const h of heldList.docs) {
      if (want.has(`list:${h.id}`)) continue;
      const d = h.data() || {};
      const gone = (Array.isArray(d.posted) ? d.posted : [])
        .filter((p) => p.via === "invoice" && p.invoice === number)
        .map((entry) => ({ entry, why: "Taken off the invoice" }));
      tx.update(h.ref, listRelease(d, gone, at, who));
    }
    return { status: 200, linked: ids.length };
  });
}

/**
 * Frees at once every traveller cancelled or deleted invoice [number]
 * still holds, keeping [reason] on each. An invoice posted from Posting
 * Center is reversed there instead (owner decision D4); an invoice that
 * still stands is refused, so nothing live is ever freed here.
 */
async function releaseInvoice(db, FieldValue, { number: n, reason, by,
  byName }) {
  const number = text(n, 80);
  if (!number) return { status: 400, error: "The invoice has no number." };
  const who = { by: text(by, 120), byName: text(byName || by, 120) };
  return db.runTransaction(async (tx) => {
    const rd = txReader(tx);
    const [invoices, rows, listed] = await Promise.all([
      invoicesByNumber(db, [number], rd),
      rd.get(db.collection("postingRows").where("posting.invoice", "==", number)),
      rd.get(db.collection("accountTravellers")
        .where("invoiceNumbers", "array-contains", number))]);
    const inv = invoices.get(number) || null;
    if ((inv && text(inv.postingRef)) || rows.docs.some((d) =>
      ((d.data() || {}).posting || {}).via !== "invoice")) {
      return { status: 400, error: `${number} was posted from Posting ` +
        "Center. Reverse it there (Posting Center, Reverse posting); its " +
        "travellers are freed with the reversal." };
    }
    if (inv && inv.status !== "cancelled") {
      return { status: 400, error: `${number} is not cancelled. Cancel ` +
        "the invoice first; its travellers are then freed." };
    }
    const why = text(reason, 300) ||
      (inv ? "Invoice cancelled" : "Invoice deleted");
    const at = new Date().toISOString();
    let freed = 0;
    for (const d of rows.docs) {
      tx.update(d.ref, freeRow(FieldValue, (d.data() || {}).posting || {},
        why, who));
      freed++;
    }
    for (const s of listed.docs) {
      const d = s.data() || {};
      const gone = (Array.isArray(d.posted) ? d.posted : [])
        .filter((p) => p.via === "invoice" && p.invoice === number)
        .map((entry) => ({ entry, why }));
      tx.update(s.ref, listRelease(d, gone, at, who));
      if (gone.length) freed++;
    }
    return { status: 200, freed };
  });
}

/**
 * Tags saved-list travellers [ids] to booking [booking] (its document
 * [bookingDoc]) for [service] (owner decision D3): held for that service
 * until the booking's own invoice takes them or the booking is
 * cancelled. One transaction; a traveller another booking or invoice
 * holds for the same service refuses the whole request and nothing is
 * written. [sees] hides another department's traveller, which is
 * skipped as before.
 */
async function tagBooking(db, { ids, booking, bookingDoc, componentId,
  service, sees, by }) {
  // Added to the booking itself (no component, "Traveller list"): no
  // service is named, so the tag holds none and refuses nobody; the
  // booking's own invoice still takes the traveller over (owner
  // decision D3).
  const named = serviceKeyOf(service);
  const key = !text(componentId, 60) && (!named || named === "other")
    ? "" : named;
  const invoice = text((bookingDoc || {}).invoiceNumber, 80);
  const at = new Date().toISOString();
  return db.runTransaction(async (tx) => {
    const rd = txReader(tx);
    const snaps = await rd.getAll(ids.map((id) =>
      db.collection("accountTravellers").doc(id)));
    const recs = [];
    for (const [i, s] of snaps.entries()) {
      if (!s.exists) continue;
      const d = s.data() || {};
      // eslint-disable-next-line no-await-in-loop
      if (!(await sees(d))) continue;
      const id = `list:${ids[i]}`;
      recs.push({ id, d, ref: recordRef(db, id), ...personOf(id, d),
        keys: [key] });
    }
    // This booking's own tags and its own invoice never stand in its way.
    const theirs = (l) => (l.kind === "booking" ? l.booking === booking
      : !!invoice && l.invoice === invoice);
    const cands = [];
    for (const r of recs) {
      for (const l of linksOf(r.id, r.d)) {
        if (!key || theirs(l) || !l.keys.includes(key)) continue;
        cands.push({ rec: r, l, same: true });
      }
    }
    for (const c of key ? await personCandidates(db, rd, recs, invoice) : []) {
      if (!theirs(c.l)) cands.push(c);
    }
    await resolve(db, rd, cands.map((c) => c.l), { number: invoice,
      now: Date.now() });
    const taken = [];
    const gone = new Map();
    for (const c of cands) {
      if (!c.l.live) {
        if (c.same) gone.set(c.rec.id, [...(gone.get(c.rec.id) || []), c.l]);
        continue;
      }
      taken.push({ id: c.rec.id, name: c.rec.name, service: labelOf(key),
        invoice: c.l.invoice, booking: c.l.booking,
        partyName: c.l.partyName, reason: "", samePerson: !c.same });
    }
    if (taken.length) return { status: 409, taken };
    for (const r of recs) {
      const posted = Array.isArray(r.d.posted) ? r.d.posted : [];
      const tagged = posted.some((p) => p.booking === booking &&
        text(p.componentId, 60) === componentId);
      const dead = gone.get(r.id) || [];
      if (tagged && !dead.length) continue;
      const upd = dead.length ? listRelease(r.d, dead.map((l) =>
        ({ entry: l.entry, why: l.why })), at) : { posted };
      if (!tagged) {
        upd.posted = [...upd.posted, { booking, componentId, service,
          serviceKey: key, invoice, via: "booking", by, at }];
      }
      tx.update(r.ref, upd);
    }
    return { status: 200, posted: recs.length, invoice };
  });
}

/**
 * The live holds other records of the same people keep, for the rows a
 * Posting Center posting is about to take (owner decision D1): row id
 * -> {name, invoice, booking, partyName, service}. [rows]: {id, row}
 * (the stored row); read inside the posting's transaction [tx], nothing
 * written.
 */
async function personHolds(tx, db, rows) {
  const rd = txReader(tx);
  const recs = rows.map(({ id, row }) => ({ id: `row:${id}`, rowId: id,
    d: row, ...personOf(`row:${id}`, row), keys: [serviceKeyOf(row.service)] }));
  const cands = await personCandidates(db, rd, recs, "");
  await resolve(db, rd, cands.map((c) => c.l), { now: Date.now() });
  const out = new Map();
  for (const c of cands) {
    if (!c.l.live || out.has(c.rec.rowId)) continue;
    out.set(c.rec.rowId, { name: c.rec.name, invoice: c.l.invoice,
      booking: c.l.booking, partyName: c.l.partyName,
      service: labelOf(c.rec.keys[0]) });
  }
  // One passport twice in this posting for one service (two visa-type
  // spellings): the first row is posted, the others are named and left.
  const first = new Map();
  for (const r of recs) {
    if (!r.passport || out.has(r.rowId)) continue;
    const k = `${r.passport}|${r.keys[0]}`;
    const was = first.get(k);
    if (!was) {
      first.set(k, r);
      continue;
    }
    out.set(r.rowId, { name: r.name, invoice: "", booking: "", partyName: "",
      service: labelOf(r.keys[0]), own: true,
      reason: `is in this posting twice for ${labelOf(r.keys[0])} ` +
        `(passport ${r.passport}); only line ${was.d.line || "?"} is posted` });
  }
  return out;
}

/** "Ali Raza is already on MF-INV-1 for Al Noor Travels (Visa)". */
function heldWords(t) {
  if (!t.invoice && !t.booking) return `${t.name} ${t.reason}`;
  const where = t.invoice
    ? `${t.invoice}${t.booking ? ` (booking ${t.booking})` : ""}`
    : `booking ${t.booking}`;
  return `${t.name} is already on ${where}` +
    `${t.partyName ? ` for ${t.partyName}` : ""}` +
    `${t.service ? ` (${t.service})` : ""}`;
}

module.exports = { eligible, link, releaseStale, releaseInvoice, tagBooking,
  personHolds, heldWords, invoiceByNumber, invoicesByNumber, publicRow, dead,
  linksOf, GRACE_MS, MAX_REFS };
