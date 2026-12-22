/**
 * Imported travellers picked straight into an invoice.
 *
 * The pool is the rows of the imported sheets (`postingRows`) that no
 * invoice holds yet, and the saved traveller lists (`accountTravellers`)
 * posted nowhere. Saving the invoice links the same records to it: no
 * traveller is copied or imported again. A link made through an invoice
 * is released when that invoice is cancelled or was never saved.
 */
"use strict";

const sp = require("./service-posting.js");

const GRACE_MS = 3 * 60 * 1000;
const text = (v, n = 120) => String(v == null ? "" : v).trim().slice(0, n);

/** The invoice [number], or null; [get] reads plainly, or for a transaction. */
async function invoiceByNumber(db, number, get = (from) => from.get()) {
  if (!number) return null;
  const q = await get(db.collection("invoices")
    .where("number", "==", number).limit(1));
  if (!q.empty) return q.docs[0].data() || {};
  const d = await get(db.collection("invoices").doc(number));
  return d.exists ? d.data() || {} : null;
}

/** [list] in groups Firestore takes in one "in" question (30). */
const inGroups = (list) => Array.from(
  { length: Math.ceil(list.length / 30) },
  (_, n) => list.slice(n * 30, n * 30 + 30));

/** [invoiceByNumber] for many numbers, asked for 30 at a time. */
async function invoicesByNumber(db, numbers) {
  const wanted = [...new Set(numbers.filter(Boolean))];
  const out = new Map();
  await Promise.all(inGroups(wanted).map(async (some) => {
    const q = await db.collection("invoices").where("number", "in", some).get();
    for (const d of q.docs) {
      const inv = d.data() || {};
      if (!out.has(inv.number)) out.set(inv.number, inv);
    }
  }));
  await Promise.all(wanted.filter((n) => !out.has(n)).map(async (n) => {
    const d = await db.collection("invoices").doc(n).get();
    if (d.exists) out.set(n, d.data() || {});
  }));
  return out;
}

/**
 * True when a link to invoice [inv] no longer holds traveller [id].
 * A reserved link (the invoice waits for discount approval) holds while
 * the request is open, or once the saved invoice lists the traveller.
 */
function dead(inv, p, id, held, now) {
  if (p.reserved) {
    if (held.has(p.invoice)) return false;
    const on = inv && inv.status !== "cancelled" &&
      (Array.isArray(inv.items) ? inv.items : [])
        .some((i) => i && i.rowId === id);
    return !on && now - (Date.parse(p.at) || 0) > GRACE_MS;
  }
  return inv ? inv.status === "cancelled"
    : now - (Date.parse(p.at) || 0) > GRACE_MS;
}

/** Frees every traveller held by an invoice that is cancelled or gone. */
async function releaseStale(db, FieldValue, now = Date.now()) {
  const [rows, listed] = await Promise.all([
    db.collection("postingRows").where("posting.via", "==", "invoice").get(),
    db.collection("accountTravellers").where("invoiceLinked", "==", true).get(),
  ]);
  if (rows.empty && listed.empty) return 0;
  const cache = new Map();
  const inv = async (n) => {
    if (!cache.has(n)) cache.set(n, await invoiceByNumber(db, n));
    return cache.get(n);
  };
  // Invoice numbers with a discount request still open or approved.
  const held = new Set();
  const reserved = rows.docs.some((d) =>
    ((d.data() || {}).posting || {}).reserved) || listed.docs.some((d) =>
    ((d.data() || {}).posted || []).some((p) => p.reserved));
  if (reserved) {
    const asks = await db.collection("approvals")
      .where("status", "in", ["pending", "approved"]).get();
    for (const a of asks.docs) held.add(String((a.data() || {}).number || ""));
  }
  let freed = 0;
  for (const d of rows.docs) {
    const p = (d.data() || {}).posting || {};
    // eslint-disable-next-line no-await-in-loop
    if (!dead(await inv(p.invoice), p, `row:${d.id}`, held, now)) continue;
    // eslint-disable-next-line no-await-in-loop
    await d.ref.update(freeRow(FieldValue, p,
      p.reserved ? "Discount not approved" : "Invoice cancelled"));
    freed++;
  }
  for (const d of listed.docs) {
    const posted = Array.isArray((d.data() || {}).posted)
      ? d.data().posted : [];
    const keep = [];
    for (const p of posted) {
      if (p.via === "invoice" &&
          // eslint-disable-next-line no-await-in-loop
          dead(await inv(p.invoice), p, `list:${d.id}`, held, now)) {
        freed++;
      } else {
        keep.push(p);
      }
    }
    if (keep.length !== posted.length) {
      // eslint-disable-next-line no-await-in-loop
      await d.ref.update({ posted: keep,
        invoiceLinked: keep.some((p) => p.via === "invoice") });
    }
  }
  return freed;
}

function freeRow(FieldValue, p, reason) {
  return { posting: FieldValue.delete(), customer: FieldValue.delete(),
    agentId: p.prevAgentId || "", agentName: p.prevAgentName || "",
    reversals: FieldValue.arrayUnion({ invoice: p.invoice || "",
      by: p.by || "", byName: p.byName || "",
      at: new Date().toISOString(), reason }) };
}

/** Why nothing but a person can tell the two apart. */
const noProof = (c) => (c.why === "twins"
  ? "and another traveller or row has that name too, with no passport number " +
    "to tell them apart" : "and there is no passport number to compare");
/**
 * The mark [c] of a traveller whose name is on an invoice already
 * ([sp.sameNameMark]), as the invoice form asks about it.
 */
const pickWords = (c) => `${sp.sameNameWords(c)}, ${noProof(c)}. Add only a ` +
  "different person: the same one would be charged twice.";
/** The same for a list, null when there is nothing to ask. */
const publicMark = (c) => (c ? { linkCheck: pickWords(c),
  linkInvoice: c.invoice, status: `Check: same name on ${c.invoice}` } : null);

/**
 * What the picker is shown of one imported row. [invoice] is the one its
 * mark names, for a row that has one.
 */
function publicRow(id, r, invoice) {
  const f = r.fields || {};
  const s = sp.serviceOf(r.service);
  // The price stands on the invoice line of the Posting Center; a line of
  // the invoice editor has a price of its own, and a quantity of one.
  const item = sp.invoiceItem(r.service,
    { ...r, pricedAt: null, pricing: null });
  const c = sp.sameNameMark(r);
  return { id: `row:${id}`, source: "sheet", service: r.service,
    serviceLabel: s.label, name: text(f.name), passport: text(f.passportNumber, 40),
    nationality: text(f.nationality, 40),
    type: text(f.visaType || f.sector || f.hotel || f.route || f.package, 80),
    batch: text(r.source || r.batch, 80), importedAt: text(r.importedAt, 30),
    account: text(r.agentName), note: text(f.note, 200),
    status: r.state && r.state !== "imported" ? "Needs checking"
      : r.agentId ? "Agent linked" : "Unallocated",
    salePkr: Number(f.salePkr) || 0, title: item.title,
    details: item.details, linkCheck: "", linkInvoice: "",
    // Only the Posting Center said so, and he was billed a second time from
    // here (22 Dec).
    ...publicMark(c && sp.stillBills(c, invoice, r) ? c : null) };
}

/** Every traveller no invoice holds, for [services] (all when empty). */
async function eligible(db, FieldValue, { services, sees }) {
  await releaseStale(db, FieldValue);
  const [rows, listed] = await Promise.all([
    db.collection("postingRows").get(),
    db.collection("accountTravellers").get()]);
  const out = [];
  const free = rows.docs.map((d) => ({ id: d.id, r: d.data() || {} }))
    .filter(({ r }) => sp.serviceOf(r.service) &&
      services.includes(r.service) && r.state !== "failed" &&
      r.state !== "rejected" && !(r.posting && r.posting.invoice) &&
      text((r.fields || {}).name));
  const marked = await invoicesByNumber(db, free.map(({ r }) =>
    (sp.sameNameMark(r) || {}).invoice));
  for (const { id, r } of free) {
    out.push(publicRow(id, r, marked.get((r.linkCheck || {}).invoice)));
  }
  for (const d of listed.docs) {
    const t = d.data() || {};
    if (Array.isArray(t.posted) && t.posted.length) continue;
    if (!text(t.name)) continue;
    // eslint-disable-next-line no-await-in-loop
    if (!(await sees(t))) continue;
    out.push({ id: `list:${d.id}`, source: "list", service: "",
      serviceLabel: "Saved list", name: text(t.name),
      passport: text(t.passportNumber, 40), nationality: text(t.nationality, 40),
      type: "", batch: text(t.source, 80), importedAt: text(t.addedAt, 30),
      account: text(t.accountName), note: "", status: "Saved",
      salePkr: 0, title: "", details: [], linkCheck: "", linkInvoice: "" });
  }
  return out.sort((a, b) => a.name.localeCompare(b.name));
}

const listOf = (v) => (Array.isArray(v) ? v : []);

/**
 * True when record [id], held by an invoice as [p] says, goes off it: his own
 * line stands on it as it is [stored], before this save, or he was only held
 * for it until now. Any other one was put there from the Traveller Register,
 * and his line does not say which record he is. Such a one was set free at
 * every second save, though his line stood, and billed again (22 Dec); the
 * sync that follows the save finds him by his passport and name.
 *
 * A [draft] that waits for approval is not saved: the invoice that is there
 * still bills whoever stands on it.
 */
function goesOff(p, id, stored, draft) {
  const onIt = listOf((stored || {}).items).some((i) => sp.stampedFor(i, id));
  return draft ? p.reserved === true && !onIt : p.reserved === true || onIt;
}

/**
 * Makes [ids] the travellers of invoice [number], and frees those whose line
 * was taken off it. One transaction: a traveller another invoice took in the
 * meantime refuses the whole request.
 *
 * One whose name is on an invoice already ([sp.sameNameMark]) is taken only
 * when somebody said that it is a different person: his id is in
 * [v.different]. The answer stays with his record, and the name of who gave
 * it.
 */
async function link(db, FieldValue, v) {
  await releaseStale(db, FieldValue);
  const number = text(v.number, 80);
  const idsIn = (list) => [...new Set((Array.isArray(list) ? list : [])
    .map((i) => text(i, 80)).filter(Boolean))].slice(0, 500);
  const ids = idsIn(v.ids);
  const different = new Set(idsIn(v.different));
  if (!number) return { status: 400, error: "The invoice has no number." };
  const refOf = (id) => (id.startsWith("list:")
    ? db.collection("accountTravellers").doc(id.slice(5))
    : db.collection("postingRows").doc(id.replace(/^row:/, "")));
  const [heldRows, heldList] = await Promise.all([
    db.collection("postingRows").where("posting.invoice", "==", number).get(),
    db.collection("accountTravellers")
      .where("invoiceNumbers", "array-contains", number).get()]);
  const at = new Date().toISOString();
  const b2b = v.partyType === "b2b";
  const draft = v.kind !== "invoice";
  return db.runTransaction(async (tx) => {
    const get = (from) => tx.get(from);
    const taken = [];
    const fresh = [];
    for (const id of ids) {
      const ref = refOf(id);
      // eslint-disable-next-line no-await-in-loop
      const snap = await tx.get(ref);
      const d = snap.data() || {};
      const list = id.startsWith("list:");
      const name = text(list ? d.name : (d.fields || {}).name) || id;
      const c = list ? null : sp.sameNameMark(d);
      const marked = !!c && sp.stillBills(c,
        // eslint-disable-next-line no-await-in-loop
        await invoiceByNumber(db, c.invoice, get), d);
      if (!snap.exists) {
        taken.push({ id, name, invoice: "", reason: "no longer exists" });
      } else if (list) {
        const other = listOf(d.posted).find((p) => p.invoice !== number);
        if (other) {
          taken.push({ id, name, invoice: other.invoice || other.booking || "" });
        }
      } else if (d.posting && d.posting.invoice &&
          d.posting.invoice !== number) {
        taken.push({ id, name, invoice: d.posting.invoice });
      } else if (d.state === "failed" || d.state === "rejected") {
        taken.push({ id, name, invoice: "", reason: "was set aside" });
      } else if (marked && !different.has(id)) {
        taken.push({ id, name, invoice: "", reason: "has the same name as a " +
          `traveller on ${c.invoice}${c.account ? ` (${c.account})` : ""}, ` +
          `${noProof(c)}. Pick the name again and say whether it is a ` +
          "different person",
        sameName: true, linkCheck: pickWords(c), linkInvoice: c.invoice });
      }
      fresh.push({ id, ref, d, list, said: marked ? c : null });
    }
    if (taken.length) return { status: 409, taken };

    const mine = (p) => !!p && p.via === "invoice" && p.invoice === number;
    const keep = new Set(ids.map((i) => i.replace(/^row:/, "")));
    const others = [...heldRows.docs.filter((h) => !keep.has(h.id)),
      ...heldList.docs.filter((h) => !keep.has(`list:${h.id}`))];
    const stored = others.length
      ? await invoiceByNumber(db, number, get) : null;
    /** Those of [docs] that go off the invoice, as they are now. */
    const leaving = async (docs, goes) => {
      const some = docs.filter((h) => goes(h.id, h.data() || {}));
      const now = await Promise.all(some.map((h) => tx.get(h.ref)));
      return some.map((h, n) => ({ ref: h.ref, d: now[n].data() || {} }))
        .filter(({ ref, d }) => goes(ref.id, d));
    };
    const off = await leaving(heldRows.docs, (id, { posting: p }) =>
      !keep.has(id) && mine(p) && goesOff(p, id, stored, draft));
    // Only the travellers of a saved list that were picked here say so
    // (`via`), and no sync looks after them.
    const offList = await leaving(heldList.docs, (id, { posted }) => {
      const p = listOf(posted).find(mine);
      return !keep.has(`list:${id}`) && !!p &&
        (!draft || goesOff(p, `list:${id}`, stored, draft));
    });
    for (const { id, ref, d, list, said } of fresh) {
      if (list) {
        const posted = listOf(d.posted).filter((p) => p.invoice !== number);
        posted.push({ booking: "", componentId: "",
          service: text(v.service, 40), invoice: number, via: "invoice",
          reserved: draft, by: v.by, at });
        tx.update(ref, { posted, invoiceLinked: true,
          invoiceNumbers: FieldValue.arrayUnion(number) });
        continue;
      }
      const old = d.posting && d.posting.invoice === number ? d.posting : null;
      const posting = { invoice: number, via: "invoice",
        reserved: draft, account: b2b ? "agent" : "customer",
        ref: "", amountPkr: Number((v.amounts || {})[id]) || 0,
        by: v.by, byName: v.byName || v.by,
        // A reservation that becomes the invoice's own starts afresh.
        at: old && (!old.reserved || draft) ? old.at : at,
        prevAgentId: old ? old.prevAgentId || "" : d.agentId || "",
        prevAgentName: old ? old.prevAgentName || "" : d.agentName || "" };
      tx.update(ref, { posting,
        // On an invoice now: whether it was another's traveller is said.
        ...(d.linkCheck ? { linkCheck: null } : {}),
        ...(said ? { history: sp.withHistory(d, { email: v.by,
          name: v.byName }, at, "A different person from the one on " +
          `${said.invoice}${said.account ? ` (${said.account})` : ""}`) } : {}),
        ...(b2b && v.agentId
          ? { agentId: text(v.agentId, 80), agentName: text(v.agentName),
            customer: FieldValue.delete() }
          : { customer: text(v.customerName) }) });
    }
    for (const { ref, d } of off) {
      tx.update(ref, freeRow(FieldValue, d.posting, "Taken off the invoice"));
    }
    for (const { ref, d } of offList) {
      const posted = listOf(d.posted).filter((p) => !mine(p));
      tx.update(ref, { posted,
        invoiceLinked: posted.some((p) => p.via === "invoice"),
        invoiceNumbers: FieldValue.arrayRemove(number) });
    }
    return { status: 200, linked: ids.length };
  });
}

module.exports = { eligible, link, releaseStale, invoiceByNumber,
  invoicesByNumber, inGroups, publicRow, publicMark };
