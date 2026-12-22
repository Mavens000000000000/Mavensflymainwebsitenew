/**
 * Sales confirms an invoice: the sale enters the customer ledger at
 * once, through the server; money received stays with Accounts.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/invoiceledger.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const { totals } = require('../../functions/invoice-ledger.js');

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
const post = async (as, id) => {
  who = as;
  const r = await fetch(`${base}/admin/invoice-ledger`, { method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer x' },
    body: JSON.stringify({ id }) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const txns = async () => (await db.collection('finTxns').get()).docs.map((d) => d.data());

const SALES = 'sana@example.test', OTHER = 'bilal@example.test', OPS = 'omar@example.test',
  ACC = 'nida@example.test';
await db.doc(`staff/${SALES}`).set({ department: 'sales', enabled: true });
await db.doc(`staff/${OTHER}`).set({ department: 'sales', enabled: true });
await db.doc(`staff/${OPS}`).set({ department: 'operations', enabled: true });
await db.doc(`staff/${ACC}`).set({ department: 'accounts', enabled: true });
const invoice = { number: 'MF-INV-20261214-0001', kind: 'invoice', partyType: 'b2c',
  customerName: 'Ahmed Raza', phone: '0300-1234567', email: '', dept: 'umrah',
  items: [{ title: 'Umrah package', qty: 2, unitPkr: 250000 }], discountPkr: 10000,
  discountPct: 0, marginPkr: 0, taxPkr: 5000, paidPkr: 0, status: 'unpaid',
  createdBy: SALES, createdAt: '2026-12-14T06:00:00.000Z' };
await db.doc('invoices/inv1').set(invoice);

console.log('\nSales confirms an invoice');
check('the figures are the invoice\'s own', JSON.stringify(totals(invoice)) ===
  JSON.stringify({ total: 495000, tax: 5000, revenue: 490000, paid: 0 }));
let r = await post(OPS, 'inv1');
check('a desk that cannot raise invoices is refused', r.status === 403);
r = await post(OTHER, 'inv1');
check('another salesperson cannot confirm it', r.status === 403);
check('and nothing was posted', (await txns()).length === 0);
r = await post(SALES, 'inv1');
check('its own salesperson confirms it', r.status === 200 && r.body.posted === true, JSON.stringify(r.body));
let t = await txns();
const sale = t.find((x) => x.voucher === 'sale');
const tax = t.find((x) => x.refNo === 'MF-INV-20261214-0001-TAX');
check('the sale is in the ledger at revenue, against the receivable',
  sale && sale.amountPkr === 490000 && sale.debitAccountId === 'ar_customers' &&
  sale.creditAccountId === 'sales_umrah' && sale.approved === true && sale.invoiceId === 'inv1');
check('the tax is a liability, not revenue',
  tax && tax.voucher === 'journal' && tax.amountPkr === 5000 && tax.creditAccountId === 'taxes_payable');
check('on the invoice\'s own date', sale.date === '2026-12-14T06:00:00.000Z');
const parties = (await db.collection('parties').get()).docs;
check('the customer has a ledger account', parties.length === 1 && sale.partyId === parties[0].id
  && parties[0].data().phoneKey === '3001234567');
check('nothing is left waiting', (await db.doc('invoices/inv1').get()).data().ledgerPending === false);

r = await post(SALES, 'inv1');
check('confirming again posts nothing twice', r.status === 200 && (await txns()).length === 2);

await db.doc('invoices/inv1').set({ ...invoice, taxPkr: 0,
  items: [{ title: 'Umrah package', qty: 2, unitPkr: 300000 }] });
r = await post(SALES, 'inv1');
t = await txns();
check('an edited invoice moves its sale entry', t.find((x) => x.voucher === 'sale').amountPkr === 590000);
check('and tax taken off is taken out of the ledger',
  t.find((x) => x.refNo.endsWith('-TAX')).voided === true);

await db.doc('invoices/inv2').set({ ...invoice, number: 'MF-INV-20261214-0002', paidPkr: 100000 });
r = await post(SALES, 'inv2');
check('money taken with the invoice is left for Accounts',
  r.body.advancePending === true && !(await txns()).some((x) => x.voucher === 'receipt'));
check('and the invoice says so',
  /100,000/.test((await db.doc('invoices/inv2').get()).data().ledgerError));
check('the same customer is not created twice', (await db.collection('parties').get()).docs.length === 1);

await db.doc('invoices/inv3').set({ ...invoice, number: 'MF-INV-20261214-0003', status: 'cancelled' });
r = await post(SALES, 'inv3');
check('a cancelled invoice posts nothing', r.status === 200 && r.body.posted === false);
r = await post(ACC, 'inv2');
check('Accounts may post any invoice', r.status === 200);
r = await post(SALES, 'nope');
check('an unknown invoice is a plain 404', r.status === 404);

console.log('\nA saved travel agent chosen on the invoice');
await db.doc('parties/agentK').set({ name: 'Karwan Travels', type: 'agent', phone: '', enabled: true });
await db.doc('parties/vendorV').set({ name: 'Saudia', type: 'vendor', enabled: true });
await db.doc('invoices/inv9').set({ ...invoice, number: 'MF-INV-20261214-0009', partyType: 'b2b',
  customerName: 'Typed differently', phone: '', agentId: 'agentK' });
r = await post(SALES, 'inv9');
check('the sale lands on that agent\'s ledger, whatever was typed',
  (await txns()).find((x) => x.refNo === 'MF-INV-20261214-0009').partyId === 'agentK');
await db.doc('invoices/inv10').set({ ...invoice, number: 'MF-INV-20261214-0010', partyType: 'b2b',
  customerName: 'Sneaky', phone: '', agentId: 'vendorV' });
r = await post(SALES, 'inv10');
check('under the Travel Agents sub-head of the chart',
  (await txns()).find((x) => x.refNo === 'MF-INV-20261214-0009').debitAccountId === 'ar_agents');
check('an id that is not an agent account is not trusted',
  (await txns()).find((x) => x.refNo === 'MF-INV-20261214-0010').partyId !== 'vendorV');

console.log('\nAn invoice that goes to another agent with money received on it');
await db.doc('parties/agentN').set({ name: 'Sample Agency One', type: 'agent', phone: '', enabled: true });
await db.doc('parties/agentS').set({ name: 'Sample Agency Two', type: 'agent', phone: '', enabled: true });
const onOne = { ...invoice, number: 'MF-INV-20261214-0020', partyType: 'b2b',
  customerName: 'Sample Agency One', phone: '', agentId: 'agentN' };
const onTwo = { ...onOne, customerName: 'Sample Agency Two', agentId: 'agentS', paidPkr: 20000 };
const receipt = { voucher: 'receipt', refNo: 'MF-RCP-20261214-0020-P20000', amountPkr: 20000,
  date: '2026-12-15T06:00:00.000Z', debitAccountId: 'bank', creditAccountId: 'ar_agents',
  partyId: 'agentN', invoiceId: 'inv20', voided: false, approved: true };
const of20 = async () => (await txns()).filter((x) => /-0020/.test(x.refNo))
  .map((x) => `${x.refNo.slice(3)} ${x.partyId} ${x.amountPkr}`).sort();
// Raised on the first agent, 20,000 received, then saved for the second.
const given = async (rcp) => {
  await db.doc('invoices/inv20').set(onOne);
  await post(ACC, 'inv20');
  await db.doc('finTxns/r20').set({ ...receipt, ...rcp });
  await db.doc('invoices/inv20').set(onTwo);
};
await given({});
r = await post(SALES, 'inv20');
check('the sale does not leave without the money', r.status === 409 && r.body.moneyStays === true);
check('and nothing in the ledger moved', JSON.stringify(await of20()) === JSON.stringify([
  'INV-20261214-0020 agentN 490000', 'INV-20261214-0020-TAX agentN 5000',
  'RCP-20261214-0020-P20000 agentN 20000']), JSON.stringify(await of20()));
check('the answer names the amount, the account and what to do', r.body.error ===
  'PKR 20,000 received on MF-INV-20261214-0020 stands on the account of Sample Agency One, '
  + 'so the ledger entries stay there. Ask Accounts to open the invoice and save it: they '
  + 'are asked whether the money goes to the new account too.', r.body.error);
await given({ partyId: 'agentS' });
r = await post(SALES, 'inv20');
check('the money moved with it: the sale follows', r.status === 200 && JSON.stringify(await of20())
  === JSON.stringify(['INV-20261214-0020 agentS 490000', 'INV-20261214-0020-TAX agentS 5000',
    'RCP-20261214-0020-P20000 agentS 20000']), JSON.stringify(await of20()));
await given({ invoiceId: '', offInvoice: 'MF-INV-20261214-0020' });
r = await post(SALES, 'inv20');
check('the money left on account: the sale goes, the money stays', r.status === 200
  && JSON.stringify(await of20()) === JSON.stringify(['INV-20261214-0020 agentS 490000',
    'INV-20261214-0020-TAX agentS 5000', 'RCP-20261214-0020-P20000 agentN 20000']),
JSON.stringify(await of20()));
await given({ voided: true });
r = await post(SALES, 'inv20');
check('a voided receipt holds nothing back', r.status === 200
  && (await of20())[0] === 'INV-20261214-0020 agentS 490000', JSON.stringify(await of20()));

srv.close();
console.log(`\ninvoiceledger: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
