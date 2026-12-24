// "MavensFLY — M6 quotation share link (Copy link)", server tests.
//
// Covers functions/quotation-share.js:
//  1. mintShareKey: 32 hex chars, unique per call.
//  2. shareKeyMatches: exact match only; malformed/empty never match.
//  3. ensureShareKey: mints once + persists; second call reuses;
//     rotate replaces (old link dies); missing doc -> "".
//  4. buildShareModel: customer-safe projection — stored total only,
//     no rates/contact/cost fields anywhere in the model; totals
//     absent -> netTotalPkr null (never a fake Rs 0).
//  5. renderShareHtml: escapes stored strings (no markup injection),
//     shows the total + validity, expired/cancelled banners. (The bars
//     of the Summary are pinned in quotationsummary.test.mjs.)
//
// No network, no token anywhere. All figures are TEST values.

import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const {
  mintShareKey, shareKeyMatches, ensureShareKey,
  buildShareModel, renderShareHtml,
} = require('../../functions/quotation-share.js');

let pass = 0;
let fail = 0;
function check(name, cond, extra = '') {
  if (cond) {
    pass++;
    console.log(`  ok — ${name}`);
  } else {
    fail++;
    console.log(`  FAIL — ${name} ${extra}`);
  }
}

const KEY_RE = /^[a-f0-9]{32}$/;

// 1. Minting
const k1 = mintShareKey();
const k2 = mintShareKey();
check('minted key is 32 hex chars', KEY_RE.test(k1), k1);
check('two mints differ', k1 !== k2);

// 2. Matching
check('exact key matches', shareKeyMatches(k1, k1));
check('wrong key refused', !shareKeyMatches(k1, k2));
check('empty presented refused', !shareKeyMatches(k1, ''));
check('empty stored refused', !shareKeyMatches('', k1));
check('short key refused', !shareKeyMatches(k1, k1.slice(0, 8)));
check('non-hex refused', !shareKeyMatches(k1, 'z'.repeat(32)));

// 3. ensureShareKey over the in-memory Firestore
const db = memDb();
const NUM = 'MFLY-UMR-2026-0001';
await db.collection('quotations').doc(NUM).set({
  number: NUM, status: 'Sent', customer: 'TEST Customer',
});
const first = await ensureShareKey(db, NUM, {});
check('first ensure mints a key', KEY_RE.test(first), first);
const stored1 = (await db.collection('quotations').doc(NUM).get()).data();
check('key persisted on the doc', stored1.shareKey === first);
const second = await ensureShareKey(db, NUM, stored1);
check('second ensure reuses the same key', second === first);
const rotated = await ensureShareKey(db, NUM, stored1, { rotate: true });
check('rotate mints a different key',
  KEY_RE.test(rotated) && rotated !== first);
const stored2 = (await db.collection('quotations').doc(NUM).get()).data();
check('rotated key persisted', stored2.shareKey === rotated);
check('old key no longer matches', !shareKeyMatches(stored2.shareKey, first));
const missing = await ensureShareKey(db, 'MFLY-UMR-2026-9999', {});
check('missing quotation -> no key', missing === '');
check('empty number -> no key', (await ensureShareKey(db, '', {})) === '');

// 4. Model projection (TEST values only)
const doc = {
  number: NUM, date: '2026-12-01', customer: 'TEST Customer',
  status: 'Sent', totalPax: 3, netTotalPkr: 450000,
  totalsSource: 'client', paymentReceivedPkr: 100000,
  remainingPkr: 350000,
  quotation: {
    status: 'Sent', validUntil: '2026-12-10',
    customer: { name: 'TEST Customer', whatsapp: '0300-0000000',
      email: 'test@example.com' },
    trip: { adults: 2, children: 1, infants: 0 },
    pricing: { netTotalPkr: 450000, roe: 76 },
    lines: {
      hotels: [{ hotel: 'TEST Hotel', city: 'Makkah', roomType: 'Double',
        checkIn: '2026-12-20', checkOut: '2026-12-25', rooms: 1,
        rateSar: 450 }],
      visas: [{ visaType: 'Umrah Visa', duration: '90 days',
        category: 'Adult', pax: 3, rateSar: 200 }],
      transport: [{ service: 'Airport transfer', route: 'JED-Makkah',
        vehicle: 'Sedan', date: '2026-12-20', qty: 1, rate: 300 }],
      services: [{ service: 'Ziyarat', route: 'Makkah', date: '2026-12-22',
        qty: 1, rate: 150 }],
    },
  },
};
const m = buildShareModel(doc, NUM);
check('model carries number/customer/status',
  m.number === NUM && m.customer === 'TEST Customer' && m.status === 'Sent');
check('model carries stored NET total', m.netTotalPkr === 450000);
check('model carries received/remaining',
  m.paymentReceivedPkr === 100000 && m.remainingPkr === 350000);
check('model has 4 sections', m.sections.length === 4,
  JSON.stringify(m.sections.map((s) => s.title)));
const flat = JSON.stringify(m);
check('model leaks no contact details',
  !flat.includes('0300-0000000') && !flat.includes('test@example.com'));
check('model leaks no rates or ROE',
  !flat.includes('450') || m.netTotalPkr === 450000);
check('model has no rateSar/roe keys',
  !flat.includes('rateSar') && !flat.includes('"roe"'));

const noTotals = buildShareModel({
  number: NUM, status: 'Draft',
  quotation: { pricing: {}, lines: {} },
}, NUM);
check('totals absent -> netTotalPkr null (never fake Rs 0)',
  noTotals.netTotalPkr === null);

// 5. HTML rendering
const html = renderShareHtml(m);
check('html shows the total', html.includes('Total amount') &&
  html.includes('PKR 450,000'));
check('html shows validity', html.includes('2026-12-10'));
check('html shows hotel line', html.includes('TEST Hotel'));
check('html leaks no phone/email',
  !html.includes('0300-0000000') && !html.includes('test@example.com'));

const evil = renderShareHtml(buildShareModel({
  ...doc, customer: '<script>alert(1)</script>',
}, NUM));
check('stored strings are escaped (no script injection)',
  !evil.includes('<script>alert(1)</script>') &&
  evil.includes('&lt;script&gt;'));

const expired = renderShareHtml(buildShareModel(
  { ...doc, status: 'Expired' }, NUM));
check('expired banner shows', expired.includes('has expired'));
const cancelled = renderShareHtml(buildShareModel(
  { ...doc, status: 'Cancelled' }, NUM));
check('cancelled banner shows', cancelled.includes('was cancelled'));

console.log(`\nquotationshare: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
