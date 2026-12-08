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
  voucherBlockers, buildVoucherModel, clipList,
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

test("a drop-off picked as a date only prints no invented hour, on a " +
  "device in any zone", () => {
  // The console keeps the picked clock as text. A drop-off picked as a
  // date with no time on a device in Jeddah is stored as Jeddah's
  // midnight, 21:00Z, which is 02:00 in Lahore: the voucher printed
  // "2026-09-21 02:00", an hour nobody chose.
  const b = booking({ components: [transfer({
    startAt: "2026-09-20T11:30:00.000Z",
    endAt: "2026-09-20T21:00:00.000Z",
    fields: { pickupPoint: "Jeddah Airport",
      dropPoint: "Swissotel Al Maqam",
      serviceDate: "2026-09-20", pickupTime: "14:30" } })] });
  const f = bookingVoucherRequest(b, "t1").issuedDocument.extracted;
  assert.equal(f.serviceDate, "2026-09-20");
  assert.equal(f.pickupTime, "14:30");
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

test("a travellers line prints the NAME on it, never the number beside " +
  "it", () => {
  // The line printed whole, so a passport number and a mobile kept in
  // the box for the desk's own use reached the hotel as part of a name.
  // The address is assembled here so that no line of this file holds
  // one.
  const address = ["bilal", "example.com"].join("@");
  const umrah = {
    id: "u1", kind: "umrah", status: "confirmed", supplierRef: "UMR-88",
    startAt: "2026-09-20T12:00:00.000Z",
    fields: { travellers: [
      "ALI KHAN - AB1234567 - 0321 5550199",
      "SARA KHAN, DOB 01/02/1990",
      "3) AYESHA KHAN (PP CD7654321)",
      "4. KHAN, UMAR",
      `BILAL KHAN Email: ${address}`,
      "5 - NOOR FATIMA Passport No. EF1122334",
      "0345 5550123",
      "MUHAMMAD ALI JR.",
      // The label of the number goes with the number, whichever of the
      // everyday forms the desk used.
      "HAMZA TARIQ Passport Number GH5566778",
      "ZAINAB TARIQ D.O.B. 03-04-2015",
      "IMRAN SHAH Cell 0333 5550144",
      "FARAH SHAH + 2 children",
      // A line that starts with its number still has a traveller on it.
      "JK9988776 OMAR FAROOQ",
      "Passport No. LM4455667 - HINA FAROOQ",
      "0312 5550177 mobile",
    ].join("\n") },
  };
  const req = bookingVoucherRequest(booking({ components: [umrah] }), "u1");
  assert.equal(req.issuedDocument.extracted.passengerNames,
    "ALI KHAN; SARA KHAN; AYESHA KHAN; KHAN, UMAR; BILAL KHAN; " +
    "NOOR FATIMA; MUHAMMAD ALI JR.; HAMZA TARIQ; ZAINAB TARIQ; " +
    "IMRAN SHAH; FARAH SHAH; OMAR FAROOQ; HINA FAROOQ",
    "names only: a comma inside a name stays, a line that is only a " +
    "number is dropped, a line that is only a name prints as typed");
  const model = buildVoucherModel(req);
  assert.deepEqual(model.travellers.map((t) => t.name), [
    "ALI KHAN", "SARA KHAN", "AYESHA KHAN", "KHAN, UMAR", "BILAL KHAN",
    "NOOR FATIMA", "MUHAMMAD ALI JR.", "HAMZA TARIQ", "ZAINAB TARIQ",
    "IMRAN SHAH", "FARAH SHAH", "OMAR FAROOQ", "HINA FAROOQ"]);
  const printed = JSON.stringify(model);
  for (const secret of ["AB1234567", "5550199", "01/02/1990", "CD7654321",
    "EF1122334", "5550123", "example.com", "DOB", "Passport", "GH5566778",
    "03-04-2015", "D.O.B", "5550144", "Cell", "children", "JK9988776",
    "LM4455667", "5550177", "mobile"]) {
    assert.ok(!printed.includes(secret), `${secret} reached the voucher`);
  }
  // A label is only a label in front of a number: these are surnames.
  const plain = bookingVoucherRequest(booking({ components: [{ ...umrah,
    fields: { travellers: "KIM NO\nSARA ID\nJK9988776 KIM NO" } }] }), "u1");
  assert.equal(plain.issuedDocument.extracted.passengerNames,
    "KIM NO; SARA ID; KIM NO");
});

test("one enormous Travellers line cannot hold the server", () => {
  // Each of these took 16 to 190 seconds before the line was bounded,
  // and the mapper runs inside the API on every open of the voucher.
  // The limit here is generous on purpose: a loaded machine must not
  // fail it, and the unbounded rule missed it by a factor of ten.
  const lines = [
    "ALI " + "-".repeat(200000) + "x 1",
    "A".repeat(200000) + " 1",
    "ALI" + " ".repeat(200000) + "x 1",
    " ".repeat(200000) + "ALI KHAN 0300 5550111",
  ];
  const started = Date.now();
  const names = lines.map((line) => bookingVoucherRequest(booking({
    components: [{ id: "u1", kind: "umrah", status: "confirmed",
      supplierRef: "UMR-88", startAt: "2026-09-20T12:00:00.000Z",
      fields: { travellers: line } }] }), "u1")
    .issuedDocument.extracted.passengerNames);
  const took = Date.now() - started;
  assert.ok(took < 2000, `${took} ms for four lines`);
  // What prints is still a name of at most 80 characters, no number.
  for (const name of names) {
    assert.ok(name.length <= 80, `${name.length} characters`);
    assert.ok(!/\d/.test(name), "a number reached the voucher");
  }
  assert.equal(names[2], "ALI");
  assert.equal(names[3], "ALI KHAN");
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

test("a tour's head count is a figure the desk typed, never the " +
  "leading digits of something else", () => {
  // parseInt read "2+1" as 2 adults and "1.5" as 1 infant. A count is
  // one to three digits; anything else is left off, not guessed.
  const pax = (counts) => bookingVoucherRequest(booking({ components: [
    { ...tour, fields: { destination: "Baku", ...counts } }] }), "c7")
    .issuedDocument.extracted.pax;
  assert.equal(pax({ adults: "2+1", children: "1" }), "1 child");
  assert.equal(pax({ adults: "1" }), "1 adult");
  assert.equal(pax({ adults: " 3 ", children: 2, infants: "1" }),
    "3 adults, 2 children, 1 infant");
  assert.equal(pax({ adults: "2+1" }), undefined);
  assert.equal(pax({ adults: "2", infants: "1.5" }), "2 adults");
  assert.equal(pax({ adults: "2", infants: "1234567" }), "2 adults");
  assert.equal(pax({ adults: "two", children: "0" }), undefined);
});

test("a tour's long Included and Not included lists print to the end",
  () => {
    // 160 characters cut a 290-character list mid-word ("Airport
    // tran") with nothing to say there had been more.
    const inc = ("Airport transfer, daily breakfast, city tour of Baku, " +
      "Gobustan day trip, ").repeat(4).slice(0, -2);
    const exc = "Flights, visa fees, lunches, dinners, tips, laundry, "
      .repeat(4).slice(0, -2);
    assert.equal(inc.length, 290);
    assert.equal(exc.length, 210);
    const long = { ...tour, fields: { ...tour.fields, inclusions: inc,
      exclusions: exc, accommodation: inc } };
    const m = buildVoucherModel(bookingVoucherRequest(
      booking({ components: [long] }), "c7"));
    const value = (label) => m.rows.find(([k]) => k === label)[1];
    assert.equal(value("Included"), inc);
    assert.equal(value("Not included"), exc);
    assert.equal(value("Hotels"), inc);
    // Every other row keeps its own limit.
    const wordy = { ...tour, fields: { ...tour.fields,
      packageName: "P".repeat(400) } };
    const short = buildVoucherModel(bookingVoucherRequest(
      booking({ components: [wordy] }), "c7"));
    assert.equal(short.rows.find(([k]) => k === "Package")[1].length, 160);
  });

test("a list too long for the page ends on a whole item and says how " +
  "many were left off", () => {
  const items = Array.from({ length: 150 },
    (_, i) => `Day ${i + 1} excursion with lunch`);
  const typed = { ...tour, fields: { ...tour.fields,
    inclusions: items.join(", ") } };
  const m = buildVoucherModel(bookingVoucherRequest(
    booking({ components: [typed] }), "c7"));
  const row = m.rows.find(([k]) => k === "Included")[1];
  assert.ok(row.length <= 1200, `${row.length} characters`);
  const note = / \(\+(\d+) more\)$/.exec(row);
  assert.ok(note, "the row must say that there was more");
  const printed = row.slice(0, note.index).split(", ");
  assert.deepEqual(printed, items.slice(0, printed.length),
    "every printed item is whole and in order");
  assert.equal(printed.length + Number(note[1]), items.length,
    "the count is the number of items left off");
  // Text that has been cut once is not cut again.
  assert.equal(clipList(row), row);
  // No separator to stop at: a whole word, and a plain note.
  const run = clipList("word ".repeat(400));
  assert.ok(run.length <= 1200);
  assert.ok(/ word \(cut short\)$/.test(run), run.slice(-30));
  // Cut at the end of a line, what is left is counted in lines.
  const hotels = Array.from({ length: 60 },
    (_, i) => `Hotel ${i + 1}, Makkah`).join("\n");
  const cut = clipList(hotels);
  const tail = / \(\+(\d+) more\)$/.exec(cut);
  assert.equal(cut.slice(0, tail.index).split("\n").length +
    Number(tail[1]), 60);
  // A comma INSIDE a figure is not a place to stop: "SAR 1" is a
  // price the desk never typed.
  const priced = "Airport transfers by coach; daily breakfast; "
    .repeat(30).slice(0, 1150) + " Visa fee up to SAR 1,200 per " +
    "person, then a city tour, then a farewell dinner by the sea";
  assert.ok(priced.length > 1200);
  // The figure's own comma is the last one the row has room for.
  const inFigure = priced.indexOf("1,200") + 1;
  assert.ok(inFigure <= 1184 && priced.indexOf(",", inFigure + 1) > 1184);
  const fee = clipList(priced);
  assert.ok(!/SAR 1 \(/.test(fee), fee.slice(-40));
  assert.ok(/breakfast \(\+3 more\)$/.test(fee), fee.slice(-40));
  // The figure counts as part of ONE item among those left off.
  const prices = Array.from({ length: 150 },
    (_, i) => `Visa fee SAR 1,${200 + i} per person`);
  const some = clipList(prices.join(", "));
  const more = / \(\+(\d+) more\)$/.exec(some);
  assert.deepEqual(some.slice(0, more.index).split(", "),
    prices.slice(0, 150 - Number(more[1])));
  // Ticket numbers typed with bare commas are still a list.
  const bare = clipList(Array.from({ length: 120 },
    (_, i) => String(2142400000000 + i)).join(","));
  assert.ok(/,2142400000083 \(\+36 more\)$/.test(bare), bare.slice(-40));
  // So are short figures that run together with nothing else between
  // them: better whole room numbers than the label alone.
  const rooms = clipList("Rooms: " + Array.from({ length: 400 },
    (_, i) => String(101 + i)).join(","));
  assert.ok(/,\d{3} \(\+\d+ more\)$/.test(rooms), rooms.slice(-40));
  assert.ok(rooms.length > 1100, `${rooms.length} characters`);
  // Sentences with one comma near the start printed "Breakfast daily
  // (+1 more)": 25 characters of 1,522. Ending on a whole word keeps
  // the page full, and the note says what happened.
  const prose = "Breakfast daily, then the guide meets the group at " +
    "the hotel. " + ("The coach leaves at nine and returns before " +
    "sunset each day of the tour. ").repeat(20);
  const told = clipList(prose);
  assert.ok(told.length > 1100 && told.length <= 1200,
    `${told.length} characters`);
  assert.ok(/ \S+ \(cut short\)$/.test(told), told.slice(-40));
  assert.ok(prose.startsWith(told.slice(0, -" (cut short)".length)));
  assert.equal(clipList(told), told);
  // A list whose last item is merely long still ends between items.
  const two = clipList(`${"A ".repeat(400)}, ${"B ".repeat(450)}`);
  assert.ok(/A \(\+1 more\)$/.test(two), two.slice(-30));
  // And a short text is never touched.
  assert.equal(clipList("  Breakfast, transfers  "), "Breakfast, transfers");
  assert.equal(clipList(""), "");
  assert.equal(clipList(null), "");
});

test("the desk's correction of a list gets the same room", () => {
  const inc = Array.from({ length: 40 }, (_, i) => `Item ${i + 1}`)
    .join(", ");
  assert.ok(inc.length > 300);
  const b = booking({ components: [{ ...tour,
    voucherFields: { inclusions: inc } }] });
  const m = buildVoucherModel(bookingVoucherRequest(b, "c7"));
  assert.equal(m.rows.find(([k]) => k === "Included")[1], inc);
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

// Thirteen digits each, as an airline prints them.
const ticketNumbers = (n) => Array.from({ length: n },
  (_, i) => String(2142400000000 + i));
const eTickets = (component) => buildVoucherModel(bookingVoucherRequest(
  booking({ components: [component] }), component.id))
  .rows.find(([k]) => k === "E-ticket number(s)")[1];

test("a group's 25 ticket numbers all print, and each one whole", () => {
  // One per line is 349 characters. The row stopped at 160: eleven
  // numbers and then "214240", half of the twelfth.
  const all = ticketNumbers(25);
  for (const separator of ["\n", ", ", "; "]) {
    const row = eTickets({ ...groupTicket, fields: {
      ...groupTicket.fields, ticketNumbers: all.join(separator) } });
    assert.equal(row, all.join(separator));
  }
  // The same row on an ordinary flight.
  assert.equal(eTickets({ ...flight, fields: { ...flight.fields,
    ticketNumbers: all.join("\n") } }), all.join("\n"));
});

test("more ticket numbers than a page holds: whole numbers, then how " +
  "many are missing", () => {
  // A row is printed as one block and cannot break across pages, so a
  // list has a ceiling in lines as well as in characters.
  const all = ticketNumbers(120);
  for (const separator of ["\n", ", "]) {
    const row = eTickets({ ...groupTicket, fields: {
      ...groupTicket.fields, ticketNumbers: all.join(separator) } });
    const note = / \(\+(\d+) more\)$/.exec(row);
    assert.ok(note, "the row must say that there was more");
    const printed = row.slice(0, note.index).split(separator);
    assert.ok(printed.length >= 40, `${printed.length} numbers printed`);
    assert.deepEqual(printed, all.slice(0, printed.length),
      "no number is split and none is skipped");
    assert.equal(printed.length + Number(note[1]), 120);
    assert.ok(row.length <= 1200);
    assert.ok(row.split("\n").length <= 45, "one page at most");
  }
});

test("a group ticket with a way back prints the return flight, day and " +
  "hour", () => {
  const back = { ...groupTicket,
    // 23:10 on 17 November, Pakistan time.
    endAt: "2026-11-17T18:10:00.000Z",
    fields: { ...groupTicket.fields, returnFlightNo: "SV-734" } };
  const r = bookingVoucherRequest(booking({ components: [back] }), "c8");
  const f = r.issuedDocument.extracted;
  assert.equal(f.returnFlightNumber, "SV-734");
  assert.equal(f.returnDepartDate, "2026-11-17");
  assert.equal(f.returnDepartTime, "23:10");
  assert.equal(f.returnFlightNo, undefined, "the spec key must not survive");
  const rows = Object.fromEntries(buildVoucherModel(r).rows);
  assert.equal(rows["Return flight"], "SV-734");
  assert.equal(rows["Return departs"], "2026-11-17  23:10");
  assert.equal(rows["Departs"], "2026-11-03  02:30");
});

test("'Arrives' prints what the desk typed, on a group ticket and on a " +
  "flight", () => {
  // The form files the box as `arriveAt`; the row reads `arriveDate`,
  // so the arrival a family waits on at Jeddah never printed.
  for (const leg of [groupTicket, flight]) {
    const typed = { ...leg, fields: { ...leg.fields,
      arriveAt: "3 Nov 06:05" } };
    const r = bookingVoucherRequest(
      booking({ components: [typed] }), leg.id);
    assert.equal(r.issuedDocument.extracted.arriveDate, "3 Nov 06:05");
    assert.equal(r.issuedDocument.extracted.arriveAt, undefined,
      "the spec key must not survive");
    const rows = Object.fromEntries(buildVoucherModel(r).rows);
    assert.equal(rows["Arrives"], "3 Nov 06:05");
  }
  // Left empty, the row stays off the page.
  const rows = Object.fromEntries(buildVoucherModel(bookingVoucherRequest(
    booking({ components: [groupTicket] }), "c8")).rows);
  assert.equal(rows["Arrives"], undefined);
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

// ── What the operations boards add to a booking ─────────────────────────
//
// The Transport dispatch board writes a driver's name and phone onto a
// transfer, the booking form gains airport, terminal, flight number and
// flight time, and both boards keep their own state in a top-level `ops`
// map. Only the driver's name and phone are meant to reach a voucher;
// everything else must leave it exactly as it was.
const BOARD_NOW = new Date("2026-12-08T09:00:00Z");

test("a transfer's driver prints as Driver and Driver mobile", () => {
  const b = booking({ components: [transfer({ fields: {
    ...transfer().fields,
    driverName: "Naveed Akhtar", driverContact: "+92 312 0000000",
  } })] });
  const m = buildVoucherModel(bookingVoucherRequest(b, "t1"),
    { now: BOARD_NOW });
  const rows = Object.fromEntries(m.rows);
  assert.equal(rows.Driver, "Naveed Akhtar");
  assert.equal(rows["Driver mobile"], "+92 312 0000000");
});

test("airport, terminal, flight number and flight time print nothing new",
  () => {
    const plain = booking({ components: [transfer()] });
    const flown = booking({ components: [transfer({ fields: {
      ...transfer().fields,
      airport: "JED", terminal: "1", flightNo: "SV 9739", flightTime: "15:30",
    } })] });
    const a = buildVoucherModel(bookingVoucherRequest(plain, "t1"),
      { now: BOARD_NOW });
    const b = buildVoucherModel(bookingVoucherRequest(flown, "t1"),
      { now: BOARD_NOW });
    assert.deepEqual(b.rows, a.rows, "the same rows");
    assert.equal(b.notes, a.notes, "the same notes");
    assert.deepEqual(b.blockers, a.blockers);
    assert.deepEqual(b.travellers, a.travellers);
    const printed = JSON.stringify(b);
    for (const typed of ["SV 9739", "15:30", "Terminal"]) {
      assert.ok(!printed.includes(typed), `${typed} reached the voucher`);
    }
  });

test("a booking's ops map gives the same voucher as none", () => {
  const ops = {
    t1: {
      status: "onTheWay", day: "2026-09-20",
      statusAt: "2026-09-20T09:15:02.120Z",
      statusBy: "sana.khalid@example.test", statusByName: "Sana Khalid",
      reason: "Flight delayed by two hours",
      history: [{ action: "advance", from: "driverAssigned", to: "onTheWay",
        at: "2026-09-20T09:15:02.120Z", by: "sana.khalid@example.test",
        byName: "Sana Khalid" }],
      notes: [{ at: "2026-09-20T08:50:11.000Z",
        by: "sana.khalid@example.test", byName: "Sana Khalid",
        headline: "Flight delayed", text: "Now arrives 15:35, was 14:05." }],
    },
    c1: { status: "checkedIn", day: "2026-09-20",
      checkedInAt: "2026-09-20T12:10:44.300Z" },
  };
  const plain = booking({ components: [transfer(), hotel] });
  const marked = booking({ components: [transfer(), hotel], ops });
  for (const id of ["t1", "c1"]) {
    const a = bookingVoucherRequest(plain, id);
    const b = bookingVoucherRequest(marked, id);
    assert.deepEqual(b, a, `${id}: the same request`);
    assert.deepEqual(buildVoucherModel(b, { now: BOARD_NOW }),
      buildVoucherModel(a, { now: BOARD_NOW }), `${id}: the same voucher`);
    assert.deepEqual(bookingVoucherBlockers(marked, id),
      bookingVoucherBlockers(plain, id));
  }
  const printed = JSON.stringify(buildVoucherModel(
    bookingVoucherRequest(marked, "t1"), { now: BOARD_NOW }));
  for (const staffOnly of ["Flight delayed", "Sana Khalid", "onTheWay"]) {
    assert.ok(!printed.includes(staffOnly), `${staffOnly} reached the voucher`);
  }
});
