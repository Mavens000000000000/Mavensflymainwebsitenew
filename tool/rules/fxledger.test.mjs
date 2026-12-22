import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { currencyReport, totalOf, checkInvoiceRate, settleInvoice } = require('../../functions/fx-ledger.js');
let pass = 0, fail = 0;
const ok = (n, c) => { if (c) pass++; else { fail++; console.log('FAIL', n); } };
function fakeDb(seed) {
  const data = JSON.parse(JSON.stringify(seed));
  for (const c of ['finTxns', 'invoices', 'fxDailyRates', 'fxCurrencies', 'fxOverrides', 'parties', 'activity', 'settings']) data[c] = data[c] || {};
  let n = 0;
  const snap = (c, id) => ({ id, exists: data[c][id] != null, data: () => data[c][id], ref: { c, id } });
  const query = (c, fs = []) => ({ where: (f, _o, v) => query(c, [...fs, [f, v]]), limit: () => query(c, fs),
    get: async () => ({ docs: Object.keys(data[c]).filter((id) => fs.every(([f, v]) => data[c][id][f] === v)).map((id) => snap(c, id)) }) });
  const doc = (c, id) => ({ c, id, get: async () => snap(c, id) });
  return { data, doc: (p) => doc(...p.split('/')),
    collection: (c) => ({ ...query(c), doc: (id) => doc(c, id || `auto${++n}`), add: async (v) => { data[c][`auto${++n}`] = v; } }),
    batch: () => { const ops = []; return { create: (r, v) => ops.push(() => { if (data[r.c][r.id]) throw new Error('exists'); data[r.c][r.id] = v; }),
      set: (r, v) => ops.push(() => { data[r.c][r.id] = v; }), update: (r, v) => ops.push(() => Object.assign(data[r.c][r.id], v)),
      commit: async () => ops.forEach((f) => f()) }; },
    // A transaction: reads answer live, writes land together at the end.
    runTransaction: async (fn) => { const ops = []; const out = await fn({ get: (r) => r.get(),
      create: (r, v) => ops.push(() => { if (data[r.c][r.id]) throw new Error('exists'); data[r.c][r.id] = v; }),
      set: (r, v) => ops.push(() => { data[r.c][r.id] = v; }), update: (r, v) => ops.push(() => Object.assign(data[r.c][r.id], v)) });
      ops.forEach((f) => f()); return out; } };
}
const day = new Date(Date.now() + 5 * 3600e3).toISOString().slice(0, 10);
const rate = (cur, r) => ({ from: cur, to: 'PKR', rate: String(r), date: day, status: 'approved' });
const inv = (o = {}) => ({ number: 'MF-INV-1', kind: 'invoice', customerName: 'A', dept: 'hotels', createdAt: new Date().toISOString(),
  items: [{ title: 'Hotel', qty: 2, unitPkr: 75000, unitFx: 1000 }], discountPkr: 0, discountPct: 0, marginPkr: 0, taxPkr: 0, paidPkr: 0,
  status: 'unpaid', currency: 'SAR', fxRate: '75', totalFx: 2000, rateSource: 'daily', ...o });
ok('totalOf', totalOf(inv({ discountPkr: 1000, taxPkr: 500 })) === 149500);
// rate check
let db = fakeDb({ fxDailyRates: { a: rate('SAR', 75) } });
ok('daily rate accepted', (await checkInvoiceRate(db, inv())).ok);
ok('another rate refused', !(await checkInvoiceRate(db, inv({ fxRate: '70' }))).ok);
ok('quotation rate stands', (await checkInvoiceRate(db, inv({ fxRate: '70', rateSource: 'quotation' }))).ok);
db.data.fxOverrides.o = { document: 'MF-INV-1', appliedRate: '70', currency: 'SAR' };
ok('approved override accepted', (await checkInvoiceRate(db, inv({ fxRate: '70' }))).ok);
ok('rupee invoice passes', (await checkInvoiceRate(db, inv({ currency: 'PKR' }))).ok);
// settle
const who = { email: 'acc@x', name: 'Acc' };
db = fakeDb({ fxDailyRates: { a: rate('SAR', 77.35) }, invoices: { I: inv() } });
let r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 700, method: 'Cash', who });
ok('part: book 52,500, actual 54,145, gain 1,645', r.status === 200 && r.body.bookPkr === 52500 && r.body.actualPkr === 54145 && r.body.differencePkr === 1645 && r.body.remainingFx === 1300);
r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 1300.505, method: 'Cash', who }); ok('a third decimal place refused', r.status === 400);
r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 1300.5, method: 'Cash', who }); ok('two decimal places are an amount: only "more than owed" stops it', r.status === 409);
r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 1300, method: 'Cheque', who }); ok('unknown method refused', r.status === 400);
r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 1300, method: 'Cash', rate: '70', reason: 'x', who, mayOverride: false }); ok('override without the right refused', r.status === 403);
r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 1300, method: 'Cash', who }, { isClosed: async () => true }); ok('closed month refused', r.status === 409);
r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 1300, method: 'Bank Transfer', who });
ok('balance clears exactly', r.status === 200 && r.body.paid && db.data.invoices.I.paidPkr === 150000 && db.data.invoices.I.status === 'paid');
const tx = Object.values(db.data.finTxns);
const debit = tx.reduce((a, t) => a + t.amountPkr, 0);
ok('four entries, every one balanced by construction', tx.length === 4 && debit === 52500 + 1645 + 97500 + Math.round(1300 * 77.35) - 97500);
ok('receipts carry the invoice rate', tx.filter((t) => t.voucher === 'receipt').every((t) => t.fxRate === 75 && t.currency === 'SAR'));
db = fakeDb({ invoices: { I: inv() } });
r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 100, method: 'Cash', who }); ok('no rate today: refused, nothing posted', r.status === 409 && r.body.missingRate && Object.keys(db.data.finTxns).length === 0);
r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 100, method: 'Cash', who: who }, {}); 
db = fakeDb({ invoices: { I: inv({ currency: 'PKR', fxRate: '' }) } });
r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 100, method: 'Cash', who }); ok('rupee invoice refused', r.status === 400);
// a payment that stayed with another account when the invoice went from there
db = fakeDb({ fxDailyRates: { a: rate('SAR', 75) }, invoices: { I: inv() } });
r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 500, method: 'Cash', who }); ok('first payment is F1', r.body.receipt === 'MF-RCP-1-F1');
Object.assign(db.data.finTxns.rcp_I_1, { invoiceId: '', offInvoice: 'MF-INV-1' });
Object.assign(db.data.invoices['MF-RCP-1-F1'], { relatedNumber: null, offInvoice: 'MF-INV-1' });
Object.assign(db.data.invoices.I, { paidPkr: 0, status: 'unpaid' });
const stayed = () => JSON.stringify([db.data.finTxns.rcp_I_1, db.data.invoices['MF-RCP-1-F1']]);
const asLeft = stayed();
r = await settleInvoice(db, { invoiceId: 'I', receivedFx: 2000, method: 'Cash', who });
ok('the next payment takes the next free number', r.status === 200 && r.body.receipt === 'MF-RCP-1-F2' && r.body.paid && db.data.finTxns.rcp_I_2.amountPkr === 150000);
ok('and the one that stayed is not written over', stayed() === asLeft);
// report
db = fakeDb({ finTxns: {
  a: { voucher: 'sale', date: `${day}T05:00:00Z`, amountPkr: 225000, currency: 'SAR', amountFx: 3000, fxRate: 75, debitAccountId: 'ar', creditAccountId: 'sales_hotels' },
  b: { voucher: 'receipt', date: `${day}T05:00:00Z`, amountPkr: 75000, currency: 'SAR', amountFx: 1000, fxRate: 75, debitAccountId: 'bank', creditAccountId: 'ar' },
  c: { voucher: 'journal', date: `${day}T05:00:00Z`, amountPkr: 2000, debitAccountId: 'bank', creditAccountId: 'fx_gain' },
  d: { voucher: 'journal', date: `${day}T05:00:00Z`, amountPkr: 500, debitAccountId: 'fx_loss', creditAccountId: 'ap' },
  e: { voucher: 'sale', date: `${day}T05:00:00Z`, amountPkr: 99, currency: 'SAR', amountFx: 1, voided: true },
  f: { voucher: 'sale', date: '2020-01-01T05:00:00Z', amountPkr: 280, currency: 'USD', amountFx: 1 },
  g: { voucher: 'sale', date: `${day}T05:00:00Z`, amountPkr: 1000 } } });
let rep = await currencyReport(db, { from: day, to: day });
ok('rows by currency and type', rep.rows.length === 2 && rep.rows[0].kind === 'Invoices' && rep.rows[0].amountFx === 3000 && rep.rows[0].averageRate === 75);
ok('gain, loss, net', rep.exchangeGainPkr === 2000 && rep.exchangeLossPkr === 500 && rep.netPkr === 1500);
rep = await currencyReport(db, {}); ok('no dates: everything live', rep.rows.some((x) => x.currency === 'USD'));
console.log(`fxledger: ${pass} passed, ${fail} failed`); process.exit(fail ? 1 : 0);
