// The customer's quotation must say what the customer asked for.
//
// ── WHAT THE AUDIT FOUND ───────────────────────────────────────────────
//
// Three defects, all of them visible to the customer, all of them on
// every document the business sends:
//
//   1. Passenger counts were wrong on every service. `pax()` read only
//      `adults`; the desk intake writes `pax`. A hotel request for six
//      guests and two children printed "Guests = 2 Children", and a
//      desk-raised flight printed no passenger row at all.
//   2. A flight with no route printed the destination city under a
//      "Route" label — "Route: Jeddah", an itinerary missing its origin.
//   3. The Umrah tab has no "Package tier" column (its builder folds
//      packageTier into "Hotel category"), so the composer's fallback
//      printed the SAME value twice and lost the tier the operator
//      typed.
//
// ── AND ONE THAT COST MEGABYTES ────────────────────────────────────────
//
// pdfkit caches an image only when `src` is a STRING. The header chrome
// handed it a fresh Buffer on every `pageAdded`, so a 25-page quotation
// carried 50 copies of the logo — 1.5 MB, sent over WhatsApp media on a
// Pakistani mobile connection.
import { buildDocModel } from '../../functions/quote-doc-model.js';
import { openDocument, finish } from '../../functions/doc-theme.js';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

/** Every rendered key/value row, flattened across sections. */
const rows = (model) => {
  const out = [];
  for (const s of model.sections) for (const r of (s.rows || [])) out.push(r);
  return out;
};
const cell = (model, key) => {
  const hit = rows(model).find((r) => r[0] === key);
  return hit ? String(hit[1]) : null;
};
const model = (service, details, city) =>
  buildDocModel({ service, number: 'MF-REQ-TEST', city, details }, 100000, {});

console.log('\nquotation — passenger counts come from the field the desk writes');

{
  // The exact shape the audit reproduced: the desk asks for "Guests"
  // (key `pax`) and, separately, "Children".
  const m = model('Hotel', { pax: 6, children: 2, checkIn: '2026-09-01',
    checkOut: '2026-09-05', rooms: 2 }, 'Makkah');
  check('a hotel request for 6 guests prints 6 adults',
    /6 Adults/.test(cell(m, 'Guests') || ''),
    `printed "${cell(m, 'Guests')}"`);
  check('and still prints the children',
    /2 Children/.test(cell(m, 'Guests') || ''));
  check('the price panel carries the same count',
    /6 Adults/.test(m.paxSummary), `paxSummary "${m.paxSummary}"`);
}
{
  // This one printed NOTHING: kv() drops a row whose value is empty,
  // so a desk-raised flight quotation had no passenger line at all.
  const m = model('Air Ticket', { pax: 3, departDate: '2026-09-01' },
    'Lahore → Jeddah');
  check('a desk-raised flight prints its passenger row',
    cell(m, 'Passengers') !== null,
    'the row was dropped entirely');
  check('and the count is right', /3 Adults/.test(cell(m, 'Passengers') || ''));
}
{
  const m = model('Umrah', { pax: 4, children: 2, makkahNights: 5 }, 'Makkah');
  check('umrah counts pilgrims', /4 Adults/.test(cell(m, 'Travellers') || ''),
    `printed "${cell(m, 'Travellers')}"`);
}
{
  // `adults` must still win where a public form sends it — the fallback
  // is a fallback, not a replacement.
  const m = model('Hotel', { adults: 2, pax: 9, children: 1,
    checkIn: '2026-09-01', checkOut: '2026-09-02' }, 'Madinah');
  check('an explicit adults count still wins over pax',
    /2 Adults/.test(cell(m, 'Guests') || ''),
    `printed "${cell(m, 'Guests')}"`);
}

console.log('\nquotation — a city is not a route');

{
  const m = model('Air Ticket', { pax: 2, departDate: '2026-09-01' },
    'Lahore → Jeddah');
  check('a real route is labelled Route', cell(m, 'Route') === 'Lahore → Jeddah');
  check('and no Destination row duplicates it', cell(m, 'Destination') === null);
}
{
  const m = model('Air Ticket', { pax: 2, departDate: '2026-09-01' }, 'Jeddah');
  check('a bare city is labelled Destination', cell(m, 'Destination') === 'Jeddah');
  check('and is never called a Route', cell(m, 'Route') === null,
    'an itinerary missing its origin read as a complete route');
}

console.log('\nquotation — the package tier is the operator\'s, not an echo');

{
  const m = model('Umrah', { pax: 4, packageTier: 'Executive',
    hotelCategory: '5-star', makkahNights: 5 }, 'Makkah');
  check('the typed tier survives to the document',
    cell(m, 'Package tier') === 'Executive',
    `printed "${cell(m, 'Package tier')}"`);
  check('and the hotel category is still its own row',
    cell(m, 'Hotel category') === '5-star');
}
{
  const m = model('Umrah', { pax: 4, hotelCategory: '5-star',
    makkahNights: 5 }, 'Makkah');
  check('with no tier typed, the category is NOT echoed as one',
    cell(m, 'Package tier') === null,
    `printed "${cell(m, 'Package tier')}" twice on one page`);
  check('the category itself still renders',
    cell(m, 'Hotel category') === '5-star');
}

console.log('\nquotation PDF — one logo per document, not one per page');

{
  const build = async (pages) => {
    const ctx = openDocument({ docType: 'QUOTATION', number: 'MF-REQ-TEST',
      status: 'QUOTED' });
    for (let i = 1; i < pages; i++) ctx.doc.addPage();
    const buf = await finish(ctx);
    return {
      bytes: buf.length,
      images: (buf.toString('latin1').match(/\/Subtype\s*\/Image/g) || []).length,
      pages: (buf.toString('latin1').match(/\/Type\s*\/Page[^s]/g) || []).length,
    };
  };
  const one = await build(1);
  const many = await build(25);
  check('a 25-page document really is 25 pages', many.pages === 25,
    `${many.pages} pages`);
  check('it embeds no more image objects than a 1-page document',
    many.images === one.images,
    `${many.images} vs ${one.images} — the logo is re-embedded per page`);
  // 1.5 MB before this fix. The cap is deliberately loose: it must catch
  // per-page embedding, not police ordinary growth.
  check('and stays far under the size a per-page embed produced',
    many.bytes < 200_000,
    `${many.bytes} bytes for 25 pages`);
}

console.log("\nquotation — a supplier's note is never the customer's");
{
  // The supplier's Notes cell was printed as "Notes from our team".
  const note = 'net rate, add your margin — call Ahmed 0501234567';
  const m = buildDocModel({ service: 'Hotel', number: 'MF-REQ-NOTE',
    city: 'Makkah', details: { pax: 2, checkIn: '2026-09-01',
      checkOut: '2026-09-03' } }, 100000,
    { quote: { notes: note, inclusions: 'Breakfast', validity: '2026-08-30' } });
  const text = JSON.stringify(m);
  check("the supplier's note is nowhere on the customer's document",
    !text.includes('add your margin') && !text.includes('0501234567'));
  check('no section claims it as ours',
    !m.sections.some((s) => /Notes from our team/.test(s.title || '')));
  check('the inclusions the customer should see still are',
    m.sections.some((s) => s.title === 'Included services'));
}

console.log('\nquotation — a hold before payment is a hold, not a confirmation');
{
  const held = { vendorBooking: { bookingRef: 'HLD-77',
    extracted: { confirmationNumber: 'HLD-77', hotelName: 'Swissotel Al Maqam',
      city: 'Makkah', checkIn: '2026-09-01', checkOut: '2026-09-03' } } };
  const base = { service: 'Hotel', number: 'MF-REQ-HOLD', city: 'Makkah',
    details: { pax: 2, checkIn: '2026-09-01', checkOut: '2026-09-03' } };
  const { bookingFromRequest } = await import('../../functions/quote-doc-model.js');

  const unpaid = { ...base, ...held, status: 'PAYMENT_PENDING' };
  const mu = buildDocModel(unpaid, 100000,
    { booking: bookingFromRequest(unpaid) });
  check('an unpaid hold is still a QUOTED document', mu.status === 'QUOTED',
    mu.status);
  check('and says it is a hold pending payment',
    mu.sections[0] && /held/i.test(mu.sections[0].title) &&
    /pending payment/i.test(mu.sections[0].title), mu.sections[0]?.title);
  check('and does not name the hotel before payment',
    !JSON.stringify(mu).includes('Swissotel'));
  check('but does carry the confirmation number the customer can quote',
    cell(mu, 'Confirmation number') === 'HLD-77');

  const paid = { ...base, ...held, status: 'CONFIRMED' };
  const mp = buildDocModel(paid, 100000, { booking: bookingFromRequest(paid) });
  check('once paid it is CONFIRMED', mp.status === 'CONFIRMED');
  check('titled as the confirmed booking',
    /Your confirmed booking/.test(mp.sections[0]?.title || ''));
  check('and the hotel is named', cell(mp, 'Hotel') === 'Swissotel Al Maqam');

  const issued = { ...base, status: 'PAYMENT_PENDING',
    issuedDocument: { reference: 'ISS-9', extracted: {
      confirmationNumber: 'ISS-9', hotelName: 'Swissotel Al Maqam' } } };
  const mi = buildDocModel(issued, 100000,
    { booking: bookingFromRequest(issued) });
  check('an issued document is ISSUED whatever the status field says',
    mi.status === 'ISSUED' && /issued booking/.test(mi.sections[0]?.title || ''));
}

console.log('\nquotation — one number on both channels, and the final rate reaches them');
{
  const { readFileSync } = await import('node:fs');
  const root = new URL('../..', import.meta.url).pathname;
  const email = readFileSync(`${root}/functions/customer-email.js`, 'utf8');
  const app = readFileSync(`${root}/server/app.js`, 'utf8');
  const desk = readFileSync(
    `${root}/lib/features/admin/admin_hotel_desk.dart`, 'utf8');
  check('the approval email stamps the quotation before building its PDF',
    /stampQuotation\(db, requestId, after, rate\)/.test(email) &&
    /quotationLabel: stamp\.revision \? stamp\.label : ""/.test(email));
  check('and so does Email quotation',
    (app.match(/quotationLabel: stamp\.revision \? stamp\.label : ""/g) || [])
      .length >= 2, 'the /quote-pdf route and the emailQuote action');
  check('Set final rate writes the request, not only the tracker',
    /confirmedRatePkr: rate,/.test(desk) &&
    /'sellingPkr': confirmedRatePkr,/.test(desk));
}

console.log(`\nquotedoc: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
