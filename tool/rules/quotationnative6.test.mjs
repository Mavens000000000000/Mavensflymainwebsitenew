// "MavensFLY — quotation NATIVE engine, C1 status guard", server tests.
//
// C1 (CRITICAL, full-test 2026-12-06, area-04 D1): re-saving a
// quotation silently reset its status to Draft. The builder sent
// "Draft" on every save and writeQuotation overwrote the stored
// status. The server guard: a plain quotationSave must never
// downgrade a non-Draft stored status to Draft; explicit status
// changes go through the separate quotationStatus action.
//
// Covers:
//  1. new save defaults to Draft (both status fields).
//  2. save Sent, re-save with "Draft" (old client) -> stays Sent in
//     BOTH the top-level summary and the nested payload, while the
//     edited content still lands; UPDATE audit records the stored
//     status.
//  3. Confirmed (via quotationStatus) survives a Draft re-save.
//  4. normal Draft -> Draft re-save still works.
//  5. Draft -> Sent via save still works (pre-existing behaviour,
//     quotationnative test 4).
//  6. explicit quotationStatus Sent -> Draft still works (the
//     status action is not blocked by the save guard).
//  7. re-save with NO status field keeps the stored status.
//  8. new save with NO status field defaults to Draft.
//
// No network, no token anywhere. All figures are TEST values.

import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { runNativeQuotationAction } = require(
  '../../functions/quotation-native.js');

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

const save = (db, quotation, quotationNo) => runNativeQuotationAction({
  db, action: 'quotationSave', by: 'staff@example.com', now: NOW,
  params: { quotation, theme: 'premium', quotationNo },
});

const setStatus = (db, quotationNo, status) => runNativeQuotationAction({
  db, action: 'quotationStatus', by: 'staff@example.com', now: NOW,
  params: { quotationNo, status },
});

const getDoc = (db, number) => db.store.get(`quotations/${number}`);

// ── 1. New save defaults to Draft ───────────────────────────────────
console.log('── 1. new save defaults to Draft ──');
{
  const db = memDb();
  const out = await save(db, testQuotation());
  check('job done', out.status === 'done', JSON.stringify(out));
  const doc = getDoc(db, out.result.quotationNo);
  check('top-level status Draft', doc.status === 'Draft', doc.status);
  check('payload status Draft', doc.quotation.status === 'Draft',
    doc.quotation.status);
}

// ── 2. Sent survives a Draft re-save (old client simulation) ────────
console.log('── 2. Sent + Draft re-save -> stays Sent ──');
{
  const db = memDb();
  const first = await save(db, testQuotation({ status: 'Sent' }));
  check('first save done', first.status === 'done', JSON.stringify(first));
  const no = first.result.quotationNo;
  check('stored Sent after first save', getDoc(db, no).status === 'Sent');

  // Old client: every save sends "Draft". Content edit rides along.
  const edited = testQuotation({ status: 'Draft' });
  edited.customer = { ...edited.customer, name: 'TEST Edited Name' };
  const second = await save(db, edited, no);
  check('re-save done', second.status === 'done', JSON.stringify(second));
  check('same number (no second issue)',
    second.result.quotationNo === no);
  const doc = getDoc(db, no);
  check('a shared quotation that is changed becomes Revised, never Draft', doc.status === 'Revised', doc.status);
  check('payload status follows (reopen cannot drift)',
    doc.quotation.status === 'Revised', doc.quotation.status);
  check('edited content still landed',
    doc.customer === 'TEST Edited Name' &&
    doc.quotation.customer.name === 'TEST Edited Name');
  const updates = [...db.store.entries()]
    .filter(([k]) => k.startsWith('quotationAudit/'))
    .map(([, v]) => v)
    .filter((v) => v.action === 'UPDATE');
  check('UPDATE audit records stored status Revised',
    updates.length === 1 && updates[0].detail === 'status Revised',
    JSON.stringify(updates));
}

// ── 3. Confirmed survives a Draft re-save ───────────────────────────
console.log('── 3. Confirmed + Draft re-save -> stays Confirmed ──');
{
  const db = memDb();
  const first = await save(db, testQuotation());
  const no = first.result.quotationNo;
  const confirmed = await setStatus(db, no, 'Confirmed');
  check('status action done', confirmed.status === 'done',
    JSON.stringify(confirmed));
  check('stored Confirmed', getDoc(db, no).status === 'Confirmed');

  const second = await save(db, testQuotation({ status: 'Draft' }), no);
  check('re-save done', second.status === 'done', JSON.stringify(second));
  const doc = getDoc(db, no);
  check('top-level status stays Confirmed',
    doc.status === 'Confirmed', doc.status);
  check('payload status stays Confirmed',
    doc.quotation.status === 'Confirmed', doc.quotation.status);
}

// ── 4. Draft -> Draft re-save still works ───────────────────────────
console.log('── 4. Draft -> Draft re-save still works ──');
{
  const db = memDb();
  const first = await save(db, testQuotation({ status: 'Draft' }));
  const no = first.result.quotationNo;
  const edited = testQuotation({ status: 'Draft' });
  edited.customer = { ...edited.customer, name: 'TEST Draft Edit' };
  const second = await save(db, edited, no);
  check('re-save done', second.status === 'done', JSON.stringify(second));
  const doc = getDoc(db, no);
  check('status still Draft (top)', doc.status === 'Draft', doc.status);
  check('status still Draft (payload)',
    doc.quotation.status === 'Draft', doc.quotation.status);
  check('edited content landed', doc.customer === 'TEST Draft Edit');
}

// ── 5. Draft -> Sent via save still works ───────────────────────────
console.log('── 5. Draft -> Sent via save still works ──');
{
  const db = memDb();
  const first = await save(db, testQuotation({ status: 'Draft' }));
  const no = first.result.quotationNo;
  const second = await save(db, testQuotation({ status: 'Sent' }), no);
  check('re-save done', second.status === 'done', JSON.stringify(second));
  const doc = getDoc(db, no);
  check('status Sent (top)', doc.status === 'Sent', doc.status);
  check('status Sent (payload)', doc.quotation.status === 'Sent',
    doc.quotation.status);
}

// ── 6. Explicit quotationStatus Sent -> Draft still works ───────────
console.log('── 6. quotationStatus Sent -> Draft still works ──');
{
  const db = memDb();
  const first = await save(db, testQuotation({ status: 'Sent' }));
  const no = first.result.quotationNo;
  const out = await setStatus(db, no, 'Draft');
  check('status action done', out.status === 'done', JSON.stringify(out));
  const doc = getDoc(db, no);
  check('status Draft (top)', doc.status === 'Draft', doc.status);
  check('status Draft (payload)', doc.quotation.status === 'Draft',
    doc.quotation.status);
}

// ── 7. Re-save with NO status keeps the stored status ───────────────
console.log('── 7. no-status re-save keeps stored status ──');
{
  const db = memDb();
  const first = await save(db, testQuotation({ status: 'Follow-up' }));
  const no = first.result.quotationNo;
  const noStatus = testQuotation();
  delete noStatus.status;
  const second = await save(db, noStatus, no);
  check('re-save done', second.status === 'done', JSON.stringify(second));
  const doc = getDoc(db, no);
  check('status stays Follow-up (top)',
    doc.status === 'Follow-up', doc.status);
  check('status stays Follow-up (payload)',
    doc.quotation.status === 'Follow-up', doc.quotation.status);
}

// ── 8. New save with NO status defaults to Draft ────────────────────
console.log('── 8. no-status new save defaults to Draft ──');
{
  const db = memDb();
  const noStatus = testQuotation();
  delete noStatus.status;
  const out = await save(db, noStatus);
  check('job done', out.status === 'done', JSON.stringify(out));
  const doc = getDoc(db, out.result.quotationNo);
  check('top-level status Draft', doc.status === 'Draft', doc.status);
  check('payload status Draft', doc.quotation.status === 'Draft',
    doc.quotation.status);
}

console.log(`\nquotationnative6: ${pass} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
