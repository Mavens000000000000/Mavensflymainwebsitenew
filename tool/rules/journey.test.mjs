/**
 * §18 — ONE request, the whole way through, in order.
 *
 * Every other rig proves one stage in isolation. This one is the brief's
 * closing demand: "do not simply tell me the work is completed —
 * actually test the complete workflow end to end". So a single air-ticket
 * request is created the way a customer creates one, and then followed:
 *
 *   customer submits
 *     → request number issued
 *     → fanned out to the supplier's Google Sheet (through the Gateway)
 *     → supplier WhatsApped
 *     → supplier fills their row and ticks Submitted
 *     → the quote is pulled onto the desk
 *     → the desk approves one and rejects the rest
 *     → every supplier's row is told where they stand
 *     → the customer's quotation email goes, carrying its read-markers
 *     → the email is not opened → the WhatsApp chases at 15 minutes
 *     → the customer accepts → NEED BOOKING
 *     → the supplier files a reservation
 *     → PAYMENT RECEIVED → the booking block is handed back
 *     → the supplier files the issued ticket
 *     → the request is CONFIRMED and the document describes the ticket
 *
 * Two questions are asked at EVERY stage, because they are the two the
 * business is actually exposed on:
 *
 *   what does the CUSTOMER see?   (never a supplier, a cost, a margin,
 *                                  a sheet, or an internal status)
 *   what does the SUPPLIER see?   (never another supplier's price, and
 *                                  never the customer's identity)
 *
 * Run: node tool/rules/journey.test.mjs
 */
import { createRequire } from 'node:module';
import { startGatewayMirror } from './gateway-mirror.mjs';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const { fanOut, postGateway } = require('../../functions/request-fanout.js');
const { pullQuotes } = require('../../functions/vendor-pull.js');
const { announceQuoteSelection, announceNeedBooking,
  announcePaymentReceived } = require('../../functions/quote-outcome.js');
const { notifyCustomer } = require('../../functions/customer-email.js');
const { runQuoteFallback } = require('../../functions/quote-fallback.js');
const { recordQuoteView } = require('../../functions/quote-view.js');
const { publicView } = require('../../functions/track.js');
const { buildDocModel, bookingFromRequest } =
  require('../../functions/quote-doc-model.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};
const stage = (n) => console.log(`\n${n}`);

const TOKEN = 'GW-TOKEN-JOURNEY-01';
const gw = await startGatewayMirror({ token: TOKEN });
const db = memDb();

// ── The company's configuration, as an owner would set it ─────────────
await db.doc('settings/integrations').set({
  sheetToken: TOKEN, gatewayUrl: gw.url,
  notifyVendors: true, emailCustomers: true,
  quoteFallbackEnabled: true, quoteFallbackMinutes: 15,
});
const waSent = [];
const sendWhatsApp = async (_s, _t, _f, to, body, opts = {}) => {
  waSent.push({ to, body, opts }); return { ok: true, to, status: 'queued' };
};
const twilioConfig = async () => ({ sid: 's', token: 't', from: 'whatsapp:+1' });

// Two suppliers, so "selected" and "lost" are both real outcomes.
for (const [id, name, phone] of [
  ['avenue', 'Avenue Travels', '0300 1112223'],
  ['skyline', 'Skyline Fares', '0301 4445556'],
]) {
  const mk = await postGateway(gw.url, {
    token: TOKEN, action: 'createVendorSheet', vendorName: name,
    email: `${id}@vendor.pk`, services: ['Air Tickets'],
  });
  await db.collection('vendors').doc(id).set({
    name, enabled: true, sheetId: mk.parsed.sheetId, phone,
    services: ['flight'],
  });
}
const sheetOf = async (id) =>
  (await db.doc(`vendors/${id}`).get()).data().sheetId;
const rowOn = async (vendorId, ref) => {
  const s = gw.state.drive.get(await sheetOf(vendorId));
  return s.tabs.get('Air Tickets').rows.find((r) => r['Request ID'] === ref);
};

// The quotation email rides the same Gateway the sheets do — the
// mirror records what was sent, exactly as the Apps Script would.
const emails = gw.state.emails ??= [];

// ── 1. A customer submits ─────────────────────────────────────────────
stage('1. The customer submits an air-ticket request');
const REF = 'MF-REQ-20260814-0042';
const CUSTOMER = { customerName: 'Ahmed Raza', phone: '03211234567',
  email: 'ahmed@example.com' };
const request = {
  ...CUSTOMER,
  service: 'flight', number: REF, requestRef: REF,
  city: 'Lahore → Jeddah', tripType: 'return',
  checkIn: '2026-09-15T00:00:00.000Z', checkOut: '2026-09-25T00:00:00.000Z',
  adults: 2, children: 1, hotelName: 'Economy',
  status: 'newRequest', createdAt: new Date().toISOString(),
};
await db.collection('hotelRequests').doc('r1').set(request);
const fan = await fanOut(db, 'hotelRequests', 'r1', request,
  sendWhatsApp, twilioConfig);
check('the request reaches BOTH suppliers\' sheets', fan.delivered === 2);
check('and its status follows delivery, not hope',
  (await db.doc('hotelRequests/r1').get()).data().status ===
    'SENT_TO_VENDORS');

const avenueRow = await rowOn('avenue', REF);
check('the supplier row carries the route, dates and passenger mix',
  avenueRow['Route (From → To)'] === 'Lahore → Jeddah' &&
  avenueRow['Depart date'] === '2026-09-15' && avenueRow.Adults === '2');
// THE PII RULE, on the sheet.
check('and NOT the customer — no name, no phone, no email, anywhere '
  + 'on the row',
  !JSON.stringify(avenueRow).includes('Ahmed') &&
  !JSON.stringify(avenueRow).includes('03211234567') &&
  !JSON.stringify(avenueRow).includes('ahmed@example.com'),
  JSON.stringify(avenueRow));
check('both suppliers were WhatsApped', waSent.length === 2);
check('and neither message names the customer either',
  !waSent.some((m) => /Ahmed|03211234567|ahmed@example/.test(m.body)));

// What the customer can see, right now.
{
  const v = publicView({ ...request, status: 'SENT_TO_VENDORS' });
  check('the CUSTOMER is told "Processing Your Request" — never "sent '
    + 'to vendors"', v.customerStatus === 'Processing Your Request');
  check('and the public view carries no vendor field, and no internal '
    + 'status either',
    !JSON.stringify(v).toLowerCase().includes('vendor') &&
    !('status' in v), JSON.stringify(v));
}

// ── 2. The suppliers quote ────────────────────────────────────────────
stage('2. Both suppliers quote, and the desk sees them');
(await rowOn('avenue', REF)).Available = 'Yes';
(await rowOn('avenue', REF)).Rate = '182000';
(await rowOn('avenue', REF)).Currency = 'PKR';
(await rowOn('avenue', REF)).Submitted = true;
(await rowOn('skyline', REF)).Available = 'Yes';
(await rowOn('skyline', REF)).Rate = '191000';
(await rowOn('skyline', REF)).Currency = 'PKR';
(await rowOn('skyline', REF)).Submitted = true;
await pullQuotes(db, fetch);
const quotes = (await db.collection('hotelQuotes').get()).docs
  .map((d) => ({ id: d.id, ...d.data() }));
check('both quotes land on the desk, one per supplier',
  quotes.length === 2 &&
  new Set(quotes.map((q) => q.vendorId)).size === 2);
check('each supplier is stamped RECEIVED on their own row',
  (await rowOn('avenue', REF)).Status === 'RECEIVED' &&
  (await rowOn('skyline', REF)).Status === 'RECEIVED');
// A supplier must never learn what the other one charged.
check('neither supplier\'s row mentions the other\'s price',
  !JSON.stringify(await rowOn('avenue', REF)).includes('191000') &&
  !JSON.stringify(await rowOn('skyline', REF)).includes('182000'));

// ── 3. The desk approves one ──────────────────────────────────────────
stage('3. The desk approves the cheaper quote');
const winner = quotes.find((q) => q.vendorId === 'avenue');
await db.collection('hotelRequests').doc('r1').set({
  selectedQuoteId: winner.id, status: 'RATE_SELECTED',
  costPkr: 182000, marginPkr: 18000, sellingPkr: 200000,
}, { merge: true });
const afterSelect = (await db.doc('hotelRequests/r1').get()).data();
await announceQuoteSelection(db, 'r1', afterSelect);
check('the chosen supplier reads QUOTATION SELECTED',
  (await rowOn('avenue', REF)).Status === 'QUOTATION SELECTED');
check('and the other is told immediately, so they release the seat',
  (await rowOn('skyline', REF)).Status === 'QUOTATION LOST');
check('nobody is marked WON — the customer has agreed to nothing yet',
  ![await rowOn('avenue', REF), await rowOn('skyline', REF)]
    .some((r) => /WON/.test(String(r.Status))));
{
  const v = publicView(afterSelect);
  check('the customer now sees "Quotation Ready"',
    v.customerStatus === 'Quotation Ready' && v.customerStage === 3);
  check('and still no cost, no margin, no supplier',
    !JSON.stringify(v).includes('182000') &&
    !JSON.stringify(v).includes('18000') &&
    !JSON.stringify(v).includes('Avenue'));
  check('the SELLING price is what the tracker could show',
    afterSelect.sellingPkr === 200000);
}

// ── 4. The quotation reaches the customer ─────────────────────────────
stage('4. The quotation email goes, carrying its read-markers');
const verdict = await notifyCustomer(db, fetch, 'r1',
  { selectedQuoteId: '' }, afterSelect);
check('the email is sent', verdict === 'sent' && emails.length === 1);
check('to the customer, quoting the SELLING price',
  emails[0].to === CUSTOMER.email && /200,000/.test(emails[0].body));
check('and never the supplier or what they charged',
  !/Avenue|182,000|182000|margin/i.test(emails[0].body));
const timer = (await db.doc('hotelRequests/r1').get()).data();
const views = (await db.collection('quoteViews').get()).docs;
check('a read-marker token is minted for this request',
  views.length === 1 && views[0].data().requestId === 'r1');
check('and the 15-minute chase is armed',
  (await db.doc('quoteFallback/r1').get()).exists);
void timer;

// ── 5. Nobody opens it ────────────────────────────────────────────────
stage('5. Fifteen minutes pass with the email unopened');
{
  const before = waSent.length;
  await runQuoteFallback(db, {
    sendWhatsApp, twilioConfig,
    notifyCustomerWhatsApp: require('../../functions/customer-email.js')
      .notifyCustomerWhatsApp,
    now: Date.now() + 16 * 60000,
  });
  const chase = waSent.slice(before);
  check('the customer is chased on WhatsApp', chase.length === 1);
  check('on their own number', chase[0].to === '+923211234567');
  // §12, the rule that survives every channel.
  check('and the chase carries NO vendor name, rate, margin or sheet',
    !/Avenue|Skyline|182|margin|sheet/i.test(chase[0].body), chase[0].body);
  check('the timer is spent, so it cannot fire again',
    !(await db.doc('quoteFallback/r1').get()).exists);
}

// The other half of the rule: a customer who HAD read it is left alone.
stage('5b. …but a customer who reads it is left alone');
{
  const token = views[0].id;
  await db.collection('quoteFallback').doc('r1').set({
    requestId: 'r1', reference: REF, token,
    dueAt: new Date(Date.now() - 1000).toISOString(),
  });
  await recordQuoteView(db, token, { kind: 'view' });
  const before = waSent.length;
  const r = await runQuoteFallback(db, {
    sendWhatsApp, twilioConfig,
    notifyCustomerWhatsApp: async () => 'sent',
    now: Date.now(),
  });
  check('no second message once the quotation has been opened',
    waSent.length === before && /viewed the PDF/.test(r[0].result));
}

// ── 6. The customer accepts, and wants it held ────────────────────────
stage('6. The customer accepts — NEED BOOKING');
{
  const nb = await announceNeedBooking(db, 'r1',
    (await db.doc('hotelRequests/r1').get()).data(),
    { sendWhatsApp, twilioConfig });
  check('the chosen supplier is asked to reserve',
    nb.sheet.ok === true &&
    (await rowOn('avenue', REF)).Status === 'NEED BOOKING');
  check('the losing supplier is not disturbed again',
    (await rowOn('skyline', REF)).Status === 'QUOTATION LOST');
  const msg = waSent[waSent.length - 1];
  check('their WhatsApp says what to book and what to send back',
    /MF-REQ-20260814-0042/.test(msg.body) &&
    /booking reference|PNR/i.test(msg.body));
  check('and still does not name the passenger',
    !/Ahmed|03211234567/.test(msg.body));

  // The operator's "extra instruction" is the one field on the desk
  // that reaches a supplier word for word. The natural move when a
  // supplier asks "book it for whom?" is to type the passenger in here.
  const sentBefore = waSent.length;
  const rowBefore = JSON.stringify(await rowOn('avenue', REF));
  for (const [what, note] of [
    ['the customer\'s name', 'passenger is Ahmed Raza, twin sharing'],
    ['the customer\'s number', 'hold till Friday, call 0321-1234567'],
    ['any phone number', 'confirm with our office 042 3567 8901'],
    ['any email', 'send the PNR to bookings@someagency.pk'],
  ]) {
    const refused = await announceNeedBooking(db, 'r1',
      (await db.doc('hotelRequests/r1').get()).data(),
      { sendWhatsApp, twilioConfig, note });
    check(`a note carrying ${what} is refused with a reason`,
      refused.ok === false && /suppliers must never receive/.test(
        String(refused.skipped || '')), JSON.stringify(refused));
  }
  check('and nothing reached the supplier — no WhatsApp, no sheet change',
    waSent.length === sentBefore &&
    JSON.stringify(await rowOn('avenue', REF)) === rowBefore);
  const fine = await announceNeedBooking(db, 'r1',
    (await db.doc('hotelRequests/r1').get()).data(),
    { sendWhatsApp, twilioConfig, note: 'hold until Friday 18:30, ' +
      'twin sharing, ref MF-REQ-20260814-0042' });
  check('a note with a time and a reference in it still goes',
    fine.sheet.ok === true && waSent.length === sentBefore + 1,
    JSON.stringify(fine));
}

// ── 7. The supplier reserves ──────────────────────────────────────────
stage('7. The supplier files the reservation');
{
  const row = await rowOn('avenue', REF);
  row['Booking ref'] = 'PNR-XY7QZ2';
  row['Booking document'] = 'https://vendor.example/reservation.pdf';
  row['Booking submitted'] = true;
  await pullQuotes(db, fetch);
  const r = (await db.doc('hotelRequests/r1').get()).data();
  check('the reservation is filed against the request',
    (r.vendorBooking || {}).bookingRef === 'PNR-XY7QZ2');
  check('the supplier row confirms we have it',
    (await rowOn('avenue', REF)).Status === 'BOOKING RECEIVED');
  check('and nothing has been issued or charged on the strength of it',
    r.status !== 'CONFIRMED' && r.status !== 'COMPLETED');
}

// ── 8. Payment, then the ticket ───────────────────────────────────────
stage('8. Payment received → issue → issued');
{
  const pr = await announcePaymentReceived(db, 'r1',
    (await db.doc('hotelRequests/r1').get()).data(),
    { sendWhatsApp, twilioConfig });
  const row = await rowOn('avenue', REF);
  check('the supplier is told to issue',
    pr.sheet.ok === true &&
    row.Status === 'PAYMENT RECEIVED — PLEASE ISSUE');
  check('and the booking block is handed back for the issued document',
    row['Booking submitted'] === false &&
    String(row['Booking pulled at'] || '') === '');

  row['Booking document'] = 'https://vendor.example/eticket.pdf';
  row['Booking submitted'] = true;
  await pullQuotes(db, fetch);
  const r = (await db.doc('hotelRequests/r1').get()).data();
  check('the issued ticket is filed SEPARATELY from the reservation',
    (r.issuedDocument || {}).documentUrl ===
      'https://vendor.example/eticket.pdf' &&
    (r.vendorBooking || {}).documentUrl ===
      'https://vendor.example/reservation.pdf');
  check('the supplier row reads ISSUED — the last word on it',
    (await rowOn('avenue', REF)).Status === 'ISSUED');
  check('the request is CONFIRMED', r.status === 'CONFIRMED');
  const mirror = (await db.doc(`hotelRequestStatus/${REF}`).get()).data();
  check('and the customer\'s tracker says "Booking Confirmed"',
    publicView({ ...mirror }).customerStatus === 'Booking Confirmed');
}

// ── 9. The document the customer ends up with ─────────────────────────
stage('9. The document describes the ticket, not the proposal');
{
  const r = (await db.doc('hotelRequests/r1').get()).data();
  // The AI reading (§7) normally lands here from the listener; the rig
  // writes what a successful read produces so the document assembly is
  // exercised on real shape.
  await db.doc('hotelRequests/r1').set({
    issuedDocument: {
      ...r.issuedDocument,
      extracted: { pnr: 'XY7QZ2', airline: 'Saudia', flightNumber: 'SV705',
        fromAirport: 'LHE', toAirport: 'JED', departDate: '2026-09-15',
        departTime: '02:10', cabin: 'Economy', baggage: '2 x 23kg',
        passengerNames: 'AHMED/RAZA MR', fareSeen: 'SAR 1,120' },
    },
  }, { merge: true });
  const fresh = (await db.doc('hotelRequests/r1').get()).data();
  const model = buildDocModel(fresh, fresh.sellingPkr,
    { booking: bookingFromRequest(fresh) });
  check('the issued booking leads the document',
    model.sections[0].title === 'Your issued booking' &&
    model.status === 'ISSUED');
  const flat = JSON.stringify(model);
  check('with the PNR and the flight the customer is on',
    flat.includes('XY7QZ2') && flat.includes('SV705'));
  check('the total is the SELLING price', model.totalPkr === 200000);
  check('the supplier is not named on the customer\'s document',
    !/Avenue|Skyline/.test(flat));
  check('nor their cost, nor the fare the extractor read off their page',
    !flat.includes('182000') && !flat.includes('1,120'));
}

// ── 10. The whole record, one last look ───────────────────────────────
stage('10. Nothing internal ever crossed to the customer');
{
  const r = (await db.doc('hotelRequests/r1').get()).data();
  const customerFacing = JSON.stringify([
    publicView(r),
    (await db.doc(`hotelRequestStatus/${REF}`).get()).data(),
    emails,
    waSent.filter((m) => m.to === '+923211234567').map((m) => m.body),
  ]);
  for (const [what, needle] of [
    ['a supplier name', 'Avenue'], ['the other supplier', 'Skyline'],
    ['the supplier cost', '182000'], ['the margin', '18000'],
    ['a Google Sheet id', gw.state.drive.keys().next().value],
    ['an internal status', 'SENT_TO_VENDORS'],
  ]) {
    check(`the customer never saw ${what}`,
      !customerFacing.includes(needle), needle);
  }
  const supplierFacing = JSON.stringify([
    await rowOn('avenue', REF), await rowOn('skyline', REF),
    waSent.filter((m) => m.to !== '+923211234567').map((m) => m.body),
  ]);
  for (const [what, needle] of [
    ['the customer\'s name', 'Ahmed'],
    ['the customer\'s phone', '03211234567'],
    ['the customer\'s email', 'ahmed@example.com'],
    ['what we sold it for', '200000'],
  ]) {
    check(`no supplier ever saw ${what}`,
      !supplierFacing.includes(needle), needle);
  }
}

stage('12. The restart guard is a WRITE, and it has to land');
{
  // vendorOutcome is what stops a boot replay re-announcing an old
  // outcome — its own comment says so — and it was written with
  // `.catch(() => {})`. server/triggers.js rebuilds prevSelected from
  // empty on every boot, so with the field missing the announcement
  // re-runs; pushVendorStatus sets Status unconditionally, and the
  // WINNING supplier, whose row had moved on to NEED BOOKING then
  // PAYMENT RECEIVED then ISSUED, is reset to "QUOTATION SELECTED —
  // please hold this rate" on a booking they have already ticketed.
  const written = (await db.doc('hotelRequests/r1').get()).data();
  const outcome = written.vendorOutcome || {};
  check('the outcome was recorded at all', !!outcome.at,
    JSON.stringify(outcome).slice(0, 120));
  check('it names WHICH selection it announced',
    outcome.selectedQuoteId === winner.id,
    `${outcome.selectedQuoteId} vs ${winner.id}`);
  check('it names the supplier who won',
    outcome.selectedVendor === 'avenue', String(outcome.selectedVendor));

  // A write that cannot land is reported, not swallowed: the next boot
  // WILL re-announce, and somebody should know why a supplier is about
  // to be told to hold a rate on a trip that has flown.
  const logged = [];
  const brittle = {
    collection: (name) => ({
      doc: (id) => ({
        ...db.collection(name).doc(id),
        update: async () => { throw new Error('firestore unavailable'); },
      }),
    }),
    doc: (p2) => db.doc(p2),
  };
  const res = await announceQuoteSelection(brittle, 'r1', written,
    { log: { info: () => {}, error: (m, d) => logged.push({ m, d }) } });
  check('the caller is told the guard did not land',
    res.recorded === false, JSON.stringify(res.recorded));
  check('and it is logged with the consequence spelled out',
    logged.some((l) => /NOT recorded/.test(l.m) &&
      /announce this outcome again/.test(String(l.d.consequence))),
    JSON.stringify(logged).slice(0, 200));
}

gw.close();
console.log(`\njourney: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
