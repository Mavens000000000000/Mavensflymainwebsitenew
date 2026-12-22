/**
 * Invoice calculations the audit of 19 Dec found wrong, worked through
 * the real server code (made-up invoices and people).
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/calcinvoices.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const fx = require('../../functions/fx.js');
const { totalOf, settleInvoice } = require('../../functions/fx-ledger.js');
const { totals, postInvoiceSale } = require('../../functions/invoice-ledger.js');
const ps = require('../../functions/payment-submissions.js');
const ql = require('../../functions/quotation-link.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const paisa = (v) => Math.round(v * 100) / 100 === v;

/** The fake the fx-ledger rig uses: batch.create, where on one field. */
function fakeDb(seed) {
  const data = JSON.parse(JSON.stringify(seed));
  for (const c of ['finTxns', 'invoices', 'fxDailyRates', 'fxCurrencies', 'fxOverrides',
    'parties', 'activity', 'settings']) data[c] = data[c] || {};
  let n = 0;
  const snap = (c, id) => ({ id, exists: data[c][id] != null, data: () => data[c][id], ref: { c, id } });
  const query = (c, fs = []) => ({ where: (f, _o, v) => query(c, [...fs, [f, v]]), limit: () => query(c, fs),
    get: async () => ({ docs: Object.keys(data[c]).filter((id) => fs.every(([f, v]) => data[c][id][f] === v))
      .map((id) => snap(c, id)) }) });
  const doc = (c, id) => ({ c, id, get: async () => snap(c, id) });
  return { data, doc: (p) => doc(...p.split('/')),
    collection: (c) => ({ ...query(c), doc: (id) => doc(c, id || `auto${++n}`),
      add: async (v) => { data[c][`auto${++n}`] = v; } }),
    batch: () => { const ops = []; return {
      create: (r, v) => ops.push(() => { if (data[r.c][r.id]) throw new Error('exists'); data[r.c][r.id] = v; }),
      set: (r, v) => ops.push(() => { data[r.c][r.id] = v; }),
      update: (r, v) => ops.push(() => Object.assign(data[r.c][r.id], v)),
      commit: async () => ops.forEach((f) => f()) }; },
    // A transaction: reads answer live, writes land together at the end.
    runTransaction: async (fn) => { const ops = []; const out = await fn({ get: (r) => r.get(),
      create: (r, v) => ops.push(() => { if (data[r.c][r.id]) throw new Error('exists'); data[r.c][r.id] = v; }),
      set: (r, v) => ops.push(() => { data[r.c][r.id] = v; }),
      update: (r, v) => ops.push(() => Object.assign(data[r.c][r.id], v)) });
      ops.forEach((f) => f()); return out; } };
}
const today = new Date(Date.now() + 5 * 3600e3).toISOString().slice(0, 10);
const daily = (r) => ({ from: 'SAR', to: 'PKR', rate: String(r), date: today, status: 'approved' });
const who = { email: 'nida.accounts@example.test', name: 'Nida Akram' };

console.log('\nL16 / INV-7: a line of quantity 0 counts 0, a missing quantity 1');
{
  const inv = { items: [{ title: 'Visa', qty: 2, unitPkr: 45000 }, { title: 'Visa', qty: 0, unitPkr: 45000 }] };
  check('fx-ledger totalOf agrees with invoice-ledger (90,000, not 135,000)',
    totalOf(inv) === 90000 && totals(inv).total === 90000, `totalOf ${totalOf(inv)}`);
  check('a line with no quantity still counts once',
    totalOf({ items: [{ title: 'Visa', unitPkr: 45000 }] }) === 45000);
}

console.log('\nMONEY-8: a SAR line posts qty × SAR × rate, rounded once');
{
  // SAR 450.55 × 3 at 75.555 = 102,123.91575: PKR 102,123.92. The
  // console keeps that line's rupees as 102,123.92 / 3 per unit.
  const line = { title: 'Visa', qty: 3, unitFx: 450.55, unitPkr: 102123.92 / 3 };
  const inv = { items: [line], currency: 'SAR', fxRate: '75.555', totalFx: 1351.65 };
  check('invoice-ledger posts 102,123.92 = SAR 1,351.65 × 75.555 to the paisa',
    totals(inv).total === 102123.92, `got ${totals(inv).total}`);
  check('the SAR payment screen owes the same', totalOf(inv) === 102123.92, `got ${totalOf(inv)}`);
  const old = { items: [{ title: 'Visa', qty: 3, unitFx: 450.55, unitPkr: 34041.31 }] };
  check('a SAR invoice saved before keeps its posted figure',
    totals(old).total === 102123.93 && totalOf(old) === 102123.93);
  const pkr = { items: [{ title: 'Hotel', qty: 3, unitPkr: 45000.5 }] };
  check('a rupee invoice is counted as before', totals(pkr).total === 135001.5 && totalOf(pkr) === 135001.5);
}

console.log('\nQA-17 / INV-8: a SAR payment is posted to the paisa and says one rate');
{
  const inv = { number: 'MF-INV-20261218-0901', kind: 'invoice', customerName: 'Karwan Travels', dept: 'hotels',
    createdAt: new Date().toISOString(), items: [{ title: 'Hotel', qty: 1, unitPkr: 226110, unitFx: 3000 }],
    discountPkr: 0, discountPct: 0, marginPkr: 0, taxPkr: 0, paidPkr: 0, status: 'unpaid',
    currency: 'SAR', fxRate: '75.37', totalFx: 3000, rateSource: 'daily' };
  const db = fakeDb({ fxDailyRates: { a: daily(77.13) }, invoices: { I: inv } });
  const r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 1234.56, method: 'Bank Transfer', who });
  const gain = Object.values(db.data.finTxns).find((t) => t.creditAccountId === 'fx_gain');
  check('the exchange gain is posted to the paisa (2,172.82)', r.status === 200 && gain
    && gain.amountPkr === 2172.82 && r.body.differencePkr === 2172.82,
  JSON.stringify({ gain: gain && gain.amountPkr, diff: r.body.differencePkr }));
  const receipt = db.data.invoices[r.body.receipt];
  const item = receipt.items[0];
  check('the receipt line names the rate its amount is worked at, not the day\'s',
    !item.title.includes('77.13') && item.title.includes('1 SAR = PKR 75.37')
      && item.unitPkr === 93048.79 && receipt.fxRate === '75.37', item.title);
  const small = { ...inv, number: 'MF-INV-20261218-0902',
    items: [{ title: 'Visa', qty: 1, unitPkr: 7507.5, unitFx: 100.1 }], fxRate: '75', totalFx: 100.1 };
  const db2 = fakeDb({ fxDailyRates: { a: daily(75) }, invoices: { J: small } });
  const r2 = await settleInvoice(db2, { invoiceId: 'J', receivedFx: 73.28, method: 'Cash', who });
  check('what is still owed is said to the cent (26.82)', r2.status === 200 && r2.body.remainingFx === 26.82,
    String(r2.body.remainingFx));
  check('every amount in the ledger is to the paisa', [...Object.values(db.data.finTxns),
    ...Object.values(db2.data.finTxns)].every((t) => paisa(t.amountPkr)));
}

console.log('\nINV-5: a payment already received is not an advance waiting for Accounts');
{
  const db = memDb();
  const SALES = 'sana.sales@example.test';
  const inv = { number: 'MF-INV-20261218-0910', kind: 'invoice', partyType: 'b2c', customerName: 'Ahmed Raza',
    phone: '0300-1112223', email: '', dept: 'tours', items: [{ title: 'Tour', qty: 2, unitPkr: 55000 }],
    discountPkr: 0, discountPct: 0, marginPkr: 0, taxPkr: 0, paidPkr: 0, status: 'unpaid',
    createdBy: SALES, createdAt: '2026-12-14T06:00:00.000Z' };
  await db.doc('invoices/t1').set(inv);
  let r = await postInvoiceSale(db, 't1', { email: SALES, all: false });
  check('posted', r.status === 200 && r.body.posted === true, JSON.stringify(r.body));
  // Accounts takes Rs 40,000 later: a receipt of the invoice, paid noted.
  await db.doc('finTxns/rcp1').set({ voucher: 'receipt', refNo: 'MF-RCP-20261218-0910-P40000', amountPkr: 40000,
    invoiceId: 't1', voided: false, debitAccountId: 'cash', creditAccountId: 'ar_customers' });
  await db.doc('invoices/t1').set({ ...inv, paidPkr: 40000, status: 'partial' });
  r = await postInvoiceSale(db, 't1', { email: SALES, all: false });
  let saved = (await db.doc('invoices/t1').get()).data();
  check('saving it again leaves nothing waiting', r.status === 200 && r.body.advancePending === false
    && saved.ledgerPending === false && saved.ledgerError === '', JSON.stringify({ b: r.body, e: saved.ledgerError }));
  // An advance typed on the invoice with no receipt still waits.
  await db.doc('invoices/t1').set({ ...inv, paidPkr: 50000, status: 'partial' });
  r = await postInvoiceSale(db, 't1', { email: SALES, all: false });
  saved = (await db.doc('invoices/t1').get()).data();
  check('only the money no receipt covers waits (Rs 10,000)', r.body.advancePending === true
    && saved.ledgerError.startsWith('PKR 10,000 received'), saved.ledgerError);
  await db.doc('finTxns/rcp1').set({ voucher: 'receipt', refNo: 'MF-RCP-20261218-0910-P40000', amountPkr: 40000,
    invoiceId: 't1', voided: true });
  r = await postInvoiceSale(db, 't1', { email: SALES, all: false });
  saved = (await db.doc('invoices/t1').get()).data();
  check('a voided receipt settled nothing', saved.ledgerError.startsWith('PKR 50,000 received'), saved.ledgerError);
}

console.log('\nINV-3: profit and margin leave out the tax collected');
{
  const invoice = { number: 'MF-INV-20261218-0920', items: [{ title: 'Air ticket', qty: 1, unitPkr: 100000 }],
    discountPkr: 0, discountPct: 0, marginPkr: 0, taxPkr: 8000, paidPkr: 0, status: 'unpaid' };
  const txns = [
    { voucher: 'sale', refNo: invoice.number, amountPkr: 100000 },
    { voucher: 'bill', refNo: `${invoice.number}-COST-1`, amountPkr: 90000 },
  ];
  const st = ps.transactionStatus(invoice, txns, [], null, { finance: true, costs: true, profit: true });
  check('the customer still owes the whole Rs 108,000', st.totalPkr === 108000 && st.outstandingPkr === 108000);
  check('profit is 100,000 - 90,000 = Rs 10,000', st.profitPkr === 10000, `profit ${st.profitPkr}`);
  const snap = ql.profitSnapshot([{ status: st }], []);
  check('the quotation shows Rs 10,000 and a 10% margin of what was earned',
    snap.invoicedPkr === 108000 && snap.profitPkr === 10000 && snap.marginPct === 10,
    JSON.stringify(snap));
  const t = ql.profitTotal([snap, { ...snap }]);
  check('the report total adds up the same way', t.profitPkr === 20000 && t.marginPct === 10
    && t.invoicedPkr === 216000, JSON.stringify(t));
  const noTax = ps.transactionStatus({ ...invoice, taxPkr: 0 }, txns, [], null,
    { finance: true, costs: true, profit: true });
  check('an invoice without tax shows what it showed before', noTax.profitPkr === 10000
    && ql.profitSnapshot([{ status: noTax }], []).marginPct === 10);
}

console.log('\nD16 / MONEY-7: "77,5" is not 775, and a seventh decimal is said plainly');
{
  check('77,5 is not a rate', fx.rateMicro('77,5') == null);
  check('1,234.5 is still 1234.5', fx.rateText(fx.rateMicro('1,234.5')) === '1234.5');
  check('77.5 is 77.5', fx.rateText(fx.rateMicro('77.5')) === '77.5');
  const db = fakeDb({ fxDailyRates: { a: daily(77) } });
  let r = await fx.resolve(db, { currency: 'SAR', date: today, override: { rate: '77,5', reason: 'agreed' },
    who, mayOverride: true });
  check('typing 77,5 is refused with a plain reason', !r.ok && /full stop/.test(r.error), r.error);
  r = await fx.resolve(db, { currency: 'SAR', date: today, override: { rate: '75.1234567', reason: 'agreed' },
    who, mayOverride: true });
  check('a seventh decimal place is refused as such', !r.ok && /six decimal places/.test(r.error), r.error);
  const v = fx.validateRate({ date: today, from: 'SAR', to: 'PKR', rate: '77,5' },
    [{ code: 'SAR', active: true }, { code: 'PKR', active: true }]);
  check('a Daily ROE of 77,5 is refused the same way', !v.ok && /full stop/.test(v.error), v.error);
}

console.log('\nRV-INV-2: "77 5" is not 775, and the reason given is the space');
{
  check('77 5 is not a rate', fx.rateMicro('77 5') == null);
  check('spaces at the ends are only trimmed', fx.rateText(fx.rateMicro(' 77.5 ')) === '77.5');
  const db = fakeDb({ fxDailyRates: { a: daily(77) } });
  for (const typed of ['77 5', '7 7']) {
    const r = await fx.resolve(db, { currency: 'SAR', date: today,
      override: { rate: typed, reason: 'agreed' }, who, mayOverride: true });
    check(`typing "${typed}" is refused because of the space`,
      !r.ok && /without spaces/.test(r.error), r.error);
  }
  const v = fx.validateRate({ date: today, from: 'SAR', to: 'PKR', rate: '77 5' },
    [{ code: 'SAR', active: true }, { code: 'PKR', active: true }]);
  check('a Daily ROE of 77 5 is refused the same way', !v.ok && /without spaces/.test(v.error), v.error);
}

console.log(`\ncalcinvoices: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
