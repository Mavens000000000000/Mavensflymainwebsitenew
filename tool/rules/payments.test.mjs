/**
 * Payments submitted by Sales and verified by Accounts, the status of a
 * transaction, and reconciliation.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/payments.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');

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
const SALES = 'sana@example.test', SALES2 = 'bilal@example.test', TICK = 'tick@example.test',
  ACC = 'nida@example.test', MGR = 'imran@example.test', OPS = 'omar@example.test';
await db.doc(`staff/${SALES}`).set({ name: 'Sana Khalid', department: 'sales', enabled: true, permsConfigured: true, perms: {} });
await db.doc(`staff/${SALES2}`).set({ name: 'Bilal Aziz', department: 'sales', enabled: true, permsConfigured: true, perms: {} });
await db.doc(`staff/${TICK}`).set({ name: 'Tick Desk', department: 'ticketing', enabled: true, permsConfigured: true, perms: {} });
await db.doc(`staff/${ACC}`).set({ name: 'Nida Akram', department: 'accounts', enabled: true, permsConfigured: true, perms: {} });
await db.doc(`staff/${MGR}`).set({ name: 'Imran Manager', department: 'sales', role: 'systemAdmin', enabled: true });
await db.doc(`staff/${OPS}`).set({ name: 'Omar Farooq', department: 'operations', enabled: true, permsConfigured: true, perms: {} });
const INV = 'MF-INV-B2B-1';
await db.doc(`invoices/${INV}`).set({ number: INV, kind: 'invoice', customerName: 'Al Noor Travels',
  partyType: 'b2b', totalPkr: 500000, paidPkr: 0, status: 'unpaid', createdBy: SALES, relatedNumber: 'MF-QT-9' });
await db.doc('invoices/MF-INV-X').set({ number: 'MF-INV-X', kind: 'invoice', totalPkr: 1000, paidPkr: 0, status: 'cancelled' });
await db.doc('parties/V1').set({ name: 'Saudia', type: 'vendor' });
const pay = { invoice: INV, amountPkr: 200000, paidOn: '2026-12-01', method: 'Bank Transfer', reference: 'TRX-1001',
  account: 'HBL Main', receiptName: 'slip.pdf',
  receiptDataUri: `data:application/pdf;base64,${Buffer.from('%PDF slip').toString('base64')}` };

{
  const ps = require('../../functions/payment-submissions.js');
  check('an invoice total is its lines less discounts plus margin and tax',
    ps.invoiceTotal({ items: [{ title: 'A', qty: 2, unitPkr: 100000 }, { title: 'B', unitPkr: 50000 }],
      discountPct: 10, discountPkr: 5000, marginPkr: 20000, taxPkr: 1000 }) === 241000);
}
console.log('\n1. Sales submits; nothing counts as received');
let r = await call(OPS, '/admin/payments/submit', pay);
check('a login without invoice permissions cannot submit', r.status === 403);
for (const [name, body] of [
  ['no amount', { ...pay, amountPkr: 0 }],
  ['more than the invoice', { ...pay, amountPkr: 500001 }],
  ['a future date', { ...pay, paidOn: '2099-01-01' }],
  ['no method', { ...pay, method: 'Cheque' }],
  ['a bank transfer with no reference', { ...pay, reference: '' }],
  ['a cancelled invoice', { ...pay, invoice: 'MF-INV-X', amountPkr: 10 }],
  ['an unknown invoice', { ...pay, invoice: 'NOPE' }],
  ['a receipt that is a program', { ...pay, receiptDataUri: 'data:application/x-msdownload;base64,AAAA' }],
]) {
  r = await call(SALES, '/admin/payments/submit', body);
  check(`${name} is refused in plain words`, r.status === 400 && /[A-Z].*\.$/.test(r.body.error), JSON.stringify(r.body));
}
r = await call(SALES, '/admin/payments/submit', pay);
check('Sales submits Rs 200,000 with the receipt', r.status === 200 && /^PS-/.test(r.body.id), JSON.stringify(r.body));
const id = r.body.id;
{
  const n = (await db.collection('notifications').get()).docs.map((d) => d.data());
  check('Accounts are told at once: one notification, to the Accounts department',
    n.length === 1 && n[0].dept === 'accounts' && n[0].event === 'payment.submitted'
    && n[0].title === 'Payment waiting to verify' && /200,000/.test(n[0].body), JSON.stringify(n));
}
r = await call(SALES, '/admin/payments/submit', pay);
check('the same reference twice is refused', r.status === 400 && /already/.test(r.body.error));
r = await call(SALES, '/admin/payments/submit', { ...pay, amountPkr: 300001, reference: 'TRX-1002' });
check('pending payments count against what is still open', r.status === 400 && /300,000/.test(r.body.error), r.body.error);
check('the invoice is untouched', (await db.doc(`invoices/${INV}`).get()).data().paidPkr === 0);
check('the ledger is untouched', (await db.collection('finTxns').get()).docs.length === 0);
r = await call(SALES, `/admin/transaction-status?invoice=${INV}`);
check('Sales sees Verification pending', r.status === 200 && r.body.status.badges.payment === 'Verification pending'
  && r.body.status.pendingPkr === 200000 && r.body.status.paidPkr === 0);
check('Sales sees the quotation it came from', r.body.status.quotation === 'MF-QT-9');
check('Sales is not shown vendor, ledger or reconciliation',
  r.body.status.badges.vendor === undefined && r.body.status.ledger === undefined && r.body.status.vendors === undefined
  && r.body.status.costPkr === undefined);
r = await call(TICK, '/admin/payments');
check('another department does not see the submission', r.status === 200 && r.body.payments.length === 0);
r = await call(SALES2, '/admin/payments');
check('the same department does', r.body.payments.length === 1);
r = await call(TICK, `/admin/payments/receipt?id=${id}`);
check('nor can it open the receipt', r.status === 404);
r = await call(TICK, `/admin/transaction-status?invoice=${INV}`);
check('nor read the status of an invoice that is not its department\'s or its own',
  r.status === 404 && !r.body.status && !r.body.payments, JSON.stringify(r.body));
{
  const n = (await db.collection('paymentSubmissions').get()).docs.length;
  r = await call(TICK, '/admin/payments/submit', { ...pay, reference: 'TRX-TICK-1' });
  check('nor hand in a payment on it', r.status === 400 && (await db.collection('paymentSubmissions').get()).docs.length === n, JSON.stringify(r.body));
  await db.doc(`invoices/${INV}`).set({ dept: 'ticketing' }, { merge: true });
  r = await call(TICK, `/admin/transaction-status?invoice=${INV}`);
  check('an invoice of its own department it does read', r.status === 200 && !!r.body.status);
  await db.doc(`invoices/${INV}`).set({ dept: '' }, { merge: true });
}

console.log('\n2. Accounts decides');
r = await call(SALES, '/admin/payments/decide', { id, action: 'verify' });
check('Sales cannot verify its own payment', r.status === 403);
r = await call(MGR, '/admin/payments/decide', { id, action: 'verify' });
check('a manager outside Accounts cannot verify', r.status === 403);
r = await call(ACC, '/admin/payments?open=1');
check('Accounts sees it in the queue', r.body.payments.length === 1 && r.body.canVerify === true);
r = await call(ACC, `/admin/payments/receipt?id=${id}`);
check('and opens the receipt', r.status === 200 && r.body.name === 'slip.pdf');
r = await call(ACC, '/admin/payments/decide', { id, action: 'evidence' });
check('asking for evidence needs words', r.status === 400);
r = await call(ACC, '/admin/payments/decide', { id, action: 'evidence', note: 'Slip is unreadable' });
check('Accounts asks for more evidence', r.status === 200);
r = await call(SALES, `/admin/transaction-status?invoice=${INV}`);
check('Sales sees Evidence requested and why', r.body.status.badges.payment === 'Evidence requested'
  && r.body.payments[0].note === 'Slip is unreadable');
r = await call(ACC, '/admin/payments/decide', { id, action: 'verify' });
check('it cannot be verified while evidence is awaited', r.status === 400);
r = await call(SALES, '/admin/payments/evidence', { id, receiptName: 'slip2.png',
  receiptDataUri: `data:image/png;base64,${Buffer.from('png').toString('base64')}` });
check('Sales adds the evidence', r.status === 200);
r = await call(ACC, '/admin/payments/decide', { id, action: 'verify' });
check('verify without a ledger voucher asks for the posting first', r.status === 200 && r.body.needsPosting === true);
check('and the submission stays pending', (await db.doc(`paymentSubmissions/${id}`).get()).data().status === 'pending');
// What the Accounts console posts through the existing ledger path.
await db.doc('finTxns/s1').set({ voucher: 'sale', invoiceId: INV, refNo: INV, amountPkr: 500000, date: '2026-12-01T00:00:00Z', createdBy: ACC });
await db.doc('finTxns/r1').set({ voucher: 'receipt', invoiceId: INV, refNo: `${INV}-R1`, amountPkr: 200000,
  description: `Payment ${INV} via Bank Transfer · Ref: ${id} TRX-1001`, date: '2026-12-01T00:00:00Z', createdBy: ACC });
await db.doc(`invoices/${INV}`).set({ paidPkr: 200000, status: 'partial' }, { merge: true });
r = await call(ACC, '/admin/payments/decide', { id, action: 'verify' });
check('with the voucher in the ledger it is verified', r.status === 200 && r.body.verified === true);
const sub = (await db.doc(`paymentSubmissions/${id}`).get()).data();
check('who verified, when, and against which receipt are kept',
  sub.status === 'verified' && sub.decidedBy === 'Nida Akram' && !!sub.decidedAt && sub.receiptNumber === `${INV}-R1`);
r = await call(ACC, '/admin/payments/decide', { id, action: 'verify' });
check('verifying twice changes nothing', r.status === 200 && r.body.verified === true
  && (await db.doc(`paymentSubmissions/${id}`).get()).data().history.length === sub.history.length);
r = await call(ACC, '/admin/payments/decide', { id, action: 'reject', note: 'x' });
check('a verified payment cannot be rejected', r.status === 400);

r = await call(SALES, '/admin/payments/submit', { ...pay, amountPkr: 150000, reference: 'TRX-2002' });
const id2 = r.body.id;
r = await call(ACC, '/admin/payments/decide', { id: id2, action: 'reject' });
check('a rejection needs a reason', r.status === 400);
r = await call(ACC, '/admin/payments/decide', { id: id2, action: 'reject', note: 'Not in the bank statement' });
check('Accounts rejects the second payment', r.status === 200);
const s2 = (await db.doc(`paymentSubmissions/${id2}`).get()).data();
check('the rejected payment keeps its history and reason', s2.status === 'rejected' && s2.note === 'Not in the bank statement' && s2.history.length === 2);
r = await call(SALES, `/admin/transaction-status?invoice=${INV}`);
check('Sales sees Partially paid, Rs 300,000 outstanding, Accounts posted',
  r.body.status.badges.payment === 'Partially paid' && r.body.status.outstandingPkr === 300000
  && r.body.status.badges.invoice === 'Accounts posted');

console.log('\n3. Accounts sees the postings and reconciles');
await db.doc('finTxns/c1').set({ voucher: 'bill', invoiceId: INV, refNo: `${INV}-COST-1`, amountPkr: 320000, partyId: 'V1',
  description: 'Tickets', date: '2026-12-02T00:00:00Z', createdBy: ACC });
await db.doc('finTxns/c2').set({ voucher: 'bill', invoiceId: INV, refNo: `${INV}-COST-2`, amountPkr: 50000, partyId: 'V1',
  description: 'Wrong', date: '2026-12-02T00:00:00Z', createdBy: ACC });
await db.doc('finTxns/c2r').set({ voucher: 'journal', invoiceId: INV, refNo: `${INV}-COST-2-REV`, amountPkr: 50000, date: '2026-12-02T00:00:00Z' });
r = await call(ACC, `/admin/transaction-status?invoice=${INV}`);
const st = r.body.status;
check('Accounts sees the sale and receipt vouchers', st.ledger.sale.ref === INV && st.ledger.receipts.length === 1);
check('and each vendor bill with the vendor name, less the reversed one',
  st.vendors.length === 1 && st.vendors[0].vendor === 'Saudia' && st.costPkr === 320000);
check('but not the profit: that is the CEO\'s, and whoever the CEO ticked', !('profitPkr' in st));
check('and that nothing is out of step', st.problems.length === 0, JSON.stringify(st.problems));
r = await call(MGR, `/admin/transaction-status?invoice=${INV}`);
check('the manager sees posting and reconciliation badges but not costs or profit',
  r.body.status.badges.vendor === 'Cost posted' && r.body.status.vendors === undefined && r.body.status.profitPkr === undefined);
r = await call(SALES, '/admin/transaction-reconcile', { invoice: INV, action: 'reconcile' });
check('Sales cannot reconcile', r.status === 403);
r = await call(SALES, '/admin/payments/submit', { ...pay, amountPkr: 1000, reference: 'TRX-3003' });
const id3 = r.body.id;
r = await call(ACC, '/admin/transaction-reconcile', { invoice: INV, action: 'reconcile' });
check('a transaction with a payment waiting cannot be reconciled', r.status === 400 && /waiting/.test(r.body.error));
await call(ACC, '/admin/payments/decide', { id: id3, action: 'reject', note: 'Duplicate' });
r = await call(ACC, '/admin/transaction-reconcile', { invoice: INV, action: 'exception' });
check('an exception needs words', r.status === 400);
r = await call(ACC, '/admin/transaction-reconcile', { invoice: INV, action: 'reconcile' });
check('Accounts reconciles', r.status === 200);
r = await call(ACC, `/admin/transaction-status?invoice=${INV}`);
check('the badge reads Reconciled, with who and when', r.body.status.badges.reconciliation === 'Reconciled'
  && r.body.status.recon.by === 'Nida Akram');
await db.doc(`invoices/${INV}`).set({ paidPkr: 250000 }, { merge: true });
r = await call(ACC, `/admin/transaction-status?invoice=${INV}`);
check('an invoice figure the ledger does not hold is reported', r.body.status.problems.some((p) => /ledger has/.test(p)));

console.log('\n4. Money applied with Excess Amount is money the ledger has');
{
  // The audit's invoice: Rs 100,000 received on it, and Rs 150,000 of the
  // agent's money on account applied to it.
  const GILL = 'MF-INV-261219-0001';
  await db.doc('parties/AG1').set({ name: 'Gill Travel', type: 'agent', nameKey: 'gill travel' });
  await db.doc('quotations/MF-QT-7').set({ customer: 'Gill Travel', preparedBy: 'Sana Khalid', status: 'approved' });
  await db.doc(`invoices/${GILL}`).set({ number: GILL, kind: 'invoice', partyType: 'b2b', agentId: 'AG1',
    customerName: 'Gill Travel', totalPkr: 300000, paidPkr: 250000, status: 'partial', createdBy: SALES,
    quotationNumber: 'MF-QT-7' });
  await db.doc('finTxns/g1').set({ voucher: 'sale', invoiceId: GILL, refNo: GILL, partyId: 'AG1', amountPkr: 300000 });
  await db.doc('finTxns/g2').set({ voucher: 'receipt', invoiceId: GILL, refNo: 'MF-RCP-261219-0001-P100000',
    partyId: 'AG1', amountPkr: 100000 });
  await db.doc('finTxns/g3').set({ voucher: 'bill', invoiceId: GILL, refNo: `${GILL}-COST-1`, amountPkr: 200000, partyId: 'V1' });
  const onAccount = db.doc('finTxns/onacc1');
  await onAccount.set({ voucher: 'receipt', refNo: 'MF-VCH-261220-000077', partyId: 'AG1', amountPkr: 150000,
    invoiceAllocations: [{ invoiceNumber: GILL, amountPkr: 150000 }] });
  const paid = (paidPkr) => db.doc(`invoices/${GILL}`).set({ paidPkr }, { merge: true });
  const problems = async (as = ACC) =>
    (await call(as, `/admin/transaction-status?invoice=${GILL}`)).body.status.problems;
  const quoted = async () => (await call(ACC, '/admin/quotation-detail?number=MF-QT-7')).body.invoices[0].status.problems;
  const nothing = (p) => Array.isArray(p) && p.length === 0;

  check('the panel has nothing to put right', nothing(await problems()), JSON.stringify(await problems()));
  check('nor has the quotation it came from', nothing(await quoted()), JSON.stringify(await quoted()));
  r = await call(ACC, '/admin/transaction-reconcile', { invoice: GILL, action: 'reconcile' });
  check('and Accounts reconciles it', r.status === 200, JSON.stringify(r.body));
  await onAccount.set({ voided: true }, { merge: true });
  check('money of a voucher voided since still counts: it is on the invoice until it is taken off',
    nothing(await problems()));
  await onAccount.set({ voided: false }, { merge: true });

  await paid(270000);
  const more = ['The invoice says Rs 270,000 received; the ledger has Rs 250,000.'];
  check('what neither the receipts nor the applied money bring is reported, in both places',
    JSON.stringify(await problems()) === JSON.stringify(more) && JSON.stringify(await quoted()) === JSON.stringify(more),
    JSON.stringify([await problems(), await quoted()]));
  r = await call(ACC, '/admin/transaction-reconcile', { invoice: GILL, action: 'reconcile' });
  check('and it cannot be reconciled', r.status === 400 && r.body.error === `Cannot reconcile yet. ${more[0]}`, JSON.stringify(r.body));

  await paid(100000);
  check('an invoice whose Paid was typed down by hand, before there was Take off, has nothing to put right',
    nothing(await problems()), JSON.stringify(await problems()));
  await db.doc('finTxns/g2').set({ amountPkr: 100000.1 }, { merge: true });
  await onAccount.set({ amountPkr: 150000.2, invoiceAllocations: [{ invoiceNumber: GILL, amountPkr: 150000.2 }] }, { merge: true });
  await db.doc('finTxns/g4').set({ voucher: 'receipt', invoiceId: GILL, refNo: 'MF-RCP-261219-0001-P250000.6',
    partyId: 'AG1', amountPkr: 0.3 });
  await paid(250000.6);
  check('paisa add up to the paisa', nothing(await problems()), JSON.stringify(await problems()));
  check('a selling desk is told of none of it', (await problems(SALES)) === undefined);
}
{
  const bells = (await db.collection('notifications').get()).docs.map((d) => d.data())
    .filter((n) => n.event !== 'payment.submitted');
  check('the salesperson is told of each decision on their payment, and nobody else is',
    bells.length >= 1 && bells.every((n) => n.toEmail && n.toEmail !== ACC && /^Payment |^More evidence/.test(n.title)
      && n.refPath.startsWith('invoices/')), JSON.stringify(bells.map((n) => [n.toEmail, n.title])));
}
const acts = (await db.collection('activity').get()).docs.map((d) => d.data()).filter((a) => a.module === 'payments');
check('every step is in the activity log', acts.length >= 7, `${acts.length}`);
srv.close();

console.log(`\npayments: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
