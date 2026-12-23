/**
 * One invoice number, one invoice, one sale entry.
 *
 * Retail invoices, agent invoices and bulk postings to an agent all
 * print `MF-INV-YYYYMMDD-NNNN`. They once drew from two daily counters,
 * so two invoices of one day shared a number, the second sale entry
 * replaced the first, and reversing one voided the other.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/invoicenumber.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const { dayKey, formatDocNumber } = require('../../functions/doc-number.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

const db = memDb();
const log = { info() {}, warn() {}, error() {} };
let who = '';
const app = createApp(db, { log,
  auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const base = `http://127.0.0.1:${srv.address().port}`;
const call = async (as, path, body) => {
  who = as;
  const headers = { Authorization: 'Bearer x' };
  const r = await fetch(`${base}${path}`, body === undefined ? { headers } : { method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const doc = (path) => db.store.get(path);
const sales = () => [...db.store.entries()]
  .filter(([k, v]) => k.startsWith('finTxns/') && v.voucher === 'sale')
  .map(([k, v]) => ({ id: k.slice(8), ...v }));
const saleOf = (number) => sales().filter((t) => t.refNo === number);

const SALES = 'sana@example.test', ACC = 'accounts.desk@example.test', CEO_OFF = 'omar@example.test';
await db.doc(`staff/${SALES}`).set({ department: 'sales', enabled: true });
await db.doc(`staff/${CEO_OFF}`).set({ department: 'operations', enabled: true });
await db.doc(`staff/${ACC}`).set({ name: 'Accounts', department: 'accounts', enabled: true,
  permsConfigured: true, perms: { 'accounts.view': true, 'accounts.post': true, 'invoices.create': true } });
await db.doc('parties/AG1').set({ name: 'Al Noor Travels', type: 'agent', phone: '0300-1112223', enabled: true });
const at = new Date().toISOString();
const invoice = (number, over = {}) => ({ number, kind: 'invoice', partyType: 'b2c',
  customerName: 'Ahmed Raza', phone: '0300-1234567', email: '', dept: 'umrah',
  items: [{ title: 'Umrah package', qty: 1, unitPkr: 300000 }], discountPkr: 0,
  discountPct: 0, marginPkr: 0, taxPkr: 0, paidPkr: 0, status: 'unpaid',
  createdBy: SALES, createdAt: at, ...over });

console.log('\n1. a retail invoice and an agent invoice on the same day');
const n1 = (await call(SALES, '/admin/next-invoice-number', {})).body.number;
const n2 = (await call(SALES, '/admin/next-invoice-number', { b2b: true })).body.number;
check('both keep the format MF-INV-YYYYMMDD-NNNN',
  [n1, n2].every((n) => /^MF-INV-\d{8}-\d{4}$/.test(n)), `${n1} ${n2}`);
check('and they are two different numbers', n1 && n2 && n1 !== n2, `${n1} ${n2}`);
await db.doc('invoices/retail1').set(invoice(n1));
await db.doc('invoices/agent1').set(invoice(n2, { partyType: 'b2b', customerName: 'Al Noor Travels',
  phone: '0300-1112223', agentId: 'AG1', dept: 'ticketing',
  items: [{ title: 'Air tickets', qty: 1, unitPkr: 900000 }] }));
let r = await call(SALES, '/admin/invoice-ledger', { id: 'retail1' });
check('the retail invoice is posted', r.status === 200 && r.body.posted === true, JSON.stringify(r.body));
r = await call(SALES, '/admin/invoice-ledger', { id: 'agent1' });
check('the agent invoice is posted', r.status === 200 && r.body.posted === true, JSON.stringify(r.body));
check('both sales are in the ledger, each with its own amount and invoice',
  sales().length === 2
  && saleOf(n1).length === 1 && saleOf(n1)[0].amountPkr === 300000 && saleOf(n1)[0].invoiceId === 'retail1'
  && saleOf(n2).length === 1 && saleOf(n2)[0].amountPkr === 900000 && saleOf(n2)[0].invoiceId === 'agent1',
  JSON.stringify(sales().map((t) => [t.id, t.refNo, t.amountPkr, t.invoiceId])));
check('the sale entry is keyed on the invoice, not on its number',
  !!doc('finTxns/sale_retail1') && !!doc('finTxns/sale_agent1')
  && !doc(`finTxns/sale_${n1}`) && !doc(`finTxns/sale_${n2}`));

console.log('\n2. a bulk posting to an agent on the same day');
const SHEET = [['Traveller name', 'Passport No', 'Nationality', 'Passport expiry', 'Visa country', 'Visa type', 'Agent', 'Sale amount (PKR)'],
  ['Ali Raza', 'AB1234567', 'Pakistani', '2031-05-01', 'Saudi Arabia', 'Umrah', 'Al Noor Travels', '45,000'],
  ['Sara Raza', 'AB1234568', 'Pakistani', '2031-05-01', 'Saudi Arabia', 'Umrah', 'Al Noor Travels', '55,000']];
await call(ACC, '/admin/posting/import', { service: 'visa', source: 'g.xlsx', table: SHEET });
let rows = (await call(ACC, '/admin/posting/rows?service=visa')).body.rows;
const idOf = (name) => rows.find((x) => x.fields.name === name).id;
const first = await call(ACC, '/admin/posting/post', { ids: [idOf('Ali Raza')] });
const p = (first.body.postings || [])[0] || {};
check('the posting takes a third number of the same series',
  /^MF-INV-\d{8}-\d{4}$/.test(p.invoice || '') && ![n1, n2].includes(p.invoice), JSON.stringify(first.body));
check('three sales in the ledger, none replaced',
  sales().length === 3 && saleOf(n1)[0].amountPkr === 300000 && saleOf(n2)[0].amountPkr === 900000
  && saleOf(p.invoice).length === 1 && saleOf(p.invoice)[0].amountPkr === 45000,
  JSON.stringify(sales().map((t) => [t.refNo, t.amountPkr])));
const rev = await call(ACC, '/admin/posting/reverse', { invoice: p.invoice, reason: 'wrong agent' });
check('the posting is reversed', rev.status === 200 && saleOf(p.invoice)[0].voided === true, JSON.stringify(rev.body));
check('and neither other sale nor invoice is touched',
  saleOf(n1)[0].voided === false && saleOf(n2)[0].voided === false
  && doc('invoices/retail1').status === 'unpaid' && doc('invoices/agent1').status === 'unpaid');

console.log('\n3. a number that is already taken is refused, never overwritten');
await db.doc('invoices/retail2').set(invoice(n1, { customerName: 'Somebody Else',
  items: [{ title: 'Hotel', qty: 1, unitPkr: 70000 }] }));
r = await call(SALES, '/admin/invoice-ledger', { id: 'retail2' });
check('a second invoice with a used number is refused in words',
  r.status === 409 && r.body.error.includes(n1) && /already/.test(r.body.error), JSON.stringify(r));
check('the first invoice\'s sale is as it was, and no second one was written',
  saleOf(n1).length === 1 && saleOf(n1)[0].amountPkr === 300000 && saleOf(n1)[0].invoiceId === 'retail1'
  && /Ahmed Raza/.test(saleOf(n1)[0].description));
r = await call(SALES, '/admin/invoice-ledger', { id: 'retail1' });
check('the first invoice can still be saved again', r.status === 200 && saleOf(n1).length === 1);

// An invoice from before the fix that holds the number the counter
// gives out next, with its sale entry under the old key.
const day = dayKey(new Date());
const last = Number(doc(`counters/invoices-${day}`).n);
const taken = formatDocNumber('MF-INV', day, last + 1);
await db.doc('invoices/old1').set(invoice(taken, { customerName: 'Old Customer' }));
await db.doc(`finTxns/sale_${taken}`).set({ voucher: 'sale', refNo: taken, amountPkr: 300000,
  invoiceId: 'old1', partyId: 'c1', voided: false, description: 'old sale' });
const before = JSON.stringify(doc(`finTxns/sale_${taken}`));
const clash = await call(ACC, '/admin/posting/post', { ids: [idOf('Sara Raza')] });
const p2 = (clash.body.postings || [])[0] || {};
check('a posting steps over a number that is already used',
  clash.status === 200 && clash.body.failed.length === 0 && /^MF-INV-\d{8}-\d{4}$/.test(p2.invoice || '')
  && p2.invoice !== taken && saleOf(p2.invoice).length === 1 && saleOf(p2.invoice)[0].amountPkr === 55000,
  JSON.stringify(clash.body));
check('the old sale entry is untouched and no invoice was written over it',
  JSON.stringify(doc(`finTxns/sale_${taken}`)) === before && !doc(`invoices/${taken}`)
  && doc('invoices/old1').customerName === 'Old Customer');

console.log('\n4. the list of invoices that share a number');
const snapshot = () => JSON.stringify([...db.store.entries()].filter(([k]) => !k.startsWith('activity/')));
const frozen = snapshot();
check('a selling desk cannot read it', (await call(SALES, '/admin/invoice-number-duplicates')).status === 403);
check('nor another department', (await call(CEO_OFF, '/admin/invoice-number-duplicates')).status === 403);
const dup = await call(ACC, '/admin/invoice-number-duplicates');
const g = (dup.body.groups || []).find((x) => x.number === n1);
check('Accounts reads it', dup.status === 200 && dup.body.groups.length === 1, JSON.stringify(dup.body).slice(0, 300));
check('the shared number lists both invoices with customer and amount',
  g && g.invoices.length === 2
  && g.invoices.some((i) => i.id === 'retail1' && i.customerName === 'Ahmed Raza' && i.totalPkr === 300000)
  && g.invoices.some((i) => i.id === 'retail2' && i.customerName === 'Somebody Else' && i.totalPkr === 70000),
  JSON.stringify(g));
check('and the ledger entries on that number, with the invoice each belongs to',
  g && g.entries.length === 1 && g.entries[0].id === 'sale_retail1' && g.entries[0].invoiceId === 'retail1'
  && g.entries[0].amountPkr === 300000 && g.entries[0].voided === false, JSON.stringify(g && g.entries));
check('an invoice without a sale entry is named', g && g.invoices.find((i) => i.id === 'retail2').hasSale === false
  && g.invoices.find((i) => i.id === 'retail1').hasSale === true);
check('a number used once is not listed', !dup.body.groups.some((x) => x.number === n2));
check('reading the list changes nothing', snapshot() === frozen);

console.log('\n5. records from before the fix');
{
  const { nextInvoiceNumber, returnInvoiceNumber } = require('../../functions/doc-number.js');
  const d2 = memDb();
  const day2 = dayKey(new Date('2026-12-10T08:00:00Z'));
  await d2.doc(`counters/invoices-${day2}`).set({ n: 3 });
  await d2.doc(`counters/invoices-b2b-${day2}`).set({ n: 7 });
  const now = new Date('2026-12-10T09:00:00Z');
  const got = await Promise.all([1, 2, 3].map(() => nextInvoiceNumber(d2, { now })));
  check('on the day of the change the series continues past both old counters',
    JSON.stringify(got.sort()) === JSON.stringify([8, 9, 10].map((n) => formatDocNumber('MF-INV', day2, n))),
    JSON.stringify(got));
  check('and the old agent counter is left as it was',
    d2.store.get(`counters/invoices-b2b-${day2}`).n === 7);

  // Drawn for a posting that somebody else had done in the meantime.
  const back = [];
  for (const n of [got[1], got[2], got[2], `MF-QTN-${day2}-0009`, 'MF-INV-20200101-0001', '']) back.push(await returnInvoiceNumber(d2, n));
  check('a number that was put on nothing goes back: the last one, once, and no other', JSON.stringify(back) === '[false,true,false,false,false,false]', JSON.stringify(back));
  const next = [await nextInvoiceNumber(d2, { now }), await nextInvoiceNumber(d2, { now })];
  check('the next invoice gets it, and the one after it the next', JSON.stringify(next) === JSON.stringify([10, 11].map((n) => formatDocNumber('MF-INV', day2, n))), JSON.stringify(next));

  // A posting whose sale entry was replaced by a retail invoice's.
  const old = 'MF-INV-20261201-0002';
  await db.doc(`invoices/${old}`).set({ number: old, kind: 'invoice', partyType: 'b2b',
    customerName: 'Al Noor Travels', paidPkr: 0, status: 'unpaid', postingRef: 'MF-PST-20261201-0001' });
  await db.doc('postingRows/oldrow').set({ service: 'visa', agentId: 'AG1', agentName: 'Al Noor Travels',
    fields: { name: 'Old Row', salePkr: 45000 },
    posting: { ref: 'MF-PST-20261201-0001', invoice: old, txn: `sale_${old}`, amountPkr: 45000 } });
  await db.doc(`finTxns/sale_${old}`).set({ voucher: 'sale', refNo: old, amountPkr: 250000,
    invoiceId: 'retail-old', voided: false, description: 'the retail invoice that took its place' });
  const rv = await call(ACC, '/admin/posting/reverse', { invoice: old, reason: 'posted to the wrong agent' });
  check('reversing such a posting does not void the retail sale sitting at its key',
    rv.status === 200 && doc(`finTxns/sale_${old}`).voided === false
    && doc(`invoices/${old}`).status === 'cancelled', JSON.stringify(rv.body));
}

srv.close();
console.log(`\ninvoicenumber: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
