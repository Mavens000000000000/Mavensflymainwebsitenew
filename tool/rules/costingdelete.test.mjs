/**
 * Service Costing clean-up (server/costing-cleanup.js): the CEO takes
 * rows off Service Costing or deletes them everywhere, previewed first,
 * with a full copy kept in deletedRecords, and can put them back.
 *
 *   cd <checkout> && NODE_PATH=$PWD/server/node_modules node tool/rules/costingdelete.test.mjs
 *
 * Made-up people. The owner logins are read at run time from the
 * server's own list and never printed: every line this rig prints goes
 * through `mask`.
 */
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');

const mask = (s) => String(s).replace(/[^\s"'<>@,;:()[\]{}]+@[^\s"'<>@,;:()[\]{}]+/g, '<addr>');
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(mask(`  ok    ${name}`)); pass++; }
  else { console.log(mask(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`)); fail++; }
};
const section = (t) => console.log(`\n${t}`);
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// The listed owner logins (SUPER_ADMINS), never printed.
const OWNERS = ((/const SUPER_ADMINS = \[([\s\S]*?)\]/.exec(
  readFileSync(new URL('../../server/app.js', import.meta.url), 'utf8')) || ['', ''])[1]
  .match(/"([^"\s]+@[^"\s]+)"/g) || []).map((s) => s.slice(1, -1).toLowerCase());
const CEO = OWNERS[0] || '';
const CEO2 = OWNERS[1] || '';

const db = memDb();
let who = '';
let verified = true;
const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
  auth: { verifyIdToken: async () => ({ email: who, email_verified: verified }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const base = `http://127.0.0.1:${srv.address().port}`;
const call = async (as, path, body) => {
  who = as || '';
  const headers = as ? { Authorization: 'Bearer x' } : {};
  const r = await fetch(`${base}${path}`, body === undefined ? { headers }
    : { method: 'POST', headers: { ...headers, 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const del = (as, body) => call(as, '/admin/costing/delete', body);
const removed = (as) => call(as, '/admin/costing/removed');
const restore = (as, body) => call(as, '/admin/costing/restore', body);

const all = (col) => [...db.store.entries()]
  .filter(([k]) => k.startsWith(`${col}/`) && !k.slice(col.length + 1).includes('/'))
  .map(([k, v]) => ({ id: k.slice(col.length + 1), ...v }))
  .sort((a, b) => a.id.localeCompare(b.id));
const get = async (p) => { const s = await db.doc(p).get(); return s.exists ? s.data() : null; };
const has = async (p) => (await db.doc(p).get()).exists;

// ── People ──────────────────────────────────────────────────────────
const staff = (email, department, role, perms, extra = {}) => db.doc(`staff/${email}`).set({ name: email.split('@')[0],
  department, role, enabled: true, permsConfigured: true, perms: Object.fromEntries(perms.map((p) => [p, true])), ...extra });
const ACCM = 'asad.accounts@example.test', FINADM = 'fatima.finance@example.test',
  SYS = 'sara.admin@example.test', SYSACC = 'saad.sysaccounts@example.test',
  PKG = 'web.team@example.test', LEGACY = 'old.login@example.test';
await staff(ACCM, 'accounts', 'deptAdmin', ['accounts.view', 'accounts.costing', 'accounts.post']);
await staff(FINADM, 'accounts', 'staff', ['accounts.view', 'accounts.costing', 'accounts.reports']);
await db.doc(`financeUsers/${FINADM}`).set({ admin: true, role: 'financeManager' });
await staff(SYS, 'admin', 'systemAdmin', ['users.manage']);
await staff(SYSACC, 'accounts', 'systemAdmin', ['users.manage', 'accounts.costing']);
await staff(PKG, 'digitalMarketing', 'staff', ['packages.delete', 'packages.edit', 'rates.archive']);
// Never configured, no map: the legacy blanket passes every permission.
await db.doc(`staff/${LEGACY}`).set({ name: 'Old Login', department: 'sales', enabled: true });

// ── Data ────────────────────────────────────────────────────────────
const ECON = { title: 'Economy Umrah Package', category: 'umrah', pricePkr: 285000, enabled: true, order: 0,
  hotels: [{ city: 'Makkah', name: 'Hotel A', nights: 8 }] };
const VIP = { title: 'VIP Umrah Package', category: 'umrah', pricePkr: 695000, enabled: false, order: 2 };
const BAKU = { title: 'Baku Tour', category: 'tours', pricePkr: 180000, enabled: true, order: 3 };
const TOURS = { title: 'Turkey Tour', category: 'tours', pricePkr: 240000, enabled: true, order: 4 };
const REAL = { title: '21 Day Family Umrah', category: 'umrah', pricePkr: 310000, enabled: true };
const R1 = { serviceId: 's1', label: 'Per night', pricePkr: 9500, detail: '900m from Haram', enabled: true, order: 0 };
const R2 = { serviceId: 's2', label: 'Return fare from', pricePkr: 145000, detail: 'Lahore to Jeddah', enabled: true };
// A legacy standard cost (one figure, no lines) and a costed one with lines.
const C_ECON = { linkedType: 'package', linkedId: 'umrah-economy-15', label: 'Economy Umrah Package', costPkr: 250000 };
const C_VIP = { linkedType: 'package', linkedId: 'umrah-vip-7', label: 'VIP Umrah Package', costPkr: 600000,
  items: [{ kind: 'hotel', label: 'Hotels', amountPkr: 400000 }, { kind: 'visa', label: 'Visa', amountPkr: 200000 }],
  note: 'Season rate', attachmentData: null, attachmentName: '' };
const C_R1 = { linkedType: 'rate', linkedId: 'r1', label: 'Per night', costPkr: 8000,
  items: [{ kind: 'hotel', label: 'Room', amountPkr: 8000 }], note: '', attachmentData: null, attachmentName: '' };
const C_TOURS = { linkedType: 'package', linkedId: 'tours-1', label: 'Turkey Tour', costPkr: 200000 };
const C_REAL = { linkedType: 'package', linkedId: 'real-umrah-21', label: '21 Day Family Umrah', costPkr: 280000 };
const C_GHOST = { linkedType: 'package', linkedId: 'ghost', label: 'Old package', costPkr: 1000 };
await db.doc('packages/umrah-economy-15').set(ECON);
await db.doc('packages/umrah-vip-7').set(VIP);
await db.doc('packages/baku-tour').set(BAKU);
await db.doc('packages/tours-1').set(TOURS);
await db.doc('packages/real-umrah-21').set(REAL);
await db.doc('rates/r1').set(R1);
await db.doc('rates/r2').set(R2);
await db.doc('services/s1').set({ title: 'Makkah Hotels', categoryId: 'hotels' });
await db.doc('services/s2').set({ title: 'Flights', categoryId: 'flights' });
await db.doc('serviceCosts/package_umrah-economy-15').set(C_ECON);
await db.doc('serviceCosts/package_umrah-vip-7').set(C_VIP);
await db.doc('serviceCosts/rate_r1').set(C_R1);
await db.doc('serviceCosts/package_tours-1').set(C_TOURS);
await db.doc('serviceCosts/package_real-umrah-21').set(C_REAL);
await db.doc('serviceCosts/package_ghost').set(C_GHOST);
// Records that must never change.
await db.doc('inquiries/q1').set({ packageId: 'umrah-economy-15', name: 'Hamza', packageTitle: 'Economy Umrah Package' });
await db.doc('inquiries/q2').set({ packageId: 'real-umrah-21', name: 'Ayesha' });
await db.doc('bookings/b1').set({ packageId: 'umrah-economy-15', customerName: 'Bilal', totalPkr: 285000, status: 'confirmed' });
await db.doc('bookings/b2').set({ packageId: 'umrah-economy-15', customerName: 'Zainab', totalPkr: 570000, status: 'pending' });
await db.doc('bookings/b3').set({ packageId: 'baku-tour', customerName: 'Usman', totalPkr: 180000 });
await db.doc('invoices/MF-INV-1').set({ number: 'MF-INV-1', items: [{ title: 'Economy Umrah Package', unitPkr: 285000, qty: 1 }],
  totalPkr: 285000 });
await db.doc('finTxns/MF-INV-1').set({ voucher: 'sale', refNo: 'MF-INV-1', amountPkr: 285000, status: 'approved' });
await db.doc('finTxns/MF-INV-1-COST-1').set({ voucher: 'bill', refNo: 'MF-INV-1-COST-1', amountPkr: 250000, status: 'approved',
  memo: 'Economy Umrah — Line 1: Economy Umrah Package' });
await db.doc('quotations/QT-1').set({ number: 'QT-1', packageId: 'umrah-economy-15', totalPkr: 285000 });
await db.doc('bookingCosts/b1').set({ lines: [{ service: 'Hotel', costPkr: 120000 }] });
await db.doc('postingRows/p1').set({ service: 'umrah', vendor: '', costPkr: 0 });
// A package and a rate that share one document id: bookings and
// enquiries name packages only, so the rate must read 0.
await db.doc('packages/twin').set({ title: 'Twin Umrah', category: 'umrah', pricePkr: 250000, enabled: true });
await db.doc('rates/twin').set({ serviceId: 's1', label: 'Per night', pricePkr: 9000, enabled: true });
await db.doc('bookings/b4').set({ packageId: 'twin', customerName: 'Rabia', totalPkr: 250000 });
await db.doc('inquiries/q3').set({ packageId: 'twin', name: 'Kashif' });
const KEPT = ['invoices', 'finTxns', 'bookings', 'inquiries', 'quotations', 'bookingCosts', 'postingRows', 'services'];
const before = Object.fromEntries(KEPT.map((c) => [c, all(c)]));
const catalogue = () => ({ packages: all('packages'), rates: all('rates'), serviceCosts: all('serviceCosts') });
const startCatalogue = catalogue();

const ITEMS = [{ type: 'package', id: 'umrah-economy-15' }, { type: 'rate', id: 'r1' }];

section('0. The rig');
check('the owner logins were read from the server list', OWNERS.length >= 1 && CEO.includes('@'));

section('1. Only the CEO: everyone else is refused and nothing moves');
{
  let r = await del('', { items: ITEMS, mode: 'everywhere', dryRun: false, confirm: 'DELETE' });
  check('no login: 401', r.status === 401, JSON.stringify(r));
  for (const [label, as] of [['an Accounts manager with costing rights', ACCM],
    ['a finance admin (Finance Manager)', FINADM],
    ['a System Admin with user management', SYS],
    ['a System Admin in Accounts with costing rights', SYSACC],
    ['a website login holding packages.delete', PKG],
    ['an old login whose permissions were never set', LEGACY]]) {
    for (const mode of ['costing', 'everywhere']) {
      r = await del(as, { items: ITEMS, mode, dryRun: false, confirm: 'DELETE' });
      check(`${label} is refused (403), mode ${mode}`, r.status === 403, JSON.stringify(r));
    }
    r = await del(as, { items: ITEMS, mode: 'everywhere', dryRun: true });
    check(`${label} cannot even preview (403)`, r.status === 403);
    r = await removed(as);
    check(`${label} cannot list removed rows (403)`, r.status === 403);
    r = await restore(as, { recordId: 'anything' });
    check(`${label} cannot put a row back (403)`, r.status === 403);
  }
  verified = false;
  r = await del(CEO, { items: ITEMS, mode: 'everywhere', dryRun: false, confirm: 'DELETE' });
  verified = true;
  check('the CEO address with an unverified token is refused (403)', r.status === 403);
  r = await removed('');
  check('no login cannot list removed rows (401)', r.status === 401);
  r = await restore('', { recordId: 'anything' });
  check('no login cannot put a row back (401)', r.status === 401);
  check('after every refusal: packages, rates and standard costs are as they were', same(catalogue(), startCatalogue));
  check('after every refusal: no copies and no activity line',
    all('deletedRecords').length === 0 && all('activity').length === 0);
}

section('2. Bad input is refused (400) and nothing moves');
{
  const bad = [
    ['no rows', { mode: 'costing', dryRun: false, confirm: 'DELETE' }],
    ['an empty list', { items: [], mode: 'costing', dryRun: false, confirm: 'DELETE' }],
    ['rows that are not a list', { items: 'umrah-economy-15', mode: 'costing', dryRun: false, confirm: 'DELETE' }],
    ['an invoice', { items: [{ type: 'invoice', id: 'MF-INV-1' }], mode: 'everywhere', dryRun: false, confirm: 'DELETE' }],
    ['a standard cost named directly', { items: [{ type: 'serviceCost', id: 'package_real-umrah-21' }], mode: 'everywhere', dryRun: false, confirm: 'DELETE' }],
    ['a type borrowed from the object prototype', { items: [{ type: 'constructor', id: 'x' }], mode: 'everywhere', dryRun: false, confirm: 'DELETE' }],
    ['a good row next to a bad one', { items: [{ type: 'package', id: 'umrah-economy-15' }, { type: 'invoice', id: 'MF-INV-1' }], mode: 'everywhere', dryRun: false, confirm: 'DELETE' }],
    ['an empty id', { items: [{ type: 'package', id: '' }], mode: 'costing', dryRun: false, confirm: 'DELETE' }],
    ['a blank id', { items: [{ type: 'package', id: '   ' }], mode: 'costing', dryRun: false, confirm: 'DELETE' }],
    ['an id that is not text', { items: [{ type: 'package', id: 15 }], mode: 'costing', dryRun: false, confirm: 'DELETE' }],
    ['an id over 120 characters', { items: [{ type: 'package', id: 'a'.repeat(121) }], mode: 'costing', dryRun: false, confirm: 'DELETE' }],
    ['an id with a slash', { items: [{ type: 'package', id: 'a/b' }], mode: 'everywhere', dryRun: false, confirm: 'DELETE' }],
    ['a path into another collection', { items: [{ type: 'package', id: '../invoices/MF-INV-1' }], mode: 'everywhere', dryRun: false, confirm: 'DELETE' }],
    ['the id ".."', { items: [{ type: 'rate', id: '..' }], mode: 'everywhere', dryRun: false, confirm: 'DELETE' }],
    ['more than 100 rows', { items: Array.from({ length: 101 }, (_, i) => ({ type: 'package', id: `p${i}` })), mode: 'costing', dryRun: false, confirm: 'DELETE' }],
    ['an unknown mode', { items: ITEMS, mode: 'all', dryRun: false, confirm: 'DELETE' }],
    // Nobody chose a level or said it was not a preview: never a real run.
    ['no mode, with the word', { items: ITEMS, dryRun: false, confirm: 'DELETE' }],
    ['an empty mode, with the word', { items: ITEMS, mode: '', dryRun: false, confirm: 'DELETE' }],
    ['a mode that is not text', { items: ITEMS, mode: 1, dryRun: false, confirm: 'DELETE' }],
    ['a dry run with no mode', { items: ITEMS, dryRun: true }],
    ['no dryRun, with the word', { items: ITEMS, mode: 'costing', confirm: 'DELETE' }],
    ['dryRun null, with the word', { items: ITEMS, mode: 'costing', dryRun: null, confirm: 'DELETE' }],
    ['only the rows and the word (no mode, no dryRun)', { items: ITEMS, confirm: 'DELETE' }],
    ['a dry run that is not true or false', { items: ITEMS, mode: 'everywhere', dryRun: 'yes' }],
    ['the CEO without the word', { items: ITEMS, mode: 'everywhere', dryRun: false }],
    ['the CEO without the word, mode costing', { items: ITEMS, mode: 'costing', dryRun: false }],
    ['the word in small letters', { items: ITEMS, mode: 'everywhere', dryRun: false, confirm: 'delete' }],
    ['dryRun false without the word', { items: ITEMS, mode: 'everywhere', dryRun: false }],
  ];
  for (const [label, body] of bad) {
    const r = await del(CEO, body);
    check(`${label}: 400`, r.status === 400 && typeof r.body.error === 'string', JSON.stringify(r).slice(0, 300));
  }
  let r = await restore(CEO, {});
  check('restore without a record: 400', r.status === 400);
  r = await restore(CEO, { recordId: 'a/b' });
  check('restore of a path: 400', r.status === 400);
  check('after the bad input: nothing changed, no copies, no activity line',
    same(catalogue(), startCatalogue) && all('deletedRecords').length === 0 && all('activity').length === 0);
}

section('3. A dry run lists where each row appears and deletes nothing');
{
  const r = await del(CEO, { items: [{ type: 'package', id: 'umrah-economy-15' }, { type: 'package', id: 'umrah-vip-7' },
    { type: 'rate', id: 'r1' }, { type: 'package', id: 'not-there' }, { type: 'package', id: 'umrah-economy-15' }],
  mode: 'everywhere', dryRun: true });
  const it = r.body.items || [];
  const [e, v, rt, nt] = it;
  check('200 with the dry-run shape', r.status === 200 && r.body.ok === true && r.body.dryRun === true &&
    r.body.mode === 'everywhere' && Array.isArray(r.body.items), JSON.stringify(r.body));
  check('a row named twice is listed once, in the order asked', it.length === 4 &&
    same(it.map((x) => x.id), ['umrah-economy-15', 'umrah-vip-7', 'r1', 'not-there']));
  check('each row has exactly the agreed fields', it.every((x) => same(Object.keys(x).sort(),
    ['bookings', 'category', 'enabled', 'enquiries', 'found', 'hasStandardCost', 'id', 'title', 'type'])));
  check('the Economy Umrah: on the website, Umrah, has a cost, 2 bookings and 1 enquiry',
    e && e.type === 'package' && e.title === 'Economy Umrah Package' && e.found === true && e.enabled === true &&
      e.category === 'umrah' && e.hasStandardCost === true && e.bookings === 2 && e.enquiries === 1, JSON.stringify(e));
  check('a hidden package says it is not on the website', v && v.found === true && v.enabled === false && v.category === 'umrah');
  check('a rate is named with its service, has a cost, no bookings',
    rt && rt.type === 'rate' && rt.title === 'Makkah Hotels — Per night' && rt.hasStandardCost === true &&
      rt.bookings === 0 && rt.enquiries === 0, JSON.stringify(rt));
  check('a row that is not there says found: false', nt && nt.found === false && nt.enabled === false &&
    nt.hasStandardCost === false && nt.title === 'not-there');
  const tw = await del(CEO, { items: [{ type: 'package', id: 'twin' }, { type: 'rate', id: 'twin' }],
    mode: 'everywhere', dryRun: true });
  const [twp, twr] = tw.body.items || [];
  check('a package and a rate with the same id: the package has its booking and enquiry, the rate none',
    tw.status === 200 && twp && twp.type === 'package' && twp.bookings === 1 && twp.enquiries === 1 &&
      twr && twr.type === 'rate' && twr.found === true && twr.bookings === 0 && twr.enquiries === 0, JSON.stringify(tw.body.items));
  check('the dry run deleted and hid nothing', same(catalogue(), startCatalogue));
  check('the dry run kept no copy and wrote no activity line',
    all('deletedRecords').length === 0 && all('activity').length === 0);
  const hundred = Array.from({ length: 100 }, (_, i) => ({ type: i % 2 ? 'rate' : 'package', id: `x${i}` }));
  const h = await del(CEO, { items: hundred, mode: 'costing', dryRun: true });
  check('100 rows at a time is allowed', h.status === 200 && h.body.items.length === 100);
  const id120 = await del(CEO, { items: [{ type: 'package', id: 'b'.repeat(120) }], mode: 'costing', dryRun: true });
  check('an id of exactly 120 characters is allowed', id120.status === 200 && id120.body.items[0].found === false);
  if (CEO2) {
    const r2 = await del(CEO2, { items: ITEMS, mode: 'costing', dryRun: true });
    check('the second listed owner login may preview too', r2.status === 200 && r2.body.items.length === 2);
  }
  check('still nothing changed', same(catalogue(), startCatalogue) && all('deletedRecords').length === 0);
}

let costingBatch = '';
section('4. "Remove from Service Costing": the row is hidden, the package or rate stays, the cost is archived');
{
  const r = await del(CEO, { items: [{ type: 'package', id: 'umrah-economy-15' }, { type: 'rate', id: 'r1' },
    { type: 'package', id: 'baku-tour' }, { type: 'package', id: 'tours-1' }, { type: 'package', id: 'not-there' }],
  mode: 'costing', dryRun: false, confirm: 'DELETE', reason: 'Website sample, never sold' });
  costingBatch = r.body.batchId || '';
  check('200 with the agreed shape: removed 4, deleted 0', r.status === 200 && r.body.ok === true &&
    r.body.mode === 'costing' && r.body.removed === 4 && r.body.deleted === 0 && /^del_\d{14}_[0-9a-f]{6}$/.test(costingBatch) &&
    Array.isArray(r.body.items) && r.body.items.length === 5 && !('dryRun' in r.body), JSON.stringify(r.body));
  check('the packages and the rate are still there, unchanged (website and invoice Umrah form keep them)',
    same(await get('packages/umrah-economy-15'), ECON) && same(await get('rates/r1'), R1) &&
      same(await get('packages/baku-tour'), BAKU) && same(await get('packages/tours-1'), TOURS));
  const m = await get('serviceCosts/package_umrah-economy-15');
  check('the standard cost is replaced by the hidden marker, and nothing else',
    m && same(Object.keys(m).sort(), ['hidden', 'hiddenAt', 'hiddenBy']) && m.hidden === true && m.hiddenBy === CEO &&
      typeof m.hiddenAt === 'string');
  const mb = await get('serviceCosts/package_baku-tour');
  check('a row without a cost gets the marker too, so it leaves the list', mb && mb.hidden === true);
  check('the rate\'s cost is hidden too', (await get('serviceCosts/rate_r1') || {}).hidden === true);
  check('a row that is not there is not touched', !(await has('serviceCosts/package_not-there')));
  const recs = all('deletedRecords');
  const rec = (id) => recs.find((x) => x.docId === id);
  check('one copy per row removed, all in one batch', recs.length === 4 && recs.every((x) => x.batchId === costingBatch));
  const e = rec('umrah-economy-15');
  check('the copy has every agreed field', e && same(Object.keys(e).filter((k) => k !== 'id').sort(),
    ['at', 'batchId', 'by', 'collection', 'data', 'docId', 'kind', 'mode', 'reason', 'restoredAt', 'serviceCost', 'title']),
  JSON.stringify(e && Object.keys(e)));
  check('the copy: the package in full, its old standard cost in full, who, when, why',
    e && e.kind === 'package' && e.collection === 'packages' && e.title === 'Economy Umrah Package' &&
      same(e.data, ECON) && same(e.serviceCost, C_ECON) && e.mode === 'costing' && e.reason === 'Website sample, never sold' &&
      e.by === CEO && typeof e.at === 'string' && e.restoredAt === null);
  check('the rate\'s copy keeps its cost lines', same(rec('r1').serviceCost, C_R1) && same(rec('r1').data, R1) &&
    rec('r1').collection === 'rates' && rec('r1').title === 'Makkah Hotels — Per night');
  check('a row with no cost is copied with serviceCost null', rec('baku-tour').serviceCost === null);
  const log = all('activity');
  const line = log[0] || {};
  check('one activity line: "Service Costing rows removed", module costing, who, what, where the copies are',
    log.length === 1 && line.user === CEO && line.action === 'Service Costing rows removed' && line.module === 'costing' &&
      /umrah-economy-15/.test(line.detail) && /r1/.test(line.detail) && /Website sample/.test(line.detail) &&
      line.note === `Copies kept in deletedRecords (${costingBatch})` && typeof line.at === 'string', JSON.stringify(line));
  const again = await del(CEO, { items: [{ type: 'package', id: 'umrah-economy-15' }, { type: 'rate', id: 'r1' }],
    mode: 'costing', dryRun: false, confirm: 'DELETE' });
  check('removing the same rows again does nothing: no new copy, no new line',
    again.status === 200 && again.body.removed === 0 && all('deletedRecords').length === 4 && all('activity').length === 1);
  const look = await del(CEO, { items: [{ type: 'package', id: 'umrah-economy-15' }], mode: 'costing', dryRun: true });
  check('a hidden row previews with no standard cost', look.body.items[0].hasStandardCost === false &&
    look.body.items[0].found === true);
  check('the real Umrah package and its cost are untouched', same(await get('packages/real-umrah-21'), REAL) &&
    same(await get('serviceCosts/package_real-umrah-21'), C_REAL));
}

// The console's cost editor merges into the document: a cost typed on a
// hidden row keeps the marker and adds fields (admin_providers saveDoc).
await db.doc('serviceCosts/package_tours-1').set({ linkedType: 'package', linkedId: 'tours-1', label: 'Turkey Tour',
  costPkr: 215000 }, { merge: true });

await sleep(5);
let everyBatch = '';
section('5. "Delete everywhere": the package, rate and cost are deleted, copies kept');
{
  await db.doc('serviceCosts/package_umrah-vip-7').set(C_VIP);
  const r = await del(CEO, { items: [{ type: 'package', id: 'umrah-vip-7' }, { type: 'rate', id: 'r2' },
    { type: 'package', id: 'umrah-economy-15' }, { type: 'package', id: 'ghost' }],
  mode: 'everywhere', dryRun: false, confirm: 'DELETE', reason: 'Never sold' });
  everyBatch = r.body.batchId || '';
  check('200: 4 rows removed, 3 packages and rates deleted', r.status === 200 && r.body.mode === 'everywhere' &&
    r.body.removed === 4 && r.body.deleted === 3 && everyBatch && everyBatch !== costingBatch, JSON.stringify(r.body));
  check('the answer lists where each row was', (r.body.items || []).find((x) => x.id === 'umrah-economy-15').bookings === 2);
  check('the VIP package and its cost are gone', !(await has('packages/umrah-vip-7')) && !(await has('serviceCosts/package_umrah-vip-7')));
  check('the rate is gone', !(await has('rates/r2')));
  check('the Economy package and its hidden marker are gone',
    !(await has('packages/umrah-economy-15')) && !(await has('serviceCosts/package_umrah-economy-15')));
  check('a standard cost with no package left is gone too', !(await has('serviceCosts/package_ghost')));
  const recs = all('deletedRecords').filter((x) => x.batchId === everyBatch);
  const rec = (id) => recs.find((x) => x.docId === id);
  check('a full copy of each is kept', recs.length === 4 && same(rec('umrah-vip-7').data, VIP) &&
    same(rec('umrah-vip-7').serviceCost, C_VIP) && same(rec('r2').data, R2) && rec('r2').serviceCost === null &&
    same(rec('umrah-economy-15').data, ECON) && rec('umrah-economy-15').serviceCost.hidden === true &&
    rec('ghost').data === null && same(rec('ghost').serviceCost, C_GHOST) &&
    recs.every((x) => x.mode === 'everywhere' && x.by === CEO && x.reason === 'Never sold' && x.restoredAt === null));
  const line = all('activity').find((a) => a.action === 'Service Costing rows deleted');
  check('one activity line "Service Costing rows deleted"', !!line && line.user === CEO && line.module === 'costing' &&
    /umrah-vip-7/.test(line.detail) && line.note === `Copies kept in deletedRecords (${everyBatch})` &&
    all('activity').length === 2);
  const again = await del(CEO, { items: [{ type: 'package', id: 'umrah-vip-7' }, { type: 'rate', id: 'r2' }],
    mode: 'everywhere', dryRun: false, confirm: 'DELETE' });
  check('a second press finds nothing', again.status === 200 && again.body.removed === 0 && again.body.deleted === 0 &&
    all('activity').length === 2 && all('deletedRecords').length === 8);
  check('other packages and rates are untouched', same(await get('packages/real-umrah-21'), REAL) &&
    same(await get('packages/baku-tour'), BAKU) && same(await get('rates/r1'), R1) &&
    same(await get('serviceCosts/package_real-umrah-21'), C_REAL));
}

section('6. The removed list: the CEO only, newest first, not yet put back');
await db.doc('deletedRecords/other-module').set({ kind: 'invoice', collection: 'invoices', docId: 'MF-INV-9',
  title: 'Not a costing row', restoredAt: null, at: '2099-01-01T00:00:00.000Z' });
let list = [];
{
  const r = await removed(CEO);
  list = r.body.records || [];
  check('200 with the records', r.status === 200 && r.body.ok === true && Array.isArray(r.body.records));
  check('8 rows, a record of another kind is not listed', list.length === 8 && !list.some((x) => x.id === 'other-module'));
  check('each record has exactly the agreed fields (no copy of the data)', list.every((x) => same(Object.keys(x).sort(),
    ['at', 'batchId', 'by', 'docId', 'id', 'kind', 'mode', 'reason', 'title'])));
  check('newest first: the "everywhere" batch before the "costing" batch',
    list.slice(0, 4).every((x) => x.batchId === everyBatch) && list.slice(4).every((x) => x.batchId === costingBatch) &&
      list.every((x, i) => i === 0 || String(list[i - 1].at) >= String(x.at)));
  check('the list says what, how and who', list.some((x) => x.docId === 'umrah-vip-7' && x.kind === 'package' &&
    x.mode === 'everywhere' && x.title === 'VIP Umrah Package' && x.by === CEO && x.reason === 'Never sold'));
  if (CEO2) check('the second listed owner sees the same list', same((await removed(CEO2)).body.records, list));
}
const recId = (docId, mode) => (list.find((x) => x.docId === docId && x.mode === mode) || {}).id || 'missing';

section('7. Putting a row back');
{
  let r = await restore(CEO, { recordId: 'no-such-record' });
  check('an unknown record: 404', r.status === 404);
  r = await restore(CEO, { recordId: 'other-module' });
  check('a record of another kind: 404, untouched', r.status === 404 && (await get('deletedRecords/other-module')).restoredAt === null);

  const vip = recId('umrah-vip-7', 'everywhere');
  r = await restore(CEO, { recordId: vip });
  check('a deleted package comes back exactly, with its standard cost', r.status === 200 && r.body.ok === true &&
    same(await get('packages/umrah-vip-7'), VIP) && same(await get('serviceCosts/package_umrah-vip-7'), C_VIP), JSON.stringify(r.body));
  const stamped = await get(`deletedRecords/${vip}`);
  check('the record is stamped with who put it back and when, and keeps its copy',
    typeof stamped.restoredAt === 'string' && stamped.restoredBy === CEO && same(stamped.data, VIP));
  const line = all('activity').find((a) => a.action === 'Service Costing row restored');
  check('one activity line for the restore', !!line && line.user === CEO && line.module === 'costing' &&
    /umrah-vip-7/.test(line.detail) && line.note === `Restored from deletedRecords (${everyBatch})`);
  r = await restore(CEO, { recordId: vip });
  check('putting it back twice: 409, nothing changes', r.status === 409 && same(await get('packages/umrah-vip-7'), VIP) &&
    all('activity').filter((a) => a.action === 'Service Costing row restored').length === 1);

  const NEW_R2 = { serviceId: 's2', label: 'One way from', pricePkr: 70000, enabled: true };
  await db.doc('rates/r2').set(NEW_R2);
  const r2 = recId('r2', 'everywhere');
  r = await restore(CEO, { recordId: r2 });
  check('the id was taken again: 409, the new rate is not overwritten, the record stays open',
    r.status === 409 && same(await get('rates/r2'), NEW_R2) && (await get(`deletedRecords/${r2}`)).restoredAt === null);

  const r1 = recId('r1', 'costing');
  r = await restore(CEO, { recordId: r1 });
  check('a hidden rate comes back to Service Costing with its old cost lines',
    r.status === 200 && same(await get('serviceCosts/rate_r1'), C_R1) && same(await get('rates/r1'), R1));
  r = await restore(CEO, { recordId: recId('baku-tour', 'costing') });
  check('a hidden row that had no cost: the marker goes, nothing else',
    r.status === 200 && !(await has('serviceCosts/package_baku-tour')) && same(await get('packages/baku-tour'), BAKU));
  r = await restore(CEO, { recordId: recId('tours-1', 'costing') });
  check('a cost typed on the row after it was hidden is kept, and the row shows again',
    r.status === 200 && same(await get('serviceCosts/package_tours-1'),
      { linkedType: 'package', linkedId: 'tours-1', label: 'Turkey Tour', costPkr: 215000 }), JSON.stringify(await get('serviceCosts/package_tours-1')));

  const econCosting = recId('umrah-economy-15', 'costing');
  r = await restore(CEO, { recordId: econCosting });
  check('removed, then deleted everywhere: the older removal waits (409) until the package is back',
    r.status === 409 && !(await has('serviceCosts/package_umrah-economy-15')) &&
      (await get(`deletedRecords/${econCosting}`)).restoredAt === null);
  r = await restore(CEO, { recordId: recId('umrah-economy-15', 'everywhere') });
  check('the package comes back, still off Service Costing (its marker comes back with it)',
    r.status === 200 && same(await get('packages/umrah-economy-15'), ECON) &&
      (await get('serviceCosts/package_umrah-economy-15') || {}).hidden === true);
  r = await restore(CEO, { recordId: econCosting });
  check('then the removal is put back: its old standard cost returns',
    r.status === 200 && same(await get('serviceCosts/package_umrah-economy-15'), C_ECON));

  r = await restore(CEO, { recordId: recId('ghost', 'everywhere') });
  check('a cost with no package comes back on its own', r.status === 200 && same(await get('serviceCosts/package_ghost'), C_GHOST) &&
    !(await has('packages/ghost')));

  const left = (await removed(CEO)).body.records || [];
  check('the removed list leaves out what was put back', left.length === 1 && left[0].docId === 'r2');
  check('one activity line per restore', all('activity').filter((a) => a.action === 'Service Costing row restored').length === 7);
  if (CEO2) {
    r = await restore(CEO2, { recordId: vip });
    check('the second owner gets the same answer (409 already put back)', r.status === 409);
  }
}

section('8. No invoice, ledger, quotation, booking or posting record changed');
{
  for (const c of KEPT) {
    const now = all(c);
    check(`${c}: same count (${before[c].length}) and same content`, now.length === before[c].length && same(now, before[c]));
  }
  check('the real Umrah package and its standard cost are as they were', same(await get('packages/real-umrah-21'), REAL) &&
    same(await get('serviceCosts/package_real-umrah-21'), C_REAL));
  const touched = new Set([...db.store.keys()].map((k) => k.split('/')[0]));
  const expected = new Set(['staff', 'financeUsers', 'packages', 'rates', 'services', 'serviceCosts', 'deletedRecords',
    'activity', ...KEPT]);
  check('no other collection was written', [...touched].every((c) => expected.has(c)), [...touched].join(', '));
}

section('9. Missing costs: the Posting Center count of imported entries with no vendor cost');
{
  // Its own database: these rows must not touch the records above.
  const sp = require('../../functions/service-posting.js');
  const pdb = memDb();
  const papp = createApp(pdb, { log: { info() {}, warn() {}, error() {} },
    auth: { verifyIdToken: async () => ({ email: CEO, email_verified: true }) } });
  const psrv = await new Promise((r) => { const s = papp.listen(0, '127.0.0.1', () => r(s)); });
  const row = (id, extra) => ({ id, service: 'visa', state: 'imported', agentId: 'a1', fields: { salePkr: 30000 }, ...extra });
  const rows = [
    row('a-nothing', { cost: {} }),
    row('b-cost-no-vendor-1', { cost: { costPkr: 25000 } }),
    row('b-cost-no-vendor-2', { cost: { costPkr: 26000 } }),
    row('c-vendor-no-cost', { cost: { vendorId: 'v1', vendorName: 'V', costPkr: 0 } }),
    row('d-complete', { cost: { vendorId: 'v1', vendorName: 'V', costPkr: 25000 } }),
    row('e-posted-no-cost', { cost: {}, posting: { invoice: 'MF-INV-9' } }),
    row('f-set-aside', { state: 'rejected' }),
    row('g-not-valid-no-cost', { state: 'invalid' }),
  ];
  const s = sp.summarise(rows);
  check('postReasons as before: a vendor with no cost reads "Cost missing"',
    same(sp.postReasons(rows[3]), ['Cost missing']) && same(sp.postReasons(rows[1]), ['Vendor missing']));
  check('noCost counts the unposted rows with no vendor cost: no vendor and no cost, a vendor with no cost, ' +
    'a row not valid yet (3); not a cost without a vendor, not a posted row, not a set-aside row',
  s.all.noCost === 3 && s.services.visa.noCost === 3, JSON.stringify(s.all));
  check('noVendor is unchanged for the Posting Center badges (4)', s.all.noVendor === 4 && s.services.visa.noVendor === 4);
  for (const r of rows) await pdb.doc(`postingRows/${r.id}`).set(r);
  const res = await fetch(`http://127.0.0.1:${psrv.address().port}/admin/posting/summary`,
    { headers: { Authorization: 'Bearer x' } });
  const body = await res.json().catch(() => ({}));
  check('GET /admin/posting/summary passes noCost through, for all and per service',
    res.status === 200 && body.all && body.all.noCost === 3 && body.services.visa.noCost === 3 &&
      body.all.noVendor === 4, JSON.stringify(body.all));
  psrv.close();
}

srv.close();
console.log(`\ncostingdelete: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
