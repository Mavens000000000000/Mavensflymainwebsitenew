/**
 * A sheet made from a template downloaded before 25 Dec 2026 heads its
 * amount "Sale amount (PKR)". The column was renamed "Selling amount
 * (PKR)" that day, and such a sheet came in with every amount dropped
 * and no error. Both headings are read, in every service. Run:
 *   node test/import_old_heading_test.js
 */
const assert = require("assert");
const sp = require("../functions/service-posting.js");

for (const heading of ["Sale amount (PKR)", "Selling amount (PKR)"]) {
  for (const service of Object.keys(sp.SERVICES)) {
    const s = sp.serviceOf(service);
    const cols = s.fields.filter((f) => f.required || s.template.includes(f.key));
    const head = [...cols.map((f) => f.label), heading];
    const [, example] = sp.template(service);
    const byLabel = Object.fromEntries(
      sp.template(service)[0].map((l, i) => [l, example[i]]));
    const row = (name, amount) => [...cols.map((f) => f.key === "name"
      ? name : (byLabel[f.label] == null ? "" : byLabel[f.label])), amount];
    const p = sp.parseTable(service, [head,
      row("Test Traveller", "45,000"), row("Other Traveller", "forty")]);
    assert.strictEqual(p.ok, true, `${service}: ${heading} is read`);
    assert.strictEqual(p.rows.length, 2, `${service}: both rows come back`);
    assert.strictEqual(p.rows[0].fields.salePkr, 45000,
      `${service}: the amount under "${heading}" is kept`);
    assert.ok(p.rows[1].errors.some((e) => /is not an amount/.test(e)),
      `${service}: an amount that is no number is said in words`);
  }
}
console.log("import_old_heading_test: ok");
