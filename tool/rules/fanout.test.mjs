/**
 * Does one demand actually reach every vendor's sheet for that service?
 *
 * The fan-out shipped unable to run: no Firebase credentials here, so it
 * was written carefully and never executed. "Vendor sheets not working"
 * is not something to answer by re-reading it.
 *
 * It does not need Firebase. It needs a `db` shaped like the Admin SDK
 * and an HTTP endpoint — so this supplies a fake of the first and a real
 * local server standing in for Apps Script, and asserts on what actually
 * arrives over the wire.
 *
 *   node tool/rules/fanout.test.mjs
 */
import http from 'node:http';
import { fanOut, serviceKey, normalise, sheetRow, isBackfill, STALE_MS, vendorMessage, redactContact, stillCarriesContact, customerFieldIn } from '../../functions/request-fanout.js';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

// ── A local stand-in for the Apps Script Web App ────────────────────────
const received = [];
let busyPosts = 0;
const server = http.createServer((req, res) => {
  let body = '';
  req.on('data', (c) => (body += c));
  req.on('end', () => {
    const url = new URL(req.url, 'http://localhost');
    received.push({ path: url.pathname, payload: JSON.parse(body || '{}') });
    // One endpoint deliberately fails, because a vendor sheet that is
    // down is the normal case this has to survive.
    if (url.pathname === '/broken') {
      res.writeHead(500, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ error: 'script exploded' }));
      return;
    }
    // A Gateway whose script lock is held: the FIRST write is answered
    // "busy" (nothing applied), the retry goes through.
    if (url.pathname === '/busy-once') {
      busyPosts++;
      if (busyPosts === 1) {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'busy', transient: true }));
        return;
      }
    }
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, row: received.length + 1 }));
  });
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;

// ── A fake Firestore, only the surface fanOut touches ───────────────────
const written = { notificationOutbox: [], requestFanout: [], updates: [] };
/** Pre-existing public mirror documents, by request number. */
const mirrorSeed = {};
const vendors = [
  { id: 'v-hotel', name: 'Makkah Rooms', phone: '03001234567',
    services: ['hotel'], sheetWebhookUrl: `${base}/hotel`, enabled: true },
  { id: 'v-multi', name: 'Al-Haram Group', phone: '03007654321',
    services: ['hotel', 'transport', 'umrah'],
    sheetWebhookUrl: `${base}/multi`, enabled: true },
  { id: 'v-flight', name: 'SkyFares', phone: '03009999999',
    services: ['flight'], sheetWebhookUrl: `${base}/flight`, enabled: true },
  { id: 'v-broken', name: 'Broken Sheet Co', phone: '03008888888',
    services: ['hotel'], sheetWebhookUrl: `${base}/broken`, enabled: true },
  { id: 'v-nourl', name: 'No Endpoint Ltd', phone: '03007777777',
    services: ['hotel'], sheetWebhookUrl: '', enabled: true },
  { id: 'v-off', name: 'Retired Supplier', phone: '03006666666',
    services: ['hotel'], sheetWebhookUrl: `${base}/off`, enabled: false },
];

const settings = {
  sheetToken: 'TEST-TOKEN',
  masterSheetWebhook: `${base}/master`,
  notifyVendors: true,
};

// Which supplier collection holds what. The fake honours the collection
// NAME because fanOut now prefers `vendors` and falls back to the
// pre-rename `hotelVendors` — a fake that returns the same list for both
// would make that fallback untestable and always green.
const collections = { vendors, hotelVendors: [], vendorWaTemplates: [] };

// Admin pipeline switches under test land here (settings/serviceRegistry).
const registryOverrides = {};

// campaignRouting/{slug} — a campaign's procurement identity, kept OUT
// of the publicly readable campaign page document. Populated per-case
// by §22 below.
const campaignPages = {};

// Every terminal outcome commits as ONE batch (request.fanout, any
// status change, the public mirror and the ledger together). The fake
// records the commits so the rig can assert both the CONTENT — which it
// always did — and the round-trip count, which is the point of the
// batch. `batched` counts commits; `written` keeps the old shape so no
// existing assertion has to change.
const batches = [];
const db = {
  batch: () => {
    const ops = [];
    return {
      set: (ref, d, o) => ops.push({ kind: 'set', ref, d, o }),
      update: (ref, d) => ops.push({ kind: 'update', ref, d }),
      commit: async () => {
        batches.push(ops.length);
        for (const op of ops) {
          if (op.kind === 'set') await op.ref.set(op.d, op.o);
          else await op.ref.update(op.d);
        }
      },
    };
  },
  doc: (path) => ({
    get: async () => ({
      data: () => (path === 'settings/integrations' ? settings
        : path === 'settings/serviceRegistry' ? registryOverrides : {}),
    }),
  }),
  collection: (name) => ({
    // Whole-collection read (the template registry loads this way).
    get: async () => ({
      docs: (collections[name] || [])
        .map((v) => ({ id: v.id, data: () => v })),
    }),
    where: () => ({
      get: async () => {
        // fanOut filters enabled==true in the query; the fake honours it.
        const docs = (collections[name] || []).filter((v) => v.enabled)
          .map((v) => ({ id: v.id, data: () => v }));
        return { docs, empty: docs.length === 0 };
      },
    }),
    doc: (id) => ({
      // Campaign routing is read through this path; every other
      // collection answers "no such document", which is what the
      // production code treats as "not a campaign".
      get: async () => ({
        exists: (name === 'campaignRouting' && !!campaignPages[id])
          || (name === 'hotelRequestStatus' && !!mirrorSeed[id]),
        data: () =>
          (name === 'campaignRouting' ? campaignPages[id]
            : name === 'hotelRequestStatus' ? mirrorSeed[id] : undefined),
      }),
      update: async (d) => { written.updates.push({ name, id, d }); },
      set: async (d) => { (written[name] ||= []).push({ id, ...d }); },
    }),
    add: async (d) => { (written[name] ||= []).push(d); },
  }),
};

const sentWhatsApp = [];
const sendWhatsApp = async (sid, tok, from, to, body, opts = {}) => {
  sentWhatsApp.push({ to, body, opts });
  return { to, ok: true,
    ...(opts.contentSid ? { template: opts.contentSid } : {}) };
};
const twilioConfig = async () => ({ sid: 's', token: 't', from: 'whatsapp:+1' });

// ── 1. Service routing ──────────────────────────────────────────────────
console.log('\n── 1. Free-text service labels fold to one key ──');
check('"Umrah Package" → umrah', serviceKey('Umrah Package') === 'umrah');
check('"Air Ticket" → flight', serviceKey('Air Ticket') === 'flight');
check('"hotels" → hotel', serviceKey('hotels') === 'hotel');
check('"Ziyarat transfer" → transport', serviceKey('Ziyarat transfer') === 'transport');
check('unknown → general', serviceKey('something else') === 'general');

// ── 2. One hotel demand reaches every hotel vendor ─────────────────────
console.log('\n── 2. One demand → every vendor for that service ──');
received.length = 0;
const res = await fanOut(db, 'hotelRequests', 'req-1', {
  number: 'HR-240810-1234', service: 'hotel',
  customerName: 'Bilal Ahmed', phone: '03211234567', email: 'b@x.com',
  city: 'Makkah', hotelName: 'Swissotel', rooms: 2, adults: 4,
}, sendWhatsApp, twilioConfig);

const hit = (p) => received.filter((r) => r.path === p).length;
check('the hotel-only vendor got it', hit('/hotel') === 1);
check('the multi-service vendor got it', hit('/multi') === 1);
check('the flight vendor did NOT', hit('/flight') === 0);
check('the disabled vendor did NOT', hit('/off') === 0);
check('the owner master sheet got it', hit('/master') === 1);
check('a vendor with no endpoint is reported, not skipped silently',
  res.vendors.some((v) => v.vendor === 'v-nourl' && v.sheet === 'not configured'));

// ── 3. What actually lands in the sheet ────────────────────────────────
console.log('\n── 3. The row the vendor sees ──');
const row = received.find((r) => r.path === '/hotel')?.payload;
check('the shared token is sent', row?.token === 'TEST-TOKEN');
check('the MavensFly request id is the reference',
  row?.row?.requestId === 'HR-240810-1234');
check('service category is resolved for them',
  row?.row?.serviceCategory === 'hotel');
check('the destination is the SERVICE destination',
  row?.row?.destination === 'Makkah', `got: ${row?.row?.destination}`);
check('the requirements they quote against arrive',
  (row?.row?.requirements || '').includes('rooms: 2'),
  `got: ${row?.row?.requirements}`);
check('the answer columns arrive empty, ready to fill',
  row?.row?.availability === '' && row?.row?.rate === '' &&
  row?.row?.currency === '' && row?.row?.vendorNotes === '');
check('the row states what MavensFly is waiting for',
  row?.row?.status === 'AWAITING VENDOR RESPONSE');

// ── THE HARD REQUIREMENT ───────────────────────────────────────────────
// "The vendor must NOT receive customer name, phone, WhatsApp, email,
// personal information or internal ID." An earlier contract carried four
// headed customer columns, so every supplier held a working call list of
// MavensFly's customers.
const asText = JSON.stringify(row?.row || {});
check('NO customer name anywhere in the row', !asText.includes('Bilal'));
check('NO customer phone anywhere in the row', !asText.includes('03211234567'));
check('NO customer email anywhere in the row', !asText.includes('b@x.com'));
check('no key even NAMED customer*',
  !Object.keys(row?.row || {}).some((k) => k.toLowerCase().includes('customer')),
  Object.keys(row?.row || {}).join(','));

// ── 4. A broken vendor sheet must not stop the others ──────────────────
console.log('\n── 4. One broken sheet does not take the rest down ──');
check('the broken endpoint was attempted', hit('/broken') === 1);
check('its failure is recorded against that vendor',
  res.vendors.some((v) => v.vendor === 'v-broken' && v.sheet.startsWith('failed')),
  JSON.stringify(res.vendors));
check('the healthy vendors still succeeded',
  res.vendors.filter((v) => v.sheet === 'ok').length === 2,
  JSON.stringify(res.vendors.map((v) => `${v.vendor}:${v.sheet}`)));

// ── 5. Notifications and the audit trail ───────────────────────────────
console.log('\n── 5. Who was told, and what was recorded ──');
check('every notifiable vendor was messaged', sentWhatsApp.length === 4,
  `got ${sentWhatsApp.length}`);
check('the message carries the reference',
  sentWhatsApp[0]?.body.includes('HR-240810-1234'));
check('staff were notified through the existing outbox',
  written.notificationOutbox.length === 1);
check('the staff notice is routed to the hotels desk',
  written.notificationOutbox[0]?.dept === 'hotels');
check('an audit record was written', written.requestFanout.length === 1);
check('the request itself was stamped done',
  written.updates.some((u) => u.name === 'hotelRequests' && u.d.fanout?.done));

// ── 6. An inquiry from a different collection routes too ───────────────
console.log('\n── 6. A flight inquiry reaches only the flight vendor ──');
received.length = 0;
await fanOut(db, 'inquiries', 'inq-9', {
  name: 'Sana', phone: '03001112222', service: 'Air Ticket',
  message: 'LHE→JED for 3',
}, sendWhatsApp, twilioConfig);
check('the flight vendor got it', hit('/flight') === 1);
check('hotel vendors did not', hit('/hotel') === 0 && hit('/multi') === 0);
check('the master sheet still got it', hit('/master') === 1);

// ── 7. Normalising across collection shapes ────────────────────────────
console.log('\n── 7. Three collections, one shape ──');
const b = normalise('bookings', 'b1', { packageTitle: '14-night Umrah', name: 'X' });
check('a booking normalises to kind=booking', b.kind === 'booking');
check('a booking reaches the vendor as its service type',
  sheetRow(b).serviceType === '14-night Umrah',
  JSON.stringify(sheetRow(b)));
check('and carries no customer block',
  !Object.keys(sheetRow(b)).some((k) => k.toLowerCase().includes('customer')));

// ── 8. Nothing private leaves the building ─────────────────────────────
// The first version flattened every field on the document except a
// five-item denylist, so a booking's `receiptUrl` — a base64 data URI of
// the customer's BANK TRANSFER RECEIPT — was posted to every vendor's
// sheet. This is the regression that must never return.
console.log('\n── 8. A booking receipt must never reach a supplier ──');
received.length = 0;
await fanOut(db, 'bookings', 'bk-1', {
  packageTitle: '14-night Umrah', service: 'umrah',
  customerName: '03211234567', phone: '03211234567',
  travelers: 4, checkIn: '2026-03-01', notes: 'ground floor if possible',
  // The three that must not travel.
  receiptUrl: 'data:image/jpeg;base64,' + 'A'.repeat(200000),
  totalPkr: 1700000,
  paymentMethod: 'bankTransfer',
}, sendWhatsApp, twilioConfig);
const sent = JSON.stringify(received.find((r) => r.path === '/multi')?.payload || {});
check('the base64 receipt is not in the payload', !sent.includes('base64'));
check('the payload is not megabytes', sent.length < 4000,
  `payload was ${sent.length} chars`);
check('what MavensFly charged is not shown to the supplier',
  !sent.includes('1700000'));
check('the payment method is not shown either', !sent.includes('bankTransfer'));
check('but the details they need to quote DO arrive',
  sent.includes('travelers: 4') && sent.includes('ground floor'),
  sent.slice(0, 300));

// ── 9. The customer and the vendor quote the same reference ───────────
// The customer is shown an MF-REQ- reference the instant they submit. If
// the vendor sheet carries a different identifier — the Firestore
// document id, say — then a customer ringing to ask about MF-REQ-260810-
// 4821 cannot be matched to any row a supplier has, and the whole point
// of issuing a reference is gone.
console.log('\n── 9. One reference, customer to supplier ──');
const REF = 'MF-REQ-260810-4821';
for (const [collection, doc] of [
  ['hotelRequests', { requestRef: REF, service: 'hotel', city: 'Makkah' }],
  ['bookings', { requestRef: REF, packageTitle: '14-night Umrah' }],
  ['inquiries', { requestRef: REF, service: 'Turkey visa' }],
]) {
  check(`${collection}: the sheet row carries the customer's reference`,
    sheetRow(normalise(collection, 'doc-id-nobody-was-shown', doc))
      .requestId === REF);
}
check('a pre-reference record still gets an identifier, not a blank',
  sheetRow(normalise('inquiries', 'legacy-doc-id', { service: 'visa' }))
    .requestId === 'legacy-doc-id');

// ── 10. The rename must not stop distribution ─────────────────────────
// Suppliers moved from `hotelVendors` to `vendors`, and the migration is
// a BUTTON somebody has to press. If the function read only `vendors`,
// every request between the deploy and that click would reach no
// supplier at all — silently, with a clean fan-out record saying zero
// vendors matched. That is the worst kind of outage: one that looks fine.
console.log('\n── 10. A deploy before the migration still distributes ──');
received.length = 0;
collections.vendors = [];
collections.hotelVendors = vendors;
const legacyRun = await fanOut(db, 'hotelRequests', 'req-legacy', {
  requestRef: 'MF-REQ-260810-5555', service: 'hotel', city: 'Madinah',
  customerName: 'Bilal Ahmed', phone: '03211234567',
}, sendWhatsApp, twilioConfig);
check('suppliers still in the old collection are still reached',
  hit('/hotel') === 1 && hit('/multi') === 1,
  JSON.stringify(legacyRun.vendors));
check('and the flight vendor is still not spammed', hit('/flight') === 0);

// And once the migration HAS run, the old collection is ignored — not
// merged. Reading both at once would double every delivery: two sheet
// rows and two WhatsApps to the same supplier for one request.
console.log('\n── 11. After the migration, the old list is ignored ──');
received.length = 0;
collections.vendors = vendors;
collections.hotelVendors = vendors;
await fanOut(db, 'hotelRequests', 'req-migrated', {
  requestRef: 'MF-REQ-260810-6666', service: 'hotel', city: 'Makkah',
  customerName: 'Bilal Ahmed', phone: '03211234567',
}, sendWhatsApp, twilioConfig);
check('each supplier is told exactly once, not twice',
  hit('/hotel') === 1 && hit('/multi') === 1,
  `hotel=${hit('/hotel')} multi=${hit('/multi')}`);

// ── 12. A backfill must not ring three hundred phones ─────────────────
// Importing an Excel file of historical leads creates one `inquiries`
// document per row, and every one lands in the fan-out. Both importers
// stamp fanout.done — but a guard that lives only at the call sites fails
// the day somebody adds a third import path and does not know about it,
// and by then every supplier's phone has rung three hundred times.
console.log('\n── 12. A backfill does not WhatsApp anybody ──');
const NOW = Date.parse('2026-08-10T12:00:00Z');
check('a stamped import is a backfill',
  isBackfill({ fanout: { done: true, skipped: 'excel import' } }, NOW));
check('a request from last week is a backfill even unstamped',
  isBackfill({ createdAt: '2026-08-01T12:00:00Z' }, NOW));
check('a request from a minute ago is NOT',
  !isBackfill({ createdAt: '2026-08-10T11:59:00Z' }, NOW));
// No date at all means we cannot tell, and silently dropping a real
// supplier notification is worse than one unexpected WhatsApp.
check('no date at all is treated as real, not skipped',
  !isBackfill({}, NOW));
check('unparseable rubbish is treated as real too',
  !isBackfill({ createdAt: 'last Tuesday' }, NOW));
check('the window is hours, not minutes',
  STALE_MS >= 60 * 60 * 1000);

received.length = 0;
sentWhatsApp.length = 0;
const backfillRun = await fanOut(db, 'inquiries', 'old-1', {
  name: 'Historic Lead', phone: '03211112222', service: 'umrah',
  createdAt: '2026-07-01T09:00:00Z',
}, sendWhatsApp, twilioConfig, NOW);
check('no supplier was WhatsApped about it', sentWhatsApp.length === 0,
  JSON.stringify(sentWhatsApp));
check('and the record says why, rather than looking like a failure',
  JSON.stringify(backfillRun.whatsapp || []).includes('backfill'),
  JSON.stringify(backfillRun.whatsapp));
// The sheet row still goes: a row nobody expected is untidy, a phone
// ringing three hundred times is a relationship.
check('but the sheet row still arrived', hit('/multi') === 1);

sentWhatsApp.length = 0;
await fanOut(db, 'inquiries', 'new-1', {
  name: 'Real Lead', phone: '03211112222', service: 'umrah',
  createdAt: '2026-08-10T11:58:00Z',
}, sendWhatsApp, twilioConfig, NOW);
check('a genuinely new request still reaches suppliers by WhatsApp',
  sentWhatsApp.length > 0);

// ── 13. The WhatsApp withholds what the sheet withholds ───────────────
// The sheet contract carries no customer block at all. The WhatsApp used
// to send `customer.city` as "From: …" — and for an inquiry that field
// is the CUSTOMER'S OWN city, not the destination. A supplier who cannot
// see a customer in the sheet but can in the message has still seen the
// customer.
console.log('\n── 13. Both channels withhold the same things ──');
const waLead = normalise('inquiries', 'i-1', {
  name: 'Bilal Ahmed', phone: '03211234567', email: 'b@x.com',
  city: 'Faisalabad',              // the customer's OWN city
  service: 'Umrah', destination: 'Makkah',
});
const wa = vendorMessage(waLead, 'Makkah Rooms');
check('the customer is not named in the WhatsApp', !wa.includes('Bilal'));
check('their phone is not in it', !wa.includes('03211234567'));
check('their email is not in it', !wa.includes('b@x.com'));
check('their home city is not in it', !wa.includes('Faisalabad'), wa);
check('but the DESTINATION is — it is what they quote against',
  wa.includes('Makkah'), wa);
check('and the reference, so the reply can be matched back',
  wa.includes(waLead.number));


// ── Status follows delivery, never intention ─────────────────────────
//
// A request read "SENT TO VENDORS" over an EMPTY supplier sheet on the
// live desk. The badge is a claim about the world — a row landed and
// the endpoint said ok — so only a confirmed delivery may write it, and
// a fan-out where nothing landed must say "delivery failed" instead.
console.log('\n── 14. The badge and the sheet cannot disagree ──');
{
  written.updates.length = 0;
  const req = {
    requestRef: 'MF-REQ-20260811-0400', number: 'MF-REQ-20260811-0400',
    service: 'hotel', city: 'Makkah', customerName: 'Status Test',
    phone: '03210000001', status: 'NEW',
    createdAt: new Date().toISOString(),
  };
  await fanOut(db, 'hotelRequests', 'st1', req, sendWhatsApp,
    twilioConfig, Date.now());
  const statusWrite = written.updates.find(
    (u) => u.name === 'hotelRequests' && u.id === 'st1'
      && u.d.status === 'SENT_TO_VENDORS');
  check('a delivered request IS marked SENT_TO_VENDORS by the fan-out',
    !!statusWrite);
  check('and the public mirror moves with it',
    (written.hotelRequestStatus || []).some(
      (w) => w.id === 'MF-REQ-20260811-0400'
        && w.status === 'SENT_TO_VENDORS'));
  const record = written.updates.find(
    (u) => u.id === 'st1' && u.d.fanout);
  check('the record counts what actually landed',
    (record?.d.fanout.delivered ?? 0) > 0
      && record?.d.fanout.deliveryFailed === false,
    JSON.stringify(record?.d.fanout.delivered));
}
{
  // Every supplier endpoint broken → nothing lands → the status must
  // NOT flip, and the record must say delivery failed.
  written.updates.length = 0;
  const saved = collections.vendors.map((v) => v.sheetWebhookUrl);
  collections.vendors.forEach((v) => {
    v.sheetWebhookUrl = `${base}/broken`;
  });

  const req = {
    requestRef: 'MF-REQ-20260811-0401', number: 'MF-REQ-20260811-0401',
    service: 'hotel', city: 'Makkah', customerName: 'Fail Test',
    phone: '03210000002', status: 'NEW',
    createdAt: new Date().toISOString(),
  };
  const out = await fanOut(db, 'hotelRequests', 'st2', req, sendWhatsApp,
    twilioConfig, Date.now());
  collections.vendors.forEach((v, i) => { v.sheetWebhookUrl = saved[i]; });
  check('when nothing lands, the status is NOT flipped',
    !written.updates.some((u) => u.id === 'st2'
      && u.d.status === 'SENT_TO_VENDORS'));
  check('and the record says delivery failed, loudly',
    out.deliveryFailed === true && out.delivered === 0,
    JSON.stringify({ delivered: out.delivered, failed: out.deliveryFailed }));
}

// ── The outbound row, key by key ─────────────────────────────────────
//
// The PII checks above assert specific values are absent. This one
// asserts the SHAPE: every key that leaves the building is on the sheet
// contract, so a future field added to the request document cannot ride
// along uninvited — which is exactly how a customer's city once did.
console.log('\n── 15. Every outbound key is on the contract ──');
{
  const CONTRACT = new Set([
    'requestId', 'requestDate', 'serviceCategory', 'serviceType',
    'destination', 'route', 'travelDate', 'passengers', 'tripType',
    'requirements', 'availability', 'rate', 'currency', 'vendorMargin',
    'finalRate', 'rateValidUntil', 'vendorNotes', 'vendorResponseDate',
    'attachmentUrl', 'status',
  ]);
  const offContract = received
    .filter((x) => x.payload && x.payload.row)
    .flatMap((x) => Object.keys(x.payload.row))
    .filter((k) => !CONTRACT.has(k));
  check('no row ever carried a key outside the 20-column contract',
    offContract.length === 0, [...new Set(offContract)].join(', '));
  const banned = ['customerName', 'name', 'phone', 'email', 'whatsapp'];
  check('and in particular no identity-shaped key',
    !received.some((x) => x.payload && x.payload.row
      && banned.some((b) => Object.keys(x.payload.row).includes(b))));
}

// ── 16. DEFECT 1: every mapped header is filled for a real request ────
//
// A representative request PER SERVICE must produce a Gateway row where
// every service column carries a value. This is the unit test the brief
// demands: the payload the supplier quotes from can never again be a
// skeleton of timestamps.
console.log('\n── 16. Per-service payload completeness (DEFECT 1) ──');
{
  const { gatewayRow, emptyRequirementPayload, serviceDisplayName } =
    await import('../../functions/vendor-row.js').then((m) => m.default ?? m);
  const { SERVICE_TABS, headersFor } =
    await import('../../functions/sheet-model.js').then((m) => m.default ?? m);
  const SAMPLES = {
    hotel: { city: 'Makkah', hotelName: 'Swissotel', checkIn: '2026-09-01',
      checkOut: '2026-09-05', rooms: 2, roomType: 'Quad', adults: 4,
      children: 1, mealPlan: 'BB', stars: 5, maxDistance: '500m',
      specialRequests: 'High floor, adjoining rooms' },
    flight: { from: 'Lahore, Pakistan', to: 'Jeddah, Saudi Arabia',
      tripType: 'One Way', departDate: '2026-08-12', returnDate: '2026-08-20',
      adults: 6, children: 1, infants: 1, cabin: 'Economy',
      preferredAirline: 'Fly Jinnah', baggage: '30kg', refundable: 'Yes',
      specialRequests: 'Seats together, aisle for the eldest' },
    transport: { city: 'Jeddah', route: 'Jeddah → Makkah',
      vehicleType: 'GMC', pax: 7, travelDate: '2026-09-01',
      pickupTime: '14:00', days: 3, ziyarat: 'Yes',
      specialRequests: 'Wheelchair in the boot' },
    umrah: { departureCity: 'Lahore', travelMonth: 'Ramadan 2027',
      packageTier: 'Premium',
      makkahNights: 7, madinahNights: 5, hotelCategory: '4-star',
      adults: 2, children: 2, infants: 1, visaIncluded: 'Yes',
      transportIncluded: 'Yes', mealPlan: 'HB',
      specialRequests: 'Ground floor, mother uses a wheelchair' },
    hajj: { year: '2027', travelDate: '2027-05-20',
      packageTier: 'Executive', pax: 2,
      makkahNights: 10, madinahNights: 8, minaCategory: 'A',
      hotelCategory: '5-star', maktabPref: 'Near Jamarat',
      specialRequests: 'Two brothers travelling together' },
    visa: { country: 'Saudi Arabia', visaType: 'Umrah',
      nationality: 'Pakistani', pax: 4, entryType: 'Single',
      duration: '30 days', travelDate: '2026-09-01',
      urgency: 'Normal', documentsReady: 'Yes',
      specialRequests: 'One applicant renewing an expired passport' },
    tour: { destination: 'Istanbul', packageOrCustom: 'Custom',
      nights: 6, startDate: '2026-10-10',
      adults: 2, children: 1, hotelCategory: '4-star', mealPlan: 'BB',
      transfers: 'Yes', sightseeing: 'City tour', visaIncluded: 'Yes',
      specialRequests: 'Vegetarian meals throughout' },
    groupTicket: { route: 'Lahore → Jeddah', airline: 'Saudia',
      travelDate: '2026-09-15', returnDate: '2026-09-30', seatsNeeded: 40,
      cabin: 'Economy', fareType: 'Group net fare', baggage: '30kg',
      depositTerms: '50%',
      nameChangePolicy: 'Free to 7 days', namesDeadline: '2026-09-08',
      specialRequests: 'Block held for a single family group' },
  };
  for (const [key, details] of Object.entries(SAMPLES)) {
    const gr = gatewayRow(key, {
      kind: 'procurement', number: `MF-UNIT-${key}`, details,
    }, { name: '', slaHours: 24 });
    const empties = SERVICE_TABS[key].columns
      .filter((c) => String(gr.row[c] ?? '').trim() === '');
    check(`${key}: every service column filled`, empties.length === 0,
      empties.join(', '));
    check(`${key}: not judged an empty payload`,
      emptyRequirementPayload(key, gr.row) === false);
    // DEFECT 2: no cell value may equal a header of its tab.
    const headers = new Set(headersFor(key).map((h) => h.toLowerCase()));
    const headerCells = Object.entries(gr.row)
      .filter(([, v]) => headers.has(String(v).trim().toLowerCase()));
    check(`${key}: no cell quotes a column header`, headerCells.length === 0,
      headerCells.map(([k, v]) => `${k}=${v}`).join(', '));
  }
  // The Service cell: registry name honoured, header-collisions refused.
  check('registry name used when sane',
    serviceDisplayName('flight', { name: 'Qasim Air Desk' }) === 'Qasim Air Desk');
  check('the literal header "Service" is refused as a service name',
    serviceDisplayName('flight', { name: 'Service' }) === 'Air ticket');
  check('an empty registry name falls back to the display label',
    serviceDisplayName('flight', null) === 'Air ticket');
  // An all-empty request IS judged empty — the fan-out gate's predicate.
  check('a bare request is judged an empty payload',
    emptyRequirementPayload('flight',
      gatewayRow('flight', { kind: 'inquiry', number: 'MF-BARE', details: {
        service: 'Air Ticketing' } }, null).row) === true);
  // PII invariant at the BUILDER: poisoned identity fields must be
  // unreachable from every service mapping.
  const poison = { customerName: 'POISON-NAME', name: 'POISON-NAME',
    phone: 'POISON-PHONE', whatsapp: 'POISON-PHONE',
    email: 'POISON@EMAIL' };
  for (const [key, details] of Object.entries(SAMPLES)) {
    const gr = gatewayRow(key, {
      kind: 'procurement', number: `MF-PII-${key}`,
      details: { ...details, ...poison },
      customer: { name: 'POISON-NAME', phone: 'POISON-PHONE',
        email: 'POISON@EMAIL', city: 'POISON-CITY' },
    }, null);
    const text = JSON.stringify(gr.row);
    check(`${key}: no identity field reachable from the mapping`,
      !text.includes('POISON-NAME') && !text.includes('POISON-PHONE') &&
      !text.includes('POISON@EMAIL'));
  }
}

// ── 17. DEFECT 1's gate: an empty PROCUREMENT payload fails loudly ────
//
// A procurement document carries structured fields by design. When every
// one resolves to nothing, delivering a hollow row and reporting success
// is exactly how the live defect survived — the delivery must fail with
// the NAMED error and the request must never be marked SENT TO VENDORS.
console.log('\n── 17. Empty procurement payload: named failure, nothing sent ──');
{
  received.length = 0;
  written.updates.length = 0;
  const result = await fanOut(db, 'hotelRequests', 'req-empty', {
    number: 'MF-REQ-EMPTY-1', service: 'flight', status: 'newRequest',
    customerName: 'X', phone: '03000000000',
    createdAt: new Date().toISOString(),
  }, sendWhatsApp, twilioConfig);
  check('the fan-out failed with the named error',
    result.error === 'empty_requirement_payload' &&
    result.deliveryFailed === true && result.delivered === 0);
  check('no supplier endpoint was called at all', received.length === 0);
  check('the request was NOT marked SENT TO VENDORS',
    !written.updates.some((u) => u.name === 'hotelRequests' &&
      u.id === 'req-empty' && u.d && u.d.status === 'SENT_TO_VENDORS'));
  const ledger = (written.requestFanout || [])
    .find((d) => d.id === 'hotelRequests_req-empty');
  check('the ledger records the reason for the desk',
    !!ledger && ledger.error === 'empty_requirement_payload');
}

// ── 18. DEFECT D: the runtime PII gate knows the REAL customer ────────
//
// The builder tests prove no mapping reaches an identity field today;
// this proves that if a future edit DOES leak one (here: the customer's
// phone smuggled through an operational field), the fan-out refuses the
// delivery outright with the named error — vendors receive nothing.
console.log('\n── 18. A leaked customer value fails the fan-out, loudly ──');
{
  received.length = 0;
  const result = await fanOut(db, 'hotelRequests', 'req-pii', {
    number: 'MF-REQ-PII-1', service: 'flight', status: 'newRequest',
    customerName: 'Bilal Ahmed', phone: '03211234567', email: 'b@x.com',
    city: 'Lahore → Jeddah', checkIn: '2026-09-20T00:00:00.000Z',
    adults: 2,
    // The hypothetical bad mapping edit: an operational field now
    // carries the customer's phone.
    preferredAirline: '03211234567',
    createdAt: new Date().toISOString(),
  }, sendWhatsApp, twilioConfig);
  check('the delivery failed with pii_in_payload',
    result.error === 'pii_in_payload' && result.deliveryFailed === true);
  check('no supplier endpoint was called', received.length === 0);
  // "pii_in_payload" alone told the operator the request had gone
  // nowhere and nothing about why, so the one action that fixes it —
  // edit that field, press resend — was not discoverable from the desk.
  check('and it names the field that has to be edited',
    result.piiField === 'preferredAirline', String(result.piiField));
}

// ── 18b. The customer's own words are redacted, never refused ─────────
//
// A bare inquiry is nothing but its message, and the message routinely
// ends "call me on 0321-1234567". The Gateway refuses such a row
// outright, which is the right answer for an operational column and the
// wrong one for a lead: the inquiry then reaches nobody. So normalise
// redacts free text once, and every channel — legacy row, master sheet,
// WhatsApp — carries the brief minus the contact details.
console.log('\n── 18b. Free text reaches suppliers without the contact details ──');
{
  received.length = 0;
  sentWhatsApp.length = 0;
  const result = await fanOut(db, 'inquiries', 'inq-free', {
    name: 'Bilal Ahmed', phone: '03211234567', email: 'b@x.com',
    city: 'Faisalabad', // the customer's OWN city
    service: 'Umrah',
    message: 'Salam, this is Bilal Ahmed. 4 pax Umrah 15/09/2026, ' +
      'call me on 0321-1234567 or b@x.com. Ref MF-REQ-20260812-0002',
  }, sendWhatsApp, twilioConfig);
  check('the inquiry was delivered, not refused',
    result.delivered >= 1 && !result.error, JSON.stringify(result));
  const rows = received.map((r) => JSON.stringify(r.payload.row || {}));
  check('rows went out', rows.length >= 1);
  check('no row carries the phone', rows.every((t) => !/3211234567|0321-1234567/.test(t)));
  check('no row carries the email', rows.every((t) => !t.includes('b@x.com')));
  check('no row carries the name', rows.every((t) => !/bilal/i.test(t)));
  check('no row carries the home city', rows.every((t) => !t.includes('Faisalabad')), rows[0]);
  check('the brief itself still arrives',
    rows.every((t) => t.includes('4 pax Umrah 15/09/2026')), rows[0]);
  check('a reference inside the brief survives redaction',
    rows.every((t) => t.includes('MF-REQ-20260812-0002')), rows[0]);
  const bodies = sentWhatsApp.map((m) => m.body).join('\n');
  check('the WhatsApp withholds the same things',
    bodies.length > 0 && !/3211234567|0321-1234567|b@x\.com|bilal|Faisalabad/i.test(bodies),
    bodies);
}

// ── 18c. A service with no Gateway tab is gated as well ───────────────
//
// The "general" bucket has no Gateway row, so the old gate — which read
// only the Gateway row — never ran for it: the legacy row and the
// owner's master sheet went out unchecked.
console.log('\n── 18c. The legacy-only path refuses a leaked value too ──');
{
  received.length = 0;
  const result = await fanOut(db, 'inquiries', 'inq-general-pii', {
    name: 'Bilal Ahmed', phone: '03211234567', service: 'something else',
    // The hypothetical bad edit: an OPERATIONAL field carries the phone.
    packageTitle: 'Custom trip 03211234567',
  }, sendWhatsApp, twilioConfig);
  check('refused with pii_in_payload',
    result.error === 'pii_in_payload' && result.deliveryFailed === true,
    JSON.stringify(result));
  check('no endpoint was called — not even the master sheet',
    received.length === 0);
}

// ── 18d. The redaction, token by token ────────────────────────────────
//
// What it must leave alone matters as much as what it removes: the
// first version of the Gateway's guard refused every request because a
// reference carries a twelve-digit run.
console.log('\n── 18d. What redaction removes, and what it leaves alone ──');
{
  const c = { name: 'Bilal Ahmed' };
  const same = (t) =>
    check(`kept: ${t}`, redactContact(t, c) === t, redactContact(t, c));
  same('MF-REQ-20260812-0002');
  same('2026-09-20T00:00:00.000Z');
  same('15/09/2026 at 18:30');
  same('utm_campaign=120210987654321');
  same('2 rooms, 4 adults, 7 nights, budget 250000');
  same('PNR 6XK9QZ, ticket on hold');
  const gone = (t, not) => check(`removed from: ${t}`,
    !redactContact(t, c).includes(not), redactContact(t, c));
  gone('call 0321-1234567', '1234567');
  gone('call +92 321 123 4567', '4567');
  gone('mail ahmed.k@gmail.com', '@');
  gone('this is Bilal Ahmed', 'Bilal');
  gone('this is bilal ahmed', 'bilal');
  check('a date beside a phone protects only the date',
    redactContact('arrive 2026-09-20 0300 1234567', c)
      === 'arrive 2026-09-20 [number removed]',
    redactContact('arrive 2026-09-20 0300 1234567', c));
  check('nothing to redact returns the text unchanged, whatever its type',
    redactContact('', c) === '' && redactContact(null, c) === '' &&
    redactContact(42, c) === '42');
}

// ── 18e. The campaign forms' own answer shapes reach the supplier ──────
//
// The rigs fed the builders the DESK's shapes (stars: 5) and never the
// public form's ('4-star'), so a hotel campaign's star rating was blank
// on every supplier row, and the Umrah form's required package level
// was shadowed by a hotel preference that is pre-filled with 'Any'.
console.log('\n── 18e. What the public forms store is what the supplier reads ──');
{
  const { gatewayRow } = await import('../../functions/vendor-row.js')
    .then((m) => m.default ?? m);
  const hotel = gatewayRow('hotel', normalise('hotelRequests', 'h', {
    service: 'hotel', city: 'Makkah', checkIn: '2026-09-15', rooms: 2,
    adults: 4, stars: '4-star',
  }), null, 0).row;
  check("'4-star' from the hotel campaign reaches Star rating as 4",
    hotel['Star rating'] === '4', hotel['Star rating']);
  const any = gatewayRow('hotel', normalise('hotelRequests', 'h2', {
    service: 'hotel', city: 'Makkah', stars: 'Any',
  }), null, 0).row;
  check("'Any' stays blank rather than becoming a number",
    any['Star rating'] === '', any['Star rating']);
  const umrah = gatewayRow('umrah', normalise('hotelRequests', 'u', {
    service: 'umrah', departureCity: 'Lahore', adults: 2,
    packageTier: 'VIP', hotelCategory: 'Any',
  }), null, 0).row;
  check('the Umrah package level reaches the supplier in its own column',
    umrah['Package tier'] === 'VIP', umrah['Package tier']);
  check("and a pre-filled 'Any' preference is not passed off as an answer",
    umrah['Hotel category'] === '', umrah['Hotel category']);
  const both = gatewayRow('umrah', normalise('hotelRequests', 'u2', {
    service: 'umrah', packageTier: 'Premium', hotelCategory: '5-star',
  }), null, 0).row;
  check('and a real hotel preference rides beside it',
    both['Package tier'] === 'Premium' && both['Hotel category'] === '5-star',
    `${both['Package tier']} / ${both['Hotel category']}`);
  const oneWay = gatewayRow('groupTicket', normalise('hotelRequests', 'g', {
    service: 'groupTicket', from: 'Lahore', to: 'Jeddah',
    travelDate: '2026-12-01', tripType: 'One Way', seatsNeeded: 40,
  }), null, 0).row;
  check('a one-way group block says so where the return date would be',
    oneWay['Return date'] === 'One way', oneWay['Return date']);
}

// ── 19. Database-driven WhatsApp templates (vendor brief §1, §15) ─────
console.log('\n── 19. A registered template rides every vendor WhatsApp ──');
{
  const { pickTemplate, requirementSummary } =
    await import('../../functions/wa-templates.js').then(
      (m) => m.default || m);
  // Resolution unit contract first.
  const reg = [
    { id: 't1', name: 'Flight new', sid: 'HXAAAA', service: 'flight',
      event: 'newRequest', enabled: true },
    { id: 't2', name: 'Generic new', sid: 'HXBBBB', service: '',
      event: 'newRequest', enabled: true },
    { id: 't3', name: 'Hotel new (off)', sid: 'HXCCCC', service: 'hotel',
      event: 'newRequest', enabled: false },
  ];
  check('exact service beats the all-services fallback',
    pickTemplate(reg, 'flight', 'newRequest').sid === 'HXAAAA');
  check('no exact match falls to the all-services template',
    pickTemplate(reg, 'umrah', 'newRequest').sid === 'HXBBBB');
  check('a DISABLED exact match blocks (never falls through)',
    pickTemplate(reg, 'hotel', 'newRequest').blocked === true);
  check('an unknown event has no template at all',
    pickTemplate(reg, 'flight', 'reminder') === null);

  // The live fan-out path: an enabled flight template.
  collections.vendorWaTemplates = [
    { id: 't1', name: 'Flight new', sid: 'HX0123456789', service: 'flight',
      event: 'newRequest', enabled: true },
  ];
  sentWhatsApp.length = 0;
  await fanOut(db, 'hotelRequests', 'req-tpl', {
    number: 'MF-REQ-TPL-1', service: 'flight', status: 'newRequest',
    customerName: 'Bilal Ahmed', phone: '03211234567', email: 'b@x.com',
    city: 'Lahore → Jeddah', checkIn: '2026-09-20T00:00:00.000Z',
    adults: 2, createdAt: new Date().toISOString(),
  }, sendWhatsApp, twilioConfig);
  const tplSends = sentWhatsApp.filter((s) => s.opts.contentSid);
  check('every vendor WhatsApp carried the ContentSid',
    tplSends.length > 0 &&
    tplSends.every((s) => s.opts.contentSid === 'HX0123456789'));
  const vars = tplSends[0] && tplSends[0].opts.contentVariables;
  check('{{1}} is the request number',
    !!vars && vars[1] === 'MF-REQ-TPL-1');
  check('{{3}} carries the requirement lines',
    !!vars && String(vars[3]).includes('Lahore → Jeddah'));
  check('no customer identity in any template variable',
    !!vars && !JSON.stringify(vars).includes('Bilal') &&
    !JSON.stringify(vars).includes('03211234567') &&
    !JSON.stringify(vars).includes('b@x.com'));
  check('requirementSummary and the sheet row agree on the route',
    requirementSummary('flight',
      { number: 'x', details: { city: 'Lahore → Jeddah' } })
      .includes('Lahore → Jeddah'));
}

console.log('\n── 20. A disabled template BLOCKS, a missing one falls back ──');
{
  // Disabled: the send must not happen, and the record must say why.
  collections.vendorWaTemplates = [
    { id: 't1', name: 'Flight new', sid: 'HX0123456789', service: 'flight',
      event: 'newRequest', enabled: false },
  ];
  sentWhatsApp.length = 0;
  const blocked = await fanOut(db, 'hotelRequests', 'req-tpl-off', {
    number: 'MF-REQ-TPL-2', service: 'flight', status: 'newRequest',
    customerName: 'Bilal Ahmed', phone: '03211234567',
    city: 'Lahore → Jeddah', checkIn: '2026-09-21T00:00:00.000Z',
    adults: 1, createdAt: new Date().toISOString(),
  }, sendWhatsApp, twilioConfig);
  check('nothing was sent while the template is disabled',
    sentWhatsApp.length === 0);
  check('the block carries the named template_not_usable guard state',
    (blocked.whatsapp || []).some((w) =>
      String(w.error || '').startsWith('template_not_usable')));
  check('the fan-out record names the disabled template and the fix',
    (blocked.whatsapp || []).some((w) =>
      String(w.error || '').includes('disabled') &&
      String(w.error || '').includes('Vendor WA Templates')));
  check('the SHEET delivery still went through — only the phone is blocked',
    (blocked.vendors || []).some((v) => v.sheet === 'ok'));

  // Missing: the pre-template free-form behaviour, unchanged.
  collections.vendorWaTemplates = [];
  sentWhatsApp.length = 0;
  await fanOut(db, 'hotelRequests', 'req-tpl-none', {
    number: 'MF-REQ-TPL-3', service: 'flight', status: 'newRequest',
    customerName: 'Bilal Ahmed', phone: '03211234567',
    city: 'Lahore → Jeddah', checkIn: '2026-09-22T00:00:00.000Z',
    adults: 1, createdAt: new Date().toISOString(),
  }, sendWhatsApp, twilioConfig);
  check('no template: free-form text went out',
    sentWhatsApp.length > 0 &&
    sentWhatsApp.every((s) => !s.opts.contentSid));
  check('the free-form body carries the requirement lines and the ask',
    sentWhatsApp[0].body.includes('Lahore → Jeddah') &&
    sentWhatsApp[0].body.includes('Google Sheet'));
  check('the free-form body carries no customer identity',
    !sentWhatsApp[0].body.includes('Bilal') &&
    !sentWhatsApp[0].body.includes('03211234567'));
}

console.log('\n── 21. Pipeline switches: sheet and WhatsApp independent ──');
{
  // WhatsApp OFF for flights: the sheet still fills, the phone stays
  // silent, and the record names the admin decision.
  collections.vendorWaTemplates = [];
  registryOverrides.flight = { waEnabled: false };
  received.length = 0;
  sentWhatsApp.length = 0;
  const waOffRun = await fanOut(db, 'hotelRequests', 'req-waoff', {
    number: 'MF-REQ-PIPE-1', service: 'flight', status: 'newRequest',
    customerName: 'Bilal Ahmed', phone: '03211234567',
    city: 'Lahore → Jeddah', checkIn: '2026-09-21T00:00:00.000Z',
    adults: 1, createdAt: new Date().toISOString(),
  }, sendWhatsApp, twilioConfig);
  check('WhatsApp OFF: nothing sent', sentWhatsApp.length === 0);
  check('WhatsApp OFF: the record says pipeline off, not failed',
    (waOffRun.whatsapp || []).some((w) =>
      String(w.skipped || '').includes('pipeline off')));
  check('WhatsApp OFF: the sheet delivery still went through',
    (waOffRun.vendors || []).some((v) => v.sheet === 'ok'));

  // Sheet OFF + WhatsApp ON: the requirement the brief underlines —
  // the notification must not depend on the sheet.
  registryOverrides.flight = { sheetEnabled: false };
  received.length = 0;
  sentWhatsApp.length = 0;
  written.updates.length = 0;
  const sheetOffRun = await fanOut(db, 'hotelRequests', 'req-shoff', {
    number: 'MF-REQ-PIPE-2', service: 'flight', status: 'newRequest',
    customerName: 'Bilal Ahmed', phone: '03211234567',
    city: 'Lahore → Jeddah', checkIn: '2026-09-21T00:00:00.000Z',
    adults: 1, createdAt: new Date().toISOString(),
  }, sendWhatsApp, twilioConfig);
  // The owner's MASTER sheet is their own record and stays on — only
  // the vendor-facing endpoints must stay untouched.
  check('sheet OFF: no vendor endpoint was touched',
    received.every((r) => r.path === '/master'));
  check('sheet OFF: every vendor row says pipeline off',
    (sheetOffRun.vendors || []).length > 0 &&
    (sheetOffRun.vendors || []).every((v) => v.sheet === 'pipeline off'));
  check('sheet OFF: WhatsApp STILL went to the vendor',
    sentWhatsApp.length >= 1 &&
    sentWhatsApp[0].body.includes('MF-REQ-PIPE-2'));
  check('sheet OFF is not a failure', sheetOffRun.deliveryFailed === false);
  check('sheet OFF: status still advanced on the WhatsApp send',
    written.updates.some((u) => u.id === 'req-shoff' &&
      u.d && u.d.status === 'SENT_TO_VENDORS'));

  delete registryOverrides.flight;
}

// ── 22. Campaign routing: a promo NEVER leaks to the service panel ─────
console.log('\n── 22. Campaign routing ──');
{
  // The whole point: "Saudi Promo" is categorised as an air-ticket
  // campaign, and v-flight is an active air-ticket vendor. Under normal
  // service routing v-flight WOULD be asked to quote. It must not be,
  // unless an admin explicitly said so for this campaign.
  const promoRequest = (id, extra) => ({
    number: `MF-REQ-CAMP-${id}`, service: 'Air Ticket',
    customerName: 'Ayesha K', phone: '03211112222', email: 'a@x.com',
    city: 'LHE-JED', hotelName: 'Economy', adults: 1,
    createdAt: new Date().toISOString(), ...extra,
  });

  // (a) Routing never configured → stored, visible, sent to NOBODY.
  campaignPages['saudi-promo'] = { name: 'Saudi Promo 2026',
    serviceKey: 'flight', mode: 'none', vendorIds: [] };
  received.length = 0;
  sentWhatsApp.length = 0;
  const unconfigured = await fanOut(db, 'hotelRequests', 'req-c1',
    promoRequest(1, { campaignId: 'saudi-promo' }));
  check('unconfigured campaign reaches no vendor at all',
    unconfigured.noVendorMatched === true &&
    received.filter((r) => r.path === '/flight').length === 0 &&
    sentWhatsApp.length === 0);
  check('the desk is told WHY, naming the campaign',
    String(unconfigured.campaignRouting || '').includes('not configured') &&
    unconfigured.campaignId === 'saudi-promo');

  // (b) Manual selection → exactly the ticked vendor, and only it.
  //     v-flight is a live air-ticket vendor and must stay untouched.
  campaignPages['saudi-promo'] = { name: 'Saudi Promo 2026',
    serviceKey: 'flight', mode: 'manualVendors', vendorIds: ['v-multi'] };
  received.length = 0;
  sentWhatsApp.length = 0;
  const manual = await fanOut(db, 'hotelRequests', 'req-c2',
    promoRequest(2, { campaignId: 'saudi-promo' }), sendWhatsApp, twilioConfig);
  check('only the hand-picked vendor is used',
    manual.vendors.length === 1 && manual.vendors[0].vendor === 'v-multi');
  check('the service panel is NOT touched — no air-ticket vendor got it',
    received.every((r) => r.path !== '/flight') &&
    sentWhatsApp.every((w) => w.to !== '+923009999999'));
  check('the picked vendor really received the row',
    received.some((r) => r.path === '/multi'));

  // (c) A vendor the admin did NOT tick is never substituted, even when
  //     it is the perfect service match.
  check('an unticked service-matching vendor is never added',
    !manual.vendors.some((v) => v.vendor === 'v-flight'));

  // (d) Explicit opt-in → the normal panel, on purpose.
  campaignPages['open-promo'] = { name: 'Open Promo',
    serviceKey: 'flight', mode: 'serviceVendors', vendorIds: [] };
  received.length = 0;
  const opened = await fanOut(db, 'hotelRequests', 'req-c3',
    promoRequest(3, { campaignId: 'open-promo' }), sendWhatsApp, twilioConfig);
  check('"existing service vendors" reaches the air-ticket panel',
    opened.vendors.some((v) => v.vendor === 'v-flight'));

  // (e) A campaign with its own book collects rows THERE, not in each
  //     vendor's sheet — one place to compare promo fares.
  settings.gatewayUrl = `${base}/gateway`;
  campaignPages['book-promo'] = { name: 'Book Promo',
    serviceKey: 'flight', mode: 'campaignVendors',
    vendorIds: ['v-multi'], sheetId: 'CAMPAIGN_SHEET_ID',
    sheetTab: 'Air Tickets' };
  received.length = 0;
  await fanOut(db, 'hotelRequests', 'req-c4',
    promoRequest(4, { campaignId: 'book-promo' }), sendWhatsApp, twilioConfig);
  const gw = received.filter((r) => r.path === '/gateway');
  check('the row is appended to the CAMPAIGN sheet, not the vendor sheet',
    gw.length === 1 && gw[0].payload.sheetId === 'CAMPAIGN_SHEET_ID' &&
    gw[0].payload.action === 'appendRequest',
    JSON.stringify(gw.map((g) => g.payload.sheetId)));

  // (e2) A book shared by TWO suppliers holds one row per request, so
  //      only the last to type would be read. Each row goes to its own
  //      supplier's sheet, and the ledger says why.
  campaignPages['book-promo-2'] = { name: 'Book Promo 2',
    serviceKey: 'flight', mode: 'campaignVendors',
    vendorIds: ['v-multi', 'v-flight'], sheetId: 'CAMPAIGN_SHEET_ID',
    sheetTab: 'Air Tickets' };
  received.length = 0;
  written.updates.length = 0;
  await fanOut(db, 'hotelRequests', 'req-c4b',
    promoRequest(44, { campaignId: 'book-promo-2' }), sendWhatsApp, twilioConfig);
  check('two suppliers are not squeezed into one row of one book',
    !received.some((r) => r.payload.sheetId === 'CAMPAIGN_SHEET_ID'),
    JSON.stringify(received.map((r) => [r.path, r.payload.sheetId])));
  check('each row went to its own supplier',
    received.some((r) => r.path === '/multi') &&
    received.some((r) => r.path === '/flight'));
  const recB = written.updates.find((u) => u.id === 'req-c4b' && u.d.fanout);
  check('and the ledger says why',
    /cannot share one book/.test(recB?.d.fanout?.campaignBook || ''),
    JSON.stringify(recB?.d.fanout?.campaignBook));
  delete settings.gatewayUrl;

  // (f) An ordinary request is completely unaffected by any of this.
  received.length = 0;
  const plain = await fanOut(db, 'hotelRequests', 'req-c5', promoRequest(5),
    sendWhatsApp, twilioConfig);
  check('a request with no campaign still uses the service panel',
    plain.vendors.some((v) => v.vendor === 'v-flight'));
}

// ── EVERY outcome lands in the ledger ─────────────────────────────────
//
// `requestFanout/{collection}_{id}` is what the desk's Recent
// distributions reads, and what the Send-to-vendors dialog watches to
// know the attempt finished. The HELD outcomes wrote only `fanout` on
// the request — so pressing Send on a request whose service is disabled
// produced a decision nobody could see and a dialog that span on
// "Delivering…" forever for something the server had already declined
// to send.
console.log('\n── 23. No outcome is invisible ──');
{
  const heldRequest = (n) => ({
    number: `MF-HELD-${n}`, requestRef: `MF-HELD-${n}`,
    service: 'hotel', city: 'Makkah', hotelName: 'Swissotel',
    checkIn: '2026-09-15', checkOut: '2026-09-20', adults: 2,
    customerName: 'Test', phone: '03211234567',
    createdAt: new Date().toISOString(),
  });
  const ledgerFor = (id) =>
    (written.requestFanout || []).filter((x) => x.id === `hotelRequests_${id}`);

  // (a) master switch off
  written.requestFanout.length = 0;
  settings.pipelineEnabled = false;
  const off = await fanOut(db, 'hotelRequests', 'h1', heldRequest(1),
    sendWhatsApp, twilioConfig);
  check('pipeline off is HELD, and says so', off.held === 'pipeline off');
  check('and it is written where the desk can see it',
    ledgerFor('h1').length === 1 &&
    ledgerFor('h1')[0].held === 'pipeline off');
  check('the ledger row carries the reference, so the desk can name it',
    ledgerFor('h1')[0].reference === 'MF-HELD-1');
  delete settings.pipelineEnabled;

  // (b) waiting for a manual send — the state the Send button releases
  written.requestFanout.length = 0;
  settings.autoFanout = false;
  const waiting = await fanOut(db, 'hotelRequests', 'h2', heldRequest(2),
    sendWhatsApp, twilioConfig);
  check('awaiting manual send is HELD and recorded',
    waiting.held === 'awaiting manual send' &&
    ledgerFor('h2')[0].held === 'awaiting manual send');
  // And the desk's Send button releases it, which must ALSO be recorded.
  written.requestFanout.length = 0;
  const released = await fanOut(db, 'hotelRequests', 'h2', heldRequest(2),
    sendWhatsApp, twilioConfig, undefined, { manual: true });
  check('the manual send releases it and delivers',
    !released.held && released.delivered > 0);
  check('and that attempt is recorded too — the dialog waits on THIS',
    ledgerFor('h2').length === 1 && !ledgerFor('h2')[0].held &&
    ledgerFor('h2')[0].delivered > 0);
  delete settings.autoFanout;

  // (c) a required field the admin made mandatory
  written.requestFanout.length = 0;
  registryOverrides.hotel = { requiredFields: ['nonexistentField'] };
  const missing = await fanOut(db, 'hotelRequests', 'h3', heldRequest(3),
    sendWhatsApp, twilioConfig);
  check('a missing required field is HELD, and NAMES the field',
    missing.held === 'missing required fields' &&
    (missing.missing || []).includes('nonexistentField'));
  check('the ledger carries the field list, so the desk can fix it',
    (ledgerFor('h3')[0].missing || []).includes('nonexistentField'));
  delete registryOverrides.hotel;

  // (d) the timestamp the dialog compares against MOVES between attempts.
  // Two sends of the same request must not produce the same `at`, or the
  // dialog cannot tell the new result from the old one.
  written.requestFanout.length = 0;
  await fanOut(db, 'hotelRequests', 'h4', heldRequest(4),
    sendWhatsApp, twilioConfig);
  const first = ledgerFor('h4')[0].at;
  await new Promise((r) => setTimeout(r, 5));
  await fanOut(db, 'hotelRequests', 'h4', heldRequest(4),
    sendWhatsApp, twilioConfig);
  const second = ledgerFor('h4')[1].at;
  check('a second attempt stamps a NEW time — the completion signal',
    !!first && !!second && first !== second, `${first} vs ${second}`);
}

// ── 24. A template variable Meta will actually accept ────────────────
//
// Meta refuses a template parameter containing a newline, a tab, or four
// or more consecutive spaces. Twilio surfaces that as a 400 from the
// Content API — the message is never created, there is no SID, and the
// vendor is simply never told. The requirement summary is built with one
// line per requirement, which is right for the free-form body and fatal
// in a template variable.
console.log('\n── 24. Template variables are flattened for Meta ──');
{
  const { templateVariables, requirementSummary, templateSafe } =
    await import('../../functions/wa-templates.js');
  const req = { number: 'MF-REQ-1', details: { city: 'Makkah',
    checkIn: '2026-09-15', checkOut: '2026-09-20', rooms: 2, adults: 4 } };
  const v = templateVariables('hotel', req, null);
  check('no variable contains a newline',
    !Object.values(v).some((x) => String(x).includes('\n')),
    JSON.stringify(v));
  check('no variable contains a tab or a 4-space run',
    !Object.values(v).some((x) => /\t| {4}/.test(String(x))));
  check('the requirements still read as a list, not a run-on',
    v[3].includes('City: Makkah · Check-in: 2026-09-15'), v[3]);
  check('nothing is lost in the flattening — every fact survives',
    ['Makkah', '2026-09-15', '2026-09-20', 'Rooms: 2', 'Adults: 4']
      .every((f) => v[3].includes(f)), v[3]);
  // The free-form body is a different channel with different rules, and
  // real lines are right there.
  check('the FREE-FORM summary keeps its newlines',
    requirementSummary('hotel', req).includes('\n'));
  check('flattening is idempotent and safe on empty input',
    templateSafe('') === '' && templateSafe(null) === '' &&
    templateSafe('a\n\nb') === 'a · b');
}

// Every outcome of a fan-out used to be two to four INDEPENDENT awaited
// writes at the end of the submission path — the slowest place in the
// request to spend round trips, and the place where a half-written
// outcome does the most damage: a request marked SENT_TO_VENDORS whose
// ledger entry never landed leaves the desk's dialog waiting forever on
// an attempt that finished.
console.log('\n── 25. An outcome is one commit, not four writes ──');
{
  batches.length = 0;
  written.updates.length = 0;
  await fanOut(db, 'hotelRequests', 'req-batch-held',
    { service: 'Hotel Booking', city: 'Makkah', number: 'MF-REQ-BATCH-1',
      customerName: 'A', phone: '03001111111' },
    sendWhatsApp, twilioConfig, Date.now(),
    { settingsOverride: null, manual: false });
  // pipelineEnabled is untouched here, so this one really delivers; the
  // held case below is the one with a single gate.
  check('a delivered outcome commits exactly one batch',
    batches.length === 1, `${batches.length} commits`);
  check('and that batch carries the fanout field, the status, the ' +
    'public mirror and the ledger together',
    batches[0] === 4, `${batches[0]} ops`);

  batches.length = 0;
  settings.pipelineEnabled = false;
  await fanOut(db, 'hotelRequests', 'req-batch-held-2',
    { service: 'Hotel Booking', city: 'Makkah', number: 'MF-REQ-BATCH-2',
      customerName: 'A', phone: '03001111111' },
    sendWhatsApp, twilioConfig, Date.now(), {});
  delete settings.pipelineEnabled;
  check('a HELD outcome is one commit too', batches.length === 1);
  check('with just the fanout field and the ledger', batches[0] === 2,
    `${batches[0]} ops`);

  // The fallback is the property that makes the batch safe to adopt: a
  // db with no batch() — or a commit that throws — must still write
  // every outcome, because the ledger is the record of what happened.
  batches.length = 0;
  const noBatch = { ...db, batch: () => { throw new Error('unsupported'); } };
  const rec = await fanOut(noBatch, 'hotelRequests', 'req-nobatch',
    { service: 'Hotel Booking', city: 'Makkah', number: 'MF-REQ-BATCH-3',
      customerName: 'A', phone: '03001111111' },
    sendWhatsApp, twilioConfig, Date.now(), {});
  check('a db without batch() still completes the fan-out',
    rec && rec.done === true);
  check('and the ledger row still lands, which is what the desk reads',
    (written.requestFanout || [])
      .some((r) => r.id === 'hotelRequests_req-nobatch'));
}

// A multi-city itinerary has N legs, each with its OWN date. The
// request model is flat — one checkIn, one checkOut — so every date
// after the first used to be lost between the browser and the sheet.
// Seen live on MF-REQ-20260815-9145: two legs, one departure date, an
// EMPTY return column, and a supplier with nothing to price leg 2 with.
console.log('\n── 26. Multi-city itineraries reach the vendor intact ──');
{
  const { requirementPairs } =
    await import('../../functions/vendor-row.js');
  const multi = {
    city: 'Lahore → Jeddah · Madinah → Lahore',
    checkIn: '2026-08-25T00:00:00.000Z',
    // The flat mirror the form writes when there is no return leg —
    // identical to checkIn, which is exactly why the old Return column
    // was blank.
    checkOut: '2026-08-25T00:00:00.000Z',
    adults: 6,
    infants: 2,
    cabin: 'Economy',
    tripType: 'Multi-City',
    segments: [
      { from: 'Lahore', to: 'Jeddah', date: '2026-08-25T00:00:00.000Z' },
      { from: 'Madinah', to: 'Lahore', date: '2026-09-02T00:00:00.000Z' },
    ],
  };
  const r = requirementPairs('flight', { details: multi });
  const route = r['Route (From → To)'];
  check('each leg is numbered on its own line',
    /1\) Lahore → Jeddah/.test(route) && /2\) Madinah → Lahore/.test(route),
    JSON.stringify(route));
  check('and each leg carries ITS OWN date',
    /1\).*2026-08-25/.test(route) && /2\).*2026-09-02/.test(route),
    JSON.stringify(route));
  check('the depart column is the FIRST leg',
    r['Depart date'] === '2026-08-25', r['Depart date']);
  // The defect: this was empty, so the supplier could not price the
  // final leg at all.
  check('the return column is the LAST leg, not empty',
    r['Return date'] === '2026-09-02', JSON.stringify(r['Return date']));
  check('infants reach the sheet — the form collected them and the '
    + 'payload dropped them', String(r.Infants) === '2', String(r.Infants));
  check('cabin still lands', r.Cabin === 'Economy', r.Cabin);
}

console.log('\n── 27. One-way and return trips are unchanged ──');
{
  const { requirementPairs } =
    await import('../../functions/vendor-row.js');
  // ONE WAY: checkOut mirrors checkIn, and a "return" equal to the
  // departure is no return at all — that guard must survive.
  const oneWay = requirementPairs('flight', { details: {
    checkIn: '2026-08-25T00:00:00.000Z',
    checkOut: '2026-08-25T00:00:00.000Z',
    segments: [{ from: 'Lahore', to: 'Jeddah',
      date: '2026-08-25T00:00:00.000Z' }],
  } });
  check('a single leg is a plain From → To line, no numbering',
    oneWay['Route (From → To)'] === 'Lahore → Jeddah',
    oneWay['Route (From → To)']);
  check('and the return column stays empty',
    oneWay['Return date'] === '', JSON.stringify(oneWay['Return date']));

  const roundTrip = requirementPairs('flight', { details: {
    checkIn: '2026-08-25T00:00:00.000Z',
    returnDate: '2026-09-05T00:00:00.000Z',
    segments: [{ from: 'Lahore', to: 'Jeddah',
      date: '2026-08-25T00:00:00.000Z' }],
  } });
  check('a round trip still prints its return date',
    roundTrip['Return date'] === '2026-09-05', roundTrip['Return date']);

  // Every request filed before the form sent `segments` must render
  // exactly as it did — this row shape is still arriving from the desk.
  const legacy = requirementPairs('flight', { details: {
    city: 'Lahore → Jeddah',
    checkIn: '2026-08-25T00:00:00.000Z',
    returnDate: '2026-09-05T00:00:00.000Z',
  } });
  check('a request with NO segments still renders from the flat fields',
    legacy['Route (From → To)'] === 'Lahore → Jeddah' &&
    legacy['Depart date'] === '2026-08-25' &&
    legacy['Return date'] === '2026-09-05',
    JSON.stringify(legacy['Route (From → To)']));
}

console.log('\n── A busy Gateway is retried, not recorded as a failure ──');
{
  // v28 of the Gateway takes a script lock around every write and, past
  // its wait, answers {error:"busy", transient:true} with nothing
  // applied. The caller must treat that like a dropped connection.
  settings.gatewayUrl = `${base}/busy-once`;
  busyPosts = 0;
  received.length = 0;
  collections.vendors.push({ id: 'v-gw', name: 'Gateway Vendor',
    phone: '03005550000', services: ['hotel'], sheetId: 'GW-SHEET',
    enabled: true });
  await fanOut(db, 'hotelRequests', 'busy1', {
    requestRef: 'MF-REQ-20260811-0950', number: 'MF-REQ-20260811-0950',
    service: 'hotel', city: 'Makkah', customerName: 'Patient Customer',
    phone: '03210000050', status: 'NEW', createdAt: new Date().toISOString(),
  }, sendWhatsApp, twilioConfig, Date.now());
  const appends = received.filter((r) => r.path === '/busy-once' &&
    r.payload.action === 'appendRequest');
  check('the busy answer is retried', appends.length === 2,
    `${appends.length} appendRequest post(s)`);
  const rec = written.updates.find((u) => u.id === 'busy1' && u.d.fanout);
  const gwv = rec && rec.d.fanout.vendors.find((v) => v.vendor === 'v-gw');
  check('and the delivery is recorded as ok, not failed',
    !!gwv && gwv.sheet === 'ok', JSON.stringify(gwv));
  collections.vendors.pop();
  delete settings.gatewayUrl;
}

server.close();

// ── D6: every form field lands in ITS OWN column ───────────────────────
//
// The live row for MF-REQ-20260816-9457 had "Area / Hotel name" = "BB",
// which is the meal plan. It was reported as an off-by-one in the row
// builder; it was not. The builder reads `hotelName`, and the desk
// dialog had written the composed subtype label into that field because
// the hotel intake had no field for a hotel name at all.
//
// The builder half is asserted here: given a field, it must land in the
// column named for it and nowhere else.
console.log('\n── D6. Field mapping: one field, one column ──');
{
  const { gatewayRow } =
    await import('../../functions/vendor-row.js').then((m) => m.default ?? m);
  const MARKERS = {
    hotel: {
      city: 'MARKER-CITY', hotelName: 'MARKER-HOTEL',
      mealPlan: 'MARKER-MEAL', roomType: 'MARKER-ROOMTYPE',
      specialRequests: 'MARKER-SPECIAL',
    },
    flight: {
      cabin: 'MARKER-CABIN', preferredAirline: 'MARKER-AIRLINE',
      baggage: 'MARKER-BAGGAGE', refundable: 'MARKER-REFUND',
    },
    transport: {
      vehicleType: 'MARKER-VEHICLE', route: 'MARKER-ROUTE',
    },
    visa: {
      visaType: 'MARKER-VISATYPE', entryType: 'MARKER-ENTRY',
      nationality: 'MARKER-NATIONALITY',
    },
    tour: {
      destination: 'MARKER-DEST', packageOrCustom: 'MARKER-PKG',
      mealPlan: 'MARKER-MEALS',
    },
    groupTicket: {
      airline: 'MARKER-AIRLINE', fareType: 'MARKER-FARETYPE',
      baggage: 'MARKER-BAGGAGE',
    },
    umrah: { mealPlan: 'MARKER-MEAL', hotelCategory: 'MARKER-CAT' },
    hajj: { packageTier: 'MARKER-TIER', hotelCategory: 'MARKER-CAT' },
  };
  for (const [key, fields] of Object.entries(MARKERS)) {
    const gr = gatewayRow(key, {
      kind: 'procurement', number: `MF-UNIT-MAP-${key}`, details: fields,
    }, { name: '', slaHours: 24 });
    for (const [field, marker] of Object.entries(fields)) {
      const cols = Object.entries(gr.row)
        .filter(([, v]) => String(v ?? '').includes(marker))
        .map(([c]) => c);
      check(`${key}.${field} lands in exactly one column`,
        cols.length === 1, `${cols.length}: ${cols.join(', ')}`);
    }
    // The specific live symptom: a meal plan must never reach the name
    // column.
    if (fields.mealPlan) {
      const nameCol = gr.row['Area / Hotel name'] ?? '';
      check(`${key}: the meal plan never reaches a name column`,
        !String(nameCol).includes(fields.mealPlan), String(nameCol));
    }
  }
}

// ── A REGISTER-ONLY REQUEST NEVER ATTEMPTED A DISTRIBUTION ────────────
//
// Found on production, 23 Aug 2026. `MF-REQ-20260819-9644 · ZZ CENTRAL
// TEST` was raised with Lead destination = "Register only". Correctly it
// reached no vendor and stayed on NEW. Incorrectly it still wrote a
// distribution row reading `0 delivered` — a record of an attempt that
// was never made, indistinguishable in the delivery log from a genuine
// total failure. That log has exactly one job: answering "which requests
// failed to reach a vendor?", and this made it unable to.
console.log('\n── 24. Register-only writes no distribution ──');
{
  const req = (n) => ({
    number: `MF-REGONLY-${n}`, requestRef: `MF-REGONLY-${n}`,
    service: 'hotel', city: 'Makkah', hotelName: 'Swissotel',
    checkIn: '2026-09-15', checkOut: '2026-09-20', adults: 2,
    customerName: 'ZZ CENTRAL TEST', phone: '03211234567',
    createdAt: new Date().toISOString(),
  });
  settings.pipelineEnabled = true;
  settings.autoFanout = true;

  written.requestFanout.length = 0;
  written.updates.length = 0;
  const only = await fanOut(db, 'hotelRequests', 'ro1',
    { ...req(1), routing: { vendors: 'none' } }, sendWhatsApp, twilioConfig);

  check('it is a completed outcome, not a hold',
    only && only.done === true && !only.held, JSON.stringify(only));
  check('it reached no vendor',
    (only.vendors || []).length === 0 && only.delivered === 0);
  check('and NO distribution row was written',
    (written.requestFanout || []).filter(
      (x) => x.id === 'hotelRequests_ro1').length === 0,
    `${written.requestFanout.length} row(s)`);

  // The `fanout` field on the request is still written, and must be:
  // this trigger listens to the document it is writing and skips one
  // only once `fanout.done` is set. Without it the fan-out re-fires on
  // itself for ever.
  const stamped = (written.updates || []).filter(
    (u) => u.id === 'ro1' && u.d && u.d.fanout);
  check('but the request IS stamped done, or it would re-fire for ever',
    stamped.length >= 1 && stamped[stamped.length - 1].d.fanout.done
      === true,
    JSON.stringify(stamped.map((u) => u.d.fanout)));

  // The control: a normal request still logs its distribution, or this
  // fix would have blinded the log rather than cleaned it.
  written.requestFanout.length = 0;
  await fanOut(db, 'hotelRequests', 'ro2', req(2), sendWhatsApp,
    twilioConfig);
  check('a NORMAL request still writes one',
    (written.requestFanout || []).filter(
      (x) => x.id === 'hotelRequests_ro2').length === 1,
    `${written.requestFanout.length} row(s)`);
}

console.log('\n§18f. one channel refused it; the other delivered it');
{
  // THE LEAK, REPRODUCED. redactContact was applied to six named keys —
  // notes, message, specialRequests, requirements, remarks, comments —
  // and a customer types wherever the form lets them. `sightseeing` is
  // not one of the six, and the row builders read fifteen more fields
  // like it.
  //
  // What made it worse than a missed field: the Apps Script has a
  // PATTERN guard of its own, so it REFUSED the row
  // ({"error":"pii_in_payload","column":"Sightseeing"}) while the
  // vendor WhatsApp, built from the same object, carried the number to
  // every supplier a second later. The desk showed the refusal beside
  // `whatsapp: [{ok:true}]` and never mentioned that the number had
  // gone out.
  const leaky = normalise('hotelRequests', 'r-pii-1', {
    name: 'Bilal Ahmed', phone: '03211234567', email: 'bilal@x.pk',
    service: 'tours', city: 'Istanbul',
    sightseeing:
      'Bosphorus cruise. Guide should call my wife Ayesha Khan '
      + 'on 0300 9998888',
    pickup: 'Reach me at friend.ayesha@example.com for the pickup point',
    pax: '4 adults',
  });

  const sight = String(leaky.details.sightseeing || '');
  check('a number in a NON-listed field is redacted',
    sight.includes('[number removed]') && !sight.includes('9998888'),
    sight);
  check('an email in a non-listed field is redacted',
    String(leaky.details.pickup || '').includes('[email removed]'),
    String(leaky.details.pickup || ''));
  check('and a field carrying no contact detail is left alone',
    leaky.details.pax === '4 adults', String(leaky.details.pax));
  // The line §18 and §18b draw: the customer's OWN number survives
  // redaction in an operational field, so leaksCustomer can refuse the
  // mapping bug loudly instead of quietly tidying it away.
  const mapped = normalise('hotelRequests', 'r-pii-2', {
    name: 'Bilal Ahmed', phone: '03211234567', email: 'bilal@x.pk',
    service: 'flight', preferredAirline: '03211234567',
  });
  check("the customer's OWN number stays put in an operational field",
    String(mapped.details.preferredAirline || '').includes('03211234567'),
    String(mapped.details.preferredAirline));

  // The message the supplier would actually receive.
  const body = vendorMessage(leaky, 'ZZ INTERNAL TEST VENDOR', '', 'sheet_only');
  check('the vendor WhatsApp cannot carry the number either',
    !body.includes('9998888') && !body.includes('bilal.alt@example.com'),
    body.slice(0, 200));

  // The last gate, defined as "redacting it would change it" so the two
  // rules cannot drift apart.
  check('stillCarriesContact catches a raw number',
    stillCarriesContact('call 0300 9998888') === true);
  check('stillCarriesContact catches a raw email',
    stillCarriesContact('mail me at a@b.pk') === true);
  check('stillCarriesContact passes a clean vendor message',
    stillCarriesContact('Istanbul, 4 adults, 3 nights') === false);
  check('customerFieldIn finds nothing when nothing leaks',
    customerFieldIn(normalise('hotelRequests', 'r-clean', {
      name: 'Bilal Ahmed', phone: '03211234567', service: 'tours',
      sightseeing: 'Bosphorus cruise, morning',
    })) === '');
  check('a reference number is not mistaken for a phone number',
    stillCarriesContact('MF-REQ-20260918-0002') === false,
    'SAFE_DIGIT_TOKENS exists so a reference survives redaction');

  // Cleaning every string instead of six meant the redactor met a 200 KB
  // base64 receipt for the first time, and SAFE_DIGIT_TOKENS[0] —
  // `[A-Z]{2,}(?:-[A-Z]+)*-` — backtracked over every split of a long
  // run of capitals. ONE booking took 23 seconds to normalise. The
  // pattern is bounded now and a blob is skipped outright; this is the
  // number that says so.
  const heavy = {
    packageTitle: '14-night Umrah', service: 'umrah',
    customerName: 'Bilal Ahmed', phone: '03211234567',
    travelers: 4, notes: 'ground floor if possible',
    receiptUrl: 'data:image/jpeg;base64,' + 'A'.repeat(200000),
  };
  const t0 = Date.now();
  normalise('bookings', 'bk-perf', heavy);
  const ms = Date.now() - t0;
  check('a booking with a 200 KB receipt normalises in well under a second',
    ms < 500, `${ms}ms — it was 23,293ms before the pattern was bounded`);
}

console.log('\n── The tracking mirror says what the REQUEST says ──');
{
  // Request numbers are sequential and the mirror's `create` is public,
  // so a stranger could pre-create tomorrow's numbers with THEIR
  // phoneKey. The customer's own write was then an update (staff-only)
  // that failed silently, and every later server write — status, the
  // tentative rate, the approved ticket — merged into the stranger's
  // document, which THEIR phone then tracked.
  mirrorSeed['MF-REQ-20260811-0900'] = { status: 'newRequest',
    hotel: 'squatted', city: 'nowhere', phoneKey: '999999999' };
  received.length = 0;
  await fanOut(db, 'hotelRequests', 'sq1', {
    requestRef: 'MF-REQ-20260811-0900', number: 'MF-REQ-20260811-0900',
    service: 'hotel', city: 'Makkah', hotelName: 'Swissotel',
    customerName: 'Real Customer', phone: '03210000009', status: 'NEW',
    createdAt: new Date().toISOString(),
  }, sendWhatsApp, twilioConfig, Date.now());
  const fixed = (written.hotelRequestStatus || []).find(
    (w) => w.id === 'MF-REQ-20260811-0900' && w.phoneKey);
  check("a mirror carrying a stranger's phoneKey is rewritten to the customer's",
    !!fixed && fixed.phoneKey === '210000009', JSON.stringify(fixed));
  check('and the text the stranger typed goes with it',
    !!fixed && fixed.hotel === 'Swissotel' && fixed.city === 'Makkah');

  // The honest case costs a read and writes nothing.
  mirrorSeed['MF-REQ-20260811-0901'] = { status: 'newRequest',
    hotel: 'Deluxe · Makkah', city: 'Makkah, Saudi Arabia',
    phoneKey: '210000010' };
  await fanOut(db, 'hotelRequests', 'sq2', {
    requestRef: 'MF-REQ-20260811-0901', number: 'MF-REQ-20260811-0901',
    service: 'hotel', city: 'Makkah', customerName: 'Honest Customer',
    phone: '03210000010', status: 'NEW', createdAt: new Date().toISOString(),
  }, sendWhatsApp, twilioConfig, Date.now());
  check('a mirror that matches its request is left exactly as the form wrote it',
    !(written.hotelRequestStatus || []).some(
      (w) => w.id === 'MF-REQ-20260811-0901' && 'phoneKey' in w));

  // No mirror at all — the form's write never landed. The server makes
  // one, so the customer can still track by phone.
  await fanOut(db, 'hotelRequests', 'sq3', {
    requestRef: 'MF-REQ-20260811-0902', number: 'MF-REQ-20260811-0902',
    service: 'hotel', city: 'Madinah', customerName: 'Offline Customer',
    phone: '03210000011', status: 'NEW', createdAt: new Date().toISOString(),
  }, sendWhatsApp, twilioConfig, Date.now());
  const made = (written.hotelRequestStatus || []).find(
    (w) => w.id === 'MF-REQ-20260811-0902' && w.phoneKey);
  check('a missing mirror is created from the request',
    !!made && made.phoneKey === '210000011' && made.city === 'Madinah' &&
    made.status === 'NEW', JSON.stringify(made));
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
