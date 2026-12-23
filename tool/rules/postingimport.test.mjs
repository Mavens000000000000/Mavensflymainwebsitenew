/**
 * The basic import of the Posting Center (owner, 22 Dec): every sheet that
 * imported until now still does, as the same rows; whose account an agent
 * name means and who said so; what is said of a sheet before it is stored.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingimport.test.mjs
 *
 * The answers to the sample sheets are kept in fixtures/posting-sheets.json,
 * for the console's tests too. After a change that is meant to be one:
 *   ... node tool/rules/postingimport.test.mjs --write
 *
 * Every name, passport and address is made up. The owner login is read from
 * the console's own list, as the delete rig does, and is never printed.
 */
import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ACCOUNTS, SALES, VIEWER, VISA_DESK, postingWorld } from './posting-world.mjs';
import { GOOD, OLD_TEMPLATES, dice, madeUpSheet } from './posting-old-sheets.mjs';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');
const pi = require('../../functions/posting-import.js');
const before = require('./fixtures/posting-reader-before.cjs');
const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const SHEETS = `${ROOT}/tool/rules/fixtures/posting-sheets.json`;
const SERVICES = Object.keys(sp.SERVICES);

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? `\n        ${String(detail).slice(0, 1500)}` : ''}`); }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

/**
 * The nights of a stay and the counts that become notes are worked out in
 * cleanRow (functions/hotel-pricing.js). Without that part they are not
 * looked at here; with it they are.
 */
const NIGHTS = 'nights' in sp.cleanRow('hotel', { checkIn: '2027-01-10', checkOut: '2027-01-14' }).fields;

// ───────────────────────────────────────────────────────────────────────
console.log('\n1. every sheet that imported until 22 December still does');
{
  // The copy is what it says it is, wherever git has that commit.
  let was = '';
  try {
    was = execFileSync('git', ['show', 'a4cebe3a:functions/service-posting.js'],
      { cwd: ROOT, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
  } catch { /* a shallow copy of the repository, as on GitHub */ }
  const copy = readFileSync(`${ROOT}/tool/rules/fixtures/posting-reader-before.cjs`, 'utf8');
  if (was) {
    check('the frozen reader is the one of a4cebe3a, word for word',
      copy.includes(was.split('\n').slice(16, 434).join('\n')));
  } else console.log('  --    commit a4cebe3a is not here: the frozen reader was not compared with it');
}

/** What the import stored until then (server/app.js at a4cebe3a). */
function importedBefore(service, table) {
  const read = before.parseTable(service, table);
  const docs = new Map();
  for (const r of read.rows || []) {
    const errors = [...r.errors, ...(r.duplicate ? ['This row is in the file twice.'] : [])];
    const id = before.rowId(service, r.key && !r.duplicate ? r.key
      : `failed|${r.duplicate ? 'dup|' : ''}${JSON.stringify(r.fields)}`);
    if (docs.has(id)) continue;
    docs.set(id, { service, batch: 'B20261220080000AAAA', line: r.line, key: r.key, fields: r.fields, errors,
      state: errors.length ? 'failed' : 'imported', source: 'before.xlsx', agentId: '', agentName: '',
      importedBy: ACCOUNTS, importedAt: '2026-12-20T08:00:00.000Z', posting: null });
  }
  return { read, docs };
}
/** The import of today beside the stored rows [docs] (Map id to row). */
function importedNow(service, table, docs = new Map()) {
  const sheet = pi.readSheet(service, table);
  if (!sheet.ok) return sheet;
  return { ok: true, sheet, ...pi.importRows({ service, sheet, docs: [...docs].map(([id, row]) => ({ id, row })),
    accounts: new Map(), agencies: new Set(), who: { email: ACCOUNTS, name: 'Test Accounts' },
    at: '2026-12-22T08:00:00.000Z', batch: 'B20261222080000BBBB', source: 'now.xlsx' }) };
}

const excelTime = (t) => /^\d*\.\d+$/.test(String(t));
/** The words of a failed count, which only a note is made of now. */
const isCount = (e) => /" is not a whole number\.$/.test(e);
const isNights = (e) => /^Nights /.test(e);
/** "10" under a date was a day of January 1900; it is none now, and the row says so. */
const bareDay = (v) => /^\d+(\.\d+)?$/.test(v) && v >= 1 && v < 36526;
const isBareDay = (e) => bareDay((/ "(.*)" is not a date\.$/.exec(e) || [])[1]);
/** A birthday lies behind us: "15/03/85" was 2085 until then, and is 1985. */
const bornBefore = (then, now) => +then.slice(0, 4) > new Date().getUTCFullYear()
  && now === `${then.slice(0, 4) - 100}${then.slice(4)}`;

/**
 * Everything that is not as it was, for one sheet; [] when all is well. What
 * changed on purpose is let through by name, and nothing else is.
 */
function differences(service, table) {
  const out = [];
  const old = importedBefore(service, table);
  const now = importedNow(service, table);
  if (!old.read.ok || !now.ok) {
    if (old.read.ok !== now.ok || old.read.error !== now.error) out.push(`refused: "${old.read.error}" then, "${now.error}" now`);
    return out;
  }
  const lines = (l) => l.map((r) => r.line).join();
  if (lines(old.read.rows) !== lines(now.sheet.rows)) return [`rows ${lines(old.read.rows)} then, ${lines(now.sheet.rows)} now`];
  old.read.rows.forEach((r, i) => {
    const n = now.sheet.rows[i];
    const at = `row ${r.line}: `;
    const notTaken = n.notes.some((x) => /^Sale .* not taken: the Currency column /.test(x));
    for (const [k, v] of Object.entries(r.fields)) {
      if (k === 'time' && excelTime(v) && /^\d\d:\d\d$/.test(n.fields.time)) continue; // 0.625 is 15:00
      if (k === 'salePkr' && notTaken && n.fields.salePkr === 0) continue; // a price in riyals is no rupees
      if (k === 'dateOfBirth' && bornBefore(v, n.fields[k])) continue;
      // "2 rooms" failed the row and was forgotten; now it stays, and holds it.
      if (/^1[89]\d\d-/.test(v) && bareDay(n.fields[k])) continue;
      if (k === 'rooms' && v === 0 && same(r.errors.filter((e) => /^Rooms /.test(e)), [`Rooms "${n.fields.rooms}" is not a whole number.`])) continue;
      if (!same(v, n.fields[k])) out.push(`${at}${k} was ${JSON.stringify(v)}, is ${JSON.stringify(n.fields[k])}`);
    }
    const plain = (e) => e.replace(/^Sale amount "(.*)" is not a rupee amount\. Write rupees only here; .*$/, 'Sale amount (PKR) "$1" is not an amount.');
    const bare = n.errors.some(isBareDay);
    const then = r.errors.filter((e) => !(NIGHTS && isCount(e)) && !(notTaken && /^Sale amount/.test(e)) && !(bare && / is before /.test(e)));
    // One reason more on an Umrah row that fails anyway: its return date is
    // read now, and held against a travel date that is none.
    const today = n.errors.map(plain).filter((e) => !(NIGHTS && isNights(e)) && !isBareDay(e)
      && !(service === 'umrah' && r.errors.length && e === 'Return date is before the travel date.'));
    if (!same(then, today)) out.push(`${at}errors were ${JSON.stringify(r.errors)}, are ${JSON.stringify(n.errors)}`);
    if (!r.key || !n.key) return;
    // Undated trips of a pilgrim are told apart by their package now.
    const more = service === 'umrah' && !r.fields.travelDate;
    if (r.key !== n.key && !more && !(service === 'transport' && excelTime(r.fields.time))) out.push(`${at}was ${r.key}, is ${n.key}`);
    if (more && n.was.key !== r.key) out.push(`${at}its old identity ${r.key} is not known, but ${n.was.key}`);
  });
  // The same sheet again, beside the rows that were stored from it then.
  const again = importedNow(service, table, old.docs);
  again.rows.forEach((r, i) => {
    const was = old.read.rows[i];
    const is = again.sheet.rows[i];
    // His second trip or visa, or another guest of the group: "twice in the file" until the package, the date or the name told them apart.
    const trip = ['umrah', 'hotel', 'visa'].includes(service) && was.duplicate && !is.duplicate;
    // A row that failed for a count, or a price in riyals, alone is a good
    // row now, and comes in.
    const mended = was.errors.length > 0 && !is.errors.length;
    // The same row twice in the file, and it did not show then: at 14:30 and
    // at Excel's 0.604166, or beside one that had failed for its price. It
    // is said now, and is never a second good row.
    const twice = is.duplicate && !was.duplicate;
    if (!r.already && !trip && !mended && !twice) out.push(`row ${r.line}: stored then, and it would be stored once more`);
  });
  // And beside the rows today's import makes of it.
  const mine = importedNow(service, table, new Map(now.writes));
  if (mine.writes.length) out.push(`${mine.writes.length} rows would be stored twice by the same sheet`);
  return out;
}
const wrong = (service, table) => differences(service, table).map((d) => `${service}: ${d}\n        ${JSON.stringify(table)}`);

{
  const bad = OLD_TEMPLATES.flatMap(([service, head, example]) => {
    const own = head.map((h, i) => ({ 0: 'Traveller One' }[i] ?? ({ 'Passport number': 'ZZ0000001', Hotel: 'Sample Tower Makkah', City: 'Makkah',
      Package: 'Economy Umrah', Destination: 'Sampleland', 'Visa type': 'Umrah', 'Check-in': '46397', 'Check-out': '46401', 'Travel date': '46397',
      'Return date': '46411', Date: '10/01/2027', PNR: 'ABC123', Rooms: '2', Guests: '4', Gender: 'خاتون', 'Sale amount (PKR)': 'Rs 45,000' }[h] || '')));
    return [[head, example, own], [head, own, own], [head, example], [head]].flatMap((t) => wrong(service, t));
  });
  check(`every template there ever was (${OLD_TEMPLATES.length}), with its example row, filled in, twice and empty`, !bad.length, bad[0]);
}
{
  const bad = [];
  let n = 0;
  for (const service of SERVICES) {
    const { fields } = before.SERVICES[service];
    for (const f of fields) {
      for (const name of new Set([f.label, ...f.aliases])) {
        const cols = [...fields.filter((x) => x.required && x.key !== f.key).map((x) => [x.label, GOOD[x.type]]), [name, GOOD[f.type]]];
        const table = [cols.map((c) => c[0]), cols.map((c) => c[1])];
        n++;
        bad.push(...wrong(service, table));
        if (!sp.parseTable(service, table).columns.includes(f.key)) bad.push(`${service}: "${name}" is not read as ${f.key}`);
      }
    }
  }
  check(`every heading by every name it may have (${n})`, !bad.length, bad[0]);
}
{
  // The same sheets every time; SHEETS=100000 makes more of them.
  const d = dice(20261222);
  const bad = [];
  const n = Number(process.env.SHEETS) || 6000;
  let rows = 0;
  for (let i = 0; i < n; i++) {
    const service = SERVICES[i % SERVICES.length];
    const table = madeUpSheet(d, before.SERVICES[service].fields);
    rows += Math.max(0, table.length - 1);
    bad.push(...wrong(service, table));
  }
  check(`${n} made-up sheets (${rows} rows): odd headings and columns, blank cells, Excel's dates and times, wrong values, Urdu words`,
    !bad.length, `${bad.length} differences, the first:\n        ${bad[0]}`);
}
{
  // A proof that finds nothing must be able to find something.
  const { hotel, umrah } = sp.SERVICES;
  const stay = [['Guest', 'Property', 'Arrival'], ['Traveller One', 'Sample Tower Makkah', '46397']];
  const trip = [['Pilgrim name', 'Passport', 'Package'], ['Traveller One', 'ZZ0000001', 'Economy Umrah']];
  const [arrival] = hotel.fields.filter((f) => f.key === 'checkIn');
  const { aliases } = arrival;
  const { keyWas } = umrah;
  arrival.aliases = aliases.filter((a) => a !== 'arrival');
  const heading = differences('hotel', stay).length;
  arrival.aliases = aliases;
  umrah.keyWas = undefined;
  const identity = differences('umrah', trip).length;
  umrah.keyWas = keyWas;
  check('the proof notices a heading taken away, and an old identity forgotten', heading > 0 && identity > 0
    && !differences('hotel', stay).length && !differences('umrah', trip).length, `${heading} ${identity}`);
}

// ── The real routes, on the in-memory database ─────────────────────────
const HOTEL_DESK = 'hotel.desk@example.test';
const quoted = (text) => [...text.matchAll(/'([^'\s]+@[^'\s]+)'/g)].map((m) => m[1]);
const OWNER = quoted((/const kSuperAdminEmails = \[([\s\S]*?)\];/.exec(
  readFileSync(`${ROOT}/lib/features/admin/admin_providers.dart`, 'utf8')) || [])[1] || '')[0] || '';

/** A Posting Center with a hotel desk and three more agents. */
async function world() {
  const w = await postingWorld();
  w.login(HOTEL_DESK, 'Hotel Desk', 'hotels', ['bookings.view', 'bookings.update']);
  w.put('parties/AG7', { type: 'agent', name: 'Test Tours One', code: 'AG-0007', company: 'Sample Holidays', enabled: true });
  w.put('parties/AG8', { type: 'agent', name: 'Test Tours Twice', code: 'AG-0008', enabled: true });
  w.put('parties/AG9', { type: 'agent', name: 'test tours twice', code: 'AG-0009', enabled: true });
  w.put('parties/AGX', { type: 'agent', name: 'Test Tours Closed', code: 'AG-0010', enabled: false });
  /** Checks a sheet as [email], or stores it. */
  const send = (dryRun) => async (email, service, table, extra = {}) => {
    const r = await w.call(email, '/admin/posting/import', { service, source: `${service}.xlsx`, table, dryRun, ...extra });
    return { status: r.status, ...r.body };
  };
  const rows = () => [...w.db.store].filter(([k]) => k.startsWith('postingRows/')).map(([k, v]) => ({ id: k.slice(12), ...v }));
  return { ...w, check: send(true), store: send(false), rows,
    board: async (service, email = ACCOUNTS) => (await w.call(email, `/admin/posting/rows?service=${service}`)).body,
    /** Puts what the import of before 22 December stored of [table]. */
    storedBefore: (service, table, extra = {}) => {
      const { docs } = importedBefore(service, table);
      for (const [id, row] of docs) w.put(`postingRows/${id}`, { ...row, ...extra });
      return [...docs.keys()];
    } };
}
const said = (r, i = 0) => ((r.rows || [])[i] || {}).notes || [];

console.log('\n2. the same row is the same row');
{
  const w = await world();
  let bad = '';
  for (const [service, head] of OLD_TEMPLATES) {
    const own = (n) => head.map((h, i) => ({ 0: `Traveller ${n}` }[i] ?? ({ 'Passport number': `ZZ000000${n}`, Hotel: 'Sample Tower Makkah', Package: 'Economy Umrah',
      Destination: 'Sampleland', 'Visa type': 'Umrah', 'Check-in': '46397', 'Check-out': '46401', PNR: `PNR00${n}`, Pickup: 'Jeddah Airport' }[h] || '')));
    const failing = head.map((h, i) => (i === 0 ? '' : own(9)[i]));
    const table = [head, own(1), own(2), own(2), failing];
    w.db.store.forEach((_, k) => { if (k.startsWith('postingRows/')) w.db.store.delete(k); });
    const ids = w.storedBefore(service, table);
    const r = await w.store(ACCOUNTS, service, table);
    if (r.count.duplicates !== 4 || w.rows().length !== ids.length) bad = bad || JSON.stringify([service, r.count, ids.length, w.rows().length, r.rows.map((x) => x.already)]);
  }
  check('a sheet that was imported before 22 December, imported again: every row is known, none is stored', !bad, bad);
  w.close();
}
{
  const w = await world();
  const HEAD = ['Pilgrim name', 'Passport number', 'Package'];
  const [ali, sara, zaid] = [['Traveller One', 'ZZ0000001', 'Economy Umrah'], ['Traveller Two', 'ZZ0000002', 'Economy Umrah'], ['Traveller Three', 'ZZ0000003', 'Economy Umrah']];
  const [idAli, idSara, idZaid] = w.storedBefore('umrah', [HEAD, ali, sara, zaid]);
  w.put(`postingRows/${idSara}`, { ...w.get(`postingRows/${idSara}`), agentId: 'AG1', agentName: 'Test Agent One',
    posting: { invoice: 'MF-INV-20261220-0001', ref: 'MF-PST-20261220-0001', amountPkr: 250000 } });
  // Somebody filled in the date of the third one since.
  const dated = await w.call(ACCOUNTS, '/admin/posting/update', { id: idZaid, fields: { travelDate: '2027-01-15' } });
  const r = await w.store(ACCOUNTS, 'umrah', [HEAD, ['TRAVELLER ONE', 'zz0000001', 'economy  umrah'], sara, zaid]);
  check('an old Umrah sheet without travel dates makes no doubles: known by passport and package, posted or not, date filled in or not',
    dated.status === 200 && same(r.rows.map((x) => x.already), ['Already imported.', 'Already imported and posted (MF-INV-20261220-0001).', 'Already imported.'])
    && w.rows().length === 3, JSON.stringify([dated.body, r]));
  check('and the rows that are there keep their agent and their posting', w.get(`postingRows/${idSara}`).agentId === 'AG1'
    && w.get(`postingRows/${idSara}`).posting.invoice === 'MF-INV-20261220-0001' && w.get(`postingRows/${idAli}`).state === 'imported');
  const hajj = ['Traveller One', 'ZZ0000001', 'Hajj 2027'];
  const second = await w.store(ACCOUNTS, 'umrah', [HEAD, hajj]);
  check('his second trip, with another package, comes in; it read "Already imported" until now', second.count.valid === 1 && w.rows().length === 4, JSON.stringify(second));
  check('and the check asks whether it is one: another spelling of a package would be charged twice',
    same(said(second), ['This passport is on another row already (Economy Umrah, no travel date). Is this a second trip?']), JSON.stringify(said(second)));
  const again = await w.store(ACCOUNTS, 'umrah', [HEAD, hajj]);
  check('the second trip imported again is known too', again.rows[0].already === 'Already imported.' && w.rows().length === 4 && !said(again).length);
  const both = await w.store(ACCOUNTS, 'umrah', [HEAD, ['Traveller Four', 'ZZ0000004', 'Economy Umrah'], ['Traveller Four', 'ZZ0000004', 'Hajj 2027'], ['Traveller Four', 'ZZ0000004', 'ECONOMY umrah']]);
  check('two trips in one sheet are two rows, the same trip twice is said', both.count.valid === 2 && both.count.invalid === 1
    && !said(both, 0).length && /second trip/.test(said(both, 1)[0]) && same(both.rows[2].errors, ['This row is in the file twice.']), JSON.stringify(both.rows));
  const later = await w.store(ACCOUNTS, 'umrah', [[...HEAD, 'Travel date'], ['Traveller Five', 'ZZ0000005', 'Economy Umrah', '2027-01-15'], ['Traveller Five', 'ZZ0000005', 'Economy Umrah', '2027-06-15']]);
  check('with travel dates nothing changes: passport and date', later.count.valid === 2 && later.rows.every((x) => !x.notes.length)
    && !!w.get(`postingRows/${before.rowId('umrah', 'ZZ0000005|2027-01-15')}`), JSON.stringify(later));
  // The same pilgrims once more, on the new template and with their dates.
  const fuller = await w.check(ACCOUNTS, 'umrah', [[...HEAD, 'Travel date'], ['Traveller Two', 'ZZ0000002', 'Economy Umrah', '2027-01-15'], ['Traveller Three', 'ZZ0000003', 'Economy Umrah', '2027-02-15']]);
  const [asked, trip] = fuller.rows;
  check('a row with a date beside one without: nobody can tell them apart, so the check asks and stores nothing (postingtwins.test.mjs has the answers); two dates are two trips',
    asked.already === asked.like.words && /^Looks like the booking of row 3 of before\.xlsx \(Traveller Two, ZZ0000002, Economy Umrah\), posted on MF-INV-20261220-0001\. The same one, or a new one\? /.test(asked.already)
    && !trip.already && !trip.like && !said(fuller, 1).length && same(fuller.count, { total: 2, valid: 1, invalid: 0, duplicates: 1, asked: 1 }), JSON.stringify(fuller));
  w.close();
}
{
  // A group stays under one confirmation number: nine of its ten guests were "in the file twice" (audit, posting-E6).
  const w = await world();
  const HEAD = ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Confirmation number'];
  const guest = (n, code = 'HCNGROUP1', from = '2027-01-10') => [`Traveller ${n}`, 'Sample Tower Makkah', from, '2027-01-24', code];
  const ten = Array.from({ length: 10 }, (_, i) => guest(i + 1));
  const r = await w.store(HOTEL_DESK, 'hotel', [HEAD, ...ten]);
  check('ten guests of a group under one confirmation number are ten rows', r.count.valid === 10 && w.rows().length === 10
    && r.rows.every((x) => !x.errors.length && !x.notes.length), JSON.stringify([r.count, r.rows[1]]));
  const again = await w.store(HOTEL_DESK, 'hotel', [HEAD, ...ten]);
  check('the same sheet once more makes none of them twice', again.count.duplicates === 10 && w.rows().length === 10, JSON.stringify(again.count));
  const twice = await w.check(HOTEL_DESK, 'hotel', [HEAD, guest(11), ['TRAVELLER  11', ...guest(11).slice(1)], guest(11, 'hcngroup1', '2027-01-12')]);
  check('a true repeat still is one, however it is written; another check-in is another stay', same(twice.rows.map((x) => x.errors), [[], ['This row is in the file twice.'], []]), JSON.stringify(twice.rows));
  check('on a later sheet the number on another name is asked about: a name written another way would be charged twice',
    same(said(twice), ['Confirmation number HCNGROUP1 is on another row already (Traveller 10). Is this another guest?']), JSON.stringify(said(twice)));
  w.close();
}
{
  // The same sheet when it had been imported before: one guest was good, the others had failed as repeats.
  const w = await world();
  const HEAD = ['Guest name', 'Hotel', 'Check-in', 'Confirmation number'];
  const sheet = [HEAD, ...[1, 2, 3].map((n) => [`Traveller ${n}`, 'Sample Tower Makkah', '46397', 'HCNGROUP1'])];
  const [first] = w.storedBefore('hotel', sheet);
  await w.call(HOTEL_DESK, '/admin/posting/update', { id: first, fields: { city: 'Makkah' } });
  const r = await w.store(HOTEL_DESK, 'hotel', sheet);
  check('imported again, the guest who was good is known, and the two who had failed as repeats come in', same(r.rows.map((x) => x.already), ['Already imported.', '', ''])
    && w.rows().filter((x) => x.state === 'imported').length === 3 && w.rows().filter((x) => x.fields.name === 'Traveller 1').length === 1, JSON.stringify(r.rows.map((x) => [x.already, x.errors])));
  w.close();
}
{
  // A visa is one trip. A second one for the same passport read "Already imported" and was never billed (audit, posting-E3).
  const w = await world();
  const HEAD = ['Passenger name', 'Passport number', 'Visa type', 'Travel date'];
  const [one, two] = [['Test Traveller One', 'ZZ1000001', 'Umrah', '2027-01-10'], ['Test Traveller Two', 'ZZ1000002', 'Umrah', '2027-01-10']];
  const on = (row, day) => [...row.slice(0, 3), day];
  await w.store(VISA_DESK, 'visa', [HEAD, one, two]);
  const [first, waits] = ['ZZ1000001', 'ZZ1000002'].map((n) => w.rows().find((x) => x.fields.passportNumber === n).id);
  const p = await w.call(ACCOUNTS, '/admin/posting/post', { ids: [first], agentId: 'AG1', rates: { [first]: 45000 } });
  const { invoice } = p.body.postings[0];
  const second = await w.store(VISA_DESK, 'visa', [HEAD, on(one, '2027-06-10'), on(two, '2027-06-10')]);
  check('the same passport on another travel date is a second visa: it comes in, and says which the first one is, posted or not', second.count.valid === 2 && w.rows().length === 4
    && same(second.rows.map((r) => r.notes), [[`Same passport as ${invoice}, travel 10 Jan 2027.`], ['Same passport as row 3 of visa.xlsx, travel 10 Jan 2027.']]), JSON.stringify(second.rows));
  check('the list shows the note, and the first visa is as it was', (await w.board('visa')).rows.filter((r) => /^Same passport as /.test(r.notes[0] || '')).length === 2
    && w.get(`postingRows/${first}`).posting.invoice === invoice && w.get(`postingRows/${waits}`).fields.travelDate === '2027-01-10');
  const again = await w.store(VISA_DESK, 'visa', [HEAD, one, two, on(one, '2027-06-10'), on(two, '2027-06-10')]);
  check('both sheets once more: every visa is known', again.count.duplicates === 4 && w.rows().length === 4 && again.rows[0].already === `Already imported and posted (${invoice}).`, JSON.stringify(again.rows.map((r) => r.already)));
  const none = await w.store(VISA_DESK, 'visa', [HEAD, on(one, ''), on(two, '')]);
  check('without a travel date it is taken for the same one', none.count.duplicates === 2 && w.rows().length === 4, JSON.stringify(none.rows.map((r) => r.already)));
  // Three trips in one sheet, and the first of them twice, once without its date.
  const three = ['Test Traveller Three', 'ZZ1000003', 'Umrah'];
  const file = await w.store(VISA_DESK, 'visa', [HEAD, [...three, '2027-01-10'], [...three, '2027-06-10'], [...three, '10/01/2027'], [...three, ''], [...three, '2027-09-10']]);
  check('the trips of one sheet are told apart too, and a true repeat is said', same(file.rows.map((r) => [r.errors.join(), r.notes.join()]), [['', ''], ['', 'Same passport as row 2 of visa.xlsx, travel 10 Jan 2027.'],
    ['This row is in the file twice.', ''], ['This row is in the file twice.', ''], ['', 'Same passport as row 3 of visa.xlsx, travel 10 Jun 2027.']]), JSON.stringify(file.rows.map((r) => [r.errors, r.notes])));
  // The travel date is moved in the tracking and with the pencil; the old sheet still says the first one.
  const moved = await w.call(VISA_DESK, '/admin/visa-travel', { id: first, op: 'dates', departure: '2027-01-15', return: '2027-01-29' });
  const typed = await w.call(VISA_DESK, '/admin/posting/update', { id: waits, fields: { travelDate: '2027-01-20' } });
  const old = await w.store(VISA_DESK, 'visa', [HEAD, one, two, on(one, '2027-01-15'), on(two, '2027-01-20')]);
  check('a visa whose date was moved is not made a second time, by the old sheet or by the new one', moved.status === 200 && typed.status === 200 && old.count.duplicates === 4 && old.count.valid === 0, JSON.stringify([moved.body, typed.body, old.rows.map((r) => [r.already, r.notes])]));
  const kind = await w.check(VISA_DESK, 'visa', [HEAD, ['Test Traveller Two', 'ZZ1000002', 'Tourist', '']]);
  check('another kind of visa for the passport comes in as before, and says so too', kind.count.valid === 1 && same(kind.rows[0].notes, ['Same passport as row 3 of visa.xlsx, Umrah, travel 10 Jun 2027.']), JSON.stringify(kind.rows));
  w.close();
}
{
  // Stored before 22 December, the travel date moved in the tracking since.
  const w = await world();
  const HEAD = ['Passenger name', 'Passport number', 'Visa type', 'Travel date'];
  const sheet = [HEAD, ['Test Traveller One', 'ZZ1000001', 'Umrah', '46397'], ['Test Traveller Two', 'ZZ1000002', 'Umrah', '']];
  const [one, two] = w.storedBefore('visa', sheet);
  for (const [id, from] of [[one, '2027-02-01'], [two, '2027-02-01']]) {
    await w.call(ACCOUNTS, '/admin/posting/post', { ids: [id], agentId: 'AG1', rates: { [id]: 45000 } });
    await w.call(VISA_DESK, '/admin/visa-travel', { id, op: 'dates', departure: from, return: '' });
    await w.call(VISA_DESK, '/admin/visa-travel', { id, op: 'dates', departure: '2027-03-01', return: '', reason: 'moved' });
  }
  const r = await w.store(VISA_DESK, 'visa', sheet);
  const later = await w.store(VISA_DESK, 'visa', [HEAD, ...['2027-02-01', '2027-03-01', '2027-08-01'].map((day) => ['Test Traveller Two', 'ZZ1000002', 'Umrah', day])]);
  check('a visa from before is known by every date the tracking gave it, and only another one is a second visa', same([...r.rows, ...later.rows].map((x) => x.already.slice(0, 27)), [...Array(4).fill('Already imported and posted'), ''])
    && later.count.valid === 1 && /^Same passport as MF-INV-.*, travel 1 Mar 2027\.$/.test(later.rows[2].notes[0]), JSON.stringify([...r.rows, ...later.rows].map((x) => [x.already, x.notes])));
  w.close();
}
{
  // A passport number typed wrong, corrected with the pencil: the number belongs to somebody else (audit, posting-E1).
  const HEAD = ['Passenger name', 'Passport number', 'Visa type', 'Travel date'];
  const wrong = ['Test Traveller One', 'ZZ1000001', 'Umrah', '2027-01-10'];
  const holder = ['Test Traveller Nine', 'ZZ1000001', 'Umrah', '2027-01-10'];
  for (const [when, put] of [['before 22 December', async (w) => w.storedBefore('visa', [HEAD, wrong])], ['since', async (w) => w.store(VISA_DESK, 'visa', [HEAD, wrong])]]) {
    const w = await world();
    await put(w);
    const [{ id }] = w.rows();
    await w.call(VISA_DESK, '/admin/posting/update', { id, fields: { passportNumber: 'ZZ1000005' } });
    const again = await w.store(VISA_DESK, 'visa', [HEAD, wrong]);
    check(`imported ${when}: corrected, the old sheet does not make the traveller twice`, again.rows[0].already === 'Already imported.' && w.rows().length === 1, JSON.stringify(again.rows));
    const real = await w.store(VISA_DESK, 'visa', [HEAD, holder]);
    check(`imported ${when}: and the one who really holds the number comes in`, real.count.valid === 1 && w.rows().length === 2 && !real.rows[0].notes.length
      && w.get(`postingRows/${id}`).fields.passportNumber === 'ZZ1000005', JSON.stringify([real.rows, w.rows().length]));
    const more = [await w.store(VISA_DESK, 'visa', [HEAD, wrong, ['Test Traveller One', 'ZZ1000005', 'Umrah', '2027-01-10']]), await w.store(VISA_DESK, 'visa', [HEAD, holder])];
    check(`imported ${when}: all of them once more: nobody is made twice`, same(more.map((x) => x.count.duplicates), [2, 1]) && w.rows().length === 2, JSON.stringify(more.map((x) => x.rows.map((y) => y.already))));
    w.close();
  }
}
{
  // What the pencil and Edit have always refused: the details of another row. They say which row it is.
  const w = await world();
  await w.store(ACCOUNTS, 'hotel', [['Guest name', 'Hotel', 'Check-in', 'Confirmation number'], ...[1, 2].map((n) => [`Test Guest ${n}`, 'Sample Tower Makkah', '2027-01-10', `HCNTEST${n}`])]);
  await w.store(ACCOUNTS, 'visa', [['Passenger name', 'Passport number', 'Visa type', 'Travel date'], ...[3, 4].map((n) => [`Test Traveller ${n}`, `ZZ100000${n}`, 'Umrah', '2027-01-10'])]);
  const id = (name) => w.rows().find((x) => x.fields.name === name).id;
  const twins = ['row 2 of hotel.xlsx (Test Guest 1, Sample Tower Makkah, 10 Jan 2027, confirmation HCNTEST1)', 'row 2 of visa.xlsx (Test Traveller 3, ZZ1000003, Umrah, 10 Jan 2027)']
    .map((row) => [409, `This is the same booking as ${row}. Nothing was saved.`]);
  const said = [];
  for (const [name, fields] of [['Test Guest 2', { name: 'Test Guest 1', confirmationNumber: 'HCNTEST1' }], ['Test Traveller 4', { passportNumber: 'ZZ1000003' }]]) {
    const r = await w.call(ACCOUNTS, '/admin/posting/update', { id: id(name), fields });
    said.push([r.status, r.body.error]);
  }
  check('the pencil refuses to make one booking of two', same(said, twins), JSON.stringify(said));
  const posted = [];
  for (const [name, fields] of [['Test Guest 2', { name: 'Test Guest 1', confirmationNumber: 'HCNTEST1' }], ['Test Traveller 4', { passportNumber: 'ZZ1000003' }]]) {
    await w.call(ACCOUNTS, '/admin/posting/post', { ids: [id(name)], agentId: 'AG1', rates: { [id(name)]: 45000 } });
    const r = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: id(name), fields });
    posted.push([r.status, r.body.error]);
  }
  check('and so does Edit on a posted one', same(posted, twins), JSON.stringify(posted));
  // A guest of the group and a second visa have the number of another row, and are bookings of their own.
  await w.store(ACCOUNTS, 'hotel', [['Guest name', 'Hotel', 'Check-in', 'Confirmation number'], ...[5, 6, 7].map((n) => [`Test Guest ${n}`, 'Sample Tower Makkah', '2027-01-10', 'HCNGROUP9'])]);
  await w.store(ACCOUNTS, 'visa', [['Passenger name', 'Passport number', 'Visa type', 'Travel date'], ['Test Traveller 8', 'ZZ1000008', 'Umrah', '2027-01-10'], ['Test Traveller 8', 'ZZ1000008', 'Umrah', '2027-06-10']]);
  const second = w.rows().find((x) => x.fields.travelDate === '2027-06-10').id;
  const mended = [];
  for (const [one, before, after] of [[id('Test Guest 6'), { city: 'Makkah' }, { city: 'Makka' }], [id('Test Guest 7'), { name: 'Test Guest 77' }, { name: 'Test Guest 777' }], [second, { nationality: 'Testland' }, { travelDate: '2027-06-12' }]]) {
    mended.push((await w.call(ACCOUNTS, '/admin/posting/update', { id: one, fields: before })).status);
    await w.call(ACCOUNTS, '/admin/posting/post', { ids: [one], agentId: 'AG1', rates: { [one]: 45000 } });
    mended.push((await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: one, fields: after })).status);
  }
  check('a guest of the group and a second visa are corrected like any row, posted or not', same(mended, Array(6).fill(200)), JSON.stringify(mended));
  w.close();
}
{
  // "10" and "14" under Check-in and Check-out were stored as January 1900.
  const w = await world();
  const r = await w.store(HOTEL_DESK, 'hotel', [['Guest name', 'Hotel', 'Check-in', 'Check-out'], ['Traveller One', 'Sample Tower Makkah', '10', '14'],
    ['Traveller Two', 'Sample Tower Makkah', '46397', '46401']]);
  check('a day of the month alone is no date: the row fails and says so, and nothing is stored as January 1900', r.count.valid === 1 && r.count.invalid === 1
    && same(r.rows[0].errors, ['Check-in "10" is not a date.', 'Check-out "14" is not a date.']) && !JSON.stringify(w.rows()).includes('1900-01'), JSON.stringify(r.rows[0]));
  const id = w.rows().find((x) => x.fields.name === 'Traveller Two').id;
  const u = await w.call(HOTEL_DESK, '/admin/posting/update', { id, fields: { checkIn: '9' } });
  check('nor is it one in the pencil', u.status === 400 && same(u.body, { error: 'Check-in "9" is not a date. Nothing was saved.', errors: ['Check-in "9" is not a date.'] }), JSON.stringify(u.body));
  w.close();
}
{
  // A correction with a mistake in it was stored all the same: the good row became a failed one, and lost its account (audit E7).
  const w = await world();
  const HEAD = ['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms'];
  await w.store(HOTEL_DESK, 'hotel', [HEAD, ...[1, 2, 3].map((n) => [`Traveller ${n}`, 'Sample Tower Makkah', 'Makkah', '2027-01-10', '2027-01-14', '2']), ['Traveller 4', 'Sample Tower Makkah', 'Makkah', 'soon', '2027-01-14', '2']]);
  const id = (n) => w.rows().find((x) => x.fields.name === `Traveller ${n}`).id;
  const save = async (n, fields) => { const r = await w.call(ACCOUNTS, '/admin/posting/update', { id: id(n), fields }); return { status: r.status, ...r.body }; };
  await w.call(ACCOUNTS, '/admin/posting/allocate', { ids: [id(1), id(2)], agentId: 'AG1' });
  await w.call(ACCOUNTS, '/admin/posting/allocate', { ids: [id(3)], reject: true });
  const one = id(1), before = w.get(`postingRows/${one}`);
  const bad = await save(1, { city: 'Madinah', checkOut: '2027-01-09', rooms: '3' });
  check('a correction that would make a good row a bad one is refused in words; nothing of it is stored, and the row keeps its account', bad.status === 400 && bad.error === 'Check-out is before check-in. Nothing was saved.' && same(bad.errors, ['Check-out is before check-in.'])
    && same(w.get(`postingRows/${one}`), before) && before.agentId === 'AG1' && before.state === 'imported', JSON.stringify([bad, w.get(`postingRows/${one}`)]));
  const good = await save(1, { city: 'Madinah', checkOut: '2027-01-15', rooms: '3' }), now = w.get(`postingRows/${one}`);
  check('put right, it is saved with everything else that was typed', good.status === 200 && same(good.errors, []) && same([now.fields.city, now.fields.checkOut, now.fields.rooms, now.agentId, now.state], ['Madinah', '2027-01-15', 3, 'AG1', 'imported']), JSON.stringify([good, now]));
  const aside = await save(3, { checkIn: '' , name: '' });
  check('a row that was set aside stays set aside', aside.status === 400 && aside.error === 'Guest name is missing. Nothing was saved.' && w.rows().find((x) => x.fields.name === 'Traveller 3').state === 'rejected', JSON.stringify(aside));
  const came = (await w.call(HOTEL_DESK, '/admin/posting/import', { service: 'hotel', source: 'again.xlsx', dryRun: true, table: [HEAD, ...[2, 3].map((n) => [`Traveller ${n}`, 'Sample Tower Makkah', 'Makkah', '2027-01-10', '2027-01-14', '2']),
    ['Traveller 4', 'Sample Tower Makkah', 'Makkah', 'soon', '2027-01-14', '2']] })).body.rows.map((r) => r.already);
  check('the same sheet again says of each how it stands: there, set aside, or failed', same(came, ['Already imported.', 'Already imported, and set aside.', 'Already imported, and still failed.']), JSON.stringify(came));
  const step = await save(4, { checkIn: '2027-01-20' }), half = w.rows().find((x) => x.fields.name === 'Traveller 4');
  check('one that failed is put right step by step: what is right by now stays, and what is still wrong is said', step.status === 200 && same(step.errors, ['Check-out is before check-in.']) && half.state === 'failed' && half.fields.checkIn === '2027-01-20' && half.agentId === '', JSON.stringify([step, half]));
  const last = await save(4, { checkOut: '2027-01-24' });
  check('until it is good', last.status === 200 && same(last.errors, []) && w.rows().find((x) => x.fields.name === 'Traveller 4').state === 'imported', JSON.stringify(last));
  // Good when it came in, before its dates were looked at.
  const [old] = w.storedBefore('hotel', [HEAD.slice(0, 2), ['Traveller 9', 'Sample Tower Makkah']], { agentId: 'AG1', agentName: 'Test Agent One' });
  w.put(`postingRows/${old}`, { ...w.get(`postingRows/${old}`), fields: { ...w.get(`postingRows/${old}`).fields, checkIn: '2027-01-10', checkOut: '2027-01-08' } });
  const city = await w.call(ACCOUNTS, '/admin/posting/update', { id: old, fields: { city: 'Makkah' } });
  const both = await w.call(ACCOUNTS, '/admin/posting/update', { id: old, fields: { city: 'Makkah', checkOut: '2027-01-12' } });
  check('an old entry with a mistake of its own says it, and is saved when both are typed', city.status === 400 && city.body.error === 'Check-out is before check-in. Nothing was saved.' && both.status === 200
    && same([w.get(`postingRows/${old}`).fields.city, w.get(`postingRows/${old}`).agentId], ['Makkah', 'AG1']), JSON.stringify([city.body, both.body]));
  w.close();
}
{
  // A row that failed is stored under all it said; corrected with the
  // pencil it stays there, and only its key says who it is.
  const w = await world();
  const HEAD = ['Passenger name', 'Passport number', 'Visa type'];
  await w.store(VISA_DESK, 'visa', [HEAD, ['Traveller One', '', 'Umrah']]);
  const [{ id }] = w.rows();
  await w.call(VISA_DESK, '/admin/posting/update', { id, fields: { passportNumber: 'ZZ0000001' } });
  const r = await w.store(VISA_DESK, 'visa', [HEAD, ['Traveller One', 'ZZ0000001', 'Umrah'], ['Traveller One', '', 'Umrah']]);
  check('a Failed row that was corrected is known when the corrected sheet comes, and when the old one does',
    same(r.rows.map((x) => x.already), ['Already imported.', 'Already imported.']) && w.rows().length === 1, JSON.stringify(r.rows));
  const p = await w.call(ACCOUNTS, '/admin/posting/post', { ids: [id], agentId: 'AG1', rates: { [id]: 45000 } });
  const invoice = ((p.body.postings || [])[0] || {}).invoice;
  const posted = await w.store(VISA_DESK, 'visa', [HEAD, ['Traveller One', 'ZZ0000001', 'Umrah']]);
  check('posted by then, it is not charged a second time', !!invoice && posted.rows[0].already === `Already imported and posted (${invoice}).` && w.rows().length === 1, JSON.stringify([p.body, posted.rows]));
  await w.call(OWNER, '/admin/posting/delete', { ids: [id] });
  await w.call(ACCOUNTS, '/admin/posting/reverse', { invoice, reason: 'test only' });
  const gone = await w.call(OWNER, '/admin/posting/delete', { ids: [id] });
  const fresh = await w.store(VISA_DESK, 'visa', [HEAD, ['Traveller One', 'ZZ0000001', 'Umrah']]);
  check('a row the CEO deleted comes in fresh', gone.body.done === 1 && fresh.count.valid === 1, JSON.stringify([gone.body, fresh.count]));
  w.close();
}
{
  const w = await world();
  const HEAD = ['Guest name', 'Hotel', 'Agent'];
  const [id] = w.storedBefore('hotel', [HEAD, ['Traveller One', 'Sample Tower Makkah', 'Test Agent One']], { agentId: 'AG1', agentName: 'Test Agent One' });
  const [shown] = (await w.board('hotel')).rows;
  check('a row stored before has no notes, and nothing to answer for', same(shown.notes, []) && shown.state === 'imported' && shown.agentId === 'AG1'
    && same(shown.missing, ['City', 'Check-in', 'Check-out']), JSON.stringify(shown));
  const u = await w.call(HOTEL_DESK, '/admin/posting/update', { id, fields: { city: 'Makkah' } });
  const row = w.get(`postingRows/${id}`);
  check('an old hotel row without dates keeps its state and its agent when its city is corrected', u.status === 200 && same(u.body.errors, [])
    && row.state === 'imported' && row.agentId === 'AG1' && row.agentName === 'Test Agent One' && row.fields.city === 'Makkah', JSON.stringify([u.body, row]));
  w.close();
}
{
  const w = await world();
  const HEAD = ['Passenger name', 'Pickup', 'Drop-off', 'Date', 'Pickup time', 'Vendor'];
  const ride = ['Traveller One', 'Jeddah Airport', 'Sample Tower Makkah', '46397', '0.604166666666667', 'Sample Transporter'];
  const read = await w.check(ACCOUNTS, 'transport', [HEAD, ride, [...ride.slice(0, 4), '14.3', ''], [...ride.slice(0, 4), '3:30 PM', '']]);
  check('a transport sheet with "Vendor" still fills Supplier', read.rows[0].fields.supplier === 'Sample Transporter' && !read.unread.length, JSON.stringify(read));
  check('a time Excel keeps as a part of the day is a time again; what was typed stays as typed', same(read.rows.map((r) => r.fields.time), ['14:30', '14.3', '3:30 PM']),
    JSON.stringify(read.rows.map((r) => r.fields.time)));
  const [id] = w.storedBefore('transport', [HEAD, ride]);
  const r = await w.store(ACCOUNTS, 'transport', [HEAD, ride]);
  check('and a transfer stored at 0.604166666666667 is the one at 14:30', w.get(`postingRows/${id}`).fields.time === '0.604166666666667'
    && r.rows[0].already === 'Already imported.' && w.rows().length === 1, JSON.stringify(r.rows));
  w.close();
}
{
  // Titles: nothing stray in them, and lines written before are still known.
  const t = (service, fields) => sp.invoiceItem(service, { fields: { name: 'Traveller One', ...fields } }).title;
  check('a title has no stray comma, no leading space and no gap', same([
    t('hotel', { hotel: 'Sample Tower Makkah', city: '' }), t('hotel', { hotel: 'Sample Tower Makkah', city: 'Makkah' }),
    t('transport', { vehicle: '', pickup: 'Jeddah Airport', dropoff: 'Makkah' }), t('transport', { vehicle: 'Bus', pickup: 'Jeddah Airport', dropoff: 'Makkah' }),
    t('transport', { vehicle: '', pickup: '', dropoff: 'Makkah' }), t('transport', { vehicle: 'Bus', pickup: 'Jeddah Airport', dropoff: '' }),
    t('transport', { vehicle: '', pickup: '', dropoff: '' }), t('ticket', { sector: '' }), t('ticket', { sector: 'LHE-JED' })],
  ['Sample Tower Makkah — Traveller One', 'Sample Tower Makkah, Makkah — Traveller One',
    'Jeddah Airport to Makkah — Traveller One', 'Bus Jeddah Airport to Makkah — Traveller One',
    'to Makkah — Traveller One', 'Bus Jeddah Airport — Traveller One',
    'Transport — Traveller One', 'Air ticket — Traveller One', 'Air ticket LHE-JED — Traveller One']));
  // Posted before with the comma in it; the invoice editor dropped the
  // stamp, and another line of the invoice names the guest and the hotel.
  const row = { service: 'hotel', state: 'imported', fields: { name: 'Traveller One', hotel: 'Sample Tower Makkah', city: '', salePkr: 90000 },
    posting: { invoice: 'MF-INV-20261220-0002', amountPkr: 90000 } };
  const invoice = { items: [{ title: 'Extra bed, Sample Tower Makkah — Traveller One', qty: 1, unitPkr: 5000 },
    { title: 'Sample Tower Makkah,  — Traveller One', qty: 1, unitPkr: 90000 }] };
  const [d] = sp.syncDecisions([{ id: 'one', row }], invoice);
  check('a line posted before, with the comma in its title, is still known as that row\'s', d.action === 'keep' && d.line === 1, JSON.stringify(d));
}

console.log('\n3. the templates and the lists');
{
  const LAST = 'AG-0007 or the exact account name';
  const B1 = {
    visa: ['Passenger name', 'Passport number', 'Visa type', 'Gender', 'Travel date', 'Return date', 'Agent'],
    ticket: ['Passenger name', 'Passport number', 'PNR', 'Ticket number', 'Airline', 'Route', 'Travel date', 'Agent'],
    hotel: ['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests', 'Room type', 'Confirmation number', 'Agent'],
    transport: ['Passenger name', 'Date', 'Time', 'Pickup', 'Drop-off', 'Vehicle or service', 'Passengers', 'Agent'],
    umrah: ['Pilgrim name', 'Passport number', 'Package', 'Travel date', 'Return date', 'Nights', 'Makkah hotel', 'Madinah hotel', 'Room type', 'Agent'],
    tour: ['Traveller name', 'Passport number', 'Destination', 'Travel date', 'Return date', 'Passengers', 'Agent'],
  };
  for (const s of SERVICES) {
    const t = sp.template(s);
    check(`${s}: the columns of the design in their order, every cell of the example filled, the agent last`,
      same(t[0], B1[s]) && t[1].length === t[0].length && t[1].every((c) => String(c).trim()) && t[1].at(-1) === LAST, JSON.stringify(t));
  }
  const old = (s) => before.template(s);
  check('the visa template keeps its six columns and their example of 21 December, with Agent behind them',
    same(sp.template('visa').map((r) => r.slice(0, 6)), old('visa')) && sp.template('visa')[0].length === 7);
  check('no template lost a column', SERVICES.every((s) => old(s)[0].every((h) => sp.template(s)[0].includes(h))));
  const required = (m, s) => m.SERVICES[s].fields.filter((f) => f.required).map((f) => f.key);
  check('nothing is newly required', SERVICES.every((s) => same(required(sp, s), required(before, s))));
  check('every heading and spelling read then is read now', SERVICES.every((s) => before.SERVICES[s].fields.every((f) =>
    f.aliases.every((a) => (sp.SERVICES[s].fields.find((x) => x.key === f.key) || { aliases: [] }).aliases.includes(a)))));
  check('"To fill in later" is as it was, but of PNR and ticket number one is enough', SERVICES.filter((s) => s !== 'ticket')
    .every((s) => same(sp.SERVICES[s].need, before.SERVICES[s].need))
    && same(sp.missingOf('ticket', {}), ['PNR or Ticket number', 'Airline', 'Route', 'Travel date'])
    && same(sp.missingOf('ticket', { pnr: 'ABC123' }), ['Airline', 'Route', 'Travel date'])
    && same(sp.missingOf('ticket', { ticketNumber: '0000000000001' }), ['Airline', 'Route', 'Travel date']), JSON.stringify(sp.missingOf('ticket', {})));
  const w = await world();
  const HEADS = {
    visa: [['name', 'passportNumber', 'visaType', 'gender', 'travelDate'], ['passportNumber', 'visaType']],
    ticket: [['name', 'passportNumber', 'pnr', 'ticketNumber', 'sector'], ['pnr', 'ticketNumber', 'sector', 'travelDate']],
    hotel: [['name', 'hotel', 'checkIn', 'checkOut', 'confirmationNumber'], ['hotel', 'checkIn', 'checkOut', 'nights', 'rooms', 'guests']],
    transport: [['name', 'date', 'time', 'pickup', 'dropoff'], ['date', 'time', 'pickup', 'dropoff']],
    umrah: [['name', 'passportNumber', 'package', 'travelDate', 'nights'], ['package', 'travelDate']],
    tour: [['name', 'passportNumber', 'destination', 'travelDate', 'passengers'], ['destination', 'travelDate']],
  };
  for (const s of SERVICES) {
    const b = await w.board(s);
    const keys = (l) => (l || []).map((c) => c.key);
    const c = b.columns || {};
    check(`${s}: the server says what the lists show, whatever the template carries`, same([keys(c.table), keys(c.line)], HEADS[s])
      && same(keys(c.wide).filter((k) => k !== 'nights' || s !== 'hotel').map((k) => b.fields.find((f) => f.key === k).label), B1[s].slice(0, -1))
      && [...c.table, ...c.wide, ...c.line].every((x) => x.label && x.type) && same(b.template, sp.template(s)), JSON.stringify(c));
  }
  const hotel = await w.board('hotel');
  check('View More has the city, the nights, the rooms and the guests of a stay in columns of their own',
    ['city', 'nights', 'rooms', 'guests'].every((k) => hotel.columns.wide.some((c) => c.key === k)));
  check('nights are shown and never typed: no field of a hotel row, or an older console would draw a box for them',
    !hotel.fields.some((f) => f.key === 'nights') && same(hotel.columns.line[3], { key: 'nights', label: 'Nights', type: 'int' }));
  const need = (await w.board('ticket')).fields.filter((f) => f.need).map((f) => f.key);
  check('the pencil marks both the PNR and the ticket number "fill in later"', same(need, ['pnr', 'ticketNumber', 'airline', 'sector', 'travelDate']), JSON.stringify(need));
  const umrah = (await w.board('umrah')).fields;
  check('an Umrah row has a return date now', same(umrah.find((f) => f.key === 'returnDate'), { key: 'returnDate', label: 'Return date', type: 'date', required: false, need: false }));
  const file = [sp.template('umrah')[0], sp.template('umrah')[1], ['Traveller One', 'ZZ0000001', 'Economy Umrah', '15/01/2027', '29/01/2027', '14', 'Sample Tower Makkah', 'Sample Plaza Madinah', 'Quad', '']];
  const r = await w.store(ACCOUNTS, 'umrah', file);
  const [row] = w.rows();
  check('and it is stored, and stands on the invoice line; the example row is not imported', r.count.valid === 1 && r.count.total === 1
    && row.fields.returnDate === '2027-01-29' && row.fields.nights === 14
    && sp.invoiceItem('umrah', row).details.some((d) => d.l === 'Return date' && d.v === '2027-01-29'), JSON.stringify(row));
  w.close();
}

console.log('\n4. whose account a name means');
{
  const w = await world();
  const HEAD = ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Agent'];
  const stay = (n, agent) => [`Traveller ${n}`, 'Sample Tower Makkah', '46397', '46401', agent];
  const names = ['ag-0007', 'Test Tours One · AG-0007', 'TEST  agent ONE', 'Sample Tours', '', 'Sample tours ', 'Test Tours Twice', 'Test Tours Closed', 'AG-0010', 'AG-0007 Test Agent One',
    'AG-0007 or the exact account name', 'constructor'];
  const table = [HEAD, ...names.map((n, i) => stay(i + 1, n))];
  const r = await w.check(HOTEL_DESK, 'hotel', table);
  const of = (key) => r.accounts.find((a) => a.key === key) || {};
  const brief = ({ sheet, rows, agentId, agentName, code, how, by, at }) => [sheet, rows, agentId, agentName, code, how, by, at];
  check('by its code, in any spelling, alone or beside the account\'s own name', same(brief(of('ag-0007')), ['ag-0007', 1, 'AG7', 'Test Tours One', 'AG-0007', 'code', '', ''])
    && of('test tours one · ag-0007').how === 'code', JSON.stringify(r.accounts));
  check('by its exact name, capitals and gaps aside', same(brief(of('test  agent one')), ['TEST  agent ONE', 1, 'AG1', 'Test Agent One', '', 'name', '', '']), JSON.stringify(of('test  agent one')));
  check('a name nobody knows is listed once, with its rows, and means nothing yet', same(brief(of('sample tours')), ['Sample Tours', 2, '', '', '', '', '', '']), JSON.stringify(of('sample tours')));
  check('a code beside another account\'s name means nobody', of('ag-0007 test agent one').how === '' && of('ag-0007 test agent one').agentId === '');
  check('a closed account is not found, by name or by code', of('test tours closed').how === '' && of('ag-0010').how === '');
  check('of two accounts with one name none is guessed, and the check says why', of('test tours twice').how === ''
    && r.notes.includes('2 accounts are called "Test Tours Twice" (AG-0008, AG-0009). Choose the right one.'), JSON.stringify(r.notes));
  check('the words of the example row, copied down, mean nobody', of('ag-0007 or the exact account name').how === '');
  check('a word of the programming language is a name like any other', of('constructor').how === '' && of('constructor').agentId === '');
  check('every name once, in the order of the sheet; a row without one is not listed', r.accounts.length === 10 && r.accounts[0].key === 'ag-0007' && r.accounts[3].key === 'sample tours');
  check('each row says the account it goes to', same(r.rows.slice(0, 5).map((x) => x.agentName), ['Test Tours One', 'Test Tours One', 'Test Agent One', '', '']));
  check('an unknown name blocks nothing', r.status === 200 && r.count.valid === names.length && r.count.invalid === 0, JSON.stringify(r.count));

  const parties = () => [...w.db.store.keys()].filter((k) => k.startsWith('parties/')).length;
  const accounts = parties();
  const sample = [HEAD, stay(20, 'Sample Tours'), stay(21, 'Demo Travels'), stay(22, 'Sample Tours')];
  const picked = await w.check(HOTEL_DESK, 'hotel', sample, { accounts: { 'sample tours': 'AG7', 'demo travels': '' } });
  check('what was chosen is taken, and "No account" is a choice', same(picked.accounts.map(brief), [
    ['Sample Tours', 2, 'AG7', 'Test Tours One', 'AG-0007', 'chosen', '', ''], ['Demo Travels', 1, '', '', '', 'none', '', '']]), JSON.stringify(picked.accounts));
  check('a check remembers nothing', !w.get('postingSettings/importMap') && w.rows().length === 0);
  const done = await w.store(HOTEL_DESK, 'hotel', sample, { accounts: { 'SAMPLE TOURS ': 'AG7', 'demo travels': '' } });
  const by = (n) => w.rows().find((x) => x.fields.name === `Traveller ${n}`);
  check('the import puts the rows on the account that was chosen', done.count.valid === 3 && by(20).agentId === 'AG7' && by(20).agentName === 'Test Tours One'
    && by(20).allocatedBy === HOTEL_DESK && by(22).agentId === 'AG7' && by(21).agentId === '' && !by(21).allocatedBy, JSON.stringify(by(20)));
  check('no account was made by it', parties() === accounts);
  const kept = w.get('postingSettings/importMap');
  check('and remembers it: the name, the account, who and when; "No account" is not remembered', kept.agents.length === 1
    && kept.agents[0].key === 'sample tours' && kept.agents[0].id === 'AG7' && kept.agents[0].byName === 'Hotel Desk' && kept.agents[0].ceo === false && !!kept.agents[0].at, JSON.stringify(kept));
  check('the activity log says who the name was said to be', [...w.db.store].some(([k, v]) => k.startsWith('activity/') && /chosen by hand: "Sample Tours" is Test Tours One/.test(v.detail)));

  w.put('postingSettings/importMap', { ...kept, agents: [{ ...kept.agents[0], at: '2026-12-21T20:30:00.000Z' }] });
  const next = await w.check(SALES, 'hotel', [HEAD, stay(30, 'sample tours'), stay(31, 'Demo Travels')]);
  check('the next sheet with that name finds it, and says whose choice it was and the day in Lahore', same(next.accounts.map(brief), [
    ['sample tours', 1, 'AG7', 'Test Tours One', 'AG-0007', 'remembered', 'Hotel Desk', '2026-12-22'], ['Demo Travels', 1, '', '', '', '', '', '']]), JSON.stringify(next.accounts));
  const echo = await w.check(SALES, 'hotel', [HEAD, stay(30, 'sample tours'), stay(33, 'Test Agent One')], { accounts: { 'sample tours': 'AG7', 'test agent one': 'AG1' } });
  check('an account sent back as it was found is no new choice', same(echo.accounts.map((a) => a.how), ['remembered', 'name']), JSON.stringify(echo.accounts));

  check('an owner login is known to the console', OWNER !== '');
  const ceo = await w.store(OWNER, 'hotel', [HEAD, stay(40, 'Sample Tours')], { accounts: { 'sample tours': 'AG2' } });
  const later = await w.store(HOTEL_DESK, 'hotel', [HEAD, stay(41, 'Sample Tours')], { accounts: { 'sample tours': 'AG7' } });
  const mind = w.get('postingSettings/importMap').agents;
  check('what the CEO chose, staff do not overwrite: their choice holds for their sheet alone', ceo.accounts[0].how === 'chosen' && by(40).agentId === 'AG2'
    && later.accounts[0].how === 'chosen' && by(41).agentId === 'AG7' && mind.length === 1 && mind[0].id === 'AG2' && mind[0].ceo === true && mind[0].byName === 'CEO', JSON.stringify(mind));
  const after = await w.check(HOTEL_DESK, 'hotel', [HEAD, stay(42, 'Sample Tours')]);
  check('the next sheet follows the CEO', after.accounts[0].agentId === 'AG2' && after.accounts[0].how === 'remembered' && after.accounts[0].by === 'CEO', JSON.stringify(after.accounts));
  await w.store(OWNER, 'hotel', [HEAD, stay(43, 'Sample Tours')], { accounts: { 'sample tours': 'AG7' } });
  check('the CEO may think again', w.get('postingSettings/importMap').agents[0].id === 'AG7' && w.get('postingSettings/importMap').agents.length === 1);

  const b2c = await w.store(HOTEL_DESK, 'hotel', [HEAD, stay(50, 'Walk-in guest')], { accounts: { 'walk-in guest': 'CU1' } });
  const again = await w.check(HOTEL_DESK, 'hotel', [HEAD, stay(51, 'Walk-in guest')]);
  check('a direct customer may be chosen, as when rows are allocated, and is remembered', b2c.accounts[0].agentName === 'Test Customer' && by(50).agentId === 'CU1'
    && again.accounts[0].agentId === 'CU1' && again.accounts[0].how === 'remembered', JSON.stringify([b2c.accounts, again.accounts]));
  const gone = await w.store(HOTEL_DESK, 'hotel', [HEAD, stay(60, 'Demo Travels')], { accounts: { 'demo travels': 'AGX' } });
  check('an account that is no longer on the list is refused in words, and nothing is stored', gone.status === 400
    && gone.error === 'The account chosen for "Demo Travels" is not on the list any more. Choose it again.' && !by(60), JSON.stringify(gone));
  const nobody = await w.store(HOTEL_DESK, 'hotel', [HEAD, stay(61, 'Demo Travels')], { accounts: { 'no such name on it': 'AG1' } });
  check('a choice for a name that is not on the sheet does nothing', nobody.status === 200 && by(61).agentId === ''
    && !w.get('postingSettings/importMap').agents.some((m) => m.key === 'no such name on it'));
  w.put('parties/AG7', { ...w.get('parties/AG7'), enabled: false });
  const closed = await w.check(HOTEL_DESK, 'hotel', [HEAD, stay(62, 'Sample Tours')]);
  check('a remembered account that was closed since is not used', closed.accounts[0].how === '' && closed.accounts[0].agentId === '', JSON.stringify(closed.accounts));
  const rules = readFileSync(`${ROOT}/firestore.rules`, 'utf8');
  check('no database rule opens the memory', !/postingSettings/.test(rules) && !/match \/\{document=\*\*\}\s*\{\s*allow (read|write)[^;]*if (?!false)/.test(rules));
  w.close();
}
{
  // The memory by itself: it stays small, and the CEO's stays longest.
  const w = await world();
  const many = Array.from({ length: 1600 }, (_, i) => ({ key: `name ${i}`, sheet: `Name ${i}`, party: { id: 'AG1', name: 'Test Agent One' } }));
  await pi.remember(w.db, { email: OWNER, name: 'CEO', owner: true }, '2026-12-20T08:00:00.000Z', { agents: many.slice(0, 1) });
  await pi.remember(w.db, { email: SALES, name: 'Test Sales', owner: false }, '2026-12-21T08:00:00.000Z', { agents: many, vendors: [{ key: 'sample hotels', sheet: 'Sample Hotels', party: { id: 'V1', name: 'Test Vendor One' } }] });
  const m = await pi.readMemory(w.db);
  check('the memory keeps the 1,500 newest names, and the CEO\'s whatever its age; vendors have their own', m.agents.length === 1500 && m.agents[0].key === 'name 0' && m.agents[0].ceo
    && m.agents.at(-1).key === 'name 1599' && m.vendors.length === 1, `${m.agents.length}`);
  // Firestore takes a record of 1,048,576 bytes, and an Urdu letter is two.
  const long = many.map((x, i) => ({ ...x, key: `${'سارہ ہوٹل '.repeat(20)}${i}`.slice(-200), sheet: `${'سارہ ہوٹل '.repeat(20)}${i}`.slice(-200) }));
  await pi.remember(w.db, { email: SALES, name: 'Test Sales', owner: false }, '2026-12-22T08:00:00.000Z', { agents: long, vendors: long });
  const full = await pi.readMemory(w.db);
  check('and it always fits into one record: of very long names it keeps fewer, the newest and the CEO\'s', Buffer.byteLength(JSON.stringify(full)) < 1000000
    && full.agents.length > 300 && full.agents[0].key === 'name 0' && full.agents.at(-1).key === long.at(-1).key && full.vendors.at(-1).key === long.at(-1).key,
  `${full.agents.length} and ${full.vendors.length} names, ${Buffer.byteLength(JSON.stringify(full))} bytes`);
  // Whatever stands in it, it never stops an import.
  w.put('postingSettings/importMap', { agents: [null, 'x', {}, { key: 'sample tours', id: 'AG7', at: 'yesterday' }, { key: 'demo travels' }], vendors: 'none' });
  const odd = await w.store(HOTEL_DESK, 'hotel', [['Guest name', 'Hotel', 'Agent'], ['Traveller One', 'Sample Tower Makkah', 'Sample Tours'], ['Traveller Two', 'Sample Tower Makkah', 'Demo Travels']], { accounts: { 'demo travels': 'AG1' } });
  check('a damaged entry in it stops no import, and what is whole is used', odd.status === 200 && same(odd.accounts.map((a) => [a.agentId, a.how, a.by, a.at]), [['AG7', 'remembered', '', ''], ['AG1', 'chosen', '', '']])
    && same(w.get('postingSettings/importMap').agents.map((x) => x.key), ['sample tours', 'demo travels']), JSON.stringify([odd, w.get('postingSettings/importMap')]));
  w.close();
}

console.log('\n5. what is said of a sheet, and stops nothing');
{
  const w = await world();
  const HEAD = ['Guest name', 'Hotel', 'Check-in', 'Check-out'];
  const stay = (n, from = '2027-01-10', to = '2027-01-14') => [`Traveller ${n}`, 'Sample Tower Makkah', from, to];
  const odd = await w.check(HOTEL_DESK, 'hotel', [[...HEAD, 'Vendor', 'Cost (SAR)', '', 'Hotel', 'Mobile', ' سیریل '],
    [...stay(1), 'Sample Hotels Group', '400', '', 'Sample Plaza Madinah', '', '1'], [...stay(2), '', '400', 'x', '', '  ', '2', '', 'beyond the headings']]);
  check('a column nobody reads is named in the sheet\'s own words; without a heading, or when it is there twice, by its letter; an empty one is not worth a word',
    same(odd.unread, ['Vendor', 'Cost (SAR)', 'Column G (no heading)', 'Hotel (column H)', 'سیریل', 'Column L (no heading)']) && odd.count.valid === 2, JSON.stringify(odd.unread));
  const wide = await w.check(HOTEL_DESK, 'hotel', [[...HEAD, ...Array.from({ length: 40 }, (_, i) => `Extra ${i + 1}`)], [...stay(1), ...Array(40).fill('x')]]);
  check('forty of them are not forty names', wide.unread.length === 30 && wide.unread[28] === 'Extra 29' && wide.unread[29] === '11 more', JSON.stringify(wide.unread));
  check('nothing is said of a sheet that is as it should be', same([(await w.check(HOTEL_DESK, 'hotel', [HEAD, stay(1)]))].map((r) => [r.unread, r.notes, r.rows[0].notes]), [[[], [], []]]));

  const days = await w.check(HOTEL_DESK, 'hotel', [HEAD, stay(1, '25/12/2026', '14/01/2027'), stay(2, '01/10/2027', '46400'), stay(3, '02/10/2027', '15 Oct 2027')]);
  check('one line for each date column that says a day as 01/10/2027, by a date that can be read two ways when there is one', same(days.notes.slice(0, 2), [
    'Check-in read day-first: 01/10/2027 = 1 Oct 2027. Not right? Cancel and fix the sheet.',
    'Check-out read day-first: 14/01/2027 = 14 Jan 2027. Not right? Cancel and fix the sheet.']) && days.rows[1].fields.checkIn === '2027-10-01', JSON.stringify(days.notes));
  const plain = await w.check(HOTEL_DESK, 'hotel', [HEAD, stay(1, '2027-01-10', '46400'), stay(2, '10 Jan 2027', '14-Jan-2027'), stay(3, '99/99/2027', '')]);
  check('no such line for Excel\'s own dates, for a month in letters or for what is no date', !plain.notes.length, JSON.stringify(plain.notes));

  const without = async (cols) => (await w.check(HOTEL_DESK, 'hotel', [HEAD.filter((_, i) => cols.includes(i)), stay(1).filter((_, i) => cols.includes(i))]));
  const noOut = await without([0, 1, 2]);
  check('a sheet without a Check-out column says what that means, and imports', same(noOut.notes, ['Your sheet has no Check-out column: these rows can be priced only as a total until the dates are filled in.'])
    && noOut.count.valid === 1, JSON.stringify(noOut));
  check('the same for Check-in, and for both in one line', /has no Check-in column:/.test((await without([0, 1, 3])).notes[0]) && /has no Check-in or Check-out column:/.test((await without([0, 1])).notes[0]));

  const sales = async (...amounts) => (await w.check(HOTEL_DESK, 'hotel', [[...HEAD, 'Sale amount (PKR)'], ...amounts.map((a, i) => [...stay(i + 1), a])])).notes;
  check('one small amount on every row looks like no price', same(await sales('77', '77', 'Rs 77'), ['Sale amount is 77 on all 3 rows. Is this a price?']), JSON.stringify(await sales('77', '77', 'Rs 77')));
  check('on some of the rows too; rows without an amount are counted honestly', same(await sales('77', '', '77', '77'), ['Sale amount is 77 on 3 of 4 rows. Is this a price?']));
  check('two rows, two amounts or a real price are not asked about', same([await sales('77', '77'), await sales('77', '77', '78'), await sales('1000', '1000', '1000'), await sales('', '', '')], [[], [], [], []]));

  w.put('postingSettings/importMap', { agents: [{ key: 'demo travels', sheet: 'Demo Travels', id: 'AG2', name: 'Test Agent Two', by: HOTEL_DESK, byName: 'Hotel Desk', at: '2026-12-21T08:00:00.000Z', ceo: false }], vendors: [] });
  const ASK = 'Guest name is an agent\'s name. Is this the traveller?';
  const guests = ['Test Tours One', 'SAMPLE  holidays', 'AG-0007', 'Demo Travels', 'Sample Tours', 'Traveller One', 'Test Vendor One'];
  const named = await w.check(HOTEL_DESK, 'hotel', [[...HEAD, 'Agent'], ...guests.map((g) => [g, ...stay(1).slice(1), 'Sample Tours'])], { accounts: { 'sample tours': 'AG7' } });
  check('an agency in the Guest name cell is asked about: an account\'s name, its company, its code, a name chosen before, and the one this very sheet uses',
    same(named.rows.map((_, i) => said(named, i)), [[ASK], [ASK], [ASK], [ASK], [ASK], [], []]) && named.count.valid === guests.length, JSON.stringify(named.rows.map((r) => r.notes)));
  const unknown = await w.check(HOTEL_DESK, 'hotel', [[...HEAD, 'Agent'], ['Sample Tours', ...stay(1).slice(1), 'Sample Tours'], ['Traveller One', ...stay(1).slice(1), 'Traveller One']]);
  check('a name nobody knows yet is not called an agent\'s: a walk-in guest may stand in both cells', !said(unknown, 0).length && !said(unknown, 1).length, JSON.stringify(unknown.rows));
  const other = await w.check(ACCOUNTS, 'umrah', [['Pilgrim name', 'Passport number', 'Package'], ['Test Tours One', 'ZZ0000001', 'Economy Umrah']]);
  check('in each service\'s own word for the traveller', same(said(other), ['Pilgrim name is an agent\'s name. Is this the traveller?']));
  w.close();
}
{
  const w = await world();
  const HEAD = ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Rate', 'Currency'];
  const table = (...cells) => [HEAD, ...cells.map(([sale, money], i) => [`Traveller ${i + 1}`, 'Sample Tower Makkah', '2027-01-10', '2027-01-14', sale, money])];
  const money = async (...cells) => {
    const r = await w.check(HOTEL_DESK, 'hotel', table(...cells));
    return r.rows.map((x) => [x.fields.salePkr, x.notes[0] || x.errors[0] || '']);
  };
  check('a price that the Currency column says is SAR is not taken as rupees; the row comes in', same(await money(['470', 'SAR'], ['36190', 'PKR'], ['470', 'Saudi Riyal'], ['120', '$'], ['', 'SAR']), [
    [0, 'Sale 470 not taken: the Currency column says SAR.'], [36190, ''], [0, 'Sale 470 not taken: the Currency column says SAR.'],
    [0, 'Sale 120 not taken: the Currency column says USD.'], [0, '']]), JSON.stringify(await money(['470', 'SAR'], ['36190', 'PKR'], ['470', 'Saudi Riyal'], ['120', '$'], ['', 'SAR'])));
  check('a blank cell beside rows that say SAR is no word for rupees', same(await money(['470', 'SAR'], ['470', '']), [[0, 'Sale 470 not taken: the Currency column says SAR.'],
    [0, 'Sale 470 not taken: the Currency column is empty here and says SAR on other rows.']]));
  check('a column of rupees, of rates of exchange or of nothing changes nothing', same([await money(['45000', 'PKR'], ['45000', '']), await money(['45000', '77'], ['45000', '1']), await money(['45000', ''], ['45000', '-'])],
    Array(3).fill([[45000, ''], [45000, '']])));
  check('a word that is no currency is no word for rupees either', same(await money(['470', 'cash']), [[0, 'Sale 470 not taken: the Currency column says cash.']]));
  check('a price in riyals in the sale cell itself still fails the row, and says where it belongs', same(await money(['SAR 470', ''], ['470 sr', ''], ['forty', '']), [
    [0, 'Sale amount "SAR 470" is not a rupee amount. Write rupees only here; a price in SAR is typed when posting.'],
    [0, 'Sale amount "470 sr" is not a rupee amount. Write rupees only here; a price in SAR is typed when posting.'],
    [0, 'Sale amount (PKR) "forty" is not an amount.']]), JSON.stringify(await money(['SAR 470', ''], ['470 sr', ''], ['forty', ''])));
  const both = await w.check(HOTEL_DESK, 'hotel', table(['SAR 470', 'SAR'], ['470', 'SAR']));
  check('said in both cells, it is one price in riyals and no error; and the column counts as read', both.count.valid === 2 && same(said(both, 0), ['Sale SAR 470 not taken: the Currency column says SAR.'])
    && !both.unread.length && !both.notes.length, JSON.stringify(both));

  // What is said of a row stays with it, and holds nothing back.
  await w.store(HOTEL_DESK, 'hotel', [[...HEAD, 'Agent', 'City'], ['Test Tours One', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', '470', 'SAR', 'AG-0007', 'Makkah']]);
  const [row] = (await w.board('hotel')).rows;
  const NOTES = ['Sale 470 not taken: the Currency column says SAR.', 'Guest name is an agent\'s name. Is this the traveller?'];
  check('the notes are stored with the row and the board shows them', same(row.notes, NOTES) && same(w.rows()[0].notes, NOTES), JSON.stringify(row));
  check('they are no reason to hold it back: only the price is asked for', same(row.reasons, ['Rate required']) && row.block === 'Rate required' && !row.errors.length && row.state === 'imported' && row.agentId === 'AG7', JSON.stringify(row));
  const done = await w.call(ACCOUNTS, '/admin/posting/post', { ids: [row.id], agentId: 'AG7', rates: { [row.id]: 36190 } });
  check('and with a price it posts', done.status === 200 && (done.body.postings || []).length === 1 && done.body.postings[0].totalPkr === 36190, JSON.stringify(done.body));
  const [after] = (await w.board('hotel')).rows;
  check('the price that was not taken is no news any more; the agency in the guest\'s cell still is', same(after.notes, NOTES.slice(1)) && !!after.posting, JSON.stringify(after.notes));
  const again = await w.check(HOTEL_DESK, 'hotel', [[...HEAD, 'Agent'], ['Test Tours One', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', '470', 'SAR', 'AG-0007']]);
  check('nothing is said of a row that is there already: nothing is done with it', /^Already imported and posted/.test(again.rows[0].already) && !said(again).length, JSON.stringify(again.rows));
  w.close();
}
{
  // Where the two halves of the import meet: a correction works the notes
  // out again (notesLeft), and answers no question by doing so.
  const w = await world();
  const ASK = 'Guest name is an agent\'s name. Is this the traveller?';
  const TRIP = 'This passport is on another row already (Economy Umrah, no travel date). Is this a second trip?';
  await w.store(HOTEL_DESK, 'hotel', [['Guest name', 'Hotel', 'Guests'], ['Test Tours One', 'Sample Tower Makkah', '2 adults']]);
  await w.store(ACCOUNTS, 'umrah', [['Pilgrim name', 'Passport number', 'Package'], ['Traveller One', 'ZZ0000001', 'Economy Umrah'], ['Traveller One', 'ZZ0000001', 'Umrah Economy']]);
  const [stay, , trip] = w.rows();
  const notes = async (row, fields) => (await w.call(ACCOUNTS, '/admin/posting/update', { id: row.id, fields })).body.notes;
  check('a question stays while something else on the row is corrected, and goes when what it asks about is changed',
    same([await notes(stay, { city: 'Makkah' }), await notes(stay, { guests: 2 }), await notes(stay, { name: 'Traveller Two' })], [['Guests "2 adults" not read; fill in later.', ASK], [ASK], []]), JSON.stringify(w.rows()[0].notes));
  check('so nobody types a supplier and loses the word that a pilgrim may be charged twice', same([await notes(trip, { supplier: 'Sample Supplier' }), await notes(trip, { travelDate: '2027-06-15' })], [[TRIP], []]), JSON.stringify(w.rows()[2].notes));
  w.close();
}
{
  const w = await world();
  const HEAD = ['Pilgrim name', 'Passport number', 'Package', 'Travel date', 'Return'];
  const trip = (n, from, to) => [`Traveller ${n}`, `ZZ000000${n}`, 'Economy Umrah', from, to];
  const r = await w.store(ACCOUNTS, 'umrah', [HEAD, trip(1, '2027-01-15', '29/01/2027'), trip(2, '2027-01-15', 'open'), trip(3, '2027-01-15', '01/01/2027'), trip(4, '', '46411')]);
  check('an Umrah return date that cannot be read, or lies before the travel date, never fails a row that imported until now: it is left out and said',
    r.count.valid === 4 && same(r.rows.map((x) => [x.fields.returnDate, ...x.notes]), [['2027-01-29'], ['', 'Return date "open" not read; fill in later.'],
      ['', 'Return date 1 Jan 2027 is before the travel date, so it was not taken; fill in later.'], ['2027-01-24']]), JSON.stringify(r.rows));
  const id = w.rows().find((x) => x.fields.name === 'Traveller 1').id;
  const u = await w.call(ACCOUNTS, '/admin/posting/update', { id, fields: { returnDate: '2027-01-01' } });
  check('typed with the pencil it is checked as for every service', u.status === 400 && same(u.body.errors, ['Return date is before the travel date.'])
    && w.get(`postingRows/${id}`).fields.returnDate === '2027-01-29', JSON.stringify(u.body));
  w.close();
}
{
  // A sheet's own nights reach the check of the row (cleanRow), as `nights`.
  const seen = [];
  sp.parseTable('hotel', [['Guest name', 'Hotel', 'No. of nights'], ['Traveller One', 'Sample Tower Makkah', '4 nights']], (cells) => { seen.push(cells.nights); return []; });
  check('a hotel sheet\'s Nights are handed on to the check of the row, by any of their names', same(seen, ['4 nights']));
  const w = await world();
  const HEAD = ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Nights'];
  const agrees = await w.check(HOTEL_DESK, 'hotel', [HEAD, ['Traveller One', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', '4']]);
  check('nights that agree with the dates are read, and nothing is said', agrees.count.valid === 1 && !agrees.unread.length && !said(agrees).length, JSON.stringify(agrees));
  const words = await w.check(HOTEL_DESK, 'hotel', [HEAD, ['Traveller One', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', 'half board']]);
  check('a Nights column without any number in it is not read', same(words.unread, ['Nights']) && words.count.valid === 1, JSON.stringify(words));
  if (NIGHTS) {
    const r = await w.store(HOTEL_DESK, 'hotel', [HEAD, ['Traveller One', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', '4'], ['Traveller Two', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', '5']]);
    check('nights that contradict the dates fail the row', same(r.rows.map((x) => x.errors), [[], ['Nights 5 in the sheet, but 10 Jan 2027 to 14 Jan 2027 is 4 nights. Correct the dates or the nights.']]), JSON.stringify(r.rows));
    check('every hotel row carries its nights', w.rows().every((x) => x.fields.nights === 4), JSON.stringify(w.rows()));
    // Stored before anybody looked at the nights: the same sheet makes no second row of it.
    w.storedBefore('hotel', [HEAD, ['Traveller Three', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', '9']]);
    const known = await w.check(HOTEL_DESK, 'hotel', [HEAD, ['Traveller Three', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', '9']]);
    check('a stay that was imported before, with other nights in its sheet, is still the same row', known.rows[0].already === 'Already imported.', JSON.stringify(known.rows));
  } else console.log('  --    nights are not worked out in cleanRow here: what a sheet says of them is not checked');
  w.close();
}

console.log('\n6. the CEO\'s own sheet, and who may do what');
{
  const w = await world();
  const REFUSED = 'This looks like the CEO\'s Full detail sheet. The basic import reads only the rupee Sale amount. Import it from the CEO\'s door, or remove the money columns.';
  const full = [['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Agent account', 'Selling rate', 'Selling currency', 'Selling ROE', 'Selling basis', 'Vendor account', 'Cost rate'],
    ['Traveller One', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', 'AG-0007', '470', 'SAR', '77', 'Per room per night', 'Test Vendor One', '400']];
  const r = await w.store(HOTEL_DESK, 'hotel', full);
  check('the CEO\'s sheet is refused in words, and nothing is stored', r.status === 400 && r.error === REFUSED && !w.rows().length, JSON.stringify(r));
  check('dropped on another service\'s screen it says the same, not which heading is missing', (await w.check(ACCOUNTS, 'visa', full)).error === REFUSED);
  const by = (...money) => w.check(HOTEL_DESK, 'hotel', [['Guest name', 'Hotel', ...money], ['Traveller One', 'Sample Tower Makkah', ...money.map(() => '470')]]);
  check('two of its own headings are enough, however they are typed', (await by('SELLING-RATE', ' cost rate ')).status === 400);
  const one = await by('Selling rate');
  check('one alone is a column like any other that is not read: its figure is not taken as rupees', one.status === 200 && same(one.unread, ['Selling rate']) && one.rows[0].fields.salePkr === 0, JSON.stringify(one));
  const twice = await by('Selling rate', 'Selling rate');
  check('the same one twice is still one', twice.status === 200 && twice.count.valid === 1);
  const read = new Set(SERVICES.flatMap((s) => [...sp.SERVICES[s].fields, ...(sp.SERVICES[s].compared || [])].flatMap((f) => f.aliases)));
  check('none of the CEO\'s headings is read by a basic sheet, so none can be swallowed', pi.CEO_HEADINGS.length === 13 && pi.CEO_HEADINGS.every((h) => !read.has(sp.norm(h))), pi.CEO_HEADINGS.filter((h) => read.has(sp.norm(h))).join());
  check('no template of the basic import is taken for his', SERVICES.every((s) => pi.ceoHeadings(sp.template(s)[0]) === 0 && pi.ceoHeadings(sp.SERVICES[s].fields.map((f) => f.label)) === 0)
    && OLD_TEMPLATES.every(([, head]) => pi.ceoHeadings(head) === 0));

  const stay = [['Guest name', 'Hotel', 'Agent'], ['Traveller One', 'Sample Tower Makkah', 'Test Agent One']];
  const door = async (email, service, table) => { const a = await w.check(email, service, table); return [a.status, a.error || '']; };
  check('who may import stays as it is: the desk its own service, Sales and Accounts all, a login that only looks none', same([
    (await door(HOTEL_DESK, 'hotel', stay))[0], (await door(SALES, 'hotel', stay))[0], (await door(ACCOUNTS, 'hotel', stay))[0], (await door(OWNER, 'hotel', stay))[0]], [200, 200, 200, 200])
    && same([(await door(VISA_DESK, 'hotel', stay))[0], (await door(VIEWER, 'visa', stay))[0], (await door('nobody@example.test', 'hotel', stay))[0]], [403, 403, 403])
    && (await door(ACCOUNTS, 'insurance', stay))[0] === 403, JSON.stringify([await door(VISA_DESK, 'hotel', stay), await door(VIEWER, 'visa', stay), await door('nobody@example.test', 'hotel', stay), await door(ACCOUNTS, 'insurance', stay)]));
  check('a login that may not import learns nothing of the accounts on a sheet', !(await w.check(VIEWER, 'visa', stay)).accounts);

  const old = await w.check(HOTEL_DESK, 'hotel', stay);
  check('a console from before gets every part of the answer it knows', old.ok === true && old.dryRun === true && same(old.count, { total: 1, valid: 1, invalid: 0, duplicates: 0 })
    && ['line', 'fields', 'errors', 'already', 'agentName'].every((k) => k in old.rows[0]) && old.rows[0].agentName === 'Test Agent One');
  for (const accounts of [null, 'AG7', 7, [], ['AG7'], { 'test agent one': null }, { 'test agent one': { id: 'AG7' } }]) {
    const x = await w.check(HOTEL_DESK, 'hotel', stay, { accounts });
    if (x.status !== 200 && !/is not on the list any more/.test(x.error || '')) check(`accounts sent as ${JSON.stringify(accounts)}`, false, JSON.stringify(x));
  }
  const real = await w.store(HOTEL_DESK, 'hotel', stay);
  const batch = w.get(`postingBatches/${real.batch}`);
  check('the import is kept in the history as before', /^B\d{14}[A-Z0-9]{4}$/.test(real.batch) && batch.source === 'hotel.xlsx' && batch.byName === 'Hotel Desk' && batch.valid === 1
    && [...w.db.store].some(([k, v]) => k.startsWith('activity/') && v.action === 'Hotel sheet imported' && v.detail === `hotel.xlsx: 1 valid, 0 failed, 0 already imported (${real.batch})`), JSON.stringify(batch));
  const strange = [undefined, 'x', [], [[]], [['Guest name', 'Hotel']], [null, null], [['Guest name', 'Hotel'], null, 'x', 7], [['Guest name', 'Hotel'], [{ a: 1 }, ['b']]]];
  const answers = [];
  for (const table of strange) answers.push((await w.check(HOTEL_DESK, 'hotel', table)).status);
  check('a table that is none is refused in words, never a fault of the server', answers.every((x) => x === 400 || x === 200), JSON.stringify(answers));
  w.close();
}

console.log('\n7. the sample sheets, for the console\'s tests too');
/** The sheets of fixtures/posting-sheets.json; what is answered is asked, not written here. */
const T = (service) => sp.template(service)[0];
const GROUP = ['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests', 'Room type', 'Confirmation number', 'Agent', 'Vendor', 'Cost (SAR)', 'Sale amount (PKR)'];
const MAKKAH = ['Sample Tower Makkah', 'Makkah'], MADINAH = ['Sample Plaza Madinah', 'Madinah'];
const inGroup = (n, name, [hotel, city], from, to, agent = 'Sample Tours') => [name, hotel, city, from, to, '2', '4', 'Double', `HCN${String(n).padStart(5, '0')}`, agent, 'Sample Hotels Group', '400', '77'];
const SAMPLES = [
  { name: 'hotel-group', service: 'hotel', about: 'The owner\'s picture of 22 December: a name chosen before, one nobody knows, an agency as the guest, a price of 77 on every row. Traveller Six was imported and posted before.',
    table: [GROUP,
      inGroup(1, 'Traveller One', MAKKAH, '10/01/2027', '14/01/2027'),
      inGroup(2, 'Traveller Two', MADINAH, '14/01/2027', '20/01/2027'),
      inGroup(3, 'Sample Tours', MAKKAH, '10/01/2027', '14/01/2027'),
      inGroup(4, 'Traveller Four', MAKKAH, '10/01/2027', '14/01/2027', 'Demo Travels'),
      inGroup(5, 'Traveller Five', MAKKAH, '14/01/2027', '10/01/2027'),
      inGroup(6, 'Traveller Six', MADINAH, '14/01/2027', '17/01/2027'),
      inGroup(7, 'Traveller Seven', MAKKAH, '10/01/2027', '14/01/2027'),
      inGroup(8, 'Traveller Eight', MAKKAH, '10/01/2027', '11/01/2027', 'Demo Travels'),
      inGroup(9, 'Traveller Nine', MAKKAH, '10/01/2027', 'after Umrah', 'Demo Travels'),
      ...['Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen'].map((n, i) => inGroup(10 + i, `Traveller ${n}`, i % 2 ? MADINAH : MAKKAH, '10/01/2027', '14/01/2027'))] },
  { name: 'hotel-accounts-chosen', service: 'hotel', about: 'The check asked again after an account was chosen for one name and "No account" for another.',
    accounts: { 'demo travels': 'AG1', 'sample holidays group': '' },
    table: [['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Agent'], ['Traveller One', ...MAKKAH, '2027-01-10', '2027-01-14', 'Sample Tours'],
      ['Traveller Two', ...MAKKAH, '2027-01-10', '2027-01-14', 'Demo Travels'], ['Traveller Three', ...MAKKAH, '2027-01-10', '2027-01-14', 'Sample Holidays Group']] },
  { name: 'hotel-agency-as-guest', service: 'hotel', about: 'The agency stands in every Guest name cell, and the sheet has no Agent column.',
    table: [['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Confirmation number'], ...[1, 2, 3].map((n) => ['Test Tours One', MAKKAH[0], '2027-01-10', '2027-01-14', `HCN0010${n}`])] },
  { name: 'hotel-in-riyals', service: 'hotel', about: 'A Currency column, and a price in riyals in the sale cell itself.',
    table: [['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Agent', 'Rate', 'Currency'], ['Traveller One', ...MAKKAH, '2027-01-10', '2027-01-14', 'AG-0007', '470', 'SAR'],
      ['Traveller Two', ...MAKKAH, '2027-01-10', '2027-01-14', 'AG-0007', '36,190', 'PKR'], ['Traveller Three', ...MAKKAH, '2027-01-10', '2027-01-14', 'AG-0007', '470', ''],
      ['Traveller Four', ...MAKKAH, '2027-01-10', '2027-01-14', 'AG-0007', 'SAR 470', 'PKR']] },
  { name: 'hotel-without-dates', service: 'hotel', about: 'No Check-in and no Check-out column: it imports, and can be priced only as a total.',
    table: [['Guest name', 'Hotel', 'City', 'Agent'], ['Traveller One', ...MAKKAH, 'Test Agent One'], ['Traveller Two', ...MADINAH, 'Test Agent One']] },
  { name: 'hotel-nights', service: 'hotel', about: 'Nights that agree with the dates, that do not, that are no number, that have no dates; and a count in words.',
    table: [['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Nights', 'Guests', 'Agent'], ['Traveller One', ...MAKKAH, '2027-01-10', '2027-01-14', '4', '2', 'AG-0007'],
      ['Traveller Two', ...MAKKAH, '2027-01-10', '2027-01-14', '5', '2', 'AG-0007'], ['Traveller Three', ...MAKKAH, '2027-01-10', '2027-01-14', 'half board', '2', 'AG-0007'],
      ['Traveller Four', ...MAKKAH, '', '', '4 nights', '2', 'AG-0007'], ['Traveller Five', ...MAKKAH, '2027-01-10', '2027-01-14', '', '2 adults', 'AG-0007']] },
  { name: 'visa-19-december', service: 'visa', about: 'The owner\'s format of 19 December, as a file on a clerk\'s computer has it.',
    table: [['Passenger name', 'Passport number', 'Visa type', 'Gender'], ['Traveller One', 'ZZ0000001', 'Umrah', 'Male'], ['Traveller Two', 'zz 000 0002', 'Umrah', 'خاتون'],
      ['Traveller Three', 'ZZ0000003', 'Umrah', 'مرد'], ['Traveller Four', '12', 'Visit', 'M'], ['Traveller Five', '', 'Visit', 'f'],
      ['TRAVELLER ONE', 'ZZ-0000001', 'umrah', ''], ['Traveller Six', 'ZZ0000006', 'Umrah', '']] },
  { name: 'visa-16-december', service: 'visa', about: 'The format of 16 to 19 December: eight columns.',
    table: [['Passenger name', 'Passport number', 'Nationality', 'Passport expiry', 'Visa type', 'Visa country', 'Travel date', 'Return date'],
      ['Traveller One', 'ZZ0000021', 'Sampleland', '15/01/2030', 'Umrah', 'Saudi Arabia', '15/01/2027', '05/02/2027'], ['Traveller Two', 'ZZ0000022', 'Sampleland', '47498', 'Umrah', 'Saudi Arabia', '46402', '46423']] },
  { name: 'visa-with-agent', service: 'visa', about: 'Today\'s template with its example row left in: accounts by code, by name, by both, a name two accounts have, and none.',
    table: [...sp.template('visa'), ['Traveller One', 'ZZ0000011', 'Umrah', 'Male', '2027-01-15', '2027-01-29', 'AG-0007'], ['Traveller Two', 'ZZ0000012', 'Umrah', 'Female', '2027-01-15', '2027-01-29', 'test agent one'],
      ['Traveller Three', 'ZZ0000013', 'Umrah', 'Male', '2027-01-15', '2027-01-29', 'Test Tours One · AG-0007'], ['Traveller Four', 'ZZ0000014', 'Umrah', 'Male', '2027-01-15', '2027-01-29', 'Test Tours Twice'],
      ['Traveller Five', 'ZZ0000015', 'Umrah', 'Female', '', '', '']] },
  { name: 'tickets', service: 'ticket', about: 'Tickets by their PNR, by their number, by both and by neither.',
    table: [T('ticket'), ['Traveller One', 'ZZ0000031', 'ABC123', '', 'Sample Air', 'LHE-JED', '2027-01-15', 'AG-0007'], ['Traveller Two', 'ZZ0000032', '', '0000000000002', 'Sample Air', 'LHE-JED', '2027-01-15', 'AG-0007'],
      ['Traveller Three', 'ZZ0000033', 'ABC123', '0000000000003', 'Sample Air', 'JED-LHE', '2027-01-29', 'AG-0007'], ['Traveller Four', '', '', '', '', '', '', ''], ['Traveller Two', 'ZZ0000032', '', '0000000000002', 'Sample Air', 'LHE-JED', '2027-01-15', 'AG-0007']] },
  { name: 'transfers', service: 'transport', about: 'Two transfers of one passenger; a time as Excel keeps it; Vendor is read as Supplier, the driver\'s number by nobody.',
    table: [['Passenger name', 'Date', 'Time', 'Pickup', 'Drop-off', 'Vehicle or service', 'Passengers', 'Vendor', 'Driver mobile', 'Agent'],
      ['Traveller One', '46397', '0.604166666666667', 'Jeddah Airport', MAKKAH[0], 'Bus', '4', 'Sample Transporter', '0300 0000000', 'AG-0007'],
      ['Traveller One', '46401', '3:30 PM', MAKKAH[0], MADINAH[0], 'Bus', '4', 'Sample Transporter', '', 'AG-0007'], ['Traveller Two', '10/01/2027', '', 'Jeddah Airport', '', '', '', '', '', '']] },
  { name: 'umrah-second-trip', service: 'umrah', about: 'Traveller One was imported before without a travel date: the same package is known, another one is asked about.',
    table: [T('umrah'), ['Traveller One', 'ZZ0000001', 'Economy Umrah', '', '', '', '', '', '', 'AG-0007'], ['Traveller One', 'ZZ0000001', 'Hajj 2027', '', '', '40', '', '', '', 'AG-0007'],
      ['Traveller Two', 'ZZ0000002', 'Economy Umrah', '2027-01-15', '2027-01-29', '14', MAKKAH[0], MADINAH[0], 'Quad', 'AG-0007'], ['Traveller Three', 'ZZ0000003', 'Economy Umrah', '2027-01-15', 'open', '14', '', '', '', 'AG-0007']] },
  { name: 'tour', service: 'tour', about: 'A tour by today\'s template.',
    table: [T('tour'), ['Traveller One', 'ZZ0000041', 'Sampleland', '15/01/2027', '22/01/2027', '4', 'AG-0007'], ['Traveller Two', '', 'Sampleland', '15/01/2027', '10/01/2027', '1', 'Demo Travels']] },
  { name: 'template-only', service: 'hotel', about: 'The template as it was downloaded.', table: sp.template('hotel') },
  { name: 'visa-on-the-hotel-screen', service: 'hotel', about: 'A sheet of another service.', table: [T('visa'), ['Traveller One', 'ZZ0000051', 'Umrah', 'Male', '', '', '']] },
  { name: 'ceo-full-detail', service: 'hotel', about: 'The CEO\'s own sheet on the basic import.',
    table: [['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Rooms', 'Agent account', 'Selling rate', 'Selling currency', 'Selling ROE', 'Selling basis', 'Vendor account', 'Cost rate', 'Cost currency', 'Cost ROE', 'Cost basis'],
      ['Traveller One', MAKKAH[0], '2027-01-10', '2027-01-14', '2', 'AG-0007', '470', 'SAR', '77', 'Per room per night', 'Test Vendor One', '400', 'SAR', '77', 'Per room per night']] },
];
/** What needs the nights and the counts of cleanRow; not to be had without that part. */
const WITH_NIGHTS = ['hotel-nights'];

/** JSON with a line for each row, so that a change of it can be read. */
function laidOut(v, pad = '') {
  const flat = (x) => x === null || typeof x !== 'object';
  if (flat(v) || Object.values(v).every(flat)) return JSON.stringify(v);
  const deep = !Array.isArray(v) || 'table' in v[0];
  const parts = Object.entries(v).map(([k, x]) => `${pad}  ${Array.isArray(v) ? '' : `${JSON.stringify(k)}: `}${deep ? laidOut(x, `${pad}  `) : JSON.stringify(x)}`);
  const [open, close] = Array.isArray(v) ? '[]' : '{}';
  return `${open}\n${parts.join(',\n')}\n${pad}${close}`;
}
{
  const w = await world();
  w.put('postingSettings/importMap', { agents: [{ key: 'sample tours', sheet: 'Sample Tours', id: 'AG7', name: 'Test Tours One', by: HOTEL_DESK, byName: 'Hotel Desk', at: '2026-12-22T06:40:00.000Z', ceo: false }], vendors: [] });
  const group = SAMPLES[0].table;
  w.storedBefore('hotel', [group[0], group.find((r) => r[0] === 'Traveller Six')], { agentId: 'AG7', agentName: 'Test Tours One',
    posting: { invoice: 'MF-INV-20261222-0003', ref: 'MF-PST-20261222-0003', amountPkr: 108570 } });
  w.storedBefore('umrah', [['Pilgrim name', 'Passport number', 'Package'], ['Traveller One', 'ZZ0000001', 'Economy Umrah']]);

  const now = { about: 'Made-up sheets for the Posting Center\'s import, and what the server answers to a check of each. Read by tool/rules/postingimport.test.mjs, which writes it with --write, and by the console\'s tests.', agents: [], services: {}, sheets: [] };
  for (const s of SERVICES) {
    const { label, fields, columns, template, agents } = await w.board(s);
    now.services[s] = { label, fields, columns, template };
    now.agents = agents;
  }
  for (const { name, service, about, table, accounts } of SAMPLES) {
    const { status, body } = await w.call(ACCOUNTS, '/admin/posting/import', { service, source: `${name}.xlsx`, table, dryRun: true, ...(accounts ? { accounts } : {}) });
    now.sheets.push({ name, service, about, table, ...(accounts ? { accounts } : {}), status, answer: body });
  }
  w.close();
  if (process.argv.includes('--write')) {
    if (NIGHTS) {
      writeFileSync(SHEETS, `${laidOut(now)}\n`);
      console.log('  --    written: tool/rules/fixtures/posting-sheets.json');
    } else check('the sheets are written where nights are worked out', false, 'cleanRow gives a stay no nights here, and the console\'s tests need them');
  }
  const kept = JSON.parse(readFileSync(SHEETS, 'utf8'));
  /** A stay's nights are left out of the comparison where there are none. */
  const known = (sheet) => (NIGHTS || sheet.service !== 'hotel' || !sheet.answer.rows ? sheet
    : { ...sheet, answer: { ...sheet.answer, rows: sheet.answer.rows.map(({ fields: { nights, ...fields }, ...r }) => ({ ...r, fields })) } });
  const sorted = (v) => (v === null || typeof v !== 'object' ? v : Array.isArray(v) ? v.map(sorted)
    : Object.fromEntries(Object.keys(v).sort().map((k) => [k, sorted(v[k])])));
  const equal = (a, b) => same(sorted(a), sorted(b));
  check('the lists and the templates of all six services are the ones in the file', equal(kept.services, now.services) && equal(kept.agents, now.agents), 'meant to be? run with --write');
  check('the file has these sheets and no others', same(kept.sheets.map((x) => x.name), now.sheets.map((x) => x.name)));
  for (const sheet of now.sheets) {
    if (!NIGHTS && WITH_NIGHTS.includes(sheet.name)) { console.log(`  --    ${sheet.name}: not compared, nights are not worked out here`); continue; }
    const was = kept.sheets.find((x) => x.name === sheet.name);
    check(`${sheet.name}: ${sheet.answer.error ? `"${sheet.answer.error.slice(0, 60)}…"` : `${sheet.answer.count.total} rows, ${sheet.answer.count.valid} valid`}, as the file says`, !!was && equal(known(was), known(sheet)),
      `now ${JSON.stringify(sheet.answer)}`);
  }

  // The file is read by anyone: nobody in it is real.
  const cells = kept.sheets.flatMap(({ table }) => table.slice(1).flatMap((line) => line.map((c, i) => [table[0][i], c]))).filter(([, c]) => c);
  const MADE_UP = { passport: /^(zz[\s-]?0+[\s-]?\d+|AB1234567|12)$/i, name: /^(traveller \w+|sample tours|test tours one|muhammad ali \(example\))$/i };
  const real = cells.filter(([h, c]) => (/passport number/i.test(h) && !MADE_UP.passport.test(c)) || (/^(passenger|guest|pilgrim|traveller) name$/i.test(h) && !MADE_UP.name.test(c)));
  check('every traveller and every passport in it is made up', cells.length > 300 && !real.length, JSON.stringify(real.slice(0, 5)));
  const group16 = kept.sheets[0].answer;
  check('the owner\'s picture comes out as approved: 16 rows, 13 valid, 2 with problems, 1 already imported, three amber lines and two accounts',
    same(group16.count, { total: 16, valid: 13, invalid: 2, duplicates: 1 }) && same(group16.unread, ['Vendor', 'Cost (SAR)'])
    && group16.notes.includes('Check-in read day-first: 10/01/2027 = 10 Jan 2027. Not right? Cancel and fix the sheet.') && group16.notes.includes('Sale amount is 77 on all 16 rows. Is this a price?')
    && same(group16.accounts.map((a) => [a.sheet, a.agentName, a.code, a.how, a.by, a.at]), [['Sample Tours', 'Test Tours One', 'AG-0007', 'remembered', 'Hotel Desk', '2026-12-22'], ['Demo Travels', '', '', '', '', '']])
    && group16.rows[5].already === 'Already imported and posted (MF-INV-20261222-0003).' && same(group16.rows[2].notes, ['Guest name is an agent\'s name. Is this the traveller?']), JSON.stringify(group16));
}

console.log('\n8. a sheet of 2,000 rows');
{
  const w = await world();
  for (let i = 0; i < 200; i++) w.put(`parties/P${i}`, { type: 'agent', name: `Test Agency ${i}`, code: `AG-${String(i + 100).padStart(4, '0')}`, company: `Sample Company ${i}`, enabled: true });
  // Six months of stays are there already.
  for (let i = 0; i < 8000; i++) {
    const key = `c:OLD${i}`;
    w.put(`postingRows/${sp.rowId('hotel', key)}`, { service: 'hotel', batch: 'B20261201080000AAAA', line: 2 + (i % 2000), key, state: 'imported', source: 'old.xlsx', errors: [],
      fields: { ...sp.cleanRow('hotel', { name: `Traveller ${i}`, hotel: MAKKAH[0], checkIn: '2026-11-10', checkOut: '2026-11-14', confirmationNumber: `OLD${i}` }).fields },
      agentId: 'AG1', agentName: 'Test Agent One', importedBy: ACCOUNTS, importedAt: '2026-12-01T08:00:00.000Z', posting: null });
  }
  const HEAD = [...T('hotel'), 'Vendor', 'Cost (SAR)', 'Sale amount (PKR)', 'Note'];
  const table = [HEAD, ...Array.from({ length: 2000 }, (_, i) => [i % 10 ? `Traveller number ${i} of the group` : `Traveller ${i}`, 'Sample Tower Makkah near the Haram', 'Makkah', ...(i % 10 ? ['10/01/2027', '14/01/2027'] : ['10/11/2026', '14/11/2026']), '2', '4', 'Double', i % 10 ? `HCN${i}` : `OLD${i}`,
    i % 3 ? `Test Agency ${i % 200}` : `Sample name nobody knows ${i % 60}`, 'Sample Hotels Group', '400', '45,000', 'Breakfast and dinner, two beds'])];
  const timed = async (dryRun) => {
    w.seen.asked.length = 0;
    const from = Date.now();
    const r = await (dryRun ? w.check : w.store)(HOTEL_DESK, 'hotel', table, { accounts: { 'sample name nobody knows 3': 'AG7' } });
    return { r, ms: Date.now() - from, asked: w.seen.asked.map((q) => q.of) };
  };
  const checked = await timed(true);
  const stored = await timed(false);
  const asked = JSON.stringify({ service: 'hotel', source: 'big.xlsx', table, dryRun: true }).length;
  const told = JSON.stringify(checked.r).length;
  console.log(`  --    beside 8,000 stored rows: the check ${checked.ms} ms, the import ${stored.ms} ms; the sheet is ${Math.round(asked / 1024)} KB on the wire, the answer ${Math.round(told / 1024)} KB`);
  check('is checked and stored well inside the console\'s 60 seconds', checked.r.count.total === 2000 && checked.r.count.duplicates === 200 && stored.r.count.valid === 1800 && w.rows().length === 9800
    && checked.ms < 15000 && stored.ms < 30000, `${JSON.stringify(checked.r.count)} ${checked.ms} ms, ${stored.ms} ms`);
  check('and is far under the 3 MB the server takes', asked < 1.5e6, `${asked}`);
  check('a check asks for the stored rows and for the agents, once each as before, however many names there are', same(checked.asked, ['postingRows', 'parties']), checked.asked.join());
  const over = await w.check(HOTEL_DESK, 'hotel', [...table, table[1]]);
  check('one row more is refused as before', over.status === 400 && over.error === 'At most 2000 rows in one file. Split the file.');
  w.close();
}

console.log(`\npostingimport: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
