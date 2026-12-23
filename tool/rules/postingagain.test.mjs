/**
 * An entry that came back Unposted is posted again: the next invoice
 * says what the old one said. Two facts used to live on the old invoice
 * alone and were gone with it (audit of the live change of 22 December):
 * the price in another currency behind the selling rate ("Priced at:
 * SAR 600 at ROE 75"), and the Description written at posting. Both now
 * stay with the entry, through every door it can come back by, and the
 * entry's window can change them before it posts again.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingagain.test.mjs
 *
 * Every name, passport and address here is made up.
 */
import { createRequire } from 'node:module';
import { ACCOUNTS, SALES, VISA_DESK, postingWorld } from './posting-world.mjs';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const SAR = { currency: 'SAR', amount: 600, rate: 75 };
const WORDS = 'Group of twelve, December';
const visa = (name, passport, extra = {}) => ({ service: 'visa', state: 'imported',
  key: passport.toLowerCase(), agentId: '', agentName: '', posting: null,
  fields: { name, passportNumber: passport, visaType: 'Umrah', gender: '',
    travelDate: '', returnDate: '', agent: '', salePkr: 45000 }, ...extra });

/** Two visas, posted together to agent one at SAR 600, with a Description. */
async function posted({ kept = true, ids = ['one', 'two'] } = {}) {
  const w = await postingWorld();
  w.put('postingRows/one', visa('Test Traveller One', 'ZZ0000001'));
  w.put('postingRows/two', visa('Test Traveller Two', 'ZZ0000002'));
  const r = await w.call(ACCOUNTS, '/admin/posting/post', { ids, agentId: 'AG1',
    rates: Object.fromEntries(ids.map((i) => [i, 45000])), description: WORDS,
    fx: { rates: Object.fromEntries(ids.map((i) => [i, { currency: 'SAR', amount: '600', rate: '75' }])) } });
  if (r.status !== 200 || r.body.postings.length !== 1) throw new Error(JSON.stringify(r));
  const { invoice } = r.body.postings[0];
  // A posting from before this release: only the invoice's line says it.
  if (!kept) for (const i of ids) w.put(`postingRows/${i}`, { ...w.get(`postingRows/${i}`), pricedAt: undefined });
  return { w, invoice };
}
const details = (w, invoice, n = 0) => Object.fromEntries(
  w.get(`invoices/${invoice}`).items[n].details.map((d) => [d.l, d.v]));
/** The row as the console is shown it. */
const shown = async (w, id, as = ACCOUNTS) => (await w.call(as,
  '/admin/posting/rows?service=visa')).body.rows.find((r) => r.id === id);
/** Takes line [n] off, as the invoice editor saves it, and syncs. */
async function takeOff(w, invoice, n) {
  const inv = w.get(`invoices/${invoice}`);
  w.put(`invoices/${invoice}`, { ...inv, items: inv.items.filter((_, i) => i !== n) });
  return w.call(SALES, '/admin/posting/sync-invoice', { number: invoice });
}
async function cancel(w, invoice) {
  w.put(`invoices/${invoice}`, { ...w.get(`invoices/${invoice}`), status: 'cancelled' });
  return w.call(SALES, '/admin/posting/sync-invoice', { number: invoice });
}

console.log('\n1. the entry keeps what its invoice says');
{
  const { w, invoice } = await posted();
  const d = details(w, invoice);
  check('the invoice names the price and carries the Description, as before',
    d['Priced at'] === 'SAR 600 at ROE 75' && d.Description === WORDS, JSON.stringify(d));
  check('the entry keeps the price it was sold at', same(w.get('postingRows/one').pricedAt, SAR),
    JSON.stringify(w.get('postingRows/one').pricedAt));
  w.close();

  const doors = {
    'taken off its invoice': async (x) => takeOff(x.w, x.invoice, 0),
    'invoice cancelled': async (x) => cancel(x.w, x.invoice),
    'invoice deleted': async (x) => {
      x.w.db.store.delete(`invoices/${x.invoice}`);
      return x.w.call(SALES, '/admin/posting/sync-invoice', { number: x.invoice, deleted: true });
    },
    'posting reversed': async (x) => x.w.call(ACCOUNTS, '/admin/posting/reverse',
      { invoice: x.invoice, reason: 'wrong agent' }),
    'put back in Review': async (x) => {
      x.w.put(`invoices/${x.invoice}`, { ...x.w.get(`invoices/${x.invoice}`), status: 'cancelled' });
      return x.w.call(ACCOUNTS, '/admin/posting/reconcile', { service: 'visa', ids: ['one'] });
    },
  };
  for (const [door, go] of Object.entries(doors)) {
    const x = await posted();
    const r = await go(x);
    const row = x.w.get('postingRows/one');
    const s = await shown(x.w, 'one');
    check(`${door}: Unposted again, and the console is shown both`,
      r.status === 200 && !row.posting && same(s.pricedAt, SAR) && s.description === WORDS,
      JSON.stringify([r.body, s.pricedAt, s.description]));
    x.w.close();
  }

  for (const door of ['invoice cancelled', 'posting reversed', 'put back in Review']) {
    const x = await posted({ kept: false });
    await doors[door](x);
    const s = await shown(x.w, 'one');
    check(`posted before this release, ${door}: the price is read off its own line`,
      same(s.pricedAt, SAR) && s.description === WORDS, JSON.stringify([s.pricedAt, s.description]));
    x.w.close();
  }
  const x = await posted({ kept: false });
  await takeOff(x.w, x.invoice, 0);
  check('posted before this release and its line gone: nothing is taken from the line that is left',
    x.w.get('postingRows/one').posting === null && !x.w.get('postingRows/one').pricedAt
      && x.w.get('postingRows/one').description === WORDS, JSON.stringify(x.w.get('postingRows/one')));
  check('and the traveller who stayed keeps his place and his line',
    x.w.get('postingRows/two').posting.invoice === x.invoice
      && details(x.w, x.invoice)['Priced at'] === 'SAR 600 at ROE 75');
  x.w.close();
}

console.log('\n2. posted again');
{
  const back = async (opt) => { const x = await posted(opt); await cancel(x.w, x.invoice); return x.w; };
  const post = async (w, body, id = 'one') => {
    const r = await w.call(ACCOUNTS, '/admin/posting/post', { ids: [id], agentId: 'AG2', ...body });
    if (r.status !== 200 || r.body.postings.length !== 1) throw new Error(JSON.stringify(r));
    return r.body.postings[0].invoice;
  };
  let w = await back();
  let no = await post(w, { description: WORDS });
  let d = details(w, no);
  check('from its window: at the rate it has, with the same price and Description',
    w.get(`invoices/${no}`).items[0].unitPkr === 45000 && d['Priced at'] === 'SAR 600 at ROE 75'
      && d.Description === WORDS, JSON.stringify(d));
  const row = w.get('postingRows/one');
  check('the Description belongs to the posting again, not to the entry',
    row.posting.description === WORDS && !row.description && same(row.pricedAt, SAR), JSON.stringify(row));
  w.close();

  w = await back();
  no = await post(w, {});
  check('the Description taken out of the box is not on the new invoice, and does not come back later',
    !('Description' in details(w, no)) && !w.get('postingRows/one').description
      && !w.get('postingRows/one').posting.description);
  w.close();

  w = await back();
  no = await post(w, { rates: { one: 45000 } });
  check('from the Post window, the same rupees: the price stays',
    details(w, no)['Priced at'] === 'SAR 600 at ROE 75');
  w.close();

  w = await back();
  no = await post(w, { rates: { one: 46000 } });
  check('from the Post window, other rupees: a price that no longer comes to them goes',
    !('Priced at' in details(w, no)) && w.get('postingRows/one').pricedAt === null,
    JSON.stringify(details(w, no)));
  w.close();

  // The vendor cost too. The Post window shows its rupees alone, and
  // sends back the vendor and the rupees it found in its boxes.
  const riyal = { vendorId: 'V1', vendorName: 'Test Vendor One', costPkr: 30000, billRef: '', bill: '',
    fx: { currency: 'SAR', amount: 400, rate: 75 } };
  for (const [name, body, want] of [
    ['from its window: the vendor bill is raised in the riyals it was entered in', {}, ['SAR', 400, 75, 30000]],
    ['from the Post window, the same vendor and rupees: in riyals too',
      { costs: { one: { vendorId: 'V1', costPkr: 30000 } } }, ['SAR', 400, 75, 30000]],
    ['from the Post window, other rupees: a rupee bill', { costs: { one: { vendorId: 'V1', costPkr: 31000 } } }, ['PKR', 0, 1, 31000]],
    ['from the Post window, another vendor: a rupee bill', { costs: { one: { vendorId: 'V2', costPkr: 30000 } } }, ['PKR', 0, 1, 30000]],
    ['from the Post window, new riyals: those', { costs: { one: { vendorId: 'V1', costPkr: 30000 } },
      fx: { costs: { one: { currency: 'SAR', amount: '375', rate: '80' } } } }, ['SAR', 375, 80, 30000]],
  ]) {
    w = await back();
    w.put('postingRows/one', { ...w.get('postingRows/one'), cost: riyal });
    no = await post(w, body);
    const bill = w.get(`finTxns/${no}-COST-1`);
    const kept = w.get('postingRows/one').cost;
    check(name, same([bill.currency, bill.amountFx, bill.fxRate, bill.amountPkr], want)
      && same([(kept.fx || {}).currency || 'PKR', kept.costPkr, kept.bill], [want[0], want[3], `${no}-COST-1`]),
    JSON.stringify([bill, kept]));
    w.close();
  }
}

console.log('\n2b. several that came back, posted together');
{
  // The window has one box for them all. It shows what they all say, and
  // nothing when they differ: then nobody took anything off.
  const FEE = 'Late fee waived';
  const back = async (words, extra = {}) => {
    const w = await postingWorld();
    for (const [n, [id, description]] of Object.entries(words).entries()) {
      w.put(`postingRows/${id}`, visa(`Test Traveller ${id}`, `ZZ000001${n}`, { description, ...extra[id] }));
    }
    return w;
  };
  const post = (w, ids, body = {}) => w.call(ACCOUNTS, '/admin/posting/post', { ids, agentId: 'AG1', description: '', ...body });
  const said = (w, no) => w.get(`invoices/${no}`).items.map((_, n) => details(w, no, n).Description || '');
  const statement = (w, no) => w.get(`finTxns/sale_${no}`).description;

  let w = await back({ one: WORDS, two: FEE, three: '' });
  let r = await post(w, ['one', 'two', 'three']);
  let no = r.body.postings[0].invoice;
  check('they differ and the box is empty: each line says its own', same(said(w, no), [WORDS, FEE, '']), JSON.stringify(said(w, no)));
  check('so do the entries, and none has it kept a second time', same(['one', 'two', 'three'].map((id) => {
    const row = w.get(`postingRows/${id}`);
    return [row.posting.description || '', row.description || ''];
  }), [[WORDS, ''], [FEE, ''], ['', '']]), JSON.stringify(['one', 'two', 'three'].map((id) => w.get(`postingRows/${id}`))));
  check('nothing stands for the whole invoice that is true of one line alone',
    ![WORDS, FEE].some((t) => statement(w, no).includes(t) || w.get(`invoices/${no}`).notes.includes(t)), JSON.stringify([statement(w, no), w.get(`invoices/${no}`).notes]));
  await w.call(ACCOUNTS, '/admin/posting/reverse', { invoice: no, reason: 'wrong agent' });
  check('and each has its own again when that posting is reversed',
    same(['one', 'two', 'three'].map((id) => w.get(`postingRows/${id}`).description || ''), [WORDS, FEE, '']));
  w.close();

  w = await back({ one: WORDS, two: FEE });
  r = await post(w, ['one', 'two'], { description: 'Group of nine' });
  no = r.body.postings[0].invoice;
  check('a text in the box is for all of them, as before', same(said(w, no), ['Group of nine', 'Group of nine'])
    && statement(w, no).endsWith(' — Group of nine'), JSON.stringify([said(w, no), statement(w, no)]));
  w.close();

  w = await back({ one: WORDS, two: WORDS });
  r = await post(w, ['one', 'two']);
  no = r.body.postings[0].invoice;
  check('they said the same and the box was emptied: it is taken off, as before', same(said(w, no), ['', ''])
    && ['one', 'two'].every((id) => !w.get(`postingRows/${id}`).description), JSON.stringify(said(w, no)));
  w.close();

  // One press, two accounts: each its invoice.
  const to = (agentId, agentName) => ({ agentId, agentName, allocatedAt: '2026-12-22T06:00:00.000Z' });
  w = await back({ one: WORDS, two: WORDS, three: FEE },
    { one: to('AG1', 'Test Agent One'), two: to('AG1', 'Test Agent One'), three: to('AG2', 'Test Agent Two') });
  r = await post(w, ['one', 'two', 'three'], { agentId: '' });
  const nos = r.body.postings.map((p) => p.invoice);
  check('posted to two accounts, and all of one account say the same: its statement says it too, as at the first posting',
    nos.length === 2 && same(said(w, nos[0]), [WORDS, WORDS]) && same(said(w, nos[1]), [FEE])
      && statement(w, nos[0]).endsWith(` — ${WORDS}`) && statement(w, nos[1]).endsWith(` — ${FEE}`), JSON.stringify(nos.map((n) => [said(w, n), statement(w, n)])));
  w.close();

  // One of two that said the same is posted by somebody else in between.
  w = await back({ one: WORDS, two: WORDS });
  await post(w, ['one'], { description: WORDS });
  r = await post(w, ['one', 'two']);
  no = r.body.postings[0].invoice;
  check('one that is posted already does not count: the box was emptied for the other', r.body.already === 1 && same(said(w, no), ['']), JSON.stringify(said(w, no)));
  w.close();
}

console.log('\n3. changed before it is posted again');
{
  const back = async () => { const x = await posted(); await cancel(x.w, x.invoice); return x.w; };
  const save = async (w, body, as = VISA_DESK) => {
    const r = await w.call(as, '/admin/posting/update', { id: 'one', ...body });
    if (r.status !== 200 || r.body.errors.length) throw new Error(JSON.stringify(r));
    return w.get('postingRows/one');
  };
  let w = await back();
  let row = await save(w, { fields: { name: 'Test Traveller Uno' } });
  check('another name (an older console sends no more): price and Description stay',
    same(row.pricedAt, SAR) && row.description === WORDS, JSON.stringify(row));
  row = await save(w, { fields: {}, pricedAt: { currency: 'SAR', amount: '610.5', rate: '75' } });
  check('a price that does not come to the rate is not kept', row.pricedAt === null, JSON.stringify(row.pricedAt));
  row = await save(w, { fields: { salePkr: '45,787.50' }, pricedAt: { currency: 'SAR', amount: '610.5', rate: '75' } });
  check('a new price with its rupees is kept', same(row.pricedAt, { currency: 'SAR', amount: 610.5, rate: 75 })
    && row.fields.salePkr === 45787.5, JSON.stringify(row));
  const no = (await w.call(ACCOUNTS, '/admin/posting/post', { ids: ['one'], agentId: 'AG2' })).body.postings[0].invoice;
  check('and is what the next invoice says', details(w, no)['Priced at'] === 'SAR 610.5 at ROE 75'
    && w.get(`invoices/${no}`).items[0].unitPkr === 45787.5, JSON.stringify(details(w, no)));
  w.close();

  w = await back();
  row = await save(w, { fields: { salePkr: '46000' } });
  check('other rupees typed without a price: the old price goes', row.pricedAt === null);
  w.close();

  w = await back();
  row = await save(w, { fields: {}, pricedAt: null, description: '' });
  check('both taken off on purpose', row.pricedAt === null && row.description === '', JSON.stringify(row));
  row = await save(w, { fields: {}, description: `  ${'x'.repeat(600)}` });
  check('a Description is kept until it is posted, at the length the invoice takes', row.description.length === 500);
  w.close();
}

console.log('\n4. correcting a posted entry');
{
  for (const kept of [true, false]) {
    const { w, invoice } = await posted({ kept });
    const when = kept ? '' : ' (posted before this release)';
    let r = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'one', fields: { name: 'Test Traveller Uno' } });
    check(`another name: the line still says the price${when}`, r.status === 200
      && details(w, invoice)['Priced at'] === 'SAR 600 at ROE 75'
      && details(w, invoice).Description === WORDS, JSON.stringify([r.body, details(w, invoice)]));
    r = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'one', fields: { salePkr: '47000' } });
    check(`another rate in rupees: the price goes${when}`, r.status === 200
      && !('Priced at' in details(w, invoice)) && w.get('postingRows/one').pricedAt === null,
      JSON.stringify([r.body, details(w, invoice)]));
    w.close();
  }
  const { w, invoice } = await posted({ kept: false });
  const r = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'one', agentId: 'AG2' });
  check('moved to another account: the new invoice says the price too', r.status === 200
    && r.body.invoice !== invoice && details(w, r.body.invoice)['Priced at'] === 'SAR 600 at ROE 75',
    JSON.stringify([r.body, details(w, r.body.invoice || invoice)]));
  w.close();
}

console.log('\n5. what stays as it was');
{
  const x = await posted();
  await cancel(x.w, x.invoice);
  const list = (await x.w.call(SALES, '/admin/posting/eligible')).body.travellers;
  const one = list.find((t) => t.id === 'row:one');
  check('the invoice editor\'s picker offers the traveller without the old price',
    !!one && !one.details.some((d) => ['Priced at', 'Description'].includes(d.l)), JSON.stringify(one));
  x.w.close();

  const w = await postingWorld();
  w.put('postingRows/one', visa('Test Traveller One', 'ZZ0000001'));
  const r = await w.call(ACCOUNTS, '/admin/posting/post', { ids: ['one'], agentId: 'AG1' });
  const d = details(w, r.body.postings[0].invoice);
  check('an entry sold in rupees says no price and no Description',
    !('Priced at' in d) && !('Description' in d) && !w.get('postingRows/one').pricedAt);
  w.close();

  const line = (v) => ({ details: [{ l: 'Priced at', v }] });
  const row = { fields: { salePkr: 45000 } };
  check('only a line that really names a price is read',
    same(sp.pricedAt(row, line('SAR 600 at ROE 75')), SAR)
      && [line('SAR 600'), line('PKR 45000 at ROE 1'), line('SAR 601 at ROE 75'), line(''), {}, null]
        .every((l) => sp.pricedAt(row, l) === null));
}

console.log(`\npostingagain: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
