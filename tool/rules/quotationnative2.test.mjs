// "MavensFLY — quotation NATIVE engine, Batch 2", server-side tests.
//
// Native `quotationStatus` (status + booking in ONE transaction) and
// `quotationVoucher` (allow-list view-model + money-leak refusal)
// against the shared in-memory Firestore (mem-db.mjs). No network, no
// token anywhere. All money figures in fixtures are TEST values —
// never real rates. The sheet's verbatim internals (BK_VOUCHER_FIELDS,
// bkMoneyLeak_, bkSyncFromDb_/bkBuildBooking_) were pulled 2026-11-28
// (GS-PULL-RUN2) and ported; the third pull the same day
// (GS-PULL-RUN3) closed bkPaymentWord_, BK_CONFIRMED/BK_CANCELLED,
// bkIssueVoucher_/bkVoucherViewModel_, BK_SCOPE_CATS/TITLES,
// bkParts_ and bkAgentFor_ (read-side) — see V28-V30-PARITY.md.
//
// Covers:
//  1. status validation: missing params / bad status / unknown number.
//  2. status -> non-confirmed: both status fields updated, no booking.
//  3. status -> Confirmed: booking created in the same transaction,
//     money-free services explosion, bookingNo stamped + returned.
//  4. status -> Partially Paid: SAME booking refreshed, no second issue.
//  5. refresh preserves confirmationNo + referenceNo (manual fields).
//  6. status -> Cancelled/Expired: booking marked, voucher-status rule.
//  7. status -> back to Draft: booking mirrors the status (bkSyncFromDb_).
//  8. concurrent confirms mint unique booking numbers.
//  9. voucher validation: missing number / bad scope / unknown number.
// 10. voucher FULL success: number + log + booking voucher fields.
// 11. voucher scope filter: HOTEL / VISA carry only their services.
// 12. voucher refusal (word leak): refused, NO number consumed.
// 13. voucher refusal (currency+amount): refused; clean control passes.
// 14. voucher refusals (bkIssueVoucher_): no booking / unprintable
//     stamp / empty scope — all before numbering.
// 15. second voucher: sequential numbers, voucherCount increments.
// 16. scanner units: nesting, whole-word matching, case-insensitivity.
// 17. refresh keep() semantics + agent rules (bkBuildBooking_).
// 18. BOOKING audit only on create / booking-status change.
// 19. RUN3 closures: BK_CONFIRMED verbatim ('Closed' creates,
//     'Paid Closed' mirrors only), bkPaymentWord_ from amounts,
//     bkClientType_ normalization, bkParts_ blank-drop + regrouping,
//     bkAgentFor_ read-side resolution (code/name), voucher titles.

import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const {
  runNativeQuotationAction, explodeServices, voucherMoneyLeak,
  paymentWordFor, nightsBetween, VOUCHER_SCOPES,
  BK_CONFIRMED, BK_CANCELLED, BK_SCOPE_CATS, BK_SCOPE_TITLES,
  bkIsConfirmed, bkIsCancelled, clientTypeOf,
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
      visas: [{
        visaType: 'Umrah Visa', duration: '30 days', category: 'Adult',
        pax: 2, rateSar: 450,
      }],
      transport: [{
        service: 'Airport Transfer', route: 'Jeddah Airport to Makkah',
        vehicle: 'GMC', date: '2026-12-01', basis: 'Per Vehicle',
        qty: 1, rate: 300, currency: 'SAR', category: 'Transport',
      }],
      services: [],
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

async function saveQuotation(db, overrides = {}) {
  const out = await runNativeQuotationAction({
    db, action: 'quotationSave', by: 'staff@example.com', now: NOW,
    params: { quotation: testQuotation(overrides), theme: 'premium' },
  });
  return out.result.quotationNo;
}

const setStatus = (db, quotationNo, status) => runNativeQuotationAction({
  db, action: 'quotationStatus', by: 'staff@example.com', now: NOW,
  params: { quotationNo, status },
});

const issueVoucher = (db, quotationNo, scope = 'FULL') =>
  runNativeQuotationAction({
    db, action: 'quotationVoucher', by: 'staff@example.com', now: NOW,
    params: { quotationNo, scope },
  });

// ── 1. Status validation ────────────────────────────────────────────────
console.log('── 1. status validation ──');
{
  const db = memDb();
  const missing = await runNativeQuotationAction({
    db, action: 'quotationStatus', now: NOW, params: {},
  });
  check('missing params -> missing_number', missing.code === 'missing_number');
  const noStatus = await runNativeQuotationAction({
    db, action: 'quotationStatus', now: NOW,
    params: { quotationNo: 'MFLY-UMR-2026-0001' },
  });
  check('missing status -> missing_number', noStatus.code === 'missing_number');
  const bad = await setStatus(db, 'MFLY-UMR-2026-0001', 'Whatever');
  check('bad status -> invalid_status', bad.code === 'invalid_status');
  check('bad status names the field', bad.field === 'status');
  const unknown = await setStatus(db, 'MFLY-UMR-2026-0999', 'Confirmed');
  check('unknown quotation -> quotation_not_found',
    unknown.code === 'quotation_not_found');
  check('no booking counter touched',
    !db.store.has('counters/booking-2026'));
}

// ── 2. Non-confirmed status ─────────────────────────────────────────────
console.log('── 2. status -> Sent: no booking ──');
{
  const db = memDb();
  const no = await saveQuotation(db);
  const out = await setStatus(db, no, 'Sent');
  check('job done', out.status === 'done', JSON.stringify(out));
  check('result status Sent', out.result.status === 'Sent');
  check('no bookingNo in result', !('bookingNo' in out.result));
  const doc = db.store.get(`quotations/${no}`);
  check('summary status updated', doc.status === 'Sent');
  check('payload status updated (no drift)', doc.quotation.status === 'Sent');
  check('no booking doc',
    ![...db.store.keys()].some((k) => k.startsWith('quotationBookings/')));
  check('STATUS audit', auditActions(db).includes('STATUS'));
  check('no BOOKING audit', !auditActions(db).includes('BOOKING'));
}

// ── 3. Confirmed creates the booking ────────────────────────────────────
console.log('── 3. status -> Confirmed: booking in the same transaction ──');
{
  const db = memDb();
  const no = await saveQuotation(db);
  const out = await setStatus(db, no, 'Confirmed');
  check('job done', out.status === 'done', JSON.stringify(out));
  check('bookingNo MFLY-BKG-2026-0001',
    out.result.bookingNo === 'MFLY-BKG-2026-0001', out.result.bookingNo);
  const b = db.store.get('quotationBookings/MFLY-BKG-2026-0001');
  check('booking doc written', !!b);
  check('booking links the quotation', b.quotationNo === no);
  check('booking status Confirmed', b.status === 'Confirmed');
  check('booking payment word Pending', b.paymentStatus === 'Pending');
  check('booking customer', b.customer === 'TEST Customer');
  check('booking totalPax 3', b.totalPax === 3);
  check('booking dates', b.takeOff === '2026-12-01' &&
    b.returnDate === '2026-12-15');
  check('booking counter n=1', db.store.get('counters/booking-2026').n === 1);
  const q = db.store.get(`quotations/${no}`);
  check('quotation stamped with bookingNo',
    q.bookingNo === 'MFLY-BKG-2026-0001');
  check('quotation status Confirmed', q.status === 'Confirmed');
  // Services explosion: 1 hotel + 1 visa + 1 transport, money-free.
  check('3 services exploded', b.services.length === 3);
  const hotel = b.services.find((s) => s.category === 'HOTEL');
  check('hotel service', !!hotel && hotel.service === 'TEST Hotel');
  check('hotel nights derived (7)', hotel.nights === 7);
  check('hotel stars/distance carried',
    hotel.stars === '5' && hotel.distance === '300');
  check('service numbers sequential (sheet base() order)',
    b.services.map((s) => s.serviceNo).join(',') === '1,2,3');
  const visa = b.services.find((s) => s.category === 'VISA');
  check('visa service', !!visa && visa.service === 'Umrah Visa' &&
    visa.passengerCategory === 'Adult');
  check('confirmationDate stamped at create', !!b.confirmationDate);
  check('voucherStatus starts Not issued (sheet default)',
    b.voucherStatus === 'Not issued');
  const flat = JSON.stringify(b);
  check('NO money keys anywhere on the booking',
    !/"rateSar"|"rate"|"currency"|"basis"|"extraBedRatePerNightSar"/
      .test(flat));
  check('STATUS audit', auditActions(db).includes('STATUS'));
  check('BOOKING audit', auditActions(db).includes('BOOKING'));
  // The bookings read action sees it in the Dart shape.
  const list = await runNativeQuotationAction({
    db, action: 'quotationBookings', now: NOW, params: {},
  });
  check('bookings list shows it',
    list.result.bookings.length === 1 &&
    list.result.bookings[0].number === 'MFLY-BKG-2026-0001');
}

// ── 4. Refresh on a later confirmed status ──────────────────────────────
console.log('── 4. status -> Partially Paid: same booking refreshed ──');
{
  const db = memDb();
  const no = await saveQuotation(db);
  await setStatus(db, no, 'Confirmed');
  const createdAt = db.store.get('quotationBookings/MFLY-BKG-2026-0001')
    .createdAt;
  const out = await setStatus(db, no, 'Partially Paid');
  check('same bookingNo', out.result.bookingNo === 'MFLY-BKG-2026-0001');
  check('counter still 1 (no second issue)',
    db.store.get('counters/booking-2026').n === 1);
  const b = db.store.get('quotationBookings/MFLY-BKG-2026-0001');
  check('booking status refreshed', b.status === 'Partially Paid');
  check('payment word Partially Paid', b.paymentStatus === 'Partially Paid');
  check('createdAt preserved', b.createdAt === createdAt);
  const paid = await setStatus(db, no, 'Fully Paid');
  check('Fully Paid -> payment word Paid',
    db.store.get('quotationBookings/MFLY-BKG-2026-0001')
      .paymentStatus === 'Paid');
  check('still one booking',
    [...db.store.keys()].filter((k) => k.startsWith('quotationBookings/'))
      .length === 1);
}

// ── 5. Refresh preserves manual fields ──────────────────────────────────
console.log('── 5. refresh preserves confirmationNo + referenceNo ──');
{
  const db = memDb();
  const no = await saveQuotation(db);
  await setStatus(db, no, 'Confirmed');
  const ref = db.collection('quotationBookings').doc('MFLY-BKG-2026-0001');
  const before = (await ref.get()).data();
  before.services[0].confirmationNo = 'HTL-CONF-TEST-1';
  await ref.set({ services: before.services, referenceNo: 'SUP-REF-TEST' },
    { merge: true });
  await setStatus(db, no, 'Partially Paid');
  const after = db.store.get('quotationBookings/MFLY-BKG-2026-0001');
  check('confirmationNo kept across refresh',
    after.services[0].confirmationNo === 'HTL-CONF-TEST-1');
  check('referenceNo kept across refresh',
    after.referenceNo === 'SUP-REF-TEST');
}

// ── 6. Cancelled/Expired marks the booking ──────────────────────────────
console.log('── 6. status -> Cancelled/Expired: booking marked ──');
{
  const db = memDb();
  const no = await saveQuotation(db);
  await setStatus(db, no, 'Confirmed');
  const out = await setStatus(db, no, 'Cancelled');
  check('job done', out.status === 'done');
  check('no bookingNo in result (sheet contract)',
    !('bookingNo' in out.result));
  check('booking marked Cancelled',
    db.store.get('quotationBookings/MFLY-BKG-2026-0001').status ===
      'Cancelled');
  check('quotation status Cancelled',
    db.store.get(`quotations/${no}`).status === 'Cancelled');
  check('voucherStatus Not issued (no voucher yet, bkSyncFromDb_ 738)',
    db.store.get('quotationBookings/MFLY-BKG-2026-0001').voucherStatus ===
      'Not issued');
  // Cancel AFTER a voucher was issued: reissue prints CANCELLED.
  const db3 = memDb();
  const no3 = await saveQuotation(db3);
  await setStatus(db3, no3, 'Confirmed');
  await issueVoucher(db3, no3, 'FULL');
  await setStatus(db3, no3, 'Cancelled');
  check('cancel after voucher: voucherStatus reissue rule',
    db3.store.get('quotationBookings/MFLY-BKG-2026-0001').voucherStatus ===
      'Cancelled — reissue prints CANCELLED');
  const reissue = await issueVoucher(db3, no3, 'FULL');
  check('reissue on cancelled booking stamps CANCELLED',
    db3.store.get(`voucherLog/${reissue.result.voucherNo}`).stamp ===
      'CANCELLED');
  // Expired marks the booking too (bkSyncFromDb_ doc: Cancelled /
  // Expired -> mark the existing booking, never create).
  const db4 = memDb();
  const no4 = await saveQuotation(db4);
  await setStatus(db4, no4, 'Confirmed');
  await setStatus(db4, no4, 'Expired');
  check('Expired marks the booking Expired',
    db4.store.get('quotationBookings/MFLY-BKG-2026-0001').status ===
      'Expired');
  // Cancel with no booking at all: honest no-op on the booking side.
  const db2 = memDb();
  const no2 = await saveQuotation(db2);
  const out2 = await setStatus(db2, no2, 'Cancelled');
  check('cancel without booking still done', out2.status === 'done');
  check('no booking created by cancel',
    ![...db2.store.keys()].some((k) => k.startsWith('quotationBookings/')));
}

// ── 7. Un-confirm mirrors the status (bkSyncFromDb_) ─────────────────────
console.log('── 7. status -> Draft after Confirmed: booking mirrors ──');
{
  const db = memDb();
  const no = await saveQuotation(db);
  await setStatus(db, no, 'Confirmed');
  const ref = db.collection('quotationBookings').doc('MFLY-BKG-2026-0001');
  const before = (await ref.get()).data();
  before.services[0].confirmationNo = 'HTL-CONF-TEST-7';
  await ref.set({ services: before.services, referenceNo: 'SUP-REF-7' },
    { merge: true });
  const out = await setStatus(db, no, 'Draft');
  check('job done', out.status === 'done');
  check('no bookingNo in result (not confirmed-family)',
    !('bookingNo' in out.result));
  const after = db.store.get('quotationBookings/MFLY-BKG-2026-0001');
  check('booking status mirrors Draft (bkSyncFromDb_ refresh)',
    after.status === 'Draft');
  check('manual fields survive the mirror refresh',
    after.referenceNo === 'SUP-REF-7' &&
    after.services[0].confirmationNo === 'HTL-CONF-TEST-7');
  check('booking not deleted', !!after);
}

// ── 8. Concurrent confirms ──────────────────────────────────────────────
console.log('── 8. concurrent confirms mint unique booking numbers ──');
{
  const db = memDb();
  const nos = [];
  for (let i = 0; i < 5; i++) nos.push(await saveQuotation(db));
  const outs = await Promise.all(nos.map((n) => setStatus(db, n, 'Confirmed')));
  const bkgs = outs.map((o) => o.result.bookingNo);
  check('5 unique booking numbers', new Set(bkgs).size === 5, bkgs.join(','));
  check('booking counter at 5', db.store.get('counters/booking-2026').n === 5);
}

// ── 9. Voucher validation ───────────────────────────────────────────────
console.log('── 9. voucher validation ──');
{
  const db = memDb();
  const missing = await runNativeQuotationAction({
    db, action: 'quotationVoucher', now: NOW, params: { scope: 'FULL' },
  });
  check('missing number -> missing_number',
    missing.code === 'missing_number');
  const no = await saveQuotation(db);
  const badScope = await issueVoucher(db, no, 'EVERYTHING');
  check('bad scope -> invalid_scope', badScope.code === 'invalid_scope');
  check('all 7 scopes known', VOUCHER_SCOPES.length === 7);
  const unknown = await issueVoucher(db, 'MFLY-UMR-2026-0999');
  check('unknown quotation -> quotation_not_found',
    unknown.code === 'quotation_not_found');
  check('no voucher counter touched',
    !db.store.has('counters/voucher-2026'));
}

// ── 10. Voucher FULL success ────────────────────────────────────────────
console.log('── 10. voucher FULL: number + log + booking fields ──');
{
  const db = memDb();
  const no = await saveQuotation(db);
  await setStatus(db, no, 'Confirmed');
  const out = await issueVoucher(db, no, 'FULL');
  check('job done', out.status === 'done', JSON.stringify(out));
  check('voucherNo MFLY-VCH-2026-0001',
    out.result.voucherNo === 'MFLY-VCH-2026-0001', out.result.voucherNo);
  check('scope echoed', out.result.scope === 'FULL');
  check('no pdfUrl (renderer BLOCKED — honest absence)',
    !('pdfUrl' in out.result));
  const log = db.store.get('voucherLog/MFLY-VCH-2026-0001');
  check('voucherLog doc written', !!log);
  check('log links quotation + booking',
    log.quotationNo === no && log.bookingNo === 'MFLY-BKG-2026-0001');
  check('log scope FULL', log.scope === 'FULL');
  check('log layout Plain (owner decision 6)', log.layout === 'Plain');
  check('log stamp APPROVED', log.stamp === 'APPROVED');
  check('log status Valid (sheet log word, bkIssueVoucher_ 1444)',
    log.status === 'Valid');
  check('log document = FULL umrah title (bkVoucherViewModel_ 1332)',
    log.document === 'UMRAH PACKAGE VOUCHER' &&
    log.viewModel.title === 'UMRAH PACKAGE VOUCHER');
  check('frozen view-model stamped with the real number',
    log.viewModel.voucherNo === 'MFLY-VCH-2026-0001');
  check('view-model carries all 3 services',
    log.viewModel.services.length === 3);
  check('view-model has NO money keys',
    !/"rateSar"|"rate"|"currency"|"basis"|"paymentStatus"|"notes"/
      .test(JSON.stringify(log.viewModel)));
  // BK_VOUCHER_FIELDS parity (V-29): the allow-listed booking fields
  // ride the model; Payment Status + Notes never do.
  const vm = log.viewModel;
  check('vm carries BK_VOUCHER_FIELDS booking set',
    vm.bookingStatus === 'Confirmed' && !!vm.confirmationDate &&
    vm.customerPhone === '0300-0000000' && 'passengerNames' in vm &&
    'specialInstructions' in vm && vm.preparedBy === 'Tester' &&
    vm.voucherCount === 0 && vm.hotelNames === 'TEST Hotel' &&
    vm.city === 'Makkah' && vm.roomType === 'Double' && vm.rooms === 1 &&
    vm.checkInDate === '2026-12-01' && vm.checkOutDate === '2026-12-08' &&
    vm.nights === 7, JSON.stringify(vm).slice(0, 300));
  check('vm services carry BK_VOUCHER_SVC_FIELDS',
    vm.services[0].serviceNo === 1 && vm.services[0].stars === '5' &&
    vm.services[0].distance === '300' && 'package' in vm.services[0] &&
    'confirmationNo' in vm.services[0]);
  check('voucher counter n=1', db.store.get('counters/voucher-2026').n === 1);
  const b = db.store.get('quotationBookings/MFLY-BKG-2026-0001');
  check('booking lastVoucherNo updated',
    b.lastVoucherNo === 'MFLY-VCH-2026-0001');
  check('booking voucherCount 1', b.voucherCount === 1);
  check('booking voucherStatus sheet composition (bkIssueVoucher_ 1447)',
    b.voucherStatus === 'Issued · FULL · Plain', b.voucherStatus);
  check('VOUCHER audit', auditActions(db).includes('VOUCHER'));
}

// ── 11. Scope filter ────────────────────────────────────────────────────
console.log('── 11. voucher scope filter ──');
{
  const db = memDb();
  const no = await saveQuotation(db);
  await setStatus(db, no, 'Confirmed');
  const hotel = await issueVoucher(db, no, 'HOTEL');
  const hLog = db.store.get(`voucherLog/${hotel.result.voucherNo}`);
  check('HOTEL scope: 1 service', hLog.viewModel.services.length === 1);
  check('HOTEL scope: the hotel',
    hLog.viewModel.services[0].category === 'HOTEL');
  const visa = await issueVoucher(db, no, 'VISA');
  const vLog = db.store.get(`voucherLog/${visa.result.voucherNo}`);
  check('VISA scope: 1 service (the visa)',
    vLog.viewModel.services.length === 1 &&
    vLog.viewModel.services[0].category === 'VISA');
  const transport = await issueVoucher(db, no, 'TRANSPORT');
  const tLog = db.store.get(`voucherLog/${transport.result.voucherNo}`);
  check('TRANSPORT scope: 1 service (the transfer)',
    tLog.viewModel.services.length === 1 &&
    tLog.viewModel.services[0].category === 'TRANSPORT');
}

// ── 12. Refusal — financial word ────────────────────────────────────────
console.log('── 12. voucher refusal: financial wording, no number consumed ──');
{
  const db = memDb();
  const no = await saveQuotation(db, {
    customer: {
      name: 'TEST Total Travels', contact: '0300-0000000', whatsapp: '',
      email: '', nationality: '', city: 'Lahore',
    },
  });
  await setStatus(db, no, 'Confirmed');
  const out = await issueVoucher(db, no, 'FULL');
  check('job failed', out.status === 'failed');
  check('code voucher_refused', out.code === 'voucher_refused');
  check('refusal message shape (sheet wording + path)',
    /^Voucher refused — financial wording found in vm\.customer → "TEST Total Travels"\./.test(out.error),
    out.error);
  check('NO voucher number consumed',
    !db.store.has('counters/voucher-2026'));
  check('no voucherLog doc',
    ![...db.store.keys()].some((k) => k.startsWith('voucherLog/')));
  check('booking voucherCount still 0',
    db.store.get('quotationBookings/MFLY-BKG-2026-0001').voucherCount === 0);
}

// ── 13. Refusal — currency+amount; clean control ────────────────────────
console.log('── 13. voucher refusal: currency+amount; clean text passes ──');
{
  const db = memDb();
  const no = await saveQuotation(db, {
    lines: {
      hotels: [{
        city: 'Makkah', hotel: 'TEST Hotel', stars: '5',
        metersFromHaram: 300, roomType: 'Double', rooms: 1, pax: 3,
        checkIn: '2026-12-01', checkOut: '2026-12-08', rateSar: 100,
        basis: 'Per Room', extraBeds: 0, extraBedRatePerNightSar: 0,
      }],
      visas: [], transport: [],
      services: [{
        service: 'Extra night at SAR 500', route: '', details: '',
        travelClass: '', type: '', date: '2026-12-09',
        basis: 'Per Person', qty: 1, rate: 500, currency: 'SAR',
        category: 'Service',
      }],
    },
  });
  await setStatus(db, no, 'Confirmed'); // a booking must exist (1408)
  const out = await issueVoucher(db, no, 'FULL');
  check('currency+amount refused', out.code === 'voucher_refused',
    JSON.stringify(out));
  check('no number consumed', !db.store.has('counters/voucher-2026'));

  const db2 = memDb();
  const no2 = await saveQuotation(db2, {
    lines: {
      hotels: [{
        city: 'Makkah', hotel: 'TEST Hotel 5 Star', stars: '5',
        metersFromHaram: 300, roomType: 'Double', rooms: 1, pax: 3,
        checkIn: '2026-12-01', checkOut: '2026-12-08', rateSar: 100,
        basis: 'Per Room', extraBeds: 0, extraBedRatePerNightSar: 0,
      }],
      visas: [], transport: [], services: [],
    },
  });
  await setStatus(db2, no2, 'Confirmed');
  const clean = await issueVoucher(db2, no2, 'FULL');
  check('bare numbers / "5 Star" do NOT refuse (no false positive)',
    clean.status === 'done', JSON.stringify(clean));
}

// ── 14. Voucher refusals (bkIssueVoucher_ / bkVoucherViewModel_) ─────────
console.log('── 14. voucher refusals: no booking / stamp / empty scope ──');
{
  // (a) No booking exists -> refused before numbering (1408).
  const db = memDb();
  const no = await saveQuotation(db); // still Draft — no booking
  const out = await issueVoucher(db, no, 'FULL');
  check('no booking -> booking_not_found',
    out.status === 'failed' && out.code === 'booking_not_found',
    JSON.stringify(out));
  check('no-booking message (sheet wording)',
    out.error === `No booking found for "${no}".`, out.error);
  check('no number consumed (no booking)',
    !db.store.has('counters/voucher-2026'));

  // (b) Booking exists but its status is not printable (stamp null,
  // bkStampFor_ 1309 -> throw 1321): mirror the booking back to
  // Draft, then try to issue.
  const db2 = memDb();
  const no2 = await saveQuotation(db2);
  await setStatus(db2, no2, 'Confirmed');
  await setStatus(db2, no2, 'Draft');
  const out2 = await issueVoucher(db2, no2, 'FULL');
  check('Draft booking -> voucher_refused (stamp null)',
    out2.code === 'voucher_refused', JSON.stringify(out2));
  check('stamp refusal message (sheet wording)',
    out2.error === 'Booking MFLY-BKG-2026-0001 is "Draft" — vouchers ' +
      'are issued for confirmed bookings only (a cancelled booking ' +
      'prints a CANCELLED voucher).', out2.error);
  check('no number consumed (stamp)', !db2.store.has('counters/voucher-2026'));

  // (c) Empty scope (1322): the standard fixture has no FLIGHT line.
  const db3 = memDb();
  const no3 = await saveQuotation(db3);
  await setStatus(db3, no3, 'Confirmed');
  const out3 = await issueVoucher(db3, no3, 'FLIGHT');
  check('empty scope -> voucher_refused',
    out3.code === 'voucher_refused', JSON.stringify(out3));
  check('empty-scope message (sheet wording)',
    out3.error === 'Booking MFLY-BKG-2026-0001 has no flight service ' +
      'to print.', out3.error);
  check('no number consumed (empty scope)',
    !db3.store.has('counters/voucher-2026'));
  check('no voucherLog doc after refusals',
    ![...db3.store.keys()].some((k) => k.startsWith('voucherLog/')));
}

// ── 15. Second voucher ──────────────────────────────────────────────────
console.log('── 15. second voucher: sequential, count increments ──');
{
  const db = memDb();
  const no = await saveQuotation(db);
  await setStatus(db, no, 'Confirmed');
  const first = await issueVoucher(db, no, 'FULL');
  const second = await issueVoucher(db, no, 'HOTEL');
  check('numbers sequential',
    first.result.voucherNo === 'MFLY-VCH-2026-0001' &&
    second.result.voucherNo === 'MFLY-VCH-2026-0002');
  const b = db.store.get('quotationBookings/MFLY-BKG-2026-0001');
  check('voucherCount 2', b.voucherCount === 2);
  check('lastVoucherNo is the second',
    b.lastVoucherNo === 'MFLY-VCH-2026-0002');
  check('voucherStatus sheet composition (Re-issued, 1447)',
    b.voucherStatus === 'Re-issued · HOTEL · Plain', b.voucherStatus);
}

// ── 16. Scanner units ───────────────────────────────────────────────────
console.log('── 16. money-leak scanner units ──');
{
  check('clean model -> null',
    voucherMoneyLeak({ a: 'Makkah', b: [{ c: 'Double room' }] }) === null);
  check('nested word found with full path (sheet hit shape)',
    (voucherMoneyLeak({ x: { notes: 'balance due' } }) || {}).field ===
      'vm.x.notes');
  check('array item found with indexed path',
    (voucherMoneyLeak({ services: [{ service: 'ok' },
      { service: 'invoice attached' }] }) || {}).field ===
      'vm.services[1].service');
  check('whole-word: "corporate" does not trip "rate"',
    voucherMoneyLeak({ name: 'Corporate Travel Desk' }) === null);
  check('whole-word: "Rate" trips (case-insensitive)',
    voucherMoneyLeak({ name: 'Special Rate Hotel' }) !== null);
  check('currency after amount trips ("500 SAR")',
    voucherMoneyLeak({ d: 'only 500 SAR' }) !== null);
  check('currency before amount trips ("Rs 1,000")',
    voucherMoneyLeak({ d: 'Rs 1,000' }) !== null);
  check('bare currency word alone does not trip (amount required)',
    voucherMoneyLeak({ d: 'SAR zone' }) === null);
  check('numbers are not scanned (counts stay legal)',
    voucherMoneyLeak({ pax: 3, rooms: 2, nights: 7 }) === null);
  // Verbatim bkMoneyLeak_ (Bookings.gs 1293) specifics:
  check('full word list: tariff/subtotal/unpaid/charges/pricing trip',
    voucherMoneyLeak({ d: 'tariff sheet' }) !== null &&
    voucherMoneyLeak({ d: 'subtotal row' }) !== null &&
    voucherMoneyLeak({ d: 'unpaid balance' }) !== null &&
    voucherMoneyLeak({ d: 'extra charges' }) !== null &&
    voucherMoneyLeak({ d: 'pricing desk' }) !== null &&
    voucherMoneyLeak({ d: 'payments received' }) !== null);
  check('rupee sign quirk (sheet regex verbatim): leading ₨ does NOT trip',
    voucherMoneyLeak({ d: '₨500' }) === null &&
    voucherMoneyLeak({ d: 'x₨500' }) !== null);
  check('Rs. with dot trips ("Rs. 500")',
    voucherMoneyLeak({ d: 'Rs. 500' }) !== null);
  check('amount before Rs does NOT trip (sheet after-pattern excludes Rs)',
    voucherMoneyLeak({ d: '500 Rs' }) === null);
  check('no space needed ("SAR500" / "500SAR")',
    voucherMoneyLeak({ d: 'SAR500' }) !== null &&
    voucherMoneyLeak({ d: '500SAR' }) !== null);
  check('decimal amount trips ("1,000.50 SAR")',
    voucherMoneyLeak({ d: '1,000.50 SAR' }) !== null);
  check('match carries the offending text (60-char slice)',
    (voucherMoneyLeak({ d: 'only 500 SAR' }) || {}).match ===
      'only 500 SAR');
  check('paymentWordFor = bkPaymentWord_ verbatim (341–346)',
    paymentWordFor('Confirmed', 0, 100) === 'Pending' &&
    paymentWordFor('Partially Paid', 0, 100) === 'Partially Paid' &&
    paymentWordFor('Fully Paid', 0, 100) === 'Paid' &&
    paymentWordFor('Confirmed', 50, 50) === 'Partially Paid' &&
    paymentWordFor('Confirmed', 100, 0) === 'Paid' &&
    paymentWordFor('Closed', 100, 0) === 'Paid' &&
    paymentWordFor('Closed', 0, 0) === 'Pending' &&
    paymentWordFor('Paid Closed', 0, 0) === 'Pending' &&
    paymentWordFor('Cancelled', 100, 0) === 'Paid');
  check('nightsBetween derives 7',
    nightsBetween('2026-12-01', '2026-12-08') === 7);
  check('nightsBetween missing date -> null',
    nightsBetween('', '2026-12-08') === null);
  const exploded = explodeServices(testQuotation());
  check('explodeServices: no money keys',
    !/"rateSar"|"rate"|"currency"|"basis"/.test(JSON.stringify(exploded)));
  check('explodeServices: sheet category vocabulary + serviceNo',
    exploded.map((s) => `${s.serviceNo}:${s.category}`).join(',') ===
      '1:HOTEL,2:VISA,3:TRANSPORT');
}

// ── 17. Refresh keep() semantics + agent rules (bkBuildBooking_) ────────
console.log('── 17. keep() preservation + agent rules ──');
{
  const db = memDb();
  const no = await saveQuotation(db, {
    clientType: 'B2B',
    agent: { name: 'TEST Agency', id: 'AGT-9', code: 'AG-0009' },
    customer: {
      name: 'TEST Traveller', contact: '0300-0000000',
      whatsapp: '0300-1111111', email: 't@example.com',
      nationality: '', city: 'Lahore',
    },
  });
  await setStatus(db, no, 'Confirmed');
  const b1 = db.store.get('quotationBookings/MFLY-BKG-2026-0001');
  check('B2B agent name from the quotation agent (v3.7 rule)',
    b1.agentName === 'TEST Agency');
  check('B2B agent id/code carried',
    b1.agentId === 'AGT-9' && b1.agentCode === 'AG-0009');
  // Operator edits on the booking survive a refresh (keep()).
  const ref = db.collection('quotationBookings').doc('MFLY-BKG-2026-0001');
  await ref.set({
    customerWhatsApp: '0321-9999999', customerEmail: 'ops@example.com',
    passengerNames: 'TEST Traveller, TEST Two',
    specialInstructions: 'Late check-in',
  }, { merge: true });
  await setStatus(db, no, 'Partially Paid');
  const b2 = db.store.get('quotationBookings/MFLY-BKG-2026-0001');
  check('operator WhatsApp/Email survive refresh (keep)',
    b2.customerWhatsApp === '0321-9999999' &&
    b2.customerEmail === 'ops@example.com');
  check('passenger names + instructions survive refresh (keep)',
    b2.passengerNames === 'TEST Traveller, TEST Two' &&
    b2.specialInstructions === 'Late check-in');
  check('confirmationDate survives refresh (keep)',
    b2.confirmationDate === b1.confirmationDate);
  // B2C carries no agent (sheet blanks the agent columns).
  const db2 = memDb();
  const no2 = await saveQuotation(db2);
  await setStatus(db2, no2, 'Confirmed');
  const b3 = db2.store.get('quotationBookings/MFLY-BKG-2026-0001');
  check('B2C agent fields blank',
    b3.agentName === '' && b3.agentId === '' && b3.agentCode === '');
}

// ── 18. BOOKING audit only on create / status change ────────────────────
console.log('── 18. BOOKING audit discipline (bkSyncFromDb_ 740) ──');
{
  const db = memDb();
  const no = await saveQuotation(db);
  await setStatus(db, no, 'Confirmed');
  await setStatus(db, no, 'Confirmed'); // same status refresh
  const bookingAudits = auditActions(db).filter((a) => a === 'BOOKING');
  check('one BOOKING audit after create + same-status refresh',
    bookingAudits.length === 1, bookingAudits.join(','));
  await setStatus(db, no, 'Partially Paid'); // status change
  check('second BOOKING audit on booking-status change',
    auditActions(db).filter((a) => a === 'BOOKING').length === 2);
}

// ── 19. RUN3 closures (GS-PULL-RUN3, 2026-11-28) ────────────────────────
console.log('── 19. RUN3: families, payment word, client type, parts, agent ──');
{
  // BK_CONFIRMED / BK_CANCELLED verbatim (Bookings.gs 83–84).
  check('BK_CONFIRMED verbatim',
    BK_CONFIRMED.join('|') ===
      'Confirmed|Partially Paid|Fully Paid|Closed');
  check('BK_CANCELLED verbatim',
    BK_CANCELLED.join('|') === 'Cancelled|Expired|Rejected');
  check('bkIsConfirmed/bkIsCancelled exact-word semantics',
    bkIsConfirmed('Closed') && !bkIsConfirmed('Paid Closed') &&
    !bkIsConfirmed('Draft') && bkIsCancelled('Expired') &&
    !bkIsCancelled('Confirmed'));
  check('BK_SCOPE_CATS/TITLES verbatim',
    BK_SCOPE_CATS.FULL.join(',') ===
      'HOTEL,VISA,TRANSPORT,ZIYARAT,FLIGHT,TOUR,OTHER' &&
    BK_SCOPE_TITLES.HOTEL === 'HOTEL ACCOMMODATION VOUCHER' &&
    BK_SCOPE_TITLES.VISA === 'VISA CONFIRMATION VOUCHER');

  // 'Closed' creates (BK_CONFIRMED); the gateway result carries no
  // bookingNo for it (channel lookup set excludes 'Closed') — the
  // live sheet + channel behave exactly so.
  const db = memDb();
  const no = await saveQuotation(db);
  const closed = await setStatus(db, no, 'Closed');
  check("'Closed' creates a booking (BK_CONFIRMED)",
    !!db.store.get('quotationBookings/MFLY-BKG-2026-0001'));
  check("'Closed' result carries no bookingNo (channel contract)",
    !('bookingNo' in closed.result));
  // 'Paid Closed' mirrors onto the existing booking and the result
  // DOES carry bookingNo (channel set) — but a voucher on it is
  // refused (bkStampFor_ null: not in BK_CONFIRMED/BK_CANCELLED).
  const pc = await setStatus(db, no, 'Paid Closed');
  check("'Paid Closed' mirrors the booking status",
    db.store.get('quotationBookings/MFLY-BKG-2026-0001').status ===
      'Paid Closed');
  check("'Paid Closed' result carries bookingNo (channel contract)",
    pc.result.bookingNo === 'MFLY-BKG-2026-0001');
  const pcVoucher = await issueVoucher(db, no, 'FULL');
  check("'Paid Closed' voucher refused (stamp null, sheet quirk)",
    pcVoucher.code === 'voucher_refused', JSON.stringify(pcVoucher));
  // 'Paid Closed' on a fresh quotation creates NOTHING (sheet rule).
  const dbPc = memDb();
  const noPc = await saveQuotation(dbPc);
  await setStatus(dbPc, noPc, 'Paid Closed');
  check("'Paid Closed' alone creates no booking (BK_CONFIRMED)",
    ![...dbPc.store.keys()].some((k) => k.startsWith('quotationBookings/')));

  // bkPaymentWord_ from amounts, end-to-end: Confirmed + partial
  // money -> 'Partially Paid'; Confirmed + full money -> 'Paid'.
  const dbPay = memDb();
  const noPay = await saveQuotation(dbPay, {
    pricing: { roe: 77, discountType: 'None', discountValue: 0,
      netTotalPkr: 100000 },
    payments: [{ date: '2026-11-26', method: 'Bank', reference: 'T1',
      amountPkr: 40000 }],
  });
  await setStatus(dbPay, noPay, 'Confirmed');
  check('Confirmed + partial payment -> word Partially Paid',
    dbPay.store.get('quotationBookings/MFLY-BKG-2026-0001')
      .paymentStatus === 'Partially Paid');
  const dbFull = memDb();
  const noFull = await saveQuotation(dbFull, {
    pricing: { roe: 77, discountType: 'None', discountValue: 0,
      netTotalPkr: 100000 },
    payments: [{ date: '2026-11-26', method: 'Bank', reference: 'T2',
      amountPkr: 100000 }],
  });
  await setStatus(dbFull, noFull, 'Confirmed');
  check('Confirmed + full payment -> word Paid (remaining 0)',
    dbFull.store.get('quotationBookings/MFLY-BKG-2026-0001')
      .paymentStatus === 'Paid');

  // bkClientType_ (328): payload wins, uppercased, validated,
  // 'B2C' default (documented assumption).
  check('clientTypeOf: payload uppercased',
    clientTypeOf({ quotation: { clientType: 'b2b' } }) === 'B2B');
  check('clientTypeOf: unknown -> B2C default',
    clientTypeOf({ quotation: { clientType: 'XYZ' } }) === 'B2C');
  check('clientTypeOf: payload wins over top level',
    clientTypeOf({ clientType: 'B2C',
      quotation: { clientType: 'B2B' } }) === 'B2B');
  check('clientTypeOf: top-level fallback',
    clientTypeOf({ clientType: 'B2B', quotation: {} }) === 'B2B');

  // bkParts_: blank lines dropped; transport/services regrouped in
  // sheet emission order; unknown category -> array default.
  const parts = explodeServices({
    lines: {
      hotels: [
        { hotel: '', city: 'Makkah' },
        { hotel: 'TEST Hotel', city: 'Makkah', checkIn: '2026-12-01',
          checkOut: '2026-12-03' },
      ],
      visas: [{ visaType: '' }, { visaType: 'Umrah Visa', pax: 2 }],
      transport: [
        { service: 'Ziyarat Tour', category: 'Ziyarat', qty: 2 },
        { service: 'Airport Transfer', category: 'Transport', qty: 1 },
        { service: '', category: 'Transport', qty: 1 },
        { service: 'Bus Charter', category: 'Bus', qty: 1 },
      ],
      services: [
        { service: 'Flight Ticket', category: 'Flight', qty: 2 },
        { service: 'Guide', category: 'Other', qty: 1 },
      ],
    },
  });
  check('bkParts_: blank lines dropped (7 of 10 kept)',
    parts.length === 7, JSON.stringify(parts.map((p) => p.service)));
  check('bkParts_: sheet emission order + serviceNo',
    parts.map((p) => `${p.serviceNo}:${p.category}`).join(',') ===
      '1:HOTEL,2:VISA,3:TRANSPORT,4:TRANSPORT,5:ZIYARAT,6:FLIGHT,7:OTHER',
    parts.map((p) => `${p.serviceNo}:${p.category}`).join(','));

  // bkAgentFor_ read-side: code match, then name match, against the
  // migrated agents collection; payload id as the fallback.
  const seedAgent = async (dbx) => {
    await dbx.collection('agents').doc('AG-0009').set({
      code: 'AG-0009', agencyName: 'TEST Agency',
      registerRows: [{ agentId: 'AGT-0007', agentName: 'TEST Agency' }],
      source: 'migrated',
    });
  };
  const dbA = memDb();
  await seedAgent(dbA);
  const noA = await saveQuotation(dbA, {
    clientType: 'B2B',
    agent: { name: 'TEST Agency', code: 'AG-0009' },
  });
  await setStatus(dbA, noA, 'Confirmed');
  check('agent code match resolves the register id (bkAgentFor_ 655)',
    dbA.store.get('quotationBookings/MFLY-BKG-2026-0001').agentId ===
      'AGT-0007');
  const dbB = memDb();
  await seedAgent(dbB);
  const noB = await saveQuotation(dbB, {
    clientType: 'B2B',
    agent: { name: 'test agency' },
  });
  await setStatus(dbB, noB, 'Confirmed');
  check('agent name match (case-insensitive, 657) resolves the id',
    dbB.store.get('quotationBookings/MFLY-BKG-2026-0001').agentId ===
      'AGT-0007');
  const dbC = memDb();
  await seedAgent(dbC);
  const noC = await saveQuotation(dbC, {
    clientType: 'B2B',
    agent: { name: 'Other Agency', id: 'AGT-9', code: 'AG-9999' },
  });
  await setStatus(dbC, noC, 'Confirmed');
  check('no register match -> payload id rides verbatim',
    dbC.store.get('quotationBookings/MFLY-BKG-2026-0001').agentId ===
      'AGT-9');

  // Voucher titles (1332): scoped + FULL non-umrah.
  const dbT = memDb();
  const noT = await saveQuotation(dbT);
  await setStatus(dbT, noT, 'Confirmed');
  const hotelV = await issueVoucher(dbT, noT, 'HOTEL');
  check('HOTEL scope title (BK_SCOPE_TITLES)',
    dbT.store.get(`voucherLog/${hotelV.result.voucherNo}`).document ===
      'HOTEL ACCOMMODATION VOUCHER');
  const dbS = memDb();
  const noS = await saveQuotation(dbS, {
    typeCode: 'TKT',
    lines: {
      hotels: [{
        city: 'Lahore', hotel: 'TEST Hotel', stars: '5',
        metersFromHaram: 0, roomType: 'Double', rooms: 1, pax: 2,
        checkIn: '2026-12-01', checkOut: '2026-12-03', rateSar: 100,
        basis: 'Per Room', extraBeds: 0, extraBedRatePerNightSar: 0,
      }],
      visas: [], transport: [], services: [],
    },
  });
  await setStatus(dbS, noS, 'Confirmed');
  const svcV = await issueVoucher(dbS, noS, 'FULL');
  check('FULL non-umrah title = SERVICE VOUCHER',
    dbS.store.get(`voucherLog/${svcV.result.voucherNo}`).document ===
      'SERVICE VOUCHER');
  // Cancelled reissue: log status word + booking voucherStatus.
  const dbX = memDb();
  const noX = await saveQuotation(dbX);
  await setStatus(dbX, noX, 'Confirmed');
  await issueVoucher(dbX, noX, 'FULL');
  await setStatus(dbX, noX, 'Cancelled');
  const reX = await issueVoucher(dbX, noX, 'FULL');
  const logX = dbX.store.get(`voucherLog/${reX.result.voucherNo}`);
  check('cancelled reissue: log status Cancelled (1444)',
    logX.status === 'Cancelled' && logX.stamp === 'CANCELLED');
  check('cancelled reissue: booking voucherStatus (1447)',
    dbX.store.get('quotationBookings/MFLY-BKG-2026-0001')
      .voucherStatus === 'Cancelled voucher issued · FULL · Plain');
}

console.log(`\nquotationnative2: ${pass} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
