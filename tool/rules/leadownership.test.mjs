/**
 * Lead ownership on the server: intake, duplicates, claim, release,
 * reassign, and the route's gates.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/leadownership.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const lo = require('../../functions/lead-ownership.js');
const { createApp } = require('../../server/app.js');
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const NOW = Date.parse('2026-12-14T06:00:00Z');
const at = (h) => new Date(NOW + h * 3600000).toISOString();
const get = async (db, path) => (await db.doc(path).get()).data();
const notes = (db, id) => [...db.store.entries()].filter(([k]) => k.startsWith(`inquiries/${id}/notes/`)).map(([, v]) => v);
const who = (email, dept, extra = {}) => lo.leadCaller(email, { name: email.split('@')[0], department: dept, ...extra });
const ali = who('ali@mf.dev', 'sales'), bilal = who('bilal@mf.dev', 'sales'), visa = who('visa@mf.dev', 'visas');
const boss = who('boss@mf.dev', 'sales', { perms: { 'leads.manage': true } });

console.log('\n1. intake');
{
  const db = memDb();
  await db.doc('inquiries/a').set({ name: 'Sana', phone: '0300 1234567', service: 'Umrah 15 day', createdAt: at(-1) });
  let r = await lo.intakeLead(db, 'inquiries', 'a', await get(db, 'inquiries/a'), { now: NOW });
  let a = await get(db, 'inquiries/a');
  check('a website enquiry becomes an available lead', r.patched && a.handledBy === '' && a.status === 'new' && a.dept === 'umrah'
    && a.phoneKey === '001234567' && !!a.intakeAt, JSON.stringify(a));
  r = await lo.intakeLead(db, 'inquiries', 'a', a, { now: NOW });
  check('a second sight changes nothing', r.patched === false);
  await db.doc('inquiries/b').set({ name: 'Sana', phone: '+92 300 1234567', service: 'Umrah 15 day', message: 'please call', createdAt: at(-0.5) });
  r = await lo.intakeLead(db, 'inquiries', 'b', await get(db, 'inquiries/b'), { now: NOW });
  a = await get(db, 'inquiries/a');
  check('the same enquiry sent again is marked a duplicate of the first', r.duplicateOf === 'a' && (await get(db, 'inquiries/b')).duplicateOf === 'a');
  check('and the first lead is told', a.resubmitCount === 1 && notes(db, 'a').some((n) => n.kind === 'resubmit'));
  await db.doc('inquiries/c').set({ name: 'Sana', phone: '03001234567', service: 'Turkey visa', createdAt: at(-0.2) });
  r = await lo.intakeLead(db, 'inquiries', 'c', await get(db, 'inquiries/c'), { now: NOW });
  check('a different enquiry from the same customer is its own lead', !r.duplicateOf);
  await db.doc('inquiries/old').set({ name: 'Old', phone: '03001234567', service: 'Umrah 15 day', assignedTo: 'Ali@mf.dev', createdAt: at(-900) });
  await db.doc('bookings/bk').set({ customerName: 'B', packageTitle: 'Umrah', status: 'pending', createdAt: at(-900) });
  const s = await lo.sweepLeadIntake(db, { now: NOW });
  const old = await get(db, 'inquiries/old'), bk = await get(db, 'bookings/bk');
  check('an old assigned lead stays with that person', old.handledBy === 'ali@mf.dev' && s.inquiries >= 1);
  check('a website booking gets its own pipeline status', bk.crmStatus === 'new' && bk.status === 'pending' && bk.handledBy === '');

  await db.doc('hotelRequests/r1').set({ number: 'MF-REQ-1', customerName: 'Hamza', phone: '03215550001', email: 'H@x.com',
    service: 'transport', city: 'Jeddah › Makkah', createdAt: at(-0.1) });
  r = await lo.mirrorRequestLead(db, 'r1', await get(db, 'hotelRequests/r1'), { now: NOW });
  const lead = await get(db, 'inquiries/req_r1');
  check('a website supplier request becomes one lead', r.created && lead.name === 'Hamza' && lead.requestRef === 'MF-REQ-1'
    && lead.dept === 'transport' && lead.handledBy === '' && lead.fanout.done === true, JSON.stringify(lead));
  r = await lo.mirrorRequestLead(db, 'r1', await get(db, 'hotelRequests/r1'), { now: NOW });
  check('and only one', r.created === false);
  await db.doc('inquiries/twin').set({ requestRef: 'MF-REQ-2', name: 'X', phone: '1' });
  await db.doc('hotelRequests/r2').set({ number: 'MF-REQ-2', customerName: 'X', phone: '1' });
  r = await lo.mirrorRequestLead(db, 'r2', await get(db, 'hotelRequests/r2'), { now: NOW });
  check('a form that saved its own lead is not given a second', r.created === false && !(await db.doc('inquiries/req_r2').get()).exists);
  await db.doc('hotelRequests/r3').set({ number: 'MF-REQ-3', customerName: 'Desk', phone: '2', createdBy: 'staff@mf.dev' });
  check('a request typed at the desk is not a website lead',
    (await lo.mirrorRequestLead(db, 'r3', await get(db, 'hotelRequests/r3'))).created === false);
}

console.log('\n2. claim, release, reassign');
{
  const db = memDb();
  const seed = (id, extra = {}) => db.doc(`inquiries/${id}`).set({ name: 'Customer', phone: '03001112223', dept: 'umrah', status: 'new', handledBy: '', ...extra });
  await seed('l1');
  await db.doc('staff/bilal@mf.dev').set({ name: 'Bilal', department: 'sales', enabled: true });
  await db.doc('staff/gone@mf.dev').set({ name: 'Gone', department: 'sales', enabled: false });
  const [r1, r2] = await Promise.all([
    lo.claimLead(db, { collection: 'inquiries', id: 'l1', who: ali, now: NOW }),
    lo.claimLead(db, { collection: 'inquiries', id: 'l1', who: bilal, now: NOW }),
  ]);
  let l = await get(db, 'inquiries/l1');
  check('two claims at once: exactly one owner', [r1.ok, r2.ok].filter(Boolean).length === 1 && l.handledBy === 'ali@mf.dev'
    && l.assignedTo === 'ali@mf.dev' && l.claimCount === 1, JSON.stringify([r1, r2]));
  check('the loser is told, without the customer', r2.status === 409 && !/Customer|0300/.test(r2.error));
  check('the claim is on the timeline and the activity feed', notes(db, 'l1').some((n) => n.kind === 'claim')
    && [...db.store.entries()].some(([k, v]) => k.startsWith('activity/') && v.action === 'handle' && v.refId === 'l1' && !/0300|Customer/.test(JSON.stringify(v))));
  check('a colleague cannot open it, the holder and a manager can',
    !lo.canOpenLead(bilal, l) && lo.canOpenLead(ali, l) && lo.canOpenLead(boss, l));
  check('a colleague cannot release it', (await lo.releaseLead(db, { collection: 'inquiries', id: 'l1', who: bilal })).status === 403);
  check('nor reassign it', (await lo.reassignLead(db, { collection: 'inquiries', id: 'l1', who: bilal, to: 'bilal@mf.dev', reason: 'mine' })).status === 403);
  let r = await lo.releaseLead(db, { collection: 'inquiries', id: 'l1', who: ali, reason: 'on leave', now: NOW });
  l = await get(db, 'inquiries/l1');
  check('the holder releases it', r.ok && l.handledBy === '' && l.releasedBy === 'ali@mf.dev' && l.lastOwner === 'ali@mf.dev');
  r = await lo.claimLead(db, { collection: 'inquiries', id: 'l1', who: bilal, now: NOW });
  l = await get(db, 'inquiries/l1');
  check('and a colleague claims the released lead', r.ok && l.handledBy === 'bilal@mf.dev' && l.claimCount === 2);
  check('a reassignment needs a reason', (await lo.reassignLead(db, { collection: 'inquiries', id: 'l1', who: boss, to: 'ali@mf.dev', reason: '' })).status === 400);
  check('and an active employee', (await lo.reassignLead(db, { collection: 'inquiries', id: 'l1', who: boss, to: 'gone@mf.dev', reason: 'cover' })).status === 400);
  await db.doc('staff/ali@mf.dev').set({ name: 'Ali', department: 'sales', enabled: true });
  const before = notes(db, 'l1').length;
  r = await lo.reassignLead(db, { collection: 'inquiries', id: 'l1', who: boss, to: 'ali@mf.dev', reason: 'Bilal has left', now: NOW });
  l = await get(db, 'inquiries/l1');
  const tl = notes(db, 'l1');
  check('a manager reassigns it', r.ok && l.handledBy === 'ali@mf.dev' && l.handledByName === 'Ali' && l.lastOwner === 'bilal@mf.dev');
  check('the previous holder loses it', !lo.canOpenLead(bilal, l));
  check('the reason and the whole history stay', tl.length === before + 1 && tl.some((n) => n.kind === 'reassign' && n.reason === 'Bilal has left')
    && tl.filter((n) => n.kind === 'claim').length === 2 && tl.some((n) => n.kind === 'release'));
  await seed('v1', { dept: 'visas' }); await seed('won', { status: 'won' });
  check('the Visa desk cannot take an Umrah lead', (await lo.claimLead(db, { collection: 'inquiries', id: 'l2x', who: visa })).status === 404
    && (await (async () => { await seed('u2'); return lo.claimLead(db, { collection: 'inquiries', id: 'u2', who: visa }); })()).status === 403);
  check('but takes its own', (await lo.claimLead(db, { collection: 'inquiries', id: 'v1', who: visa })).ok);
  check('a closed lead cannot be claimed', (await lo.claimLead(db, { collection: 'inquiries', id: 'won', who: ali })).status === 409);
  await seed('dup', { duplicateOf: 'u2' });
  await lo.claimLead(db, { collection: 'inquiries', id: 'u2', who: ali });
  check('a duplicate follows the first lead\'s owner', (await get(db, 'inquiries/dup')).handledBy === 'ali@mf.dev');
}

console.log('\n3. the route');
{
  const db = memDb();
  let email = '';
  const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
    auth: { verifyIdToken: async () => ({ email, email_verified: true }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const post = async (body, headers = { Authorization: 'Bearer x' }) => {
    const r = await fetch(`http://127.0.0.1:${srv.address().port}/admin/leads/ownership`, { method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const staff = (e, department, perms) => db.doc(`staff/${e}`).set({ name: e, department, enabled: true, permsConfigured: true, perms });
  await staff('ali@mf.dev', 'sales', { 'crm.view': true, 'crm.edit': true });
  await staff('bilal@mf.dev', 'sales', { 'crm.view': true, 'crm.edit': true });
  await staff('hr@mf.dev', 'hr', { 'users.view': true });
  await staff('boss@mf.dev', 'sales', { 'crm.view': true, 'crm.edit': true, 'leads.manage': true });
  await db.doc('inquiries/l1').set({ name: 'Customer', phone: '0300', dept: 'umrah', status: 'new', handledBy: '' });
  const claim = { action: 'claim', collection: 'inquiries', id: 'l1' };
  check('no sign-in: 401', (await post(claim, {})).status === 401);
  email = 'hr@mf.dev';
  check('another department: 403', (await post(claim)).status === 403);
  email = 'ali@mf.dev';
  let r = await post(claim);
  check('an employee claims', r.status === 200 && r.body.ok === true);
  email = 'bilal@mf.dev';
  r = await post(claim);
  check('the second is refused with no customer details', r.status === 409 && !JSON.stringify(r.body).includes('0300'));
  check('and cannot release or reassign it', (await post({ ...claim, action: 'release' })).status === 403
    && (await post({ ...claim, action: 'reassign', to: 'bilal@mf.dev', reason: 'want it' })).status === 403);
  email = 'boss@mf.dev';
  r = await post({ ...claim, action: 'reassign', to: 'bilal@mf.dev', reason: 'workload' });
  check('a manager reassigns', r.status === 200 && (await get(db, 'inquiries/l1')).handledBy === 'bilal@mf.dev');
  check('an unknown action or lead is refused', (await post({ ...claim, action: 'steal' })).status === 400
    && (await post({ ...claim, collection: 'invoices' })).status !== 200);
  srv.close();
}
console.log(`\nleadownership: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
