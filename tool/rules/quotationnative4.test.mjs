// "MavensFLY — quotation NATIVE engine, Batch 4", server-side tests.
//
// Batch 4 (web-native programme): the two native crons —
// `runQuotationExpire` (the sheet's dailyMaintenance expiry
// sub-step: Sent/Follow-up + Valid Until earlier than today ->
// Expired, GS-READ #4) and `runQuotationIntegrity` (the reconcile
// successor: counters vs docs, orphan bookings, audit
// completeness, PDF pointers, rate-version freshness, status
// vocabulary — read-only, report-only). Both ship DARK behind
// QUOTATION_ENGINE; neither reads or writes the live sheet.
// Deterministic clock throughout (injected `now`).
//
// Covers:
//  1. flag gate: sheet mode -> both jobs skip, nothing touched.
//  2. expire (derived validity): stale Sent/Follow-up flip; today ==
//     Valid Until does NOT flip; Draft/Confirmed never flip.
//  3. expire (explicit Valid Until): past explicit flips a fresh
//     doc; future explicit protects an old doc.
//  4. expire: settings validityDays respected.
//  5. expire: idempotent re-run; undated docs skipped + counted.
//  6. expire: 205 candidates processed across 100-doc chunks.
//  7. quotationValidUntil units (explicit/derived/createdAt/null).
//  8. integrity: clean native flow -> ok, zero findings, report doc.
//  9. integrity counters: gaps unexplained -> explained (ISSUE audit
//     + documented gaps); counter behind docs; missing counter.
// 10. integrity orphans: orphan booking, missing booking, link
//     mismatch, status drift (info).
// 11. integrity audit completeness: native without audit (error),
//     mirror without audit (info), booking/voucher without audit.
// 12. integrity misc: partial PDF pointer, unknown status,
//     rate-version stale -> fresh after recompute.
// 13. integrity never mutates business data.
//
// No network, no token anywhere (placeholder only). All figures
// are TEST values — never real rates.

import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const {
  runNativeQuotationAction, runQuotationExpire, runQuotationIntegrity,
  quotationValidUntil, recomputeRateVersion, EXPIRE_CHUNK,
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
const NATIVE = { QUOTATION_ENGINE: 'native' };
const at = (day) => new Date(`${day}T10:00:00Z`);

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

async function saveAt(db, day, overrides = {}) {
  const out = await runNativeQuotationAction({
    db, action: 'quotationSave', by: 'staff@example.com', now: at(day),
    params: { quotation: testQuotation(overrides), theme: 'premium' },
  });
  return out.result.quotationNo;
}

const getDoc = async (db, col, id) =>
  (await db.collection(col).doc(id).get()).data();
const auditEntries = (db) => [...db.store.entries()]
  .filter(([k]) => k.startsWith('quotationAudit/'))
  .map(([, v]) => v);
const expireAudits = (db, number) => auditEntries(db)
  .filter((a) => a.action === 'EXPIRE' && a.number === number);
const kinds = (report) => report.findings.map((f) => f.kind);
const errorsOf = (report) =>
  report.findings.filter((f) => f.severity === 'error');

/* ── 1. Flag gate: sheet mode is a no-op for both jobs ── */
{
  const db = memDb();
  const stale = await saveAt(db, '2026-11-20', { status: 'Sent' });
  const before = JSON.stringify([...db.store.entries()]);

  const e1 = await runQuotationExpire(db, { now: NOW, env: {} });
  check('expire: unset flag skips', e1.skipped === true && e1.expired === 0);
  const e2 = await runQuotationExpire(db,
    { now: NOW, env: { QUOTATION_ENGINE: 'sheet' } });
  check('expire: explicit sheet flag skips', e2.skipped === true);
  const i1 = await runQuotationIntegrity(db, { now: NOW, env: {} });
  check('integrity: unset flag skips', i1.skipped === true);
  check('sheet mode touched nothing',
    JSON.stringify([...db.store.entries()]) === before);
  const doc = await getDoc(db, 'quotations', stale);
  check('stale Sent doc untouched in sheet mode', doc.status === 'Sent');
}

/* ── 2. Expire: derived validity (date + 3 days, S1 §27) ── */
{
  const db = memDb();
  // date 2026-11-20 + 3 = valid until 2026-11-23 < today 2026-11-26.
  const staleSent = await saveAt(db, '2026-11-20', { status: 'Sent' });
  const staleFollow = await saveAt(db, '2026-11-20', { status: 'Follow-up' });
  // date 2026-11-23 + 3 = 2026-11-26 == today -> still valid.
  const boundary = await saveAt(db, '2026-11-23', { status: 'Sent' });
  // date 2026-11-24 + 3 = 2026-11-27 -> still valid.
  const fresh = await saveAt(db, '2026-11-24', { status: 'Sent' });
  const draft = await saveAt(db, '2026-11-01', { status: 'Draft' });
  const confirmed = await saveAt(db, '2026-11-01', { status: 'Confirmed' });

  const r = await runQuotationExpire(db, { now: NOW, env: NATIVE });
  check('expire: 2 flipped', r.expired === 2, JSON.stringify(r));
  check('expire: scanned all 4 Sent/Follow-up candidates', r.scanned === 4);
  const d1 = await getDoc(db, 'quotations', staleSent);
  check('stale Sent -> Expired (top level)', d1.status === 'Expired');
  check('stale Sent -> Expired (payload)', d1.quotation.status === 'Expired');
  check('expiredAt stamped', d1.expiredAt === NOW.toISOString());
  check('EXPIRE audit written', expireAudits(db, staleSent).length === 1);
  check('audit detail carries the valid-until date',
    /valid until 2026-11-23/.test(expireAudits(db, staleSent)[0].detail));
  const d2 = await getDoc(db, 'quotations', staleFollow);
  check('stale Follow-up -> Expired', d2.status === 'Expired');
  check('boundary (valid until == today) NOT expired',
    (await getDoc(db, 'quotations', boundary)).status === 'Sent');
  check('fresh Sent NOT expired',
    (await getDoc(db, 'quotations', fresh)).status === 'Sent');
  check('old Draft never expires',
    (await getDoc(db, 'quotations', draft)).status === 'Draft');
  check('old Confirmed never expires',
    (await getDoc(db, 'quotations', confirmed)).status === 'Confirmed');
  check('no audit for unflipped docs',
    expireAudits(db, boundary).length === 0 &&
    expireAudits(db, draft).length === 0);

  // 5a. Idempotent re-run.
  const r2 = await runQuotationExpire(db, { now: NOW, env: NATIVE });
  check('re-run expires nothing more', r2.expired === 0);
  check('re-run writes no duplicate audit',
    expireAudits(db, staleSent).length === 1);
}

/* ── 2b. Expire never marks bookings (V-28 #35, GS-PULL-RUN3) ── */
{
  const db = memDb();
  const setStatus = (quotationNo, status) => runNativeQuotationAction({
    db, action: 'quotationStatus', by: 'staff@example.com', now: NOW,
    params: { quotationNo, status },
  });
  // Confirm (booking created), mirror back to Sent, then let it go
  // stale: the sheet's expireStaleQuotationsChunked_ writes only
  // Status + Last Updated (macros.gs 5222–5223) — no bkOnStatus_
  // call — so the booking keeps 'Sent' while the quotation flips.
  const no = await saveAt(db, '2026-11-20', { status: 'Draft' });
  await setStatus(no, 'Confirmed');
  await setStatus(no, 'Sent');
  const before = await getDoc(db, 'quotationBookings',
    'MFLY-BKG-2026-0001');
  check('booking mirrored to Sent before expiry', before.status === 'Sent');
  const r = await runQuotationExpire(db, { now: NOW, env: NATIVE });
  check('quotation expired', r.expired === 1 &&
    (await getDoc(db, 'quotations', no)).status === 'Expired');
  const after = await getDoc(db, 'quotationBookings',
    'MFLY-BKG-2026-0001');
  check('booking untouched by expiry (no bkOnStatus_ in the sheet path)',
    after.status === 'Sent' && after.updatedAt === before.updatedAt);
  check('no BOOKING audit from expiry',
    auditEntries(db).filter((a) => a.action === 'BOOKING').length === 2);
}

/* ── 3. Expire: explicit Valid Until wins over the derivation ── */
{
  const db = memDb();
  await db.collection('quotations').doc('MFLY-UMR-2026-0901').set({
    number: 'MFLY-UMR-2026-0901', status: 'Sent', date: '2026-11-26',
    source: 'native',
    quotation: { status: 'Sent', trip: { validUntil: '2026-11-25' } },
  });
  await db.collection('quotations').doc('MFLY-UMR-2026-0902').set({
    number: 'MFLY-UMR-2026-0902', status: 'Sent', date: '2026-11-01',
    validUntil: '2026-12-31', source: 'native',
    quotation: { status: 'Sent' },
  });
  const r = await runQuotationExpire(db, { now: NOW, env: NATIVE });
  check('explicit past Valid Until flips a same-day doc', r.expired === 1);
  check('explicit future Valid Until protects an old doc',
    (await getDoc(db, 'quotations', 'MFLY-UMR-2026-0902')).status === 'Sent');
}

/* ── 4. Expire: settings validityDays respected ── */
{
  const db = memDb();
  await db.collection('settings').doc('quotation')
    .set({ validityDays: 10 });
  const n = await saveAt(db, '2026-11-20', { status: 'Sent' });
  // 2026-11-20 + 10 = 2026-11-30, still valid on 2026-11-26.
  const r = await runQuotationExpire(db, { now: NOW, env: NATIVE });
  check('validityDays=10 keeps the doc alive', r.expired === 0);
  check('doc still Sent',
    (await getDoc(db, 'quotations', n)).status === 'Sent');
}

/* ── 5b. Expire: undated docs are skipped, never guessed ── */
{
  const db = memDb();
  await db.collection('quotations').doc('MFLY-UMR-2026-0903').set({
    number: 'MFLY-UMR-2026-0903', status: 'Sent', source: 'native',
    quotation: { status: 'Sent' },
  });
  const r = await runQuotationExpire(db, { now: NOW, env: NATIVE });
  check('undated doc skipped + counted', r.expired === 0 && r.undated === 1);
  check('undated doc unchanged',
    (await getDoc(db, 'quotations', 'MFLY-UMR-2026-0903')).status === 'Sent');
}

/* ── 6. Expire: chunking across >100 candidates ── */
{
  const db = memDb();
  const total = EXPIRE_CHUNK * 2 + 5;
  for (let i = 1; i <= total; i++) {
    const id = `MFLY-UMR-2026-${String(i).padStart(4, '0')}`;
    await db.collection('quotations').doc(id).set({
      number: id, status: 'Sent', date: '2026-11-01', source: 'native',
      quotation: { status: 'Sent' },
    });
  }
  const r = await runQuotationExpire(db, { now: NOW, env: NATIVE });
  check(`all ${total} stale docs expired across chunks`,
    r.expired === total && r.scanned === total, JSON.stringify(r));
  check('one EXPIRE audit per flip',
    auditEntries(db).filter((a) => a.action === 'EXPIRE').length === total);
}

/* ── 7. quotationValidUntil units ── */
{
  check('explicit top-level wins',
    quotationValidUntil({ validUntil: '2026-12-01', date: '2026-11-01' }, 3)
      === '2026-12-01');
  check('explicit trip wins',
    quotationValidUntil(
      { date: '2026-11-01', quotation: { trip: { validUntil: '2026-12-02' } } }, 3)
      === '2026-12-02');
  check('derived from date + validityDays',
    quotationValidUntil({ date: '2026-11-20' }, 3) === '2026-11-23');
  check('derived from createdAt when date missing',
    quotationValidUntil({ createdAt: '2026-11-20T05:00:00.000Z' }, 3)
      === '2026-11-23');
  check('null when nothing to derive from',
    quotationValidUntil({}, 3) === null);
  check('invalid explicit date falls through to derivation',
    quotationValidUntil({ validUntil: 'soon', date: '2026-11-20' }, 3)
      === '2026-11-23');
}

/* ── 8. Integrity: clean native flow -> ok, zero findings ── */
{
  const db = memDb();
  const q1 = await saveAt(db, '2026-11-26', { status: 'Draft' });
  const q2 = await saveAt(db, '2026-11-26', { status: 'Draft' });
  await runNativeQuotationAction({
    db, action: 'quotationStatus', by: 'staff@example.com', now: NOW,
    params: { quotationNo: q2, status: 'Confirmed' },
  });
  await runNativeQuotationAction({
    db, action: 'quotationVoucher', by: 'staff@example.com', now: NOW,
    params: { quotationNo: q2, scope: 'FULL' },
  });
  const report = await runQuotationIntegrity(db, { now: NOW, env: NATIVE });
  check('clean flow: ok', report.ok === true,
    JSON.stringify(report.findings));
  check('clean flow: zero findings', report.findings.length === 0);
  check('clean flow: counts',
    report.counts.quotations === 2 && report.counts.bookings === 1 &&
    report.counts.vouchers === 1);
  const stored = await getDoc(db, 'quotationIntegrityReports', report.reportId);
  check('report doc stored', !!stored && stored.ok === true);
  check('counter report: quotation 2026 n=2 maxSeq=2',
    report.counters.quotation['2026'].counter === 2 &&
    report.counters.quotation['2026'].maxSeq === 2);
  void q1;
}

/* ── 9. Integrity: counter gaps ── */
{
  const db = memDb();
  const mkQ = async (seq) => {
    const id = `MFLY-UMR-2026-${String(seq).padStart(4, '0')}`;
    await db.collection('quotations').doc(id).set({
      number: id, status: 'Draft', source: 'native',
      quotation: { status: 'Draft' },
    });
    await db.collection('quotationAudit').add({
      action: 'CREATE', number: id, actor: 't', at: NOW.toISOString(),
      engine: 'native', detail: '',
    });
    return id;
  };
  await mkQ(1); await mkQ(2); await mkQ(5);
  await db.collection('counters').doc('quotation-2026')
    .set({ n: 5, year: 2026 });

  let report = await runQuotationIntegrity(db, { now: NOW, env: NATIVE });
  check('gaps 3,4 unexplained -> 2 errors',
    errorsOf(report).filter((f) => f.kind === 'unexplained_gap').length === 2,
    JSON.stringify(report.findings));
  check('counter report lists the gaps',
    JSON.stringify(report.counters.quotation['2026'].gaps) === '[3,4]');

  // Explain 3 via an ISSUE audit entry, 4 via documented gaps.
  await db.collection('quotationAudit').add({
    action: 'ISSUE', number: 'MFLY-UMR-2026-0003', actor: 't',
    at: NOW.toISOString(), engine: 'native', detail: 'save failed after',
  });
  await db.collection('settings').doc('quotationNumberGaps').set({
    quotation: [{ number: 'MFLY-UMR-2026-0004', disposition: 'TEST run' }],
  });
  report = await runQuotationIntegrity(db, { now: NOW, env: NATIVE });
  check('explained gaps are info, not errors',
    errorsOf(report).filter((f) => f.kind === 'unexplained_gap').length === 0 &&
    kinds(report).filter((k) => k === 'explained_gap').length === 2);

  // Counter behind docs.
  await db.collection('counters').doc('quotation-2026')
    .set({ n: 1, year: 2026 });
  report = await runQuotationIntegrity(db, { now: NOW, env: NATIVE });
  check('counter behind docs -> error',
    kinds(report).includes('counter_behind_docs'));

  // Missing counter (pre-seed state) -> info only.
  await db.collection('counters').doc('quotation-2026').delete();
  report = await runQuotationIntegrity(db, { now: NOW, env: NATIVE });
  const mc = report.findings.find((f) => f.kind === 'missing_counter');
  check('missing counter -> info', !!mc && mc.severity === 'info');
}

/* ── 10. Integrity: orphan bookings ── */
{
  const db = memDb();
  await db.collection('quotations').doc('MFLY-UMR-2026-0010').set({
    number: 'MFLY-UMR-2026-0010', status: 'Draft', source: 'gateway',
    quotation: { status: 'Draft' },
  });
  await db.collection('quotationBookings').doc('MFLY-BKG-2026-0001').set({
    number: 'MFLY-BKG-2026-0001', quotationNo: 'MFLY-UMR-2026-9999',
    status: 'Confirmed', paymentStatus: 'Pending', source: 'native',
  });
  await db.collection('quotationBookings').doc('MFLY-BKG-2026-0002').set({
    number: 'MFLY-BKG-2026-0002', quotationNo: 'MFLY-UMR-2026-0010',
    status: 'Confirmed', paymentStatus: 'Pending', source: 'native',
  });
  await db.collection('quotations').doc('MFLY-UMR-2026-0011').set({
    number: 'MFLY-UMR-2026-0011', status: 'Confirmed', source: 'gateway',
    bookingNo: 'MFLY-BKG-2026-7777', quotation: { status: 'Confirmed' },
  });
  const report = await runQuotationIntegrity(db, { now: NOW, env: NATIVE });
  check('orphan booking -> error', kinds(report).includes('orphan_booking'));
  check('missing booking -> error', kinds(report).includes('missing_booking'));
  const drift = report.findings.find((f) => f.kind === 'booking_status_drift');
  check('booking on a Draft quotation -> info drift',
    !!drift && drift.severity === 'info');
}

/* ── 11. Integrity: audit completeness ── */
{
  const db = memDb();
  await db.collection('quotations').doc('MFLY-UMR-2026-0020').set({
    number: 'MFLY-UMR-2026-0020', status: 'Draft', source: 'native',
    quotation: { status: 'Draft' },
  });
  await db.collection('quotations').doc('MFLY-UMR-2026-0021').set({
    number: 'MFLY-UMR-2026-0021', status: 'Draft', source: 'gateway',
    quotation: { status: 'Draft' },
  });
  await db.collection('quotationBookings').doc('MFLY-BKG-2026-0005').set({
    number: 'MFLY-BKG-2026-0005', quotationNo: 'MFLY-UMR-2026-0020',
    status: 'Confirmed', paymentStatus: 'Pending', source: 'native',
  });
  await db.collection('voucherLog').doc('MFLY-VCH-2026-0005').set({
    number: 'MFLY-VCH-2026-0005', quotationNo: 'MFLY-UMR-2026-0020',
    status: 'Issued', source: 'native',
  });
  const report = await runQuotationIntegrity(db, { now: NOW, env: NATIVE });
  check('native quotation without audit -> error',
    kinds(report).includes('quotation_without_audit'));
  const mirror = report.findings
    .find((f) => f.kind === 'mirror_without_native_audit');
  check('mirror without audit -> one info summary',
    !!mirror && mirror.severity === 'info');
  check('native booking without BOOKING audit -> error',
    kinds(report).includes('booking_without_audit'));
  check('voucher without VOUCHER audit -> error',
    kinds(report).includes('voucher_without_audit'));
}

/* ── 12. Integrity: pointers, vocabulary, rate version ── */
{
  const db = memDb();
  await db.collection('quotations').doc('MFLY-UMR-2026-0030').set({
    number: 'MFLY-UMR-2026-0030', status: 'Bogus', source: 'gateway',
    pdfUrl: 'https://example.invalid/x.pdf', driveFileId: '',
    quotation: { status: 'Bogus' },
  });
  await db.collection('quotationMasters').doc('hotel').set({
    rows: [{ id: 'h1', name: 'TEST Hotel', active: true }],
  });
  await db.collection('settings').doc('quotation')
    .set({ rateVersion: 'deadbeef' });
  let report = await runQuotationIntegrity(db, { now: NOW, env: NATIVE });
  check('partial PDF pointer -> info',
    kinds(report).includes('pdf_pointer_partial'));
  check('unknown status -> error', kinds(report).includes('unknown_status'));
  check('stale rateVersion -> error',
    kinds(report).includes('rate_version_stale'));

  await recomputeRateVersion(db, { now: NOW });
  report = await runQuotationIntegrity(db, { now: NOW, env: NATIVE });
  check('fresh rateVersion after recompute',
    !kinds(report).includes('rate_version_stale') &&
    !kinds(report).includes('rate_version_unset'));
}

/* ── 13. Integrity never mutates business data ── */
{
  const db = memDb();
  await saveAt(db, '2026-11-26', { status: 'Sent' });
  await db.collection('quotationBookings').doc('MFLY-BKG-2026-0009').set({
    number: 'MFLY-BKG-2026-0009', quotationNo: 'MFLY-UMR-2026-9999',
    status: 'Confirmed', paymentStatus: 'Pending', source: 'native',
  });
  const businessBefore = JSON.stringify([...db.store.entries()]
    .filter(([k]) => !k.startsWith('quotationIntegrityReports/')));
  await runQuotationIntegrity(db, { now: NOW, env: NATIVE });
  const businessAfter = JSON.stringify([...db.store.entries()]
    .filter(([k]) => !k.startsWith('quotationIntegrityReports/')));
  check('business collections byte-identical after integrity run',
    businessBefore === businessAfter);
}

console.log(`\nquotationnative4: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
