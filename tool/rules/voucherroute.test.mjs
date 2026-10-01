/**
 * §14 — the voucher's two HTTP routes, against a real Firestore.
 *
 * The model rig (voucher.test.mjs) proves what a voucher may contain.
 * This one proves the things only a database can show:
 *
 *   - the number is allocated ONCE. A voucher whose reference changes
 *     between the email and the hotel desk is worse than no voucher, and
 *     "idempotent" is a claim about a counter under concurrency, not
 *     about a function.
 *   - the delivery key is the voucher's OWN, not the quotation's, so a
 *     leaked quotation link does not also hand over the traveller's
 *     booking references.
 *   - a staff route is a staff route: no token, a stranger's token, and
 *     a staff member without the permission are all refused.
 *
 *   npx firebase-tools emulators:exec --only firestore \
 *     --project mavensfly-rig "node tool/rules/voucherroute.test.mjs"
 */
import { createRequire } from 'node:module';
import { clearEmulator, projectFor } from './fresh.mjs';

const require = createRequire(new URL('../../server/index.js', import.meta.url));
const admin = require('firebase-admin');
const { createApp } = require('./app');
import { pdfTextSquashed } from './pdf-text.mjs';

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  console.error('run under: npx firebase-tools emulators:exec --only firestore');
  process.exit(1);
}
if (!admin.apps.length) {
  // Its OWN project, cleared before a single assertion runs — so this
// rig is as isolated inside a batch as it is when run alone. See
// fresh.mjs.
const PROJECT = projectFor(import.meta.url);
await clearEmulator(PROJECT);
admin.initializeApp({ projectId: PROJECT });
}
const db = admin.firestore();

const logLines = [];
const log = {
  info: (m, f) => logLines.push({ level: 'info', m, ...f }),
  warn: (m, f) => logLines.push({ level: 'warn', m, ...f }),
  error: (m, f) => logLines.push({ level: 'error', m, ...f }),
};

let pass = 0, fail = 0;
const ok = (cond, name) => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}`); }
};

/** An app whose auth resolves every token to one email. */
function appAs(email) {
  return createApp(db, { log, auth: {
    verifyIdToken: async () => (email
      ? { email, email_verified: true }
      : Promise.reject(new Error('bad token'))),
  } });
}
async function serve(app) {
  const s = await new Promise((r) => {
    const srv = app.listen(0, '127.0.0.1', () => r(srv));
  });
  return { base: `http://127.0.0.1:${s.address().port}`, close: () => s.close() };
}
const post = (base, path, token) => fetch(`${base}${path}`, {
  method: 'POST',
  headers: token ? { Authorization: `Bearer ${token}` } : {},
});

const READY = {
  number: 'MF-REQ-20260821-0101', serviceKey: 'hotel',
  name: 'Muhammad Mukhtar Ali', phone: '+92 325 7359610',
  email: 'guest@example.com',
  costPkr: 180000, sellingPkr: 240000,
  pdfKey: 'quotationkeydonotreuse00000000ab',
  issuedDocument: { reference: 'HTL-99213', extracted: {
    confirmationNumber: '8271046395', hotelName: 'Swissotel Al Maqam',
    checkIn: '2026-03-01', checkOut: '2026-03-05', nights: 4,
    passengerNames: 'Muhammad Mukhtar Ali; Ayesha Ali',
  } },
};
const NOT_READY = {
  number: 'MF-REQ-20260821-0102', serviceKey: 'hotel', name: 'Ayesha Ali',
  vendorBooking: { reference: 'HELD-1',
    extracted: { hotelName: 'Hilton', checkIn: '2026-03-01' } },
};

const readyId = `vch-ready-${Date.now()}`;
const notReadyId = `vch-notready-${Date.now()}`;
await db.doc(`hotelRequests/${readyId}`).set(READY);
await db.doc(`hotelRequests/${notReadyId}`).set(NOT_READY);

console.log('\n── 1. A staff route is a staff route ──');
{
  const superAdmin = await serve(appAs('m.mukhtar.ali445@gmail.com'));
  const noToken = await post(superAdmin.base, `/admin/voucher/${readyId}`);
  ok(noToken.status === 401, 'no Authorization header is 401');
  superAdmin.close();

  const bad = await serve(appAs(''));  // verifyIdToken rejects
  const r = await post(bad.base, `/admin/voucher/${readyId}`, 'x');
  ok(r.status === 401, 'a token that does not verify is 401');
  bad.close();

  // A real, enabled staff member — with the WRONG permission.
  await db.doc('staff/desk@mavensflytravel.com').set({
    enabled: true, role: 'staff', perms: { 'procurement.view': true },
  });
  const viewer = await serve(appAs('desk@mavensflytravel.com'));
  const denied = await post(viewer.base, `/admin/voucher/${readyId}`, 'x');
  ok(denied.status === 403,
    'procurement.view alone cannot issue — viewing is not issuing');
  viewer.close();

  await db.doc('staff/desk@mavensflytravel.com').set({
    enabled: true, role: 'staff', perms: { 'procurement.manage': true },
  });
  const manager = await serve(appAs('desk@mavensflytravel.com'));
  const allowed = await post(manager.base, `/admin/voucher/${readyId}`, 'x');
  ok(allowed.status === 200, 'procurement.manage can issue');
  manager.close();

  // A disabled account keeps its permissions map. It must not keep its
  // access — that is the whole point of disabling it.
  await db.doc('staff/gone@mavensflytravel.com').set({
    enabled: false, role: 'systemAdmin', perms: { 'procurement.manage': true },
  });
  const gone = await serve(appAs('gone@mavensflytravel.com'));
  const goneRes = await post(gone.base, `/admin/voucher/${readyId}`, 'x');
  ok(goneRes.status === 403, 'a disabled staff account is refused');
  gone.close();
}

console.log('\n── 2. The number is allocated exactly once ──');
{
  const app = await serve(appAs('m.mukhtar.ali445@gmail.com'));
  const first = await (await post(app.base,
    `/admin/voucher/${readyId}`, 'x')).json();
  ok(/^MF-VOU-\d{8}-\d{4,}$/.test(first.number),
    `the first issue mints ${first.number}`);

  // Ten simultaneous presses — the desk double-clicks, and two staff
  // open the same request. Every one of them must get the SAME number.
  const many = await Promise.all(Array.from({ length: 10 }, () =>
    post(app.base, `/admin/voucher/${readyId}`, 'x').then((r) => r.json())));
  const distinct = new Set(many.map((m) => m.number));
  ok(distinct.size === 1 && distinct.has(first.number),
    `ten concurrent presses return one number (${[...distinct].join(', ')})`);
  const urls = new Set(many.map((m) => m.url));
  ok(urls.size === 1, 'and one link');

  const stored = (await db.doc(`hotelRequests/${readyId}`).get()).data();
  ok(stored.voucherNumber === first.number,
    'the number is stored on the request, not regenerated per print');
  // The desk member issued it back in section 1. A later press by a
  // super admin returns the same number and does NOT rewrite who issued
  // it — which is the whole point of allocating once.
  ok(stored.voucherIssuedBy === 'desk@mavensflytravel.com',
    'and the ORIGINAL issuer is recorded, not whoever pressed last');
  app.close();
}

console.log('\n── 3. The voucher has its OWN key ──');
{
  const stored = (await db.doc(`hotelRequests/${readyId}`).get()).data();
  ok(typeof stored.voucherKey === 'string' && stored.voucherKey.length === 32,
    'the key is 128 bits of hex');
  // A quotation link that leaks must not also hand over the traveller's
  // booking references.
  ok(stored.voucherKey !== stored.pdfKey,
    'and it is NOT the quotation\'s pdfKey');

  const app = await serve(appAs('m.mukhtar.ali445@gmail.com'));
  const wrong = await fetch(
    `${app.base}/voucher-pdf/${readyId}?k=${stored.pdfKey}`);
  ok(wrong.status === 404, 'the quotation key does not open the voucher');
  const none = await fetch(`${app.base}/voucher-pdf/${readyId}`);
  ok(none.status === 404, 'no key at all is 404');
  const other = await fetch(`${app.base}/voucher-pdf/nope?k=${stored.voucherKey}`);
  ok(other.status === 404,
    'a real key against another request is the same 404 — no oracle');

  const good = await fetch(
    `${app.base}/voucher-pdf/${readyId}?k=${stored.voucherKey}`);
  ok(good.status === 200 &&
     good.headers.get('content-type') === 'application/pdf',
    'the right key serves a PDF');
  ok(String(good.headers.get('cache-control') || '').includes('private'),
    'cached privately — Twilio, the customer and the forward are three '
      + 'fetches of one document');
  ok(String(good.headers.get('content-disposition') || '')
      .includes(stored.voucherNumber),
    'and it downloads under its own voucher number');
  const bytes = Buffer.from(await good.arrayBuffer());
  ok(bytes.length > 5000 && bytes.subarray(0, 4).toString() === '%PDF',
    'which really is a PDF');
  // The PRINTED page, not the buffer: pdfkit compresses its content
  // streams, so a raw-byte check would pass on a page full of prices.
  const page = pdfTextSquashed(bytes);
  ok(page.includes('SwissotelAlMaqam'),
    'naming the hotel, which a quotation deliberately would not');
  ok(!page.includes('240000') && !page.includes('180000'),
    'and carrying neither our selling price nor our cost');
  app.close();
}

console.log('\n── 4. A booking that is not ready issues nothing ──');
{
  const app = await serve(appAs('m.mukhtar.ali445@gmail.com'));
  const res = await post(app.base, `/admin/voucher/${notReadyId}`, 'x');
  const body = await res.json();
  ok(res.status === 409,
    '409, not 400 — the request is fine, the booking is not ready');
  ok(Array.isArray(body.blockers) && body.blockers.length > 0,
    'and the desk is told what to fix, not "bad request"');
  ok(body.blockers.some((b) => b.includes('held reservation')),
    'naming the actual reason');

  const after = (await db.doc(`hotelRequests/${notReadyId}`).get()).data();
  ok(!after.voucherNumber && !after.voucherKey,
    'and nothing was written — a refused issue burns no number');

  const missing = await post(app.base, '/admin/voucher/does-not-exist', 'x');
  ok(missing.status === 404, 'an unknown request is 404');
  app.close();
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
