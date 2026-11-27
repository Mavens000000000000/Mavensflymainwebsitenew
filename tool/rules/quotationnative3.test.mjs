// "MavensFLY — quotation NATIVE engine, Batch 3", server-side tests.
//
// Batch 3 (web-native programme): the Dart client now SENDS the four
// computed totals (grossTotalSar / grossTotalPkr / netTotalSar /
// netTotalPkr) as additive pricing keys — computed with the same
// grammar the stored PDF prints. The server stores them verbatim
// (totalsSource: "client") and never recomputes money (V-19: the
// sheet's rounding/allocation rules are UNVERIFIED, never guessed).
//
// Covers:
//  1. native save WITH client totals -> all four stored, totalsSource
//     "client", remainingPkr = net - received.
//  2. native save WITHOUT totals keys -> totalsSource "absent",
//     netTotalPkr 0, lifted keys null, remainingPkr null (never
//     invented) — old/raw payloads still save.
//  3. re-save consistency: totals-ful save -> totals-less re-save
//     clears the lifted keys (no stale totals beside "absent").
//  4. sheet-mode mirror carries the client netTotalPkr (the Phase 1
//     mirror read was designed for this key) and 0 without it —
//     sheet path otherwise untouched.
//  5. native masters: transport + ziyarat kinds both readable in
//     stored order (the Dart picker merge depends on both answering).
//
// No network, no token anywhere (placeholder only). All money figures
// are TEST values — never real rates.

import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { runNativeQuotationAction } =
  require('../../functions/quotation-native.js');
const { runQuotationAction } =
  require('../../functions/quotation-channel.js');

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

const NOW = new Date('2026-11-26T10:00:00Z'); // 15:00 PKT, 26 Nov 2026

/** A §3-shaped TEST quotation (fixture values only — never real rates). */
function testQuotation(overrides = {}) {
  return {
    typeCode: 'UMR',
    clientType: 'B2C',
    customer: {
      name: 'TEST Customer', contact: '0300-0000000', whatsapp: '',
      email: '', nationality: '', city: 'Lahore',
    },
    trip: {
      adults: 2, children: 1, infants: 0,
      takeOff: '2026-12-01', return: '2026-12-15', preparedBy: 'Tester',
    },
    lines: {
      hotels: [{
        city: 'Makkah', hotel: 'TEST Hotel', stars: '5',
        metersFromHaram: 300, roomType: 'Double', rooms: 1, pax: 3,
        checkIn: '2026-12-01', checkOut: '2026-12-08', rateSar: 100,
        basis: 'Per Room', extraBeds: 0, extraBedRatePerNightSar: 0,
      }],
      visas: [], transport: [], services: [],
    },
    pricing: { roe: 77, discountType: 'None', discountValue: 0 },
    payments: [],
    status: 'Draft',
    ...overrides,
  };
}

/** The Batch 3 Dart-shaped pricing block (TEST figures, ROE 77). */
const CLIENT_TOTALS = {
  roe: 77, discountType: 'Percentage', discountValue: 10,
  grossTotalSar: 1090, grossTotalPkr: 83930,
  netTotalSar: 981, netTotalPkr: 75537,
};

// ── 1. Native save WITH client totals ───────────────────────────────────
console.log('── 1. native save with client totals: stored verbatim ──');
{
  const db = memDb();
  const out = await runNativeQuotationAction({
    db, action: 'quotationSave', by: 'staff@example.com', now: NOW,
    params: {
      quotation: testQuotation({
        pricing: CLIENT_TOTALS,
        payments: [{
          date: '2026-11-26', method: 'Bank', reference: 'TEST-REF',
          amountPkr: 10000, recordedBy: 'Tester',
        }],
      }),
      theme: 'premium',
    },
  });
  check('job done', out.status === 'done', JSON.stringify(out));
  const doc = db.store.get(`quotations/${out.result.quotationNo}`);
  check('netTotalPkr from client', doc.netTotalPkr === 75537);
  check('netTotalSar from client', doc.netTotalSar === 981);
  check('grossTotalPkr from client', doc.grossTotalPkr === 83930);
  check('grossTotalSar from client', doc.grossTotalSar === 1090);
  check('totalsSource client', doc.totalsSource === 'client');
  check('paymentReceivedPkr summed', doc.paymentReceivedPkr === 10000);
  check('remainingPkr = net - received', doc.remainingPkr === 65537);
  check('payload snapshot keeps the totals keys',
    doc.quotation.pricing.netTotalPkr === 75537);
}

// ── 2. Native save WITHOUT totals keys (legacy/raw payload) ────────────
console.log('── 2. native save without totals: absent, never invented ──');
{
  const db = memDb();
  const out = await runNativeQuotationAction({
    db, action: 'quotationSave', by: 'staff@example.com', now: NOW,
    params: { quotation: testQuotation(), theme: 'premium' },
  });
  check('job done (old payload still saves)', out.status === 'done');
  const doc = db.store.get(`quotations/${out.result.quotationNo}`);
  check('netTotalPkr 0', doc.netTotalPkr === 0);
  check('netTotalSar null', doc.netTotalSar === null);
  check('grossTotalPkr null', doc.grossTotalPkr === null);
  check('grossTotalSar null', doc.grossTotalSar === null);
  check('totalsSource absent', doc.totalsSource === 'absent');
  check('remainingPkr null (never invented)', doc.remainingPkr === null);
}

// ── 3. Re-save consistency: no stale totals beside "absent" ────────────
console.log('── 3. re-save: totals-less re-save clears stale totals ──');
{
  const db = memDb();
  const first = await runNativeQuotationAction({
    db, action: 'quotationSave', by: 'staff@example.com', now: NOW,
    params: {
      quotation: testQuotation({ pricing: CLIENT_TOTALS }),
      theme: 'premium',
    },
  });
  const no = first.result.quotationNo;
  const second = await runNativeQuotationAction({
    db, action: 'quotationSave', by: 'staff@example.com', now: NOW,
    params: {
      quotation: testQuotation(), theme: 'premium', quotationNo: no,
    },
  });
  check('re-save done (same number)', second.status === 'done' &&
    second.result.quotationNo === no);
  const doc = db.store.get(`quotations/${no}`);
  check('totalsSource flipped to absent', doc.totalsSource === 'absent');
  check('netTotalPkr back to 0', doc.netTotalPkr === 0);
  check('stale netTotalSar cleared', doc.netTotalSar === null);
  check('stale grossTotalPkr cleared', doc.grossTotalPkr === null);
  check('stale grossTotalSar cleared', doc.grossTotalSar === null);
  check('remainingPkr null again', doc.remainingPkr === null);
}

// ── 4. Sheet-mode mirror carries the client netTotalPkr ─────────────────
console.log('── 4. sheet mirror: client netTotalPkr flows, absent stays 0 ──');
{
  const VAULT = {
    webAppUrl: 'https://script.google.com/test-exec',
    workspaceId: 'ADMIN',
    workspaceToken: 'test-token-placeholder',
  };
  const fakeDb = () => {
    const mirror = new Map();
    return {
      mirror,
      doc: (path) => ({
        get: async () => ({
          data: () => (path === 'secrets/quotation' ? VAULT : null),
        }),
      }),
      collection: (name) => ({
        doc: (id) => ({
          set: async (data) => { mirror.set(`${name}/${id}`, data); },
        }),
      }),
    };
  };
  let counter = 335;
  const postGateway = async (url, payload) => {
    if (payload.action === 'next') {
      counter += 1;
      return {
        ok: true, status: 200, body: '',
        parsed: {
          ok: true,
          quotationNo: `MFLY-UMR-2026-${String(counter).padStart(4, '0')}`,
        },
      };
    }
    if (payload.action === 'upsert') {
      return { ok: true, status: 200, parsed: { ok: true }, body: '' };
    }
    return {
      ok: false, status: 200, body: '',
      parsed: { ok: false, error: `unknown action: ${payload.action}` },
    };
  };
  const runSheet = (db, quotation) => runQuotationAction({
    db, log: null, postGateway, action: 'quotationSave',
    params: { quotation, theme: 'premium' }, by: 'test@example.com',
  });

  const db1 = fakeDb();
  const withTotals = await runSheet(db1,
    testQuotation({ pricing: CLIENT_TOTALS }));
  check('sheet save done (with totals)', withTotals.status === 'done',
    JSON.stringify(withTotals));
  const mirror1 = db1.mirror.get(`quotations/${withTotals.result.quotationNo}`);
  check('mirror carries client netTotalPkr',
    mirror1 && mirror1.netTotalPkr === 75537,
    mirror1 && String(mirror1.netTotalPkr));

  const db2 = fakeDb();
  const without = await runSheet(db2, testQuotation());
  check('sheet save done (without totals)', without.status === 'done');
  const mirror2 = db2.mirror.get(`quotations/${without.result.quotationNo}`);
  check('mirror netTotalPkr 0 without the key (unchanged behaviour)',
    mirror2 && mirror2.netTotalPkr === 0);
}

// ── 5. Native masters: transport + ziyarat both readable, in order ─────
console.log('── 5. masters: transport + ziyarat kinds answer in stored order ──');
{
  const db = memDb();
  await db.collection('quotationMasters').doc('transport').set({
    rows: [
      { id: 't1', name: 'TEST Transfer A', route: 'JED-MAK', b2cAdult: 200 },
      { id: 't2', name: 'TEST Transfer B', route: 'MAK-MED', b2cAdult: 150 },
    ],
  });
  await db.collection('quotationMasters').doc('ziyarat').set({
    rows: [
      { id: 'z1', name: 'TEST Ziyarat A', route: 'Makkah', b2cAdult: 80 },
    ],
  });
  const t = await runNativeQuotationAction({
    db, action: 'quotationMasters', now: NOW, params: { kind: 'transport' },
  });
  check('transport done, 2 rows in stored order',
    t.status === 'done' && t.result.rows.map((r) => r.id).join(',') === 't1,t2');
  const z = await runNativeQuotationAction({
    db, action: 'quotationMasters', now: NOW, params: { kind: 'ziyarat' },
  });
  check('ziyarat done, 1 row',
    z.status === 'done' && z.result.rows.length === 1 &&
    z.result.rows[0].id === 'z1');
}

console.log(`\nquotationnative3: ${pass} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
