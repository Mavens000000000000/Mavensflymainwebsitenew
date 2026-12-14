/**
 * A travel agent account opened from a quotation or invoice by the
 * desk that is selling. Name and contact only: the opening balance and
 * the ledger stay with Accounts.
 */

const phoneKeyOf = (raw) => {
  const d = String(raw || "").replace(/[^0-9]/g, "");
  return d.length > 10 ? d.slice(-10) : d;
};
const nameKeyOf = (raw) => String(raw || "").toLowerCase()
  .replace(/[^a-z0-9 ]/g, " ").replace(/\s+/g, " ").trim();
const clean = (v, max) => String(v || "").trim().slice(0, max);

const WORDS = {
  agent: { noun: "agent", action: "Travel agent account opened" },
  customer: { noun: "customer", action: "Customer account opened" },
};

/** @return { status, body } */
async function createAgent(db, input, who, type = "agent") {
  const words = WORDS[type];
  if (!words) return { status: 400, body: { error: "Unknown account type." } };
  const name = clean(input.name, 80);
  const phone = clean(input.phone, 30);
  const email = clean(input.email, 120);
  if (name.length < 2) {
    return { status: 400,
      body: { error: `Write the ${words.noun}'s name.` } };
  }
  if (email && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    return { status: 400, body: { error: "That email does not look right." } };
  }
  const pk = phoneKeyOf(phone);
  if (phone && pk.length < 7) {
    return { status: 400, body: { error: "That phone number is too short." } };
  }
  const nk = nameKeyOf(name);
  const agents = (await db.collection("parties")
    .where("type", "==", type).get()).docs;
  const same = agents.find((d) => {
    const p = d.data() || {};
    return (pk && (p.phoneKey || phoneKeyOf(p.phone)) === pk) ||
      (p.nameKey || nameKeyOf(p.name)) === nk;
  });
  const out = (id, p, existing) => ({ status: 200, body: { ok: true, existing,
    agent: { id, name: String(p.name || ""), phone: String(p.phone || ""),
      email: String(p.email || ""), city: String(p.address || ""),
      company: String(p.company || ""), code: String(p.code || "") } } });
  if (same) {
    const p = same.data() || {};
    if (p.enabled === false) {
      return { status: 409, body: { error: `${p.name} already has an `
        + "account, but it is disabled. Ask Accounts to enable it." } };
    }
    return out(same.id, p, true);
  }
  const at = new Date().toISOString();
  const party = { name, phone, email, type,
    address: clean(input.city, 80), company: clean(input.company, 80),
    cnic: clean(input.cnic, 20), note: "", openingPkr: 0, order: 0, enabled: true,
    phoneKey: pk, nameKey: nk, createdBy: who, createdAt: at };
  const ref = await db.collection("parties").add(party);
  await db.collection("activity").doc().set({ user: who,
    action: words.action, detail: name, at,
    module: "finance" });
  return out(ref.id, party, false);
}

/** A customer account opened by the desk that is selling. */
const createCustomer = (db, input, who) =>
  createAgent(db, input, who, "customer");

module.exports = { createAgent, createCustomer };
