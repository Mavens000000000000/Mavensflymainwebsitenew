/**
 * Whose line an invoice line is, and what a person may do with a row
 * when the lines do not say it (owner, 22 Dec: "visas need a manual
 * check, but I checked, they are posted"):
 *
 *  - a name or passport counts anywhere on a line, a grouped line holds
 *    as many travellers as its quantity, and a text that stands on
 *    several lines proves nothing;
 *  - the amount of a line with a quantity;
 *  - "Posted correctly" stays answered when a receipt comes in;
 *  - "back to Unposted" never voids a bill that is paid or of a closed
 *    month, and never charges a traveller twice without a word;
 *  - Apply to all fills only the travel dates that are empty.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingmanual.test.mjs
 *
 * Every name, passport and address here is made up.
 */
import { createRequire } from 'node:module';
import { ACCOUNTS, SALES, VIEWER, VISA_DESK, postingWorld } from './posting-world.mjs';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail === '' ? '' : `\n        ${typeof detail === 'string' ? detail : JSON.stringify(detail)}`}`); fail++; }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const INV = 'MF-INV-261220-0001';
const visa = (id, name, passport, amount = 45000, extra = {}) => ({ id, row: {
  service: 'visa', state: 'imported', agentId: 'AG1', agentName: 'Test Agent One',
  fields: { name, passportNumber: passport, visaType: 'Umrah', salePkr: amount },
  posting: { ref: 'MF-PST-1', invoice: INV, amountPkr: amount, by: ACCOUNTS,
    at: '2026-12-20T10:00:00.000Z' }, ...extra } });
const hotel = (id, name, amount, extra = {}) => ({ id, row: {
  service: 'hotel', state: 'imported', agentId: 'AG1', agentName: 'Test Agent One',
  fields: { name, hotel: 'Test Hotel', salePkr: amount },
  posting: { ref: 'MF-PST-2', invoice: INV, amountPkr: amount, by: ACCOUNTS,
    at: '2026-12-20T10:00:00.000Z' }, ...extra } });
const ONE = visa('row-one', 'Test Traveller One', 'ZZ0000001');
const TWO = visa('row-two', 'Test Traveller Two', 'ZZ0000002');
const THREE = visa('row-three', 'Test Traveller Three', 'ZZ0000003');
const line = (title, details = [], extra = {}) => ({ title, qty: 1, unitPkr: 45000,
  details: details.map(([l, v]) => ({ l, v })), ...extra });
const inv = (items, extra = {}) => ({ number: INV, kind: 'invoice', partyType: 'b2b',
  agentId: 'AG1', customerName: 'Test Agent One', status: 'unpaid', paidPkr: 0, items, ...extra });
const says = (rows, invoice) => sp.syncDecisions(rows, invoice).map((d) => [d.id, d.action, d.amountPkr]);
const acts = (rows, invoice) => sp.syncDecisions(rows, invoice).map((d) => d.action);

console.log('\n1. whose line it is');
{
  const grouped = inv([line('Umrah visa x 3', [['Travellers',
    'Test Traveller One ZZ0000001, Test Traveller Two ZZ0000002, Test Traveller Three ZZ0000003']],
  { qty: 3 })]);
  check('three travellers on one line of 3: 3 x 45,000 = 135,000, all stay as they are',
    same(acts([ONE, TWO, THREE], grouped), ['keep', 'keep', 'keep']) && sp.invoiceTotal(grouped) === 135000);
  check('named only in the Description of that line, or in a list of names: as well',
    same(acts([ONE, TWO, THREE], inv([line('Umrah visas', [['Description',
      'Test Traveller One, Test Traveller Two and Test Traveller Three']], { qty: 3 })])), ['keep', 'keep', 'keep'])
    && same(acts([ONE, TWO, THREE], inv([line('Umrah visas', [], { qty: 3, travellers:
      ['Test Traveller One', { name: 'Test Traveller Two' }, { passport: 'ZZ0000003' }] })])), ['keep', 'keep', 'keep'])
    && same(acts([ONE], inv([line('Umrah visa', [], { note: 'for Test Traveller One' })])), ['keep']));
  check('a stamped line of 2 is still its traveller\'s',
    same(acts([ONE], inv([line('Umrah visa — Test Traveller One', [], { qty: 2, postingRowId: 'row-one' })])), ['keep']));

  // R12, the audit's own case: one Description for a whole posting.
  const family = ['Description', 'Test Traveller One family visas'];
  const own = (name, passport, stamp) => line(`Umrah visa — ${name}`,
    [...(passport ? [['Passport number', passport]] : []), family], stamp ? { postingRowId: stamp } : {});
  for (const [what, left] of [
    ['with the stamp', own('Test Traveller Two', 'ZZ0000002', 'row-two')],
    ['with the passport only', own('Test Traveller Two', 'ZZ0000002')],
    ['with the name only', own('Test Traveller Two')]]) {
    check(`the Description of both lines names One; One is taken off: One comes back, Two stays (${what})`,
      same(says([ONE, TWO], inv([left])), [['row-one', 'unpost', 45000], ['row-two', 'keep', 45000]])
      && same(says([TWO, ONE], inv([left])), [['row-two', 'keep', 45000], ['row-one', 'unpost', 45000]]),
      says([ONE, TWO], inv([left])));
  }
  // Any other text on several lines, of a hotel posting without passports.
  const guests = [hotel('h1', 'Test Guest One', 45000), hotel('h2', 'Test Guest Two', 45000), hotel('h3', 'Test Guest Three', 45000)];
  const room = (name, extra) => line(`Test Hotel — ${name}`, [['Family', 'Test Guest One and family']], extra);
  check('a label that stands on two lines proves nothing either',
    same(acts(guests, inv([room('Test Guest Two', { postingRowId: 'h2' }), room('Test Guest Three')])),
      ['unpost', 'keep', 'keep']), acts(guests, inv([room('Test Guest Two', { postingRowId: 'h2' }), room('Test Guest Three')])));
  check('one traveller\'s visa and hotel, both with his name as a detail: each row has its own line',
    same(acts([ONE, hotel('h1', 'Test Traveller One', 45000)], inv([
      line('Umrah visa', [['Passenger name', 'Test Traveller One']], { postingRowId: 'row-one' }),
      line('Test Hotel, Makkah', [['Guest name', 'Test Traveller One']])])), ['keep', 'keep']));
  // A line that only the Description ties to somebody proves nothing
  // about the others.
  const vague = sp.syncDecisions([ONE, TWO], inv([line('Umrah visa', [family])]));
  check('a line that only its Description ties to One: One stays, and Two is left to a person, not sent back',
    same(vague.map((d) => d.action), ['keep', 'manual'])
    && same(vague[1].open, [{ title: 'Umrah visa', amountPkr: 45000 }]), vague);
  const urdu = [visa('u1', 'علی رضا', ''), visa('u2', 'سارہ خان', '')];
  check('names in Urdu are read too, and are not taken for one another',
    same(acts(urdu, inv([line('ویزا — سارہ خان', [['Description', 'گروپ ایک']]),
      line('ویزا — بلال احمد', [['Description', 'گروپ ایک']], { postingRowId: 'x' })])), ['manual', 'keep']));
  check('the nights of a hotel line are not travellers: a visa taken off is certain beside it',
    same(acts([ONE, hotel('h1', 'Test Guest One', 30000)], inv([line('Test Hotel — Test Guest One', [],
      { qty: 3, unitPkr: 10000, postingRowId: 'h1' })])), ['unpost', 'keep']));
  const d = sp.syncDecisions([ONE], null)[0];
  check('why a row is there comes with it', d.reason === 'invoice-missing' && d.action === 'manual'
    && sp.syncDecisions([ONE, TWO], inv([line('Umrah visa — Test Traveller Two', [], { postingRowId: 'row-two' }),
      line('Umrah visa — T. T. One')]))[0].reason === 'no-line-match');
}

console.log('\n2. the amount of a line with a quantity');
{
  const nights = (unit, extra = {}) => inv([line('Test Hotel — Test Guest One', [],
    { qty: 3, unitPkr: unit, postingRowId: 'h1', ...extra })]);
  const g = hotel('h1', 'Test Guest One', 30000);
  check('3 nights x 10,000: the booking of 30,000 stays 30,000', same(says([g], nights(10000)), [['h1', 'keep', 30000]]),
    says([g], nights(10000)));
  check('3 nights x 12,000: it follows to 36,000', same(says([g], nights(12000)), [['h1', 'amount', 36000]]));
  const shared = inv([line('4 rooms: Test Guest One, Test Guest Two, Test Guest Three', [], { qty: 4, unitPkr: 2500.01 })]);
  const three = ['One', 'Two', 'Three'].map((n, i) => hotel(`h${i + 1}`, `Test Guest ${n}`, 0));
  const got = sp.syncDecisions(three, shared).map((d) => d.amountPkr);
  check('three bookings on one line of 10,000.04: a third each, the last with the rounding',
    same(got, [3333.35, 3333.35, 3333.34]) && Math.abs(got.reduce((a, b) => a + b, 0) - 10000.04) < 0.001, got);
  const group = (unit) => inv([line('Umrah visa x 3: Test Traveller One and two others', [], { qty: 3, unitPkr: unit })]);
  check('one entry of a group of three visas has the price of one', same(says([ONE], group(45000)), [['row-one', 'keep', 45000]])
    && same(says([ONE], group(40000)), [['row-one', 'amount', 40000]]));
  check('a visa charged in two halves keeps its whole price', same(says([ONE], inv([line('Umrah visa — Test Traveller One',
    [], { qty: 2, unitPkr: 22500, postingRowId: 'row-one' })])), [['row-one', 'keep', 45000]]));
  check('a line without a quantity is for one', same(says([ONE], inv([{ title: 'Umrah visa — Test Traveller One',
    unitPkr: 40000, details: [] }])), [['row-one', 'amount', 40000]]));

  const w = await postingWorld();
  w.put('invoices/inv1', nights(10000));
  w.put('postingRows/h1', { ...g.row, cost: null });
  const before = w.get('postingRows/h1');
  const r = await w.call(SALES, '/admin/posting/sync-invoice', { number: INV });
  check('and the sync writes nothing on it', r.body.kept === 1 && same(w.get('postingRows/h1'), before), r.body);
  w.close();
}

/** One posted visa whose line was renamed so that nobody can tell. */
const renamed = async ({ items, extra = {}, invoice = {} } = {}) => {
  const w = await postingWorld();
  w.put('invoices/inv1', inv(items || [line('Umrah visa — Test Traveller Two', [], { postingRowId: 'row-two' }),
    line('Umrah visas, second group', [], { unitPkr: 52000 })], invoice));
  w.put('finTxns/sale1', { voucher: 'sale', refNo: INV, invoiceId: INV, amountPkr: 97000, voided: false });
  w.put('postingRows/row-one', { ...ONE.row, pricedAt: { currency: 'SAR', amount: 600, rate: 75 },
    cost: { vendorId: 'V1', vendorName: 'Test Vendor One', costPkr: 30000, bill: 'bill-one' }, ...extra });
  w.put('postingRows/row-two', TWO.row);
  w.bill('bill-one', { date: '2026-11-20T10:00:00.000Z' });
  return w;
};
const review = async (w, service = 'visa') =>
  (await w.call(ACCOUNTS, `/admin/posting/stuck-rows?service=${service}`)).body;
const resolve = (w, action, extra = {}, who = ACCOUNTS) =>
  w.call(who, '/admin/posting/manual-resolve', { id: 'row-one', action, ...extra });

console.log('\n3. "Posted correctly" stays answered when money comes in');
{
  const w = await renamed();
  let r = await review(w);
  check('the card says why he is there, on which account and invoice, and which line may be his',
    r.stuck.length === 0 && r.manual.length === 1 && r.manual[0].id === 'row-one'
    && r.manual[0].reasonCode === 'no-line-match' && r.manual[0].invoiceStatus === 'unpaid'
    && r.manual[0].reason.startsWith('Posted to Test Agent One on invoice MF-INV-261220-0001, but no line')
    && same(r.manual[0].openLines, [{ title: 'Umrah visas, second group', amountPkr: 52000 }]), r);
  check('a login that may not post cannot answer', (await resolve(w, 'confirm', {}, VISA_DESK)).status === 403
    && (await resolve(w, 'unpost', { notOnInvoice: true }, VISA_DESK)).status === 403);
  r = await resolve(w, 'confirm');
  check('confirmed: it leaves the check', r.status === 200 && r.body.agentName === 'Test Agent One'
    && (await review(w)).manual.length === 0, r.body);
  const change = (patch) => w.put('invoices/inv1', { ...w.get('invoices/inv1'), ...patch });
  let still = true;
  for (const status of ['sent', 'partial', 'paid', 'overdue']) {
    change({ status, paidPkr: status === 'paid' ? 97000 : 20000 });
    still = still && (await review(w)).manual.length === 0;
  }
  check('a receipt changes the status of the invoice, not the answer', still);
  const items = w.get('invoices/inv1').items;
  for (const [what, other] of [['its price', { unitPkr: 50000 }], ['its quantity', { qty: 2 }],
    ['its title', { title: 'Umrah visas, third group' }],
    ['a name on it', { details: [{ l: 'Passenger name', v: 'Test Traveller Nine' }] }],
    ['a name listed on it', { travellers: ['Test Traveller Nine'] }]]) {
    change({ items: [items[0], { ...items[1], ...other }] });
    check(`when ${what} changes it is asked again`, (await review(w)).manual.length === 1);
  }
  change({ items: [{ ...items[0], details: [{ l: 'Travel date', v: '2027-01-10' }] }, items[1]] });
  check('a date on a line is no reason to ask again', (await review(w)).manual.length === 0);

  // Confirmed between 04:03 and this release: the status stood in front.
  const old = 'unpaid~Umrah visa — Test Traveller Two|1|45000~Umrah visas, second group|1|52000';
  const row = w.get('postingRows/row-one');
  w.put('postingRows/row-one', { ...row, posting: { ...row.posting,
    manualConfirmed: { ...row.posting.manualConfirmed, fingerprint: old } } });
  change({ items, status: 'paid' });
  check('one confirmed in the first form stays confirmed as well', (await review(w)).manual.length === 0);
  change({ items: [items[0], { ...items[1], unitPkr: 50000 }] });
  check('until a line changes', (await review(w)).manual.length === 1);
  w.close();
}
{
  let w = await renamed({ items: [line('Umrah visa — Test Traveller Two', [], { postingRowId: 'row-two' })] });
  let r = await resolve(w, 'confirm');
  check('nobody can be confirmed on an invoice whose every line is another\'s', r.status === 400
    && r.body.error.includes('Test Traveller One is not on it') && !w.get('postingRows/row-one').posting.manualConfirmed, r.body);
  w.close();
  w = await renamed({ invoice: { status: 'cancelled' } });
  r = await resolve(w, 'confirm');
  check('nor on a cancelled one', r.status === 400 && r.body.error.includes('is cancelled'), r.body);
  w.close();
}

console.log('\n4. "Wrong — back to Unposted"');
for (const [what, setup, words] of [
  ['paid', (w) => w.payment('pay-one', 'bill-one', { refNo: 'MF-PV-261125-0001' }),
    'Vendor bill bill-one is paid (MF-PV-261125-0001, PKR 30,000)'],
  ['paid, the payment waiting for approval', (w) => w.payment('pay-one', 'bill-one', { refNo: 'MF-PV-261125-0001', approved: false }),
    'Vendor bill bill-one is paid (MF-PV-261125-0001, PKR 30,000)'],
  ['of a closed month', (w) => w.closeNovember(), 'Vendor bill bill-one is dated in November 2026, which is closed']]) {
  const w = await renamed();
  setup(w);
  const before = [w.get('postingRows/row-one'), w.get('finTxns/bill-one')];
  w.updates.length = 0;
  const r = await resolve(w, 'unpost', { notOnInvoice: true });
  check(`a bill ${what} holds the row: the same words, and nothing is written`, r.status === 400
    && r.body.error === `${words}. Nothing was changed: Accounts decides what happens to that vendor bill first.`
    && same([w.get('postingRows/row-one'), w.get('finTxns/bill-one')], before) && w.updates.length === 0, r.body);
  w.close();
}
{
  const w = await renamed();
  const books = [w.get('invoices/inv1'), w.get('finTxns/sale1')];
  let r = await resolve(w, 'unpost');
  check('while a line nobody else is matched to stands there, he must be said not to be on it', r.status === 400
    && r.body.error === 'Say that Test Traveller One is not on MF-INV-261220-0001 any more, or change the account in the entry.'
    && same(r.body.openLines, [{ title: 'Umrah visas, second group', amountPkr: 52000 }])
    && w.get('postingRows/row-one').posting && w.get('finTxns/bill-one').voided === false, r.body);
  r = await resolve(w, 'unpost', { notOnInvoice: true });
  const row = w.get('postingRows/row-one');
  check('said so: Unposted, account cleared, his amount and his price in riyals kept', r.status === 200
    && row.posting === null && row.agentId === '' && row.fields.salePkr === 45000
    && same(row.pricedAt, { currency: 'SAR', amount: 600, rate: 75 }), row);
  check('the history says who said it', row.reversals[0].reason.includes('back to Unposted')
    && row.reversals[0].reason.includes('Test Accounts said that Test Traveller One is not on MF-INV-261220-0001 any more.')
    && row.reversals[0].reason.endsWith(' Vendor bill bill-one voided.'), row.reversals[0].reason);
  check('only his vendor bill is voided; the invoice and its sale are as they were',
    w.get('finTxns/bill-one').voided === true && same([w.get('invoices/inv1'), w.get('finTxns/sale1')], books));
  w.close();
}
{
  // Nothing on the invoice can charge him: no question.
  for (const [what, options] of [
    ['every line is another traveller\'s', { items: [line('Umrah visa — Test Traveller Two', [], { postingRowId: 'row-two' })] }],
    ['the invoice is cancelled', { invoice: { status: 'cancelled' } }]]) {
    const w = await renamed(options);
    const r = await resolve(w, 'unpost');
    check(`no question when ${what}`, r.status === 200 && w.get('postingRows/row-one').posting === null, r.body);
    w.close();
  }
  let w = await renamed();
  w.db.store.delete('invoices/inv1');
  let r = await resolve(w, 'unpost');
  check('nor when the invoice is gone', r.status === 200 && w.get('postingRows/row-one').posting === null
    && w.get('finTxns/bill-one').voided === true, r.body);
  w.close();

  // The list was read before the line got its name back.
  w = await renamed({ items: [line('Umrah visa — Test Traveller One', [['Passport number', 'ZZ0000001']])] });
  r = await resolve(w, 'unpost', { notOnInvoice: true });
  check('he stands on the invoice after all: not sent back, whatever was said', r.status === 400
    && r.body.error.startsWith('Test Traveller One is on MF-INV-261220-0001. Open the entry and change the account')
    && w.get('postingRows/row-one').posting && w.get('finTxns/bill-one').voided === false, r.body);
  w.close();

  // Bills that do not stand any more.
  w = await renamed();
  w.bill('bill-one', { voided: true, voidReason: 'Voided by hand' });
  await resolve(w, 'unpost', { notOnInvoice: true });
  check('a bill voided before keeps its own reason', w.get('finTxns/bill-one').voidReason === 'Voided by hand'
    && w.get('postingRows/row-one').posting === null);
  w.close();
  w = await renamed();
  w.reversal('bill-one');
  w.payment('pay-one', 'bill-one');
  r = await resolve(w, 'unpost', { notOnInvoice: true });
  check('a bill taken out by its -REV entry is left alone and holds nothing', r.status === 200
    && w.get('finTxns/bill-one').voided === false && w.get('postingRows/row-one').posting === null, r.body);
  w.close();
}

console.log('\n5. the account an entry stands on');
{
  const w = await renamed({ extra: { customer: 'Test Walk-in Person',
    posting: { ...ONE.row.posting, via: 'invoice', account: 'customer', prevAgentId: 'AG1', prevAgentName: 'Test Agent One' } },
  invoice: { partyType: 'b2c', agentId: '', customerName: 'Test Walk-in Person' } });
  const listed = (await w.call(ACCOUNTS, '/admin/posting/rows?service=visa')).body.rows.find((x) => x.id === 'row-one');
  check('picked into a customer\'s invoice: the customer, not the agent the visa had before',
    listed.agentName === 'Test Walk-in Person (customer)' && listed.agentId === '', [listed.agentId, listed.agentName]);
  check('in the manual check too', (await review(w)).manual[0].agentName === 'Test Walk-in Person (customer)');
  await resolve(w, 'unpost', { notOnInvoice: true });
  check('and taken off it he has his old agent again', w.get('postingRows/row-one').agentId === 'AG1');
  w.close();
}

console.log('\n6. a correction of a line with a quantity');
{
  const w = await postingWorld();
  w.put(`invoices/${INV}`, inv([line('Test Hotel — Test Guest One', [], { qty: 3, unitPkr: 10000, postingRowId: 'h1' })]));
  w.put(`finTxns/sale_${INV}`, { voucher: 'sale', refNo: INV, invoiceId: INV, amountPkr: 30000, voided: false });
  w.put('postingRows/h1', { ...hotel('h1', 'Test Guest One', 30000).row, cost: null });
  let r = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'h1', fields: { name: 'Test Guest Nine' } });
  let l = w.get(`invoices/${INV}`).items[0];
  check('a new name leaves "3 x 10,000" and the total as they are', r.status === 200 && l.title.endsWith('Test Guest Nine')
    && l.qty === 3 && l.unitPkr === 10000 && w.get(`finTxns/sale_${INV}`).amountPkr === 30000
    && w.get('postingRows/h1').posting.amountPkr === 30000, [r.body, l]);
  r = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'h1', fields: { salePkr: '33000' } });
  l = w.get(`invoices/${INV}`).items[0];
  check('a new rate is the rate of the whole line', r.status === 200 && l.qty === 1 && l.unitPkr === 33000
    && w.get(`finTxns/sale_${INV}`).amountPkr === 33000 && w.get('postingRows/h1').posting.amountPkr === 33000, [r.body, l]);
  w.put(`invoices/${INV}`, inv([line('Umrah visa — Test Traveller One', [], { qty: 2, postingRowId: 'row-one' })]));
  w.put('postingRows/row-one', { ...ONE.row, cost: null });
  const before = w.get(`invoices/${INV}`);
  r = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'row-one', fields: { name: 'Test Traveller Nine' } });
  check('a line that charges for a second traveller is not cut to one', r.status === 400
    && r.body.error.includes('is for 2 at PKR 45000 each, more than this entry alone')
    && same(w.get(`invoices/${INV}`), before), r.body);
  w.close();
}

console.log('\n7. Apply to all: only the dates that are empty');
{
  const w = await postingWorld();
  const put = (id, fields = {}, extra = {}) => w.put(`postingRows/${id}`, { ...ONE.row,
    fields: { ...ONE.row.fields, name: `Test Traveller ${id}`, ...fields }, ...extra });
  put('none');
  put('half', { travelDate: '2027-01-08' });
  put('late', { travelDate: '2027-02-20' });
  put('both', {}, { travel: { departure: '2027-01-01', return: '2027-01-09' } });
  put('back', {}, { travel: { departure: '2026-12-01', returned: { actual: '2026-12-10' } } });
  put('free', {}, { posting: null });
  w.put('postingRows/room', hotel('room', 'Test Guest One', 30000).row);
  const all = (body, who = VISA_DESK) => w.call(who, '/admin/visa-travel', { op: 'dates',
    departure: '2027-01-10', return: '2027-01-25', ...body });
  const ids = ['none', 'half', 'late', 'both', 'back', 'free', 'room', 'nobody'];
  w.updates.length = 0;
  const r = await all({ ids });
  const dates = (id) => { const x = w.get(`postingRows/${id}`);
    return [x.fields.travelDate || '', x.fields.returnDate || '', (x.travel || {}).departure || '', (x.travel || {}).return || '']; };
  check('the empty ones are filled, in both places', r.status === 200 && same(r.body.saved.map((x) => x.id), ['none', 'half'])
    && same(dates('none'), ['2027-01-10', '2027-01-25', '2027-01-10', '2027-01-25']), [r.body, dates('none')]);
  check('a date that is there stays, and only the missing one is filled',
    same(dates('half'), ['2027-01-08', '2027-01-25', '2027-01-08', '2027-01-25']), dates('half'));
  check('dates given meanwhile stay, and so does a passenger who is back',
    same(r.body.kept.map((x) => [x.id, x.departure, x.return]), [['both', '2027-01-01', '2027-01-09'], ['back', '2026-12-01', '']])
    && same(dates('both'), ['', '', '2027-01-01', '2027-01-09']), r.body.kept);
  check('one whose own departure would come after the return is left, and named with the reason',
    r.body.failed[0].id === 'late' && r.body.failed[0].name === 'Test Traveller late'
    && r.body.failed[0].reason === 'The departure date 20 Feb 2027 is there already. The return date cannot be before the departure date.'
    && same(dates('late'), ['2027-02-20', '', '', '']), r.body.failed);
  check('what is not a posted visa is not touched', same(r.body.failed.slice(1).map((x) => x.id), ['free', 'room', 'nobody'])
    && w.updates.length === 2, w.updates);
  const again = await all({ ids: ['none', 'half'] });
  check('pressed again, nothing changes and nothing is written', again.body.saved.length === 0
    && again.body.kept.length === 2 && w.updates.length === 2);
  check('the history has one line for it', w.get('postingRows/none').travel.history.length === 1
    && w.get('postingRows/none').travel.history[0].text === 'Travel dates entered: 10 Jan 2027 to 25 Jan 2027');
  check('Accounts may, a login that may not change dates may not',
    (await all({ ids: ['none'] }, ACCOUNTS)).status === 200 && (await all({ ids: ['none'] }, VIEWER)).status === 403);
  check('both dates are needed, in the right order, for some visas and not for too many',
    same(await Promise.all([[{ ids: ['none'], return: '' }], [{ ids: ['none'], return: '2027-01-01' }], [{ ids: [] }],
      [{ ids: Array.from({ length: 201 }, (_, i) => `x${i}`) }]].map(async ([b]) => (await all(b)).status)), [400, 400, 400, 400]));
  const many = Array.from({ length: 150 }, (_, i) => `m${i}`);
  many.forEach((id) => put(id));
  check('a hundred and fifty on one invoice in one request', (await all({ ids: many })).body.saved.length === 150
    && same(dates('m149'), ['2027-01-10', '2027-01-25', '2027-01-10', '2027-01-25']));
  w.close();
}

console.log(`\npostingmanual: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
