/**
 * One login, several departments (`dept.<id>` on a record the Permissions
 * module saved): wherever the server answers records by department, the
 * login gets what each of its departments gets, no less and no more.
 *
 * Every department has one record of every kind, made by a colleague
 * there. First each department alone, saved before the module and saved
 * by it: the same answer. Then every pair, both ways round: the answer of
 * the pair is the two answers together. And what stays with the main
 * department only: the powers of a Department Admin.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/accessdepartments.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const { SUPER_ADMINS, viewerScope, canSeeLead } = require('../../functions/staff-scope.js');
const lo = require('../../functions/lead-ownership.js');
const events = require('../../functions/notify-events.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; return true; }
  fail++;
  console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`);
  return false;
};
const section = async (name, run) => { const [p, f] = [pass, fail]; await run(); console.log(`  ${fail === f ? 'ok   ' : 'FAIL '} ${name} (${pass - p} of ${pass - p + fail - f})`); };
const CEO = SUPER_ADMINS[0];
const db = memDb();
const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
  FieldValue: { delete: () => null, increment: (n) => n, serverTimestamp: () => new Date().toISOString() },
  auth: { verifyIdToken: async (t) => ({ email: String(t), email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const call = async (as, path, body) => {
  const r = await fetch(`http://127.0.0.1:${srv.address().port}${path}`, body === undefined
    ? { headers: { Authorization: `Bearer ${as}` } }
    : { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${as}` }, body: JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const day = (n) => new Date(Date.now() + n * 864e5).toISOString().slice(0, 10);
const DEPTS = ['sales', 'operations', 'umrah', 'visas', 'hotels', 'transport', 'ticketing', 'groupTickets', 'tours', 'digitalMarketing', 'hr'];
const SERVICE = { visas: 'visa', ticketing: 'ticket', hotels: 'hotel', transport: 'transport', umrah: 'umrah', tours: 'tour' };

// ── One record of every kind in every department ────────────────────
for (const [i, d] of DEPTS.entries()) {
  const mate = `mate.${d.toLowerCase()}@example.test`;
  await db.doc(`staff/${mate}`).set({ name: `Mate ${d}`, department: d, role: 'staff', enabled: true, permsConfigured: true, perms: { 'crm.view': true } });
  await db.doc(`parties/AG-${d}`).set({ name: `Agent of ${d}`, type: 'agent', enabled: true, openingPkr: 0 });
  await db.doc(`invoices/INV-${d}`).set({ number: `INV-${d}`, kind: 'invoice', partyType: 'b2b', customerName: `Agent of ${d}`, agentId: `AG-${d}`, dept: d, createdBy: mate,
    status: 'unpaid', paidPkr: 0, discountPkr: 0, discountPct: 0, marginPkr: 0, taxPkr: 0, items: [{ title: 'x', qty: 1, unitPkr: 1000 }], createdAt: `${day(-5)}T06:00:00.000Z` });
  await db.doc(`finTxns/sale_INV-${d}`).set({ voucher: 'sale', refNo: `INV-${d}`, invoiceId: `INV-${d}`, partyId: `AG-${d}`, dept: d, amountPkr: 1000, debitAccountId: 'ar_agents',
    creditAccountId: 'sales_x', date: day(-5), createdBy: mate, approved: true });
  await db.doc(`paymentSubmissions/PS-${d}`).set({ invoice: `INV-${d}`, amountPkr: 10, status: 'pending', submittedBy: mate, dept: d, submittedAt: `${day(-1)}T06:00:00.000Z`, history: [] });
  await db.doc(`confirmedBookings/BKG-${d}`).set({ number: `BKG-${d}`, stage: 'confirmed', customerName: 'x', dept: d, assignedTo: mate, createdBy: mate, components: [] });
  await db.doc(`accountTravellers/t-${d}`).set({ name: `Traveller ${d}`, passportNumber: `ZZ10000${10 + i}`, accountId: 'AG-sales', accountName: 'Agent of sales', accountType: 'agent',
    source: 'list', depts: [d], addedBy: mate, addedAt: `${day(-5)}T06:00:00.000Z`, posted: [] });
  await db.doc(`documents/doc-${d}`).set({ fileName: `${d}.pdf`, ext: 'pdf', mime: 'application/pdf', size: 1, category: 'other', group: 'own', linkType: 'booking', linkId: 'B', uploadedBy: mate, dept: d,
    createdAt: `${day(-3)}T06:00:00.0${10 + i}Z`, upload: 'uploaded', archived: false, supersededBy: '' });
  await db.doc(`documentEmails/m-${d}`).set({ kind: 'invoice', number: `MAIL-${d}`, to: 'x@example.test', cc: [], by: mate, dept: d, mailbox: 'company', at: `${day(-2)}T06:00:00.000Z` });
  await db.doc(`quotations/Q-${d}`).set({ number: `Q-${d}`, type: 'UMR', status: 'Confirmed', customer: 'x', date: day(-5), preparedBy: `Mate ${d}`, createdBy: mate, netTotalPkr: 1, quotation: { lines: {} } });
}
for (const g of ['finance', 'operations', 'sales', 'company']) {
  await db.doc(`documents/group-${g}`).set({ fileName: `${g}.pdf`, ext: 'pdf', mime: 'application/pdf', size: 1, category: 'other', group: g, linkType: 'booking', linkId: 'B',
    uploadedBy: 'gone@example.test', dept: '', createdAt: `${day(-4)}T06:00:00.000Z`, upload: 'uploaded', archived: false, supersededBy: '' });
}
for (const [i, s] of Object.values(SERVICE).entries()) {
  await db.doc(`postingRows/r-${s}`).set({ service: s, batch: 'B', line: 1, key: s, fields: { name: `Row ${s}`, passportNumber: `ZZ20000${10 + i}` }, errors: [], state: 'imported', agentId: 'AG-sales',
    agentName: 'Agent of sales', importedBy: CEO, importedAt: `${day(-1)}T06:00:00.000Z`,
    posting: { invoice: 'INV-none', ref: 'P1', at: `${day(-1)}T06:00:00.000Z`, amountPkr: 1, account: 'agent' } });
}
await db.doc('hotelRequests/H1').set({ number: 'H1', customerName: 'x' });
const leadOf = (d) => ({ dept: d, status: 'new', handledBy: '' });

const OLD = ['crm.view', 'crm.edit', 'bookings.view', 'bookings.update', 'invoices.view', 'invoices.create', 'quotations.view', 'quotations.manage', 'accounts.reports'];
const NEW = ['statements.agent', 'statements.customer', 'receipts.submit', 'posting.names', 'reports.view', 'documents.view', 'visas.travel'];
let n = 0;
const login = async (department, perms, more = {}) => {
  const email = `zz.d${++n}@example.test`;
  const staff = { name: `Person ${n}`, department, role: 'staff', enabled: true, permsConfigured: true, perms: Object.fromEntries(perms.map((p) => [p, true])), ...more };
  await db.doc(`staff/${email}`).set(staff);
  return { email, staff };
};
const marked = (department, further = [], more) => login(department, ['access.v2', ...OLD, ...NEW, ...further.map((d) => `dept.${d}`)], more);

/** What a login gets: name of the question › a set of words. */
const answers = async ({ email, staff }) => {
  const out = {};
  const seen = (r) => [...JSON.stringify(r.body).matchAll(/ZZ[12]0000\d\d/g)].map((m) => m[0]);
  const scope = viewerScope({ email, staff }), who = lo.leadCaller(email, staff);
  out['available leads (scope)'] = DEPTS.filter((d) => canSeeLead(scope, leadOf(d)));
  out['available leads (claim)'] = DEPTS.filter((d) => lo.canOpenLead(who, leadOf(d)));
  const each = async (path, ok) => (await Promise.all(DEPTS.map(async (d) => (ok(await call(email, ...path(d))) ? d : '')))).filter(Boolean);
  out.bookings = await each((d) => [`/admin/booking-voucher/BKG-${d}/c1`, {}], (r) => r.status !== 404 && r.status !== 403);
  out['invoices (payments and status)'] = await each((d) => [`/admin/transaction-status?invoice=INV-${d}`], (r) => r.status === 200);
  out.quotations = await each((d) => [`/admin/quotation-detail?number=Q-${d}`], (r) => r.status === 200);
  out['payments handed in'] = ((await call(email, '/admin/payments')).body.payments || []).map((p) => p.invoice);
  out['statement accounts'] = ((await call(email, '/admin/statement-accounts')).body.accounts || []).map((a) => a.name);
  out.travellers = seen(await call(email, '/admin/travellers?account=AG-sales'));
  out['traveller register'] = seen(await call(email, '/admin/traveller-register'));
  out['travellers for an invoice'] = seen(await call(email, '/admin/posting/eligible'));
  out['service sheets'] = Object.keys((await call(email, '/admin/posting/summary')).body.labels || {});
  out['e-mails sent'] = (await call(email, '/admin/document-emails/sent?kind=invoice')).body.numbers || [];
  out.documents = ((await call(email, '/admin/documents')).body.docs || []).map((d) => d.id);
  out['invoice register'] = ((await call(email, '/admin/reports/run', { report: 'invoices' })).body.rows || []).map((r) => r.number);
  out['messages of a department'] = DEPTS.filter((d) => events.resolveRecipients('general', [{ email, ...staff }], { dept: d }).length === 1);
  const may = async (name, ok, ...c) => { out[name] = ok(await call(email, ...c)) ? ['yes'] : []; };
  await may('the list of confirmed quotations', (r) => r.status === 200, '/admin/quotation-work');
  await may('conversion figures', (r) => r.status === 200, '/admin/quotation-performance');
  await may('confirming a quotation', (r) => r.status !== 403, '/admin/quotation-confirm', { number: 'none', invoice: {} });
  await may('changing a confirmed one', (r) => r.status !== 403, '/admin/quotation-amend', { number: 'none', invoice: {} });
  await may('raising the invoice from the record', (r) => (r.body.can || {}).invoice === true, '/admin/quotation-detail?number=Q-none');
  await may('the quotation as a PDF', (r) => r.status !== 403, '/admin/quotation-pdf/none', {});
  await may('visa travel', (r) => r.status === 200, '/admin/visa-travel');
  await may('uploading brochures', (r) => r.body.canUpload === true, '/admin/catalogue/brochures');
  return Object.fromEntries(Object.entries(out).map(([k, v]) => [k, [...new Set(v)].sort()]));
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

console.log('\n1. one department: saved by the module or before it, the same answer');
const alone = {};
await section(`${DEPTS.length} departments`, async () => {
  for (const d of DEPTS) {
    const before = await answers(await login(d, OLD));
    alone[d] = await answers(await marked(d));
    for (const k of Object.keys(before)) {
      // Two options grew out of old keys that the plain list has or has not:
      // they are asked by name on a record the module saved.
      if (k === 'visa travel') continue;
      check(`${d}: ${k}`, same(before[k], alone[d][k]), `${before[k].join(' ')} › ${alone[d][k].join(' ')}`);
    }
  }
  check('Sales sees every available lead, a desk its own', alone.sales['available leads (claim)'].length === DEPTS.length && same(alone.visas['available leads (claim)'], ['visas']));
  check('a desk sees its own invoices only', same(alone.visas['invoices (payments and status)'], ['visas']));
  check('the hotels desk serves every booking and traveller', alone.hotels.bookings.length === DEPTS.length && alone.hotels.travellers.length === DEPTS.length);
  check('a desk its own sheet, Sales all', same(alone.visas['service sheets'], ['visa']) && alone.sales['service sheets'].length === 6);
});

console.log('\n2. two departments, both ways round: what both get, together');
await section('110 pairs', async () => {
  for (const main of DEPTS) {
    for (const second of DEPTS.filter((d) => d !== main)) {
      const got = await answers(await marked(main, [second]));
      for (const k of Object.keys(got)) {
        const want = [...new Set([...alone[main][k], ...alone[second][k]])].sort();
        check(`${main} + ${second}: ${k}`, same(got[k], want), `expected ${want.join(' ')} · got ${got[k].join(' ')}`);
      }
    }
  }
});

console.log('\n3. three departments, and Accounts as a further one');
await section('Sales, Visas and Tours', async () => {
  const got = await answers(await marked('sales', ['visas', 'tours']));
  for (const k of Object.keys(got)) {
    const want = [...new Set([...alone.sales[k], ...alone.visas[k], ...alone.tours[k]])].sort();
    check(k, same(got[k], want), `expected ${want.join(' ')} · got ${got[k].join(' ')}`);
  }
});
await section('a further department counts only on a record the module saved', async () => {
  const got = await answers(await login('visas', [...OLD, 'dept.operations', 'dept.sales']));
  const plain = await answers(await login('visas', OLD));
  for (const k of Object.keys(got)) check(k, same(got[k], plain[k]), `${plain[k].join(' ')} › ${got[k].join(' ')}`);
});
await section('the Accounts desk sees the records of every department, as before', async () => {
  const got = await answers(await login('visas', [...OLD, 'accounts.desk']));
  for (const k of ['bookings', 'invoices (payments and status)', 'statement accounts', 'travellers', 'invoice register', 'e-mails sent']) {
    check(k, got[k].length >= DEPTS.length, got[k].join(' '));
  }
});

console.log('\n4. new records carry the main department, and a Department Admin\'s powers stay there');
await section('writing and managing', async () => {
  const two = await marked('sales', ['hotels']);
  const paid = await call(two.email, '/admin/payments/submit', { invoice: 'INV-hotels', amountPkr: 5, paidOn: day(-1), method: 'Cash', reference: 'M-1' });
  check('a payment on an invoice of the second department is taken', paid.status === 200, JSON.stringify(paid));
  check('and stands under the main one', (db.store.get(`paymentSubmissions/${paid.body.id}`) || {}).dept === 'sales');
  const admin = await marked('sales', ['visas'], { role: 'deptAdmin' });
  const docs = (await call(admin.email, '/admin/documents')).body.docs || [];
  const manages = docs.filter((d) => d.canManage).map((d) => d.id);
  check('a Department Admin manages the files of the main department only', same(manages, ['doc-sales']), manages.join(' '));
  check('and reads those of both', docs.some((d) => d.id === 'doc-visas'));
  // A traveller two departments share leaves only the lists of the one who takes him off.
  await db.doc('accountTravellers/shared').set({ name: 'Shared', passportNumber: 'ZZ3000001', accountId: 'AG-sales', depts: ['sales', 'visas', 'tours'], addedBy: 'x', posted: [] });
  const both = await marked('sales', ['visas']);
  const r = await call(both.email, '/admin/travellers/remove', { ids: ['shared'] });
  check('a shared traveller stays on the list of the other department', r.body.removed === 1 && same((db.store.get('accountTravellers/shared') || {}).depts, ['tours']), JSON.stringify(db.store.get('accountTravellers/shared')));
  const r2 = await call(both.email, '/admin/travellers/remove', { ids: ['t-visas'] });
  check('one of an own department only is taken off', r2.body.removed === 1 && !db.store.has('accountTravellers/t-visas'));
});

srv.close();
console.log(`\naccessdepartments: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
