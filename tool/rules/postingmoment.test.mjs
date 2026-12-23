/**
 * Two people at one entry of the Posting Center in the same moment (review of
 * Release 4, 22 Dec, money 11). The pencil and "Choose the account" read a row
 * and wrote it a moment later: what somebody else had done in between was
 * written over. A desk's price came onto an entry Accounts had just posted at
 * another one, and the invoice followed it days later, when somebody filled in
 * the nationality; an agent chosen for many rows while one of them was deleted
 * was kept for none.
 *
 *  1. a correction beside a posting, a deletion and another correction;
 *  2. an account chosen for many rows beside the same;
 *  3. two people who post the same rows (money 12): the second one's invoice
 *     number was lost, and nobody could say what that invoice had been.
 *
 * What happens in between is done by the routes themselves, as soon as the
 * first of the two has read the row (`meanwhile` in posting-world.mjs).
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingmoment.test.mjs
 *
 * Every name, passport and address is made up.
 */
import { ACCOUNTS, SALES, VISA_DESK, postingWorld } from './posting-world.mjs';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail === '' ? '' : `\n        ${typeof detail === 'string' ? detail : JSON.stringify(detail)}`}`); fail++; }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const visa = (n, extra = {}) => ({ service: 'visa', state: 'imported', line: n + 1, source: 'visa-dec.xlsx',
  key: `ZZ100000${n}|umrah`, agentId: 'AG1', agentName: 'Test Agent One', posting: null, cost: null, importedAt: '2026-12-22T05:00:00.000Z',
  fields: { name: `Test Traveller ${n}`, passportNumber: `ZZ100000${n}`, nationality: '', country: '', dateOfBirth: '', passportExpiry: '',
    visaType: 'Umrah', gender: '', visaNumber: '', applicationDate: '', issueDate: '', visaExpiry: '', travelDate: '', returnDate: '',
    group: '', agent: '', salePkr: 45000, note: '' }, errors: [], ...extra });
/** A Posting Center with three visas, "1", "2" and "3", of agent one. */
async function world() {
  const w = await postingWorld();
  for (const n of [1, 2, 3]) w.put(`postingRows/${n}`, visa(n));
  const post = (id, rate = 46000) => w.call(ACCOUNTS, '/admin/posting/post', { ids: [id], agentId: 'AG1', rates: { [id]: rate } });
  return { ...w, post, row: (id) => w.get(`postingRows/${id}`),
    save: (id, body, as = SALES) => w.call(as, '/admin/posting/update', { id, ...body }),
    choose: (ids, agentId, extra = {}) => w.call(SALES, '/admin/posting/allocate', { ids, agentId, ...extra }),
    /** What the agents owe, from the ledger. */
    owed: () => Object.fromEntries([...w.db.store].filter(([k, t]) => k.startsWith('finTxns/') && t.voucher === 'sale' && !t.voided)
      .map(([, t]) => [t.partyId, t.amountPkr])) };
}

console.log('\n1. a correction');
{
  const w = await world();
  w.meanwhile('postingRows/1', () => w.post('1'));
  const r = await w.save('1', { fields: { salePkr: '58000' } });
  const row = w.row('1');
  check('Accounts posts the row in the same moment: the correction is refused, and says on which invoice it is', r.status === 400
    && String(r.body.error).startsWith(`This row is posted (${(row.posting || {}).invoice}).`), r);
  check('the entry, its invoice and the ledger say the one price', row.fields.salePkr === 46000 && row.posting.amountPkr === 46000
    && w.get(`invoices/${row.posting.invoice}`).items[0].unitPkr === 46000 && same(w.owed(), { AG1: 46000 }), [row.fields.salePkr, row.posting, w.owed()]);
  const later = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: '1', fields: { nationality: 'Testland' } });
  check('so that a detail filled in later moves no money', later.status === 200 && same(w.owed(), { AG1: 46000 }), [later.body, w.owed()]);
  w.close();
}
{
  const w = await world();
  w.meanwhile('postingRows/1', () => w.save('1', { fields: { gender: 'Male' } }, VISA_DESK));
  const r = await w.save('1', { fields: { nationality: 'Testland' } });
  const { fields } = w.row('1');
  check('two desks fill in two boxes of one row: both stay', r.status === 200 && fields.nationality === 'Testland' && fields.gender === 'Male', fields);
  w.meanwhile('postingRows/2', async () => { w.db.store.delete('postingRows/2'); });
  const gone = await w.save('2', { fields: { nationality: 'Testland' } });
  check('the row is deleted in the same moment: that is said, and it does not come back', gone.status === 404
    && gone.body.error === 'That row no longer exists.' && !w.row('2'), gone);
  w.close();
}

console.log('\n2. an account for many rows');
{
  const w = await world();
  w.meanwhile('postingRows/2', () => w.post('2'));
  const r = await w.choose(['1', '2', '3'], 'AG2');
  const row = w.row('2');
  check('one of them is posted in the same moment: it stays with the account of its invoice', r.status === 200 && row.agentId === 'AG1'
    && w.get(`invoices/${row.posting.invoice}`).agentId === 'AG1' && same(w.owed(), { AG1: 46000 }), [r, row.agentId]);
  check('the others get the new one, and the answer counts them', same([r.body.done, r.body.skipped], [2, 1])
    && ['1', '3'].every((id) => w.row(id).agentId === 'AG2' && w.row(id).agentName === 'Test Agent Two'), r.body);
  w.close();
}
{
  const w = await world();
  w.meanwhile('postingRows/2', async () => { w.db.store.delete('postingRows/2'); });
  const r = await w.choose(['1', '2', '3'], 'AG2');
  check('one of them is deleted in the same moment: the others get their account all the same', r.status === 200
    && same([r.body.done, r.body.skipped], [2, 1]) && ['1', '3'].every((id) => w.row(id).agentId === 'AG2') && !w.row('2'), r);
  w.close();
}
{
  const w = await world();
  w.meanwhile('postingRows/3', () => w.post('3'));
  const r = await w.choose(['1', '3'], '', { reject: true });
  check('nor is a row set aside that has just been posted', r.status === 200 && same([r.body.done, r.body.skipped], [1, 1])
    && w.row('3').state === 'imported' && !!w.row('3').posting && w.row('1').state === 'rejected', [r.body, w.row('3').state]);
  // As many as may be ticked at once.
  const many = Array.from({ length: 450 }, (_, n) => `m${n}`);
  for (const [n, id] of many.entries()) w.put(`postingRows/${id}`, visa(4, { line: n + 2, key: `m${n}`, agentId: '', agentName: '' }));
  const all = await w.choose(many, 'AG2');
  check('450 rows at once all get it', all.status === 200 && all.body.done === 450 && many.every((id) => w.row(id).agentId === 'AG2'), all.body);
  w.close();
}

console.log('\n3. the same rows posted twice');
{
  /** The numbers of the invoices that are there: "0001 0002". */
  const numbers = (w) => [...w.db.store.keys()].filter((k) => k.startsWith('invoices/')).map((k) => k.slice(-4)).sort().join(' ');
  const press = (w, ids, extra = {}) => w.call(ACCOUNTS, '/admin/posting/post', { ids, agentId: 'AG1', rates: Object.fromEntries(ids.map((id) => [id, 46000])), ...extra });
  const nothing = (r) => r.status === 200 && r.body.postings.length === 0 && r.body.failed.length === 0;

  let w = await world();
  w.meanwhile('postingRows/1', () => press(w, ['1', '2']));
  let r = await press(w, ['1', '2']);
  check('the second press posts nothing, and says that they are posted', nothing(r) && r.body.already === 2 && same(w.owed(), { AG1: 92000 }), r.body);
  await press(w, ['3']);
  check('its number goes to the next invoice: none is missing in the books', numbers(w) === '0001 0002', numbers(w));
  w.close();

  w = await world();
  w.meanwhile('postingRows/1', () => w.choose(['1'], '', { reject: true }));
  r = await press(w, ['1']);
  check('a row that was set aside in the same moment: nothing is posted', nothing(r) && r.body.blocked.length === 1, r.body);
  await press(w, ['3']);
  check('nor is a number missing then', numbers(w) === '0001', numbers(w));
  w.close();

  // Somebody has drawn the next one already: it is theirs, and this one is gone.
  w = await world();
  const day = new Date().toISOString().slice(0, 10).replaceAll('-', '');
  w.meanwhile('postingRows/1', () => press(w, ['1', '2']));
  const run = w.db.runTransaction;
  let last = 0;
  w.db.runTransaction = async (fn) => {
    const out = await run(fn);
    // As soon as the second press has its number, another invoice draws one.
    const n = (w.get(`counters/invoices-${day}`) || {}).n || 0;
    if (n === 2 && !last) { last = 3; w.put(`counters/invoices-${day}`, { n: 3 }); }
    return out;
  };
  r = await press(w, ['1', '2']);
  w.db.runTransaction = run;
  await press(w, ['3']);
  check('a number is never given out twice: with a later one drawn, the lost one stays lost', nothing(r) && last === 3 && numbers(w) === '0001 0004', [r.body, numbers(w)]);
  w.close();

  // A rate of exchange that is not the day's is on record with the number of
  // the invoice it was meant for.
  w = await world();
  w.put(`fxDailyRates/${day.slice(0, 4)}-${day.slice(4, 6)}-${day.slice(6)}_SAR_PKR`, { from: 'SAR', to: 'PKR', rate: '77', status: 'approved' });
  const riyals = { rates: { 1: 46800 }, fx: { rates: { 1: { currency: 'SAR', amount: '600', rate: '78' } } }, roeReasons: { 'SAR|78': 'Agreed with the agent' } };
  w.meanwhile('postingRows/1', () => press(w, ['1']));
  r = await press(w, ['1'], riyals);
  await press(w, ['3']);
  const notes = [...w.db.store].filter(([k]) => k.startsWith('fxOverrides/')).map(([, x]) => String(x.document).slice(-4));
  check('nor is one that stands on the record of a rate', nothing(r) && same(notes, ['0002']) && numbers(w) === '0001 0003', [r.body, notes, numbers(w)]);
  w.close();
}

console.log(`\npostingmoment: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
