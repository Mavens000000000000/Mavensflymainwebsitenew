/**
 * Vendor statements for whoever the CEO gave them: the sums against the
 * ledger, what never leaves the server, and who may open which vendor.
 *
 * The words of a bill are checked against the table the console's own
 * test reads (test/vendor_statement_table_test.dart), so Accounts' paper
 * and this one say the same.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/vendorstatement.test.mjs
 */
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const { SUPER_ADMINS } = require('../../functions/staff-scope.js');
const vs = require('../../functions/vendor-statement.js');
const table = JSON.parse(readFileSync(new URL('./fixtures/vendor-statement.json', import.meta.url)));

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
  return cond;
};
const j = JSON.stringify;
const CEO = SUPER_ADMINS[0];

console.log('\n1. the words and the sign of an entry, as Accounts\' own paper has them');
for (const e of table.entries) {
  const invoices = Object.values(table.invoices);
  const at = String(e.entry.refNo).lastIndexOf('-COST-');
  const invoice = invoices.find((i) => i.id === e.entry.invoiceId || (at > 0 && i.number === e.entry.refNo.slice(0, at))) || null;
  const got = vs.costDetails(e.entry, invoice);
  check(e.about, j(got) === j(e.details) && vs.signed(e.entry) === e.signed
    && vs.serviceOf(e.entry) === e.service, `${j(got)} ${vs.signed(e.entry)} ${vs.serviceOf(e.entry)}`);
}

// ── The books of one vendor ─────────────────────────────────────────
const at = (day, hour = '09:00') => new Date(`${day}T${hour}:00+05:00`).toISOString();
const txn = (voucher, refNo, amountPkr, day, more = {}) => ({ voucher, refNo, amountPkr, date: at(day), partyId: 'VE1', dept: 'hotels', approved: true, voided: false,
  debitAccountId: voucher === 'payment' ? 'ap_vendors' : 'cos_hotels', creditAccountId: voucher === 'payment' ? 'bank_secret' : 'ap_vendors',
  createdBy: 'zz.accounts@example.test', createdAt: at(day), description: 'NARRATION of Accounts: margin 9,999', ...more });
const sar = (amountFx, fxRate) => ({ currency: 'SAR', amountFx, fxRate, amountPkr: Math.round(amountFx * fxRate * 100) / 100 });
const working = 'SAR 470 per person × 3 persons = SAR 1,410 at 77 = PKR 108,570';
const visa = { ...sar(1410, 77), debitAccountId: 'cos_visas', dept: 'umrah', invoiceId: 'inv-doc-1',
  description: `Cost of invoice MF-INV-1 — Visa — ZZ Test Hotel Desk — Line 1: Umrah visa · Test Traveller One · Passport ZZ1000001 — ${working}` };
const BOOKS = {
  'b-open': txn('bill', 'VB-1', 40000, '2026-10-05', { description: 'Rooms for October · Ref: HTL-2291' }),
  'b-visa': txn('bill', 'MF-INV-1-COST-1', 0, '2026-10-10', visa),
  'p-1': txn('payment', 'PV-1', 50000, '2026-11-01', { dept: null, billId: 'b-open', description: 'First half, ask Imran first · via Bank Transfer · Ref: TT-778' }),
  'p-2': txn('payment', 'PV-2', 0, '2026-11-10', { ...sar(700, 76.5), billId: 'b-visa', description: 'Payment to ZZ Test Hotel Desk against MF-INV-1-COST-1 · via Cheque · Ref: 000123 · keep quiet' }),
  'p-2-FX': txn('journal', 'FXD-PV-2-1', 350, '2026-11-10', { debitAccountId: 'ap_vendors', creditAccountId: 'fx_gain', dept: null, description: 'Exchange gain on PV-2' }),
  'v-1': txn('bill', 'VB-2', 999999, '2026-11-11', { voided: true, voidReason: 'typed twice' }),
  'w-1': txn('bill', 'VB-3', 888888, '2026-11-12', { approved: false }),
  'c-1': txn('bill', 'MF-INV-2-COST-1', 0, '2026-11-15', { ...sar(500, 77), dept: 'visas', debitAccountId: 'cos_visas' }),
  'c-1r': txn('journal', 'MF-INV-2-COST-1-REV', 0, '2026-12-02', { ...sar(500, 77), dept: 'visas', debitAccountId: 'ap', creditAccountId: 'cos_visas' }),
  'c-2': txn('bill', 'MF-INV-2-COST-2', 0, '2026-12-02', { ...sar(520, 77), dept: 'visas', debitAccountId: 'cos_visas' }),
  'n-1': txn('journal', 'DN-7', 5000.5, '2026-12-03', { debitAccountId: 'ap', creditAccountId: 'cos_hotels', description: 'Debit note DN-7 — ZZ Test Hotel Desk: two rooms not used · Ref: VB-1' }),
  // On his account by mistake: a sale touches no payable, so no statement.
  's-1': txn('sale', 'MF-INV-3', 77777, '2026-12-04', { debitAccountId: 'ar_agents', creditAccountId: 'sales_hotels' }),
  // Late on the 10th in Pakistan is still the 10th.
  'b-late': txn('bill', 'VB-4', 1000, '2026-12-10', { date: at('2026-12-10', '23:30'), createdAt: at('2026-12-10', '23:30') }),
};
const list = Object.entries(BOOKS).map(([id, t]) => ({ id, ...t }));
/** What the ledger's payable accounts say, whatever the voucher. */
const ledger = (day) => list.filter((t) => t.approved && !t.voided && vs.dayOf(t.date) <= day).reduce((sum, t) =>
  sum + (String(t.creditAccountId).startsWith('ap') ? t.amountPkr : 0) - (String(t.debitAccountId).startsWith('ap') ? t.amountPkr : 0), 12000);
const party = { name: 'ZZ Test Hotel Desk', type: 'vendor', openingPkr: 12000 };
const build = (q) => vs.buildVendorStatement(party, list, { today: '2026-12-20', ...q });

console.log('\n2. bills, payments and the balance, against the ledger');
{
  const s = build({});
  check('the closing balance is the ledger\'s', s.balance === ledger('2026-12-31') && s.opening === 12000, `${s.balance} ${ledger('2026-12-31')}`);
  check('billed and paid', s.invoiced === 40000 + 108570 + 40040 + 1000 && s.received === 50000 + 53550 + 350 + 5000.5, `${s.invoiced} ${s.received}`);
  check('opening + billed - paid = balance', Math.abs(s.opening + s.invoiced - s.received - s.balance) < 0.005);
  check('every row carries the running balance', s.lines.reduce((b, l) => Math.round((b + l.debit - l.credit) * 100) / 100, s.opening) === s.balance
    && s.lines.at(-1).balance === s.balance);
  check('bills, payments, an exchange difference and a note, in date order', j(s.lines.map((l) => `${l.date} ${l.type} ${l.ref}`)) === j([
    '2026-10-05 Bill VB-1', '2026-10-10 Bill MF-INV-1-COST-1', '2026-11-01 Payment PV-1', '2026-11-10 Payment PV-2',
    '2026-11-10 Exchange difference FXD-PV-2-1', '2026-12-02 Bill MF-INV-2-COST-2', '2026-12-03 Debit note DN-7', '2026-12-10 Bill VB-4']), j(s.lines.map((l) => `${l.date} ${l.type} ${l.ref}`)));
  check('a voided bill, one that waits for approval and a corrected pair are no rows', !/VB-2|VB-3|COST-1-REV|MF-INV-2-COST-1"/.test(j(s.lines)));
  check('what is open, by age, adds up to the balance', Math.abs(s.aging.reduce((a, b) => a + b, 0) - s.balance) < 0.005, j(s.aging));
  const back = build({ from: '2026-12-01', to: '2026-12-05' });
  check('a period opens with what the ledger says of the day before', back.opening === ledger('2026-11-30') && back.balance === ledger('2026-12-05'), `${back.opening} ${back.balance}`);
  check('a bill of last month corrected this month is in the opening, its reversal a row', back.lines.some((l) => l.type === 'Reversal' && l.credit === 38500));
  check('the day is Pakistan\'s', build({ from: '2026-12-10', to: '2026-12-10' }).lines.length === 1);
  const voidedByHand = list.map((t) => (t.id === 'c-1' ? { ...t, voided: true } : t));
  check('a reversal whose bill was voided by hand still counts', vs.buildVendorStatement(party, voidedByHand, { today: '2026-12-20' }).lines.some((l) => l.type === 'Reversal'));
  const visas = build({ service: 'visas' });
  check('one service: its own bills and their total, no opening balance', visas.opening === 0 && visas.lines.every((l) => l.service === 'visas') && visas.invoiced === 148610, j(visas));
  check('the services he has entries under, by what he supplied', j(s.services) === j(['hotels', 'visas']), j(s.services));
}

console.log('\n3. a vendor who bills in riyals');
{
  const s = build({});
  check('billed, paid and open in his own currency', j({ ...s.fx }) === j({ currency: 'SAR', opening: 0, billed: 1930, paid: 700, balance: 1230, whole: false, others: 4, othersPkr: 96000.5 }), j(s.fx));
  const row = s.lines.find((l) => l.ref === 'MF-INV-1-COST-1');
  check('each entry with its riyals, rate and riyal balance', row.fx === 1410 && row.fxRate === 77 && row.fxBalance === 1410 && s.lines.find((l) => l.ref === 'PV-2').fx === -700);
  check('a rupee entry has none', s.lines.find((l) => l.ref === 'VB-1').fx === null);
  const from = build({ from: '2026-11-05', to: '2026-11-30' });
  check('the riyal side of a period', from.fx.opening === 1410 && from.fx.paid === 700 && from.fx.billed === 500 && from.fx.balance === 1210, j(from.fx));
  const only = vs.buildVendorStatement({ openingPkr: 0 }, list.filter((t) => t.currency === 'SAR'), { today: '2026-12-20' });
  check('whole only when nothing is in rupees alone', only.fx.whole === true && only.fx.others === 0);
  check('no riyals, no second set of figures', vs.buildVendorStatement(party, [list[0]], { today: '2026-12-20' }).fx === null);
}

// ── The routes ──────────────────────────────────────────────────────
const db = memDb();
for (const [id, t] of Object.entries(BOOKS)) await db.doc(`finTxns/${id}`).set(t);
await db.doc('parties/VE1').set({ ...party, code: 'VN-0001', phone: '0300-1', email: 'desk@example.test', address: 'Makkah', enabled: true });
await db.doc('parties/VE2').set({ name: 'ZZ Other Vendor', type: 'vendor', openingPkr: 0, enabled: true });
await db.doc('parties/VE3').set({ name: 'ZZ Quiet Vendor', type: 'vendor', openingPkr: 500, enabled: false });
await db.doc('parties/AG1').set({ name: 'ZZ Secret Agent', type: 'agent', openingPkr: 0, enabled: true });
await db.doc('finAccounts/ap_vendors').set({ name: 'Payable - Vendors' });
await db.doc('finTxns/other').set(txn('bill', 'VB-9', 66666, '2026-12-01', { partyId: 'VE2', dept: 'transport', debitAccountId: 'cos_transport' }));
await db.doc('invoices/inv-doc-1').set({ number: 'MF-INV-1', kind: 'invoice', dept: 'umrah', createdBy: 'zz.seller@example.test', customerName: 'ZZ Secret Customer', agencyName: 'ZZ Secret Agent',
  agentId: 'AG1', phone: '0300-9999999', items: [{ title: 'Umrah visa · Test Traveller One · Passport ZZ1000001 @ SAR 555', qty: 3, unitPkr: 77777,
    details: [{ l: 'Traveller', v: 'Test Traveller One · Passport ZZ1000001 · Male · Pakistani' }, { l: 'Rate', v: 'SAR 555' }] }] });
const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
  auth: { verifyIdToken: async (t) => ({ email: String(t), email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const get = async (as, path) => {
  const r = await fetch(`http://127.0.0.1:${srv.address().port}${path}`, { headers: as ? { Authorization: `Bearer ${as}` } : {} });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const login = async (name, staff) => {
  await db.doc(`staff/zz.${name}@example.test`).set({ name, role: 'staff', enabled: true, permsConfigured: true, perms: {}, ...staff });
  return `zz.${name}@example.test`;
};
const given = (...ids) => Object.fromEntries(['access.v2', 'statements.vendor', ...ids].map((k) => [k, true]));
const who = {
  accounts: await login('accounts', { department: 'accounts', perms: { 'accounts.view': true } }),
  desk: await login('desk', { department: 'sales', perms: { 'crm.view': true, 'accounts.desk': true } }),
  every: await login('every', { department: 'hr', perms: given('statements.every') }),
  seller: await login('seller', { department: 'sales', perms: given() }),
  transport: await login('transport', { department: 'transport', perms: given() }),
  visas: await login('visas', { department: 'visas', perms: given() }),
  two: await login('two', { department: 'hr', perms: given('dept.transport') }),
  operations: await login('operations', { department: 'operations', perms: given() }),
  manager: await login('manager', { department: 'operations', role: 'systemAdmin', permsConfigured: false }),
  managerOwnList: await login('managerlist', { department: 'sales', role: 'systemAdmin', perms: { 'invoices.view': true, 'accounts.reports': true } }),
  never: await login('never', { department: 'sales', permsConfigured: false }),
  others: await login('others', { department: 'visas', perms: { 'access.v2': true, 'statements.agent': true, 'statements.customer': true, 'statements.every': true, 'invoices.view': true, 'accounts.reports': true } }),
};
const names = (r) => (r.body.accounts || []).map((a) => a.id).join(' ');

console.log('\n4. who may open a vendor, and which');
for (const [name, email] of [['the CEO', CEO], ['Accounts', who.accounts], ['the Accounts desk by name', who.desk], ['"every account" by name', who.every]]) {
  const r = await get(email, '/admin/vendor-accounts');
  check(`${name}: every vendor, and no agent`, r.status === 200 && names(r) === 'VE1 VE2 VE3'.split(' ').sort((a, b) => ({ VE1: 'ZZ Test', VE2: 'ZZ Other', VE3: 'ZZ Quiet' })[a].localeCompare(({ VE1: 'ZZ Test', VE2: 'ZZ Other', VE3: 'ZZ Quiet' })[b])).join(' ') && r.body.every === true, j(r));
}
for (const [name, email, want] of [['a seller: the vendor of the invoice he made', who.seller, 'VE1'], ['Transport: its own vendor', who.transport, 'VE2'],
  ['Visas: whoever supplied a visa', who.visas, 'VE1'], ['a second department counts', who.two, 'VE2'], ['Operations: none has a bill of its own', who.operations, '']]) {
  const r = await get(email, '/admin/vendor-accounts');
  check(name, r.status === 200 && names(r) === want && r.body.every === false, j(r));
  const s1 = await get(email, '/admin/vendor-statement?party=VE1'), s2 = await get(email, '/admin/vendor-statement?party=VE2');
  check('  and the statement of no other', (s1.status === 200) === want.includes('VE1') && (s2.status === 200) === want.includes('VE2'));
}
for (const [name, email] of [['a Manager never configured', who.manager], ['a Manager with a list of his own', who.managerOwnList], ['a login never configured', who.never],
  ['every other option, this one not', who.others]]) {
  for (const path of ['/admin/vendor-accounts', '/admin/vendor-statement?party=VE1']) {
    const r = await get(email, path);
    check(`refused in words: ${name} › ${path}`, r.status === 403 && r.body.error === 'Your login does not have "Vendor statements". The CEO can give it in User Management.', j(r));
  }
}
check('nobody without signing in', (await get('', '/admin/vendor-statement?party=VE1')).status === 401);
{
  const same = await Promise.all([['every', 'nope'], ['every', 'AG1'], ['every', ''], ['every', 'a/b'], ['seller', 'VE2'], ['seller', 'nope']]
    .map(([w, id]) => get(who[w], `/admin/vendor-statement?party=${encodeURIComponent(id)}`)));
  check('not there, no vendor and not yours: one answer', same.every((r) => r.status === 404 && r.body.error === 'This account is not available to you.'), j(same));
  const agent = await get(who.every, '/admin/agent-statement?party=VE1');
  check('and an agent\'s statement never opens a vendor', agent.status === 403 || agent.status === 404, j(agent));
}

console.log('\n5. what leaves the server');
{
  const r = await get(who.seller, '/admin/vendor-statement?party=VE1');
  const text = j(r.body);
  const line = (n) => r.body.lines.find((l) => l.ref === n);
  check('the bill of an invoice: number, service with its traveller, his own cost', j(line('MF-INV-1-COST-1').details) === j([
    'Vendor bill MF-INV-1-COST-1 · Against invoice MF-INV-1', 'Umrah visa — Test Traveller One', `Cost: ${working}`]), j(line('MF-INV-1-COST-1')));
  check('a payment: the bill it paid, how, and the bank reference', j(line('PV-1').details) === j(['Against vendor bill VB-1', 'Method: Bank Transfer', 'Reference: TT-778'])
    && j(line('PV-2').details) === j(['Against vendor bill MF-INV-1-COST-1', 'Method: Cheque', 'Reference: 000123']), j(line('PV-1')));
  check('a bill typed by hand: his own reference', j(line('VB-1').details) === j(['Reference: HTL-2291']), j(line('VB-1')));
  for (const [name, words] of [['our own rate', /555|77,?777/], ['the customer or the agent', /Secret/], ['a passport or a nationality', /ZZ1000001|Pakistani|Male/],
    ['what Accounts wrote', /NARRATION|margin|Imran|quiet|not used|typed twice/], ['an account of the ledger', /bank_secret|cos_|ap_|fx_gain/], ['who made it', /zz\./],
    ['another vendor', /Other Vendor|VB-9|66,?666/]]) check(`never ${name}`, !words.test(text), text.slice(0, 400));
  check('the head of the chart only for the books', r.body.account.subHead === '' && (await get(who.every, '/admin/vendor-statement?party=VE1')).body.account.subHead === ''
    && (await get(who.accounts, '/admin/vendor-statement?party=VE1')).body.account.subHead === 'Payable - Vendors');
  check('the invoice is found by its id too', j((await get(who.accounts, '/admin/vendor-statement?party=VE1')).body.lines[1].details) === j(line('MF-INV-1-COST-1').details));

  // The window of the agent statement reads this answer as it is.
  const agent = (await get(CEO, '/admin/agent-statement?party=AG1')).body;
  await db.doc('finTxns/sale1').set(txn('sale', 'MF-INV-1', 5000, '2026-12-01', { partyId: 'AG1', debitAccountId: 'ar', creditAccountId: 'sales_umrah' }));
  const sale = (await get(CEO, '/admin/agent-statement?party=AG1')).body;
  const kinds = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, Array.isArray(v) ? 'list' : typeof v]));
  const covers = (mine, theirs) => Object.entries(kinds(theirs)).every(([k, v]) => kinds(mine)[k] === v);
  check('every key of an agent\'s statement, of the same kind', covers(r.body, agent) && covers(r.body.account, agent.account) && covers(r.body.lines[0], sale.lines[0]), j([kinds(sale.lines[0]), kinds(r.body.lines[0])]));
  const dated = (await get(who.seller, '/admin/vendor-statement?party=VE1&from=2026-12-01&to=2026-12-05&service=')).body;
  check('from, to and service as with an agent', dated.opening === ledger('2026-11-30') && dated.balance === ledger('2026-12-05'));
}

srv.close();
console.log(`\nvendorstatement: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
