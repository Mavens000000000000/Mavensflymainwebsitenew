/**
 * Visa Travel & Return Tracking: the dates, the day counts, the
 * statuses, the confirmed return, and who may read and change them.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/visatravel.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const vt = require('../../functions/visa-travel.js');
const { createApp } = require('../../server/app.js');
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const who = { email: 'ops@mf.dev', name: 'Ops' };
const T = '2026-12-20';
const st = (t, today = T, o) => vt.travelStatus(t, today, o);

console.log('\n1. dates and day counts');
{
  check('the company day is Pakistan\'s, not the server\'s',
    vt.companyToday(Date.parse('2026-12-19T19:30:00Z')) === '2026-12-20' && vt.companyToday(Date.parse('2026-12-19T18:30:00Z')) === '2026-12-19');
  check('15 Dec 2026 to 05 Jan 2027 is 21 days', st({ departure: '2026-12-15', return: '2027-01-05' }).plannedDays === 21);
  check('dates read DD MMM YYYY', vt.showDate('2026-12-05') === '05 Dec 2026');
  check('an impossible date is refused', !vt.checkDates({ departure: '2026-02-30' }).ok && !vt.checkDates({ return: '12/01/2026' }).ok);
  check('a return before the departure is refused', !vt.checkDates({ departure: '2026-12-15', return: '2026-12-14' }).ok);
  check('same-day return and either date alone are accepted', vt.checkDates({ departure: '2026-12-15', return: '2026-12-15' }).ok
    && vt.checkDates({ departure: '2026-12-15' }).ok && vt.checkDates({ return: '2026-12-15' }).ok && vt.checkDates({}).ok);
  const t = { departure: '2026-12-15', return: '2027-01-04' };
  check('15 days remaining', st(t).remainingDays === 15 && st(t).remaining === '15 Days Remaining' && st(t).status === 'travelling');
  check('one day later, 14, with nothing saved', st(t, '2026-12-21').remainingDays === 14);
  check('1 day reads in the singular', st(t, '2027-01-03').remaining === '1 Day Remaining');
  check('the return day reads Return Today', st(t, '2027-01-04').remaining === 'Return Today' && st(t, '2027-01-04').status === 'returningToday');
  check('three days past is 3 Days Overdue, not Returned', st(t, '2027-01-07').remaining === '3 Days Overdue' && st(t, '2027-01-07').status === 'overdue');
  check('before departure: Upcoming', st(t, '2026-12-01').status === 'upcoming' && st(t, '2026-12-01').daysToDeparture === 14);
  check('one date only: incomplete, no stay and no wrong count', st({ departure: '2026-12-15' }).status === 'incomplete'
    && st({ departure: '2026-12-15' }).plannedDays === null && st({ departure: '2026-12-15' }).remaining === ''
    && st({ return: '2027-01-04' }).status === 'incomplete' && st({ return: '2027-01-04' }).plannedDays === null);
  check('no dates: No Travel Dates', st({}).status === 'none' && st(null).statusLabel === 'No Travel Dates');
  check('a reversed posting is not an active traveller', st(t, T, { posted: false }).status === 'reversed');
}

console.log('\n2. the confirmed return');
{
  const ctx = { at: '2027-01-08T05:00:00.000Z', today: '2027-01-08' };
  let r = vt.applyTravelOp(null, { op: 'dates', departure: '2026-12-15', return: '2027-01-04' }, who, ctx);
  let t = r.next;
  check('dates are entered with a history line', r.ok && t.departure === '2026-12-15' && t.history.length === 1 && t.updatedByName === 'Ops');
  check('saving the same dates writes nothing', vt.applyTravelOp(t, { op: 'dates', departure: '2026-12-15', return: '2027-01-04' }, who, ctx).next === null);
  check('past the return date it stays overdue', st(t, ctx.today).status === 'overdue');
  check('a future actual return is refused', !vt.applyTravelOp(t, { op: 'returned', actual: '2027-01-09' }, who, ctx).ok);
  check('one before the departure is refused', !vt.applyTravelOp(t, { op: 'returned', actual: '2026-12-01' }, who, ctx).ok);
  check('one with no date is refused', !vt.applyTravelOp(t, { op: 'returned' }, who, ctx).ok);
  r = vt.applyTravelOp(t, { op: 'returned', actual: '2027-01-06' }, who, ctx); t = r.next;
  check('a confirmed return records the date, the time and the employee', r.ok && t.returned.actual === '2027-01-06'
    && t.returned.at === ctx.at && t.returned.byName === 'Ops' && st(t, ctx.today).status === 'returned' && st(t, ctx.today).remaining === 'Returned');
  check('it cannot be confirmed twice', !vt.applyTravelOp(t, { op: 'returned', actual: '2027-01-06' }, who, ctx).ok);
  check('a correction needs a reason', !vt.applyTravelOp(t, { op: 'undoReturned', reason: '' }, who, ctx).ok);
  r = vt.applyTravelOp(t, { op: 'undoReturned', reason: 'wrong passenger ticked' }, who, ctx); t = r.next;
  check('a corrected confirmation goes back to overdue and keeps the history', r.ok && t.returned === null && st(t, ctx.today).status === 'overdue'
    && t.history.length === 3 && t.history[1].action === 'returned' && /wrong passenger/.test(t.history[2].text));
  r = vt.applyTravelOp(t, { op: 'dates', departure: '2026-12-15', return: '2027-01-20' }, who, ctx);
  check('changing a date recalculates the stay', st(r.next, ctx.today).plannedDays === 36 && st(r.next, ctx.today).remainingDays === 12 && r.next.history.length === 4);
}

console.log('\n3. the report and its gates');
{
  const db = memDb();
  let email = '';
  const app = createApp(db, { log: { info() {}, warn() {}, error() {} }, FieldValue: { delete: () => ({ __delete: true }) },
    auth: { verifyIdToken: async () => ({ email, email_verified: true }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const url = `http://127.0.0.1:${srv.address().port}/admin/visa-travel`;
  const call = async (body) => {
    const r = await fetch(url, body ? { method: 'POST', headers: { Authorization: 'Bearer x', 'Content-Type': 'application/json' }, body: JSON.stringify(body) }
      : { headers: { Authorization: 'Bearer x' } });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const staff = (e, department, perms) => db.doc(`staff/${e}`).set({ name: e.split('@')[0], department, enabled: true, permsConfigured: true, perms });
  await staff('visa@mf.dev', 'visas', { 'bookings.view': true, 'bookings.update': true });
  await staff('acc@mf.dev', 'accounts', { 'accounts.view': true, 'accounts.post': true });
  await staff('ticket@mf.dev', 'ticketing', { 'bookings.view': true, 'bookings.update': true });
  await staff('hr@mf.dev', 'hr', { 'users.view': true });
  await staff('view@example.test', 'visas', { 'bookings.view': true });
  const today = vt.companyToday();
  const day = (n) => new Date(Date.parse(`${today}T00:00:00Z`) + n * 86400000).toISOString().slice(0, 10);
  const row = (id, name, extra = {}) => db.doc(`postingRows/${id}`).set({ service: 'visa', state: 'imported',
    fields: { name, passportNumber: `PP${id}`, visaType: 'Umrah', salePkr: 50000 }, agentId: 'ag1', agentName: 'Al Noor Travels',
    posting: { ref: 'POST-1', invoice: 'INV-1', amountPkr: 50000, by: 'acc@mf.dev', byName: 'acc', at: '2026-12-10T05:00:00.000Z' }, ...extra });
  await row('r1', 'No Dates');
  await row('r2', 'Travelling', { travel: { departure: day(-5), return: day(10) } });
  await row('r3', 'Overdue', { travel: { departure: day(-30), return: day(-3) } });
  await row('r4', 'Today', { travel: { departure: day(-9), return: day(0) } });
  await row('r5', 'Never Posted', { posting: null });
  await row('r6', 'Reversed', { posting: null, travel: { departure: day(-5), return: day(10) },
    reversals: [{ ref: 'POST-0', invoice: 'INV-0', postedBy: 'acc', postedAt: '2026-12-01T05:00:00.000Z', by: 'acc@mf.dev', at: '2026-12-02T05:00:00.000Z', reason: 'wrong agent' }] });
  await db.doc('postingRows/t1').set({ service: 'ticket', fields: { name: 'Ticket' }, posting: { invoice: 'INV-9' } });
  await db.doc('invoices/INV-1').set({ number: 'INV-1', totalPkr: 50000, paidPkr: 0 });

  email = 'hr@mf.dev';
  check('another department is refused', (await call()).status === 403);
  email = 'ticket@mf.dev';
  check('a desk of another service is refused', (await call()).status === 403);
  email = 'acc@mf.dev';
  let r = await call();
  const by = (id) => r.body.rows.find((x) => x.id === id);
  check('Accounts reads the report', r.status === 200 && r.body.canEdit === false && r.body.today === today);
  check('only posted visas are in it: never-posted and other services are not',
    r.body.rows.length === 5 && !by('r5') && !by('t1'), `${r.body.rows.length}`);
  check('each line carries its agent, passenger, passport and posting', by('r2').agentName === 'Al Noor Travels' && by('r2').name === 'Travelling'
    && by('r2').passportNumber === 'PPr2' && by('r2').ref === 'POST-1' && by('r2').postedBy === 'acc');
  check('the statuses are today\'s', by('r1').status === 'none' && by('r2').status === 'travelling' && by('r2').remainingDays === 10
    && by('r2').plannedDays === 15 && by('r3').status === 'overdue' && by('r3').remaining === '3 Days Overdue' && by('r4').status === 'returningToday');
  check('a reversed posting is shown as reversed, not as a posted visa', by('r6').status === 'reversed' && by('r6').posted === false && by('r6').reversedReason === 'wrong agent');
  const s = r.body.summary;
  check('the cards count live travellers only', s.total === 4 && s.travelling === 2 && s.overdue === 1 && s.within7 === 1 && s.within15 === 2
    && s.returned === 0 && s.missing === 1 && s.reversed === 1, JSON.stringify(s));
  // The owner, 22 Dec: Edit on a posted visa carries the dates, and
  // Accounts, who post it, are the ones who have that Edit.
  check('Accounts, who may post, set the travel dates', r.body.canSetDates === true
    && (await call({ id: 'r1', op: 'dates', departure: day(2), return: day(9) })).status === 200);
  r = await call({ id: 'r3', op: 'returned', actual: day(-2) });
  check('but cannot confirm a return', r.status === 403 && /confirm or correct a return/.test(r.body.error), JSON.stringify(r.body));
  check('nor take one back', (await call({ id: 'r3', op: 'undoReturned', reason: 'by mistake' })).status === 403);
  email = 'view@example.test';
  r = await call();
  check('a login that only reads the visas changes nothing', r.status === 200 && r.body.canEdit === false && r.body.canSetDates === false
    && (await call({ id: 'r1', op: 'dates', departure: day(1), return: day(9) })).status === 403
    && (await call({ id: 'r3', op: 'returned', actual: day(-2) })).status === 403);

  email = 'visa@mf.dev';
  r = await call();
  check('the visa desk can do both', r.body.canEdit === true && r.body.canSetDates === true);
  const before = JSON.stringify([(await db.doc('postingRows/r1').get()).data().posting, (await db.doc('invoices/INV-1').get()).data()]);
  r = await call({ id: 'r1', op: 'dates', departure: day(2), return: day(1) });
  check('a return before the departure is refused by the server', r.status === 400);
  r = await call({ id: 'r1', op: 'dates', departure: day(1), return: day(9) });
  check('dates are added later, on the same visa row', r.status === 200 && r.body.row.status === 'upcoming' && r.body.row.plannedDays === 8
    && r.body.row.updatedBy === 'visa');
  r = await call({ id: 'r3', op: 'returned', actual: day(-2) });
  check('the return is confirmed', r.status === 200 && r.body.row.status === 'returned' && r.body.row.returnedActual === day(-2) && r.body.row.returnedBy === 'visa');
  r = await call();
  check('and the counts move at once', r.body.summary.overdue === 0 && r.body.summary.returned === 1 && r.body.summary.upcoming === 1);
  r = await call({ id: 'r3', op: 'undoReturned', reason: 'confirmed by mistake' });
  check('a mistaken confirmation is corrected, history kept', r.status === 200 && r.body.row.status === 'overdue' && r.body.row.history.length === 2);
  check('a return cannot be confirmed on a reversed posting', (await call({ id: 'r6', op: 'returned', actual: day(0) })).status === 400);
  check('nor on something that is not a visa', (await call({ id: 't1', op: 'dates', departure: day(1) })).status === 404);
  const after = JSON.stringify([(await db.doc('postingRows/r1').get()).data().posting, (await db.doc('invoices/INV-1').get()).data()]);
  check('the posting and the invoice were not touched', before === after);
  check('every change is in the activity log without touching the ledger',
    [...db.store.entries()].filter(([k, v]) => k.startsWith('activity/') && v.module === 'visaTravel').length === 4
    && ![...db.store.keys()].some((k) => k.startsWith('finTxns/')));

  // Large report
  for (let i = 0; i < 3000; i++) await row(`big${i}`, `P ${i}`, { travel: { departure: day(-(i % 40)), return: day((i % 60) - 20) } });
  const t0 = Date.now();
  r = await call();
  check(`3,000 more visas are reported in ${Date.now() - t0} ms`, r.status === 200 && r.body.rows.length === 3005 && Date.now() - t0 < 4000);
  srv.close();
}
console.log(`\nvisatravel: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
