// Older invoices and confirmed bookings get their department: read first, written only when asked.
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const rd = require('../../functions/record-dept.js');
const { createApp } = require('../../server/app.js');
let pass = 0, fail = 0;
const check = (name, cond, extra = '') => { if (cond) { pass++; console.log(`  ok    ${name}`); } else { fail++; console.log(`  FAIL  ${name} ${extra}`); } };

const db = memDb();
await db.doc('staff/visa.desk@example.test').set({ name: 'Hina', department: 'visas', enabled: true });
await db.doc('staff/acc@example.test').set({ name: 'Asad', department: 'accounts', enabled: true, perms: { 'users.manage': true } });
await db.doc('invoices/i1').set({ number: 'INV-1', customerName: 'A', dept: 'tours', total: 5 });
await db.doc('invoices/i2').set({ number: 'INV-2', customerName: 'B' });
await db.doc('finTxns/sale_INV-2').set({ voucher: 'sale', refNo: 'INV-2', dept: 'umrah', amountPkr: 10 });
await db.doc('invoices/i3').set({ number: 'INV-3', customerName: 'C', dept: '', serviceCategory: 'Hotel' });
await db.doc('invoices/i4').set({ number: 'INV-4', customerName: 'D', createdBy: 'Visa.Desk@example.test' });
await db.doc('invoices/i5').set({ number: 'INV-5', customerName: 'E', createdBy: 'acc@example.test' });
await db.doc('invoices/r1').set({ number: 'RCT-1', kind: 'receipt', relatedNumber: 'INV-2', customerName: 'B' });
await db.doc('invoices/i6').set({ number: 'INV-6', customerName: 'F' });
await db.doc('finTxns/sale_INV-6').set({ voucher: 'sale', refNo: 'INV-6', dept: 'ticketing', voided: true });
await db.doc('confirmedBookings/b1').set({ number: 'BK-1', customerName: 'B', invoiceNumber: 'INV-2' });
await db.doc('confirmedBookings/b2').set({ number: 'BK-2', customerName: 'G', components: [{ kind: 'transport' }, { kind: 'transport' }] });
await db.doc('confirmedBookings/b3').set({ number: 'BK-3', customerName: 'H', components: [{ kind: 'hotel' }, { kind: 'flight' }] });
await db.doc('confirmedBookings/b4').set({ number: 'BK-4', customerName: 'I', dept: 'umrah', invoiceNumber: 'INV-6' });
await db.doc('confirmedBookings/b5').set({ number: 'BK-5', customerName: 'J', dept: 'hotels' });

const before = JSON.stringify(await Promise.all(['invoices', 'confirmedBookings'].map(async (c) => (await db.collection(c).get()).docs.map((d) => d.data()))));
const plan = await rd.planRecordDepartments(db);
const of = (n) => plan.set.find((r) => r.number === n) || {};
check('reading the plan writes nothing', before === JSON.stringify(await Promise.all(['invoices', 'confirmedBookings'].map(async (c) => (await db.collection(c).get()).docs.map((d) => d.data())))));
check('an invoice takes the department of its sale entry', of('INV-2').dept === 'umrah' && /sale entry/.test(of('INV-2').from));
check('or of the service on it', of('INV-3').dept === 'hotels');
check('or of who made it, whatever the case of the address', of('INV-4').dept === 'visas');
check('a receipt follows its invoice', of('RCT-1').dept === 'umrah' && /INV-2/.test(of('RCT-1').from));
check('an invoice made by Accounts with nothing else to go on is left, and listed', !of('INV-5').dept && plan.left.some((r) => r.number === 'INV-5'));
check('a voided sale entry places nothing; the booking that holds the invoice does', of('INV-6').dept === 'umrah' && /booking/.test(of('INV-6').from), JSON.stringify(of('INV-6')));
check('a booking follows its invoice', of('BK-1').dept === 'umrah');
check('or its one service', of('BK-2').dept === 'transport');
check('a booking of several services with nobody on record is left', !of('BK-3').dept && plan.left.some((r) => r.number === 'BK-3'));
check('a record that has a department is not in the plan', !plan.set.concat(plan.left).some((r) => ['INV-1', 'BK-4', 'BK-5'].includes(r.number)));

let who = 'visa.desk@example.test';
const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
  auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const call = async (body, headers = { Authorization: 'Bearer x' }) => {
  const x = await fetch(`http://127.0.0.1:${srv.address().port}/admin/records/stamp-departments`, { method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body) });
  return { status: x.status, body: await x.json().catch(() => ({})) };
};
check('no sign-in: 401', (await call({}, {})).status === 401);
check('a desk: 403', (await call({ apply: true })).status === 403);
who = 'acc@example.test';
check('Accounts with user management: 403, the CEO only', (await call({ apply: true })).status === 403);
check('and nothing was written by the refused calls', (await db.doc('invoices/i2').get()).data().dept === undefined);
who = 'm.mukhtar.ali445@gmail.com';
let r = await call({});
check('the CEO reads the list first: nothing written', r.status === 200 && r.body.stamped === 0 && r.body.setCount === 7 && r.body.leftCount === 2
  && (await db.doc('invoices/i2').get()).data().dept === undefined, JSON.stringify(r.body).slice(0, 300));
await db.doc('invoices/i4').set({ number: 'INV-4', customerName: 'D', createdBy: 'visa.desk@example.test', dept: 'tours' });
r = await call({ apply: true });
const get = async (p) => (await db.doc(p).get()).data();
check('asked, it writes them', r.status === 200 && r.body.stamped === 6 && (await get('invoices/i2')).dept === 'umrah'
  && (await get('confirmedBookings/b2')).dept === 'transport' && (await get('invoices/r1')).dept === 'umrah', JSON.stringify(r.body).slice(0, 200));
check('a department set meanwhile is never changed', (await get('invoices/i4')).dept === 'tours');
check('nothing else on a record is touched', JSON.stringify(await get('invoices/i2')) === JSON.stringify({ number: 'INV-2', customerName: 'B', dept: 'umrah' }));
check('the unplaced stay as they were', (await get('invoices/i5')).dept === undefined && (await get('confirmedBookings/b3')).dept === undefined);
check('it is in the activity log', (await db.collection('activity').get()).docs.some((d) => /given their department/.test(d.data().action) && /6 record/.test(d.data().detail)));
r = await call({ apply: true });
check('a second run writes nothing', r.body.stamped === 0 && r.body.setCount === 0 && r.body.leftCount === 2);
srv.close();
console.log(`\nrecorddept: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
