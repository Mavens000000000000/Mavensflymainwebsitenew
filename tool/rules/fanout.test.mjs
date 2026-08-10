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
import { fanOut, serviceKey, normalise, sheetRow } from '../../functions/request-fanout.js';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

// ── A local stand-in for the Apps Script Web App ────────────────────────
const received = [];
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
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, row: received.length + 1 }));
  });
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;

// ── A fake Firestore, only the surface fanOut touches ───────────────────
const written = { notificationOutbox: [], requestFanout: [], updates: [] };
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

const db = {
  doc: (path) => ({
    get: async () => ({
      data: () => (path === 'settings/integrations' ? settings : {}),
    }),
  }),
  collection: (name) => ({
    where: () => ({
      get: async () => ({
        // fanOut filters enabled==true in the query; the fake honours it.
        docs: vendors.filter((v) => v.enabled)
          .map((v) => ({ id: v.id, data: () => v })),
      }),
    }),
    doc: (id) => ({
      update: async (d) => { written.updates.push({ name, id, d }); },
      set: async (d) => { (written[name] ||= []).push({ id, ...d }); },
    }),
    add: async (d) => { (written[name] ||= []).push(d); },
  }),
};

const sentWhatsApp = [];
const sendWhatsApp = async (sid, tok, from, to, body) => {
  sentWhatsApp.push({ to, body });
  return { to, ok: true };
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
check('reference is the human request number',
  row?.row?.reference === 'HR-240810-1234');
check('customer name reaches the vendor', row?.row?.customerName === 'Bilal Ahmed');
check('customer phone reaches the vendor', row?.row?.customerPhone === '03211234567');
check('service key is resolved for them', row?.row?.serviceKey === 'hotel');
check('the form fields survive in details',
  (row?.row?.details || '').includes('rooms: 2'),
  `got: ${row?.row?.details}`);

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
check('a booking keeps its title', sheetRow(b).title === '14-night Umrah');

server.close();
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
