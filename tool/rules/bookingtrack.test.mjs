// A booking the customer paid for must be findable on the tracker —
// exactly once, under its own reference and phone, and never with
// anything private attached.
//
// ── WHAT THIS GUARDS (staging test T-9, confirmed live 2026-11-28) ────
//
//   · An HTML booking (mf-booking.js / mf-visa.js write `bookings`
//     only) produced NO `hotelRequestStatus` document, so /track
//     answered {found:false} for a real, paid booking. The mirror in
//     functions/booking-track-mirror.js is the missing writer; these
//     tests pin its shape to what functions/track.js actually reads,
//     and prove the end-to-end lookup (trackByRef / trackByPhone)
//     now finds the booking.
//   · The write is idempotent: the document id IS the reference and
//     the write is a merge-set, so a replayed snapshot or a restart
//     rewrites one document — never a second copy.
//   · A malformed booking (no reference, no phone) writes NOTHING
//     and crashes nothing. A half-keyed mirror would be findable one
//     way and not the other, which reads to the customer as a
//     half-lost booking.
//   · Nothing private crosses: no receipt, no email, no notes, no
//     customer name. The mirror doc's key set is asserted exactly,
//     so a future field added carelessly fails here first.
//   · Booking statuses land on the customer stages track.js already
//     defines — a confirmed booking reads "Booking Confirmed", a
//     cancelled one the cancelled banner, and a payment under review
//     never reads "Awaiting Your Payment" to somebody who just paid.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  bookingTrackRef, bookingTrackDoc, mirrorBookingToTrack,
  mirrorStatusOf, trackMirrorSignature,
} from '../../functions/booking-track-mirror.js';
import {
  trackByPhone, trackByRef, publicView, customerStatus,
} from '../../functions/track.js';
import { memDb } from './mem-db.mjs';

const NOW = new Date('2026-11-28T09:00:00Z');

// The exact field set mf-booking.js writes (Booking.toMap), synthetic
// values only.
const booking = (over = {}) => ({
  requestRef: 'MF-REQ-261127-4999',
  packageId: 'umrah-vip-7',
  packageTitle: 'Umrah VIP — 7 Nights',
  dept: 'umrah',
  crmStatus: 'new',
  customerName: '03211234567',
  phone: '03211234567',
  email: 'customer@example.com',
  travelers: 2,
  notes: null,
  status: 'paymentReview',
  paymentMethod: 'bankTransfer',
  receiptUrl: 'data:image/png;base64,iVBORw0KGgo=',
  checkIn: null,
  checkOut: null,
  totalPkr: 570000,
  createdAt: '2026-11-27T14:30:00.000Z',
  ...over,
});

const mirrors = (db) => [...db.store.entries()]
  .filter(([k]) => k.startsWith('hotelRequestStatus/'))
  .map(([k, v]) => ({ id: k.slice('hotelRequestStatus/'.length), ...v }));

test('a fresh booking mirrors under its reference, in the shape the tracker reads', async () => {
  const db = memDb();
  const r = await mirrorBookingToTrack(db, booking(), { now: NOW });
  assert.equal(r.ok, true);
  assert.equal(r.ref, 'MF-REQ-261127-4999');

  const docs = mirrors(db);
  assert.equal(docs.length, 1);
  const doc = docs[0];
  assert.equal(doc.id, 'MF-REQ-261127-4999');
  assert.equal(doc.status, 'UNDER_REVIEW');
  assert.equal(doc.hotel, 'Umrah VIP — 7 Nights');
  assert.equal(doc.city, '');
  assert.equal(doc.phoneKey, '211234567');
  assert.equal(doc.updatedAt, '2026-11-27T14:30:00.000Z');
  assert.equal(doc.tentativeRatePkr, 570000);
  assert.equal('confirmedRatePkr' in doc, false);
});

test('the tracker now finds the booking — by reference and by phone (T-9 closed)', async () => {
  const db = memDb();
  await mirrorBookingToTrack(db, booking(), { now: NOW });

  const byRef = await trackByRef(db, 'mf-req-261127-4999');
  assert.notEqual(byRef, null);
  assert.equal(byRef.ref, 'MF-REQ-261127-4999');
  assert.equal(byRef.customerStatus, 'Processing Your Request');
  assert.equal(byRef.customerStage, 2);
  assert.equal(byRef.hotel, 'Umrah VIP — 7 Nights');
  assert.equal(byRef.tentativeRatePkr, 570000);

  const byPhone = await trackByPhone(db, '+92 321 1234567');
  assert.notEqual(byPhone, null);
  assert.equal(byPhone.ref, 'MF-REQ-261127-4999');
  assert.equal(byPhone.customerStatus, 'Processing Your Request');
});

test('a replayed event rewrites one document — never a second copy', async () => {
  const db = memDb();
  await mirrorBookingToTrack(db, booking(), { now: NOW });
  await mirrorBookingToTrack(db, booking(), { now: NOW });
  await mirrorBookingToTrack(db, booking(), { now: NOW });
  const docs = mirrors(db);
  assert.equal(docs.length, 1);
  assert.deepEqual(
    { ...docs[0], id: undefined },
    { ...bookingTrackDoc(booking(), { now: NOW }).doc, id: undefined });
});

test('the signature moves only when a tracked field moves', () => {
  const base = booking();
  assert.equal(trackMirrorSignature(base), trackMirrorSignature({ ...base }));
  assert.notEqual(trackMirrorSignature(base),
    trackMirrorSignature({ ...base, status: 'confirmed' }));
  assert.notEqual(trackMirrorSignature(base),
    trackMirrorSignature({ ...base, phone: '03009998877' }));
  assert.notEqual(trackMirrorSignature(base),
    trackMirrorSignature({ ...base, totalPkr: 1 }));
  // An unrelated edit (a note, a receipt swap) owes the tracker nothing.
  assert.equal(trackMirrorSignature(base),
    trackMirrorSignature({ ...base, notes: 'called the customer',
      receiptUrl: 'data:image/png;base64,AAAA' }));
});

test('a malformed booking writes nothing and crashes nothing', async () => {
  const db = memDb();
  const noRef = await mirrorBookingToTrack(db,
    booking({ requestRef: '' }), { now: NOW });
  assert.equal(noRef.skipped, 'no trackable ref/phone');

  const badRef = await mirrorBookingToTrack(db,
    booking({ requestRef: '../settings' }), { now: NOW });
  assert.equal(badRef.skipped, 'no trackable ref/phone');

  const noPhone = await mirrorBookingToTrack(db,
    booking({ phone: '', customerName: 'Ayesha Khan' }), { now: NOW });
  assert.equal(noPhone.skipped, 'no trackable ref/phone');

  const empty = await mirrorBookingToTrack(db, null, { now: NOW });
  assert.equal(empty.skipped, 'no trackable ref/phone');
  const nothing = await mirrorBookingToTrack(db, {}, { now: NOW });
  assert.equal(nothing.skipped, 'no trackable ref/phone');

  assert.equal(mirrors(db).length, 0);
});

test('nothing private crosses into the mirror', async () => {
  const db = memDb();
  await mirrorBookingToTrack(db, booking({
    notes: 'internal: margin agreed',
    email: 'secret@example.com',
  }), { now: NOW });
  const doc = mirrors(db)[0];
  assert.deepEqual(Object.keys(doc).sort(), [
    'city', 'hotel', 'id', 'phoneKey', 'status', 'tentativeRatePkr',
    'updatedAt',
  ]);
  const text = JSON.stringify(doc);
  assert.equal(text.includes('secret@example.com'), false);
  assert.equal(text.includes('base64'), false);
  assert.equal(text.includes('margin'), false);
  assert.equal(text.includes('03211234567'), false,
    'the full phone number is never stored — only the 9-digit key');
});

test('booking statuses land on the stages track.js already defines', () => {
  assert.deepEqual(customerStatus(mirrorStatusOf('pending')),
    ['Inquiry Under Review', 1]);
  assert.deepEqual(customerStatus(mirrorStatusOf('paymentReview')),
    ['Processing Your Request', 2]);
  assert.deepEqual(customerStatus(mirrorStatusOf('confirmed')),
    ['Booking Confirmed', 6]);
  assert.deepEqual(customerStatus(mirrorStatusOf('cancelled')),
    ['Cancelled', 0]);
  // A future enum value or a missing field must never reach the
  // customer as a raw string.
  assert.equal(mirrorStatusOf('somethingNew'), 'UNDER_REVIEW');
  assert.equal(mirrorStatusOf(''), 'UNDER_REVIEW');
  assert.equal(mirrorStatusOf(undefined), 'UNDER_REVIEW');
});

test('confirmation moves the rate to confirmed; cancellation stops the progress', async () => {
  const db = memDb();
  await mirrorBookingToTrack(db, booking(), { now: NOW });
  await mirrorBookingToTrack(db, booking({
    status: 'confirmed', updatedAt: '2026-11-28T08:00:00.000Z',
  }), { now: NOW });
  let doc = mirrors(db)[0];
  assert.equal(doc.status, 'CONFIRMED');
  assert.equal(doc.confirmedRatePkr, 570000);
  assert.equal(doc.updatedAt, '2026-11-28T08:00:00.000Z');
  let view = publicView(doc);
  assert.equal(view.customerStatus, 'Booking Confirmed');
  assert.equal(view.customerStage, 6);
  assert.equal('cancelled' in view, false);

  await mirrorBookingToTrack(db, booking({
    status: 'cancelled', updatedAt: '2026-11-28T08:30:00.000Z',
  }), { now: NOW });
  doc = mirrors(db)[0];
  view = publicView(doc);
  assert.equal(view.customerStatus, 'Cancelled');
  assert.equal(view.customerStage, 0);
  assert.equal(view.cancelled, true);
  assert.equal(mirrors(db).length, 1, 'still one document throughout');
});

test('a lowercase or padded reference keys the document the way trackByRef looks it up', async () => {
  const db = memDb();
  const r = await mirrorBookingToTrack(db,
    booking({ requestRef: '  mf-req-261127-4999 ' }), { now: NOW });
  assert.equal(r.ref, 'MF-REQ-261127-4999');
  assert.equal(bookingTrackRef(booking({ requestRef: 'x' })), '',
    'too short to be a reference');
  assert.notEqual(await trackByRef(db, 'MF-REQ-261127-4999'), null);
});

test('phone formats land on one key; the name fallback cannot mint one', async () => {
  const db = memDb();
  await mirrorBookingToTrack(db,
    booking({ phone: '+92-321-1234567' }), { now: NOW });
  assert.equal(mirrors(db)[0].phoneKey, '211234567');

  // customerName == phone is the HTML-booking rule; if a writer filled
  // only that field, the key still derives. A real name never does.
  const db2 = memDb();
  await mirrorBookingToTrack(db2,
    booking({ phone: '', customerName: '03211234567' }), { now: NOW });
  assert.equal(mirrors(db2)[0].phoneKey, '211234567');
  const db3 = memDb();
  const r = await mirrorBookingToTrack(db3,
    booking({ phone: '', customerName: 'Ayesha Khan' }), { now: NOW });
  assert.equal(r.skipped, 'no trackable ref/phone');
  assert.equal(mirrors(db3).length, 0);
});

test('no total, no invented rate', async () => {
  const db = memDb();
  await mirrorBookingToTrack(db, booking({ totalPkr: 0 }), { now: NOW });
  const doc = mirrors(db)[0];
  assert.equal('tentativeRatePkr' in doc, false);
  assert.equal('confirmedRatePkr' in doc, false);
  const view = publicView(doc);
  assert.equal('tentativeRatePkr' in view, false);
});

test('a Firestore failure comes back as a value, never a throw', async () => {
  const brokenDb = {
    collection: () => ({
      doc: () => ({ set: async () => { throw new Error('quota'); } }),
    }),
  };
  const r = await mirrorBookingToTrack(brokenDb, booking(), { now: NOW });
  assert.match(r.error, /quota/);
});
