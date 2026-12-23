/**
 * One booking, one row (decisions of 22 December, after the audit found
 * travellers billed twice):
 *
 *  1. a row that becomes the twin of another one with the pencil or in Edit
 *     is refused in words, until a person says they are two bookings;
 *  2. no twin is missed: held against every row of the service, one by one;
 *  3. a sheet that knows more of a booking which is there is a question, in
 *     every service: fill it in, or a new one?
 *  4. and what is filled in is what the row lacked, and nothing else;
 *  5. clerks who import the same bookings again and again, on fuller and on
 *     poorer sheets, and correct rows in between: nobody is there twice, and
 *     nobody is lost.
 *
 * What is saved ([save]) and what is brought in ([bring]) goes through the
 * real routes.
 *
 *   node tool/rules/postingtwins.test.mjs
 *
 * Every name, passport and number here is made up.
 */
import { createRequire } from 'node:module';
import { metered } from './mem-db.mjs';
import { ACCOUNTS, VISA_DESK, postingWorld } from './posting-world.mjs';

const require = createRequire(import.meta.url);
const pi = require('../../functions/posting-import.js');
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
    /** The pencil's save, and Edit's for a row that is on an invoice, by their routes. */
    save: async (id, typed, different, as = ACCOUNTS) => {
      const door = w.get(`postingRows/${id}`).posting ? 'edit-posted' : 'update';
      const r = await w.call(as, `/admin/posting/${door}`, { id, fields: typed, ...(different ? { different } : {}) });
      return { status: r.status, ...r.body };
    },
    /** A sheet checked, or brought in, by the import's route, with the answers of the check window. */
    bring: async (service, table, { answers, dryRun = false, source = `${service}-jan.xlsx` } = {}) => {
      const r = await w.call(ACCOUNTS, '/admin/posting/import', { service, source, table, dryRun, ...(answers === undefined ? {} : { answers }) });
      if (r.status !== 200) throw new Error(JSON.stringify(r));
      return r.body;
    },
    /** What a sheet would fill in, before the route does it: the rows by their ids. */
    weigh: (service, table, answers) => {
      const docs = rows().filter((r) => r.service === service).map(({ id, ...row }) => ({ id, row }));
      return pi.importRows({ service, sheet: pi.readSheet(service, table), docs, accounts: new Map(), agencies: new Set(), who: WHO, at: AT,
        batch: 'B20261222090000TEST', source: `${service}-jan.xlsx`, answers });
    } };
}
const VISA = ['Passenger name', 'Passport number', 'Visa type', 'Travel date'];
/** [v] as somebody may write it: mostly as it is, or in capitals, or in small letters. */
const spelledAs = (v, chance) => (chance < 0.6 ? v : chance < 0.8 ? v.toUpperCase() : v.toLowerCase());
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
    && now.history.length === 1 && !!Date.parse(now.history[0].at) && same({ ...now.history[0], at: '' }, { at: '', by: ACCOUNTS, byName: 'Test Accounts', words: `A different booking from ${words}, posted on ${invoice}` }), now);
  const shown = (await w.call(ACCOUNTS, '/admin/posting/rows?service=visa')).body.rows.find((x) => x.id === twice);
  check('the list has the name and the words', same(shown.history, [{ at: now.history[0].at, by: 'Test Accounts', words: `A different booking from ${words}, posted on ${invoice}` }]), shown.history);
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
  const [blank] = await w.team('visa', VISA, [visa(5, '')], 'visa-feb.xlsx');
  const none = await w.save(blank, { passportNumber: 'ZZ1000001' });
  check('without a date it may be either of them, and that is asked', none.status === 409 && /^This looks like the booking of row 2 of visa-dec\.xlsx .* and row 3 of visa-dec\.xlsx /.test(none.error)
    && same(none.twins.map((x) => x.id), [one, second]), none);
  const word = await w.save(tourist, { visaType: 'Umrah Visa' });
  check('"Umrah Visa" is "Umrah"', word.status === 409 && same(word.twins.map((x) => x.id), [one]), word);
  // The first one's date is moved in the tracking; its sheet still says the old one.
  await w.call(VISA_DESK, '/admin/visa-travel', { id: one, op: 'dates', departure: '2027-03-01', return: '' });
  const old = await w.save(second, { travelDate: '2027-01-10' });
  check('a visa is known by the date it had before the tracking moved it', old.status === 409 && same(old.twins.map((x) => x.id), [one]) && /1 Mar 2027/.test(old.error), old);
  const [pilgrim] = await w.team('umrah', ['Pilgrim name', 'Passport number', 'Package', 'Travel date'], [['Test Traveller 1', 'ZZ1000001', 'Economy Umrah', '2027-03-01']]);
  check('the same passport in another service is another booking', (await w.save(pilgrim, { roomType: 'Quad' })).status === 200);
  const [three, four] = await w.team('visa', VISA, [visa(3), visa(4)]);
  await w.call(ACCOUNTS, '/admin/posting/allocate', { ids: [three], reject: true });
  check('a row that was set aside holds nobody back', (await w.save(four, { passportNumber: 'ZZ1000003' })).status === 200, w.row(four));
  const cleared = await w.save(second, { travelDate: '' });
  check('a date that is taken off again does not make it the first one: the tracking knows the day it had', cleared.status === 200 && w.row(second).fields.travelDate === '', cleared);
  const bad = await w.save(second, { passportNumber: '' });
  check('a row that is no good one is not looked for: it says what is missing', bad.status === 400 && same(bad.errors, ['Passport number is missing.']) && !bad.twins, bad);
  w.close();
}

{
  // Edit, on entries that stand on an invoice: with it the invoice, the sale and the vendor bill would move.
  const w = await world();
  const [one, two, three] = await w.team('visa', VISA, [visa(1), visa(2), visa(3)]);
  const post = async (id, extra = {}) => (await w.call(ACCOUNTS, '/admin/posting/post', { ids: [id], agentId: 'AG1', rates: { [id]: 45000 }, ...extra })).body.postings[0].invoice;
  const [first, second] = [await post(one), await post(two, { costs: { [two]: { vendorId: 'V1', costPkr: 30000 } } })];
  const books = () => JSON.stringify([...w.db.store].filter(([k]) => /^(invoices|finTxns|postingRows)\//.test(k)));
  const before = books();
  const words = `row 2 of visa-dec.xlsx (Test Traveller 1, ZZ1000001, Umrah, 10 Jan 2027), posted on ${first}`;
  const r = await w.save(two, { passportNumber: 'ZZ1000001', salePkr: '47000' });
  check('Edit does not make a posted entry the same booking as another one without a word: nothing is saved, and the answer says which one it is', r.status === 409
    && r.error === `This is the same booking as ${words}. Nothing was saved.` && books() === before, r);
  check('with what the window needs to ask', same(r.twins, [{ id: one, line: 2, source: 'visa-dec.xlsx', name: 'Test Traveller 1', invoice: first, agentName: 'Test Agent One', words }]), r.twins);
  const yes = await w.save(two, { passportNumber: 'ZZ1000001', salePkr: '47000' }, [one]);
  const now = w.row(two);
  check('"a different booking": the entry, its invoice and its sale take the correction, and who said it stays with the entry', yes.status === 200 && now.fields.passportNumber === 'ZZ1000001'
    && now.posting.amountPkr === 47000 && w.get(`invoices/${second}`).items[0].unitPkr === 47000 && w.get(`finTxns/sale_${second}`).amountPkr === 47000
    && same(now.apart, [one]) && same(now.history.map((h) => [h.byName, h.words]), [['Test Accounts', `A different booking from ${words}`]]), [yes, now.apart, now.history]);
  const quiet = [await w.save(two, { nationality: 'Testland' }), await w.save(one, { nationality: 'Testland' })];
  check('and is not asked again, of either of them', same(quiet.map((x) => x.status), [200, 200]) && w.row(two).history.length === 1 && !w.row(one).history, quiet);
  const open = await w.save(three, { passportNumber: 'ZZ1000001' });
  check('a row that is not posted is held against the posted ones too: both are named', open.status === 409 && same(open.twins.map((x) => x.invoice), [first, second]), open);
  await post(three);
  const day = await w.save(three, { passportNumber: 'ZZ1000001', travelDate: '2027-06-10' });
  check('another travel date typed in the same save makes it a visa of its own', day.status === 200 && w.row(three).travel.departure === '2027-06-10' && !w.row(three).apart, day);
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
  const names = ['Test Traveller One', 'Test Traveller Two', 'Test Traveller Three', 'ٹیسٹ مسافر'];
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

console.log('\n3. a sheet that knows more');
{
  // For each service: what the team has, what the fuller sheet says, and what it adds.
  const cases = [
    ['ticket', ['Passenger name', 'PNR', 'Ticket number', 'Route', 'Travel date'], ['Test Traveller One', 'ZZTEST', '', 'LHE-JED', '2027-01-10'], ['Test Traveller One', 'ZZTEST', '1570000000001', 'LHE-JED', '2027-01-10'],
      '(Test Traveller One, PNR ZZTEST, LHE-JED, 10 Jan 2027)', [{ key: 'ticketNumber', label: 'Ticket number', value: '1570000000001' }]],
    ['ticket', ['Passenger name', 'PNR', 'Ticket number', 'Route', 'Travel date'], ['Test Traveller Two', '', '', '', '2027-01-10'], ['TEST TRAVELLER TWO', 'ZZTEST', '1570000000002', 'LHE-JED', '10/01/2027'],
      '(Test Traveller Two, 10 Jan 2027)', [{ key: 'pnr', label: 'PNR', value: 'ZZTEST' }, { key: 'ticketNumber', label: 'Ticket number', value: '1570000000002' }, { key: 'sector', label: 'Route', value: 'LHE-JED' }]],
    ['hotel', ['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Confirmation number'], ['Test Guest One', 'Sample Tower Makkah', '', '2027-01-10', '', '', ''], ['Test Guest One', 'Sample Tower, Makkah', 'Makkah', '2027-01-10', '2027-01-14', '2', 'HCNTEST1'],
      '(Test Guest One, Sample Tower Makkah, 10 Jan 2027)', [{ key: 'city', label: 'City', value: 'Makkah' }, { key: 'checkOut', label: 'Check-out', value: '14 Jan 2027' }, { key: 'rooms', label: 'Rooms', value: '2' }, { key: 'confirmationNumber', label: 'Confirmation number', value: 'HCNTEST1' }]],
    ['hotel', ['Guest name', 'Hotel', 'Check-in', 'Confirmation number'], ['Test Guest Two', 'Sample Tower Makkah', '', 'HCNTEST2'], ['Test Guest Two', 'Sample Tower Makkah', '2027-01-10', 'HCNTEST2'],
      '(Test Guest Two, Sample Tower Makkah, confirmation HCNTEST2)', [{ key: 'checkIn', label: 'Check-in', value: '10 Jan 2027' }]],
    ['transport', ['Passenger name', 'Pickup', 'Drop-off', 'Date', 'Pickup time'], ['Test Traveller One', 'Jeddah Airport', 'Makkah', '2027-01-10', ''], ['Test Traveller One', 'Jeddah Airport', 'Makkah', '2027-01-10', '14:30'],
      '(Test Traveller One, 10 Jan 2027, Jeddah Airport, to Makkah)', [{ key: 'time', label: 'Time', value: '14:30' }]],
    ['umrah', ['Pilgrim name', 'Passport number', 'Package', 'Travel date'], ['Test Pilgrim One', 'ZZ1000011', 'Economy Umrah', ''], ['Test Pilgrim One', 'ZZ1000011', 'Economy Umrah', '2027-01-10'],
      '(Test Pilgrim One, ZZ1000011, Economy Umrah)', [{ key: 'travelDate', label: 'Travel date', value: '10 Jan 2027' }]],
    ['tour', ['Traveller name', 'Destination', 'Travel date', 'Passengers'], ['Test Traveller One', 'Sampleland', '', ''], ['Test Traveller One', 'Sampleland', '2027-01-10', '4'],
      '(Test Traveller One, Sampleland)', [{ key: 'travelDate', label: 'Travel date', value: '10 Jan 2027' }, { key: 'passengers', label: 'Passengers', value: '4' }]],
    ['visa', VISA, ['Test Traveller One', 'ZZ1000001', 'Umrah', ''], ['Test Traveller One', 'ZZ1000001', 'Umrah', '2027-01-10'],
      '(Test Traveller One, ZZ1000001, Umrah)', [{ key: 'travelDate', label: 'Travel date', value: '10 Jan 2027' }]],
  ];
  for (const [service, heads, short, full, who, adds] of cases) {
    const w = await world();
    const [id] = await w.team(service, heads, [short]);
    const words = `Looks like the booking of row 2 of ${service}-dec.xlsx ${who}. Fill it in, or a new one?`;
    const [first] = short;
    const asked = await w.bring(service, [heads, full]);
    check(`${service}, "${adds.map((a) => a.label).join(', ')}" added: a question, and nothing is stored`, same(asked.rows[0].like, { id, line: 2, source: `${service}-dec.xlsx`, name: first, invoice: '', adds, answer: '', words })
      && asked.rows[0].already === words && same(asked.count, { total: 1, valid: 0, invalid: 0, duplicates: 1, asked: 1 }) && w.rows().length === 1 && !w.row(id).history, asked.rows[0]);
    const before = w.row(id);
    const fill = await w.bring(service, [heads, full], { answers: { 2: 'fill' } });
    const now = w.row(id);
    check('  "Fill it in": the row that is there gets it, and no second one is made', w.rows().length === 1 && same(fill.count, { total: 1, valid: 0, invalid: 0, duplicates: 1, filled: 1 }) && fill.rows[0].like.answer === 'fill'
      && fill.rows[0].already === `Fills in row 2 of ${service}-dec.xlsx.` && same(fill.left, [])
      && adds.every((a) => String(now.fields[a.key]).length > 0) && sp.serviceOf(service).fields.every(({ key }) => adds.some((a) => a.key === key) || same(now.fields[key], before.fields[key])), [fill, now.fields]);
    check('  the row says who filled it in, when, and from where', same(now.history.map((h) => [h.by, h.byName, !!Date.parse(h.at), h.words]), [[ACCOUNTS, 'Test Accounts', true, `Filled in from row 2 of ${service}-jan.xlsx: ${tw.listed(adds.map((a) => a.label), 'and')}`]]) && now.editedBy === ACCOUNTS, now.history);
    const again = [await w.bring(service, [heads, full]), await w.bring(service, [heads, short], { source: `${service}-dec.xlsx` })];
    check('  the fuller sheet once more, and the old one: known, and nothing is asked', same(again.map((x) => [x.rows[0].already, x.rows[0].like]), Array(2).fill(['Already imported.', undefined])) && w.rows().length === 1, again.map((x) => x.rows[0]));
    w.close();

    const v = await world();
    const [old] = await v.team(service, heads, [short]);
    const fresh = await v.bring(service, [heads, full], { answers: { 2: 'new' } });
    const made = v.rows().find((r) => r.id !== old) || {};
    check('  "A new one": it comes in as a row of its own, and says who said so', fresh.count.valid === 1 && !fresh.rows[0].already && fresh.rows[0].like.answer === 'new' && v.rows().length === 2 && same(made.apart, [old])
      && same((made.history || []).map((h) => [h.byName, h.words]), [['Test Accounts', `A different booking from row 2 of ${service}-dec.xlsx ${who}`]]) && !v.row(old).history, [fresh.rows[0], made]);
    const known = await v.bring(service, [heads, full]);
    const saved = [await v.save(old, { note: 'window seat' }), await v.save(made.id, { note: 'window seat' })];
    check('  and it is not asked about again: not by the same sheet, not by the pencil on either', known.rows[0].already === 'Already imported.' && v.rows().length === 2 && same(saved.map((x) => x.status), [200, 200]), [known.rows[0], saved]);
    v.close();
  }
}
{
  // Posted by then; the other way round; two that may be it; the last word on what an answer is.
  const w = await world();
  const TICKET = ['Passenger name', 'PNR', 'Ticket number', 'Route', 'Travel date'];
  const [id] = await w.team('ticket', TICKET, [['Test Traveller One', 'ZZTEST', '', 'LHE-JED', '2027-01-10']]);
  const p = await w.call(ACCOUNTS, '/admin/posting/post', { ids: [id], agentId: 'AG1', rates: { [id]: 145000 } });
  const { invoice } = p.body.postings[0];
  const full = [TICKET, ['Test Traveller One', 'ZZTEST', '1570000000001', 'LHE-JED', '2027-01-10']];
  const asked = await w.bring('ticket', full);
  check('on an invoice by then: a sheet does not change it, and the words say where that is written', same(asked.rows[0].like.adds, []) && asked.rows[0].like.invoice === invoice
    && asked.rows[0].already === `Looks like the booking of row 2 of ticket-dec.xlsx (Test Traveller One, PNR ZZTEST, LHE-JED, 10 Jan 2027), posted on ${invoice}. The same one, or a new one? The sheet also says Ticket number 1570000000001: that is written there with Edit.`, asked.rows[0]);
  const posted = w.row(id);
  const mine = await w.bring('ticket', full, { answers: { 2: 'fill' } });
  const { came, history, ...rest } = w.row(id);
  const { came: once, ...before } = posted;
  check('"The same one": the entry stays as it is, but for who said so, and nobody is billed twice', same(rest, before) && once.length === 1 && came.length === 2 && w.rows().length === 1 && mine.rows[0].already === `Already imported and posted (${invoice}).`
    && same(history.map((h) => [h.by, h.byName, h.words]), [[ACCOUNTS, 'Test Accounts', 'The same booking as row 2 of ticket-jan.xlsx']]) && same(mine.left, []), [mine.rows[0], w.row(id)]);
  const quiet = await w.bring('ticket', full, { source: 'ticket-feb.xlsx' });
  check('and that sheet is not asked about again', quiet.rows[0].already === `Already imported and posted (${invoice}).` && !quiet.rows[0].like && w.row(id).history.length === 1, quiet.rows[0]);
  // A poorer sheet of a booking that is there.
  const [rich] = await w.team('ticket', TICKET, [['Test Traveller Two', 'ZZTEST', '1570000000002', 'LHE-JED', '2027-01-10']]);
  const poor = await w.bring('ticket', [TICKET, ['Test Traveller Two', 'ZZTEST', '', '', '']]);
  check('a sheet that knows less is asked about too, and has nothing to add', poor.rows[0].like.id === rich && same(poor.rows[0].like.adds, []) && poor.rows[0].already.endsWith('The same one, or a new one?') && w.rows().length === 2, poor.rows[0]);
  const same1 = await w.bring('ticket', [TICKET, ['Test Traveller Two', 'ZZTEST', '', '', '']], { answers: { 2: 'fill' } });
  const same2 = await w.bring('ticket', [TICKET, ['Test Traveller Two', 'ZZTEST', '', '', '']]);
  check('"The same one" of it makes no row, and is remembered', w.rows().length === 2 && same1.rows[0].already === 'Already imported.' && w.row(rich).history.length === 1 && !same2.rows[0].like && same2.rows[0].already === 'Already imported.', [same1.rows[0], same2.rows[0]]);
  // Two rows of the team may be the one.
  const [a, b] = await w.team('ticket', TICKET, [['Test Traveller Three', 'ZZAAAA', '', '', '2027-02-10'], ['Test Traveller Three', 'ZZBBBB', '', '', '2027-02-10']]);
  const three = [TICKET, ['Test Traveller Three', '', '1570000000003', 'LHE-JED', '2027-02-10']];
  const { like } = (await w.bring('ticket', three)).rows[0];
  check('two rows may be the one: both are named, for asked about one alone a clerk would make a third', like.id === a && same(like.others.map((o) => [o.id, o.line, o.words, o.adds.map((x) => x.key)]), [[b, 3, 'row 3 of ticket-dec.xlsx (Test Traveller Three, PNR ZZBBBB, 10 Feb 2027)', ['ticketNumber', 'sector']]])
    && like.words === 'Looks like the booking of row 2 of ticket-dec.xlsx (Test Traveller Three, PNR ZZAAAA, 10 Feb 2027) or row 3 of ticket-dec.xlsx (Test Traveller Three, PNR ZZBBBB, 10 Feb 2027). Which one is it, or is it a new one?', like);
  const picked = await w.bring('ticket', three, { answers: { 2: b }, dryRun: true });
  check('the answer may be the second one: it is that one that is filled in', picked.rows[0].like.answer === b && picked.rows[0].already === 'Fills in row 3 of ticket-dec.xlsx.' && same(w.weigh('ticket', three, { 2: b }).fills.map((x) => x.id), [b]), picked.rows[0]);
  const one = await w.bring('ticket', three, { answers: { 2: a }, dryRun: true });
  // Between the check and the import somebody brings in a row that looks more like it: "fill" would mean that one now.
  w.put('postingRows/since', { ...w.row(a), fields: { ...w.row(a).fields, sector: 'LHE-JED' }, came: [] });
  const [word, id2] = [w.weigh('ticket', three, { 2: 'fill' }), w.weigh('ticket', three, { 2: a })];
  const asId = await w.bring('ticket', three, { answers: { 2: a }, dryRun: true });
  w.db.store.delete('postingRows/since');
  check('the id of the first one is an answer too, and still means that one when another row has come in since', one.rows[0].like.answer === 'fill' && same(w.weigh('ticket', three, { 2: a }).fills.map((x) => x.id), [a])
    && asId.rows[0].like.id === 'since' && asId.rows[0].like.answer === a && same(word.fills.map((x) => x.id), ['since']) && id2.rows[0].like.id === 'since' && id2.rows[0].like.answer === a && same(id2.fills.map((x) => x.id), [a]), [one.rows[0].like, word.fills, id2.rows[0].like, id2.fills]);
  const two = await w.bring('ticket', three, { answers: { 2: 'new' } });
  const made = w.rows().find((r) => r.fields.ticketNumber === '1570000000003');
  check('"A new one" beside two that may be it: it is another one than both', two.count.valid === 1 && same([...made.apart].sort(), [a, b].sort()) && / and row 3 of /.test(made.history[0].words), made);
  for (const [what, answers] of [['another word', { 2: 'yes' }], ['a row it is not like', { 2: id }], ['a list', ['fill']], ['text', 'fill'], ['another row\'s answer', { 3: 'fill' }], ['nothing', null], ['a word every object has', { constructor: 'fill' }]]) {
    const r = await w.bring('ticket', [TICKET, ['Test Traveller Two', 'ZZTEST', '', 'LHE-JED', '']], { answers, dryRun: true });
    check(`  ${what} is no answer`, r.rows[0].like.answer === '' && r.count.asked === 1, r.rows[0].like);
  }
  w.close();
}
{
  // Who is no question at all, and a second visa.
  const w = await world();
  const TICKET = ['Passenger name', 'PNR', 'Ticket number', 'Route', 'Travel date'];
  await w.team('ticket', TICKET, [['Test Traveller One', 'ZZTEST', '1570000000001', 'LHE-JED', '2027-01-10']]);
  const others = await w.bring('ticket', [TICKET, ['Test Traveller One', 'ZZTEST', '1570000000002', 'JED-LHE', '2027-01-24'], ['Test Traveller Two', 'ZZTEST', '', 'LHE-JED', '2027-01-10'], ['Test Traveller One', 'ZZBACK', '', 'LHE-JED', '2027-01-10']], { dryRun: true });
  check('the way back, another traveller of the PNR and another PNR on that day are bookings of their own', others.count.valid === 3 && !others.rows.some((r) => r.like), others.rows.map((r) => r.like));
  const [one] = await w.team('visa', VISA, [['Test Traveller One', 'ZZ1000001', 'Umrah', '']]);
  const p = await w.call(ACCOUNTS, '/admin/posting/post', { ids: [one], agentId: 'AG1', rates: { [one]: 45000 } });
  const { invoice } = p.body.postings[0];
  const second = await w.bring('visa', [VISA, ['Test Traveller One', 'ZZ1000001', 'Umrah', '2027-06-10']], { answers: { 2: 'new' } });
  check('a second visa beside a posted one without a date: "A new one" lets it in, with the note that says which the first is', second.count.valid === 1 && same(second.rows[0].notes, [`Same passport as ${invoice}, no travel date.`]), second.rows[0]);
  const kind = await w.bring('visa', [VISA, ['Test Traveller One', 'ZZ1000001', 'Umrah Visa', '2027-06-10']], { dryRun: true });
  check('"Umrah Visa" for the same day is that one, without a question', kind.rows[0].already === 'Already imported.' && !kind.rows[0].like, kind.rows[0]);
  w.close();
}

{
  // The name was typed wrong and corrected here; the sheet still has it, and more columns by now (audit, posting-E1).
  const w = await world();
  const TICKET = ['Passenger name', 'PNR', 'Ticket number', 'Travel date'];
  const [id] = await w.team('ticket', TICKET, [['Test Traveler One', 'ZZTEST', '', '2027-01-10']]);
  await w.save(id, { name: 'Test Traveller One' });
  const full = [TICKET, ['Test Traveler One', 'ZZTEST', '1570000000001', '2027-01-10']];
  const asked = await w.bring('ticket', full);
  check('a fuller sheet with the old name is asked about, and the words say how he is called now', asked.rows[0].already === 'Looks like the booking of row 2 of ticket-dec.xlsx (Test Traveller One, PNR ZZTEST, 10 Jan 2027). Fill it in, or a new one?', asked.rows[0]);
  await w.bring('ticket', full, { answers: { 2: 'fill' } });
  await w.save(id, { name: 'Test Traveller Uno' });
  const again = [await w.bring('ticket', full), await w.bring('ticket', [TICKET, ['Test Traveler One', 'ZZTEST', '', '2027-01-10']])];
  check('every sheet it was on is known again, whatever is corrected later; the name stays as it was corrected', again.every((x) => x.rows[0].already === 'Already imported.' && !x.rows[0].like) && w.rows().length === 1 && w.row(id).fields.name === 'Test Traveller Uno' && w.row(id).fields.ticketNumber === '1570000000001', again.map((x) => x.rows[0]));
  // What was filled in since is no correction: another number is another ticket.
  const other = await w.bring('ticket', [TICKET, ['Test Traveler One', 'ZZTEST', '1570000000002', '2027-01-10']], { dryRun: true });
  check('another ticket number is another ticket all the same', other.count.valid === 1 && !other.rows[0].like, other.rows[0]);
  w.close();
}

console.log('\n4. what is filled in');
{
  const w = await world();
  const HOTEL = ['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests', 'Confirmation number', 'Agent', 'Sale amount (PKR)'];
  const line = (o) => HOTEL.map((h) => o[h] || '');
  const team = { 'Guest name': 'Test Guest One', Hotel: 'Sample Tower Makkah', 'Check-in': '2027-01-10', Rooms: '2 rooms' };
  const [id] = await w.team('hotel', HOTEL, [line(team)]);
  // The desk typed a price per night that waits for the nights, and a cost in the same way.
  const waits = (rate) => ({ basis: 'perRoomNight', rate, currency: 'SAR', roe: 77, rooms: 0, nights: 0, persons: 0, qty: 0, unitPkr: 0, amountFx: 0, amountPkr: 0 });
  w.put(`postingRows/${id}`, { ...w.row(id), pricing: waits(470), cost: { vendorId: 'V1', vendorName: 'Test Vendor One', costPkr: 0, fx: null, pricing: waits(400) } });
  const full = [HOTEL, line({ ...team, City: 'Makkah', 'Check-out': '2027-01-14', Rooms: '2', Guests: '4', 'Confirmation number': 'HCNTEST1', Agent: 'Test Agent One', 'Sale amount (PKR)': '99,000' })];
  const asked = await w.bring('hotel', full, { dryRun: true });
  check('a price that waits for the nights is no lack: the sheet\'s own amount is not offered', same(asked.rows[0].like.adds.map((x) => x.key), ['city', 'checkOut', 'rooms', 'guests', 'confirmationNumber', 'agent']), asked.rows[0].like.adds);
  await w.bring('hotel', full, { answers: { 2: 'fill' } });
  const row = w.row(id);
  check('the words where a number belonged are answered, and the prices that waited are worked out: 2 rooms x 4 nights', row.fields.rooms === 2 && same(sp.unreadOf(row), {}) && row.pricing.amountPkr === 470 * 8 * 77 && row.fields.salePkr === 470 * 8 * 77
    && row.cost.costPkr === 400 * 8 * 77 && row.cost.vendorId === 'V1' && !row.notes.length, row);
  check('a row nobody had an account for goes to the sheet\'s agent', row.agentId === 'AG1' && row.agentName === 'Test Agent One' && row.allocatedBy === ACCOUNTS, row);
  check('and it can be posted', same(sp.postReasons(row), []), sp.postReasons(row));
  w.close();
}
{
  // What stands there stays; what was typed or posted between the check and the import is not lost.
  const w = await world();
  const TICKET = ['Passenger name', 'PNR', 'Ticket number', 'Airline', 'Travel date', 'Return date'];
  const [one, two, three, four] = await w.team('ticket', TICKET, [1, 2, 3, 4].map((n) => [`Test Traveller ${n}`, 'ZZTEST', '', 'Test Air', n === 4 ? '' : '2027-01-10', n === 4 ? '2027-01-05' : '']));
  const full = [TICKET, ...[1, 2, 3, 4].map((n) => [`Test Traveller ${n}`, 'ZZTEST', `157000000000${n}`, 'Another Air', '2027-01-10', ''])];
  const answers = { 2: 'fill', 3: 'fill', 4: 'fill', 5: 'fill' };
  const seen = await w.bring('ticket', full, { answers, dryRun: true });
  check('a row that would not be a good one with it is not filled in, and the words say why', seen.count.filled === 3 && seen.count.asked === 1 && seen.rows[3].like.answer === ''
    && seen.rows[3].already.endsWith('Fill it in, or a new one? It cannot be filled in: Return date is before the travel date.'), seen.rows[3]);
  // The import has read the rows; before it fills them in, one is posted, one corrected and one deleted.
  w.meanwhile(`postingRows/${one}`, async () => {
    await w.call(ACCOUNTS, '/admin/posting/post', { ids: [two], agentId: 'AG1', rates: { [two]: 145000 } });
    await w.call(ACCOUNTS, '/admin/posting/update', { id: three, fields: { ticketNumber: '1570000000099' } });
    w.db.store.delete(`postingRows/${four}`);
  });
  w.put(`postingRows/${four}`, { ...w.row(four), fields: { ...w.row(four).fields, returnDate: '' } });
  const done = await w.bring('ticket', full, { answers });
  const { invoice } = w.row(two).posting || {};
  check('posted, corrected or deleted since the rows were read: only what is still open is filled in, and the answer names the others by their line', same(done.left, [
    { id: two, line: 3, why: `It was posted meanwhile (${invoice}).` }, { id: four, line: 5, why: 'That row was deleted meanwhile.' }]) && w.row(two).fields.ticketNumber === '' && !w.row(two).history
    && w.row(three).fields.ticketNumber === '1570000000099' && same(w.row(three).history.map((h) => h.words), ['The same booking as row 4 of ticket-jan.xlsx']) && w.rows().length === 3, [done.left, w.row(three)]);
  check('nothing that stands there is written over', w.row(one).fields.ticketNumber === '1570000000001' && w.row(one).fields.airline === 'Test Air', w.row(one).fields);
  w.close();
}
{
  // A visa's date goes to the tracking like one typed there; two rows of a sheet are two bookings.
  const w = await world();
  const [id] = await w.team('visa', VISA, [['Test Traveller One', 'ZZ1000001', 'Umrah', '']]);
  await w.bring('visa', [VISA, ['Test Traveller One', 'ZZ1000001', 'Umrah', '2027-01-10']], { answers: { 2: 'fill' } });
  const { travel } = w.row(id);
  check('the travel date that is filled in stands in the tracking, with the name', travel.departure === '2027-01-10' && same(travel.history.map((h) => [h.byName, h.text]), [['Test Accounts', 'Travel dates entered: 10 Jan 2027 to —']]), travel);
  const TICKET = ['Passenger name', 'PNR', 'Ticket number', 'Route', 'Travel date'];
  const r = await w.bring('ticket', [TICKET, ['Test Traveller One', 'ZZTEST', '', '', '2027-01-10'], ['Test Traveller One', 'ZZTEST', '1570000000001', '', '2027-01-10']]);
  check('two rows of one sheet stay two rows, as they were written', r.count.valid === 2 && !r.rows.some((x) => x.like) && w.rows().filter((x) => x.service === 'ticket').length === 2, r.rows);
  w.close();
}

console.log('\n5. the same bookings again and again');
{
  const HEADS = {
    visa: { name: 'Passenger name', passportNumber: 'Passport number', visaType: 'Visa type', travelDate: 'Travel date', nationality: 'Nationality' },
    ticket: { name: 'Passenger name', pnr: 'PNR', ticketNumber: 'Ticket number', sector: 'Route', travelDate: 'Travel date', airline: 'Airline' },
    hotel: { name: 'Guest name', hotel: 'Hotel', checkIn: 'Check-in', confirmationNumber: 'Confirmation number', city: 'City' },
    transport: { name: 'Passenger name', date: 'Date', time: 'Pickup time', pickup: 'Pickup', dropoff: 'Drop-off', vehicle: 'Vehicle or service' },
    umrah: { name: 'Pilgrim name', passportNumber: 'Passport number', package: 'Package', travelDate: 'Travel date', roomType: 'Room type' },
    tour: { name: 'Traveller name', destination: 'Destination', travelDate: 'Travel date', passengers: 'Passengers' } };
  // What a sheet may leave out.
  const MAY = { visa: ['nationality', 'travelDate'], ticket: ['ticketNumber', 'sector', 'airline', 'pnr'], hotel: ['confirmationNumber', 'city', 'checkIn'],
    transport: ['time', 'vehicle', 'pickup', 'dropoff'], umrah: ['roomType', 'travelDate'], tour: ['passengers', 'travelDate'] };
  const NAMES = ['Test Traveller One', 'Test Traveller Two', 'Test Traveller Three', 'Test Traveller Four', 'ٹیسٹ مسافر'], DAYS = ['2027-01-10', '2027-01-11', '2027-02-20', '2027-06-10'];
  const WORDS = ['name', 'visaType', 'package', 'hotel', 'destination'];
  const seeds = Number(process.env.CLERKS) || 600, from = Number(process.env.SEED) || 1;
  const faults = [], done = { sheets: 0, asked: 0, corrected: 0 };
  for (let seed = from; seed < from + seeds; seed++) {
    let t = (seed * 7919) >>> 0;
    const r = () => { t = (t + 0x6d2b79f5) >>> 0; let x = t; x = Math.imul(x ^ (x >>> 15), x | 1); x ^= x + Math.imul(x ^ (x >>> 7), x | 61); return ((x ^ (x >>> 14)) >>> 0) / 4294967296; };
    const pick = (l) => l[Math.floor(r() * l.length)], n = () => Math.floor(r() * 5);
    const service = Object.keys(HEADS)[seed % 6], keys = Object.keys(HEADS[service]);
    const of = (i) => ({ name: NAMES[i], passportNumber: `ZZ100000${i + 1}`, travelDate: pick(DAYS), checkIn: pick(DAYS), date: pick(DAYS), nationality: 'Testland', visaType: pick(['Umrah', 'Tourist']), pnr: pick(['ZZTEST', 'ZZBACK', 'ZZMORE']),
      ticketNumber: `157${1000000000 + Math.floor(r() * 1e6)}`, sector: pick(['LHE-JED', 'JED-LHE']), airline: 'Test Air', hotel: pick(['Sample Tower Makkah', 'Sample Plaza Madinah']), confirmationNumber: pick(['HCNTEST1', 'HCNTEST2', 'HCNTEST3']), city: 'Makkah',
      time: pick(['08:00', '14:30', '21:15']), pickup: pick(['Jeddah Airport', 'Makkah']), dropoff: pick(['Madinah', 'Taif']), vehicle: 'GMC', package: pick(['Economy Umrah', 'Hajj 2027']), roomType: 'Quad', destination: pick(['Sampleland', 'Testland']), passengers: '2' });
    const own = { visa: ['passportNumber', 'visaType', 'travelDate'], ticket: ['name', 'pnr', 'travelDate'], hotel: ['name', 'hotel', 'checkIn'], transport: ['name', 'date', 'time', 'pickup', 'dropoff'], umrah: ['passportNumber', 'travelDate'], tour: ['name', 'destination', 'travelDate'] }[service];
    const bookings = [];
    for (let i = 0; i < 4 + n() + n(); i++) { const b = of(n()); if (!bookings.some((o) => own.every((k) => o[k] === b[k]))) bookings.push(b); }
    const store = new Map(), isOf = new Map(), sheets = []; // the rows, and which booking each of them is
    const fault = (what) => faults.push([seed, service, what]);
    const bring = ([table, truth, source]) => {
      const args = { service, docs: [...store].map(([id, row]) => ({ id, row })), accounts: new Map(), agencies: new Set(), who: WHO, at: AT, batch: 'B1', source };
      const answers = {};
      for (const x of pi.importRows({ ...args, sheet: pi.readSheet(service, table) }).rows) {
        if (!x.like) continue;
        const it = [x.like, ...(x.like.others || [])].find((o) => isOf.get(o.id) === truth[x.line]);
        answers[x.line] = !it ? 'new' : it === x.like ? 'fill' : it.id;
        done.asked++;
      }
      const out = pi.importRows({ ...args, sheet: pi.readSheet(service, table), answers });
      if (out.rows.some((x) => x.like && !x.like.answer)) fault('an answer was not taken');
      for (const [id, row] of out.writes) { if (store.has(id)) fault('one document for two rows'); store.set(id, row); isOf.set(id, truth[row.line]); }
      for (const f of out.fills) {
        const row = store.get(f.id), { patch } = tw.fillIn(row, f.fields, { who: WHO, at: AT, from: 'row' });
        if (patch.fields && keys.some((k) => row.fields[k] && patch.fields[k] !== row.fields[k])) fault('written over');
        store.set(f.id, { ...row, ...patch });
      }
    };
    for (let step = 0; step < 7; step++) {
      const what = pick(['sheet', 'sheet', 'again', 'correct', 'correct']);
      if (what === 'sheet') {
        const cols = keys.filter((k) => !MAY[service].includes(k) || r() < 0.65), has = (k) => cols.includes(k);
        // A booking which these columns do not tell from another one is not on the sheet: nobody could say which it is.
        const tell = service === 'ticket' && !has('pnr') && !has('ticketNumber') ? ['name', 'travelDate'] : service === 'hotel' && has('confirmationNumber') ? ['name', 'confirmationNumber', ...(has('checkIn') ? ['checkIn'] : [])]
          : service === 'umrah' && has('travelDate') ? ['passportNumber', 'travelDate'] : cols.filter((k) => k !== 'nationality');
        const on = bookings.filter((b) => r() < 0.7 && !bookings.some((o) => o !== b && tell.every((k) => o[k] === b[k])));
        if (!on.length) continue;
        sheets.push([[cols.map((k) => HEADS[service][k]), ...on.map((b) => cols.map((k) => (WORDS.includes(k) ? spelledAs(b[k], r()) : b[k])))], Object.fromEntries(on.map((b, i) => [i + 2, b])), `sheet-${sheets.length + 1}.xlsx`]);
        bring(sheets.at(-1));
        done.sheets++;
      } else if (what === 'again' && sheets.length) {
        const before = store.size;
        bring(pick(sheets));
        if (store.size !== before) fault('a sheet once more made a row');
      } else if (what === 'correct' && store.size) {
        const [id, row] = pick([...store]);
        const { fields } = sp.cleanRow(service, sp.typedOver(row, { name: `${row.fields.name} Corrected` }));
        store.set(id, { ...row, fields, key: sp.SERVICES[service].key(fields) });
        done.corrected++;
      }
    }
    const there = [...store].filter(([, x]) => x.state === 'imported').map(([id]) => isOf.get(id));
    if (new Set(there).size !== there.length) fault('a booking is there twice');
    if (sheets.some(([, truth]) => Object.values(truth).some((b) => !there.includes(b)))) fault('a booking is lost');
  }
  check(`${seeds} clerks, ${done.sheets} sheets, ${done.corrected} corrections, ${done.asked} questions answered as it is: nobody is there twice, nobody is lost, nothing is written over`,
    !faults.length && done.asked > seeds && done.corrected > seeds / 2, `${faults.length} faults, the first: ${JSON.stringify(faults.slice(0, 3))}`);
}

console.log(`\npostingtwins: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
