/**
 * One quotation and what came from it: badges, the detail record, the
 * vendor costs Operations enters, the agent picker and the conversion
 * figures.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/quotationlink.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const ql = require('../../functions/quotation-link.js');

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
const SALES = 'sana@example.test', SALES2 = 'bilal@example.test', ACC = 'nida@example.test',
  MGR = 'imran@example.test', OPS = 'omar@example.test', HR = 'hr@example.test';
const staff = (email, name, department, perms, extra = {}) => db.doc(`staff/${email}`).set({ name, department,
  enabled: true, permsConfigured: true, perms: Object.fromEntries(perms.map((p) => [p, true])), ...extra });
await staff(SALES, 'Sana Khalid', 'sales', ['quotations.view', 'quotations.manage', 'invoices.view', 'invoices.create']);
await staff(SALES2, 'Bilal Aziz', 'sales', ['quotations.view', 'invoices.view', 'invoices.create']);
await staff(ACC, 'Nida Akram', 'accounts', ['accounts.view', 'accounts.post', 'accounts.costing', 'accounts.reports', 'accounts.profit', 'invoices.view', 'quotations.view']);
await staff(OPS, 'Omar Farooq', 'operations', ['bookings.view', 'bookings.update']);
await staff(HR, 'Hina HR', 'hr', []);
await db.doc(`staff/${MGR}`).set({ name: 'Imran Manager', department: 'sales', role: 'systemAdmin', enabled: true });

const Q = 'MFLY-UMR-2026-0001', Q2 = 'MFLY-HTL-2026-0002', INV = 'docIdOfInvoice1', INVNO = 'MF-INV-1';
await db.doc(`quotations/${Q}`).set({ number: Q, status: 'Confirmed', customer: 'Al Noor Travels', type: 'UMR',
  clientType: 'B2B', date: '2026-12-01', preparedBy: 'Sana Khalid', netTotalPkr: 500000, totalPax: 4,
  quotation: { agent: { name: 'Al Noor Travels', code: 'AG-7' }, lines: {
    hotels: [{ hotel: 'Swissotel Makkah', city: 'Makkah', roomType: 'Quad', checkIn: '2026-12-20', checkOut: '2026-12-27' }],
    visas: [{ visaType: 'Umrah Visa', duration: '30 days', pax: 4 }],
    transport: [{ service: 'GMC Yukon', route: 'Jeddah to Makkah', date: '2026-12-20' }] } } });
await db.doc(`quotations/${Q2}`).set({ number: Q2, status: 'Sent', customer: 'Bilal Hussain', type: 'HTL',
  clientType: 'B2C', date: '2026-12-02', preparedBy: 'Bilal Aziz', netTotalPkr: 200000, quotation: {} });
await db.doc('quotations/MFLY-X-3').set({ number: 'MFLY-X-3', status: 'Draft', preparedBy: 'Sana Khalid',
  date: '2026-12-03', netTotalPkr: 90000, quotation: {} });
await db.doc(`invoices/${INV}`).set({ number: INVNO, kind: 'invoice', customerName: 'Al Noor Travels', partyType: 'b2b',
  totalPkr: 500000, paidPkr: 100000, status: 'partial', createdBy: SALES, createdAt: '2026-12-04T05:00:00.000Z',
  quotationNumber: Q });
await db.doc('finTxns/s1').set({ voucher: 'sale', invoiceId: INV, refNo: INVNO, amountPkr: 500000, partyId: 'AG1',
  date: '2026-12-04', createdBy: ACC, approved: true });
await db.doc('finTxns/r1').set({ voucher: 'receipt', invoiceId: INV, refNo: 'RCP-1', amountPkr: 100000, partyId: 'AG1',
  date: '2026-12-05', createdBy: ACC, approved: true });
await db.doc('parties/AG1').set({ name: 'Al Noor Travels', type: 'agent', phone: '0300-1112223', email: 'a@x.test',
  address: 'Lahore', openingPkr: 0, note: 'INTERNAL', cnic: '35202' });
await db.doc('parties/AG2').set({ name: 'Madina Travel', type: 'agent', phone: '0321' });
await db.doc('agents/AG-7').set({ code: 'AG-7', agencyName: 'Al Noor Travels', registerRows: [] });
await db.doc('parties/V1').set({ name: 'Swiss Hotels KSA', type: 'vendor' });
await db.doc('parties/V2').set({ name: 'Yukon Transport', type: 'vendor' });
await db.doc('parties/V3').set({ name: 'Closed Vendor', type: 'vendor', enabled: false });
await db.doc('quotationBookings/BK-1').set({ number: 'BK-1', quotationNo: Q, status: 'Confirmed',
  voucherStatus: 'Not issued', confirmationDate: '2026-12-04T06:00:00.000Z', preparedBy: 'Sana Khalid', services: [] });
await db.doc('quotationAudit/a1').set({ action: 'saved', number: Q, actor: SALES, at: '2026-12-01T04:00:00.000Z' });

console.log('\n1. Badges on the list');
let r = await call(HR, `/admin/quotation-badges?numbers=${Q}`);
check('a login with no quotation, invoice or booking permission is refused', r.status === 403);
r = await call(SALES, `/admin/quotation-badges?numbers=${Q},${Q2},MFLY-X-3,NOPE`);
let b = r.body.badges || {};
check('Sales gets its own quotations and not a colleague\'s', r.status === 200 && b[Q] && b['MFLY-X-3'] && !b[Q2] && !b.NOPE,
  JSON.stringify(r.body));
check('an invoiced quotation says so, with the payment state and the booking',
  b[Q].invoice === 'Invoiced' && b[Q].payment === 'Partially paid' && b[Q].operations === 'Booked' && b[Q].invoiceNumber === INVNO,
  JSON.stringify(b[Q]));
check('a quotation with no invoice says Not invoiced', b['MFLY-X-3'].invoice === 'Not invoiced' && b['MFLY-X-3'].operations === 'Not booked');
check('Sales is told nothing about posting, vendor cost or reconciliation',
  !('posting' in b[Q]) && !('vendor' in b[Q]) && !('reconciliation' in b[Q]));
r = await call(ACC, `/admin/quotation-badges?numbers=${Q},${Q2}`);
b = r.body.badges;
check('Accounts sees every quotation, with posting, vendor and reconciliation',
  b[Q2] && b[Q].posting === 'Accounts posted' && b[Q].vendor === 'No cost entered' && b[Q].reconciliation === 'Pending',
  JSON.stringify(b[Q]));
r = await call(OPS, `/admin/quotation-badges?numbers=${Q}`);
check('Operations sees neither the vendor badge nor the posting one',
  !('vendor' in r.body.badges[Q]) && !('posting' in r.body.badges[Q]));

console.log('\n2. Accounts enters vendor costs per line; Operations cannot');
r = await call(OPS, `/admin/quotation-detail?number=${Q}`);
const lines = r.body.lines || [];
check('the detail lists the quotation lines without prices', lines.length === 3 && lines.every((l) => l.key && l.title)
  && !JSON.stringify(lines).includes('rate'), JSON.stringify(lines));
const hotel = lines.find((l) => l.category === 'HOTEL');
r = await call(ACC, '/admin/quotation-vendors');
check('the vendor list is open vendors only', r.status === 200 && r.body.vendors.map((v) => v.id).join() === 'V1,V2');
r = await call(OPS, '/admin/quotation-vendors');
check('Operations cannot read the vendor list (Accounts and the CEO only)', r.status === 403);
r = await call(SALES, '/admin/quotation-vendors');
check('Sales cannot read the vendor list', r.status === 403);
const cost = { quotation: Q, lineKey: hotel.key, vendorId: 'V1', service: 'hotels', currency: 'SAR', amount: 4000, rate: 75,
  reference: 'HCN-88', note: 'Quad, 7 nights' };
r = await call(OPS, '/admin/quotation-costs/save', cost);
check('Operations cannot enter a vendor cost', r.status === 403);
r = await call(SALES, '/admin/quotation-costs/save', cost);
check('Sales cannot enter a vendor cost', r.status === 403);
for (const [name, body] of [
  ['an unknown line', { ...cost, lineKey: 'zzz' }],
  ['a closed vendor', { ...cost, vendorId: 'V3' }],
  ['an agent as the vendor', { ...cost, vendorId: 'AG1' }],
  ['no service on a cost that is on no line', { ...cost, lineKey: 'general', service: 'x' }],
  ['a service that is not the line\'s own', { ...cost, service: 'visas' }],
  ['no amount', { ...cost, amount: 0 }],
  ['a foreign amount with no rate', { ...cost, rate: 0 }],
]) {
  r = await call(ACC, '/admin/quotation-costs/save', body);
  check(`${name} is refused in plain words`, [400, 409].includes(r.status) && /[A-Z].*\.$/.test(r.body.error), JSON.stringify(r.body));
}
r = await call(ACC, '/admin/quotation-costs/save', { ...cost, quotation: 'NOPE' });
check('an unknown quotation is not found', r.status === 404);
r = await call(ACC, '/admin/quotation-costs/save', cost);
const C1 = r.body.id;
check('a good cost is saved under a QC number', r.status === 200 && /^QC-[0-9A-F]{10}$/.test(C1));
r = await call(ACC, '/admin/quotation-costs/save', { ...cost, lineKey: 'general', vendorId: 'V2', service: 'transport',
  currency: 'PKR', amount: 60000, rate: 0 });
const C2 = r.body.id;
check('a second vendor on the same quotation is accepted', r.status === 200);
check('entering a cost posts nothing to the ledger',
  (await db.collection('finTxns').get()).docs.every((d) => d.data().voucher !== 'bill'));
r = await call(ACC, `/admin/quotation-detail?number=${Q}`);
check('the detail shows both costs, in rupees, vendor by vendor',
  r.body.costs.length === 2 && r.body.costs[0].amountPkr === 300000 && r.body.costs[0].lineTitle.includes('Swissotel')
  && r.body.vendors.length === 2 && r.body.vendors[0].enteredPkr === 300000 && r.body.vendors[0].postedPkr === 0
  && r.body.badges.vendor === 'Cost entered', JSON.stringify(r.body.vendors));
r = await call(OPS, `/admin/quotation-detail?number=${Q}`);
check('Operations is shown no vendor cost at all',
  r.status === 200 && r.body.costs === null && r.body.vendors === null && !('vendor' in r.body.badges)
  && r.body.can.enterCost === false && !JSON.stringify(r.body).includes('Swiss Hotels KSA') && !JSON.stringify(r.body).includes(C1), '');
check('Operations is not shown what the customer pays: no quoted total, no invoice amounts, no payments',
  r.body.quotation.netTotalPkr === null && r.body.invoices[0].status.totalPkr === undefined
  && r.body.invoices[0].status.badges.payment === 'Partially paid' && r.body.payments.length === 0
  && r.body.can.money === false && !JSON.stringify(r.body).includes('500000'), JSON.stringify(r.body.invoices));
check('Operations is not shown the ledger or the profit',
  r.body.invoices[0].status.ledger === undefined && r.body.invoices[0].status.profitPkr === undefined);
r = await call(SALES, `/admin/quotation-detail?number=${Q}`);
check('Sales sees the quotation, invoice and payments, and no vendor cost at all',
  r.status === 200 && r.body.costs === null && r.body.vendors === null && !('vendor' in r.body.badges)
  && !JSON.stringify(r.body).includes('Swiss Hotels KSA') && !JSON.stringify(r.body).includes(C1), '');
check('the timeline Sales reads has no vendor entry', r.body.timeline.every((e) => !/Vendor cost/.test(e.what)));
r = await call(SALES2, `/admin/quotation-detail?number=${Q}`);
check('a colleague\'s quotation is not available', r.status === 404);

r = await call(OPS, '/admin/quotation-work');
check('Operations lists the confirmed quotations with their badges and no cost, drafts and sent ones left out',
  r.status === 200 && r.body.rows.length === 1 && r.body.rows[0].number === Q && !('vendor' in r.body.rows[0].badges)
  && r.body.rows[0].invoiceNumber === INVNO && !('posting' in r.body.rows[0].badges), JSON.stringify(r.body));
r = await call(SALES, '/admin/quotation-work');
check('a selling desk is refused that list', r.status === 403);

console.log('\n3. Accounts posts the vendor bill; the entry follows the ledger');
r = await call(OPS, '/admin/quotation-costs/action', { id: C1, action: 'posted' });
check('Operations cannot mark a cost posted', r.status === 403);
r = await call(ACC, '/admin/quotation-costs/action', { id: C1, action: 'posted' });
check('with no vendor bill in the ledger the answer is needsPosting', r.status === 200 && r.body.needsPosting === true);
check('and the entry is still only entered', (await db.doc(`quotationCosts/${C1}`).get()).data().status === 'entered');
await db.doc('finTxns/b1').set({ voucher: 'bill', invoiceId: INV, refNo: `${INVNO}-COST-1`, amountPkr: 300000, partyId: 'V1',
  description: `Cost of invoice ${INV} — Hotel — Swiss Hotels KSA — ${C1} HCN-88`, date: '2026-12-06', createdBy: ACC });
r = await call(ACC, '/admin/quotation-costs/action', { id: C1, action: 'posted' });
check('once the bill carries the entry number it is marked posted with the bill reference',
  r.body.posted === true && (await db.doc(`quotationCosts/${C1}`).get()).data().postedRef === `${INVNO}-COST-1`);
r = await call(ACC, '/admin/quotation-costs/action', { id: C1, action: 'posted' });
check('asking again changes nothing', r.status === 200 && r.body.posted === true
  && (await db.doc(`quotationCosts/${C1}`).get()).data().history.length === 2);
r = await call(OPS, '/admin/quotation-costs/action', { id: C2, action: 'withdraw' });
check('Operations cannot withdraw a cost', r.status === 403);
r = await call(ACC, '/admin/quotation-costs/action', { id: C1, action: 'withdraw' });
check('a posted cost cannot be withdrawn', r.status === 400);
r = await call(ACC, '/admin/quotation-costs/action', { id: C2, action: 'withdraw' });
check('an unposted cost can be withdrawn', r.status === 200);
r = await call(ACC, `/admin/quotation-detail?number=${Q}`);
check('Accounts sees the vendor summary, the bill and the profit',
  r.body.vendors.length === 1 && r.body.vendors[0].postedPkr === 300000 && r.body.badges.vendor === 'Cost posted'
  && r.body.invoices[0].status.costPkr === 300000 && r.body.invoices[0].status.profitPkr === 200000,
  JSON.stringify(r.body.vendors));
const tl = r.body.timeline.map((e) => e.what);
check('the timeline runs from the quotation to the posted cost, oldest first',
  tl[0] === 'Quotation: saved' && tl.includes('Invoice created') && tl.includes('Sale posted to the ledger')
  && tl.includes('Receipt posted to the ledger') && tl.includes('Booking confirmed') && tl.includes('Vendor cost entered')
  && tl.includes('Vendor cost posted') && tl.includes('Vendor cost withdrawn')
  && r.body.timeline.every((e, i, a) => !i || a[i - 1].at <= e.at), tl.join(' | '));

console.log('\n4. A second invoice on one quotation is reported');
await db.doc('invoices/MF-INV-2').set({ number: 'MF-INV-2', kind: 'invoice', totalPkr: 500000, paidPkr: 0, status: 'unpaid',
  quotationNumber: Q, createdAt: '2026-12-07T05:00:00.000Z' });
r = await call(SALES, `/admin/quotation-badges?numbers=${Q}`);
check('two standing invoices read Duplicate invoices', r.body.badges[Q].invoice === 'Duplicate invoices');
await db.doc('invoices/MF-INV-2').set({ status: 'cancelled' }, { merge: true });
r = await call(SALES, `/admin/quotation-badges?numbers=${Q}`);
check('a cancelled one does not count', r.body.badges[Q].invoice === 'Invoiced');

console.log('\n5. The agent picker');
r = await call(SALES, '/admin/quotation-agents');
const a1 = r.body.agents.find((a) => a.name === 'Al Noor Travels');
check('an agent the login has invoiced comes with code, company, balance and history',
  a1.code === 'AG-7' && a1.company === 'Al Noor Travels' && a1.balancePkr === 400000 && a1.invoices === 1
  && a1.lastInvoice === '2026-12-04', JSON.stringify(a1));
check('an agent it has never invoiced comes without a balance',
  !('balancePkr' in r.body.agents.find((a) => a.name === 'Madina Travel')));
check('nothing internal is sent', !JSON.stringify(r.body).includes('INTERNAL') && !JSON.stringify(r.body).includes('35202'));

console.log('\n6. Conversion per person');
r = await call(ACC, '/admin/quotation-performance');
const sana = r.body.rows.find((x) => x.name === 'Sana Khalid');
check('Accounts sees everyone', r.body.everyone === true && r.body.rows.length === 2);
check('quotations, sent, confirmed, invoiced, value and conversion come from the records',
  sana.quotations === 2 && sana.sent === 1 && sana.confirmed === 1 && sana.invoiced === 1 && sana.quotedPkr === 590000
  && sana.invoicedPkr === 500000 && sana.collectedPkr === 100000 && sana.conversionPct === 50, JSON.stringify(sana));
r = await call(SALES2, '/admin/quotation-performance');
check('a salesperson sees only their own line', r.body.everyone === false && r.body.rows.length === 1
  && r.body.rows[0].name === 'Bilal Aziz' && r.body.rows[0].invoiced === 0);
r = await call(ACC, '/admin/quotation-performance?from=2026-12-02&to=2026-12-02');
check('the dates narrow it', r.body.rows.length === 1 && r.body.rows[0].name === 'Bilal Aziz');

console.log('\n6b. Profit: invoiced against posted vendor cost');
await staff('ayesha@example.test', 'Ayesha Accounts', 'accounts', ['accounts.view', 'accounts.post', 'invoices.view']);
await staff('costing.only@example.test', 'Kamran Costing', 'accounts', ['accounts.view', 'accounts.post', 'accounts.costing', 'accounts.reports', 'invoices.view', 'quotations.view']);
r = await call(ACC, `/admin/quotation-detail?number=${Q}`);
check('the record carries the profit for Accounts with costing',
  r.body.profit && r.body.profit.invoicedPkr === 500000 && r.body.profit.postedCostPkr === 300000
  && r.body.profit.profitPkr === 200000 && r.body.profit.marginPct === 40 && r.body.profit.collectedPkr === 100000
  && r.body.profit.waitingCostPkr === 0 && r.body.profit.state === 'Profit', JSON.stringify(r.body.profit));
check('the cancelled second invoice is not counted twice', r.body.profit.invoicedPkr === 500000);
for (const [name, as] of [['Sales', SALES], ['Operations', OPS], ['the manager', MGR], ['Accounts without costing', 'ayesha@example.test'], ['Accounts with costing but not profit', 'costing.only@example.test']]) {
  r = await call(as, `/admin/quotation-detail?number=${Q}`);
  check(`${name} gets the record with no profit in it`, r.status === 200 && r.body.profit === null
    && !('profitPkr' in r.body.invoices[0].status) && !JSON.stringify(r.body).includes('marginPct'));
  r = await call(as, '/admin/quotation-profit');
  check(`${name} is refused the profit list`, r.status === 403 && !r.body.rows, `${r.status}`);
}
// Older invoices that name their quotation only in the note.
await db.doc('quotations/MFLY-OLD-1').set({ number: 'MFLY-OLD-1', status: 'Confirmed', customer: 'Old Customer', type: 'UMR',
  date: '2026-09-01', preparedBy: 'Sana Khalid', quotation: {} });
await db.doc('invoices/OLD1').set({ number: 'MF-INV-OLD-1', kind: 'invoice', status: 'unpaid', totalPkr: 90000,
  notes: 'Created from quotation MFLY-OLD-1 - ROE 1 SAR = PKR 75.' });
await db.doc('invoices/OLD2').set({ number: 'MF-INV-OLD-2', kind: 'invoice', status: 'unpaid', totalPkr: 90000,
  notes: 'Created from quotation MFLY-OLD-1 - a second one by mistake.' });
await db.doc('invoices/OLD3').set({ number: 'MF-INV-OLD-3', kind: 'invoice', status: 'unpaid', totalPkr: 1,
  notes: 'Created from quotation MFLY-GONE-9 - not in the system.' });
r = await call(SALES, '/admin/quotation-backfill', {});
check('linking older invoices is refused to Sales', r.status === 403);
r = await call(ACC, '/admin/quotation-backfill', {});
check('a look first: what would be linked and what is left, nothing written',
  r.status === 200 && r.body.linked === 0 && r.body.found.length === 1 && r.body.found[0].invoice === 'MF-INV-OLD-1'
  && r.body.skipped.length === 2 && !(await db.doc('invoices/OLD1').get()).data().quotationNumber, JSON.stringify(r.body));
r = await call(ACC, '/admin/quotation-backfill', { apply: true });
check('applied: the link is stored once, the duplicate and the unknown are left alone',
  r.body.linked === 1 && (await db.doc('invoices/OLD1').get()).data().quotationNumber === 'MFLY-OLD-1'
  && !(await db.doc('invoices/OLD2').get()).data().quotationNumber
  && !(await db.doc('invoices/OLD3').get()).data().quotationNumber, JSON.stringify(r.body));
r = await call(ACC, '/admin/quotation-backfill', { apply: true });
check('a second press links nothing more', r.body.linked === 0 && r.body.found.length === 0);
await db.doc('quotations/MFLY-OLD-1').delete();
for (const id of ['OLD1', 'OLD2', 'OLD3']) await db.doc(`invoices/${id}`).delete();
r = await call(HR, '/admin/quotation-profit');
check('a desk with no part in it is refused', r.status === 403);
r = await call(ACC, '/admin/quotation-profit');
check('the list holds the confirmed quotations only, with their figures and a total',
  r.status === 200 && r.body.rows.length === 1 && r.body.rows[0].number === Q && r.body.rows[0].profitPkr === 200000
  && r.body.rows[0].invoiceNumber === INVNO && r.body.total.invoicedPkr === 500000 && r.body.total.profitPkr === 200000
  && r.body.total.marginPct === 40, JSON.stringify(r.body));
await db.doc('quotations/MFLY-TKT-9').set({ number: 'MFLY-TKT-9', status: 'Confirmed', customer: 'Bilal Hussain', type: 'TKT',
  date: '2026-11-20', preparedBy: 'Bilal Aziz', netTotalPkr: 80000, quotation: {} });
r = await call(ACC, '/admin/quotation-profit');
check('everyone who has a confirmed quotation is offered as a filter', r.body.rows.length === 2
  && JSON.stringify(r.body.people) === JSON.stringify(['Bilal Aziz', 'Sana Khalid']), JSON.stringify(r.body.people));
r = await call(ACC, '/admin/quotation-profit?from=2026-12-01&to=2026-12-31');
check('the dates narrow the list and the total', r.body.rows.length === 1 && r.body.rows[0].number === Q
  && r.body.total.invoicedPkr === 500000 && r.body.people.length === 1);
r = await call(ACC, `/admin/quotation-profit?by=${encodeURIComponent('Bilal Aziz')}`);
check('a salesperson narrows it, and the others stay on offer', r.body.rows.length === 1 && r.body.rows[0].number === 'MFLY-TKT-9'
  && r.body.rows[0].state === 'Not invoiced' && r.body.total.invoicedPkr === 0 && r.body.people.length === 2);
r = await call(ACC, '/admin/quotation-profit?from=2027-01-01');
check('a period with nothing in it is an empty list, not an error', r.status === 200 && r.body.rows.length === 0
  && r.body.total.profitPkr === 0 && r.body.total.marginPct === null);
r = await call(SALES, '/admin/quotation-profit?from=2026-12-01');
check('a filter does not open the list to Sales', r.status === 403);
{
  const inv = (totalPkr, costPkr, badge = 'Invoiced') => ({ status: { totalPkr, paidPkr: 0, costPkr, badges: { invoice: badge } } });
  let p = ql.profitSnapshot([inv(100000, 120000)], []);
  check('cost above the sale is a loss, with a negative margin', p.state === 'Loss' && p.profitPkr === -20000 && p.marginPct === -20);
  p = ql.profitSnapshot([inv(100000, 40000)], [{ status: 'entered', amountPkr: 30000 }, { status: 'withdrawn', amountPkr: 9000 },
    { status: 'posted', amountPkr: 40000 }]);
  check('a cost entered but not posted waits apart and lowers only the expected profit',
    p.state === 'Costs waiting' && p.profitPkr === 60000 && p.waitingCostPkr === 30000 && p.expectedProfitPkr === 30000);
  p = ql.profitSnapshot([inv(100000, 50000, 'Cancelled')], []);
  check('a quotation with only a cancelled invoice earned nothing', p.state === 'Not invoiced' && p.invoicedPkr === 0
    && p.marginPct === null);
  check('no posted cost is said, not shown as full profit', ql.profitSnapshot([inv(100000, 0)], []).state === 'No cost posted');
}

console.log('\n7. Pure rules');
check('a cancelled invoice is not a conversion',
  ql.performance([{ number: 'A', preparedBy: 'X', status: 'Sent', netTotalPkr: 10 }],
    [{ quotationNumber: 'A', status: 'cancelled', totalPkr: 10 }])[0].invoiced === 0);
{
  const qs = [
    { number: 'A', preparedBy: 'X', status: 'Confirmed', netTotalPkr: 900, type: 'Hotel', clientType: 'B2C' },
    { number: 'B', preparedBy: 'X', status: 'Confirmed', netTotalPkr: 300, type: 'Hotel', clientType: 'B2B' },
    { number: 'C', preparedBy: 'Y', status: 'Rejected', netTotalPkr: 500, type: 'Umrah Visa', clientType: 'B2B' }];
  const inv = [{ quotationNumber: 'A', status: 'unpaid', totalPkr: 700 }];
  const rows = ql.performance(qs, inv);
  const x = rows.find((r) => r.name === 'X');
  check('confirmed sales is the invoice when there is one, else the quotation total',
    x.confirmedPkr === 1000 && rows.find((r) => r.name === 'Y').confirmedPkr === 0);
  const t = ql.conversionBy(qs, 'type', inv); const c = ql.conversionBy(qs, 'clientType', inv);
  const sum = (l) => l.reduce((a, r) => a + r.confirmedPkr, 0);
  check('by employee, by service and by client add up to the same sales',
    sum(rows) === 1000 && sum(t) === 1000 && sum(c) === 1000);
  check('conversion by service and by client', t.find((r) => r.name === 'Hotel').conversionPct === 100
    && c.find((r) => r.name === 'B2B').conversionPct === 50);
  check('a type code reads as its name', ql.typeLabel('HTL') === 'Hotel' && ql.typeLabel('ZZZ') === 'ZZZ');
}
check('two identical lines get two different keys', (() => {
  const l = ql.quotationLines([{ category: 'VISA', service: 'Umrah Visa' }, { category: 'VISA', service: 'Umrah Visa' }]);
  return l[0].key !== l[1].key;
})());
{
  const lines = ql.quotationLines([
    { category: 'HOTEL', service: 'Fajar Badie 5', city: 'Makkah' },
    { category: 'ZIYARAT', service: 'Makkah Ziyarat' },
    { category: 'OTHER', service: 'Air Ticket', details: 'Air Blue' },
    { category: 'OTHER', service: 'Zamzam' }]);
  check('each line carries the service it is costed as',
    lines.map((l) => l.service).join() === 'hotels,transport,ticketing,');
  const v = { id: 'V1', name: 'Vendor' };
  const cost = (o) => ql.validateCost({ currency: 'PKR', amount: 1000, ...o }, lines, v);
  check('a hotel line is costed as a hotel without being told',
    cost({ lineKey: lines[0].key }).value.service === 'hotels');
  check('a hotel line refuses another service',
    cost({ lineKey: lines[0].key, service: 'visas' }).ok === false);
  check('a line with no service of its own asks for one',
    cost({ lineKey: lines[3].key }).error === 'Choose the service.' &&
    cost({ lineKey: lines[3].key, service: 'umrah' }).ok === true);
  check('a cost on no listed line must still name its service',
    cost({}).error === 'Choose the service.' && cost({ service: 'tours' }).ok === true);
}
const acts = (await db.collection('activity').get()).docs.map((d) => d.data()).filter((a) => a.module === 'quotationCosts');
check('every cost step is in the activity log', acts.length === 4, `${acts.length}`);
console.log('\nAn Admin (Manager) and vendor costs: only by the CEO\'s grant (2026-12-18)');
r = await call(MGR, '/admin/quotation-vendors');
check('the manager does not read the vendor list by role', r.status === 403);
r = await call(MGR, `/admin/quotation-detail?number=${Q}`);
check('the manager is shown no cost and may not enter one',
  r.status === 200 && r.body.costs === null && r.body.vendors === null && r.body.can.enterCost === false);
await db.doc(`staff/${MGR}`).set({ costAccess: { add: true } }, { merge: true });
r = await call(MGR, `/admin/quotation-detail?number=${Q}`);
check('granted Add: may enter a cost, still reads none and no profit',
  r.status === 200 && r.body.can.enterCost === true && r.body.costs === null && r.body.profit === null);
check('granted Add: reads the vendor list to choose from', (await call(MGR, '/admin/quotation-vendors')).status === 200);
await db.doc(`staff/${MGR}`).set({ costAccess: { add: true, view: true } }, { merge: true });
r = await call(MGR, `/admin/quotation-detail?number=${Q}`);
check('granted View as well: reads the costs, still no profit',
  r.status === 200 && r.body.costs !== null && r.body.profit === null);
r = await call(MGR, '/admin/quotation-costs/action', { id: 'nope', action: 'posted' });
check('the manager cannot mark a cost posted (Accounts only)', r.status === 403);

srv.close();

console.log(`\nquotationlink: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
