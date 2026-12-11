// "MavensFLY — quotation NATIVE engine", server-side composition tests.
//
// runNativeQuotationAction (functions/quotation-native.js) against the
// shared in-memory Firestore (mem-db.mjs, with serialized transactions).
// No network, no token anywhere (the fake creds are the placeholder
// "test-token-placeholder", never a real value). All money figures in
// fixtures are TEST values, labelled as such — never real rates.
//
// Covers:
//  1. engine flag: default sheet; native only when set explicitly.
//  2. save success: transactional counter -> full doc -> ISSUE+CREATE audit.
//  3. one shared sequence across type codes; skip-if-present guard.
//  4. retry reuses the SAME number (no second issue, UPDATE audit).
//  5. re-save preserves pdfUrl/createdAt (never blanks the PDF pointer).
//  6. validation: named field errors, NO number consumed.
//  7. doc-write failure after issue: upsert_failed + issuedNumber, and
//     the ISSUE audit entry explains the gap (the sheet's silent path).
//  8. seeded counter (migration shape): n=335 -> next 0336.
//  9. Karachi year boundary (2026-12-31T20:00Z = 2027 in PKT).
// 10. pdfStore via injected storage; invalid PDF refused before storage.
// 11. pdfStore via sheet storePdf (Phases A-B Drive path) + lost reply.
// 12. masters read: active-only default, includeInactive, bad kind.
// 13. bookings read: Dart shape, newest first.
// 14. rateVersion: deterministic, order-independent, changes on edit.
// 15. settings defaults (ROE 77 / validity 3 / allocation UNSET).
// 16. status/voucher: implemented in Batch 2 (deep tests in
//     quotationnative2.test.mjs); here only the not-found refusal.
// 17. concurrent issues mint unique numbers.

import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const {
  quotationEngine, karachiYear, formatMflyNumber, nextMflyNumber,
  validateQuotationPayload, computeRateVersion, recomputeRateVersion,
  readQuotationSettings, runNativeQuotationAction,
} = require('../../functions/quotation-native.js');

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

const auditActions = (db) => [...db.store.entries()]
  .filter(([k]) => k.startsWith('quotationAudit/'))
  .map(([, v]) => v.action);

// ── 1. Engine flag ──────────────────────────────────────────────────────
console.log('── 1. engine flag: ships dark ──');
check('unset -> native', quotationEngine({}) === 'native');
check('empty -> native', quotationEngine({ QUOTATION_ENGINE: '' }) === 'native');
check('the sheet can no longer be asked for', quotationEngine({ QUOTATION_ENGINE: 'sheet' }) === 'native');
check('native -> native', quotationEngine({ QUOTATION_ENGINE: 'native' }) === 'native');
check('NATIVE -> native', quotationEngine({ QUOTATION_ENGINE: 'NATIVE' }) === 'native');
check('garbage -> native', quotationEngine({ QUOTATION_ENGINE: 'yes' }) === 'native');

// ── 2. Save success ─────────────────────────────────────────────────────
console.log('── 2. save success: counter -> full doc -> audit ──');
{
  const db = memDb();
  const out = await runNativeQuotationAction({
    db, action: 'quotationSave', by: 'staff@example.com', now: NOW,
    params: { quotation: testQuotation(), theme: 'premium' },
  });
  check('job done', out.status === 'done', JSON.stringify(out));
  check('first number is MFLY-UMR-2026-0001',
    out.result.quotationNo === 'MFLY-UMR-2026-0001', out.result.quotationNo);
  const doc = db.store.get('quotations/MFLY-UMR-2026-0001');
  check('full doc written', !!doc);
  check('summary: customer', doc.customer === 'TEST Customer');
  check('summary: type code', doc.type === 'UMR');
  check('summary: clientType', doc.clientType === 'B2C');
  check('summary: totalPax 3', doc.totalPax === 3);
  check('summary: status Draft', doc.status === 'Draft');
  check('summary: preparedBy', doc.preparedBy === 'Tester');
  check('summary: date is Karachi date', doc.date === '2026-11-26', doc.date);
  check('summary: source native', doc.source === 'native');
  check('payload stored verbatim (hotel line)',
    doc.quotation.lines.hotels[0].hotel === 'TEST Hotel');
  check('payload stored verbatim (ROE frozen)', doc.quotation.pricing.roe === 77);
  check('payments lifted (empty)', Array.isArray(doc.payments) && doc.payments.length === 0);
  check('totals absent -> netTotalPkr 0', doc.netTotalPkr === 0);
  check('totals absent -> totalsSource absent', doc.totalsSource === 'absent');
  check('totals absent -> remainingPkr null (never invented)',
    doc.remainingPkr === null);
  check('workspaceCode ADMIN (single desk)', doc.workspaceCode === 'ADMIN');
  check('createdBy from gateway identity', doc.createdBy === 'staff@example.com');
  const acts = auditActions(db);
  check('ISSUE audit written', acts.includes('ISSUE'));
  check('CREATE audit written', acts.includes('CREATE'));
  const counter = db.store.get('counters/quotation-2026');
  check('counter n=1', counter && counter.n === 1);
}

// ── 2b. Client totals stored when present ───────────────────────────────
console.log('── 2b. client-sent totals are stored, received/remaining computed ──');
{
  const db = memDb();
  const q = testQuotation({
    pricing: { roe: 77, discountType: 'None', discountValue: 0, netTotalPkr: 100000 },
    payments: [{ date: '2026-11-26', method: 'Bank transfer', reference: 'TEST-REF', amountPkr: 40000, recordedBy: 'Tester' }],
  });
  const out = await runNativeQuotationAction({
    db, action: 'quotationSave', by: 'staff@example.com', now: NOW,
    params: { quotation: q, theme: 'premium' },
  });
  const doc = db.store.get(`quotations/${out.result.quotationNo}`);
  check('netTotalPkr from client', doc.netTotalPkr === 100000);
  check('totalsSource client', doc.totalsSource === 'client');
  check('paymentReceivedPkr summed', doc.paymentReceivedPkr === 40000);
  check('remainingPkr computed', doc.remainingPkr === 60000);
}

// ── 3. Shared sequence + skip guard ─────────────────────────────────────
console.log('── 3. one sequence across types; skip-if-present ──');
{
  const db = memDb();
  const a = await runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: { quotation: testQuotation(), theme: 'premium' },
  });
  const b = await runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: { quotation: testQuotation({ typeCode: 'HTL' }), theme: 'premium' },
  });
  check('second save is 0002', a.result.quotationNo === 'MFLY-UMR-2026-0001' &&
    b.result.quotationNo === 'MFLY-HTL-2026-0002', b.result.quotationNo);
  // Pre-create the next candidate doc (migration collision): must skip.
  await db.collection('quotations').doc('MFLY-UMR-2026-0003')
    .set({ number: 'MFLY-UMR-2026-0003', source: 'migrated' });
  const c = await runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: { quotation: testQuotation(), theme: 'premium' },
  });
  check('existing 0003 skipped -> 0004',
    c.result.quotationNo === 'MFLY-UMR-2026-0004', c.result.quotationNo);
  check('counter advanced past the skip',
    db.store.get('counters/quotation-2026').n === 4);
}

// ── 4. Retry reuses the number ──────────────────────────────────────────
console.log('── 4. retry with quotationNo: same number, no second issue ──');
{
  const db = memDb();
  const first = await runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: { quotation: testQuotation(), theme: 'premium' },
  });
  const retry = await runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: {
      quotation: testQuotation({ status: 'Sent' }), theme: 'simple',
      quotationNo: first.result.quotationNo,
    },
  });
  check('retry done', retry.status === 'done');
  check('same number', retry.result.quotationNo === first.result.quotationNo);
  check('counter still 1 (no second issue)',
    db.store.get('counters/quotation-2026').n === 1);
  const acts = auditActions(db);
  check('exactly one ISSUE', acts.filter((x) => x === 'ISSUE').length === 1);
  check('UPDATE audit on retry', acts.includes('UPDATE'));
  check('status updated', db.store.get(
    `quotations/${first.result.quotationNo}`).status === 'Sent');
}

// ── 5. Re-save preserves PDF pointer ────────────────────────────────────
console.log('── 5. re-save never blanks pdfUrl/createdAt ──');
{
  const db = memDb();
  const first = await runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: { quotation: testQuotation(), theme: 'premium' },
  });
  const no = first.result.quotationNo;
  await db.collection('quotations').doc(no)
    .set({ pdfUrl: 'https://drive.example/TEST', driveFileId: 'TEST-FILE' },
      { merge: true });
  const createdAt = db.store.get(`quotations/${no}`).createdAt;
  await runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: { quotation: testQuotation(), theme: 'premium', quotationNo: no },
  });
  const doc = db.store.get(`quotations/${no}`);
  check('pdfUrl preserved', doc.pdfUrl === 'https://drive.example/TEST');
  check('driveFileId preserved', doc.driveFileId === 'TEST-FILE');
  check('createdAt preserved', doc.createdAt === createdAt);
}

// ── 5b. Revisions ───────────────────────────────────────────────────────
console.log('── 5b. a sent quotation saved with changes keeps its earlier version ──');
{
  const db = memDb();
  const save = (q, no) => runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: { quotation: q, theme: 'premium', ...(no ? { quotationNo: no } : {}) },
  });
  const first = await save(testQuotation({ status: 'Draft' }));
  const no = first.result.quotationNo;
  await save(testQuotation({ status: 'Draft', notes: 'still writing' }), no);
  check('a Draft re-save is not a revision',
    !db.store.get(`quotations/${no}`).revision
    && !db.store.has(`quotationRevisions/${no}__r1`));
  await save(testQuotation({ status: 'Sent', notes: 'still writing' }), no);
  await save(testQuotation({ status: 'Sent', notes: 'still writing' }), no);
  check('the same content saved again is not a revision',
    !db.store.has(`quotationRevisions/${no}__r1`));
  await save(testQuotation({ status: 'Sent', notes: 'hotel changed' }), no);
  const kept = db.store.get(`quotationRevisions/${no}__r1`);
  check('a changed save after Sent keeps the earlier version whole',
    db.store.get(`quotations/${no}`).revision === 1 && kept
    && kept.quotation.notes === 'still writing' && kept.status === 'Sent',
    JSON.stringify(kept && { ...kept, quotation: undefined }));
  check('and says so in the audit trail',
    auditActions(db).includes('Revision 1'));
  await save(testQuotation({ status: 'Sent', notes: 'visa added' }), no);
  check('the next change is revision 2, revision 1 untouched',
    db.store.get(`quotations/${no}`).revision === 2
    && db.store.get(`quotationRevisions/${no}__r2`).quotation.notes === 'hotel changed'
    && db.store.get(`quotationRevisions/${no}__r1`).quotation.notes === 'still writing');
}

// ── 6. Validation ───────────────────────────────────────────────────────
console.log('── 6. validation: field errors, no number consumed ──');
{
  const cases = [
    ['bad typeCode', testQuotation({ typeCode: 'XXX' }), 'typeCode'],
    ['bad clientType', testQuotation({ clientType: 'B2G' }), 'clientType'],
    ['no customer', testQuotation({ customer: { name: '  ' } }), 'customer.name'],
    ['no lines', testQuotation({
      lines: { hotels: [], visas: [], transport: [], services: [] },
    }), 'lines'],
    ['bad status', testQuotation({ status: 'Whatever' }), 'status'],
    ['roe zero', testQuotation({
      pricing: { roe: 0, discountType: 'None', discountValue: 0 },
    }), 'pricing.roe'],
    ['payment zero', testQuotation({
      payments: [{ date: '2026-11-26', method: 'Cash', reference: '', amountPkr: 0, recordedBy: '' }],
    }), 'payments'],
  ];
  for (const [name, q, field] of cases) {
    const db = memDb();
    const out = await runNativeQuotationAction({
      db, action: 'quotationSave', now: NOW,
      params: { quotation: q, theme: 'premium' },
    });
    check(`${name}: failed`, out.status === 'failed');
    check(`${name}: code invalid_quotation`, out.code === 'invalid_quotation');
    check(`${name}: field ${field}`, out.field === field, out.field);
    check(`${name}: no number consumed`,
      !db.store.has('counters/quotation-2026'));
    check(`${name}: no doc written`,
      ![...db.store.keys()].some((k) => k.startsWith('quotations/')));
  }
  check('valid payload passes',
    validateQuotationPayload(testQuotation()) === null);
  check('"Closed" status accepted (workbook vocabulary)',
    validateQuotationPayload(testQuotation({ status: 'Closed' })) === null);
}

// ── 7. Write failure after issue ────────────────────────────────────────
console.log('── 7. doc-write failure: upsert_failed + ISSUE audit explains ──');
{
  const db = memDb();
  const origCollection = db.collection;
  db.collection = (name) => {
    const c = origCollection(name);
    if (name === 'quotations') {
      const origDoc = c.doc;
      c.doc = (id) => {
        const d = origDoc(id);
        d.set = async () => { throw new Error('firestore unavailable'); };
        return d;
      };
    }
    return c;
  };
  const out = await runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: { quotation: testQuotation(), theme: 'premium' },
  });
  check('job failed', out.status === 'failed');
  check('code upsert_failed', out.code === 'upsert_failed');
  check('issuedNumber attached', out.issuedNumber === 'MFLY-UMR-2026-0001');
  check('message says SAME number', /SAME number/.test(out.error));
  check('ISSUE audit present (gap explained)',
    auditActions(db).includes('ISSUE'));
  check('no CREATE audit (save did not land)',
    !auditActions(db).includes('CREATE'));
}

// ── 8. Seeded counter ───────────────────────────────────────────────────
console.log('── 8. seeded counter (migration shape): 335 -> 0336 ──');
{
  const db = memDb();
  await db.collection('counters').doc('quotation-2026')
    .set({ n: 335, year: 2026, updatedAt: '2026-11-10T00:00:00Z' });
  const out = await runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: { quotation: testQuotation(), theme: 'premium' },
  });
  check('next is 0336', out.result.quotationNo === 'MFLY-UMR-2026-0336',
    out.result.quotationNo);
}

// ── 9. Karachi year ─────────────────────────────────────────────────────
console.log('── 9. Karachi year boundary ──');
check('2026-12-31T20:00Z is 2027 in PKT',
  karachiYear(new Date('2026-12-31T20:00:00Z')) === 2027);
check('2026-12-31T18:00Z is 2026 in PKT',
  karachiYear(new Date('2026-12-31T18:00:00Z')) === 2026);
check('format quotation', formatMflyNumber('quotation', 'UMR', 2026, 336) ===
  'MFLY-UMR-2026-0336');
check('format booking', formatMflyNumber('booking', '', 2026, 42) ===
  'MFLY-BKG-2026-0042');
check('format voucher', formatMflyNumber('voucher', '', 2026, 16) ===
  'MFLY-VCH-2026-0016');
check('past 9999 not truncated',
  formatMflyNumber('quotation', 'UMR', 2026, 10000) === 'MFLY-UMR-2026-10000');

// ── 10. pdfStore is refused (Drive storage removed 2026-12-05) ─────────
console.log('── 10. pdfStore validates, then refuses: PDFs are download/print only ──');
{
  const db = memDb();
  const saved = await runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: { quotation: testQuotation(), theme: 'premium' },
  });
  const no = saved.result.quotationNo;
  const puts = [];
  const storage = {
    put: async (arg) => {
      puts.push(arg);
      return { pdfUrl: 'https://storage.example/TEST.pdf', fileId: 'TEST-ID' };
    },
  };
  const calls = [];
  const postGateway = async (url, payload) => {
    calls.push(payload);
    return { ok: true, status: 200,
      parsed: { ok: true, pdfUrl: 'https://drive.example/TEST', driveFileId: 'DRIVE-ID' },
      body: '' };
  };
  const pdfB64 = Buffer.from('%PDF-1.4 TEST').toString('base64');
  const out = await runNativeQuotationAction({
    db, action: 'quotationPdfStore', now: NOW, storage, postGateway,
    params: { quotationNo: no, theme: 'premium', pdfBase64: pdfB64, fileName: `${no}.pdf` },
  });
  check('a valid store is refused',
    out.status === 'failed' && out.code === 'pdf_store_disabled', JSON.stringify(out));
  check('the refusal says how to get the PDF instead',
    /Download or Print/.test(String(out.error)));
  check('injected storage is never called', puts.length === 0);
  check('the sheet storePdf is never called', calls.length === 0);
  const doc = db.store.get(`quotations/${no}`);
  check('no pointer is written to the quotation', !doc.pdfUrl && !doc.driveFileId);
  check('no PDF_STORED audit', !auditActions(db).includes('PDF_STORED'));

  const missing = await runNativeQuotationAction({
    db, action: 'quotationPdfStore', now: NOW, storage,
    params: { theme: 'premium', pdfBase64: pdfB64 },
  });
  check('missing number still refused first', missing.code === 'missing_number');

  const bad = await runNativeQuotationAction({
    db, action: 'quotationPdfStore', now: NOW, storage,
    params: { quotationNo: no, theme: 'premium', pdfBase64: 'not-base64!!' },
  });
  check('invalid pdf refused', bad.status === 'failed' && bad.code === 'invalid_pdf');

  const badTheme = await runNativeQuotationAction({
    db, action: 'quotationPdfStore', now: NOW, storage,
    params: { quotationNo: no, theme: 'fancy', pdfBase64: pdfB64 },
  });
  check('bad theme refused', badTheme.code === 'invalid_theme');

  const db2 = memDb(); // no vault, no env, no storage
  const unconfigured = await runNativeQuotationAction({
    db: db2, action: 'quotationPdfStore', now: NOW, env: {},
    params: { quotationNo: no, theme: 'simple', pdfBase64: pdfB64 },
  });
  check('the refusal needs no connection at all',
    unconfigured.code === 'pdf_store_disabled', String(unconfigured.code));
}

// ── 12. Masters read ────────────────────────────────────────────────────
console.log('── 12. masters read ──');
{
  const db = memDb();
  await db.collection('quotationMasters').doc('hotel').set({
    rows: [
      { id: 'h1', name: 'TEST Hotel A', city: 'Makkah', active: true, b2cAdult: 100 },
      { id: 'h2', name: 'TEST Hotel B', city: 'Madinah', active: false, b2cAdult: 200 },
      { id: 'h3', name: 'TEST Hotel C', city: 'Makkah', b2cAdult: 300 },
    ],
  });
  const active = await runNativeQuotationAction({
    db, action: 'quotationMasters', now: NOW, params: { kind: 'hotel' },
  });
  check('active-only default (2 rows)', active.result.rows.length === 2);
  check('inactive excluded',
    !active.result.rows.some((r) => r.id === 'h2'));
  const all = await runNativeQuotationAction({
    db, action: 'quotationMasters', now: NOW,
    params: { kind: 'hotel', includeInactive: true },
  });
  check('includeInactive returns all 3', all.result.rows.length === 3);
  const missing = await runNativeQuotationAction({
    db, action: 'quotationMasters', now: NOW, params: { kind: 'visa' },
  });
  check('missing doc -> empty rows (never invented)',
    missing.status === 'done' && missing.result.rows.length === 0);
  const badKind = await runNativeQuotationAction({
    db, action: 'quotationMasters', now: NOW, params: { kind: 'flights' },
  });
  check('bad kind -> invalid_kind', badKind.code === 'invalid_kind');
  const ziyarat = await runNativeQuotationAction({
    db, action: 'quotationMasters', now: NOW, params: { kind: 'ziyarat' },
  });
  check('ziyarat kind accepted', ziyarat.status === 'done');
}

// ── 13. Bookings read ───────────────────────────────────────────────────
console.log('── 13. bookings read ──');
{
  const db = memDb();
  await db.collection('quotationBookings').doc('MFLY-BKG-2026-0001').set({
    number: 'MFLY-BKG-2026-0001', quotationNo: 'MFLY-UMR-2026-0001',
    customer: 'TEST Customer', type: 'UMR', clientType: 'B2C',
    totalPax: 3, takeOff: '2026-12-01', returnDate: '2026-12-15',
    status: 'Confirmed', services: [],
  });
  await db.collection('quotationBookings').doc('MFLY-BKG-2026-0002').set({
    number: 'MFLY-BKG-2026-0002', quotationNo: 'MFLY-HTL-2026-0002',
    customer: 'TEST Two', type: 'HTL', clientType: 'B2B',
    totalPax: 2, takeOff: '2026-12-05', returnDate: '2026-12-10',
    status: 'Confirmed', services: [],
  });
  const out = await runNativeQuotationAction({
    db, action: 'quotationBookings', now: NOW, params: {},
  });
  check('done', out.status === 'done');
  check('2 bookings', out.result.bookings.length === 2);
  check('newest first', out.result.bookings[0].number === 'MFLY-BKG-2026-0002');
  check('Dart shape fields',
    out.result.bookings[0].quotationNo === 'MFLY-HTL-2026-0002' &&
    out.result.bookings[0].takeOff === '2026-12-05' &&
    out.result.bookings[0].totalPax === 2);
  check('no services leaked into list shape',
    !('services' in out.result.bookings[0]));
}

// ── 14. Rate version ────────────────────────────────────────────────────
console.log('── 14. rateVersion fingerprint ──');
{
  const masters = {
    hotel: [{ id: 'h1', name: 'TEST A', b2cAdult: 100 }],
    visa: [], transport: [], ziyarat: [], service: [],
  };
  const v1 = computeRateVersion(masters);
  check('64-hex sha256', /^[0-9a-f]{64}$/.test(v1));
  check('deterministic', computeRateVersion(masters) === v1);
  const reordered = {
    service: [], ziyarat: [], transport: [], visa: [],
    hotel: [{ b2cAdult: 100, name: 'TEST A', id: 'h1' }],
  };
  check('key/kind order independent', computeRateVersion(reordered) === v1);
  const changed = {
    ...masters, hotel: [{ id: 'h1', name: 'TEST A', b2cAdult: 101 }],
  };
  check('changes when a rate changes', computeRateVersion(changed) !== v1);

  const db = memDb();
  await db.collection('quotationMasters').doc('hotel')
    .set({ rows: masters.hotel });
  const stamped = await recomputeRateVersion(db, { now: NOW });
  check('recompute stamps settings/quotation',
    db.store.get('settings/quotation').rateVersion === stamped);
  check('stamped value matches compute', stamped === v1);
}

// ── 15. Settings defaults ───────────────────────────────────────────────
console.log('── 15. settings defaults ──');
{
  const db = memDb();
  const s = await readQuotationSettings(db);
  check('ROE default 77 (S1 §27)', s.roeDefault === 77);
  check('validity 3 days (S1 §27)', s.validityDays === 3);
  check('allocationRule UNSET (conflict never guessed)',
    s.allocationRule === null);
  check('brand navy #0F2547', s.brand.navy === '#0F2547');
  check('brand gold #C9A961', s.brand.gold === '#C9A961');
  await db.collection('settings').doc('quotation')
    .set({ roeDefault: 80, allocationRule: 'Adults & children' }, { merge: true });
  const s2 = await readQuotationSettings(db);
  check('doc values win', s2.roeDefault === 80 &&
    s2.allocationRule === 'Adults & children');
}

// ── 16. Batch 2 honesty ─────────────────────────────────────────────────
console.log('── 16. status/voucher implemented (Batch 2); unknown still unsupported ──');
{
  const db = memDb();
  // Both actions exist now: on an empty DB they refuse honestly with
  // quotation_not_found (deep behaviour is covered in
  // quotationnative2.test.mjs).
  for (const action of ['quotationStatus', 'quotationVoucher']) {
    const out = await runNativeQuotationAction({
      db, action, now: NOW,
      params: { quotationNo: 'MFLY-UMR-2026-0001', status: 'Confirmed', scope: 'FULL' },
    });
    check(`${action} -> quotation_not_found (no longer a stub)`,
      out.code === 'quotation_not_found');
  }
  const unknown = await runNativeQuotationAction({
    db, action: 'quotationWhatever', now: NOW, params: {},
  });
  check('unknown action -> unsupported_action',
    unknown.code === 'unsupported_action');
}

// ── 17. Concurrency ─────────────────────────────────────────────────────
console.log('── 17. concurrent issues are unique ──');
{
  const db = memDb();
  const numbers = await Promise.all(Array.from({ length: 10 }, () =>
    nextMflyNumber(db, { series: 'quotation', typeCode: 'UMR', now: NOW })));
  check('10 unique numbers', new Set(numbers).size === 10);
  check('counter at 10', db.store.get('counters/quotation-2026').n === 10);
  check('all well-formed',
    numbers.every((n) => /^MFLY-UMR-2026-\d{4}$/.test(n)));
}

console.log(`\nquotationnative: ${pass} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
