// §8 — the confirmed booking reaches the customer's document.
//
// Until this, the AI reading of a supplier's voucher (§7) sat on the
// request and the customer's document still read like a quotation. So
// the desk retyped the PNR into an email, which is where wrong PNRs
// come from. The rule here: what the document says about a booking is
// what was extracted from the booking, and nothing about a booking may
// alter what the customer is charged.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { buildDocModel, bookingSection, bookingFromRequest } =
  require('../../functions/quote-doc-model.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};
const rowsOf = (s) => Object.fromEntries((s?.rows || []));

const FLIGHT = {
  service: 'flight', number: 'MF-REQ-1', customerName: 'Ahmed Raza',
  city: 'Lahore → Jeddah', adults: 2, phone: '03211234567',
  email: 'ahmed@example.com',
};
const EXTRACTED = {
  pnr: 'XY7QZ2', airline: 'Saudia', flightNumber: 'SV705',
  fromAirport: 'LHE', toAirport: 'JED', departDate: '2026-09-15',
  departTime: '02:10', arriveDate: '2026-09-15', arriveTime: '04:55',
  cabin: 'Economy', baggage: '2 x 23kg', passengerNames: 'AHMED/RAZA MR',
  ticketStatus: 'issued', fareSeen: 'SAR 1,120', taxesSeen: 'SAR 260',
};

console.log('\n── 1. The booking is on the document, first ──');
{
  // A held reservation on a request the customer has PAID for. Before
  // payment the same hold is "Reservation held — pending payment" and
  // the document stays a quotation — quotedoc.test.mjs pins that.
  const req = { ...FLIGHT, status: 'CONFIRMED',
    vendorBooking: { bookingRef: 'XY7QZ2', extracted: EXTRACTED } };
  const m = buildDocModel(req, 185000, { booking: bookingFromRequest(req) });
  check('the confirmed booking leads the document — it is what the '
    + 'customer opened it for',
    m.sections[0].title === 'Your confirmed booking');
  const r = rowsOf(m.sections[0]);
  check('with the reference a customer quotes down a phone',
    r['Booking reference'] === 'XY7QZ2');
  check('and the flight they are actually on',
    r.Airline === 'Saudia' && r.Flight === 'SV705' &&
    r.Route === 'LHE → JED');
  check('date and time read as one fact, not two half-empty rows',
    r.Departs === '2026-09-15 02:10' && r.Arrives === '2026-09-15 04:55');
  check('the quotation content is still there, underneath',
    m.sections.length > 1);
  check('and the document stops calling itself a quotation',
    m.status === 'CONFIRMED');
}

console.log('\n── 2. NOTHING a supplier priced reaches the customer ──');
{
  const req = { ...FLIGHT, vendorBooking: { extracted: EXTRACTED } };
  const m = buildDocModel(req, 185000, { booking: bookingFromRequest(req) });
  const flat = JSON.stringify(m);
  // The *Seen amounts are a SUPPLIER's numbers copied off a supplier's
  // document. The customer's total comes from the selling chain.
  check('the fare the extractor saw is not on the customer document',
    !flat.includes('1,120') && !flat.includes('SAR'));
  check('nor the taxes it saw', !flat.includes('260'));
  check('the total is the selling price, untouched by any of it',
    m.totalPkr === 185000);
}

console.log('\n── 3. Issued beats held ──');
{
  const req = {
    ...FLIGHT,
    vendorBooking: { bookingRef: 'HOLD-1',
      extracted: { ...EXTRACTED, pnr: 'HOLD-1', ticketStatus: 'on hold' } },
    issuedDocument: { reference: 'XY7QZ2', extracted: EXTRACTED },
  };
  const b = bookingFromRequest(req);
  check('the ISSUED document is what the customer is shown',
    b.issued === true && b.extracted.ticketStatus === 'issued');
  const m = buildDocModel(req, 185000, { booking: b });
  check('and it is titled as issued, not merely confirmed',
    m.sections[0].title === 'Your issued booking' && m.status === 'ISSUED');
  check('the reservation it replaced is not shown twice',
    JSON.stringify(m).split('Booking reference').length === 2);
}

console.log('\n── 4. Every service describes its own booking ──');
{
  const hotel = bookingSection('hotel', { extracted: {
    confirmationNumber: 'HTL-99213', hotelName: 'Swissotel Al Maqam',
    city: 'Makkah', checkIn: '2026-09-15', checkOut: '2026-09-20',
    nights: 5, rooms: 2, roomType: 'Double', mealPlan: 'Breakfast',
    cancellationDeadline: '2026-09-10' } }, /* paid */ true);
  const hr = rowsOf(hotel);
  check('a hotel voucher shows the stay, not a flight',
    hr.Hotel === 'Swissotel Al Maqam' && hr['Check-out'] === '2026-09-20' &&
    !('Flight' in hr));
  check('including the cancellation deadline — the one date that costs '
    + 'money if it is missed', hr.Cancellation === '2026-09-10');

  const visa = rowsOf(bookingSection('visa', { extracted: {
    confirmationNumber: 'V-1', country: 'UAE', visaType: 'visit',
    entryType: 'single', validUntil: '2026-12-01' } }));
  check('a visa shows entry type and validity',
    visa['Entry type'] === 'single' && visa['Valid until'] === '2026-12-01');

  const umrah = rowsOf(bookingSection('umrah', { extracted: {
    packageName: 'Ramadan 14N', makkahHotel: 'Swissotel',
    makkahCheckIn: '2026-03-01', makkahCheckOut: '2026-03-08',
    madinahHotel: 'Anwar Al Madinah' } }));
  check('Umrah shows BOTH cities — that is the package',
    umrah['Makkah hotel'] === 'Swissotel' &&
    umrah['Madinah hotel'] === 'Anwar Al Madinah' &&
    umrah['Makkah stay'] === '2026-03-01 → 2026-03-08');

  const transport = rowsOf(bookingSection('transport', { extracted: {
    confirmationNumber: 'TR-1', vehicle: 'HiAce', route: 'JED → Makkah',
    serviceDate: '2026-09-15', pickupTime: '06:30' } }));
  check('transport shows the vehicle and the pick-up',
    transport.Vehicle === 'HiAce' && transport['Pick-up'] ===
      '2026-09-15 06:30');

  const unknown = rowsOf(bookingSection('mystery', { extracted: {
    confirmationNumber: 'X-1', serviceDescription: 'Airport meet' } }));
  check('an unmapped service still shows its reference',
    unknown['Confirmation number'] === 'X-1');
}

console.log('\n── 5. Absence is shown as absence ──');
{
  check('no booking at all → no section, and a quotation stays a quotation',
    bookingFromRequest({ ...FLIGHT }) === null &&
    buildDocModel(FLIGHT, 185000, {}).status === 'QUOTED');
  check('an all-null extraction is not a booking',
    bookingFromRequest({ vendorBooking: {
      extracted: { pnr: null, airline: null } } }) === null);
  check('but a reference with no reading IS — the desk filed something',
    !!bookingFromRequest({ vendorBooking: { bookingRef: 'PNR-ONLY' } }));
  const partial = bookingSection('flight', { extracted: {
    pnr: 'XY7QZ2', airline: null, flightNumber: null } });
  check('a half-read document shows what was read, and no blank rows',
    partial.rows.length === 1 && partial.rows[0][1] === 'XY7QZ2');
  check('an empty section is null, never an empty box on the page',
    bookingSection('flight', { extracted: {} }) === null);
}

console.log('\n── 6. The confidentiality rules still hold ──');
{
  const req = { ...FLIGHT, vendorBooking: {
    vendorId: 'avenue', vendorName: 'Avenue Travels',
    bookingRef: 'XY7QZ2', extracted: EXTRACTED } };
  const m = buildDocModel(req, 185000, { booking: bookingFromRequest(req) });
  const flat = JSON.stringify(m);
  // The supplier filed the document; the customer must not learn who
  // they are. A customer who learns the supplier goes to the supplier.
  check('the supplier who filed the booking is NOT named on it',
    !flat.includes('Avenue') && !flat.includes('avenue'));
  check('nor is the customer\'s phone or email, which they did not ask '
    + 'to see on a document they may forward',
    !flat.includes('03211234567') && !flat.includes('ahmed@example.com'));
  // passengerNames IS shown: it is the passenger's own name on their own
  // ticket, and a name that does not match the passport is the most
  // expensive error in ticketing.
  check('the passenger name on the ticket IS shown, to be checked',
    flat.includes('AHMED/RAZA MR'));
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
