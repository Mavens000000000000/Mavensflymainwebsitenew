/**
 * A payment handed in rings the bell of the Accounts department, and the
 * database shows that notice to Accounts only. Whoever the CEO gave the
 * Accounts desk by name gets a copy of his own, from the server's
 * listeners (server/triggers.js, functions/desk-notices.js).
 *
 * Against the emulator: a restart replays what still waits, and must not
 * ring twice.
 *
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:<port> node tool/rules/desknotices.test.mjs
 */
import { createRequire } from 'node:module';
import { clearEmulator, projectFor } from './fresh.mjs';

const require = createRequire(new URL('../../server/triggers.js', import.meta.url));
const admin = require('firebase-admin');
const { startListeners } = require('./triggers.js');

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  console.error('run against the Firestore emulator: FIRESTORE_EMULATOR_HOST is not set');
  process.exit(1);
}
const PROJECT = projectFor(import.meta.url);
await clearEmulator(PROJECT);
admin.initializeApp({ projectId: PROJECT });
const db = admin.firestore();

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const until = async (fn, ms = 8000) => {
  for (const t0 = Date.now(); Date.now() - t0 < ms; await new Promise((r) => setTimeout(r, 100))) { const v = await fn(); if (v) return v; }
  return null;
};
const quiet = () => new Promise((r) => setTimeout(r, 1200));
const staff = (id, more) => db.doc(`staff/${id}@example.test`).set({ name: id, department: 'sales', role: 'staff', enabled: true, permsConfigured: true, perms: { 'crm.view': true }, ...more });
await staff('desk', { perms: { 'crm.view': true, 'accounts.desk': true } });
await staff('off', { enabled: false, perms: { 'accounts.desk': true } });
await staff('clerk', { department: 'accounts' });
await staff('manager', { role: 'systemAdmin', perms: {} });
await staff('seller', {});
const hand = (id, more = {}) => db.doc(`paymentSubmissions/${id}`).set({ invoice: 'MF-INV-1', amountPkr: 150000, customer: 'Sample Customer', status: 'pending',
  submittedBy: 'seller@example.test', submittedByName: 'Seller', dept: 'sales', submittedAt: new Date().toISOString(), history: [], ...more });
const bells = async () => (await db.collection('notifications').get()).docs.map((d) => ({ id: d.id, ref: d.ref, ...d.data() }));

const deps = { messaging: null, FieldValue: admin.firestore.FieldValue, log: { info() {}, warn() {}, error() {} } };
await hand('PS-old', { submittedAt: new Date(Date.now() - 3 * 864e5).toISOString() });
await hand('PS-done', { status: 'verified' });
let listeners = startListeners(db, deps);

console.log('\na payment handed in');
await quiet();
check('one handed in days ago does not ring now, nor one already decided', (await bells()).length === 0);
await hand('PS-1');
const first = await until(async () => (await bells())[0]);
check('the desk by name hears of a new one', !!first && first.toEmail === 'desk@example.test', JSON.stringify(first));
check('in the words Accounts reads', first && first.title === 'Payment waiting to verify'
  && first.body === 'PKR 150,000 on MF-INV-1 (Sample Customer), submitted by Seller.' && first.refPath === 'invoices/MF-INV-1', JSON.stringify(first));
await quiet();
check('and nobody else: Accounts and the Manager read the department\'s own', (await bells()).length === 1);

await first?.ref.update({ readBy: ['desk@example.test'] });
await db.doc('paymentSubmissions/PS-1').update({ status: 'evidence' });
await db.doc('paymentSubmissions/PS-1').update({ status: 'pending' });
await quiet();
const again = await bells();
check('more evidence asked and sent: the read one stays read', again.length === 1 && again[0].readBy.length === 1, JSON.stringify(again));
listeners.stop();
listeners = startListeners(db, deps);
await quiet();
const after = await bells();
check('a restart rings nobody twice', after.length === 1 && after[0].readBy.length === 1, JSON.stringify(after));
listeners.stop();

console.log(`\ndesknotices: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
