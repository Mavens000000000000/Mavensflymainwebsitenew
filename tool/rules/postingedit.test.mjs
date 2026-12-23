/**
 * Correcting a posted entry (owner, 21 Dec): the money math the route
 * /admin/posting/edit-posted runs inside its one transaction, and the
 * route itself on a posting made through the real Post route: what it
 * changes, what it leaves alone, and what it refuses in words.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingedit.test.mjs
 *
 * Every name, passport and address here is made up.
 */
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { ACCOUNTS, SALES, VISA_DESK, postingWorld } from './posting-world.mjs';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

console.log('\n1. the money math of a correction');
{
  // Invoice MF-INV-1: One 45,000 + Two 45,000 + Three 38,000 =
  // 128,000. 50,000 received, so Partially Paid.
  const items = [
    { title: 'Umrah visa — Test Traveller One', qty: 1, unitPkr: 45000,
      postingRowId: 'row-one' },
    { title: 'Umrah visa — Test Traveller Two', qty: 1, unitPkr: 45000,
      postingRowId: 'row-two' },
    { title: 'Umrah visa — Test Traveller Three', qty: 1, unitPkr: 38000 },
  ];
  check('the invoice totals 128,000', sp.invoiceTotal({ items }) === 128000);
  check('50,000 received on it is partial', sp.statusForInvoice(128000, 50000) === 'partial');

  // Rate edit, same account: One 45,000 to 40,000. Total 123,000,
  // balance 73,000. Paid past the new total reads Paid, never negative.
  const edited = items.map((i, n) => (n === 0 ? { ...i, unitPkr: 40000 } : i));
  check('a rate down to 40,000 brings the total to 123,000 and the balance to 73,000',
    sp.invoiceTotal({ items: edited }) === 123000 && 123000 - 50000 === 73000);
  check('paid past the new total reads Paid; nothing paid reads unpaid',
    sp.statusForInvoice(40000, 45000) === 'paid' && sp.statusForInvoice(90000, 0) === 'unpaid');

  // Move Three out: the old invoice keeps 90,000, the new one carries
  // 38,000. Together still 128,000 — nothing duplicated, nothing lost.
  const idx = sp.lineIndexForRow(items, 'row-three', 'Umrah visa — Test Traveller Three', 38000);
  check('a line from before the stamp is found by its title and amount', idx === 2);
  const left = items.filter((_, n) => n !== idx);
  check('the line that leaves takes exactly its own amount with it',
    sp.invoiceTotal({ items: left }) === 90000 && 90000 + 38000 === 128000);

  // The stamped line is found even after its title and rate changed;
  // an unknown line is -1, so the endpoint refuses instead of guessing.
  check('the stamped line is found after its title and rate changed',
    sp.lineIndexForRow(items, 'row-two', 'anything', 1) === 1);
  check('an unknown line is not guessed', sp.lineIndexForRow(items, 'row-x', 'nope', 1) === -1);

  // A rebuilt line carries the row stamp and the new rate.
  const line = sp.invoiceItem('visa', { fields: { name: 'Test Traveller One',
    passportNumber: 'ZZ0000001', visaType: 'Umrah', salePkr: 40000 } }, 'row-one');
  check('a rebuilt line carries the new rate, the row stamp and the title',
    line.unitPkr === 40000 && line.postingRowId === 'row-one'
    && line.title === 'Umrah visa — Test Traveller One');
}

console.log('\n2. what the console is shown of a corrected entry');
{
  // The correction history reaches the console whole.
  const pub = sp.publicRow('row-one', {
    service: 'visa', fields: { name: 'Test Traveller One', salePkr: 40000 },
    state: 'imported', agentId: 'AG2', agentName: 'Test Agent Two',
    posting: { ref: 'MF-PST-1', invoice: 'MF-INV-9', amountPkr: 40000,
      byName: 'Accounts', at: '2026-12-21T10:00:00Z' },
    edits: [{ byName: 'CEO', at: '2026-12-21T16:00:00Z',
      reason: 'wrong agent', changed: ['Account', 'Sale amount (PKR)'],
      from: { agentName: 'Test Agent One', invoice: 'MF-INV-1', amountPkr: 45000 },
      to: { agentName: 'Test Agent Two', invoice: 'MF-INV-9', amountPkr: 40000 } }],
  }, { paidPkr: 0, items: [{ qty: 1, unitPkr: 40000 }] }, 0);
  check('one correction, by whom, from which account, to which amount',
    pub.edits.length === 1 && pub.edits[0].by === 'CEO'
    && pub.edits[0].fromAgent === 'Test Agent One' && pub.edits[0].toAmountPkr === 40000,
    JSON.stringify(pub.edits));
  check('with the invoice total', pub.invoiceTotalPkr === 40000);

  // Old posted row linked through an invoice (owner screenshot 21 Dec):
  // no agentName, no salePkr, no posting ref on the row — account, rate
  // and reference resolve from the invoice, nothing invented.
  const old = sp.publicRow('row-old', {
    service: 'visa', state: 'imported',
    fields: { name: 'Test Traveller Four', passportNumber: 'ZZ0000004',
      visaType: 'Umrah Visa', gender: 'Male' },
    posting: { invoice: 'MF-INV-20261221-0018', via: 'invoice',
      account: 'agent', by: 'accounts@example.test',
      at: '2026-12-21T16:33:00Z' },
  }, { number: 'MF-INV-20261221-0018', customerName: 'Test Agent Two',
    agentId: 'AG9', paidPkr: 0,
    items: [{ title: 'Umrah visa — Test Traveller Four', qty: 1,
      unitPkr: 35420,
      details: [{ l: 'Passport number', v: 'ZZ0000004' }] }] }, 0);
  check('a row linked through its invoice reads the account from it',
    old.agentName === 'Test Agent Two' && old.agentId === 'AG9');
  check('and the rate, the reference and the total',
    old.fields.salePkr === 35420 && old.posting.amountPkr === 35420
    && old.posting.ref === 'Posted via invoice' && old.invoiceTotalPkr === 35420);
  check('what is truly empty stays empty', old.fields.nationality === undefined);

  // A shared invoice: the rate is this traveller's own line, found by
  // passport, not a neighbour's; an unidentifiable line stays blank.
  const shared = sp.publicRow('row-b', {
    service: 'visa', state: 'imported',
    fields: { name: 'Test Traveller Five', passportNumber: 'ZZ0000005' },
    posting: { invoice: 'MF-INV-2', via: 'invoice', by: 'x', at: '' },
  }, { customerName: 'Test Agent One', paidPkr: 0, items: [
    { title: 'Umrah visa', qty: 1, unitPkr: 45000,
      details: [{ l: 'Passport number', v: 'ZZ0000004' }] },
    { title: 'Umrah visa', qty: 1, unitPkr: 38000,
      details: [{ l: 'Passport number', v: 'ZZ0000005' }] }] }, 0);
  check('on a shared invoice the rate is the traveller\'s own line',
    shared.fields.salePkr === 38000 && shared.agentName === 'Test Agent One');
}

const D = '2027-01-10', R = '2027-01-25';
/**
 * Visas on Test Agent One, posted by Accounts through the real Post
 * route: [people] is `{ id: [rate, cost] }`, cost 0 for none, or
 * `{ costPkr, fx }` for one entered in another currency.
 */
async function posting(people, { description = '', travel = null, fields = {} } = {}) {
  const w = await postingWorld();
  const ids = Object.keys(people);
  ids.forEach((id, i) => w.put(`postingRows/${id}`, { service: 'visa', state: 'imported', line: i + 1,
    key: `ZZ000000${i + 1}|umrah`, agentId: 'AG1', agentName: 'Test Agent One', posting: null, cost: null,
    fields: { name: `Test Traveller ${id}`, passportNumber: `ZZ000000${i + 1}`, visaType: 'Umrah', gender: 'Male',
      travelDate: '', returnDate: '', salePkr: people[id][0], ...fields } }));
  const costs = {}, fx = {};
  for (const id of ids) {
    const c = people[id][1];
    if (!c) continue;
    costs[id] = { vendorId: 'V1', costPkr: c.costPkr || c };
    if (c.fx) fx[id] = c.fx;
  }
  const r = await w.call(ACCOUNTS, '/admin/posting/post', { ids, agentId: 'AG1', description,
    rates: Object.fromEntries(ids.map((id) => [id, people[id][0]])), costs, fx: { costs: fx }, travel });
  const { invoice, ref } = r.body.postings[0];
  w.updates.length = 0;
  const day = invoice.split('-')[2];
  return { ...w, invoice, ref,
    edit: (id, body, who = ACCOUNTS) => w.call(who, '/admin/posting/edit-posted', { id, ...body }),
    row: (id) => w.get(`postingRows/${id}`),
    inv: (n = invoice) => w.get(`invoices/${n}`),
    sale: (n = invoice) => w.get(`finTxns/sale_${n}`),
    fin: (id) => w.get(`finTxns/${id}`),
    /** Every vendor bill in the books. */
    bills: () => [...w.db.store.entries()].filter(([k, v]) => k.startsWith('finTxns/') && v.voucher === 'bill')
      .map(([k, v]) => ({ id: k.slice(8), ...v })),
    /** How many invoice numbers were taken today. */
    numbers: () => (w.get(`counters/invoices-${day}`) || {}).n,
    line: (id, n = invoice) => (w.get(`invoices/${n}`).items || []).find((i) => i.postingRowId === id) };
}
const detail = (line, label) => ((line || {}).details || []).filter((d) => d.l === label).map((d) => d.v).join();
const last = (row) => (row.edits || []).at(-1) || {};
const unvoids = [];
/** Ends a case; whatever it did, no entry may have been brought back. */
const done = (w, name) => {
  if (w.updates.some((u) => u.patch.voided === false)) unvoids.push(name);
  w.close();
};
const total = (inv) => sp.invoiceTotal(inv);
/** The vendor bills both languages read (postingbill.fixtures.json). */
const BILLS = JSON.parse(readFileSync(new URL('./postingbill.fixtures.json', import.meta.url), 'utf8')).cases;
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
/** The bill of fixture [c] as it must stand on [invoice]. */
const billOn = (c, invoice) => Object.fromEntries(Object.entries(c.bill).map(([k, v]) =>
  [k, typeof v === 'string' ? v.replaceAll(c.invoice, invoice) : v]));
/** Those facts of the bill that stands in the books. */
const asKept = (bill, want) => Object.fromEntries(Object.keys(want).map((k) => [k, (bill || {})[k]]));
const riyals = (amount, rate = 75) => ({ costPkr: amount * rate, fx: { currency: 'SAR', amount, rate } });
/** A bill entered in Costs and vendors for line [k]. */
const consoleBill = (w, n, k, extra = {}) => w.bill(`${w.invoice}-COST-${n}`, { amountPkr: 28000, invoiceId: w.invoice,
  description: `Cost of invoice ${w.invoice} — Visa — Test Vendor Two — Line ${k}: Umrah visa — PKR 28,000 per person × 1 person = PKR 28,000`,
  ...extra });

console.log('\n3. a rate correction');
{
  const w = await posting({ one: [45000, 30000], two: [45000, 0], three: [38000, 0] },
    { description: 'Group of Test Agent One', travel: { departure: D, return: R } });
  const before = w.row('one');
  let r = await w.edit('one', { fields: { salePkr: '40000' }, reason: 'rate agreed' });
  check('the line, the invoice, the sale entry and the row take the new rate', r.status === 200
    && w.line('one').unitPkr === 40000 && total(w.inv()) === 123000 && w.sale().amountPkr === 123000
    && w.row('one').posting.amountPkr === 40000 && w.row('one').fields.salePkr === 40000 && r.body.newTotalPkr === 123000,
    JSON.stringify(r.body));
  check('the Description written at posting stays on the line, like the other lines have it',
    detail(w.line('one'), 'Description') === 'Group of Test Agent One'
    && detail(w.line('two'), 'Description') === 'Group of Test Agent One', JSON.stringify(w.line('one')));
  check('the travel dates typed at posting stay, with nothing new in their history',
    JSON.stringify(w.row('one').travel) === JSON.stringify(before.travel), JSON.stringify(w.row('one').travel));
  check('and are not put on this one line of the invoice', !detail(w.line('one'), 'Travel date')
    && !detail(w.line('one'), 'Return date') && !w.row('one').fields.travelDate, JSON.stringify(w.line('one')));
  check('the correction names the sale amount only', last(w.row('one')).changed.join() === 'Sale amount (PKR)',
    JSON.stringify(last(w.row('one'))));
  check('the vendor bill is not written at all', !w.updates.some((u) => /COST/.test(u.path))
    && w.row('one').cost.bill === `${w.invoice}-COST-1`, JSON.stringify(w.updates.map((u) => u.path)));
  done(w, 'a rate correction');
}
{
  // The same, from each window a clerk may still have open.
  const all = (row, extra) => ({ name: row.fields.name, passportNumber: row.fields.passportNumber,
    visaType: row.fields.visaType, gender: row.fields.gender, salePkr: '40000', ...extra });
  for (const [name, dates, seen] of [
    ['this window, which says what it showed', { travelDate: D, returnDate: R }, { departure: D, return: R }],
    ['a tab of the 15th change, which shows no dates', { travelDate: '', returnDate: '' }, undefined],
    ['a tab of the 16th change, which sends both dates', { travelDate: D, returnDate: R }, undefined],
    ['a card opened before the dates were saved', { travelDate: '', returnDate: '' }, { departure: '', return: '' }],
  ]) {
    const w = await posting({ one: [45000, 0], two: [45000, 0] }, { travel: { departure: D, return: R } });
    const r = await w.edit('one', { agentId: 'AG1', fields: all(w.row('one'), dates),
      cost: { vendorId: '', costPkr: '' }, ...(seen ? { travelSeen: seen } : {}) });
    const t = w.row('one').travel;
    check(`from ${name}: the dates stay`, r.status === 200 && t.departure === D && t.return === R && t.history.length === 1
      && w.line('one').unitPkr === 40000, JSON.stringify([r.body, t]));
    check('  and only the sale amount is named as changed', last(w.row('one')).changed.join() === 'Sale amount (PKR)',
      JSON.stringify(last(w.row('one')).changed));
    done(w, name);
  }
}
{
  // The dates came in both places since (Visa Travel Tracking).
  const w = await posting({ one: [45000, 0], two: [45000, 0] });
  await w.call(VISA_DESK, '/admin/visa-travel', { id: 'one', op: 'dates', departure: D, return: R });
  await w.edit('one', { fields: { salePkr: '40000' }, travelSeen: { departure: D, return: R } });
  check('dates saved in tracking are not added to the invoice by a later rate correction',
    !detail(w.line('one'), 'Travel date') && w.row('one').travel.departure === D, JSON.stringify(w.line('one')));
  done(w, 'rate after tracking');
}
{
  // An older tab always sends the vendor and the cost it showed.
  const w = await posting({ one: [45000, { costPkr: 30750, fx: { currency: 'SAR', amount: 410, rate: 75 } }] });
  const bill = JSON.stringify(w.fin(`${w.invoice}-COST-1`));
  const r = await w.edit('one', { fields: { salePkr: '46000' }, cost: { vendorId: 'V1', costPkr: '30750' } });
  check('a cost sent back as it was keeps the currency it was posted in, and its bill', r.status === 200
    && JSON.stringify(w.row('one').cost.fx) === JSON.stringify({ currency: 'SAR', amount: 410, rate: 75 })
    && w.row('one').cost.bill === `${w.invoice}-COST-1` && JSON.stringify(w.fin(`${w.invoice}-COST-1`)) === bill,
    JSON.stringify(w.row('one').cost));
  w.put('parties/V1', { type: 'vendor', name: 'Test Vendor One', enabled: false });
  check('even when that vendor has been switched off since', (await w.edit('one',
    { fields: { salePkr: '47000' }, cost: { vendorId: 'V1', costPkr: '30750' } })).status === 200);
  done(w, 'the same cost');
}
{
  // Tax added to the invoice later has its own ledger entry
  // (functions/invoice-ledger.js): the sale entry is without it.
  const w = await posting({ one: [45000, 0], two: [45000, 0] });
  w.put(`invoices/${w.invoice}`, { ...w.inv(), taxPkr: 500 });
  await w.edit('one', { fields: { salePkr: '40000' } });
  check('the sale entry takes the new amount without the tax, which has its own entry',
    w.sale().amountPkr === 85000 && total(w.inv()) === 85500, JSON.stringify(w.sale().amountPkr));
  done(w, 'tax');
}

console.log('\n4. a change of the travel dates');
{
  const w = await posting({ one: [45000, 0], two: [45000, 0] }, { travel: { departure: D, return: R } });
  const seen = { travelSeen: { departure: D, return: R } };
  let r = await w.edit('one', { fields: { salePkr: '40000', travelDate: '2027-01-12', returnDate: R }, ...seen });
  let row = w.row('one');
  check('a changed date is kept in both places, with one line in the travel history', r.status === 200
    && row.travel.departure === '2027-01-12' && row.travel.return === R && row.fields.travelDate === '2027-01-12'
    && row.fields.returnDate === R && row.travel.history.length === 2, JSON.stringify([r.body, row.travel, row.fields]));
  check('the correction names the date that changed, not the other', last(row).changed.join() === 'Travel date,Sale amount (PKR)',
    JSON.stringify(last(row).changed));
  r = await w.edit('one', { fields: { salePkr: '41000', travelDate: '', returnDate: '' },
    travelSeen: { departure: '2027-01-12', return: R } });
  row = w.row('one');
  check('dates cleared on purpose are cleared in both places', r.status === 200 && row.travel.departure === ''
    && row.travel.return === '' && row.fields.travelDate === '' && row.fields.returnDate === ''
    && JSON.stringify(sp.publicRow('one', row, null, 0).travel) === '{"departure":"","return":"","returned":""}',
    JSON.stringify([row.travel, row.fields]));
  w.updates.length = 0;
  r = await w.edit('one', { fields: { salePkr: '42000', travelDate: '2027-02-10', returnDate: '2027-02-01' },
    travelSeen: { departure: '', return: '' } });
  check('dates the wrong way round are refused and nothing is saved', r.status === 400
    && r.body.error === 'Return date is before the travel date.' && w.updates.length === 0, JSON.stringify(r.body));
  done(w, 'dates');
}
{
  // Dates from the sheet are on the invoice line: a new one follows.
  const w = await posting({ one: [45000, 0] }, { fields: { travelDate: D, returnDate: R } });
  check('(a date from the sheet is on the line it was posted with)', detail(w.line('one'), 'Travel date') === D);
  await w.edit('one', { fields: { salePkr: '40000', travelDate: '2027-01-12', returnDate: R },
    travelSeen: { departure: D, return: R } });
  check('a date that stands on the invoice line is corrected there too', detail(w.line('one'), 'Travel date') === '2027-01-12'
    && detail(w.line('one'), 'Return date') === R, JSON.stringify(w.line('one')));
  done(w, 'dates on the line');
}
{
  // Who may (owner, 22 Dec): the visa desk has the dates, not the money.
  const w = await posting({ one: [45000, 30000] }, { travel: { departure: D, return: R } });
  const money = () => JSON.stringify([w.inv(), w.sale(), w.row('one').fields.salePkr, w.row('one').cost]);
  const before = money();
  const r = await w.edit('one', { fields: { salePkr: '1' } }, VISA_DESK);
  check('a desk that may update bookings cannot change the amounts', r.status === 403 && money() === before, JSON.stringify(r.body));
  check('nor may Sales', (await w.edit('one', { fields: { salePkr: '1' } }, SALES)).status === 403);
  const d = await w.call(VISA_DESK, '/admin/visa-travel', { id: 'one', op: 'dates', departure: '2027-01-11', return: R });
  check('it can set the travel dates, and no amount moves', d.status === 200 && w.row('one').travel.departure === '2027-01-11'
    && money() === before, JSON.stringify(d.body));
  done(w, 'permissions');
}

console.log('\n5. a vendor bill that is paid, or of a closed month');
{
  const w = await posting({ one: [45000, 30000], two: [45000, 0] });
  const bill = `${w.invoice}-COST-1`;
  w.payment('pay1', bill);
  let r = await w.edit('one', { fields: { salePkr: '46000' }, cost: { vendorId: 'V1', costPkr: '32000' } });
  check('a paid bill is not replaced: the save is refused and says what to do', r.status === 400 && r.body.error ===
    `Vendor bill ${bill} is paid (MF-PV-261225-0001, PKR 30,000), so its cost cannot be changed here. Nothing was saved. `
    + 'To save your other changes, leave the vendor and the cost as they are.', JSON.stringify(r.body));
  check('nothing was written', w.updates.length === 0 && w.fin(bill).voided === false && w.line('one').unitPkr === 45000);
  r = await w.edit('one', { fields: {}, cost: null });
  check('nor is it taken off', r.status === 400 && w.fin(bill).voided === false, JSON.stringify(r.body));
  r = await w.edit('one', { fields: { salePkr: '46000' }, cost: { vendorId: 'V1', costPkr: '30000' } });
  check('the rate alone is saved, and the paid bill is not touched', r.status === 200 && w.line('one').unitPkr === 46000
    && !w.updates.some((u) => u.path.endsWith(bill)) && w.row('one').cost.bill === bill, JSON.stringify(r.body));
  done(w, 'a paid bill');
}
{
  const w = await posting({ one: [45000, 30000] });
  const bill = `${w.invoice}-COST-1`;
  w.put(`finTxns/${bill}`, { ...w.fin(bill), date: '2026-11-20T10:00:00.000Z' });
  w.closeNovember();
  const r = await w.edit('one', { cost: { vendorId: 'V2', costPkr: '30000' } });
  check('nor a bill of a closed month', r.status === 400 && w.fin(bill).voided === false && r.body.error.startsWith(
    `Vendor bill ${bill} is dated in November 2026, which is closed, so its cost cannot be changed here.`), JSON.stringify(r.body));
  done(w, 'a closed month');
}
{
  const w = await posting({ One: [45000, 30000] });
  const N = w.invoice, old = `${N}-COST-1`, want = billOn(BILLS[0], N);
  const posted = Object.keys(w.fin(old)).sort();
  const r = await w.edit('One', { cost: { vendorId: 'V1', costPkr: '32000' }, costFx: null, reason: 'agreed with the vendor' });
  const now = w.fin(want.refNo);
  check('a changed cost takes the next cost number of the invoice, and names its line, the vendor and the working',
    r.status === 200 && same(asKept(now, want), want), JSON.stringify([r.body, now]));
  check('it is a bill as Post writes one, on the same invoice', same(Object.keys(now || {}).sort(), posted)
    && now.voucher === 'bill' && now.creditAccountId === 'ap' && now.partyId === 'V1' && now.dept === 'visas'
    && now.invoiceId === N && now.approved === true && now.voided === false, JSON.stringify(now));
  check('the old bill is voided, not changed, and says which one took its place', w.fin(old).voided === true
    && w.fin(old).amountPkr === 30000 && w.fin(old).voidReason
      === `Posted entry edited by Test Accounts: agreed with the vendor — replaced by ${want.refNo}`, w.fin(old).voidReason);
  check('the entry holds the new one, and the correction names the cost alone', w.row('One').cost.bill === want.refNo
    && w.row('One').cost.costPkr === 32000 && last(w.row('One')).changed.join() === 'Vendor cost', JSON.stringify(w.row('One').cost));
  check('and the answer names both, for the green line', r.body.bill === want.refNo && r.body.billPkr === 32000
    && r.body.vendorName === 'Test Vendor One' && r.body.voidedBill === old, JSON.stringify(r.body));
  // Again, and to another vendor: voided numbers are never used twice.
  await w.edit('One', { cost: { vendorId: 'V2', costPkr: '32000' } });
  check('the next change takes the number after it, also with only the vendor changed', w.row('One').cost.bill === `${N}-COST-3`
    && w.fin(`${N}-COST-3`).partyId === 'V2' && w.fin(want.refNo).voided === true && /Test Vendor Two/.test(w.fin(`${N}-COST-3`).description));
  const off = await w.edit('One', { cost: null });
  check('a cost taken off voids its bill and raises none', off.status === 200 && w.row('One').cost === null
    && w.fin(`${N}-COST-3`).voidReason === 'Posted entry edited by Test Accounts — vendor cost taken off'
    && w.bills().every((b) => b.voided) && !off.body.bill && off.body.voidedBill === `${N}-COST-3`, JSON.stringify(off.body));
  check('no bill got a number of the old kind (COST-E…): they count on like those of Costs and vendors', !w.bills().some((b) => !/-COST-\d+$/.test(b.id)),
    w.bills().map((b) => b.id).join());
  done(w, 'an open bill');
}
{
  // Entered in riyals, corrected in riyals.
  const w = await posting({ One: [45000, riyals(400)], Two: [45000, riyals(400)] });
  const N = w.invoice, want = billOn(BILLS[1], N);
  let r = await w.edit('One', { cost: { vendorId: 'V1', costPkr: '30750' }, costFx: { currency: 'SAR', amount: '410', rate: '75' } });
  check('a riyal cost stays in riyals at its rate, on the bill and on the entry', r.status === 200
    && same(asKept(w.fin(want.refNo), want), want) && same(w.row('One').cost.fx, { currency: 'SAR', amount: 410, rate: 75 }),
    JSON.stringify([r.body, w.fin(want.refNo), w.row('One').cost]));
  const shown = async (as) => (await w.call(as, '/admin/posting/rows?service=visa')).body.rows.find((x) => x.id === 'One').cost;
  check('the window is told the riyals; a desk that may not post sees no cost at all', same((await shown(ACCOUNTS)).fx,
    { currency: 'SAR', amount: 410, rate: 75 }) && (await shown(VISA_DESK)) === null);
  check('the bill of the other traveller is not touched', w.fin(`${N}-COST-2`).voided === false
    && !w.updates.some((u) => u.path.endsWith('COST-2')));
  w.updates.length = 0;
  r = await w.edit('One', { fields: { salePkr: '46000' }, cost: { vendorId: 'V1', costPkr: '30750' },
    costFx: { currency: 'SAR', amount: 410, rate: 75 } });
  check('the same vendor, rupees and riyals sent back are no change of the cost', r.status === 200 && !w.updates.some((u) => /COST/.test(u.path))
    && w.row('One').cost.bill === want.refNo && !last(w.row('One')).changed.includes('Vendor cost'), JSON.stringify(r.body));
  // SAR 615 at 50 comes to the same rupees.
  r = await w.edit('One', { cost: { vendorId: 'V1', costPkr: '30750' }, costFx: { currency: 'SAR', amount: '615', rate: '50' } });
  let now = w.fin(w.row('One').cost.bill);
  check('another riyal amount and rate that come to the same rupees are a change', r.status === 200 && w.row('One').cost.bill === `${N}-COST-4`
    && now.amountFx === 615 && now.fxRate === 50 && now.amountPkr === 30750, JSON.stringify(now));
  r = await w.edit('One', { cost: { vendorId: 'V1', costPkr: '30750' }, costFx: null });
  now = w.fin(w.row('One').cost.bill);
  check('so is a riyal cost made a rupee cost on purpose', now.currency === 'PKR' && now.fxRate === 1 && now.amountFx === 0
    && w.row('One').cost.fx === null && w.row('One').cost.bill === `${N}-COST-5`, JSON.stringify(now));
  r = await w.edit('One', { cost: { vendorId: 'V1', costPkr: '40000' }, costFx: { currency: 'SAR', amount: 410, rate: 75 } });
  now = w.fin(w.row('One').cost.bill);
  check('riyals that do not come to the rupees are not kept: a rupee bill', r.status === 200 && now.currency === 'PKR'
    && now.amountPkr === 40000 && / — PKR 40000 per person × 1 person = PKR 40000$/.test(now.description), JSON.stringify(now));
  done(w, 'riyals');
}
{
  // One cost for a service, as Costs and vendors keeps it.
  const w = await posting({ One: [45000, 0], Two: [45000, 0] });
  const N = w.invoice;
  consoleBill(w, 1, 1);
  const before = JSON.stringify([w.inv(), w.row('One'), w.bills()]);
  const twice = `This service already has a vendor cost on invoice ${N}: ${N}-COST-1, PKR 28,000. Change it in Costs and vendors. Nothing was saved.`;
  let r = await w.edit('One', { fields: { salePkr: '46000' }, cost: { vendorId: 'V1', costPkr: '30000' }, costFx: null });
  check('no second cost on a line that has one from Costs and vendors: refused in words, nothing saved',
    r.status === 400 && r.body.error === twice && JSON.stringify([w.inv(), w.row('One'), w.bills()]) === before, JSON.stringify(r.body));
  r = await w.edit('One', { fields: { salePkr: '46000' } });
  check('the rate alone is saved', r.status === 200 && w.line('One').unitPkr === 46000 && w.bills().length === 1, JSON.stringify(r.body));
  r = await w.edit('Two', { cost: { vendorId: 'V1', costPkr: '30000' }, costFx: null });
  check('the bill of another line does not count', r.status === 200 && w.row('Two').cost.bill === `${N}-COST-2`
    && / — Line 2: Umrah visa — Test Traveller Two — /.test(w.fin(`${N}-COST-2`).description), JSON.stringify(r.body));
  w.put(`finTxns/${N}-COST-1`, { ...w.fin(`${N}-COST-1`), debitAccountId: 'cos_hotels' });
  r = await w.edit('One', { cost: { vendorId: 'V1', costPkr: '30000' }, costFx: null });
  check('nor one of another service on the line', r.status === 200 && w.row('One').cost.bill === `${N}-COST-3`, JSON.stringify(r.body));
  done(w, 'one cost for a service');
}
/** What Costs and vendors has in hand is changed there, by nobody here. */
const CHANGED_THERE = 'The cost of this entry was changed or removed in Costs and vendors. Change it there. Nothing was changed.';
{
  // The entry's own bill was replaced in Costs and vendors: a `-REV` entry
  // stands beside it, and the new bill is not the entry's.
  const w = await posting({ One: [45000, 30000] });
  const N = w.invoice;
  w.reversal(`${N}-COST-1`);
  consoleBill(w, 2, 1);
  const change = () => w.edit('One', { cost: { vendorId: 'V1', costPkr: '32000' }, costFx: null });
  let r = await change();
  check('a cost corrected in Costs and vendors is not entered a second time here', r.status === 400 && w.bills().length === 2
    && r.body.error === CHANGED_THERE && w.updates.length === 0, JSON.stringify(r.body));
  w.reversal(`${N}-COST-2`);
  r = await change();
  check('nor once it is taken off there: that is where it is entered again', r.status === 400 && w.bills().length === 2
    && r.body.error === CHANGED_THERE && w.row('One').cost.bill === `${N}-COST-1` && w.updates.length === 0, JSON.stringify(r.body));
  r = await w.edit('One', { fields: { salePkr: '46000' }, cost: { vendorId: 'V1', costPkr: '30000' }, costFx: null });
  check('its rate can still be corrected, with the cost as the entry has it', r.status === 200 && w.line('One').unitPkr === 46000
    && !w.updates.some((u) => /COST/.test(u.path)) && w.bills().length === 2, JSON.stringify(r.body));
  done(w, 'replaced elsewhere');
}
{
  // A cost from before costs had bills: the save that finds it raises
  // the bill, as before, but never a second one for the line.
  const w = await posting({ One: [45000, 0], Two: [45000, 0] });
  const N = w.invoice;
  const cost = { vendorId: 'V1', vendorName: 'Test Vendor One', costPkr: 30000, billRef: '', fx: null, bill: '' };
  for (const id of ['One', 'Two']) w.put(`postingRows/${id}`, { ...w.row(id), cost });
  consoleBill(w, 1, 1);
  const r = [await w.edit('One', { fields: { salePkr: '46000' } }), await w.edit('Two', { fields: { salePkr: '46000' } })];
  check('a cost without a bill gets one with the next save, unless its line has a cost already', r.every((x) => x.status === 200)
    && !w.row('One').cost.bill && w.row('Two').cost.bill === `${N}-COST-2` && w.bills().length === 2, JSON.stringify(r.map((x) => x.body)));
  done(w, 'a cost without a bill');
}
{
  const w = await posting({ One: [45000, 30000] });
  const N = w.invoice;
  w.put(`finTxns/${N}-COST-2`, { voucher: 'journal', refNo: 'something else' });
  const before = JSON.stringify([w.inv(), w.row('One'), w.fin(`${N}-COST-1`)]);
  const r = await w.edit('One', { cost: { vendorId: 'V1', costPkr: '32000' }, costFx: null });
  check('a bill number that is taken after all is refused, never written over', r.status === 400 && r.body.error
    === `Vendor bill number ${N}-COST-2 is already used. Nothing was saved. Save again to take the next number.`
    && JSON.stringify([w.inv(), w.row('One'), w.fin(`${N}-COST-1`)]) === before, JSON.stringify(r.body));
  done(w, 'a taken number');
}
{
  // Accounts took the cost out in Costs and vendors (a -REV entry). While
  // that waits for approval the old bill still counts, so a new one from
  // here would owe the vendor twice. The live rule (6c87b6fa).
  for (const [when, rev, was] of [['', {}, {}], [' and that waits for approval', { approved: false }, {}],
    [' and the bill itself was voided as well', {}, { voided: true }]]) {
    const w = await posting({ one: [45000, 30000] });
    const bill = `${w.invoice}-COST-1`;
    w.reversal(bill, rev);
    w.payment('pay1', bill);
    w.put(`finTxns/${bill}`, { ...w.fin(bill), ...was });
    const now = () => JSON.stringify([w.inv(), w.sale(), w.row('one'), w.bills()]);
    const before = now();
    for (const [what, cost] of [['changed', { vendorId: 'V1', costPkr: '32000' }], ['taken off', null]]) {
      const r = await w.edit('one', { fields: { salePkr: '46000' }, cost, costFx: null });
      check(`a cost taken out in Costs and vendors${when} is not ${what} here: refused, and says where`, r.status === 400
        && r.body.error === CHANGED_THERE && w.updates.length === 0 && now() === before, JSON.stringify(r.body));
    }
    done(w, `a reversed bill${when}`);
  }
}
{
  // Voided by hand in Vouchers, where nobody writes why. The console offers
  // Un-void on such an entry: beside the bill that replaces it, the vendor
  // would be owed twice. So the save that replaces it says so on it.
  const w = await posting({ one: [45000, 30000], two: [45000, 30000], three: [38000, 25000] });
  const N = w.invoice;
  const byHand = { voided: true, voidedBy: 'desk@example.test', voidedAt: '2026-12-22T09:00:00.000Z' };
  const bill = (n) => w.fin(`${N}-COST-${n}`);
  const void_ = (n, extra = {}) => w.put(`finTxns/${N}-COST-${n}`, { ...bill(n), ...byHand, ...extra });
  void_(1);
  void_(2, { voidReason: 'Entered twice' });
  void_(3);
  let r = await w.edit('one', { fields: { salePkr: '46000' } });
  check('a bill voided by hand: a save that leaves the cost alone writes nothing on it', r.status === 200
    && !w.updates.some((u) => /COST/.test(u.path)) && !('voidReason' in bill(1)), JSON.stringify(r.body));
  r = await w.edit('one', { cost: { vendorId: 'V1', costPkr: '32000' }, reason: 'the vendor charged more' });
  check('the cost changed: the old bill says what replaced it, so it is not un-voided beside it', r.status === 200
    && bill(1).voidReason === `Posted entry edited by Test Accounts: the vendor charged more — replaced by ${N}-COST-4`
    && w.row('one').cost.bill === `${N}-COST-4` && bill(4).amountPkr === 32000 && bill(4).voided === false, JSON.stringify([r.body, bill(1)]));
  check('who voided it and when stay as they were, and it is not told as voided by this save', bill(1).voided === true
    && bill(1).voidedBy === byHand.voidedBy && bill(1).voidedAt === byHand.voidedAt && r.body.voidedBill === '', JSON.stringify([r.body, bill(1)]));
  r = await w.edit('two', { cost: { vendorId: 'V1', costPkr: '32000' } });
  check('one voided with a reason of its own keeps it', r.status === 200 && bill(2).voidReason === 'Entered twice'
    && w.row('two').cost.bill === `${N}-COST-5`, JSON.stringify([r.body, bill(2)]));
  r = await w.edit('three', { cost: null });
  check('the vendor taken off: the old bill says that', r.status === 200 && w.row('three').cost === null
    && bill(3).voidReason === 'Posted entry edited by Test Accounts — vendor cost taken off', JSON.stringify([r.body, bill(3)]));
  check('he is owed for the two new bills and nothing else', w.bills().filter((b) => !b.voided)
    .map((b) => `${b.id} ${b.amountPkr}`).join() === `${N}-COST-4 32000,${N}-COST-5 32000`, JSON.stringify(w.bills().map((b) => [b.id, b.voided])));
  done(w, 'a bill voided by hand');
}

console.log('\n5b. the lines have moved since the bills were written (money finding 2)');
/** The invoice form saves other lines: it keeps their titles, drops the stamps, and asks for the sync. */
const saveLines = async (w, items) => {
  w.put(`invoices/${w.invoice}`, { ...w.inv(), items: items.map(({ postingRowId, ...i }) => i) });
  w.put(`finTxns/sale_${w.invoice}`, { ...w.sale(), amountPkr: total(w.inv()) });
  return (await w.call(SALES, '/admin/posting/sync-invoice', { number: w.invoice })).body;
};
/** What the books owe each vendor, after the entries that took a bill back. */
const owed = (w) => [...w.db.store.entries()].filter(([k, v]) => k.startsWith('finTxns/') && !v.voided)
  .reduce((sum, [, v]) => {
    if (v.voucher === 'bill') sum[v.partyId] = (sum[v.partyId] || 0) + v.amountPkr;
    if (v.voucher === 'journal') sum[v.partyId] = (sum[v.partyId] || 0) - v.amountPkr;
    return sum;
  }, {});
const THREE = { one: [45000, 30000], two: [45000, 30000], three: [38000, 25000] };
/** Three visas with a cost each; the first line was taken off in the invoice form. */
const firstTakenOff = async () => {
  const w = await posting(THREE);
  const out = await saveLines(w, w.inv().items.slice(1));
  return { ...w, out };
};
{
  const w = await firstTakenOff();
  const N = w.invoice;
  const text = [2, 3].map((n) => w.fin(`${N}-COST-${n}`).description);
  check('(a line taken off brings its entry back; the later bills keep their own text, "Line 2" and "Line 3")',
    same(w.out.unposted, ['one']) && text.every((t, n) => t.includes(` — Line ${n + 2}: `)), JSON.stringify([w.out, text]));
  let r = await w.edit('three', { cost: { vendorId: 'V1', costPkr: '28000' }, costFx: null });
  check('the cost of the last one is corrected: the bill of the one before him is not taken for his', r.status === 200
    && same(owed(w), { V1: 58000 }) && w.fin(`${N}-COST-3`).voided === true && w.row('three').cost.bill === `${N}-COST-4`
    && w.fin(`${N}-COST-4`).description.includes(' — Line 2: Umrah visa — Test Traveller three — '), JSON.stringify([r.body, owed(w)]));
  check('no other bill was written on', w.fin(`${N}-COST-2`).description === text[0] && w.fin(`${N}-COST-2`).voided === false);
  r = await w.edit('three', { agentId: 'AG2' });
  check('and he can move to another account, with his bill: the other one stands before him', r.status === 200
    && same(owed(w), { V1: 58000 }) && w.row('three').posting.invoice !== N, JSON.stringify(r.body));
  done(w, 'a line taken off');
}
{
  const w = await firstTakenOff();
  const now = () => JSON.stringify([w.inv(), w.bills(), w.numbers()]);
  const before = now();
  const r = await w.edit('two', { agentId: 'AG2' });
  check('a line with another\'s bill after it is still refused, and it is that bill which is named', r.status === 400
    && r.body.error.startsWith(`Line 1 of ${w.invoice} cannot move on its own: the vendor bill ${w.invoice}-COST-3 is tagged`)
    && now() === before, JSON.stringify(r.body));
  done(w, 'a line before another');
}
{
  // The lines were turned round: every bill points at somebody else's line.
  const w = await posting(THREE);
  const out = await saveLines(w, [...w.inv().items].reverse());
  const r = [await w.edit('three', { cost: { vendorId: 'V1', costPkr: '26000' }, costFx: null }),
    await w.edit('one', { cost: { vendorId: 'V1', costPkr: '31000' }, costFx: null })];
  check('lines turned round: the first and the last do not block each other', same(out.unposted, [])
    && r.every((x) => x.status === 200) && same(owed(w), { V1: 87000 }), JSON.stringify([out, r.map((x) => x.body), owed(w)]));
  const two = await w.edit('two', { agentId: 'AG2' });
  check('the one in the middle has the first one\'s bill after him now', two.status === 400
    && two.body.error.startsWith(`Line 2 of ${w.invoice} cannot move on its own: the vendor bill ${w.row('one').cost.bill} is tagged`),
    JSON.stringify(two.body));
  const one = await w.edit('one', { agentId: 'AG2' });
  check('and the first one, who is last now, can go', one.status === 200 && same(owed(w), { V1: 87000 }), JSON.stringify(one.body));
  done(w, 'turned round');
}
{
  // Bilal's cost was corrected in Costs and vendors before Ali was taken off:
  // the new bill is not on his entry, but it says which one it replaces.
  const w = await posting(THREE);
  const N = w.invoice;
  w.reversal(`${N}-COST-2`);
  consoleBill(w, 4, 2, { amountPkr: 29000, partyId: 'V1', replacesRef: `${N}-COST-2` });
  await saveLines(w, w.inv().items.slice(1));
  const r = await w.edit('three', { cost: { vendorId: 'V1', costPkr: '28000' }, costFx: null });
  check('a bill Costs and vendors put in the place of another entry\'s does not stop the correction either', r.status === 200
    && same(owed(w), { V1: 57000 }), JSON.stringify([r.body, owed(w)]));
  done(w, 'replaced elsewhere, then moved');
}
for (const [what, bill] of [
  ['one that no entry says is his', (N) => ({ description: `Cost of invoice ${N} — Visa — Test Vendor Two — Line 2: Umrah visa — PKR 1` })],
  ['one for several lines at once', (N) => ({ replacesRef: `${N}-COST-2`,
    description: `Cost of invoice ${N} — Visa — Test Vendor Two — Line 1: Umrah visa — Line 2: Umrah visa — PKR 1` })],
]) {
  // Whatever nobody can say for certain counts where its note puts it.
  const w = await firstTakenOff();
  consoleBill(w, 9, 2, bill(w.invoice));
  const r = await w.edit('three', { cost: { vendorId: 'V1', costPkr: '28000' }, costFx: null });
  check(`a bill from Costs and vendors, ${what}, still counts on the line it names`, r.status === 400
    && r.body.error.startsWith(`This service already has a vendor cost on invoice ${w.invoice}: ${w.invoice}-COST-9, PKR 28,000.`),
    JSON.stringify(r.body));
  done(w, what);
}

console.log('\n5c. an invoice in riyals (money finding 3)');
/** The invoice form turns a posting's invoice into riyals at 77: every line has its own riyals, and so has the total. */
const inRiyals = async (people) => {
  const w = await posting(people);
  const n = Object.keys(people).length;
  w.put(`invoices/${w.invoice}`, { ...w.inv(), currency: 'SAR', fxRate: 77, totalFx: Math.round(584.42 * n * 100) / 100, rateSource: 'manual',
    items: w.inv().items.map(({ postingRowId, ...i }) => ({ ...i, unitFx: 584.42, unitPkr: 584.42 * 77 })) });
  w.put(`finTxns/sale_${w.invoice}`, { ...w.sale(), amountPkr: total(w.inv()) });
  await w.call(SALES, '/admin/posting/sync-invoice', { number: w.invoice });
  w.updates.length = 0;
  return w;
};
{
  const w = await inRiyals({ one: [45000, 30000], two: [45000, 0] });
  const N = w.invoice;
  const now = () => JSON.stringify([w.inv(), w.sale(), w.row('one'), w.row('two'), w.bills(), w.numbers()]);
  const before = now();
  const here = `Invoice ${N} is in SAR. Change this entry on the invoice itself, in Invoices & Receipts. Nothing was saved.`;
  let r = await w.edit('two', { fields: { salePkr: '52000' } });
  check('a new rate would leave the old riyals on the paper: refused, and says where', r.status === 400
    && r.body.error === here && now() === before && w.updates.length === 0, JSON.stringify(r.body));
  r = await w.edit('two', { fields: { name: 'Test Traveller Two Khan' } });
  check('so would a name, whose line is written anew without its riyals', r.status === 400 && r.body.error === here
    && now() === before, JSON.stringify(r.body));
  r = await w.edit('two', { agentId: 'AG2' });
  check('a line cannot leave it from here either: the way that works is said, and no number is taken', r.status === 400
    && r.body.error === `Invoice ${N} is in SAR, so its lines cannot be moved from here. Take the line off in Invoices & Receipts: the entry `
      + 'comes back to Unposted and can be posted to the right account. Nothing was saved.' && now() === before, JSON.stringify(r.body));
  r = await w.edit('one', { cost: { vendorId: 'V1', costPkr: '31000' }, costFx: null });
  check('the vendor cost alone is saved: it is on no line of the customer', r.status === 200 && w.row('one').cost.costPkr === 31000
    && JSON.stringify(w.inv().items.map((i) => [i.unitFx, i.unitPkr])) === JSON.stringify([[584.42, 584.42 * 77], [584.42, 584.42 * 77]])
    && w.inv().totalFx === 1168.84 && w.sale().amountPkr === total(w.inv()), JSON.stringify([r.body, w.inv()]));
  // The way out that was said.
  w.put(`invoices/${N}`, { ...w.inv(), items: w.inv().items.slice(0, 1), totalFx: 584.42 });
  const out = await w.call(SALES, '/admin/posting/sync-invoice', { number: N });
  check('and the way out works: taken off there, the entry is free for the right account', same(out.body.unposted, ['two'])
    && w.row('two').posting === null, JSON.stringify(out.body));
  done(w, 'riyals');
}
{
  const w = await inRiyals({ one: [45000, 0] });
  const items = JSON.stringify(w.inv().items.map(({ postingRowId, ...i }) => i));
  const r = await w.edit('one', { agentId: 'AG2' });
  check('alone on it, the invoice changes account as it stands: its line and its riyals stay', r.status === 200
    && w.inv().agentId === 'AG2' && w.sale().partyId === 'AG2' && w.inv().currency === 'SAR' && w.inv().totalFx === 584.42
    && JSON.stringify(w.inv().items.map(({ postingRowId, ...i }) => i)) === items, JSON.stringify([r.body, w.inv()]));
  done(w, 'riyals, alone');
}

console.log('\n6. another account');
{
  const w = await posting({ one: [45000, 0], two: [45000, 0], three: [38000, 0] },
    { description: 'Hotel near Haram', travel: { departure: D, return: R } });
  const r = await w.edit('two', { agentId: 'AG2', reason: 'wrong agent' });
  const moved = w.row('two').posting || {};
  check('one of several visas moves: it leaves the invoice, which keeps the rest', r.status === 200
    && w.inv().items.map((i) => i.postingRowId).join() === 'one,three' && total(w.inv()) === 83000
    && w.sale().amountPkr === 83000, JSON.stringify(r));
  const to = w.inv(moved.invoice) || {};
  check('a new invoice on the new account carries it, and not a rupee is lost or doubled',
    moved.invoice !== w.invoice && to.number === moved.invoice && to.agentId === 'AG2' && to.customerName === 'Test Agent Two'
    && total(to) === 45000 && w.sale(moved.invoice).amountPkr === 45000 && w.sale(moved.invoice).partyId === 'AG2'
    && r.body.invoice === moved.invoice && r.body.moved === true, JSON.stringify([to, moved]));
  check('the entry, its amount and its sale entry are the new invoice\'s', w.row('two').agentId === 'AG2'
    && moved.amountPkr === 45000 && moved.txn === `sale_${moved.invoice}` && moved.ref === w.ref, JSON.stringify(moved));
  check('the Description goes with it: on the line, the sale entry and the invoice',
    detail(w.line('two', moved.invoice), 'Description') === 'Hotel near Haram'
    && (w.sale(moved.invoice) || {}).description === `Invoice ${moved.invoice} — Test Agent Two (${w.ref}) — Hotel near Haram`
    && to.notes === `Bulk visa posting ${w.ref}: 1 traveller. Hotel near Haram`, JSON.stringify(to.notes));
  check('the new account is not told whose it was: that stays in the entry\'s history',
    !/Test Agent One|wrong agent/.test(JSON.stringify([to, w.sale(moved.invoice)]))
    && last(w.row('two')).from.agentName === 'Test Agent One' && last(w.row('two')).reason === 'wrong agent');
  check('its travel dates go with it', w.row('two').travel.departure === D && w.row('two').travel.return === R);
  check('one number was taken', w.numbers() === 2, String(w.numbers()));
  done(w, 'a move');
}
{
  // The vendor bill goes with its line.
  const w = await posting({ One: [45000, riyals(400)], Two: [45000, riyals(400)] }, { description: 'Hotel near Haram' });
  const N = w.invoice, [b1, b2] = [`${N}-COST-1`, `${N}-COST-2`];
  const first = JSON.stringify(w.fin(b1));
  const r = await w.edit('Two', { agentId: 'AG2', reason: 'wrong agent' });
  const to = (w.row('Two').posting || {}).invoice, want = billOn(BILLS[2], to);
  check('a visa with a vendor bill moves off an invoice of several', r.status === 200 && to !== N
    && w.inv().items.length === 1 && w.sale().amountPkr === 45000 && w.line('Two', to).unitPkr === 45000, JSON.stringify(r.body));
  check('its bill moves with it: a normal bill of the new invoice, in the same riyals at the same rate',
    same(asKept(w.fin(want.refNo), want), want) && w.fin(want.refNo).invoiceId === to && w.fin(want.refNo).partyId === 'V1',
    JSON.stringify(w.fin(want.refNo)));
  check('the old one is voided and says where it went; the vendor is owed the same', w.fin(b2).voided === true
    && w.fin(b2).voidReason === `Posted entry edited by Test Accounts: wrong agent — replaced by ${want.refNo}`
    && w.bills().filter((b) => !b.voided).reduce((a, b) => a + b.amountPkr, 0) === 60000, w.fin(b2).voidReason);
  check('the entry holds the new bill and still says the riyals', w.row('Two').cost.bill === want.refNo
    && same(w.row('Two').cost.fx, { currency: 'SAR', amount: 400, rate: 75 }) && last(w.row('Two')).changed.join() === 'Account',
    JSON.stringify(w.row('Two').cost));
  check('the bill of the visa that stays is not touched', JSON.stringify(w.fin(b1)) === first);
  check('and the answer names both bills', r.body.bill === want.refNo && r.body.voidedBill === b2 && r.body.billPkr === 30000, JSON.stringify(r.body));
  done(w, 'a move with its bill');
}
for (const [why, hold, words] of [
  ['paid', (w, bill) => w.payment('pay1', bill), 'is paid (MF-PV-261225-0001, PKR 30,000)'],
  ['of a closed month', (w, bill) => { w.put(`finTxns/${bill}`, { ...w.fin(bill), date: '2026-11-20T10:00:00.000Z' }); w.closeNovember(); },
    'is dated in November 2026, which is closed'],
]) {
  const w = await posting({ one: [45000, 0], two: [45000, 30000] });
  const bill = `${w.invoice}-COST-2`;
  hold(w, bill);
  const before = JSON.stringify([w.inv(), w.sale(), w.row('two'), w.bills()]);
  const r = await w.edit('two', { agentId: 'AG2' });
  check(`a bill that is ${why} cannot go with its line: the move is refused before a number is taken`, r.status === 400
    && r.body.error === `Vendor bill ${bill} ${words}, so this entry cannot move to another invoice from here: the bill would `
      + `stay on ${w.invoice}. Nothing was saved.` && w.numbers() === 1
    && JSON.stringify([w.inv(), w.sale(), w.row('two'), w.bills()]) === before, JSON.stringify([r.body, w.numbers()]));
  done(w, `a move, a bill that is ${why}`);
}
{
  // The vendor bills find their line by its number. While one stands on
  // a line after the one that would leave, the entry cannot go alone.
  const w = await posting({ one: [45000, 30000], two: [45000, 30000], three: [38000, 25000] });
  const [b1, b2, b3] = [1, 2, 3].map((k) => `${w.invoice}-COST-${k}`);
  const now = () => JSON.stringify([w.inv(), w.sale(), w.row('two'), w.bills()]);
  const before = now();
  let r = await w.edit('two', { agentId: 'AG2' });
  check('an entry with a vendor bill on a line after it does not move on its own', r.status === 400 && r.body.error ===
    `Line 2 of ${w.invoice} cannot move on its own: the vendor bill ${b3} is tagged to that line or a line after it, `
    + `and it would end up on the wrong line. Nothing was saved. Reverse posting ${w.invoice} and post its entries again to the `
    + 'right accounts.', JSON.stringify(r.body));
  check('nothing was written and no invoice number was used up', w.updates.length === 0 && w.numbers() === 1 && now() === before,
    String(w.numbers()));
  r = await w.edit('one', { agentId: 'AG2' });
  check('two of them are said in the plural', r.status === 400 && w.numbers() === 1 && r.body.error.startsWith(
    `Line 1 of ${w.invoice} cannot move on its own: the vendor bills ${b2} and ${b3} are tagged to that line or the lines after it, `
    + 'and they would end up on the wrong lines.'), JSON.stringify(r.body));
  r = await w.edit('three', { agentId: 'AG2' });
  const to = w.row('three').posting.invoice;
  check('the last line goes, and takes its bill along', r.status === 200 && w.fin(b3).voided === true
    && / — Line 1: /.test(w.fin(`${to}-COST-1`).description) && w.fin(`${to}-COST-1`).amountPkr === 25000, JSON.stringify(r.body));
  check('the bills of the lines that stay are where they were', [b1, b2].every((b) => w.fin(b).voided === false)
    && !w.updates.some((u) => u.path.endsWith(b1) || u.path.endsWith(b2)));
  done(w, 'a move with bills after it');
}
{
  // A bill from Costs and vendors on the leaving line, for another
  // service, would be left behind on a line that is not its own.
  const w = await posting({ one: [45000, 0], two: [45000, 30000] });
  consoleBill(w, 3, 2, { debitAccountId: 'cos_hotels' });
  const r = await w.edit('two', { agentId: 'AG2' });
  check('nor does an entry whose line has another bill from Costs and vendors', r.status === 400 && w.numbers() === 1
    && r.body.error.startsWith(`Line 2 of ${w.invoice} cannot move on its own: the vendor bill ${w.invoice}-COST-3 is tagged`),
    JSON.stringify(r.body));
  done(w, 'a move, a bill from Costs and vendors');
}
{
  const w = await posting({ one: [45000, 30000], two: [45000, 30000] });
  const r = await w.edit('two', { agentId: 'AG2', cost: { vendorId: 'V2', costPkr: '33750' }, costFx: { currency: 'SAR', amount: '450', rate: '75' } });
  const to = w.row('two').posting.invoice, bill = w.fin(`${to}-COST-1`);
  check('another account and another cost in one save: one new bill, at the new cost, on the new invoice', r.status === 200
    && bill.partyId === 'V2' && bill.amountPkr === 33750 && bill.amountFx === 450 && bill.invoiceId === to
    && w.fin(`${w.invoice}-COST-2`).voided === true && w.bills().length === 3
    && last(w.row('two')).changed.join() === 'Account,Vendor cost', JSON.stringify([r.body, bill]));
  done(w, 'a move and a new cost');
}
{
  // What the vendor is owed is what stands in the books, not what the
  // entry said: the amount was corrected on the voucher, and an older
  // correction left the entry without its riyals.
  const w = await posting({ one: [45000, 0], two: [45000, riyals(400)] });
  const old = `${w.invoice}-COST-2`;
  w.put(`finTxns/${old}`, { ...w.fin(old), amountPkr: 30400, amountFx: 400, fxRate: 76 });
  w.put('postingRows/two', { ...w.row('two'), cost: { ...w.row('two').cost, fx: null } });
  const r = await w.edit('two', { agentId: 'AG2' });
  const bill = w.fin(`${w.row('two').posting.invoice}-COST-1`);
  check('a bill corrected on its voucher moves as it stands there', r.status === 200 && bill.amountPkr === 30400
    && bill.currency === 'SAR' && bill.amountFx === 400 && bill.fxRate === 76 && / at 76 = PKR 30400$/.test(bill.description), JSON.stringify(bill));
  check('and the entry says the same from then on', w.row('two').cost.costPkr === 30400
    && same(w.row('two').cost.fx, { currency: 'SAR', amount: 400, rate: 76 }), JSON.stringify(w.row('two').cost));
  done(w, 'a move, a corrected bill');
}
{
  // An earlier line's bill does not hold a later line back.
  const w = await posting({ one: [45000, 30000], two: [45000, 0] });
  let r = await w.edit('two', { agentId: 'AG2' });
  check('a bill on an earlier line holds nothing back', r.status === 200 && w.inv().items.length === 1
    && w.row('two').posting.invoice !== w.invoice, JSON.stringify(r.body));
  done(w, 'an earlier bill');
}
{
  // A cost Accounts took off does not hold the entry, nor come back.
  const w = await posting({ one: [45000, 0], two: [45000, 30000] });
  const bill = `${w.invoice}-COST-2`;
  w.reversal(bill);
  w.payment('pay1', bill);
  const r = await w.edit('two', { agentId: 'AG2' });
  check('a bill already reversed neither holds the entry nor comes back with it', r.status === 200
    && w.bills().length === 1 && w.fin(bill).voided === false && w.row('two').cost.bill === bill
    && !r.body.bill && !r.body.voidedBill, JSON.stringify([r.body, w.bills().map((b) => b.id)]));
  done(w, 'a move, reversed bill');
}
{
  // One voided by hand does not come back either. Nobody wrote why, so the
  // console would un-void it: on the invoice the entry has left, where its
  // line is another traveller's by then. So the move says it on the bill.
  const w = await posting({ one: [45000, 30000], two: [45000, 30000], three: [38000, 0] });
  const bill = `${w.invoice}-COST-2`;
  const byHand = { voided: true, voidedBy: 'desk@example.test', voidedAt: '2026-12-22T09:00:00.000Z' };
  w.put(`finTxns/${bill}`, { ...w.fin(bill), ...byHand });
  const r = await w.edit('two', { agentId: 'AG2', reason: 'wrong agent' });
  const to = w.row('two').posting.invoice;
  check('a bill voided by hand does not come back with the entry, and says where the entry went', r.status === 200
    && to !== w.invoice && w.bills().length === 2 && !r.body.bill && !r.body.voidedBill
    && w.fin(bill).voidReason === `Posted entry edited by Test Accounts: wrong agent — the entry moved to invoice ${to}`,
    JSON.stringify([r.body, w.fin(bill)]));
  check('who voided it and when stay as they were', Object.keys(byHand).every((k) => w.fin(bill)[k] === byHand[k]),
    JSON.stringify(w.fin(bill)));
  done(w, 'a move, a bill voided by hand');
}
{
  // Alone on its invoice the line stays where it is, and so may the bill.
  const w = await posting({ one: [45000, 30000] });
  const bill = `${w.invoice}-COST-1`;
  w.put(`finTxns/${bill}`, { ...w.fin(bill), voided: true, voidedBy: 'desk@example.test', voidedAt: '2026-12-22T09:00:00.000Z' });
  const r = await w.edit('one', { agentId: 'AG2' });
  check('an entry alone on its invoice takes it along to the new account, untouched', r.status === 200
    && w.row('one').posting.invoice === w.invoice && !w.updates.some((u) => u.path.endsWith(bill))
    && !('voidReason' in w.fin(bill)), JSON.stringify([r.body, w.fin(bill)]));
  done(w, 'alone, a bill voided by hand');
}
{
  const w = await posting({ one: [45000, 30000] }, { description: 'Hotel near Haram' });
  const bill = `${w.invoice}-COST-1`;
  w.payment('pay1', bill);
  const r = await w.edit('one', { agentId: 'AG2' });
  check('alone on its invoice, the invoice and the sale entry change account, same number', r.status === 200
    && w.row('one').posting.invoice === w.invoice && w.inv().agentId === 'AG2' && w.inv().customerName === 'Test Agent Two'
    && w.sale().partyId === 'AG2' && w.numbers() === 1, JSON.stringify(r.body));
  check('the sale entry keeps the Description', w.sale().description
    === `Invoice ${w.invoice} — Test Agent Two (${w.ref}) — Hotel near Haram`, w.sale().description);
  check('and the paid vendor bill stays where it is, untouched', !w.updates.some((u) => u.path.endsWith(bill))
    && w.fin(bill).invoiceId === w.invoice && w.row('one').cost.bill === bill);
  done(w, 'alone');
}
{
  // The statement a customer or an agent receives prints what stands
  // after the second " — " of a sale entry, and its own sentence when
  // nothing does (_manualNarration).
  const pdf = readFileSync(new URL('../../lib/core/utils/export/statement_pdf.dart', import.meta.url), 'utf8');
  check('the statement reads the written words of a sale as this test does',
    /startsWith\('Invoice '\)\) \{\s+final parts = first\.split\(' — '\);\s+return parts\.length >= 3 \? parts\.skip\(2\)\.join\(' — '\)\.trim\(\) : '';/.test(pdf));
  const printed = (sale) => {
    const parts = sale.description.split('\n')[0].trim().split(' — ');
    return parts[0].startsWith('Invoice ') && parts.length >= 3 ? parts.slice(2).join(' — ').trim() : '';
  };
  for (const words of ['Hotel near Haram — 5 nights', '']) {
    const w = await posting({ one: [45000, 0], two: [45000, 0] }, { description: words });
    const said = [printed(w.sale())];
    const answers = [await w.edit('one', { fields: { salePkr: '46000' } })];
    said.push(printed(w.sale()));
    answers.push(await w.edit('two', { agentId: 'AG2' }));
    said.push(printed(w.sale()), printed(w.sale(w.row('two').posting.invoice)));
    answers.push(await w.edit('one', { agentId: 'AG2' }));
    said.push(printed(w.sale()));
    check(words ? 'the statement prints the written words after a new rate, a line that left and an invoice that moved'
      : 'where nothing was written it prints its own sentence, as before', answers.every((r) => r.status === 200)
      && said.length === 5 && said.every((x) => x === words), JSON.stringify([answers.map((r) => r.status), said]));
    done(w, `the statement's words${words ? '' : ', none'}`);
  }
}
{
  const w = await posting({ one: [45000, 0], two: [45000, 0] });
  w.put(`invoices/${w.invoice}`, { ...w.inv(), paidPkr: 20000, status: 'partial' });
  const r = await w.edit('two', { agentId: 'AG2' });
  check('money received on the invoice still stops a move, and takes no number', r.status === 400
    && /^Money has been received on invoice/.test(r.body.error) && w.numbers() === 1 && w.updates.length === 0,
    JSON.stringify([r.body, w.numbers()]));
  done(w, 'money received');
}
{
  // The old account's payment waits for Accounts. Verified after a move it
  // would be credited to the account the invoice stands on by then.
  const words = 'A payment on this invoice is waiting to be verified. Verify or reject it first.';
  for (const status of ['pending', 'evidence']) {
    const w = await posting({ one: [45000, 0], two: [45000, 0] });
    w.put('paymentSubmissions/PS-1', { invoice: w.invoice, amountPkr: 45000, status });
    const now = () => JSON.stringify([w.inv(), w.sale(), w.row('one'), w.row('two')]);
    const before = now();
    const r = await w.edit('two', { agentId: 'AG2' });
    check(`a payment that waits (${status}) stops a move, in the words of Reverse, and takes no number`, r.status === 400
      && r.body.error === words && w.numbers() === 1 && w.updates.length === 0 && now() === before,
      JSON.stringify([r.body, w.numbers()]));
    const rate = await w.edit('one', { fields: { salePkr: '46000' } });
    check('  the rate can be corrected meanwhile: the money stays with the same account', rate.status === 200
      && w.line('one').unitPkr === 46000, JSON.stringify(rate.body));
    done(w, `a payment ${status}`);
  }
  const w = await posting({ one: [45000, 0] });
  w.put('paymentSubmissions/PS-1', { invoice: w.invoice, amountPkr: 45000, status: 'pending' });
  let r = await w.edit('one', { agentId: 'AG2' });
  check('so does it for an entry alone on its invoice, whose invoice would go along', r.status === 400
    && r.body.error === words && w.inv().agentId === 'AG1' && w.updates.length === 0, JSON.stringify(r.body));
  w.put('paymentSubmissions/PS-1', { invoice: w.invoice, amountPkr: 45000, status: 'rejected' });
  w.put('paymentSubmissions/PS-2', { invoice: 'MF-INV-20261222-0099', amountPkr: 45000, status: 'pending' });
  r = await w.edit('one', { agentId: 'AG2' });
  check('one that was rejected holds nothing, nor does another invoice\'s', r.status === 200 && w.inv().agentId === 'AG2',
    JSON.stringify(r.body));
  // It comes in while the window's save is on its way.
  w.meanwhile(`invoices/${w.invoice}`, () => w.put('paymentSubmissions/PS-3',
    { invoice: w.invoice, amountPkr: 45000, status: 'pending' }));
  r = await w.edit('one', { agentId: 'AG1' });
  check('a payment handed in at the same moment is seen', r.status === 400 && r.body.error === words
    && w.inv().agentId === 'AG2', JSON.stringify(r.body));
  done(w, 'a payment, alone');
}
{
  // Somebody else moved the entry while this card was open: a window
  // that changed only the rate says nothing about the account.
  const w = await posting({ one: [45000, 0] });
  await w.edit('one', { agentId: 'AG2' });
  await w.edit('one', { fields: { salePkr: '46000' } });
  check('a rate correction leaves the account as it is now', w.row('one').agentId === 'AG2' && w.inv().agentId === 'AG2'
    && w.line('one').unitPkr === 46000 && w.sale().partyId === 'AG2', JSON.stringify(w.row('one').agentName));
  done(w, 'account left alone');
}
{
  // A customer's own account, as Post raises an invoice for one.
  const w = await posting({ one: [45000, 0], two: [45000, 0] });
  let r = await w.edit('two', { agentId: 'CU1' });
  const { invoice: n } = w.row('two').posting;
  const whose = (inv) => [inv.partyType, inv.agentId, inv.customerName, inv.agencyName, inv.phone, inv.email].join('|');
  check('an entry that leaves for a customer is on a new invoice of that customer', r.status === 200 && n !== w.invoice
    && whose(w.inv(n)) === 'b2c||Test Customer|||' && w.sale(n).partyId === 'CU1' && w.sale(n).amountPkr === 45000
    && w.row('two').agentId === 'CU1' && w.row('two').agentName === 'Test Customer', JSON.stringify([r.body, w.inv(n)]));
  r = await w.edit('two', { agentId: 'AG2' });
  check('and from there to an agent: the same invoice, the agent\'s now', r.status === 200 && w.row('two').posting.invoice === n
    && whose(w.inv(n)) === 'b2b|AG2|Test Agent Two|||' && w.sale(n).partyId === 'AG2' && w.inv(n).items.length === 1, JSON.stringify(w.inv(n)));
  done(w, 'a customer');
}

console.log('\n6b. the tax and the discount of the invoice (money finding 8)');
/** What each account owes in the books: what was debited to receivables, less what was credited. */
const owes = (w) => Object.fromEntries(Object.entries([...w.db.store.entries()]
  .filter(([k, v]) => k.startsWith('finTxns/') && !v.voided).reduce((sum, [, v]) => {
    const on = (id) => /^ar(_|$)/.test(id || '');
    const by = (on(v.debitAccountId) ? v.amountPkr : 0) - (on(v.creditAccountId) ? v.amountPkr : 0);
    return by ? { ...sum, [v.partyId]: (sum[v.partyId] || 0) + by } : sum;
  }, {})).sort());
/** The invoice form adds a tax: it has a ledger entry of its own beside the sale. */
const withTax = (w, taxPkr, id = `tax_${w.invoice}`, extra = {}) => {
  w.put(`invoices/${w.invoice}`, { ...w.inv(), taxPkr });
  w.put(`finTxns/${id}`, { voucher: 'journal', refNo: `${w.invoice}-TAX`, amountPkr: taxPkr, partyId: 'AG1', invoiceId: w.invoice,
    debitAccountId: 'ar_agents', creditAccountId: 'taxes_payable', description: `Tax on ${w.invoice} — Test Agent One`,
    date: w.inv().createdAt, dept: 'visas', createdBy: ACCOUNTS, voided: false, approved: true, ...extra });
  w.put(`finTxns/sale_${w.invoice}`, { ...w.sale(), debitAccountId: 'ar_agents' });
};
for (const [whose, id, extra] of [['the server wrote', undefined, {}],
  ['the console wrote, without the invoice', 'journal_old', { invoiceId: undefined }]]) {
  const w = await posting({ one: [45000, 0] });
  withTax(w, 2000, id, extra);
  const tax = () => w.fin(id || `tax_${w.invoice}`);
  const before = tax();
  const r = await w.edit('one', { agentId: 'AG2' });
  check(`a whole invoice moves with its tax (an entry ${whose}): the new account owes both, the old one nothing`,
    r.status === 200 && total(w.inv()) === 47000 && same(owes(w), { AG2: 47000 }), JSON.stringify([r.body, owes(w)]));
  check('  the tax entry says whose it is now, and is otherwise as it was', tax().partyId === 'AG2'
    && tax().description === `Tax on ${w.invoice} — Test Agent Two`
    && ['amountPkr', 'date', 'refNo', 'voucher', 'creditAccountId', 'voided', 'invoiceId'].every((k) => tax()[k] === before[k]), JSON.stringify(tax()));
  // An agent's receivables are not a customer's: the server files both
  // entries under the head of the account they are on now.
  const c = await w.edit('one', { agentId: 'CU1' });
  check('  moved to a customer, neither stays under the travel agents in the chart of accounts', c.status === 200
    && same([w.sale().debitAccountId, tax().debitAccountId], ['ar', 'ar']) && same(owes(w), { CU1: 47000 }), JSON.stringify([w.sale(), tax()]));
  done(w, `tax, ${whose}`);
}
{
  const w = await posting({ one: [45000, 0], two: [45000, 0] });
  withTax(w, 2000);
  w.put('finTxns/journal_other', { ...w.fin(`tax_${w.invoice}`), invoiceId: 'another-invoice', partyId: 'CU1', amountPkr: 700 });
  const other = JSON.stringify(w.fin('journal_other'));
  let r = await w.edit('two', { agentId: 'AG2' });
  const n = w.row('two').posting.invoice;
  check('a line that leaves takes no tax along: that is the invoice\'s, which stays', r.status === 200
    && same(owes(w), { AG1: 47000, AG2: 45000, CU1: 700 }) && !w.inv(n).taxPkr && w.inv().taxPkr === 2000, JSON.stringify([r.body, owes(w)]));
  r = await w.edit('one', { agentId: 'AG2' });
  check('an entry of another invoice that carries the same number is not touched', r.status === 200
    && same(owes(w), { AG2: 92000, CU1: 700 }) && JSON.stringify(w.fin('journal_other')) === other, JSON.stringify(owes(w)));
  done(w, 'tax stays with its invoice');
}
{
  const w = await posting({ one: [45000, 0], two: [45000, 0] });
  const N = w.invoice;
  w.put(`invoices/${N}`, { ...w.inv(), discountPkr: 50000 });
  w.put(`finTxns/sale_${N}`, { ...w.sale(), amountPkr: 40000 });
  const now = () => JSON.stringify([w.inv(), w.sale(), w.row('one'), w.row('two'), w.numbers()]);
  const before = now();
  const why = (what) => `${what} would leave invoice ${N} at PKR -5,000: its discount of PKR 50,000 is more than what stays on it. `
    + 'Change the discount in Invoices & Receipts first. Nothing was saved.';
  let r = await w.edit('two', { agentId: 'AG2' });
  check('a discount that is more than what would stay stops the move, and is named; no number is taken', r.status === 400
    && r.body.error === why('Moving this entry') && now() === before, JSON.stringify([r.body, w.numbers()]));
  r = await w.edit('two', { fields: { salePkr: '0.5' } });
  check('so does a rate that would bring the invoice under zero', r.status === 400
    && r.body.error === why('This rate').replace('-5,000', '-4,999.5') && now() === before, JSON.stringify(r.body));
  w.put(`invoices/${N}`, { ...w.inv(), discountPkr: 45000 });
  r = await w.edit('two', { agentId: 'AG2' });
  check('down to nothing is not under zero', r.status === 200 && total(w.inv()) === 0 && w.sale().amountPkr === 0
    && w.row('two').posting.amountPkr === 45000, JSON.stringify(r.body));
  done(w, 'discount');
}

console.log('\n7. a sale entry that was voided');
{
  const w = await posting({ one: [45000, 0], two: [45000, 0] });
  w.put(`finTxns/sale_${w.invoice}`, { ...w.sale(), voided: true });
  const same = JSON.stringify([w.inv(), w.row('one')]);
  const words = `The sale entry for ${w.invoice} was voided, so this entry cannot be changed here. Un-void it in Vouchers first, `
    + 'or use Reverse posting. Nothing was saved.';
  let r = await w.edit('one', { fields: { salePkr: '46000' } });
  check('the edit is refused and says what to do', r.status === 400 && r.body.error === words, JSON.stringify(r.body));
  r = await w.edit('one', { agentId: 'AG2' });
  check('so is a move, before a number is taken', r.status === 400 && r.body.error === words && w.numbers() === 1, JSON.stringify(r.body));
  check('the sale stays voided and nothing changed', w.sale().voided === true && w.updates.length === 0
    && JSON.stringify([w.inv(), w.row('one')]) === same);
  done(w, 'a voided sale');
}
check('no correction anywhere above wrote "voided: false" on an entry', unvoids.length === 0, unvoids.join('; '));

console.log('\n8. which vendor bills a leaving line would leave on the wrong lines');
{
  const N = 'MF-INV-1';
  const bill = (n, k, extra = {}) => ({ id: `${N}-COST-${n}`, refNo: `${N}-COST-${n}`, voucher: 'bill',
    description: `Cost of invoice ${N} — Line ${k}: Umrah visa — Test Traveller — Test Vendor One — PKR 1 × 1`, ...extra });
  const refs = (entries, from, except) => (sp.laterLineBills ? sp.laterLineBills(entries, N, from, except) : [{ refNo: 'missing' }])
    .map((b) => b.refNo).join();
  check('a bill on the leaving line', refs([bill(2, 2)], 2) === `${N}-COST-2`);
  check('one on a later line', refs([bill(1, 12)], 2) === `${N}-COST-1`);
  check('not one on an earlier line', refs([bill(1, 1)], 2) === '');
  check('one bill for several lines counts when any of them is', refs([bill(1, 1, {
    description: `Cost of invoice ${N} — Line 1: Umrah visa — Line 3: Umrah visa — Test Vendor One` })], 2) === `${N}-COST-1`);
  check('not a voided one, nor one that was reversed', refs([bill(2, 2, { voided: true }), bill(3, 3),
    { id: 'x', refNo: `${N}-COST-3-REV`, voucher: 'journal', description: 'Reversal' }], 2) === '');
  check('a reversal that was itself voided takes nothing out', refs([bill(3, 3),
    { id: 'x', refNo: `${N}-COST-3-REV`, voucher: 'journal', voided: true }], 2) === `${N}-COST-3`);
  check('not the bill that goes with the line', refs([bill(2, 2), bill(3, 3)], 2, `${N}-COST-2`) === `${N}-COST-3`);
  check('nor a bill of another invoice', refs([{ ...bill(2, 2), refNo: 'MF-INV-10-COST-2' }], 2) === '');
}

console.log('\n9. the words, the number and the riyals of a vendor bill');
{
  for (const c of BILLS) {
    const bill = sp.costBill ? sp.costBill({ invoice: c.invoice, n: sp.nextCostNo(c.used.map((refNo) => ({ refNo })), c.invoice),
      line: c.line, title: c.title, dept: 'visas', cost: c.cost, by: ACCOUNTS, at: '2026-12-22T10:00:00.000Z' }) : {};
    check(c.name, same(asKept(bill, c.bill), c.bill), JSON.stringify(bill));
  }
  const N = 'MF-INV-1';
  const next = (...refs) => (sp.nextCostNo ? sp.nextCostNo(refs.map((r) => ({ refNo: `${N}-COST-${r}` })), N) : 0);
  check('the next number is one after the highest used, voided ones too', next() === 1 && next('1') === 2 && next('2', '11', '3') === 12);
  check('a reversal and the old kind of number do not count', next('Emxxq0i5u', '1-REV', 'E9', '3-REV') === 1 && next('2', '7-REV') === 3);
  check('nor do the bills of another invoice', sp.nextCostNo && sp.nextCostNo([{ refNo: 'MF-INV-10-COST-4' }, { refNo: null }, null], N) === 1);
  const fx = (raw, pkr) => (sp.fxForPkr ? sp.fxForPkr(raw, pkr) : 'missing');
  check('a price in riyals is kept while it comes to the rupees, to the rupee',
    same(fx({ currency: 'sar', amount: '1,000', rate: '75.5' }, 75500), { currency: 'SAR', amount: 1000, rate: 75.5 })
    && fx({ currency: 'SAR', amount: 400, rate: 75 }, 30001) === null && fx({ currency: 'SAR', amount: 400, rate: 0 }, 0) === null
    && fx({ currency: 'PKR', amount: 30000, rate: 1 }, 30000) === null && fx(null, 30000) === null);
  const bill = (n, k, extra = {}) => ({ id: `${N}-COST-${n}`, refNo: `${N}-COST-${n}`, voucher: 'bill', debitAccountId: 'cos_visas',
    description: `Cost of invoice ${N} — Line ${k}: Umrah visa — Test Vendor One — PKR 1 per person × 1 person = PKR 1`, ...extra });
  const on = (entries, line, except) => ((sp.standingCostOnLine ? sp.standingCostOnLine(entries, N, line, 'cos_visas', except)
    : { refNo: 'missing' }) || {}).refNo || '';
  check('the cost a line has already', on([bill(1, 1), bill(2, 2)], 2) === `${N}-COST-2` && on([bill(1, 1)], 2) === '' && on([bill(1, 12)], 1) === '');
  check('a bill that covers several lines is on each of them', on([bill(1, 1, {
    description: `Cost of invoice ${N} — Line 1: Umrah visa — Line 3: Umrah visa — Test Vendor One` })], 3) === `${N}-COST-1`);
  check('not a voided one, one that was reversed, one of another service, or the one being replaced',
    on([bill(1, 1, { voided: true }), bill(2, 1, { debitAccountId: 'cos_hotels' }), bill(3, 1), bill(4, 1),
      { id: 'x', refNo: `${N}-COST-3-REV`, voucher: 'journal' }], 1, `${N}-COST-4`) === '');
}

console.log(`\npostingedit: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
