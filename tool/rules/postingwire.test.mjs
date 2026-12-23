/**
 * What the console really says to the server, put to the server's real routes
 * (22 December: the new import and the new prices were built on both sides at
 * once, each tested against a made-up other).
 *
 * fixtures/posting-wire.json is a conversation of three made-up days, step by
 * step: every request of the console's own windows and api classes, and what
 * the server answered.
 *
 *   clerks  a hotel sheet whose agent nobody knows, the account chosen; five
 *           stays priced in riyals per room and night, one in rupees, one
 *           held; posted; the invoice opened and saved unchanged; a posted
 *           stay corrected; the posting reversed, and posted again at another
 *           rate of exchange and without one of its vendors; the held one
 *           given its rooms with the pencil, and posted
 *   ceo     the workbook of the approved picture: checked, an account chosen,
 *           refused because the rate of the day has moved, and posted
 *   again   visas that come a second time, each asked about once and answered:
 *           a fuller sheet of one that waits, a passport number typed with the
 *           pencil and one with Edit that make a row somebody else's booking,
 *           a traveller whose name is on another invoice already, and the
 *           CEO's file with two that are posted without a day of travel
 *
 * This rig says the console's half to the server and holds every answer, and
 * the books at the end, against the file. test/posting_wire_test.dart holds
 * the console to the same file, test/posting_wire_again_test.dart to the third
 * day. So a name that one side changes alone turns one of the two red.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingwire.test.mjs
 *   … --write         the server answers otherwise on purpose: writes its
 *                     answers anew; then run the console's test
 *   … --record 8123   the console says something else on purpose: listens on
 *                     that port and writes both halves anew while
 *                     flutter test --dart-define=POSTING_WIRE=8123 \
 *                       test/posting_wire_test.dart
 *                     runs beside it (or the test of the third day: only the
 *                     days it plays are written)
 *
 * Every name, hotel, passport and amount is made up, and the CEO is
 * ceo@example.test in it.
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { CEO, HOTEL_DESK, serveWire, wireWorld } from './posting-wire.mjs';

const FILE = new URL('./fixtures/posting-wire.json', import.meta.url);
const ABOUT = 'What the console and the server said to each other on three made-up days, step by step. Written by tool/rules/postingwire.test.mjs, which says how; read by it and by test/posting_wire_test.dart. What was said before to the letter stands once: { "sameAs": "16/answer/rows/0" } is that part of step 16.';

// ── The file ───────────────────────────────────────────────────────────

const text = (v) => JSON.stringify(v);
const each = (v, f) => (Array.isArray(v) ? v.map(f) : Object.fromEntries(Object.entries(v).map(([k, x]) => [k, f(x, k)])));
/** [steps] with every long part of them written once, where it was said first. */
function folded(steps) {
  const first = new Map();
  const fold = (v, path) => {
    if (!v || typeof v !== 'object') return v;
    const said = text(v);
    if (said.length > 120) {
      if (first.has(said)) return { sameAs: first.get(said) };
      first.set(said, path);
    }
    return each(v, (x, k) => fold(x, `${path}/${k}`));
  };
  return steps.map((s, n) => fold(s, `${n}`));
}
const whole = (steps) => {
  const open = (v) => (!v || typeof v !== 'object' ? v
    : v.sameAs ? open(v.sameAs.split('/').reduce((x, k) => x[k], steps)) : each(v, open));
  return steps.map(open);
};
const written = (acts) => `{\n  "about": ${text(ABOUT)},\n  "acts": {\n${Object.entries(acts).map(([name, steps]) =>
  `    ${text(name)}: [\n${folded(steps).map((s) => `      ${text(s)}`).join(',\n')}\n    ]`).join(',\n')}\n  }\n}\n`;
const stands = () => {
  try { return JSON.parse(readFileSync(FILE, 'utf8')).acts; } catch { return {}; }
};
const read = () => Object.fromEntries(Object.entries(stands()).map(([name, steps]) => [name, whole(steps)]));

const at = process.argv.indexOf('--record');
if (at > 0) {
  const port = Number(process.argv[at + 1]);
  await serveWire(port, { keep: (name, steps) => {
    writeFileSync(FILE, written({ ...read(), [name]: steps }));
    console.log(`${name}: ${steps.length} steps written down`);
  } });
  console.log(`listening on ${port}`);
  await new Promise(() => {});
}

// ── Saying it again ────────────────────────────────────────────────────

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail === '' ? '' : `\n        ${(typeof detail === 'string' ? detail : text(detail)).slice(0, 1600)}`}`); fail++; }
};
const sorted = (v) => JSON.stringify(v, (_, x) => (x && typeof x === 'object' && !Array.isArray(x)
  ? Object.fromEntries(Object.entries(x).sort(([a], [b]) => (a < b ? -1 : 1))) : x));
const same = (a, b) => sorted(a) === sorted(b);
/** Where [a] and [b] part, as "rows.0.pricing.words: … / …". */
function apart(a, b, path = '') {
  if (same(a, b)) return '';
  const deep = (x) => x && typeof x === 'object';
  if (!deep(a) || !deep(b) || Array.isArray(a) !== Array.isArray(b)) return `${path}: now ${text(a)}, in the file ${text(b)}`;
  for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) {
    const why = apart(a[k], b[k], path ? `${path}.${k}` : k);
    if (why) return why;
  }
  return '';
}
const label = (s) => (s.put ? `${s.put} is changed beside it` : s.read ? `${s.read} as it stands` : `${s.as.split('@')[0]}: ${s.post || s.get}`);

const acts = read();
const now = {};
const worlds = {};
for (const [name, steps] of Object.entries(acts)) {
  console.log(`\n${name}`);
  const w = worlds[name] = await wireWorld(name);
  now[name] = [];
  for (const [n, s] of steps.entries()) {
    let said;
    if (s.put) {
      w.put(s.put, s.data);
      said = s;
    } else if (s.read) said = { read: s.read, doc: w.read(s.read) };
    else said = { ...s, ...await w.ask(s.as, s.get || s.post, s.body) };
    now[name].push(said);
    check(`${n}. ${label(s)}`, same(said, s), apart(said, s));
  }
}
if (process.argv.includes('--write')) {
  writeFileSync(FILE, written(now));
  console.log('\nthe answers are written down anew');
  process.exit(0);
}

// ── The books at the end ───────────────────────────────────────────────

const docs = (w, col) => [...w.db.store].filter(([k]) => k.startsWith(`${col}/`)).map(([k, v]) => ({ id: k.slice(col.length + 1), ...v }));
const cents = (n) => Math.round(n * 100) / 100;
const sum = (list) => cents(list.reduce((a, n) => a + n, 0));
const total = (inv) => sum(inv.items.map((i) => i.qty * i.unitPkr));
/**
 * What does not agree between the invoices, the ledger, the rows and the bills of [w]; "" when all does. [typed]: the
 * invoices somebody wrote in the editor. Their sale entry comes from a route that is no part of this.
 */
function off(w, typed = []) {
  const fin = docs(w, 'finTxns'), rows = docs(w, 'postingRows');
  for (const inv of docs(w, 'invoices').filter((i) => !typed.includes(i.number))) {
    const sale = fin.find((t) => t.id === `sale_${inv.number}`) || {};
    const mine = rows.filter((r) => (r.posting || {}).invoice === inv.number);
    const bills = fin.filter((t) => t.voucher === 'bill' && t.invoiceId === inv.number && !t.voided);
    if (inv.status === 'cancelled') {
      if (mine.length || bills.length || !sale.voided) return `${inv.number} is reversed, and something of it stands`;
      continue;
    }
    if (sale.voided || sale.amountPkr !== total(inv) || sale.partyId !== inv.agentId) return `${inv.number} is ${total(inv)}, its entry ${sale.amountPkr}`;
    if (sum(mine.map((r) => r.posting.amountPkr)) !== total(inv)) return `${inv.number} is ${total(inv)}, its rows ${sum(mine.map((r) => r.posting.amountPkr))}`;
    if (sum(bills.map((b) => b.amountPkr)) !== sum(mine.map((r) => (r.cost || {}).costPkr || 0))) return `the bills of ${inv.number} are ${sum(bills.map((b) => b.amountPkr))}`;
  }
  return '';
}
/** Every invoice that stands: whose it is, how many lines, its total, and the vendor's bills. */
const books = (w) => docs(w, 'invoices').filter((i) => i.status !== 'cancelled').sort((a, b) => (a.number < b.number ? -1 : 1)).map((inv) => {
  const bills = docs(w, 'finTxns').filter((t) => t.voucher === 'bill' && t.invoiceId === inv.number && !t.voided);
  return [inv.number.slice(-4), inv.customerName, inv.items.length, total(inv), bills.length, sum(bills.map((b) => b.amountPkr))];
});
const memory = (w, of) => ((w.get('postingSettings/importMap') || {})[of] || []).map((x) => [x.key, x.id, x.ceo === true]);

console.log('\nthe books, worked out by hand');
{
  const w = worlds.clerks;
  check('clerks: invoice, ledger, row and bill are one figure', !off(w), off(w));
  // SAR 470 at 77 is 36,190 and at 77.5 is 36,425; SAR 400 at 77 is 30,800.
  const sale = 12 * 36425 + 6 * 36425 + 12 * 36190 + 4 * 36190 + 6 * 36190 + 150000;
  const cost = (12 + 12 + 4 + 8) * 30800;
  check('clerks: three invoices stand, and the vendor taken off is not billed', same(books(w), [['0002', 'Test Agent Two', 1, 8 * 36190, 1, 8 * 30800],
    ['0003', 'Test Agent One', 6, sale, 4, cost], ['0004', 'Test Agent One', 1, 8 * 36190, 0, 0]]) && sale === 1601830 && cost === 1108800, books(w));
  check('clerks: the changed rate of exchange is on record, with its reason', same(docs(w, 'fxOverrides').map((x) => [x.currency, x.autoRate, x.appliedRate, x.reason, x.document]),
    [['SAR', '77', '77.5', 'Agreed with the agent', 'MF-INV-20261222-0003']]), docs(w, 'fxOverrides'));
  check('clerks: the account chosen for "Demo Travels" is remembered', same(memory(w, 'agents'), [['demo travels', 'AG1', false]]), memory(w, 'agents'));
}
{
  const w = worlds.ceo;
  check('ceo: invoice, ledger, row and bill are one figure', !off(w), off(w));
  // At 78, for the rate of the day moved under the first press; eight room nights a stay, and one priced at the sheet's SAR 3,800.
  const stay = 8 * 470 * 78, bed = 8 * 400 * 78;
  check('ceo: four invoices at the new rate, beside the one the team had posted', same(books(w), [['0001', 'Test Tours One', 1, 289520, 0, 0], ['0002', 'Test Tours One', 8, 7 * stay + 3800 * 78, 8, 8 * bed],
    ['0003', 'Test Travels Two', 2, 2 * stay, 2, 2 * bed], ['0004', 'Test Tours One', 20, 900000, 20, 700000], ['0005', 'Test Travels Two', 10, 450000, 10, 350000]]), books(w));
  check('ceo: his choice for "Demo Travels" is remembered as his', memory(w, 'agents').some((m) => same(m, ['demo travels', 'AG9', true])), memory(w, 'agents'));
}

{
  const w = worlds.again;
  const typed = ['MF-INV-20261222-0901', 'MF-INV-20261222-0902'];
  check('again: invoice, ledger, row and bill are one figure', !off(w, typed), off(w, typed));
  // Two, Four and Five at 45,000, One at 46,000; then Five a second time at 47,000 and Seven at 48,000. Three is billed
  // by the sales people, the one of his name to a customer. Six was never priced.
  check('again: five invoices, and nobody is billed twice for one booking', same(books(w), [['0001', 'Test Agent One', 3, 135000, 1, 35000],
    ['0002', 'Test Agent One', 1, 46000, 0, 0], ['0003', 'Test Agent One', 2, 95000, 0, 0], ['0901', 'Test Customer', 1, 44000, 0, 0], ['0902', 'Test Agent Two', 1, 45500, 0, 0]]), books(w));
  const rows = docs(w, 'postingRows').map((r) => [r.fields.name.split(' ').pop(), r.fields.passportNumber.slice(-1), r.posting ? r.posting.invoice.slice(-4) : '',
    r.fields.travelDate, r.fields.returnDate, (r.history || []).map((h) => h.byName).join()].join(' ')).sort();
  check('again: eight rows, each with the days and the answer that was given of it', same(rows, ['Five 5 0001   ', 'Five 5 0003 2027-01-10 2027-01-24 CEO', 'Four 4 0001   CEO',
    'One 1 0002 2027-01-10 2027-01-25 Test Visa Desk', 'Seven 7 0003 2027-01-10 2027-01-24 ', 'Six 1  2027-01-10 2027-01-24 Test Visa Desk',
    'Three 3 0902 2027-01-10 2027-01-24 Test Sales', 'Two 3 0001 2027-01-10 2027-01-24 Test Accounts']), rows);
}

// The file is read by anyone: nobody in it is real, and no login but ours is in it.
{
  const file = readFileSync(FILE, 'utf8');
  const { SUPER_ADMINS } = createRequire(import.meta.url)('../../functions/staff-scope.js');
  check('no address in the file but the made-up ones', [...file.matchAll(/[\w.+-]+@[\w.-]+/g)].every((m) => m[0].endsWith('@example.test')) && !SUPER_ADMINS.some((a) => file.includes(a)) && file.includes(CEO) && file.includes(HOTEL_DESK));
  check('and no part of an answer stands in it twice', file === written(acts));
}

console.log(`\npostingwire: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
