// §14 — the customer-facing service voucher.
//
// Before this, the system read suppliers' vouchers and issued none of
// its own: the customer got a quotation, an invoice, and then a WhatsApp
// message with the hotel details retyped by hand. Two things have to be
// true of the document that replaces that message. It must say what was
// actually booked — which means the supplier-identity suppression that
// is right on a quotation has to lift here, and only here. And it must
// carry no price at all: a voucher with a number on it becomes a receipt
// in the reader's mind, and a hotel that sees our selling rate has
// learned our margin.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { buildVoucherModel, voucherBlockers, issuedBooking, mergedFields,
  travellers, voucherRows } = require('../../functions/voucher-model.js');
const { buildVoucherPdf } = require('../../functions/voucher-pdf.js');
const { formatVoucherNumber, dayKey, VOUCHER_REF_PATTERN } =
  require('../../functions/doc-number.js');
const { sanitiseDocument, missingRequired, buildPrompt } =
  require('../../functions/document-extract.js');
import { pdfTextSquashed } from './pdf-text.mjs';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};
const rowsOf = (m) => Object.fromEntries(m.rows);

const HOTEL_EXTRACT = {
  confirmationNumber: '8271046395', hotelName: 'Swissotel Al Maqam',
  hotelAddress: 'Abraj Al Bait, Ibrahim Al Khalil Rd, Makkah 24231',
  hotelPhone: '+966 12 571 8000', city: 'Makkah',
  checkIn: '2026-03-01', checkOut: '2026-03-05',
  checkInTime: '15:00', checkOutTime: '12:00',
  nights: 4, rooms: 2, roomType: 'Quad, Haram view', mealPlan: 'Breakfast',
  cancellationDeadline: '2026-02-20',
  passengerNames: 'Muhammad Mukhtar Ali; Ayesha Ali; Hamza Ali',
  rateSeen: 4200, taxesSeen: 630, currencySeen: 'SAR',
  notes: 'Non-refundable after 20 Feb 2026',
};
const HOTEL_REQ = {
  number: 'MF-REQ-20260821-0007', voucherNumber: 'MF-VOU-20260821-0001',
  serviceKey: 'hotel', name: 'Muhammad Mukhtar Ali',
  phone: '+92 325 7359610', email: 'guest@example.com',
  costPkr: 180000, marginPkr: 60000, sellingPkr: 240000,
  vendorId: 'alharam', vendorName: 'Al Haram Travels',
  issuedDocument: { reference: 'HTL-99213', extracted: HOTEL_EXTRACT },
};

console.log('\n── 1. The voucher says what was actually booked ──');
{
  const m = buildVoucherModel(HOTEL_REQ);
  const r = rowsOf(m);
  check('it is a HOTEL VOUCHER, not a generic document',
    m.title === 'HOTEL VOUCHER');
  // The quotation hides the hotel name on purpose (pre-payment supplier
  // protection). A voucher that will not say which hotel is not a
  // voucher, and this is the one place that rule lifts.
  check('the hotel is NAMED — the suppression that is right on a '
    + 'quotation would make this document useless',
    r.Hotel === 'Swissotel Al Maqam');
  check('with the address a taxi driver can be shown',
    String(r.Address).includes('Ibrahim Al Khalil'));
  check('and the property\'s own reception line',
    r['Hotel reception'] === '+966 12 571 8000');
  check('check-in carries its TIME, not just its date',
    r['Check-in'] === '2026-03-01  15:00');
  check('the confirmation number is the loudest thing on the page',
    m.supplierReference === '8271046395');
  check('our own reference travels with it, so a phone call can find '
    + 'the file', m.requestNumber === 'MF-REQ-20260821-0007');
}

console.log('\n── 2. NOTHING PRICED. Not ours, not the supplier\'s ──');
{
  const m = buildVoucherModel(HOTEL_REQ);
  const flat = JSON.stringify(m);
  check('our selling price is not on it', !flat.includes('240000'));
  check('our cost is not on it', !flat.includes('180000'));
  check('our margin is not on it', !flat.includes('60000'));
  // *Seen figures are what the extractor copied off the supplier's own
  // document. They are the supplier's numbers and they are dropped at
  // the model boundary, not merely left unrendered.
  check('the supplier\'s room rate is not on it', !flat.includes('4200'));
  check('nor the supplier\'s tax line', !flat.includes('630'));
  check('no *Seen field survives into the model at all',
    !Object.keys(mergedFields(HOTEL_REQ))
      .filter((k) => /Seen$/.test(k))
      .some((k) => flat.includes(String(HOTEL_EXTRACT[k]))));
  check('and the supplier who filed the booking is not named',
    !flat.includes('Al Haram') && !flat.includes('alharam'));
}

console.log('\n── 3. …including on the rendered page ──');
{
  // Read the words actually PRINTED, not the buffer. pdfkit
  // Flate-compresses every content stream, so a check written against
  // the raw bytes passes on a document covered in prices — it is
  // asserting nothing. pdf-text.mjs inflates and decodes them back.
  const m = buildVoucherModel(HOTEL_REQ);
  const bytes = await buildVoucherPdf(m);
  const page = pdfTextSquashed(bytes);
  check('the PDF renders', bytes.length > 5000);
  check('and the extractor really is reading the page (guarding against '
    + 'a vacuously-passing absence check below)',
    page.includes('SwissotelAlMaqam') && page.includes('8271046395'));
  for (const needle of ['240000', '180000', '60000', '4200', 'PKR', 'SAR']) {
    check(`the printed page contains no "${needle}"`, !page.includes(needle));
  }
}

console.log('\n── 4. A voucher cannot be printed for a booking that does '
  + 'not exist ──');
{
  // A HELD reservation is not an ISSUED one. A held room can still be
  // released, and a traveller holding a voucher for it has been lied to.
  const held = { number: 'MF-REQ-1', serviceKey: 'hotel', name: 'A',
    vendorBooking: { reference: 'HELD-1',
      extracted: { hotelName: 'Hilton', checkIn: '2026-03-01' } } };
  check('a held reservation issues nothing',
    voucherBlockers(held).some((b) => b.includes('held reservation')));
  check('and issuedBooking refuses to see it', issuedBooking(held) === null);

  const empty = { number: 'MF-REQ-1', serviceKey: 'hotel',
    issuedDocument: { reference: 'R', extracted: { city: 'Makkah' } } };
  const b = voucherBlockers(empty);
  check('a request with no customer name says so',
    b.some((x) => x.includes('customer name')));
  check('a booking with no readable date says which field is missing',
    b.some((x) => x.includes('checkIn')));
  check('a hotel with no name says the customer would not know where '
    + 'to go', b.some((x) => x.includes('hotel name')));
  check('and the model reports itself un-issuable',
    buildVoucherModel(empty).issuable === false);
}

console.log('\n── 5. The renderer will not be talked into it either ──');
{
  // Every caller checks. A builder that would happily render a voucher
  // with no booking behind it is one refactor away from doing so.
  let threw = false;
  try {
    await buildVoucherPdf({ issuable: false, blockers: ['no booking'] });
  } catch { threw = true; }
  check('buildVoucherPdf throws on an un-issuable model', threw);
}

console.log('\n── 6. The desk\'s correction beats the AI\'s reading ──');
{
  const req = { ...HOTEL_REQ,
    issuedDocument: { extracted: { ...HOTEL_EXTRACT,
      hotelName: 'Swisotel Al Maqm', confirmationNumber: 'WRONG' } },
    voucherFields: { hotelName: 'Swissotel Al Maqam',
      confirmationNumber: '8271046395' } };
  const r = rowsOf(buildVoucherModel(req));
  check('a typed hotel name overrides a misread one',
    r.Hotel === 'Swissotel Al Maqam');
  check('a typed reference overrides a misread one',
    r['Confirmation number'] === '8271046395');

  // A typo in an override key must be a silent no-op, not a stray row —
  // and must never be a way to put a number on the page.
  const sneaky = { ...HOTEL_REQ,
    voucherFields: { sellingPkr: '999999', driverPhone: '+92 300 0000000',
      totallyMadeUp: 'x' } };
  const flat = JSON.stringify(buildVoucherModel(sneaky));
  check('an override for a field this service does not have is dropped',
    !flat.includes('999999') && !flat.includes('+92 300 0000000') &&
    !flat.includes('totallyMadeUp'));
}

console.log('\n── 7. Every service gets its own document ──');
{
  const mk = (serviceKey, extracted) => buildVoucherModel({
    number: 'MF-REQ-1', voucherNumber: 'MF-VOU-20260821-0002',
    serviceKey, name: 'Ayesha Ali',
    issuedDocument: { reference: 'R1', extracted } });

  const t = mk('transport', { confirmationNumber: 'TR-4482',
    vehicle: 'GMC Yukon', route: 'Jeddah Airport - Makkah',
    serviceDate: '2026-03-01', pickupPoint: 'JED Terminal 1, Gate 3',
    pickupTime: '02:40', dropoffPoint: 'Swissotel Al Maqam',
    dropoffTime: '04:30', driverName: 'Abdul Rahman Al-Harbi',
    driverPhone: '+966 55 123 4567', passengerCount: 5 });
  const tr = rowsOf(t);
  check('TRANSPORT is titled as one', t.title === 'TRANSPORT VOUCHER');
  // The audit's line: a transport voucher without a driver number is
  // unusable at 3am in Jeddah.
  check('the driver has a name on it', tr.Driver === 'Abdul Rahman Al-Harbi');
  check('and a mobile number that survives the sanitiser',
    tr['Driver mobile'] === '+966 55 123 4567');
  check('pick-up point and time read as one fact',
    tr['Pick-up'] === 'JED Terminal 1, Gate 3  at  02:40');
  check('and drop-off is a separate fact, not folded into a route string',
    tr['Drop-off'] === 'Swissotel Al Maqam  at  04:30');

  const v = mk('visa', { confirmationNumber: 'APP-77341',
    visaNumber: '4102938475', country: 'Saudi Arabia', visaType: 'Umrah',
    entryType: 'Single', validFrom: '2026-02-15', validUntil: '2026-04-15',
    stayDuration: '30 days', applicationStatus: 'Granted' });
  const vr = rowsOf(v);
  check('VISA gets the owner\'s "Visa Intimation Voucher" title',
    v.title === 'VISA INTIMATION VOUCHER');
  check('carrying the visa number itself, not just an app reference',
    vr['Visa number'] === '4102938475');
  check('and the validity window as one readable span',
    vr.Valid === '2026-02-15 to 2026-04-15');

  const f = mk('flight', { pnr: 'K3T9QP',
    eTicketNumbers: '0742345678901; 0742345678902', airline: 'Saudia',
    flightNumber: 'SV 727', fromAirport: 'LHE', toAirport: 'JED',
    departDate: '2026-03-01', departTime: '01:20', cabin: 'Economy',
    baggage: '2 x 23kg', ticketStatus: 'Issued',
    passengerNames: 'Ayesha Ali; Hamza Ali' });
  const fr = rowsOf(f);
  check('FLIGHT leads with the PNR', fr['Booking reference (PNR)'] === 'K3T9QP');
  check('and carries the e-ticket numbers a check-in desk asks for',
    fr['E-ticket number(s)'] === '0742345678901; 0742345678902');
  check('the route is a route, not a city',
    fr.Route === 'LHE - JED');

  const u = mk('umrah', { confirmationNumber: 'UM-2211',
    packageName: 'Executive 14 nights', makkahHotel: 'Swissotel Al Maqam',
    makkahCheckIn: '2026-03-01', makkahCheckOut: '2026-03-08',
    madinahHotel: 'Anwar Al Madinah Movenpick',
    madinahCheckIn: '2026-03-08', madinahCheckOut: '2026-03-15',
    nightsTotal: 14, pax: 4, roomType: 'Quad' });
  const ur = rowsOf(u);
  check('UMRAH names both cities\' hotels separately',
    ur['Makkah hotel'] === 'Swissotel Al Maqam' &&
    ur['Madinah hotel'] === 'Anwar Al Madinah Movenpick');
  check('with a stay span per city',
    ur['Makkah stay'] === '2026-03-01 to 2026-03-08');

  // A service nobody wrote a branch for still produces a usable page.
  const g = mk('somethingNew', { confirmationNumber: 'X-1',
    serviceDescription: 'Airport meet & greet', serviceDate: '2026-03-01' });
  check('an unknown service still gets a voucher, generically',
    g.title === 'SERVICE VOUCHER' && rowsOf(g).Service ===
      'Airport meet & greet');
}

console.log('\n── 8. Travellers ──');
{
  const m = buildVoucherModel(HOTEL_REQ);
  check('the "; "-joined extraction becomes one line per person',
    m.travellers.length === 3 && m.travellers[1].name === 'Ayesha Ali');
  check('with no passport number invented for them',
    m.travellers.every((t) => t.passport === ''));

  // Passport numbers are NEVER extracted — a passport number read off a
  // scan and stored automatically is exactly the PII this project
  // refuses to accumulate. They appear only because a person typed them
  // for this one document.
  const typed = { ...HOTEL_REQ, voucherTravellers: [
    { name: 'Muhammad Mukhtar Ali', passport: 'AB1234567' },
    { name: 'Ayesha Ali', passport: '' },
    { name: '' },
  ] };
  const t = buildVoucherModel(typed).travellers;
  check('typed travellers replace the extracted list', t.length === 2);
  check('and carry the passport that was typed',
    t[0].passport === 'AB1234567');
  check('a blank row is dropped rather than printed empty',
    t.every((p) => p.name !== ''));
  check('no schema anywhere asks an AI for a passport number',
    !buildPrompt('hotel').includes('passportNumber') &&
    !JSON.stringify(sanitiseDocument('hotel', {})).includes('passport'));
}

console.log('\n── 9. The reference the traveller quotes is stable ──');
{
  // MF-VCH- is the ACCOUNTING voucher register (a sale, a receipt, a
  // journal). Two different documents sharing a prefix is how a receipt
  // gets filed as a hotel confirmation.
  const n = formatVoucherNumber(dayKey(new Date('2026-08-21T22:30:00Z')), 7);
  check('the prefix is MF-VOU-, not the accounting register\'s MF-VCH-',
    n === 'MF-VOU-20260821-0007');
  check('and the pattern rejects an accounting voucher',
    VOUCHER_REF_PATTERN.test(n) &&
    !VOUCHER_REF_PATTERN.test('MF-VCH-20260821-0007'));
  check('the day is UTC, so the sequence cannot go backwards on a '
    + 'clock change', dayKey(new Date('2026-08-21T23:59:00Z')) === '20260821');
  check('the ten-thousandth voucher of a day widens rather than collides',
    formatVoucherNumber('20260821', 10000) === 'MF-VOU-20260821-10000');
}

console.log('\n── 10. The extractor now reads what a voucher needs ──');
{
  // stripContact nulls any value with a run of ten or more digits. That
  // heuristic was deleting the very reference numbers it exists to
  // protect: `confirmationNumber` is REQUIRED for hotel and visa, so a
  // ten-digit hotel confirmation made the whole extraction needs_review
  // for a field that was legible on the page.
  const f = sanitiseDocument('hotel', { confirmationNumber: '8271046395',
    hotelName: 'Swissotel', checkIn: '2026-03-01', checkOut: '2026-03-05' });
  check('a ten-digit hotel confirmation number survives',
    f.confirmationNumber === '8271046395');
  check('so the extraction is no longer flagged for a field that was '
    + 'there', missingRequired('hotel', f).length === 0);
  check('a 13-digit e-ticket number survives',
    sanitiseDocument('flight', { eTicketNumbers: '0742345678901' })
      .eTicketNumbers === '0742345678901');
  check('a 10-digit visa number survives',
    sanitiseDocument('visa', { visaNumber: '4102938475' }).visaNumber ===
      '4102938475');

  // The exemption is narrow: two phone fields on two services, named.
  check('the driver\'s mobile is allowed through on transport',
    sanitiseDocument('transport', { driverPhone: '+966 55 123 4567' })
      .driverPhone === '+966 55 123 4567');
  check('the hotel\'s reception line is allowed through on hotel',
    sanitiseDocument('hotel', { hotelPhone: '+966 12 571 8000' })
      .hotelPhone === '+966 12 571 8000');
  check('but a phone number in free-text notes is still stripped',
    sanitiseDocument('transport',
      { notes: 'call the office on 0300 1234567' }).notes === null);
  check('and an email address anywhere is still stripped',
    sanitiseDocument('hotel', { roomType: 'ask sales@vendor.com' })
      .roomType === null);
  check('the prompt only grants the exemption where such a field exists',
    buildPrompt('transport').includes('EXCEPTION') &&
    !buildPrompt('umrah').includes('EXCEPTION'));
  check('and it names the fields rather than opening the category',
    buildPrompt('transport').includes('"driverPhone"') &&
    !buildPrompt('transport').includes('"hotelPhone"'));
}

console.log('\n── 11. Rows a document does not carry are absent, not blank ──');
{
  const sparse = voucherRows('hotel', { confirmationNumber: 'C-1',
    hotelName: 'Hilton', checkIn: '2026-03-01' });
  const labels = sparse.map(([l]) => l);
  check('only the facts that exist become rows', labels.length === 3);
  check('no empty row is emitted for a field nobody filled',
    !labels.includes('Meal plan') && !labels.includes('Hotel reception'));
  check('a zero is not mistaken for a blank',
    voucherRows('hotel', { nights: 0, rooms: 2 })
      .some(([l, v]) => l === 'Nights' && v === '0'));
}

console.log('\n── the issued document\'s reading is filed where the voucher reads ──');
{
  // voucher-model.js reads ONLY issuedDocument.extracted; the listener
  // filed every reading under vendorBooking, so the Issue voucher button
  // answered "No service date could be read" for every request whose
  // supplier had filed an issued ticket.
  const { readFileSync } = await import('node:fs');
  const triggers = readFileSync(new URL('../../server/triggers.js', import.meta.url), 'utf8');
  check('an issued document\'s reading lands on issuedDocument',
    /b\.phase === "issued" \? "issuedDocument"\s*: "vendorBooking"/.test(triggers) &&
    /\[slot\]: \{\s*extracted: r\.fields/.test(triggers));
  const leads = readFileSync(new URL('../../functions/central-leads.js', import.meta.url), 'utf8');
  check('the Central Leads register prints calendar dates, not instants',
    /"Check-in": dateCell\(d\.checkIn/.test(leads) &&
    /"Travel Date": dateCell\(/.test(leads));
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
