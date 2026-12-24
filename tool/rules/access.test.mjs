/**
 * functions/access.js: which option a staff record gives.
 *
 * The table of the build brief (3b) stands in fixtures/access-holds.json,
 * every row against every option, and the console's own test reads the
 * same file. Here also: several departments, the old keys against the
 * console's default table, the cost switches, and the words of a refusal.
 *
 *   node tool/rules/access.test.mjs
 */
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const access = require('../../functions/access.js');
const table = JSON.parse(readFileSync(new URL('./fixtures/access-holds.json', import.meta.url), 'utf8'));

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; return; }
  fail++;
  console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`);
};
const section = (name, run) => { const [p, f] = [pass, fail]; run(); console.log(`  ${fail === f ? 'ok   ' : 'FAIL '} ${name} (${pass - p} of ${pass - p + fail - f})`); };
const S = (department, perms = {}, more = {}) => ({ department, role: 'staff', enabled: true, permsConfigured: true,
  perms: Object.fromEntries(perms.length === undefined ? Object.entries(perms) : perms.map((p) => [p, true])), ...more });
const { holds, OPTIONS, departmentsOf, worksIn, isAccounts } = access;
const NEW = Object.values(table.codes);

console.log('\n1. the table of 3b, every row and every option');
section(`${table.rows.length} records x ${NEW.length} options`, () => {
  for (const r of table.rows) {
    const want = new Set(r.gives.split(' ').filter(Boolean).map((c) => table.codes[c]));
    for (const id of NEW) {
      const got = holds(r.staff, id, { owner: r.owner === true });
      check(`${r.who}: ${id}`, got === want.has(id), `expected ${want.has(id)}, got ${got}`);
    }
  }
});
section('on a record saved by the module each option gives itself and nothing else', () => {
  for (const d of ['sales', 'hr', 'operations']) {
    for (const id of NEW) {
      const staff = S(d, ['access.v2', id]);
      const got = NEW.filter((x) => holds(staff, x));
      check(`${d}, only ${id}`, got.length === 1 && got[0] === id, got.join(' '));
    }
  }
});
section('the new options of the list are the ones of the table', () => {
  const fresh = OPTIONS.filter((o) => o.isNew).map((o) => o.id).sort();
  check('the same ids', JSON.stringify(fresh) === JSON.stringify([...NEW].sort()), fresh.join(' '));
  for (const id of NEW) check(`isNew(${id})`, access.isNew(id) === true);
  for (const id of ['invoices.view', 'accounts.desk', 'access.v2', 'dept.sales', '', 'statements']) check(`${id} is not new`, access.isNew(id) === false);
});

console.log('\n2. several departments');
section('departmentsOf and worksIn', () => {
  const eq = (staff, want, name) => check(name, JSON.stringify(departmentsOf(staff)) === JSON.stringify(want), JSON.stringify(departmentsOf(staff)));
  eq(null, [], 'nobody');
  eq({}, [], 'no department');
  eq(S('sales', ['crm.view']), ['sales'], 'one department');
  eq(S('hotels', {}), ['hotels'], 'one department, empty list');
  eq(S('sales', ['access.v2', 'dept.operations', 'dept.visas']), ['sales', 'operations', 'visas'], 'the main one first, then the ticked ones');
  eq(S('visas', ['access.v2', 'dept.visas', 'dept.sales']), ['visas', 'sales'], 'the main one is not counted twice');
  eq(S('sales', { 'access.v2': true, 'dept.hotels': false, 'dept.tours': 'yes' }), ['sales'], 'only a real yes counts');
  eq(S('sales', ['dept.operations']), ['sales'], 'without the mark only the main one');
  eq(S('sales', ['access.v2', 'dept.super', 'dept.superAdmin', 'dept.accounts', 'dept.nowhere']), ['sales'], 'Accounts, the owner and unknown names never come in through dept');
  eq(S('sales', ['access.v2', 'accounts.desk', 'dept.hotels']), ['sales', 'hotels', 'accounts'], 'the Accounts desk is the further department Accounts');
  eq(S('sales', ['accounts.desk']), ['sales', 'accounts'], 'and it was so before the mark');
  eq(S('accounts', ['accounts.desk']), ['accounts'], 'Accounts once');
  const two = S('sales', ['access.v2', 'dept.operations']);
  check('works in the first', worksIn(two, 'sales'));
  check('works in the second', worksIn(two, 'operations'));
  check('not in a third', !worksIn(two, 'hotels'));
  check('an empty name is nobody\'s department', !worksIn({ enabled: true, perms: {} }, ''));
  check('any of several', access.worksInAny(two, ['hotels', 'operations']) && !access.worksInAny(two, ['hotels', 'visas']));
  check('only in these', access.worksOnlyIn(S('visas', []), ['visas', 'hotels']) && !access.worksOnlyIn(two, ['operations']) && !access.worksOnlyIn({ perms: {} }, ['visas']));
});
section('the service sheets of a login', () => {
  const eq = (staff, want, name) => check(name, access.servicesOf(staff).join(' ') === want, access.servicesOf(staff).join(' '));
  const all = 'visa ticket hotel transport umrah tour';
  eq(S('hotels', ['bookings.view']), 'hotel', 'a desk its own');
  eq(S('hotels', ['access.v2', 'dept.visas']), 'visa hotel', 'two desks both');
  eq(S('hotels', ['access.v2', 'dept.sales']), all, 'a desk and Sales: all');
  eq(S('sales', []), all, 'Sales all');
  eq(S('groupTickets', []), all, 'Group Tickets has no sheet of its own: all');
  eq(S('hotels', {}, { role: 'systemAdmin' }), all, 'the Admin (Manager) all');
  eq(S('hotels', ['accounts.desk']), all, 'the Accounts desk all');
  // A department that has no sheet and would not import by itself adds nothing.
  for (const [a, b, want] of [['ticketing', 'groupTickets', 'ticket'], ['visas', 'hr', 'visa'], ['hotels', 'digitalMarketing', 'hotel'], ['umrah', 'hr', 'umrah'], ['tours', 'groupTickets', 'tour'], ['transport', 'hr', 'transport'], ['groupTickets', 'hr', all]]) {
    eq(S(a, ['access.v2', `dept.${b}`]), want, `${a} and ${b}`);
    eq(S(b, ['access.v2', `dept.${a}`]), want, `${b} and ${a}`);
  }
  eq(S('visas', ['access.v2', 'dept.groupTickets', 'dept.hotels', 'dept.hr']), 'visa hotel', 'four departments, two sheets');
  for (const d of ['sales', 'operations']) for (const x of ['visas', 'transport', 'groupTickets', 'hr']) eq(S(x, ['access.v2', `dept.${d}`]), all, `${x} and ${d}: all`);
});
section('the sheets behind the traveller register', () => {
  const eq = (depts, want) => check(depts.join(' and '), (access.deskServices(depts, 'bookings.view') || ['all']).join(' ') === want, String(access.deskServices(depts, 'bookings.view')));
  eq(['visas'], 'visa'); eq(['visas', 'hr'], 'visa'); eq(['digitalMarketing', 'ticketing'], 'ticket');
  // Group Tickets sees bookings by itself and has no sheet: it reads them all, alone or beside a desk.
  eq(['groupTickets'], 'all'); eq(['ticketing', 'groupTickets'], 'all'); eq(['hr'], 'all'); eq(['sales', 'visas'], 'all'); eq(['visas', 'accounts'], 'all'); eq([], 'all');
});
section('what the departments of a login give on one quotation', () => {
  /** sells, total, confirms: on an own quotation and on a colleague's. */
  const eq = (depts, invoices, own, colleague, name = '') => {
    const on = (mine) => { const r = access.onQuotation(depts, { own: mine, invoices }); return ['sells', 'total', 'confirms'].filter((k) => r[k]).join(' '); };
    check(`${depts.join(' + ') || 'no department'}${name}: his own`, on(true) === own, `expected ${own} · got ${on(true)}`);
    check(`${depts.join(' + ') || 'no department'}${name}: a colleague's`, on(false) === colleague, `expected ${colleague} · got ${on(false)}`);
  };
  const all = 'sells total confirms';
  // One department, as it always was.
  eq(['sales'], true, all, ''); eq([], false, all, 'confirms');
  eq(['operations'], false, '', ''); eq(['operations'], true, 'total', 'total', ', invoices by hand');
  eq(['visas'], true, 'total confirms', 'total confirms'); eq(['visas'], false, 'confirms', 'confirms', ' without invoices');
  eq(['transport'], false, 'confirms', 'confirms'); eq(['hr'], false, all, '');
  // HR and the Website lend nothing to a desk.
  for (const x of ['hr', 'digitalMarketing']) { eq(['operations', x], false, '', ''); eq([x, 'visas'], true, 'total confirms', 'total confirms'); }
  // Sales sells its own; a colleague's opens as the desk opens it.
  for (const d of ['operations', 'transport']) { eq(['sales', d], true, all, ''); eq([d, 'sales'], true, all, ''); }
  eq(['sales', 'hotels'], true, all, 'total confirms'); eq(['umrah', 'sales', 'operations'], true, all, 'total confirms');
  // Given by hand, where none of the departments has it by itself: it counts in all but Operations.
  eq(['operations', 'transport'], true, 'total confirms', 'total confirms', ', invoices by hand');
});
section('isAccounts', () => {
  check('the department', isAccounts(S('accounts', [])));
  check('the desk by name', isAccounts(S('sales', ['accounts.desk'])));
  check('not a tick of the ledger alone', !isAccounts(S('sales', ['accounts.view', 'accounts.post'])));
  check('not a Manager', !isAccounts(S('sales', [], { role: 'systemAdmin' })));
  check('not dept.accounts', !isAccounts(S('sales', ['access.v2', 'dept.accounts'])));
  check('nobody', !isAccounts(null) && !isAccounts(undefined) && !isAccounts({}));
});
section('a further department brings its records, not its options: those are ticked by name', () => {
  const s = S('hr', ['access.v2', 'dept.sales']);
  check('no statements', !holds(s, 'statements.agent') && !holds(s, 'posting.names'));
});

console.log('\n3. the old keys');
const dart = readFileSync(new URL('../../lib/data/models/permissions.dart', import.meta.url), 'utf8');
const defaults = {};
{
  const body = dart.slice(dart.indexOf('const kDepartmentDefaults ='));
  const text = body.slice(0, body.indexOf('\n};')).replace(/\/\/.*$/gm, '');
  for (const m of text.matchAll(/Department\.(\w+):\s*(?:<String>)?\[([^\]]*)\]/g)) defaults[m[1]] = [...m[2].matchAll(/'([^']+)'/g)].map((x) => x[1]);
}
const old = OPTIONS.filter((o) => !o.isNew && !o.cost);
section('the usual of a department is the console\'s own default table', () => {
  check('the table was read', Object.keys(defaults).length >= 11 && (defaults.sales || []).includes('invoices.view'), Object.keys(defaults).join(' '));
  for (const o of old) {
    if (o.id === 'accounts.desk') continue; // belongs to the department itself
    const want = Object.keys(defaults).filter((d) => o.keys.every((k) => defaults[d].includes(k))).sort();
    check(o.id, JSON.stringify([...o.usual].sort()) === JSON.stringify(want), `list ${o.usual.join(' ')} · console ${want.join(' ')}`);
  }
});
section('by name, by role and by an empty list', () => {
  for (const o of old) {
    const d = o.usual.includes('hr') ? 'transport' : 'hr'; // a department that does not have it
    check(`${o.id} by name`, holds(S(d, o.keys), o.id));
    check(`${o.id} not from another tick`, !holds(S(d, ['some.thing']), o.id));
    check(`${o.id} from the usual when the list is empty`, o.usual.filter((x) => x !== 'accounts').every((x) => holds(S(x, {}), o.id)));
    check(`${o.id} not from a list that lacks it`, o.usual.filter((x) => x !== 'accounts').every((x) => !holds(S(x, ['some.thing']), o.id)));
    check(`${o.id} never switched off or not loaded`, !holds(S(d, o.keys, { enabled: false }), o.id) && !holds(null, o.id));
    check(`${o.id}: the CEO`, holds(null, o.id, { owner: true }));
    const ceoOnly = ['accounts.costing', 'accounts.reports', 'accounts.desk', 'accounts.profit'].includes(o.id);
    check(`${o.id}: the Admin (Manager)`, holds(S('sales', {}, { role: 'systemAdmin' }), o.id) === !ceoOnly);
    check(`${o.id}: the Admin (Manager) by name`, holds(S('sales', o.keys, { role: 'systemAdmin' }), o.id));
  }
  check('the desk belongs to the department', holds(S('accounts', ['accounts.view']), 'accounts.desk') && !holds(S('sales', {}), 'accounts.desk'));
  check('profit is nobody\'s by department', !holds(S('accounts', {}), 'accounts.profit') && !holds(S('accounts', {}, { role: 'systemAdmin' }), 'accounts.profit'));
  check('an unknown option is not given', !holds(S('sales', ['nothing.known']), 'nothing.known') && !holds(S('sales', {}, { role: 'systemAdmin' }), 'nothing.known'));
});
section('purchase costs follow the CEO\'s own switches', () => {
  const costs = OPTIONS.filter((o) => o.cost).map((o) => o.id);
  check('five of them', JSON.stringify(costs) === JSON.stringify(['costs.add', 'costs.view', 'costs.edit', 'costs.approve', 'costs.post']), costs.join(' '));
  const given = (staff, o) => costs.filter((c) => holds(staff, c, o)).map((c) => c.split('.')[1]).join(' ');
  check('nobody by role or department', given(S('sales', {})) === '' && given(S('sales', {}, { role: 'systemAdmin' })) === '' && given(S('hotels', ['bookings.update'])) === '');
  check('one by one', given(S('sales', ['crm.view'], { costAccess: { custom: true, add: true, view: true } })) === 'add view');
  check('Accounts all', given(S('accounts', {})) === 'add view edit approve post' && given(S('sales', ['accounts.desk'])) === 'add view edit approve post');
  check('the costing tick all', given(S('sales', ['accounts.costing'])) === 'add view edit approve post');
  check('switched by hand: only what is on, Accounts too', given(S('accounts', {}, { costAccess: { custom: true, view: true } })) === 'view');
  check('switched off login: none', given(S('accounts', {}, { enabled: false })) === '');
  check('the CEO all', given(null, { owner: true }) === 'add view edit approve post');
});

console.log('\n4. the list itself');
section('every option can be shown to a person', () => {
  const ids = OPTIONS.map((o) => o.id);
  check('no id twice', new Set(ids).size === ids.length);
  const groups = new Set(access.GROUPS.map((g) => g.id));
  for (const o of OPTIONS) {
    check(`${o.id}: a group of the list`, groups.has(o.department), o.department);
    check(`${o.id}: plain words`, /^[A-Z]/.test(o.words) && o.words.length <= 70 && !/[a-z]\.[a-z]/.test(o.words) && !o.words.includes('\u2192'), o.words);
    check(`${o.id}: keys`, Array.isArray(o.keys) && o.keys.length > 0);
    check(`${o.id}: sensitive said`, typeof o.sensitive === 'boolean');
    check(`${o.id}: usual names departments`, o.usual.every((d) => d === '*' || access.DEPARTMENTS.some((x) => x.id === d)), o.usual.join(' '));
    check(`${o.id}: fallback is a list`, Array.isArray(o.fallback));
    check(`${o.id}: frozen`, Object.isFrozen(o));
  }
  check('the words are not used twice', new Set(OPTIONS.map((o) => o.words)).size === OPTIONS.length);
});
section('the keys a tick writes', () => {
  const adds = OPTIONS.find((o) => o.id === 'bookings.vendor');
  check('"Add a new vendor\'s name" writes the old key the server asks', !!adds && JSON.stringify(adds.keys) === '["procurement.vendors"]' && !access.KEPT_KEYS.includes('procurement.vendors'));
  check('and is not asked under its own name', !holds(S('sales', ['bookings.vendor']), 'bookings.vendor') && holds(S('sales', ['access.v2', 'procurement.vendors']), 'bookings.vendor'));
  check('no key of an option is carried over as unknown', OPTIONS.every((o) => o.keys.every((k) => !access.KEPT_KEYS.includes(k))));
  check('one name on both sides: "Post an invoice"', access.refusal('invoices.create') === 'Your login does not have "Post an invoice". The CEO can give it in User Management.', access.refusal('invoices.create'));
});
section('departments are the console\'s', () => {
  const cms = readFileSync(new URL('../../lib/data/models/cms_models.dart', import.meta.url), 'utf8');
  const en = cms.slice(cms.indexOf('enum Department {'), cms.indexOf('const Department(this.id'));
  const want = [...en.matchAll(/^\s*\w+\('([^']+)', '([^']+)'\)/gm)].map((m) => [m[1], m[2]]).filter(([id]) => id !== 'super');
  const got = access.DEPARTMENTS.map((d) => [d.id, d.label]);
  check('ids and labels', JSON.stringify([...got].sort()) === JSON.stringify([...want].sort()), JSON.stringify(got));
});
section('what a refusal says', () => {
  const one = access.refusal('statements.agent');
  check('one option', one === 'Your login does not have "Agent statements". The CEO can give it in User Management.', one);
  const two = access.refusal(['statements.agent', 'statements.customer']);
  check('one of two', two === 'Your login does not have "Agent statements" or "Customer statements". The CEO can give it in User Management.', two);
  const long = access.refusal('receipts.submit');
  check('without the part in brackets', long.startsWith('Your login does not have "Receive a payment". '), long);
  for (const id of NEW) check(`${id}: no key in the words`, !access.refusal(id).includes(id));
});
section('the owner\'s logins are not in this file', () => {
  const src = readFileSync(new URL('../../functions/access.js', import.meta.url), 'utf8');
  check('no address at all', !/[\w.]+@[\w.]+/.test(src));
  check('and nothing is read from the network or the database', !/require\(/.test(src));
});

console.log(`\naccess: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
