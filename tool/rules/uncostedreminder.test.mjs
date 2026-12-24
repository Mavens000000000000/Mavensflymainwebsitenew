// Once a day Accounts is told which sales have no vendor cost.
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const ur = require('../../functions/uncosted-reminder.js');
const { costPlaces } = require('../../functions/cost-places.js');
let pass = 0, fail = 0;
const check = (name, cond, extra = '') => { if (cond) { pass++; console.log(`  ok    ${name}`); } else { fail++; console.log(`  FAIL  ${name} ${extra}`); } };

const inv = (number, items, extra = {}) => ({ number, kind: 'invoice', customerName: `Cust ${number}`, status: 'unpaid', createdAt: '2026-12-01T05:00:00.000Z', items, ...extra });
// A bill says the number and the title of its line: the bill of a hotel is not the cost of the ticket that stands there now.
const TITLES = { A: ['Hotel', 'Visa'], B: ['Ticket'], C: ['Tour'], G: ['Umrah'] };
const bill = (number, line, extra = {}) => ({ voucher: 'bill', refNo: `${number}-COST-${line}`,
  description: `${number} — Line ${line}: ${TITLES[number][line - 1] || 'Hotel'}`, amountPkr: 100, ...extra });
const invoices = [
  inv('A', [{ title: 'Hotel', qty: 2, unitPkr: 50000 }, { title: 'Visa', unitPkr: 30000 }]),
  inv('B', [{ title: 'Ticket', qty: 1, unitPkr: 90000 }], { createdAt: '2026-11-20T05:00:00.000Z' }),
  inv('C', [{ title: 'Tour', qty: 1, unitPkr: 70000 }]),
  inv('D', [{ title: 'x', unitPkr: 5 }], { status: 'cancelled' }),
  inv('E', [{ title: 'x', unitPkr: 5 }], { kind: 'receipt' }),
  inv('F', []),
  inv('G', [{ title: 'Umrah', qty: 1, unitPkr: 10000 }]),
];
const txns = [
  bill('A', 1),
  bill('C', 1),
  bill('B', 1, { voided: true }),
  bill('G', 1), { voucher: 'journal', refNo: 'G-COST-1-REV' },
  { voucher: 'sale', refNo: 'A', description: 'A — Line 2: Visa' },
];
const rows = ur.uncostedInvoices(invoices, txns);
const of = (n) => rows.find((r) => r.number === n);
check('a part-costed invoice lists what is left', of('A').lines === 1 && of('A').missingSalePkr === 30000, JSON.stringify(of('A')));
check('a voided cost bill costs nothing', of('B').missingSalePkr === 90000);
check('a fully costed invoice is not listed', !of('C'));
check('cancelled invoices, receipts and empty invoices are not sales to cost', !of('D') && !of('E') && !of('F'));
check('a reversed cost bill no longer stands', of('G').missingSalePkr === 10000);
// Which line a cost is for is one rule (cost-places.js, its table in costplaces.test.mjs).
const on = (description) => costPlaces(['Visa', 'Tour', 'Hotel'], '', [{ t: { refNo: 'X-COST-1', description }, stands: true }]).get('X-COST-1').join();
check('the line number is read as the console reads it', on('X — Line 3: a title of that day') === '2' && on('no line') === '' && on('X — Line 0: y') === '');

const text = ur.reminderText(rows, '2026-12-12');
check('the words: how many, how much, the oldest first', text.title === '3 sales with no vendor cost entered'
  && text.body.includes('Rs 130,000') && /Oldest: B Cust B \(22 days\), A Cust A \(11 days\)/.test(text.body), JSON.stringify(text));
check('one sale reads as one', ur.reminderText([rows[0]], '2026-12-12').title === '1 sale with no vendor cost entered');
check('nothing to say when every sale is costed', ur.reminderText([], '2026-12-12') === null);

const db = memDb();
for (const i of invoices) await db.doc(`invoices/${i.number}`).set(i);
let n = 0; for (const t of txns) await db.doc(`finTxns/t${n++}`).set(t);
const at = (iso) => ({ now: new Date(iso) });
let r = await ur.runUncostedReminder(db, at('2026-12-12T03:30:00Z')); // 08:30 in Pakistan
check('before 09:00 in Pakistan nothing is sent', r.sent === false && (await db.collection('notifications').get()).docs.length === 0);
r = await ur.runUncostedReminder(db, at('2026-12-12T04:05:00Z')); // 09:05
const note = (await db.doc('notifications/uncosted_2026-12-12').get()).data();
check('from 09:00 the day\'s reminder goes to Accounts', r.sent === true && r.count === 3 && note.dept === 'accounts' && note.toEmail === ''
  && note.refPath === 'reports/uncosted' && Array.isArray(note.readBy) && note.title.startsWith('3 sales'), JSON.stringify(note));
check('it names no cost or profit figure, only what was sold', !/cost of|margin/i.test(note.body));
r = await ur.runUncostedReminder(db, at('2026-12-12T09:00:00Z'));
check('a second run the same day sends nothing', r.sent === false && (await db.collection('notifications').get()).docs.length === 1);
r = await ur.runUncostedReminder(db, at('2026-12-12T20:30:00Z')); // 01:30 on the 13th in Pakistan
check('after midnight in Pakistan it waits for 09:00 again', r.sent === false);
r = await ur.runUncostedReminder(db, at('2026-12-13T05:00:00Z'));
check('the next day has its own', r.sent === true && (await db.collection('notifications').get()).docs.length === 2);
for (const number of ['A', 'B', 'G']) for (const line of [1, 2]) await db.doc(`finTxns/c${number}${line}`).set(bill(number, line, { refNo: `${number}-COST-${line}-b` }));
r = await ur.runUncostedReminder(db, at('2026-12-14T05:00:00Z'));
check('with every sale costed there is no reminder', r.sent === false && (await db.collection('notifications').get()).docs.length === 2);
// A cost can be a vendor bill of its own, linked to the service on the booking: the console counts it (linkedInvoiceLinesProvider).
for (const [number, items] of [['H', [{ title: 'Hotel', unitPkr: 80000 }]], ['J', [{ title: 'Hotel', unitPkr: 60000 }, { title: 'Visa', unitPkr: 20000 }]]]) {
  await db.doc(`invoices/${number}`).set(inv(number, items));
  await db.doc(`confirmedBookings/BK-${number}`).set({ number: `BK-${number}`, invoiceNumber: number, components: number === 'H'
    ? [{ id: 'c0', kind: 'hotel', status: 'cancelled' }, { id: 'c1', kind: 'hotel' }] : [{ id: 'inv1', kind: 'hotel' }, { id: 'inv2', kind: 'visa' }] });
  await db.doc(`bookingCosts/BK-${number}`).set({ components: {}, links: { [number === 'H' ? 'c1' : 'inv2']: { txnId: 'vb1', refNo: 'VB-1', vendorId: 'V1', amountPkr: 70000 } } });
}
invoices.push({}, {});
r = await ur.runUncostedReminder(db, at('2026-12-15T05:00:00Z'));
const linked = (await db.doc('notifications/uncosted_2026-12-15').get()).data() || {};
check('a service costed by a vendor bill linked on its booking is no missing cost', r.count === 1 && String(linked.title).startsWith('1 sale ')
  && String(linked.body).includes('Rs 60,000') && String(linked.body).includes('J Cust J'), JSON.stringify([r, linked]));
check('the reminder writes nothing else', (await db.collection('invoices').get()).docs.length === invoices.length);
const index = readFileSync(new URL('../../server/index.js', import.meta.url), 'utf8');
check('the server runs it on a timer', /runUncostedReminder\(db\)/.test(index) && /setInterval\(remindUncosted/.test(index));
console.log(`\nuncostedreminder: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
