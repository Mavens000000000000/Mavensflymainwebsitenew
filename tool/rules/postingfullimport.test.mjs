/**
 * The CEO's Full detail import (owner, 22 Dec): one workbook with a tab for
 * each service and every working on it. What is checked is what posts, and
 * every rupee of the check, the row, the invoice, the ledger and the vendor's
 * bill is the same figure.
 *
 *  1. the two doors: the CEO, and nobody else;
 *  2. the sheet: every heading is read by one reader, a plain "Rate" by none;
 *  3. how a stay is charged: the words for it, "per person" alone, a blank;
 *  4. the sheet's own total: it agrees, it differs, it differs and is strict;
 *  5. a vendor without a cost, a cost without a vendor, a blank currency;
 *  6. the rate of exchange: the day's, a changed one, none for the day;
 *  7. the accounts: by code, by name, chosen before, chosen now, for a tab;
 *  8. rows the team has already: completed, never emptied, set aside, posted;
 *     and one that may be the same booking or another: what the CEO answers;
 *  9. a check writes nothing, and a press posts only what was checked;
 * 10. what changes under a press, and a run that stops at any moment;
 * 11. 260 rows, 200 stays with their costs, 500 and 2,000 rows;
 * 12. "Import only", and the posting window after it;
 * 13. the record that stays, and who sees what of it;
 * 14. 160 made-up workbooks, every row of them worked out by hand;
 * 15. the approved picture: the answers the console's tests read.
 *
 * Everything goes through the real routes. Every transaction runs inside a
 * guard that does what the real database does and the one in memory may not:
 * it refuses a read after a write and the 501st write.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingfullimport.test.mjs
 *   BOOKS=2000 SEED=7 node …    more made-up workbooks, or others
 *   … --write                   writes fixtures/full-import-answers.json anew
 *
 * Every name, hotel, passport and amount is made up. The owner login is read
 * from the console's own list, as the delete rig does, and is never printed.
 */
import { createRequire } from 'node:module';
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ACCOUNTS, SALES, VIEWER, VISA_DESK, postingWorld } from './posting-world.mjs';
import { dice } from './posting-old-sheets.mjs';
import { NO_RATE, RATES, REMEMBERED, cents, day, madeUpBook, pictureTabs, tab } from './posting-full-sheets.mjs';

const require = createRequire(import.meta.url);
const fi = require('../../functions/posting-full-import.js');
const sp = require('../../functions/service-posting.js');
const { companyToday, showDate } = require('../../functions/visa-travel.js');
const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const ANSWERS = `${ROOT}/tool/rules/fixtures/full-import-answers.json`;
const TODAY = companyToday();
const HOTEL_DESK = 'hotel.desk@example.test';
const quoted = (text) => [...text.matchAll(/'([^'\s]+@[^'\s]+)'/g)].map((m) => m[1]);
const OWNER = quoted((/const kSuperAdminEmails = \[([\s\S]*?)\];/.exec(
  readFileSync(`${ROOT}/lib/features/admin/admin_providers.dart`, 'utf8')) || [])[1] || '')[0] || '';

let pass = 0, fail = 0;
/** What is printed never names the owner's login. */
const told = (x) => (typeof x === 'string' ? x : JSON.stringify(x)).split(OWNER || '\u0000').join('(the owner)').slice(0, 1800);
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail === '' ? '' : `\n        ${told(detail)}`}`); fail++; }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const near = (a, b) => Math.abs(a - b) < 0.005;
const clone = (v) => JSON.parse(JSON.stringify(v));

/** What the guard caught in any transaction of this rig: it must stay empty. */
const broken = [];
/**
 * Every transaction of [db] as the real database runs it. `runs` counts the
 * reads and writes of each; `at[n]` is done ahead of the n-th from now, and
 * `down(n)` says whether that one fails, with nothing of it written; `copyAt`
 * keeps what stands in the database after so many.
 */
function guard(db) {
  const g = { runs: [], n: 0, at: {}, down: () => false, copyAt: 0, copy: null,
    fresh: () => Object.assign(g, { runs: [], n: 0, at: {}, down: () => false, copyAt: 0, copy: null }) };
  const run = db.runTransaction;
  db.runTransaction = async (fn) => {
    const n = ++g.n;
    if (g.at[n]) await g.at[n]();
    const fails = g.down(n);
    const out = await run(async (tx) => {
      const t = { reads: 0, writes: 0 };
      const stop = (why) => { broken.push(why); throw new Error(why); };
      const write = (k) => (ref, ...a) => {
        if (++t.writes > 500) stop('more than 500 writes in one transaction');
        return fails ? undefined : tx[k](ref, ...a);
      };
      const done = await fn({ set: write('set'), create: write('create'), update: write('update'), delete: write('delete'),
        get: async (ref) => {
          if (t.writes) stop(`a read after a write (${ref.path || 'a question'})`);
          t.reads++;
          return tx.get(ref);
        } });
      if (fails) throw new Error('14 UNAVAILABLE: the database went away');
      g.runs.push(t);
      return done;
    });
    if (g.copyAt === n) g.copy = new Map(clone([...db.store]));
    return out;
  };
  return g;
}

/** Everything that stands in the database, as one text. */
const everything = (w) => JSON.stringify([...w.db.store].sort(([a], [b]) => (a < b ? -1 : 1)));

/** A Posting Center with a hotel desk, accounts with codes and the rates of today. */
async function world({ rates = { SAR: '77' }, memory } = {}) {
  const w = await postingWorld();
  w.login(HOTEL_DESK, 'Hotel Desk', 'hotels', ['bookings.view', 'bookings.update']);
  for (const [id, type, name, code] of [['AG7', 'agent', 'Test Tours One', 'AG-0007'], ['AG9', 'agent', 'Test Travels Two', 'AG-0009'], ['CU7', 'customer', 'Test Customer Seven', 'CU-0007'],
    ['VN3', 'vendor', 'Test Vendor Three', 'VN-0003'], ['VN9', 'vendor', 'Test Vendor Nine', 'VN-0009']]) w.put(`parties/${id}`, { type, name, code, enabled: true });
  const rate = (c, r) => { const date = companyToday(); w.put(`fxDailyRates/${date}_${c}_PKR`, { date, from: c, to: 'PKR', rate: String(r), status: 'approved' }); };
  Object.entries(rates).forEach(([c, r]) => rate(c, r));
  /** What was chosen before, by the desk, and nothing else. */
  const remembers = ({ agents, vendors }) => {
    const kept = (list) => list.map(([key, id, name]) => ({ key, sheet: key, id, name, by: HOTEL_DESK, byName: 'Hotel Desk', at: '2026-12-20T08:00:00.000Z', ceo: false }));
    w.put('postingSettings/importMap', { agents: kept(agents), vendors: kept(vendors) });
  };
  if (memory) remembers(memory);
  const docs = (col) => [...w.db.store].filter(([k]) => k.startsWith(`${col}/`)).map(([k, v]) => ({ id: k.slice(col.length + 1), ...clone(v) }));
  const ask = async (body, email = OWNER) => {
    const { status, body: answer } = await w.call(email, '/admin/posting/full-import', { source: 'made-up.xlsx', size: 1000, ...body });
    return { status, ...answer };
  };
  return Object.assign(w, { guard: guard(w.db), docs, rate, ask, remembers,
    look: (tabs, extra) => ask({ mode: 'check', tabs, ...extra }),
    /** Checks a workbook, and posts it when the check says it is as wanted. */
    press: async (tabs, extra) => {
      const seen = await ask({ mode: 'check', tabs, ...extra });
      return { seen, ...await ask({ mode: 'post', tabs, digest: seen.digest, ...extra }) };
    },
    row: (id) => w.get(`postingRows/${id}`), inv: (n) => w.get(`invoices/${n}`), fin: (id) => w.get(`finTxns/${id}`),
    board: async (service, email = ACCOUNTS) => (await w.call(email, `/admin/posting/rows?service=${service}`)).body,
    /** What a desk imports by the basic import: the ids of its rows by name. */
    team: async (service, heads, lines, email = ACCOUNTS) => {
      const r = await w.call(email, '/admin/posting/import', { service, source: 'team.xlsx', table: [heads, ...lines.map((l) => l.map(String))] });
      if (r.status !== 200 || r.body.count.valid !== lines.length) throw new Error(`the team's sheet did not come in: ${JSON.stringify(r.body)}`);
      return Object.fromEntries(docs('postingRows').filter((x) => x.service === service).map((x) => [x.fields.name, x.id]));
    },
    accounts: (path, body) => w.call(ACCOUNTS, `/admin/posting/${path}`, body) });
}

const lineTotal = (i) => cents(Number(i.qty) * Number(i.unitPkr));
const sum = (list) => cents(list.reduce((a, n) => a + n, 0));
/**
 * What does not agree in the books of [w], or "": every invoice of the Posting
 * Center with its sale entry, its rows and their lines, and every vendor's
 * bill with the cost of its row. No row is on two invoices, no bill is left
 * over, and of a reversed posting nothing stands.
 */
function booksOff(w) {
  const rows = w.docs('postingRows'), fin = w.docs('finTxns');
  const byId = new Map(rows.map((r) => [r.id, r])), entry = new Map(fin.map((t) => [t.id, t]));
  const onLines = new Map(), billed = new Set();
  for (const inv of w.docs('invoices').filter((i) => i.postingRef)) {
    const total = sum(inv.items.map(lineTotal));
    const sale = entry.get(`sale_${inv.number}`) || {};
    const mine = rows.filter((r) => (r.posting || {}).invoice === inv.number);
    if (inv.status === 'cancelled') {
      if (mine.length || !sale.voided || fin.some((t) => t.id.startsWith(`${inv.number}-COST-`) && !t.voided)) return `${inv.number} is cancelled, and something of it stands`;
      continue;
    }
    if (sale.voided || !near(sale.amountPkr, total)) return `${inv.number} is ${total}, its sale entry ${sale.amountPkr}`;
    if (inv.agentId && sale.partyId !== inv.agentId) return `${inv.number} is of ${inv.agentId}, its sale entry of ${sale.partyId}`;
    if (!near(sum(mine.map((r) => r.posting.amountPkr)), total) || inv.items.length !== mine.length) return `${inv.number} is ${total} on ${inv.items.length} lines, its ${mine.length} rows ${sum(mine.map((r) => r.posting.amountPkr))}`;
    for (const i of inv.items) {
      const r = byId.get(i.postingRowId);
      if (!r || (r.posting || {}).invoice !== inv.number || !near(lineTotal(i), r.fields.salePkr) || !near(r.posting.amountPkr, r.fields.salePkr)) return `a line of ${inv.number} is ${lineTotal(i)}, its row ${r && r.fields.salePkr}`;
      if (onLines.has(r.id)) return `row ${r.id} is on ${onLines.get(r.id)} and on ${inv.number}`;
      onLines.set(r.id, inv.number);
      if (!r.cost) continue;
      const bill = entry.get(r.cost.bill) || {};
      if (bill.voided || !near(bill.amountPkr, r.cost.costPkr) || bill.partyId !== r.cost.vendorId || bill.invoiceId !== inv.number) return `row ${r.id} costs ${r.cost.costPkr} of ${r.cost.vendorId}, its bill ${JSON.stringify([bill.amountPkr, bill.partyId])}`;
      // What the database rules ask of a bill in another currency.
      if (bill.currency !== 'PKR' && Math.abs(bill.amountPkr - bill.amountFx * bill.fxRate) > 1) return `${bill.id}: ${bill.amountFx} x ${bill.fxRate} is not ${bill.amountPkr}`;
      billed.add(bill.id);
    }
  }
  const stray = fin.find((t) => /-COST-\d+$/.test(t.id) && !t.voided && !billed.has(t.id));
  return stray ? `the bill ${stray.id} belongs to no row` : '';
}
/** The rows of a check, by the name in the first column. */
const byName = (seen, at = 0) => Object.fromEntries((((seen.tabs || [])[at] || {}).rows || []).map((r) => [r.fields.name, r]));

const TEMPLATE = fi.template();
const headsOf = (service) => TEMPLATE.find((t) => t.service === service).table[0];
/** A stay at SAR 470 a room and night: four nights in two rooms for four guests, SAR 3,760, PKR 289,520 at 77. */
const stay = (n, extra = {}) => ({ 'Guest name': `Test Guest ${n}`, Hotel: 'Sample Tower Makkah', City: 'Makkah', 'Check-in': '2027-01-10', 'Check-out': '2027-01-14', Rooms: '2', Guests: '4',
  'Agent account': 'AG-0007', 'Selling rate': '470', 'Selling currency': 'SAR', 'Selling basis': 'Per room per night', ...extra });
/** Its cost: SAR 400 a room and night, SAR 3,200, PKR 246,400. */
const COST = { 'Vendor account': 'VN-0003', 'Cost rate': '400', 'Cost currency': 'SAR', 'Cost basis': 'Per room per night' };
const visa = (n, extra = {}) => ({ 'Passenger name': `Test Visitor ${n}`, 'Passport number': `ZZ${String(n).padStart(7, '0')}`, 'Visa type': 'Umrah', 'Travel date': '2027-01-10', 'Return date': '2027-01-24',
  'Agent account': 'AG-0007', 'Selling rate': '45000', 'Selling currency': 'PKR', ...extra });
const hotels = (...rows) => tab('Hotel', headsOf('hotel'), rows);
const visas = (...rows) => tab('Visa', headsOf('visa'), rows);

console.log('\n1. the CEO, and nobody else');
{
  const w = await world();
  w.login('manager@example.test', 'Test Manager', 'management', ['accounts.view', 'accounts.post', 'bookings.view', 'bookings.update']);
  w.put('staff/admin@example.test', { name: 'Test Admin', department: 'admin', role: 'systemAdmin', enabled: true });
  w.put('staff/head@example.test', { name: 'Test Head', department: 'management', role: 'manager', enabled: true });
  const others = [ACCOUNTS, SALES, VISA_DESK, HOTEL_DESK, VIEWER, 'manager@example.test', 'admin@example.test', 'head@example.test', 'nobody@example.test'];
  const before = everything(w);
  const refused = [];
  for (const email of others) {
    refused.push([email, (await w.call(email, '/admin/posting/full-import/template')).status]);
    for (const mode of ['check', 'import', 'post']) refused.push([email, mode, (await w.ask({ mode, tabs: [hotels(stay(1))], digest: 'x' }, email)).status]);
  }
  check('an owner login is known to the console', OWNER !== '');
  check(`nobody else gets in, whatever is ticked for them: ${others.length} logins, both doors, all three ways`, refused.every((r) => r[r.length - 1] === 403 || r[0] === 'nobody@example.test'), refused.filter((r) => r[r.length - 1] !== 403));
  check('a login nobody knows gets in nowhere either', refused.filter((r) => r[0] === 'nobody@example.test').every((r) => r[r.length - 1] === 401 || r[r.length - 1] === 403));
  check('and nothing of it is written', everything(w) === before);
  const no = await w.ask({ mode: 'check', tabs: [hotels(stay(1))] }, ACCOUNTS);
  check('they are told so in words, and nothing else', same(no, { status: 403, error: 'Only the CEO can use the Full detail import.' }), no);
  const drawn = [];
  for (const [email, service] of [[OWNER, 'hotel'], [ACCOUNTS, 'hotel'], [HOTEL_DESK, 'hotel'], [VIEWER, 'visa'], ['admin@example.test', 'hotel']]) drawn.push((await w.board(service, email)).canFullImport);
  check('the console is told to draw the door for the CEO alone', same(drawn, [true, false, false, false, false]), drawn);
  const t = await w.call(OWNER, '/admin/posting/full-import/template');
  check('the CEO gets the template: six tabs by their names', t.status === 200 && t.body.ok === true && same(t.body.tabs.map((x) => [x.name, x.service]),
    [['Visa', 'visa'], ['Ticket', 'ticket'], ['Hotel', 'hotel'], ['Transport', 'transport'], ['Umrah & Hajj', 'umrah'], ['Tour', 'tour']]) && t.body.tabs.every((x) => x.table.length === 2 && x.table[0].length === x.table[1].length), t.body);
  const other = await w.ask({ mode: 'delete', tabs: [hotels(stay(1))] });
  check('and is asked what is wanted when it is none of the three', other.status === 400 && !!other.error, other);
  w.close();
}

console.log('\n2. the sheet');
{
  const w = await world();
  const readers = (service, h) => [...fi.ownColumns(service).filter((c) => c.names.includes(sp.flat(h).replace(/[^\p{L}\p{N}]+/gu, ''))).map((c) => c.key),
    ...Object.keys(sp.headingsAt(service, [h]))];
  const twice = [], basic = [];
  for (const { service, table: [heads] } of TEMPLATE) {
    for (const h of heads) {
      if (readers(service, h).length !== 1) twice.push([service, h, readers(service, h)]);
      const own = fi.ownColumns(service).some((c) => c.label === h);
      if (own && Object.keys(sp.headingsAt(service, [h])).length) basic.push([service, h]);
    }
    if (new Set(heads).size !== heads.length) twice.push([service, 'a heading is there twice']);
  }
  check(`every one of the ${TEMPLATE.reduce((n, t) => n + t.table[0].length, 0)} headings of the template is read by exactly one field`, !twice.length, twice);
  check('and none of the CEO\'s own by the basic import', !basic.length, basic);
  const same12 = ['Agent account', 'Selling rate', 'Selling currency', 'Selling ROE', 'Selling basis', 'Selling total (check)', 'Vendor account', 'Cost rate', 'Cost currency', 'Cost ROE', 'Cost basis', 'Cost total (check)', 'ROE reason'];
  check('a hotel tab has every one of them; the other tabs all but the two bases', same12.every((h) => headsOf('hotel').includes(h))
    && ['visa', 'ticket', 'transport', 'umrah', 'tour'].every((s) => same12.every((h) => headsOf(s).includes(h) !== / basis$/.test(h))));

  const empty = await w.look(TEMPLATE);
  check('the template sent back as it is: six tabs with an example row only', empty.status === 200 && !empty.file.read.length && same(empty.file.skipped.map((x) => x.why), Array(6).fill('example row only')) && !empty.tabs.length, empty.file);
  const none = await w.ask({ mode: 'post', tabs: TEMPLATE, digest: empty.digest });
  check('and there is nothing to post on it', none.status === 400 && none.error === 'No row is ready to post.', none);
  const left = clone(TEMPLATE[2].table);
  left.push(left[0].map((h) => stay(1)[h] || ''));
  const example = await w.look([{ name: 'Hotel', table: left }]);
  check('the example row left above somebody\'s own is no guest', example.file.read[0].rows === 1 && example.tabs[0].rows.length === 1 && example.tabs[0].rows[0].line === 3 && example.tabs[0].rows[0].status === 'ready', example.tabs);
  const filled = [];
  for (const { name, service, table } of TEMPLATE) {
    const r = await w.call(OWNER, '/admin/posting/import', { service, source: `${name}.xlsx`, table: [table[0], table[1].map((c) => String(c).replace(' (example)', ''))], dryRun: true });
    filled.push([name, r.status, /Full detail sheet/.test(r.body.error || '')]);
  }
  check('the basic import takes none of the six tabs: it would read a price in riyals as rupees', filled.every((x) => x[1] === 400 && x[2]), filled);

  // Somebody's own headings.
  const plain = await w.look([{ name: 'Hotel', table: [['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Rooms', 'Guests', 'Agent account', 'Rate', 'Selling rate', 'Selling basis', 'Vendor', 'Currency', 'Total', 'Driver mobile', 'Empty one'],
    ['Test Guest 1', 'Sample Tower Makkah', '2027-01-10', '2027-01-14', '2', '4', 'AG-0007', '470', '36190', 'Total', 'Sample Hotels Group', 'SAR', '3760', '0300 0000000', '']] }]);
  check('a plain "Rate", "Vendor", "Currency" or "Total" is read by nobody, and the check asks what was meant', same(plain.file.unread, [
    { tab: 'Hotel', column: 'Rate', hint: '' }, { tab: 'Hotel', column: 'Vendor', hint: 'Did you mean "Vendor account"?' }, { tab: 'Hotel', column: 'Currency', hint: 'Did you mean "Selling currency"?' },
    { tab: 'Hotel', column: 'Total', hint: 'Did you mean "Selling total (check)"?' }, { tab: 'Hotel', column: 'Driver mobile', hint: '' }]) && plain.tabs[0].rows[0].selling.amountPkr === 36190, plain.file.unread);
  const alone = await w.look([{ name: 'Hotel', table: [['Guest name', 'Hotel', 'Agent account', 'Rate', 'Basis'], ['Test Guest 1', 'Sample Tower Makkah', 'AG-0007', '470', 'room/night']] }]);
  check('a sheet with a plain "Rate" alone has no price at all, never one in rupees', same(alone.file.unread, [{ tab: 'Hotel', column: 'Rate', hint: 'Did you mean "Selling rate"?' }, { tab: 'Hotel', column: 'Basis', hint: 'Did you mean "Selling basis"?' }])
    && alone.tabs[0].rows[0].status === 'error' && same(alone.tabs[0].rows[0].why, ['Selling rate is missing.']), alone);
  const onVisa = await w.look([{ name: 'Visa', table: [[...headsOf('visa'), 'Selling basis'], [...headsOf('visa').map((h) => visa(1)[h] || ''), 'Per person per night']] }]);
  check('a basis on another tab is not read, and says why', same(onVisa.file.unread, [{ tab: 'Visa', column: 'Selling basis', hint: 'Only the Hotel tab is priced by room, night or person.' }]) && onVisa.tabs[0].rows[0].status === 'ready', onVisa.file);

  const row = stay(1, COST);
  const heads = headsOf('hotel');
  const mixed = [...heads].reverse();
  const loud = { name: 'HOTELS', table: [mixed.map((h) => ` ${h.toUpperCase()} `), mixed.map((h) => row[h] || '')] };
  const [a, b] = [await w.look([hotels(row)]), await w.look([loud])];
  check('the columns may stand in any order and be written in any case, and a tab may be called Hotels', a.digest === b.digest && a.totals.rows === 1 && b.file.read[0].service === 'hotel', [a.totals, b.file]);
  const several = await w.look([hotels(stay(1)), { name: 'Hotel (2)', table: hotels(stay(2)).table }, { name: 'Rates 2027', table: [['a'], ['b']] }, { name: 'Tour', table: [headsOf('tour')] }, { name: 'Umrah and Hajj', table: TEMPLATE[4].table }]);
  check('two hotel tabs go on one invoice; a tab that is no service, an empty one and one with its example are named',
    several.totals.rows === 2 && several.totals.invoices === 1 && same(several.file.skipped, [{ tab: 'Rates 2027', why: 'its name is no service' }, { tab: 'Tour', why: 'no rows' }, { tab: 'Umrah and Hajj', why: 'example row only' }])
    && several.tabs[0].tab === 'Hotel' && several.tabs[1].tab === 'Hotel (2)', [several.totals, several.file]);
  const spaced = await w.look([{ name: ' Hotels  2027 ', table: hotels(stay(1, { 'Selling currency': '', 'Agent account': '' })).table }], { settings: { ' Hotels  2027 ': { currency: 'SAR' } }, tabAgent: { ' Hotels  2027 ': 'AG9' } });
  check('a tab is answered by the very name it was sent under, with what was chosen for it', spaced.tabs[0].tab === ' Hotels  2027 ' && spaced.file.read[0].tab === ' Hotels  2027 ' && spaced.tabs[0].rows[0].status === 'ready' && spaced.tabs[0].rows[0].agentId === 'AG9', spaced.tabs[0]);
  const wrong = await w.look([hotels(stay(1)), { name: 'Visa', table: [['Name of the traveller', 'Selling rate'], ['Test Visitor 1', '45000']] }]);
  check('a service tab nobody can read refuses the file and names what is missing: it is never left out in silence', wrong.status === 400 && /^Visa tab: The heading row has no column for: .*Passport number/.test(wrong.error), wrong);
  const strange = [];
  for (const tabs of [undefined, null, [], 'x', [null], [{}], [{ name: 'Hotel' }], [{ name: 'Hotel', table: 'x' }], [{ name: 'Hotel', table: [null, null] }], [{ name: 'Hotel', table: [headsOf('hotel'), [{ a: 1 }, ['b'], 7, null]] }],
    [{ name: { a: 1 }, table: [['Guest name'], ['x']] }]]) {
    for (const extra of [{}, { settings: 'x', agents: 7, vendors: [], tabAgent: 'x', tabVendor: null, roeReasons: 'x' }, { settings: { Hotel: 7 }, agents: { 'x': { a: 1 } }, roeReasons: { 'SAR|78': { a: 1 } } }]) strange.push((await w.look(tabs, extra)).status);
  }
  check('a body that is none is refused in words or read as far as it goes, and is never a fault of the server', strange.every((x) => x === 400 || x === 200), strange);
  w.close();
}

/** What of a price is looked at: how it is charged, how often, and what it comes to. */
const sums = (p) => p && [p.basis, p.qty, p.amountFx, p.amountPkr];

console.log('\n3. how a stay is charged');
{
  const w = await world();
  const asked = async (cells) => { const r = await w.look([hotels(stay(1, { ...COST, ...cells }))]); return { ...r, row: r.tabs[0].rows[0] }; };
  const words = { perRoomNight: ['Per room per night', 'per room/night', 'room/night', 'Room Night', 'per room'], perPerson: ['Per person per night', 'pp/night', 'person/night', 'per pax per night'],
    perPersonStay: ['Per person for the stay', 'pp/stay', 'Per person per stay', 'pax/stay'], total: ['Total', 'lump sum', 'TOTAL FOR THE STAY'] };
  // By hand, for SAR 470 at 77: 2 rooms, 4 nights, 4 guests.
  const due = { perRoomNight: [8, 3760, 289520], perPerson: [16, 7520, 579040], perPersonStay: [4, 1880, 144760], total: [1, 470, 36190] };
  const off = [];
  for (const [basis, list] of Object.entries(words)) {
    for (const said of list) {
      const { row, file } = await asked({ 'Selling basis': said, 'Cost basis': '' });
      const [times, sar, pkr] = due[basis];
      // The cost has no basis of its own: it is charged the same way.
      if (row.status !== 'ready' || !same(sums(row.selling), [basis, times, sar, pkr]) || row.cost.basis !== basis || row.cost.amountPkr !== times * 400 * 77 || row.fields.salePkr !== pkr) off.push([said, row.status, sums(row.selling), sums(row.cost)]);
      const plain = [fi.TABS && 'Per room per night', 'Per person per night', 'Per person for the stay', 'Total', 'TOTAL FOR THE STAY'].some((x) => x.toLowerCase() === said.toLowerCase());
      if (file.notes.length !== (plain ? 0 : 1) || (!plain && !/^Basis ".*" read as (Per room per night|Per person per night|Per person for the stay|Total)\.$/.test(file.notes[0].text))) off.push([said, file.notes]);
    }
  }
  check('the four ways, by their names and by the short forms, each with its sum by hand; how a short form was read is said', !off.length, off);
  const alone = [];
  for (const said of ['per person', 'Per Person', 'pp', 'per pax', 'person']) {
    const { row } = await asked({ 'Selling basis': said });
    if (row.status !== 'error' || !same(row.why, [`Selling basis "${said}" can mean two things. Write Per person per night, or Per person for the stay.`])) alone.push(row);
  }
  const { row: bed } = await asked({ 'Selling basis': 'per bed' });
  const { row: costAlone } = await asked({ 'Cost basis': 'per person' });
  check('"per person" alone is refused, on either side: it can mean two things', !alone.length && costAlone.status === 'error' && /^Cost basis "per person" can mean two things\./.test(costAlone.why[0]), [alone, costAlone.why]);
  check('and so is a word nobody knows', bed.status === 'error' && same(bed.why, ['Selling basis "per bed" is not known. Write Per room per night, Per person per night, Per person for the stay, or Total.']), bed.why);
  const { row: blank } = await asked({ 'Selling basis': '', 'Cost basis': '' });
  check('a blank basis is the price of the whole stay, and the row says so', blank.status === 'ready' && same(sums(blank.selling), ['total', 1, 470, 36190]) && blank.notes.includes('No basis written: SAR 470 is read as the price of the whole stay.')
    && blank.notes.includes('No basis written: SAR 400 is read as the cost of the whole stay.'), blank);
  const { row: apart } = await asked({ 'Selling basis': 'Per person for the stay', 'Cost basis': 'room/night', 'Cost rate': '30,800.50', 'Cost currency': 'PKR' });
  check('the cost may be charged another way and in another currency', same(sums(apart.selling), ['perPersonStay', 4, 1880, 144760]) && same(sums(apart.cost), ['perRoomNight', 8, 246404, 246404]), apart);
  check('the sum stands in the words of the other windows', (await asked({})).row.selling.words === 'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520' && apart.cost.words === 'PKR 30,800.50 × 2 rooms × 4 nights = PKR 246,404', [apart.cost.words]);

  // What is missing for the sum holds the row back; it never becomes a total by itself.
  const lacks = {};
  for (const [what, cells] of Object.entries({ rooms: { Rooms: '' }, guests: { Guests: '', 'Selling basis': 'Per person per night' }, dates: { 'Check-in': '', 'Check-out': '' }, sameDay: { 'Check-out': '2027-01-10' } })) lacks[what] = (await asked({ ...cells, 'Cost basis': 'Total' })).row;
  check('without the rooms, the guests or the dates it is charged by, a row waits and says for what', Object.values(lacks).every((r) => r.status === 'held' && r.selling.amountPkr === 0)
    && same(Object.values(lacks).map((r) => r.why), [['Rooms not stated — needed to price per room per night'], ['Guests not stated — needed to price per person'], ['Dates missing — needed to price per night'], ['Same-day stay: 0 nights — price it as a total']]), Object.values(lacks).map((r) => [r.status, r.why]));
  const { row: words2 } = await asked({ Guests: '2 adults' });
  const { row: nights } = await asked({ Nights: '5' });
  const { row: none } = await asked({ Nights: 'half board' });
  check('"2 adults" is a note and no error; Nights are compared with the dates and nothing else', words2.status === 'ready' && words2.notes.includes('Guests "2 adults" not read; fill in later.')
    && nights.status === 'error' && /^Nights 5 in the sheet, but 10 Jan 2027 to 14 Jan 2027 is 4 nights/.test(nights.why[0]) && none.status === 'ready' && none.selling.nights === 4, [words2.notes, nights.why, none]);

  // The other five services: the price of one traveller.
  const others = await w.look([visas(visa(1, { 'Selling rate': '600', 'Selling currency': 'SAR', 'Vendor account': 'VN-0009', 'Cost rate': '450', 'Cost currency': 'SAR' })),
    tab('Transport', headsOf('transport'), [{ 'Passenger name': 'Test Rider 1', Date: '2027-01-10', Time: '0.604166666666667', Pickup: 'Jeddah Airport', 'Drop-off': 'Sample Tower Makkah', Passengers: '4', 'Agent account': 'AG-0009', 'Selling rate': '600', 'Selling currency': 'sar' }])]);
  const [v, ride] = [others.tabs[0].rows[0], others.tabs[1].rows[0]];
  check('a visa and a transfer have one price for the row, however many passengers', v.selling.amountPkr === 46200 && v.selling.words === 'SAR 600 at 77 = PKR 46,200' && v.cost.amountPkr === 34650 && !('basis' in v.selling)
    && ride.selling.amountPkr === 46200 && ride.cost === null && ride.fields.time === '14:30' && ride.status === 'ready', [v, ride]);
  w.close();
}

console.log('\n4. the sheet\'s own total');
{
  const w = await world();
  const asked = async (cells, set) => (await w.look([hotels(stay(1, { ...COST, ...cells }))], { settings: { Hotel: { currency: '', strictTotals: false, includeSetAside: false, ...set } } })).tabs[0].rows[0];
  const T = 'Selling total (check)', C = 'Cost total (check)';
  const agrees = await asked({ [T]: '3,760', [C]: 'SAR 3200' });
  check('a total that agrees changes nothing', agrees.status === 'ready' && same(sums(agrees.selling), ['perRoomNight', 8, 3760, 289520]) && same(sums(agrees.cost), ['perRoomNight', 8, 3200, 246400]) && !agrees.notes.length, agrees);
  const differs = await asked({ [T]: '3800', [C]: '3,150.50' });
  check('one that differs is the price, and the row says which sum it takes the place of', differs.status === 'ready' && same(sums(differs.selling), ['total', 1, 3800, 292600]) && same(sums(differs.cost), ['total', 1, 3150.5, 242588.5])
    && same(differs.notes, ['Priced at the sheet\'s total SAR 3,800 (the working gives SAR 3,760)', 'Priced at the sheet\'s total cost SAR 3,150.50 (the working gives SAR 3,200)'])
    && differs.selling.words === 'Total for the stay: SAR 3,800 at 77 = PKR 292,600 (4 nights × 2 rooms, 4 persons)', differs);
  const strict = await asked({ [T]: '3800' }, { strictTotals: true });
  const strictCost = await asked({ [T]: '3760', [C]: '3150' }, { strictTotals: true });
  const strictSame = await asked({ [T]: '3760', [C]: '3200' }, { strictTotals: true });
  check('with the switch of the tab on it is an error instead, on either side; one that agrees is none', strict.status === 'error' && same(strict.why, ['Selling total on the sheet is SAR 3,800, and the working gives SAR 3,760.'])
    && strictCost.status === 'error' && same(strictCost.why, ['Cost total on the sheet is SAR 3,150, and the working gives SAR 3,200.']) && strictSame.status === 'ready', [strict.why, strictCost.why, strictSame.why]);
  const rupees = await asked({ [T]: 'PKR 289,520' }), round = await asked({ [T]: 'PKR 290,000', 'Selling ROE': '78' });
  check('"PKR 289,520" beside riyals is a total in rupees, and it agrees', rupees.status === 'ready' && same(sums(rupees.selling), ['perRoomNight', 8, 3760, 289520]) && !rupees.notes.length, rupees);
  check('a round one in rupees is the price in rupees, and needs no rate of exchange any more', round.status === 'ready' && same(sums(round.selling), ['total', 1, 290000, 290000]) && round.selling.currency === 'PKR'
    && same(round.notes, ['Priced at the sheet\'s total PKR 290,000 (the working gives PKR 293,280)']), round);
  const count = await asked({ [T]: '3800', Rooms: '', 'Cost basis': 'Total' });
  check('without the rooms there is no working, and the total stands in for it', count.status === 'ready' && same(sums(count.selling), ['total', 1, 3800, 292600]) && same(count.notes, ['Priced at the sheet\'s total SAR 3,800 (rooms not stated, so there is no working)', 'No basis written: SAR 400 is read as the cost of the whole stay.'].slice(0, 1)), count);
  const other = await asked({ [T]: 'USD 1000' }), text = await asked({ [T]: 'as agreed' }), zero = await asked({ [T]: '0', [C]: '-' });
  check('a total in a third currency, or in words, is an error; 0 and "-" say nothing', other.status === 'error' && same(other.why, ['Selling total (check) "USD 1000" is in USD, and the rate is in SAR.'])
    && text.status === 'error' && same(text.why, ['Selling total (check) "as agreed" is not an amount.']) && zero.status === 'ready' && same(sums(zero.selling), ['perRoomNight', 8, 3760, 289520]), [other.why, text.why, zero.why]);
  const typo = await asked({ [T]: '1,2345' });
  check('and "1,2345" is a slip of the finger, never 12,345', typo.status === 'error' && /is not an amount/.test(typo.why[0]), typo.why);
  w.close();
}

console.log('\n5. vendor and cost, and a currency nobody wrote');
{
  const w = await world();
  const asked = async (cells, extra = {}) => { const r = await w.look([hotels(stay(1, cells))], extra); return { ...r, row: r.tabs[0].rows[0], one: r.tabs[0] }; };
  const alone = [];
  for (const cells of [{ 'Vendor account': 'VN-0003' }, { 'Bill ref': 'B-1' }, { 'Cost total (check)': '3200' }, { 'Vendor account': 'VN-0003', 'Cost rate': '0' }]) {
    const { row } = await asked(cells);
    if (row.status !== 'error' || !same(row.why, ['Write the vendor cost, or take the vendor off.'])) alone.push([cells, row.why]);
  }
  check('a vendor, a bill or a total without a cost is refused in words', !alone.length, alone);
  const { row: bare } = await asked({});
  check('a row without any cost is fine, as today', bare.status === 'ready' && bare.cost === null && bare.vendorId === '', bare);
  const { row: whose } = await asked({ 'Cost rate': '400', 'Cost currency': 'SAR' });
  check('a cost without a vendor waits for one', whose.status === 'noAccount' && same(whose.why, ['No vendor account is named on the row or chosen for the tab.']) && whose.cost.amountPkr === 246400, whose);

  const blank = await asked({ 'Selling currency': '' });
  check('SAR or rupees? 470 without a currency is asked about, and does not post', blank.row.status === 'held' && blank.one.currencyAsk === true && blank.one.currency === '' && same(blank.row.why, ['Say which currency the rates of this tab are in.']) && blank.totals.rows === 0, [blank.row, blank.one.currencyAsk]);
  const sar = await asked({ 'Selling currency': '' }, { settings: { Hotel: { currency: 'SAR' } } }), pkr = await asked({ 'Selling currency': '' }, { settings: { Hotel: { currency: 'PKR' } } });
  check('once it is said for the tab, that is the currency of the blank ones', sar.row.status === 'ready' && sar.row.selling.amountPkr === 289520 && sar.one.currency === 'SAR' && !sar.one.currencyAsk
    && pkr.row.status === 'ready' && pkr.row.selling.amountPkr === 3760 && pkr.one.currency === 'PKR', [sar.row, pkr.row]);
  const big = await asked({ 'Selling currency': '', 'Selling rate': '36190', 'Selling basis': 'room/night' });
  check('36,190 without a currency is rupees, as today', big.row.status === 'ready' && big.row.selling.currency === 'PKR' && big.row.selling.amountPkr === 289520 && big.one.currency === 'PKR' && !big.one.currencyAsk, big.row);
  const beside = await w.look([hotels(stay(1, { 'Selling currency': '', 'Selling rate': '36190' }), stay(2))]);
  const roeSaid = await asked({ 'Selling currency': '', 'Selling rate': '36190', 'Selling ROE': '77' });
  const costToo = await asked({ ...COST, 'Cost currency': '' });
  check('but not where the tab says SAR on another row, where a rate of exchange stands beside it, or for a cost of 400', beside.tabs[0].rows[0].status === 'held' && beside.tabs[0].rows[1].status === 'ready' && beside.tabs[0].currencyAsk
    && roeSaid.row.status === 'held' && costToo.row.status === 'held' && costToo.one.currencyAsk, [beside.tabs[0].rows.map((r) => r.status), roeSaid.row.status, costToo.row.status]);
  const refused = await w.ask({ mode: 'import', tabs: [hotels(stay(1, { 'Selling currency': '' }))] });
  check('"Import only" does not keep it either: nobody knows what it is worth', refused.status === 400 && refused.error === 'There is no row to import. Every row is left out, with its reason beside it.' && !w.docs('postingRows').length, refused);
  const odd = [];
  for (const c of ['points', '77', '???']) { const { row } = await asked({ 'Selling currency': c }); if (row.status !== 'error' || !/is not a currency\. Write its code, like SAR\.$/.test(row.why[0])) odd.push([c, row.why]); }
  const { row: riyal } = await asked({ 'Selling currency': 'Saudi riyal' });
  check('a currency in words is known when it can mean only one; another word is an error', !odd.length && riyal.selling?.currency === 'SAR', [odd, riyal]);
  const { row: inCell } = await asked({ 'Selling rate': 'SAR 470' });
  const { row: nothing } = await asked({ 'Selling rate': '0.01', 'Selling ROE': '0.4', 'ROE reason': 'Agreed for this group' });
  check('a price that comes to PKR 0 is not called ready: the gate of every posting has the last word', nothing.status === 'held' && same(nothing.why, ['Rate required']), nothing);
  const { row: dots } = await asked({ 'Selling rate': '45.000', 'Selling currency': 'PKR', 'Selling basis': 'Total' });
  check('"45.000" typed for 45,000 is shown as what it was read as, and asked about', dots.selling.amountPkr === 45 && same(dots.notes, ['Selling rate "45.000" read as 45.', 'PKR 45 is a very small price. Is it right?']), dots.notes);
  const { row: digits } = await asked({ 'Selling rate': '۴۷۰' });
  check('and a figure in Urdu digits is refused, never taken for nothing', digits.status === 'error' && same(digits.why, ['Selling rate "۴۷۰" is not an amount.']), digits.why);
  check('and "SAR 470" in the rate itself is refused: its currency has a column', inCell.status === 'error' && same(inCell.why, ['Selling rate "SAR 470" is not an amount. Write the figure alone; its currency has a column of its own.']), inCell.why);
  const { row: slip } = await asked({ 'Selling rate': '77', 'Selling currency': 'PKR', 'Selling basis': 'Total' });
  const { row: beside2 } = await asked({ 'Selling currency': 'PKR', 'Selling ROE': '77' });
  check('and so is PKR 470 with a rate of exchange beside it', beside2.status === 'ready' && same(beside2.notes, ['Selling ROE 77 is not used, because the price is in PKR. Is PKR right?']) && beside2.selling.amountPkr === 3760, beside2.notes);
  check('PKR 77 for a stay is asked about: it is the rate of exchange', slip.status === 'ready' && same(slip.notes, ['Selling rate 77 is the rate of exchange. Is it really the price?']), slip.notes);
  w.close();
}

console.log('\n6. the rate of exchange');
{
  const w = await world();
  const some = (n, cells = {}) => hotels(...Array.from({ length: n }, (_, i) => stay(i + 1, { ...COST, ...cells })));
  const days = await w.look([some(2, { 'Selling ROE': '77.0' })]);
  check('the day\'s rate, typed or left blank, asks nothing', days.totals.rows === 2 && !days.reasons.length && days.tabs[0].rows[0].selling.roeSource === 'daily' && days.tabs[0].rows[0].selling.roeDate === TODAY, days.reasons);
  const four = await w.look([hotels(...[1, 2, 3, 4].map((n) => stay(n, { ...COST, 'Selling ROE': '78', 'Cost ROE': n === 4 ? '78' : '' })), stay(5, COST))]);
  check('four rows at 78 on a day of 77 wait for one reason, with both rates beside it', same(four.reasons, [{ key: 'SAR|78', currency: 'SAR', roe: '78', daily: '77', reason: '', rows: 4 }].map((r) => four.reasons.map(() => ({ ...r }))[0])) && four.totals.rows === 1
    && four.totals.left.held === 4 && same(four.tabs[0].rows[0].why, ['Say why the rate was changed: SAR 78, today\'s Daily ROE is 77.']) && four.tabs[0].rows[0].selling.amountPkr === 293280, [four.reasons, four.tabs[0].rows[0]]);
  const short = await w.look([some(1, { 'Selling ROE': '78' })], { roeReasons: { 'SAR|78': 'ok' } });
  const given = { roeReasons: { 'SAR|78': 'Agreed for this group' } };
  const said = await w.look([some(2, { 'Selling ROE': '78' })], given);
  check('two letters are no reason; three words are, for every row of that rate', short.totals.rows === 0 && said.totals.rows === 2 && said.reasons[0].reason === 'Agreed for this group' && said.tabs[0].rows[0].selling.roeReason === 'Agreed for this group'
    && said.tabs[0].rows[0].selling.roeSource === 'typed', [short.reasons, said.reasons]);
  const own = await w.press([hotels(stay(1, { ...COST, 'Selling ROE': '78', 'Cost ROE': '78', 'ROE reason': 'The vendor\'s own rate' }), stay(2, { ...COST, 'Selling ROE': '78' }))], given);
  const [one, two] = [1, 2].map((n) => w.docs('postingRows').find((r) => r.fields.name === `Test Guest ${n}`));
  check('a row that says why itself is not asked about, and keeps its own reason', same(own.seen.reasons.map((r) => [r.key, r.rows]), [['SAR|78', 1]]) && one.pricing.roeReason === 'The vendor\'s own rate' && one.cost.pricing.roeReason === 'The vendor\'s own rate' && two.pricing.roeReason === 'Agreed for this group', [own.seen.reasons, one.pricing]);
  const records = w.docs('fxOverrides');
  const no = (own.postings || [{}])[0].invoice;
  check('every changed rate leaves its record: one for the sale of the invoice, one for its costs, who and why', records.length === 2 && records.every((r) => r.currency === 'SAR' && Number(r.appliedRate) === 78 && Number(r.autoRate) === 77 && r.byName === 'CEO')
    && same(records.map((r) => r.document).sort(), [no, `${no} vendor cost`].sort()) && /The vendor's own rate/.test(records.find((r) => r.document === no).reason) && /Agreed for this group/.test(records.find((r) => r.document === no).reason), records);
  check('and what posted is what was checked', own.status === 200 && own.postings[0].totalPkr === own.seen.totals.sellingPkr && own.postings[0].totalPkr === 586560 && !booksOff(w), [own.postings, booksOff(w)]);

  const later = (cells) => w.look([hotels(stay(11, { ...COST, ...cells }), stay(12, COST))]);
  const usd = await later({ 'Selling currency': 'USD', 'Selling rate': '125' });
  check('no rate for the day: the server\'s own words, and the other rows go on', usd.totals.rows === 1 && usd.tabs[0].rows[0].status === 'error' && same(usd.tabs[0].rows[0].why, [`There is no USD to PKR rate for ${TODAY}. Add it in Daily ROE Management, or enter an approved rate for this transaction.`]), usd.tabs[0].rows[0].why);
  const typed = await later({ 'Selling currency': 'USD', 'Selling rate': '125', 'Selling ROE': '281.5' });
  check('a rate typed on such a day is taken as it is', typed.totals.rows === 2 && !typed.reasons.length && typed.tabs[0].rows[0].selling.amountPkr === 281500, typed.tabs[0].rows[0]);
  const bad = [];
  for (const v of ['0', '-3', 'abc', '77,5']) { const r = (await later({ 'Selling ROE': v })).tabs[0].rows[0]; if (r.status !== 'error' || !r.why[0].startsWith(`Selling ROE "${v}": `)) bad.push([v, r.status, r.why]); }
  check('a rate of exchange that is none is an error in words', !bad.length, bad);
  const long = (await later({ 'Selling ROE': '77.0000000000001' })).tabs[0].rows[0];
  check('Excel\'s fifteen digits of 77 are 77', long.status === 'ready' && long.selling.roe === 77, long);
  const off = (await later({ 'Selling currency': 'XYZ' })).tabs[0].rows[0];
  check('a currency nobody switched on is refused', off.status === 'error' && off.why.length === 1 && /XYZ/.test(off.why[0]), off.why);
  w.close();
}

console.log('\n7. whose they are');
{
  const w = await world({ memory: REMEMBERED });
  w.put('parties/AG5', { type: 'agent', name: 'Test Tours Twice', code: 'AG-0005', enabled: true });
  w.put('parties/AG6', { type: 'agent', name: 'test tours twice', code: 'AG-0006', enabled: true });
  const parties = w.docs('parties').length;
  const named = (...names) => hotels(...names.map((a, i) => stay(i + 1, { 'Agent account': a })));
  const last = (a) => hotels(stay(99, { 'Agent account': a }));
  const seen = await w.look([named('AG-0007', 'test travels two', 'Sample Tours', 'Demo Travels', 'Test Tours Twice', 'AG-0007', '-')], { tabAgent: { Hotel: 'CU7' } });
  check('by code, by exact name, as somebody chose before; a name nobody knows and one that two accounts have wait', same(seen.agents.map((a) => [a.sheet, a.id, a.how, a.rows, a.by, a.at]), [['AG-0007', 'AG7', 'code', 2, '', ''], ['test travels two', 'AG9', 'name', 1, '', ''],
    ['Sample Tours', 'AG7', 'remembered', 1, 'Hotel Desk', '2026-12-20'], ['Demo Travels', '', '', 1, '', ''], ['Test Tours Twice', '', '', 1, '', '']])
    && same(seen.tabs[0].rows.map((r) => r.status), ['ready', 'ready', 'ready', 'noAccount', 'noAccount', 'ready', 'ready']), [seen.agents, seen.tabs[0].rows.map((r) => [r.status, r.why])]);
  check('a row without a name goes to the account chosen for the tab, a direct customer too', seen.tabs[0].rows[6].agentId === 'CU7' && seen.tabs[0].rows[6].agentSheet === '', seen.tabs[0].rows[6]);
  check('two accounts of one name are named with their codes', seen.file.notes.some((n) => n.tab === '' && n.text === '2 accounts are called "Test Tours Twice" (AG-0005, AG-0006). Choose the right one.'), seen.file.notes);
  check('one invoice for each account: three here', seen.totals.invoices === 3 && same(seen.totals.agents.map((a) => [a.id, a.rows, a.invoices]).sort(), [['AG7', 3, 1], ['AG9', 1, 1], ['CU7', 1, 1]]), seen.totals.agents);
  const chosen = { agents: { 'demo travels': 'AG9', 'sample tours': 'AG9' }, vendors: { 'demo visa services': 'VN9' } };
  const tabs = [named('Demo Travels', 'Sample Tours'), visas(visa(1, { 'Agent account': 'DEMO TRAVELS', 'Vendor account': 'Demo Visa Services', 'Cost rate': '35000' }))];
  const done = await w.press(tabs, chosen);
  const memory = w.get('postingSettings/importMap');
  check('chosen once, it holds for every row of that name on every tab', done.seen.totals.rows === 3 && done.seen.agents[0].tabs.join() === 'Hotel,Visa' && done.seen.agents[0].how === 'chosen' && done.postings.length === 2 && done.postings.every((p) => p.agent === 'Test Travels Two'), done);
  check('and is remembered as the CEO\'s, vendors too', same(memory.agents.map((m) => [m.key, m.id, m.ceo]).sort(), [['demo travels', 'AG9', true], ['sample tours', 'AG9', true]]) && same(memory.vendors.map((m) => [m.key, m.id, m.ceo]).sort(), [['demo visa services', 'VN9', true], ['sample hotels group', 'VN3', false]])
    && memory.agents.every((m) => m.byName === 'CEO'), memory);
  const next = await w.look([last('Demo Travels')]);
  check('so that nobody is asked again', next.agents[0].how === 'remembered' && next.agents[0].by === 'CEO', next.agents);
  const none = await w.look([last('AG-0007')], { agents: { 'ag-0007': '' }, tabAgent: { Hotel: 'AG9' } });
  check('"No account" for a name is no account, whatever is chosen for the tab', none.tabs[0].rows[0].status === 'noAccount' && same(none.tabs[0].rows[0].why, ['No agent account is chosen for "AG-0007".']), none.tabs[0].rows[0]);
  const gone = await w.look([last('Demo Travels')], { agents: { 'demo travels': 'AG99' } }), tabGone = await w.look([last('')], { tabAgent: { Hotel: 'AG99' } }), vendor = await w.look([last('')], { tabVendor: { Hotel: 'VN99' } });
  check('an account that is not on the list any more is said, and nothing is guessed', gone.status === 400 && gone.error === 'The account chosen for "Demo Travels" is not on the list any more. Choose it again.' && tabGone.error === 'The account chosen for the Hotel tab is not on the list any more. Choose it again.' && vendor.status === 400, [gone, tabGone, vendor]);
  check('a sheet never makes an account', w.docs('parties').length === parties && !w.docs('parties').some((p) => /Demo/.test(p.name)));
  const agency = await w.look([hotels(stay(98, { 'Guest name': 'Test Tours One' }))]);
  check('an agent\'s name as the guest is asked about', agency.tabs[0].rows[0].notes.includes('Guest name is an agent\'s name. Is this the traveller?') && agency.tabs[0].rows[0].status === 'ready', agency.tabs[0].rows[0].notes);
  w.close();
}

console.log('\n8. rows the team has already');
const TEAM = ['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests', 'Room type', 'Confirmation number'];
const theirs = (n, extra = {}) => { const r = { ...stay(n), 'Room type': 'Quad', ...extra }; return TEAM.map((h) => r[h] || ''); };
{
  const w = await world();
  const ids = await w.team('hotel', TEAM, [1, 2, 3, 4, 5, 6].map((n) => theirs(n)), HOTEL_DESK);
  const id = (n) => ids[`Test Guest ${n}`];
  await w.accounts('allocate', { ids: [id(1), id(2)], agentId: 'AG2' });
  await w.accounts('allocate', { ids: [id(3), id(4)], reject: true });
  const five = await w.accounts('post', { ids: [id(5)], agentId: 'AG1', rates: { [id(5)]: 50000 } });
  const first = (await w.board('hotel')).rows.find((r) => r.id === id(1));
  const words = `Completes a row imported on ${showDate(TODAY).replace(/ \d{4}$/, '')} by Hotel Desk`;
  // The CEO's sheet: a blank city, room type and rooms, and a confirmation number nobody had.
  const sheet = [hotels(stay(1, { ...COST, City: '', Rooms: '', 'Confirmation number': 'HCN00001' }), stay(2, { 'Agent account': '' }), stay(3), stay(4, COST), stay(5), stay(6, { Rooms: '3' }), stay(7))];
  const seen = await w.look(sheet);
  const at = byName(seen);
  check('a row of the team is completed, and the check says whose it was and when', at['Test Guest 1'].id === id(1) && at['Test Guest 1'].status === 'ready' && at['Test Guest 1'].completes === `${words}; allocated there to Test Agent Two.`
    && at['Test Guest 6'].completes === `${words}.` && at['Test Guest 7'].completes === '', [at['Test Guest 1'], at['Test Guest 6'].completes]);
  check('what the sheet leaves blank stays as the team wrote it, and counts in the price', same([at['Test Guest 1'].fields.city, at['Test Guest 1'].fields.roomType, at['Test Guest 1'].fields.rooms, at['Test Guest 1'].fields.confirmationNumber], ['Makkah', 'Quad', 2, 'HCN00001'])
    && at['Test Guest 1'].selling.amountPkr === 289520, at['Test Guest 1']);
  check('what it says goes over it: three rooms', at['Test Guest 6'].fields.rooms === 3 && at['Test Guest 6'].selling.amountPkr === 434280);
  check('a row without an agent on the sheet keeps the one it was allocated to', at['Test Guest 2'].agentId === 'AG2' && at['Test Guest 2'].status === 'ready', at['Test Guest 2']);
  check('one that was set aside is left alone and named', at['Test Guest 3'].status === 'setAside' && /^Set aside on .* by Test Accounts\.$/.test(at['Test Guest 3'].why[0]) && at['Test Guest 3'].selling === null, at['Test Guest 3']);
  check('one that is posted is named with its invoice', at['Test Guest 5'].status === 'posted' && at['Test Guest 5'].invoice === five.body.postings[0].invoice && same(at['Test Guest 5'].why, [`Already imported and posted (${five.body.postings[0].invoice}).`]), at['Test Guest 5']);
  const ticked = await w.look(sheet, { settings: { Hotel: { includeSetAside: true } } });
  check('with the box ticked it is taken, and says so', byName(ticked)['Test Guest 3'].status === 'ready' && byName(ticked)['Test Guest 3'].completes === `${words}; it was set aside there.`, byName(ticked)['Test Guest 3']);
  const [three, posted] = [w.row(id(3)), w.row(id(5))];
  const done = await w.press(sheet);
  check('the press completes three, adds one and leaves three alone', done.status === 200 && done.completed === 3 && done.imported === 1 && same(done.left.map((l) => l.status).sort(), ['posted', 'setAside', 'setAside']) && !booksOff(w), [done, booksOff(w)]);
  check('the set-aside row and the posted one are as they were, to the letter', same(w.row(id(3)), three) && same(w.row(id(5)), posted));
  const now = w.row(id(1));
  check('the completed one is still the row the desk imported, now the CEO\'s account and price on it', now.importedBy === HOTEL_DESK && now.importedAt === first.importedAt && now.source === 'team.xlsx' && now.agentId === 'AG7' && now.posting.amountPkr === 289520 && now.cost.costPkr === 246400
    && now.fullImport.batch === done.batch && now.fullImport.tab === 'Hotel' && now.fullImport.line === 2 && w.docs('postingRows').length === 7, now);
  const again = await w.look(sheet);
  check('the same file once more: everything it did is named with its invoice', same(again.tabs[0].rows.map((r) => r.status), ['posted', 'posted', 'setAside', 'setAside', 'posted', 'posted', 'posted']) && again.totals.rows === 0, again.tabs[0].rows.map((r) => [r.status, r.why]));
  // Found again, although one of the two says less.
  const less = await w.look([hotels(stay(1), stay(7, { 'Confirmation number': 'HCN00007' }), stay(8, { 'Confirmation number': 'HCN00001' }))]);
  const { invoice: his } = w.docs('postingRows').find((r) => r.fields.name === 'Test Guest 7').posting;
  check('a posted stay is known by its guest, hotel and day too; when one of the two has the confirmation number it is asked, but for what a sheet has said before', same(less.tabs[0].rows.slice(0, 2).map((r) => r.status), ['posted', 'held'])
    && same(less.tabs[0].rows[0].why, [`Already imported and posted (${now.posting.invoice}), there with confirmation number HCN00001.`]) && !less.tabs[0].rows[0].like
    && same(less.tabs[0].rows[1].why, [`Looks like the booking of row 8 of the Hotel tab of made-up.xlsx (Test Guest 7, Sample Tower Makkah, 10 Jan 2027), posted on ${his}. The same one, or a new one? The sheet also says Confirmation number HCN00007: that is written there with Edit.`]), less.tabs[0].rows.map((r) => r.why));
  const eight = less.tabs[0].rows[2];
  check('the confirmation number of a posted stay on another name is another guest of the group, and that is asked', eight.status === 'ready'
    && eight.notes.some((n) => /^Confirmation number HCN00001 is on another row already \(Test Guest 1, posted on MF-INV-.*\)\. Is this another guest\?$/.test(n)), eight);
  const apart = await w.look([hotels(stay(1, { 'Confirmation number': 'HCN00099' }), stay(1, { 'Check-in': '2027-02-10', 'Check-out': '2027-02-14' }))]);
  check('another confirmation number or another day is another stay; the same day is asked about', same(apart.tabs[0].rows.map((r) => r.status), ['ready', 'ready']) && apart.tabs[0].rows[0].notes.some((n) => /^This guest name is on another row already \(Sample Tower Makkah, 10 Jan 2027, posted on MF-INV-.*\)\. Is this a second booking\?$/.test(n))
    && !apart.tabs[0].rows[1].notes.length, apart.tabs[0].rows.map((r) => r.notes));
  w.close();
}
{
  // Two rows of the team that may be the one of the sheet; a row that failed; one that is in the file twice.
  const w = await world();
  await w.team('hotel', TEAM, [theirs(1, { 'Confirmation number': 'A1' }), theirs(1, { 'Confirmation number': 'A2' })]);
  const two = (await w.look([hotels(stay(1))])).tabs[0].rows[0];
  check('when two rows may be the one, nobody guesses: only a person can say, and both are named', two.status === 'held' && two.id === '' && two.like.answer === '' && two.like.others.length === 1
    && same(two.why, ['Looks like the booking of row 2 of team.xlsx (Test Guest 1, Sample Tower Makkah, 10 Jan 2027, confirmation A1) or row 3 of team.xlsx (Test Guest 1, Sample Tower Makkah, 10 Jan 2027, confirmation A2). Which one is it, or is it a new one?']), two);
  await w.call(ACCOUNTS, '/admin/posting/import', { service: 'visa', source: 'bad.xlsx', table: [['Passenger name', 'Passport number', 'Visa type', 'Travel date', 'Return date'], ['Test Visitor 1', 'ZZ0000001', 'Umrah', '2027-01-24', '2027-01-10']] });
  const failed = w.docs('postingRows').find((r) => r.state === 'failed');
  const mended = await w.press([visas(visa(1), visa(2), visa(2), visa(3, { 'Passport number': '12' }), visa(3, { 'Passport number': '12' }))]);
  check('a row that failed comes in by another road; twice in the file is one row; an error never counts as the first of two', !!failed && same(mended.seen.tabs[0].rows.map((r) => r.status), ['ready', 'ready', 'twice', 'error', 'error'])
    && same(mended.seen.tabs[0].rows[2].why, ['This row is in the file twice.']) && mended.postings[0].rows === 2 && !booksOff(w), mended.seen.tabs[0].rows.map((r) => [r.status, r.why]));
  w.close();
}
{
  // The stored row is for other days or rooms than the sheet: it is said, whether it is posted or not.
  const w = await world();
  const ids = await w.team('visa', ['Passenger name', 'Passport number', 'Visa type', 'Travel date'], [1, 2].map((n) => [`Test Visitor ${n}`, `ZZ000000${n}`, 'Umrah', '2027-01-10']));
  await w.accounts('post', { ids: [ids['Test Visitor 1']], agentId: 'AG7', rates: { [ids['Test Visitor 1']]: 45000 } });
  const { invoice } = w.row(ids['Test Visitor 1']).posting;
  await w.call(VISA_DESK, '/admin/visa-travel', { id: ids['Test Visitor 1'], op: 'dates', departure: '2027-01-12', return: '2027-01-26' });
  await w.team('hotel', TEAM, [theirs(1), theirs(2)]);
  const seen = await w.look([visas(visa(1, { 'Travel date': '2027-06-10', 'Return date': '2027-06-24' }), visa(2, { 'Travel date': '2027-06-10', 'Return date': '2027-06-24' })), hotels(stay(1, { Rooms: '3', 'Check-out': '2027-01-15' }), stay(2, { Rooms: '', Guests: '4' }))]);
  const [again, open] = seen.tabs[0].rows, [more, equal] = seen.tabs[1].rows;
  check('a second visa of one traveller, for another day, comes in and says which the first one is, posted or not', same([again.status, open.status], ['ready', 'ready']) && same([again.completes, open.completes], ['', ''])
    && same([again.notes, open.notes], [[`Same passport as ${invoice}, travel 12 Jan 2027.`], ['Same passport as row 3 of team.xlsx, travel 10 Jan 2027.']])
    && !Object.values(ids).includes(again.id) && !Object.values(ids).includes(open.id) && again.id !== open.id, [again, open]);
  check('and where the sheet goes over a day or a count that is there, the check says what stood there', same(more.notes, ['The row that is there says check-out 14 Jan 2027 and rooms 2; what the sheet says is taken.']) && more.selling.rooms === 3 && more.selling.nights === 5 && !equal.notes.length, [more.notes, equal.notes]);
  const known = (await w.look([visas(visa(1, { 'Travel date': '2027-01-10' }), visa(1, { 'Travel date': '2027-01-12' }))])).tabs[0].rows;
  check('the day it had before somebody moved it, and the day it has now, are the posted one', same(known.map((r) => r.status), ['posted', 'posted'])
    && same(known[0].why, [`Already imported and posted (${invoice}), there with travel date 12 Jan 2027 and return date 26 Jan 2027.`]), known.map((r) => r.why));
  const none = (await w.look([visas(visa(1, { 'Travel date': '', 'Return date': '' }))])).tabs[0].rows[0];
  check('without a day it may be the posted one, and that is asked', none.status === 'held' && none.like.answer === '' && none.like.invoice === invoice && same(none.like.adds, [])
    && same(none.why, [`Looks like the booking of row 2 of team.xlsx (Test Visitor 1, ZZ0000001, Umrah, 12 Jan 2027), posted on ${invoice}. The same one, or a new one?`]), none);
  // Two trips of one passport in one file; the third is the first once more.
  const trips = await w.press([visas(visa(3), visa(3, { 'Travel date': '2027-06-10', 'Return date': '2027-06-24' }), visa(3))]);
  const [first, second, third] = trips.seen.tabs[0].rows;
  check('two trips in one file are two visas on the invoice, the second one says so; the same trip twice is not', same([first.status, second.status, third.status], ['ready', 'ready', 'twice'])
    && !first.notes.length && same(second.notes, ['Same passport as row 2 of the Visa tab of made-up.xlsx, travel 10 Jan 2027.'])
    && trips.postings[0].rows === 2 && w.docs('postingRows').filter((r) => r.fields.passportNumber === 'ZZ0000003' && r.posting).length === 2 && !booksOff(w), [first.notes, second.notes, third.why, trips.postings]);
  const after = (await w.look([visas(visa(3), visa(3, { 'Travel date': '2027-06-10', 'Return date': '2027-06-24' }))])).tabs[0].rows;
  check('the same file once more: both are posted already', same(after.map((r) => r.status), ['posted', 'posted']), after.map((r) => [r.status, r.why]));
  w.close();
}
{
  // The same booking twice with the team: once set aside or failed, once good.
  const w = await world();
  const ids = await w.team('hotel', TEAM, [theirs(1), theirs(1, { 'Confirmation number': 'HCN00001', Rooms: '3' }), theirs(2)]);
  const all = w.docs('postingRows');
  const aside = all.find((x) => x.fields.name === 'Test Guest 1' && !x.fields.confirmationNumber), live = all.find((x) => x.fields.confirmationNumber);
  await w.accounts('allocate', { ids: [aside.id], reject: true });
  // A sheet from before 22 December: "2 adults" was an error then, and the corrected sheet came in beside it.
  w.put('postingRows/failedtwin', { ...w.row(ids['Test Guest 2']), state: 'failed', errors: ['Guests "2 adults" is not a whole number.'], key: '', fields: { ...w.row(ids['Test Guest 2']).fields, guests: 0, confirmationNumber: 'HCN00002' } });
  const seen = await w.press([hotels(stay(1, { Rooms: '', Guests: '5 adults' }), stay(2))]);
  const [one, two] = seen.seen.tabs[0].rows;
  check('of two rows of the team for one booking the one that was not set aside is taken, and a good one before one that failed', one.status === 'ready' && one.id === live.id && one.selling.rooms === 3 && two.status === 'ready' && two.id === ids['Test Guest 2']
    && w.row(aside.id).state === 'rejected' && w.row('failedtwin').state === 'failed' && seen.postings[0].rows === 2 && !booksOff(w), [one, two]);
  check('a count that cannot be read never goes over the team\'s, and the check says which one stays', one.selling.persons === 4 && one.notes.includes('Guests "5 adults" not read; the row keeps 4.') && w.row(live.id).notes.includes('Guests "5 adults" not read; the row keeps 4.'), one.notes);
  w.close();
}
{
  // Corrected with the pencil since it came in; marked with an invoice of the same name; reversed.
  const w = await world();
  const ids = await w.team('hotel', TEAM, [theirs(1), theirs(2), theirs(3)]);
  await w.accounts('update', { id: ids['Test Guest 1'], fields: { name: 'Test Guest One', checkIn: '2027-01-11' } });
  await w.accounts('update', { id: ids['Test Guest 2'], fields: { name: 'Test Guest Two' } });
  await w.accounts('post', { ids: [ids['Test Guest 2']], agentId: 'AG1', rates: { [ids['Test Guest 2']]: 50000 } });
  w.put('invoices/MF-INV-20261222-0099', { number: 'MF-INV-20261222-0099', customerName: 'Test Agent Two', status: 'unpaid', items: [{ title: 'Hotel stay — Test Guest 3', qty: 1, unitPkr: 1000, details: [] }] });
  w.put(`postingRows/${ids['Test Guest 3']}`, { ...w.row(ids['Test Guest 3']), linkCheck: { invoice: 'MF-INV-20261222-0099', account: 'Test Agent Two', name: 'Test Guest 3', why: 'noAgent', onLine: true, by: ACCOUNTS, at: '2026-12-22T08:00:00.000Z' } });
  const before = [1, 2].map((n) => w.row(ids[`Test Guest ${n}`]));
  const old = await w.press([hotels(stay(1), stay(2), stay(3), stay(4))]);
  const [one, two, three] = old.seen.tabs[0].rows;
  check('a row the team has corrected since is not written over with the old name, and not raised a second time: it is asked, and the check says what stands there now', one.status === 'held' && one.like.answer === ''
    && same(one.why, ['Looks like the booking of row 2 of team.xlsx (Test Guest One, Sample Tower Makkah, 11 Jan 2027). The same one, or a new one? That row was corrected since: guest name Test Guest One and check-in 11 Jan 2027.']) && two.status === 'posted'
    && same(two.why, [`Already imported, corrected since (guest name Test Guest Two) and posted (${w.row(ids['Test Guest 2']).posting.invoice}).`]) && same([1, 2].map((n) => w.row(ids[`Test Guest ${n}`])), before), [one, two]);
  check('a row that waits for a person, because somebody of that name is on an invoice, waits here too', three.status === 'held' && /^Same name as Test Guest 3 on invoice MF-INV-20261222-0099 \(Test Agent Two\)/.test(three.why[0]) && !w.row(ids['Test Guest 3']).posting, three);
  const now = await w.look([hotels(stay(1, { 'Guest name': 'Test Guest One', 'Check-in': '2027-01-11' }))]);
  check('written as it stands there now, it is completed', now.tabs[0].rows[0].status === 'ready' && now.tabs[0].rows[0].id === ids['Test Guest 1'], now.tabs[0].rows[0]);
  w.close();
}
{
  // The CEO's sheet has the confirmation numbers the team's has not, and still the names from before the team corrected them.
  const w = await world();
  const ids = await w.team('hotel', TEAM, [theirs(1), theirs(2)]);
  const one = ids['Test Guest 1'], two = ids['Test Guest 2'];
  await w.accounts('update', { id: one, fields: { name: 'Test Guest One' } });
  const before = w.row(one), sheet = [hotels(stay(1, { 'Confirmation number': 'HCN00001' }), stay(2, { 'Confirmation number': 'HCN00002' }))];
  const r = await w.press(sheet), [old, fuller] = r.seen.tabs[0].rows;
  check('a sheet that says more, under the name from before the correction, makes no second row either', old.status === 'held' && old.like.answer === ''
    && same(old.why, ['Looks like the booking of row 2 of team.xlsx (Test Guest One, Sample Tower Makkah, 10 Jan 2027). Fill it in, or a new one? That row was corrected since: guest name Test Guest One.'])
    && fuller.status === 'ready' && fuller.id === two && w.docs('postingRows').length === 2 && same(w.row(one), before) && r.postings[0].rows === 1 && !booksOff(w), [old, fuller]);
  const { invoice } = w.row(two).posting;
  const edited = await w.accounts('edit-posted', { id: two, fields: { name: 'Test Guest Two', confirmationNumber: 'HCN00022' } });
  const again = (await w.look(sheet)).tabs[0].rows[1], poorer = (await w.look([hotels(stay(2))])).tabs[0].rows[0];
  check('nor when it is on an invoice by then, and corrected there: the same sheet and the team\'s own are known by what they said', edited.status === 200 && [again, poorer].every((x) => x.status === 'posted')
    && same(again.why, [`Already imported, corrected since (confirmation number HCN00022 and guest name Test Guest Two) and posted (${invoice}).`])
    && same(poorer.why, [`Already imported, corrected since (confirmation number HCN00022 and guest name Test Guest Two) and posted (${invoice}).`]), [edited.body, again, poorer]);
  w.close();
}
{
  // A passport number the team typed wrong and corrected: it belongs to somebody else.
  for (const marked of [true, false]) {
    const w = await world();
    const ids = await w.team('visa', ['Passenger name', 'Passport number', 'Visa type', 'Travel date'], [['Test Visitor 1', 'ZZ0000009', 'Umrah', '2027-01-10']]);
    const id = ids['Test Visitor 1'];
    // One that was stored before the row kept who it was when it came in.
    if (!marked) { const { came, ...old } = w.row(id); w.put(`postingRows/${id}`, old); }
    await w.call(VISA_DESK, '/admin/posting/update', { id, fields: { passportNumber: 'ZZ0000001' } });
    const [old, holder, own] = (await w.look([visas(visa(1, { 'Passport number': 'ZZ0000009' }), visa(9), visa(1))])).tabs[0].rows;
    const alone = (await w.look([visas(visa(9))])).tabs[0].rows[0];
    check(`the sheet that still has the wrong number is asked, and told what stands there now; the one who really holds it comes in${marked ? '' : ' (a row from before)'}`, old.status === 'held' && old.like.answer === ''
      && same(old.why, ['Looks like the booking of row 2 of team.xlsx (Test Visitor 1, ZZ0000001, Umrah, 10 Jan 2027). Fill it in, or a new one? That row was corrected since: passport number ZZ0000001.'])
      && holder.status === 'ready' && holder.completes === '' && alone.status === 'ready' && alone.completes === '' && alone.id !== id && own.status === 'ready' && own.id === id, [old, holder, alone, own]);
    w.close();
  }
}
{
  // Visa dates, and a cost the team's row came back with.
  const w = await world();
  const VISA = ['Passenger name', 'Passport number', 'Visa type', 'Travel date'];
  const ids = await w.team('visa', VISA, [1, 2, 3].map((n) => [`Test Visitor ${n}`, `ZZ000000${n}`, 'Umrah', n === 2 ? '2027-01-12' : '']));
  const [a, b, c] = [1, 2, 3].map((n) => ids[`Test Visitor ${n}`]);
  const went = [];
  const go = async (r) => { const x = await r; went.push(x.status); return x; };
  // The second one is posted at a cost of SAR 389.61, about PKR 30,000, gets its dates in the tracking, and comes back.
  await go(w.accounts('post', { ids: [b], agentId: 'AG1', rates: { [b]: 40000 }, costs: { [b]: { vendorId: 'V1', costPkr: 30000 } }, fx: { costs: { [b]: { currency: 'SAR', amount: 389.61, rate: 77 } } } }));
  await go(w.call(VISA_DESK, '/admin/visa-travel', { id: b, op: 'dates', departure: '2027-01-15', return: '2027-01-29' }));
  await go(w.accounts('reverse', { invoice: w.row(b).posting.invoice, reason: 'wrong agent' }));
  await go(w.accounts('update', { id: c, fields: { returnDate: '2027-01-08' } }));
  check('the team\'s work went through', same(went, [200, 200, 200, 200]) && w.row(b).travel.departure === '2027-01-15' && !w.row(b).posting && w.row(b).cost.costPkr === 30000, [went, w.row(b)]);
  const crossed = await w.look([visas(visa(3, { 'Return date': '' }))]);
  check('a travel date after the return the team has written is an error in words', crossed.tabs[0].rows[0].status === 'error' && same(crossed.tabs[0].rows[0].why, ['Return date is before the travel date.']), crossed.tabs[0].rows[0]);
  // The second one's sheet still says the day it had at first.
  const r = await w.press([visas(visa(1), visa(2, { 'Travel date': '2027-01-12', 'Return date': '' }), visa(3))], { tabVendor: { Visa: 'VN9' } });
  const [one, two, three] = [a, b, c].map((x) => w.row(x));
  check('each visa\'s own dates go to the tracking, row by row and over what stood there; a blank one leaves the date that is there', same([one, two, three].map((x) => [x.fields.travelDate, x.fields.returnDate]), [['2027-01-10', '2027-01-24'], ['2027-01-12', '2027-01-29'], ['2027-01-10', '2027-01-24']])
    && same([two.travel.departure, two.travel.return, two.travel.history.length], ['2027-01-12', '2027-01-29', 2]) && two.travel.updatedByName === 'CEO', [one.fields, two.fields, two.travel, three.fields]);
  const report = (await w.call(VISA_DESK, '/admin/visa-travel')).body.rows.filter((x) => x.posted);
  check('and the tracking shows them', report.length === 3 && same(report.map((x) => x.departure).sort(), ['2027-01-10', '2027-01-10', '2027-01-12']) && same(report.map((x) => x.return).sort(), ['2027-01-24', '2027-01-24', '2027-01-29']), report);
  check('a cost the row came back with stays with its own vendor, whatever is chosen for the tab, and is billed as it stands', r.seen.totals.costPkr === 30000 && r.seen.totals.bills === 1 && r.postings[0].costPkr === 30000 && two.cost.vendorId === 'V1' && two.cost.costPkr === 30000
    && w.fin(two.cost.bill).amountPkr === 30000 && w.fin(two.cost.bill).partyId === 'V1' && !booksOff(w), [r.seen.totals, two.cost, booksOff(w)]);
  w.close();
}

console.log('\n8b. "Fill it in", "The same one" or "It is a new one"');
/** What is answered about the rows of the Hotel tab, by their line. */
const say = (o) => ({ answers: { Hotel: o } });
/** The stored [row] without what is kept of a sheet that was said to be the same. */
const without = ({ came, history, ...row }) => JSON.stringify(row);
{
  // On an invoice already; the CEO's sheet has a confirmation number, so only a person can say.
  const w = await world();
  const ids = await w.team('hotel', TEAM, [theirs(1), theirs(2)], HOTEL_DESK);
  const [one, two] = [ids['Test Guest 1'], ids['Test Guest 2']];
  await w.accounts('post', { ids: [one, two], agentId: 'AG1', rates: { [one]: 50000, [two]: 60000 } });
  const { invoice } = w.row(one).posting, books = () => JSON.stringify([w.inv(invoice), w.fin(`sale_${invoice}`)]);
  const [before, other, stood] = [w.row(one), w.row(two), books()];
  const numbered = (n) => stay(n, { 'Confirmation number': `HCN0000${n}` });
  const sheet = [hotels(numbered(1), numbered(2), stay(3))];
  const words = (n) => `Looks like the booking of row ${n + 1} of team.xlsx (Test Guest ${n}, Sample Tower Makkah, 10 Jan 2027), posted on ${invoice}. The same one, or a new one? The sheet also says Confirmation number HCN0000${n}: that is written there with Edit.`;
  const start = everything(w), seen = await w.look(sheet), [asked, , free] = seen.tabs[0].rows;
  check('a booking on an invoice that may be the row of the sheet: the row waits and is asked about, with the words and all the page needs for its buttons', asked.status === 'held' && asked.id === '' && same(asked.why, [words(1)])
    && same(asked.like, { id: one, line: 2, source: 'team.xlsx', name: 'Test Guest 1', invoice, adds: [], answer: '', words: words(1) }) && asked.completes === '' && asked.selling.amountPkr === 289520 && free.status === 'ready' && !('like' in free)
    && same([seen.totals.rows, seen.totals.left.held], [1, 2]), asked);
  const junk = [say({ 2: 'FILL', 3: 7 }), say({ 2: two }), say({ 2: { a: 1 }, 3: ['new'] }), { answers: { hotel: { 2: 'new' } } }, { answers: { Hotel: 'new' } }, { answers: ['new'] }, { answers: 'new' }, say({ 4: 'fill' }), say({ 4: 'new' }), say({ 99: 'new', constructor: 'new' })];
  const heard = [];
  for (const j of junk) heard.push((await w.look(sheet, j)).digest === seen.digest);
  check('an answer that is none, one for another tab and one for a row that has no question are not heard', heard.every(Boolean) && everything(w) === start, heard);
  const kept = await w.ask({ mode: 'import', tabs: sheet });
  check('until somebody answers "Import only" leaves them out and says so in the same words, and nothing else waits', kept.status === 200 && kept.imported === 1 && kept.completed === 0 && same(kept.left, [1, 2].map((n) => ({ tab: 'Hotel', line: n + 1, name: `Test Guest ${n}`, status: 'held', why: words(n) })))
    && without(w.row(one)) === without(before) && same(w.row(one), before), kept);

  const both = say({ 2: 'fill', 3: 'new' });
  const now = await w.look(sheet, both), [same1, new2] = now.tabs[0].rows;
  check('"The same one" leaves the row out as posted, "It is a new one" takes it as one of its own', same1.status === 'posted' && same1.id === one && same1.invoice === invoice && same1.like.answer === 'fill' && same1.like.words === words(1)
    && new2.status === 'ready' && new2.like.answer === 'new' && new2.id !== two && new2.completes === '' && now.totals.rows === 2 && now.digest !== seen.digest, [same1, new2]);
  const other409 = await w.ask({ mode: 'post', tabs: sheet, digest: now.digest }), swapped = await w.ask({ mode: 'post', tabs: sheet, digest: now.digest, ...say({ 2: 'new', 3: 'fill' }) });
  check('a press with other answers than the check had is refused, with a fresh check', other409.status === 409 && other409.check.tabs[0].rows[0].like.answer === '' && swapped.status === 409 && swapped.check.tabs[0].rows[0].like.answer === 'new' && w.docs('invoices').length === 1, [other409.error, swapped.error]);
  const r = await w.ask({ mode: 'post', tabs: sheet, digest: now.digest, ...both });
  const mine = w.docs('postingRows').find((x) => x.fields.name === 'Test Guest 2' && x.id !== two);
  check('the press posts the new one beside the old one, and nothing of the other', r.status === 200 && r.postings.length === 1 && r.postings[0].rows === 2 && r.imported + r.completed === 2 && w.docs('postingRows').length === 4 && !!mine && mine.id === new2.id && mine.posting.invoice === r.postings[0].invoice
    && same(r.left.map((l) => [l.line, l.status]), [[2, 'posted']]) && books() === stood && !booksOff(w), [r, booksOff(w)]);
  check('the one on the invoice keeps only that the sheet said it, and who said so; no figure of it moves', without(w.row(one)) === without(before) && w.row(one).came.length === before.came.length + 1 && w.row(one).came.at(-1).confirmationNumber === 'HCN00001'
    && same(w.row(one).history.map((h) => [h.words, h.by]).slice(-1), [['The same booking as row 2 of the Hotel tab of made-up.xlsx', OWNER]]) && same(w.row(two), other), w.row(one).history);
  check('the new one keeps which booking it is not, and who said so', same(mine.apart, [two]) && same(mine.history.map((h) => [h.words, h.by, h.byName]), [[`A different booking from row 3 of team.xlsx (Test Guest 2, Sample Tower Makkah, 10 Jan 2027), posted on ${invoice}`, OWNER, 'CEO']]), [mine.apart, mine.history]);
  const again = (await w.look(sheet)).tabs[0].rows;
  check('nobody is asked again: the same file is posted from top to bottom, without an answer', same(again.map((x) => [x.status, x.id]), [['posted', one], ['posted', mine.id], ['posted', free.id]]) && again.every((x) => !x.like) && same(again[0].why, [`Already imported and posted (${invoice}).`]), again.map((x) => [x.status, x.why, x.like]));
  const nobody = await w.ask({ mode: 'post', tabs: sheet, digest: (await w.look(sheet, both)).digest, ...both });
  check('nor does it post twice when the answers are sent once more', nobody.status === 400 && nobody.error === 'No row is ready to post.' && w.docs('invoices').length === 2, nobody);
  w.close();
}
{
  // Said to be a new one and kept for the team: the pencil and Edit do not ask about it either.
  const w = await world();
  const ids = await w.team('hotel', TEAM, [theirs(1)]);
  const one = ids['Test Guest 1'], sheet = [hotels(stay(1, { 'Confirmation number': 'HCN00001' }))];
  const alone = (await w.look(sheet)).tabs[0].rows[0];
  check('one waiting row of the team is taken for it by itself, and the page can still say no', alone.status === 'ready' && alone.id === one && /^Completes a row imported on /.test(alone.completes) && alone.like.answer === 'fill' && alone.like.id === one
    && same(alone.like.adds, [{ key: 'confirmationNumber', label: 'Confirmation number', value: 'HCN00001' }]) && alone.like.words === 'Looks like the booking of row 2 of team.xlsx (Test Guest 1, Sample Tower Makkah, 10 Jan 2027). Fill it in, or a new one?', alone);
  const before = w.row(one), r = await w.ask({ mode: 'import', tabs: sheet, ...say({ 2: 'new' }) });
  const mine = w.docs('postingRows').find((x) => x.id !== one);
  check('then it comes in beside it, and the team\'s row is as it was', r.imported === 1 && r.completed === 0 && same(w.row(one), before) && same(mine.apart, [one]) && mine.fields.confirmationNumber === 'HCN00001' && mine.fields.salePkr === 289520, r);
  const penciled = await w.accounts('update', { id: mine.id, fields: { note: 'high floor' } });
  const posted = await w.accounts('post', { ids: [mine.id], roeReasons: {} }), { invoice } = posted.body.postings[0];
  const edited = await w.accounts('edit-posted', { id: mine.id, fields: { roomType: 'Quad' } });
  check('nobody is asked again at the pencil, or in Edit when it is on its invoice', penciled.status === 200 && posted.status === 200 && edited.status === 200 && w.inv(invoice).items.length === 1 && !booksOff(w), [penciled.body, edited.body]);
  const said = await w.look(sheet, say({ 2: 'fill' }));
  check('an answer comes too late for a row that is known', said.tabs[0].rows[0].status === 'posted' && said.tabs[0].rows[0].id === mine.id && !said.tabs[0].rows[0].like, said.tabs[0].rows[0]);
  w.close();
}
{
  // Two of the team's that may be the one.
  for (const [answer, taken] of [['fill', 0], ['first', 0], ['other', 1], ['new', -1]]) {
    const w = await world();
    await w.team('hotel', TEAM, [theirs(1, { 'Confirmation number': 'A1' }), theirs(1, { 'Confirmation number': 'A2' })]);
    const theirRows = () => w.docs('postingRows').filter((x) => x.source === 'team.xlsx').sort((a, b) => a.line - b.line);
    const before = theirRows(), sheet = [hotels(stay(1), stay(2))];
    const asked = (await w.look(sheet)).tabs[0].rows[0];
    const answers = say({ 2: { fill: 'fill', first: asked.like.id, other: asked.like.others[0].id, new: 'new' }[answer] });
    const r = await w.press(sheet, answers), row = r.seen.tabs[0].rows[0], after = theirRows();
    const told = { fill: 'fill', first: 'fill', other: before[1].id, new: 'new' }[answer];
    const mine = w.docs('postingRows').find((x) => x.fields.name === 'Test Guest 1' && x.posting);
    check(`two of the team's, and the answer is ${{ fill: '"fill": the first of them', first: 'the id of the first', other: 'the id of the other', new: '"new": neither of them' }[answer]}`, same([asked.like.id, asked.like.others.map((o) => [o.id, o.line, o.words])], [before[0].id, [[before[1].id, 3, 'row 3 of team.xlsx (Test Guest 1, Sample Tower Makkah, 10 Jan 2027, confirmation A2)']]])
      && row.status === 'ready' && row.like.answer === told && r.status === 200 && r.postings[0].rows === 2 && !booksOff(w)
      && before.every((b, i) => (i === taken ? mine.id === b.id && after[i].posting && after[i].fields.confirmationNumber === `A${i + 1}` : same(after[i], b)))
      && (taken >= 0 ? w.docs('postingRows').length === 3 && mine.history.some((h) => h.words === 'The same booking as row 2 of the Hotel tab of made-up.xlsx' && h.by === OWNER) : w.docs('postingRows').length === 4 && same(mine.apart, before.map((b) => b.id))), [asked.like, row.status, row.like, r.error, mine]);
    w.close();
  }
  // Two rows of the sheet say that they are the same one of the team's.
  const w = await world();
  await w.team('hotel', TEAM, [theirs(1, { 'Confirmation number': 'A1' }), theirs(1, { 'Confirmation number': 'A2' })]);
  const [a1] = w.docs('postingRows').filter((x) => x.fields.confirmationNumber === 'A1');
  const [first, second] = (await w.look([hotels(stay(1), stay(1, { Rooms: '3' }))], say({ 2: a1.id, 3: a1.id }))).tabs[0].rows;
  check('a booking that was given to one row of the file is not given to a second one: that is in the file twice', first.status === 'ready' && first.id === a1.id && second.status === 'twice' && same(second.why, ['This row is in the file twice.']) && !second.like, [first.status, second]);
  w.close();
}
{
  // Corrected by the team since: what it corrected stays, whoever says it is the same one.
  const w = await world();
  const ids = await w.team('hotel', TEAM, [theirs(1)]);
  const id = ids['Test Guest 1'], sheet = [hotels(stay(1, { ...COST, Rooms: '3', 'Room type': 'Suite' }))];
  await w.accounts('update', { id, fields: { name: 'Test Guest One', checkIn: '2027-01-11' } });
  const answers = say({ 2: 'fill' }), row = (await w.look(sheet, answers)).tabs[0].rows[0];
  check('a corrected row is filled in without undoing the correction, and the check says what stays', row.status === 'ready' && row.id === id && same([row.fields.name, row.fields.checkIn, row.fields.rooms, row.fields.roomType, row.fields.nights], ['Test Guest One', '2027-01-11', 3, 'Suite', 3])
    && row.selling.amountPkr === 325710 && row.notes.includes('The row that is there keeps its guest name Test Guest One and check-in 11 Jan 2027.') && row.notes.includes('The row that is there says rooms 2; what the sheet says is taken.'), [row.fields, row.notes, row.selling]);
  const r = await w.ask({ mode: 'import', tabs: sheet, ...answers });
  check('it is kept so, with who said it', r.completed === 1 && w.row(id).fields.name === 'Test Guest One' && w.row(id).fields.salePkr === 325710 && w.row(id).cost.costPkr === 277200 && w.row(id).came.length === 1 && w.row(id).history.at(-1).words === 'The same booking as row 2 of the Hotel tab of made-up.xlsx', w.row(id));
  const next = (await w.look(sheet)).tabs[0].rows[0];
  check('and the same file is not asked about again, and still undoes nothing', next.status === 'ready' && next.id === id && !next.like && next.fields.name === 'Test Guest One' && next.fields.checkIn === '2027-01-11' && next.notes.includes('The row that is there keeps its guest name Test Guest One and check-in 11 Jan 2027.'), next);
  await w.accounts('update', { id, fields: { name: 'Test Guest Uno' } });
  const later = (await w.look(sheet)).tabs[0].rows[0];
  check('until somebody corrects it once more: then it is asked once more', later.status === 'held' && later.like.answer === '' && /That row was corrected since: guest name Test Guest Uno and check-in 11 Jan 2027\.$/.test(later.why[0]), later);
  const own = await w.press(sheet, say({ 2: 'new' })), mine = w.docs('postingRows').find((x) => x.id !== id);
  check('"It is a new one" takes the sheet\'s own facts, and leaves the corrected row alone', own.postings[0].rows === 1 && same([mine.fields.name, mine.fields.checkIn, mine.apart], ['Test Guest 1', '2027-01-10', [id]]) && w.row(id).fields.name === 'Test Guest Uno' && !w.row(id).posting && !booksOff(w), mine);
  w.close();
}
{
  // Set aside by the team, and it may be the one; the box for those is not ticked.
  const w = await world();
  const ids = await w.team('hotel', TEAM, [1, 2, 3].map((n) => theirs(n)));
  const id = (n) => ids[`Test Guest ${n}`];
  await w.accounts('allocate', { ids: [id(1), id(2), id(3)], reject: true });
  const sheet = [hotels(...[1, 2, 3].map((n) => stay(n, { 'Confirmation number': `HCN0000${n}` })))];
  const asked = (await w.look(sheet)).tabs[0].rows[0], ticked = (await w.look(sheet, { settings: { Hotel: { includeSetAside: true } } })).tabs[0].rows[0];
  check('one that was set aside is left alone, and says first which one it may be', asked.status === 'setAside' && asked.id === id(1) && asked.like.answer === '' && asked.why.length === 2 && asked.why[0] === asked.like.words && /^Looks like the booking of row 2 of team\.xlsx .* Fill it in, or a new one\?$/.test(asked.why[0])
    && /^Set aside on .* by Test Accounts\.$/.test(asked.why[1]), asked);
  check('with the box ticked it is taken by itself', ticked.status === 'ready' && ticked.id === id(1) && ticked.like.answer === 'fill', ticked);
  const before = w.row(id(2)), r = await w.press(sheet, say({ 2: 'fill', 3: 'new' }));
  const mine = w.docs('postingRows').find((x) => x.fields.name === 'Test Guest 2' && x.id !== id(2));
  check('for the one row that is said to be it the box is not needed; a new one comes in beside the one that stays set aside', r.status === 200 && r.postings[0].rows === 2 && w.row(id(1)).posting.invoice === r.postings[0].invoice && w.row(id(1)).state === 'imported' && same(w.row(id(2)), before) && mine.posting.invoice === r.postings[0].invoice
    && same(mine.apart, [id(2)]) && w.row(id(3)).state === 'rejected' && same(r.left.map((l) => [l.name, l.status]), [['Test Guest 3', 'setAside']]) && !booksOff(w), [r.left, r.seen.tabs[0].rows.map((x) => x.why)]);
  w.close();
}
{
  // Two rows of the file itself that may be one stay.
  const pair = () => [hotels(stay(1), stay(1, { 'Confirmation number': 'HCN00001', Rooms: '3' }), stay(2))];
  const words = 'Looks like the booking of row 2 of the Hotel tab of made-up.xlsx (Test Guest 1, Sample Tower Makkah, 10 Jan 2027). The same one, or a new one?';
  for (const answer of ['', 'fill', 'new']) {
    const w = await world();
    const r = await w.press(pair(), answer ? say({ 3: answer }) : {}), [first, second] = r.seen.tabs[0].rows, rows = () => w.docs('postingRows').filter((x) => x.fields.name === 'Test Guest 1');
    const again = (await w.look(pair())).tabs[0].rows;
    if (!answer) check('two rows of the file that may be one stay: the first comes in, the second is asked about and waits', same([first.status, second.status], ['ready', 'held']) && second.id === '' && same(second.like, { id: 'Hotel|2', line: 2, source: 'made-up.xlsx', name: 'Test Guest 1', invoice: '', adds: [], answer: '', words })
      && same(second.why, [words]) && r.postings[0].rows === 2 && rows().length === 1 && same(r.left.map((l) => [l.line, l.status, l.why]), [[3, 'held', words]]) && same(again.map((x) => x.status), ['posted', 'held', 'posted']) && again[1].like.invoice === r.postings[0].invoice, [second, r.left, again.map((x) => x.why)]);
    if (answer === 'fill') check('"The same one": it is in the file twice', second.status === 'twice' && same(second.why, ['This row is in the file twice.']) && r.postings[0].rows === 2 && rows().length === 1, [second, r.postings]);
    if (answer === 'new') check('"It is a new one": both come in, and nobody asks about the two again', second.status === 'ready' && second.like.answer === 'new' && r.postings[0].rows === 3 && rows().length === 2 && same(rows().find((x) => x.id !== first.id).apart, [first.id])
      && rows().find((x) => x.id !== first.id).history[0].words === 'A different booking from row 2 of the Hotel tab of made-up.xlsx (Test Guest 1, Sample Tower Makkah, 10 Jan 2027)' && same(again.map((x) => [x.status, !!x.like]), [['posted', false], ['posted', false], ['posted', false]]), [second, rows(), again.map((x) => [x.status, x.why])]);
    if (booksOff(w)) check('the books after it', false, booksOff(w));
    w.close();
  }
}
{
  // What nobody saw nobody has answered; and two bookings that were told apart are two in the file as well.
  const w = await world();
  await w.team('hotel', TEAM, [theirs(1, { 'Confirmation number': 'A1' })]);
  const sheet = [hotels(stay(1))], answers = say({ 2: 'new' }), seen = await w.look(sheet, answers);
  await w.team('hotel', TEAM, [theirs(1, { 'Confirmation number': 'A2' })]);
  const late = await w.ask({ mode: 'post', tabs: sheet, digest: seen.digest, ...answers });
  check('another row that it may be came in since the check: "new" was not said of that one, so the press is refused and both are named', seen.totals.rows === 1 && late.status === 409 && !w.docs('invoices').length && late.check.tabs[0].rows[0].like.others.length === 1
    && /confirmation A1\) or row 2 of team\.xlsx .*confirmation A2\)\. Which one is it/.test(late.check.tabs[0].rows[0].like.words), [late.status, late.check && late.check.tabs[0].rows[0].like]);
  await w.ask({ mode: 'import', tabs: sheet, ...answers });
  const [a1, a2, own] = [...['A1', 'A2'].map((n) => w.docs('postingRows').find((x) => x.fields.confirmationNumber === n)), w.docs('postingRows').find((x) => !x.fields.confirmationNumber)];
  const all = (await w.look([hotels(stay(1, { 'Confirmation number': 'A1' }), stay(1), stay(1, { 'Confirmation number': 'A2' }))])).tabs[0].rows;
  check('said of both, it is known from then on, and the three are three in one file without a question', same(own.apart, [a1.id, a2.id]) && same(all.map((x) => [x.status, x.id, !!x.like]), [['ready', a1.id, false], ['ready', own.id, false], ['ready', a2.id, false]]), [own.apart, all.map((x) => [x.status, x.why])]);
  w.close();
}
{
  // A mistake on the sheet as well; and the answers of two tabs in one press.
  const w = await world();
  const ids = await w.team('hotel', TEAM, [theirs(1)]);
  await w.accounts('post', { ids: [ids['Test Guest 1']], agentId: 'AG1', rates: { [ids['Test Guest 1']]: 50000 } });
  const wrong = (await w.look([hotels(stay(1, { 'Confirmation number': 'HCN00001', 'Selling rate': '' }))])).tabs[0].rows[0];
  check('a row with a mistake says the mistake, and has the question beside it', wrong.status === 'error' && same(wrong.why, ['Selling rate is missing.']) && wrong.like.answer === '' && wrong.like.id === ids['Test Guest 1'], wrong);
  // Two trips of one passport; the sheet says neither the day nor the name.
  await w.team('visa', ['Passenger name', 'Passport number', 'Visa type', 'Travel date'], ['2027-01-10', '2027-06-10'].map((d) => ['Test Visitor 5', 'ZZ0000005', 'Umrah', d]));
  const bare = [visas(visa(5, { 'Passenger name': '', 'Travel date': '', 'Return date': '' }))];
  const [open, own] = [(await w.look(bare)).tabs[0].rows[0], (await w.look(bare, { answers: { Visa: { 2: 'new' } } })).tabs[0].rows[0]];
  check('what the row that is there knows is no mistake of the sheet while it is asked about; of a new one it is', open.status === 'held' && open.like.others.length === 1 && same(open.why, [open.like.words]) && own.status === 'error' && same(own.why, ['Passenger name is missing.']), [open.why, own.why]);
  const v = await w.team('visa', ['Passenger name', 'Passport number', 'Visa type'], [['Test Visitor 1', 'ZZ0000001', 'Umrah'], ['Test Visitor 2', 'ZZ0000002', 'Umrah']]);
  await w.accounts('post', { ids: [1, 2].map((n) => v[`Test Visitor ${n}`]), agentId: 'AG1', rates: Object.fromEntries(Object.values(v).map((id) => [id, 40000])) });
  const tabs = [hotels(stay(1, { 'Confirmation number': 'HCN00001' })), visas(visa(1), visa(2))];
  const r = await w.press(tabs, { answers: { Hotel: { 2: 'fill' }, Visa: { 2: 'new', 3: v['Test Visitor 2'] } } });
  check('each tab has its own answers: the visa of another trip is posted beside the first one, with its own dates', same(r.seen.tabs.map((t) => t.rows.map((x) => x.status)), [['posted'], ['ready', 'posted']]) && r.postings.length === 1 && r.postings[0].rows === 1
    && w.docs('postingRows').filter((x) => x.fields.passportNumber === 'ZZ0000001').length === 2 && same(w.docs('postingRows').filter((x) => x.fields.passportNumber === 'ZZ0000001' && x.id !== v['Test Visitor 1']).map((x) => [x.fields.travelDate, x.apart]), [['2027-01-10', [v['Test Visitor 1']]]]) && !booksOff(w), [r.seen.tabs.map((t) => t.rows.map((x) => [x.status, x.why])), r.error]);
  w.close();
}

console.log('\n9. a check writes nothing, and a press posts what was checked');
const WHOLE = () => [hotels(stay(1, { ...COST, 'Bill ref': 'B-117', Description: 'Group of January' }), stay(2, { ...COST, 'Selling total (check)': '3800' }), stay(3, { 'Agent account': 'Demo Travels' }), stay(4, { 'Selling rate': 'x' }), stay(5, { ...COST, 'Agent account': 'AG-0009' })),
  visas(...[1, 2, 3].map((n) => visa(n, { 'Vendor account': 'VN-0009', 'Cost rate': '35000', 'Cost currency': 'PKR' })))];
{
  const w = await world({ memory: REMEMBERED });
  await w.team('hotel', TEAM, [theirs(1), theirs(5)]);
  const before = everything(w);
  const { store } = w.db;
  let writes = 0;
  const [set, del] = [store.set, store.delete];
  store.set = (...a) => { writes++; return set.apply(store, a); };
  store.delete = (...a) => { writes++; return del.apply(store, a); };
  w.updates.length = 0;
  w.guard.fresh();
  const choices = { agents: { 'demo travels': 'AG9' }, tabVendor: { Hotel: 'VN3' }, roeReasons: { 'SAR|78': 'Agreed for this group' }, settings: { Hotel: { currency: 'SAR', strictTotals: true, includeSetAside: true } } };
  const some = [await w.look(WHOLE()), await w.look(WHOLE(), choices), await w.look([hotels(stay(1, { 'Selling ROE': '78' }))], choices), await w.look([hotels(stay(1, { 'Agent account': 'x' }))], { agents: { x: 'gone' } })];
  await w.call(OWNER, '/admin/posting/full-import/template');
  check('a plain check writes nothing at all: not a row, not a number, not a choice, not one write', everything(w) === before && writes === 0 && !w.updates.length && w.guard.n === 0 && same(some.map((r) => r.status), [200, 200, 200, 400]), [writes, w.updates.length, w.guard.n, some.map((r) => r.status)]);
  const late = await w.ask({ mode: 'post', tabs: WHOLE(), digest: 'x' }), without = await w.ask({ mode: 'post', tabs: WHOLE() });
  check('nor does a press that is refused', late.status === 409 && without.status === 409 && everything(w) === before && writes === 0, [late.status, without.status, writes]);
  store.set = set; store.delete = del;

  const seen = await w.look(WHOLE());
  const done = await w.ask({ mode: 'post', tabs: WHOLE(), digest: seen.digest });
  const by = (x, k) => x.reduce((m, p) => ({ ...m, [`${p.service}|${p.agent}`]: p[k] }), {});
  check('what the check promised is what posts: rows, invoices, bills and both totals', done.status === 200 && done.postings.length === seen.totals.invoices && sum(done.postings.map((p) => p.rows)) === seen.totals.rows && sum(done.postings.map((p) => p.bills)) === seen.totals.bills
    && sum(done.postings.map((p) => p.totalPkr)) === seen.totals.sellingPkr && sum(done.postings.map((p) => p.costPkr)) === seen.totals.costPkr, [seen.totals, done.postings]);
  check('one invoice for each service and account, each with its own number and reference', same(by(done.postings, 'totalPkr'), { 'hotel|Test Tours One': 582120, 'hotel|Test Travels Two': 289520, 'visa|Test Tours One': 135000 }) && same(by(done.postings, 'costPkr'), { 'hotel|Test Tours One': 492800, 'hotel|Test Travels Two': 246400, 'visa|Test Tours One': 105000 })
    && new Set(done.postings.flatMap((p) => [p.invoice, p.ref])).size === 6 && !booksOff(w), [done.postings, booksOff(w)]);
  check('the two rows that were left out are named with their reasons, and are not stored', same(done.left.map((l) => [l.tab, l.line, l.name, l.status, l.why]), [['Hotel', 4, 'Test Guest 3', 'noAccount', 'No agent account is chosen for "Demo Travels".'], ['Hotel', 5, 'Test Guest 4', 'error', 'Selling rate "x" is not an amount.']])
    && w.docs('postingRows').length === 6 && !w.docs('postingRows').some((r) => /Guest [34]$/.test(r.fields.name)), done.left);
  const { invoice } = done.postings.find((p) => p.agent === 'Test Tours One' && p.service === 'hotel');
  const inv = w.inv(invoice), [one, two] = inv.items, bill = w.docs('finTxns').find((t) => t.id === `${invoice}-COST-1`);
  const fact = (line) => Object.fromEntries((line.details || []).map((d) => [d.l, d.v]));
  check('the invoice is written as every posting: its lines, the words of the import, dated now', inv.notes === `Full detail import ${done.batch}: 2 bookings.` && one.qty === 8 && one.unitPkr === 36190 && fact(one).Calculation === 'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520'
    && fact(one).Description === 'Group of January' && !('Description' in fact(two)) && two.qty === 1 && two.unitPkr === 292600 && inv.status === 'unpaid' && inv.paidPkr === 0 && companyToday(Date.parse(inv.createdAt)) === TODAY, [inv.notes, one, two]);
  check('the bill carries the sheet\'s bill number and its sum', bill.amountPkr === 246400 && bill.currency === 'SAR' && bill.amountFx === 3200 && JSON.stringify(bill).includes('B-117') && JSON.stringify(bill).includes('SAR 400 × 2 rooms × 4 nights = SAR 3,200 at 77 = PKR 246,400'), bill);
  const costed = (await w.board('hotel')).rows.find((r) => r.fields.name === 'Test Guest 1');
  check('and the posting list shows the row like any other', costed.posting.invoice === invoice && costed.cost.costPkr === 246400 && costed.pricing.words && costed.status.posting === 'Posted to Agent Account', costed.status);
  const back = await w.accounts('reverse', { invoice, reason: 'wrong agent' });
  const seenAgain = await w.press(WHOLE());
  check('a posting that is reversed is imported again by the same file: the rows are completed and posted once more', back.status === 200 && seenAgain.completed === 2 && seenAgain.imported === 0 && seenAgain.postings.length === 1 && seenAgain.postings[0].totalPkr === 582120 && !booksOff(w), [back.body, seenAgain.postings, booksOff(w)]);
  w.close();
}
{
  const w = await world();
  const ids = await w.team('hotel', TEAM, [theirs(1), theirs(2)]);
  const tabs = [hotels(stay(1, COST), stay(2, COST), stay(3))];
  const shuffled = [{ name: 'Hotel', table: [tabs[0].table[0], tabs[0].table[3], tabs[0].table[1], tabs[0].table[2]] }];
  const seen = await w.look(tabs);
  check('the word for what will post does not go by the order of the rows', (await w.look(shuffled)).digest === seen.digest);
  const press = () => w.ask({ mode: 'post', tabs, digest: seen.digest });
  const stopped = [];
  /** Something changes after the check: nothing is posted, and the answer is a fresh check. */
  const changes = async (what, change, undo) => {
    await change();
    const before = everything(w), r = await press(), fresh = await w.look(tabs);
    if (r.status !== 409 || r.error !== 'Something changed since the check. Look again.' || everything(w) !== before || !same({ status: 200, ...r.check }, fresh) || r.check.digest === seen.digest) stopped.push([what, r.status, r.error]);
    await undo();
    if ((await w.look(tabs)).digest !== seen.digest) stopped.push([what, 'did not come back to the same']);
  };
  const [one, two] = [w.row(ids['Test Guest 1']), w.row(ids['Test Guest 2'])];
  await changes('the daily rate', () => w.rate('SAR', 78), () => w.rate('SAR', 77));
  await changes('a row of the team is corrected', () => w.put(`postingRows/${ids['Test Guest 1']}`, { ...one, fields: { ...one.fields, roomType: 'Suite' } }), () => w.put(`postingRows/${ids['Test Guest 1']}`, one));
  await changes('a row is posted by Accounts', () => w.put(`postingRows/${ids['Test Guest 2']}`, { ...two, posting: { invoice: 'MF-INV-9', amountPkr: 1 } }), () => w.put(`postingRows/${ids['Test Guest 2']}`, two));
  await changes('an account is closed', () => w.put('parties/VN3', { type: 'vendor', name: 'Test Vendor Three', code: 'VN-0003', enabled: false }), () => w.put('parties/VN3', { type: 'vendor', name: 'Test Vendor Three', code: 'VN-0003', enabled: true }));
  check('another rate, a corrected row, a posted one, a closed account: nothing posts, and the fresh check comes with the refusal', !stopped.length, stopped);
  const cell = clone(tabs); cell[0].table[1][headsOf('hotel').indexOf('Selling rate')] = '471';
  const other = await w.ask({ mode: 'post', tabs: cell, digest: seen.digest });
  check('nor does another file on the word of this one', other.status === 409 && w.docs('invoices').length === 0, other.error);
  const lax = clone(tabs); lax[0].table[3][headsOf('hotel').indexOf('Note')] = 'seen';
  check('a note on a row counts as a change too: it is printed nowhere, but it is not what was seen', (await w.ask({ mode: 'post', tabs: lax, digest: seen.digest })).status === 409);
  const good = await press();
  check('and when all is as it was, it posts', good.status === 200 && good.postings[0].rows === 3 && !booksOff(w), good);
  w.close();
}

console.log('\n10. what changes under a press, and a run that stops');
{
  // Between the reading and the writing of one press somebody else is at work.
  const w = await world();
  const ids = await w.team('hotel', TEAM, [1, 2, 3, 4].map((n) => theirs(n)));
  const id = (n) => ids[`Test Guest ${n}`];
  const tabs = [hotels(...[1, 2, 3, 4, 5].map((n) => stay(n, COST)))];
  const seen = await w.look(tabs);
  let theirInvoice = '';
  w.guard.fresh();
  w.guard.at[1] = async () => {
    // Accounts posts the first one, the desk corrects the second, the CEO deletes the third in another window.
    theirInvoice = (await w.accounts('post', { ids: [id(1)], agentId: 'AG2', rates: { [id(1)]: 50000 } })).body.postings[0].invoice;
    await w.call(HOTEL_DESK, '/admin/posting/update', { id: id(2), fields: { rooms: 9 } });
    await w.call(OWNER, '/admin/posting/delete', { ids: [id(3)] });
  };
  const r = await w.ask({ mode: 'post', tabs, digest: seen.digest });
  const how = Object.fromEntries((r.left || []).map((l) => [l.name, [l.status, l.why]]));
  check('a row that was posted a moment ago is left alone and named with that invoice', same(how['Test Guest 1'], ['posted', `Already imported and posted (${theirInvoice}).`]) && w.row(id(1)).posting.invoice === theirInvoice && w.row(id(1)).fields.salePkr === 50000, [r.left, w.row(id(1))]);
  check('so is one that was corrected, and one that was deleted: nobody\'s work is written over', same(how['Test Guest 2'], ['held', 'Somebody changed this row a moment ago. Import the file again.']) && w.row(id(2)).fields.rooms === 9 && !w.row(id(2)).posting
    && same(how['Test Guest 3'], ['held', 'Somebody changed this row a moment ago. Import the file again.']) && !w.row(id(3)), [r.left, w.row(id(2))]);
  check('the others post', r.status === 200 && r.postings.length === 1 && r.postings[0].rows === 2 && r.completed === 1 && r.imported === 1 && !booksOff(w), [r.postings, booksOff(w)]);
  const next = await w.press(tabs);
  check('and the same file once more brings in the two', next.postings.length === 1 && next.postings[0].rows === 2 && !booksOff(w) && w.docs('postingRows').filter((x) => x.posting).length === 5, [next.postings, next.left]);
  w.close();
}
{
  // Between keeping the rows and raising the invoice.
  const w = await world();
  const tabs = [hotels(...[1, 2, 3].map((n) => stay(n, COST))), visas(visa(1))];
  const seen = await w.look(tabs);
  w.guard.fresh();
  // The rows are kept in the first transaction; the two counters are the next two.
  w.guard.at[2] = async () => {
    const kept = w.docs('postingRows').filter((x) => x.service === 'hotel');
    const of = (n) => kept.find((x) => x.fields.name === `Test Guest ${n}`).id;
    await w.accounts('post', { ids: [of(1)] });
    await w.accounts('update', { id: of(2), fields: { salePkr: 1000 }, pricing: null });
  };
  const r = await w.ask({ mode: 'post', tabs, digest: seen.digest });
  const [one, two] = [1, 2].map((n) => w.docs('postingRows').find((x) => x.fields.name === `Test Guest ${n}`));
  check('posted or changed between the two steps: left alone, named, and the rest of the invoice is raised', r.status === 200 && r.postings.length === 2 && r.postings[0].rows === 1 && same(r.left.map((l) => [l.name, l.status]).sort(), [['Test Guest 1', 'posted'], ['Test Guest 2', 'held']])
    && one.posting.amountPkr === 289520 && !two.posting && two.fields.salePkr === 1000 && !booksOff(w), [r, booksOff(w)]);
  w.close();
}
{
  // Two presses at one moment: a double click, or two windows.
  const w = await world();
  const tabs = WHOLE(), seen = await w.look(tabs);
  const [a, b] = await Promise.all([1, 2].map(() => w.ask({ mode: 'post', tabs, digest: seen.digest })));
  const rows = w.docs('postingRows');
  const bills = [a, b].flatMap((x) => x.postings || []);
  check('two presses at one moment post every row once', rows.length === 6 && rows.every((x) => x.posting) && sum(bills.map((p) => p.rows)) === 6 && !booksOff(w), [a.postings, b.postings, b.error, booksOff(w)]);
  w.close();
}
{
  // One invoice fails, the others stand.
  const w = await world();
  const tabs = WHOLE();
  const seen = await w.look(tabs);
  w.guard.fresh();
  // 1: the rows; then for each invoice two counters and itself.
  w.guard.down = (n) => n === 7;
  const r = await w.ask({ mode: 'post', tabs, digest: seen.digest });
  const waiting = w.docs('postingRows').filter((x) => !x.posting);
  check('an invoice that fails is told with its reason, and the other two are raised', r.status === 200 && r.postings.length === 2 && r.failed.length === 1 && same({ ...r.failed[0], reason: '' }, { service: 'hotel', agent: 'Test Travels Two', rows: 1, reason: '' }) && /^Posting failed: .*went away/.test(r.failed[0].reason)
    && waiting.length === 1 && waiting[0].postError.reason === r.failed[0].reason && !booksOff(w), [r.postings, r.failed, waiting.length, booksOff(w)]);
  w.guard.fresh();
  const again = await w.press(tabs);
  check('the same file finishes it: one row, nothing twice', again.postings.length === 1 && again.postings[0].rows === 1 && again.completed === 1 && again.imported === 0 && !booksOff(w) && w.docs('postingRows').every((x) => x.posting && !x.postError), [again.postings, booksOff(w)]);
  // The rows themselves cannot be written.
  const other = [hotels(...Array.from({ length: 260 }, (_, i) => stay(i + 100)))];
  const next = await w.look(other);
  w.guard.fresh();
  w.guard.down = (n) => n === 2;
  const halt = await w.ask({ mode: 'post', tabs: other, digest: next.digest });
  const record = w.docs('postingBatches').find((x) => x.state === 'stopped');
  check('when the rows cannot be written nothing is posted, and the CEO is told what to do', halt.status === 500 && halt.error === 'The import stopped halfway, and nothing was posted. Import the same file again: no row comes in twice.' && w.docs('invoices').length === 3
    && record.counts.imported === 200 && record.counts.posted === 0, [halt, record && record.counts]);
  w.guard.fresh();
  const full = await w.press(other);
  check('and it is so: 200 rows are completed, 60 come in, all are posted once', full.completed === 200 && full.imported === 60 && same(full.postings.map((p) => p.rows), [200, 60]) && !booksOff(w) && w.docs('postingRows').length === 266, [full.postings, booksOff(w)]);
  w.close();
}
{
  // The server dies: what stands in the database after each of its steps is
  // all there is, and the same file is imported again.
  const w = await world({ memory: REMEMBERED });
  const ids = await w.team('hotel', TEAM, [theirs(1), theirs(5)]);
  await w.accounts('allocate', { ids: Object.values(ids), agentId: 'AG2' });
  const tabs = WHOLE(), start = new Map(clone([...w.db.store]));
  const put = (m) => { w.db.store.clear(); for (const [k, v] of m) w.db.store.set(k, clone(v)); };
  const seen = await w.look(tabs, { agents: { 'demo travels': 'AG9' } });
  w.guard.fresh();
  const whole = await w.ask({ mode: 'post', tabs, digest: seen.digest, agents: { 'demo travels': 'AG9' } });
  const steps = w.guard.n;
  const money = (x) => x.docs('postingRows').map((r) => [r.fields.name, r.posting && r.posting.amountPkr, r.cost && r.cost.costPkr, r.agentId]).sort();
  const wanted = money(w);
  const bad = [];
  for (let n = 1; n <= steps; n++) {
    put(start);
    w.guard.fresh();
    w.guard.copyAt = n;
    await w.ask({ mode: 'post', tabs, digest: seen.digest, agents: { 'demo travels': 'AG9' } });
    if (!w.guard.copy) { bad.push([n, 'no copy']); continue; }
    put(w.guard.copy);
    const raised = w.docs('invoices').length;
    if (booksOff(w)) bad.push([n, 'half of an invoice stands', booksOff(w)]);
    const again = await w.look(tabs, { agents: { 'demo travels': 'AG9' } });
    const r = await w.ask({ mode: 'post', tabs, digest: again.digest, agents: { 'demo travels': 'AG9' } });
    const all = w.docs('invoices').length;
    if (booksOff(w) || !same(money(w), wanted) || all !== whole.postings.length) bad.push([n, raised, all, r.error, booksOff(w)]);
  }
  // Eleven for the rows and the invoices. The last three bring the stays of
  // each invoice onto the board (server/hotel-checkins.js): the money is done
  // by then, and a stay that is missing runInvoiceBookingSweep brings.
  check(`the server dies after any of its ${steps} steps, and the same file finishes the work: every row once, at the same price`, steps === 14 && !bad.length && whole.postings.length === 3, [steps, bad]);
  w.close();
}

console.log('\n11. many rows');
{
  const w = await world();
  const many = [hotels(...Array.from({ length: 260 }, (_, i) => stay(i + 1, { ...COST, Rooms: String(1 + (i % 3)) })))];
  w.guard.fresh();
  const r = await w.press(many);
  const most = Math.max(...w.guard.runs.map((t) => t.writes));
  check('260 rows for one agent are two invoices, 200 and 60, and the check says so first', r.seen.totals.invoices === 2 && same(r.seen.totals.agents.map((a) => a.invoices), [2]) && r.seen.file.notes.some((n) => n.text === 'Test Tours One gets 2 invoices for Hotel: one invoice holds at most 200 rows, and there are 260.')
    && same(r.postings.map((p) => [p.rows, p.bills]), [[200, 200], [60, 60]]) && sum(r.postings.map((p) => p.totalPkr)) === r.seen.totals.sellingPkr && !booksOff(w), [r.seen.totals, r.postings, booksOff(w)]);
  check(`200 costed stays go in one transaction of ${most} writes; the real database takes 500`, most === 403, most);
  w.close();
}
{
  // Six months of every service are there already.
  const w = await world({ memory: REMEMBERED });
  for (const service of Object.keys(sp.SERVICES)) {
    for (let i = 0; i < 1500; i++) {
      const fields = sp.cleanRow(service, { name: `Test Name ${i}`, passportNumber: `ZZ1${String(i).padStart(6, '0')}`, visaType: 'Umrah', pnr: `Q${i}`, hotel: 'Sample Tower Makkah', checkIn: '2026-11-10', checkOut: '2026-11-14', pickup: 'Jeddah Airport',
        dropoff: 'Sample Tower Makkah', package: 'Economy Umrah', destination: 'Sampleland', travelDate: '2026-11-10', date: '2026-11-10' }).fields;
      const key = sp.serviceOf(service).key(fields);
      w.put(`postingRows/${sp.rowId(service, key)}`, { service, batch: 'B20261201080000AAAA', line: 2, key, state: 'imported', source: 'old.xlsx', errors: [], fields, agentId: 'AG1', agentName: 'Test Agent One', importedBy: ACCOUNTS, importedAt: '2026-12-01T08:00:00.000Z', posting: null });
    }
  }
  const rows = { visa: (n) => visa(n), ticket: (n) => ({ 'Passenger name': `Test Passenger ${n}`, 'Passport number': `ZZ${String(n).padStart(7, '0')}`, PNR: `P${n}`, 'Ticket number': `157${String(n).padStart(10, '0')}`, Airline: 'Sample Air', Route: 'LHE-JED', 'Travel date': '2027-01-10' }),
    hotel: (n) => stay(n), transport: (n) => ({ 'Passenger name': `Test Rider ${n}`, Date: '2027-01-10', Time: '14:30', Pickup: 'Jeddah Airport', 'Drop-off': 'Sample Tower Makkah', 'Vehicle or service': 'Bus', Passengers: '40' }),
    umrah: (n) => ({ 'Pilgrim name': `Test Pilgrim ${n}`, 'Passport number': `ZZ${String(n).padStart(7, '0')}`, Package: 'Economy Umrah', 'Travel date': '2027-01-10', 'Return date': '2027-01-24' }), tour: (n) => ({ 'Traveller name': `Test Tourist ${n}`, 'Passport number': `ZZ${String(n).padStart(7, '0')}`, Destination: 'Sampleland', 'Travel date': '2027-01-10' }) };
  /** Six tabs with [n] rows in all, every column filled as a careful clerk fills them. */
  const six = (n) => TEMPLATE.map(({ name, service, table: [heads] }, t) => tab(name, heads, Array.from({ length: Math.floor(n / 6) + (t < n % 6 ? 1 : 0) }, (_, i) => ({ 'Room type': 'Double', 'Confirmation number': `HCN${i}`, ...rows[service](i + 1),
    'Agent account': `Sample Tours`, 'Selling rate': '1470.50', 'Selling currency': 'SAR', 'Selling ROE': '77', 'Selling basis': 'Per room per night', 'Selling total (check)': '', 'Vendor account': 'Sample Hotels Group', 'Cost rate': '1400.25', 'Cost currency': 'SAR', 'Cost ROE': '77',
    'Cost basis': 'Per room per night', 'Bill ref': `B-2027-${i}`, Description: 'Group of January 2027, guests of Sample Tours, breakfast and dinner', Note: 'Two beds, close to the Haram, ask for a high floor' }))));
  const timed = async (body) => { const from = Date.now(), r = await w.ask(body); return { r, ms: Date.now() - from }; };
  const [five, all] = [six(500), six(2000)];
  await timed({ mode: 'check', tabs: five });
  const small = await timed({ mode: 'check', tabs: five }), big = await timed({ mode: 'check', tabs: all });
  const size = (v) => Math.round(Buffer.byteLength(JSON.stringify(v)) / 1024);
  const post = await timed({ mode: 'post', tabs: all, digest: big.r.digest });
  console.log(`  --    beside 9,000 stored rows: 500 rows are checked in ${small.ms} ms, 2,000 in ${big.ms} ms and posted in ${post.ms} ms; 2,000 rows are ${size({ tabs: all })} KB on the wire, the answer ${size(big.r)} KB`);
  check('the check of 500 rows answers within 3 seconds', small.r.totals.rows === 500 && small.ms < 3000, [small.r.totals && small.r.totals.rows, small.ms]);
  check('six tabs with 2,000 rows in all fit through the door, and post', big.status !== 413 && big.r.totals.rows === 2000 && post.r.status === 200 && sum(post.r.postings.map((p) => p.rows)) === 2000 && sum(post.r.postings.map((p) => p.totalPkr)) === big.r.totals.sellingPkr && size({ tabs: all }) < 3 * 1024, [big.r.error, big.r.totals, post.r.error]);
  check('and every one of them is right', booksOff(w) === '' && post.ms < 60000, [booksOff(w), post.ms]);
  const heavy = clone(all);
  for (const { table } of heavy) for (const line of table.slice(1)) line[table[0].indexOf('Note')] = 'مکہ '.repeat(230);
  const tooBig = await w.look(heavy);
  check('a file above 3 MB is refused in words, and not as a fault of the server', size({ tabs: heavy }) > 3 * 1024 && tooBig.status === 413 && tooBig.error === 'The file is too large. Split it and import each part.', [size({ tabs: heavy }), tooBig.status, tooBig.error]);
  const over = await w.look([...all, { name: 'Hotel (2)', table: hotels(stay(9999)).table }]);
  check('one row more is refused in words', over.status === 400 && over.error === 'At most 2000 rows in one file. Split the file.', over);
  const record = w.docs('postingBatches').find((x) => x.service === 'all');
  check(`the record of it is ${size(record)} KB; the real database holds 1,024`, size(record) < 1000);
  w.close();
}

console.log('\n12. "Import only", and the posting window after it');
{
  const w = await world();
  const ids = await w.team('hotel', TEAM, [theirs(1), theirs(8)]);
  await w.accounts('allocate', { ids: [ids['Test Guest 8']], reject: true });
  const FULL = [hotels(stay(1, { ...COST, 'Bill ref': 'B-117', Description: 'Group of January' }), stay(2, { 'Agent account': 'Demo Travels' }), stay(3, { ...COST, 'Vendor account': 'Demo Hotels', Rooms: '3' }), stay(4, { Rooms: '' }),
    stay(5, { 'Selling rate': '' }), stay(6, { 'Selling currency': '' }), stay(7, { 'Selling ROE': '78' }), stay(8)), visas(visa(1, { 'Selling rate': '600', 'Selling currency': 'SAR', 'Vendor account': 'VN-0009', 'Cost rate': '35000', 'Cost currency': 'PKR' }))];
  const seen = await w.look(FULL);
  const r = await w.ask({ mode: 'import', tabs: FULL });
  check('it needs no word from a check, keeps the rows and posts nothing: no invoice, no entry, no number used', r.status === 200 && r.mode === 'import' && r.imported === 4 && r.completed === 1 && !r.postings.length && !r.failed.length && !w.docs('invoices').length && !w.docs('finTxns').length
    && !w.docs('counters').some((c) => /invoice|posting/i.test(c.id)), [r, w.docs('counters')]);
  check('rows with an error, without a currency, at a changed rate without a reason, and those set aside stay out, by name', same(r.left.map((l) => [l.name, l.status]), [['Test Guest 5', 'error'], ['Test Guest 6', 'held'], ['Test Guest 7', 'held'], ['Test Guest 8', 'setAside']]), r.left);
  const board = await w.board('hotel');
  const at = Object.fromEntries(board.rows.map((x) => [x.fields.name, x]));
  const one = at['Test Guest 1'];
  check('the posting window then shows the prices with their sums, the cost, the bill\'s number and the description', one.agentName === 'Test Tours One' && one.fields.salePkr === 289520 && one.pricing.words === 'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520'
    && same(one.pricedAt, { currency: 'SAR', amount: 3760, rate: 77, roeSource: 'daily', roeDate: TODAY, roeReason: '' }) && one.cost.vendorId === 'VN3' && one.cost.costPkr === 246400 && one.cost.pricing.words === 'SAR 400 × 2 rooms × 4 nights = SAR 3,200 at 77 = PKR 246,400'
    && one.description === 'Group of January' && !one.reasons.length, one);
  check('a row whose agent nobody knew waits for one, with its price', at['Test Guest 2'].agentId === '' && at['Test Guest 2'].fields.salePkr === 289520 && same(at['Test Guest 2'].reasons, ['Agent not selected']), at['Test Guest 2']);
  check('a cost whose vendor nobody knew is shown, and asks for the vendor', same([at['Test Guest 3'].cost.vendorId, at['Test Guest 3'].cost.costPkr, at['Test Guest 3'].cost.pricing.words], ['', 369600, 'SAR 400 × 3 rooms × 4 nights = SAR 4,800 at 77 = PKR 369,600']) && same(at['Test Guest 3'].reasons, ['Vendor missing']), at['Test Guest 3']);
  check('a row without its rooms waits for them, and is worth nothing until then', same(at['Test Guest 4'].reasons, ['Rooms not stated — needed to price per room per night']) && at['Test Guest 4'].fields.salePkr === 0, at['Test Guest 4']);
  const desk = (await w.board('hotel', HOTEL_DESK)).rows;
  check('the desk sees the price and never the cost or the vendor, as today', desk.every((x) => x.cost === null) && !/VN3|246400|Test Vendor/.test(JSON.stringify(desk)), desk.find((x) => x.cost));

  const id = (n) => at[`Test Guest ${n}`].id;
  const post = (body) => w.accounts('post', { roeReasons: {}, ...body });
  const plain = await post({ ids: [id(1)] });
  check('it posts as it stands, at what the check said', plain.status === 200 && plain.body.postings[0].totalPkr === 289520 && plain.body.postings[0].costPkr === 246400 && w.fin(w.row(id(1)).cost.bill).amountPkr === 246400 && byName(seen)['Test Guest 1'].selling.amountPkr === 289520, plain.body);
  const without = await post({ ids: [id(3)] });
  const withOne = await post({ ids: [id(3)], costs: { [id(3)]: { vendorId: 'VN3', costPkr: 369600 } }, pricing: { costs: { [id(3)]: { basis: 'perRoomNight', rate: '400', currency: 'SAR', roe: '77', roeReason: '' } } } });
  check('the cost without a vendor stops its row until the vendor is chosen; then it is billed at the same figure', /Vendor missing/.test((without.body.blocked[0] || {}).reason) && !without.body.postings.length && withOne.body.postings[0].costPkr === 369600 && !booksOff(w), [without.body, withOne.body, booksOff(w)]);
  await w.accounts('update', { id: id(4), fields: { rooms: 2 } });
  const four = await post({ ids: [id(4)] });
  check('the rooms typed with the pencil bring its price, and it posts', four.body.postings[0]?.totalPkr === 289520 && !booksOff(w), four.body);
  // The same file, now to be posted: what the window has posted is named, the rest is finished.
  const rest = await w.press(FULL, { agents: { 'demo travels': 'AG9' } });
  check('the same file imported again posts what is left of it, and doubles nothing', rest.status === 200 && same(rest.seen.tabs[0].rows.map((x) => x.status), ['posted', 'ready', 'posted', 'posted', 'error', 'held', 'held', 'setAside']) && rest.completed === 2 && rest.imported === 0
    && rest.postings.length === 2 && !booksOff(w) && w.docs('postingRows').length === 6, [rest.seen.tabs[0].rows.map((x) => [x.status, x.why]), rest.postings, booksOff(w)]);
  w.close();
}

console.log('\n13. the record that stays');
{
  const w = await world({ memory: REMEMBERED });
  await w.team('hotel', TEAM, [theirs(1)]);
  const tabs = [...WHOLE(), TEMPLATE[1]], extra = { source: 'full-detail-dec.xlsx', size: 43012, vendors: { 'vn-0009': 'VN3' }, tabAgent: { Hotel: 'AG9' }, roeReasons: { 'SAR|78': 'Agreed for this group' } };
  tabs[0].table[5][headsOf('hotel').indexOf('Selling ROE')] = '78';
  const r = await w.press(tabs, extra);
  const record = w.get(`postingBatches/${r.batch}`);
  check('who, when, which file, how big, and a fingerprint of what came in', /^B\d{14}[A-Z0-9]{1,4}$/.test(r.batch) && record.state === 'done' && record.mode === 'post' && record.by === OWNER && record.byName === 'CEO' && record.source === 'full-detail-dec.xlsx' && record.size === 43012 && /^[0-9a-f]{64}$/.test(record.fingerprint)
    && record.endedAt >= record.at && same(record.tabs.map((t) => [t.name, t.rows, t.heads.length]), [['Hotel', 5, 26], ['Visa', 3, headsOf('visa').length]]) && same(record.skipped, [{ tab: 'Ticket', why: 'example row only' }]), record);
  check('the counts: ready, left out by kind, added, completed, posted, priced at the sheet\'s total', same([record.counts.rows, record.counts.ready, record.counts.error, record.counts.noAccount, record.counts.imported, record.counts.completed, record.counts.posted, record.counts.atSheetTotal], [8, 6, 1, 1, 5, 1, 6, 1]), record.counts);
  check('the money in rupees and in riyals with their rate and where it came from', record.totals.sellingPkr === r.seen.totals.sellingPkr && record.totals.costPkr === r.seen.totals.costPkr && same(record.totals.sellingFx, [{ service: 'hotel', currency: 'SAR', amount: 7560, roe: 77 }, { service: 'hotel', currency: 'SAR', amount: 3760, roe: 78 }])
    && same(record.rates, [{ currency: 'SAR', rate: '77', source: 'daily' }]) && same(record.changedRates.map((c) => [c.key, c.reason, c.rows]), [['SAR|78', 'Agreed for this group', 1]]), [record.totals, record.rates, record.changedRates]);
  check('the accounts and how each was found, the account of the tab, every invoice, every row left out with its reason, the sum that was not used', record.agents.some((a) => a.sheet === 'AG-0007' && a.id === 'AG7' && a.how === 'code') && record.vendors.some((v) => v.sheet === 'VN-0009' && v.id === 'VN3' && v.how === 'chosen')
    && same(record.tabAgent, { Hotel: 'AG9' }) && same(record.postings, r.postings) && same(record.left, r.left) && same(record.sums, [{ tab: 'Hotel', line: 3, selling: 'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520' }]), [record.agents, record.left, record.sums]);
  const two = w.docs('postingRows').find((x) => x.fields.name === 'Test Guest 2');
  check('each row says which import priced it, and keeps the sum that was not used', same({ ...two.fullImport, at: '', by: '' }, { batch: r.batch, tab: 'Hotel', line: 3, source: 'full-detail-dec.xlsx', at: '', by: '', byName: 'CEO', selling: 'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520' }), two.fullImport);
  const line = w.docs('activity').filter((a) => a.action === 'Full detail import');
  check('one line in the activity list, besides that of every invoice', line.length === 1 && line[0].detail === `full-detail-dec.xlsx: 5 rows imported, 1 completed; 6 posted on 3 invoices, PKR ${r.seen.totals.sellingPkr}; 6 vendor bills, PKR ${r.seen.totals.costPkr}; 2 left out (${r.batch})`
    && w.docs('activity').filter((a) => a.action === 'Hotel rows posted to agent account').length === 2, line);
  const shown = [];
  for (const [email, service] of [[HOTEL_DESK, 'hotel'], [VISA_DESK, 'visa'], [ACCOUNTS, 'hotel'], [SALES, 'ticket'], [OWNER, 'visa']]) shown.push([service, (await w.board(service, email)).batches]);
  check('the import history of each service has it as one import, by its number', same(shown[0][1].map((b) => [b.id, b.source, b.byName, b.total, b.valid, b.invalid, b.duplicates]).slice(0, 1), [[r.batch, 'full-detail-dec.xlsx', 'CEO', 5, 3, 2, 0]]) && shown[0][1].length === 2 && same(shown[1][1].map((b) => [b.id, b.total, b.valid]), [[r.batch, 3, 3]]) && !shown[3][1].length, shown);
  check('and nobody\'s history has a word of the money or the accounts in it', shown.every(([, list]) => list.every((b) => Object.keys(b).every((k) => ['id', 'service', 'source', 'kind', 'by', 'byName', 'at', 'total', 'valid', 'invalid', 'duplicates'].includes(k)))), shown.map(([, l]) => l.map(Object.keys)));
  w.close();
}
{
  // What cannot be written down afterwards never hides what was posted.
  const w = await world();
  const { batch } = w.db;
  let n = 0;
  w.db.batch = () => { const b = batch(); if (++n > 1) b.commit = async () => { throw new Error('8 RESOURCE_EXHAUSTED: quota'); }; return b; };
  const seen = await w.look(WHOLE());
  const r = await w.ask({ mode: 'post', tabs: WHOLE(), digest: seen.digest, agents: { 'demo travels': 'AG9' } });
  check('when the record cannot be finished the CEO is still told of every invoice', r.status === 409 || (r.status === 200 && r.postings.length > 0), r);
  const again = await w.look(WHOLE(), { agents: { 'demo travels': 'AG9' } });
  n = 0;
  const done = await w.ask({ mode: 'post', tabs: WHOLE(), digest: again.digest, agents: { 'demo travels': 'AG9' } });
  check('and the record says that it was begun', done.status === 200 && done.postings.length === 3 && w.docs('postingBatches').filter((b) => b.service === 'all' && b.state === 'running').length === 1 && !booksOff(w), [done.postings, w.docs('postingBatches').map((b) => b.state)]);
  w.db.batch = batch;
  w.close();
}

console.log('\n14. made-up workbooks');
{
  const BOOKS = Number(process.env.BOOKS) || 160, SEED = Number(process.env.SEED) || 20261222;
  const d = dice(SEED);
  const kinds = {}, ways = {}, sold = {};
  const add = (o, k, n = 1) => { o[k] = (o[k] || 0) + n; };
  let w, wrong = null, lines = 0;

  /** What the team did with some of the bookings, by the doors they use. */
  const before = async (book) => {
    for (const { name, table } of book.tabs) {
      const theirs = book.rows.filter((r) => r.tab === name && r.team && !r.again);
      if (!theirs.length) continue;
      const heads = [...new Set(theirs.flatMap((r) => Object.keys(r.team.had)))];
      const [{ service }] = theirs;
      const ids = await w.team(service, heads, theirs.map((r) => heads.map((h) => r.team.had[h] ?? '')));
      for (const r of theirs) {
        r.id = ids[r.name];
        const { then, agent, vendor, sale, cost, nightly, had } = r.team;
        const nights = service === 'hotel' ? Math.round((Date.parse(had['Check-out']) - Date.parse(had['Check-in'])) / 86400000) : 0;
        const costPkr = nightly ? cents(had.Rooms * nights * cents(400 * Number(RATES.SAR))) : cost;
        const post = () => w.accounts('post', { ids: [r.id], agentId: agent, rates: { [r.id]: sale }, costs: { [r.id]: { vendorId: vendor, costPkr } }, roeReasons: {},
          ...(nightly ? { pricing: { costs: { [r.id]: { basis: 'perRoomNight', rate: '400', currency: 'SAR', roe: RATES.SAR, roeReason: '' } } } } : {}) });
        let x = { status: 200 };
        if (then === 'allocated') x = await w.accounts('allocate', { ids: [r.id], agentId: agent });
        if (then === 'priced') x = await w.accounts('update', { id: r.id, fields: { salePkr: sale } });
        if (then === 'set aside') x = await w.accounts('allocate', { ids: [r.id], reject: true });
        if (then === 'posted' || then === 'came back') {
          x = await post();
          if ((x.body.postings || []).length !== 1) throw new Error(`the team's row did not post: ${JSON.stringify(x.body)}`);
          if (then === 'came back') x = await w.accounts('reverse', { invoice: x.body.postings[0].invoice, reason: 'wrong agent' });
        }
        if (x.status !== 200) throw new Error(`${then}: ${JSON.stringify(x.body)}`);
      }
      if (!table) throw new Error('no table');
    }
  };
  /** What a check says that is not so by hand, or "". */
  const checked = (book, seen, was = (r) => r.status) => {
    for (const r of book.rows) {
      const s = seen.tabs.find((t) => t.tab === r.tab).rows[r.line - 2];
      const at = `${r.tab} row ${r.line}`;
      if (s.line !== r.line || s.status !== was(r)) return [`${at} must be ${was(r)}, and is ${s.status}`, s.why, r];
      // What was said of a row of the team stands beside it, and an open question first of all.
      const open = r.open && was(r) === r.status && r.status !== 'twice';
      if (open && (!s.like || s.like.answer !== '' || (r.status !== 'error' && s.why[0] !== s.like.words))) return [`${at}: nobody has said whether it is the team's row, and the check does not ask`, s.like, s.why];
      if (!open && s.like && s.like.answer === '') return [`${at}: it asks once more`, s.like, r];
      if (!['ready', 'held', 'noAccount'].includes(s.status) || open) continue;
      if (s.selling.amountPkr !== r.sale) return [`${at} is worth ${r.sale} by hand, the check says ${s.selling.amountPkr}`, s.selling, r];
      if ((s.cost ? s.cost.amountPkr : 0) !== r.cost || !!s.cost !== r.costed) return [`${at} costs ${r.cost} by hand, the check says ${s.cost && s.cost.amountPkr}`, s.cost, r];
      if (s.agentId !== r.agent || s.vendorId !== (r.costed ? r.vendor : '')) return [`${at} is of ${r.agent} and ${r.vendor}, the check says ${s.agentId} and ${s.vendorId}`, r];
      if (!!s.completes !== !!((r.team && r.answer !== 'new') || was(r) !== r.status || r.kept)) return [`${at}: "${s.completes}"`, r];
      if (r.sides.some((x) => x.atTotal) !== s.notes.some((n) => n.startsWith('Priced at the sheet\'s total '))) return [`${at}: the notes do not say at which total it is priced`, s.notes, r];
    }
    const ready = book.rows.filter((r) => was(r) === 'ready');
    const { totals: t } = seen;
    const hand = { rows: ready.length, bills: ready.filter((r) => r.costed).length, sellingPkr: sum(ready.map((r) => r.sale)), costPkr: sum(ready.map((r) => r.cost)), invoices: new Set(ready.map((r) => `${r.service}|${r.agent}`)).size };
    const off = Object.entries(hand).find(([k, v]) => t[k] !== v);
    if (off) return [`${off[0]} must be ${off[1]}, the check says ${t[off[0]]}`];
    for (const k of ['error', 'held', 'noAccount', 'setAside', 'posted', 'twice']) if (t.left[k] !== book.rows.filter((r) => was(r) === k).length) return [`left out: ${k} ${t.left[k]}`];
    return '';
  };
  /** The row of the database that [r] became. */
  const stored = (r) => w.docs('postingRows').find((x) => x.service === r.service && x.fields.name === r.name && (!r.id || (x.id === r.id) === (r.answer !== 'new')));
  /** The team's own row of the booking [r], without what is kept of a sheet that was said to be the same. */
  const theirsOf = (r) => { const { came, history, ...x } = w.docs('postingRows').find((y) => y.id === r.id); return JSON.stringify(r.answer && r.answer !== 'new' ? x : { ...x, came, history }); };
  /** What of the made-up facts is not on the stored row. */
  const facts = (r, x) => {
    const read = sp.parseTable(r.service, [Object.keys(r.cells), Object.values(r.cells).map(String)]).rows[0].fields;
    const had = r.team ? sp.parseTable(r.service, [Object.keys(r.team.had), Object.values(r.team.had).map(String)]).rows[0].fields : {};
    return Object.keys(read).filter((k) => !['salePkr', 'agent', 'nights', 'time'].includes(k) && String(x.fields[k] || '') !== String(read[k] || had[k] || ''));
  };

  for (let n = 1; n <= BOOKS && !wrong; n++) {
    if (n % 10 === 1) { if (w) w.close(); w = await world({ rates: RATES }); }
    w.remembers(REMEMBERED);
    const book = madeUpBook(d, n, TEMPLATE);
    const { rows, tabs, ...choices } = book;
    lines += rows.length;
    await before(book);
    for (const r of rows.filter((x) => x.answer)) (book.answers[r.tab] = book.answers[r.tab] || {})[r.line] = r.answer === 'id' ? rows.find((x) => x.name === r.name && x.id).id : r.answer;
    const off = (what, x) => { wrong = wrong || { book: n, seed: SEED, what, x }; };
    const start = everything(w);
    const seen = await w.look(tabs, choices);
    if (seen.status !== 200) { off('the check', seen); break; }
    const bad = checked(book, seen);
    if (bad) { off('the check', bad); break; }
    if (everything(w) !== start) { off('the check wrote something'); break; }
    rows.forEach((r) => { add(kinds, r.team ? `${r.status}, team: ${r.team.then}` : r.status); if (r.answer || r.open) add(kinds, r.answer ? `said: ${r.answer}` : 'nobody said'); if (r.status === 'ready') { add(sold, `${(seen.tabs.find((t) => t.tab === r.tab).rows[r.line - 2].selling || {}).currency} ${r.service === 'hotel' ? (seen.tabs.find((t) => t.tab === r.tab).rows[r.line - 2].selling || {}).basis : 'a traveller'}`); } });

    const untouched = new Map(rows.filter((r) => r.id).map((r) => [r, theirsOf(r)]));
    const ready = rows.filter((r) => r.status === 'ready');
    const invoices = w.docs('invoices').length;
    const way = d.of(['posted', 'posted', 'kept first', 'broke off']);
    add(ways, way);
    let digest = seen.digest;
    if (way === 'kept first') {
      const kept = await w.ask({ mode: 'import', tabs, ...choices });
      const mine = rows.filter((r) => ['ready', 'held', 'noAccount'].includes(r.status) && r.storable);
      if (kept.status !== (mine.length ? 200 : 400) || w.docs('invoices').length !== invoices) { off('"Import only"', kept); break; }
      if (mine.length && (kept.imported + kept.completed !== mine.length || kept.left.length !== rows.length - mine.length)) { off(`"Import only" keeps ${mine.length}`, kept); break; }
      for (const r of mine) {
        r.kept = true;
        const x = stored(r);
        if (!x || x.fields.salePkr !== r.sale || (x.cost ? x.cost.costPkr : 0) !== r.cost || x.state !== 'imported') off(`"Import only": row ${r.line} of ${r.tab}`, [x, r]);
      }
      const next = await w.look(tabs, choices);
      const now = checked(book, next);
      if (now) off('the check after "Import only"', now);
      digest = next.digest;
    }
    if (wrong) break;
    let r;
    if (way === 'broke off') {
      // Some transaction of it fails, or some of them do; then once more.
      w.guard.fresh();
      const [from, to] = [1 + d.upTo(6), d.upTo(4)];
      w.guard.down = (k) => k >= from && k <= from + to;
      const half = await w.ask({ mode: 'post', tabs, digest, ...choices });
      w.guard.fresh();
      if (booksOff(w)) { off('after it broke off', [booksOff(w), half]); break; }
      const raised = half.postings || [];
      const next = await w.look(tabs, choices);
      r = await w.ask({ mode: 'post', tabs, digest: next.digest, ...choices });
      if (next.totals.rows && r.status !== 200) { off('the second run', r); break; }
      r = { ...r, status: ready.length ? 200 : 400, postings: [...raised, ...(r.postings || [])] };
      const failed = half.failed ? sum(half.failed.map((f) => f.rows)) : 0;
      if (half.status === 200 && sum(raised.map((p) => p.rows)) + failed !== ready.length) { off('the run that broke off does not account for its rows', half); break; }
    } else r = await w.ask({ mode: 'post', tabs, digest, ...choices });
    if (!ready.length) {
      if (way !== 'broke off' && (r.status !== 400 || r.error !== 'No row is ready to post.')) off('nothing was ready', r);
      continue;
    }
    if (r.status !== 200) { off('the press', r); break; }
    const total = (k) => sum(r.postings.map((p) => p[k]));
    if (total('totalPkr') !== seen.totals.sellingPkr || total('costPkr') !== seen.totals.costPkr || total('rows') !== seen.totals.rows || total('bills') !== seen.totals.bills || r.postings.length !== seen.totals.invoices) { off(`${way}: not what the check promised`, [seen.totals, r.postings, r.failed]); break; }
    for (const x of ready) {
      const now = stored(x);
      const posting = now && now.posting && r.postings.find((p) => p.invoice === now.posting.invoice);
      if (!posting || now.posting.amountPkr !== x.sale || (now.cost ? now.cost.costPkr : 0) !== x.cost || now.agentId !== x.agent || (now.cost ? now.cost.vendorId : '') !== (x.costed ? x.vendor : '')) { off(`${way}: ${x.tab} row ${x.line} is not posted as it was checked`, [now, x]); break; }
      const lost = facts(x, now);
      if (lost.length) { off(`${x.tab} row ${x.line} lost ${lost}`, [now.fields, x.cells, x.team]); break; }
    }
    for (const x of rows.filter((y) => !y.again && !y.kept && (y.status !== 'ready' || y.answer === 'new'))) {
      if (x.id && theirsOf(x) !== untouched.get(x)) { off(`${x.tab} row ${x.line} is ${x.status}, and the team's row was touched`, [theirsOf(x), x]); break; }
      if (x.status !== 'ready' && (!x.id || x.answer === 'new') && stored(x)) { off(`${x.tab} row ${x.line} is ${x.status}, and came in`, [stored(x), x]); break; }
    }
    if (booksOff(w)) { off(`${way}: the books`, booksOff(w)); break; }
    const after = await w.look(tabs, choices);
    const on = new Set(ready.map((x) => x.name));
    const now = checked(book, after, (x) => (on.has(x.name) && ['ready', 'twice'].includes(x.status) ? 'posted' : x.status));
    if (now) { off('the same file once more', now); break; }
    const twice = await w.ask({ mode: 'post', tabs, digest: after.digest, ...choices });
    if (twice.status !== 400 || twice.error !== 'No row is ready to post.') off('the same file posts something twice', twice);
  }
  // A comparison that finds nothing must be able to find something: the same
  // questions, asked of one workbook with one wrong figure in the answer or in
  // the books.
  const blind = [];
  if (!wrong) {
    w.close();
    w = await world({ rates: RATES, memory: REMEMBERED });
    let book, seen, n = BOOKS;
    do { book = madeUpBook(d, ++n, TEMPLATE); } while (book.rows.some((r) => r.team) || book.rows.filter((r) => r.status === 'ready' && r.costed).length < 3 || new Set(book.rows.map((r) => r.status)).size < 3);
    const { rows, tabs, ...choices } = book;
    seen = await w.look(tabs, choices);
    const first = rows.find((r) => r.status === 'ready' && r.costed);
    const shown = (x) => x.tabs.find((t) => t.tab === first.tab).rows[first.line - 2];
    if (checked(book, seen)) blind.push(['the answer as it is', checked(book, seen)]);
    for (const [what, change] of [['a paisa more', (x) => { shown(x).selling.amountPkr += 0.01; }], ['a cost of another row', (x) => { shown(x).cost.amountPkr += 1; }], ['another agent', (x) => { shown(x).agentId = 'AG1'; }], ['another vendor', (x) => { shown(x).vendorId = 'V1'; }],
      ['ready, and it is held', (x) => { shown(x).status = 'held'; }], ['a total of a paisa less', (x) => { x.totals.sellingPkr = cents(x.totals.sellingPkr - 0.01); }], ['a bill too many', (x) => { x.totals.bills++; }], ['an invoice too few', (x) => { x.totals.invoices--; }], ['one left out too many', (x) => { x.totals.left.error++; }]]) {
      const x = clone(seen);
      change(x);
      if (!checked(book, x)) blind.push(what);
    }
    const r = await w.ask({ mode: 'post', tabs, digest: seen.digest, ...choices });
    if (r.status !== 200 || booksOff(w)) blind.push(['the books as they are', r.error, booksOff(w)]);
    const good = new Map(clone([...w.db.store])), row = stored(first), { invoice } = row.posting;
    const edit = (path, change) => { const x = w.get(path); change(x); w.put(path, x); };
    for (const [what, change] of [['the ledger a paisa short', () => edit(`finTxns/sale_${invoice}`, (t) => { t.amountPkr = cents(t.amountPkr - 0.01); })], ['a line for two units', () => edit(`invoices/${invoice}`, (i) => { i.items[0].qty += 1; })],
      ['a row at another amount', () => edit(`postingRows/${row.id}`, (x) => { x.fields.salePkr += 1; })], ['a bill at another cost', () => edit(`finTxns/${row.cost.bill}`, (t) => { t.amountPkr += 1; })], ['a bill of another vendor', () => edit(`finTxns/${row.cost.bill}`, (t) => { t.partyId = 'V1'; })],
      ['a sale of another agent', () => edit(`finTxns/sale_${invoice}`, (t) => { t.partyId = 'AG1'; })], ['a row on two invoices', () => { const i = w.inv(invoice); w.put('invoices/X-1', { ...i, number: 'X-1' }); w.put('finTxns/sale_X-1', { ...w.fin(`sale_${invoice}`) }); }],
      ['a bill nobody owes', () => w.put(`finTxns/${invoice}-COST-99`, { ...w.fin(row.cost.bill) })], ['a row that says it is posted and stands on no line', () => edit(`invoices/${invoice}`, (i) => { i.items.pop(); })], ['a reversed invoice whose bills still stand', () => edit(`invoices/${invoice}`, (i) => { i.status = 'cancelled'; })]]) {
      change();
      if (!booksOff(w)) blind.push(what);
      w.db.store.clear();
      for (const [k, v] of good) w.db.store.set(k, clone(v));
    }
  }
  if (w) w.close();
  check('the comparisons themselves notice a wrong figure: nine in the answer of a check, ten in the books', !blind.length, blind);
  check(`${BOOKS} workbooks of ${lines} rows: where every row stands and what it is worth is what a hand calculation says, what the check promised is what posts to the paisa, invoice = ledger = rows, bills = costs, and nothing posts twice`, !wrong, wrong);
  console.log(`        ${Object.entries(kinds).sort().map(([k, n]) => `${k} ${n}`).join('; ')}`);
  console.log(`        sold: ${Object.entries(sold).sort().map(([k, n]) => `${k} ${n}`).join('; ')}`);
  console.log(`        ${Object.entries(ways).map(([k, n]) => `${k} ${n}`).join('; ')}`);
  const often = Math.min(5, BOOKS / 40);
  check('and every kind of row, every way to charge and both currencies really were in them', wrong || (['ready', 'error', 'held', 'noAccount', 'twice', 'ready, team: imported', 'ready, team: allocated', 'ready, team: priced', 'ready, team: came back', 'ready, team: set aside', 'setAside, team: set aside', 'posted, team: posted',
    'held, team: posted', 'ready, team: posted', 'said: fill', 'said: id', 'said: new', 'nobody said']
    .every((k) => kinds[k] >= often) && ['SAR', 'PKR'].every((c) => ['perRoomNight', 'perPerson', 'perPersonStay', 'total', 'a traveller'].every((b) => sold[`${c} ${b}`] >= often)) && Object.keys(ways).length === 3), [kinds, sold, ways]);
}

console.log('\n15. the approved picture, for the console\'s tests too');
/** Does [work] at the moment [iso], with the same "random" letters every time. */
async function at(iso, work) {
  const [Real, random, now] = [globalThis.Date, Math.random, Date.parse(iso)];
  globalThis.Date = class extends Real {
    constructor(...a) { if (a.length) super(...a); else super(now); }
    static now() { return now; }
  };
  Math.random = () => 0.4215;
  try { return await work(); } finally { globalThis.Date = Real; Math.random = random; }
}
/** JSON with a line for each row, so that a change of it can be read. */
const laidOut = (v, pad = '') => {
  const flat = JSON.stringify(v);
  if (flat.length < 1500 || typeof v !== 'object') return flat;
  const inner = Object.entries(v).map(([k, x]) => `${pad} ${Array.isArray(v) ? '' : `${JSON.stringify(k)}: `}${laidOut(x, `${pad} `)}`).join(',\n');
  return Array.isArray(v) ? `[\n${inner}\n${pad}]` : `{\n${inner}\n${pad}}`;
};
{
  const now = await at('2026-12-22T08:15:00.000Z', async () => {
    const w = await world();
    for (const [id, name] of [['VN3', 'Test Vendor One'], ['VN9', 'Test Vendor Two']]) w.put(`parties/${id}`, { type: 'vendor', name, code: `VN-000${id.slice(2)}`, enabled: true });
    for (const id of ['V1', 'V2', 'CU7']) w.db.store.delete(`parties/${id}`);
    w.put('postingSettings/importMap', { agents: [{ key: 'sample tours', sheet: 'Sample Tours', id: 'AG7', name: 'Test Tours One', by: HOTEL_DESK, byName: 'Hotel Desk', at: '2026-12-22T06:40:00.000Z', ceo: false }],
      vendors: [['Sample Hotels Group', 'VN3', 'Test Vendor One'], ['Demo Visa Services', 'VN9', 'Test Vendor Two']].map(([sheet, id, name]) => ({ key: sheet.toLowerCase(), sheet, id, name, by: 'ceo@example.test', byName: 'CEO', at: '2026-12-20T08:00:00.000Z', ceo: true })) });
    const tabs = pictureTabs(TEMPLATE);
    const hotel = tabs.find((t) => t.name === 'Hotel');
    const [heads, ...stays] = hotel.table;
    // Guest Six came in by the desk this morning, for an account that is closed since; Guest Seven is posted.
    const basic = heads.slice(0, 9);
    w.put('parties/AGX', { type: 'agent', name: 'Demo Travels', code: 'AG-0044', enabled: true });
    const ids = await w.team('hotel', basic, [stays[5], stays[6]].map((l) => l.slice(0, 9)), HOTEL_DESK);
    await w.accounts('allocate', { ids: [ids['Test Guest Six']], agentId: 'AGX' });
    w.put('parties/AGX', { type: 'agent', name: 'Demo Travels', code: 'AG-0044', enabled: false });
    w.put('counters/invoices-20261222', { n: 2 });
    await w.accounts('post', { ids: [ids['Test Guest Seven']], agentId: 'AG7', rates: { [ids['Test Guest Seven']]: 289520 } });
    w.put('counters/invoices-20261222', { n: 10 });

    const settings = Object.fromEntries(TEMPLATE.map(({ name }) => [name, { currency: '', strictTotals: false, includeSetAside: false }]));
    const body = { source: 'full-detail-dec.xlsx', size: 43012, tabs, settings, agents: {}, vendors: {}, tabAgent: {}, tabVendor: {}, roeReasons: {} };
    const ask = async (extra) => { const r = await w.call(OWNER, '/admin/posting/full-import', { ...body, ...extra }); return { status: r.status, answer: r.body }; };
    const start = new Map(clone([...w.db.store]));
    const again = () => { w.db.store.clear(); for (const [k, v] of start) w.db.store.set(k, clone(v)); };
    const out = { about: 'What the server really answers to the made-up workbook of the approved picture (the CEO\'s Full detail import): the check, the refusal after the daily rate went from 77 to 78 between the check and the press, and the result of the press. '
      + 'Beside them "Import only", and a hotel tab with four rows at 78. Read by tool/rules/postingfullimport.test.mjs, which writes it with --write, and by the console\'s tests.',
    template: (await w.call(OWNER, '/admin/posting/full-import/template')).body, request: body };
    out.check = await ask({ mode: 'check' });
    const { digest } = out.check.answer;
    w.rate('SAR', 78);
    out.changed = await ask({ mode: 'post', digest });
    w.rate('SAR', 77);
    out.importOnly = await ask({ mode: 'import' });
    again();
    const four = clone(hotel);
    for (const n of [8, 9, 10, 11]) four.table[n][heads.indexOf('Selling ROE')] = '78';
    out.whyThisRate = await ask({ mode: 'check', tabs: [four] });
    again();
    out.result = await ask({ mode: 'post', digest });
    const off = booksOff(w);
    if (off) check('the books after it', false, off);
    w.close();
    return clone(out);
  });
  if (process.argv.includes('--write')) {
    writeFileSync(ANSWERS, `${laidOut(now)}\n`);
    console.log('  --    written: tool/rules/fixtures/full-import-answers.json');
  }
  const kept = JSON.parse(readFileSync(ANSWERS, 'utf8'));
  for (const k of Object.keys(now)) check(`${k}: as the file says`, fi.stable(kept[k]) === fi.stable(now[k]), `now ${JSON.stringify(now[k]).slice(0, 700)}`);
  check('and nothing else is in the file', same(Object.keys(kept).sort(), Object.keys(now).sort()));

  const { answer: seen } = kept.check, t = seen.totals;
  check('the totals of the picture: 28 rows, two invoices, 28 bills, PKR 3,219,240 and PKR 2,671,200', same([t.rows, t.invoices, t.bills, t.sellingPkr, t.costPkr], [28, 2, 28, 3219240, 2671200])
    && same(t.services.map((x) => [x.label, x.rows, x.sellingPkr, x.costPkr, x.sellingFx, x.costFx]), [['Hotel', 8, 2319240, 1971200, [{ currency: 'SAR', amount: 30120, roe: 77 }], [{ currency: 'SAR', amount: 25600, roe: 77 }]], ['Visa', 20, 900000, 700000, [], []]])
    && same(t.agents.map((a) => [a.id, a.name, a.rows, a.invoices, a.bills]), [['AG7', 'Test Tours One', 28, 2, 28]]) && same(t.vendors.map((v) => [v.id, v.rows, v.costPkr]), [['VN3', 8, 1971200], ['VN9', 20, 700000]])
    && same(t.left, { rows: 14, error: 1, held: 0, noAccount: 12, setAside: 0, posted: 1, twice: 0 }), t);
  check('its file card and its accounts', same(seen.file.read, [{ tab: 'Hotel', service: 'hotel', rows: 12 }, { tab: 'Visa', service: 'visa', rows: 30 }]) && same(seen.file.skipped.map((x) => x.tab), ['Ticket', 'Transport', 'Umrah & Hajj', 'Tour']) && !seen.file.unread.length
    && same(seen.file.notes, [{ tab: 'Hotel', text: 'Basis "room/night" read as Per room per night.' }]) && same(seen.agents.map((a) => [a.sheet, a.id, a.code, a.how, a.by, a.at, a.rows, a.tabs]), [['Sample Tours', 'AG7', 'AG-0007', 'remembered', 'Hotel Desk', '2026-12-22', 29, ['Hotel', 'Visa']], ['Demo Travels', '', '', '', '', '', 12, ['Hotel', 'Visa']]])
    && same(seen.vendors.map((a) => [a.sheet, a.name, a.code, a.by]), [['Sample Hotels Group', 'Test Vendor One', 'VN-0003', 'CEO'], ['Demo Visa Services', 'Test Vendor Two', 'VN-0009', 'CEO']]), [seen.file, seen.agents, seen.vendors]);
  const rows = Object.fromEntries(seen.tabs.find((x) => x.tab === 'Hotel').rows.map((r) => [r.fields.name.replace('Test Guest ', ''), r]));
  check('one row of each kind, in the words of the design', rows.One.selling.words === 'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520' && same(rows.Two.notes, ['Priced at the sheet\'s total SAR 3,800 (the working gives SAR 3,760)']) && same(rows.Three.notes, ['Basis "room/night" read as Per room per night.'])
    && rows.Four.status === 'noAccount' && same(rows.Five.why, ['There is no USD to PKR rate for 2026-12-22. Add it in Daily ROE Management, or enter an approved rate for this transaction.']) && rows.Six.completes === 'Completes a row imported on 22 Dec by Hotel Desk; allocated there to Demo Travels.'
    && same(rows.Seven.why, ['Already imported and posted (MF-INV-20261222-0003).']), rows.Six);
  const r = kept.result.answer;
  check('the result: the two invoices of the picture', same(r.postings.map((p) => [p.invoice, p.label, p.rows, p.totalPkr, p.bills, p.costPkr]), [['MF-INV-20261222-0011', 'Hotel', 8, 2319240, 8, 1971200], ['MF-INV-20261222-0012', 'Visa', 20, 900000, 20, 700000]]) && r.left.length === 14 && !r.failed.length, r.postings);
  check('the refusal, with the fresh check at 78', kept.changed.status === 409 && kept.changed.answer.error === 'Something changed since the check. Look again.' && kept.changed.answer.check.totals.sellingPkr === 900000 + 30120 * 78 && kept.changed.answer.check.digest !== seen.digest, kept.changed.answer.check.totals);
  check('four rows at 78 wait for one reason', same(kept.whyThisRate.answer.reasons, [{ key: 'SAR|78', currency: 'SAR', roe: '78', daily: '77', reason: '', rows: 4 }]) && kept.whyThisRate.answer.totals.left.held === 4, kept.whyThisRate.answer.reasons);
  // The file is read by anyone: nobody in it is real, and no login is in it.
  const text = readFileSync(ANSWERS, 'utf8');
  const people = kept.request.tabs.flatMap(({ table }) => table.slice(1).flatMap((l) => l.map((c, i) => [table[0][i], c]))).filter(([h, c]) => c && /passport number|(passenger|guest|pilgrim|traveller) name/i.test(h));
  check('every traveller and passport in it is made up, and no login stands in it', people.length > 70 && people.every(([h, c]) => (/passport/i.test(h) ? /^(ZZ\d{7}|AB1234567)$/ : /^(Test (Guest|Visitor) \w+|Muhammad Ali \(example\))$/).test(c)) && !text.includes('@'), people.filter(([h, c]) => !/^(ZZ|AB|Test|Muh)/.test(c)).slice(0, 4));
}

check('in no transaction of this rig was anything read after a write, or more than 500 written', !broken.length, broken);

console.log(`\npostingfullimport: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
