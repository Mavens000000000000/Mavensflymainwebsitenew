/**
 * Invoices and confirmed bookings are walled per department by their
 * `dept` (firestore.rules, "Department walls"). One saved before the
 * walls may have none, and is then read only by Accounts, the CEO and
 * whoever made it. This finds those and says which department each
 * belongs to, from what is already on record; the CEO reads the list
 * first and it is written only when asked.
 *
 * Only a missing `dept` is ever written. A department already set is
 * never changed, nothing else on a document is touched, and a record
 * nothing on file can place is left as it is and listed.
 */
const { departmentForService } = require("./lead-dept.js");

/** The departments a sale or a booking can belong to. */
const TRADING = ["sales", "umrah", "visas", "hotels", "ticketing",
  "groupTickets", "transport", "tours", "operations"];
const blank = (v) => typeof v !== "string" || v.trim() === "";
const trading = (v) => (TRADING.includes(String(v || "")) ? String(v) : "");

/** What to stamp, and why, without writing anything. */
async function planRecordDepartments(db) {
  const [invSnap, bkSnap, txSnap, staffSnap] = await Promise.all([
    db.collection("invoices").get(),
    db.collection("confirmedBookings").get(),
    db.collection("finTxns").where("voucher", "==", "sale").get(),
    db.collection("staff").get()]);
  const staffDept = new Map(staffSnap.docs.map((d) =>
    [d.id.toLowerCase(), trading((d.data() || {}).department)]));
  const saleDept = new Map();
  for (const d of txSnap.docs) {
    const t = d.data() || {};
    if (t.voided !== true && t.refNo && trading(t.dept)) {
      saleDept.set(String(t.refNo), trading(t.dept));
    }
  }
  const invoices = invSnap.docs.map((d) => ({ id: d.id, ...(d.data() || {}) }));
  const bookings = bkSnap.docs.map((d) => ({ id: d.id, ...(d.data() || {}) }));
  const numberOf = (i) => String(i.number || i.id);
  // Department by invoice number: what is saved, then what is planned.
  const invDept = new Map(invoices.filter((i) => !blank(i.dept))
    .map((i) => [numberOf(i), i.dept]));
  const bookingOfInvoice = new Map(bookings
    .filter((b) => b.invoiceNumber && !blank(b.dept))
    .map((b) => [String(b.invoiceNumber), b.dept]));
  const byCreator = (x) => staffDept.get(String(x.createdBy || "").toLowerCase()) || "";

  const set = [];
  const left = [];
  const missingInv = invoices.filter((i) => blank(i.dept));
  // Invoices before receipts and notes, which follow their invoice.
  missingInv.sort((a, b) => (a.relatedNumber ? 1 : 0) - (b.relatedNumber ? 1 : 0));
  for (const i of missingInv) {
    const n = numberOf(i);
    const text = [i.serviceCategory, ...(Array.isArray(i.items) ? i.items : [])
      .map((x) => (x || {}).title)].filter(Boolean).join(" ");
    const found = (i.relatedNumber && invDept.get(String(i.relatedNumber)) &&
        [invDept.get(String(i.relatedNumber)), `follows ${i.relatedNumber}`]) ||
      (saleDept.get(n) && [saleDept.get(n), "its sale entry in the ledger"]) ||
      (bookingOfInvoice.get(n) && [bookingOfInvoice.get(n), "its booking"]) ||
      (departmentForService(text) &&
        [departmentForService(text), "the service on it"]) ||
      (byCreator(i) && [byCreator(i), "the department of who made it"]) || null;
    const row = { collection: "invoices", id: i.id, number: n,
      name: String(i.customerName || "") };
    if (found) {
      invDept.set(n, found[0]);
      set.push({ ...row, dept: found[0], from: found[1] });
    } else left.push(row);
  }
  for (const b of bookings.filter((x) => blank(x.dept))) {
    const kinds = [...new Set((Array.isArray(b.components) ? b.components : [])
      .map((c) => departmentForService((c || {}).kind)).filter(Boolean))];
    const inv = b.invoiceNumber ? invDept.get(String(b.invoiceNumber)) : "";
    const found = (inv && [inv, "its invoice"]) ||
      (kinds.length === 1 && [kinds[0], "the one service booked"]) ||
      (byCreator(b) && [byCreator(b), "the department of who made it"]) || null;
    const row = { collection: "confirmedBookings", id: b.id,
      number: String(b.number || b.id), name: String(b.customerName || "") };
    if (found) set.push({ ...row, dept: found[0], from: found[1] });
    else left.push(row);
  }
  return { set, left,
    looked: { invoices: invoices.length, bookings: bookings.length } };
}

/** Writes a plan: `dept` only, and only where there is still none. */
async function applyRecordDepartments(db, plan) {
  let stamped = 0;
  for (const row of plan.set) {
    const ref = db.collection(row.collection).doc(row.id);
    // eslint-disable-next-line no-await-in-loop
    const now = (await ref.get()).data();
    if (!now || !blank(now.dept) || !trading(row.dept)) continue;
    // eslint-disable-next-line no-await-in-loop
    await ref.set({ dept: row.dept }, { merge: true });
    stamped++;
  }
  return stamped;
}

module.exports = { planRecordDepartments, applyRecordDepartments, TRADING };
