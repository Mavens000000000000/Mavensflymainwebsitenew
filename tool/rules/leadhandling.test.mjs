// The handling lock must speak — exactly once per move, to the right
// people, and never for anything else.
//
// ── WHAT THIS GUARDS (spec: upgrade-1.3.0/server-changes.md §5) ───────
//
//   · A claim raises exactly ONE lead.handled, addressed to the
//     DEPARTMENT (dept set, toEmail "") — a toEmail on it would hide
//     it from the department feed the audience expects.
//   · An admin override that SETS a handler raises lead.reassigned,
//     not lead.handled — the activity row is the only thing that can
//     tell the two apart, and getting it wrong tells the whole
//     department about a private reassignment.
//   · A transfer tells the NEW holder and nobody else; the old holder
//     is not notified by this event.
//   · A status-only change and a note add raise NONE of the four —
//     lead.status already covers them, and a second ping for the same
//     edit is how a desk learns to mute the app.
//   · First sight (before == null, every restart) raises nothing: a
//     lead already handled at boot did not "start" being handled now.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  handlingChangeEvent, raiseHandlingAlerts, raiseSentToSheetAlert,
} from '../../functions/lead-handling-alerts.js';
import { queueStaffNotification } from '../../functions/notify-outbox.js';
import { eventFor, resolveChannels } from '../../functions/notify-events.js';
import { memDb } from './mem-db.mjs';

const NOW = Date.parse('2026-11-28T09:00:00Z');
const iso = (ms) => new Date(ms).toISOString();
const hours = (n) => iso(NOW + n * 3600000);

const inquiry = (over = {}) => ({
  name: 'Ayesha Khan',
  department: 'sales',
  handledBy: '',
  handledByName: '',
  handledAt: null,
  updatedAt: hours(-1),
  status: 'new',
  ...over,
});

const handled = (over = {}) => inquiry({
  handledBy: 'zeeshan@mf.dev',
  handledByName: 'Zeeshan',
  handledAt: hours(-0.5),
  updatedAt: hours(-0.5),
  ...over,
});

const bell = (db) => [...db.store.entries()]
  .filter(([k]) => k.startsWith('notifications/'))
  .map(([k, v]) => ({ id: k.slice('notifications/'.length), ...v }));
const outbox = (db) => [...db.store.entries()]
  .filter(([k]) => k.startsWith('notificationOutbox/'))
  .map(([k, v]) => ({ id: k.slice('notificationOutbox/'.length), ...v }));

async function seedActivity(db, id, row) {
  await db.collection('activity').doc(id).set({
    dept: 'sales', summary: '', at: hours(-0.4), refId: 'inq-1', ...row,
  });
}

test('the catalogue carries the four events with the spec shapes', () => {
  const want = {
    'lead.handled': ['department', 'normal', ['inApp']],
    'lead.released': ['department', 'normal', ['inApp']],
    'lead.reassigned': ['assignee', 'high', ['inApp', 'push']],
    'lead.sentToSheet': ['assignee', 'low', ['inApp']],
  };
  for (const [id, [audience, priority, channels]] of Object.entries(want)) {
    const e = eventFor(id);
    assert.equal(e.id, id, `${id} is a real catalogue entry, not general`);
    assert.equal(e.group, 'Leads', id);
    assert.equal(e.audience, audience, id);
    assert.equal(e.priority, priority, id);
    assert.deepEqual(e.channels, channels, id);
    assert.deepEqual(resolveChannels(id), channels, id);
  }
});

test('a claim raises exactly one lead.handled for the department', async () => {
  const db = memDb();
  await seedActivity(db, 'act-1',
    { action: 'handle', byEmail: 'zeeshan@mf.dev' });
  const r = await raiseHandlingAlerts(db, 'inq-1', {
    queue: queueStaffNotification,
    change: { before: inquiry(), after: handled() },
  });
  assert.deepEqual(r, { raised: 1, dropped: 0 });
  const docs = bell(db);
  assert.equal(docs.length, 1, 'exactly one bell document');
  const [n] = docs;
  assert.equal(n.event, 'lead.handled');
  assert.equal(n.type, 'lead');
  assert.equal(n.dept, 'sales', 'the inquiry department');
  assert.equal(n.toEmail, '', 'department audience — never addressed');
  assert.equal(n.byEmail, 'zeeshan@mf.dev');
  assert.equal(n.priority, 'normal');
  assert.deepEqual(n.readBy, []);
  assert.equal(n.refPath, 'inquiries/inq-1');
  assert.match(n.title, /Zeeshan started handling Ayesha Khan/);
  assert.match(n.body, /Lead inq-1 is now being handled by Zeeshan\./);
  assert.equal(outbox(db).length, 1, 'and exactly one outbox document');
  assert.deepEqual(outbox(db)[0].channels, ['inApp']);
});

test('a claim with no activity row falls back to the diff', () => {
  const e = handlingChangeEvent('inq-1', inquiry(), handled());
  assert.equal(e.event, 'lead.handled');
  assert.equal(e.byEmail, 'zeeshan@mf.dev', 'the handler claimed it');
  assert.equal(e.dept, 'sales');
});

test('an override that SETS a handler is a reassignment, not a claim', async () => {
  const db = memDb();
  await seedActivity(db, 'act-2',
    { action: 'override', byEmail: 'owner@mf.dev' });
  const r = await raiseHandlingAlerts(db, 'inq-1', {
    queue: queueStaffNotification,
    change: { before: inquiry(), after: handled() },
  });
  assert.deepEqual(r, { raised: 1, dropped: 0 });
  const [n] = bell(db);
  assert.equal(n.event, 'lead.reassigned');
  assert.equal(n.toEmail, 'zeeshan@mf.dev', 'the new holder only');
  assert.equal(n.dept, '', 'personal — not the department feed');
  assert.equal(n.byEmail, 'owner@mf.dev', 'the admin who overrode');
  assert.equal(n.priority, 'high');
  assert.equal(n.title, 'Lead reassigned to you');
});

test('a release raises exactly one lead.released', async () => {
  const db = memDb();
  await seedActivity(db, 'act-3',
    { action: 'release', byEmail: 'zeeshan@mf.dev' });
  const after = inquiry({ updatedAt: hours(-0.4) });
  const r = await raiseHandlingAlerts(db, 'inq-1', {
    queue: queueStaffNotification,
    change: { before: handled(), after },
  });
  assert.deepEqual(r, { raised: 1, dropped: 0 });
  const [n] = bell(db);
  assert.equal(n.event, 'lead.released');
  assert.equal(n.dept, 'sales');
  assert.equal(n.toEmail, '');
  assert.equal(n.byEmail, 'zeeshan@mf.dev');
  assert.match(n.title, /Zeeshan stopped handling Ayesha Khan/,
    'a self-release names the handler');
});

test('a terminal-status release is a release, attributed to the actor', () => {
  const e = handlingChangeEvent('inq-1', handled(),
    inquiry({ status: 'confirmed', updatedAt: hours(-0.4) }),
    { activity: { id: 'act-4', action: 'status', byEmail: 'qasim@mf.dev' } });
  assert.equal(e.event, 'lead.released');
  assert.equal(e.byEmail, 'qasim@mf.dev');
  assert.match(e.title, /Ayesha Khan is available again/);
});

test('an override transfer tells the NEW holder and nobody else', async () => {
  const db = memDb();
  await seedActivity(db, 'act-5',
    { action: 'override', byEmail: 'owner@mf.dev' });
  const after = handled({
    handledBy: 'qasim@mf.dev', handledByName: 'Qasim',
    handledAt: hours(-0.3), updatedAt: hours(-0.3),
  });
  const r = await raiseHandlingAlerts(db, 'inq-1', {
    queue: queueStaffNotification,
    change: { before: handled(), after },
  });
  assert.deepEqual(r, { raised: 1, dropped: 0 });
  const docs = bell(db);
  assert.equal(docs.length, 1, 'one event for one transition — no double-emit');
  const [n] = docs;
  assert.equal(n.event, 'lead.reassigned');
  assert.equal(n.toEmail, 'qasim@mf.dev');
  assert.equal(n.dept, '');
  assert.equal(n.byEmail, 'owner@mf.dev');
  assert.ok(!JSON.stringify(n).includes('zeeshan@mf.dev'),
    'the old holder is not addressed or named by this event');
});

test('a transfer with no activity row still reassigns (diff fallback)', () => {
  const e = handlingChangeEvent('inq-1', handled(),
    handled({ handledBy: 'qasim@mf.dev', handledByName: 'Qasim' }));
  assert.equal(e.event, 'lead.reassigned');
  assert.equal(e.toEmail, 'qasim@mf.dev');
  assert.equal(e.byEmail, 'system', 'the admin actor is unknown — say so');
});

test('a status-only change and a note add raise none of the four', async () => {
  const db = memDb();
  const statusOnly = handled({ status: 'contacted', updatedAt: hours(-0.2) });
  const noteAdd = handled({ lastNoteAt: hours(-0.2), updatedAt: hours(-0.2) });
  for (const after of [statusOnly, noteAdd]) {
    const r = await raiseHandlingAlerts(db, 'inq-1', {
      queue: queueStaffNotification,
      change: { before: handled(), after },
    });
    assert.deepEqual(r, { raised: 0, dropped: 0 });
  }
  assert.equal(bell(db).length, 0);
  assert.equal(handlingChangeEvent('inq-1', inquiry(), inquiry()), null);
});

test('first sight (a restart replay) raises nothing', async () => {
  const db = memDb();
  const r = await raiseHandlingAlerts(db, 'inq-1', {
    queue: queueStaffNotification,
    change: { before: null, after: handled() },
  });
  assert.deepEqual(r, { raised: 0, dropped: 0 });
  assert.equal(bell(db).length, 0);
});

test('a replayed transition does not post a second copy', async () => {
  const db = memDb();
  await seedActivity(db, 'act-6',
    { action: 'handle', byEmail: 'zeeshan@mf.dev' });
  const change = { before: inquiry(), after: handled() };
  await raiseHandlingAlerts(db, 'inq-1',
    { queue: queueStaffNotification, change });
  await raiseHandlingAlerts(db, 'inq-1',
    { queue: queueStaffNotification, change });
  assert.equal(bell(db).length, 1, 'the derived key said it once');
});

test('a re-claim after a release is new news, not a swallowed repeat', async () => {
  const db = memDb();
  await seedActivity(db, 'act-7',
    { action: 'handle', byEmail: 'zeeshan@mf.dev', at: hours(-3) });
  await raiseHandlingAlerts(db, 'inq-1', {
    queue: queueStaffNotification,
    change: { before: inquiry(), after: handled({ handledAt: hours(-3) }) },
  });
  await seedActivity(db, 'act-8',
    { action: 'release', byEmail: 'zeeshan@mf.dev', at: hours(-2) });
  await raiseHandlingAlerts(db, 'inq-1', {
    queue: queueStaffNotification,
    change: { before: handled({ handledAt: hours(-3) }),
      after: inquiry({ updatedAt: hours(-2) }) },
  });
  await seedActivity(db, 'act-9',
    { action: 'handle', byEmail: 'zeeshan@mf.dev', at: hours(-1) });
  await raiseHandlingAlerts(db, 'inq-1', {
    queue: queueStaffNotification,
    change: { before: inquiry({ updatedAt: hours(-2) }),
      after: handled({ handledAt: hours(-1), updatedAt: hours(-1) }) },
  });
  const events = bell(db).map((n) => n.event).sort();
  assert.deepEqual(events,
    ['lead.handled', 'lead.handled', 'lead.released'],
    'claim, release, claim again — three documents');
});

test('a stale or unrelated activity row is not trusted for attribution', () => {
  // A note row is newest, but a note never moves the lock: the claim
  // must be attributed by the diff, not to the note's author.
  const e = handlingChangeEvent('inq-1', inquiry(), handled(),
    { activity: { id: 'act-10', action: 'note', byEmail: 'ads@mf.dev' } });
  assert.equal(e.event, 'lead.handled');
  assert.equal(e.byEmail, 'zeeshan@mf.dev');
});

test('Firestore Timestamp stamps are read, not just ISO strings', () => {
  const ts = (ms) => ({ toMillis: () => ms });
  const e = handlingChangeEvent('inq-1', inquiry(),
    handled({ handledAt: ts(NOW - 1800000), updatedAt: ts(NOW - 1800000) }));
  assert.equal(e.event, 'lead.handled');
  assert.match(e.key, new RegExp(`_${NOW - 1800000}$`),
    'the key carries the claim stamp so a re-claim is distinct');
});

test('a My Sheet add raises exactly one lead.sentToSheet, owner only', async () => {
  const db = memDb();
  const entry = {
    customerName: 'Ayesha Khan', addedBy: 'zeeshan@mf.dev',
    addedAt: hours(-0.1),
  };
  const r = await raiseSentToSheetAlert(db, {
    ownerEmail: 'Zeeshan@MF.dev', inquiryId: 'inq-1', entry,
  }, { queue: queueStaffNotification, nowMs: NOW });
  assert.deepEqual(r, { raised: 1, dropped: 0 });
  const docs = bell(db);
  assert.equal(docs.length, 1);
  const [n] = docs;
  assert.equal(n.event, 'lead.sentToSheet');
  assert.equal(n.type, 'lead');
  assert.equal(n.toEmail, 'zeeshan@mf.dev', 'lowercased, owner only');
  assert.equal(n.dept, '');
  assert.equal(n.byEmail, 'zeeshan@mf.dev');
  assert.equal(n.priority, 'low');
  assert.equal(n.refPath, 'inquiries/inq-1');
  assert.equal(n.title, 'Ayesha Khan added to your My Sheet');
  // A listener replay after a restart must not tell them again.
  await raiseSentToSheetAlert(db, {
    ownerEmail: 'zeeshan@mf.dev', inquiryId: 'inq-1', entry,
  }, { queue: queueStaffNotification, nowMs: NOW });
  assert.equal(bell(db).length, 1, 'said once, however often replayed');
});

test('an old My Sheet row is backfill, not news', async () => {
  const db = memDb();
  const r = await raiseSentToSheetAlert(db, {
    ownerEmail: 'zeeshan@mf.dev', inquiryId: 'inq-9',
    entry: { customerName: 'Old Lead', addedAt: hours(-7) },
  }, { queue: queueStaffNotification, nowMs: NOW });
  assert.equal(r.raised, 0);
  assert.equal(r.skipped, 'backfill');
  assert.equal(bell(db).length, 0,
    'the first deploy must not announce every existing row');
});

test('a queue failure is counted and logged, never thrown', async () => {
  const logs = [];
  const log = { error: (m, x) => logs.push([m, x]) };
  const queue = async () => { throw new Error('firestore down'); };
  const r = await raiseHandlingAlerts(memDb(), 'inq-1', {
    queue, log, change: { before: inquiry(), after: handled() },
  });
  assert.deepEqual(r, { raised: 0, dropped: 1 });
  assert.equal(logs.length, 1);
  assert.match(logs[0][0], /not raised/);
});
