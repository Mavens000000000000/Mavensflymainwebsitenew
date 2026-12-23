/**
 * Imported travellers picked into an invoice of the invoice form (review of
 * Release 4, 22 Dec, money 1): a traveller whose name is on an invoice
 * already, with no passport number to tell, was marked in the Posting Center
 * alone. Both lists of the invoice form offered him as free, he was picked
 * into a second invoice, and the agent owed him twice.
 *
 *  1. both lists say it, with the invoice he is on;
 *  2. nothing takes him without the answer "a different person", and the
 *     refusal says why;
 *  3. with the answer he is taken, and who gave it stays with him;
 *  4. nobody is asked who need not be;
 *  5. an invoice that is saved again (money 4): it lets go of a traveller only
 *     when his own line was on it. One from the Traveller Register came free at
 *     every second save, though his line stood, and could be billed again.
 *
 * Everything goes through the real routes, the answer itself among it.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingpicker.test.mjs
 *
 * Every name, passport and address is made up.
 */
import { createRequire } from 'node:module';
import { ACCOUNTS, SALES, postingWorld } from './posting-world.mjs';

const require = createRequire(import.meta.url);
const { buildRegister } = require('../../functions/traveller-register.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail === '' ? '' : `\n        ${typeof detail === 'string' ? detail : JSON.stringify(detail)}`}`); fail++; }
};

const [ONE, TWO] = ['Test Traveller One', 'Test Traveller Two'];
const [FIRST, SECOND] = ['MF-INV-20261222-0901', 'MF-INV-20261222-0902'];
const PRICE = 145000;
const ticket = (name, extra = {}) => ({ service: 'ticket', state: 'imported', line: 2, key: `ZZT001|${name.toLowerCase()}|`,
  source: 'tickets.xlsx', agentId: '', agentName: '', posting: null, cost: null, importedAt: '2026-12-22T05:00:00.000Z',
  fields: { name, passportNumber: '', pnr: 'ZZT001', ticketNumber: '', airline: '', sector: 'LHE-JED-LHE', travelDate: '',
    returnDate: '', salePkr: PRICE }, ...extra });
const line = (name, rowId = '', title = 'Air ticket') => ({ title: `${title} · ${name}`, qty: 1, unitPkr: PRICE,
  details: [{ l: 'Traveller', v: name }], ...(rowId ? { rowId } : {}) });

/** What the invoice form does, step by step, and what the books then say. */
async function world(rows) {
  const w = await postingWorld({ marks: true });
  for (const [id, row] of Object.entries(rows)) w.put(`postingRows/${id}`, row);
  const invoice = (number, items, extra = {}) => ({ number, kind: 'invoice', partyType: 'b2b', agentId: 'AG1',
    customerName: 'Test Agent One', paidPkr: 0, status: 'unpaid', items, ...extra });
  const rowIds = (items) => items.filter((i) => i.rowId).map((i) => i.rowId);
  const request = (number, items) => ({ number, kind: 'invoice', partyType: 'b2b', agentId: 'AG1', agentName: 'Test Agent One',
    customerName: 'Test Agent One', service: 'Ticketing', ids: rowIds(items), amounts: Object.fromEntries(rowIds(items).map((i) => [i, PRICE])) });
  const save = async (number, items) => {
    w.put(`invoices/${number}`, invoice(number, items));
    return w.call(SALES, '/admin/posting/sync-invoice', { number });
  };
  return { ...w, row: (id) => w.get(`postingRows/${id}`), invoice, save,
    /** Picked from the Traveller Register: a line without a record, then the names are sent. */
    fromRegister: async (number, name, title, said = {}) => {
      await save(number, [line(name, '', title)]);
      return w.call(SALES, '/admin/travellers/post-use', { invoice: number, service: 'Ticketing', accountName: 'Test Agent One',
        accountType: 'agent', travellers: [{ name, passportNumber: '', ...said }] });
    },
    /** Picked from "Imported travellers": the link first, then the save. */
    picked: async (number, items) => {
      const r = await w.call(SALES, '/admin/posting/link-invoice', request(number, items));
      if (r.status === 200) await save(number, items);
      return r;
    },
    /** The same with the answer: the ids somebody said are different persons. */
    answered: (number, items, different) => w.call(SALES, '/admin/posting/link-invoice', { ...request(number, items), different }),
    offered: async (id) => (await w.call(SALES, '/admin/posting/eligible')).body.travellers.find((t) => t.id === `row:${id}`),
    register: async (name) => (await w.call(SALES, '/admin/traveller-register')).body.travellers.filter((t) => t.name === name),
    owed: () => [...w.db.store.entries()].filter(([k]) => k.startsWith('invoices/')).reduce((n, [, i]) =>
      n + (i.status === 'cancelled' ? 0 : i.items.reduce((a, x) => a + x.qty * x.unitPkr, 0)), 0) };
}
const WORDS = `Same name as ${ONE} on invoice ${FIRST} (Test Agent One), and there is no passport number to compare. `
  + 'Add only a different person: the same one would be charged twice.';

console.log('\n1. both lists of the invoice form say it');
{
  const w = await world({ a: ticket(ONE), b: ticket(TWO, { key: 'ZZT002|test traveller two|' }) });
  await w.fromRegister(FIRST, ONE);
  check('he is still free: only a person can say who he is', !w.row('a').posting && w.row('a').linkCheck.invoice === FIRST, w.row('a'));
  const t = await w.offered('a');
  check('"Imported travellers" says why he may not be, with the invoice', t.linkCheck === WORDS && t.linkInvoice === FIRST, t);
  check('and the console of today shows it as his status', t.status === `Check: same name on ${FIRST}`, t.status);
  const other = await w.offered('b');
  check('nothing is said of the others', other.linkCheck === '' && other.linkInvoice === '' && other.status === 'Unallocated', other);
  const him = (await w.register(ONE)).filter((x) => x.sources.includes('Imported sheet'));
  check('the Traveller Register says it too', him.length === 1 && him[0].linkCheck === WORDS && him[0].linkInvoice === FIRST
    && him[0].status === `Check: same name on ${FIRST}`, him);
  check('and of nobody else', (await w.register(TWO)).every((x) => x.linkCheck === '' && x.status === 'Imported'));
  w.close();
}

console.log('\n2. without the answer he is not taken');
{
  const w = await world({ a: ticket(ONE), b: ticket(TWO, { key: 'ZZT002|test traveller two|' }) });
  await w.fromRegister(FIRST, ONE);
  const before = JSON.stringify([w.row('a'), w.row('b')]);
  const r = await w.picked(SECOND, [line(TWO, 'row:b'), line(ONE, 'row:a')]);
  check('the second invoice is refused, and nothing of it is saved', r.status === 409 && JSON.stringify([w.row('a'), w.row('b')]) === before
    && !w.get(`invoices/${SECOND}`) && w.owed() === PRICE, r.body);
  check('it says in words who and why', String(r.body.error).startsWith(`${ONE} has the same name as a traveller on ${FIRST} (Test Agent One), `
    + 'and there is no passport number to compare. Pick the name again and say whether it is a different person.')
    && r.body.error.endsWith('nothing was saved.'), r.body.error);
  const [t = {}, ...more] = r.body.taken || [];
  check('with what the form needs to ask by itself', !more.length && t.id === 'row:a' && t.sameName === true && t.linkCheck === WORDS
    && t.linkInvoice === FIRST, r.body.taken);
  const wrong = await w.answered(SECOND, [line(ONE, 'row:a')], ['row:b']);
  check('an answer about somebody else is no answer about him', wrong.status === 409 && !w.row('a').posting, wrong);
  const odd = [];
  for (const different of ['row:a', { 0: 'row:a' }, null, [null, 7]]) odd.push((await w.answered(SECOND, [line(ONE, 'row:a')], different)).status);
  check('nor is anything that is no list of names', odd.every((x) => x === 409) && !w.row('a').posting, odd);
  w.close();
}

console.log('\n3. "a different person"');
{
  const w = await world({ a: ticket(ONE) });
  await w.fromRegister(FIRST, ONE);
  const r = await w.answered(SECOND, [line(ONE, 'row:a')], ['row:a']);
  await w.save(SECOND, [line(ONE, 'row:a')]);
  const a = w.row('a');
  check('he is taken, and the mark is gone', r.status === 200 && a.posting.invoice === SECOND && a.linkCheck === null, [r, a.posting]);
  check('who said so stays with him', a.history?.length === 1 && a.history[0].byName === 'Test Sales' && a.history[0].by === SALES
    && a.history[0].words === `A different person from the one on ${FIRST} (Test Agent One)` && !!Date.parse(a.history[0].at), a.history);
  const shown = (await w.call(ACCOUNTS, '/admin/posting/rows?service=ticket')).body.rows.find((x) => x.id === 'a');
  check('and the Posting Center shows it', JSON.stringify(shown.history) === JSON.stringify((a.history || []).map((x) =>
    ({ at: x.at, by: 'Test Sales', words: x.words }))) && shown.history?.length === 1, shown.history);
  const again = await w.picked(SECOND, [line(ONE, 'row:a')]);
  check('the next save of that invoice asks nothing', again.status === 200 && w.row('a').posting.invoice === SECOND
    && w.row('a').history?.length === 1, again.body);
  w.close();
}

console.log('\n3b. "a different person", said in the Traveller Register');
{
  const other = `A different person from the one on ${FIRST} (Test Agent One)`;
  for (const [what, otherThan, extra, want] of [['he is not the one on the first invoice', FIRST, {}, [[other, 'Test Sales', SALES]]],
    ['the same, for a row on the account of the invoice: it is linked at once', FIRST, { agentId: 'AG1', agentName: 'Test Agent One' }, [[other, 'Test Sales', SALES]]],
    ['nobody was asked', '', {}, []], ['it was said of another invoice', 'MF-INV-20261222-0999', {}, []]]) {
    const w = await world({ a: ticket(ONE) });
    await w.fromRegister(FIRST, ONE);
    w.put('postingRows/a', { ...w.row('a'), ...extra });
    const r = await w.fromRegister(SECOND, ONE, 'Air ticket', otherThan ? { otherThan } : {});
    const a = w.row('a');
    check(`${what}: ${want.length ? 'that stays with his row, with the name of who said it' : 'nothing is written down'}`, r.status === 200
      && JSON.stringify((a.history || []).map((h) => [h.words, h.byName, h.by])) === JSON.stringify(want), a.history || null);
    check('  and the row is where it would be without the answer', extra.agentId ? a.posting.invoice === SECOND && a.linkCheck === null
      : !a.posting && a.linkCheck.invoice === SECOND, [a.posting, a.linkCheck]);
    if (want.length) {
      await w.fromRegister(SECOND, ONE, 'Air ticket', { otherThan });
      check('  saved again, it is not written a second time', (w.row('a').history || []).length === 1, w.row('a').history || null);
    }
    w.close();
  }
}

console.log('\n4. who is not asked about');
for (const [what, change] of [['the invoice is cancelled', { status: 'cancelled' }], ['his line is taken off it', { items: [line(TWO)] }], ['the invoice is gone', null]]) {
  const w = await world({ a: ticket(ONE) });
  await w.fromRegister(FIRST, ONE);
  if (change) w.put(`invoices/${FIRST}`, { ...w.get(`invoices/${FIRST}`), ...change }); else w.db.store.delete(`invoices/${FIRST}`);
  const t = await w.offered('a');
  const [him] = (await w.register(ONE)).filter((x) => x.sources.includes('Imported sheet'));
  check(`once ${what} the Traveller Register does not ask about him either`, !!him && him.linkCheck === '' && him.linkInvoice === '' && him.status === 'Imported', him);
  const r = await w.picked(SECOND, [line(ONE, 'row:a')]);
  check(`once ${what} he is free, and is taken without a question`, t.linkCheck === '' && t.status === 'Unallocated' && r.status === 200
    && w.row('a').posting.invoice === SECOND && !w.row('a').history, [t.linkCheck, r.body]);
  w.close();
}
{
  // His visa was billed there; this is his ticket.
  const w = await world({ a: ticket(ONE) });
  await w.fromRegister(FIRST, ONE, 'Visa · Umrah');
  const t = await w.offered('a');
  const shown = (await w.call(ACCOUNTS, '/admin/posting/rows?service=ticket')).body.rows.find((x) => x.id === 'a');
  const r = await w.picked(SECOND, [line(ONE, 'row:a')]);
  check('a line for another service of his does not bill this one: nothing is asked, and nobody is told to set his ticket aside',
    t.linkCheck === '' && shown.linkCheck === '' && r.status === 200, [t.linkCheck, shown.linkCheck, r.body]);
  w.close();
}
{
  const w = await world({ a: ticket(ONE) });
  await w.fromRegister(FIRST, ONE, 'Umrah package · 15 days');
  check('a package may have the ticket in it: that is asked', (await w.offered('a')).linkCheck === WORDS, (await w.offered('a')).linkCheck);
  w.close();
}
{
  const marked = { ...ticket(ONE), linkCheck: { invoice: FIRST, account: '', name: ONE, why: 'twins', onLine: true } };
  const [him] = buildRegister({ rows: [marked], invoices: new Map() });
  check('the register does not say it when it knows that the invoice is gone', him.linkCheck === '' && him.status === 'Imported', him);
  const [believed] = buildRegister({ rows: [marked] });
  check('and believes the mark when nobody looked', String(believed.linkCheck).startsWith(`Same name as ${ONE} on invoice ${FIRST}, and another traveller `
    + 'or row has that name too, with no passport number to tell them apart. Add only a different person'), believed.linkCheck);
  const posted = { ...marked, linkCheck: null, posting: { invoice: SECOND } };
  const [both] = buildRegister({ rows: [marked, posted] });
  check('with another entry of his posted he is Posted, and still asked about', both.status === 'Posted' && both.linkInvoice === FIRST, both);
}

console.log('\n5. the same invoice, saved again');
{
  const [THREE, NINE] = ['Test Traveller Three', 'MF-INV-20261222-0909'];
  const visa = (name, passport, extra = {}) => ({ service: 'visa', state: 'imported', line: 2, key: `${passport}|umrah`, source: 'visas.xlsx',
    agentId: 'AG1', agentName: 'Test Agent One', posting: null, cost: null, fields: { name, passportNumber: passport, visaType: 'Umrah',
      travelDate: '', returnDate: '', salePkr: 45000 }, ...extra });
  const visaLine = (name, passport, rowId = '') => ({ title: `Visa · ${name} · Passport ${passport}`, qty: 1, unitPkr: 45000,
    details: [{ l: 'Traveller', v: name }, { l: 'Passport no.', v: passport }], ...(rowId ? { rowId } : {}) });
  const picked = visaLine(ONE, 'ZZ1000001', 'row:a'), typed = visaLine(TWO, 'ZZ1000002'), third = visaLine(THREE, 'ZZ1000003', 'row:c');
  /** One invoice with both buttons: One from "Imported travellers", Two from the Traveller Register. */
  const both = async () => {
    const w = await world({ a: visa(ONE, 'ZZ1000001'), b: visa(TWO, 'ZZ1000002'), c: visa(THREE, 'ZZ1000003') });
    await w.picked(NINE, [picked, typed]);
    await w.call(SALES, '/admin/travellers/post-use', { invoice: NINE, service: 'Visa', accountName: 'Test Agent One', accountType: 'agent',
      travellers: [{ name: TWO, passportNumber: 'ZZ1000002' }] });
    return { ...w, on: () => ['a', 'b', 'c'].map((id) => (w.row(id).posting || {}).invoice === NINE),
      draft: (items) => w.call(SALES, '/admin/posting/link-invoice', { number: NINE, kind: 'draft', partyType: 'b2b', agentId: 'AG1',
        agentName: 'Test Agent One', customerName: 'Test Agent One', service: 'Visa', ids: items.filter((i) => i.rowId).map((i) => i.rowId) }) };
  };
  const is = (w, ...want) => JSON.stringify(w.on()) === JSON.stringify(want);
  {
    const w = await both();
    check('both are on it', is(w, true, true, false), w.on());
    await w.picked(NINE, [picked, typed]);
    check('a note is added and it is saved again: both still are', is(w, true, true, false) && !(w.row('b').reversals || []).length, [w.on(), w.row('b').reversals]);
    const free = (await w.call(SALES, '/admin/posting/eligible')).body.travellers.map((t) => t.name);
    check('the one from the register is not offered as free', !free.includes(TWO), free);
    const r = await w.call(ACCOUNTS, '/admin/posting/post', { ids: ['b'], agentId: 'AG1', rates: { b: 45000 } });
    check('and cannot be posted a second time', !(r.body.postings || []).length && w.owed() === 90000, [r.body, w.owed()]);
    w.close();
  }
  {
    const w = await both();
    await w.picked(NINE, [typed]);
    check('the line of the picked one is taken off: he is free, and the other stays', is(w, false, true, false)
      && w.row('a').reversals[0].reason === 'Taken off the invoice' && w.row('a').agentId === 'AG1', [w.on(), w.row('a')]);
    await w.picked(NINE, [typed, third]);
    check('another one is picked into it: he is on it, and nobody else goes', is(w, false, true, true), w.on());
    w.close();
  }
  {
    const w = await both();
    await w.picked(NINE, [picked]);
    check('the line of the one from the register is taken off: the sync after the save sets him free', is(w, true, false, false)
      && (w.row('b').reversals || []).length === 1, [w.on(), w.row('b').reversals]);
    w.close();
  }
  {
    // The link goes first and the save second: here the save never came.
    const w = await both();
    await w.call(SALES, '/admin/posting/link-invoice', { number: NINE, kind: 'invoice', partyType: 'b2b', agentId: 'AG1', agentName: 'Test Agent One',
      customerName: 'Test Agent One', service: 'Visa', ids: ['row:a', 'row:c'], amounts: {} });
    await w.picked(NINE, [picked, typed]);
    check('one whose line was never saved is set free by the next save', is(w, true, true, false), w.on());
    w.close();
  }
  {
    // A discount that waits for approval: the invoice that is there still bills them.
    const w = await both();
    await w.draft([third]);
    check('a change that waits for approval lets nobody go who stands on the invoice', is(w, true, true, true) && w.row('c').posting.reserved, w.on());
    await w.draft([picked]);
    check('one who was only held for that change goes when he is taken off it', is(w, true, true, false), w.on());
    await w.draft([third]);
    await w.picked(NINE, [third]);
    check('once it is approved and saved, those who are off it are free', is(w, false, false, true) && !w.row('c').posting.reserved, w.on());
    w.close();
  }
  {
    const w = await world({});
    w.put('accountTravellers/t1', { name: ONE, passportNumber: 'ZZ1000001', accountId: 'AG1', invoiceLinked: true, invoiceNumbers: [NINE],
      posted: [{ booking: '', componentId: '', service: 'Visa', invoice: NINE, by: SALES, at: new Date().toISOString() }] });
    w.put('accountTravellers/t2', { name: TWO, passportNumber: 'ZZ1000002', accountId: 'AG1', invoiceLinked: true, invoiceNumbers: [NINE],
      posted: [{ booking: '', componentId: '', service: 'Visa', invoice: NINE, via: 'invoice', by: SALES, at: new Date().toISOString() }] });
    const was = JSON.stringify(w.get('accountTravellers/t1'));
    await w.picked(NINE, []);
    check('a saved traveller from the register keeps his link too, and one who was picked goes', JSON.stringify(w.get('accountTravellers/t1')) === was
      && !w.get('accountTravellers/t2').posted.length && !w.get('accountTravellers/t2').invoiceNumbers.length, [w.get('accountTravellers/t1'), w.get('accountTravellers/t2')]);
    w.close();
  }
}

console.log(`\npostingpicker: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
