/**
 * Every agent, customer and vendor sits under a sub-head of the Chart
 * of Accounts (owner decision 2026-12-14). A voucher posted to the
 * general control account ('ar' / 'ap') for a party is re-pointed to
 * that party's sub-head. Sub-head ids start with 'ar_' or 'ap_', so
 * every balance that asks "is this the receivable side?" still can.
 */

const DEFAULTS = {
  agent: { id: "ar_agents", name: "Receivable - Travel Agents",
    type: "asset", group: "Receivables", order: 5 },
  customer: { id: "ar_customers", name: "Receivable - Customers",
    type: "asset", group: "Receivables", order: 6 },
  vendor: { id: "ap_vendors", name: "Payable - Vendors",
    type: "liability", group: "Payables", order: 2 },
};
const sideOf = (party) => (party.type === "vendor" ? "ap" : "ar");
const isSide = (id, side) => id === side || String(id || "").startsWith(`${side}_`);

/** The sub-head a party is filed under: its own choice, else its type's. */
function subHeadOf(party) {
  const side = sideOf(party);
  const chosen = String(party.accountId || "");
  if (chosen.startsWith(`${side}_`)) return chosen;
  return (DEFAULTS[party.type] || DEFAULTS.customer).id;
}

async function ensureDefaults(db) {
  for (const d of Object.values(DEFAULTS)) {
    const ref = db.collection("finAccounts").doc(d.id);
    // eslint-disable-next-line no-await-in-loop
    if (!(await ref.get()).exists) {
      // eslint-disable-next-line no-await-in-loop
      await ref.set({ name: d.name, type: d.type, group: d.group,
        parentId: d.id.slice(0, 2),
        currency: "PKR", notes: "", openingPkr: 0, isCash: false,
        order: d.order, enabled: true });
    }
  }
}

/**
 * The fields to change on one voucher, or null. [all] also moves a
 * voucher already on another sub-head (the party was re-filed).
 */
function repointOf(txn, party, all) {
  if (!party) return null;
  const side = sideOf(party);
  const to = subHeadOf(party);
  const hit = (id) => (all ? isSide(id, side) : id === side) && id !== to;
  const out = {};
  if (hit(txn.debitAccountId)) out.debitAccountId = to;
  if (hit(txn.creditAccountId)) out.creditAccountId = to;
  return Object.keys(out).length ? out : null;
}

/** Re-points the given voucher docs. Returns how many changed. */
async function repointDocs(db, docs, all, cache = new Map()) {
  let moved = 0;
  for (const d of docs) {
    const t = d.data() || {};
    if (!t.partyId) continue;
    if (!cache.has(t.partyId)) {
      // eslint-disable-next-line no-await-in-loop
      const p = await db.collection("parties").doc(String(t.partyId)).get();
      cache.set(t.partyId, p.exists ? (p.data() || {}) : null);
    }
    const change = repointOf(t, cache.get(t.partyId), all);
    if (!change) continue;
    // eslint-disable-next-line no-await-in-loop
    await d.ref.update(change);
    moved++;
  }
  return moved;
}

/** Every voucher still on a general control account. Idempotent. */
async function syncAll(db) {
  await ensureDefaults(db);
  const cache = new Map();
  let moved = 0;
  for (const [field, side] of [["debitAccountId", "ar"],
    ["creditAccountId", "ar"], ["debitAccountId", "ap"],
    ["creditAccountId", "ap"]]) {
    // eslint-disable-next-line no-await-in-loop
    const snap = await db.collection("finTxns").where(field, "==", side).get();
    // eslint-disable-next-line no-await-in-loop
    moved += await repointDocs(db, snap.docs, false, cache);
  }
  return moved;
}

/** One party was filed under another sub-head: its vouchers follow. */
async function syncParty(db, partyId) {
  await ensureDefaults(db);
  const snap = await db.collection("finTxns")
    .where("partyId", "==", String(partyId)).get();
  return repointDocs(db, snap.docs, true);
}

module.exports = { DEFAULTS, subHeadOf, repointOf, repointDocs, syncAll,
  syncParty, ensureDefaults, isSide };
