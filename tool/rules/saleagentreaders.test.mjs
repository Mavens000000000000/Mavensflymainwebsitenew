/**
 * The secondary readers of an invoice's sale agent (owner, 19 Dec 2026):
 * the payment status of an invoice and the Invoice Register follow the
 * same rule as Sales performance (functions/sale-agent.js). An invoice
 * names its sale agent; an older invoice without one counts for its
 * maker only if that person is a sale agent today, else nobody ("Sale
 * agent not set"). Made-up people only.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/saleagentreaders.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const ps = require('../../functions/payment-submissions.js');
const mr = require('../../functions/management-reports.js');
const sa = require('../../functions/sale-agent.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const ACC = 'nida.accounts@example.test', SANA = 'sana.sales@example.test';
const CEO = 'chief.office@example.test';
const staff = {
  [ACC]: { name: 'Nida Akram', department: 'accounts', enabled: true, permsConfigured: true, perms: {} },
  [SANA]: { name: 'Sana Khalid', department: 'sales', enabled: true, permsConfigured: true, perms: {} },
  [CEO]: { name: 'Chief Office', department: 'super', enabled: true, permsConfigured: true, perms: {} },
};
const base = { number: 'MF-INV-20261219-0001', kind: 'invoice', status: 'unpaid',
  customerName: 'Al Noor Travels', items: [{ title: 'Umrah visa', qty: 1, unitPkr: 45000 }], paidPkr: 0 };
const see = { finance: true, costs: false, profit: false };
const salesperson = (inv, people = staff) =>
  ps.transactionStatus(inv, [], [], null, see, people).salesperson;

console.log('\npayment status: who the salesperson is');
check('an invoice Accounts posted for Sana names Sana',
  salesperson({ ...base, saleAgent: SANA, createdBy: SANA, enteredBy: ACC, postedBy: ACC }) === SANA);
check('the sale agent key wins where createdBy says something else, in lower case',
  salesperson({ ...base, saleAgent: ' Sana.Sales@Example.test ', createdBy: ACC }) === SANA);
check('the office\'s own sale names nobody, never the Accounts login',
  salesperson({ ...base, saleAgent: '', createdBy: ACC }) === '');
check('an older invoice Accounts raised names nobody (sale agent not set), never the Accounts login',
  salesperson({ ...base, createdBy: ACC }) === '');
check('an older invoice a sale agent raised keeps that sale agent',
  salesperson({ ...base, createdBy: SANA }) === SANA);
check('a sale agent that is not text is read as an older invoice',
  salesperson({ ...base, saleAgent: null, createdBy: SANA }) === SANA &&
  salesperson({ ...base, saleAgent: null, createdBy: ACC }) === '');
check('no staff given: an older invoice names nobody rather than whoever raised it',
  ps.transactionStatus({ ...base, createdBy: ACC }, [], [], null, see).salesperson === '');
check('the rest of the status is unchanged', ps.transactionStatus({ ...base, saleAgent: SANA, createdBy: SANA }, [], [], null, see, staff)
  .badges.payment === 'Unpaid');
{
  const kinds = [{ ...base, createdBy: ACC }, { ...base, createdBy: SANA }, { ...base, saleAgent: '', createdBy: ACC },
    { ...base, saleAgent: SANA, createdBy: SANA }];
  check('payment status and the Sales performance rule agree on all four kinds',
    kinds.every((i) => salesperson(i) === sa.effectiveSaleAgent(i, staff)));
}

console.log('\nInvoice Register and Receivables: the Sale agent column');
const inv = (number, o) => ({ number, kind: 'invoice', customerName: 'Al Noor', dept: 'visas',
  createdAt: '2026-12-11T06:00:00.000Z', status: 'unpaid', items: [{ qty: 1, unitPkr: 45000 }], paidPkr: 0, ...o });
const data = { invoices: [inv('OLD-ACC', { createdBy: ACC }), inv('OLD-SANA', { createdBy: SANA }),
  inv('NEW-OFFICE', { saleAgent: '', createdBy: ACC, enteredBy: ACC }),
  inv('NEW-SANA', { saleAgent: SANA, createdBy: SANA, enteredBy: ACC })], staff };
const ceo = { email: CEO, name: 'CEO', department: 'super', isAdmin: true, hasIdentity: true };
let r = mr.run('invoices', data, ceo, {}, { today: '2026-12-19', sort: { key: 'number', dir: 'asc' } });
const col = Object.fromEntries(r.rows.map((x) => [x.number, x.staff]));
check('an older invoice Accounts raised reads "Sale agent not set"', col['OLD-ACC'] === 'Sale agent not set', JSON.stringify(col));
check('an older invoice Sana raised names Sana', col['OLD-SANA'] === SANA);
check('the office sale says so', col['NEW-OFFICE'] === 'No sale agent (office sale)');
check('a named sale agent is named', col['NEW-SANA'] === SANA);
check('the filter never offers the Accounts login', !r.options.staff.includes(ACC), r.options.staff.join('|'));
r = mr.run('invoices', data, ceo, {}, { today: '2026-12-19', filters: { staff: ACC } });
check('filtering by the Accounts login finds nothing', r.total === 0);
r = mr.run('invoices', data, ceo, {}, { today: '2026-12-19', filters: { staff: 'Sale agent not set' } });
check('filtering by "Sale agent not set" finds the older Accounts invoice', r.total === 1 && r.rows[0].number === 'OLD-ACC');
r = mr.run('receivables', data, ceo, {}, { today: '2026-12-19', filters: { staff: SANA } });
check('Receivables: Sana has her older and her named invoice', r.total === 2);

console.log('\nthe real routes read the staff records');
const db = memDb();
const { createApp } = require('../../server/app.js');
const { mountReports } = require('../../server/reports.js');
let who = '';
const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
  auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
const srv = await new Promise((res) => { const s = app.listen(0, '127.0.0.1', () => res(s)); });
const url = `http://127.0.0.1:${srv.address().port}`;
const call = async (as, path) => {
  who = as;
  const res = await fetch(`${url}${path}`, { headers: { Authorization: 'Bearer x' } });
  return { status: res.status, body: await res.json().catch(() => ({})) };
};
for (const [e, d] of Object.entries(staff)) await db.doc(`staff/${e}`).set(d);
for (const i of data.invoices) await db.doc(`invoices/${i.number}`).set(i);
for (const [n, want] of [['OLD-ACC', ''], ['OLD-SANA', SANA], ['NEW-OFFICE', ''], ['NEW-SANA', SANA]]) {
  const got = await call(ACC, `/admin/transaction-status?invoice=${n}`);
  const sp = got.body && got.body.status ? got.body.status.salesperson : undefined;
  check(`/admin/transaction-status ${n}: salesperson ${want ? 'is the sale agent' : 'is nobody'}`,
    got.status === 200 && sp === want, `${got.status} ${sp === ACC ? '<accounts addr>' : JSON.stringify(sp)}`);
}
srv.close();
{
  const routes = {};
  const fake = { use() {}, get(p, fn) { routes[`GET ${p}`] = fn; }, post(p, fn) { routes[`POST ${p}`] = fn; } };
  mountReports(fake, { express: { json: () => null }, db, log: { info() {}, warn() {}, error() {} },
    requireStaffAny: async () => ({ ok: true, email: CEO }), SUPER_ADMINS: [], now: () => new Date('2026-12-19T06:00:00Z') });
  let out = null;
  const res = { status(c) { this.code = c; return this; }, json(b) { out = { code: this.code, body: b }; } };
  await routes['POST /admin/reports/run']({ body: { report: 'invoices', sort: { key: 'number', dir: 'asc' } } }, res, (e) => { throw e; });
  const byNo = Object.fromEntries(((out && out.body.rows) || []).map((x) => [x.number, x.staff]));
  check('/admin/reports/run invoices: the older Accounts invoice is not set, the older Sana invoice is Sana\'s',
    out && out.code === 200 && byNo['OLD-ACC'] === 'Sale agent not set' && byNo['OLD-SANA'] === SANA,
    JSON.stringify(Object.keys(byNo)));
  check('and no staff record is sent to the browser', out && !('staff' in out.body) &&
    !JSON.stringify(out.body).includes('Nida Akram'));
}

console.log(`\nsaleagentreaders: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
