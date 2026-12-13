/**
 * Booking paperwork, against the real rules.
 *
 * Two questions, and the second one is the one that would ship broken:
 *
 *   1. Is a customer's passport scan behind `bookings.view`, rather than
 *      readable by any enabled account? An HR or marketing login has no
 *      business pulling a traveller's ID images.
 *   2. Does the BLOB path have its own match? Firestore rules do not
 *      cascade, so a `match /documents/{docId}` block says nothing about
 *      `documents/{docId}/blob/main`. Without its own rule the metadata
 *      lists fine, the checklist renders, and every Open button fails —
 *      the kind of break that reaches production because the screen it
 *      is on looks correct.
 */
import {
  initializeTestEnvironment, assertFails, assertSucceeds,
} from '@firebase/rules-unit-testing';
import { readFileSync } from 'node:fs';
import { doc, getDoc, setDoc } from 'firebase/firestore';

const env = await initializeTestEnvironment({
  projectId: 'mavensfly-bookingdocs-test',
  firestore: {
    rules: readFileSync(
      new URL('../../firestore.rules', import.meta.url), 'utf8'),
    host: '127.0.0.1',
    port: Number(process.env.RULES_EMULATOR_PORT || 8080),
  },
});
await env.clearFirestore();

let pass = 0; let fail = 0;
const check = async (name, fn) => {
  try {
    await fn(); console.log(`  ok    ${name}`); pass++;
  } catch (e) {
    console.log(`  FAIL  ${name}\n        ${String(e).split('\n')[0]}`);
    fail++;
  }
};

const BOOKING = 'confirmedBookings/MF-BKG-260822-0001';
const DOCUMENT = `${BOOKING}/documents/d1`;
const BLOB = `${DOCUMENT}/blob/main`;

await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'staff/umrah@mavensfly.dev'), {
    email: 'umrah@mavensfly.dev', department: 'umrah', enabled: true,
    role: 'staff',
    perms: { 'bookings.view': true, 'bookings.update': true },
    permsConfigured: true,
  });
  // Marketing: a real, enabled account with no business seeing a
  // passport scan.
  await setDoc(doc(db, 'staff/ads@mavensfly.dev'), {
    email: 'ads@mavensfly.dev', department: 'marketing', enabled: true,
    role: 'staff',
    perms: { 'marketing.view': true, 'crm.view': true },
    permsConfigured: true,
  });
  // dept: bookings are department-walled since 2026-12-12.
  await setDoc(doc(db, BOOKING), { number: 'MF-BKG-260822-0001', dept: 'umrah' });
  await setDoc(doc(db, DOCUMENT), { slot: 'passport', fileName: 'p.jpg' });
  await setDoc(doc(db, BLOB), { data: 'data:image/jpeg;base64,AAAA' });
});

// Staff tokens carry email_verified (Google sign-in); the rules require it.
const as = (email) =>
  env.authenticatedContext(email, { email, email_verified: true }).firestore();

console.log('\n── booking documents ──');

await check('the desk that owns the booking reads the metadata',
  () => assertSucceeds(getDoc(doc(as('umrah@mavensfly.dev'), DOCUMENT))));

await check('AND the bytes — rules do not cascade, so this is the one ' +
  'that breaks',
() => assertSucceeds(getDoc(doc(as('umrah@mavensfly.dev'), BLOB))));

await check('it can upload a new one',
  () => assertSucceeds(setDoc(
    doc(as('umrah@mavensfly.dev'), `${BOOKING}/documents/d2`),
    { slot: 'visa', fileName: 'v.jpg' })));

await check('and the bytes that go with it',
  () => assertSucceeds(setDoc(
    doc(as('umrah@mavensfly.dev'), `${BOOKING}/documents/d2/blob/main`),
    { data: 'data:image/jpeg;base64,BBBB' })));

await check('marketing cannot read the metadata',
  () => assertFails(getDoc(doc(as('ads@mavensfly.dev'), DOCUMENT))));

await check('marketing cannot read the SCAN either',
  () => assertFails(getDoc(doc(as('ads@mavensfly.dev'), BLOB))));

await check('marketing cannot upload one',
  () => assertFails(setDoc(
    doc(as('ads@mavensfly.dev'), `${BOOKING}/documents/d3`),
    { slot: 'passport' })));

await check('an anonymous visitor gets nothing',
  () => assertFails(
    getDoc(doc(env.unauthenticatedContext().firestore(), BLOB))));

console.log('\n── the booking mirror log ──');

const LOG = 'bookingMirrorLog/e1';
await env.withSecurityRulesDisabled(async (ctx) => {
  await setDoc(doc(ctx.firestore(), LOG),
    { booking: 'MF-BKG-1', error: 'gateway unreachable', attempts: 2 });
});

await check('the desk can see why the sheet is behind',
  () => assertSucceeds(getDoc(doc(as('umrah@mavensfly.dev'), LOG))));

await check('but NOBODY can write it from a client',
  () => assertFails(setDoc(doc(as('umrah@mavensfly.dev'), LOG),
    { error: 'looks fine to me' })),
  );

console.log('\n── a member of staff\'s own notification preferences ──');

const ME = 'staff/umrah@mavensfly.dev';

await check('I can switch my own notifications down',
  () => assertSucceeds(setDoc(doc(as('umrah@mavensfly.dev'), ME),
    { notify: { events: { 'lead.new': { whatsapp: false } } } },
    { merge: true })));

await check('but I cannot grant myself a permission on the way past',
  () => assertFails(setDoc(doc(as('umrah@mavensfly.dev'), ME),
    { notify: { events: {} }, perms: { 'accounts.view': true } },
    { merge: true })),
  );

await check('nor edit somebody ELSE\'s preferences',
  () => assertFails(setDoc(doc(as('ads@mavensfly.dev'), ME),
    { notify: { events: {} } }, { merge: true })));

console.log('\n── cancelling takes its own permission ──');

const BK = 'confirmedBookings/MF-BKG-260822-0002';
await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, BK), { number: 'MF-BKG-260822-0002', dept: 'umrah',
    stage: 'confirmed', customerName: 'Ayesha Khan' });
  // A desk user who may work bookings but may not end them.
  await setDoc(doc(db, 'staff/junior@mavensfly.dev'), {
    email: 'junior@mavensfly.dev', department: 'umrah', enabled: true,
    role: 'staff',
    perms: { 'bookings.view': true, 'bookings.update': true },
    permsConfigured: true,
  });
  // And one who may.
  await setDoc(doc(db, 'staff/manager@mavensfly.dev'), {
    email: 'manager@mavensfly.dev', department: 'umrah', enabled: true,
    role: 'staff',
    perms: { 'bookings.view': true, 'bookings.update': true,
      'bookings.cancel': true },
    permsConfigured: true,
  });
});

await check('an ordinary edit still works with bookings.update alone',
  () => assertSucceeds(setDoc(doc(as('junior@mavensfly.dev'), BK),
    { assignedTo: 'junior@mavensfly.dev' }, { merge: true })));

await check('but CANCELLING is refused without bookings.cancel',
  () => assertFails(setDoc(doc(as('junior@mavensfly.dev'), BK),
    { stage: 'cancelled' }, { merge: true })),
  );

await check('the manager may cancel',
  () => assertSucceeds(setDoc(doc(as('manager@mavensfly.dev'), BK),
    { stage: 'cancelled' }, { merge: true })));

await check('and UN-cancelling needs it too — the same decision in '
  + 'reverse',
() => assertFails(setDoc(doc(as('junior@mavensfly.dev'), BK),
  { stage: 'confirmed' }, { merge: true })));

await check('while an edit to an already-cancelled booking does not',
  () => assertSucceeds(setDoc(doc(as('junior@mavensfly.dev'), BK),
    { notes: 'customer asked for the refund by bank transfer' },
    { merge: true })));

await env.cleanup();
console.log(`\n${pass} passed, ${fail} failed`);
if (fail > 0) process.exit(1);
