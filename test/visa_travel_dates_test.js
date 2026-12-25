// Visa travelling dates (owner, 21 Dec): template carries the dates,
// missing travel date is a fill-later reminder, publicRow exposes the
// tracking dates, and the report counts dated rows / flags missing.
const assert = require("assert");
const sp = require("../functions/service-posting.js");
const vt = require("../functions/visa-travel.js");
const tl = require("../functions/traveller-lists.js");

const t = sp.template("visa");
assert(t[0].includes("Travel date") && t[0].includes("Return date"),
  "visa template must carry travelling date columns");
assert(sp.serviceOf("visa").need.includes("travelDate"),
  "missing travel date must be a fill-later reminder");

const dated = { service: "visa", agentName: "Al Noor Travels",
  fields: { name: "Ali Raza", passportNumber: "AB1234567",
    visaType: "Umrah", travelDate: "2026-12-24", returnDate: "2027-01-08",
    salePkr: 45000 },
  posting: { invoice: "MF-INV-1", ref: "MF-PST-1", amountPkr: 45000 } };
const pub = sp.publicRow("1", dated, {}, 0);
assert.strictEqual(pub.travel.departure, "2026-12-24");
assert.strictEqual(pub.travel.return, "2027-01-08");
// Typed-at-posting dates win over the row's own.
const typed = sp.publicRow("1",
  { ...dated, travel: { departure: "2026-12-26", return: "2027-01-10" } },
  {}, 0);
assert.strictEqual(typed.travel.departure, "2026-12-26");

const today = "2026-12-21";
const r1 = vt.reportRow("1", dated, today);
assert.strictEqual(r1.departure, "2026-12-24");
assert.strictEqual(r1.return, "2027-01-08");
assert.strictEqual(r1.plannedDays, 15);
const undated = { ...dated,
  fields: { ...dated.fields, travelDate: "", returnDate: "" } };
const r2 = vt.reportRow("2", undated, today);
assert.strictEqual(r2.status, "none");
const sum = vt.summarise([r1, r2]);
assert.strictEqual(sum.total, 2);
assert.strictEqual(sum.missing, 1);
assert.strictEqual(sum.upcoming, 1);

const checked = tl.validatePostUse({ invoice: "MF-INV-1", service: "Visa",
  travellers: [{ name: "Ali Raza", passportNumber: "AB1234567",
    flightDate: "2026-12-24", returnDate: "2027-01-08" }] });
assert(checked.ok);
assert.strictEqual(checked.value.travellers[0].travelDate, "2026-12-24");
assert.strictEqual(checked.value.travellers[0].returnDate, "2027-01-08");
// Description written at posting rides on the invoice line; empty
// description changes nothing.
const withDesc = sp.invoiceItem("visa", dated, "1",
  "Group of 3, hotel near Haram");
assert(withDesc.details.some((d) => d.l === "Description" &&
  d.v === "Group of 3, hotel near Haram"));
const noDesc = sp.invoiceItem("visa", dated, "1", "");
assert(!noDesc.details.some((d) => d.l === "Description"));
const pubDesc = sp.publicRow("1",
  { ...dated, posting: { ...dated.posting,
    description: "Group of 3, hotel near Haram" } }, {}, 0);
assert.strictEqual(pubDesc.posting.description,
  "Group of 3, hotel near Haram");
// Owner screenshot 24 Dec: rows 58-60 (Rameen Shahzad, Shahzad Ahmad,
// Adeeba Shahzad) showed a blank Agent in the tracking PDF although
// posted to Gill Travel. Their shape: linked through the invoice, no
// agent stamped on the row, no posting reference. The account lives
// on the invoice and must resolve from there, as in the Posting
// Center; nothing is invented when no account exists anywhere.
const gillInvoice = { number: "MF-INV-20261219-0001",
  customerName: "Gill Travel", agencyName: "Gill Travel",
  agentId: "AG-GILL", postingRef: "" };
for (const [name, passport] of [["Rameen Shahzad", "VJ5169181"],
    ["Shahzad Ahmad", "JW1185071"], ["Adeeba Shahzad", "SP5168311"]]) {
  const row = { service: "visa",
    fields: { name, passportNumber: passport, visaType: "Umrah Visa",
      travelDate: "2026-12-06", returnDate: "2026-12-22" },
    posting: { invoice: "MF-INV-20261219-0001", via: "invoice",
      account: "agent", by: "mavensflytravelandtours@gmail.com",
      at: "2026-12-19T10:00:00.000Z" } };
  const out = vt.reportRow(name, row, "2026-12-24", gillInvoice);
  assert.strictEqual(out.agentName, "Gill Travel",
    `${name}: agent must resolve from the invoice`);
  assert.strictEqual(out.agentId, "AG-GILL");
  assert.strictEqual(out.ref, "Posted via invoice");
  assert.strictEqual(out.status, "overdue");
  // Without the invoice the row alone still shows blank — the route
  // loading the invoices is what fixes the report.
  assert.strictEqual(vt.reportRow(name, row, "2026-12-24").agentName, "");
}
// A stamped agent wins over the invoice, a customer account shows as
// the customer, and no account anywhere stays honestly blank.
const stamped = vt.reportRow("s", { ...dated,
  posting: { invoice: "MF-INV-9", via: "invoice" } },
  today, { customerName: "Somebody Else" });
assert.strictEqual(stamped.agentName, "Al Noor Travels");
const cust = vt.reportRow("c", { service: "visa", customer: "Bilal Hussain",
  fields: { name: "Bilal Hussain", visaType: "Umrah" },
  posting: { invoice: "MF-INV-10", via: "invoice", account: "customer" } },
  today, {});
assert.strictEqual(cust.agentName, "Bilal Hussain (customer)");
const nowhere = vt.reportRow("n", { service: "visa",
  fields: { name: "No Account", visaType: "Umrah" },
  posting: { invoice: "MF-INV-11", via: "invoice" } }, today, {});
assert.strictEqual(nowhere.agentName, "");
console.log("visa_travel_dates_test: PASS");

// Vendor / Shirka + sequence (owner, 26 Dec): costing vendor rides on
// the report row, earliest departure sorts to the top, undated last.
const withVendor = vt.reportRow("v1",
  { ...dated, cost: { vendorId: "v9", vendorName: "Shirka Sample" } }, today);
assert.strictEqual(withVendor.vendorName, "Shirka Sample");
assert.strictEqual(withVendor.vendorId, "v9");
const sorted = vt.sortRows([
  { name: "Later", departure: "2027-02-10", return: "2027-02-25", postedAt: "2026-12-20" },
  { name: "Earliest", departure: "2027-01-05", return: "2027-01-20", postedAt: "2026-12-18" },
  { name: "Undated", departure: "", return: "", postedAt: "2026-12-21" },
]);
assert.deepStrictEqual(sorted.map((r) => r.name),
  ["Earliest", "Later", "Undated"]);
