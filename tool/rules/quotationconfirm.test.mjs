/**
 * Confirming a quotation: one invoice, one sale entry, no duplicates.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/quotationconfirm.test.mjs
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
  const r = await fetch(`${base}${path}`, { method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer x' }, body: JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const doc = (p) => db.store.get(p);
const all = (col) => [...db.store.entries()].filter(([k]) => k.startsWith(`${col}/`)).map(([k, v]) => ({ id: k.slice(col.length + 1), ...v }));
const SALES = 'sana@example.test', SALES2 = 'bilal@example.test', VIEW = 'view@example.test', ACC = 'nida@example.test';
const staff = (email, name, department, perms) => db.doc(`staff/${email}`).set({ name, department,
  enabled: true, permsConfigured: true, perms: Object.fromEntries(perms.map((p) => [p, true])) });
await staff(SALES, 'Sana Khalid', 'sales', ['quotations.view', 'quotations.manage', 'invoices.view', 'invoices.create']);
await staff(SALES2, 'Bilal Aziz', 'sales', ['quotations.view', 'quotations.manage', 'invoices.view', 'invoices.create']);
await staff(VIEW, 'Vera Viewer', 'sales', ['quotations.view', 'quotations.manage']);
await staff(ACC, 'Nida Akram', 'accounts', ['accounts.view', 'accounts.post', 'invoices.view', 'invoices.create', 'quotations.view']);
await db.doc('parties/AG1').set({ name: 'Al Noor Travels', type: 'agent', enabled: true });

const B2B = 'MFLY-UVS-2026-0001', B2C = 'MFLY-HTL-2026-0002', DEAD = 'MFLY-HTL-2026-0003';
const q = (number, extra) => db.doc(`quotations/${number}`).set({ number, status: 'Sent', date: '2026-12-01',
  preparedBy: 'Sana Khalid', createdBy: SALES, totalsSource: 'client', totalPax: 2, ...extra });
await q(B2B, { customer: 'Al Noor Travels', type: 'UVS', clientType: 'B2B', netTotalPkr: 90000,
  quotation: { clientType: 'B2B', typeCode: 'UVS', customer: { name: 'Al Noor Travels' },
    agent: { accountId: 'AG1', name: 'Al Noor Travels', code: 'AG-0001' }, trip: { adults: 2 } } });
await q(B2C, { customer: 'Bilal Hussain', type: 'HTL', clientType: 'B2C', netTotalPkr: 200000,
  quotation: { clientType: 'B2C', typeCode: 'HTL', customer: { name: 'Bilal Hussain' }, trip: { adults: 2 } } });
await q(DEAD, { customer: 'Gone', type: 'HTL', clientType: 'B2C', netTotalPkr: 1000, status: 'Rejected', quotation: {} });
const inv = (name, lines, extra = {}) => ({ customerName: name, phone: '0300', dept: 'visa',
  items: lines.map(([title, unitPkr]) => ({ title, qty: 1, unitPkr })), discountPkr: 0, ...extra });

console.log('\n1. who may confirm');
let r = await call(VIEW, '/admin/quotation-confirm', { number: B2B, invoice: inv('Al Noor Travels', [['Visa', 90000]]) });
check('a login that may not raise invoices is refused', r.status === 403, JSON.stringify(r));
r = await call(SALES2, '/admin/quotation-confirm', { number: B2B, invoice: inv('Al Noor Travels', [['Visa', 90000]]) });
check("another salesperson's quotation is not available", r.status === 404, JSON.stringify(r));
check('nothing was written by a refusal', all('invoices').length === 0 && doc(`quotations/${B2B}`).status === 'Sent');

console.log('\n2. what is refused');
r = await call(SALES, '/admin/quotation-confirm', { number: B2B, invoice: inv('Al Noor Travels', [['Visa', 50000]]) });
check('amounts that do not match the saved quotation are refused', r.status === 409 && /no longer match/.test(r.body.error), JSON.stringify(r));
r = await call(SALES, '/admin/quotation-confirm', { number: B2B, invoice: inv('Al Noor Travels', []) });
check('a quotation with no priced line is refused', r.status === 400, JSON.stringify(r));
r = await call(SALES, '/admin/quotation-confirm', { number: DEAD, invoice: inv('Gone', [['Hotel', 1000]]) });
check('a rejected quotation is refused', r.status === 409 && /Rejected/.test(r.body.error), JSON.stringify(r));
check('still nothing written', all('invoices').length === 0);

console.log('\n3. B2B: one invoice on the agent account');
r = await call(SALES, '/admin/quotation-confirm', { number: B2B,
  invoice: inv('Al Noor Travels', [['Umrah visa · Ali', 45000], ['Umrah visa · Sara', 45000]], { agentId: 'someone-else' }) });
const one = all('invoices')[0] || {};
check('confirmed with a new invoice', r.status === 200 && r.body.existing === false && /^MF-INV-\d{8}-\d{4}$/.test(r.body.invoiceNumber), JSON.stringify(r));
check('the invoice carries the quotation and the agent of the quotation', all('invoices').length === 1
  && one.quotationNumber === B2B && one.partyType === 'b2b' && one.agentId === 'AG1' && one.items.length === 2
  && one.paidPkr === 0 && one.status === 'unpaid', JSON.stringify(one));
const qd = doc(`quotations/${B2B}`);
check('the quotation is Confirmed and knows its invoice and who confirmed', qd.status === 'Confirmed'
  && qd.invoiceNumber === r.body.invoiceNumber && qd.confirmedBy === SALES && !!qd.confirmedAt && !!qd.bookingNo, JSON.stringify(qd));
const sales = all('finTxns').filter((t) => t.voucher === 'sale');
check('one sale entry of the full amount, on the agent', r.body.ledgerPosted === true && sales.length === 1
  && sales[0].amountPkr === 90000 && sales[0].partyId === 'AG1', JSON.stringify(sales));
check('no payment was recorded', all('finTxns').filter((t) => t.voucher === 'receipt').length === 0);
check('the confirmation is in the audit trail', all('quotationAudit').some((a) => a.number === B2B && a.action === 'CONFIRM'));

console.log('\n4. confirming again');
const again = await call(SALES, '/admin/quotation-confirm', { number: B2B, invoice: inv('Al Noor Travels', [['Visa', 90000]]) });
check('answers with the invoice already standing', again.status === 200 && again.body.existing === true
  && again.body.invoiceNumber === r.body.invoiceNumber, JSON.stringify(again));
const [x, y] = await Promise.all([
  call(SALES, '/admin/quotation-confirm', { number: B2C, invoice: inv('Bilal Hussain', [['Hotel', 200000]], { dept: 'hotel' }) }),
  call(ACC, '/admin/quotation-confirm', { number: B2C, invoice: inv('Bilal Hussain', [['Hotel', 200000]], { dept: 'hotel' }) })]);
const forC = all('invoices').filter((i) => i.quotationNumber === B2C);
check('two presses at the same moment make one invoice', x.status === 200 && y.status === 200 && forC.length === 1
  && [x.body.existing, y.body.existing].filter((e) => e === false).length === 1, JSON.stringify([x.body, y.body]));
check('B2C: the invoice is the customer\'s, with no agent', forC[0].partyType === 'b2c' && !forC[0].agentId
  && forC[0].customerName === 'Bilal Hussain');
check('one sale entry per invoice in all', all('finTxns').filter((t) => t.voucher === 'sale').length === 2);

console.log('\n5. the sale agent of a confirmed quotation (owner, 19 Dec)');
{
  check('a salesperson confirming her own quotation is its sale agent', one.saleAgent === SALES && one.createdBy === SALES
    && one.enteredBy === SALES && one.confirmedBy === SALES, JSON.stringify([one.saleAgent, one.createdBy, one.enteredBy]));
  const made = (n) => all('invoices').find((i) => i.quotationNumber === n) || {};
  const confirmAs = (as, number, extra = {}) => call(as, '/admin/quotation-confirm',
    { number, invoice: inv('Bilal Hussain', [['Hotel', 200000]], { dept: 'hotel' }), ...extra });
  let n = 10;
  const quote = async (createdBy) => {
    const number = `MFLY-HTL-2026-00${++n}`;
    await q(number, { customer: 'Bilal Hussain', type: 'HTL', clientType: 'B2C', netTotalPkr: 200000, createdBy,
      quotation: { clientType: 'B2C', typeCode: 'HTL', customer: { name: 'Bilal Hussain' }, trip: { adults: 2 } } });
    return number;
  };

  let num = await quote(SALES);
  let r5 = await confirmAs(ACC, num);
  let i = made(num);
  check('Accounts confirms a quotation a salesperson made: the maker is the sale agent, Accounts only confirmed it',
    r5.status === 200 && i.saleAgent === SALES && i.createdBy === SALES && i.confirmedBy === ACC && i.enteredBy === ACC, JSON.stringify([r5.status, i.saleAgent, i.createdBy]));

  num = await quote('Sana Khalid'); // an older row: a name, not an address
  r5 = await confirmAs(ACC, num);
  i = made(num);
  check('Accounts confirms an older quotation that names its maker only, from an older console: saved without a sale agent (not set), never Accounts, never the office sale',
    r5.status === 200 && !('saleAgent' in i) && i.confirmedBy === ACC, JSON.stringify([r5.status, i.saleAgent, i.createdBy]));
  check('…and the invoice stays visible to the login that confirmed it, as before', i.createdBy === ACC);

  num = await quote('Sana Khalid');
  r5 = await confirmAs(ACC, num, { saleAgent: SALES2 });
  i = made(num);
  check('Accounts chooses a sale agent on the confirm screen: that person is credited and sees it',
    r5.status === 200 && i.saleAgent === SALES2 && i.createdBy === SALES2 && i.confirmedBy === ACC, JSON.stringify([r5.status, i.saleAgent, i.createdBy]));

  num = await quote(SALES);
  r5 = await confirmAs(ACC, num, { saleAgent: '' });
  i = made(num);
  check('"No sale agent (office sale)" is kept as \'\'; the maker still sees the invoice', r5.status === 200 && i.saleAgent === ''
    && i.createdBy === SALES, JSON.stringify([i.saleAgent, i.createdBy]));

  num = await quote(SALES);
  const before = all('invoices').length;
  r5 = await confirmAs(ACC, num, { saleAgent: ACC });
  check('an Accounts address as sale agent is refused with a 400 in plain words; nothing is written and the quotation is not confirmed',
    r5.status === 400 && /not a sale agent/.test(r5.body.error) && !/@/.test(r5.body.error) && all('invoices').length === before
    && doc(`quotations/${num}`).status === 'Sent', JSON.stringify(r5));
  r5 = await confirmAs(ACC, num, { saleAgent: VIEW });
  check('a salesperson (any selling desk) may be chosen even when they may not raise invoices', r5.status === 200 && made(num).saleAgent === VIEW, JSON.stringify(r5));

  num = await quote(ACC); // made by an Accounts login
  r5 = await confirmAs(ACC, num);
  i = made(num);
  check('a quotation an Accounts login made and confirmed (older console): sale agent not set, the login keeps sight of it',
    r5.status === 200 && !('saleAgent' in i) && i.createdBy === ACC, JSON.stringify([i.saleAgent, i.createdBy]));

  num = await quote(SALES);
  r5 = await confirmAs(ACC, num, { saleAgent: SALES2 });
  const again5 = await confirmAs(ACC, num, { saleAgent: ACC });
  check('confirming again answers with the invoice standing, whatever sale agent is sent', again5.status === 200
    && again5.body.existing === true && made(num).saleAgent === SALES2, JSON.stringify(again5));

  // D3: the sale agent the CEO linked to the B2B travel agent.
  await db.doc('parties/AG2').set({ name: 'Bukhari Travels', type: 'agent', enabled: true, salesAgent: SALES2 });
  await db.doc('parties/AG3').set({ name: 'Hira Tours', type: 'agent', enabled: true });
  const b2bQuote = async (createdBy, agentId, preparedBy = 'Sana Khalid') => {
    const number = `MFLY-UVS-2026-00${++n}`;
    await q(number, { customer: 'Agent', type: 'UVS', clientType: 'B2B', netTotalPkr: 90000, createdBy, preparedBy,
      quotation: { clientType: 'B2B', typeCode: 'UVS', customer: { name: 'Agent' },
        agent: { accountId: agentId, name: 'Agent', code: 'AG' }, trip: { adults: 2 } } });
    return number;
  };
  const confirmB2B = (as, number, extra = {}) => call(as, '/admin/quotation-confirm',
    { number, invoice: inv('Agent', [['Visa', 90000]]), ...extra });

  num = await b2bQuote(ACC, 'AG2');
  let invoicesBefore = all('invoices').length;
  let pv = await confirmB2B(ACC, num, { preview: true });
  check('preview: an Accounts-made B2B quotation for an agent linked to Bilal starts on Bilal, from the link',
    pv.status === 200 && pv.body.preview === true && pv.body.saleAgent === SALES2 && pv.body.from === 'link', JSON.stringify(pv.body));
  check('preview writes nothing: no invoice, the quotation still Sent', all('invoices').length === invoicesBefore
    && doc(`quotations/${num}`).status === 'Sent' && !doc(`quotations/${num}`).invoiceNumber);
  r5 = await confirmB2B(ACC, num);
  i = made(num);
  check('Accounts confirms an Accounts-made B2B quotation for a linked agent: the linked sale agent is credited',
    r5.status === 200 && i.saleAgent === SALES2 && i.createdBy === SALES2 && i.enteredBy === ACC && i.agentId === 'AG2',
    JSON.stringify([r5.status, i.saleAgent, i.createdBy]));

  num = await b2bQuote('Sana Khalid', 'AG2');
  pv = await confirmB2B(ACC, num, { preview: true });
  check('preview: a name-only maker falls to the link', pv.body.saleAgent === SALES2 && pv.body.from === 'link', JSON.stringify(pv.body));

  num = await b2bQuote(SALES, 'AG2');
  pv = await confirmB2B(ACC, num, { preview: true });
  check('preview: the maker, when a sale agent, comes before the link', pv.body.saleAgent === SALES && pv.body.from === 'maker', JSON.stringify(pv.body));

  num = await b2bQuote(ACC, 'AG3');
  invoicesBefore = all('invoices').length;
  pv = await confirmB2B(ACC, num, { preview: true });
  check('preview: no maker and no link that is a sale agent gives nobody, so the screen asks',
    pv.status === 200 && pv.body.preview === true && pv.body.saleAgent === null && pv.body.from === '', JSON.stringify(pv.body));
  check('…and still writes nothing', all('invoices').length === invoicesBefore);
  r5 = await confirmB2B(ACC, num, { saleAgent: '' });
  check('the screen then sends an answer: the office sale is kept as \'\'', r5.status === 200 && made(num).saleAgent === '');

  // A sale agent is locked to themselves (D3; refused on the server too).
  num = await b2bQuote('Sana Khalid', 'AG2');
  invoicesBefore = all('invoices').length;
  r5 = await confirmB2B(SALES, num, { saleAgent: SALES2 });
  check('a sale agent confirming cannot name a colleague: 400 in plain words, nothing written',
    r5.status === 400 && !/@/.test(r5.body.error) && all('invoices').length === invoicesBefore
    && doc(`quotations/${num}`).status === 'Sent', JSON.stringify(r5));
  r5 = await confirmB2B(SALES, num, { saleAgent: '' });
  check('nor the office sale', r5.status === 400 && all('invoices').length === invoicesBefore);
  r5 = await confirmB2B(SALES, num);
  i = made(num);
  check('a sale agent confirming a name-only quotation for an agent linked to a colleague is credited, not the colleague',
    r5.status === 200 && i.saleAgent === SALES && i.createdBy === SALES, JSON.stringify([r5.status, i.saleAgent]));
  num = await b2bQuote('Sana Khalid', 'AG2');
  r5 = await confirmB2B(SALES, num, { saleAgent: ' Sana@Example.test ' });
  check('naming herself is allowed', r5.status === 200 && made(num).saleAgent === SALES, JSON.stringify(r5));
}

console.log(`\nquotationconfirm: ${pass} passed, ${fail} failed`);
srv.close();
process.exit(fail ? 1 : 0);
