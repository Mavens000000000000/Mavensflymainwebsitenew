// Who gets told, how loudly, and who decides.
//
// ── THE THREE FAILURES THIS GUARDS ─────────────────────────────────────
//
//   1. EVERYONE GETS EVERYTHING. Every notification carried a hardcoded
//      ['push','whatsapp'] and went to the whole department plus the
//      CEO — including "lead status changed". Somewhere between 80% and
//      99% of clinical monitor alarms are false or insignificant and the
//      documented result is desensitisation; a travel desk's phone works
//      the same way. The catalogue's job is the alarm budget.
//   2. A USER OPTS BACK IN. The brief is explicit: if the admin has
//      disabled a category, the user must not be able to override it.
//      That is an ordering rule — admin is an upper bound, the user is
//      a filter inside it — and getting it backwards is invisible until
//      somebody is receiving what the owner switched off.
//   3. A CUSTOMER'S DETAILS REACH THE WRONG DESK. Marketing has no
//      business being told a traveller's name and number because a
//      booking changed.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {
  EVENTS, CHANNELS, PRIORITIES, eventFor, resolveChannels,
  resolvePriority, resolveRecipients, eventGroups,
} from '../../functions/notify-events.js';
import {
  queueStaffNotification, deliverOutbox, sweepOutbox, eventIdOf,
  LEGACY_TYPES, MAX_DELIVERY_ATTEMPTS,
} from '../../functions/notify-outbox.js';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');

const staff = [
  { email: 'zeeshan@mf.dev', department: 'umrah', role: 'staff',
    enabled: true, phone: '+923001112222', phoneVerified: true,
    fcmTokens: ['tok-z'] },
  { email: 'qasim@mf.dev', department: 'umrah', role: 'staff',
    enabled: true, phone: '+923003334444', phoneVerified: true },
  { email: 'ads@mf.dev', department: 'marketing', role: 'staff',
    enabled: true, phone: '+923005556666', phoneVerified: true },
  { email: 'asif@mf.dev', department: 'accounts', role: 'staff',
    enabled: true, phone: '+923007778888', phoneVerified: true },
  { email: 'owner@mf.dev', department: 'super', role: 'systemAdmin',
    enabled: true, phone: '+923257359610', phoneVerified: true },
  { email: 'gone@mf.dev', department: 'umrah', role: 'staff',
    enabled: false, phone: '+923009990000', phoneVerified: true },
  { email: 'test@mf.dev', department: 'umrah', role: 'staff',
    enabled: true, isTestAccount: true, phone: '+923001234567',
    phoneVerified: true },
];

const emails = (list) => list.map((s) => s.email).sort();

test('the catalogue is coherent', () => {
  const ids = EVENTS.map((e) => e.id);
  assert.equal(ids.length, new Set(ids).size, 'duplicate event id');
  for (const e of EVENTS) {
    assert.ok(e.label.trim(), e.id);
    assert.ok(PRIORITIES.includes(e.priority), `${e.id}: ${e.priority}`);
    assert.ok(e.channels.includes('inApp'),
      `${e.id} can be dropped entirely — the bell is the record`);
    for (const c of e.channels) {
      assert.ok(CHANNELS.includes(c), `${e.id}: ${c}`);
    }
  }
  assert.ok(eventGroups().length >= 5);
});

test('the WhatsApp list is SHORT, on purpose', () => {
  // The alarm budget, asserted. If this number grows, somebody has to
  // have decided it should.
  const loud = EVENTS.filter((e) => e.channels.includes('whatsapp'));
  assert.ok(loud.length <= 10,
    `${loud.length} events WhatsApp by default — the budget is ten`);
  // …and the one that must always be in it.
  assert.ok(loud.some((e) => e.id === 'booking.deadline'));
  assert.equal(eventFor('booking.deadline').priority, 'urgent');
});

test('an unknown event is generic, never dropped', () => {
  assert.equal(eventFor('nonsense.event').id, 'general');
  assert.equal(eventFor('').id, 'general');
  assert.equal(eventFor(null).id, 'general');
});

test('every legacy type maps to a real event', () => {
  for (const [legacy, id] of Object.entries(LEGACY_TYPES)) {
    assert.equal(eventFor(id).id, id, `${legacy} → ${id} is not real`);
  }
  assert.equal(eventIdOf({ type: 'quote' }), 'vendor.quote');
  assert.equal(eventIdOf({ event: 'booking.deadline', type: 'lead' }),
    'booking.deadline', 'the explicit event wins');
  assert.equal(eventIdOf({ type: 'invented-yesterday' }), 'general');
});

test('the ADMIN is the upper bound and the user is a filter', () => {
  const id = 'lead.new';
  assert.deepEqual(resolveChannels(id), ['inApp', 'whatsapp', 'push']);

  // The user may take a channel away…
  assert.deepEqual(
    resolveChannels(id, { user: { notify: { events: {
      [id]: { whatsapp: false } } } } }),
    ['inApp', 'push']);

  // …the admin may take it away for everybody…
  assert.deepEqual(
    resolveChannels(id, { matrix: { events: { [id]: { whatsapp: false } } } }),
    ['inApp', 'push']);

  // …and the user may NOT put it back. This is the brief's rule.
  assert.deepEqual(
    resolveChannels(id, {
      matrix: { events: { [id]: { whatsapp: false } } },
      user: { notify: { events: { [id]: { whatsapp: true } } } },
    }),
    ['inApp', 'push'],
    'a user overriding an admin restriction is the defect');

  // An admin may also switch a channel ON that the catalogue left off.
  assert.deepEqual(
    resolveChannels('lead.status',
      { matrix: { events: { 'lead.status': { whatsapp: true } } } }),
    ['inApp', 'whatsapp']);
});

test('a disabled event falls back to in-app, never to silence', () => {
  const out = resolveChannels('lead.new',
    { matrix: { events: { 'lead.new': { enabled: false } } } });
  assert.deepEqual(out, ['inApp'],
    'the news still reaches the notification centre — only the '
    + 'interruption is switched off');
});

test('the global kill switches work on every event', () => {
  assert.deepEqual(
    resolveChannels('lead.new', { matrix: { whatsappEnabled: false } }),
    ['inApp', 'push']);
  assert.deepEqual(
    resolveChannels('lead.new', { matrix: { pushEnabled: false } }),
    ['inApp', 'whatsapp']);
});

test('priority comes from the catalogue and the admin may raise it', () => {
  assert.equal(resolvePriority('lead.status'), 'low');
  assert.equal(
    resolvePriority('lead.status',
      { matrix: { events: { 'lead.status': { priority: 'urgent' } } } }),
    'urgent');
  assert.equal(
    resolvePriority('lead.status',
      { matrix: { events: { 'lead.status': { priority: 'nonsense' } } } }),
    'low', 'a typo must not silently change the loudness');
});

test('a department event reaches that desk and the people who see all',
  () => {
    const got = resolveRecipients('booking.confirmed', staff,
      { dept: 'umrah' });
    assert.deepEqual(emails(got),
      ['owner@mf.dev', 'qasim@mf.dev', 'zeeshan@mf.dev']);
  });

test('and NEVER another department', () => {
  const got = resolveRecipients('booking.confirmed', staff,
    { dept: 'umrah' });
  assert.ok(!emails(got).includes('ads@mf.dev'),
    'marketing has no business being told a traveller’s details');
});

test('a disabled account and a test account are never told anything',
  () => {
    for (const e of EVENTS) {
      const got = emails(resolveRecipients(e.id, staff, { dept: 'umrah' }));
      assert.ok(!got.includes('gone@mf.dev'), e.id);
      assert.ok(!got.includes('test@mf.dev'),
        `${e.id}: a test login must never receive a real customer`);
    }
  });

test('an addressed notification goes to that person, not their desk',
  () => {
    const got = resolveRecipients('lead.assigned', staff,
      { dept: 'umrah', toEmail: 'zeeshan@mf.dev' });
    assert.deepEqual(emails(got), ['owner@mf.dev', 'zeeshan@mf.dev']);
    assert.ok(!emails(got).includes('qasim@mf.dev'),
      'a "your lead" message on six phones is addressed to nobody');
  });

test('an unassigned assignee-event still reaches the department', () => {
  // An overdue task nobody owns is exactly the one somebody must see.
  const got = resolveRecipients('task.overdue', staff, { dept: 'umrah' });
  assert.deepEqual(emails(got),
    ['owner@mf.dev', 'qasim@mf.dev', 'zeeshan@mf.dev']);
});

test('money events reach Accounts whatever desk raised them', () => {
  const got = resolveRecipients('payment.received', staff,
    { dept: 'umrah' });
  assert.deepEqual(emails(got), ['asif@mf.dev', 'owner@mf.dev']);
});

test('owner-only events reach only the owner', () => {
  assert.deepEqual(emails(resolveRecipients('system.sync', staff, {})),
    ['owner@mf.dev']);
});

// ── Delivery ────────────────────────────────────────────────────────

/** A Firestore stand-in that records what was written. */
function fakeDb(settings = {}, people = staff) {
  const docs = new Map();
  const outbox = [];
  return {
    docs, outbox,
    doc: (path) => ({
      get: async () => ({
        data: () => (path === 'settings/notifications' ? settings
          : (docs.get(path) || {})),
      }),
      set: async (v) => docs.set(path, v),
    }),
    collection: (c) => ({
      where: () => ({
        get: async () => ({
          docs: people.map((s) => ({ id: s.email, data: () => s })),
          size: people.length,
        }),
        // The sweep's query, and it is deliberately unordered:
        // `where(delivered).orderBy(at)` needs a composite index this
        // project does not declare, and a missing one throws in
        // production while the emulator allows it.
        limit: () => ({ get: async () => ({
          docs: outbox, size: outbox.length }) }),
      }),
      doc: (id) => ({
        id: id || `auto${docs.size}`,
        set: async (v, o) => docs.set(`${c}/${id}`,
          { ...(o && o.merge ? docs.get(`${c}/${id}`) || {} : {}), ...v }),
      }),
      add: async (v) => { docs.set(`${c}/${docs.size}`, v); },
    }),
  };
}

function outboxDoc(n) {
  const stored = { ...n };
  return {
    n: stored,
    ref: { update: async (v) => Object.assign(stored, v) },
  };
}

const twilio = { sid: 'AC', token: 't', from: 'whatsapp:+1' };

test('WhatsApp goes only to VERIFIED numbers on an allowed event',
  async () => {
    const sent = [];
    const db = fakeDb({ ceoWhatsApp: '+923257359610' });
    const { n, ref } = outboxDoc({
      event: 'lead.new', dept: 'umrah', title: 'New lead', at: 'x' });
    await deliverOutbox(db, null, n, ref, {
      twilioConfig: async () => twilio,
      sendWhatsApp: async (a, b, c, to) => { sent.push(to); return { ok: true }; },
      now: () => new Date('2026-08-22T09:00:00Z'),
    });
    assert.deepEqual(sent.sort(),
      ['+923001112222', '+923003334444', '+923257359610']);
    assert.ok(!sent.includes('+923005556666'), 'marketing was told');
    assert.equal(n.delivered, true);
  });

test('a notification is delivered ONCE, whichever consumer gets there second',
  async () => {
    // The listener and the three-minute sweep both called deliverOutbox
    // on the same fresh document, and nothing was written before the
    // sends — so a lead that landed just before a sweep tick reached
    // every channel twice. The first consumer claims the document; the
    // second finds the claim and steps back.
    const sent = [];
    const db = fakeDb({ ceoWhatsApp: '+923257359610' });
    const { n, ref } = outboxDoc({
      event: 'lead.new', dept: 'umrah', title: 'New lead', at: 'x' });
    const deps = {
      twilioConfig: async () => twilio,
      sendWhatsApp: async (a, b, c, to) => { sent.push(to); return { ok: true }; },
      now: () => new Date('2026-08-22T09:00:00Z'),
    };
    const first = await deliverOutbox(db, null, n, ref, deps);
    const after = sent.length;
    assert.ok(after > 0 && !first.skipped, 'the first consumer delivers');
    assert.equal(n.claimedAt, '', 'and releases its claim with the outcome');
    // The sweep, 30 s later, with the document as its query returned it
    // (delivered:true by now in reality; here only the claim is tested).
    // The claim as the sweep would read it mid-send: the first
    // consumer wrote claimedAt before its sends and releases it with
    // the outcome, so the document is replayed as it stood in between.
    const midSend = { ...n, delivered: false, whatsappSentTo: [],
      claimedAt: '2026-08-22T09:00:00.000Z' };
    const second = await deliverOutbox(db, null, midSend,
      ref, { ...deps, now: () => new Date('2026-08-22T09:00:30Z') });
    assert.match(String(second.skipped || ''), /claimed/);
    assert.equal(sent.length, after, 'nothing was sent a second time');
    // Six minutes on, a claim is stale: whoever held it has long
    // finished or died, and the document may be retried.
    const third = await deliverOutbox(db, null,
      { ...midSend }, ref,
      { ...deps, now: () => new Date('2026-08-22T09:06:00Z') });
    assert.ok(!third.skipped, 'a stale claim does not block for ever');
  });

test('an UNVERIFIED number is not a channel', async () => {
  const sent = [];
  const people = [{ ...staff[0], phoneVerified: false }];
  const db = fakeDb({}, people);
  const { n, ref } = outboxDoc({ event: 'lead.new', dept: 'umrah', at: 'x' });
  await deliverOutbox(db, null, n, ref, {
    twilioConfig: async () => twilio,
    sendWhatsApp: async (a, b, c, to) => { sent.push(to); return { ok: true }; },
    now: () => new Date('2026-08-22T09:00:00Z'),
  });
  assert.deepEqual(sent, [],
    'a number nobody proved belongs to this staffer is a stranger');
});

test('one person opting out does not silence the others', async () => {
  const sent = [];
  const people = [
    staff[0],
    { ...staff[1], notify: { events: { 'lead.new': { whatsapp: false } } } },
  ];
  const db = fakeDb({}, people);
  const { n, ref } = outboxDoc({ event: 'lead.new', dept: 'umrah', at: 'x' });
  await deliverOutbox(db, null, n, ref, {
    twilioConfig: async () => twilio,
    sendWhatsApp: async (a, b, c, to) => { sent.push(to); return { ok: true }; },
    now: () => new Date('2026-08-22T09:00:00Z'),
  });
  assert.deepEqual(sent, ['+923001112222']);
});

test('quiet hours hold a normal message and RELEASE an urgent one',
  async () => {
    const settings = { quietFrom: 22, quietTo: 8 };
    const sent = [];
    const deps = {
      twilioConfig: async () => twilio,
      sendWhatsApp: async (a, b, c, to) => { sent.push(to); return { ok: true }; },
      // 02:40 PKT.
      now: () => new Date('2026-08-22T21:40:00Z'),
    };
    const quiet = outboxDoc({ event: 'lead.new', dept: 'umrah', at: 'x' });
    const r1 = await deliverOutbox(fakeDb(settings), null, quiet.n,
      quiet.ref, deps);
    assert.equal(r1.deferred, 'quiet hours');
    assert.equal(quiet.n.delivered, undefined,
      'it stays in the queue — held, not dropped');
    assert.ok(quiet.n.sendAfter, 'and knows when it may go');
    assert.deepEqual(sent, []);

    const urgent = outboxDoc({
      event: 'booking.deadline', dept: 'umrah', at: 'x' });
    await deliverOutbox(fakeDb(settings), null, urgent.n, urgent.ref, deps);
    assert.ok(sent.length > 0,
      'a ticketing limit expiring at 4am is worth waking somebody for');
  });

test('a failure stays in the queue, and gives up eventually', async () => {
  const db = fakeDb();
  const deps = {
    twilioConfig: async () => twilio,
    sendWhatsApp: async () => { throw new Error('Twilio 500'); },
    now: () => new Date('2026-08-22T09:00:00Z'),
  };
  const { n, ref } = outboxDoc({ event: 'lead.new', dept: 'umrah', at: 'x' });
  await deliverOutbox(db, null, n, ref, deps);
  assert.equal(n.delivered, undefined, 'marked delivered anyway = no queue');
  assert.equal(n.attempts, 1);
  assert.ok(n.sendAfter, 'backed off rather than hammered');

  n.attempts = MAX_DELIVERY_ATTEMPTS - 1;
  n.sendAfter = '';
  await deliverOutbox(db, null, n, ref, deps);
  assert.equal(n.delivered, true, 'a permanently bad number must leave');
  assert.equal(n.failed, true, 'and must say it failed');
});

test('an unconfigured Twilio is NOT retried forever', async () => {
  const db = fakeDb();
  const { n, ref } = outboxDoc({ event: 'lead.new', dept: 'umrah', at: 'x' });
  await deliverOutbox(db, null, n, ref, {
    twilioConfig: async () => ({}),
    sendWhatsApp: async () => ({ ok: true }),
    now: () => new Date('2026-08-22T09:00:00Z'),
  });
  assert.equal(n.delivered, true,
    'no number of attempts will configure Twilio, and re-queueing '
    + 'hides the one thing that would fix it');
  assert.match(JSON.stringify(n.whatsapp), /Twilio not configured/);
});

test('the owner’s per-type mute still works', async () => {
  const db = fakeDb({ mutedTypes: ['lead'] });
  const { n, ref } = outboxDoc({ type: 'lead', dept: 'umrah', at: 'x' });
  const r = await deliverOutbox(db, null, n, ref, {
    twilioConfig: async () => twilio,
    sendWhatsApp: async () => { throw new Error('should not send'); },
  });
  assert.equal(r.skipped, 'muted');
  assert.equal(n.delivered, true);
});

test('push priority follows the event, not a constant', async () => {
  const calls = [];
  const db = fakeDb();
  const messaging = {
    sendEachForMulticast: async (m) => {
      calls.push(m); return { successCount: 1, failureCount: 0 };
    },
  };
  const { n, ref } = outboxDoc({
    event: 'lead.assigned', dept: 'umrah', toEmail: 'zeeshan@mf.dev',
    at: 'x' });
  await deliverOutbox(db, messaging, n, ref, {
    twilioConfig: async () => twilio,
    sendWhatsApp: async () => ({ ok: true }),
    now: () => new Date('2026-08-22T09:00:00Z'),
  });
  assert.deepEqual(calls[0].tokens, ['tok-z']);
  assert.equal(calls[0].data.event, 'lead.assigned');
  assert.equal(calls[0].android.priority, 'high');
});

test('the delivery record names who it went to', async () => {
  const db = fakeDb();
  const { n, ref } = outboxDoc({ event: 'lead.new', dept: 'umrah', at: 'x' });
  await deliverOutbox(db, null, n, ref, {
    twilioConfig: async () => twilio,
    sendWhatsApp: async (a, b, c, to) => ({ ok: true, to }),
    now: () => new Date('2026-08-22T09:00:00Z'),
  });
  assert.deepEqual(n.recipients.sort(),
    ['owner@mf.dev', 'qasim@mf.dev', 'zeeshan@mf.dev']);
  assert.equal(n.event, 'lead.new');
  assert.equal(n.priority, 'high');
  assert.ok(n.whatsapp.every((w) => w.who),
    'a per-channel result nobody can attribute is not a delivery log');
});

test('the sweep releases what the listener cannot', async () => {
  // A held or backed-off document changes no more, so nothing fires the
  // listener again. Without the sweep it sits there for ever.
  const db = fakeDb();
  const due = { event: 'lead.new', dept: 'umrah', at: '1',
    sendAfter: '2026-08-22T08:00:00.000Z' };
  const notYet = { event: 'lead.new', dept: 'umrah', at: '2',
    sendAfter: '2026-08-23T08:00:00.000Z' };
  db.outbox.push(
    { data: () => due, ref: { update: async (v) => Object.assign(due, v) } },
    { data: () => notYet,
      ref: { update: async (v) => Object.assign(notYet, v) } });
  const r = await sweepOutbox(db, null, {
    twilioConfig: async () => twilio,
    sendWhatsApp: async () => ({ ok: true }),
    now: () => new Date('2026-08-22T09:00:00Z'),
  });
  assert.equal(r.sent, 1);
  assert.equal(r.held, 1);
  assert.equal(due.delivered, true);
  assert.equal(notYet.delivered, undefined);
});

test('nothing in the queue is a quiet sweep', async () => {
  const r = await sweepOutbox(fakeDb(), null, {
    twilioConfig: async () => twilio, sendWhatsApp: async () => ({}) });
  assert.deepEqual(r, { scanned: 0, sent: 0, held: 0, failed: 0, skipped: 0 });
});

test('the sweep is wired to a cron and the engine to one entry point',
  () => {
    assert.match(read('server/crons.js'), /sweepOutbox/);
    assert.match(read('server/index.js'), /startCrons\(db, \{ log, messaging/);
    // Every server-side notification goes through the helper. A second
    // path is how the last three came to be undeliverable.
    const sources = ['functions/request-fanout.js', 'functions/vendor-pull.js',
      'server/sheets-import.js'];
    for (const f of sources) {
      const src = read(f);
      assert.ok(!/collection\("notificationOutbox"\)\s*\.doc\(\)/.test(src),
        `${f} writes the outbox by hand`);
    }
  });

test('the DART catalogue is the same catalogue', () => {
  // The console draws the admin matrix from its own copy. A copy nobody
  // checks drifts, and a drifted catalogue means the owner switches off
  // an event that no longer has that name.
  const dart = read('lib/data/models/notify_events.dart');
  for (const e of EVENTS) {
    assert.ok(dart.includes(`NotifyEvent('${e.id}'`),
      `${e.id} is missing from the Dart catalogue`);
    const block = dart.slice(dart.indexOf(`NotifyEvent('${e.id}'`));
    const end = block.indexOf("NotifyEvent('", 10);
    const mine = end === -1 ? block : block.slice(0, end);
    assert.ok(mine.includes(`priority: '${e.priority}'`),
      `${e.id}: priority disagrees`);
    assert.ok(mine.includes(`audience: '${e.audience}'`),
      `${e.id}: audience disagrees`);
    for (const c of e.channels) {
      assert.ok(mine.includes(`'${c}'`), `${e.id}: channel ${c} missing`);
    }
  }
  const dartIds = [...dart.matchAll(/NotifyEvent\('([^']+)'/g)]
    .map((m) => m[1]);
  assert.deepEqual(dartIds, EVENTS.map((e) => e.id),
    'the two lists must be the same events in the same order');
});

test('and the Dart rule is the SAME rule', () => {
  // Both sides answer "may this channel fire", and the admin-is-an-
  // upper-bound ordering has to be identical or the screen shows one
  // thing and the server does another.
  const dart = read('lib/data/models/notify_events.dart');
  assert.match(dart, /if \(channel == 'inApp'\) return true;/);
  assert.match(dart, /admin\['enabled'\] == false/);
  assert.match(dart, /mine\[channel\] == false/);
  assert.ok(!/mine\[channel\] == true/.test(dart),
    'a user turning a channel back ON is the defect this guards');
});

test('a held message does not re-hold itself for ever', async () => {
  // Writing `sendAfter` changes the document, which fires the listener
  // that wrote it. If the quiet-hours check ran before the already-held
  // check, the second pass would write the same stamp again and spin —
  // on a document nobody was trying to deliver.
  const settings = { quietFrom: 22, quietTo: 8 };
  let writes = 0;
  const n = { event: 'lead.new', dept: 'umrah', at: 'x' };
  const ref = { update: async (v) => { writes++; Object.assign(n, v); } };
  const deps = {
    twilioConfig: async () => twilio,
    sendWhatsApp: async () => ({ ok: true }),
    now: () => new Date('2026-08-22T21:40:00Z'),
  };
  await deliverOutbox(fakeDb(settings), null, n, ref, deps);
  assert.equal(writes, 1, 'held once');
  await deliverOutbox(fakeDb(settings), null, n, ref, deps);
  await deliverOutbox(fakeDb(settings), null, n, ref, deps);
  assert.equal(writes, 1, 'and never written again while it waits');
});

test('email is a fourth channel, default OFF everywhere', () => {
  assert.deepEqual(CHANNELS, ['inApp', 'whatsapp', 'push', 'email']);
  for (const e of EVENTS) {
    assert.ok(!e.channels.includes('email'),
      `${e.id} emails by default — that is a decision for the owner`);
    assert.ok(!resolveChannels(e.id).includes('email'), e.id);
  }
  // …and switchable on per event.
  assert.ok(resolveChannels('lead.new',
    { matrix: { events: { 'lead.new': { email: true } } } })
    .includes('email'));
  // …with the same global kill switch as the others.
  assert.ok(!resolveChannels('lead.new', {
    matrix: { emailEnabled: false, events: { 'lead.new': { email: true } } },
  }).includes('email'));
});

test('an email goes to the address the ACCOUNT is keyed on', async () => {
  const sent = [];
  const db = fakeDb({ events: { 'lead.new': { email: true } } });
  const { n, ref } = outboxDoc({ event: 'lead.new', dept: 'umrah', at: 'x' });
  // The mailer is required lazily inside deliverOutbox; intercept it by
  // giving the run no SMTP and no gateway, which is the "not
  // configured" path — what matters here is WHO it addressed.
  await deliverOutbox(db, null, n, ref, {
    twilioConfig: async () => ({}),
    sendWhatsApp: async () => ({ ok: true }),
    now: () => new Date('2026-08-22T09:00:00Z'),
  });
  for (const r of (n.email || [])) sent.push(r.to);
  assert.deepEqual(sent.sort(),
    ['owner@mf.dev', 'qasim@mf.dev', 'zeeshan@mf.dev'],
    'no separate "notification email" field to fall out of step with '
    + 'the login');
  assert.ok((n.email || []).every((r) => r.ok === false),
    'an unconfigured mailbox reports honestly rather than claiming a '
    + 'send');
});
