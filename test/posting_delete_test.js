/**
 * Delete (owner, 22 Dec): which traveller rows the CEO's Delete removes
 * from the Posting Center and which stay, with the reason. Run:
 *   node test/posting_delete_test.js
 * The endpoint (server/app.js POST /admin/posting/delete) applies these
 * decisions: a copy of every removed row goes to postingRowsBin.
 */
const assert = require("assert");
const sp = require("../functions/service-posting.js");

const who = { services: ["visa", "hotel"] };
const r = sp.deleteDecisions([
  { id: "a", row: { service: "visa", state: "imported" } },
  { id: "b", row: { service: "visa", state: "failed" } },
  { id: "c", row: { service: "visa", state: "rejected" } },
  { id: "d", row: { service: "visa", state: "imported",
    posting: { invoice: "MF-INV-20261222-0001" } } },
  { id: "e", row: { service: "ticket", state: "imported" } },
  { id: "f", row: null },
  { id: "g", row: { service: "hotel", state: "imported",
    posting: { invoice: "" } } },
], who);

// Imported, failed and rejected rows go; a posting without an invoice
// (reversed) is not a posting.
assert.deepStrictEqual(r.go, ["a", "b", "c", "g"]);
// A posted row never goes; a service the login does not see stays; a
// row that is already gone is reported, not invented.
assert.deepStrictEqual(r.stay, [
  { id: "d", why: "posted" },
  { id: "e", why: "service not open" },
  { id: "f", why: "not found" },
]);

// Nothing in, nothing out; a caller without services deletes nothing.
assert.deepStrictEqual(sp.deleteDecisions([], who), { go: [], stay: [] });
assert.deepStrictEqual(
  sp.deleteDecisions([{ id: "a", row: { service: "visa" } }], {}),
  { go: [], stay: [{ id: "a", why: "service not open" }] });
assert.deepStrictEqual(
  sp.deleteDecisions(undefined, who), { go: [], stay: [] });

console.log("posting_delete_test: ok");
