/**
 * One booking, one row (decisions of 22 December, after the audit found
 * travellers billed twice):
 *
 *  1. a row that becomes the twin of another one with the pencil or in Edit
 *     is refused in words, until a person says they are two bookings;
 *  2. no twin is missed: held against every row of the service, one by one.
 *
 * The routes call these functions of functions/posting-twins.js; what stands
 * under [save] here is what a route has to do with them.
 *
 *   node tool/rules/postingtwins.test.mjs
 *
 * Every name, passport and number here is made up.
 */
import { createRequire } from 'node:module';
import { metered } from './mem-db.mjs';
import { ACCOUNTS, postingWorld } from './posting-world.mjs';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');
const tw = require('../../functions/posting-twins.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail === '' ? '' : `\n        ${typeof detail === 'string' ? detail : JSON.stringify(detail)}`}`); fail++; }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const WHO = { email: ACCOUNTS, name: 'Test Accounts' };
const AT = '2026-12-22T09:00:00.000Z';

/** A Posting Center, its rows, and the save of the pencil and of Edit as a route has to do it. */
async function world() {
  const w = await postingWorld();
  const rows = () => [...w.db.store].filter(([k]) => k.startsWith('postingRows/')).map(([k, v]) => ({ id: k.slice(12), ...v }));
  return { ...w, rows, row: (id) => w.get(`postingRows/${id}`),
    /** Imports [lines] under [heads] and answers the ids in their order. */
    team: async (service, heads, lines, source = `${service}-dec.xlsx`) => {
      const before = new Set(rows().map((r) => r.id));
      const r = await w.call(ACCOUNTS, '/admin/posting/import', { service, source, table: [heads, ...lines], dryRun: false });
      if (r.status !== 200) throw new Error(JSON.stringify(r.body));
      return rows().filter((x) => !before.has(x.id)).sort((a, b) => a.line - b.line).map((x) => x.id);
    },
    /** What a route does: the refusal goes out as 409, else the patch is saved with the row. */
    save: async (id, typed, different, db = w.db) => {
      const row = w.get(`postingRows/${id}`);
      const { fields, errors, notes } = sp.cleanRow(row.service, sp.typedOver(row, typed));
      const next = { ...row, fields, errors, notes: sp.notesLeft(row, fields, notes), state: errors.length ? 'failed' : 'imported' };
      if (!errors.length) {
        const { refusal, patch } = await tw.twinsAtSave(db, { id, row: next, different, who: WHO, at: AT });
        if (refusal) return { status: 409, ...refusal };
        Object.assign(next, patch, { key: sp.SERVICES[row.service].key(fields) });
      }
      w.put(`postingRows/${id}`, next);
      return { status: 200, errors };
    } };
}
const VISA = ['Passenger name', 'Passport number', 'Visa type', 'Travel date'];
const visa = (n, day = '2027-01-10', type = 'Umrah') => [`Test Traveller ${n}`, `ZZ10000${String(n).padStart(2, '0')}`, type, day];

console.log('\n1. a row that is saved');
{
  const w = await world();
  const [one, twice] = await w.team('visa', VISA, [visa(1), visa(1)]);
  check('a row that is in the file twice has failed', w.row(twice).state === 'failed' && same(w.row(twice).errors, ['This row is in the file twice.']));
  const before = w.row(twice);
  const r = await w.save(twice, {});
  const words = 'row 2 of visa-dec.xlsx (Test Traveller 1, ZZ1000001, Umrah, 10 Jan 2027)';
  check('saving it does not make a second good row of it: the answer says which row it is, and nothing is saved', r.status === 409
    && r.error === `This is the same booking as ${words}. Nothing was saved.` && same(w.row(twice), before), r);
  check('the answer names the other one for the window', same(r.twins, [{ id: one, line: 2, source: 'visa-dec.xlsx', name: 'Test Traveller 1', invoice: '', agentName: '', words }]), r.twins);
  const p = await w.call(ACCOUNTS, '/admin/posting/post', { ids: [one], agentId: 'AG1', rates: { [one]: 45000 } });
  const { invoice } = p.body.postings[0];
  const again = await w.save(twice, { nationality: 'Testland' });
  check('posted by then, the answer says on which invoice and whose', again.error === `This is the same booking as ${words}, posted on ${invoice}. Nothing was saved.`
    && again.twins[0].invoice === invoice && again.twins[0].agentName === 'Test Agent One', again);
  const other = await w.save(twice, {}, ['somebody-else']);
  check('an answer about another row does not count', other.status === 409, other);
  const yes = await w.save(twice, {}, [one]);
  const now = w.row(twice);
  check('"a different booking": it goes in, and says who said so, when, and from which one', yes.status === 200 && now.state === 'imported' && same(now.apart, [one])
    && same(now.history, [{ at: AT, by: ACCOUNTS, byName: 'Test Accounts', words: `A different booking from ${words}, posted on ${invoice}` }]), now);
  const shown = (await w.call(ACCOUNTS, '/admin/posting/rows?service=visa')).body.rows.find((x) => x.id === twice);
  check('the list has the name and the words', same(shown.history, [{ at: AT, by: 'Test Accounts', words: `A different booking from ${words}, posted on ${invoice}` }]), shown.history);
  const quiet = [await w.save(twice, { nationality: 'Testland' }), await w.save(one, { country: 'Testland' })];
  check('it is not asked again, neither of this one nor of the other', same(quiet.map((x) => x.status), [200, 200]) && w.row(twice).history.length === 1 && !w.row(one).history, quiet);
  w.close();
}
{
  // The pencil and Edit that make one booking of two, for every service.
  const w = await world();
  const cases = [
    ['visa', VISA, [visa(1), visa(2)], { passportNumber: 'ZZ1000001' }, 'This is the same booking as row 2 of visa-dec.xlsx (Test Traveller 1, ZZ1000001, Umrah, 10 Jan 2027). Nothing was saved.'],
    ['ticket', ['Passenger name', 'PNR', 'Ticket number', 'Travel date'], [['Test Traveller One', 'ZZTEST', '1570000000001', '2027-01-10'], ['Test Traveller Two', 'ZZTEST', '1570000000002', '2027-01-10']], { ticketNumber: '157 0000000001' },
      'This is the same booking as row 2 of ticket-dec.xlsx (Test Traveller One, PNR ZZTEST, ticket 1570000000001, 10 Jan 2027). Nothing was saved.'],
    ['hotel', ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Confirmation number'], [['Test Guest One', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', 'HCNTEST1'], ['Test Guest Two', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', 'HCNTEST1']], { name: 'TEST GUEST ONE' },
      'This is the same booking as row 2 of hotel-dec.xlsx (Test Guest One, Sample Tower Makkah, 10 Jan 2027, confirmation HCNTEST1). Nothing was saved.'],
    ['transport', ['Passenger name', 'Pickup', 'Drop-off', 'Date', 'Pickup time'], [['Test Traveller One', 'Jeddah Airport', 'Makkah', '2027-01-10', '14:30'], ['Test Traveller One', 'Jeddah Airport', 'Makkah', '2027-01-11', '14:30']], { date: '2027-01-10', time: '2:30 pm' },
      'This is the same booking as row 2 of transport-dec.xlsx (Test Traveller One, 10 Jan 2027, 14:30, Jeddah Airport, to Makkah). Nothing was saved.'],
    ['umrah', ['Pilgrim name', 'Passport number', 'Package', 'Travel date'], [['Test Pilgrim One', 'ZZ1000011', 'Economy Umrah', '2027-01-10'], ['Test Pilgrim One', 'ZZ1000011', 'Economy Umrah', '2027-06-10']], { travelDate: '2027-01-10' },
      'This is the same booking as row 2 of umrah-dec.xlsx (Test Pilgrim One, ZZ1000011, Economy Umrah, 10 Jan 2027). Nothing was saved.'],
    ['tour', ['Traveller name', 'Destination', 'Travel date'], [['Test Traveller One', 'Sampleland', '2027-01-10'], ['Test Traveller Two', 'Sampleland', '2027-01-10']], { name: 'Test  Traveller One' },
      'This is the same booking as row 2 of tour-dec.xlsx (Test Traveller One, Sampleland, 10 Jan 2027). Nothing was saved.'],
  ];
  for (const [service, heads, lines, typed, error] of cases) {
    const [, two] = await w.team(service, heads, lines);
    const r = await w.save(two, typed);
    check(`${service}: two bookings are not made one without a word`, r.status === 409 && r.error === error, r);
    const fine = await w.save(two, { note: 'window seat' });
    check(`${service}: and nobody is asked about a booking that is one of its own`, fine.status === 200, fine);
  }
  w.close();
}
{
  // One of the two says less: it may be that one, and it is asked.
  const w = await world();
  const TICKET = ['Passenger name', 'PNR', 'Ticket number', 'Route', 'Travel date'];
  const [full, short, back, third] = await w.team('ticket', TICKET, [['Test Traveller One', 'ZZTEST', '1570000000001', 'LHE-JED', '2027-01-10'], ['Test Traveller Two', 'ZZTEST', '', 'LHE-JED', '2027-01-10'],
    ['Test Traveller One', 'ZZTEST', '1570000000002', 'JED-LHE', '2027-01-24'], ['Test Traveller Three', '', '', '', '2027-01-10']]);
  const r = await w.save(short, { name: 'Test Traveller One' });
  check('a ticket without its number is asked about, and only the one of that day is named', r.status === 409 && same(r.twins.map((x) => x.id), [full])
    && r.error === 'This looks like the booking of row 2 of ticket-dec.xlsx (Test Traveller One, PNR ZZTEST, ticket 1570000000001, LHE-JED, 10 Jan 2027). Nothing was saved.', r);
  const bare = await w.save(third, { name: 'Test Traveller One' });
  check('one that says who and when and nothing else is asked about too', bare.status === 409 && same(bare.twins.map((x) => x.id), [full]), bare);
  const leg = await w.save(back, { baggage: '30 kg' });
  check('the ticket back is another ticket, and so is another number in the same PNR', leg.status === 200, leg);
  // Two of them at once: each is asked about by itself.
  const [a, b] = await w.team('ticket', TICKET, [['Test Traveller Four', 'ZZAAAA', '', '', '2027-02-10'], ['Test Traveller Four', 'ZZBBBB', '', '', '2027-02-10']]);
  const [c] = await w.team('ticket', TICKET, [['Test Traveller Five', '', '', '', '2027-02-10']], 'ticket-jan.xlsx');
  const both = await w.save(c, { name: 'Test Traveller Four' });
  check('two rows may be the one: both are named', both.status === 409 && same(both.twins.map((x) => x.id), [a, b])
    && both.error === 'This looks like the booking of row 2 of ticket-dec.xlsx (Test Traveller Four, PNR ZZAAAA, 10 Feb 2027) and row 3 of ticket-dec.xlsx (Test Traveller Four, PNR ZZBBBB, 10 Feb 2027). Nothing was saved.', both);
  const half = await w.save(c, { name: 'Test Traveller Four' }, [a]);
  check('an answer about one of them leaves the question about the other', half.status === 409 && same(half.twins.map((x) => x.id), [b]), half);
  const said = await w.save(c, { name: 'Test Traveller Four' }, [a, b]);
  check('and with both answered it goes in', said.status === 200 && same(w.row(c).apart, [a, b]) && w.row(c).history.length === 1, w.row(c));
  w.close();
}
{
  // Who is no twin.
  const w = await world();
  const [one, second, tourist] = await w.team('visa', VISA, [visa(1), visa(1, '2027-06-10'), visa(1, '2027-01-10', 'Tourist')]);
  check('a second visa for another date is one of its own, and so is another kind of visa', same([(await w.save(one, { country: 'Testland' })).status, (await w.save(second, { country: 'Testland' })).status, (await w.save(tourist, { country: 'Testland' })).status], [200, 200, 200]));
  const near = await w.save(second, { travelDate: '2027-01-10' });
  check('moved to the date of the first one it is the first one', near.status === 409 && same(near.twins.map((x) => x.id), [one]), near);
  const none = await w.save(second, { travelDate: '' });
  check('without a date it may be the first one, and that is asked', none.status === 409 && /^This looks like the booking of row 2 of /.test(none.error), none);
  const word = await w.save(tourist, { visaType: 'Umrah Visa' });
  check('"Umrah Visa" is "Umrah"', word.status === 409 && same(word.twins.map((x) => x.id), [one]), word);
  // The first one's date is moved in the tracking; its sheet still says the old one.
  await w.call('visa.desk@example.test', '/admin/visa-travel', { id: one, op: 'dates', departure: '2027-03-01', return: '' });
  const old = await w.save(second, { travelDate: '2027-01-10' });
  check('a visa is known by the date it had before the tracking moved it', old.status === 409 && same(old.twins.map((x) => x.id), [one]) && /1 Mar 2027/.test(old.error), old);
  const [pilgrim] = await w.team('umrah', ['Pilgrim name', 'Passport number', 'Package', 'Travel date'], [['Test Traveller 1', 'ZZ1000001', 'Economy Umrah', '2027-03-01']]);
  check('the same passport in another service is another booking', (await w.save(pilgrim, { roomType: 'Quad' })).status === 200);
  const [three, four] = await w.team('visa', VISA, [visa(3), visa(4)]);
  await w.call(ACCOUNTS, '/admin/posting/allocate', { ids: [three], reject: true });
  check('a row that was set aside holds nobody back', (await w.save(four, { passportNumber: 'ZZ1000003' })).status === 200, w.row(four));
  const bad = await w.save(second, { passportNumber: '' });
  check('a row that is no good one is not looked for: it says what is missing', bad.status === 200 && same(bad.errors, ['Passport number is missing.']), bad);
  w.close();
}

console.log('\n2. no twin is missed, and few rows are read for it');
{
  // Rows of every service with odd spellings and gaps, stored in one heap.
  let seed = Number(process.env.SEED) || 20261222;
  const next = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; };
  const pick = (l) => l[Math.floor(next() * l.length)];
  const spelled = (v) => pick([v, v, v, v.toUpperCase(), v.toLowerCase()]);
  const some = (v, chance = 0.7) => (next() < chance ? v : '');
  const names = ['Test Traveller One', 'Test Traveller Two', 'Test Traveller Three', 'علی رضا'];
  const days = ['2027-01-10', '2027-01-11', '2027-06-10'];
  const make = {
    visa: () => ({ name: spelled(pick(names)), passportNumber: pick(['ZZ1000001', 'ZZ1000002']), visaType: spelled(pick(['Umrah', 'Umrah Visa', 'Tourist'])), travelDate: some(pick(days)) }),
    ticket: () => ({ name: spelled(pick(names)), pnr: spelled(some(pick(['ZZTEST', 'ZZBACK']))), ticketNumber: some(pick(['1570000000001', '1570000000002']), 0.4), sector: some(pick(['LHE-JED', 'LHE JED', 'JED-LHE'])), travelDate: some(pick(days)) }),
    hotel: () => ({ name: spelled(pick(names)), hotel: spelled(pick(['Sample Tower Makkah', 'Sample Plaza Madinah'])), checkIn: some(pick(days)), confirmationNumber: spelled(some(pick(['HCNTEST1', 'HCNTEST2']), 0.5)) }),
    transport: () => ({ name: spelled(pick(names)), pickup: some(spelled(pick(['Jeddah Airport', 'Makkah']))), dropoff: some(spelled(pick(['Makkah', 'Madinah']))), date: some(pick(days)), time: some(pick(['14:30', '2:30 pm', '14.30', '09:00', '0.604166666666667'])) }),
    umrah: () => ({ name: spelled(pick(names)), passportNumber: pick(['ZZ1000001', 'ZZ1000002']), package: spelled(pick(['Economy Umrah', 'Hajj 2027'])), travelDate: some(pick(days)) }),
    tour: () => ({ name: spelled(pick(names)), destination: spelled(pick(['Sampleland', 'Testland'])), travelDate: some(pick(days)), passportNumber: some('ZZ1000001', 0.3) }),
  };
  const w = await world();
  const all = [];
  for (const service of Object.keys(make)) {
    for (let i = 0; i < 120; i++) {
      const { fields } = sp.cleanRow(service, make[service]());
      const row = { service, state: 'imported', batch: 'B1', line: i + 2, source: 'made-up.xlsx', key: sp.SERVICES[service].key(fields), fields, errors: [], notes: [], importedAt: AT };
      all.push({ id: `${service}-${i}`, row });
      w.put(`postingRows/${service}-${i}`, row);
    }
  }
  const missed = [], wrong = [];
  let twins = 0;
  for (const x of all) {
    const f = tw.whoIs(x.row.service, x.row);
    const want = all.filter((o) => o !== x && o.row.service === x.row.service && tw.agree(tw.LIKE, x.row.service, f, tw.whoIs(o.row.service, o.row))).map((o) => o.id).sort();
    const r = await tw.twinsAtSave(w.db, { id: x.id, row: x.row, who: WHO, at: AT });
    const got = (r.refusal ? r.refusal.twins : []).map((t) => t.id).sort();
    twins += want.length;
    want.filter((id) => !got.includes(id)).forEach((id) => missed.push([x.id, x.row.fields, w.row(id).fields]));
    got.filter((id) => !want.includes(id)).forEach((id) => wrong.push([x.id, id]));
  }
  check(`${all.length} made-up rows with gaps and odd spellings, ${twins} pairs: every twin is found, and nobody else`, twins > 1000 && !missed.length && !wrong.length, `${missed.length} missed, ${wrong.length} wrong, the first: ${JSON.stringify(missed[0] || wrong[0])}`);
  // Both sides are asked the same: if A is B's twin, B is A's.
  const odd = all.filter((x) => all.some((o) => o !== x && o.row.service === x.row.service
    && !tw.agree(tw.LIKE, x.row.service, tw.whoIs(x.row.service, x.row), tw.whoIs(o.row.service, o.row)) !== !tw.agree(tw.LIKE, x.row.service, tw.whoIs(o.row.service, o.row), tw.whoIs(x.row.service, x.row))));
  check('whichever of the two is saved, the question is the same', !odd.length, odd.length);
  // Three thousand other visas: a save reads none of them.
  for (let i = 0; i < 3000; i++) {
    const { fields } = sp.cleanRow('visa', { name: `Test Other ${i}`, passportNumber: `ZZ2${String(i).padStart(6, '0')}`, visaType: 'Umrah', travelDate: '2027-01-10' });
    w.put(`postingRows/other-${i}`, { service: 'visa', state: 'imported', key: sp.SERVICES.visa.key(fields), fields, line: i + 2, source: 'big.xlsx' });
  }
  const db = metered(w.db);
  await tw.twinsAtSave(db, { id: 'other-5', row: w.row('other-5'), who: WHO, at: AT });
  check(`beside 3,000 other visas a save asks for ${db.reads} records`, db.reads < 12, db.reads);
  let queries = 0;
  await w.db.runTransaction((tx) => tw.twinsAtSave(w.db, { id: 'other-5', row: w.row('other-5'), who: WHO, at: AT, get: (q) => { queries++; return tx.get(q); } }));
  check('inside a transaction it reads through it', queries > 0, queries);
  w.close();
}

console.log(`\npostingtwins: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
