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
console.log("visa_travel_dates_test: PASS");
