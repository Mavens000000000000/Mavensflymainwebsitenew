// Which service of an invoice a vendor cost paid for: the server's half of
// one table (fixtures/cost-line-of-bill.json). The console's half is
// test/cost_line_of_bill_test.dart.
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const places = require('../../functions/cost-places.js');
const { uncostedInvoices } = require('../../functions/uncosted-reminder.js');
const bc = require('../../functions/booking-costs.js');
let pass = 0, fail = 0;
const check = (name, cond, extra = '') => { if (cond) { pass++; console.log(`  ok    ${name}`); } else { fail++; console.log(`  FAIL  ${name} ${extra}`); } };

const { cases } = JSON.parse(readFileSync(new URL('./fixtures/cost-line-of-bill.json', import.meta.url), 'utf8'));
const N = 'MF-INV-20261222-0001';

/** A case as the books hold it: the invoice and its entries. */
const world = (c) => {
  const invoice = { id: N, number: N, kind: 'invoice', status: 'unpaid', customerName: 'Sample Agency', dept: c.dept || 'visas',
    items: c.lines.map((title) => ({ title, qty: 1, unitPkr: 45000 })) };
  const txns = c.entries.flatMap((e) => {
    const refNo = `${N}-${e.ref}`;
    const partyId = e.vendor || 'V1';
    const bill = { voucher: 'bill', refNo, debitAccountId: `cos_${e.service}`, creditAccountId: 'ap', partyId, amountPkr: 36100,
      date: '2026-12-22', dept: invoice.dept, description: `Cost of invoice ${N} — ${e.says}`, createdAt: e.at || '2026-12-22T09:00:00.000Z',
      approved: true, voided: !!e.voidedAt, ...(e.voidedAt ? { voidedAt: e.voidedAt } : {}), ...(e.replaces ? { replacesRef: `${N}-${e.replaces}` } : {}) };
    return e.back ? [bill, { voucher: 'journal', refNo: `${refNo}-REV`, debitAccountId: 'ap', creditAccountId: bill.debitAccountId, partyId,
      amountPkr: 36100, date: '2026-12-22', description: `Reversal of ${refNo} — ${bill.description}`, createdAt: '2026-12-22T13:00:00.000Z',
      approved: e.back !== 'waits', voided: e.back === 'voided' }] : [bill];
  });
  return { invoice, txns };
};
const short = (ref) => ref.slice(N.length + 1);
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

console.log('1. the shared table, by the rule itself');
check('the table has its cases', cases.length >= 62, `${cases.length}`);
for (const c of cases) {
  const { invoice, txns } = world(c);
  const r = places.invoiceCosts(invoice, places.costsByInvoice(txns).get(N));
  const got = { on: Object.fromEntries([...r.on].map(([ref, at]) => [short(ref), at.map((i) => i + 1)]).sort()),
    noCost: r.noCost.map((i) => i + 1), whole: r.whole.map((t) => short(t.refNo)).sort() };
  const want = { on: Object.fromEntries(Object.entries(c.on).sort()), noCost: c.noCost, whole: [...c.whole].sort() };
  check(c.about, same(got, want), `\n        got  ${JSON.stringify(got)}\n        want ${JSON.stringify(want)}`);
}

console.log('\n2. the same table, by what the server answers');
for (const c of cases) {
  const { invoice, txns } = world(c);
  const db = memDb();
  const vendors = [...new Set(txns.map((t) => t.partyId))];
  for (const v of vendors) await db.doc(`parties/${v}`).set({ name: `Sample Vendor ${v}`, type: 'vendor' });
  await db.doc(`invoices/${N}`).set(invoice);
  await db.doc('confirmedBookings/BK-1').set({ number: 'BK-1', invoiceNumber: N, dept: invoice.dept,
    components: c.lines.map((title, i) => ({ id: `inv${i + 1}`, kind: 'other', status: 'draft', fields: { title } })) });
  for (const [i, t] of txns.entries()) await db.doc(`finTxns/t${i}`).set(t);
  const listed = uncostedInvoices([invoice], txns);
  const out = new Set(txns.filter((t) => t.voided || txns.some((r) => r.refNo === `${t.refNo}-REV` && !r.voided)).map((t) => t.refNo));
  const lineOf = (rows) => Object.fromEntries(rows.map((r) => [short(r.refNo), r.line]).sort());
  const first = Object.fromEntries(Object.entries(c.on).map(([ref, at]) => [ref, at[0] || 0]).sort());
  const all = lineOf(await bc.allBills(db));
  // What one vendor's own sheet says of his bills, the other vendors' costs of the invoice not in it.
  const his = lineOf((await Promise.all(vendors.map((v) => bc.vendorBills(db, v)))).flat());
  const ofOne = lineOf((await Promise.all(vendors.map((v) => bc.allBills(db, { vendorId: v })))).flat());
  const booking = (await bc.readAll(db))['BK-1'] || { components: {}, otherCosts: [] };
  const wantLines = Object.entries(c.on).filter(([ref]) => !out.has(`${N}-${ref}`));
  const onLines = [...new Set(wantLines.flatMap(([, at]) => at.slice(0, 1)))].sort().map((i) => `inv${i}`);
  const got = { missing: listed.length > 0, lines: (listed[0] || { lines: 0 }).lines, all, his, ofOne,
    booking: Object.keys(booking.components).sort(), other: booking.otherCosts.map((o) => short(o.description.split(' · ')[1])).sort() };
  const want = { missing: c.missing, lines: c.missing ? c.noCost.length : 0, all: first, his: first, ofOne: first, booking: onLines, other: [...c.whole].sort() };
  check(`${c.about}: the morning notice, the bills sheet, each vendor's own bills and the booking`, same(got, want),
    `\n        got  ${JSON.stringify(got)}\n        want ${JSON.stringify(want)}`);
}

console.log(`\ncostplaces: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
