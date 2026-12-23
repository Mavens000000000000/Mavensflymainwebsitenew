/**
 * The Posting Center follows the invoice (owner, 21 Dec): what the sync
 * decides for every row of an invoice, and what the routes that apply
 * those decisions do to the vendor bill of a row: the automatic sync,
 * Review (stuck-rows, reconcile) and Reverse posting. A bill that is
 * paid, or dated in a closed month, is never voided by any of them; the
 * row waits for Accounts.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingsync.test.mjs
 *
 * Every name, passport and address here is made up.
 */
import { createRequire } from 'node:module';
import { ACCOUNTS, SALES, postingWorld } from './posting-world.mjs';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const ONE = ['Test Traveller One', 'ZZ0000001'];
const TWO = ['Test Traveller Two', 'ZZ0000002'];
const THREE = ['Test Traveller Three', 'ZZ0000003'];
const row = ([name, passport], amount, extra = {}) => ({
  service: 'visa', state: 'imported', agentId: 'AG1',
  agentName: 'Wrong Test Agent',
  fields: { name, passportNumber: passport, visaType: 'Umrah',
    salePkr: amount },
  posting: { ref: 'MF-PST-1', invoice: 'MF-INV-1', amountPkr: amount,
    by: 'accounts@example.test', at: '2026-12-21T10:00:00Z' },
  ...extra,
});
const line = ([name, passport], amount, stamp) => ({
  title: `Umrah visa — ${name}`, qty: 1, unitPkr: amount,
  details: [{ l: 'Passport number', v: passport }],
  ...(stamp ? { postingRowId: stamp } : {}),
});

console.log('\n1. what the sync decides');
{
  // Owner's case, by hand: One 45,000 + Two 45,000 + Three 38,000 were
  // posted to the wrong agent (invoice 128,000). One and Two were taken
  // off the invoice, leaving Three 38,000. One and Two come back
  // Unposted with their 45,000 retained; Three stays posted at 38,000.
  // 45,000 + 45,000 + 38,000 = 128,000 — nothing duplicated, none lost.
  const rows = [
    { id: 'row-one', row: row(ONE, 45000) },
    { id: 'row-two', row: row(TWO, 45000) },
    { id: 'row-three', row: row(THREE, 38000) },
  ];
  let d = sp.syncDecisions(rows, { number: 'MF-INV-1', status: 'unpaid',
    paidPkr: 0, items: [line(THREE, 38000, 'row-three')] });
  check('the two taken off come back with their amount; the third stays',
    same(d.map((x) => [x.id, x.action, x.amountPkr]), [
      ['row-one', 'unpost', 45000], ['row-two', 'unpost', 45000],
      ['row-three', 'keep', 38000]]) && 45000 + 45000 + 38000 === 128000, JSON.stringify(d));

  // Old rows without stamps: passport identifies the line that remains,
  // the removed traveller is still certainly removed (every line left
  // is another row's, proven by passport).
  d = sp.syncDecisions(rows.slice(0, 2), { status: 'unpaid', paidPkr: 0,
    items: [line(TWO, 45000)] });
  check('without stamps the passport proves whose line is left',
    same(d.map((x) => x.action), ['unpost', 'keep']), JSON.stringify(d));

  // Amount changed on the invoice: the row amount follows the line.
  // 40,000 + 45,000 = 85,000, the invoice's new total.
  d = sp.syncDecisions(rows.slice(0, 2), { status: 'partial', paidPkr: 50000,
    items: [line(ONE, 40000, 'row-one'), line(TWO, 45000, 'row-two')] });
  check('a changed line amount is followed',
    same(d.map((x) => [x.action, x.amountPkr, x.paidPkr]),
      [['amount', 40000, 50000], ['keep', 45000, 50000]])
    && sp.invoiceTotal({ items: [{ qty: 1, unitPkr: 40000 },
      { qty: 1, unitPkr: 45000 }] }) === 85000, JSON.stringify(d));

  // An unclaimed line that could be this traveller renamed: manual,
  // never guessed. The other row is certain by stamp and stays.
  d = sp.syncDecisions(rows.slice(0, 2), { status: 'unpaid', paidPkr: 0,
    items: [line(TWO, 45000, 'row-two'),
      { title: 'Umrah visa — T. One', qty: 1, unitPkr: 45000, details: [] }] });
  check('a line that could be this traveller renamed is left to a person',
    same(d.map((x) => x.action), ['manual', 'keep']), JSON.stringify(d));

  // Same name twice, no passports on the lines: neither is guessed.
  const twins = [
    { id: 'row-a', row: row(['Test Traveller Same', 'ZZ0000004'], 45000) },
    { id: 'row-b', row: row(['Test Traveller Same', 'ZZ0000005'], 45000) },
  ];
  d = sp.syncDecisions(twins, { status: 'unpaid', paidPkr: 0, items: [
    { title: 'Umrah visa — Test Traveller Same', qty: 1, unitPkr: 45000,
      details: [] }] });
  check('two travellers of one name are never told apart by the name',
    same(d.map((x) => x.action), ['manual', 'manual']), JSON.stringify(d));

  // Cancelled invoice: every row unposts, amount retained, and the
  // paid amount rides along so the history can warn.
  d = sp.syncDecisions(rows, { status: 'cancelled', paidPkr: 128000,
    items: [line(ONE, 45000, 'row-one')] });
  check('a cancelled invoice gives every row back, with what had been paid',
    same(d.map((x) => [x.action, x.amountPkr, x.paidPkr]), [
      ['unpost', 45000, 128000], ['unpost', 45000, 128000],
      ['unpost', 38000, 128000]]), JSON.stringify(d));

  // Invoice gone entirely: manual, nothing touched.
  d = sp.syncDecisions(rows, null);
  check('an invoice that is simply not there touches nothing',
    same(d.map((x) => x.action), ['manual', 'manual', 'manual']), JSON.stringify(d));

  // But a delete path that knows it deleted the invoice says so:
  // every row comes back Unposted at once, amount retained, no click.
  d = sp.syncDecisions(rows, null, { deleted: true });
  check('an invoice known to be deleted gives every row back',
    same(d.map((x) => [x.action, x.amountPkr]),
      [['unpost', 45000], ['unpost', 45000], ['unpost', 38000]]), JSON.stringify(d));

  // A reserved row (discount approval waiting) is left alone.
  d = sp.syncDecisions([{ id: 'row-r', row: row(['Test Traveller Six', 'ZZ0000006'], 45000,
    { posting: { invoice: 'MF-INV-1', via: 'invoice', reserved: true,
      amountPkr: 45000 } }) }], { status: 'cancelled', paidPkr: 0, items: [] });
  check('a reserved row is left alone', d[0].action === 'keep');

  // A line may hold several travellers (owner, 22 Dec); how many, and
  // what each is charged, is in postingmanual.test.mjs.
  d = sp.syncDecisions(rows.slice(0, 1), { status: 'unpaid', paidPkr: 0,
    items: [{ ...line(ONE, 45000, 'row-one'), qty: 2 }] });
  check('a line of two is still its traveller\'s', d[0].action === 'keep' && d[0].amountPkr === 45000);

  // Mixed invoice (visa + hotel lines): deciding with every service's
  // rows, the hotel row claims the hotel line, so a visa taken off is
  // certainly unpost — not "manual" because a hotel line was left
  // unclaimed. The stuck-rows preview decides this way too.
  const hotel = { id: 'row-hotel', row: { service: 'hotel',
    fields: { name: 'Test Hotel Guest', salePkr: 90000 },
    posting: { invoice: 'MF-INV-1', amountPkr: 90000 } } };
  d = sp.syncDecisions([rows[0], hotel], { status: 'unpaid', paidPkr: 0,
    items: [{ title: 'Hotel — Test Hotel Guest, Makkah',
      details: [{ l: 'Hotel', v: 'Test Hotel' }], qty: 1,
      unitPkr: 90000, postingRowId: 'row-hotel' }] });
  check('on a mixed invoice the hotel row claims the hotel line, so the visa taken off is certain',
    same(d.map((x) => [x.id, x.action]), [['row-one', 'unpost'], ['row-hotel', 'keep']]),
    JSON.stringify(d));
}

console.log('\n2. a paid bill, or one of a closed month, survives the sync (LIVE-11)');
const INV = 'MF-INV-261120-0001';
/** A posted visa of that invoice with its vendor bill. */
const posted = ([name, passport], bill, extra = {}) => ({
  service: 'visa', state: 'imported', agentId: 'AG1', agentName: 'Test Agent One',
  fields: { name, passportNumber: passport, visaType: 'Umrah', salePkr: 45000 },
  posting: { ref: 'MF-PST-1', invoice: INV, amountPkr: 45000,
    by: ACCOUNTS, at: '2026-11-20T10:00:00.000Z' },
  cost: { vendorId: 'V1', vendorName: 'Test Vendor One', costPkr: 30000, bill },
  ...extra,
});
/**
 * The audit's own sequence: two visas were posted with a vendor bill
 * each, then the first traveller's line was taken off the invoice.
 */
const takenOff = async () => {
  const w = await postingWorld();
  w.put('invoices/inv1', { number: INV, kind: 'invoice', partyType: 'b2b', agentId: 'AG1',
    customerName: 'Test Agent One', status: 'unpaid', paidPkr: 0,
    items: [{ title: 'Umrah visa — Test Traveller Two', qty: 1, unitPkr: 45000,
      details: [], postingRowId: 'row-two' }] });
  w.put('postingRows/row-one', posted(ONE, 'bill-one'));
  w.put('postingRows/row-two', posted(TWO, 'bill-two'));
  w.bill('bill-one', { date: '2026-11-20T10:00:00.000Z' });
  w.bill('bill-two', { date: '2026-11-20T10:00:00.000Z' });
  return w;
};
const PAID = { refNo: 'MF-PV-261125-0001', date: '2026-11-25T10:00:00.000Z' };
const sync = (w, body = {}) => w.call(SALES, '/admin/posting/sync-invoice', { number: INV, ...body });
const review = async (w, service = 'visa') =>
  (await w.call(ACCOUNTS, `/admin/posting/stuck-rows?service=${service}`)).body;
/** The first row a person must look at, or an empty one. */
const first = (r) => (r.manual || [])[0] || {};
const PAID_AND_CLOSED = 'Taken off the invoice. Vendor bill bill-one is paid '
  + '(MF-PV-261125-0001, PKR 30,000) and is dated in November 2026, which is closed.';
{
  const w = await takenOff();
  w.closeNovember();
  w.payment('pay-one', 'bill-one', PAID);
  const before = w.get('postingRows/row-one');
  let r = await sync(w);
  check('S1 paid and in a closed month: the row stays for Accounts',
    r.status === 200 && same(r.body.unposted, []) && same(r.body.accounts, ['row-one']) && r.body.kept === 1,
    JSON.stringify(r.body));
  check('S1 the paid bill is not voided, and nothing on the row changed',
    w.get('finTxns/bill-one').voided === false && same(w.get('postingRows/row-one'), before),
    JSON.stringify(w.get('finTxns/bill-one')));
  check('S1 the traveller still on the invoice is untouched',
    w.get('postingRows/row-two').posting.invoice === INV && w.get('finTxns/bill-two').voided === false);

  r = await review(w);
  check('S2 Review lists it under Needs Accounts, with the bill, the payment and the month',
    same(r.stuck, []) && (r.manual || []).length === 1 && first(r).id === 'row-one'
    && first(r).needsAccounts === true && first(r).bill === 'bill-one'
    && first(r).reason === PAID_AND_CLOSED, JSON.stringify(r));

  r = await w.call(ACCOUNTS, '/admin/posting/reconcile', { ids: ['row-one'] });
  check('S3 even when it is approved in Review the row stays and its bill is not voided',
    r.status === 200 && r.body.unposted === 0 && w.get('finTxns/bill-one').voided === false
    && w.get('postingRows/row-one').posting !== null, JSON.stringify(r.body));
  w.close();
}
for (const [what, setup, reason] of [
  ['only paid, in an open month', (w) => w.payment('pay-one', 'bill-one', PAID),
    'Taken off the invoice. Vendor bill bill-one is paid (MF-PV-261125-0001, PKR 30,000).'],
  ['a payment still waiting for approval', (w) => w.payment('pay-one', 'bill-one', { ...PAID, approved: false }),
    'Taken off the invoice. Vendor bill bill-one is paid (MF-PV-261125-0001, PKR 30,000).'],
  ['two payments', (w) => {
    w.payment('pay-one', 'bill-one', { ...PAID, amountPkr: 20000 });
    w.payment('pay-two', 'bill-one', { refNo: 'MF-PV-261126-0001', amountPkr: 10000 });
  }, 'Taken off the invoice. Vendor bill bill-one is paid (MF-PV-261125-0001, PKR 20,000 and 1 more).'],
  ['only a closed month, nothing paid', (w) => w.closeNovember(),
    'Taken off the invoice. Vendor bill bill-one is dated in November 2026, which is closed.'],
]) {
  const w = await takenOff();
  setup(w);
  const r = await sync(w);
  const list = await review(w);
  check(`S1 ${what}: held, and Review says why`,
    same(r.body.accounts, ['row-one']) && w.get('finTxns/bill-one').voided === false
    && first(list).needsAccounts === true && first(list).reason === reason,
    JSON.stringify([r.body, list]));
  w.close();
}
{
  // Control: a bill nobody paid, in an open month, goes with its row.
  const w = await takenOff();
  w.payment('pay-one', 'bill-one', { ...PAID, voided: true });
  const list = await review(w);
  const r = await sync(w);
  const row = w.get('postingRows/row-one');
  const why = `Removed from invoice ${INV} by Test Sales; back to Unposted, account cleared, `
    + 'selling amount retained. Vendor bill bill-one voided.';
  check('S1 nothing standing in the way (its payment was voided): the row comes back and the bill is voided, as before',
    same(list.stuck.map((x) => [x.id, x.reason]), [['row-one', 'Taken off the invoice']])
    && same(r.body.unposted, ['row-one']) && same(r.body.accounts, [])
    && row.posting === null && row.agentId === '' && row.fields.salePkr === 45000 && row.cost.bill === ''
    && w.get('finTxns/bill-one').voided === true, JSON.stringify([list, r.body, row]));
  check('S1 and the history names the bill that was voided',
    row.reversals[0].reason === why && w.get('finTxns/bill-one').voidReason === why,
    row.reversals && row.reversals[0].reason);
  w.close();
}

console.log('\n3. an invoice that carries several services (S2b)');
/** A visa and a hotel on one invoice; the visa's line was taken off. */
const mixed = async () => {
  const w = await takenOff();
  w.put('invoices/inv1', { ...w.get('invoices/inv1'), items: [{ title: 'Test Hotel, Makkah — Test Hotel Guest',
    qty: 1, unitPkr: 90000, details: [], postingRowId: 'row-hotel' }] });
  w.db.store.delete('postingRows/row-two');
  w.put('postingRows/row-hotel', { service: 'hotel', state: 'imported', agentId: 'AG1', agentName: 'Test Agent One',
    fields: { name: 'Test Hotel Guest', hotel: 'Test Hotel', city: 'Makkah', salePkr: 90000 },
    posting: { ref: 'MF-PST-1', invoice: INV, amountPkr: 90000, by: ACCOUNTS, at: '2026-11-20T10:00:00.000Z' } });
  return w;
};
{
  let w = await mixed();
  let r = await review(w);
  check('the visa is certain and the hotel row is not listed',
    same(r.stuck.map((x) => x.id), ['row-one']) && same(r.manual, []), JSON.stringify(r));
  check('Review for hotels has nothing to say', same(await review(w, 'hotel'),
    { ok: true, service: 'hotel', stuck: [], manual: [] }));
  w.close();
  w = await mixed();
  w.closeNovember();
  w.payment('pay-one', 'bill-one', PAID);
  r = await review(w);
  check('with its bill paid and November closed the visa waits for Accounts instead',
    same(r.stuck, []) && first(r).needsAccounts === true && first(r).reason === PAID_AND_CLOSED,
    JSON.stringify(r));
  const go = await w.call(ACCOUNTS, '/admin/posting/reconcile', { ids: ['row-one'] });
  check('and one press in Review does not void that bill',
    go.body.unposted === 0 && w.get('finTxns/bill-one').voided === false, JSON.stringify(go.body));
  w.close();
}

console.log('\n4. Reverse posting (S4)');
/** The posting as it was made: both lines, its sale, its two bills. */
const whole = async () => {
  const w = await takenOff();
  w.db.store.delete('invoices/inv1');
  w.put(`invoices/${INV}`, { number: INV, kind: 'invoice', partyType: 'b2b', agentId: 'AG1',
    customerName: 'Test Agent One', status: 'unpaid', paidPkr: 0, items: ['One', 'Two'].map((n) => ({
      title: `Umrah visa — Test Traveller ${n}`, qty: 1, unitPkr: 45000, details: [],
      postingRowId: `row-${n.toLowerCase()}` })) });
  w.put(`finTxns/sale_${INV}`, { voucher: 'sale', refNo: INV, invoiceId: INV, amountPkr: 90000,
    partyId: 'AG1', debitAccountId: 'ar', creditAccountId: 'sales_visas',
    date: '2026-11-20T10:00:00.000Z', voided: false, approved: true });
  return w;
};
const reverse = (w) => w.call(ACCOUNTS, '/admin/posting/reverse', { invoice: INV, reason: 'wrong agent' });
const nothingReversed = (w) => w.get(`invoices/${INV}`).status === 'unpaid'
  && w.get(`finTxns/sale_${INV}`).voided === false && w.get('finTxns/bill-one').voided === false
  && w.get('finTxns/bill-two').voided === false && w.get('postingRows/row-one').posting !== null
  && w.updates.length === 0;
{
  let w = await whole();
  w.payment('pay-one', 'bill-one', PAID);
  let r = await reverse(w);
  check('S4 one paid bill refuses the whole reversal, in words, and nothing is written',
    r.status === 400 && r.body.error === 'Vendor bill bill-one is paid (MF-PV-261125-0001, PKR 30,000). '
      + 'Nothing was reversed: Accounts decides what happens to that vendor bill first.' && nothingReversed(w),
    JSON.stringify(r.body));
  w.close();
  w = await whole();
  w.closeNovember();
  r = await reverse(w);
  check('S4 bills of a closed month refuse it too, and the message says how many',
    r.status === 400 && r.body.error === 'Vendor bill bill-one is dated in November 2026, which is closed. '
      + '1 more vendor bill of this posting is paid or in a closed month. '
      + 'Nothing was reversed: Accounts decides what happens to those vendor bills first.' && nothingReversed(w),
    JSON.stringify(r.body));
  w.close();
  w = await whole();
  r = await reverse(w);
  check('S4 with nothing in the way it reverses as before: sale and both bills voided, rows unposted',
    r.status === 200 && r.body.rows === 2 && w.get(`invoices/${INV}`).status === 'cancelled'
    && w.get(`finTxns/sale_${INV}`).voided === true && w.get('finTxns/bill-one').voided === true
    && w.get('finTxns/bill-two').voided === true && w.get('postingRows/row-one').posting === null,
    JSON.stringify(r.body));
  w.close();
}

{
  // A tax added in the invoice form has a ledger entry of its own. Left
  // behind, the agent owes it for an invoice that is cancelled.
  const tax = (id, extra = {}) => [`finTxns/${id}`, { voucher: 'journal', refNo: `${INV}-TAX`, amountPkr: 2000, partyId: 'AG1',
    invoiceId: INV, debitAccountId: 'ar_agents', creditAccountId: 'taxes_payable', description: `Tax on ${INV} — Test Agent One`,
    date: '2026-11-20T10:00:00.000Z', voided: false, approved: true, ...extra }];
  const w = await whole();
  w.put(...tax(`tax_${INV}`));
  w.put(...tax('journal_from_the_console', { invoiceId: '' }));
  w.put(...tax('another_invoice', { invoiceId: 'inv-with-this-number-too' }));
  w.put(...tax('voided_before', { voided: true, voidReason: 'typed twice', voidedBy: 'desk@example.test' }));
  const others = () => ['another_invoice', 'voided_before'].map((id) => JSON.stringify(w.get(`finTxns/${id}`)));
  const before = others();
  const r = await reverse(w);
  const voided = [`sale_${INV}`, `tax_${INV}`, 'journal_from_the_console'].map((id) => w.get(`finTxns/${id}`));
  check('S4 the tax of the invoice goes with its sale, in the same words, by the same person', r.status === 200
    && voided.every((t) => t.voided === true && t.voidReason === 'Posting reversed: wrong agent' && t.voidedBy === ACCOUNTS
      && t.voidedAt === voided[0].voidedAt), JSON.stringify([r.body, voided]));
  check('S4 a tax entry of another invoice of that number, and one voided before, are left alone', same(others(), before),
    JSON.stringify(others()));
  w.close();
}

console.log('\n5. only a bill that still stands is voided (S5)');
{
  let w = await takenOff();
  w.reversal('bill-one');
  w.payment('pay-one', 'bill-one', PAID);
  let r = await sync(w);
  check('a bill already taken out by its -REV entry is not voided again, and its payment holds nothing',
    same(r.body.unposted, ['row-one']) && same(r.body.accounts, []) && w.get('finTxns/bill-one').voided === false
    && !/Vendor bill/.test(w.get('postingRows/row-one').reversals[0].reason), JSON.stringify(r.body));
  w.close();
  w = await takenOff();
  w.bill('bill-one', { voided: true, voidReason: 'voided by hand', voidedBy: 'x' });
  w.payment('pay-one', 'bill-one', PAID);
  r = await sync(w);
  check('a bill already voided keeps the reason it was voided for',
    same(r.body.unposted, ['row-one']) && w.get('finTxns/bill-one').voidReason === 'voided by hand',
    JSON.stringify(w.get('finTxns/bill-one')));
  w.close();
  // Voided by hand in Vouchers nobody writes why, and the console offers
  // Un-void on it: for a traveller who is not on the invoice any more.
  w = await takenOff();
  w.bill('bill-one', { voided: true, voidedBy: 'desk@example.test', voidedAt: '2026-12-22T09:00:00.000Z' });
  r = await sync(w);
  let bill = w.get('finTxns/bill-one');
  check('one voided without a reason gets this one, and stays voided by whom it was',
    same(r.body.unposted, ['row-one']) && bill.voided === true && bill.voidedBy === 'desk@example.test'
    && bill.voidedAt === '2026-12-22T09:00:00.000Z'
    && String(bill.voidReason).startsWith(`Removed from invoice ${INV} by Test Sales; back to Unposted`)
    && !/Vendor bill/.test(w.get('postingRows/row-one').reversals[0].reason), JSON.stringify(bill));
  w.close();
  w = await takenOff();
  w.reversal('bill-one', { voided: true });
  r = await sync(w);
  check('a reversal that was itself voided takes nothing out: the bill stands and is voided',
    same(r.body.unposted, ['row-one']) && w.get('finTxns/bill-one').voided === true);
  w.close();
  w = await takenOff();
  // An older bill whose document is not named after its number.
  w.bill('bill-one', { refNo: 'MF-INV-OLD-COST-1' });
  w.reversal('MF-INV-OLD-COST-1');
  r = await sync(w);
  check('the reversal is found by the bill\'s number, not by its document',
    same(r.body.unposted, ['row-one']) && w.get('finTxns/bill-one').voided === false);
  w.close();
  w = await whole();
  w.reversal('bill-one');
  r = await reverse(w);
  check('Reverse posting leaves a reversed bill alone too, and voids the other',
    r.status === 200 && w.get('finTxns/bill-one').voided === false && w.get('finTxns/bill-two').voided === true,
    JSON.stringify(r.body));
  w.close();
  w = await whole();
  w.bill('bill-one', { voided: true, voidedBy: 'desk@example.test' });
  w.bill('bill-two', { voided: true, voidedBy: 'desk@example.test', voidReason: 'voided by hand' });
  r = await reverse(w);
  bill = w.get('finTxns/bill-one');
  check('and says on a bill voided by hand without a reason that its posting was reversed; one with a reason keeps it',
    r.status === 200 && bill.voided === true && bill.voidedBy === 'desk@example.test'
    && bill.voidReason === 'Posting reversed: wrong agent'
    && w.get('finTxns/bill-two').voidReason === 'voided by hand', JSON.stringify([bill, w.get('finTxns/bill-two')]));
  w.close();
  // Taken out in Costs and vendors, and the bill itself voided as well.
  w = await whole();
  w.reversal('bill-one');
  w.bill('bill-one', { voided: true, voidedBy: 'desk@example.test' });
  r = await reverse(w);
  check('a bill whose -REV entry stands is not written on, voided or not', r.status === 200
    && !w.updates.some((u) => u.path === 'finTxns/bill-one'), JSON.stringify(w.updates.map((u) => u.path)));
  w.close();
}

console.log('\n6. the invoice was deleted while the bill is held (S6)');
{
  const w = await takenOff();
  w.closeNovember();
  w.payment('pay-one', 'bill-one', PAID);
  w.db.store.delete('postingRows/row-two');
  w.db.store.delete('invoices/inv1');
  const before = w.get('postingRows/row-one');
  let r = await sync(w, { deleted: true });
  const row = w.get('postingRows/row-one');
  const at = (row.posting || {}).invoiceDeleted;
  check('the row stays Posted, its bill stands, and it only remembers that the invoice was deleted',
    same(r.body.accounts, ['row-one']) && w.get('finTxns/bill-one').voided === false && !!Date.parse(at)
    && same({ ...row, posting: { ...row.posting, invoiceDeleted: undefined } }, before), JSON.stringify([r.body, row.posting]));
  r = await review(w);
  check('Review keeps it in front of Accounts', same(r.stuck, []) && first(r).needsAccounts === true
    && first(r).reason === PAID_AND_CLOSED.replace('Taken off the invoice', 'Invoice deleted'), JSON.stringify(r));
  // Accounts deals with the payment and the CEO reopens the month.
  w.payment('pay-one', 'bill-one', { ...PAID, voided: true });
  w.put('settings/books', { closedThrough: '2026-10' });
  r = await review(w);
  check('once the bill is free the row can be put back', r.stuck.length === 1 && r.stuck[0].id === 'row-one'
    && r.stuck[0].reason === 'Invoice deleted' && same(r.manual, []), JSON.stringify(r));
  r = await w.call(ACCOUNTS, '/admin/posting/reconcile', { ids: ['row-one'] });
  check('and is: Unposted, its bill voided', r.body.unposted === 1 && w.get('finTxns/bill-one').voided === true
    && w.get('postingRows/row-one').posting === null, JSON.stringify(r.body));
  w.close();

  const marked = row1({ invoiceDeleted: '2026-12-21T10:00:00.000Z' });
  check('a row that remembers it is decided as on a deletion; one that does not is still left to a person',
    same(sp.syncDecisions([{ id: 'a', row: marked }, { id: 'b', row: row1({}) }], null).map((x) => x.action),
      ['unpost', 'manual']));
}
function row1(posting) {
  const r = row(ONE, 45000);
  return { ...r, posting: { ...r.posting, ...posting } };
}

console.log('\n7. the Description is not used to recognise a traveller (S7)');
/**
 * The audit's own case: tickets are matched by name, a console re-save
 * dropped every line stamp, and the Description written at posting
 * names the first traveller, whose ticket was taken off.
 */
const tickets = async (description) => {
  const w = await postingWorld();
  w.put('invoices/inv1', { number: INV, kind: 'invoice', status: 'unpaid', paidPkr: 0, items: [
    { title: 'Air ticket LHE-JED — Test Traveller Two', qty: 1, unitPkr: 50000,
      details: [{ l: 'Route', v: 'LHE-JED' }, ...(description ? [{ l: 'Description', v: description }] : [])] },
    { title: 'Test Hotel, Makkah — Test Hotel Guest', qty: 1, unitPkr: 90000, details: [] }] });
  const ticket = ([name], bill) => ({ service: 'ticket', state: 'imported', agentId: 'AG1', agentName: 'Test Agent One',
    fields: { name, sector: 'LHE-JED', salePkr: 50000 },
    posting: { ref: 'MF-PST-1', invoice: INV, amountPkr: 50000, by: ACCOUNTS, at: '2026-12-20T10:00:00.000Z' },
    cost: { vendorId: 'V1', vendorName: 'Test Vendor One', costPkr: 30000, bill } });
  w.put('postingRows/row-one', ticket(ONE, 'bill-one'));
  w.put('postingRows/row-two', ticket(TWO, 'bill-two'));
  w.put('postingRows/row-hotel', { service: 'hotel', state: 'imported', agentId: 'AG1',
    fields: { name: 'Test Hotel Guest', hotel: 'Test Hotel', city: 'Makkah', salePkr: 90000 },
    posting: { ref: 'MF-PST-1', invoice: INV, amountPkr: 90000, by: ACCOUNTS, at: '2026-12-20T10:00:00.000Z' } });
  w.bill('bill-one');
  w.bill('bill-two');
  return w;
};
for (const note of ['Test Traveller One and family', '']) {
  const words = note ? 'the Description names the one taken off' : 'there is no Description';
  let w = await tickets(note);
  let r = await sync(w);
  check(`the sync, when ${words}: that one comes back, the other keeps his place and his bill`,
    same(r.body.unposted, ['row-one']) && w.get('postingRows/row-two').posting.invoice === INV
    && w.get('finTxns/bill-one').voided === true && w.get('finTxns/bill-two').voided === false, JSON.stringify(r.body));
  w.close();
  w = await tickets(note);
  r = await review(w, 'ticket');
  check(`Review, when ${words}: it lists the right one`,
    same(r.stuck.map((x) => x.id), ['row-one']) && same(r.manual, []), JSON.stringify(r));
  const go = await w.call(ACCOUNTS, '/admin/posting/reconcile', { ids: r.stuck.map((x) => x.id) });
  check('and one press puts back the right one', go.body.unposted === 1
    && w.get('postingRows/row-one').posting === null && w.get('postingRows/row-two').posting.invoice === INV
    && w.get('finTxns/bill-two').voided === false, JSON.stringify(go.body));
  w.close();
}
{
  // The list reads a row's rate from its line when the row has none.
  const note = { l: 'Description', v: 'Test Traveller One and family' };
  const none = { service: 'ticket', fields: { name: 'Test Traveller One' }, posting: { invoice: 'MF-INV-1', via: 'invoice' } };
  const both = { items: [{ title: 'Air ticket — Test Traveller One', qty: 1, unitPkr: 50000, details: [note] },
    { title: 'Air ticket — Test Traveller Two', qty: 1, unitPkr: 61000, details: [note] }] };
  check('the list shows a traveller his own rate, although every line\'s Description names him',
    sp.publicRow('x', none, both, 0).fields.salePkr === 50000, JSON.stringify(sp.publicRow('x', none, both, 0).fields));
  check('and never another traveller\'s, when his own line is gone',
    sp.publicRow('x', none, { items: [both.items[1], { title: 'Hotel', qty: 1, unitPkr: 1, details: [] }] }, 0)
      .fields.salePkr === undefined);
}

console.log('\n8. why a bill is held, in words');
{
  const b = { voucher: 'bill', refNo: 'MF-INV-1-COST-1', date: '2026-11-20', amountPkr: 1500000, voided: false };
  const p = (extra = {}) => ({ id: 'p', voucher: 'payment', refNo: 'MF-PV-1', amountPkr: 1500000, billId: 'b1', ...extra });
  const hold = (...a) => (sp.billHold ? sp.billHold(...a) : { words: 'billHold is missing' });
  check('paid', (hold('b1', b, [p()], '', false) || {}).words
    === 'Vendor bill MF-INV-1-COST-1 is paid (MF-PV-1, PKR 1,500,000)');
  check('in a closed month', (hold('b1', b, [], 'November 2026', false) || {}).words
    === 'Vendor bill MF-INV-1-COST-1 is dated in November 2026, which is closed');
  check('paid three times and in a closed month', (hold('b1', b, [p(), p(), p()], 'November 2026', false) || {}).words
    === 'Vendor bill MF-INV-1-COST-1 is paid (MF-PV-1, PKR 1,500,000 and 2 more) and is dated in November 2026, which is closed');
  check('a payment waiting for approval counts', !!hold('b1', b, [p({ approved: false })], '', false));
  check('nothing holds: no bill, a voided bill, a reversed bill, a voided payment, a payment of another bill, an open month',
    [hold('', b, [p()], 'x', false), hold('b1', null, [p()], 'x', false),
      hold('b1', { ...b, voided: true }, [p()], 'x', false), hold('b1', b, [p()], 'x', true),
      hold('b1', b, [p({ voided: true })], '', false), hold('b1', b, [p({ billId: 'b2' })], '', false),
      hold('b1', b, [], '', false)].every((x) => x === null));
}

console.log('\n9. what one opening of Review reads (A9)');
{
  /** [n] invoices of [per] posted visas each, every line stamped or none. */
  const many = async (n, per, stamped) => {
    const w = await postingWorld();
    for (let i = 0; i < n; i++) {
      const items = [];
      for (let k = 0; k < per; k++) {
        const id = `v${i}-${k}`;
        const name = `Test Traveller ${i}-${k}.`;
        const passport = `ZZ${String(i * per + k).padStart(7, '0')}`;
        items.push({ title: `Umrah visa — ${name}`, qty: 1, unitPkr: 45000,
          details: [{ l: 'Passport number', v: passport }], ...(stamped ? { postingRowId: id } : {}) });
        w.put(`postingRows/${id}`, { ...posted([name, passport], ''), posting: { ref: 'MF-PST-1', invoice: `INV-${i}`,
          amountPkr: 45000, by: ACCOUNTS, at: '2026-12-20T10:00:00.000Z' } });
      }
      w.put(`invoices/INV-${i}`, { number: `INV-${i}`, status: 'unpaid', paidPkr: 0, items });
    }
    const none = await review(w);
    const { queries, docs } = w.seen;
    w.close();
    return { queries, docs, none: same([none.stuck, none.manual], [[], []]) };
  };
  // 463094c5 asked 305 questions and read 1,354 documents here, on every
  // opening of the page and after every saved date.
  const a = await many(150, 4, true);
  check(`600 posted visas on 150 invoices: ${a.queries} questions, ${a.docs} documents`,
    a.none && a.queries <= 20 && a.docs <= 760, JSON.stringify(a));
  const b = await many(40, 2, false);
  check(`invoices whose stamps a console save dropped are still judged with every service's rows: ${b.queries} questions, ${b.docs} documents`,
    b.none && b.queries <= 14 && b.docs <= 40 + 80 + 80 + 10, JSON.stringify(b));
}

console.log('\n10. an old entry with next to nothing on it');
{
  // Rows and invoices from before today have fewer fields. Whatever is
  // not there may not stop a save: Firestore refuses a missing value.
  const bare = async (items) => {
    const w = await postingWorld();
    w.put('postingRows/old', { service: 'visa', fields: { name: ONE[0] }, posting: { invoice: 'INV-1' } });
    w.put('invoices/INV-1', { number: 'INV-1', items });
    return w;
  };
  const sync = (w) => w.call(SALES, '/admin/posting/sync-invoice', { number: 'INV-1' });
  let w = await bare([{ title: `Umrah visa — ${ONE[0]}`, unitPkr: 47000 }]);
  let r = await sync(w);
  check('its amount follows its line', r.status === 200 && same(r.body.amountSynced, ['old'])
    && w.get('postingRows/old').posting.amountPkr === 47000, JSON.stringify(r.body));
  r = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'old', agentId: 'AG1',
    fields: { passportNumber: ONE[1], visaType: 'Umrah', salePkr: '48000' } });
  check('it can be corrected, with its first account', r.status === 200 && w.get('invoices/INV-1').items[0].unitPkr === 48000
    && w.get('postingRows/old').agentId === 'AG1', JSON.stringify(r.body));
  w.close();
  w = await bare([]);
  r = await sync(w);
  check('taken off, it comes back', r.status === 200 && same(r.body.unposted, ['old'])
    && w.get('postingRows/old').posting === null, JSON.stringify(r.body));
  w.close();
  for (const action of ['confirm', 'line', 'unpost']) {
    w = await bare([{ title: 'Umrah visa for Mr One', unitPkr: 47000 }]);
    const { manual } = (await w.call(ACCOUNTS, '/admin/posting/stuck-rows?service=visa')).body;
    r = await w.call(ACCOUNTS, '/admin/posting/manual-resolve', { id: 'old', action, invoice: 'INV-1',
      ...(action === 'line' ? { line: manual[0].openLines[0] } : {}), notOnInvoice: action === 'unpost' });
    check(`the manual-check card lists it and takes "${action}"`, manual.length === 1 && r.status === 200, JSON.stringify([manual, r.body]));
    w.close();
  }
  w = await bare([{ title: `Umrah visa — ${ONE[0]}`, unitPkr: 47000 }]);
  r = await w.call(ACCOUNTS, '/admin/posting/reverse', { invoice: 'INV-1', reason: 'test' });
  check('its posting can be reversed', r.status === 200 && w.get('postingRows/old').posting === null
    && w.get('invoices/INV-1').status === 'cancelled', JSON.stringify(r.body));
  w.close();
}

console.log('\n11. the invoice went to another account in the invoice form (money 16)');
{
  const N = 'MF-INV-261220-0007';
  /** Two visas posted to Test Agent One; [change] is what the form saved since. */
  const given = async (change, rows = {}) => {
    const w = await postingWorld();
    const posting = { ref: 'MF-PST-7', invoice: N, amountPkr: 45000, by: ACCOUNTS, at: '2026-12-20T10:00:00.000Z' };
    w.put('postingRows/row-one', posted(ONE, '', { cost: null, posting, ...rows.one }));
    w.put('postingRows/row-two', posted(TWO, '', { cost: null, posting, ...rows.two }));
    w.put(`invoices/${N}`, { number: N, kind: 'invoice', partyType: 'b2b', agentId: 'AG1', customerName: 'Test Agent One', agencyName: '', status: 'unpaid', paidPkr: 0,
      items: [line(ONE, 45000, 'row-one'), line(TWO, 45000, 'row-two')], ...change });
    w.put(`finTxns/sale_${N}`, { voucher: 'sale', refNo: N, invoiceId: N, date: '2026-12-20T10:00:00.000Z', debitAccountId: 'ar', creditAccountId: 'sales_visas', amountPkr: 90000,
      partyId: change.agentId === undefined ? 'AG1' : change.agentId || 'CU1', description: `Invoice ${N}`, voided: false, approved: true });
    return w;
  };
  const sync = (w, body = {}) => w.call(SALES, '/admin/posting/sync-invoice', { number: N, ...body });
  const whose = (w, id) => { const r = w.get(`postingRows/${id}`); return [r.agentId, r.agentName]; };
  const two = { agentId: 'AG2', customerName: 'Test Agent Two', agencyName: 'Two Travels (Pvt) Ltd' };
  {
    const w = await given(two);
    const books = () => JSON.stringify([w.get(`invoices/${N}`), w.get(`finTxns/sale_${N}`)]);
    const [before, posting] = [books(), w.get('postingRows/row-one').posting];
    const r = await sync(w), row = w.get('postingRows/row-one');
    check('its entries follow, under the name the account has in the list', r.status === 200 && same(r.body.accountSynced, ['row-one', 'row-two']) && r.body.kept === 0 && same([whose(w, 'row-one'), whose(w, 'row-two')], [['AG2', 'Test Agent Two'], ['AG2', 'Test Agent Two']]),
      JSON.stringify([r.body, whose(w, 'row-one')]));
    check('and say in their history who saved the invoice then, whose they were and whose they are', (row.edits || []).length === 1 && same({ ...row.edits[0], at: '' }, { by: SALES, byName: 'Test Sales', at: '', reason: `Account synced from invoice ${N} by Test Sales.`, changed: ['Account'],
      from: { agentId: 'AG1', agentName: 'Test Agent One', invoice: N, amountPkr: 45000 }, to: { agentId: 'AG2', agentName: 'Test Agent Two', invoice: N, amountPkr: 45000 } }), JSON.stringify(row.edits));
    check('nothing else moves: not the posting, not the invoice, not the ledger', same(row.posting, posting) && books() === before && row.fields.salePkr === 45000);
    const twice = await sync(w);
    check('saved once more, there is nothing to say', same(twice.body.accountSynced, []) && twice.body.kept === 2 && w.get('postingRows/row-one').edits.length === 1, JSON.stringify(twice.body));
    const later = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'row-two', fields: { salePkr: '46000' } });
    check('a rate corrected after that is answered with the right account, and moves nothing', later.status === 200 && later.body.agentName === 'Test Agent Two' && later.body.moved === false && w.get(`finTxns/sale_${N}`).partyId === 'AG2' && w.get(`finTxns/sale_${N}`).amountPkr === 91000,
      JSON.stringify(later.body));
    w.close();
  }
  {
    const w = await given({ ...two, items: [line(ONE, 47000, 'row-one'), line(TWO, 45000, 'row-two')] });
    const r = await sync(w), row = w.get('postingRows/row-one');
    check('a new price and a new account are one line in the history', same([r.body.amountSynced, r.body.accountSynced], [['row-one'], ['row-one', 'row-two']]) && same(whose(w, 'row-one'), ['AG2', 'Test Agent Two']) && row.posting.amountPkr === 47000 && row.edits.length === 1
      && same(row.edits[0].changed, ['Sale amount (PKR)', 'Account']) && row.edits[0].reason === `Selling amount and account synced from invoice ${N} by Test Sales.`
      && same([row.edits[0].from, row.edits[0].to], [{ agentId: 'AG1', agentName: 'Test Agent One', invoice: N, amountPkr: 45000 }, { agentId: 'AG2', agentName: 'Test Agent Two', invoice: N, amountPkr: 47000 }]), JSON.stringify([r.body, row.edits]));
    w.close();
  }
  {
    // A direct customer has no agent on the invoice; his account is on its sale entry.
    const w = await given({ agentId: '', partyType: 'b2c', customerName: 'Test Customer' });
    const r = await sync(w);
    check('to a direct customer: the account its sale entry is on', same(r.body.accountSynced, ['row-one', 'row-two']) && same(whose(w, 'row-one'), ['CU1', 'Test Customer']), JSON.stringify([r.body, whose(w, 'row-one')]));
    w.close();
  }
  for (const [what, change, rows, prepare] of [
    ['an account that is not in the book any more', { ...two, agentId: 'GONE' }, {}],
    ['a customer whose sale entry is voided', { agentId: '', partyType: 'b2c', customerName: 'Test Customer' }, {}, (w) => w.put(`finTxns/sale_${N}`, { ...w.get(`finTxns/sale_${N}`), voided: true })],
    ['the old number\'s sale entry of another invoice', { agentId: '', partyType: 'b2c', customerName: 'Test Customer' }, {}, (w) => w.put(`finTxns/sale_${N}`, { ...w.get(`finTxns/sale_${N}`), invoiceId: 'another' })],
  ]) {
    const w = await given(change, rows);
    if (prepare) prepare(w);
    const r = await sync(w);
    check(`left as it is: ${what}`, r.status === 200 && same(r.body.accountSynced, []) && r.body.kept === 2 && same(whose(w, 'row-one'), ['AG1', 'Test Agent One']) && !w.get('postingRows/row-one').edits, JSON.stringify([r.body, whose(w, 'row-one')]));
    w.close();
  }
  {
    // One a person has to look at, one whose line is gone, and one that a customer's invoice only names.
    let w = await given({ ...two, items: [{ title: 'Umrah visa for Mr One', qty: 1, unitPkr: 45000 }, line(TWO, 45000, 'row-two')] });
    let r = await sync(w);
    check('an entry whose line is not certain waits for a person with the account it had', same(r.body.manual, ['row-one']) && same(r.body.accountSynced, ['row-two']) && same(whose(w, 'row-one'), ['AG1', 'Test Agent One']), JSON.stringify(r.body));
    w.close();
    w = await given({ ...two, items: [line(TWO, 45000, 'row-two')] });
    r = await sync(w);
    check('one that was taken off comes back without an account, and its history names the one it had', same(r.body.unposted, ['row-one']) && same(r.body.accountSynced, ['row-two']) && same(whose(w, 'row-one'), ['', '']) && w.get('postingRows/row-one').edits[0].from.agentName === 'Test Agent One', JSON.stringify(r.body));
    w.close();
    const listed = { ref: '', invoice: N, via: 'invoice', account: 'customer', amountPkr: 45000, by: SALES, at: '2026-12-20T10:00:00.000Z', prevAgentId: 'AG1', prevAgentName: 'Test Agent One' };
    w = await given({ agentId: '', partyType: 'b2c', customerName: 'Test Customer' }, { one: { posting: listed, customer: 'Test Customer' } });
    r = await sync(w);
    check('a traveller added on a customer\'s invoice keeps the agent he goes back to', same(r.body.accountSynced, ['row-two']) && same(whose(w, 'row-one'), ['AG1', 'Test Agent One']), JSON.stringify(r.body));
    w.close();
    // Accounts approves in Review that a row goes back: nothing but that is done.
    w = await given({ ...two, items: [line(TWO, 45000, 'row-two')] });
    r = await w.call(ACCOUNTS, '/admin/posting/reconcile', { ids: ['row-one'] });
    check('what is approved in Review moves no account', r.status === 200 && r.body.unposted === 1 && same(whose(w, 'row-two'), ['AG1', 'Test Agent One']), JSON.stringify(r.body));
    w.close();
  }
}

console.log('\n12. a large posting taken back does not wait for the database bill by bill (money 10)');
{
  // Sequential reads: at 25 ms each 811 of them were 21 seconds, and the console gives up after 60.
  const w = await postingWorld();
  const many = 200, name = (i) => `Test Traveller ${i + 1}.`;
  for (let i = 0; i < many; i++) {
    w.put(`postingRows/big-${i}`, { service: 'visa', state: 'imported', agentId: 'AG1', agentName: 'Test Agent One', line: i + 2, source: 'big.xlsx', posting: null,
      fields: { name: name(i), passportNumber: `ZZ${String(i).padStart(7, '0')}`, visaType: 'Umrah', salePkr: 45000 } });
  }
  const ids = Array.from({ length: many }, (_, i) => `big-${i}`), each = (v) => Object.fromEntries(ids.map((id) => [id, v]));
  const post = async () => (await w.call(ACCOUNTS, '/admin/posting/post', { ids, agentId: 'AG1', rates: each(45000), costs: each({ vendorId: 'V1', costPkr: 30000 }) })).body.postings[0];
  const timed = async (work) => {
    Object.assign(w.seen, { timed: true, trips: 0, queries: 0, docs: 0 });
    const r = await work();
    w.seen.timed = false;
    return { r, trips: w.seen.trips, queries: w.seen.queries, docs: w.seen.docs };
  };
  const bills = (number) => ids.map((_, i) => w.get(`finTxns/${number}-COST-${i + 1}`));
  const first = await post();
  // Not every bill is alike: two were taken out in Costs and vendors, one was voided by hand.
  w.reversal(`${first.invoice}-COST-3`);
  w.put(`finTxns/${first.invoice}-COST-4`, { ...w.get(`finTxns/${first.invoice}-COST-4`), voided: true });
  const back = await timed(() => w.call(ACCOUNTS, '/admin/posting/reverse', { invoice: first.invoice, reason: 'wrong agent' }));
  const [voided, why] = [bills(first.invoice).filter((b) => b.voided).length, bills(first.invoice).filter((b) => b.voidReason === 'Posting reversed: wrong agent').length];
  check(`Reverse of ${many} entries with a cost each: ${back.trips} trips to the database, one after another (it was 811)`, back.r.status === 200 && back.r.body.rows === many && back.trips <= 12, JSON.stringify([back.trips, back.queries, back.r.body]));
  check('and every bill is dealt with as before: one that was taken out is left alone, one voided by hand gets the reason', voided === many - 1 && why === many - 1 && w.get(`finTxns/${first.invoice}-COST-3`).voided === false
    && ids.every((id) => { const x = w.get(`postingRows/${id}`); return x.posting === null && x.cost.bill === '' && x.reversals.length === 1; }), JSON.stringify([voided, why]));

  const second = await post();
  w.put(`invoices/${second.invoice}`, { ...w.get(`invoices/${second.invoice}`), status: 'cancelled' });
  const synced = await timed(() => w.call(SALES, '/admin/posting/sync-invoice', { number: second.invoice }));
  check(`the sync after such an invoice was cancelled: ${synced.trips} trips (it was 807)`, synced.r.status === 200 && synced.r.body.unposted.length === many && synced.trips <= 12 && bills(second.invoice).every((b) => b.voided === true), JSON.stringify([synced.trips, synced.queries, synced.r.body.unposted?.length]));

  const third = await post();
  const saved = await timed(() => w.call(SALES, '/admin/posting/sync-invoice', { number: third.invoice }));
  check(`and after every save of it: ${saved.trips} trips, and ${saved.docs} records read (it was 210 trips and 409 records)`, saved.r.body.kept === many && saved.trips <= 9 && saved.docs <= many + 15, JSON.stringify([saved.trips, saved.queries, saved.docs]));
  // The 31st bill is asked about in another group of thirty; a payment on it holds everything.
  w.payment('pay-late', `${third.invoice}-COST-177`, { refNo: 'MF-PV-261225-0009' });
  const held = await w.call(ACCOUNTS, '/admin/posting/reverse', { invoice: third.invoice, reason: 'wrong agent' });
  check('a payment on any one of the bills stops it, and nothing is reversed', held.status === 400 && held.body.error.startsWith(`Vendor bill ${third.invoice}-COST-177 is paid (MF-PV-261225-0009, PKR 30,000). Nothing was reversed`)
    && bills(third.invoice).every((b) => !b.voided) && w.get(`invoices/${third.invoice}`).status === 'unpaid', JSON.stringify(held.body));
  w.close();
}
{
  // A payment is handed in while Reverse is on its way.
  const w = await takenOff();
  w.put('invoices/inv1', { ...w.get('invoices/inv1') });
  w.put(`invoices/${INV}`, { ...w.get('invoices/inv1') });
  w.db.store.delete('invoices/inv1');
  w.meanwhile(`invoices/${INV}`, async () => w.put('paymentSubmissions/late', { invoice: INV, status: 'pending', amountPkr: 45000 }));
  const r = await w.call(ACCOUNTS, '/admin/posting/reverse', { invoice: INV, reason: 'wrong agent' });
  check('a payment that is handed in at that very moment still stops it', r.status === 400 && r.body.error === 'A payment on this invoice is waiting to be verified. Verify or reject it first.' && w.get('postingRows/row-one').posting.invoice === INV, JSON.stringify(r));
  w.close();
}

console.log(`\npostingsync: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
