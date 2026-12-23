/**
 * M7 + M15 — server-side staff scoping (2026-12-07).
 *
 * Proves, against the real code (no emulator):
 *   1. functions/staff-scope.js predicates: a non-admin staffer sees
 *      only their own quotations (preparedBy == staff name) and only
 *      their department's / assigned leads; admins + lead overseers
 *      see all; empty preparedBy is admin-only; no-identity internal
 *      callers stay unfiltered.
 *   2. runNativeQuotationAction quotationList / quotationBookings:
 *      staff A cannot list staff B's rows (both the `by` path and
 *      the gateway `viewer` path); admin sees all; the gateway
 *      contract shape is byte-identical (same envelope, same 13
 *      fields, same date-desc order — filtering only).
 *   3. M17 regression over HTTP: an empty-map sales account still
 *      resolves quotations.view from department defaults (gateway
 *      holds()) AND gets only its own rows; an empty-map hr account
 *      (no quotations.view in defaults) is refused 403.
 *   4. firestore.rules carries the aligned single-document (`get`)
 *      scope for quotations / quotationBookings / inquiries /
 *      bookings, with `list` left on the permission alone (rules
 *      are not filters — see the note in the rules file).
 *
 *   node tool/rules/staffscope.test.mjs
 */
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const {
  viewerScope, loadViewerScope, canSeeQuotation, filterQuotationRows,
  canSeeLead, canSeeBooking, filterLeadDocs,
} = require('../../functions/staff-scope.js');
const { runNativeQuotationAction, QUOTATION_LIST_FIELDS } =
  require('../../functions/quotation-native.js');

let pass = 0;
let fail = 0;
function check(name, cond, extra = '') {
  if (cond) {
    pass++;
    console.log(`  ok — ${name}`);
  } else {
    fail++;
    console.log(`  FAIL — ${name} ${extra}`);
  }
}

const NOW = new Date('2026-12-07T05:00:00Z');

// ── 1. Scope resolution ─────────────────────────────────────────────
console.log('── 1. viewerScope resolution ──');
{
  const sales = viewerScope({
    email: 'Areeba@Example.com',
    staff: { name: 'Areeba', department: 'sales', role: 'staff' },
  });
  check('email lowercased', sales.email === 'areeba@example.com');
  check('name from staff doc', sales.name === 'Areeba');
  check('plain staff is not admin', sales.isAdmin === false);
  check('plain staff is not lead overseer',
    sales.isLeadOverseer === false);

  const nameless = viewerScope({
    email: 'noname@example.com', staff: { department: 'sales' },
  });
  check('name falls back to email (StaffMember.fromMap mirror)',
    nameless.name === 'noname@example.com');

  const owner = viewerScope({
    email: 'm.mukhtar.ali445@gmail.com', staff: null,
  });
  check('super-admin email is admin without a staff doc',
    owner.isAdmin === true && owner.isLeadOverseer === true);

  const sysAdmin = viewerScope({
    email: 'sys@example.com',
    staff: { name: 'Sys', department: 'sales', role: 'systemAdmin' },
  });
  check('systemAdmin role is admin', sysAdmin.isAdmin === true);

  const superDept = viewerScope({
    email: 'boss@example.com',
    staff: { name: 'Boss', department: 'super', role: 'staff' },
  });
  // The CEO is a listed login. The database lets an Admin (Manager) open a
  // record with any department on it, so the word on the record is not enough.
  check('a record that calls itself "super" is not the owner',
    superDept.isAdmin === false && superDept.isOwner === false);

  const accounts = viewerScope({
    email: 'acc@example.com',
    staff: { name: 'Acc', department: 'accounts', role: 'staff' },
  });
  check('accounts is lead overseer but not quotation admin',
    accounts.isLeadOverseer === true && accounts.isAdmin === false);

  const anon = viewerScope({ email: '' });
  check('no identity flagged', anon.hasIdentity === false);
}

// ── 2. Quotation predicate ──────────────────────────────────────────
console.log('── 2. canSeeQuotation / filterQuotationRows ──');
{
  const a = viewerScope({
    email: 'a@example.com',
    staff: { name: 'Staff A', department: 'sales', role: 'staff' },
  });
  const admin = viewerScope({
    email: 'm.mukhtar.ali445@gmail.com', staff: null,
  });
  const rows = [
    { number: 'Q1', preparedBy: 'Staff A' },
    { number: 'Q2', preparedBy: 'Staff B' },
    { number: 'Q3', preparedBy: 'Staff A' },
    { number: 'Q4', preparedBy: '' },
  ];
  check('staff A sees own row', canSeeQuotation(a, 'Staff A') === true);
  check("staff A cannot see staff B's row",
    canSeeQuotation(a, 'Staff B') === false);
  check('empty preparedBy hidden from staff (fail-closed)',
    canSeeQuotation(a, '') === false);
  check('admin sees every row incl. empty preparedBy',
    rows.every((r) => canSeeQuotation(admin, r.preparedBy)));
  const filtered = filterQuotationRows(a, rows);
  check('filter keeps only own rows, order preserved',
    filtered.map((r) => r.number).join(',') === 'Q1,Q3',
    filtered.map((r) => r.number).join(','));
  check('admin filter returns the set untouched',
    filterQuotationRows(admin, rows).length === 4);
  check('no-identity caller stays unfiltered (internal path)',
    filterQuotationRows(viewerScope({ email: '' }), rows).length === 4 &&
    filterQuotationRows(null, rows).length === 4);
  check('name match is exact (case differs = different staffer)',
    canSeeQuotation(a, 'staff a') === false);
}

// ── 3. Lead predicate ───────────────────────────────────────────────
console.log('── 3. canSeeLead / filterLeadDocs ──');
{
  const visas = viewerScope({
    email: 'visa@example.com',
    staff: { name: 'Visa Desk', department: 'visas', role: 'staff' },
  });
  const accounts = viewerScope({
    email: 'acc@example.com',
    staff: { name: 'Acc', department: 'accounts', role: 'staff' },
  });
  const leads = [
    { id: 'L1', dept: 'visas', assignedTo: '' },
    { id: 'L2', dept: 'sales', assignedTo: 'other@example.com' },
    { id: 'L3', dept: 'sales', assignedTo: 'visa@example.com' },
    { id: 'L4', dept: 'hotels', assignedTo: '' },
  ];
  check('own-department queue visible (unassigned included)',
    canSeeLead(visas, leads[0]) === true);
  check("other department's lead hidden",
    canSeeLead(visas, leads[1]) === false &&
    canSeeLead(visas, leads[3]) === false);
  check('lead assigned to me in another department visible',
    canSeeLead(visas, leads[2]) === true);
  check('assignee match is case-insensitive on the email',
    canSeeLead(visas,
      { dept: 'sales', assignedTo: 'VISA@Example.com' }) === true);
  const filtered = filterLeadDocs(visas, leads);
  check('filter keeps dept queue + mine, order preserved',
    filtered.map((l) => l.id).join(',') === 'L1,L3',
    filtered.map((l) => l.id).join(','));
  // Since lead ownership (2026-12-14) Accounts is not a lead manager:
  // it gets what any desk gets, and a manager gets everything.
  check('accounts no longer reads every lead',
    filterLeadDocs(accounts, leads).length < 4);
  check('a lead manager sees all leads',
    filterLeadDocs({ ...accounts, isLeadManager: true }, leads).length === 4);
  check('no-identity caller stays unfiltered (internal path)',
    filterLeadDocs(null, leads).length === 4);
}

// ── 4. quotationList integration ────────────────────────────────────
console.log('── 4. quotationList: server-side filtering ──');
{
  const db = memDb();
  const mkQuote = (number, date, preparedBy) =>
    db.collection('quotations').doc(number).set({
      number, date, customer: `TEST ${number}`, type: 'UMR',
      clientType: 'B2C', totalPax: 2, netTotalPkr: 1000,
      status: 'Sent', preparedBy, theme: 'premium',
      pdfUrl: '', driveFileId: '',
      updatedAt: `${date}T10:00:00.000Z`, source: 'native',
    });
  await mkQuote('MFLY-UMR-2026-0001', '2026-12-01', 'Staff A');
  await mkQuote('MFLY-UMR-2026-0002', '2026-12-03', 'Staff B');
  await mkQuote('MFLY-UMR-2026-0003', '2026-12-02', 'Staff A');
  await mkQuote('MFLY-UMR-2026-0004', '2026-12-04', '');
  await db.doc('staff/a@example.com').set({
    name: 'Staff A', department: 'sales', role: 'staff', enabled: true,
  });
  await db.doc('staff/b@example.com').set({
    name: 'Staff B', department: 'sales', role: 'staff', enabled: true,
  });
  await db.doc('staff/sys@example.com').set({
    name: 'Sys', department: 'sales', role: 'systemAdmin',
    enabled: true,
  });

  const listAs = (extra) => runNativeQuotationAction({
    db, action: 'quotationList', now: NOW, params: {}, ...extra,
  });

  const asA = await listAs({ by: 'a@example.com' });
  check('staff A (by path) done', asA.status === 'done',
    JSON.stringify(asA));
  check("staff A cannot list staff B's quotations",
    asA.result.quotations.every((r) => r.preparedBy === 'Staff A') &&
    asA.result.quotations.length === 2,
    JSON.stringify(asA.result.quotations.map((r) => r.number)));
  check('date-desc order preserved inside the scope',
    asA.result.quotations[0].number === 'MFLY-UMR-2026-0003' &&
    asA.result.quotations[1].number === 'MFLY-UMR-2026-0001');

  const asB = await listAs({ by: 'b@example.com' });
  check('staff B lists only own row',
    asB.result.quotations.length === 1 &&
    asB.result.quotations[0].number === 'MFLY-UMR-2026-0002');

  const asSys = await listAs({ by: 'sys@example.com' });
  check('systemAdmin sees all rows (incl. empty preparedBy)',
    asSys.result.quotations.length === 4);

  const asOwner = await listAs({ by: 'm.mukhtar.ali445@gmail.com' });
  check('super-admin email sees all rows without a staff doc',
    asOwner.result.quotations.length === 4);

  const asViewer = await listAs({
    by: 'a@example.com',
    viewer: {
      email: 'a@example.com',
      staff: { name: 'Staff A', department: 'sales', role: 'staff' },
    },
  });
  check('gateway viewer path filters identically',
    asViewer.result.quotations.length === 2 &&
    asViewer.result.quotations.every((r) => r.preparedBy === 'Staff A'));

  const internal = await listAs({});
  check('no-identity internal call stays unfiltered (legacy)',
    internal.result.quotations.length === 4);

  const ghost = await listAs({ by: 'ghost@example.com' });
  check('unknown staff email is fail-closed (name = email, no rows)',
    ghost.result.quotations.length === 0);

  // Contract shape: identical envelope + fields, filtering only.
  const fieldSet = [...QUOTATION_LIST_FIELDS].sort().join(',');
  check('contract shape unchanged (envelope + exactly 13 fields)',
    Object.keys(asA.result).join(',') === 'quotations' &&
    asA.result.quotations.every((r) =>
      Object.keys(r).sort().join(',') === fieldSet));
  check('no payload leak in scoped rows',
    asA.result.quotations.every((r) =>
      !('quotation' in r) && !('payments' in r)));

  const scope = await loadViewerScope(db, 'a@example.com');
  check('loadViewerScope reads the staff doc',
    scope.name === 'Staff A' && scope.department === 'sales');
}

// ── 5. quotationBookings integration ────────────────────────────────
console.log('── 5. quotationBookings: server-side filtering ──');
{
  const db = memDb();
  const mkBooking = (number, preparedBy) =>
    db.collection('quotationBookings').doc(number).set({
      number, quotationNo: `Q-${number}`, customer: 'TEST',
      type: 'UMR', clientType: 'B2C', totalPax: 2,
      takeOff: '2026-12-10', returnDate: '2026-12-20',
      status: 'Confirmed', preparedBy,
    });
  await mkBooking('MFLY-BKG-2026-0001', 'Staff A');
  await mkBooking('MFLY-BKG-2026-0002', 'Staff B');
  await db.doc('staff/a@example.com').set({
    name: 'Staff A', department: 'sales', role: 'staff', enabled: true,
  });

  const asA = await runNativeQuotationAction({
    db, action: 'quotationBookings', now: NOW, params: {},
    by: 'a@example.com',
  });
  check("staff A cannot list staff B's bookings",
    asA.result.bookings.length === 1 &&
    asA.result.bookings[0].number === 'MFLY-BKG-2026-0001',
    JSON.stringify(asA.result.bookings));
  check('booking projection shape unchanged (9 fields, no preparedBy)',
    Object.keys(asA.result.bookings[0]).sort().join(',') ===
      'clientType,customer,number,quotationNo,returnDate,status,' +
      'takeOff,totalPax,type');

  const internal = await runNativeQuotationAction({
    db, action: 'quotationBookings', now: NOW, params: {},
  });
  check('no-identity internal call lists all bookings',
    internal.result.bookings.length === 2);
}

// ── 6. M17 regression over HTTP (gateway holds + scoping) ──────────
console.log('── 6. M17: empty-map defaults still resolve (HTTP) ──');
{
  process.env.QUOTATION_ENGINE = 'native';
  const serverRequire = createRequire(
    new URL('../../server/index.js', import.meta.url));
  const { createApp } = serverRequire('./app');
  const db = memDb();
  const log = { info: () => {}, warn: () => {}, error: () => {} };
  const app = createApp(db, {
    log,
    auth: {
      verifyIdToken: async (token) => {
        if (!token || token === 'bad' || !token.includes('@')) {
          throw new Error('bad token');
        }
        return { email: token, email_verified: true };
      },
    },
  });
  const srv = await new Promise((r) => {
    const s = app.listen(0, '127.0.0.1', () => r(s));
  });
  const base = `http://127.0.0.1:${srv.address().port}`;
  const postGateway = (token, body) => fetch(`${base}/admin/gateway`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
  });
  const waitJob = async (jobId) => {
    for (let i = 0; i < 100; i++) {
      const job = db.store.get(`gatewayJobs/${jobId}`);
      if (job && job.status !== 'running') return job;
      await new Promise((r) => setTimeout(r, 25));
    }
    return db.store.get(`gatewayJobs/${jobId}`);
  };

  // M17 shape: a human saved an EMPTY map (permsConfigured: true).
  await db.doc('staff/sales@example.com').set({
    name: 'Sales Tester', enabled: true, role: 'staff',
    department: 'sales', permsConfigured: true, perms: {},
  });
  await db.doc('staff/hr@example.com').set({
    name: 'HR Tester', enabled: true, role: 'staff',
    department: 'hr', permsConfigured: true, perms: {},
  });
  const mkQuote = (number, preparedBy) =>
    db.collection('quotations').doc(number).set({
      number, date: '2026-12-05', customer: 'TEST', type: 'UMR',
      clientType: 'B2C', totalPax: 1, netTotalPkr: 500,
      status: 'Draft', preparedBy, theme: 'premium',
      pdfUrl: '', driveFileId: '',
      updatedAt: '2026-12-05T10:00:00.000Z', source: 'native',
    });
  await mkQuote('MFLY-UMR-2026-0010', 'Sales Tester');
  await mkQuote('MFLY-UMR-2026-0011', 'Someone Else');

  const salesRes = await postGateway('sales@example.com',
    { action: 'quotationList' });
  check('empty-map sales account passes the gateway (M17 defaults)',
    salesRes.status === 200, `HTTP ${salesRes.status}`);
  const salesBody = await salesRes.json();
  // A quotation action answers in the response itself, and the same
  // outcome is on the job document for a caller that re-reads it.
  check('a quotation action carries its outcome in the response',
    salesBody.job && salesBody.job.status === 'done');
  const salesJob = await waitJob(salesBody.jobId);
  check('empty-map sales job done with ONLY own rows',
    salesJob && salesJob.status === 'done' &&
    salesJob.result.quotations.length === 1 &&
    salesJob.result.quotations[0].preparedBy === 'Sales Tester',
    JSON.stringify(salesJob && salesJob.result));

  const hrRes = await postGateway('hr@example.com',
    { action: 'quotationList' });
  check('empty-map hr account refused (no quotations.view default)',
    hrRes.status === 403, `HTTP ${hrRes.status}`);

  const ownerRes = await postGateway('m.mukhtar.ali445@gmail.com',
    { action: 'quotationList' });
  const ownerJob = await waitJob((await ownerRes.json()).jobId);
  check('super admin over HTTP sees all rows',
    ownerJob && ownerJob.status === 'done' &&
    ownerJob.result.quotations.length === 2,
    JSON.stringify(ownerJob && ownerJob.result));

  await new Promise((r) => srv.close(r));
  delete process.env.QUOTATION_ENGINE;
}

// ── 7. firestore.rules alignment (source assertions) ───────────────
console.log('── 7. firestore.rules: aligned get-scope ──');
{
  const rules = readFileSync(
    new URL('../../firestore.rules', import.meta.url), 'utf8');
  check('scope helpers exist',
    rules.includes('function canSeeQuotationDoc()') &&
    rules.includes('function canSeeLeadDoc()') &&
    rules.includes('function isAdminViewer()') &&
    rules.includes('function isLeadOverseer()'));
  check('quotations get is staff-scoped',
    rules.includes(
      "allow get: if hasPerm('quotations.view') && canSeeQuotationDoc();"));
  check('quotationBookings get is staff-scoped',
    (rules.match(/canSeeQuotationDoc\(\)/g) || []).length >= 3);
  check('inquiries get is staff-scoped (customer ownsEmail kept)',
    rules.includes(
      "allow get: if (hasPerm('crm.view') && canSeeLeadDoc()) || ownsEmail();"));
  check('bookings get is staff-scoped (customer ownsEmail kept)',
    rules.includes(
      "allow get: if (hasPerm('bookings.view')\n          && (isLeadOverseer() || canSeeBookingLeadDoc()))"));
  // Department walls (2026-12-12): a list is walled like a get, so a
  // query for everything is refused and a department asks for its own.
  check('lists are walled like single reads (department walls)',
    rules.includes("allow list: if hasPerm('quotations.view') && canSeeQuotationDoc();") &&
    rules.includes("allow list: if (hasPerm('crm.view') && canSeeLeadDoc())") &&
    rules.includes("allow list: if (hasPerm('bookings.view')\n          && (isLeadOverseer() || canSeeBookingLeadDoc()))") &&
    !rules.includes("allow list: if hasPerm('quotations.view');"));
  check('M17 deptDefaultPerm clause untouched',
    rules.includes('function deptDefaultPerm(p)') &&
    rules.includes('deptDefaultPerm(p)'));
}

console.log('── canSeeBooking: the department wall on confirmed bookings ──');
{
  const who = (email, department, role = 'staff') =>
    viewerScope({ email, staff: { name: email, department, role } });
  const umrah = who('u@example.com', 'umrah');
  const tours = { dept: 'tours', assignedTo: 'x@example.com', createdBy: 'y@example.com' };
  check('own department', canSeeBooking(umrah, { dept: 'umrah' }) === true);
  check('another department is refused', canSeeBooking(umrah, tours) === false);
  check('assigned to me', canSeeBooking(umrah, { ...tours, assignedTo: 'U@example.com' }) === true);
  check('created by me', canSeeBooking(umrah, { ...tours, createdBy: 'u@example.com' }) === true);
  check('no department on the booking is nobody\'s', canSeeBooking(umrah, {}) === false);
  check('the hotel desk serves every department', canSeeBooking(who('h@example.com', 'hotels'), tours) === true);
  check('the transport desk too', canSeeBooking(who('t@example.com', 'transport'), tours) === true);
  check('Accounts sees all', canSeeBooking(who('a@example.com', 'accounts'), tours) === true);
  check('a System Admin sees all', canSeeBooking(who('s@example.com', 'sales', 'systemAdmin'), tours) === true);
  check('sales does not', canSeeBooking(who('s@example.com', 'sales'), tours) === false);
}

console.log(`\nstaffscope: ${pass} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
