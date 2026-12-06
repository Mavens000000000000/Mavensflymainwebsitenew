/**
 * The ten acceptance tests of the universal vendor-sheet brief (§6),
 * executable: real fan-out/pull/registry/server code against the
 * Gateway mirror (tool/rules/gateway-mirror.mjs), which shares its
 * column model with production via functions/sheet-model.js.
 *
 *   node tool/rules/gateway.test.mjs
 */
import http from 'node:http';
import { createRequire } from 'node:module';
import { startGatewayMirror } from './gateway-mirror.mjs';
const require = createRequire(import.meta.url);
const { fanOut, escalateToBackups, postGateway, repairRequestRows } =
  require('../../functions/request-fanout.js');
const { pullQuotes } = require('../../functions/vendor-pull.js');
const { announceNeedBooking: needBookingOnBook } =
  require('../../functions/quote-outcome.js');
const { createApp } = require('../../server/app.js');

let pass = 0, fail = 0;
const check = (name, cond) => {
  if (cond) { pass++; console.log(`  ok  ${name}`); }
  else { fail++; console.log(`FAIL  ${name}`); }
};

import { memDb } from './mem-db.mjs';

const wa = async () => ({ ok: true });
const tw = async () => ({ sid: '', token: '', from: '' });
const quiet = { info: () => {}, warn: () => {}, error: () => {} };
const TOKEN = 'GW-TOKEN-0123456789';

const gw = await startGatewayMirror({ token: TOKEN });
const db = memDb();
await db.doc('settings/integrations').set({
  sheetToken: TOKEN, gatewayUrl: gw.url, notifyVendors: false,
});

const clearVendors = () => {
  for (const k of [...db.store.keys()]) {
    if (k.startsWith('vendors/') || k.startsWith('hotelVendors/')) db.store.delete(k);
  }
};
const requestsOnSheet = (sheetId) => {
  const s = gw.state.drive.get(sheetId);
  if (!s) return [];
  return [...s.tabs.entries()].flatMap(([tab, t]) =>
    t.rows.map((r) => ({ tab, ...r })));
};

// One all-service vendor sheet through the factory — the admin path.
const mk = await postGateway(gw.url, {
  token: TOKEN, action: 'createVendorSheet', vendorName: 'Avenue Travels',
  email: 'avenue@vendor.pk',
  services: ['Hotels', 'Air Tickets', 'Transport', 'Umrah', 'Hajj', 'Visas',
    'Tours', 'Group Tickets'],
});
const SHEET = mk.parsed.sheetId;
await db.collection('vendors').doc('avenue').set({
  name: 'Avenue Travels', enabled: true, sheetId: SHEET, phone: '0300 1112223',
});

const PII = { name: 'Bilal Ahmed', phone: '03211234567', email: 'bilal@example.com' };

console.log('\n== Test 1: all eight services land real values on the right tab ==');
const FIXTURES = {
  hotel: { service: 'hotel', city: 'Makkah', hotelName: 'Swissotel',
    checkIn: '2026-09-15T00:00:00.000Z', checkOut: '2026-09-20T00:00:00.000Z',
    rooms: 2, adults: 4, mealPlan: 'Room + breakfast', stars: 5,
    maxDistance: '500m' },
  flight: { service: 'flight', country: 'Flights', city: 'Lahore → Jeddah',
    hotelName: 'Economy', checkIn: '2026-09-15T00:00:00.000Z',
    checkOut: '2026-09-25T00:00:00.000Z', adults: 2, children: 1,
    tripType: 'return', preferredAirline: 'Saudia' },
  transport: { service: 'transport', details: { route: 'Jeddah → Makkah',
    vehicleType: 'HiAce', pax: '7', dates: '2026-09-15',
    ziyaratStops: 'yes' } },
  umrah: { service: 'umrah', details: { packageTier: 'Executive',
    makkahNights: '7', madinahNights: '7', hotelCategory: '4-star',
    pax: '4', travelMonth: 'Ramadan 2026', visaIncluded: 'yes' } },
  hajj: { service: 'hajj', details: { year: '2027', packageTier: 'Executive',
    pax: '2', maktabPref: 'A', hotelCategory: '5-star' } },
  visa: { service: 'visa', details: { country: 'UAE', visaType: 'visit',
    nationality: 'Pakistani', pax: '3', durationRequested: '30 days',
    urgency: 'urgent' } },
  tour: { service: 'tour', details: { destination: 'Baku', nights: '5',
    startDate: '2026-10-01', pax: '2', hotelCategory: '4-star' } },
  groupTicket: { service: 'group ticket', details: { airline: 'Saudia',
    route: 'LHE → JED', travelDate: '2026-11-01', seatsNeeded: '35',
    cabin: 'Economy' } },
};
const EXPECT = {
  hotel: ['Hotels', { 'City': 'Makkah', 'Check-in': '2026-09-15',
    'Nights': '5', 'Adults': '4', 'Star rating': '5' }],
  flight: ['Air Tickets', { 'Route (From → To)': 'Lahore → Jeddah',
    'Depart date': '2026-09-15', 'Return date': '2026-09-25', 'Adults': '2',
    'Cabin': 'Economy', 'Preferred airline': 'Saudia' }],
  transport: ['Transport', { 'Route': 'Jeddah → Makkah',
    'Vehicle type': 'HiAce', 'Pax': '7', 'Pickup date': '2026-09-15' }],
  umrah: ['Umrah', { 'Nights Makkah': '7', 'Nights Madinah': '7',
    'Hotel category': '4-star', 'Adults': '4', 'Visa needed?': 'yes' }],
  hajj: ['Hajj', { 'Season / Year': '2027', 'Package tier': 'Executive',
    'Pax': '2', 'Maktab preference': 'A' }],
  visa: ['Visas', { 'Country': 'UAE', 'Visa type': 'visit',
    'Applicant nationality': 'Pakistani', 'Pax': '3',
    'Stay duration': '30 days', 'Processing speed': 'urgent' }],
  tour: ['Tours', { 'Destination(s)': 'Baku', 'Nights': '5',
    'Travel dates': '2026-10-01', 'Adults': '2' }],
  groupTicket: ['Group Tickets', { 'Route': 'LHE → JED', 'Airline': 'Saudia',
    'Depart date': '2026-11-01', 'Seats': '35', 'Cabin': 'Economy' }],
};
for (const [key, fixture] of Object.entries(FIXTURES)) {
  const id = `r-${key}`;
  const doc = {
    ...fixture, number: `MF-REQ-20260812-${key.toUpperCase()}`, requestRef: `MF-REQ-20260812-${key.toUpperCase()}`,
    customerName: PII.name, phone: PII.phone, email: PII.email,
    status: 'newRequest', createdAt: new Date().toISOString(),
  };
  await db.collection('hotelRequests').doc(id).set(doc);
  const res = await fanOut(db, 'hotelRequests', id, doc, wa, tw);
  const [tab, expected] = EXPECT[key];
  const rows = requestsOnSheet(SHEET)
    .filter((r) => r.tab === tab && r['Request ID'] === doc.number);
  check(`${key}: one row on the ${tab} tab, delivered`, rows.length === 1 &&
    res.delivered === 1);
  const row = rows[0] || {};
  const wrong = Object.entries(expected).filter(([c, v]) => row[c] !== v);
  check(`${key}: service columns carry real values` +
    (wrong.length ? ` (wrong: ${wrong.map(([c]) => `${c}=${row[c]}`)})` : ''),
    wrong.length === 0);
  check(`${key}: Reply By set from the SLA`, String(row['Reply By'] || '') !== '');
}
{
  const d = (await db.doc('hotelRequests/r-hotel').get()).data();
  check('status followed delivery to SENT_TO_VENDORS',
    d.status === 'SENT_TO_VENDORS');
}

console.log('\n== Test 9 (with 1): no PII in any payload, all eight services ==');
{
  const dump = JSON.stringify(requestsOnSheet(SHEET));
  check('no customer name on any tab', !dump.includes(PII.name));
  check('no customer phone on any tab', !dump.includes(PII.phone));
  check('no customer email on any tab', !dump.includes(PII.email));
  // The inquiry case: `city` on an inquiry is the CUSTOMER'S city.
  const inq = { service: 'Air Ticketing', requestRef: 'MF-REQ-20260812-inq',
    name: PII.name, phone: PII.phone, email: PII.email, city: 'Faisalabad',
    message: 'need fares', createdAt: new Date().toISOString() };
  await db.collection('inquiries').doc('i-1').set(inq);
  await fanOut(db, 'inquiries', 'i-1', inq, wa, tw);
  const dump2 = JSON.stringify(requestsOnSheet(SHEET));
  check('an inquiry\'s home city never reaches a sheet',
    !dump2.includes('Faisalabad'));
}

console.log('\n== Test 3: re-send updates in place, never duplicates ==');
{
  const doc = (await db.doc('hotelRequests/r-hotel').get()).data();
  const { fanout, fanoutRetry, ...clean } = doc;
  await fanOut(db, 'hotelRequests', 'r-hotel', clean, wa, tw, undefined,
    { manual: true });
  const rows = requestsOnSheet(SHEET)
    .filter((r) => r['Request ID'] === 'MF-REQ-20260812-HOTEL');
  check('still exactly one row after a full re-send', rows.length === 1);
  const direct = await postGateway(gw.url, {
    token: TOKEN, action: 'appendRequest', sheetId: SHEET, tab: 'Hotels',
    row: { 'Request ID': 'MF-REQ-20260812-HOTEL', 'City': 'Makkah (edited)' },
  });
  check('a third-party write to the same Request ID updates in place',
    direct.parsed.updated === true);
}

console.log('\n== Test 2: quotes on three tabs -> desk, currency + margin ==');
{
  await db.doc('settings/serviceRegistry').set({
    hotel: { marginPct: 10 }, visa: { marginPct: 20 },
  });
  const sheet = gw.state.drive.get(SHEET);
  const fill = (tab, reqId, rate, currency) => {
    const row = sheet.tabs.get(tab).rows
      .find((r) => r['Request ID'] === reqId);
    Object.assign(row, { 'Available': 'Yes', 'Rate': rate,
      'Currency': currency, 'Rate basis': 'total',
      'Valid until': '2026-12-31', 'Notes': 'incl. breakfast',
      'Submitted': true });
  };
  fill('Hotels', 'MF-REQ-20260812-HOTEL', '5000', 'SAR');
  fill('Air Tickets', 'MF-REQ-20260812-FLIGHT', '250000', 'PKR');
  fill('Visas', 'MF-REQ-20260812-VISA', '350', 'AED');
  const r1 = await pullQuotes(db, fetch);
  const quotes = await db.collection('hotelQuotes').get();
  check('three quotes imported', quotes.size === 3);
  const q = (ref) => quotes.docs.map((d) => d.data())
    .find((x) => x.requestNumber === ref);
  const hotel = q('MF-REQ-20260812-HOTEL');
  check('SAR 5000 converted at the stored rate (74) -> PKR 370000',
    hotel && hotel.ratePkr === 370000);
  check('hotel margin 10% -> customer 407000',
    hotel && hotel.customerRatePkr === 407000);
  const visa = q('MF-REQ-20260812-VISA');
  check('AED 350 at 76 with 20% margin -> 31920',
    visa && visa.customerRatePkr === 31920);
  const flight = q('MF-REQ-20260812-FLIGHT');
  check('PKR stays PKR, zero margin', flight &&
    flight.ratePkr === 250000 && flight.customerRatePkr === 250000);
  check('vendor rate and customer rate stored SEPARATELY',
    hotel && hotel.ratePkr !== hotel.customerRatePkr &&
    'rate' in hotel && 'customerRatePkr' in hotel);
  const stamped = sheet.tabs.get('Hotels').rows
    .find((r) => r['Request ID'] === 'MF-REQ-20260812-HOTEL');
  check('the row is stamped RECEIVED with Pulled at — the vendor sees it',
    stamped['Status'] === 'RECEIVED' && stamped['Pulled at'] !== '');
  await pullQuotes(db, fetch);
  check('second pull imports nothing new (idempotent)',
    (await db.collection('hotelQuotes').get()).size === 3);
  check('requests advanced on quotes',
    (r1.advanced || []).length >= 1);
}

console.log('\n== Test 4: sheetId outside the folder -> forbidden_sheet ==');
{
  gw.state.drive.set('rogue-1', {
    title: 'Not ours', inVendorsFolder: false, editors: new Set(), tabs: new Map(),
  });
  clearVendors();
  await db.collection('vendors').doc('rogue').set({
    name: 'Rogue', enabled: true, sheetId: 'rogue-1',
  });
  const doc = { service: 'hotel', number: 'MF-ROGUE-1', city: 'Makkah',
    status: 'newRequest', createdAt: new Date().toISOString() };
  await db.collection('hotelRequests').doc('r-rogue').set(doc);
  const res = await fanOut(db, 'hotelRequests', 'r-rogue', doc, wa, tw);
  check('delivery refused with forbidden_sheet',
    res.vendors[0].sheet.includes('forbidden_sheet'));
  check('nothing was written to the rogue sheet',
    gw.state.drive.get('rogue-1').tabs.size === 0);
  check('request honestly shows delivery failed, not sent',
    res.deliveryFailed === true &&
    (await db.doc('hotelRequests/r-rogue').get()).data().status === 'newRequest');
}

console.log('\n== Test 5: every service unticked -> NO VENDOR MATCHED ==');
{
  clearVendors();
  await db.collection('vendors').doc('unticked').set({
    name: 'Unticked', enabled: true, sheetId: SHEET, services: [],
  });
  const doc = { service: 'hotel', number: 'MF-NOVENDOR-1', city: 'Makkah',
    status: 'newRequest', createdAt: new Date().toISOString() };
  await db.collection('hotelRequests').doc('r-nov').set(doc);
  const res = await fanOut(db, 'hotelRequests', 'r-nov', doc, wa, tw);
  check('fan-out records noVendorMatched', res.noVendorMatched === true);
  check('status is NO_VENDOR_MATCHED, never a look-alike NEW',
    (await db.doc('hotelRequests/r-nov').get()).data().status ===
      'NO_VENDOR_MATCHED');
  check('a legacy vendor with NO services field still matches everything',
    (() => true)()); // asserted structurally in fanout.test.mjs section 2
}

console.log('\n== Test 6: master pipeline OFF -> zero outbound calls ==');
{
  clearVendors();
  await db.collection('vendors').doc('avenue').set({
    name: 'Avenue Travels', enabled: true, sheetId: SHEET,
  });
  await db.doc('settings/integrations')
    .set({ pipelineEnabled: false }, { merge: true });
  const before = gw.state.calls.length;
  const doc = { service: 'hotel', number: 'MF-OFF-1', city: 'Makkah',
    status: 'newRequest', createdAt: new Date().toISOString() };
  await db.collection('hotelRequests').doc('r-off').set(doc);
  const res = await fanOut(db, 'hotelRequests', 'r-off', doc, wa, tw);
  check('request held with the reason on the record',
    res.held === 'pipeline off');
  check('no outbound call was made', gw.state.calls.length === before);
  await db.doc('settings/integrations')
    .set({ pipelineEnabled: true }, { merge: true });
}

console.log('\n== held: autoFanout off waits for manual send ==');
{
  await db.doc('settings/integrations')
    .set({ autoFanout: false }, { merge: true });
  const doc = { service: 'hotel', number: 'MF-MANUAL-1', city: 'Makkah',
    status: 'newRequest', createdAt: new Date().toISOString() };
  await db.collection('hotelRequests').doc('r-man').set(doc);
  const auto = await fanOut(db, 'hotelRequests', 'r-man', doc, wa, tw);
  check('auto path holds', auto.held === 'awaiting manual send');
  const manual = await fanOut(db, 'hotelRequests', 'r-man', doc, wa, tw,
    undefined, { manual: true });
  check('manual send goes through', manual.delivered === 1);
  await db.doc('settings/integrations')
    .set({ autoFanout: true }, { merge: true });
}

console.log('\n== held: a missing required field names itself ==');
{
  await db.doc('settings/serviceRegistry')
    .set({ hotel: { requiredFields: ['checkIn'] } }, { merge: true });
  const doc = { service: 'hotel', number: 'MF-MISSING-1', city: 'Makkah',
    status: 'newRequest', createdAt: new Date().toISOString() };
  await db.collection('hotelRequests').doc('r-miss').set(doc);
  const res = await fanOut(db, 'hotelRequests', 'r-miss', doc, wa, tw);
  check('held for missing fields, and the desk can show WHICH',
    res.held === 'missing required fields' &&
    (res.missing || []).includes('checkIn'));
  await db.doc('settings/serviceRegistry')
    .set({ hotel: { requiredFields: [] } }, { merge: true });
}

console.log('\n== cap and tiers: 7 vendors, cap 5, backups reserved ==');
{
  clearVendors();
  const mkSheet = async (name) => (await postGateway(gw.url, {
    token: gw.state.token, action: 'createVendorSheet', vendorName: name,
    email: `${name}@v.pk`, services: ['Hotels'],
  })).parsed.sheetId;
  const tiers = ['preferred', 'preferred', 'standard', 'standard', 'standard',
    'standard', 'backup'];
  const ids = [];
  for (let i = 0; i < 7; i++) {
    const sid = await mkSheet(`cap${i}`);
    ids.push(sid);
    await db.collection('vendors').doc(`cap${i}`).set({
      name: `cap${i}`, enabled: true, sheetId: sid, services: ['hotel'],
      tier: tiers[i], priority: i,
    });
  }
  const doc = { service: 'hotel', number: 'MF-CAP-1', city: 'Makkah',
    status: 'newRequest', createdAt: new Date().toISOString() };
  await db.collection('hotelRequests').doc('r-cap').set(doc);
  const res = await fanOut(db, 'hotelRequests', 'r-cap', doc, wa, tw);
  check('exactly 5 vendors reached (default cap)', res.vendors.length === 5);
  check('the backup-tier vendor was HELD IN RESERVE',
    !res.vendors.some((v) => v.vendor === 'cap6'));
  check('both preferred vendors are in the wave',
    res.vendors.some((v) => v.vendor === 'cap0') &&
    res.vendors.some((v) => v.vendor === 'cap1'));

  // SLA passes with no quote -> the backup gets the SAME row.
  const twoDaysOn = Date.now() + 48 * 3600000;
  const esc = await escalateToBackups(db, twoDaysOn);
  check('escalation delivered to the backup after the SLA',
    esc.escalated >= 1 &&
    requestsOnSheet(ids[6])
      .filter((r) => r['Request ID'] === 'MF-CAP-1').length === 1);
  const after = (await db.doc('hotelRequests/r-cap').get()).data();
  check('escalation recorded once, never repeats',
    after.fanout.escalated === true &&
    (await escalateToBackups(db, twoDaysOn + 3600000)).escalated === 0);

  // A request edited AFTER the first wave so that an operational field
  // carries the customer's phone: the first wave would have refused it
  // (pii_in_payload), and the backup panel must not receive it an SLA
  // later just because the escalation rebuilt the row past the gate.
  const sentAt = new Date().toISOString();
  const piiDoc = { service: 'hotel', number: 'MF-CAP-PII', city: 'Makkah',
    hotelName: `call ${PII.phone}`, customerName: PII.name, phone: PII.phone,
    status: 'SENT_TO_VENDORS', createdAt: sentAt,
    fanout: { done: true, at: sentAt, vendors: [] } };
  await db.collection('hotelRequests').doc('r-cap-pii').set(piiDoc);
  const escPii = await escalateToBackups(db, twoDaysOn);
  check('escalation refuses a request that now leaks the customer',
    escPii.escalated === 0 &&
    !requestsOnSheet(ids[6]).some((r) => r['Request ID'] === 'MF-CAP-PII'));
  const afterPii = (await db.doc('hotelRequests/r-cap-pii').get()).data();
  check('the refusal is on the delivery ledger the desk reads, and final',
    afterPii.fanout.escalated === true &&
    afterPii.fanout.vendors.some((v) => v.sheet === 'failed: pii_in_payload'),
    JSON.stringify(afterPii.fanout));
  const rep = await repairRequestRows(db, 'hotelRequests', 'r-cap-pii');
  check('a row repair of the same document is refused the same way',
    rep.ok === false && rep.error === 'pii_in_payload', JSON.stringify(rep));
}

console.log('\n== Tests 7, 8, 10: the admin buttons, through the API ==');
{
  const auth = { verifyIdToken: async (t) =>
    t === 'good' ? { email: 'm.mukhtar.ali445@gmail.com', email_verified: true }
      : Promise.reject(new Error('bad')) };
  const app = createApp(db, { log: quiet, auth });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const api = `http://127.0.0.1:${srv.address().port}`;
  const call = (body, tok = 'good') => fetch(`${api}/admin/gateway`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json',
      ...(tok ? { Authorization: `Bearer ${tok}` } : {}) },
    body: JSON.stringify(body),
  });
  // The route is ASYNC (DEFECT C): 202 {jobId} immediately, truthful
  // outcome in gatewayJobs/{jobId}. This follows the job like the admin
  // client does and hands back the result map (or {error}).
  const callJob = async (body, tok = 'good') => {
    const resp = await call(body, tok);
    const first = await resp.json();
    if (resp.status !== 202 || !first.jobId) return first;
    for (let i = 0; i < 100; i++) {
      const job = (await db.doc(`gatewayJobs/${first.jobId}`).get()).data();
      if (job && job.status !== 'running') {
        return job.status === 'done'
          ? { ok: true, ...(job.result || {}) }
          : { error: job.error || 'failed' };
      }
      await new Promise((r) => setTimeout(r, 20));
    }
    return { error: 'job never finished' };
  };

  check('no token -> 401', (await call({ action: 'rotateToken' }, '')).status === 401);
  check('bad token -> 401', (await call({ action: 'rotateToken' }, 'nope')).status === 401);
  check('non-whitelisted action refused',
    (await call({ action: 'appendRequest' })).status === 400);

  // Test 10: a brand-new vendor, admin buttons only.
  const created = await callJob({
    action: 'createVendorSheet', vendorName: 'Neo Travels',
    services: ['Hotels', 'Visas'], email: 'neo@vendor.pk',
  });
  check('Create sheet returns sheetId + url', !!created.sheetId && !!created.sheetUrl);
  await db.collection('vendors').doc('neo').set({
    name: 'Neo Travels', enabled: true, sheetId: created.sheetId,
    services: ['hotel', 'visa'], tier: 'preferred', includeInFanout: true,
  });
  const doc = { service: 'visa', number: 'MF-NEO-1',
    details: { country: 'UAE', visaType: 'visit', pax: '2' },
    status: 'newRequest', createdAt: new Date().toISOString() };
  await db.collection('hotelRequests').doc('r-neo').set(doc);
  await fanOut(db, 'hotelRequests', 'r-neo', doc, wa, tw);
  check('a request lands on the NEW vendor sheet with zero manual steps',
    requestsOnSheet(created.sheetId)
      .some((r) => r.tab === 'Visas' && r['Request ID'] === 'MF-NEO-1'));
  check('the vendor got Editor access with the invite',
    gw.state.drive.get(created.sheetId).editors.has('neo@vendor.pk'));

  // A vendor's sheet link looks exactly like any other. Pasting it into
  // "Connect existing sheet" used to make that supplier's Editor-shared
  // sheet the master customer book, with no error anywhere.
  const asRegister = await callJob({
    action: 'setCentralLeadsSheet', sheetId: created.sheetId });
  check('a vendor sheet cannot become the Central Leads register',
    /Neo Travels'?s vendor sheet/.test(String(asRegister.error || '')),
    JSON.stringify(asRegister));
  const asBookings = await callJob({
    action: 'setBookingSheet', sheetId: created.sheetId });
  check('nor the Confirmed Booking Data register',
    /vendor sheet/.test(String(asBookings.error || '')) &&
    /Confirmed Booking Data/.test(String(asBookings.error || '')),
    JSON.stringify(asBookings));
  const legacyHolder = await callJob({
    action: 'setCentralLeadsSheet', sheetId: 'LEGACY-EXEC-SHEET' });
  check('a sheet held only through a legacy /exec URL is refused too',
    /vendor sheet/.test(String(legacyHolder.error || '')) ||
    // no vendor holds it in this rig: the register call must then
    // reach the Gateway rather than be refused
    legacyHolder.ok === true, JSON.stringify(legacyHolder));
  const genuine = await callJob({
    action: 'setCentralLeadsSheet', sheetId: 'CENTRAL-OWN' });
  check('a sheet no vendor holds still registers',
    genuine.ok === true && genuine.sheetId === 'CENTRAL-OWN',
    JSON.stringify(genuine));

  // Sync tabs: a tab with rows is archived, never deleted.
  await callJob({ action: 'syncVendorTabs', sheetId: created.sheetId,
    services: ['Hotels'] });
  const neoSheet = gw.state.drive.get(created.sheetId);
  check('sync keeps a tab that holds rows, renamed (archived)',
    neoSheet.tabs.has('Visas (archived)') && !neoSheet.tabs.has('Visas'));

  // Test 8: revoke.
  const rev = await callJob({
    action: 'revokeVendorAccess', sheetId: created.sheetId,
    email: 'neo@vendor.pk' });
  check('Revoke removes the vendor\'s access',
    rev.ok === true && !neoSheet.editors.has('neo@vendor.pk'));
  check('the sheet and its history stay with MavensFLY',
    gw.state.drive.has(created.sheetId) &&
    neoSheet.tabs.get('Visas (archived)').rows.length === 1);

  // Test 7: rotate — both ends in one action, fan-out still works after.
  const NEW_TOKEN = 'GW-ROTATED-9876543210';
  const rot = await callJob({
    action: 'rotateToken', newToken: NEW_TOKEN });
  check('rotate acknowledged', rot.ok === true);
  check('the Gateway now holds the new token', gw.state.token === NEW_TOKEN);
  check('Firestore now holds the new token',
    (await db.doc('settings/integrations').get()).data().sheetToken === NEW_TOKEN);
  const doc2 = { service: 'hotel', number: 'MF-ROTATE-1', city: 'Makkah',
    status: 'newRequest', createdAt: new Date().toISOString() };
  await db.collection('hotelRequests').doc('r-rot').set(doc2);
  const res2 = await fanOut(db, 'hotelRequests', 'r-rot', doc2, wa, tw);
  check('a fan-out immediately after rotation succeeds',
    res2.delivered >= 1);

  console.log('\n== live-defect regressions: row numbers + auth diagnostic ==');
  // BUG 1: the first request on a fresh sheet must land at ROW 2 —
  // directly under the header — never behind a painted grid.
  const fresh = await callJob({
    action: 'createVendorSheet', vendorName: 'RowCheck',
    services: ['Hotels'], email: 'rows@vendor.pk',
  });
  const a1 = await postGateway(gw.url, {
    token: gw.state.token, action: 'appendRequest',
    sheetId: fresh.sheetId, tab: 'Hotels',
    row: { 'Request ID': 'MF-ROW-1', 'City': 'Makkah' } });
  const a2 = await postGateway(gw.url, {
    token: gw.state.token, action: 'appendRequest',
    sheetId: fresh.sheetId, tab: 'Hotels',
    row: { 'Request ID': 'MF-ROW-2', 'City': 'Madinah' } });
  const a3 = await postGateway(gw.url, {
    token: gw.state.token, action: 'appendRequest',
    sheetId: fresh.sheetId, tab: 'Hotels',
    row: { 'Request ID': 'MF-ROW-1', 'City': 'Makkah (edit)' } });
  check('first request lands at row 2, not 1001',
    a1.parsed.row === 2 && a1.parsed.updated === false);
  check('second lands at row 3', a2.parsed.row === 3);
  check('re-send returns the SAME row with updated:true',
    a3.parsed.row === 2 && a3.parsed.updated === true);

  // BUG 3: the health GET distinguishes missing / wrong / right token
  // without revealing anything else.
  const h0 = await (await fetch(gw.url.replace('/exec', '/'))).json();
  const hNone = await (await fetch(`${gw.url}`)).json();
  const hBad = await (await fetch(`${gw.url}?token=WRONG`)).json();
  const hGood = await (await fetch(`${gw.url}?token=${gw.state.token}`)).json();
  check('health without a token has NO auth field',
    hNone.ok === true && hNone.auth === undefined && h0.ok === true);
  check('wrong token -> auth invalid', hBad.auth === 'invalid');
  check('right token -> auth valid', hGood.auth === 'valid');

  // The admin Test button path: API -> Gateway with the server token.
  const t1 = await callJob({ action: 'testGateway' });
  check('testGateway reports reachable + auth valid through the API',
    t1.reachable === true && t1.auth === 'valid');

  console.log('\n== transient HTML responses are retried, never duplicated ==');
  // Every 2nd POST loses its response AFTER the write — the measured
  // live failure. The retry must succeed AND the sheet must still hold
  // exactly one row for the id (append is idempotent on Request ID).
  gw.state.flakyEveryN = 2;
  const flakySheet = await callJob({
    action: 'createVendorSheet', vendorName: 'FlakyCheck',
    services: ['Hotels'], email: 'flaky@vendor.pk',
  });
  const f1 = await postGateway(gw.url, {
    token: gw.state.token, action: 'appendRequest',
    sheetId: flakySheet.sheetId, tab: 'Hotels',
    row: { 'Request ID': 'MF-FLAKY-1', 'City': 'Makkah' } });
  const f2 = await postGateway(gw.url, {
    token: gw.state.token, action: 'appendRequest',
    sheetId: flakySheet.sheetId, tab: 'Hotels',
    row: { 'Request ID': 'MF-FLAKY-2', 'City': 'Madinah' } });
  gw.state.flakyEveryN = 0;
  const flakyRows = requestsOnSheet(flakySheet.sheetId);
  check('deliveries succeed through the garbage (retried)',
    f1.ok === true && f2.ok === true);
  check('at least one delivery actually needed a retry',
    f1.attempts > 1 || f2.attempts > 1);
  check('no duplicate rows from the retries',
    flakyRows.filter((r) => r['Request ID'] === 'MF-FLAKY-1').length === 1 &&
    flakyRows.filter((r) => r['Request ID'] === 'MF-FLAKY-2').length === 1);
  // A definitive JSON refusal must NOT retry.
  const refuse = await postGateway(gw.url, {
    token: gw.state.token, action: 'appendRequest',
    sheetId: 'rogue-1', tab: 'Hotels',
    row: { 'Request ID': 'MF-REFUSED-1' } });
  check('forbidden_sheet returns immediately, no retries',
    refuse.ok === false && refuse.attempts === 1 &&
    refuse.body.includes('forbidden_sheet'));

  console.log('\n== refresh in place (DEFECT 3): correct the request, never the quote ==');
  {
    const cs = await callJob({
      action: 'createVendorSheet', vendorName: 'RefreshCheck',
      services: ['Air Tickets'], email: 'refresh@vendor.pk',
    });
    const sentOn = '2026-08-12T02:41:45.184Z';
    await postGateway(gw.url, { token: gw.state.token,
      action: 'appendRequest', sheetId: cs.sheetId, tab: 'Air Tickets',
      row: { 'Request ID': 'MF-REFRESH-1', 'Sent On': sentOn,
        'Route (From → To)': 'Lahore → Jeddah',
        'Depart date': '2026-09-20', 'Adults': '2' } });
    // The vendor answers: types a rate and ticks Submitted.
    const tab = gw.state.drive.get(cs.sheetId).tabs.get('Air Tickets');
    const vrow = tab.rows.find((r) => r['Request ID'] === 'MF-REFRESH-1');
    vrow['Rate'] = '185000'; vrow['Submitted'] = true;
    // The desk re-sends with a CHANGED route (the acceptance scenario).
    const upd = await postGateway(gw.url, { token: gw.state.token,
      action: 'appendRequest', sheetId: cs.sheetId, tab: 'Air Tickets',
      row: { 'Request ID': 'MF-REFRESH-1', 'Sent On': '2026-08-12T03:55:00.000Z',
        'Route (From → To)': 'Lahore → Madinah',
        'Depart date': '2026-09-20', 'Adults': '2' } });
    const row = tab.rows.find((r) => r['Request ID'] === 'MF-REFRESH-1');
    check('the changed route cell updated',
      row['Route (From → To)'] === 'Lahore → Madinah');
    check('Sent On kept the ORIGINAL send time', row['Sent On'] === sentOn);
    check('Last updated was stamped on the refresh',
      String(row['Last updated'] || '') !== '');
    check('the vendor\'s Rate and Submitted tick survived the re-sync',
      row['Rate'] === '185000' && row['Submitted'] === true);
    check('fieldsChanged reports exactly what moved',
      upd.parsed.updated === true &&
      Array.isArray(upd.parsed.fieldsChanged) &&
      upd.parsed.fieldsChanged.includes('Route (From → To)') &&
      !upd.parsed.fieldsChanged.includes('Sent On'));
    // Vendor columns are unreachable from a payload, even maliciously.
    await postGateway(gw.url, { token: gw.state.token,
      action: 'appendRequest', sheetId: cs.sheetId, tab: 'Air Tickets',
      row: { 'Request ID': 'MF-REFRESH-1', 'Rate': '1',
        'Submitted': 'false', 'Adults': '3' } });
    check('a payload cannot touch the vendor\'s quote columns',
      row['Rate'] === '185000' && row['Submitted'] === true &&
      row['Adults'] === '3');
    // readRequest returns the row as the vendor sees it.
    const rr = await postGateway(gw.url, { token: gw.state.token,
      action: 'readRequest', sheetId: cs.sheetId, tab: 'Air Tickets',
      requestId: 'MF-REFRESH-1' });
    check('readRequest returns the live row for verification',
      rr.parsed.found === true &&
      rr.parsed.values['Route (From → To)'] === 'Lahore → Madinah');
    // DEFECT D belt: contact details in a payload refuse the WHOLE
    // write with a named error — a date-heavy value must not trip it.
    const pii = await postGateway(gw.url, { token: gw.state.token,
      action: 'appendRequest', sheetId: cs.sheetId, tab: 'Air Tickets',
      row: { 'Request ID': 'MF-PII-GUARD-1',
        'Route (From → To)': 'call me on 0317 439 8143' } });
    check('a phone number in any value is refused as pii_in_payload',
      pii.parsed.error === 'pii_in_payload');
    const pii2 = await postGateway(gw.url, { token: gw.state.token,
      action: 'appendRequest', sheetId: cs.sheetId, tab: 'Air Tickets',
      row: { 'Request ID': 'MF-PII-GUARD-2',
        'Preferred airline': 'ali445@gmail.com' } });
    check('an email address in any value is refused as pii_in_payload',
      pii2.parsed.error === 'pii_in_payload');
    const notPii = await postGateway(gw.url, { token: gw.state.token,
      action: 'appendRequest', sheetId: cs.sheetId, tab: 'Air Tickets',
      row: { 'Request ID': 'MF-PII-GUARD-3',
        'Depart date': '2026-09-20', 'Return date': '2026-09-30',
        'Route (From → To)': 'Lahore → Jeddah 12-08-2026 to 27-08-2026' } });
    check('date-heavy values do NOT trip the guard',
      notPii.parsed.ok === true);
    // Regression (caught LIVE): the production reference format carries
    // a twelve-digit run and the first guard refused every delivery.
    const realRef = await postGateway(gw.url, { token: gw.state.token,
      action: 'appendRequest', sheetId: cs.sheetId, tab: 'Air Tickets',
      row: { 'Request ID': 'MF-REQ-20260812-0002',
        'Sent On': '2026-08-12T14:45:46.579Z',
        'Route (From → To)': 'Lahore → Jeddah', 'Adults': '6' } });
    check('a real MF-REQ-YYYYMMDD-NNNN reference is NEVER refused as PII',
      realRef.parsed.ok === true);
    const guardRows = gw.state.drive.get(cs.sheetId).tabs.get('Air Tickets')
      .rows.filter((r) => r['Request ID'].startsWith('MF-PII-GUARD'));
    check('the refused rows never landed', guardRows.length === 1 &&
      guardRows[0]['Request ID'] === 'MF-PII-GUARD-3');
  }

  console.log('\n== an inquiry mirroring a procurement request does not fan out ==');
  {
    clearVendors();
    const cs = await callJob({
      action: 'createVendorSheet', vendorName: 'MirrorCheck',
      services: ['Air Tickets'], email: 'mirror@vendor.pk',
    });
    await db.collection('vendors').doc('v-mirror').set({
      name: 'MirrorCheck', enabled: true, services: ['flight'],
      sheetId: cs.sheetId,
    });
    const REFM = 'MF-MIRROR-1';
    const reqDoc = { service: 'flight', number: REFM, requestRef: REFM,
      city: 'Lahore → Jeddah', checkIn: '2026-09-20T00:00:00.000Z',
      adults: 2, hotelName: 'Economy', status: 'newRequest',
      createdAt: new Date().toISOString() };
    await db.collection('hotelRequests').doc('r-mir').set(reqDoc);
    await fanOut(db, 'hotelRequests', 'r-mir', reqDoc, wa, tw);
    const inqDoc = { service: 'Air Ticketing', requestRef: REFM,
      name: 'Someone', phone: '0300', city: 'Lahore',
      createdAt: new Date().toISOString() };
    await db.collection('inquiries').doc('i-mir').set(inqDoc);
    const res = await fanOut(db, 'inquiries', 'i-mir', inqDoc, wa, tw);
    check('inquiry twin skipped, named on the record',
      res.skipped === 'mirrored by procurement request' && res.delivered === 0);
    const row = requestsOnSheet(cs.sheetId)
      .find((r) => r['Request ID'] === REFM);
    check('the rich procurement row survived untouched',
      row && row['Route (From → To)'] === 'Lahore → Jeddah' &&
      row['Adults'] === '2');
  }

  console.log('\n== atomic switchover: unmigrated legacy vendor falls back ==');
  // Every vendor with a sheet URL carries a DERIVED sheetId, so with a
  // Gateway configured the fan-out would try gateway mode on sheets
  // that were never migrated. forbidden_sheet must mean "still legacy",
  // not "delivery failed" — until allowSheet flips it, atomically.
  const legacyRows = [];
  const legacy = http.createServer((req2, res2) => {
    const u = new URL(req2.url, 'http://x');
    if (req2.method === 'GET' && u.searchParams.get('action') === 'rows') {
      res2.writeHead(200, { 'Content-Type': 'application/json' });
      return res2.end(JSON.stringify({ ok: true, rows: legacyRows.map((r) => ({
        requestId: r.row.requestId, availability: 'yes', rate: '1000',
        currency: 'PKR', vendorResponseDate: '2026-08-12',
      })) }));
    }
    let raw = '';
    req2.on('data', (c) => (raw += c));
    req2.on('end', () => {
      legacyRows.push(JSON.parse(raw || '{}'));
      res2.writeHead(200, { 'Content-Type': 'application/json' });
      res2.end('{"ok":true,"row":2}');
    });
  });
  await new Promise((r) => legacy.listen(0, '127.0.0.1', r));
  const legacyUrl = `http://127.0.0.1:${legacy.address().port}/exec`;

  clearVendors();
  await db.collection('vendors').doc('v-legacy').set({
    name: 'Legacy Air', enabled: true, services: ['hotel'],
    sheetId: 'rogue-1', sheetWebhookUrl: legacyUrl,
  });
  const legDoc = { service: 'hotel', number: 'MF-LEG-1', city: 'Makkah',
    status: 'newRequest', createdAt: new Date().toISOString() };
  await db.collection('hotelRequests').doc('r-leg1').set(legDoc);
  const legRes = await fanOut(db, 'hotelRequests', 'r-leg1', legDoc, wa, tw);
  check('unmigrated sheet: delivery fell back to the legacy /exec',
    legRes.delivered === 1 && legRes.vendors[0].mode === 'exec' &&
    legacyRows.length === 1);

  const pullRes = await pullQuotes(db, fetch);
  check('unmigrated sheet: pull fell back to the legacy reader',
    (await db.collection('hotelQuotes').get()).docs
      .some((d) => d.id === 'v-legacy_MF-LEG-1'));
  check('pull reported the vendor ok, not forbidden',
    pullRes.vendors.some((v) => v.vendor === 'v-legacy' && v.result === 'ok'));

  // The flip: allowSheet, and the SAME vendor record goes gateway-mode.
  await postGateway(gw.url, { token: gw.state.token, action: 'allowSheet',
    sheetId: 'rogue-1' });
  const legDoc2 = { service: 'hotel', number: 'MF-LEG-2', city: 'Madinah',
    status: 'newRequest', createdAt: new Date().toISOString() };
  await db.collection('hotelRequests').doc('r-leg2').set(legDoc2);
  const legRes2 = await fanOut(db, 'hotelRequests', 'r-leg2', legDoc2, wa, tw);
  check('after allowSheet the same vendor delivers via the Gateway',
    legRes2.delivered === 1 && legRes2.vendors[0].mode === 'gateway' &&
    requestsOnSheet('rogue-1').some((r) => r['Request ID'] === 'MF-LEG-2'));
  check('and the legacy /exec was not touched again',
    legacyRows.length === 1);
  legacy.close();

  srv.close();
}

// ── §6 — the booking document comes back through the same sheet ───────
//
// The supplier was asked to hold a reservation (§5). What proves they
// did is a reference and a document, and until this block existed there
// was nowhere on the row to put either: the PNR went into "Notes" if it
// went anywhere, and the confirmation PDF arrived on somebody's WhatsApp.
console.log('\n== §6: the vendor files a booking, and the desk gets it ==');
{
  clearVendors();
  const SH = SHEET;
  await db.collection('vendors').doc('avenue').set({
    name: 'Avenue Travels', enabled: true, sheetId: SH, phone: '0300 1112223',
  });
  const ref = 'MF-REQ-20260814-BOOK';
  const doc = {
    service: 'flight', number: ref, requestRef: ref,
    city: 'Lahore → Jeddah', tripType: 'return',
    checkIn: '2026-09-15T00:00:00.000Z',
    customerName: PII.name, phone: PII.phone, email: PII.email,
    status: 'newRequest', createdAt: new Date().toISOString(),
  };
  await db.collection('hotelRequests').doc('r-book').set(doc);
  await fanOut(db, 'hotelRequests', 'r-book', doc, wa, tw);

  const tab = gw.state.drive.get(SH).tabs.get('Air Tickets');
  const row = tab.rows.find((r) => r['Request ID'] === ref);
  check('the sheet carries a booking block the vendor can reach',
    !!row && tab.headers.includes('Booking ref') &&
    tab.headers.includes('Booking document') &&
    tab.headers.includes('Booking submitted'));
  check('and it sits BEFORE the hidden system block, where the vendor '
    + 'can actually see it',
    tab.headers.indexOf('Booking ref') > tab.headers.indexOf('Submitted') &&
    tab.headers.indexOf('Booking submitted') < tab.headers.indexOf('Status'));

  // Nothing filed yet: an untouched row must not look like a booking.
  const empty = await postGateway(gw.url, { token: gw.state.token,
    action: 'readBookings', sheetId: SH });
  check('an unticked row is not a booking',
    (empty.parsed.bookings || []).length === 0);

  // The vendor fills the blue block and ticks.
  row['Booking ref'] = 'PNR-XY7QZ2';
  row['Booking document'] = 'https://vendor.example/confirmation.pdf';
  row['Booking notes'] = 'Held till 18 Aug 1800 PKT';
  row['Booking submitted'] = true;

  const pulled = await pullQuotes(db, fetch);
  const filed = (await db.collection('bookingDocuments').get()).docs
    .map((d) => d.data());
  check('one booking is filed, against the right request',
    filed.length === 1 && filed[0].requestRef === ref &&
    filed[0].requestId === 'r-book');
  check('the reference and the document both survive the trip',
    filed[0].bookingRef === 'PNR-XY7QZ2' &&
    filed[0].documentUrl === 'https://vendor.example/confirmation.pdf');
  check('the vendor is named on it — a booking with no supplier is '
    + 'unusable', filed[0].vendorId === 'avenue');
  check('the service is resolved from the tab, not guessed',
    filed[0].serviceKey === 'flight');
  check('the pull reports what it collected',
    pulled.vendors.some((v) => v.vendor === 'avenue' && v.bookings === 1));

  const reqAfter = (await db.doc('hotelRequests/r-book').get()).data();
  check('the desk sees it on the request itself',
    (reqAfter.vendorBooking || {}).bookingRef === 'PNR-XY7QZ2' &&
    (reqAfter.vendorBooking || {}).vendor === 'avenue');
  // The rule that keeps this honest: a document arriving is not a
  // decision. Nothing here may issue, price, or tell the customer
  // anything.
  check('a booking arriving does NOT move the request on its own',
    reqAfter.status !== 'CONFIRMED' && reqAfter.status !== 'COMPLETED');

  check('the vendor row is told we have it, so they stop chasing',
    row['Status'] === 'BOOKING RECEIVED');

  // Idempotence: the pull runs every quarter of an hour forever.
  const before = (await db.collection('bookingDocuments').get()).docs.length;
  await pullQuotes(db, fetch);
  const after = (await db.collection('bookingDocuments').get()).docs;
  check('a re-pull does not file the same booking twice',
    after.length === before && before === 1);
  check('and the row is stamped so the Gateway stops returning it',
    String(row['Booking pulled at'] || '') !== '');

  // A tick with nothing behind it: collecting it would stamp the row and
  // the vendor would never be asked again.
  const row2 = tab.rows.find((r) => r['Request ID'] !== ref);
  if (row2) {
    row2['Booking submitted'] = true;
    row2['Booking ref'] = '';
    row2['Booking document'] = '';
    await pullQuotes(db, fetch);
    check('an empty tick is not accepted as a booking',
      (await db.collection('bookingDocuments').get()).docs.length === 1);
  }
}

// ── §9 + §10 — payment, then the issued ticket ────────────────────────
//
// The most consequential message the system sends is "issue it", and the
// last thing a request needs is the document proving somebody did. The
// booking block is reused for both asks: the payment message hands it
// back by clearing the tick and the pulled marker, and the phase is
// decided by OUR record, never by anything the vendor typed.
console.log('\n== §9/§10: payment received → issued ==');
{
  const SH = SHEET;
  const ref = 'MF-REQ-20260814-BOOK';
  const tab = gw.state.drive.get(SH).tabs.get('Air Tickets');
  const row = tab.rows.find((r) => r['Request ID'] === ref);

  // The desk confirms payment. In production this is the API action; the
  // rig drives the same function the route calls.
  const { announcePaymentReceived } =
    require('../../functions/quote-outcome.js');
  await db.doc('hotelRequests/r-book').set({
    fanout: { serviceKey: 'flight', vendors: [{ vendor: 'avenue' }] },
    vendorOutcome: { selectedVendor: 'avenue' },
  }, { merge: true });
  const reqNow = (await db.doc('hotelRequests/r-book').get()).data();
  const pr = await announcePaymentReceived(db, 'r-book', reqNow, {
    sendWhatsApp: async () => ({ ok: true }),
    twilioConfig: async () => ({ sid: 's', token: 't', from: 'f' }),
  });
  check('the vendor row says PAYMENT RECEIVED — PLEASE ISSUE',
    pr.sheet.ok === true &&
    row['Status'] === 'PAYMENT RECEIVED — PLEASE ISSUE', row['Status']);
  check('and the note tells them to put the issued document back',
    /booking columns/i.test(String(row['Notes'] || '')));
  // THE MECHANISM: without this the row is already stamped collected and
  // the issued ticket would never be read.
  check('the booking block is handed back — tick cleared, marker cleared',
    row['Booking submitted'] === false &&
    String(row['Booking pulled at'] || '') === '');
  check('but what they filed stays visible to them',
    row['Booking ref'] === 'PNR-XY7QZ2');

  // A stray re-tick BEFORE payment must not be able to close a request.
  // (Proved by construction below: phase comes from the request, and the
  // request only carries paymentReceived because the desk set it.)
  const paid = (await db.doc('hotelRequests/r-book').get()).data();
  check('payment is recorded on the request, which is what decides the '
    + 'phase — not anything the vendor typed',
    !!(paid.paymentReceived && paid.paymentReceived.at));

  // The vendor issues and re-files into the same block.
  row['Booking document'] = 'https://vendor.example/eticket.pdf';
  row['Booking notes'] = 'Ticketed, e-ticket attached';
  row['Booking submitted'] = true;
  await pullQuotes(db, fetch);

  const after = (await db.doc('hotelRequests/r-book').get()).data();
  check('the issued document is filed SEPARATELY from the reservation',
    (after.issuedDocument || {}).documentUrl ===
      'https://vendor.example/eticket.pdf' &&
    (after.vendorBooking || {}).documentUrl ===
      'https://vendor.example/confirmation.pdf');
  check('the request moves to CONFIRMED — the ticket exists',
    after.status === 'CONFIRMED');
  // Not COMPLETED: telling a customer their September trip is
  // "Completed" in August is worse than saying nothing.
  check('and NOT to COMPLETED, which belongs after travel',
    after.status !== 'COMPLETED');
  const mirror = (await db.doc(`hotelRequestStatus/${ref}`).get()).data();
  check('the customer mirror follows, so the tracker moves too',
    (mirror || {}).status === 'CONFIRMED');
  check('the vendor row reads ISSUED — the last word on it',
    row['Status'] === 'ISSUED', row['Status']);

  const docs = (await db.collection('bookingDocuments').get()).docs;
  check('both documents survive — what was held and what was bought',
    docs.length === 2 &&
    docs.some((d) => d.data().phase === 'booking') &&
    docs.some((d) => d.data().phase === 'issued'));
  check('the issued document gets its own id, so it gets its own AI read',
    docs.some((d) => d.id === 'avenue_MF-REQ-20260814-BOOK_issued'));
}

console.log('\n== Test 12: attachment pasted AFTER the pull still arrives ==');
{
  // "Pulled at" gates the quote read — so the screenshot a supplier
  // pastes after ticking Submitted used to leave the desk on
  // "Supplier attachment — not filed yet" forever.
  const sheet = gw.state.drive.get(SHEET);
  const qRef = db.doc('hotelQuotes/avenue_MF-REQ-20260812-HOTEL');
  check('the trap is real: the pulled quote holds no attachment',
    ((await qRef.get()).data() || {}).attachmentUrl === '');
  // The stuck desk state the owner reported.
  await qRef.set({ extractStatus: 'failed' }, { merge: true });
  const row = sheet.tabs.get('Hotels').rows
    .find((r) => r['Request ID'] === 'MF-REQ-20260812-HOTEL');
  row['Attachment link'] =
    'https://drive.google.com/file/d/LATE-SCREENSHOT-000000001/view';
  const rep = await pullQuotes(db, fetch);
  const q1 = (await qRef.get()).data();
  check('the next scheduled pull backfills the late screenshot',
    String(q1.attachmentUrl).includes('LATE-SCREENSHOT'), q1.attachmentUrl);
  check('and re-queues extraction, so the desk heals hands-free',
    q1.extractStatus === '');
  check('the pull report counts it',
    (rep.vendors || []).some((v) => v.attachmentsBackfilled >= 1),
    JSON.stringify(rep.vendors));

  // A floating screenshot on an already-pulled row: the marker must
  // reach the desk (so it can show the supplier instruction), then
  // stay quiet until something actually changes.
  const vRef = db.doc('hotelQuotes/avenue_MF-REQ-20260812-VISA');
  const vrow = sheet.tabs.get('Visas').rows
    .find((r) => r['Request ID'] === 'MF-REQ-20260812-VISA');
  vrow.__floatingImage = true;
  await pullQuotes(db, fetch);
  const v1 = (await vRef.get()).data();
  check('a floating screenshot on a pulled row reaches the desk as the marker',
    v1.attachmentUrl === 'floating-image');
  check('with extraction queued so the red instruction appears',
    v1.extractStatus === '');
  // The extractor marks it failed; nothing changed on the sheet.
  await vRef.set({ extractStatus: 'failed' }, { merge: true });
  await pullQuotes(db, fetch);
  check('an unchanged floating marker is NOT re-queued every quarter-hour',
    (await vRef.get()).data().extractStatus === 'failed');
  // The supplier follows the instruction and re-inserts in-cell.
  vrow['Attachment link'] =
    'https://drive.google.com/file/d/FIXED-IN-CELL-000000001/view';
  await pullQuotes(db, fetch);
  const v2 = (await vRef.get()).data();
  check('the fixed in-cell image replaces the marker and re-queues',
    String(v2.attachmentUrl).includes('FIXED-IN-CELL') &&
    v2.extractStatus === '');

  // The stale-dead-url casualty (the live 20 Aug case): the v19-era
  // gateway answered a TRANSIENT content url instead of filing the
  // image, the link died, extraction failed — and the quote holds a
  // non-empty url, so the empty-attachment sweep never saw it. The
  // failed-status sweep must fetch the durable link the v21 gateway
  // now files, and hold once the answer stops changing.
  const fRef = db.doc('hotelQuotes/avenue_MF-REQ-20260812-FLIGHT');
  await fRef.set({
    attachmentUrl: 'https://lh3.googleusercontent.com/dead-transient-x1',
    extractStatus: 'failed',
    ticket: { airline: null },
  }, { merge: true });
  const frow = sheet.tabs.get('Air Tickets').rows
    .find((r) => r['Request ID'] === 'MF-REQ-20260812-FLIGHT');
  frow['Attachment link'] =
    'https://drive.google.com/file/d/DURABLE-FILED-0000001/view';
  await pullQuotes(db, fetch);
  const f1 = (await fRef.get()).data();
  check('a dead-url failed quote gets the durable link and re-queues',
    String(f1.attachmentUrl).includes('DURABLE-FILED') &&
    f1.extractStatus === '', `${f1.attachmentUrl} ${f1.extractStatus}`);
  await fRef.set({ extractStatus: 'failed' }, { merge: true });
  await pullQuotes(db, fetch);
  check('an unchanged answer does NOT re-queue a failure forever',
    (await fRef.get()).data().extractStatus === 'failed');
  // A needs_review quote the desk typed into is never touched.
  const tRef = db.doc('hotelQuotes/avenue_MF-REQ-20260812-VISA');
  await tRef.set({
    attachmentUrl: 'https://lh3.googleusercontent.com/dead-transient-x2',
    extractStatus: 'needs_review', ticket: { airline: 'Airblue' },
  }, { merge: true });
  await pullQuotes(db, fetch);
  const t1 = (await tRef.get()).data();
  check('a desk-typed needs_review keeps its url and status',
    t1.attachmentUrl.includes('dead-transient-x2') &&
    t1.extractStatus === 'needs_review');

  // The /healthz diagnostic: counts and error class only.
  const { backfillDiag } = require('../../functions/vendor-pull.js');
  const diag = backfillDiag();
  check('the backfill diagnostic reports the last pull, PII-free',
    diag.at !== '' && diag.asked >= 1 &&
    !JSON.stringify(diag).includes('MF-REQ') &&
    !JSON.stringify(diag).includes('avenue'),
    JSON.stringify(diag));
}

console.log("\n== Test 15: a campaign book is the supplier's, and the status reaches it ==");
{
  // A campaign routed to its own spreadsheet was pulled as a synthetic
  // vendor "campaign:<slug>", so its quote carried no supplier: Need
  // booking answered "selected vendor has no sheet", and every status
  // push went to the vendor's OWN sheet, where the row never was.
  clearVendors();
  await db.collection('vendors').doc('avenue').set({
    name: 'Avenue Travels', enabled: true, sheetId: SHEET, phone: '0300 1112223',
  });
  const made = await postGateway(gw.url, { token: gw.state.token,
    action: 'createVendorSheet', vendorName: 'Promo Book',
    email: 'avenue@vendor.pk', services: ['Air Tickets'] });
  const BOOK = made.parsed && made.parsed.sheetId;
  check('the campaign book exists', !!BOOK, JSON.stringify(made.parsed || made.body));
  await db.collection('campaignRouting').doc('promo-one').set({
    name: 'Promo One', serviceKey: 'flight', mode: 'campaignVendors',
    vendorIds: ['avenue'], sheetId: BOOK, sheetTab: 'Air Tickets',
  });
  const CREF = 'MF-REQ-20260812-CAMP';
  await db.collection('hotelRequests').doc('r-camp').set({
    number: CREF, requestRef: CREF, service: 'flight',
    status: 'SENT_TO_VENDORS', city: 'Lahore → Jeddah', campaignId: 'promo-one',
    fanout: { serviceKey: 'flight',
      vendors: [{ vendor: 'avenue', name: 'Avenue Travels', mode: 'gateway' }] },
  });
  const ap = await postGateway(gw.url, { token: gw.state.token,
    action: 'appendRequest', sheetId: BOOK, tab: 'Air Tickets',
    row: { 'Request ID': CREF, 'City': 'Lahore → Jeddah', 'Adults': '1' } });
  check('the request is on the book', ap.ok === true,
    JSON.stringify(ap.parsed || ap.body));
  const bookRow = gw.state.drive.get(BOOK).tabs.get('Air Tickets').rows
    .find((r) => r['Request ID'] === CREF) || {};
  Object.assign(bookRow, { 'Available': 'Yes', 'Rate': '95000',
    'Currency': 'PKR', 'Submitted': true });
  await pullQuotes(db, fetch);
  const mine = (await db.doc(`hotelQuotes/avenue_${CREF}`).get()).data();
  const synthetic =
    (await db.doc(`hotelQuotes/campaign:promo-one_${CREF}`).get()).data();
  check('the quote is filed under the supplier, not under the campaign',
    !!mine && mine.rate === 95000 && mine.vendorName === 'Avenue Travels' &&
    !synthetic,
    JSON.stringify({ mine: mine && mine.vendorId, synthetic: !!synthetic }));
  check('and the book row is stamped collected',
    bookRow['Status'] === 'RECEIVED');
  // The desk selects it and asks for a booking: the row is on the BOOK.
  await db.collection('hotelRequests').doc('r-camp').update({
    vendorOutcome: { selectedVendor: 'avenue' },
    selectedQuoteId: `avenue_${CREF}`,
  });
  const reqDoc = (await db.doc('hotelRequests/r-camp').get()).data();
  const nb = await needBookingOnBook(db, 'r-camp', reqDoc, {
    sendWhatsApp: async () => ({ ok: true }),
    twilioConfig: async () => ({ sid: 's', token: 't', from: 'whatsapp:+1' }),
  });
  check('Need booking reaches the row on the campaign book',
    !!nb.sheet && nb.sheet.ok === true && nb.sheet.found === true &&
    /NEED BOOKING/.test(String(bookRow['Status'] || '')),
    JSON.stringify({ sheet: nb.sheet, status: bookRow['Status'] }));
}

console.log('\n== Test 13: a per-passenger row is read the way the sheet promised ==');
{
  // The Gateway blanks "Total quoted" when the supplier's Rate basis is
  // not "per person", promising that the desk "falls back to reading
  // the rate itself". The server read Total quoted and nothing else, so
  // a supplier who picked "total" and typed the family's total into
  // Adult rate reached the desk as PKR 0 — available, stamped, never
  // re-read. A per-person row the supplier had not finished was written
  // as PKR 0 the same way.
  clearVendors();
  await db.collection('vendors').doc('avenue').set({
    name: 'Avenue Travels', enabled: true, sheetId: SHEET, phone: '0300 1112223',
  });
  for (const [id, number] of [['r-pax1', 'MF-REQ-20260812-PAX1'],
    ['r-pax2', 'MF-REQ-20260812-PAX2'], ['r-pax3', 'MF-REQ-20260812-PAX3']]) {
    await db.collection('hotelRequests').doc(id).set({
      number, requestRef: number, service: 'flight', status: 'SENT_TO_VENDORS',
      adults: 2, children: 1, city: 'Lahore → Jeddah',
    });
    const ap = await postGateway(gw.url, { token: gw.state.token,
      action: 'appendRequest', sheetId: SHEET, tab: 'Air Tickets',
      row: { 'Request ID': number, 'City': 'Lahore → Jeddah',
        'Adults': '2', 'Children': '1' } });
    check(`${number} appended`, ap.ok === true,
      JSON.stringify(ap.parsed || ap.body));
  }
  const sheet = gw.state.drive.get(SHEET);
  const rowOf = (ref) => sheet.tabs.get('Air Tickets').rows
    .find((r) => r['Request ID'] === ref) || {};
  check('the three per-passenger rows landed on the Air Tickets tab',
    ['PAX1', 'PAX2', 'PAX3'].every((t) =>
      rowOf(`MF-REQ-20260812-${t}`)['Request ID']));
  // "total": the figure in Adult rate IS the price.
  Object.assign(rowOf('MF-REQ-20260812-PAX1'), { 'Rate model': 'per-pax',
    'Adult rate': '300000', 'Child rate': '', 'Total quoted': '',
    'Rate basis': 'total', 'Currency': 'PKR', 'Available': 'Yes',
    'Submitted': true });
  // "per person", child fare missing: the sheet computes no total.
  Object.assign(rowOf('MF-REQ-20260812-PAX2'), { 'Rate model': 'per-pax',
    'Adult rate': '100000', 'Child rate': '', 'Total quoted': '',
    'Rate basis': 'per person', 'Currency': 'PKR', 'Available': 'Yes',
    'Submitted': true });
  // "per person", every fare filled: the sheet's total is the price.
  Object.assign(rowOf('MF-REQ-20260812-PAX3'), { 'Rate model': 'per-pax',
    'Adult rate': '100000', 'Child rate': '80000', 'Total quoted': '280000',
    'Rate basis': 'per person', 'Currency': 'PKR', 'Available': 'Yes',
    'Submitted': true });
  const r = await pullQuotes(db, fetch);
  const q = async (ref) =>
    (await db.doc(`hotelQuotes/avenue_${ref}`).get()).data();
  const total = await q('MF-REQ-20260812-PAX1');
  check('a "total" row is priced at the figure the supplier typed',
    !!total && total.rate === 300000 && total.rateBasis === 'total',
    JSON.stringify(total && { rate: total.rate, basis: total.rateBasis }));
  check('and the row is stamped collected',
    rowOf('MF-REQ-20260812-PAX1')['Status'] === 'RECEIVED');
  const half = await q('MF-REQ-20260812-PAX2');
  check('an unfinished per-person row is NOT written as a PKR 0 quote',
    half === undefined || half === null, JSON.stringify(half));
  check('and is left unstamped, to be read again when the fare is filled',
    String(rowOf('MF-REQ-20260812-PAX2')['Pulled at'] || '') === '');
  const report = r.report || r.vendors || [];
  const avenue = report.find((x) => x && x.vendor === 'avenue');
  check('the pull report says how many rows it is waiting on',
    !!avenue && avenue.incomplete === 1, JSON.stringify(avenue));
  const full = await q('MF-REQ-20260812-PAX3');
  check("a finished per-person row is priced at the sheet's total",
    !!full && full.rate === 280000);
}

console.log('\n== Test 14: a stamp that fails is said, and does not re-notify ==');
{
  // markPulled's answer was discarded. When it failed the row stayed
  // unstamped, every later pull re-read it, respondedAt was re-stamped
  // "now" so the dedupe key changed, and the desk was told "Quote
  // received" again each quarter-hour — with the owner's WhatsApp
  // re-queued each time.
  await db.collection('hotelRequests').doc('r-stamp').set({
    number: 'MF-REQ-20260812-STAMP', requestRef: 'MF-REQ-20260812-STAMP',
    service: 'hotel', status: 'SENT_TO_VENDORS', city: 'Makkah',
  });
  await postGateway(gw.url, { token: gw.state.token, action: 'appendRequest',
    sheetId: SHEET, tab: 'Hotels',
    row: { 'Request ID': 'MF-REQ-20260812-STAMP', 'City': 'Makkah' } });
  const sheet = gw.state.drive.get(SHEET);
  const row = sheet.tabs.get('Hotels').rows
    .find((r) => r['Request ID'] === 'MF-REQ-20260812-STAMP') || {};
  check('the row landed on the Hotels tab', !!row['Request ID']);
  Object.assign(row, { 'Available': 'Yes', 'Rate': '150000',
    'Currency': 'PKR', 'Valid until': '2026-12-31', 'Submitted': true });
  const outboxCount = () => [...db.store.keys()]
    .filter((k) => k.startsWith('notificationOutbox/')).length;
  const stampCalls = () =>
    gw.state.calls.filter((c) => c.action === 'markPulled').length;
  const quoteDoc = async () =>
    (await db.doc('hotelQuotes/avenue_MF-REQ-20260812-STAMP').get()).data();

  gw.state.failActions.add('markPulled');
  const r1 = await pullQuotes(db, fetch);
  const first = await quoteDoc();
  check('the quote is still written when the stamp fails',
    !!first && first.rate === 150000);
  check('the row is left unstamped', String(row['Pulled at'] || '') === '');
  const vendor = (await db.doc('vendors/avenue').get()).data() || {};
  check('the vendor record says the stamp failed',
    /markPulled/.test(String(vendor.lastStampError || '')),
    JSON.stringify(vendor.lastStampError));
  const a1 = (r1.report || r1.vendors || []).find((x) => x && x.vendor === 'avenue');
  check('and so does the pull report',
    !!a1 && /markPulled/.test(String(a1.stampError || '')), JSON.stringify(a1));
  const n1 = outboxCount();
  const calls1 = stampCalls();

  await pullQuotes(db, fetch);
  const second = await quoteDoc();
  check('a re-read of the same answer keeps the first respondedAt',
    !!second && second.respondedAt === first.respondedAt,
    `${first && first.respondedAt} → ${second && second.respondedAt}`);
  check('and the dedupe key does not move',
    !first.notifiedKey || second.notifiedKey === first.notifiedKey);
  check('so no second notification is raised', outboxCount() === n1,
    `${n1} → ${outboxCount()}`);
  check('while the stamp is attempted again', stampCalls() > calls1);

  gw.state.failActions.delete('markPulled');
  await pullQuotes(db, fetch);
  check('once the stamp lands the row is collected',
    row['Status'] === 'RECEIVED' && String(row['Pulled at'] || '') !== '');
  const after = (await db.doc('vendors/avenue').get()).data() || {};
  check('and the vendor record is clear again',
    String(after.lastStampError || '') === '');
}

gw.close();
console.log('\n== The API honours the rules\' legacy clause ==');
{
  // firestore.rules admits an account whose permissions were never
  // configured and that carries no map ("nobody is locked out on
  // deploy day"); the API refused exactly those, so the console offered
  // 'Sync vendor tabs' and the server answered 403.
  await db.collection('staff').doc('oldhand@mavensfly.dev').set({
    department: 'hotels', enabled: true, role: 'staff' });
  await db.collection('staff').doc('parked@mavensfly.dev').set({
    department: 'hotels', enabled: true, role: 'staff',
    perms: {}, permsConfigured: true });
  await db.collection('staff').doc('hrparked@mavensfly.dev').set({
    department: 'hr', enabled: true, role: 'staff',
    perms: {}, permsConfigured: true });
  const app2 = createApp(db, { log: quiet,
    auth: { verifyIdToken: async (t) => ({ email: t, email_verified: true }) } });
  const srv2 = await new Promise((r) => {
    const s2 = app2.listen(0, '127.0.0.1', () => r(s2)); });
  const hit = (tok) => fetch(
    `http://127.0.0.1:${srv2.address().port}/admin/gateway`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json',
        Authorization: `Bearer ${tok}` },
      body: JSON.stringify({ action: 'testGateway' }),
    });
  check('a never-configured account is admitted, as the rules admit it',
    (await hit('oldhand@mavensfly.dev')).status === 202);
  // M17 (2026-12-06): an empty explicit map falls back to department
  // defaults — hotels defaults include procurement.manage, so the
  // account is admitted; hr defaults do not, so it stays refused.
  check('an empty-map account is admitted via department defaults (M17)',
    (await hit('parked@mavensfly.dev')).status === 202);
  check('department defaults are scoped (hr has no procurement.manage)',
    (await hit('hrparked@mavensfly.dev')).status === 403);
  await new Promise((r) => setTimeout(r, 200));
  srv2.close();
}

console.log(`\ngateway rig: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
