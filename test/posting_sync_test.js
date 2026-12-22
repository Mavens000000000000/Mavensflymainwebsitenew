/**
 * Invoice -> Posting Center sync decisions (owner, 21 Dec). Run:
 *   node test/posting_sync_test.js
 * The endpoints (server/app.js /admin/posting/sync-invoice and
 * /admin/posting/reconcile) apply these decisions in one transaction.
 */
const assert = require("assert");
const sp = require("../functions/service-posting.js");

const row = (name, passport, amount, extra = {}) => ({
  service: "visa", state: "imported", agentId: "AG1",
  agentName: "Wrong Agent Travels",
  fields: { name, passportNumber: passport, visaType: "Umrah",
    salePkr: amount },
  posting: { ref: "MF-PST-1", invoice: "MF-INV-1", amountPkr: amount,
    by: "accounts@example.com", at: "2026-12-21T10:00:00Z" },
  ...extra,
});
const line = (name, passport, amount, stamp) => ({
  title: `Umrah visa — ${name}`, qty: 1, unitPkr: amount,
  details: [{ l: "Passport number", v: passport }],
  ...(stamp ? { postingRowId: stamp } : {}),
});

// Owner's case, by hand: Ali 45,000 + Sara 45,000 + Bilal 38,000 were
// posted to the wrong agent (invoice 128,000). Ali and Sara were taken
// off the invoice, leaving Bilal 38,000. Ali and Sara come back
// Unposted with their 45,000 retained; Bilal stays posted at 38,000.
// 45,000 + 45,000 + 38,000 = 128,000 — nothing duplicated, none lost.
const rows = [
  { id: "row-ali", row: row("Ali Raza", "AB1111111", 45000) },
  { id: "row-sara", row: row("Sara Raza", "AB2222222", 45000) },
  { id: "row-bilal", row: row("Bilal Khan", "AB3333333", 38000) },
];
let d = sp.syncDecisions(rows, { number: "MF-INV-1", status: "unpaid",
  paidPkr: 0, items: [line("Bilal Khan", "AB3333333", 38000, "row-bilal")] });
assert.deepStrictEqual(d.map((x) => [x.id, x.action, x.amountPkr]), [
  ["row-ali", "unpost", 45000],
  ["row-sara", "unpost", 45000],
  ["row-bilal", "keep", 38000],
]);
assert.strictEqual(45000 + 45000 + 38000, 128000);

// Old rows without stamps: passport identifies the line that remains,
// the removed traveller is still certainly removed (every line left
// is another row's, proven by passport).
d = sp.syncDecisions(rows.slice(0, 2), { status: "unpaid", paidPkr: 0,
  items: [line("Sara Raza", "AB2222222", 45000)] });
assert.deepStrictEqual(d.map((x) => x.action), ["unpost", "keep"]);

// Amount changed on the invoice: the row amount follows the line.
// 40,000 + 45,000 = 85,000, the invoice's new total.
d = sp.syncDecisions(rows.slice(0, 2), { status: "partial", paidPkr: 50000,
  items: [line("Ali Raza", "AB1111111", 40000, "row-ali"),
    line("Sara Raza", "AB2222222", 45000, "row-sara")] });
assert.deepStrictEqual(d.map((x) => [x.action, x.amountPkr, x.paidPkr]),
  [["amount", 40000, 50000], ["keep", 45000, 50000]]);
assert.strictEqual(sp.invoiceTotal({ items: [
  { qty: 1, unitPkr: 40000 }, { qty: 1, unitPkr: 45000 }] }), 85000);

// An unclaimed line that could be this traveller renamed: manual,
// never guessed. The other row is certain by stamp and stays.
d = sp.syncDecisions(rows.slice(0, 2), { status: "unpaid", paidPkr: 0,
  items: [line("Sara Raza", "AB2222222", 45000, "row-sara"),
    { title: "Umrah visa — A. Raza", qty: 1, unitPkr: 45000,
      details: [] }] });
assert.deepStrictEqual(d.map((x) => x.action), ["manual", "keep"]);

// Same name twice, no passports on the lines: neither is guessed.
const twins = [
  { id: "row-a", row: row("Muhammad Ali", "AB4444444", 45000) },
  { id: "row-b", row: row("Muhammad Ali", "AB5555555", 45000) },
];
d = sp.syncDecisions(twins, { status: "unpaid", paidPkr: 0, items: [
  { title: "Umrah visa — Muhammad Ali", qty: 1, unitPkr: 45000,
    details: [] }] });
assert.deepStrictEqual(d.map((x) => x.action), ["manual", "manual"]);

// Cancelled invoice: every row unposts, amount retained, and the
// paid amount rides along so the history can warn (money itself is
// never moved by sync).
d = sp.syncDecisions(rows, { status: "cancelled", paidPkr: 128000,
  items: [line("Ali Raza", "AB1111111", 45000, "row-ali")] });
assert.deepStrictEqual(d.map((x) => [x.action, x.amountPkr, x.paidPkr]), [
  ["unpost", 45000, 128000],
  ["unpost", 45000, 128000],
  ["unpost", 38000, 128000],
]);

// Invoice gone entirely: manual, nothing touched.
d = sp.syncDecisions(rows, null);
assert.deepStrictEqual(d.map((x) => x.action),
  ["manual", "manual", "manual"]);

// But a delete path that knows it deleted the invoice says so:
// every row comes back Unposted at once, amount retained, no click.
d = sp.syncDecisions(rows, null, { deleted: true });
assert.deepStrictEqual(d.map((x) => [x.action, x.amountPkr]), [
  ["unpost", 45000],
  ["unpost", 45000],
  ["unpost", 38000],
]);

// A reserved row (discount approval waiting) is left alone.
const reserved = [{ id: "row-r", row: row("Res Erved", "AB6666666", 45000,
  { posting: { invoice: "MF-INV-1", via: "invoice", reserved: true,
    amountPkr: 45000 } }) }];
d = sp.syncDecisions(reserved, { status: "cancelled", paidPkr: 0, items: [] });
assert.strictEqual(d[0].action, "keep");

// Owner, 22 Dec: visas correctly posted in the client/agent account
// still sat in "manual check". Cause: a grouped line (qty 3, three
// travellers on one line) sent every traveller on it to manual
// forever. Now the line's qty is its capacity and a traveller named
// on it is certainly posted: 3 x 45,000 = 135,000, all keep.
const grouped = { status: "unpaid", paidPkr: 0, items: [{
  title: "Umrah visa x 3", qty: 3, unitPkr: 45000,
  details: [{ l: "Travellers",
    v: "Ali Raza AB1111111, Sara Raza AB2222222, Bilal Khan AB3333333" }],
}] };
d = sp.syncDecisions(rows.map((r) => ({ id: r.id, row: { ...r.row,
  fields: { ...r.row.fields, salePkr: 45000 },
  posting: { ...r.row.posting, amountPkr: 45000 } } })), grouped);
assert.deepStrictEqual(d.map((x) => x.action), ["keep", "keep", "keep"]);
assert.strictEqual(3 * 45000, 135000);

// A stamped row on a grouped line is likewise certain, not manual.
d = sp.syncDecisions(rows.slice(0, 1), { status: "unpaid", paidPkr: 0,
  items: [{ ...line("Ali Raza", "AB1111111", 45000, "row-ali"), qty: 2 }] });
assert.strictEqual(d[0].action, "keep");

// Manual rows carry the reason, so the card can say why.
d = sp.syncDecisions(rows.slice(0, 1), null);
assert.strictEqual(d[0].reason, "invoice-missing");
d = sp.syncDecisions(rows.slice(0, 2), { status: "unpaid", paidPkr: 0,
  items: [line("Sara Raza", "AB2222222", 45000, "row-sara"),
    { title: "Umrah visa — A. Raza", qty: 1, unitPkr: 45000,
      details: [] }] });
assert.deepStrictEqual([d[0].action, d[0].reason],
  ["manual", "no-line-match"]);

// A person-confirmed manual row stays out of manual check while the
// invoice is exactly as checked; a changed invoice brings it back.
const invChecked = { status: "unpaid", paidPkr: 0, items: [
  { title: "Umrah visas (group)", qty: 1, unitPkr: 45000, details: [] }] };
const confirmedRow = [{ id: "row-ali", row: { ...rows[0].row,
  posting: { ...rows[0].row.posting, manualConfirmed: {
    at: "2026-12-22T00:00:00Z", by: "ceo@example.com",
    fingerprint: sp.invoiceFingerprint(invChecked) } } } }];
d = sp.syncDecisions(confirmedRow, invChecked);
assert.deepStrictEqual([d[0].action, d[0].reason], ["keep", "confirmed"]);
d = sp.syncDecisions(confirmedRow, { ...invChecked, items: [
  { title: "Umrah visas (group)", qty: 1, unitPkr: 40000, details: [] }] });
assert.strictEqual(d[0].action, "manual");


// Mixed invoice (visa + hotel lines): deciding with every service's
// rows, the hotel row claims the hotel line, so a visa taken off is
// certainly unpost — not "manual" because a hotel line was left
// unclaimed. The stuck-rows preview now decides this way too.
const hotel = { id: "row-hotel", row: { service: "hotel",
  fields: { name: "Badar Al Maasa", salePkr: 90000 },
  posting: { invoice: "MF-INV-1", amountPkr: 90000 } } };
d = sp.syncDecisions([rows[0], hotel], { status: "unpaid", paidPkr: 0,
  items: [{ title: "Hotel — Badar Al Maasa, Makkah",
    details: [{ l: "Hotel", v: "Badar Al Maasa" }], qty: 1,
    unitPkr: 90000, postingRowId: "row-hotel" }] });
assert.deepStrictEqual(d.map((x) => [x.id, x.action]),
  [["row-ali", "unpost"], ["row-hotel", "keep"]]);

console.log("posting sync: all checks passed");

// 22 Dec, 04:40 Lahore: what the manual-check change (6095ec78) got
// wrong on every invoice save, repaired in syncDecisions. The cases are
// the audit's (scratchpad/live-audits/22/probes/f4_cases.mjs).
const guests = (list) => list.map((x, i) => ({ l: `Traveller ${i + 1}`,
  v: `${x.row.fields.name}, Passport ${x.row.fields.passportNumber}` }));
const hotelLine = (nights, unit, who) => ({
  title: `Hotel · Second Hotel, Madinah · ${nights} nights × 1 room`,
  qty: nights, unitPkr: unit,
  details: [{ l: "Hotel", v: "Second Hotel" }, { l: "Nights", v: nights },
    ...guests(who)] });
const ali = { id: "row-ali", row: row("Ali Raza", "AB1111111", 45000) };
const sara = { id: "row-sara", row: row("Sara Raza", "AB2222222", 45000) };
const visaLine = (x) => line(x.row.fields.name, x.row.fields.passportNumber,
  x.row.posting.amountPkr);
const inv = (items) => ({ number: "MF-INV-1", status: "unpaid", paidPkr: 0,
  items });
const acts = (d) => d.map((x) => x.action);

// The owner's ordinary invoice: two visas, then a hotel line that names
// the same guests. Both visas stay posted, nothing is re-priced.
d = sp.syncDecisions([ali, sara],
  inv([visaLine(ali), visaLine(sara), hotelLine(4, 12000, [ali, sara])]));
assert.deepStrictEqual(acts(d), ["keep", "keep"]);

// Ali's visa taken off while the hotel line still names him: his visa
// comes back Unposted; it does not attach itself to the hotel at one
// night's price (6095ec78 kept it posted at 12,000).
d = sp.syncDecisions([ali, sara],
  inv([visaLine(sara), hotelLine(4, 12000, [ali, sara])]));
assert.deepStrictEqual(acts(d), ["unpost", "keep"]);

// A hotel booking of 3 nights x 10,000 picked into the invoice and
// posted at 30,000 keeps 30,000: a quantity of nights is not a price
// per traveller (6095ec78 wrote 10,000 on every save).
const hotelRow = { id: "row-h", row: row("Guest One", "", 30000,
  { service: "hotel", fields: { name: "Guest One", hotel: "Test Hotel",
    salePkr: 30000 } }) };
d = sp.syncDecisions([hotelRow], inv([{ title: "Hotel — Guest One", qty: 3,
  unitPkr: 10000, postingRowId: "row-h" }]));
assert.deepStrictEqual(d.map((x) => [x.action, x.amountPkr]),
  [["keep", 30000]]);

// The same hotel row stays when Ali's visa is taken off beside it.
d = sp.syncDecisions([ali, hotelRow], inv([{ title: "Hotel — Guest One",
  qty: 3, unitPkr: 10000, postingRowId: "row-h" }]));
assert.deepStrictEqual(acts(d), ["unpost", "keep"]);

// A fact's label is not a traveller: "Nationality" does not hold a
// traveller called Ali (6095ec78 re-priced him to that line).
const shortAli = { id: "row-a", row: row("Ali", "AB9999991", 45000) };
d = sp.syncDecisions([shortAli, sara], inv([visaLine(sara),
  { title: "Umrah visa — Omar Test", qty: 1, unitPkr: 52000,
    details: [{ l: "Nationality", v: "Pakistani" }] }]));
assert.deepStrictEqual(acts(d), ["manual", "keep"]);
assert.strictEqual(d[0].amountPkr, 45000);
