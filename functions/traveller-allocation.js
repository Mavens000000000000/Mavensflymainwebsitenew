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

async function invoiceByNumber(db, number) {
  if (!number) return null;
  const q = await db.collection("invoices")
    .where("number", "==", number).limit(1).get();
  if (!q.empty) return q.docs[0].data() || {};
  const d = await db.collection("invoices").doc(number).get();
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

/** What the picker is shown of one imported row. */
function publicRow(id, r) {
  const f = r.fields || {};
  const s = sp.serviceOf(r.service);
  // The price stands on the invoice line of the Posting Center; a line of
  // the invoice editor has a price of its own, and a quantity of one.
  const item = sp.invoiceItem(r.service,
    { ...r, pricedAt: null, pricing: null });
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

/** Every traveller no invoice holds, for [services] (all when empty). */
async function eligible(db, FieldValue, { services, sees }) {
  await releaseStale(db, FieldValue);
  const [rows, listed] = await Promise.all([
    db.collection("postingRows").get(),
    db.collection("accountTravellers").get()]);
  const out = [];
  for (const d of rows.docs) {
    const r = d.data() || {};
    if (!sp.serviceOf(r.service) || !services.includes(r.service)) continue;
    if (r.state === "failed" || r.state === "rejected") continue;
    if (r.posting && r.posting.invoice) continue;
    if (!text((r.fields || {}).name)) continue;
    out.push(publicRow(d.id, r));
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
      salePkr: 0, title: "", details: [] });
  }
  return out.sort((a, b) => a.name.localeCompare(b.name));
}

/**
 * Makes [ids] the travellers of invoice [number], and frees any it held
 * before that are no longer on it. One transaction: a traveller another
 * invoice took in the meantime refuses the whole request.
 */
async function link(db, FieldValue, v) {
  await releaseStale(db, FieldValue);
  const number = text(v.number, 80);
  const ids = [...new Set((Array.isArray(v.ids) ? v.ids : [])
    .map((i) => text(i, 80)).filter(Boolean))].slice(0, 500);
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
  return db.runTransaction(async (tx) => {
    const taken = [];
    const fresh = [];
    for (const id of ids) {
      const ref = refOf(id);
      // eslint-disable-next-line no-await-in-loop
      const snap = await tx.get(ref);
      const d = snap.data() || {};
      const list = id.startsWith("list:");
      const name = text(list ? d.name : (d.fields || {}).name) || id;
      if (!snap.exists) {
        taken.push({ id, name, invoice: "", reason: "no longer exists" });
      } else if (list) {
        const other = (Array.isArray(d.posted) ? d.posted : [])
          .find((p) => p.invoice !== number);
        if (other) {
          taken.push({ id, name, invoice: other.invoice || other.booking || "" });
        }
      } else if (d.posting && d.posting.invoice &&
          d.posting.invoice !== number) {
        taken.push({ id, name, invoice: d.posting.invoice });
      } else if (d.state === "failed" || d.state === "rejected") {
        taken.push({ id, name, invoice: "", reason: "was set aside" });
      }
      fresh.push({ id, ref, d, list });
    }
    if (taken.length) return { status: 409, taken };
    for (const { id, ref, d, list } of fresh) {
      if (list) {
        const posted = (Array.isArray(d.posted) ? d.posted : [])
          .filter((p) => p.invoice !== number);
        posted.push({ booking: "", componentId: "",
          service: text(v.service, 40), invoice: number, via: "invoice",
          reserved: v.kind !== "invoice", by: v.by, at });
        tx.update(ref, { posted, invoiceLinked: true,
          invoiceNumbers: FieldValue.arrayUnion(number) });
        continue;
      }
      const old = d.posting && d.posting.invoice === number ? d.posting : null;
      const posting = { invoice: number, via: "invoice",
        reserved: v.kind !== "invoice", account: b2b ? "agent" : "customer",
        ref: "", amountPkr: Number((v.amounts || {})[id]) || 0,
        by: v.by, byName: v.byName || v.by,
        // A reservation that becomes the invoice's own starts afresh.
        at: old && (!old.reserved || v.kind !== "invoice") ? old.at : at,
        prevAgentId: old ? old.prevAgentId || "" : d.agentId || "",
        prevAgentName: old ? old.prevAgentName || "" : d.agentName || "" };
      tx.update(ref, { posting,
        // On an invoice now: whether it was another's traveller is said.
        ...(d.linkCheck ? { linkCheck: null } : {}),
        ...(b2b && v.agentId
          ? { agentId: text(v.agentId, 80), agentName: text(v.agentName),
            customer: FieldValue.delete() }
          : { customer: text(v.customerName) }) });
    }
    const keep = new Set(ids.map((i) => i.replace(/^row:/, "")));
    for (const h of heldRows.docs) {
      if (keep.has(h.id)) continue;
      const p = (h.data() || {}).posting || {};
      if (p.via === "invoice") {
        tx.update(h.ref, freeRow(FieldValue, p, "Taken off the invoice"));
      }
    }
    for (const h of heldList.docs) {
      if (keep.has(`list:${h.id}`)) continue;
      const posted = (Array.isArray((h.data() || {}).posted)
        ? h.data().posted : [])
        .filter((p) => !(p.via === "invoice" && p.invoice === number));
      tx.update(h.ref, { posted,
        invoiceLinked: posted.some((p) => p.via === "invoice"),
        invoiceNumbers: FieldValue.arrayRemove(number) });
    }
    return { status: 200, linked: ids.length };
  });
}

module.exports = { eligible, link, releaseStale, invoiceByNumber,
  invoicesByNumber, inGroups, publicRow };
