// Follow-up reminders must fire without the console — exactly once
// per lead per day, to the same people, in the same words (M16).
//
// ── WHAT THIS GUARDS ───────────────────────────────────────────────────
//
//   · A due lead emits ONE lead.followup through the one entry point
//     (queueStaffNotification), stamped so neither a second sweep nor
//     the console's own sendFollowUpReminders repeats it that day.
//   · A not-yet-due lead emits nothing and stays unstamped.
//   · An already-stamped lead (the console got there first) emits
//     nothing — the stamp is the shared sent-marker.
//   · Won/lost leads are closed; unknown statuses stay open, because
//     that is what LeadStatus.byId does in the console.
//   · The day is the Asia/Karachi day. A UTC day key would disagree
//     with the console's stamp between midnight and 05:00 PKT and
//     double-send in that window.
//   · A failed queue write rolls the stamp back: the day is retried,
//     not silently lost. And the per-run cap (the console's 15)
//     drains a backlog over sweeps instead of flooding phones.
//
// No real send happens here: the queue writes bell/outbox documents
// into the in-memory db, and delivery (WhatsApp/push) is never run.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  followupDueEvent, raiseFollowupReminder, runFollowupReminderSweep,
  pktDayKey, pktDayStartMs, MAX_PER_RUN,
} from '../../functions/lead-followup-alerts.js';
import { queueStaffNotification } from '../../functions/notify-outbox.js';
import { eventFor, resolveChannels } from '../../functions/notify-events.js';
import { memDb } from './mem-db.mjs';

// 2026-12-07 14:00 PKT. Follow-ups are stored as PKT local midnights
// converted to UTC, the way setFollowUp writes them.
const NOW = Date.parse('2026-12-07T09:00:00Z');
const TODAY_PKT_MIDNIGHT = '2026-12-06T19:00:00.000Z'; // 7 Dec 00:00 PKT
const OVERDUE = '2026-12-04T19:00:00.000Z'; // 5 Dec 00:00 PKT
const TOMORROW = '2026-12-07T19:00:00.000Z'; // 8 Dec 00:00 PKT
const DAY_KEY = '2026-12-07';

const inquiry = (over = {}) => ({
  name: 'Ayesha Khan',
  phone: '0300-1234567',
  service: 'Umrah 15-day',
  dept: 'umrah',
  status: 'contacted',
  assignedTo: 'zeeshan@mf.dev',
  followUpAt: TODAY_PKT_MIDNIGHT,
  ...over,
});

const bell = (db) => [...db.store.entries()]
  .filter(([k]) => k.startsWith('notifications/'))
  .map(([k, v]) => ({ id: k.slice('notifications/'.length), ...v }));
const outbox = (db) => [...db.store.entries()]
  .filter(([k]) => k.startsWith('notificationOutbox/'))
  .map(([k, v]) => ({ id: k.slice('notificationOutbox/'.length), ...v }));

async function seed(db, collection, id, data) {
  await db.collection(collection).doc(id).set(data);
}
async function read(db, collection, id) {
  return (await db.collection(collection).doc(id).get()).data();
}

test('the day is the Pakistan day, not the UTC day', () => {
  assert.equal(pktDayKey(NOW), DAY_KEY);
  // 00:30 PKT on 7 Dec is still 6 Dec in UTC — the console stamps
  // the 7th, so the server must too or the two emitters disagree.
  assert.equal(pktDayKey(Date.parse('2026-12-06T19:30:00Z')), DAY_KEY);
  assert.equal(pktDayStartMs(NOW), Date.parse(TODAY_PKT_MIDNIGHT));
});

test('the catalogue entry is the one the console already uses', () => {
  const e = eventFor('lead.followup');
  assert.equal(e.id, 'lead.followup');
  assert.equal(e.audience, 'assignee');
  assert.equal(e.priority, 'high');
  assert.deepEqual(resolveChannels('lead.followup'), ['inApp', 'push']);
});

test('a due-today lead builds the console\u2019s exact alert', () => {
  const e = followupDueEvent('inquiries', 'inq-1', inquiry(), { nowMs: NOW });
  assert.equal(e.event, 'lead.followup');
  assert.equal(e.type, 'followup');
  assert.equal(e.title, 'Follow-up due: Ayesha Khan');
  assert.equal(e.body, '0300-1234567 · Umrah 15-day');
  assert.equal(e.dept, 'umrah');
  assert.equal(e.toEmail, 'zeeshan@mf.dev');
  assert.equal(e.byEmail, 'system');
  assert.equal(e.refPath, 'inquiries/inq-1');
  assert.equal(e.key, `leadfollowup_inquiries_inq-1_${DAY_KEY}`);
  assert.equal(e.dayKey, DAY_KEY);
});

test('an overdue lead says since when, in PKT day/month', () => {
  const e = followupDueEvent('inquiries', 'inq-1',
    inquiry({ followUpAt: OVERDUE }), { nowMs: NOW });
  assert.equal(e.body, '0300-1234567 · Umrah 15-day · OVERDUE since 5/12');
});

test('empty phone/service parts are dropped, as the console drops them', () => {
  const e = followupDueEvent('inquiries', 'inq-1',
    inquiry({ phone: '', service: '' }), { nowMs: NOW });
  assert.equal(e.body, '');
});

test('not-yet-due, unset and closed leads build nothing', () => {
  const none = (over) => assert.equal(
    followupDueEvent('inquiries', 'inq-1', inquiry(over), { nowMs: NOW }),
    null, JSON.stringify(over));
  none({ followUpAt: TOMORROW });
  none({ followUpAt: null });
  none({ followUpAt: '' });
  none({ status: 'won' });
  none({ status: 'lost' });
  // The inquiry fallback: no status + handled means won in the console.
  none({ status: undefined, handled: true });
  // Already stamped for today — by either emitter.
  none({ followupNotified: DAY_KEY });
});

test('yesterday\u2019s stamp re-arms; unknown status stays open (console parity)', () => {
  assert.ok(followupDueEvent('inquiries', 'inq-1',
    inquiry({ followupNotified: '2026-12-06' }), { nowMs: NOW }));
  // LeadStatus.byId maps unknown ids to "new", so the console would
  // remind on this lead; the server must not quietly differ.
  assert.ok(followupDueEvent('inquiries', 'inq-1',
    inquiry({ status: 'confirmed' }), { nowMs: NOW }));
});

test('a booking lead resolves name and status from its own fields', () => {
  const e = followupDueEvent('bookings', 'bk-1', {
    customerName: 'Bilal Ahmed', phone: '0321-7654321',
    packageTitle: 'Turkey tour', crmStatus: 'quoted',
    dept: 'tours', assignedTo: 'qasim@mf.dev', followUpAt: OVERDUE,
  }, { nowMs: NOW });
  assert.equal(e.title, 'Follow-up due: Bilal Ahmed');
  assert.equal(e.body, '0321-7654321 · Turkey tour · OVERDUE since 5/12');
  assert.equal(e.refPath, 'bookings/bk-1');
  assert.equal(followupDueEvent('bookings', 'bk-1', {
    customerName: 'Bilal Ahmed', crmStatus: 'lost', followUpAt: OVERDUE,
  }, { nowMs: NOW }), null);
});

test('department falls back the console\u2019s way when dept is absent', () => {
  const deptOf = (over) => followupDueEvent('inquiries', 'inq-1',
    inquiry({ dept: undefined, ...over }), { nowMs: NOW }).dept;
  assert.equal(deptOf({ service: 'Turkey visa' }), 'visas');
  assert.equal(deptOf({ service: 'Group ticket block' }), 'groupTickets');
  assert.equal(deptOf({ service: '' }), 'sales', 'triage default');
  // An explicit dept always wins over the service guess.
  assert.equal(followupDueEvent('inquiries', 'inq-1',
    inquiry({ dept: 'hotels', service: 'Turkey visa' }),
    { nowMs: NOW }).dept, 'hotels');
});

test('Timestamp-shaped and millis followUpAt values are read', () => {
  const ms = Date.parse(OVERDUE);
  assert.ok(followupDueEvent('inquiries', 'inq-1',
    inquiry({ followUpAt: { toMillis: () => ms } }), { nowMs: NOW }));
  assert.ok(followupDueEvent('inquiries', 'inq-1',
    inquiry({ followUpAt: ms }), { nowMs: NOW }));
});

test('a due lead emits once: bell, outbox and the shared stamp', async () => {
  const db = memDb();
  await seed(db, 'inquiries', 'inq-1', inquiry());
  const r = await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  assert.deepEqual(r, { scanned: 1, raised: 1, dropped: 0 });

  const docs = bell(db);
  assert.equal(docs.length, 1, 'exactly one bell document');
  const [n] = docs;
  assert.equal(n.event, 'lead.followup');
  assert.equal(n.type, 'followup');
  assert.equal(n.title, 'Follow-up due: Ayesha Khan');
  assert.equal(n.dept, 'umrah');
  assert.equal(n.toEmail, 'zeeshan@mf.dev');
  assert.equal(n.priority, 'high');
  assert.deepEqual(n.readBy, []);
  assert.equal(n.refPath, 'inquiries/inq-1');

  assert.equal(outbox(db).length, 1, 'exactly one outbox document');
  assert.equal(outbox(db)[0].delivered, false, 'queued, not sent here');
  assert.deepEqual(outbox(db)[0].channels, ['inApp', 'push']);

  // The stamp the console checks is set, in the console's format —
  // so a console opening after this sweep sends nothing.
  assert.equal((await read(db, 'inquiries', 'inq-1')).followupNotified,
    DAY_KEY);
});

test('a second sweep the same day emits nothing', async () => {
  const db = memDb();
  await seed(db, 'inquiries', 'inq-1', inquiry());
  await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  const r = await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW + 3600000 });
  assert.deepEqual(r, { scanned: 0, raised: 0, dropped: 0 });
  assert.equal(bell(db).length, 1, 'still one bell document');
  assert.equal(outbox(db).length, 1, 'still one outbox document');
});

test('the next day re-arms an overdue lead', async () => {
  const db = memDb();
  await seed(db, 'inquiries', 'inq-1', inquiry({ followUpAt: OVERDUE }));
  await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  const r = await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW + 24 * 3600000 });
  assert.equal(r.raised, 1);
  assert.equal(bell(db).length, 2, 'one per day, keyed by day');
  assert.equal((await read(db, 'inquiries', 'inq-1')).followupNotified,
    '2026-12-08');
});

test('a not-yet-due lead emits nothing and stays unstamped', async () => {
  const db = memDb();
  await seed(db, 'inquiries', 'inq-1', inquiry({ followUpAt: TOMORROW }));
  const r = await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  assert.deepEqual(r, { scanned: 0, raised: 0, dropped: 0 });
  assert.equal(bell(db).length, 0);
  assert.equal((await read(db, 'inquiries', 'inq-1')).followupNotified,
    undefined);
});

test('a lead the console already stamped today emits nothing', async () => {
  const db = memDb();
  await seed(db, 'inquiries', 'inq-1',
    inquiry({ followupNotified: DAY_KEY }));
  const r = await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  assert.deepEqual(r, { scanned: 0, raised: 0, dropped: 0 });
  assert.equal(bell(db).length, 0);
});

test('won/lost leads in the sweep emit nothing', async () => {
  const db = memDb();
  await seed(db, 'inquiries', 'inq-won', inquiry({ status: 'won' }));
  await seed(db, 'bookings', 'bk-lost', {
    customerName: 'Bilal Ahmed', crmStatus: 'lost', followUpAt: OVERDUE,
  });
  const r = await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  assert.deepEqual(r, { scanned: 0, raised: 0, dropped: 0 });
  assert.equal(bell(db).length, 0);
});

test('both lead collections are swept in one pass', async () => {
  const db = memDb();
  await seed(db, 'inquiries', 'inq-1', inquiry());
  await seed(db, 'bookings', 'bk-1', {
    customerName: 'Bilal Ahmed', phone: '0321-7654321',
    packageTitle: 'Turkey tour', crmStatus: 'quoted', dept: 'tours',
    assignedTo: 'qasim@mf.dev', followUpAt: OVERDUE,
  });
  const r = await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  assert.deepEqual(r, { scanned: 2, raised: 2, dropped: 0 });
  assert.equal(bell(db).length, 2);
  assert.equal((await read(db, 'bookings', 'bk-1')).followupNotified,
    DAY_KEY);
});

test('an unassigned lead is addressed to its department, not nobody', async () => {
  const db = memDb();
  await seed(db, 'inquiries', 'inq-1', inquiry({ assignedTo: '' }));
  await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  const [n] = bell(db);
  assert.equal(n.toEmail, '');
  assert.equal(n.dept, 'umrah',
    'resolveRecipients falls back to the department at delivery');
});

test('two concurrent raises for one lead produce one reminder', async () => {
  const db = memDb();
  await seed(db, 'inquiries', 'inq-1', inquiry());
  const data = inquiry();
  const [a, b] = await Promise.all([
    raiseFollowupReminder(db, 'inquiries', 'inq-1', data,
      { queue: queueStaffNotification, nowMs: NOW }),
    raiseFollowupReminder(db, 'inquiries', 'inq-1', data,
      { queue: queueStaffNotification, nowMs: NOW }),
  ]);
  assert.equal(a.raised + b.raised, 1, 'the claim was won once');
  assert.equal(bell(db).length, 1);
});

test('a failed queue write rolls the stamp back for a retry', async () => {
  const db = memDb();
  await seed(db, 'inquiries', 'inq-1', inquiry());
  const boom = async () => { throw new Error('queue down'); };
  const r = await runFollowupReminderSweep(db, { queue: boom, nowMs: NOW });
  assert.deepEqual(r, { scanned: 1, raised: 0, dropped: 1 });
  assert.equal((await read(db, 'inquiries', 'inq-1')).followupNotified, '',
    'stamp restored — the day is not silently lost');
  // And the retry, once the queue is back, raises it.
  const r2 = await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  assert.equal(r2.raised, 1);
  assert.equal(bell(db).length, 1);
});

test('the per-run cap drains a backlog over sweeps', async () => {
  const db = memDb();
  for (let i = 0; i < MAX_PER_RUN + 5; i++) {
    await seed(db, 'inquiries', `inq-${i}`, inquiry());
  }
  const r = await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  assert.equal(r.raised, MAX_PER_RUN);
  assert.equal(r.capped, true);
  const r2 = await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  assert.equal(r2.raised, 5, 'the rest follow on the next sweep');
  assert.equal(bell(db).length, MAX_PER_RUN + 5);
});

test('the owner kill switch stands the sweep down', async () => {
  const db = memDb();
  await db.doc('settings/notifications')
    .set({ followupRemindersEnabled: false });
  await seed(db, 'inquiries', 'inq-1', inquiry());
  const r = await runFollowupReminderSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  assert.deepEqual(r, { scanned: 0, raised: 0, dropped: 0, skipped: 'disabled' });
  assert.equal(bell(db).length, 0);
  assert.equal((await read(db, 'inquiries', 'inq-1')).followupNotified,
    undefined, 'a disabled sweep stamps nothing');
});
