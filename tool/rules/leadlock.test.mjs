/**
 * Lead ownership in the database: a lead somebody holds is read by that
 * person and the lead managers, by id or by list, and by nobody else.
 * Real firestore.rules, real emulator.
 */
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { readFileSync } from 'node:fs';
import { addDoc, collection, doc, getDoc, getDocs, query, runTransaction, setDoc, updateDoc, where } from 'firebase/firestore';

const env = await initializeTestEnvironment({
  projectId: 'mavensfly-rules-test',
  firestore: { rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
    host: '127.0.0.1', port: Number(process.env.RULES_EMULATOR_PORT || 8080) },
});
await env.clearFirestore();
let pass = 0, fail = 0;
const check = async (name, fn) => {
  try { await fn(); console.log(`  ok    ${name}`); pass++; }
  catch (e) { console.log(`  FAIL  ${name}\n        ${String(e).split('\n')[0]}`); fail++; }
};
const A = 'ali@mf.dev', B = 'bilal@mf.dev', V = 'visa@mf.dev', M = 'manager@mf.dev', ACC = 'acc@mf.dev', HR = 'hr@mf.dev';
const crm = { 'crm.view': true, 'crm.edit': true, 'bookings.view': true, 'bookings.update': true };
await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  const staff = (email, department, perms, extra = {}) => setDoc(doc(db, `staff/${email}`),
    { email, department, enabled: true, role: 'staff', permsConfigured: true, perms, ...extra });
  await staff(A, 'sales', crm); await staff(B, 'sales', crm); await staff(V, 'visas', crm);
  await staff(M, 'sales', { ...crm, 'leads.manage': true });
  await staff(ACC, 'accounts', { 'crm.view': true, 'bookings.view': true, 'bookings.update': true });
  await staff(HR, 'hr', { 'users.view': true });
  const lead = (id, extra) => setDoc(doc(db, `inquiries/${id}`),
    { name: 'Customer', phone: '03001234567', dept: 'umrah', status: 'new', handledBy: '', ...extra });
  await lead('open1', {}); await lead('open2', {}); await lead('visaopen', { dept: 'visas' });
  await lead('heldA', { handledBy: A, status: 'contacted' });
  await lead('lostfree', { status: 'lost' });
  await lead('unstamped', { handledBy: null });
  await setDoc(doc(db, 'inquiries/heldA/notes/n1'), { text: 'called', byEmail: A, at: '2026-12-14T05:00:00Z' });
  await setDoc(doc(db, 'bookings/b-open'), { customerName: 'C', dept: 'umrah', crmStatus: 'new', status: 'pending', handledBy: '' });
  await setDoc(doc(db, 'bookings/b-heldA'), { customerName: 'C', dept: 'umrah', crmStatus: 'new', handledBy: A });
});
const as = (email) => env.authenticatedContext(email.split('@')[0], { email, email_verified: true }).firestore();
const [a, b, v, m, acc, hr] = [A, B, V, M, ACC, HR].map(as);
const inq = (db, ...w) => getDocs(query(collection(db, 'inquiries'), ...w));
const OPEN = ['new', 'contacted', 'quoted'];

console.log('\n1. an available lead');
await check('Sales reads it by id', () => assertSucceeds(getDoc(doc(b, 'inquiries/open1'))));
await check('Sales lists the available ones', () => assertSucceeds(inq(b, where('handledBy', '==', ''), where('status', 'in', OPEN))));
await check('the Visa desk lists its own available ones', () =>
  assertSucceeds(inq(v, where('handledBy', '==', ''), where('status', 'in', OPEN), where('dept', '==', 'visas'))));
await check('the Visa desk cannot list every available lead', () => assertFails(inq(v, where('handledBy', '==', ''), where('status', 'in', OPEN))));
await check('nor read another department\'s by id', () => assertFails(getDoc(doc(v, 'inquiries/open1'))));
await check('HR reads none', () => assertFails(getDoc(doc(hr, 'inquiries/open1'))));
await check('Accounts reads none', () => assertFails(getDoc(doc(acc, 'inquiries/open1'))));
await check('nobody can write on it without taking it', () => assertFails(updateDoc(doc(b, 'inquiries/open1'), { status: 'contacted' })));
await check('nor read its timeline', () => assertFails(getDocs(collection(b, 'inquiries/open1/notes'))));
await check('a lead with no owner field is closed to a desk', () => assertFails(getDoc(doc(b, 'inquiries/unstamped'))));
await check('a closed lead nobody holds is not in the pool', () => assertFails(getDoc(doc(b, 'inquiries/lostfree'))));

console.log('\n2. a lead somebody holds');
await check('its holder reads it', () => assertSucceeds(getDoc(doc(a, 'inquiries/heldA'))));
await check('its holder lists their own', () => assertSucceeds(inq(a, where('handledBy', '==', A))));
await check('a colleague cannot read it by id', () => assertFails(getDoc(doc(b, 'inquiries/heldA'))));
await check('nor by listing the holder\'s leads', () => assertFails(inq(b, where('handledBy', '==', A))));
await check('nor by listing the department', () => assertFails(inq(b, where('dept', '==', 'umrah'))));
await check('nor by listing everything', () => assertFails(inq(b)));
await check('nor write to it', () => assertFails(updateDoc(doc(b, 'inquiries/heldA'), { status: 'lost' })));
await check('nor take it over', () => assertFails(updateDoc(doc(b, 'inquiries/heldA'), { handledBy: B })));
await check('nor read its timeline', () => assertFails(getDocs(collection(b, 'inquiries/heldA/notes'))));
await check('nor add to it', () => assertFails(addDoc(collection(b, 'inquiries/heldA/notes'), { text: 'x', byEmail: B })));
await check('the holder reads and adds to the timeline', async () => {
  await assertSucceeds(getDocs(collection(a, 'inquiries/heldA/notes')));
  await assertSucceeds(addDoc(collection(a, 'inquiries/heldA/notes'), { text: 'y', byEmail: A }));
});
await check('the holder updates it', () => assertSucceeds(updateDoc(doc(a, 'inquiries/heldA'), { followUpAt: '2026-12-20T05:00:00Z' })));
await check('the holder cannot hand it to somebody else', () => assertFails(updateDoc(doc(a, 'inquiries/heldA'), { handledBy: B })));
await check('a manager reads, lists everything and reassigns', async () => {
  await assertSucceeds(getDoc(doc(m, 'inquiries/heldA')));
  await assertSucceeds(inq(m));
  await assertSucceeds(getDocs(collection(m, 'inquiries/heldA/notes')));
});

console.log('\n3. the staff app\'s own claim: one winner');
await check('a transaction claim on an available lead succeeds', () => assertSucceeds(runTransaction(b, async (tx) => {
  const s = await tx.get(doc(b, 'inquiries/open2'));
  if (s.data().handledBy !== '') throw new Error('taken');
  tx.update(doc(b, 'inquiries/open2'), { handledBy: B, handledByName: 'Bilal' });
})));
await check('the second claimant is refused', () => assertFails(updateDoc(doc(a, 'inquiries/open2'), { handledBy: A })));
await check('and can no longer read it', () => assertFails(getDoc(doc(a, 'inquiries/open2'))));
await check('claiming for somebody else is refused', () => assertFails(updateDoc(doc(a, 'inquiries/open1'), { handledBy: B })));
await check('the holder releases it', () => assertSucceeds(updateDoc(doc(b, 'inquiries/open2'), { handledBy: '', handledByName: '' })));
await check('and a colleague reads it again', () => assertSucceeds(getDoc(doc(a, 'inquiries/open2'))));

console.log('\n4. website bookings');
await check('Sales reads an available one, not a held one', async () => {
  await assertSucceeds(getDoc(doc(b, 'bookings/b-open')));
  await assertFails(getDoc(doc(b, 'bookings/b-heldA')));
  await assertFails(getDocs(collection(b, 'bookings/b-heldA/documents')));
});
await check('Sales lists the available ones', () =>
  assertSucceeds(getDocs(query(collection(b, 'bookings'), where('handledBy', '==', ''), where('crmStatus', 'in', OPEN)))));
await check('Accounts still reads every booking for the payment', () => assertSucceeds(getDocs(collection(acc, 'bookings'))));

console.log('\n5. the switch for the older staff app');
await check('off: a department list is refused', () => assertFails(inq(v, where('dept', '==', 'visas'))));
await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'settings/leadLock'), { legacyLists: true }));
await check('on: the department list is allowed again', () => assertSucceeds(inq(v, where('dept', '==', 'visas'))));
await check('only the CEO can turn it', () => assertFails(setDoc(doc(m, 'settings/leadLock'), { legacyLists: true })));

console.log(`\nleadlock: ${pass} passed, ${fail} failed`);
await env.cleanup();
process.exit(fail ? 1 : 0);
