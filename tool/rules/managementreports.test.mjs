/**
 * Management reports: server-side filters, totals, drill-down groups,
 * who may run what, CSV, saved views and the scheduled email.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/managementreports.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const mr = require('../../functions/management-reports.js');
const { createApp } = require('../../server/app.js');
const { mountReports } = require('../../server/reports.js');
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const scope = (o = {}) => ({ email: 'ceo@mf.dev', name: 'CEO', department: 'super', isOwner: !o.department, isAdmin: true, hasIdentity: true, ...o });
const sana = scope({ email: 'sana@mf.dev', name: 'Sana', department: 'sales', isAdmin: false });
const salesPerms = { 'quotations.view': true };
const q = (number, o = {}) => ({ number, date: '2026-12-05', customer: 'Ali', type: 'UMR', clientType: 'B2C', totalPax: 2, netTotalPkr: 100000, status: 'Sent', preparedBy: 'Sana', createdBy: 'sana@mf.dev', quotation: {}, ...o });
const data = {
  quotations: [
    q('Q1'), q('Q2', { status: 'Confirmed', netTotalPkr: 250000 }),
    q('Q3', { clientType: 'B2B', type: 'TKT', preparedBy: 'Bilal', createdBy: 'bilal@mf.dev', status: 'Confirmed', netTotalPkr: 400000, quotation: { agent: { name: 'Al Noor' } } }),
    q('Q4', { clientType: 'B2B', date: '2026-11-20', preparedBy: 'Bilal', createdBy: 'bilal@mf.dev', quotation: { agent: { name: 'Al Noor' } } }),
    q('Q5', { status: 'Cancelled', netTotalPkr: 900000 }),
  ],
  invoices: [
    { number: 'INV-1', kind: 'invoice', customerName: 'Ali', dept: 'sales', createdBy: 'sana@mf.dev', createdAt: '2026-12-01T06:00:00.000Z', status: 'partial', paidPkr: 4000, items: [{ qty: 2, unitPkr: 5000 }], taxPkr: 500 },
    { number: 'INV-2', kind: 'invoice', customerName: 'Zed', dept: 'visas', createdBy: 'v@mf.dev', createdAt: '2026-12-10T06:00:00.000Z', status: 'paid', paidPkr: 9000, items: [{ qty: 1, unitPkr: 9000 }] },
    { number: 'RCP-1', kind: 'receipt', customerName: 'Ali', dept: 'sales', createdBy: 'sana@mf.dev', createdAt: '2026-12-02T06:00:00.000Z', items: [] },
  ],
  txns: [
    { refNo: 'RV-1', voucher: 'receipt', date: '2026-12-03T06:00:00.000Z', amountPkr: 4000, partyId: 'P1', createdBy: 'acc@mf.dev' },
    { refNo: 'BL-1', voucher: 'bill', date: '2026-12-04T06:00:00.000Z', amountPkr: 7000, partyId: 'V1', createdBy: 'acc@mf.dev' },
    { refNo: 'RV-2', voucher: 'receipt', date: '2026-12-04T06:00:00.000Z', amountPkr: 1000, partyId: 'P1', voided: true },
  ],
  parties: { P1: { name: 'Ali' }, V1: { name: 'Hotel Vendor' } },
};
const T = '2026-12-14';

console.log('\n1. filters, totals and paging are worked out on the server');
{
  let r = mr.run('quotations', data, scope(), {}, { today: T });
  check('the CEO reads every quotation, newest first, with totals', r.ok && r.total === 5 && r.totals.valuePkr === 1750000 && r.rows[0].date >= r.rows[4].date);
  r = mr.run('quotations', data, scope(), {}, { today: T, filters: { from: '2026-12-01', to: '2026-12-31', status: 'confirmed' } });
  check('date range and status narrow it', r.total === 2 && r.totals.valuePkr === 650000);
  r = mr.run('quotations', data, scope(), {}, { today: T, filters: { agent: 'Al Noor', clientType: 'b2b' } });
  check('agent and client type narrow it', r.total === 2 && r.rows.every((x) => x.agent === 'Al Noor'));
  r = mr.run('quotations', data, scope(), {}, { today: T, filters: { search: 'q3' } });
  check('search finds a number', r.total === 1 && r.rows[0].number === 'Q3' && r.rows[0].service === 'Air Ticket');
  r = mr.run('quotations', data, scope(), {}, { today: T, pageSize: 2, page: 2, sort: { key: 'valuePkr', dir: 'desc' } });
  check('a page is a slice; totals stay those of the whole result', r.rows.length === 2 && r.pages === 3 && r.totals.valuePkr === 1750000 && r.rows[0].valuePkr === 250000);
  check('the choices of a filter come from the rows the login may read', r.options.staff.join() === 'Bilal,Sana' && r.options.agent.join() === 'Al Noor');
  check('a row carries only the report\'s columns', !('by' in r.rows[0]) && 'id' in r.rows[0]);
}

console.log('\n2. who may run what');
{
  let r = mr.run('quotations', data, sana, salesPerms, { today: T });
  check('a salesperson reads their own quotations only', r.ok && r.total === 3 && r.rows.every((x) => x.staff === 'Sana') && r.options.staff.join() === 'Sana');
  check('with no quotation permission the report is refused', mr.run('quotations', data, sana, {}, { today: T }).status === 403);
  check('finance reports are refused to Sales', mr.run('collections', data, sana, salesPerms, { today: T }).status === 403);
  check('and are not on its catalogue', !mr.catalog(sana, salesPerms).some((c) => ['collections', 'vendorPayments', 'invoices'].includes(c.key)) && mr.catalog(sana, salesPerms).some((c) => c.key === 'quotations'));
  const acc = scope({ email: 'acc@mf.dev', name: 'Acc', department: 'accounts', isAdmin: false });
  check('Accounts reads every invoice and the collections', mr.run('invoices', data, acc, {}, { today: T }).total === 2 && mr.run('collections', data, acc, {}, { today: T }).ok);
  // The register of invoices and what is outstanding are the Accounts
  // desk's (owner, 23 Dec); by name ("Financial reports") on own records.
  const claims = scope({ email: 'claims@mf.dev', name: 'Claims', department: 'super', isAdmin: false });
  check('a record that only calls itself the owner opens nothing', mr.catalog(claims, {}).length === 0 && mr.run('vendorPayments', data, claims, {}, {}).status === 403);
  const boss = scope({ email: 'boss@mf.dev', name: 'Boss', department: 'operations' });
  check('invoices alone do not open the register or the receivables', ['invoices', 'receivables'].every((k) => mr.run(k, data, sana, { 'invoices.view': true }, { today: T }).status === 403));
  check('nor does the role Admin (Manager), nor the company\'s money', ['invoices', 'receivables', 'collections', 'vendorPayments'].every((k) => mr.run(k, data, boss, {}, { today: T }).status === 403)
    && mr.run('quotations', data, boss, {}, { today: T }).total === 5);
  const byName = { 'invoices.view': true, 'accounts.reports': true };
  r = mr.run('invoices', data, sana, byName, { today: T });
  check('a salesperson with financial reports reads the invoices she made', r.total === 1 && r.rows[0].number === 'INV-1');
  check('…not a Sales colleague\'s', mr.run('invoices', data, { ...sana, email: 'bilal@mf.dev', name: 'Bilal' }, byName, { today: T }).total === 0);
  check('a service desk reads its department\'s', mr.run('invoices', data, { ...sana, email: 'x@mf.dev', name: 'X', department: 'visas' }, byName, { today: T }).total === 1);
  check('and never the company\'s money', mr.run('collections', data, sana, byName, { today: T }).status === 403);
  check('a login with no identity gets nothing', mr.run('quotations', data, null, {}, { today: T }).status === 403);
  check('an unknown report is refused', mr.run('nope', data, scope(), {}, {}).status === 400);
}

console.log('\n3. money reports');
{
  let r = mr.run('invoices', data, scope(), {}, { today: T });
  check('invoice total, paid and balance (a receipt is not an invoice)', r.total === 2 && r.totals.valuePkr === 19500 && r.totals.receivedPkr === 13000 && r.totals.remainingPkr === 6500);
  r = mr.run('receivables', data, scope(), {}, { today: T });
  check('receivables are the unpaid ones, with their age', r.total === 1 && r.rows[0].remainingPkr === 6500 && r.rows[0].ageDays === 13);
  r = mr.run('collections', data, scope(), {}, { today: T });
  check('collections name the payer and mark a voided receipt', r.total === 2 && r.rows.some((x) => x.customer === 'Ali' && x.status === 'Posted') && r.rows.some((x) => x.status === 'Voided'));
  r = mr.run('vendorPayments', data, scope(), {}, { today: T });
  check('vendor bills name the vendor', r.total === 1 && r.rows[0].customer === 'Hotel Vendor' && r.rows[0].status === 'Vendor Bill');
}

{
  const d2 = { quotations: [q('Q2', { status: 'Confirmed', netTotalPkr: 250000, paymentReceivedPkr: 100000, remainingPkr: 150000 })],
    bookings: [{ id: 'B1', number: 'B1', quotationNo: 'Q2', customer: 'Ali', type: 'UMR', clientType: 'B2C', totalPax: 2, takeOff: '2027-01-10', confirmationDate: '2026-12-06T10:00:00.000Z', status: 'Confirmed', paymentStatus: 'Partial', preparedBy: 'Sana' }] };
  const r = mr.run('bookings', d2, scope(), {}, { today: T, filters: { from: '2026-12-01', to: '2026-12-31' } });
  check('a booking is dated by its confirmation and takes its money from its quotation', r.total === 1 && r.rows[0].date === '2026-12-06' && r.rows[0].travel === '2027-01-10' && r.rows[0].valuePkr === 250000 && r.totals.remainingPkr === 150000 && r.rows[0].payment === 'Partial');
  check('the salesperson who prepared it reads it; a colleague does not', mr.run('bookings', d2, sana, salesPerms, { today: T }).total === 1 && mr.run('bookings', d2, { ...sana, name: 'Bilal', email: 'bilal@mf.dev' }, salesPerms, { today: T }).total === 0);
}

console.log('\n4. grouped reports and their drill-down');
{
  let r = mr.run('agentBusiness', data, scope(), {}, { today: T });
  check('agent business counts B2B only, with conversion', r.total === 1 && r.rows[0].name === 'Al Noor' && r.rows[0].count === 2 && r.rows[0].confirmed === 1 && r.rows[0].conversion === 50 && r.rows[0].confirmedPkr === 400000);
  check('and says which report and filter a row opens', r.drill.report === 'quotations' && r.drill.filter === 'agent');
  r = mr.run('staffSales', data, scope(), {}, { today: T });
  check('sales by employee leaves cancelled quotations out', r.total === 2 && r.rows.find((x) => x.name === 'Sana').count === 2 && r.totals.count === 4);
  r = mr.run('serviceMix', data, scope(), {}, { today: T, filters: { from: '2026-12-01' } });
  check('sales by service, in a date range', r.rows.find((x) => x.name === 'Air Ticket').confirmedPkr === 400000 && r.totals.count === 3);
  const drilled = mr.run('quotations', data, scope(), {}, { today: T, filters: { staff: 'Sana' } });
  check('the drill-down rows add up to the group', drilled.total === 3);
}

console.log('\n4b. the dashboard figures');
{
  const s = mr.summary(data, scope(), {}, T);
  check('sales this month against last month, cancelled left out', s.sales.thisMonth.count === 3 && s.sales.thisMonth.quotedPkr === 750000 && s.sales.thisMonth.confirmedPkr === 650000 && s.sales.thisMonth.conversion === 66.7 && s.sales.lastMonth.count === 1 && s.sales.lastMonth.confirmedPkr === 0);
  check('confirmed value by service and the top agents', s.byService.rows[0].name === 'Air Ticket' && s.byService.rows[0].valuePkr === 400000 && s.topAgents.rows.length === 1 && s.topAgents.rows[0].name === 'Al Noor');
  check('receivables aged into buckets that add up', s.receivables.totalPkr === 6500 && s.receivables.ageing[0].valuePkr === 6500 && s.receivables.ageing.reduce((t, b) => t + b.valuePkr, 0) === s.receivables.totalPkr);
  check('collections count posted receipts only', s.collections.thisMonthPkr === 4000 && s.collections.lastMonthPkr === 0);
  const mine = mr.summary(data, sana, salesPerms, T);
  check('a salesperson gets her own sales and no finance figures', mine.sales.thisMonth.count === 2 && mine.sales.thisMonth.confirmedPkr === 250000 && !('collections' in mine) && !('receivables' in mine) && mine.topAgents.rows.length === 0);
  check('a login with no permission gets no figures', Object.keys(mr.summary(data, sana, {}, T)).join() === 'today' && Object.keys(mr.summary(data, null, {}, T)).join() === 'today');
}

console.log('\n5. CSV, saved views and schedules');
{
  const r = mr.run('quotations', { quotations: [q('Q1', { customer: '=HYPERLINK("x")' }), q('Q2', { customer: 'A, "B"' })] }, scope(), {}, { today: T, all: true });
  const csv = mr.toCsv(r);
  check('the CSV has a header, the rows and a totals line', csv.split('\r\n').length === 4 && /^Date,Quotation,Customer/.test(csv) && /TOTAL/.test(csv.split('\r\n')[3]));
  check('a formula cell is written as text and quotes are escaped', csv.includes('"\'=HYPERLINK(""x"")"') && csv.includes('"A, ""B"""'));
  check('a view needs a name and a known report', !mr.cleanView({ report: 'quotations' }).ok && !mr.cleanView({ name: 'x', report: 'nope' }).ok);
  check('a schedule needs somebody to send to', !mr.cleanView({ name: 'x', report: 'quotations', frequency: 'daily' }).ok);
  const v = mr.cleanView({ name: ' Monthly sales ', report: 'quotations', filters: { preset: 'thisMonth', status: 'Confirmed', evil: 'x' }, frequency: 'weekly', emails: 'A@mf.dev, a@mf.dev; bad' });
  check('a view keeps its known filters and clean emails', v.ok && v.view.name === 'Monthly sales' && !('evil' in v.view.filters) && v.view.emails.join() === 'a@mf.dev');
  check('presets resolve on the day they run', mr.presetRange('thisMonth', T).from === '2026-12-01' && mr.presetRange('lastMonth', T).to === '2026-11-30' && mr.presetRange('last7', T).from === '2026-12-08' && mr.presetRange('thisQuarter', T).from === '2026-10-01');
  check('daily is due once a day; weekly on Monday; monthly on the 1st', mr.isDue({ frequency: 'daily', lastSentDay: '2026-12-13' }, T) && !mr.isDue({ frequency: 'daily', lastSentDay: T }, T) && mr.isDue({ frequency: 'weekly' }, '2026-12-14') && !mr.isDue({ frequency: 'weekly' }, '2026-12-15') && mr.isDue({ frequency: 'monthly' }, '2026-12-01') && !mr.isDue({ frequency: 'none' }, T));
}

console.log('\n6. through the server');
const db = memDb();
let email = '';
const log = { info() {}, warn() {}, error() {} };
const app = createApp(db, { log, FieldValue: { delete: () => ({ __delete: true }) },
  auth: { verifyIdToken: async () => ({ email, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const base = `http://127.0.0.1:${srv.address().port}/admin/reports`;
const H = { Authorization: 'Bearer x', 'Content-Type': 'application/json' };
const get = async (p) => { const r = await fetch(`${base}/${p}`, { headers: H }); return { status: r.status, body: await r.json().catch(() => ({})) }; };
const post = async (p, body) => { const r = await fetch(`${base}/${p}`, { method: 'POST', headers: H, body: JSON.stringify(body) }); return { status: r.status, body: await r.json().catch(() => ({})) }; };
const staff = (e, name, department, perms, role) => db.doc(`staff/${e}`).set({ name, department, enabled: true, permsConfigured: true, perms, ...(role ? { role } : {}) });
await staff('sana@mf.dev', 'Sana', 'sales', { 'quotations.view': true });
await staff('admin@mf.dev', 'Admin', 'operations', {}, 'systemAdmin');
await staff('hr@mf.dev', 'HR', 'hr', {});
for (const d of data.quotations) await db.doc(`quotations/${d.number}`).set(d);
for (const d of data.invoices) await db.doc(`invoices/${d.number}`).set(d);
{
  email = 'sana@mf.dev';
  let r = await get('catalog');
  check('Sales gets its catalogue', r.status === 200 && r.body.reports.some((c) => c.key === 'quotations') && !r.body.reports.some((c) => c.key === 'collections'));
  r = await get('summary');
  check('and its dashboard figures, without finance', r.status === 200 && !!r.body.summary.sales && !r.body.summary.collections);
  r = await post('run', { report: 'quotations', filters: { status: 'Confirmed' } });
  check('and runs a filtered report of its own rows', r.status === 200 && r.body.total === 1 && r.body.rows[0].number === 'Q2');
  check('a finance report answers 403', (await post('run', { report: 'collections' })).status === 403);
  r = await post('export', { report: 'quotations' });
  check('an export is the whole result, and is written to the audit', r.status === 200 && r.body.rows === 3 && r.body.csv.split('\r\n').length === 5 && (await db.collection('reportAudit').get()).docs.length === 1);
  r = await post('views', { name: 'My confirmed', report: 'quotations', filters: { status: 'Confirmed' } });
  const id = r.body.id;
  check('a view is saved', r.status === 200 && !!id);
  check('a schedule to a stranger\'s mailbox is refused', (await post('views', { name: 'x', report: 'quotations', frequency: 'daily', emails: 'someone@gmail.com' })).status === 400);
  check('a view of a report the login cannot open is refused', (await post('views', { name: 'x', report: 'collections' })).status === 403);
  r = await post('views', { id, name: 'My confirmed', report: 'quotations', filters: { status: 'Confirmed' }, frequency: 'daily', emails: 'admin@mf.dev' });
  check('a schedule to a staff mailbox is saved', r.status === 200);
  email = 'admin@mf.dev';
  check('another login does not see it, and cannot delete it', (await get('views')).body.views.length === 0 && (await post('views', { op: 'delete', id })).status === 404);
  r = await post('run', { report: 'quotations', filters: { preset: 'thisMonth' } });
  check('an Admin reads every quotation; a preset is resolved by the server', r.status === 200 && r.body.filters.from.endsWith('-01'));
  check('an Admin reads no company money, and it is not on his list', (await post('run', { report: 'collections' })).status === 403
    && !(await get('catalog')).body.reports.some((c) => ['invoices', 'receivables', 'collections', 'vendorPayments'].includes(c.key)));
  email = 'hr@mf.dev';
  r = await get('catalog');
  check('a login with none of the permissions has no report to open', (r.status === 403 || r.body.reports.length === 0) && (await post('run', { report: 'quotations' })).status === 403);

  const sent = [];
  let clock = new Date('2026-12-14T06:00:00.000Z');
  const sched = mountReports({ use() {}, get() {}, post() {} }, { express: { json: () => null }, db, log, requireStaffAny: async () => ({ ok: false }), SUPER_ADMINS: [], now: () => clock,
    sendEmail: async (_db, _s, m) => { sent.push(m); return { ok: true }; } });
  let out = await sched.runScheduled();
  check('the scheduled view is emailed with its CSV, as its owner sees it', out.sent === 1 && sent[0].to === 'admin@mf.dev' && /My confirmed/.test(sent[0].subject) && sent[0].attachments[0].content.includes('Q2') && !sent[0].attachments[0].content.includes('Q3'));
  out = await sched.runScheduled();
  check('and not twice in a day', out.sent === 0 && sent.length === 1);
  clock = new Date('2026-12-15T06:00:00.000Z');
  await db.doc('staff/sana@mf.dev').set({ enabled: false }, { merge: true });
  out = await sched.runScheduled();
  check('a switched-off owner\'s report is not sent, and the reason is kept', out.failed === 1 && sent.length === 1 && /switched off/.test(((await db.collection('reportViews').doc(id).get()).data() || {}).lastError));
  email = 'sana@mf.dev';

  // Who a report goes to: a login that is on, and for the books one that may open them.
  const acc = { 'accounts.view': true, 'invoices.view': true };
  await staff('nida@mf.dev', 'Nida', 'accounts', acc);
  await staff('omar@mf.dev', 'Omar', 'accounts', acc);
  await staff('left@mf.dev', 'Left', 'accounts', acc);
  await staff('bilal@mf.dev', 'Bilal', 'sales', { 'quotations.view': true });
  await db.doc('staff/left@mf.dev').set({ enabled: false }, { merge: true });
  email = 'nida@mf.dev';
  const plan = (report, emails, more = {}) => post('views', { name: `Bills ${emails}`, report, frequency: 'daily', emails, ...more });
  r = await plan('vendorPayments', 'left@mf.dev');
  check('a schedule to somebody switched off is refused in words', r.status === 400 && /left@mf\.dev is switched off\./.test(r.body.error), JSON.stringify(r));
  r = await plan('vendorPayments', 'omar@mf.dev, bilal@mf.dev');
  check('the books to somebody who may not open them too', r.status === 400 && /bilal@mf\.dev may not open this report/.test(r.body.error), JSON.stringify(r));
  check('a sales report still goes to any colleague who is on', (await plan('quotations', 'bilal@mf.dev')).status === 200);
  check('and the books to a colleague in Accounts', (await plan('vendorPayments', 'omar@mf.dev')).status === 200);
  // Saved before this rule, or before somebody left.
  const stored = (key, owner, report, emails) => db.doc(`reportViews/${key}`).set({ name: key, report, filters: {}, frequency: 'daily', emails, owner, ownerName: owner, lastSentDay: '' });
  for (const d of (await db.collection('reportViews').get()).docs) await d.ref.delete();
  await stored('mixed', 'nida@mf.dev', 'vendorPayments', ['left@mf.dev', 'bilal@mf.dev', 'omar@mf.dev']);
  await stored('nobody', 'nida@mf.dev', 'vendorPayments', ['left@mf.dev', 'bilal@mf.dev']);
  await stored('sales', 'nida@mf.dev', 'quotations', ['left@mf.dev', 'bilal@mf.dev']);
  await staff('odd@mf.dev', 'Odd', 'accounts', acc); await staff('odd2@mf.dev', 'Odd', 'accounts', acc);
  await db.doc('staff/odd@mf.dev').set({ enabled: 'false' }, { merge: true });
  const noField = { ...db.store.get('staff/odd2@mf.dev') }; delete noField.enabled; db.store.set('staff/odd2@mf.dev', noField);
  await stored('word', 'odd@mf.dev', 'vendorPayments', ['omar@mf.dev']); await stored('missing', 'odd2@mf.dev', 'vendorPayments', ['omar@mf.dev']);
  sent.length = 0;
  out = await sched.runScheduled();
  const to = (key) => sent.filter((m) => m.subject.includes(` ${key} `)).map((m) => m.to).join();
  const why = (key) => (db.store.get(`reportViews/${key}`) || {}).lastError || '';
  check('the books go only to who may open them and is still here', to('mixed') === 'omar@mf.dev', to('mixed'));
  check('and the view says who was left out', /left@mf\.dev, bilal@mf\.dev/.test(why('mixed')), why('mixed'));
  check('with nobody left nothing is sent, and the reason is kept', to('nobody') === '' && /^Nobody/.test(why('nobody')), why('nobody'));
  check('a sales report leaves out only who is switched off', to('sales') === 'bilal@mf.dev', to('sales'));
  check('an owner whose record does not say he is on gets nothing out', to('word') === '' && to('missing') === '' && /switched off/.test(why('word')) && /switched off/.test(why('missing')), JSON.stringify([why('word'), why('missing')]));
  check('three failed, two went', out.sent === 2 && out.failed === 3, JSON.stringify(out));
}
srv.close();

console.log(`\nmanagementreports: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
