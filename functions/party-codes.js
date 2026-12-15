/**
 * Every agent, vendor and customer account carries one code that never
 * changes: AG-0001, VN-0001, CU-0001. The server gives the next number
 * the moment an account without a code appears, so two desks adding
 * accounts at once can never be handed the same one.
 */

const PREFIX = { agent: "AG", vendor: "VN", customer: "CU" };
const COUNTER = "counters/partyCodes";

const prefixOf = (type) => PREFIX[type] || PREFIX.customer;
const codeOf = (type, n) => `${prefixOf(type)}-${String(n).padStart(4, "0")}`;
const numberOf = (code) => {
  const m = /^[A-Z]{2}-(\d+)$/.exec(String(code || ""));
  return m ? Number(m[1]) : 0;
};

/** Gives [id] a code if it has none. Answers the code it now carries. */
async function ensurePartyCode(db, id) {
  const ref = db.collection("parties").doc(id);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return "";
    const p = snap.data() || {};
    if (String(p.code || "").trim()) return String(p.code);
    const counterRef = db.doc(COUNTER);
    const counter = (await tx.get(counterRef)).data() || {};
    const key = prefixOf(p.type);
    const next = (Number(counter[key]) || 0) + 1;
    const code = codeOf(p.type, next);
    tx.set(counterRef, { [key]: next }, { merge: true });
    tx.update(ref, { code });
    return code;
  });
}

/**
 * Codes every account that has none, oldest first, and lifts the
 * counters above any code already in use so none is given twice.
 */
async function runPartyCodeSweep(db, { log } = {}) {
  const snap = await db.collection("parties").get();
  const high = {};
  const missing = [];
  for (const d of snap.docs) {
    const p = d.data() || {};
    const code = String(p.code || "").trim();
    if (code) {
      const key = code.slice(0, 2);
      high[key] = Math.max(high[key] || 0, numberOf(code));
    } else {
      missing.push({ id: d.id, at: String(p.createdAt || ""),
        order: Number(p.order) || 0, name: String(p.name || "") });
    }
  }
  const counterRef = db.doc(COUNTER);
  const counter = (await counterRef.get()).data() || {};
  const lift = {};
  for (const [k, n] of Object.entries(high)) {
    if (n > (Number(counter[k]) || 0)) lift[k] = n;
  }
  if (Object.keys(lift).length) await counterRef.set(lift, { merge: true });
  missing.sort((a, b) => a.at.localeCompare(b.at) || a.order - b.order ||
    a.name.localeCompare(b.name));
  let made = 0;
  for (const m of missing) {
    // eslint-disable-next-line no-await-in-loop
    if (await ensurePartyCode(db, m.id)) made += 1;
  }
  if (log && made) log.info("party code sweep", { made });
  return { ok: true, made };
}

/** Codes a new account as soon as it is saved. */
function watchPartyCodes(db, { log } = {}) {
  return db.collection("parties").onSnapshot((snap) => {
    for (const c of snap.docChanges()) {
      if (c.type === "removed") continue;
      if (String((c.doc.data() || {}).code || "").trim()) continue;
      ensurePartyCode(db, c.doc.id).catch((e) => log && log.error(
        "party code failed", { id: c.doc.id, error: String(e) }));
    }
  }, (e) => log && log.error("party code listener error",
    { error: String(e) }));
}

module.exports = { codeOf, numberOf, ensurePartyCode, runPartyCodeSweep,
  watchPartyCodes };
