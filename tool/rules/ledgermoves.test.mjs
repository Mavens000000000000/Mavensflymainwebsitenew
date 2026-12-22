/**
 * The server's part of money that moves with an invoice, between two desks
 * (release 24, money findings 9, 13 and 18):
 *
 *  - the sale is not parted from money of its account applied to the
 *    invoice with Excess Amount when a selling desk changes the agent;
 *  - a riyal payment reads the invoice again inside the transaction that
 *    writes it, and starts afresh when Paid moved meanwhile; one press of
 *    the button, answered once, is answered with the first receipt when
 *    its key comes again;
 *  - the sale follows the invoice as it stands when the invoice changes
 *    under the posting.
 *
 * The functions run on a small database that behaves as Firestore does
 * for a transaction: a document read inside it and written by somebody
 * else before the commit makes the whole transaction run again. `onRead`
 * lets the other desk work between two reads.
 *
 *   node tool/rules/ledgermoves.test.mjs
 */
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { settleInvoice } = require('../../functions/fx-ledger.js');
const il = require('../../functions/invoice-ledger.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

// ── A database that runs a transaction again when a read document changed ──

function db(seed = {}) {
  const docs = new Map(Object.entries(JSON.parse(JSON.stringify(seed))));
  const clone = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)));
  let auto = 0;
  const me = { docs, onRead: null, reads: 0 };
  const read = async (path) => {
    const k = me.reads += 1;
    await null;
    if (me.onRead) await me.onRead(path, k);
  };
  const snap = (path) => {
    const d = docs.get(path);
    return { id: path.split('/').pop(), exists: d !== undefined, ref: ref(path),
      data: () => clone(d), get: (f) => clone((d || {})[f]) };
  };
  const put = (path, v) => docs.set(path, clone(v));
  const ops = {
    set: (path, v, o) => put(path, o && o.merge ? { ...(docs.get(path) || {}), ...v } : v),
    update: (path, v) => {
      if (!docs.has(path)) throw new Error(`NOT_FOUND ${path}`);
      put(path, { ...docs.get(path), ...v });
    },
    create: (path, v) => {
      if (docs.has(path)) { const e = new Error(`6 ALREADY_EXISTS: ${path}`); e.code = 6; throw e; }
      put(path, v);
    },
    delete: (path) => docs.delete(path),
  };
  const commit = (list) => {
    const before = new Map(docs);
    try { list.forEach(([k, ...a]) => ops[k](...a)); }
    catch (e) { docs.clear(); before.forEach((v, k) => docs.set(k, v)); throw e; }
  };
  const ref = (path) => ({ id: path.split('/').pop(), path,
    get: async () => { await read(path); return snap(path); },
    set: async (v, o) => commit([['set', path, v, o]]),
    update: async (v) => commit([['update', path, v]]),
    create: async (v) => commit([['create', path, v]]),
    delete: async () => commit([['delete', path]]),
    collection: (c) => collection(`${path}/${c}`) });
  const match = (v, op, w) => (op === '==' ? v === w : op === 'in' ? w.includes(v)
    : op === '<' ? v < w : op === '<=' ? v <= w : op === '>' ? v > w : v >= w);
  const query = (col, fs = [], lim = Infinity) => ({
    where: (f, op, v) => query(col, [...fs, [f, op, v]], lim),
    orderBy: () => query(col, fs, lim),
    limit: (k) => query(col, fs, k),
    paths: () => [...docs.keys()].filter((p) => p.startsWith(`${col}/`) &&
      !p.slice(col.length + 1).includes('/') &&
      fs.every(([f, op, v]) => match((docs.get(p) || {})[f], op, v))).slice(0, lim),
    async get() {
      await read(col);
      const list = this.paths().map(snap);
      return { docs: list, empty: !list.length, size: list.length };
    } });
  const collection = (col) => ({ ...query(col),
    doc: (id) => ref(`${col}/${id || `auto${++auto}`}`),
    add: async (v) => { const r = ref(`${col}/auto${++auto}`); await r.set(v); return r; } });
  const writer = (list) => {
    const w = {};
    for (const k of Object.keys(ops)) w[k] = (r, ...a) => { list.push([k, r.path, ...a]); return w; };
    return w;
  };
  return Object.assign(me, { doc: ref, collection,
    batch: () => { const list = []; return { ...writer(list), commit: async () => { await null; commit(list); } }; },
    async runTransaction(fn) {
      for (let i = 0; i < 5; i++) {
        const list = [];
        const seen = [];
        const tx = { ...writer(list),
          get: async (q) => {
            if (list.length) throw new Error('reads before writes');
            const s = await q.get();
            const keep = () => JSON.stringify(q.paths ? q.paths().map((p) => [p, docs.get(p)]) : docs.get(q.path) ?? null);
            const was = keep();
            seen.push(() => keep() === was);
            return s;
          } };
        const out = await fn(tx);
        if (!seen.every((f) => f())) continue;
        commit(list);
        return out;
      }
      throw new Error('ABORTED');
    } });
}

// ── The books ──────────────────────────────────────────────────────────────

const who = { email: 'accounts@example.test', name: 'Accounts' };
const sales = { email: 'sales@example.test', all: false };
const day = new Date(Date.now() + 5 * 3600e3).toISOString().slice(0, 10);
const rate = { from: 'SAR', to: 'PKR', rate: '75', date: day, status: 'approved' };
const gill = { name: 'Gill Travel', type: 'agent', code: 'AG-0001', phone: '0300-7777777',
  phoneKey: '3007777777', nameKey: 'gill travel' };
const noor = { name: 'Noor Tours', type: 'agent', code: 'AG-0002', phone: '0300-8888888',
  phoneKey: '3008888888', nameKey: 'noor tours' };
const at = new Date().toISOString();
const sar = (o = {}) => ({ number: 'MF-INV-1', kind: 'invoice', partyType: 'b2b', agentId: 'AG1',
  customerName: 'Gill Travel', agencyName: 'Gill Travel', phone: gill.phone, dept: 'hotels',
  createdAt: at, createdBy: sales.email, items: [{ title: 'Hotel', qty: 1, unitPkr: 150000, unitFx: 2000 }],
  discountPkr: 0, discountPct: 0, marginPkr: 0, taxPkr: 0, paidPkr: 0, status: 'unpaid',
  currency: 'SAR', fxRate: '75', totalFx: 2000, rateSource: 'daily', ...o });
const pkr = (o = {}) => ({ ...sar(), items: [{ title: 'Hotel', qty: 1, unitPkr: 300000 }],
  currency: 'PKR', fxRate: '', totalFx: 0, rateSource: '', ...o });
const sale = (o = {}) => ({ voucher: 'sale', refNo: 'MF-INV-1', date: at, amountPkr: 150000,
  partyId: 'AG1', invoiceId: 'I', debitAccountId: 'ar_AG1', creditAccountId: 'sales_hotels',
  voided: false, approved: true, currency: 'SAR', fxRate: 75, amountFx: 2000, ...o });
const voucher = (o = {}) => ({ voucher: 'receipt', refNo: 'MF-VCH-1', date: at, amountPkr: 50000,
  partyId: 'AG1', debitAccountId: 'bank', creditAccountId: 'ar_AG1', voided: false, approved: true,
  description: 'Gill Travel deposit', invoiceAllocations: [], ...o });
const books = (more) => db({ 'parties/AG1': gill, 'parties/AG2': noor, 'fxDailyRates/a': rate, ...more });
const rows = (d) => [...d.docs].filter(([k]) => k.startsWith('finTxns/')).map(([k, v]) => ({ id: k.slice(8), ...v }));
const live = (d) => rows(d).filter((e) => e.voided !== true);
const own = (d) => live(d).filter((e) => e.voucher === 'receipt' && e.invoiceId === 'I' && !e.offInvoice)
  .reduce((a, e) => a + e.amountPkr, 0);
const applied = (d) => rows(d).flatMap((e) => e.invoiceAllocations || [])
  .filter((a) => a.invoiceNumber === 'MF-INV-1').reduce((a, x) => a + x.amountPkr, 0);
const settle = (d, o = {}) => settleInvoice(d, { invoiceId: 'I', receivedFx: 700, method: 'Bank Transfer', who, ...o },
  { partyIdFor: il.partyIdFor, isClosed: async () => false });

console.log('\nThe sale is not parted from money applied with Excess Amount (finding 9)');
for (const pending of [0, 20000]) {
  // Sales changed the agent to Noor Tours; the sale stands on Gill, whose
  // voucher of Rs 50,000 is applied to the invoice.
  const d = books({ 'invoices/I': pkr({ paidPkr: 50000 + pending, status: 'partial', agentId: 'AG2',
    customerName: 'Noor Tours', agencyName: 'Noor Tours', phone: noor.phone, ledgerPending: pending > 0 }),
    'finTxns/s': sale({ amountPkr: 300000, currency: 'PKR', fxRate: 0, amountFx: 0 }),
    'finTxns/v': voucher({ invoiceAllocations: [{ invoiceNumber: 'MF-INV-1', amountPkr: 50000 }] }) });
  const p = await il.postInvoiceSale(d, 'I', sales);
  check(`advance waiting ${pending}: refused in words, 409 moneyStays`,
    p.status === 409 && p.body.moneyStays === true &&
      p.body.error.startsWith('PKR 50,000 received on MF-INV-1 stands on the account of Gill Travel'),
    JSON.stringify(p));
  check(`advance waiting ${pending}: the sale stays on Gill`, d.docs.get('finTxns/s').partyId === 'AG1');
}
{
  // The same with a receipt of its own: both counted.
  const d = books({ 'invoices/I': pkr({ paidPkr: 80000, status: 'partial', agentId: 'AG2',
    customerName: 'Noor Tours', agencyName: 'Noor Tours', phone: noor.phone }),
    'finTxns/s': sale({ amountPkr: 300000, currency: 'PKR' }),
    'finTxns/r': voucher({ refNo: 'MF-RCP-1-P30000', invoiceId: 'I', amountPkr: 30000 }),
    'finTxns/v': voucher({ invoiceAllocations: [{ invoiceNumber: 'MF-INV-1', amountPkr: 50000 }] }) });
  const p = await il.postInvoiceSale(d, 'I', sales);
  check('a receipt of its own beside the applied money: PKR 80,000 stands on Gill',
    p.status === 409 && p.body.error.startsWith('PKR 80,000 received on MF-INV-1'), JSON.stringify(p));
}
{
  // Nothing of Gill's on it: the sale follows the invoice.
  const d = books({ 'invoices/I': pkr({ agentId: 'AG2', customerName: 'Noor Tours', agencyName: 'Noor Tours', phone: noor.phone }),
    'finTxns/s': sale({ amountPkr: 300000, currency: 'PKR' }), 'finTxns/v': voucher() });
  const p = await il.postInvoiceSale(d, 'I', sales);
  check('without money on it the sale goes to Noor', p.status === 200 && d.docs.get('finTxns/s').partyId === 'AG2',
    JSON.stringify(p));
}

console.log('\nThe sale follows the invoice as it stands (finding 18)');
for (const what of ['Noor', 'price']) {
  const bad = [];
  let last = 0;
  for (let k = 1; k <= 40; k++) {
    const d = books({ 'invoices/I': pkr({ notes: 'n' }), 'finTxns/s': sale({ amountPkr: 300000, currency: 'PKR', fxRate: 0, amountFx: 0 }) });
    let done = false;
    d.onRead = (_, n) => {
      if (n !== k || done) return;
      done = true;
      // Accounts gives it to Noor (invoice and sale in one commit), or
      // corrects the price to 350,000.
      const i = d.docs.get('invoices/I'); const s = d.docs.get('finTxns/s');
      if (what === 'Noor') {
        d.docs.set('invoices/I', { ...i, agentId: 'AG2', customerName: 'Noor Tours', agencyName: 'Noor Tours', phone: noor.phone });
        d.docs.set('finTxns/s', { ...s, partyId: 'AG2' });
      } else {
        d.docs.set('invoices/I', { ...i, items: [{ title: 'Hotel', qty: 1, unitPkr: 350000 }] });
        d.docs.set('finTxns/s', { ...s, amountPkr: 350000 });
      }
    };
    const p = await il.postInvoiceSale(d, 'I', sales);
    d.onRead = null;
    if (!done) break;
    last = k;
    const i = d.docs.get('invoices/I'); const s = d.docs.get('finTxns/s');
    if (p.status !== 200 || s.partyId !== i.agentId || s.amountPkr !== i.items[0].unitPkr) bad.push(`${k}:${p.status}`);
  }
  check(`${what} changed at any of ${last} reads: the sale agrees with the invoice every time`, last > 0 && bad.length === 0,
    `wrong at ${bad.join(', ')}`);
}
{
  const d = books({ 'invoices/I': pkr(), 'finTxns/s': sale({ amountPkr: 300000, currency: 'PKR' }) });
  check('changedMeanwhile: account, name, phone, amount, cancelled; not a note',
    il.changedMeanwhile(pkr(), pkr({ agentId: 'AG2' })) && il.changedMeanwhile(pkr(), pkr({ customerName: 'X' })) &&
    il.changedMeanwhile(pkr(), pkr({ phone: '1' })) && il.changedMeanwhile(pkr(), pkr({ taxPkr: 10 })) &&
    il.changedMeanwhile(pkr(), pkr({ status: 'cancelled' })) && !il.changedMeanwhile(pkr(), pkr({ notes: 'later' })));
  const p = await il.postInvoiceSale(d, 'I', sales);
  check('a quiet posting still posts', p.status === 200 && d.docs.get('finTxns/s').partyId === 'AG1');
}

console.log('\nA riyal payment reads Paid again inside its transaction (finding 13)');
{
  const bad = [];
  let last = 0;
  for (let k = 1; k <= 20; k++) {
    const d = books({ 'invoices/I': sar(), 'finTxns/s': sale(), 'finTxns/v': voucher() });
    let done = false;
    d.onRead = (_, n) => {
      if (n !== k || done) return;
      done = true;
      // Another desk applies Rs 50,000 of Excess Amount.
      d.docs.set('finTxns/v', { ...d.docs.get('finTxns/v'), invoiceAllocations: [{ invoiceNumber: 'MF-INV-1', amountPkr: 50000 }] });
      const i = d.docs.get('invoices/I');
      d.docs.set('invoices/I', { ...i, paidPkr: i.paidPkr + 50000, status: 'partial' });
    };
    const r = await settle(d);
    d.onRead = null;
    if (!done) break;
    last = k;
    const i = d.docs.get('invoices/I');
    if (r.status !== 200 || i.paidPkr !== own(d) + applied(d) || i.paidPkr !== 102500) bad.push(`${k}:${r.status}/${i.paidPkr}`);
  }
  check(`applied at any of ${last} reads: Paid 102,500 every time`, last > 0 && bad.length === 0, `wrong at ${bad.join(', ')}`);
}
{
  const bad = [];
  let last = 0;
  for (let k = 1; k <= 20; k++) {
    const d = books({ 'invoices/I': sar({ paidPkr: 50000, status: 'partial' }), 'finTxns/s': sale(),
      'finTxns/v': voucher({ invoiceAllocations: [{ invoiceNumber: 'MF-INV-1', amountPkr: 50000 }] }) });
    let done = false;
    d.onRead = (_, n) => {
      if (n !== k || done) return;
      done = true;
      // Another desk takes the Rs 50,000 off again.
      d.docs.set('finTxns/v', { ...d.docs.get('finTxns/v'), invoiceAllocations: [] });
      d.docs.set('invoices/I', { ...d.docs.get('invoices/I'), paidPkr: 0, status: 'unpaid' });
    };
    const r = await settle(d);
    d.onRead = null;
    if (!done) break;
    last = k;
    const i = d.docs.get('invoices/I');
    if (r.status !== 200 || i.paidPkr !== own(d) + applied(d) || i.paidPkr !== 52500) bad.push(`${k}:${r.status}/${i.paidPkr}`);
  }
  check(`taken off at any of ${last} reads: Paid 52,500 every time`, last > 0 && bad.length === 0, `wrong at ${bad.join(', ')}`);
}
{
  // The invoice is cancelled while the payment is worked out: refused.
  const d = books({ 'invoices/I': sar(), 'finTxns/s': sale() });
  let done = false;
  d.onRead = (_, n) => {
    if (n !== 3 || done) return;
    done = true;
    d.docs.set('invoices/I', { ...d.docs.get('invoices/I'), status: 'cancelled' });
  };
  const r = await settle(d);
  d.onRead = null;
  check('cancelled meanwhile: refused, nothing posted', done && r.status === 409 && live(d).filter((e) => e.voucher === 'receipt').length === 0,
    JSON.stringify(r));
}

console.log('\nOne press of the button is answered once (finding 13)');
{
  const d = books({ 'invoices/I': sar(), 'finTxns/s': sale() });
  const first = await settle(d, { pressKey: 'press-1' });
  const again = await settle(d, { pressKey: 'press-1' });
  const receipts = live(d).filter((e) => e.voucher === 'receipt');
  check('the first press posts F1', first.status === 200 && first.body.receipt === 'MF-RCP-1-F1' && !first.body.repeated);
  check('the same key again: the first receipt, nothing posted twice',
    again.status === 200 && again.body.repeated === true && again.body.receipt === 'MF-RCP-1-F1' &&
      again.body.bookPkr === first.body.bookPkr && again.body.receivedFx === 700 && receipts.length === 1 &&
      d.docs.get('invoices/I').paidPkr === 52500,
    JSON.stringify(again));
  check('the receipt carries the key', receipts[0].pressKey === 'press-1');
  const other = await settle(d, { pressKey: 'press-2' });
  check('another press posts the next receipt', other.status === 200 && other.body.receipt === 'MF-RCP-1-F2' &&
    live(d).filter((e) => e.voucher === 'receipt').length === 2 && d.docs.get('invoices/I').paidPkr === 105000,
  JSON.stringify(other));
  const bare = books({ 'invoices/I': sar(), 'finTxns/s': sale() });
  await settle(bare); await settle(bare);
  check('without a key (an older console) each call posts, as before',
    live(bare).filter((e) => e.voucher === 'receipt').length === 2);
}
{
  // Two desks at once: both posted, Paid is the sum.
  const d = books({ 'invoices/I': sar(), 'finTxns/s': sale() });
  const out = await Promise.all([settle(d, { pressKey: 'a' }), settle(d, { receivedFx: 500, pressKey: 'b' })]);
  check('two desks at once: two receipts, Paid 90,000',
    out.every((r) => r.status === 200) && d.docs.get('invoices/I').paidPkr === 90000 &&
      live(d).filter((e) => e.voucher === 'receipt').length === 2,
    JSON.stringify(out.map((r) => r.body.receipt || r.body.error)));
}

console.log(`\nledgermoves: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
