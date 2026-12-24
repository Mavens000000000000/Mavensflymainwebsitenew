/**
 * The options of the Permissions module at the server's gates.
 *
 * One login per option: without it 403 in words a person understands,
 * with it and nothing else served. Then the logins saved before the
 * module: they keep what they had, except the finance side that belongs
 * to Accounts. And what must NOT close with a hidden window: the rate,
 * the books' state and the approvals every form needs.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/accessgates.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const { SUPER_ADMINS } = require('../../functions/staff-scope.js');
const access = require('../../functions/access.js');
const events = require('../../functions/notify-events.js');
const outbox = require('../../functions/notify-outbox.js');

for (const k of ['META_WHATSAPP_PHONE_NUMBER_ID', 'META_WHATSAPP_ACCESS_TOKEN']) delete process.env[k];

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const CEO = SUPER_ADMINS[0];
const db = memDb();
const sentMail = [];
const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
  docEnv: { DOC_SPOOL_DIR: '/tmp/zz-access-spool' },
  FieldValue: { delete: () => null, increment: (n) => n, serverTimestamp: () => new Date().toISOString() },
  mailTransport: { sendMail: async (m) => { sentMail.push(m); return { messageId: 'x' }; }, verify: async () => true },
  auth: { verifyIdToken: async (t) => ({ email: String(t), email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const call = async (as, path, body) => {
  const r = await fetch(`http://127.0.0.1:${srv.address().port}${path}`, body === undefined
    ? { headers: { Authorization: `Bearer ${as}` } }
    : { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${as}` }, body: JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const say = (r) => `${r.status} ${JSON.stringify(r.body).slice(0, 220)}`;
/** Refused, in words: no technical answer, no key. */
const inWords = (r, words = '') => r.status === 403 && /^[A-Z].*\.$/.test(String(r.body.error)) && !/not authorised|[a-z]\.[a-z]/.test(String(r.body.error))
  && String(r.body.error).includes(words);
const day = (n) => new Date(Date.now() + n * 864e5).toISOString().slice(0, 10);

let n = 0;
/** A login; [perms] a list of ticks or a map. */
const login = async (department, perms, more = {}) => {
  const email = `zz.p${++n}@example.test`;
  await db.doc(`staff/${email}`).set({ name: `Person ${n}`, department, role: 'staff', enabled: true, permsConfigured: true,
    perms: Array.isArray(perms) ? Object.fromEntries(perms.map((p) => [p, true])) : perms || {}, ...more });
  return email;
};
const V2 = 'access.v2';
const NEW = access.OPTIONS.filter((o) => o.isNew).map((o) => o.id);
/** Saved by the module with every new option but [ids]. */
const without = (ids, department = 'sales', old = []) => login(department, [V2, ...old, ...NEW.filter((x) => ![].concat(ids).includes(x))]);
/** Saved by the module with [ids] and nothing else. */
const only = (ids, department = 'sales') => login(department, [V2, ...[].concat(ids)]);

// ── A made-up world ─────────────────────────────────────────────────
const SALES_TICKS = ['crm.view', 'crm.edit', 'invoices.view', 'invoices.create', 'invoices.edit', 'invoices.print', 'bookings.view', 'bookings.update',
  'quotations.view', 'quotations.manage', 'rates.view'];
const OPS_TICKS = ['bookings.view', 'bookings.update', 'quotations.view', 'rates.view'];
const FIN_TICKS = ['accounts.view', 'accounts.post', 'accounts.reports', 'accounts.costing', 'invoices.view', 'invoices.create', 'invoices.edit'];
const SELLER = await login('sales', SALES_TICKS);
const OPS = await login('operations', OPS_TICKS);
const ACC = await login('accounts', FIN_TICKS);
const MANAGER = await login('sales', {}, { role: 'systemAdmin' });
const DESK = await login('sales', [...SALES_TICKS, 'accounts.desk', 'accounts.view', 'accounts.post']);
const NEVER = await login('sales', {}, { permsConfigured: false });
const NEVER_HR = await login('hr', {}, { permsConfigured: false });
const LEFTOVER = await login('sales', [...SALES_TICKS, 'accounts.view', 'accounts.post']); // finance ticks left on a seller
const HOTELS = await login('hotels', ['bookings.view', 'invoices.view', 'quotations.view']);
const REPORTER = await login('sales', [...SALES_TICKS, 'accounts.reports']);

const party = (id, name, type) => db.doc(`parties/${id}`).set({ name, type, enabled: true, phone: '', nameKey: name.toLowerCase(), openingPkr: 0 });
await party('AG1', 'Al Noor Travels', 'agent');
await party('AG2', 'Madina Travel', 'agent');
await party('CU1', 'Bilal Hussain', 'customer');
await party('VE1', 'Swiss Hotels KSA', 'vendor');
await db.doc('finAccounts/bank').set({ name: 'HBL Main', code: '1001', type: 'asset', isBank: true, enabled: true });
await db.doc('finAccounts/ar_agents').set({ name: 'Agents receivable', code: '1201', type: 'asset' });
const invoice = async (number, partyId, name, dept, createdBy, pkr, kind = 'agentId') => {
  await db.doc(`invoices/${number}`).set({ number, kind: 'invoice', partyType: kind === 'agentId' ? 'b2b' : 'b2c', customerName: name, [kind]: partyId,
    dept, createdBy, status: 'unpaid', paidPkr: 0, discountPkr: 0, discountPct: 0, marginPkr: 0, taxPkr: 0, serviceCategory: 'Other',
    items: [{ title: 'Umrah visa', qty: 1, unitPkr: pkr }], createdAt: new Date(Date.now() - 5 * 864e5).toISOString() });
  await db.doc(`finTxns/sale_${number}`).set({ voucher: 'sale', refNo: number, invoiceId: number, partyId, dept, amountPkr: pkr, debitAccountId: 'ar_agents',
    creditAccountId: 'sales_umrah', date: day(-5), createdAt: new Date(Date.now() - 5 * 864e5).toISOString(), createdBy, approved: true, description: `Sale ${number}` });
};
await invoice('MF-INV-20261218-0001', 'AG1', 'Al Noor Travels', 'sales', SELLER, 50000);
await invoice('MF-INV-20261218-0002', 'CU1', 'Bilal Hussain', 'sales', SELLER, 20000, 'customerId');
await invoice('MF-INV-20261218-0003', 'AG2', 'Madina Travel', 'hotels', HOTELS, 70000);
await invoice('MF-INV-20261218-0004', 'CU1', 'Bilal Hussain', 'umrah', REPORTER, 9000, 'customerId');
await db.doc('finTxns/r1').set({ voucher: 'receipt', refNo: 'MF-RCP-1', invoiceId: 'MF-INV-20261218-0001', partyId: 'AG1', amountPkr: 1000, debitAccountId: 'bank',
  creditAccountId: 'ar_agents', dept: 'sales', date: day(-2), createdBy: ACC, approved: true, description: 'x' });
await db.doc('quotations/MFLY-UMR-2026-0001').set({ number: 'MFLY-UMR-2026-0001', type: 'UMR', status: 'Sent', customer: 'Al Noor Travels', date: day(-5),
  preparedBy: 'Person 1', createdBy: SELLER, netTotalPkr: 50000, clientType: 'B2B' });
await db.doc('documents/d1').set({ fileName: 'visa.pdf', ext: 'pdf', mime: 'application/pdf', size: 10, category: 'visa', group: 'operations', linkType: 'booking',
  linkId: 'B1', uploadedBy: SELLER, dept: 'sales', createdAt: new Date().toISOString(), upload: 'uploaded', archived: false, supersededBy: '' });
await db.doc('fxDailyRates/r1').set({ date: day(0), from: 'SAR', to: 'PKR', rate: 77, status: 'approved' });
const TABLE = [['Passenger name', 'Passport number', 'Visa type', 'Gender', 'Agent', 'Sale amount (PKR)'],
  ['Ali Raza', 'ZZ1000001', 'Umrah', 'M', 'Al Noor Travels', '45000'], ['Sara Raza', 'ZZ1000002', 'Umrah', 'F', 'Al Noor Travels', '45000'],
  ['Omar Test', 'ZZ1000003', 'Umrah', 'M', 'Madina Travel', '47000']];
const imported = await call(CEO, '/admin/posting/import', { service: 'visa', source: 'names.xlsx', table: TABLE });
check('the world stands', imported.status === 200 && imported.body.count.valid === 3, say(imported));
const rowOf = (name) => [...db.store.entries()].find(([k, v]) => k.startsWith('postingRows/') && v.fields.name === name)[0].split('/')[1];
const [ALI, SARA, OMAR] = ['Ali Raza', 'Sara Raza', 'Omar Test'].map(rowOf);

const statement = (as, party) => call(as, `/admin/agent-statement?party=${party}`);
const accountsOf = async (as) => ((await call(as, '/admin/statement-accounts')).body.accounts || []).map((a) => a.name).join(', ');
const pay = (extra = {}) => ({ invoice: 'MF-INV-20261218-0001', amountPkr: 500, paidOn: day(-1), method: 'Cash', reference: `R-${++n}`, ...extra });

console.log('\n1. statements of agents and of customers');
{
  const neither = await without(['statements.agent', 'statements.customer'], 'sales', SALES_TICKS);
  let r = await call(neither, '/admin/statement-accounts');
  check('without both: the list is refused in words', inWords(r, '"Agent statements" or "Customer statements"'), say(r));
  r = await statement(neither, 'AG1');
  check('and so is a statement', inWords(r, 'Agent statements'), say(r));
  const every = ['statements.every'];
  const agent = await only(['statements.agent', ...every]), customer = await only(['statements.customer', ...every]);
  check('agent statements alone: agents only', (await accountsOf(agent)) === 'Al Noor Travels, Madina Travel', await accountsOf(agent));
  check('customer statements alone: customers only', (await accountsOf(customer)) === 'Bilal Hussain', await accountsOf(customer));
  check('an agent opens for the first', (await statement(agent, 'AG1')).status === 200);
  r = await statement(agent, 'CU1');
  check('a customer does not, and is not confirmed to exist', r.status === 404, say(r));
  check('a customer opens for the second', (await statement(customer, 'CU1')).status === 200);
  check('an agent does not', (await statement(customer, 'AG1')).status === 404);
  check('a vendor opens for neither', (await statement(agent, 'VE1')).status === 404 && (await statement(customer, 'VE1')).status === 404);
  // The agent picker of a quotation: a balance is a line of the statement.
  const picker = async (as) => { const x = await call(as, '/admin/quotation-agents'); return `${x.status} ${(x.body.agents || []).map((a) => `${a.name}${'balancePkr' in a || 'advancePkr' in a ? ' with balance' : ''}`).join(', ')}`; };
  const names = 'Al Noor Travels, Madina Travel', balances = 'Al Noor Travels with balance, Madina Travel with balance';
  for (const [who, as, want] of [['without Agent statements', neither, names], ['with Customer statements only', await login('sales', [V2, ...SALES_TICKS, 'statements.customer', 'statements.every']), names],
    ['with Agent statements', await login('sales', [V2, ...SALES_TICKS, 'statements.agent']), 'Al Noor Travels with balance, Madina Travel'], ['with every account', await login('sales', [V2, ...SALES_TICKS, 'statements.agent', 'statements.every']), balances],
    ['a seller saved before the module, as before', SELLER, 'Al Noor Travels with balance, Madina Travel'], ['Accounts', ACC, balances]]) {
    const got = await picker(as);
    check(`the agent picker, ${who}: ${want}`, got === `200 ${want}`, got);
  }
  check('both together: today\'s list', (await accountsOf(await only(['statements.agent', 'statements.customer', ...every]))) === 'Al Noor Travels, Bilal Hussain, Madina Travel');
}

console.log('\n2. statements of every account');
{
  const own = await login('sales', [V2, 'statements.agent', 'statements.customer']);
  check('without it: only the accounts of the own department and the own invoices', (await accountsOf(own)) === 'Al Noor Travels, Bilal Hussain', await accountsOf(own));
  check('another department\'s agent is not available', (await statement(own, 'AG2')).status === 404);
  const every = await only(['statements.agent', 'statements.customer', 'statements.every']);
  const r = await statement(every, 'AG2');
  check('with it: every account', r.status === 200 && r.body.balance === 70000, say(r));
  check('but no ledger head of the chart', r.body.account?.subHead === '', JSON.stringify(r.body.account));
  check('Accounts sees the head as before', 'subHead' in ((await statement(ACC, 'AG2')).body.account || {}));
  check('the option alone opens nothing', (await call(await only('statements.every'), '/admin/statement-accounts')).status === 403);
}

console.log('\n2b. statements of vendors');
{
  await db.doc('finTxns/bill1').set({ voucher: 'bill', refNo: 'MF-INV-20261218-0001-COST-1', invoiceId: 'MF-INV-20261218-0001', partyId: 'VE1', dept: 'sales', amountPkr: 30000,
    debitAccountId: 'cos_hotels', creditAccountId: 'ap_vendors', date: day(-4), createdBy: ACC, approved: true, description: 'x' });
  const paths = ['/admin/vendor-accounts', '/admin/vendor-statement?party=VE1'];
  const others = await without('statements.vendor', 'sales', [...SALES_TICKS, 'accounts.view', 'accounts.reports']);
  for (const [who, as] of [['every option but this one', others], ['a Manager', MANAGER], ['a login never configured', NEVER], ['never configured, of another department', NEVER_HR],
    ['a seller saved before the module', SELLER], ['finance ticks left on a seller', LEFTOVER], ['"Financial reports" by name', REPORTER]]) {
    const all = await Promise.all(paths.map((x) => call(as, x)));
    check(`refused in words: ${who}`, all.every((r) => inWords(r, '"Vendor statements"')), all.map(say).join(' '));
  }
  const vendor = await only('statements.vendor');
  for (const [who, as] of [['this one option by name', vendor], ['Accounts', ACC], ['the Accounts desk by name', DESK], ['the CEO', CEO]]) {
    const [list, one] = await Promise.all(paths.map((x) => call(as, x)));
    check(`served: ${who}`, list.status === 200 && list.body.accounts.map((x) => x.name).join() === 'Swiss Hotels KSA' && one.status === 200 && one.body.balance === 30000, `${say(list)} ${say(one)}`);
  }
  check('and it opens nothing else', (await call(vendor, '/admin/statement-accounts')).status === 403 && (await call(vendor, '/admin/agent-statement?party=AG1')).status === 403
    && (await call(vendor, '/admin/overdue')).status === 403 && (await call(vendor, '/admin/books')).status === 403);
  await db.doc('finTxns/bill1').delete();
}

console.log('\n3. a payment handed in');
{
  const off = await without('receipts.submit', 'sales', SALES_TICKS);
  await db.doc('invoices/MF-INV-20261218-0001').update({ dept: 'sales' });
  let r = await call(off, '/admin/payments/submit', pay());
  check('without the option: refused in words', inWords(r, '"Receive a payment"'), say(r));
  r = await call(off, '/admin/payments/evidence', { id: 'x' });
  check('and so is more evidence', inWords(r, '"Receive a payment"'), say(r));
  const on = await only('receipts.submit');
  r = await call(on, '/admin/payments/submit', pay());
  check('with it alone: handed in on an invoice of the department', r.status === 200, say(r));
  const list = await call(on, '/admin/payments?invoice=MF-INV-20261218-0001');
  check('and the person reads what he handed in', list.status === 200 && list.body.payments?.length === 1 && list.body.canVerify === false, say(list));
  r = await call(on, '/admin/payments/decide', { id: r.body.id, action: 'verify' });
  check('he does not verify it', r.status === 403, say(r));
  r = await call(on, '/admin/payments/submit', pay({ invoice: 'MF-INV-20261218-0003' }));
  check('nor hand in on another department\'s invoice', r.status === 400, say(r));
}

console.log('\n4. names in the Posting Center');
{
  const off = await without('posting.names', 'sales', SALES_TICKS), noNames = await without(['posting.names', 'posting.post'], 'sales', SALES_TICKS);
  const NAMES = [['import', '/admin/posting/import', { service: 'visa', source: 'x', table: TABLE, dryRun: true }],
    ['a correction', '/admin/posting/update', { id: SARA, fields: { salePkr: '46000' } }],
    ['an agent for a name', '/admin/posting/allocate', { ids: [SARA], agentId: 'AG2' }],
    ['setting aside', '/admin/posting/allocate', { ids: [OMAR], reject: true }]];
  for (const [what, path, body] of NAMES) {
    const r = await call(off, path, body);
    check(`without the option ${what} is refused in words`, inWords(r, '"Import names"'), say(r));
  }
  for (const path of ['/admin/posting/rows?service=visa', '/admin/posting/summary']) {
    const r = await call(noNames, path);
    check(`${path.split('?')[0].split('/').pop()}: names and passports are refused in words`, inWords(r, '"Import names"'), say(r));
  }
  const on = await only('posting.names');
  for (const [what, path, body] of NAMES) {
    const r = await call(on, path, body);
    check(`with it alone ${what} works`, r.status === 200, say(r));
  }
  const rows = await call(on, '/admin/posting/rows?service=visa');
  check('with the template, the rows and the history of imports', rows.status === 200 && !!rows.body.template && rows.body.rows?.length === 3 && rows.body.batches?.length === 1
    && rows.body.canImport === true && rows.body.canPost === false && rows.body.vendors?.length === 0, say(rows));
  check('and nothing is posted', (await call(on, '/admin/posting/post', { ids: [ALI], agentId: 'AG1' })).status === 403);
  check('the form of an invoice still finds its travellers', (await call(off, '/admin/posting/eligible')).status === 200);
  // The waiting travellers of every sheet, with passport and price: for whoever makes invoices, not for everybody with Booking CRM.
  await db.doc('postingRows/fx1').set({ service: 'umrah', batch: 'B', line: 1, key: 'fx1', state: 'imported', errors: [], importedAt: `${day(-1)}T06:00:00.000Z`, importedBy: CEO,
    fields: { name: 'Hina Waiting', passportNumber: 'ZZ1000009', salePkr: 46123 }, saleFx: { currency: 'SAR', amount: 599, rate: 77 } });
  const waiting = async (as) => { const r = await call(as, '/admin/posting/eligible'); return { ...r, text: JSON.stringify((r.body.travellers || []).filter((t) => t.id === 'row:fx1')) }; };
  for (const [who, as] of [['Operations', OPS], ['Transport', await login('transport', ['bookings.view', 'crm.view', 'rates.view'])], ['a view-only login', await login('sales', ['crm.view', 'invoices.view', 'bookings.view', 'quotations.view'])],
    ['Booking CRM and nothing else, saved by the module', await login('sales', [V2, 'bookings.view', 'bookings.update'])]]) {
    const r = await waiting(as);
    check(`the travellers waiting for an invoice: ${who} is refused in words`, inWords(r, '"Post an invoice"'), say(r));
  }
  for (const [who, as] of [['a seller', SELLER], ['Accounts without the invoice ticks', await login('accounts', ['accounts.view'])], ['the Manager', MANAGER], ['who may only change invoices', await login('sales', [V2, 'invoices.view', 'invoices.edit'])]]) {
    const r = await waiting(as);
    check(`${who} reads them with the price`, r.status === 200 && /ZZ1000009/.test(r.text) && /46123/.test(r.text) && /Priced at/.test(r.text), r.text);
  }
  const blind = await waiting(await login('sales', [V2, 'invoices.create']));
  check('who may make an invoice but read none: the names without the price', blind.status === 200 && /ZZ1000009/.test(blind.text) && !/46123|599|Priced at|salePkr/.test(blind.text), blind.text);
  await db.doc('postingRows/fx1').delete();
  check('and an invoice still takes its rows with it', (await call(off, '/admin/posting/sync-invoice', { number: 'MF-INV-20261218-0001' })).status === 200);
}

console.log('\n5. posting service sheets to accounts');
{
  const off = await without('posting.post', 'sales', [...SALES_TICKS, 'accounts.post']);
  const POST = [['posting', '/admin/posting/post', { ids: [ALI], agentId: 'AG1', rates: { [ALI]: 45000 } }],
    ['a new account from the window', '/admin/posting/party', { type: 'customer', name: 'New Person' }],
    ['reversing', '/admin/posting/reverse', { invoice: 'none', reason: 'made up reason' }],
    ['changing a posted entry', '/admin/posting/edit-posted', { id: ALI, fields: {}, reason: 'made up' }],
    ['the list of stuck rows', '/admin/posting/stuck-rows?service=visa'],
    ['putting stuck rows right', '/admin/posting/reconcile', { ids: [ALI] }],
    ['the manual check', '/admin/posting/manual-resolve', { id: ALI, action: 'confirm' }]];
  for (const [what, path, body] of POST) {
    const r = await call(off, path, body);
    check(`without the option ${what} is refused in words`, inWords(r), say(r));
  }
  const on = await only('posting.post');
  for (const [what, path, body] of POST) {
    const r = await call(on, path, body);
    check(`with it alone ${what} is past the gate`, r.status !== 403, say(r));
  }
  const rows = await call(on, '/admin/posting/rows?service=visa');
  check('and the rows open to the one who posts', rows.status === 200 && rows.body.canPost === true, say(rows));
}

console.log('\n5b. Accounts without "Post vouchers and receipts": what is ticked works, and a refusal names what is missing');
{
  const dry = { service: 'visa', source: 'x', table: TABLE, dryRun: true }, post = { ids: [ALI], agentId: 'AG1', rates: { [ALI]: 45000 } }, MISSING = '"Post vouchers and receipts"';
  const names = await login('accounts', [V2, 'accounts.view', 'posting.names']), posts = await login('accounts', [V2, 'accounts.view', 'posting.post']);
  const deskNames = await login('sales', [V2, 'accounts.desk', 'accounts.view', 'posting.names']);
  for (const [who, as] of [['"Import names" ticked by name', names], ['the same at the Accounts desk of a seller', deskNames]]) {
    const r = await call(as, '/admin/posting/import', dry), rows = await call(as, '/admin/posting/rows?service=visa');
    check(`${who}: imports`, r.status === 200 && rows.body.canImport === true && rows.body.canPost === false, `${say(r)} ${say(rows)}`);
    check('and posts nothing: the refusal names the missing tick', inWords(await call(as, '/admin/posting/post', post), MISSING), say(await call(as, '/admin/posting/post', post)));
  }
  const r = await call(posts, '/admin/posting/post', { ids: ['none'], agentId: 'AG1' });
  check('"Post service sheets" ticked by name: past the gate', r.status !== 403, say(r));
  for (const [who, as] of [['saved by the module', await login('accounts', [V2, 'accounts.view'])], ['saved before it', await login('accounts', ['accounts.view', 'invoices.view'])], ['the desk alone, saved before it', await login('sales', ['accounts.desk'])]]) {
    for (const [path, body] of [['/admin/posting/import', dry], ['/admin/posting/update', { id: ALI, fields: {} }], ['/admin/posting/allocate', { ids: [ALI], agentId: 'AG2' }], ['/admin/posting/post', post],
      ['/admin/posting/party', { type: 'customer', name: 'New Person' }], ['/admin/posting/reverse', { invoice: 'none', reason: 'made up reason' }], ['/admin/posting/edit-posted', { id: ALI, fields: {}, reason: 'x' }],
      ['/admin/posting/stuck-rows?service=visa'], ['/admin/posting/reconcile', { ids: [ALI] }], ['/admin/posting/manual-resolve', { id: ALI, action: 'confirm' }]]) {
      const x = await call(as, path, body);
      check(`${who}, neither ticked: ${path.split('/').pop().split('?')[0]} names the missing tick`, inWords(x, MISSING), say(x));
    }
  }
}

console.log('\n6. Visa Travel Tracking, Reports, Documents');
{
  let r = await call(await without('visas.travel', 'operations', OPS_TICKS), '/admin/visa-travel');
  check('without Visa Travel Tracking: refused in words', inWords(r, '"Visa Travel Tracking"'), say(r));
  check('with it alone: served', (await call(await only('visas.travel', 'operations'), '/admin/visa-travel')).status === 200);
  // Saved before the module it opens as it did: to whoever posts, books or sees bookings, and to nobody else.
  for (const [who, as, open] of [['Accounts that only reads the finance lists', await login('accounts', ['accounts.view', 'invoices.view']), false], ['the Accounts desk alone', await login('sales', ['accounts.desk']), false],
    ['Accounts that posts', ACC, true], ['Accounts that sees bookings', await login('accounts', ['accounts.view', 'bookings.view']), true], ['the visa desk', await login('visas', ['bookings.view']), true],
    ['a seller who sees bookings', SELLER, true], ['the hotels desk', HOTELS, false]]) {
    r = await call(as, '/admin/visa-travel');
    check(`${who}, saved before the module: ${open ? 'served as before' : 'closed as before, in words'}`, open ? r.status === 200 : inWords(r), say(r));
  }
  for (const [ticks, open] of [[[], false], [['visas.travel'], true]]) {
    r = await call(await login('accounts', [V2, 'accounts.view', 'accounts.post', ...ticks]), '/admin/visa-travel');
    check(`Accounts, saved by the module ${open ? 'with' : 'without'} the tick: ${open ? 'served' : 'refused in words'}`, open ? r.status === 200 : inWords(r, '"Visa Travel Tracking"'), say(r));
  }
  const noReports = await without('reports.view', 'sales', SALES_TICKS);
  for (const [what, path, body] of [['the list', '/admin/reports/catalog'], ['the summary', '/admin/reports/summary'], ['a run', '/admin/reports/run', { report: 'quotations' }],
    ['an export', '/admin/reports/export', { report: 'quotations' }], ['the saved views', '/admin/reports/views']]) {
    r = await call(noReports, path, body);
    check(`without Reports ${what} is refused in words`, inWords(r, '"Reports"'), say(r));
  }
  r = await call(await only('reports.view'), '/admin/reports/catalog');
  check('with it alone: the hub opens, with the reports the other ticks give (none)', r.status === 200 && r.body.reports?.length === 0, say(r));
  r = await call(await login('sales', [V2, 'reports.view', 'quotations.view']), '/admin/reports/catalog');
  check('and with quotations: the sales reports', r.status === 200 && r.body.reports?.some((x) => x.key === 'quotations') && !r.body.reports?.some((x) => x.key === 'invoices'), say(r));
  const noDocs = await without('documents.view', 'sales', SALES_TICKS);
  r = await call(noDocs, '/admin/documents');
  check('without Documents the library is refused in words', inWords(r, '"Documents"'), say(r));
  r = await call(noDocs, '/admin/documents?linkType=booking&linkId=B1');
  check('but the files of a booking open where the booking does', r.status === 200 && r.body.docs?.length === 1, say(r));
  check('with it alone: the library', (await call(await only('documents.view'), '/admin/documents')).status === 200);
}

console.log('\n7. a riyal payment belongs to Accounts and the CEO');
{
  const settle = (as) => call(as, '/admin/fx/settle', { invoiceId: 'nope', receivedFx: 1, method: 'Cash' });
  for (const [who, as] of [['a seller with accounts.post left on him', LEFTOVER], ['the Admin (Manager)', MANAGER], ['a never configured login', NEVER], ['a seller', SELLER]]) {
    const r = await settle(as);
    check(`${who} is refused in words`, inWords(r, 'Only Accounts'), say(r));
  }
  for (const [who, as] of [['Accounts', ACC], ['the Accounts desk by name', DESK], ['the CEO', CEO], ['Accounts saved by the module with "Post vouchers and receipts"', await login('accounts', [V2, 'accounts.view', 'accounts.post'])],
    ['Accounts saved before it without that tick, as before', await login('accounts', ['accounts.view', 'invoices.view'])]]) {
    const r = await settle(as);
    check(`${who} is past the gate`, r.status !== 403 && r.status !== 401, say(r));
  }
  for (const [who, as] of [['Accounts', await login('accounts', [V2, 'accounts.view', 'invoices.view'])], ['the desk of a seller', await login('sales', [V2, 'accounts.desk', 'accounts.view'])]]) {
    const r = await settle(as);
    check(`${who}, saved by the module without "Post vouchers and receipts": refused in words`, inWords(r, '"Post vouchers and receipts"'), say(r));
  }
}

console.log('\n8. the finance side of the reports');
{
  const run = (as, report) => call(as, '/admin/reports/run', { report });
  for (const [who, as] of [['a seller', SELLER], ['the Admin (Manager)', MANAGER], ['a hotels login', HOTELS], ['a seller with finance ticks but no reports', LEFTOVER]]) {
    for (const report of ['invoices', 'receivables', 'collections', 'vendorPayments']) {
      const r = await run(as, report);
      check(`${who}: ${report} is refused in words`, inWords(r), say(r));
    }
    const c = await call(as, '/admin/reports/catalog');
    check(`${who}: none of them is in the list`, c.status === 200 && !c.body.reports?.some((x) => ['invoices', 'receivables', 'collections', 'vendorPayments'].includes(x.key)), say(c));
  }
  check('the seller keeps his sales reports', (await run(SELLER, 'quotations')).body.total === 1);
  const s = await call(SELLER, '/admin/reports/summary');
  check('and the summary carries no money of the books', s.status === 200 && !/receivable|collected|vendor/i.test(JSON.stringify(s.body)), say(s));
  for (const [who, as] of [['Accounts', ACC], ['the Accounts desk by name', DESK], ['the CEO', CEO]]) {
    const all = await Promise.all(['invoices', 'receivables', 'collections', 'vendorPayments'].map((x) => run(as, x)));
    check(`${who} opens all four`, all.every((r) => r.status === 200) && all[0].body.total >= 4 && all[2].body.total === 1, all.map(say).join(' | '));
  }
  const mine = await run(REPORTER, 'invoices');
  check('financial reports by name: the register of the own invoices', mine.status === 200 && mine.body.total === 1 && mine.body.rows[0].number === 'MF-INV-20261218-0004', say(mine));
  check('and never the company\'s money', (await run(REPORTER, 'collections')).status === 403 && (await run(REPORTER, 'vendorPayments')).status === 403);
}

console.log('\n9. a saved report that arrives by e-mail');
{
  const view = (id, owner, report) => db.doc(`reportViews/${id}`).set({ name: `View ${id}`, report, filters: {}, frequency: 'daily', emails: [owner], owner, ownerName: 'x', lastSentDay: '' });
  await view('v1', SELLER, 'invoices');
  await view('v2', MANAGER, 'collections');
  await view('v3', ACC, 'collections');
  await view('v4', SELLER, 'quotations');
  const gone = await without('reports.view', 'sales', SALES_TICKS);
  await view('v5', gone, 'quotations');
  sentMail.length = 0;
  const out = await app.locals.runScheduledReports();
  const err = (id) => String((db.store.get(`reportViews/${id}`) || {}).lastError || '');
  check('two go out: Accounts\' own and a sales report', out.sent === 2 && out.failed === 3, JSON.stringify(out));
  check('a seller\'s invoice register no longer does, and says why', /cannot open|does not have/.test(err('v1')), err('v1'));
  check('nor the collections of a Manager', /cannot open|does not have/.test(err('v2')), err('v2'));
  check('nor anything of a login without Reports', /"Reports"/.test(err('v5')), err('v5'));
  const r = await call(SELLER, '/admin/reports/views', { name: 'Again', report: 'receivables', filters: {}, frequency: 'none', emails: [] });
  check('and such a view cannot be saved again', r.status === 403, say(r));
}

console.log('\n10. overdue and the report by currency');
{
  const overdue = (as) => call(as, '/admin/overdue'), currency = (as) => call(as, `/admin/fx/report?from=${day(-30)}&to=${day(0)}`);
  check('overdue: the Accounts desk by name is let in', (await overdue(DESK)).status === 200);
  check('overdue: Accounts, the Manager and the CEO as before', (await overdue(ACC)).status === 200 && (await overdue(MANAGER)).status === 200 && (await overdue(CEO)).status === 200);
  check('overdue: a seller is refused', inWords(await overdue(SELLER)));
  const opsAdmin = await login('operations', OPS_TICKS, { role: 'deptAdmin' });
  const r = await currency(opsAdmin);
  check('report by currency: not for an Operations Department Admin', inWords(r), say(r));
  check('report by currency: Accounts, the desk by name, the Manager and the CEO as before', (await Promise.all([ACC, DESK, MANAGER, CEO].map(currency))).every((x) => x.status === 200));
  check('report by currency: a seller is refused', (await currency(SELLER)).status === 403);
}

console.log('\n11. a statement by e-mail and on WhatsApp');
{
  const mail = (kind) => ({ kind, number: 'ST-1', to: 'someone@example.test', customerName: 'x', attachment: { filename: 'a.pdf', base64: Buffer.from('%PDF-1.4 x').toString('base64') } });
  const send = (as, kind) => call(as, '/admin/send-document-email', mail(kind));
  const agent = await only('statements.agent'), customer = await only('statements.customer'), vendor = await only('statements.vendor');
  const none = await without(['statements.agent', 'statements.customer', 'statements.vendor'], 'sales', [...SALES_TICKS, 'accounts.view', 'accounts.reports']);
  for (const [as, who, can] of [[agent, 'agent statements', ['accountStatement', 'agentStatement']], [customer, 'customer statements', ['accountStatement', 'customerStatement']],
    [vendor, 'vendor statements', ['vendorStatement']], [none, 'no statements', []]]) {
    for (const kind of ['accountStatement', 'agentStatement', 'customerStatement', 'vendorStatement']) {
      const r = await send(as, kind);
      check(`e-mail, ${who}: ${kind} ${can.includes(kind) ? 'goes' : 'is refused in words'}`, can.includes(kind) ? r.status === 200 : inWords(r, 'statements"'), say(r));
    }
  }
  check('the history of the sends follows', (await call(agent, '/admin/document-emails?kind=agentStatement&number=ST-1')).body.sends?.length === 1
    && inWords(await call(none, '/admin/document-emails?kind=agentStatement&number=ST-1')));
  check('and the mailboxes open to the holder', (await call(agent, '/admin/mailboxes')).status === 200);
  check('a seller saved before sends the same as yesterday', (await send(SELLER, 'accountStatement')).status === 200 && (await send(SELLER, 'invoice')).status === 200);
  check('nobody but the CEO and Accounts sends a vendor statement', (await send(SELLER, 'vendorStatement')).status === 403 && (await send(MANAGER, 'vendorStatement')).status === 403
    && (await send(NEVER, 'vendorStatement')).status === 403 && (await send(ACC, 'vendorStatement')).status === 200 && (await send(CEO, 'vendorStatement')).status === 200);
  // 503 = past the gate: no company number is set up in this rig.
  const wa = (as, extra) => call(as, '/admin/whatsapp/send', { to: '0300-1234567', message: 'Your statement', ...extra });
  check('WhatsApp: the holder of a statement sends it', (await wa(agent, { kind: 'agentStatement' })).status === 503 && (await wa(vendor, { kind: 'vendorStatement' })).status === 503);
  let r = await wa(none, { kind: 'agentStatement' });
  check('WhatsApp: without the option refused in words', inWords(r, '"Agent statements"'), say(r));
  r = await wa(agent, { kind: 'vendorStatement' });
  check('WhatsApp: an agent holder sends no vendor statement', inWords(r, '"Vendor statements"'), say(r));
  r = await wa(none, { label: 'Statement of Al Noor Travels', filename: 'statement-Al Noor Travels.pdf' });
  check('WhatsApp: an open tab without the kind is known by its label', inWords(r, 'statements"'), say(r));
  // The browser says what the paper is: a statement is one by any of its names, and a statement tick sends nothing else.
  for (const [what, body] of [['called an invoice', { kind: 'invoice', label: 'Statement of Al Noor Travels' }], ['by another label', { label: 'Agent statement' }], ['by its file name', { label: 'Paper', filename: 'Vendor-statement.pdf' }]]) {
    r = await wa(none, body);
    check(`WhatsApp: a statement ${what} needs its option`, inWords(r, 'statements"'), say(r));
  }
  for (const [who, as] of [['agent', agent], ['customer', customer], ['vendor', vendor]]) {
    r = await wa(as, { kind: 'invoice', label: 'Invoice MF-INV-1' });
    check(`WhatsApp: "${who} statements" alone sends no other paper`, inWords(r, '"Invoices & Receipts"'), say(r));
    r = await wa(as, { label: 'Hello' });
    check('nor a message of its own', inWords(r), say(r));
  }
  check('WhatsApp: a reminder of Accounts goes as before', (await wa(ACC, { label: 'Reminder to Al Noor Travels' })).status === 503);
  check('WhatsApp: an invoice goes as before', (await wa(none, { label: 'Invoice MF-INV-1' })).status === 503 && (await wa(SELLER, { label: 'Invoice MF-INV-1' })).status === 503);
}

console.log('\n12. messages for Accounts');
{
  const people = [{ email: 'a@example.test', department: 'accounts', enabled: true }, { email: 'd@example.test', department: 'sales', enabled: true, perms: { 'accounts.desk': true } },
    { email: 's@example.test', department: 'sales', enabled: true, perms: { 'accounts.view': true } }, { email: 'off@example.test', department: 'sales', enabled: false, perms: { 'accounts.desk': true } }];
  const to = (id, ctx) => events.resolveRecipients(id, people, ctx).map((p) => p.email).join(' ');
  const accountsEvent = events.EVENTS.find((e) => e.audience === events.AUDIENCE.ACCOUNTS);
  check('an Accounts event reaches the department and the desk by name', to(accountsEvent.id, {}) === 'a@example.test d@example.test', to(accountsEvent.id, {}));
  check('so does a message to the department Accounts', to('general', { dept: 'accounts' }) === 'a@example.test d@example.test', to('general', { dept: 'accounts' }));
  check('a message by name goes to that person only', to('general', { dept: 'accounts', toEmail: 's@example.test' }) === 's@example.test');
  const bells = (mail) => [...db.store.entries()].filter(([k, v]) => k.startsWith('notifications/') && v.toEmail === mail);
  // As the server does: the message is queued, and the listener delivers it.
  const tell = async (n) => {
    await outbox.queueStaffNotification(db, n);
    const ref = db.doc(`notificationOutbox/${n.key}`);
    await outbox.deliverOutbox(db, null, (await ref.get()).data(), ref, { sendWhatsApp: async () => ({ ok: true }), twilioConfig: async () => ({}) });
  };
  await tell({ title: 'Bill due', body: 'x', dept: 'accounts', key: 'acc_1' });
  check('the bell: a copy by name for the desk outside Accounts, because the database shows others only their own department', bells(DESK).length === 1
    && bells(DESK)[0]?.[1].title === 'Bill due' && bells(DESK)[0]?.[1].dept === 'accounts', JSON.stringify(bells(DESK)));
  check('and for nobody else', bells(ACC).length === 0 && bells(LEFTOVER).length === 0 && bells(MANAGER).length === 0);
  await tell({ title: 'Bill due', body: 'x', dept: 'accounts', key: 'acc_1' });
  check('the same news is not copied twice', bells(DESK).length === 1);
  await tell({ title: 'To the hotels desk', body: 'x', dept: 'hotels', key: 'h_1' });
  await tell({ title: 'For Accounts by name', body: 'x', dept: 'accounts', toEmail: ACC, key: 'n_1' });
  check('another department\'s message is not copied, nor one with a name on it', bells(DESK).length === 1);
  // Everywhere on the server a login is known by the name its record is filed under. A record may have an address in a field of its own too: it does not count here either.
  const two = await login('sales', SALES_TICKS, { email: CEO, fcmTokens: ['phone of two addresses'] });
  const heard = async (key, dept) => {
    const phones = [];
    await outbox.queueStaffNotification(db, { title: 'A new enquiry', event: 'lead.new', dept, key });
    const ref = db.doc(`notificationOutbox/${key}`);
    await outbox.deliverOutbox(db, { sendEachForMulticast: async ({ tokens }) => { phones.push(...tokens); return { successCount: tokens.length, failureCount: 0 }; } },
      (await ref.get()).data(), ref, { sendWhatsApp: async () => ({ ok: true }), twilioConfig: async () => ({}) });
    return { phones, to: (await ref.get()).data().recipients };
  };
  const hotels = await heard('lead_h', 'hotels'), sales = await heard('lead_s', 'sales');
  check('a record with a second address in it hears its own department, under the name it is filed under', sales.to.includes(two) && sales.phones.includes('phone of two addresses'), JSON.stringify(sales).replaceAll(CEO, 'an owner'));
  check('and no other', !hotels.to.includes(two) && !hotels.phones.length && hotels.to.includes(HOTELS), JSON.stringify(hotels).replaceAll(CEO, 'an owner'));
  // The morning reminders write straight into the bell.
  const roe = await require('../../functions/roe-reminder.js').runRoeReminder(db, { now: new Date(`${day(1)}T07:00:00Z`) });
  check('a morning reminder to Accounts reaches the desk too', roe.sent === true && bells(DESK).length === 2, JSON.stringify([roe, bells(DESK).length]));
}

{
  // The route rings the department; the listener copies it for the desk (desknotices.test.mjs).
  const { paymentNotice } = require('../../functions/desk-notices.js');
  const done = await call(SELLER, '/admin/payments/submit', pay({ amountPkr: 1250 }));
  const rung = [...db.store.values()].find((v) => v && v.event === 'payment.submitted' && /1,250/.test(v.body));
  const copy = paymentNotice(db.store.get(`paymentSubmissions/${done.body.id}`));
  check('"Payment waiting to verify": the copy for the desk says what the department reads', !!rung && Object.entries(copy).every(([k, v]) => rung[k] === v), `${JSON.stringify(rung)} ${JSON.stringify(copy)}`);
}

console.log('\n12b. adding a vendor by name, from the form of a booking or a cost');
{
  const usual = (d) => access.OPTIONS.filter((o) => !o.cost && (o.usual.includes(d) || o.usual.includes('*'))).flatMap((o) => o.keys);
  for (const [who, as, may] of [['Operations with its usual options, saved by the module', await login('operations', [V2, ...usual('operations')]), true], ['the hotels desk, the same', await login('hotels', [V2, ...usual('hotels')]), true],
    ['Sales, the same', await login('sales', [V2, ...usual('sales')]), false], ['Operations with an empty list, saved before', await login('operations', {}), true]]) {
    const list = await call(as, '/admin/vendor-names'), add = await call(as, '/admin/vendor-names', { name: `Vendor of ${as.split('@')[0].slice(3)}`, service: 'hotel' });
    check(`${who}: ${may ? 'may' : 'may not'}`, list.body.canAdd === may && (may ? add.status === 200 : inWords(add)), `${say(list)} ${say(add)}`);
  }
}

console.log('\n13. what stays open when every finance window is hidden');
{
  const bare = await login('sales', [V2, ...SALES_TICKS]); // no new option at all
  await invoice('MF-INV-20261218-0009', 'AG1', 'Al Noor Travels', 'sales', bare, 30000);
  for (const [what, path, body] of [['the books\' state', '/admin/books'], ['the day\'s rates', '/admin/fx/overview'], ['the rate of a document', `/admin/fx/rate?currency=SAR&date=${day(0)}`],
    ['the rate stamped on a save', '/admin/fx/apply', { currency: 'SAR', date: day(0) }], ['the own approvals', '/admin/approvals'],
    ['asking for an approval', '/admin/approvals', { type: 'discount', recordId: 'MF-INV-20261218-0001', number: 'x', amountPkr: 2000000, summary: 'Discount', payload: { discountPkr: 2000000 } }],
    ['the history of an invoice', '/admin/record-history?id=x'], ['a new invoice number', '/admin/next-invoice-number', {}], ['posting the own sale', '/admin/invoice-ledger', { id: 'MF-INV-20261218-0009' }],
    ['the status of the own invoice', '/admin/transaction-status?invoice=MF-INV-20261218-0001'], ['the payments of the own invoice', '/admin/payments?invoice=MF-INV-20261218-0001']]) {
    const r = await call(bare, path, body);
    check(`${what} answers`, r.status === 200, say(r));
  }
  check('Operations too gets the rate and the approvals of its forms', (await call(OPS, '/admin/fx/overview')).status === 200 && (await call(OPS, `/admin/fx/rate?currency=SAR&date=${day(0)}`)).status === 200);
}

console.log('\n14. logins saved before the module');
{
  check('a seller: his statements, his hand-in, his names', (await accountsOf(SELLER)) === 'Al Noor Travels, Bilal Hussain'
    && (await call(SELLER, '/admin/payments/submit', pay())).status === 200 && (await call(SELLER, '/admin/posting/import', { service: 'visa', source: 'x', table: TABLE, dryRun: true })).status === 200);
  check('Operations: the names of every service', (await call(OPS, '/admin/posting/rows?service=hotel')).status === 200);
  const all = 'Al Noor Travels, Bilal Hussain, Madina Travel, New Person'; // the last one came in with section 5
  check('Accounts: every account, posting', (await accountsOf(ACC)) === all && (await call(ACC, '/admin/posting/rows?service=visa')).body.canPost === true);
  const clerk = await login('accounts', ['accounts.view', 'invoices.view', 'bookings.view']);
  const rows = await call(clerk, '/admin/posting/rows?service=visa');
  check('an Accounts login without "Post vouchers and receipts" still posts and imports nothing', rows.status === 200 && rows.body.canPost === false && rows.body.canImport === false, say(rows));
  check('the Manager: statements, names and posting as before', (await accountsOf(MANAGER)) === all
    && (await call(MANAGER, '/admin/posting/rows?service=visa')).body.canPost === true && (await call(MANAGER, '/admin/visa-travel')).status === 200);
  const taken = await login('sales', { 'posting.post': false }, { role: 'systemAdmin' });
  const r = await call(taken, '/admin/posting/post', { ids: [ALI], agentId: 'AG1' });
  check('until the CEO takes posting away: then he is refused in words', inWords(r), say(r));
  check('a never configured seller: the usual of Sales', (await call(NEVER, '/admin/statement-accounts')).status === 200 && (await call(NEVER, '/admin/payments/submit', pay())).status === 200);
  check('a never configured HR login: not everything any more', inWords(await call(NEVER_HR, '/admin/statement-accounts')) && inWords(await call(NEVER_HR, '/admin/posting/import', { service: 'visa', table: TABLE })));
  const viewer = await login('sales', ['crm.view', 'invoices.view', 'bookings.view', 'quotations.view']);
  check('a viewer opens statements and reads no passports of the Posting Center', (await call(viewer, '/admin/statement-accounts')).status === 200
    && inWords(await call(viewer, '/admin/posting/rows?service=visa')));
}

console.log('\n15. only a listed owner login is the CEO, whatever a record says of itself');
{
  // The database lets the Admin (Manager) open a record with any department on it, so the server does not believe that word.
  const lo = require('../../functions/lead-ownership.js');
  const { viewerScope } = require('../../functions/staff-scope.js');
  for (const department of ['super', 'superAdmin']) {
    const bare = await login(department, {}), busy = await login(department, ['bookings.view', 'bookings.update', 'quotations.view', 'invoices.view', 'invoices.create']);
    for (const report of ['vendorPayments', 'collections', 'invoices']) {
      const r = await call(busy, '/admin/reports/run', { report });
      check(`a record "${department}": the report ${report} is refused in words`, inWords(r), say(r));
    }
    check('purchase costs and vendors stay closed', (await call(busy, '/admin/quotation-vendors')).status === 403 && !access.holds(db.store.get(`staff/${busy}`), 'costs.view'));
    check('statements: the accounts he invoiced himself, none', (await accountsOf(busy)) === '', await accountsOf(busy));
    for (const [what, path, body] of [['passing a paper', '/admin/bookings/doc-pass', { number: 'x', keys: ['a'], pass: true }], ['passing a status', '/admin/bookings/status-pass', { number: 'x' }],
      ['deleting a booking', '/admin/bookings/delete', { numbers: ['x'] }]]) {
      const r = await call(busy, path, body);
      check(`${what} is refused in words`, inWords(r, 'Only the CEO'), say(r));
    }
    check('a colleague\'s sale is not his to post', (await call(busy, '/admin/invoice-ledger', { id: 'MF-INV-20261218-0003' })).status !== 200);
    const staff = db.store.get(`staff/${busy}`), scope = viewerScope({ email: busy, staff });
    check('no colleague\'s quotation or lead opens', !scope.isAdmin && !scope.isOwner && !lo.leadCaller(busy, staff).manager);
    check('and no message to another department', events.resolveRecipients('general', [{ email: busy, ...staff }], { dept: 'hotels' }).length === 0);
  }
  check('the listed login keeps all of it', (await call(CEO, '/admin/reports/run', { report: 'vendorPayments' })).status === 200 && (await call(CEO, '/admin/quotation-vendors')).status === 200
    && (await accountsOf(CEO)).split(', ').length === 4 && (await call(CEO, '/admin/invoice-ledger', { id: 'MF-INV-20261218-0003' })).status === 200);
  check('and hears every message, whatever his own record says', events.resolveRecipients('general', [{ email: CEO, department: 'sales', enabled: true }], { dept: 'hotels' }).length === 1);
}

srv.close();
console.log(`\naccessgates: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
