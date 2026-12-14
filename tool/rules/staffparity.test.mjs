/**
 * Wave E staff-parity endpoints — POST /admin/quotation-pdf/:id
 * (E.3, owner decision 4) and POST /admin/next-invoice-number
 * (E.6, sequential invoice allocator).
 *
 * What only the HTTP layer can prove:
 *   - the decision-4 grant is checked SERVER-side: procurement.view
 *     OR department sales/umrah/visas/accounts opens the door; a
 *     configured staffer from any other department (hr here) gets
 *     403 and never learns whether the request exists;
 *   - the pdfKey is minted ONCE (ensurePdfKey) — two calls return
 *     the same key-gated URL, and the stored key is that key;
 *   - invoice numbers are sequential within the day (0001, 0002),
 *     match the app client's validator (^MF-INV-\d{8}-\d{4,}$),
 *     b2b draws its own counter, and an unauthenticated call is
 *     refused before any number is burned.
 *
 * Runs against mem-db (no emulator, no firebase-admin): createApp
 * takes db + auth as arguments, so the fake auth resolves the
 * bearer token to an email, exactly like voucherroute.test.mjs.
 * Needs `express` resolvable from server/ (npm install there, or
 * NODE_PATH).
 *
 *   node tool/rules/staffparity.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(new URL('../../server/index.js', import.meta.url));
const { createApp } = require('./app');

const db = memDb();

const log = { info: () => {}, warn: () => {}, error: () => {} };

let pass = 0, fail = 0;
const ok = (cond, name) => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}`); }
};

// The bearer token IS the email in this rig; "bad" never verifies.
const app = createApp(db, { log, auth: {
  verifyIdToken: async (token) => {
    if (!token || token === 'bad' || !token.includes('@')) {
      throw new Error('bad token');
    }
    return { email: token, email_verified: true };
  },
} });
const srv = await new Promise((r) => {
  const s = app.listen(0, '127.0.0.1', () => r(s));
});
const base = `http://127.0.0.1:${srv.address().port}`;
const post = (path, token, body) => fetch(`${base}${path}`, {
  method: 'POST',
  headers: {
    ...(token ? { Authorization: `Bearer ${token}` } : {}),
    ...(body ? { 'Content-Type': 'application/json' } : {}),
  },
  ...(body ? { body: JSON.stringify(body) } : {}),
});

// ── Staff fixtures ──────────────────────────────────────────────────
// permsConfigured: true on every fixture: an UNCONFIGURED account
// passes every staff gate by design (the legacy clause), which is
// requireStaff's rule, not this endpoint's — the denial case below
// must be a staffer whose permissions a human actually saved.
await db.doc('staff/viewer@mavensflytravel.com').set({
  enabled: true, role: 'staff', department: 'procurement',
  permsConfigured: true, perms: { 'procurement.view': true },
});
await db.doc('staff/sales@mavensflytravel.com').set({
  enabled: true, role: 'staff', department: 'sales',
  permsConfigured: true, perms: {},
});
await db.doc('staff/hr@mavensflytravel.com').set({
  enabled: true, role: 'staff', department: 'hr',
  permsConfigured: true, perms: {},
});
await db.doc('staff/accounts@mavensflytravel.com').set({
  enabled: true, role: 'staff', department: 'accounts',
  permsConfigured: true, perms: { 'invoices.create': true },
});

// A request with NO pdfKey yet — the first authorised call must mint.
await db.doc('hotelRequests/req-1').set({
  number: 'MF-REQ-20261128-0001', serviceKey: 'hotel',
  name: 'Test Guest', sellingPkr: 240000,
});

console.log('\n── 1. Quotation PDF: who may ask ──');
{
  const noToken = await post('/admin/quotation-pdf/req-1');
  ok(noToken.status === 401, 'no Authorization header is 401');

  const bad = await post('/admin/quotation-pdf/req-1', 'bad');
  ok(bad.status === 401, 'a token that does not verify is 401');

  const hr = await post('/admin/quotation-pdf/req-1',
    'hr@mavensflytravel.com');
  ok(hr.status === 403,
    'a configured hr staffer (no procurement.view) is denied');

  const hrUnknown = await post('/admin/quotation-pdf/nope',
    'hr@mavensflytravel.com');
  ok(hrUnknown.status === 403,
    'and gets the same 403 for a missing id — no existence oracle');
}

console.log('\n── 2. Quotation PDF: the grant, and mint-once ──');
{
  const viewer = await post('/admin/quotation-pdf/req-1',
    'viewer@mavensflytravel.com');
  const viewerBody = await viewer.json();
  ok(viewer.status === 200, 'procurement.view gets the URL');
  ok(/^\/quote-pdf\/req-1\?k=[0-9a-f]{32}$/.test(viewerBody.url || ''),
    `the URL is the key-gated route (${viewerBody.url})`);

  const sales = await post('/admin/quotation-pdf/req-1',
    'sales@mavensflytravel.com');
  const salesBody = await sales.json();
  ok(sales.status === 200,
    'sales department (no procurement.view) gets the URL — decision 4');
  ok(salesBody.url === viewerBody.url,
    'and it is the SAME url — the key was minted once, not per call');

  const stored = (await db.doc('hotelRequests/req-1').get()).data();
  ok(stored.pdfKey && viewerBody.url.endsWith(`k=${stored.pdfKey}`),
    'the returned key is the one stored on the request');

  const again = await post('/admin/quotation-pdf/req-1',
    'sales@mavensflytravel.com');
  const againBody = await again.json();
  ok(againBody.url === viewerBody.url,
    'a third call still returns the same key');
}

console.log('\n── 3. Quotation PDF: unknown id is a clean error ──');
{
  const missing = await post('/admin/quotation-pdf/does-not-exist',
    'sales@mavensflytravel.com');
  const body = await missing.json();
  ok(missing.status === 404 && body.error === 'request not found',
    'an authorised caller asking for a missing request gets 404');
}

console.log('\n── 4. Invoice numbers: sequential, client-valid ──');
{
  const CLIENT_RE = /^MF-INV-\d{8}-\d{4,}$/;

  const first = await post('/admin/next-invoice-number',
    'accounts@mavensflytravel.com', {});
  const firstBody = await first.json();
  ok(first.status === 200, 'invoices.create gets a number');
  ok(CLIENT_RE.test(firstBody.number || ''),
    `format matches the app client's validator (${firstBody.number})`);
  ok((firstBody.number || '').endsWith('-0001'),
    'the first of the day is 0001');

  const second = await post('/admin/next-invoice-number',
    'accounts@mavensflytravel.com', {});
  const secondBody = await second.json();
  ok((secondBody.number || '').endsWith('-0002'),
    `the next is sequential (${secondBody.number})`);

  // Ten at once — two desks, one second. No two may share a number.
  const many = await Promise.all(Array.from({ length: 10 }, () =>
    post('/admin/next-invoice-number',
      'accounts@mavensflytravel.com', {}).then((r) => r.json())));
  const distinct = new Set(many.map((m) => m.number));
  ok(distinct.size === 10 && [...distinct].every((n) => CLIENT_RE.test(n)),
    'ten concurrent calls mint ten distinct client-valid numbers');
}

console.log('\n── 5. Invoice numbers: b2b has its own counter ──');
{
  const CLIENT_RE = /^MF-INV-\d{8}-\d{4,}$/;
  const b2b = await post('/admin/next-invoice-number',
    'accounts@mavensflytravel.com', { b2b: true });
  const b2bBody = await b2b.json();
  ok(b2b.status === 200, 'b2b: true is accepted');
  ok(CLIENT_RE.test(b2bBody.number || ''),
    `and still matches the client validator (${b2bBody.number})`);
  // One series: an agent invoice takes the next number after the
  // retail ones. Two counters behind one format gave two invoices of
  // a day the same number, and one sale entry replaced the other.
  ok((b2bBody.number || '').endsWith('-0013'),
    'b2b draws from the same daily series (0013), never its own 0001');

  const after = await post('/admin/next-invoice-number',
    'accounts@mavensflytravel.com', {});
  const afterBody = await after.json();
  ok((afterBody.number || '').endsWith('-0014'),
    'and the next retail invoice follows it (0014)');
}

console.log('\n── 6. Invoice numbers: the gate ──');
{
  const noToken = await post('/admin/next-invoice-number', null, {});
  ok(noToken.status === 401, 'unauthenticated is 401');

  // M17 (2026-12-06): an empty explicit map falls back to department
  // defaults, and sales defaults include invoices.create — so the
  // denial case is now hr (defaults: users.* + notifications only).
  const wrongPerm = await post('/admin/next-invoice-number',
    'hr@mavensflytravel.com', {});
  ok(wrongPerm.status === 403,
    'a staffer without invoices.create is 403');

  // A refused call must not burn a number: the sequence continues
  // exactly where the last authorised call left it.
  const next = await post('/admin/next-invoice-number',
    'accounts@mavensflytravel.com', {});
  const nextBody = await next.json();
  ok((nextBody.number || '').endsWith('-0015'),
    'refused calls burned no number (next is 0015)');
}

srv.close();
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
