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
  const w = await posting({ one: [45000, 30000] });
  const bill = `${w.invoice}-COST-1`;
  let r = await w.edit('one', { cost: { vendorId: 'V2', costPkr: '32000' }, reason: 'wrong vendor' });
  const now = w.row('one').cost;
  check('an open bill is voided and the new cost is raised, as before', r.status === 200 && w.fin(bill).voided === true
    && /wrong vendor/.test(w.fin(bill).voidReason) && w.fin(now.bill).amountPkr === 32000 && w.fin(now.bill).partyId === 'V2'
    && w.fin(now.bill).invoiceId === w.invoice && now.vendorName === 'Test Vendor Two', JSON.stringify(now));
  check('the correction says so', last(w.row('one')).changed.join() === 'Vendor cost');
  done(w, 'an open bill');
}
{
  // Accounts took the cost out in Costs and vendors (a -REV entry).
  const w = await posting({ one: [45000, 30000] });
  const bill = `${w.invoice}-COST-1`;
  w.reversal(bill);
  const r = await w.edit('one', { cost: { vendorId: 'V1', costPkr: '32000' } });
  check('a bill already reversed is not voided on top of it', r.status === 200 && w.fin(bill).voided === false
    && w.fin(w.row('one').cost.bill).amountPkr === 32000, JSON.stringify(r.body));
  done(w, 'a reversed bill');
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
  // The vendor bills find their line by its number. While one stands on
  // the line that would leave, or after it, the entry cannot go alone.
  const w = await posting({ one: [45000, 0], two: [45000, 30000], three: [38000, 25000] });
  const [b2, b3] = [`${w.invoice}-COST-2`, `${w.invoice}-COST-3`];
  const same = JSON.stringify([w.inv(), w.sale(), w.row('two'), w.bills()]);
  let r = await w.edit('two', { agentId: 'AG2' });
  check('an entry with vendor bills on its line and after it does not move on its own', r.status === 400 && r.body.error ===
    `Line 2 of ${w.invoice} cannot move on its own: the vendor bills ${b2} and ${b3} are tagged to that line or the lines after it, `
    + `and they would end up on the wrong lines. Nothing was saved. Reverse posting ${w.invoice} and post its entries again to the `
    + 'right accounts.', JSON.stringify(r.body));
  check('nothing was written and no invoice number was used up', w.updates.length === 0 && w.numbers() === 1
    && JSON.stringify([w.inv(), w.sale(), w.row('two'), w.bills()]) === same, String(w.numbers()));
  r = await w.edit('one', { agentId: 'AG2' });
  check('nor does one whose own line has no bill but a later line has', r.status === 400 && w.numbers() === 1
    && r.body.error.startsWith(`Line 1 of ${w.invoice} cannot move on its own: the vendor bills`), JSON.stringify(r.body));
  r = await w.edit('three', { agentId: 'AG2' });
  check('one bill is said in the singular', r.status === 400 && r.body.error.startsWith(
    `Line 3 of ${w.invoice} cannot move on its own: the vendor bill ${b3} is tagged to that line or a line after it, `
    + 'and it would end up on the wrong line. Nothing was saved.'), JSON.stringify(r.body));
  done(w, 'a move with bills');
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
    && w.bills().length === 1 && w.fin(bill).voided === false && w.row('two').cost.bill === bill, JSON.stringify([r.body, w.bills().map((b) => b.id)]));
  done(w, 'a move, reversed bill');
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

console.log(`\npostingedit: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
