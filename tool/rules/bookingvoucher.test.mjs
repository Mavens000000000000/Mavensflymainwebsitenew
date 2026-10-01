// A voucher for one leg of a booking, and the four ways it goes wrong.
//
//   1. A second document engine. The Booking CRM could have grown its
//      own voucher builder; then "what a hotel voucher says" would have
//      two definitions and the desk would hand out two different
//      documents for the same stay. So the CRM PROJECTS a component
//      into the shape the existing engine reads, and these assert the
//      projection — the engine itself is already covered.
//   2. A voucher for a booking that does not exist yet. A held room can
//      still be released; a voucher is a promise printed on a page.
//   3. The Makkah hotel handed the Madinah voucher. One number and one
//      key per COMPONENT, never per booking.
//   4. The number erased by the next edit. The console saves a booking
//      by merging `toMap()`, which replaces the whole components array,
//      so a number stored inside a component would vanish the next time
//      anybody corrected a room type — and the customer's link would
//      404 with nothing in the log.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

import {
  bookingVoucherRequest, bookingVoucherBlockers, componentOf, voucherOf,
} from "../../functions/booking-voucher.js";
import {
  voucherBlockers, buildVoucherModel,
} from "../../functions/voucher-model.js";

// Resolved from THIS file, not from the shell's working directory: the
// suite is run both from the repo root and from tool/rules, and three
// of these tests read repo files. Bare relative paths made them pass or
// fail on where you happened to be standing.
const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');

const hotel = {
  id: "c1",
  kind: "hotel",
  status: "confirmed",
  supplierRef: "HTL-4471",
  supplierName: "Swissotel Al Maqam",
  startAt: "2026-09-20T12:00:00.000Z",
  endAt: "2026-09-27T06:00:00.000Z",
  fields: {
    hotelName: "Swissotel Al Maqam", city: "Makkah", roomType: "Quad",
    mealPlan: "Breakfast", rooms: "2",
  },
};

const flight = {
  id: "c2",
  kind: "flight",
  status: "confirmed",
  supplierRef: "XKPQ7Z",
  supplierName: "PIA",
  startAt: "2026-09-19T20:30:00.000Z",
  fields: {
    airline: "PIA", flightNo: "PK-741", from: "Lahore", to: "Jeddah",
    ticketNumbers: "214-1234567890", cabin: "Economy",
  },
};

const booking = (over = {}) => ({
  number: "MF-BKG-260822-0001",
  stage: "confirmed",
  customerName: "Ayesha Khan",
  phone: "03001234567",
  components: [hotel, flight],
  ...over,
});

test("a hotel component becomes a hotel voucher the engine accepts",
  () => {
    const r = bookingVoucherRequest(booking(), "c1");
    assert.equal(r.serviceKey, "hotel");
    assert.deepEqual(voucherBlockers(r), [],
      "the engine must be able to issue from the projection alone");
    const model = buildVoucherModel(r);
    assert.equal(model.title, "HOTEL VOUCHER");
    assert.equal(model.issuable, true);
    assert.equal(model.supplierReference, "HTL-4471");
  });

test("its dates land on the fields a hotel voucher prints", () => {
  const f = bookingVoucherRequest(booking(), "c1")
    .issuedDocument.extracted;
  assert.equal(f.checkIn, "2026-09-20");
  assert.equal(f.checkOut, "2026-09-27");
  assert.equal(f.confirmationNumber, "HTL-4471");
});

test("a flight's spec keys are renamed to the engine's", () => {
  const f = bookingVoucherRequest(booking(), "c2")
    .issuedDocument.extracted;
  assert.equal(f.flightNumber, "PK-741");
  assert.equal(f.fromAirport, "Lahore");
  assert.equal(f.toAirport, "Jeddah");
  assert.equal(f.eTicketNumbers, "214-1234567890");
  // 20:30Z is 01:30 PKT on the 20th — the day the traveller flies. The
  // voucher printed the UTC day, the 19th.
  assert.equal(f.departDate, "2026-09-20");
  assert.equal(f.departTime, "01:30");
  assert.equal(f.pnr, "XKPQ7Z",
    "an airline reference is a PNR wherever it is printed");
  assert.equal(f.flightNo, undefined, "the spec key must not survive");
});

test("a bare date (local midnight) stays on its own day, with no clock",
  () => {
    // A date saved with the time picker dismissed is local midnight:
    // 2026-08-11T19:00Z IS 12 August, and prints no 00:00.
    const b = booking({ components: [{ id: "f9", kind: "flight",
      status: "confirmed", supplierRef: "ABC123", supplierName: "PIA",
      startAt: "2026-08-11T19:00:00.000Z", fields: { airline: "PIA" } }] });
    const f = bookingVoucherRequest(b, "f9").issuedDocument.extracted;
    assert.equal(f.departDate, "2026-08-12");
    assert.equal(f.departTime, undefined);
  });

test("a flight component produces an E-TICKET voucher, not a hotel one",
  () => {
    const m = buildVoucherModel(bookingVoucherRequest(booking(), "c2"));
    assert.equal(m.title, "E-TICKET VOUCHER");
    assert.equal(m.issuable, true);
  });

test("a visa prints the ISSUE date as validity, never the submission " +
  "date", () => {
  // A visa's startAt is "submitted on" — an internal milestone. Printing
  // it as a validity date is a lie on a document an immigration officer
  // reads.
  const b = booking({
    components: [{
      id: "v1", kind: "visa", status: "confirmed", supplierRef: "KSA-9911",
      startAt: "2026-08-01T00:00:00.000Z",
      fields: {
        visaType: "Umrah", issuedAt: "2026-08-20",
        mustEnterBy: "2026-09-19", nationality: "Pakistani",
      },
    }],
  });
  const f = bookingVoucherRequest(b, "v1").issuedDocument.extracted;
  assert.equal(f.validFrom, "2026-08-20");
  assert.equal(f.validUntil, "2026-09-19");
  assert.equal(f.applicantNationality, "Pakistani");
  assert.ok(!Object.values(f).includes("2026-08-01"),
    "the submission date must not be printed as validity");
});

test("the customer travels on the booking's identity, not a retyped one",
  () => {
    const m = buildVoucherModel(bookingVoucherRequest(booking(), "c1"));
    assert.equal(m.customer.name, "Ayesha Khan");
    assert.equal(m.customer.phone, "03001234567");
  });

test("NO PRICE reaches the voucher, whatever the component holds", () => {
  const b = booking({
    components: [{ ...hotel, costPkr: 180000, sellPkr: 240000,
      fields: { ...hotel.fields, rateSeen: "SAR 4,300" } }],
  });
  const m = buildVoucherModel(bookingVoucherRequest(b, "c1"));
  const printed = JSON.stringify(m);
  for (const money of ["180000", "240000", "4,300"]) {
    assert.ok(!printed.includes(money), `${money} reached the voucher`);
  }
});

test("a held reservation is refused, with the reason", () => {
  const b = booking({
    components: [{ ...hotel, status: "requested", supplierRef: "" }],
  });
  const out = bookingVoucherBlockers(b, "c1");
  assert.ok(out.some((s) => /not confirmed/i.test(s)));
  assert.ok(out.some((s) => /supplier reference/i.test(s)));
});

test("a confirmed component with no reference is still refused", () => {
  // The state that reads as done on every screen and is not.
  const b = booking({ components: [{ ...hotel, supplierRef: "" }] });
  assert.ok(bookingVoucherBlockers(b, "c1").length > 0);
});

test("a cancelled booking cannot be vouched for", () => {
  const out = bookingVoucherBlockers(booking({ stage: "cancelled" }), "c1");
  assert.ok(out.some((s) => /cancelled/i.test(s)));
});

test("a component that no longer exists refuses rather than throwing",
  () => {
    assert.deepEqual(bookingVoucherBlockers(booking(), "nope"),
      ["That service is not on this booking any more."]);
    assert.equal(componentOf(booking(), "nope"), null);
    // And the projection of a missing component must not crash either.
    const r = bookingVoucherRequest(booking(), "nope");
    assert.ok(voucherBlockers(r).length > 0);
  });

test("a booking with no customer name is refused", () => {
  const out = bookingVoucherBlockers(booking({ customerName: "" }), "c1");
  assert.ok(out.some((s) => /customer name/i.test(s)));
});

test("each component gets its OWN number and key", () => {
  const b = booking({
    vouchers: {
      c1: { number: "MF-VCH-0001", key: "aaa" },
      c2: { number: "MF-VCH-0002", key: "bbb" },
    },
  });
  assert.equal(bookingVoucherRequest(b, "c1").voucherNumber, "MF-VCH-0001");
  assert.equal(bookingVoucherRequest(b, "c1").voucherKey, "aaa");
  assert.equal(bookingVoucherRequest(b, "c2").voucherKey, "bbb");
  assert.deepEqual(voucherOf(b, "nope"), {},
    "an unissued component has no key, so no link opens it");
});

test("the desk's correction beats the projection", () => {
  const b = booking({
    components: [{ ...hotel,
      voucherFields: { hotelName: "Swissotel Al Maqam Tower B" } }],
  });
  const m = buildVoucherModel(bookingVoucherRequest(b, "c1"));
  const row = m.rows.find(([k]) => k === "Hotel");
  assert.equal(row[1], "Swissotel Al Maqam Tower B");
});

test("the voucher number lives OUTSIDE the components array", () => {
  // The console saves a booking by merging toMap(), which replaces the
  // whole array. A number stored in an element would be erased by the
  // next edit and the customer's link would 404.
  const src = read("functions/booking-voucher.js");
  assert.ok(/vouchers/.test(src));
  const app = read("server/app.js");
  assert.ok(!/voucherNumber: number2/.test(app));
  assert.ok(/vouchers: \{/.test(app),
    "the route must write the top-level vouchers map");

  const dart = read("lib/data/models/booking_crm.dart");
  assert.ok(/final Map<String, dynamic> vouchers;/.test(dart));
  // Read on the way in, never written on the way out.
  assert.ok(/vouchers: Map<String, dynamic>\.from\(/.test(dart));
  assert.ok(!/'vouchers': vouchers/.test(dart),
    "toMap must not write it — a field the client never writes cannot " +
    "be clobbered by the client");
});

test("there is exactly ONE voucher document engine", () => {
  const bv = read("functions/booking-voucher.js");
  for (const own of ["VOUCHER_TITLES", "buildVoucherPdf", "voucherRows"]) {
    assert.ok(!bv.includes(own),
      `booking-voucher.js defines ${own} — that is a second engine`);
  }
  assert.ok(/buildVoucherModel/.test(
    read("server/app.js")));
});

test("both buttons share one not-ready explanation", () => {
  const shared = read("lib/features/admin/voucher_action.dart");
  assert.ok(/VoucherNotReady/.test(shared));
  for (const caller of [
    "lib/features/admin/admin_hotel_desk.dart",
    "lib/features/admin/booking_detail.dart",
  ]) {
    const src = read(caller);
    assert.ok(/issueAndOpenVoucher\(/.test(src), caller);
    assert.ok(!/on VoucherNotReady catch/.test(src),
      `${caller} handles the 409 itself — that is the second copy`);
  }
});
