/**
 * Visa travelling dates (owner, 21 Dec): the template carries the
 * dates, a missing travel date is a fill-later reminder, the console is
 * shown the dates tracking reads, and the report counts dated visas and
 * names the ones without.
 *
 * And how a date changes: only when somebody changed it in the window
 * that saves, whichever window that is, and always in both places a
 * visa keeps it (the tracking record and the row's own fields).
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/visatraveldates.test.mjs
 *
 * Every name, passport and address here is made up.
 */
import { createRequire } from 'node:module';
import { ACCOUNTS, SALES, VIEWER, VISA_DESK, postingWorld } from './posting-world.mjs';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');
const vt = require('../../functions/visa-travel.js');
const tl = require('../../functions/traveller-lists.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

console.log('\n1. the dates of a visa, from the sheet to the report');
{
  const t = sp.template('visa');
  check('the visa template carries the travelling date columns',
    t[0].includes('Travel date') && t[0].includes('Return date'), t[0].join());
  check('a missing travel date is a fill-later reminder',
    sp.serviceOf('visa').need.includes('travelDate'));

  const dated = { service: 'visa', agentName: 'Test Agent One',
    fields: { name: 'Test Traveller One', passportNumber: 'ZZ0000001',
      visaType: 'Umrah', travelDate: '2026-12-24', returnDate: '2027-01-08',
      salePkr: 45000 },
    posting: { invoice: 'MF-INV-1', ref: 'MF-PST-1', amountPkr: 45000 } };
  const pub = sp.publicRow('1', dated, {}, 0);
  check('the console is shown the sheet\'s dates',
    pub.travel.departure === '2026-12-24' && pub.travel.return === '2027-01-08');
  // Typed-at-posting dates win over the row's own.
  const typed = sp.publicRow('1',
    { ...dated, travel: { departure: '2026-12-26', return: '2027-01-10' } }, {}, 0);
  check('dates typed at posting win over the sheet\'s', typed.travel.departure === '2026-12-26');

  const today = '2026-12-21';
  const r1 = vt.reportRow('1', dated, today);
  check('the report reads the same dates and counts the stay',
    r1.departure === '2026-12-24' && r1.return === '2027-01-08' && r1.plannedDays === 15);
  const undated = { ...dated,
    fields: { ...dated.fields, travelDate: '', returnDate: '' } };
  const r2 = vt.reportRow('2', undated, today);
  check('a visa without dates says so', r2.status === 'none');
  const sum = vt.summarise([r1, r2]);
  check('the report counts two visas: one upcoming, one missing its dates',
    sum.total === 2 && sum.missing === 1 && sum.upcoming === 1, JSON.stringify(sum));

  const checked = tl.validatePostUse({ invoice: 'MF-INV-1', service: 'Visa',
    travellers: [{ name: 'Test Traveller One', passportNumber: 'ZZ0000001',
      flightDate: '2026-12-24', returnDate: '2027-01-08' }] });
  check('a traveller used on a document may carry the dates', checked.ok
    && checked.value.travellers[0].travelDate === '2026-12-24'
    && checked.value.travellers[0].returnDate === '2027-01-08');

  // Description written at posting rides on the invoice line; an empty
  // description changes nothing.
  const note = 'Group of 3, hotel near Haram';
  check('the Description written at posting is on the invoice line',
    sp.invoiceItem('visa', dated, '1', note).details
      .some((d) => d.l === 'Description' && d.v === note));
  check('an empty one changes nothing',
    !sp.invoiceItem('visa', dated, '1', '').details.some((d) => d.l === 'Description'));
  check('and the console is shown it',
    sp.publicRow('1', { ...dated, posting: { ...dated.posting, description: note } }, {}, 0)
      .posting.description === note);
}

const who = { email: ACCOUNTS, name: 'Test Accounts' };
const ctx = { at: '2026-12-22T05:00:00.000Z', today: '2026-12-22' };
const D = '2027-01-10', R = '2027-01-25';
/** Typed at posting: only the tracking record has them. */
const TYPED = { fields: { travelDate: '', returnDate: '' }, travel: { departure: D, return: R, history: [{ text: 'Travel dates entered' }] } };
/** From the imported sheet: only the row's own fields have them. */
const SHEET = { fields: { travelDate: D, returnDate: R } };

console.log('\n2. a date changes only when somebody changed it (the audit\'s nine cases)');
{
  const same = { departure: D, return: R }, none = { departure: '', return: '' };
  const later = { ...TYPED, travel: { ...TYPED.travel, departure: '2027-01-15' } };
  for (const [name, row, sent, seen, want, changed] of [
    ['typed dates, rate only, from the new window', TYPED, same, same, [D, R], 0],
    ['typed dates, rate only, from a tab of the 15th change (empty dates)', TYPED, none, null, [D, R], 0],
    ['typed dates, rate only, from a tab of the 16th change', TYPED, same, null, [D, R], 0],
    ['typed dates, both cleared on purpose', TYPED, none, same, ['', ''], 2],
    ['sheet dates, both cleared on purpose', SHEET, none, same, ['', ''], 2],
    ['departure moved to 12 January', TYPED, { departure: '2027-01-12', return: R }, same, ['2027-01-12', R], 1],
    ['a card opened before the dates were saved, rate only', TYPED, none, none, [D, R], 0],
    ['a card opened with older dates, changed since, rate only', later, same, same, ['2027-01-15', R], 0],
    ['a save that says nothing about dates', TYPED, {}, null, [D, R], 0],
  ]) {
    const d = vt.saveDates ? vt.saveDates(row, sent, seen, who, ctx) : { changed: ['saveDates is missing'] };
    const after = { fields: { ...row.fields, ...(d.fields || {}) }, travel: d.travel || row.travel };
    const shown = sp.publicRow('x', { service: 'visa', ...after }, null, 0).travel;
    check(name, !d.error && d.changed.length === changed && shown.departure === want[0] && shown.return === want[1]
      && !!d.travel === changed > 0, JSON.stringify([d, shown]));
    if (changed) {
      check('  in both places, with one line in the travel history',
        after.fields.travelDate === want[0] && after.fields.returnDate === want[1]
        && after.travel.departure === want[0] && after.travel.return === want[1]
        && after.travel.history.length === ((row.travel || {}).history || []).length + 1, JSON.stringify(after));
    } else {
      check('  and nothing at all is written', d.travel === null && after.fields.travelDate === row.fields.travelDate
        && after.fields.returnDate === row.fields.returnDate, JSON.stringify(d));
    }
  }
  const wrong = vt.saveDates ? vt.saveDates(TYPED, { departure: '2027-02-10', return: R }, same, who, ctx) : {};
  check('a return before the departure is refused in words',
    wrong.error === 'The return date cannot be before the departure date.', JSON.stringify(wrong));
}

console.log('\n3. the three saves on the real routes');
const V = { service: 'visa', state: 'imported', key: 'ZZ0000001|umrah', agentId: 'AG1', agentName: 'Test Agent One',
  fields: { name: 'Test Traveller One', passportNumber: 'ZZ0000001', visaType: 'Umrah', gender: 'Male', salePkr: 45000 } };
const POSTED = { ref: 'MF-PST-1', invoice: 'MF-INV-1', amountPkr: 45000, by: ACCOUNTS, at: '2026-12-10T05:00:00.000Z' };
/** What a visa's row holds, in both places, and what every screen shows. */
const dates = (w, id) => {
  const r = w.get(`postingRows/${id}`);
  const t = r.travel || {};
  return { own: [r.fields.travelDate || '', r.fields.returnDate || ''], tracking: [t.departure || '', t.return || ''],
    shown: Object.values(sp.publicRow(id, r, null, 0).travel).slice(0, 2), history: (t.history || []).length };
};
const is = (d, pair) => [d.own, d.tracking, d.shown].every((x) => x[0] === pair[0] && x[1] === pair[1]);
{
  // Visa Travel Tracking, and the entry window when only dates changed.
  const w = await postingWorld();
  const save = (id, departure, ret, extra = {}) => w.call(VISA_DESK, '/admin/visa-travel',
    { id, op: 'dates', departure, return: ret, ...extra });
  w.put('postingRows/a', { ...V, posting: POSTED, fields: { ...V.fields, travelDate: D, returnDate: R } });
  let r = await save('a', D, '');
  check('clearing the return date that came from the sheet clears it', r.status === 200 && is(dates(w, 'a'), [D, ''])
    && r.body.row.status === 'incomplete', JSON.stringify([r.body.row && r.body.row.status, dates(w, 'a')]));
  r = await save('a', '', '');
  check('and so does clearing both', r.status === 200 && is(dates(w, 'a'), ['', '']) && r.body.row.status === 'none',
    JSON.stringify(dates(w, 'a')));
  w.put('postingRows/b', { ...V, ...TYPED, fields: { ...V.fields, travelDate: '', returnDate: '' }, posting: POSTED });
  w.updates.length = 0;
  r = await save('b', D, R);
  check('the same dates again write nothing', r.status === 200 && w.updates.length === 0 && dates(w, 'b').history === 1);
  // The window was opened at 10 to 25 January; a colleague moved the
  // return to 30 January; now only the departure is changed.
  await save('b', D, '2027-01-30');
  r = await save('b', '2027-01-12', R, { travelSeen: { departure: D, return: R } });
  check('a window opened earlier does not put its old return date back',
    r.status === 200 && is(dates(w, 'b'), ['2027-01-12', '2027-01-30']), JSON.stringify(dates(w, 'b')));
  r = await save('b', '2027-02-12', '2027-02-10');
  check('dates the wrong way round are refused and nothing is written',
    r.status === 400 && is(dates(w, 'b'), ['2027-01-12', '2027-01-30']), JSON.stringify(r.body));
  r = await save('b', '2027-01-14', '2027-01-30', { reason: 'ticket changed' });
  check('a reason typed with the dates is kept in the travel history',
    r.status === 200 && / — ticket changed$/.test((w.get('postingRows/b').travel.history.at(-1) || {}).text),
    JSON.stringify(w.get('postingRows/b').travel.history.at(-1)));
  w.put('postingRows/c', { ...V, posting: POSTED, fields: { ...V.fields, travelDate: '2026-11-10', returnDate: '2026-11-25' } });
  await w.call(VISA_DESK, '/admin/visa-travel', { id: 'c', op: 'returned', actual: '2026-11-26' });
  const returned = w.get('postingRows/c').travel.returned;
  r = await save('c', '2026-11-11', '2026-11-25');
  check('a visa that has returned keeps its confirmation when its dates change', r.status === 200
    && !!returned && JSON.stringify(w.get('postingRows/c').travel.returned) === JSON.stringify(returned)
    && is(dates(w, 'c'), ['2026-11-11', '2026-11-25']) && r.body.row.status === 'returned', JSON.stringify(r.body));
  check('the posting, the account and the amount were never written here',
    w.updates.every((u) => Object.keys(u.patch).every((k) => k === 'travel' || k.startsWith('fields.travelDate')
      || k.startsWith('fields.returnDate'))), JSON.stringify(w.updates.map((u) => Object.keys(u.patch))));
  w.close();
}
{
  // A visa that came back Unposted keeps its tracking dates.
  const w = await postingWorld();
  const back = () => w.put('postingRows/e', { ...V, ...TYPED, fields: { ...V.fields, travelDate: '', returnDate: '' },
    posting: null, agentId: '', agentName: '', reversals: [{ invoice: 'MF-INV-1', reason: 'back to Unposted' }] });
  const save = (fields, extra = {}) => w.call(ACCOUNTS, '/admin/posting/update', { id: 'e', fields, ...extra });
  const seen = { travelSeen: { departure: D, return: R } };
  back();
  let r = await save({ travelDate: '2027-02-01', returnDate: '2027-02-15' }, seen);
  check('a new date on a visa that came back is kept', r.status === 200 && r.body.errors.length === 0
    && is(dates(w, 'e'), ['2027-02-01', '2027-02-15']) && dates(w, 'e').history === 2, JSON.stringify(dates(w, 'e')));
  back();
  r = await save({ travelDate: '01/02/2027', returnDate: '15-Feb-2027' });
  check('also from an older tab, in any spelling a sheet may use', is(dates(w, 'e'), ['2027-02-01', '2027-02-15']),
    JSON.stringify(dates(w, 'e')));
  back();
  await save({ salePkr: '52000', travelDate: D, returnDate: R }, seen);
  await save({ salePkr: '52000', travelDate: '', returnDate: '' });
  await save({ salePkr: '52000' });
  check('a rate alone, from the new window, an older tab or with no dates at all, leaves them alone',
    w.get('postingRows/e').fields.salePkr === 52000 && JSON.stringify(dates(w, 'e'))
      === JSON.stringify({ own: ['', ''], tracking: [D, R], shown: [D, R], history: 1 }), JSON.stringify(dates(w, 'e')));
  back();
  await save({ travelDate: '', returnDate: '' }, seen);
  check('dates cleared on purpose stay cleared', is(dates(w, 'e'), ['', '']), JSON.stringify(dates(w, 'e')));

  back();
  r = await save({ travelDate: '30/02/2027', returnDate: R }, seen);
  check('a text that is not a date fails the row, in words, and is what the screen shows',
    r.body.errors.join() === 'Travel date "30/02/2027" is not a date.' && w.get('postingRows/e').state === 'failed'
    && dates(w, 'e').shown[0] === '30/02/2027', JSON.stringify([r.body, dates(w, 'e')]));
  r = await save({ travelDate: '2027-01-05', returnDate: R }, { travelSeen: { departure: '30/02/2027', return: R } });
  check('and the right date after it is kept in both places', r.body.errors.length === 0 && w.get('postingRows/e').state === 'imported'
    && is(dates(w, 'e'), ['2027-01-05', R]), JSON.stringify([r.body, dates(w, 'e')]));
  back();
  r = await save({ travelDate: '2027-02-10', returnDate: '2027-02-01' }, seen);
  check('dates the wrong way round fail the row as before, and are what the screen shows',
    r.body.errors.join() === 'Return date is before the travel date.'
    && dates(w, 'e').shown.join() === '2027-02-10,2027-02-01', JSON.stringify([r.body, dates(w, 'e')]));

  w.put('postingRows/t', { service: 'ticket', state: 'imported', key: 'x', agentId: '', agentName: '', posting: null,
    fields: { name: 'Test Traveller Two', sector: 'LHE-JED', pnr: 'TEST01', travelDate: D, salePkr: 1 } });
  await w.call(ACCOUNTS, '/admin/posting/update', { id: 't', fields: { travelDate: '2027-02-01' } });
  check('a ticket\'s travel date is its own field, and it gets no tracking record',
    w.get('postingRows/t').fields.travelDate === '2027-02-01' && !('travel' in w.get('postingRows/t')),
    JSON.stringify(w.get('postingRows/t')));
  w.close();
}

console.log('\n4. what the list tells the console');
{
  const w = await postingWorld();
  w.put('postingRows/a', { ...V, posting: POSTED, cost: { vendorId: 'V1', vendorName: 'Test Vendor One',
    costPkr: 30000, bill: 'MF-INV-1-COST-1' } });
  const list = async (email) => (await w.call(email, '/admin/posting/rows?service=visa')).body;
  const [acc, desk, sales, viewer] = [await list(ACCOUNTS), await list(VISA_DESK), await list(SALES), await list(VIEWER)];
  check('Accounts, the visa desk and Sales may set a visa\'s travelling dates; a login that only reads may not',
    acc.canSetDates === true && desk.canSetDates === true && sales.canSetDates === true && viewer.canSetDates === false,
    JSON.stringify([acc, desk, sales, viewer].map((b) => [b.canPost, b.canSetDates])));
  check('and that opens no posting and no cost to a desk', desk.canPost === false && desk.rows[0].cost === null
    && acc.rows[0].cost.costPkr === 30000, JSON.stringify(desk.rows));
  w.close();
}
{
  const r = sp.publicRow('x', { service: 'visa', fields: {}, posting: POSTED,
    travel: { returned: { actual: '2026-12-15', at: 'x', by: 'x' } } }, null, 0);
  check('a visa already Returned says so, so its missing dates raise no alarm', r.travel.returned === '2026-12-15',
    JSON.stringify(r.travel));
  check('and one that has not says nothing',
    sp.publicRow('x', { service: 'visa', fields: {}, travel: { returned: null } }, null, 0).travel.returned === '');
}

console.log('\n5. the dates picked in the Post window');
{
  const W = await postingWorld();
  const none = { travelDate: '', returnDate: '' };
  /** Three visas: without dates, with dates typed before, with the sheet's. */
  const three = () => {
    const row = (id, fields, extra = {}) => W.put(`postingRows/${id}`, { ...V, key: `ZZ000000${id}|umrah`,
      posting: null, agentId: '', agentName: '', fields: { ...V.fields, name: `Test Traveller ${id}`,
        passportNumber: `ZZ000000${id}`, ...fields }, ...extra });
    row('1', none);
    row('2', none, { travel: { departure: '2027-02-03', return: '2027-02-17', history: [{ text: 'Travel dates entered' }] } });
    row('3', { travelDate: '2027-03-05', returnDate: '2027-03-20' });
    return row;
  };
  const post = async (ids, travel) => (await W.call(ACCOUNTS, '/admin/posting/post', { ids, agentId: 'AG1', travel }));
  const shown = (...ids) => ids.map((id) => dates(W, id).shown.join('/')).join(' ');
  const all = ['1', '2', '3'];

  three();
  let r = await post(all, { departure: D, return: R, over: [] });
  check('fill the visa that has none, in its travel record', r.status === 200 && r.body.postings[0].rows === 3
    && shown('1') === `${D}/${R}` && dates(W, '1').history === 1, JSON.stringify([r.body, dates(W, '1')]));
  check('and leave the others their own, with no line in their history',
    shown('2', '3') === '2027-02-03/2027-02-17 2027-03-05/2027-03-20' && dates(W, '2').history === 1
    && dates(W, '3').history === 0, shown('2', '3'));
  const line = W.get(`invoices/${r.body.postings[0].invoice}`).items.map((i) => (i.details || []).map((d) => d.l).join()).join(' ');
  check('the invoice says what it said before: only the date the sheet gave', (line.match(/Travel date/g) || []).length === 1, line);

  three();
  r = await post(all, { departure: D, return: R, over: ['departure', 'return'] });
  check('go on all of them when the user says so, on the date the sheet gave as well',
    shown(...all) === [`${D}/${R}`, `${D}/${R}`, `${D}/${R}`].join(' ') && dates(W, '2').history === 2
    && is(dates(W, '3'), [D, R]), shown(...all));

  let row = three();
  row('2', none, { travel: { departure: '2027-01-08', return: '' } });
  r = await post(['1', '2'], { departure: '', return: R, over: [] });
  check('a box left empty takes no date away', shown('1', '2') === `/${R} 2027-01-08/${R}`, shown('1', '2'));

  row = three();
  row('1', { travelDate: D, returnDate: R });
  row('2', none, { travel: { departure: D, return: R } });
  r = await post(['1', '2'], { departure: '2027-01-12', return: '', over: ['departure'] });
  check('a date they had alike, changed in the window, is changed on each',
    shown('1', '2') === `2027-01-12/${R} 2027-01-12/${R}`, shown('1', '2'));
  row('1', { travelDate: D, returnDate: R });
  await post(['1'], { departure: '', return: '', over: ['departure', 'return'] });
  check('and cleared there on purpose, it is cleared', is(dates(W, '1'), ['', '']), JSON.stringify(dates(W, '1')));

  // A console from before it said on which visas the dates go.
  three();
  await post(all, { departure: D, return: R });
  check('an older window fills only what is empty too, when their dates differ',
    shown(...all) === `${D}/${R} 2027-02-03/2027-02-17 2027-03-05/2027-03-20`, shown(...all));
  row('1', { travelDate: D, returnDate: R });
  row('2', { travelDate: D, returnDate: R });
  await post(['1', '2'], { departure: '2027-01-12', return: '' });
  check('and changes, or clears, the dates the sheet gave them alike, as it showed them',
    ['1', '2'].every((id) => is(dates(W, id), ['2027-01-12', ''])), shown('1', '2'));
  row('1', { travelDate: D, returnDate: R }, { travel: { departure: '2027-01-14', return: R, history: [] } });
  row('2', { travelDate: D, returnDate: R });
  await post(['1', '2'], { departure: D, return: R });
  check('what it showed and sent back unchanged is no change: a date corrected in tracking since stays',
    shown('1', '2') === `2027-01-14/${R} ${D}/${R}` && dates(W, '1').history === 0, shown('1', '2'));
  row('2', none, { travel: { departure: D, return: '' } });
  await post(['2'], { departure: '', return: R });
  check('a date it did not show is not cleared by it', shown('2') === `${D}/${R}`, JSON.stringify(dates(W, '2')));
  row('2', none, { travel: { departure: D, return: R, history: [] } });
  await post(['2'], undefined);
  check('and a posting that says nothing about dates leaves them alone', shown('2') === `${D}/${R}` && dates(W, '2').history === 0,
    JSON.stringify(dates(W, '2')));

  row = three();
  row('2', none, { travel: { departure: '2027-02-10', return: '' } });
  r = await post(['1', '2'], { departure: D, return: R, over: [] });
  check('a return before the departure a visa has: it is posted, its dates stay, and the answer names it',
    r.body.postings[0].rows === 2 && shown('1', '2') === `${D}/${R} 2027-02-10/`
    && JSON.stringify(r.body.postings[0].datesRefused) === JSON.stringify([{ name: 'Test Traveller 2',
      reason: 'The departure date 10 Feb 2027 is there already. The return date cannot be before the departure date.' }]),
    JSON.stringify([r.body, shown('1', '2')]));
  three();
  r = await post(['1'], { departure: R, return: D, over: [] });
  check('dates the wrong way round are refused before anything is posted', r.status === 400
    && !W.get('postingRows/1').posting, JSON.stringify(r.body));
  W.close();
}

console.log(`\nvisatraveldates: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
