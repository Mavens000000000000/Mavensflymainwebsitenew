/**
 * Sales confirms an invoice: the sale enters the customer ledger at
 * once, through the server; money received stays with Accounts.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/invoiceledger.test.mjs
 */
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const { totals, postInvoiceSale, appliedByExcess = async () => null } =
  require('../../functions/invoice-ledger.js');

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
  'Rs 20,000 received on MF-INV-20261214-0020 stands on the account of Sample Agency One, '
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
console.log('\nAn invoice whose department is corrected after it was paid');
// The database holds every entry against the department of its invoice
// (invoiceDeptAgrees): the receipt and the vendor's bill that stayed on the
// old one could be neither ticked nor voided any more, by anybody.
await db.doc('invoices/inv30').set({ ...invoice, number: 'MF-INV-20261214-0030' });
await post(SALES, 'inv30');
await db.doc('finTxns/r30').set({ ...receipt, refNo: 'MF-RCP-20261214-0030-P20000',
  partyId: 'x', invoiceId: 'inv30', dept: 'umrah', reconciled: true });
await db.doc('finTxns/b30').set({ voucher: 'bill', refNo: 'MF-INV-20261214-0030-COST-1',
  amountPkr: 9000, date: '2026-12-15T06:00:00.000Z', debitAccountId: 'cos_umrah',
  creditAccountId: 'ap', partyId: 'v', invoiceId: 'inv30', dept: 'umrah',
  voided: false, approved: false });
await db.doc('finTxns/other30').set({ ...receipt, refNo: 'MF-RCP-20261214-0031',
  invoiceId: 'inv31', dept: 'umrah' });
const all30 = async () => (await txns()).filter((x) => x.invoiceId === 'inv30');
const without = (rows) => JSON.stringify(rows.map(({ dept, ...rest }) => rest));
const were = without(await all30());
await db.doc('invoices/inv30').set({ ...invoice, number: 'MF-INV-20261214-0030',
  dept: 'visas' });
r = await post(SALES, 'inv30');
check('its sale, its tax, its receipt and its vendor\'s bill follow it', r.status === 200
  && JSON.stringify((await all30()).map((x) => x.dept)) === JSON.stringify(
    ['visas', 'visas', 'visas', 'visas']), JSON.stringify((await all30()).map((x) => x.dept)));
check('nothing else of the receipt and the bill changes, and no other entry',
  without((await all30()).slice(2)) === JSON.stringify(JSON.parse(were).slice(2))
  && (await db.doc('finTxns/other30').get()).data().dept === 'umrah');

// ── Money applied with Excess Amount (21 December 2026, LINK-01) ─────
//
// It raises the invoice's Paid and is in the ledger since the day it came
// in. Read as an advance, the invoice was stamped "PKR 150,000 received
// with this invoice is waiting for Accounts to verify", which is false.
console.log('\nMoney applied with Excess Amount is not an advance');
{
  const XS = 'MF-INV-261219-0001';
  await db.doc('parties/AG1').set({ name: 'Gill Travel', type: 'agent', phone: '0300-7777777',
    phoneKey: '3007777777', nameKey: 'gill travel', enabled: true });
  const gill = { ...invoice, number: XS, partyType: 'b2b', agentId: 'AG1', customerName: 'Gill Travel',
    agencyName: 'Gill Travel', phone: '0300-7777777', items: [{ title: 'Umrah package x 2', qty: 1, unitPkr: 300000 }],
    discountPkr: 0, taxPkr: 0, paidPkr: 250000, status: 'partial', createdBy: ACC,
    createdAt: '2026-12-19T05:00:00.000Z' };
  const onAccount = { voucher: 'receipt', refNo: 'MF-VCH-261220-000077', amountPkr: 150000, partyId: 'AG1',
    debitAccountId: 'bank', creditAccountId: 'ar_agents', date: '2026-12-20T05:00:00.000Z', voided: false,
    description: 'Gill Travel deposit', invoiceAllocations: [{ invoiceNumber: XS, amountPkr: 150000 }] };
  await db.doc('invoices/xs1').set(gill);
  await db.doc('finTxns/xs1rcp').set({ voucher: 'receipt', refNo: 'MF-RCP-261219-0001-P100000', amountPkr: 100000,
    partyId: 'AG1', invoiceId: 'xs1', debitAccountId: 'bank', creditAccountId: 'ar', voided: false });
  await db.doc('finTxns/onacc1').set(onAccount);
  const stamped = async (id) => (await db.doc(`invoices/${id}`).get()).data();
  const partyCount = async () => (await db.collection('parties').get()).docs.length;
  const partiesBefore = await partyCount();

  r = await post(ACC, 'xs1');
  let saved = await stamped('xs1');
  check('the audit\'s invoice has nothing waiting for Accounts', r.status === 200
    && r.body.advancePending === false && saved.ledgerPending === false && saved.ledgerError === '',
    JSON.stringify({ b: r.body, e: saved.ledgerError }));
  await db.doc('finTxns/onacc1').set({ ...onAccount, voided: true });
  r = await post(ACC, 'xs1');
  saved = await stamped('xs1');
  check('nor when that voucher was voided since: it counts until it is taken off',
    r.body.advancePending === false && saved.ledgerPending === false, saved.ledgerError);
  // Taken off: Paid is still 250,000 on this copy, so the rest is waiting.
  await db.doc('finTxns/onacc1').set({ ...onAccount, invoiceAllocations: [] });
  r = await post(ACC, 'xs1');
  saved = await stamped('xs1');
  check('money no receipt and no voucher covers is still said to wait',
    r.body.advancePending === true && saved.ledgerError.startsWith('Rs 150,000 received'), saved.ledgerError);

  // A riyal invoice: rupees applied on account, as on live (D16).
  await db.doc('invoices/xs3').set({ ...gill, number: 'MF-INV-261219-0003', currency: 'SAR', fxRate: '75',
    totalFx: 4000, rateSource: 'quotation', paidPkr: 75000,
    items: [{ title: 'Umrah package', qty: 1, unitPkr: 300000, unitFx: 4000 }] });
  await db.doc('finTxns/onacc3').set({ ...onAccount, refNo: 'MF-VCH-261220-000079', amountPkr: 75000,
    invoiceAllocations: [{ invoiceNumber: 'MF-INV-261219-0003', amountPkr: 75000 }] });
  r = await post(ACC, 'xs3');
  saved = await stamped('xs3');
  check('a riyal invoice counts rupees applied to it the same way', r.status === 200
    && r.body.advancePending === false && saved.ledgerPending === false,
    JSON.stringify({ b: r.body, e: saved.ledgerError }));

  // The account is found by phone, by name and among six of one name.
  for (let i = 1; i <= 6; i++) {
    await db.doc(`parties/N${i}`).set({ name: 'Muhammad Ali', type: 'customer', phoneKey: `30011111${i}0`,
      nameKey: 'muhammad ali', enabled: true });
  }
  await db.doc('invoices/xs4').set({ ...gill, number: 'MF-INV-261219-0004', partyType: 'b2c', agentId: '',
    customerName: 'Muhammad Ali', agencyName: '', phone: '', paidPkr: 40000,
    items: [{ title: 'Umrah visa', qty: 1, unitPkr: 90000 }] });
  await db.doc('finTxns/onacc4').set({ ...onAccount, partyId: 'N6', amountPkr: 40000,
    invoiceAllocations: [{ invoiceNumber: 'MF-INV-261219-0004', amountPkr: 40000 }] });
  r = await post(ACC, 'xs4');
  saved = await stamped('xs4');
  check('money of the sixth account with the customer\'s name is found',
    r.body.advancePending === false, saved.ledgerError);
  check('and no account was made on the way', await partyCount() === partiesBefore + 6);

  // The accounts cannot be searched: the sale posts, the flag is raised as
  // it was before, and nothing else happens.
  await db.doc('finTxns/onacc1').set(onAccount);
  const noSearch = { ...db, collection: (n) => (n !== 'parties' ? db.collection(n) : {
    ...db.collection(n), doc: (i) => db.collection(n).doc(i),
    where: () => ({ get: async () => { throw new Error('no answer'); } }) }) };
  const out = await postInvoiceSale(noSearch, 'xs1', { email: ACC, all: true });
  check('when the accounts cannot be read the invoice is flagged, not refused',
    out.status === 200 && out.body.posted === true && out.body.advancePending === true, JSON.stringify(out.body));
}

console.log('\nThe cases the console is held to as well (excessmoney.fixtures.json)');
{
  const shared = JSON.parse(readFileSync(new URL('./excessmoney.fixtures.json', import.meta.url), 'utf8'));
  check('there are cases', shared.cases.length > 8);
  for (const c of shared.cases) {
    const own = memDb();
    await own.doc('parties/AG1').set({ name: 'Gill Travel', type: 'agent', enabled: true });
    const inv = { ...invoice, number: shared.invoice, partyType: 'b2b', agentId: 'AG1', customerName: 'Gill Travel',
      phone: '', items: [{ title: 'Umrah package x 2', qty: 1, unitPkr: 400000 }], discountPkr: 0, taxPkr: 0,
      paidPkr: c.paidPkr, status: 'partial' };
    await own.doc('invoices/i1').set(inv);
    for (const [i, x] of c.receipts.entries()) {
      await own.doc(`finTxns/r${i}`).set({ voucher: 'receipt', voided: false, partyId: 'AG1', invoiceId: 'i1', ...x });
    }
    for (const [i, x] of c.vouchers.entries()) {
      await own.doc(`finTxns/v${i}`).set({ voided: false, partyId: 'AG1', ...x });
    }
    if (c.liveAdvancePkr > 0) {
      await own.doc('finTxns/adv').set({ voucher: 'receipt', refNo: `${shared.invoice}-ADV`, voided: false,
        partyId: 'AG1', invoiceId: 'i1', amountPkr: c.liveAdvancePkr });
    }
    const applied = await appliedByExcess(own, inv, 'AG1');
    const out = await postInvoiceSale(own, 'i1', { email: ACC, all: true });
    const said = (await own.doc('invoices/i1').get()).data().ledgerError;
    const waits = c.expect.advancePkr > 0 && !(c.liveAdvancePkr > 0);
    check(c.name, applied === c.expect.appliedPkr && out.status === 200 && out.body.advancePending === waits
      && (!waits || said.startsWith(`Rs ${c.expect.advancePkr.toLocaleString('en-US')} received`)),
      JSON.stringify({ applied, b: out.body, said }));
    const adv = (await own.doc('finTxns/adv').get()).data();
    check('  its advance entry is not touched by the server',
      (adv ? adv.amountPkr : 0) === c.liveAdvancePkr && !(adv && adv.voided));
  }
}

srv.close();
console.log(`\ninvoiceledger: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
