/**
 * Rooms that could not be read (review of 22 December, screens 5): a sheet
 * said "2 rooms", the booking failed for it and forgot what the sheet had
 * said. Any save of another field cleared the failure, the stay was posted
 * without its rooms, and its cost was worked out for one room.
 *
 *  1. the words of the sheet stay, and the row waits for a number;
 *  2. no save takes the question away but a whole number;
 *  3. a booking that failed for it before 22 December is asked the same;
 *  4. nor does the CEO's import let such a row post;
 *  5. a note stays until the field it speaks of changes.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingrooms.test.mjs
 *
 * Every name, hotel and amount is made up.
 */
import { createRequire } from 'node:module';
import { ACCOUNTS, postingWorld } from './posting-world.mjs';

const require = createRequire(import.meta.url);
const fi = require('../../functions/posting-full-import.js');
const sp = require('../../functions/service-posting.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail === '' ? '' : `\n        ${JSON.stringify(detail).slice(0, 900)}`}`); fail++; }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const HEAD = ['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests'];
const stay = (name, rooms, guests = '4') => [name, 'Sample Inn', 'Makkah', '2027-01-10', '2027-01-14', rooms, guests];
const [ONE, TWO] = ['Test Guest One', 'Test Guest Two'];
const WHY = 'Rooms "2 rooms" is not a whole number';
const SAR = { currency: 'SAR', rate: 77, effectiveDate: '2026-12-01', active: true };

/** A Posting Center with a sheet of [lines], and what a clerk does with it. */
async function world(lines = []) {
  const w = await postingWorld();
  w.put('settings/fxRates', { rates: [SAR] });
  const send = async (dryRun, table) => (await w.call(ACCOUNTS, '/admin/posting/import',
    { service: 'hotel', source: 'stays.xlsx', table: [HEAD, ...table], dryRun })).body;
  const checked = lines.length ? await send(true, lines) : null;
  if (lines.length) await send(false, lines);
  const rows = () => [...w.db.store].filter(([k]) => k.startsWith('postingRows/')).map(([k, v]) => ({ id: k.slice(12), ...v }));
  const idOf = (name) => rows().find((r) => r.fields.name === name).id;
  return { ...w, checked, send, rows, idOf, row: (name) => rows().find((r) => r.fields.name === name),
    shown: async (name) => (await w.call(ACCOUNTS, '/admin/posting/rows?service=hotel')).body.rows.find((r) => r.fields.name === name),
    save: (name, body) => w.call(ACCOUNTS, '/admin/posting/update', { id: idOf(name), fields: {}, ...body }),
    post: (name, extra = {}) => w.call(ACCOUNTS, '/admin/posting/post', { ids: [idOf(name)], agentId: 'AG1', rates: { [idOf(name)]: 40000 }, ...extra }) };
}
const invoiceOf = (w, r) => w.get(`invoices/${r.body.postings[0].invoice}`);
const facts = (item) => Object.fromEntries(item.details.map((d) => [d.l, d.v]));

console.log('\n1. the words of the sheet stay');
{
  const w = await world([stay(ONE, '2 rooms'), stay(TWO, '2', '2 adults')]);
  const [one, two] = w.checked.rows;
  check('the check says what the sheet has there, and takes no number from it', same(one.unread, { rooms: '2 rooms' }) && one.fields.rooms === 0
    && one.notes.includes(`${WHY}.`) && !one.errors.length && w.checked.count.valid === 2, one);
  check('guests that cannot be read are said in the same way, and hold nothing', same(two.unread, { guests: '2 adults' })
    && same(two.notes, ['Guests "2 adults" not read; fill in later.']), two);
  const shown = await w.shown(ONE);
  check('in the list the row waits, with the reason and the words', same(shown.unread, { rooms: '2 rooms' }) && shown.fields.rooms === 0
    && shown.state === 'imported' && shown.reasons.includes(WHY) && shown.block.includes(WHY) && !shown.notes.length, shown);
  const blank = await w.send(true, [stay('Test Guest Three', '-'), stay('Test Guest Four', 'N/A'), stay('Test Guest Five', '')]);
  check('a dash or "N/A" says nothing about rooms, like an empty cell', blank.rows.every((r) => same(r.unread, {}) && !r.notes.length), blank.rows);
  check('the other one does not wait for its guests', !(await w.shown(TWO)).reasons.some((r) => /Guests|Rooms/.test(r)), (await w.shown(TWO)).reasons);
  w.close();
}

console.log('\n2. nothing but a whole number answers it');
{
  const w = await world([stay(ONE, '2 rooms')]);
  for (const [what, body] of [['nothing changed', {}], ['the rate alone', { fields: { salePkr: '40000' } }], ['another field', { fields: { city: 'Madinah' } }],
    ['the empty box sent back', { fields: { rooms: '' } }], ['a 0 in it', { fields: { rooms: '0' } }], ['half a room', { fields: { rooms: '1.5' } }]]) {
    const r = await w.save(ONE, body);
    const shown = await w.shown(ONE);
    const words = body.fields?.rooms === '1.5' ? '1.5' : '2 rooms';
    check(`saved with ${what}: it still waits`, r.status === 200 && shown.unread.rooms === words && shown.reasons.includes(`Rooms "${words}" is not a whole number`), [r.body, shown.reasons]);
  }
  await w.save(ONE, { fields: { rooms: '2 rooms' } });
  const held = await w.post(ONE);
  check('it cannot be posted, and the refusal says why', !held.body.postings.length && held.body.blocked.length === 1
    && held.body.blocked[0].reason.includes(WHY) && ![...w.db.store.keys()].some((k) => k.startsWith('invoices/')), held.body);
  const P = { basis: 'perRoomNight', rate: '470', currency: 'SAR', roe: '77', roeReason: '' };
  const priced = await w.post(ONE, { rates: {}, pricing: { rates: { [w.idOf(ONE)]: P } } });
  check('a price per room says it once, and not that no rooms were stated', !priced.body.postings.length
    && priced.body.blocked[0].reason === WHY, priced.body.blocked);
  const done = await w.save(ONE, { fields: { rooms: '2' } });
  const shown = await w.shown(ONE);
  check('two rooms typed: the question is gone', done.status === 200 && same(shown.unread, {}) && shown.fields.rooms === 2 && !shown.reasons.some((r) => /Rooms/.test(r))
    && !w.row(ONE).notes.length, [shown.reasons, w.row(ONE).notes]);
  const posted = await w.post(ONE);
  check('and it is posted with its two rooms on the line', posted.body.postings.length === 1 && facts(invoiceOf(w, posted).items[0]).Rooms === '2', posted.body);
  w.close();
}

console.log('\n3. a booking that failed for it before');
{
  // As the console of before stored it: a failure, and a 0 for the rooms.
  const w = await world();
  const read = sp.cleanRow('hotel', Object.fromEntries(['name', 'hotel', 'city', 'checkIn', 'checkOut', 'rooms', 'guests'].map((k, i) => [k, stay(ONE, '0')[i]])));
  const { nights, ...fields } = read.fields;
  w.put('postingRows/old', { service: 'hotel', batch: 'B1', line: 2, key: '', state: 'failed', source: 'stays.xlsx', agentId: '', agentName: '',
    posting: null, fields, errors: [`${WHY}.`], importedAt: '2026-12-20T08:00:00.000Z' });
  check('it says what the sheet had', same((await w.shown(ONE)).unread, { rooms: '2 rooms' }), (await w.shown(ONE)).unread);
  const r = await w.save(ONE, { fields: { salePkr: '40000' } });
  const shown = await w.shown(ONE);
  check('saved with the rate alone it is no failure any more, and still waits for its rooms', r.status === 200 && shown.state === 'imported'
    && shown.reasons.includes(WHY) && shown.unread.rooms === '2 rooms', [r.body, shown.state, shown.reasons]);
  check('so it is not posted without them', !(await w.post(ONE)).body.postings.length);
  await w.save(ONE, { fields: { rooms: '2' } });
  check('with them it is', (await w.post(ONE)).body.postings.length === 1);
  w.close();
}
{
  // The console of before sent a whole row back, zeros and all.
  const row = { service: 'hotel', state: 'failed', errors: [`${WHY}.`], fields: { name: ONE, hotel: 'Sample Inn', rooms: 0, guests: 4 } };
  const again = sp.cleanRow('hotel', sp.typedOver(row, { ...row.fields, rooms: '0', city: 'Makkah' }));
  check('a window that sends every field back does not answer it either', again.fields.rooms === '2 rooms', again.fields);
}

console.log('\n4. the CEO\'s import');
{
  const day = { SAR: { rate: '77', source: 'daily', date: '2026-12-22' } };
  const AGENT = { id: 'AG1', name: 'Test Agent One', code: 'AG-0001' };
  const plan = (rooms, stored = []) => {
    const book = fi.readWorkbook([{ name: 'Hotel', table: [[...HEAD, 'Agent account', 'Selling rate', 'Selling currency', 'Selling basis'],
      [...stay(ONE, rooms), 'AG-0001', '40000', 'PKR', 'Total']] }]);
    const parties = { list: [AGENT], others: [], remembered: [], choices: new Map(), tabs: {} };
    return fi.plan(book, { settings: {}, agents: parties, vendors: { ...parties, list: [] }, reasons: {}, stored: new Map([['hotel', stored]]),
      invoices: new Map(), day, noRate: {}, today: '2026-12-22', at: '2026-12-22T08:00:00.000Z', who: { email: ACCOUNTS, name: 'Test Accounts' },
      nameOf: () => 'Test Accounts' }).rows[0];
  };
  const lost = plan('2 rooms');
  check('"2 rooms" holds the row, though the price is a total', lost.status === 'held' && same(lost.why, [WHY]) && lost.fields.rooms === '2 rooms', [lost.status, lost.why]);
  check('two rooms do not', plan('2').status === 'ready', plan('2').why);
  const team = { id: 'x', row: { service: 'hotel', state: 'imported', agentId: 'AG1', key: '', posting: null, notes: [],
    fields: { ...lost.fields, rooms: 2 } } };
  const kept = plan('2 rooms', [team]);
  check('the number the team has typed stays, and the check says so', kept.status === 'ready' && kept.fields.rooms === 2
    && kept.notes.includes('Rooms "2 rooms" not read; the row keeps 2.'), [kept.status, kept.notes]);
  const theirs = plan('', [{ ...team, row: { ...team.row, fields: { ...team.row.fields, rooms: '2 rooms' } } }]);
  check('a blank cell does not answer what the team\'s sheet left open', theirs.status === 'held' && same(theirs.why, [WHY]), [theirs.status, theirs.why]);
}

console.log('\n5. a note stays until the field it speaks of changes');
{
  const NOTES = ['Guests "2 adults" not read; fill in later.', 'Nights "tbc" not read; they follow from the dates.',
    'Sale 470 not taken: the Currency column says SAR.', 'Guest name is an agent\'s name. Is this the traveller?',
    'This guest name is on another row already (Sample Inn, 10 Jan 2027). Is this a second booking?'];
  const row = { service: 'hotel', state: 'imported', notes: NOTES, fields: { name: ONE, hotel: 'Sample Inn', city: '', checkIn: '2027-01-10',
    checkOut: '2027-01-14', rooms: 2, guests: 0, salePkr: 0 } };
  const gone = (typed) => {
    const c = sp.cleanRow('hotel', sp.typedOver(row, typed));
    const left = sp.notesLeft(row, c.fields, c.notes);
    return NOTES.map((n, i) => (left.includes(n) ? '' : i)).join('');
  };
  check('a corrected city or hotel answers none of them', gone({ city: 'Makkah' }) === '' && gone({ hotel: 'Another Inn' }) === '' && gone({}) === '');
  check('guests, a price and the name each answer their own', gone({ guests: '2' }) === '0' && gone({ salePkr: '5000' }) === '2' && gone({ name: TWO }) === '34',
    [gone({ guests: '2' }), gone({ salePkr: '5000' }), gone({ name: TWO })]);
  check('another check-in answers the word about the nights, and the one about another booking', gone({ checkIn: '2027-01-11' }) === '14', gone({ checkIn: '2027-01-11' }));
  const missing = { ...row, notes: ['Nights 5 in the sheet, but check-in or check-out is missing; fill in the dates.'], fields: { ...row.fields, checkIn: '', checkOut: '' } };
  const left = (typed) => { const c = sp.cleanRow('hotel', sp.typedOver(missing, typed)); return sp.notesLeft(missing, c.fields, c.notes).length; };
  check('that the dates are missing is said until both are there', left({ checkIn: '2027-01-10' }) === 1 && left({ checkIn: '2027-01-10', checkOut: '2027-01-15' }) === 0);
}

console.log(`\npostingrooms: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
