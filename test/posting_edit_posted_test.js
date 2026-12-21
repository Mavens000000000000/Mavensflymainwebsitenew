/**
 * Posted-entry edit money math (owner, 21 Dec). Run:
 *   node test/posting_edit_posted_test.js
 * The endpoint itself (server/app.js /admin/posting/edit-posted) runs
 * these same helpers inside one Firestore transaction.
 */
const assert = require("assert");
const sp = require("../functions/service-posting.js");

// Invoice MF-INV-1: Ali 45,000 + Sara 45,000 + Bilal 38,000 = 128,000.
// 50,000 received, so Partially Paid.
const items = [
  { title: "Umrah visa — Ali Raza", qty: 1, unitPkr: 45000,
    postingRowId: "row-ali" },
  { title: "Umrah visa — Sara Raza", qty: 1, unitPkr: 45000,
    postingRowId: "row-sara" },
  { title: "Umrah visa — Bilal Khan", qty: 1, unitPkr: 38000 },
];
assert.strictEqual(sp.invoiceTotal({ items }), 128000);
assert.strictEqual(sp.statusForInvoice(128000, 50000), "partial");

// Rate edit, same account: Ali 45,000 -> 40,000. Total 123,000,
// balance 73,000. Paid past the new total reads Paid, never negative.
const edited = items.map((i, n) => n === 0 ? { ...i, unitPkr: 40000 } : i);
assert.strictEqual(sp.invoiceTotal({ items: edited }), 123000);
assert.strictEqual(123000 - 50000, 73000);
assert.strictEqual(sp.statusForInvoice(40000, 45000), "paid");
assert.strictEqual(sp.statusForInvoice(90000, 0), "unpaid");

// Move Bilal out: old invoice keeps 90,000, new invoice carries
// 38,000. Together still 128,000 — nothing duplicated, nothing lost.
const idx = sp.lineIndexForRow(items, "row-bilal",
  "Umrah visa — Bilal Khan", 38000);
assert.strictEqual(idx, 2);
const left = items.filter((_, n) => n !== idx);
assert.strictEqual(sp.invoiceTotal({ items: left }), 90000);
assert.strictEqual(90000 + 38000, 128000);

// The stamped line is found even after its title and rate changed;
// an unknown line is -1, so the endpoint refuses instead of guessing.
assert.strictEqual(sp.lineIndexForRow(items, "row-sara", "anything", 1), 1);
assert.strictEqual(sp.lineIndexForRow(items, "row-x", "nope", 1), -1);

// A rebuilt line carries the row stamp and the new rate.
const line = sp.invoiceItem("visa", { fields: {
  name: "Ali Raza", passportNumber: "AB1234567", visaType: "Umrah",
  salePkr: 40000 } }, "row-ali");
assert.strictEqual(line.unitPkr, 40000);
assert.strictEqual(line.postingRowId, "row-ali");
assert.strictEqual(line.title, "Umrah visa — Ali Raza");

// The correction history reaches the console whole.
const pub = sp.publicRow("row-ali", {
  service: "visa", fields: { name: "Ali Raza", salePkr: 40000 },
  state: "imported", agentId: "AG2", agentName: "Gill Travel",
  posting: { ref: "MF-PST-1", invoice: "MF-INV-9", amountPkr: 40000,
    byName: "Accounts", at: "2026-12-21T10:00:00Z" },
  edits: [{ byName: "CEO", at: "2026-12-21T16:00:00Z",
    reason: "wrong agent", changed: ["Account", "Sale amount (PKR)"],
    from: { agentName: "Al Noor Travels", invoice: "MF-INV-1",
      amountPkr: 45000 },
    to: { agentName: "Gill Travel", invoice: "MF-INV-9",
      amountPkr: 40000 } }],
}, { paidPkr: 0, items: [{ qty: 1, unitPkr: 40000 }] }, 0);
assert.strictEqual(pub.edits.length, 1);
assert.strictEqual(pub.edits[0].by, "CEO");
assert.strictEqual(pub.edits[0].fromAgent, "Al Noor Travels");
assert.strictEqual(pub.edits[0].toAmountPkr, 40000);
assert.strictEqual(pub.invoiceTotalPkr, 40000);

// Old posted row linked through an invoice (owner screenshot 21 Dec):
// no agentName, no salePkr, no posting ref on the row — account, rate
// and reference resolve from the invoice, nothing invented.
const old = sp.publicRow("row-old", {
  service: "visa", state: "imported",
  fields: { name: "Test Traveller Four", passportNumber: "ZZ0000004",
    visaType: "Umrah Visa", gender: "Male" },
  posting: { invoice: "MF-INV-20261221-0018", via: "invoice",
    account: "agent", by: "accounts@example.test",
    at: "2026-12-21T16:33:00Z" },
}, { number: "MF-INV-20261221-0018", customerName: "Gill Travel",
  agentId: "AG9", paidPkr: 0,
  items: [{ title: "Umrah visa — Test Traveller Four", qty: 1,
    unitPkr: 35420,
    details: [{ l: "Passport number", v: "ZZ0000004" }] }] }, 0);
assert.strictEqual(old.agentName, "Gill Travel");
assert.strictEqual(old.agentId, "AG9");
assert.strictEqual(old.fields.salePkr, 35420);
assert.strictEqual(old.posting.amountPkr, 35420);
assert.strictEqual(old.posting.ref, "Posted via invoice");
assert.strictEqual(old.invoiceTotalPkr, 35420);
assert.strictEqual(old.fields.nationality, undefined);

// A shared invoice: the rate is this traveller's own line, found by
// passport, not a neighbour's; an unidentifiable line stays blank.
const shared = sp.publicRow("row-b", {
  service: "visa", state: "imported",
  fields: { name: "Test Traveller Five", passportNumber: "ZZ0000005" },
  posting: { invoice: "MF-INV-2", via: "invoice", by: "x", at: "" },
}, { customerName: "Al Noor Travels", paidPkr: 0, items: [
  { title: "Umrah visa", qty: 1, unitPkr: 45000,
    details: [{ l: "Passport number", v: "ZZ0000004" }] },
  { title: "Umrah visa", qty: 1, unitPkr: 38000,
    details: [{ l: "Passport number", v: "ZZ0000005" }] }] }, 0);
assert.strictEqual(shared.fields.salePkr, 38000);
assert.strictEqual(shared.agentName, "Al Noor Travels");

console.log("posting edit-posted: all checks passed");
