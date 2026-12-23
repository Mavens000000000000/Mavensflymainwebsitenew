/**
 * What a person may do with a posted row when its invoice does not say
 * which line is its own (owner, 22 Dec: "visas need a manual check, but I
 * checked, they are posted"):
 *
 *  - "Posted correctly" stays answered when a receipt comes in, and two
 *    travellers are never both confirmed on one line for one;
 *  - "back to Unposted" never voids a bill that is paid or of a closed
 *    month, and never charges a traveller twice without a word;
 *  - "This line is his" stamps the line, and is remembered;
 *  - nothing said about one invoice is carried over to another;
 *  - the entry window finds a line as the invoice sync does;
 *  - Apply to all fills only the travel dates that are empty.
 *
 * Whose line a line is, is in postinglines.test.mjs.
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
const near = (line, title, amountPkr, extra = {}) => ({ line, title, amountPkr, single: true, named: false, ...extra });

console.log('\n1. the sync and a line of several nights');
{
  const w = await postingWorld();
  w.put('invoices/inv1', inv([line('Test Hotel — Test Guest One', [], { qty: 3, unitPkr: 10000, postingRowId: 'h1' })]));
  w.put('postingRows/h1', { ...hotel('h1', 'Test Guest One', 30000).row, cost: null });
  const before = w.get('postingRows/h1');
  const r = await w.call(SALES, '/admin/posting/sync-invoice', { number: INV });
  check('3 nights x 10,000: the booking of 30,000 stays 30,000, and nothing is written', r.body.kept === 1
    && same(w.get('postingRows/h1'), before) && w.updates.length === 0, r.body);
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

console.log('\n2. "Posted correctly" stays answered when money comes in');
{
  const w = await renamed();
  let r = await review(w);
  check('the card says why he is there, on which account and invoice, and which line may be his',
    r.stuck.length === 0 && r.manual.length === 1 && r.manual[0].id === 'row-one'
    && r.manual[0].reasonCode === 'no-line-match' && r.manual[0].invoiceStatus === 'unpaid'
    && r.manual[0].reason.startsWith('Posted to Test Agent One on invoice MF-INV-261220-0001, but no line')
    && same(r.manual[0].openLines, [near(1, 'Umrah visas, second group', 52000)]), r);
  check('and which vendor bill goes with him, of whom and how much', same([r.manual[0].bill, r.manual[0].billPkr,
    r.manual[0].vendorName, r.manual[0].billHold], ['bill-one', 30000, 'Test Vendor One', '']), r.manual[0]);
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
  change({ items, agentId: 'AG2', customerName: 'Test Agent Two' });
  check('the invoice moved to another agent is', (await review(w)).manual.length === 1);
  change({ agentId: 'AG1', customerName: 'Test Agent One' });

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

  // Two of them, and one line left for one.
  w = await renamed();
  w.put('postingRows/row-three', { ...THREE.row, cost: null });
  const three = (action) => w.call(ACCOUNTS, '/admin/posting/manual-resolve', { id: 'row-three', action });
  check('two travellers and one line left: the first is confirmed', (await resolve(w, 'confirm')).status === 200
    && (await review(w)).manual.length === 1);
  r = await three('confirm');
  check('the second is not: the line is for one', r.status === 400 && r.body.error === 'Another entry was confirmed as posted on the only '
    + 'line left on MF-INV-261220-0001, so Test Traveller Three cannot be on it too. Put the entry back to Unposted, or add his line '
    + 'to the invoice. Nothing was changed.' && !w.get('postingRows/row-three').posting.manualConfirmed, r.body);
  const now = w.get('invoices/inv1');
  w.put('invoices/inv1', { ...now, items: [now.items[0], { ...now.items[1], qty: 2 }] });
  check('on a line of two both are', (await resolve(w, 'confirm')).status === 200 && (await three('confirm')).status === 200
    && (await review(w)).manual.length === 0);
  w.close();
}

console.log('\n3. "Wrong — back to Unposted"');
for (const [what, setup, words] of [
  ['paid', (w) => w.payment('pay-one', 'bill-one', { refNo: 'MF-PV-261125-0001' }),
    'Vendor bill bill-one is paid (MF-PV-261125-0001, PKR 30,000)'],
  ['paid, the payment waiting for approval', (w) => w.payment('pay-one', 'bill-one', { refNo: 'MF-PV-261125-0001', approved: false }),
    'Vendor bill bill-one is paid (MF-PV-261125-0001, PKR 30,000)'],
  ['of a closed month', (w) => w.closeNovember(), 'Vendor bill bill-one is dated in November 2026, which is closed']]) {
  const w = await renamed();
  setup(w);
  check(`a bill ${what}: the card says so before anybody presses`, (await review(w)).manual[0].billHold === words);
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
    && same(r.body.openLines, [near(1, 'Umrah visas, second group', 52000)])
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
    && r.body.error === 'Test Traveller One is on MF-INV-261220-0001: "Umrah visa — Test Traveller One", PKR 45,000. Open the entry and '
      + 'change the account, or take the line off the invoice. Nothing was changed.'
    && w.get('postingRows/row-one').posting && w.get('finTxns/bill-one').voided === false, r.body);
  w.close();
  w = await renamed({ items: [line('Umrah visa — Test Traveller One', [], { qty: 0 })] });
  r = await resolve(w, 'unpost', { notOnInvoice: true });
  check('nor while his own line waits for a price', r.status === 400 && r.body.error.startsWith('Test Traveller One is on MF-INV-261220-0001: ')
    && w.get('finTxns/bill-one').voided === false, r.body);
  w.close();

  // Two lines carry his name: a person must say that neither is his.
  w = await renamed({ items: [line('Umrah visa for Test Traveller One'), line('Second visa for Test Traveller One')] });
  const two = (await review(w)).manual[0];
  check('two lines carry his name: the card says so and lists both', two.reasonCode === 'named-not-certain'
    && two.reason.includes('More than one line there carries this traveller\'s name or passport')
    && same(two.openLines, [near(0, 'Umrah visa for Test Traveller One', 45000, { named: true }),
      near(1, 'Second visa for Test Traveller One', 45000, { named: true })]), two);
  check('not sent back without a word', (await resolve(w, 'unpost')).status === 400
    && (await resolve(w, 'unpost', { notOnInvoice: true })).status === 200);
  w.close();

  // The row was posted again on another invoice while the card was open.
  w = await renamed();
  w.put('invoices/inv2', inv([line('Umrah visa — Test Traveller One', [], { postingRowId: 'row-one' })],
    { number: 'MF-INV-261220-0002', agentId: 'AG2', customerName: 'Test Agent Two' }));
  w.put('postingRows/row-one', { ...w.get('postingRows/row-one'), agentId: 'AG2', agentName: 'Test Agent Two',
    posting: { ...ONE.row.posting, invoice: 'MF-INV-261220-0002' } });
  w.updates.length = 0;
  for (const action of ['confirm', 'unpost', 'line']) {
    r = await resolve(w, action, { invoice: INV, notOnInvoice: true, line: near(1, 'Umrah visas, second group', 52000) });
    check(`an old list, "${action}": the row is on another invoice now, and nothing is written`, r.status === 400
      && r.body.error === 'Test Traveller One is on MF-INV-261220-0002 now, not on MF-INV-261220-0001. Nothing was changed. Look at '
        + 'the list again.' && w.updates.length === 0, r.body);
  }
  w.close();
  w = await renamed();
  check('the invoice the card shows is the one: it goes on', (await resolve(w, 'unpost', { invoice: INV, notOnInvoice: true })).status === 200);
  w.close();
  w = await renamed();
  await resolve(w, 'confirm');
  r = await resolve(w, 'unpost', { invoice: INV, notOnInvoice: true });
  check('confirmed by somebody meanwhile: an old list does not undo it', r.status === 400 && r.body.error === 'Test Traveller One was '
    + 'confirmed as posted correctly on MF-INV-261220-0001 by Test Accounts. Nothing was changed. Look at the list again.'
    && w.get('postingRows/row-one').posting, r.body);
  w.close();

  // Bills that do not stand any more.
  w = await renamed();
  w.bill('bill-one', { voided: true, voidReason: 'Voided by hand' });
  await resolve(w, 'unpost', { notOnInvoice: true });
  check('a bill voided before keeps its own reason', w.get('finTxns/bill-one').voidReason === 'Voided by hand'
    && w.get('postingRows/row-one').posting === null);
  w.close();
  w = await renamed();
  w.bill('bill-one', { voided: true, voidedBy: 'desk@example.test' });
  await resolve(w, 'unpost', { notOnInvoice: true });
  check('one voided without a reason gets this one: it is not offered for un-voiding any more',
    w.get('finTxns/bill-one').voidReason === w.get('postingRows/row-one').reversals[0].reason
    && String(w.get('finTxns/bill-one').voidReason).startsWith('Sorted out by Test Accounts in the manual-check card')
    && w.get('finTxns/bill-one').voidedBy === 'desk@example.test', w.get('finTxns/bill-one'));
  w.close();
  w = await renamed();
  w.reversal('bill-one');
  w.payment('pay-one', 'bill-one');
  r = await resolve(w, 'unpost', { notOnInvoice: true });
  check('a bill taken out by its -REV entry is left alone and holds nothing', r.status === 200
    && w.get('finTxns/bill-one').voided === false && w.get('postingRows/row-one').posting === null, r.body);
  w.close();
}

console.log('\n4. "This line is his"');
{
  const w = await renamed();
  const his = near(1, 'Umrah visas, second group', 52000);
  const sale = w.get('finTxns/sale1');
  const say = (extra, who) => resolve(w, 'line', { invoice: INV, line: his, ...extra }, who);
  check('a login that may not post cannot say it', (await say({}, VISA_DESK)).status === 403);
  for (const [what, line2] of [['another title', { ...his, title: 'Umrah visas, first group' }], ['another price', { ...his, amountPkr: 50000 }],
    ['another traveller\'s line', near(0, 'Umrah visa — Test Traveller Two', 45000)], ['no line at all', null]]) {
    const r = await say({ line: line2 });
    check(`the invoice has ${what} there now: refused`, r.status === 400 && r.body.error === 'That line of MF-INV-261220-0001 has changed, or it '
      + 'is another traveller\'s. Nothing was changed. Look at the list again.' && w.updates.length === 0, r.body);
  }
  let r = await say();
  let items = w.get('invoices/inv1').items, row = w.get('postingRows/row-one');
  check('said: the line is stamped, nothing else on the invoice changes', r.status === 200 && r.body.line === 'Umrah visas, second group'
    && items[1].postingRowId === 'row-one' && items[1].title === 'Umrah visas, second group' && items[1].unitPkr === 52000
    && items[0].postingRowId === 'row-two' && same(w.get('finTxns/sale1'), sale), [r.body, items]);
  check('his amount follows the line, as after every save of the invoice', r.body.amountPkr === 52000 && r.body.wasPkr === 45000
    && row.posting.amountPkr === 52000 && row.fields.salePkr === 52000 && row.pricedAt === null, row);
  check('the history says who said it, and what followed', row.edits.at(-1).reason === 'Test Accounts said in the manual-check card that '
    + '"Umrah visas, second group" on invoice MF-INV-261220-0001 is Test Traveller One\'s line. The selling amount follows it: PKR 52,000 '
    + 'instead of PKR 45,000.' && same(row.edits.at(-1).changed, ['Invoice line', 'Sale amount (PKR)']), row.edits.at(-1));
  check('he leaves the check, and his vendor bill stands', (await review(w)).manual.length === 0 && w.get('finTxns/bill-one').voided === false);
  // The console writes the lines back without the stamp.
  w.put('invoices/inv1', { ...w.get('invoices/inv1'), items: items.map(({ postingRowId, ...i }) => i) });
  r = await w.call(SALES, '/admin/posting/sync-invoice', { number: INV });
  check('it is remembered when the invoice is saved in Invoices & Receipts', same([r.body.manual, r.body.unposted, r.body.kept], [[], [], 2])
    && (await review(w)).manual.length === 0, r.body);
  // Now the entry can be corrected: the account, which is why it came.
  // (An invoice of the Posting Center is filed under its number; a line
  // whose own vendor bill stands does not move alone: postingedit.)
  w.put(`invoices/${INV}`, w.get('invoices/inv1'));
  w.db.store.delete('invoices/inv1');
  w.put('postingRows/row-one', { ...w.get('postingRows/row-one'), cost: null });
  r = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'row-one', agentId: 'AG2', reason: 'Wrong agent', fields: {} });
  items = w.get(`invoices/${INV}`).items; row = w.get('postingRows/row-one');
  check('and the account can be changed: his line goes to an invoice of the right agent, as it is written', r.status === 200 && items.length === 1
    && items[0].title === 'Umrah visa — Test Traveller Two' && row.agentId === 'AG2' && row.posting.amountPkr === 52000
    && same(w.get(`invoices/${r.body.invoice}`).items.map((i) => [i.title, i.unitPkr, i.postingRowId]), [['Umrah visas, second group', 52000, 'row-one']]),
  [r.body, items, row]);
  w.close();
}
{
  let w = await renamed({ items: [line('Umrah visa — Test Traveller Two', [], { postingRowId: 'row-two' }), line('Umrah visas, second group', [], { qty: 3 })] });
  const group = near(1, 'Umrah visas, second group', 135000, { single: false });
  check('a line for three is not one traveller\'s, and the card knows', same((await review(w)).manual[0].openLines, [group]));
  let r = await resolve(w, 'line', { invoice: INV, line: group });
  check('it cannot be said to be his', r.status === 400 && r.body.error === '"Umrah visas, second group" is not a line for one entry. If Test '
    + 'Traveller One is on it, press "Posted correctly" instead. Nothing was changed.' && w.updates.length === 0, r.body);
  w.close();
  w = await renamed({ items: [line('Umrah visa — Test Traveller One', [], { postingRowId: 'row-one' }), line('Umrah visas, second group')] });
  r = await resolve(w, 'line', { invoice: INV, line: near(1, 'Umrah visas, second group', 45000) });
  check('nor when he has his own line already', r.status === 400 && r.body.error === 'Test Traveller One has his line on MF-INV-261220-0001 '
    + 'already: "Umrah visa — Test Traveller One". Nothing was changed. Look at the list again.' && w.updates.length === 0, r.body);
  w.close();
  for (const [what, setup, words] of [['cancelled', (x) => x.put('invoices/inv1', { ...x.get('invoices/inv1'), status: 'cancelled' }), 'is cancelled'],
    ['gone', (x) => x.db.store.delete('invoices/inv1'), 'was not found']]) {
    w = await renamed();
    setup(w);
    r = await resolve(w, 'line', { invoice: INV, line: near(1, 'Umrah visas, second group', 52000) });
    check(`nor when the invoice is ${what}`, r.status === 400 && r.body.error === `Invoice MF-INV-261220-0001 ${words}. Nothing was changed.`, r.body);
    w.close();
  }
  // Two of one name, one line of that name left.
  w = await renamed({ items: [line('Umrah visa — Test Traveller Same')] });
  const twin = (id, passport) => w.put(`postingRows/${id}`, { ...visa(id, 'Test Traveller Same', passport).row, cost: null });
  twin('row-one', 'ZZ0000011');
  twin('row-two', 'ZZ0000012');
  const same0 = near(0, 'Umrah visa — Test Traveller Same', 45000, { named: true });
  check('two of one name and one line left: both wait, and both show it', same((await review(w)).manual.map((m) => m.openLines), [[same0], [same0]]));
  r = await resolve(w, 'line', { invoice: INV, line: same0 });
  const other = (await review(w)).manual;
  check('it is said to be the first one\'s: the other has no line any more', r.status === 200 && same(other.map((m) => [m.id, m.openLines]), [['row-two', []]])
    && other[0].reason.endsWith('One line there carries this traveller\'s name or passport ("Umrah visa — Test Traveller Same", PKR 45,000), '
      + 'but it is another entry\'s.'), other);
  r = await w.call(ACCOUNTS, '/admin/posting/manual-resolve', { id: 'row-two', invoice: INV, action: 'unpost' });
  check('and goes back to Unposted without a further question', r.status === 200 && w.get('postingRows/row-two').posting === null
    && w.get('postingRows/row-one').posting.invoice === INV, r.body);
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
  const more = 'This entry\'s line on MF-INV-261220-0001 ("Umrah visa — Test Traveller One", 2 at PKR 45,000) charges for more than this '
    + 'entry. Change it on the invoice. Nothing was saved.';
  for (const fields of [{ name: 'Test Traveller Nine' }, { salePkr: '46000' }]) {
    r = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'row-one', fields });
    check(`a line that charges for a second traveller is not cut to one (${Object.keys(fields)[0]})`, r.status === 400
      && r.body.error === more && same(w.get(`invoices/${INV}`), before), r.body);
  }
  w.close();
}

console.log('\n7. the entry window finds a line as the sync does');
{
  /** The invoice after a save in Invoices & Receipts: no stamps, and his title typed over. */
  const typed = async (items, rows = [ONE, TWO]) => {
    const w = await postingWorld();
    w.put(`invoices/${INV}`, inv(items));
    w.put(`finTxns/sale_${INV}`, { voucher: 'sale', refNo: INV, invoiceId: INV, amountPkr: 90000, voided: false });
    for (const x of rows) w.put(`postingRows/${x.id}`, { ...x.row, cost: null });
    return w;
  };
  const edit = (w, body) => w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'row-one', ...body });
  const over = line('Umrah visa, 30 days — Test Traveller One', [['Passport number', 'ZZ0000001'], ['Remark', 'urgent']]);
  const two = line('Umrah visa — Test Traveller Two', [['Passport number', 'ZZ0000002']]);
  let w = await typed([over, two]);
  let r = await edit(w, { agentId: 'AG2' });
  check('only the account changed: his line moves as it is written on the invoice', r.status === 200
    && same(w.get(`invoices/${INV}`).items, [two]) && same(w.get(`invoices/${r.body.invoice}`).items, [{ ...over, postingRowId: 'row-one' }]),
  [r.body, w.get(`invoices/${r.body.invoice}`)]);
  w.close();
  w = await typed([over, two]);
  r = await edit(w, { fields: { salePkr: '47000' } });
  let items = w.get(`invoices/${INV}`).items;
  check('a new rate: his line, and only his', r.status === 200 && items[0].unitPkr === 47000 && items[0].postingRowId === 'row-one'
    && same(items[1], two) && w.get(`finTxns/sale_${INV}`).amountPkr === 92000, [r.body, items]);
  w.close();

  // Two of one name, posted at one price: the passport on the line says whose it is.
  const twins = [visa('row-two', 'Test Traveller Same', 'ZZ0000012'), visa('row-one', 'Test Traveller Same', 'ZZ0000011')];
  w = await typed(twins.map((x) => line('Umrah visa — Test Traveller Same', [['Passport number', x.row.fields.passportNumber]])), twins);
  r = await edit(w, { fields: { salePkr: '47000' } });
  items = w.get(`invoices/${INV}`).items;
  check('of two of one name the right line is corrected', r.status === 200 && same(items.map((i) => i.unitPkr), [45000, 47000]), items);
  w.close();
  w = await typed([line('Umrah visa — Test Traveller Same', [['Passport number', 'ZZ0000012']])], twins);
  r = await edit(w, { fields: { salePkr: '47000' } });
  check('taken off the invoice, he does not write over the line of the other one of his name', r.status === 400
    && r.body.error.startsWith('This entry\'s line was not found on invoice MF-INV-261220-0001. ')
    && w.updates.length === 0, r.body);
  w.close();

  w = await typed([line('Umrah visas', [['Traveller 1', 'Test Traveller One, Passport ZZ0000001'], ['Traveller 2', 'Test Traveller Two, Passport ZZ0000002']],
    { unitPkr: 90000 })]);
  r = await edit(w, { agentId: 'AG2' });
  check('a line he shares is not taken along or cut', r.status === 400 && r.body.error === 'This entry\'s line on MF-INV-261220-0001 ("Umrah visas", '
    + 'PKR 90,000) charges for more than this entry. Change it on the invoice. Nothing was saved.' && w.updates.length === 0, r.body);
  w.close();

  w = await typed([line('Umrah visa — Test Traveller One', [], { unitPkr: 50000, postingRowId: 'row-one' }), two]);
  r = await edit(w, { fields: { name: 'Test Traveller Nine' } });
  check('the invoice charges another amount than the entry has: a new name does not change that amount in silence', r.status === 400
    && r.body.error === 'This entry\'s line on MF-INV-261220-0001 charges PKR 50,000, but the entry has PKR 45,000. Write the right rate '
      + 'here, or save the invoice once more so that the entry follows it. Nothing was saved.' && w.updates.length === 0, r.body);
  r = await edit(w, { fields: { salePkr: '50000' } });
  check('with the right rate written it is saved', r.status === 200 && w.get(`invoices/${INV}`).items[0].unitPkr === 50000
    && w.get('postingRows/row-one').posting.amountPkr === 50000, r.body);
  w.close();

  w = await typed([line('Umrah visas, second group'), two]);
  r = await edit(w, { agentId: 'AG2' });
  check('a line nobody can tell: the message says where to say which is his', r.status === 400 && r.body.error === 'This entry\'s line was not found '
    + 'on invoice MF-INV-261220-0001. If it has another name there, open Review in the Posting Center and say which line is his. Nothing was changed.', r.body);
  // Confirmed there, he is not in Review any more: the invoice itself is the way.
  await w.call(ACCOUNTS, '/admin/posting/manual-resolve', { id: 'row-one', action: 'confirm' });
  w.updates.length = 0;
  r = await edit(w, { agentId: 'AG2' });
  check('one confirmed as posted: his name has to be written on his line first', r.status === 400 && r.body.error === 'This entry\'s line was '
    + 'not found on invoice MF-INV-261220-0001. Write the traveller\'s name on his line in Invoices & Receipts first. Nothing was changed.'
    && w.updates.length === 0, r.body);
  const now = w.get(`invoices/${INV}`);
  w.put(`invoices/${INV}`, { ...now, items: [{ ...now.items[0], title: 'Umrah visa for Test Traveller One' }, now.items[1]] });
  check('with his name on it the entry can be corrected', (await edit(w, { agentId: 'AG2' })).status === 200
    && w.get('postingRows/row-one').agentId === 'AG2');
  w.close();
  w = await typed([two]);
  r = await edit(w, { agentId: 'AG2' });
  check('one who is off the invoice: put back and posted again, not corrected', r.status === 400 && r.body.error === 'This entry is not on invoice '
    + 'MF-INV-261220-0001 any more. Put it back to Unposted in Review and post it again. Nothing was changed.' && w.updates.length === 0, r.body);
  w.close();
}

console.log('\n8. Apply to all: only the dates that are empty');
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
