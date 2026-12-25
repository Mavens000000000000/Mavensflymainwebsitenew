/**
 * CEO ticket import (owner, 25 Dec): cost/selling, void and refund in
 * one template, amounts CEO-only, a missing amount still imports and
 * is written manually at posting. Run:
 *   node test/ticket_ceo_import_test.js
 */
const assert = require("assert");
const sp = require("../functions/service-posting.js");

const head = ["Status", "Passenger name", "Ticket number", "Sectors",
  "Travel date", "Fare (PKR)", "Taxes (PKR)", "Cost amount (PKR)",
  "Selling amount (PKR)", "Refund from airline (PKR)",
  "Refund to customer (PKR)"];
const parsed = sp.parseTable("ticket", [head,
  ["Issued", "Test Pax", "1570000000001", "LHE-JED", "2027-01-15",
    "90000", "30000", "", "", "", ""],
  ["Void", "Test Pax", "1570000000001", "LHE-JED", "2027-01-15",
    "", "", "", "", "", ""],
  ["Refund", "Test Pax", "1570000000001", "LHE-JED", "2027-01-15",
    "", "", "120000", "123000", "110000", "100000"],
], { ceo: true });
assert.strictEqual(parsed.ok, true);
assert.strictEqual(parsed.rows.length, 3);
// Fare is the fare, never selling (alias guard); cost = fare + taxes.
assert.strictEqual(parsed.rows[0].fields.farePkr, 90000);
assert.strictEqual(parsed.rows[0].fields.costPkr, 120000);
assert.strictEqual(parsed.rows[0].fields.salePkr, 0);
// Issued, void and refund of one ticket are three rows, all shown.
assert.deepStrictEqual(parsed.rows.map((r) => r.key),
  ["t:1570000000001|issued", "t:1570000000001|void",
    "t:1570000000001|refund"]);
assert.ok(parsed.rows.every((r) => !r.duplicate && !r.errors.length));
// A missing amount still imports (void row above has none).
// Hand math: cost 120,000 + margin 3,000 = selling 123,000. Refund:
// airline gave 110,000, customer got 100,000, margin kept on the
// refund 10,000; penalty 120,000 - 110,000 = 10,000; retained
// 123,000 - 100,000 = 23,000; net margin 3,000 - 23,000 + 10,000
// = -10,000... checked as: retained - penalty = 13,000 kept of the
// selling, against 3,000 original margin.
const f = parsed.rows[2].fields;
assert.strictEqual(f.costPkr - f.airlineRefundPkr, 10000);
assert.strictEqual(f.salePkr - f.refundToCustomerPkr, 23000);
assert.strictEqual(f.airlineRefundPkr - f.refundToCustomerPkr, 10000);

// Selling pending until margin/selling is written at posting.
const issued = { service: "ticket", state: "imported", agentId: "a1",
  fields: parsed.rows[0].fields, cost: { vendorId: "v1", costPkr: 120000 } };
assert.deepStrictEqual(sp.postReasons(issued), ["Selling pending"]);
issued.fields = { ...issued.fields, salePkr: 120000 + 3000 };
assert.deepStrictEqual(sp.postReasons(issued), []);

// Refund row: refund to customer written manually at posting.
const refund = { service: "ticket", state: "imported", agentId: "a1",
  fields: { ...f, refundToCustomerPkr: 0 },
  cost: { vendorId: "v1", costPkr: 110000 } };
assert.deepStrictEqual(sp.postReasons(refund),
  ["Refund to customer required"]);
refund.fields.refundToCustomerPkr = 100000;
assert.deepStrictEqual(sp.postReasons(refund), []);

// Normal template unchanged; CEO template carries the amounts.
assert.deepStrictEqual(sp.template("ticket")[0],
  ["Passenger name", "Passport number", "PNR", "Ticket number", "Sectors"]);
assert.ok(sp.template("ticket", true)[0].includes("Cost amount (PKR)"));
assert.ok(sp.template("ticket", true)[0]
  .includes("Refund from airline (PKR)"));

console.log("ticket_ceo_import_test: ok");
