/**
 * Booking costs kept off the booking document: what moves, who is
 * answered, and what a desk can no longer read.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/bookingcosts.test.mjs
 */
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const bc = require('../../functions/booking-costs.js');
const { createApp } = require('../../server/app.js');
const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
// The in-memory database stores a delete marker as a value; real
// Firestore removes the field. `stored` reads a document as Firestore
// would hold it.
const FieldValue = { delete: () => ({ __delete: true }) };
const stored = (d) => Object.fromEntries(Object.entries(d || {}).filter(([, v]) => !(v && v.__delete === true)));
const log = { info() {}, warn() {}, error() {} };
const booking = (extra = {}) => ({
  number: 'BK-1', customerName: 'Tariq Mahmood', dept: 'umrah', updatedAt: '2026-12-10T05:00:00.000Z',
  components: [
    { id: 'c1', kind: 'flight', supplierName: 'Saudia', sellPkr: 300000, costPkr: 250000 },
    { id: 'c2', kind: 'hotel', supplierName: 'Hilton', sellPkr: 200000, costPkr: 0 },
  ],
  otherCosts: [{ description: 'Courier', vendor: 'TCS', amountPkr: 2000 }],
  ...extra,
});

console.log('\n1. the arithmetic');
{
  const b = booking();
  check('a booking carrying a cost is seen', bc.hasLegacy(b));
  check('one with none is not', !bc.hasLegacy({ components: [{ id: 'c1', sellPkr: 5 }] }));
  const legacy = bc.legacyOf(b);
  check('what is on the document, in the costing shape',
    JSON.stringify(legacy) === JSON.stringify({ components: { c1: 250000 },
      otherCosts: [{ description: 'Courier', vendor: 'TCS', amountPkr: 2000 }] }), JSON.stringify(legacy));
  const m = bc.merged({ components: { c1: 100, c2: 90000 }, otherCosts: legacy.otherCosts }, legacy);
  check('merging keeps what was stored and adds no line twice',
    m.components.c1 === 250000 && m.components.c2 === 90000 && m.otherCosts.length === 1, JSON.stringify(m));
  const s = bc.stripped(b, FieldValue);
  check('the stripped booking has no cost on any line and keeps everything else',
    s.components.every((c) => !('costPkr' in c)) && s.components[0].sellPkr === 300000
      && s.components[0].supplierName === 'Saudia' && s.otherCosts.__delete === true);
  const cur = { components: {}, otherCosts: [] };
  let r = bc.applyOp(cur, b, { op: 'component', id: 'c2', costPkr: 150000 });
  check('a service cost is set', r.ok && r.next.components.c2 === 150000);
  r = bc.applyOp(r.next, b, { op: 'component', id: 'c2', costPkr: 0 });
  check('zero clears it', r.ok && !('c2' in r.next.components));
  check('a service that is not on the booking is refused',
    !bc.applyOp(cur, b, { op: 'component', id: 'c9', costPkr: 5 }).ok);
  check('a cost that is not a number is refused',
    !bc.applyOp(cur, b, { op: 'component', id: 'c1', costPkr: 'abc' }).ok
      && !bc.applyOp(cur, b, { op: 'component', id: 'c1', costPkr: -5 }).ok);
  r = bc.applyOp(cur, b, { op: 'addOther', line: { description: 'Bank charge', vendor: 'HBL', amountPkr: 700 } });
  check('another cost is added', r.ok && r.next.otherCosts.length === 1);
  check('and removed once', bc.applyOp(r.next, b, { op: 'removeOther', line: r.next.otherCosts[0] }).next.otherCosts.length === 0
    && !bc.applyOp(cur, b, { op: 'removeOther', line: r.next.otherCosts[0] }).ok);
  check('an empty cost is refused', !bc.applyOp(cur, b, { op: 'addOther', line: { description: 'x', amountPkr: 0 } }).ok);
  check('an unknown change is refused', !bc.applyOp(cur, b, { op: 'drop' }).ok);
}

console.log('\n2. the sweep');
{
  const db = memDb();
  await db.doc('confirmedBookings/BK-1').set(booking());
  await db.doc('confirmedBookings/BK-2').set({ number: 'BK-2', updatedAt: '2026-12-10T05:00:00.000Z',
    components: [{ id: 'c1', kind: 'visa', sellPkr: 40000 }] });
  let r = await bc.runBookingCostSweep(db, { FieldValue, log });
  check('one booking moved', r.ok && r.moved === 1, JSON.stringify(r));
  const b1 = stored((await db.doc('confirmedBookings/BK-1').get()).data());
  check('the booking document has no cost left anywhere',
    !JSON.stringify(b1).includes('costPkr') && !('otherCosts' in b1) && !JSON.stringify(b1).includes('250000')
      && !JSON.stringify(b1).includes('Courier'), JSON.stringify(b1));
  check('selling price, supplier and customer are untouched',
    b1.components[0].sellPkr === 300000 && b1.components[0].supplierName === 'Saudia'
      && b1.customerName === 'Tariq Mahmood' && b1.components.length === 2);
  const c1 = bc.clean((await db.doc('bookingCosts/BK-1').get()).data());
  check('and the costing record has all of it',
    c1.components.c1 === 250000 && c1.otherCosts[0].amountPkr === 2000, JSON.stringify(c1));
  check('a booking with no cost gets no costing record', !(await db.doc('bookingCosts/BK-2').get()).exists);
  r = await bc.runBookingCostSweep(db, { FieldValue, log });
  check('a second run moves nothing', r.ok && r.moved === 0);
  // A console tab on an old version writes a cost back onto the booking.
  await db.doc('confirmedBookings/BK-1').set({ ...b1, updatedAt: new Date(Date.now() + 1000).toISOString(),
    components: [{ ...b1.components[0], costPkr: 260000 }, b1.components[1]] });
  r = await bc.runBookingCostSweep(db, { FieldValue, log });
  const again = stored((await db.doc('confirmedBookings/BK-1').get()).data());
  const c2 = bc.clean((await db.doc('bookingCosts/BK-1').get()).data());
  check('a cost written back by an old console is moved on the next run',
    r.moved === 1 && !JSON.stringify(again).includes('costPkr') && c2.components.c1 === 260000
      && c2.otherCosts.length === 1, JSON.stringify({ r, c2 }));
  check('readAll lists bookings only, never the marker',
    Object.keys(await bc.readAll(db)).join() === 'BK-1');
}

console.log('\n3. the routes');
{
  const db = memDb();
  let who = '';
  let verified = true;
  const app = createApp(db, { log, FieldValue,
    auth: { verifyIdToken: async () => ({ email: who, email_verified: verified }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const base = `http://127.0.0.1:${srv.address().port}`;
  const get = async (headers = { Authorization: 'Bearer x' }) => {
    const r = await fetch(`${base}/admin/booking-costs`, { headers });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const post = async (body) => {
    const r = await fetch(`${base}/admin/booking-costs`, { method: 'POST',
      headers: { Authorization: 'Bearer x', 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const staff = (email, department, perms, extra = {}) => db.doc(`staff/${email}`).set({ name: email, department,
    enabled: true, permsConfigured: true, perms, ...extra });
  await staff('sales@example.test', 'sales', { 'bookings.view': true, 'bookings.update': true, 'invoices.view': true });
  await staff('umrah@example.test', 'umrah', { 'bookings.view': true, 'bookings.update': true });
  // Never set up: passes every other gate by the legacy clause.
  await db.doc('staff/old@example.test').set({ name: 'old', department: 'ticketing', enabled: true });
  await staff('acc@example.test', 'accounts', { 'accounts.view': true, 'bookings.update': true });
  await staff('accview@example.test', 'accounts', { 'accounts.view': true });
  await staff('costing@example.test', 'umrah', { 'accounts.costing': true, 'bookings.update': true });
  await staff('gone@example.test', 'accounts', { 'accounts.costing': true }, { enabled: false });
  await staff('sys@example.test', 'hr', {}, { role: 'systemAdmin' });
  await db.doc('confirmedBookings/BK-1').set(booking());

  check('no sign-in: 401', (await get({})).status === 401);
  for (const email of ['sales@example.test', 'umrah@example.test', 'old@example.test', 'gone@example.test',
    'nobody@example.test']) {
    who = email;
    const r = await get();
    check(`${email}: 403 and no figure`, r.status === 403 && !JSON.stringify(r.body).includes('250000'),
      JSON.stringify(r));
    const w = await post({ number: 'BK-1', op: 'component', id: 'c2', costPkr: 1 });
    check(`${email}: cannot change a cost`, w.status === 403);
  }
  who = 'acc@example.test';
  verified = false;
  check('an unverified address: 403', (await get()).status === 403);
  verified = true;

  who = 'accview@example.test';
  let r = await get();
  check('Accounts reads costs by membership', r.status === 200 && r.body.ok === true);
  r = await post({ number: 'BK-1', op: 'component', id: 'c2', costPkr: 150000 });
  check('but cannot change one without the permission to update bookings', r.status === 403);

  who = 'acc@example.test';
  r = await post({ number: 'BK-1', op: 'component', id: 'c2', costPkr: 150000 });
  check('Accounts sets a service cost', r.status === 200 && r.body.costs.components.c2 === 150000, JSON.stringify(r));
  check('and the costs that were on the booking came with it',
    r.body.costs.components.c1 === 250000 && r.body.costs.otherCosts.length === 1);
  const doc = stored((await db.doc('confirmedBookings/BK-1').get()).data());
  check('the booking document a desk reads has no cost on it now',
    !JSON.stringify(doc).includes('costPkr') && !('otherCosts' in doc) && !JSON.stringify(doc).includes('150000')
      && !JSON.stringify(doc).includes('250000'), JSON.stringify(doc));
  const timeline = (await db.collection('confirmedBookings/BK-1/timeline').get()).docs.map((d) => d.data());
  check('the booking history says who, and no amount',
    timeline.length === 1 && timeline[0].by === 'acc@example.test' && timeline[0].what === 'Costing updated'
      && !/\d{4,}/.test(`${timeline[0].what}${timeline[0].detail}`), JSON.stringify(timeline));
  r = await post({ number: 'BK-1', op: 'addOther', line: { description: 'Bank charge', vendor: 'HBL', amountPkr: 700 } });
  check('another cost is added', r.status === 200 && r.body.costs.otherCosts.length === 2);
  r = await post({ number: 'BK-1', op: 'removeOther', line: { description: 'Bank charge', vendor: 'HBL', amountPkr: 700 } });
  check('and removed', r.status === 200 && r.body.costs.otherCosts.length === 1);
  r = await post({ number: 'BK-1', op: 'removeOther', line: { description: 'Bank charge', vendor: 'HBL', amountPkr: 700 } });
  check('removing it twice is refused in words', r.status === 400 && /already removed/.test(r.body.error));
  r = await post({ number: 'BK-9', op: 'component', id: 'c1', costPkr: 5 });
  check('a booking that does not exist: 404', r.status === 404);
  r = await post({ number: 'a/b', op: 'component', id: 'c1', costPkr: 5 });
  check('a number with a path in it is refused', r.status === 400);

  who = 'costing@example.test';
  r = await get();
  check('a login given costing reads every booking cost',
    r.status === 200 && r.body.costs['BK-1'].components.c1 === 250000 && r.body.costs['BK-1'].components.c2 === 150000
      && Object.keys(r.body.costs['BK-1']).sort().join() === 'components,otherCosts', JSON.stringify(r.body));
  who = 'sys@example.test';
  r = await get();
  check('the Admin (Manager) role does not: no role carries costs (owner decision 2026-12-18)',
    r.status === 403 && !JSON.stringify(r.body).includes('250000'), JSON.stringify(r));
  r = await post({ number: 'BK-1', op: 'component', id: 'c3', costPkr: 9 });
  check('nor enters one', r.status === 403);

  // The CEO's grant to one login: each action on its own.
  await db.doc('confirmedBookings/BK-2').set({ number: 'BK-2', components: [{ id: 'c1', kind: 'hotel' },
    { id: 'c2', kind: 'visa' }] });
  await staff('adder@example.test', 'sales', { 'bookings.view': true, 'bookings.update': true },
    { costAccess: { add: true } });
  who = 'adder@example.test';
  r = await get();
  check('Add alone: reads no cost already entered',
    r.status === 200 && Object.keys(r.body.costs).length === 0 && !JSON.stringify(r.body).includes('250000'),
    JSON.stringify(r));
  r = await post({ number: 'BK-2', op: 'component', id: 'c1', costPkr: 70000 });
  check('Add alone: enters a cost where there is none, and is told no figure back',
    r.status === 200 && r.body.ok === true && !('costs' in r.body), JSON.stringify(r));
  r = await post({ number: 'BK-2', op: 'component', id: 'c1', costPkr: 60000 });
  check('Add alone: cannot change it afterwards', r.status === 403 && /Edit Existing Cost/.test(r.body.error),
    JSON.stringify(r));
  r = await post({ number: 'BK-2', op: 'component', id: 'c1', costPkr: 0 });
  check('Add alone: cannot remove it', r.status === 403);
  r = await post({ number: 'BK-2', op: 'addOther', line: { description: 'Porter', vendor: 'X', amountPkr: 500 } });
  check('Add alone: adds another cost', r.status === 200);
  r = await post({ number: 'BK-2', op: 'removeOther', line: { description: 'Porter', vendor: 'X', amountPkr: 500 } });
  check('Add alone: cannot remove another cost', r.status === 403);
  who = 'sales@example.test';
  check('a colleague without the grant is still refused',
    (await post({ number: 'BK-2', op: 'component', id: 'c2', costPkr: 5 })).status === 403);
  await staff('viewer@example.test', 'sales', { 'bookings.view': true, 'bookings.update': true },
    { costAccess: { view: true } });
  who = 'viewer@example.test';
  r = await get();
  check('View alone: reads the costs', r.status === 200 && r.body.costs['BK-2'].components.c1 === 70000);
  check('View alone: cannot enter one',
    (await post({ number: 'BK-2', op: 'component', id: 'c2', costPkr: 5 })).status === 403);
  await staff('editor@example.test', 'sales', { 'bookings.view': true, 'bookings.update': true },
    { costAccess: { view: true, edit: true } });
  who = 'editor@example.test';
  r = await post({ number: 'BK-2', op: 'component', id: 'c1', costPkr: 60000 });
  check('Edit: changes a cost already entered', r.status === 200 && r.body.costs.components.c1 === 60000);
  check('Edit without Add: cannot enter a new one',
    (await post({ number: 'BK-2', op: 'component', id: 'c2', costPkr: 5 })).status === 403);
  await staff('adder@example.test', 'sales', { 'bookings.view': true, 'bookings.update': true });
  who = 'adder@example.test';
  check('revoked: refused at once',
    (await post({ number: 'BK-2', op: 'component', id: 'c2', costPkr: 5 })).status === 403
      && (await get()).status === 403);
  // The CEO switches one action off for an Accounts login: the rest stay.
  await staff('acc2@example.test', 'accounts', { 'bookings.view': true, 'bookings.update': true },
    { costAccess: { custom: true, view: true, edit: true, approve: true, post: true } });
  who = 'acc2@example.test';
  check('Accounts with Add switched off: cannot enter a new cost',
    (await post({ number: 'BK-2', op: 'component', id: 'c2', costPkr: 5 })).status === 403);
  r = await post({ number: 'BK-2', op: 'component', id: 'c1', costPkr: 61000 });
  check('Accounts with Add switched off: still edits one', r.status === 200, JSON.stringify(r));
  await staff('costing2@example.test', 'sales', { 'bookings.view': true, 'bookings.update': true, 'accounts.costing': true },
    { costAccess: { custom: true } });
  who = 'costing2@example.test';
  check('a costing-permission login with everything switched off is refused',
    (await get()).status === 403);
  // An existing vendor bill is allocated to bookings, never copied.
  {
    await db.doc('parties/V9').set({ name: 'Makkah Hotels Co', type: 'vendor' });
    await db.doc('finTxns/BILL-1').set({ voucher: 'bill', partyId: 'V9', refNo: 'MKH-77', amountPkr: 100000,
      currency: 'SAR', amountFx: 1000, fxRate: 100, approved: true, date: '2026-12-10', dept: 'hotels' });
    await db.doc('finTxns/BILL-X').set({ voucher: 'bill', partyId: 'V9', refNo: 'MKH-78', amountPkr: 5000, voided: true, date: '2026-12-11' });
    await db.doc('confirmedBookings/BK-L1').set({ number: 'BK-L1', components: [{ id: 'c1', kind: 'hotel' }] });
    await db.doc('confirmedBookings/BK-L2').set({ number: 'BK-L2', components: [{ id: 'c1', kind: 'hotel' }, { id: 'c2', kind: 'visa' }] });
    await staff('linker@example.test', 'sales', { 'bookings.view': true, 'bookings.update': true },
      { costAccess: { add: true, view: true } });
    who = 'linker@example.test';
    const bills = async () => (await (await fetch(`${base}/admin/booking-costs/vendor-bills?vendorId=V9`,
      { headers: { Authorization: 'Bearer x' } })).json()).bills;
    let bl = await bills();
    check('the vendor\'s bills are listed with their status',
      bl.length === 2 && bl.find((x) => x.id === 'BILL-1').status === 'Unallocated'
        && bl.find((x) => x.id === 'BILL-X').status === 'Cancelled', JSON.stringify(bl));
    r = await post({ number: 'BK-L1', op: 'link', id: 'c1', txnId: 'BILL-1', amountPkr: 60000 });
    check('part of a bill is linked to a booking', r.status === 200
      && r.body.costs.components.c1 === 60000 && r.body.costs.links.c1.refNo === 'MKH-77'
      && r.body.costs.fx.c1.currency === 'SAR' && r.body.costs.fx.c1.amount === '600', JSON.stringify(r));
    const bk = (await db.doc('confirmedBookings/BK-L1').get()).data();
    check('the service now names the vendor from the vendor master',
      bk.components[0].supplierId === 'V9' && bk.components[0].supplierName === 'Makkah Hotels Co');
    check('no second bill was made', (await db.collection('finTxns').where('partyId', '==', 'V9').get()).size === 2);
    bl = await bills();
    const b1 = bl.find((x) => x.id === 'BILL-1');
    check('it shows partially allocated, where, and what is left',
      b1.status === 'Partially allocated' && b1.remainingPkr === 40000 && b1.allocations[0].booking === 'BK-L1');
    r = await post({ number: 'BK-L2', op: 'link', id: 'c1', txnId: 'BILL-1', amountPkr: 50000 });
    check('over-allocation is refused, saying where the rest went',
      r.status === 400 && /BK-L1/.test(r.body.error) && /40000/.test(r.body.error), JSON.stringify(r));
    r = await post({ number: 'BK-L2', op: 'link', id: 'c1', txnId: 'BILL-1' });
    check('the rest is linked to another booking', r.status === 200 && r.body.costs.components.c1 === 40000);
    check('then it is fully allocated', (await bills()).find((x) => x.id === 'BILL-1').status === 'Fully allocated');
    r = await post({ number: 'BK-L2', op: 'link', id: 'c2', txnId: 'BILL-X' });
    check('a cancelled bill cannot be allocated', r.status === 400);
    check('the link is in the audit trail',
      (await db.collection('activity').where('action', '==', 'booking cost linked to vendor bill').get()).size === 2);
    // Removing or changing a link: the Edit permission, and a reason.
    r = await post({ number: 'BK-L2', op: 'unlink', id: 'c1', reason: 'wrong booking' });
    check('without Edit Existing Cost a link cannot be removed', r.status === 403, JSON.stringify(r));
    await staff('linker@example.test', 'sales', { 'bookings.view': true, 'bookings.update': true },
      { costAccess: { add: true, view: true, edit: true } });
    r = await post({ number: 'BK-L2', op: 'unlink', id: 'c1' });
    check('a link is not removed without a reason', r.status === 400 && /reason/.test(r.body.error), JSON.stringify(r));
    r = await post({ number: 'BK-L1', op: 'link', id: 'c1', txnId: 'BILL-1', amountPkr: 30000 });
    check('a link is not changed without a reason', r.status === 400 && /reason/.test(r.body.error), JSON.stringify(r));
    r = await post({ number: 'BK-L1', op: 'link', id: 'c1', txnId: 'BILL-1', amountPkr: 30000, reason: 'vendor credit note' });
    check('with a reason the allocated amount is adjusted', r.status === 200 && r.body.costs.components.c1 === 30000, JSON.stringify(r));
    r = await post({ number: 'BK-L2', op: 'unlink', id: 'c1', reason: 'wrong booking' });
    check('with a reason the link is removed, and the cost with it', r.status === 200
      && !r.body.costs.links && !r.body.costs.components.c1, JSON.stringify(r));
    check('the bill is still in the ledger', (await db.doc('finTxns/BILL-1').get()).exists);
    const tr = await (await fetch(`${base}/admin/booking-costs/bills?open=1`, { headers: { Authorization: 'Bearer x' } })).json();
    const t1 = (tr.bills || []).find((x) => x.id === 'BILL-1');
    check('the trail lists the bill with its vendor, bookings and what is left',
      t1 && t1.vendorName === 'Makkah Hotels Co' && t1.remainingPkr === 70000
        && t1.allocations.length === 1 && t1.allocations[0].booking === 'BK-L1'
        && !(tr.bills || []).some((x) => x.status === 'Cancelled'), JSON.stringify(tr));
    const acts = (await db.collection('activity').get()).docs.map((d) => d.data());
    check('the reasons are in the audit trail',
      acts.some((a) => a.action === 'booking cost unlinked from vendor bill' && /wrong booking/.test(a.detail))
        && acts.some((a) => a.action === 'booking cost link to vendor bill changed' && /vendor credit note/.test(a.detail)));
    const vb = require('../../functions/vendor-bill-reminder.js');
    const morning = new Date(Date.UTC(2026, 11, 19, 5, 0));
    let rem = await vb.runVendorBillReminder(db, { now: new Date(Date.UTC(2026, 11, 19, 3, 0)) });
    check('no reminder before 09:00 in Pakistan', rem.sent === false);
    rem = await vb.runVendorBillReminder(db, { now: morning });
    const note = (await db.doc('notifications/vendorbills_2026-12-19').get()).data();
    check('Accounts is told once a day which bills are unallocated', rem.sent && rem.count >= 1
      && note.dept === 'accounts' && /MKH-77/.test(note.body) && note.refPath === 'vendor-bills/unallocated', JSON.stringify(note));
    check('and not a second time', (await vb.runVendorBillReminder(db, { now: morning })).sent === false);
    await staff('linker@example.test', 'sales', { 'bookings.view': true, 'bookings.update': true },
      { costAccess: { add: true, view: true } });
    // The CEO's switches go through the server.
    const ca = async (as, body) => {
      who = as;
      const r = await fetch(`${base}/admin/cost-access`, { method: 'POST',
        headers: { Authorization: 'Bearer x', 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
      return { status: r.status, body: await r.json() };
    };
    const whoWas = who;
    r = await ca('linker@example.test', { email: 'linker@example.test', access: { add: true, post: true } });
    check('a staff login cannot switch cost permissions', r.status === 403, JSON.stringify(r));
    r = await ca('m.mukhtar.ali445@gmail.com', { email: 'linker@example.test', access: { add: true } });
    const la = (await db.doc('staff/linker@example.test').get()).data().costAccess;
    check('the CEO switches one off on the server, with an audit row', r.status === 200
      && la.custom === true && la.add === true && !la.view
      && (await db.collection('costAccessAudit').get()).size >= 1, JSON.stringify([r, la]));
    r = await ca('m.mukhtar.ali445@gmail.com', { email: 'acc@example.test', access: {} });
    const off = (await db.doc('staff/acc@example.test').get()).data().costAccess;
    who = 'acc@example.test';
    const refused = await fetch(`${base}/admin/booking-costs`, { headers: { Authorization: 'Bearer x' } });
    check('switch all off leaves an Accounts login with no cost action', r.status === 200
      && r.body.changes.length === 5 && Object.keys(off).join() === 'custom' && refused.status === 403, JSON.stringify([r, off, refused.status]));
    await ca('m.mukhtar.ali445@gmail.com', { email: 'linker@example.test', access: { add: true, view: true } });
    who = whoWas;
    // The owner's case: the cost was entered with the invoice. The
    // booking made from that invoice must show it, to a desk login too.
    await db.doc('confirmedBookings/BK-INV').set({ number: 'BK-INV', invoiceNumber: 'MF-INV-9',
      components: [{ id: 'inv1', kind: 'visa' }, { id: 'inv2', kind: 'visa' }] });
    await db.doc('finTxns/C1').set({ voucher: 'bill', partyId: 'V9', refNo: 'MF-INV-9-COST-1', amountPkr: 30000,
      description: 'Cost of invoice MF-INV-9 — Line 1: Visa — Makkah Hotels Co' });
    await db.doc('finTxns/C2').set({ voucher: 'bill', partyId: 'V9', refNo: 'MF-INV-9-COST-2', amountPkr: 31000, voided: true,
      description: 'Cost of invoice MF-INV-9 — Line 2: Visa' });
    r = await get();
    const bi = r.body.costs['BK-INV'];
    check('a cost posted with the invoice shows on its booking, with the vendor',
      bi && bi.components.inv1 === 30000 && bi.links.inv1.vendorName === 'Makkah Hotels Co'
        && bi.links.inv1.posted === true && bi.components.inv2 === undefined, JSON.stringify(bi));
    check('and nothing was written for it', !(await db.doc('bookingCosts/BK-INV').get()).exists);
    check('that bill is listed as fully allocated to its invoice',
      (await bills()).find((x) => x.id === 'C1').status === 'Fully allocated');
    // The sale the bill costed, as the sheet and the report show it:
    // passengers by name only, never a passport number or a gender. The
    // facts of a line are stored as {l, v} (InvoiceItem.toMap), and "Add
    // travellers" writes the passport into the title.
    await db.doc('invoices/MF-INV-9').set({ number: 'MF-INV-9', customerName: 'Sample Agency', partyType: 'b2b',
      items: [{ title: 'Umrah Visa · Sample Person One · Passport ZZ1234567', qty: 1, unitPkr: 50000,
        details: [{ l: 'Traveller 1', v: 'Sample Person One · Passport ZZ1234567 · Male' },
          { l: 'Traveller 2', v: 'Sample Person Two · Passport ZZ7654321 · Female' }] }] });
    // A line from a quotation names our selling rate, and a cost entered
    // on the invoice form names the booking and the customer.
    await db.doc('invoices/MF-INV-10').set({ number: 'MF-INV-10', customerName: 'Sample Agency', partyType: 'b2b',
      items: [{ title: 'Visa: Umrah visa - Adult x 2 @ SAR 555', qty: 1, unitPkr: 85470,
        details: [{ l: 'Travellers', v: '2' }] }] });
    await db.doc('finTxns/C10').set({ voucher: 'bill', partyId: 'V9', refNo: 'MF-INV-10-COST-1', amountPkr: 72380,
      currency: 'SAR', amountFx: 940, fxRate: 77,
      description: 'Cost of invoice MF-INV-10 — Visa — Makkah Hotels Co — Line 1: Visa: Umrah visa - Adult x 2 @ SAR 555 — '
        + 'SAR 470 per person × 2 persons = SAR 940 at 77 = PKR 72,380 — Booking MF-BKG-1 — Customer Sample Agency' });
    const sheet = async () => (await (await fetch(`${base}/admin/booking-costs/bills?vendorId=V9`,
      { headers: { Authorization: 'Bearer x' } })).json()).bills || [];
    const sc1 = (await sheet()).find((x) => x.id === 'C1');
    check('the sheet names the passengers of the costed line, and no passport number or gender',
      sc1 && sc1.passengers === 'Sample Person One, Sample Person Two'
        && !/ZZ1234567|ZZ7654321|Passport|Male/.test(JSON.stringify(sc1)), JSON.stringify(sc1));
    const vc1 = (await bills()).find((x) => x.id === 'C1');
    check('so does the vendor-bills list', vc1 && vc1.passengers === 'Sample Person One, Sample Person Two'
      && !/ZZ1234567|Passport/.test(JSON.stringify(vc1)), JSON.stringify(vc1));
    check('the service is the line as sold, without the passport in its title',
      sc1 && sc1.serviceTitle === 'Umrah Visa · Sample Person One' && vc1.serviceTitle === sc1.serviceTitle, JSON.stringify(sc1));
    // The sale side of a bill — the account it was sold to, the selling
    // figure, the invoice total — lined up with the cost is the profit:
    // the CEO and a login the CEO ticked `accounts.profit` by name
    // receive it; every other costing viewer gets the bill without it.
    check('a costing viewer without the profit tick gets no selling figure, account or invoice total',
      sc1 && !('sellingPkr' in sc1) && !('invoiceTotalPkr' in sc1) && !('accountName' in sc1)
        && vc1 && !('sellingPkr' in vc1) && !('invoiceTotalPkr' in vc1) && !('accountName' in vc1),
      JSON.stringify([sc1, vc1]));
    for (const row of [(await sheet()).find((x) => x.id === 'C10'), (await bills()).find((x) => x.id === 'C10')]) {
      check('nor does another field name them: no account in Passengers, no selling rate anywhere',
        row && row.serviceTitle === 'Visa: Umrah visa - Adult x 2' && row.passengers === ''
          && !/@ SAR|555/.test(JSON.stringify(row)), JSON.stringify(row));
    }
    await staff('profit@example.test', 'accounts', { 'accounts.view': true, 'accounts.profit': true });
    who = 'profit@example.test';
    const pc1 = (await sheet()).find((x) => x.id === 'C1');
    const pv1 = (await bills()).find((x) => x.id === 'C1');
    check('a login the CEO ticked accounts.profit sees them, on the sheet and the vendor-bills list',
      pc1 && pc1.sellingPkr === 50000 && pc1.invoiceTotalPkr === 50000 && pc1.accountName === 'Sample Agency'
        && pv1 && pv1.sellingPkr === 50000 && pv1.accountName === 'Sample Agency', JSON.stringify([pc1, pv1]));
    who = whoWas;
    r = await post({ number: 'BK-L2', op: 'link', id: 'c2', txnId: 'C1' });
    check('and cannot be given to another booking', r.status === 400 && /MF-INV-9/.test(r.body.error));
    who = 'sales@example.test';
    check('without a cost permission the bills are not listed',
      (await fetch(`${base}/admin/booking-costs/vendor-bills?vendorId=V9`, { headers: { Authorization: 'Bearer x' } })).status === 403);
  }
  await staff('offadder@example.test', 'sales', { 'bookings.update': true },
    { costAccess: { add: true }, enabled: false });
  who = 'offadder@example.test';
  check('a disabled login with the grant is refused',
    (await post({ number: 'BK-2', op: 'component', id: 'c2', costPkr: 5 })).status === 403);
  await staff('sysacc@example.test', 'accounts', {}, { role: 'systemAdmin' });
  who = 'sysacc@example.test';
  check('an Admin who works in Accounts does', (await get()).status === 200);
  who = 'm.mukhtar.ali445@gmail.com';
  check('and the CEO', (await get()).status === 200);
  srv.close();
}

console.log('\n4. the console never writes a cost to the booking');
{
  const model = readFileSync(`${ROOT}/lib/data/models/booking_crm.dart`, 'utf8');
  const toMaps = model.split('Map<String, dynamic> toMap() => {').slice(1).map((s) => s.split('};')[0]);
  check('no toMap in the booking model writes costPkr or otherCosts',
    toMaps.length > 0 && toMaps.every((m) => !m.includes("'costPkr'") && !m.includes("'otherCosts'")));
  const rules = readFileSync(`${ROOT}/firestore.rules`, 'utf8');
  check('no Firestore rule opens bookingCosts', !rules.includes('bookingCosts'));
  check('and there is no catch-all rule that would', !/match \/\{document=\*\*\}/.test(rules));
}

console.log('\n5. what a bill says of the line it costed');
{
  // One table for this module and the console's vendor statement: a
  // paper made on either side carries the same words.
  const { cases: table, typed } = JSON.parse(readFileSync(`${ROOT}/tool/rules/fixtures/costed-line-words.json`, 'utf8'));
  const db = memDb();
  await db.doc('parties/V1').set({ name: 'Sample Vendor', type: 'vendor' });
  const put = (ref, description, extra = {}) => db.doc(`finTxns/${ref}`).set({ voucher: 'bill', partyId: 'V1', refNo: ref,
    amountPkr: 36190, currency: 'SAR', amountFx: 470, fxRate: 77, date: '2026-12-22', approved: true, voided: false, description, ...extra });
  for (const [n, c] of table.entries()) {
    const N = `INV-T${n}`;
    const above = c.above || [];
    const line = `Line ${above.length + 1}`;
    await db.doc(`invoices/${N}`).set({ number: N, customerName: 'Sample Agency', partyType: 'b2b',
      items: [...above, c].map((x) => ({ title: x.title, qty: 1, unitPkr: 45000, details: x.details })) });
    // The three texts a cost bill has: from the console, from a posting,
    // and from a posted entry edited before 22 December (no line number).
    await put(`${N}-COST-1`, `Cost of invoice ${N} — Visa — Sample Vendor — ${line}: ${c.title} — `
      + 'SAR 470 per person × 1 person = SAR 470 at 77 = PKR 36,190');
    await put(`${N}-COST-2`, `Cost of invoice ${N} — ${line}: ${c.title} — Sample Vendor — `
      + 'PKR 36190 per person × 1 person = PKR 36190 — Bill B-9');
    await put(`${N}-COST-Emx1`, `Cost of invoice ${N} — ${c.title} — Sample Vendor — `
      + 'PKR 36190 per person × 1 person = PKR 36190');
  }
  const rows = await bc.allBills(db);
  const tagged = rows.filter((r) => /-COST-\d$/.test(r.refNo));
  const caseOf = (r) => table[Number(/INV-T(\d+)-/.exec(r.refNo)[1])];
  const wrong = tagged.filter((r) => r.serviceTitle !== caseOf(r).clean || r.passengers !== caseOf(r).names.join(', '));
  check(`service and passengers are the words of the shared table, all ${table.length} rows`,
    table.length >= 53 && tagged.length === table.length * 2 && !wrong.length,
    wrong.slice(0, 40).map((r) => `${caseOf(r).about}: "${r.serviceTitle}" | "${r.passengers}"`).join('\n        '));
  for (const [group, forms] of Object.entries(typed)) {
    const off = Object.entries(forms).filter(([words, names]) =>
      bc.costedNames({ details: [{ l: 'Traveller names', v: words }] }).join(' | ') !== names);
    check(`typed names, ${Object.keys(forms).length} forms: ${group}`, !off.length,
      off.slice(0, 20).map(([words, names]) => `${JSON.stringify(words)}: "${bc.costedNames({ details: [{ l: 'Traveller names', v: words }] }).join(' | ')}", not "${names}"`).join('\n        '));
  }
  const secret = /\bZZ|Pakistani|United Kingdom|\b(fe)?male\b|2031-|1990|35202-|@ (SAR|PKR)/i;
  // A name and a city that begin with Male are no gender.
  const leaks = rows.filter((r) => secret.test(JSON.stringify(r).replace(/Male Khan|Sample Resort, Male|Male, Sample Resort/g, '')));
  check('no passport, birth date, nationality, gender, CNIC or selling rate in any field of any row, the bill\'s own text included',
    !leaks.length, leaks.slice(0, 4).map((r) => `${r.refNo}: ${r.description}`).join('\n        '));
  const one = (ref) => rows.find((r) => r.refNo === ref) || {};
  check('the rest of the bill\'s text stays as written: its line, the vendor\'s working, his bill number',
    one('INV-T0-COST-1').description === 'Cost of invoice INV-T0 — Visa — Sample Vendor — Line 1: Umrah visa · Test Traveller One — '
        + 'SAR 470 per person × 1 person = SAR 470 at 77 = PKR 36,190'
      && one('INV-T0-COST-2').description === 'Cost of invoice INV-T0 — Line 1: Umrah visa · Test Traveller One — Sample Vendor — '
        + 'PKR 36190 per person × 1 person = PKR 36190 — Bill B-9',
    JSON.stringify([one('INV-T0-COST-1').description, one('INV-T0-COST-2').description]));
  // A clerk's own note is not the invoice's line: a hotel confirmation
  // looks like a passport number, a vendor's rate like ours.
  await put('INV-T17-COST-3', 'Cost of invoice INV-T17 — Hotel — Sample Vendor — Line 1: Umrah Visa — '
    + 'Total cost: PKR 36,190 — HCN12345 — 5 rooms @ SAR 94 — Booking MF-BKG-1 — Customer Sample Agency');
  const noted = (await bc.allBills(db)).find((r) => r.refNo === 'INV-T17-COST-3');
  check('a note on the bill is left alone, and is never a passenger',
    / — HCN12345 — 5 rooms @ SAR 94 — Booking MF-BKG-1 — Customer Sample Agency$/.test(noted.description) && noted.passengers === '',
    JSON.stringify(noted));

  // A reversal takes a bill out only while it stands itself.
  await db.doc('confirmedBookings/BK-R').set({ number: 'BK-R', invoiceNumber: 'INV-R', components: [{ id: 'inv1', kind: 'visa' }] });
  await db.doc('invoices/INV-R').set({ number: 'INV-R', customerName: 'Sample Agency', items: [{ title: 'Umrah Visa', qty: 1, unitPkr: 45000 }] });
  await put('INV-R-COST-1', 'Cost of invoice INV-R — Visa — Sample Vendor — Line 1: Umrah Visa', { amountPkr: 40000 });
  const after = async (reversal) => {
    if (reversal) await db.doc('finTxns/INV-R-COST-1-REV').set({ voucher: 'journal', partyId: 'V1', refNo: 'INV-R-COST-1-REV', amountPkr: 40000, ...reversal });
    const pick = (list) => list.find((r) => r.refNo === 'INV-R-COST-1').status;
    return [pick(await bc.allBills(db)), pick(await bc.vendorBills(db, 'V1')),
      ((await bc.readAll(db))['BK-R'] || { components: {} }).components.inv1 || 0].join(' | ');
  };
  const got = [await after(null), await after({ approved: true, voided: false }), await after({ approved: true, voided: true }),
    await after({ approved: false, voided: false })];
  check('no reversal: the bill stands, on the sheet, the vendor\'s list and the booking', got[0] === 'Fully allocated | Fully allocated | 40000', got[0]);
  check('reversed: it says so and the booking has no cost', got[1] === 'Reversed | Reversed | 0', got[1]);
  check('the reversal voided: the bill stands again in all three', got[2] === 'Fully allocated | Fully allocated | 40000', got[2]);
  check('a reversal waiting for approval counts as done in all three, as everywhere in the console',
    got[3] === 'Reversed | Reversed | 0', got[3]);
  // A login without "Approve postings" corrects a cost: the old bill's
  // reversal and the new bill wait together, and the cost shows once.
  await put('INV-R-COST-2', 'Cost of invoice INV-R — Visa — Sample Vendor — Line 1: Umrah Visa', { amountPkr: 35000, approved: false });
  const waiting = (await bc.allBills(db)).filter((r) => r.invoiceNumber === 'INV-R');
  const shown = waiting.filter((r) => !['Reversed', 'Cancelled'].includes(r.status));
  check('so a corrected cost that waits for approval shows once, at its new amount',
    shown.map((r) => `${r.refNo} ${r.status} ${r.amountPkr}`).join() === 'INV-R-COST-2 Pending approval 35000',
    waiting.map((r) => `${r.refNo} ${r.status} ${r.amountPkr}`).join());
  check('and nothing of the old bill is left to allocate',
    waiting.find((r) => r.refNo === 'INV-R-COST-1').remainingPkr === 0
      && !(await bc.allBills(db, { open: true })).some((r) => r.refNo === 'INV-R-COST-1'));
}

/** The Posting Center after a posting: visas for Test Traveller One, Two
 * and so on, on one invoice of Sample Agency, sold at [sold] and bought
 * from Sample Vendor at [bought]. The real routes, over memory. */
async function office(sold, bought) {
  const db = memDb();
  const app = createApp(db, { log, FieldValue, auth: { verifyIdToken: async () => ({ email: 'acc@example.test', email_verified: true }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const call = async (path, body) => {
    const headers = { Authorization: 'Bearer x', 'Content-Type': 'application/json' };
    const r = await fetch(`http://127.0.0.1:${srv.address().port}${path}`, body ? { method: 'POST', headers, body: JSON.stringify(body) } : { headers });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  await db.doc('staff/acc@example.test').set({ name: 'ZZ Test Desk', department: 'accounts', enabled: true, permsConfigured: true,
    perms: { 'accounts.view': true, 'accounts.post': true, 'accounts.profit': true } });
  await db.doc('parties/AG1').set({ name: 'Sample Agency', type: 'agent', enabled: true });
  await db.doc('parties/V1').set({ name: 'Sample Vendor', type: 'vendor', enabled: true });
  const people = ['One', 'Two', 'Three', 'Four', 'Five'].slice(0, sold.length);
  await call('/admin/posting/import', { service: 'visa', source: 'zz.csv', table: [
    ['Passenger name', 'Passport number', 'Nationality', 'Passport expiry', 'Visa type', 'Visa country'],
    ...people.map((n, i) => [`Test Traveller ${n}`, `ZZ200000${i + 1}`, 'Pakistani', '2031-05-01', 'Umrah', 'Saudi Arabia'])] });
  const rows = (await call('/admin/posting/rows?service=visa')).body.rows;
  const idOf = (n) => rows.find((x) => x.fields.name.endsWith(` ${n}`)).id;
  const each = (f) => Object.fromEntries(people.map((n, i) => [idOf(n), f(i)]));
  const posted = await call('/admin/posting/post', { ids: people.map(idOf), agentId: 'AG1',
    rates: each((i) => sold[i]), costs: each((i) => ({ vendorId: 'V1', costPkr: bought[i] })) });
  const N = posted.body.postings[0].invoice;
  const cost = (n, costPkr, more = {}) => call('/admin/posting/edit-posted', { id: idOf(n), fields: {},
    cost: { vendorId: 'V1', costPkr }, reason: 'the vendor charged less', ...more });
  return { db, call, N, idOf, posted, cost, close: () => srv.close() };
}

console.log('\n6. the cost of a posted entry changed afterwards');
{
  const { db, call, N, posted, cost, close } = await office(Array(5).fill(45000), Array(5).fill(36000));
  const edit = await cost('Three', 35000);
  const bills = [...db.store.entries()].filter(([k, v]) => k.startsWith('finTxns/') && v.voucher === 'bill').map(([, v]) => v);
  const made = bills.find((t) => t.refNo.startsWith(`${N}-COST-E`)) || {};
  check('the new bill names the line it is for, in the words of the first posting', posted.status === 200 && edit.status === 200
    && made.description === `Cost of invoice ${N} — Line 3: Umrah visa — Test Traveller Three — Sample Vendor — `
      + 'PKR 35000 per person × 1 person = PKR 35000', JSON.stringify([edit.body, made.description]));
  const row = ((await call('/admin/booking-costs/bills')).body.bills || []).find((x) => x.refNo === made.refNo) || {};
  check('so the report gives it its own traveller and its own sale, not the whole invoice',
    row.passengers === 'Test Traveller Three' && row.serviceTitle === 'Umrah visa — Test Traveller Three'
      && row.sellingPkr === 45000 && row.invoiceTotalPkr === 225000, JSON.stringify(row));
  const { uncostedInvoices } = require('../../functions/uncosted-reminder.js');
  const missing = uncostedInvoices([{ id: N, ...db.store.get(`invoices/${N}`) }], bills);
  check('and Accounts is not asked for that cost a second time', missing.length === 0, JSON.stringify(missing));
  close();
}

console.log('\n7. a line taken off the invoice after its costs were entered');
{
  const { db, call, N, cost, close } = await office([41000, 42000, 43000], [31000, 32000, 33000]);
  await cost('Three', 33500);
  const items = () => db.store.get(`invoices/${N}`).items;
  const save = (list) => db.doc(`invoices/${N}`).set({ ...db.store.get(`invoices/${N}`), items: list });
  const list = async () => ((await call('/admin/booking-costs/bills')).body.bills || [])
    .filter((r) => r.status !== 'Cancelled').sort((x, y) => x.amountPkr - y.amountPkr);
  const told = (r) => `${r.amountPkr}: ${r.passengers}, sold ${r.sellingPkr}, line ${r.line}`;
  const first = (await list()).map(told).join(' | ');
  check('each cost with its own traveller, sale and line', first === '31000: Test Traveller One, sold 41000, line 1 | '
    + '32000: Test Traveller Two, sold 42000, line 2 | 33500: Test Traveller Three, sold 43000, line 3', first);
  // As the invoice form does it: saved without the line, then synced.
  await save(items().slice(1));
  await call('/admin/posting/sync-invoice', { number: N });
  const after = (await list()).map(told).join(' | ');
  check('Traveller One taken off: the later costs keep their own traveller, sale and line',
    after === '32000: Test Traveller Two, sold 42000, line 1 | 33500: Test Traveller Three, sold 43000, line 2', after);
  const third = (await list()).find((r) => r.amountPkr === 33500);
  check('the bill\'s own text stays as it was posted', / — Line 3: Umrah visa — Test Traveller Three — /.test(third.description), third.description);

  // Entered in the console on an invoice typed by hand. The text of a bill
  // says the title of its line as it was that day.
  await db.doc('invoices/INV-H').set({ number: 'INV-H', customerName: 'Sample Agency', items: [
    { title: 'Umrah visa', qty: 1, unitPkr: 50000, details: [{ l: 'Traveller', v: 'Test Traveller Six' }] },
    { title: 'Umrah visa — Test Traveller Seven', qty: 1, unitPkr: 60000, details: [{ l: 'Traveller', v: 'Test Traveller Seven' }] },
    { title: 'Hotel', qty: 1, unitPkr: 70000, details: [] },
    { title: 'Hotel', qty: 1, unitPkr: 80000, details: [] }] });
  const told1 = async (line, title) => {
    await db.doc('finTxns/INV-H-COST-1').set({ voucher: 'bill', partyId: 'V1', refNo: 'INV-H-COST-1', amountPkr: 1000, approved: true, voided: false,
      description: `Cost of invoice INV-H — Visa — Sample Vendor — Line ${line}: ${title} — Total cost: PKR 1,000` });
    const r = (await list()).find((x) => x.refNo === 'INV-H-COST-1');
    return `${r.passengers || '-'}, ${r.sellingPkr}, ${r.line}`;
  };
  const got = [];
  for (const [line, title] of [[3, 'Umrah visa'], [3, 'Umrah visa — Test Traveller Seven'], [1, 'Umrah visa — Test Traveller Seven'],
    [2, 'Umrah visa'], [3, 'Hotel'], [4, 'Hotel'], [2, 'A title changed since'], [9, 'A title changed since']]) got.push(await told1(line, title));
  check('a title that begins like another line\'s still finds its own line',
    got.slice(0, 3).join(' | ') === 'Test Traveller Six, 50000, 1 | Test Traveller Seven, 60000, 2 | '
      + 'Test Traveller Seven, 60000, 2', got.slice(0, 3).join(' | '));
  // "Line 2: Umrah visa", and line 2 is "Umrah visa — Test Traveller Seven": a name typed into it since, as when the
  // passports of a group come in. Both number and title point there, and no longer to the first line (24 Dec).
  check('the line with its number that says its title and more is its line', got[3] === 'Test Traveller Seven, 60000, 2', got[3]);
  check('two lines with one title are told apart by the number, as before', got.slice(4, 6).join(' | ') === '-, 70000, 3 | -, 80000, 4', got.slice(4, 6).join(' | '));
  check('a title found nowhere: the numbered line, or the whole invoice when there is none, as before',
    got.slice(6).join(' | ') === 'Test Traveller Seven, 60000, 2 | -, 260000, 0', got.slice(6).join(' | '));
  close();
}

console.log('\n8. the costs of a cancelled invoice');
{
  // Cancelling voids the invoice's own entries. What a vendor is owed for
  // it stands until Accounts takes it back.
  const { db, call, N, close } = await office([41000, 42000], [31000, 32000]);
  await db.doc('finTxns/WHOLE').set({ voucher: 'bill', partyId: 'V1', refNo: `${N}-COST-9`, amountPkr: 5000, approved: true, voided: false,
    description: `Cost of invoice ${N} — Visa — Sample Vendor` });
  const sold = async () => ((await call('/admin/booking-costs/bills')).body.bills || []).sort((x, y) => x.amountPkr - y.amountPkr)
    .map((r) => `${r.status} ${r.amountPkr}, ${r.passengers || '-'}, sold ${r.sellingPkr} of ${r.invoiceTotalPkr}`).join(' | ');
  const before = await sold();
  check('while it stands, each bill carries its sale', before === 'Fully allocated 5000, -, sold 83000 of 83000 | '
    + 'Fully allocated 31000, Test Traveller One, sold 41000 of 83000 | Fully allocated 32000, Test Traveller Two, sold 42000 of 83000', before);
  await db.doc(`invoices/${N}`).update({ status: 'cancelled' });
  const after = await sold();
  check('cancelled: it sold nothing, and the costs still stand with their travellers', after === 'Fully allocated 5000, -, sold 0 of 0 | '
    + 'Fully allocated 31000, Test Traveller One, sold 0 of 0 | Fully allocated 32000, Test Traveller Two, sold 0 of 0', after);
  close();
}

console.log('\n9. a vendor\'s bill leaves his account once');
{
  // Removing or correcting a cost in Costs and vendors writes one entry
  // beside the bill (buildCostReversal); the bill itself stays as it is.
  // The Posting Center voids bills. A bill must never leave both ways.
  const scene = async () => {
    const o = await office([45000, 45000], [36000, 36000]);
    const bill = (n) => o.db.store.get(`finTxns/${o.db.store.get(`postingRows/${o.idOf(n)}`).cost.bill}`);
    return { ...o, bill,
      row: (n) => o.db.store.get(`postingRows/${o.idOf(n)}`),
      // What the vendor is owed: his approved entries that are not voided.
      owed: () => [...o.db.store].filter(([k, t]) => k.startsWith('finTxns/') && t.partyId === 'V1' && t.voided !== true && t.approved !== false)
        .reduce((s, [, t]) => s + (t.creditAccountId === 'ap' ? t.amountPkr : 0) - (t.debitAccountId === 'ap' ? t.amountPkr : 0), 0),
      takeBack: (n, more = {}) => o.db.doc(`finTxns/${bill(n).refNo}-REV`).set({ voucher: 'journal', date: bill(n).date,
        debitAccountId: 'ap', creditAccountId: bill(n).debitAccountId, amountPkr: bill(n).amountPkr, partyId: 'V1', invoiceId: o.N,
        refNo: `${bill(n).refNo}-REV`, description: `Reversal of ${bill(n).refNo} — ${bill(n).description}`, approved: true, voided: false, ...more }),
      edit: (n, body) => o.call('/admin/posting/edit-posted', { id: o.idOf(n), fields: {}, reason: 'a correction', ...body }) };
  };
  const SAID = 'The cost of this entry was changed or removed in Costs and vendors. Change it there. Nothing was changed.';
  const said = (r) => `${r.status} ${JSON.stringify(r.body).slice(0, 200)}`;

  let s = await scene();
  check('two visas bought at 36,000 each: he is owed 72,000', s.owed() === 72000, `${s.owed()}`);
  await s.takeBack('One');
  let was = JSON.stringify([...s.db.store]);
  let r = await s.cost('One', 34000);
  check('one cost removed in Costs and vendors, then changed in the Posting Center: refused, and says where',
    r.status === 400 && r.body.error === SAID, said(r));
  check('nothing was written, he is owed the other 36,000', JSON.stringify([...s.db.store]) === was && s.owed() === 36000, `${s.owed()}`);
  r = await s.edit('One', { cost: null });
  check('taking the vendor off is refused the same way', r.status === 400 && r.body.error === SAID && s.owed() === 36000, `${said(r)}, owed ${s.owed()}`);
  r = await s.edit('One', { fields: { name: 'Test Traveller One Corrected' }, cost: { vendorId: 'V1', costPkr: 36000 } });
  check('his name can still be corrected with the cost as it was', r.status === 200 && s.owed() === 36000, `${said(r)}, owed ${s.owed()}`);
  s.close();

  s = await scene();
  await s.cost('One', 35000);
  await s.takeBack('One');
  r = await s.cost('One', 34000);
  check('the same when that cost had been changed in the Posting Center before', r.status === 400 && s.owed() === 36000, `${said(r)}, owed ${s.owed()}`);
  s.close();

  s = await scene();
  await s.takeBack('One', { approved: false });
  r = await s.cost('One', 34000);
  check('refused too while the removal waits for approval', r.status === 400 && s.owed() === 72000, `${said(r)}, owed ${s.owed()}`);
  s.close();

  s = await scene();
  await s.takeBack('One', { voided: true });
  r = await s.cost('One', 34000);
  check('the removal voided: the bill stands again and its cost can be changed', r.status === 200 && s.owed() === 70000, `${said(r)}, owed ${s.owed()}`);
  s.close();

  s = await scene();
  await s.takeBack('One');
  r = await s.call('/admin/posting/reverse', { invoice: s.N, reason: 'wrong agent' });
  check('the posting reversed: done as before, and he is owed nothing', r.status === 200 && r.body.rows === 2 && s.owed() === 0, `${said(r)}, owed ${s.owed()}`);
  check('both entries are free again, each with its cost and no bill', ['One', 'Two'].every((n) =>
    s.row(n).posting === null && s.row(n).cost.costPkr === 36000 && s.row(n).cost.bill === ''));
  r = await s.call('/admin/posting/post', { ids: ['One', 'Two'].map(s.idOf), agentId: 'AG1' });
  check('posted again: 72,000 once more', r.status === 200 && s.owed() === 72000, `${said(r)}, owed ${s.owed()}`);
  s.close();

  s = await scene();
  await s.takeBack('One');
  await s.db.doc(`invoices/${s.N}`).update({ items: s.db.store.get(`invoices/${s.N}`).items.slice(1) });
  r = await s.call('/admin/posting/sync-invoice', { number: s.N });
  check('the traveller taken off the invoice: back to Unposted, and the other 36,000 is still owed',
    r.status === 200 && r.body.unposted.length === 1 && s.owed() === 36000, `${said(r)}, owed ${s.owed()}`);
  await s.db.doc(`invoices/${s.N}`).update({ status: 'cancelled' });
  r = await s.call('/admin/posting/sync-invoice', { number: s.N });
  check('the invoice cancelled: a bill that still stood is voided as before', r.body.unposted.length === 1 && s.owed() === 0, `${said(r)}, owed ${s.owed()}`);
  s.close();

  s = await scene();
  await s.takeBack('One');
  await s.db.doc(`invoices/${s.N}`).update({ items: s.db.store.get(`invoices/${s.N}`).items.slice(1) });
  r = await s.call('/admin/posting/reconcile', { ids: [s.idOf('One')] });
  check('the same from the list of stuck rows', r.status === 200 && r.body.unposted === 1 && s.owed() === 36000, `${said(r)}, owed ${s.owed()}`);
  s.close();

  s = await scene();
  await s.takeBack('One');
  r = await s.call('/admin/posting/manual-resolve', { id: s.idOf('One'), action: 'unpost' });
  check('put back by hand from the manual check: the other 36,000 is still owed', r.status === 200 && s.owed() === 36000, `${said(r)}, owed ${s.owed()}`);
  r = await s.call('/admin/posting/manual-resolve', { id: s.idOf('Two'), action: 'unpost' });
  check('and a bill that still stood is voided as before', r.status === 200 && s.owed() === 0, `${said(r)}, owed ${s.owed()}`);
  s.close();
}

console.log(`\nbookingcosts: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
