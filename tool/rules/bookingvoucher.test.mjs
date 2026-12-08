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

const transfer = (over = {}) => ({
  id: "t1",
  kind: "transport",
  status: "confirmed",
  supplierRef: "TRN-2210",
  supplierName: "Al Haramain Transport",
  // 09:30Z is 14:30 in Lahore; 11:00Z is 16:00.
  startAt: "2026-09-20T09:30:00.000Z",
  endAt: "2026-09-20T11:00:00.000Z",
  fields: {
    pickupPoint: "Jeddah Airport", dropPoint: "Swissotel Al Maqam",
    vehicle: "GMC", pax: "6", driverContact: "0500000000",
  },
  ...over,
});

test("a transfer's voucher carries its pick-up and drop-off HOURS", () => {
  // The instants were stored and the voucher printed a place with no
  // time: a driver and a family were given a date and left to guess.
  const b = booking({ components: [transfer()] });
  const f = bookingVoucherRequest(b, "t1").issuedDocument.extracted;
  assert.equal(f.serviceDate, "2026-09-20");
  assert.equal(f.pickupTime, "14:30");
  assert.equal(f.dropoffTime, "16:00");
  assert.equal(f.dropoffPoint, "Swissotel Al Maqam");
  const model = buildVoucherModel(bookingVoucherRequest(b, "t1"));
  const text = JSON.stringify(model);
  assert.ok(text.includes("14:30"), "the pick-up hour must be printed");
  assert.ok(text.includes("16:00"), "the drop-off hour must be printed");
});

test("a drop-off on another day says which day", () => {
  // 21:15Z on the 20th is 02:15 on the 21st in Lahore. "02:15" alone
  // would read as the same night as the pick-up.
  const b = booking({ components: [
    transfer({ endAt: "2026-09-20T21:15:00.000Z" })] });
  const f = bookingVoucherRequest(b, "t1").issuedDocument.extracted;
  assert.equal(f.dropoffTime, "2026-09-21 02:15");
});

test("a transfer saved with a date only prints no invented hour", () => {
  // Local midnight is a bare date: no 00:00 is made up for it.
  const b = booking({ components: [transfer({
    startAt: "2026-09-19T19:00:00.000Z", endAt: undefined })] });
  const f = bookingVoucherRequest(b, "t1").issuedDocument.extracted;
  assert.equal(f.serviceDate, "2026-09-20");
  assert.equal(f.pickupTime, undefined);
  assert.equal(f.dropoffTime, undefined);
});

test("a time the desk typed itself is never overwritten", () => {
  const b = booking({ components: [transfer({
    fields: { pickupPoint: "Jeddah Airport", pickupTime: "15:00" } })] });
  const f = bookingVoucherRequest(b, "t1").issuedDocument.extracted;
  assert.equal(f.pickupTime, "15:00");
});

test("the travellers typed on a package booking reach its voucher", () => {
  // The booking field is `travellers`, one per line; the engine reads
  // `passengerNames`. The names never reached the document.
  const umrah = {
    id: "u1", kind: "umrah", status: "confirmed", supplierRef: "UMR-88",
    supplierName: "Operator", startAt: "2026-09-20T12:00:00.000Z",
    endAt: "2026-09-27T06:00:00.000Z",
    fields: { travellers: "AYESHA KHAN\nBILAL KHAN\n\n  SARA KHAN " },
  };
  const req = bookingVoucherRequest(booking({ components: [umrah] }), "u1");
  const f = req.issuedDocument.extracted;
  assert.equal(f.passengerNames, "AYESHA KHAN; BILAL KHAN; SARA KHAN");
  assert.equal(f.travellers, undefined, "the spec key must not survive");
  const model = buildVoucherModel(req);
  const text = JSON.stringify(model);
  for (const n of ["AYESHA KHAN", "BILAL KHAN", "SARA KHAN"]) {
    assert.ok(text.includes(n), `${n} must be printed`);
  }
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

const tour = {
  id: "c7",
  kind: "tour",
  status: "confirmed",
  supplierRef: "TUR-2291",
  supplierName: "Anatolia DMC",
  // Local midnight on 5 and 12 October, Pakistan time.
  startAt: "2026-10-04T19:00:00.000Z",
  endAt: "2026-10-11T19:00:00.000Z",
  fields: {
    destination: "Istanbul and Cappadocia", packageName: "Turkey 7 nights",
    adults: "2", children: "1", infants: "0", nights: "7",
    accommodation: "4-star hotels", inclusions: "Breakfast, transfers",
    travellers: "AYESHA KHAN\nBILAL KHAN\nSARA KHAN",
  },
};

const groupTicket = {
  id: "c8",
  kind: "groupTicket",
  status: "confirmed",
  supplierRef: "GRP7QX",
  supplierName: "Saudia",
  // 02:30 on 3 November, Pakistan time.
  startAt: "2026-11-02T21:30:00.000Z",
  fields: {
    airline: "Saudia", flightNo: "SV-735", from: "Lahore", to: "Jeddah",
    ticketNumbers: "065-1112223334",
  },
};

test("a TOUR on a booking can be vouched for: its travel dates reach " +
  "the fields a tour voucher needs", () => {
  // The dates went to `serviceDate`, the engine asks a tour for
  // `startDate`, and every tour was refused with "No service date
  // could be read" however completely the desk had filled it in.
  const r = bookingVoucherRequest(booking({ components: [tour] }), "c7");
  assert.equal(r.serviceKey, "tour");
  assert.deepEqual(voucherBlockers(r), []);
  const f = r.issuedDocument.extracted;
  assert.equal(f.startDate, "2026-10-05");
  assert.equal(f.endDate, "2026-10-12");
  assert.equal(f.serviceDate, undefined);
  // The booking form's names, renamed to the ones the voucher prints.
  assert.equal(f.destinations, "Istanbul and Cappadocia");
  assert.equal(f.hotels, "4-star hotels");
  assert.equal(f.pax, "2 adults, 1 child");
  assert.equal(f.passengerNames, "AYESHA KHAN; BILAL KHAN; SARA KHAN");
  const m = buildVoucherModel(r);
  assert.equal(m.title, "TOUR VOUCHER");
  assert.equal(m.issuable, true);
});

test("a tour's head-count the desk typed itself is kept", () => {
  const typed = { ...tour, fields: { ...tour.fields, pax: "3 guests" } };
  const f = bookingVoucherRequest(booking({ components: [typed] }), "c7")
    .issuedDocument.extracted;
  assert.equal(f.pax, "3 guests");
});

test("a GROUP TICKET on a booking is an air ticket: flight date, hour, " +
  "PNR and the engine's field names", () => {
  // Same refusal as the tour: the date went to `serviceDate`, the
  // engine asks a group ticket for `departDate`.
  const r = bookingVoucherRequest(
    booking({ components: [groupTicket] }), "c8");
  assert.equal(r.serviceKey, "groupTicket");
  assert.deepEqual(voucherBlockers(r), []);
  const f = r.issuedDocument.extracted;
  assert.equal(f.departDate, "2026-11-03");
  assert.equal(f.departTime, "02:30");
  assert.equal(f.flightNumber, "SV-735");
  assert.equal(f.fromAirport, "Lahore");
  assert.equal(f.toAirport, "Jeddah");
  assert.equal(f.eTicketNumbers, "065-1112223334");
  assert.equal(f.pnr, "GRP7QX");
  const m = buildVoucherModel(r);
  assert.equal(m.title, "E-TICKET VOUCHER");
  assert.equal(m.issuable, true);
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
