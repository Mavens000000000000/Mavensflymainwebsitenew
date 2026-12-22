/**
 * Travellers used on an invoice, and the imported rows that are the same
 * people (audit item LIVE-12): a row is marked as invoiced only when the
 * passport matches, or when the name matches on the invoice's own account.
 * Until now a row with no agent and no passport was marked by its name
 * alone, whoever it was, and left the Unposted list without a word.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postuse.test.mjs
 *
 * Every name, passport and address here is made up.
 */
import { createRequire } from 'node:module';
import { ACCOUNTS, SALES, postingWorld } from './posting-world.mjs';

const require = createRequire(import.meta.url);
const ta = require('../../functions/traveller-allocation.js');
const tl = require('../../functions/traveller-lists.js');
const sp = require('../../functions/service-posting.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const N = 'MF-INV-20261221-0007';
const visa = (name, passport = '', extra = {}) => ({ service: 'visa', state: 'imported', line: 1,
  key: `${passport || name}|umrah`, agentId: '', agentName: '', posting: null, cost: null,
  fields: { name, passportNumber: passport, visaType: 'Umrah', travelDate: '', returnDate: '', salePkr: 45000 }, ...extra });
const on = (id, extra = {}) => ({ agentId: id, agentName: id === 'AG1' ? 'Test Agent One' : 'Test Agent Two', ...extra });
/** An invoice as the console saves it, a line for each of [names]. */
const invoiceOf = (names, extra = {}) => ({ number: N, kind: 'invoice', partyType: 'b2b', agentId: 'AG1',
  customerName: 'Test Agent One', paidPkr: 0, status: 'unpaid', items: names.map((n) => ({ title: `Visa · ${n}`, qty: 1,
    unitPkr: 45000, details: [{ l: 'Traveller', v: n }] })), ...extra });
/** A Posting Center with [rows], and [names] just saved on the invoice. */
async function world(rows, names = []) {
  const w = await postingWorld();
  for (const [id, row] of Object.entries(rows)) w.put(`postingRows/${id}`, row);
  w.put(`invoices/${N}`, invoiceOf(names));
  return { ...w, row: (id) => w.get(`postingRows/${id}`),
    use: (travellers, extra = {}) => w.call(SALES, '/admin/travellers/post-use', { invoice: N, service: 'Visa',
      accountName: 'Test Agent One', accountType: 'agent', travellers, ...extra }),
    shown: async (id) => (await w.call(ACCOUNTS, '/admin/posting/rows?service=visa')).body.rows.find((r) => r.id === id),
    review: async () => (await w.call(ACCOUNTS, '/admin/posting/stuck-rows?service=visa')).body };
}
const [ONE, TWO, THREE] = ['Test Traveller One', 'Test Traveller Two', 'Test Traveller Three'];
const NO_AGENT = `Same name as ${ONE} on invoice ${N} (Test Agent One), but there is no passport to compare and this row has no `
  + `agent. Post it only if it is a different person. If it is the same person, set it aside: ${N} already bills them.`;
const TWINS = `Same name as ${THREE} on invoice ${N} (Test Agent One), and another traveller or row has that name too, with no `
  + `passport to tell them apart. Post it only if it is a different person. If it is the same person, set it aside: ${N} already bills them.`;

console.log('\n1. who is the same person');
{
  const w = await world({ a: visa(ONE), b: visa(ONE, '', on('AG2')), c: visa(TWO, 'ZZ 000 0002'),
    d: visa(THREE, '', on('AG1')) }, [TWO, ONE, THREE]);
  const other = JSON.stringify(w.row('b'));
  w.seen.asked.length = 0;
  const r = await w.use([
    { name: TWO, passportNumber: 'ZZ0000002', travelDate: '2027-01-10', returnDate: '2027-01-25' },
    { name: ONE, passportNumber: 'ZZ0000001' },
    { name: THREE, travelDate: '2027-02-01', returnDate: '2027-02-15' }]);
  check('a name alone on a row with no agent does not mark it as invoiced', r.status === 200 && !w.row('a').posting,
    JSON.stringify([r.body, w.row('a').posting]));
  check('it is marked for a person to look at', same({ ...w.row('a').linkCheck, by: '', at: '' }, { invoice: N,
    account: 'Test Agent One', name: ONE, why: 'noAgent', onLine: true, by: '', at: '' }), JSON.stringify(w.row('a').linkCheck));
  check('the row of another agent is not touched', JSON.stringify(w.row('b')) === other, JSON.stringify(w.row('b')));
  const c = w.row('c');
  check('the same passport is the same person, however it is spaced, with no agent on the row too',
    (c.posting || {}).invoice === N && c.posting.via === 'invoice' && c.posting.account === 'agent', JSON.stringify(c.posting));
  check('with the travel dates of that traveller', c.fields.travelDate === '2027-01-10' && c.travel.return === '2027-01-25', JSON.stringify(c.travel));
  const d = w.row('d');
  check('the same name on the invoice\'s own account is the same person', (d.posting || {}).invoice === N
    && d.posting.prevAgentId === 'AG1', JSON.stringify(d.posting));
  check('with his own dates, not the first traveller\'s', d.fields.travelDate === '2027-02-01' && d.travel.departure === '2027-02-01'
    && d.travel.return === '2027-02-15', JSON.stringify(d.travel));
  const asked = w.seen.asked.filter((q) => q.of === 'postingRows');
  check('only the rows of that account and those with no account are read, never the whole list', asked.length === 1
    && same(asked[0].where, [['agentId', 'in', ['AG1', '']]]), JSON.stringify(asked));
  w.close();
}
{
  // Two rows, one name, no passport: which of them is he?
  const w = await world({ a: visa(THREE, '', on('AG1')), b: visa(THREE, '', on('AG1', { line: 2 })) }, [THREE]);
  await w.use([{ name: THREE }]);
  check('two rows that only a passport could tell apart are both left for a person', ['a', 'b'].every((id) => !w.row(id).posting
    && w.row(id).linkCheck.why === 'twins'), JSON.stringify([w.row('a').linkCheck, w.row('b').linkCheck]));
  check('and are not told that they have no agent', (await w.shown('a')).linkCheck === TWINS, (await w.shown('a')).linkCheck);
  w.close();
}
{
  const w = await world({ a: visa(TWO, 'ZZ0000002', on('AG1')), b: visa(ONE, 'ZZ0000009', on('AG1')) }, [TWO, TWO, ONE]);
  await w.use([{ name: TWO, passportNumber: 'ZZ0000002' }, { name: TWO }, { name: ONE, passportNumber: 'ZZ0000001' }]);
  check('a passport decides first: a second traveller of that name does not make it uncertain', w.row('a').posting.invoice === N
    && !w.row('a').linkCheck, JSON.stringify(w.row('a').linkCheck));
  check('two different passports are two people, whatever the name', !w.row('b').posting && !w.row('b').linkCheck, JSON.stringify(w.row('b')));
  w.close();
}
{
  const aside = visa(ONE, '', { state: 'rejected' });
  const w = await world({ a: aside, b: visa(TWO, 'ZZ0000002', { state: 'rejected' }), c: visa(THREE, 'ZZ0000003',
    { posting: { invoice: 'MF-INV-1', ref: 'MF-PST-1' } }) }, [ONE, TWO, THREE]);
  await w.use([{ name: ONE }, { name: TWO, passportNumber: 'ZZ0000002' }, { name: THREE, passportNumber: 'ZZ0000003' }]);
  check('a row that was set aside is neither marked nor invoiced', same(w.row('a'), aside) && !w.row('b').posting, JSON.stringify(w.row('a')));
  check('nor is a row that another invoice holds', w.row('c').posting.invoice === 'MF-INV-1');
  w.close();
}
{
  // A cash sale: the customer is not an account on file.
  const w = await world({ a: visa(ONE), b: visa(TWO, 'ZZ0000002'), c: visa(THREE, '', on('AG1')) }, [ONE, TWO, THREE]);
  w.seen.asked.length = 0;
  await w.use([{ name: ONE }, { name: TWO, passportNumber: 'ZZ0000002' }, { name: THREE }],
    { accountName: 'Walk-in Customer', accountType: 'customer' });
  check('for a customer who is no account on file only the rows without an account count', w.row('b').posting.account === 'customer'
    && w.row('a').linkCheck.account === 'Walk-in Customer' && !w.row('a').posting && !w.row('c').posting && !w.row('c').linkCheck
    && same(w.seen.asked.filter((q) => q.of === 'postingRows')[0].where, [['agentId', 'in', ['']]]), JSON.stringify(w.row('a').linkCheck));
  w.close();
}
{
  // Between the reading and the marking, Accounts posts the row.
  const w = await world({ a: visa(TWO, 'ZZ0000002', on('AG1')) }, [TWO]);
  const run = w.db.runTransaction;
  w.db.runTransaction = (fn) => {
    w.put('postingRows/a', { ...w.row('a'), posting: { invoice: 'MF-INV-8', ref: 'MF-PST-8' } });
    w.db.runTransaction = run;
    return run(fn);
  };
  await w.use([{ name: TWO, passportNumber: 'ZZ0000002' }]);
  check('a row posted at that very moment keeps its posting', w.row('a').posting.invoice === 'MF-INV-8', JSON.stringify(w.row('a').posting));
  w.close();
}

console.log('\n2. what staff see, and what ends it');
{
  const w = await world({ a: visa(ONE) }, [ONE]);
  await w.use([{ name: ONE, passportNumber: 'ZZ0000001' }]);
  check('the list says why', (await w.shown('a')).linkCheck === NO_AGENT, (await w.shown('a')).linkCheck);
  const { manual, stuck } = await w.review();
  check('Review lists it under what needs a manual check, as a row that is not posted', stuck.length === 0 && manual.length === 1
    && manual[0].id === 'a' && manual[0].notPosted === true && manual[0].needsAccounts !== true && manual[0].reason === NO_AGENT
    && manual[0].invoice === N && manual[0].amountPkr === 45000 && manual[0].agentName === '' && manual[0].name === ONE, JSON.stringify(manual));
  w.updates.length = 0;
  await w.use([{ name: ONE, passportNumber: 'ZZ0000001' }]);
  check('saving the invoice again does not write it again', w.updates.every((u) => u.path !== 'postingRows/a'), JSON.stringify(w.updates));

  await w.call(ACCOUNTS, '/admin/posting/allocate', { ids: ['a'], agentId: 'AG2' });
  check('given to an agent since, it is not said to have none', (await w.shown('a')).linkCheck
    === NO_AGENT.replace('this row has no agent', 'this row had no agent then'), (await w.shown('a')).linkCheck);
  const r = await w.call(ACCOUNTS, '/admin/posting/post', { ids: ['a'], agentId: 'AG2' });
  check('a different person can be posted, and the mark is gone', r.body.postings.length === 1 && w.row('a').linkCheck === null
    && (await w.shown('a')).linkCheck === '' && (await w.review()).manual.length === 0, JSON.stringify(r.body));
  w.close();
}
{
  const w = await world({ a: visa(ONE) }, [ONE]);
  await w.use([{ name: ONE }]);
  await w.call(ACCOUNTS, '/admin/posting/allocate', { ids: ['a'], agentId: '', reject: true });
  check('the same person is set aside: no badge, and Review does not list him', (await w.shown('a')).linkCheck === ''
    && (await w.review()).manual.length === 0);
  w.close();
}
for (const [what, change] of [
  ['his line is taken off the invoice', () => invoiceOf([TWO])],
  ['the invoice is cancelled', () => invoiceOf([ONE], { status: 'cancelled' })],
  ['the invoice is deleted', () => null],
]) {
  const w = await world({ a: visa(ONE) }, [ONE]);
  await w.use([{ name: ONE }]);
  const after = change();
  if (after) w.put(`invoices/${N}`, after); else w.db.store.delete(`invoices/${N}`);
  check(`once ${what}, nobody is told that it bills him`, (await w.shown('a')).linkCheck === ''
    && (await w.review()).manual.length === 0, (await w.shown('a')).linkCheck);
  w.close();
}
{
  // A group of a booking: the invoice names nobody.
  const w = await world({ a: visa(ONE) });
  w.put(`invoices/${N}`, invoiceOf([], { items: [{ title: 'Umrah package, group of 12', qty: 1, unitPkr: 900000 }] }));
  await w.use([{ name: ONE }], { booking: 'MF-BKG-1', service: 'Traveller list' });
  check('on an invoice that names nobody the mark stays', w.row('a').linkCheck.onLine === false
    && (await w.shown('a')).linkCheck === NO_AGENT, JSON.stringify(w.row('a').linkCheck));
  w.close();
}
{
  // Picked into another invoice from the Traveller Register's sheet rows.
  // Whether it is a different person is asked there (postingpicker).
  const w = await world({ a: visa(ONE) }, [ONE]);
  await w.use([{ name: ONE }]);
  const body = { number: 'MF-INV-20261221-0009', kind: 'invoice', partyType: 'b2b', agentId: 'AG2', agentName: 'Test Agent Two',
    service: 'Visa', ids: ['row:a'], amounts: {} };
  const r = await w.call(SALES, '/admin/posting/link-invoice', body);
  check('not picked into an invoice before somebody said who he is', r.status === 409 && !w.row('a').posting && w.row('a').linkCheck.invoice === N,
    JSON.stringify(r.body));
  const said = await ta.link(w.db, { delete: () => null }, { ...body, different: ['row:a'], by: SALES, byName: 'Test Sales' });
  check('picked into an invoice as a different person, the mark is gone too', said.status === 200
    && w.row('a').posting.invoice === 'MF-INV-20261221-0009' && w.row('a').linkCheck === null, JSON.stringify([said, w.row('a').linkCheck]));
  w.close();
}
{
  // What this change writes only where it has to.
  const w = await world({ a: visa(TWO, 'ZZ0000002'), b: visa(ONE, 'ZZ0000001', on('AG1')) }, [TWO]);
  await w.use([{ name: TWO, passportNumber: 'ZZ0000002' }]);
  await w.call(ACCOUNTS, '/admin/posting/post', { ids: ['b'], agentId: 'AG1' });
  check('a row that never had a mark does not get the field', !('linkCheck' in w.row('a')) && !('linkCheck' in w.row('b')),
    JSON.stringify([w.row('a').linkCheck, w.row('b').linkCheck]));
  w.close();
}

console.log('\n3. the rule by itself');
{
  const rows = (...list) => list.map(([id, name, passport, agentId = '', extra = {}]) => ({ id,
    row: { agentId, state: 'imported', fields: { name, passportNumber: passport }, ...extra } }));
  const people = (...list) => list.map(([name, passportNumber = '', travelDate = '']) => ({ name, passportNumber, travelDate }));
  const decide = (r, t, acct = 'AG1') => (tl.postUseDecisions ? tl.postUseDecisions(r, t, acct) : [])
    .map((d) => `${d.id} ${d.action}${d.why ? ` ${d.why}` : ''}${d.traveller.travelDate ? ` ${d.traveller.travelDate}` : ''}`).sort().join('; ');
  check('passports are compared by their letters and digits', tl.normPassport && tl.normPassport(' zz-000 0001 ') === 'ZZ0000001'
    && ['N/A', '-', 'nil', '0', null, undefined].every((v) => tl.normPassport(v) === ''));
  check('names without the spaces and the capitals', tl.normName && tl.normName('  TEST  Traveller\tOne ') === 'test traveller one'
    && decide(rows(['a', '  TEST  Traveller One', '', 'AG1']), people(['test traveller ONE'])) === 'a link');
  check('"N/A" for a passport is no passport', decide(rows(['a', ONE, 'N/A', 'AG1']), people([ONE, 'ZZ0000001'])) === 'a link');
  check('one traveller picked for two services is one person', decide(rows(['a', ONE, 'ZZ0000001']),
    people([ONE, 'ZZ0000001', '2027-01-10'], [ONE, 'ZZ0000001'])) === 'a link 2027-01-10');
  check('two travellers of one name on the invoice, one row: a person looks', decide(rows(['a', ONE, '', 'AG1']),
    people([ONE], [ONE, 'ZZ0000001'])) === 'a check twins');
  check('a row on the account and one with no agent, both with his name: neither is linked', decide(rows(['a', ONE, '', 'AG1'],
    ['b', ONE, '']), people([ONE])) === 'a check twins; b check twins');
  check('one found by passport takes his name with him: the other row of that name is left as it is', decide(rows(['a', ONE, 'ZZ0000001', 'AG1'],
    ['b', ONE, '', 'AG1']), people([ONE, 'ZZ0000001'])) === 'a link');
  check('all rows with the passport of the traveller are his', decide(rows(['a', ONE, 'ZZ0000001', 'AG1'], ['b', 'T. One', 'zz0000001']),
    people([ONE, 'ZZ0000001'])) === 'a link; b link');
  check('a row on another account, one that is posted and one that was set aside take no part', decide(rows(['a', ONE, 'ZZ0000001', 'AG2'],
    ['b', ONE, '', 'AG1', { posting: { invoice: 'MF-INV-1' } }], ['c', ONE, '', 'AG1', { state: 'rejected' }]), people([ONE, 'ZZ0000001'])) === '');
  check('without an account on file a name is never enough', decide(rows(['a', ONE, '']), people([ONE]), '') === 'a check noAgent');
  check('no names, no match', decide(rows(['a', '', '', 'AG1']), people([''])) === '' && decide([], people([ONE])) === '');
  check('nothing is said about a row without a mark', (sp.linkWords ? sp.linkWords({ fields: {} }, null) : 'missing') === '');
}

console.log(`\npostuse: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
