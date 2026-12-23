// NO CONFIRMED BOOKING SHOULD EVER BE MISSED — the notification half.
//
// The Booking CRM knows perfectly well that a ticketing limit is nine
// hours away. Until this, it told nobody: the dashboard showed it to
// whoever opened the dashboard, and a Saturday is exactly when nobody
// does.
//
// Two shapes of news, and the second is the hard one:
//
//   A CHANGE is news once, at the moment it happens, and is derived by
//   comparing the document before and after.
//   A STATE is news repeatedly, and from nothing happening at all —
//   nobody edits a booking into being late. That is swept on a timer,
//   which means the same deadline is seen again every fifteen minutes.
//   The keys are what stop that becoming ninety-six messages.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {
  bookingChangeEvents, bookingDueAlerts, raiseBookingAlerts,
  runBookingAlertSweep, dayKey,
} from '../../functions/booking-alerts.js';
import { memDb } from './mem-db.mjs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');
const NOW = Date.parse('2026-08-22T09:00:00Z');
const hours = (n) => new Date(NOW + n * 3600000).toISOString();
const days = (n) => new Date(NOW + n * 86400000).toISOString();

const booking = (over = {}) => ({
  number: 'MF-BKG-260822-0001',
  stage: 'confirmed',
  customerName: 'Ayesha Khan',
  phone: '+923001234567',
  dept: 'umrah',
  assignedTo: 'zeeshan@mf.dev',
  updatedAt: '2026-08-22T08:00:00.000Z',
  travelStartAt: days(40),
  components: [
    { id: 'f1', kind: 'flight', status: 'confirmed', supplierRef: 'XKPQ7Z',
      supplierName: 'Saudia', deadlines: [] },
  ],
  tasks: [],
  ...over,
});

const ids = (list) => list.map((e) => e.event);

/** A database that holds [list]: the sweep reads by date and by age. */
const withBookings = async (list) => {
  const db = memDb();
  for (const b of list) {
    await db.collection('confirmedBookings').doc(b.number).set(b);
  }
  return db;
};
const late = { code: 'a', title: 'late', state: 'pending', dueAt: hours(-2) };

test('a new booking announces itself, and its assignee', () => {
  const out = bookingChangeEvents(null, booking());
  assert.deepEqual(ids(out), ['booking.confirmed', 'booking.assigned']);
  assert.equal(out[0].dept, 'umrah');
  assert.equal(out[1].toEmail, 'zeeshan@mf.dev',
    'the assignment is addressed, not broadcast');
  assert.match(out[0].body, /Ayesha Khan/);
});

test('an unchanged booking says nothing at all', () => {
  const b = booking();
  assert.deepEqual(bookingChangeEvents(b, b), []);
});

test('a cancellation carries the money, not just the word', () => {
  const after = booking({
    stage: 'cancelled',
    cancellation: { at: hours(-1), reason: 'Visa refused',
      refundDuePkr: 460000 },
  });
  const [e] = bookingChangeEvents(booking(), after);
  assert.equal(e.event, 'booking.cancelled');
  assert.match(e.body, /Visa refused/);
  assert.match(e.body, /460000/);
});

test('a reassignment tells the NEW owner and nobody else', () => {
  const out = bookingChangeEvents(booking(),
    booking({ assignedTo: 'qasim@mf.dev' }));
  assert.deepEqual(ids(out), ['booking.assigned']);
  assert.equal(out[0].toEmail, 'qasim@mf.dev');
});

test('a stage change is keyed on the stage, so a bounce is not four '
  + 'messages', () => {
  const a = bookingChangeEvents(booking(), booking({ stage: 'ready' }));
  const b = bookingChangeEvents(booking({ stage: 'ready' }), booking());
  const c = bookingChangeEvents(booking(), booking({ stage: 'ready' }));
  assert.equal(a[0].key, c[0].key, 'the same move is the same news');
  assert.notEqual(a[0].key, b[0].key);
});

test('a newly issued voucher is news once', () => {
  const before = booking();
  const after = booking({
    vouchers: { f1: { number: 'MF-VCH-0001', kind: 'flight' } } });
  assert.deepEqual(ids(bookingChangeEvents(before, after)),
    ['booking.voucher']);
  assert.deepEqual(bookingChangeEvents(after, after), []);
});

test('a deadline inside its window is urgent news; outside it, silence',
  () => {
    const near = booking({ components: [{ id: 'f1', kind: 'flight',
      status: 'confirmed', supplierRef: 'X',
      deadlines: [{ kind: 'ticketing', at: hours(11) }] }] });
    const far = booking({ components: [{ id: 'f1', kind: 'flight',
      status: 'confirmed', supplierRef: 'X',
      deadlines: [{ kind: 'ticketing', at: hours(40) }] }] });
    assert.deepEqual(ids(bookingDueAlerts(near, NOW)), ['booking.deadline']);
    assert.deepEqual(bookingDueAlerts(far, NOW), [],
      'a ticketing limit two days out is a dashboard tile, not a phone '
      + 'call');
  });

test('the deadline is announced on the PKT clock, not the UTC one', () => {
  // hours(11) from 09:00Z is 20:00Z — 01:00 PKT on the 23rd. The body
  // printed "2026-08-22 20:00 PKT": the UTC clock with a PKT label.
  const near = booking({ components: [{ id: 'f1', kind: 'flight',
    status: 'confirmed', supplierRef: 'X',
    deadlines: [{ kind: 'ticketing', at: hours(11) }] }] });
  const [e] = bookingDueAlerts(near, NOW);
  assert.match(e.body, /2026-08-23 01:00 PKT/);
  assert.doesNotMatch(e.body, /2026-08-22 20:00/);
});

test('each kind has its OWN window — a void window is not a departure',
  () => {
    const mk = (kind, h) => booking({ components: [{ id: 'c', kind: 'flight',
      status: 'confirmed', supplierRef: 'X',
      deadlines: [{ kind, at: hours(h) }] }] });
    // Void window: 6 hours. Service start: 48.
    assert.equal(bookingDueAlerts(mk('voidWindow', 10), NOW).length, 0);
    assert.equal(bookingDueAlerts(mk('voidWindow', 4), NOW).length, 1);
    assert.equal(bookingDueAlerts(mk('serviceStart', 40), NOW).length, 1);
  });

test('a deadline that PASSED speaks for one day, then stops', () => {
  const mk = (h) => booking({ components: [{ id: 'c', kind: 'flight',
    status: 'confirmed', supplierRef: 'X',
    deadlines: [{ kind: 'ticketing', at: hours(h) }] }] });
  const justGone = bookingDueAlerts(mk(-3), NOW);
  assert.equal(justGone.length, 1);
  assert.match(justGone[0].title, /^PASSED/);
  assert.deepEqual(bookingDueAlerts(mk(-72), NOW), [],
    'repeating a loss every fifteen minutes helps nobody');
});

test('overdue tasks are ONE message listing them, not one each', () => {
  const b = booking({ tasks: [
    { code: 'a', title: 'Ticket issued', state: 'pending',
      dueAt: hours(-30) },
    { code: 'b', title: 'Passport filed', state: 'pending',
      dueAt: hours(-20) },
    { code: 'c', title: 'Not due yet', state: 'pending', dueAt: hours(20) },
    { code: 'd', title: 'Already done', state: 'done', dueAt: hours(-40) },
  ] });
  const out = bookingDueAlerts(b, NOW);
  const overdue = out.filter((e) => e.event === 'task.overdue');
  assert.equal(overdue.length, 1,
    'eleven tasks on a fresh Umrah booking would be eleven messages');
  assert.match(overdue[0].title, /2 overdue tasks/);
  assert.match(overdue[0].body, /Ticket issued/);
  assert.match(overdue[0].body, /Passport filed/);
  assert.ok(!/Not due yet/.test(overdue[0].body));
  assert.ok(!/Already done/.test(overdue[0].body));
});

test('travelling within two days and not ready is its own alarm', () => {
  const b = booking({
    travelStartAt: days(1),
    components: [{ id: 'f1', kind: 'flight', status: 'requested',
      supplierRef: '' }],
    tasks: [{ code: 'a', title: 'Ticket issued', state: 'pending',
      blocking: true, dueAt: days(1) }],
  });
  const out = bookingDueAlerts(b, NOW)
    .filter((e) => e.event === 'booking.approaching');
  assert.equal(out.length, 1);
  assert.match(out[0].title, /Travelling in 1 day and not ready/);
  assert.match(out[0].body, /1 blocking task/);
  assert.match(out[0].body, /1 service\(s\) unconfirmed/);
});

test('…and travelling READY is silence', () => {
  const b = booking({ travelStartAt: days(1) });
  assert.deepEqual(bookingDueAlerts(b, NOW), [],
    'a booking that is fine must not ping anybody');
});

test('a cancelled or completed booking is silent, whatever it holds',
  () => {
    for (const stage of ['cancelled', 'completed', 'onHold']) {
      const b = booking({
        stage,
        travelStartAt: days(1),
        components: [{ id: 'f1', kind: 'flight', status: 'requested',
          supplierRef: '',
          deadlines: [{ kind: 'ticketing', at: hours(2) }] }],
        tasks: [{ code: 'a', title: 'x', state: 'pending',
          blocking: true, dueAt: hours(-40) }],
      });
      assert.deepEqual(bookingDueAlerts(b, NOW), [], stage);
    }
  });

test('THE KEY: the same state on the next sweep is the same message',
  () => {
    const b = booking({ components: [{ id: 'f1', kind: 'flight',
      status: 'confirmed', supplierRef: 'X',
      deadlines: [{ kind: 'ticketing', at: hours(11) }] }] });
    const first = bookingDueAlerts(b, NOW);
    const fifteenMinutesLater = bookingDueAlerts(b, NOW + 900000);
    assert.equal(first[0].key, fifteenMinutesLater[0].key,
      'a derived key is the difference between an alert system and a '
      + 'reason to mute the app');
    // The next DAY is new news.
    const tomorrow = bookingDueAlerts(
      booking({ components: [{ id: 'f1', kind: 'flight',
        status: 'confirmed', supplierRef: 'X',
        deadlines: [{ kind: 'ticketing', at: hours(35) }] }] }),
      NOW + 86400000);
    assert.notEqual(first[0].key, tomorrow[0].key);
    assert.match(tomorrow[0].key, new RegExp(dayKey(NOW + 86400000)));
  });

test('every alert names a booking and a department', () => {
  const b = booking({
    travelStartAt: days(1),
    components: [{ id: 'f1', kind: 'flight', status: 'requested',
      supplierRef: '', deadlines: [{ kind: 'ticketing', at: hours(2) }] }],
    tasks: [{ code: 'a', title: 'x', state: 'pending', blocking: true,
      dueAt: hours(-2) }],
  });
  const all = [...bookingChangeEvents(null, b), ...bookingDueAlerts(b, NOW)];
  assert.ok(all.length >= 4);
  for (const e of all) {
    assert.match(e.title, /MF-BKG-260822-0001/, e.event);
    assert.equal(e.dept, 'umrah', e.event);
    assert.ok(e.key, e.event);
  }
});

test('raising never throws, whatever the queue does', async () => {
  const r = await raiseBookingAlerts({}, booking(), {
    queue: async () => { throw new Error('Firestore is down'); },
    change: { before: null, after: booking() },
  });
  assert.equal(r.raised, 0,
    'a booking must not fail to save because a ping could not be sent');
});

test('but a ping that could not be sent is COUNTED and logged', async () => {
  // "The booking is the record; the ping is not" is true of the booking
  // and useless to the ticketing desk, which is never told the time
  // limit is twenty hours out. queueStaffNotification writes BOTH the
  // bell and the outbox, so when it throws nothing at all is recorded —
  // and this sweep exists precisely to notice things nobody edited into
  // being.
  const logged = [];
  const r = await raiseBookingAlerts({}, booking(), {
    queue: async () => { throw new Error('Firestore is down'); },
    change: { before: null, after: booking() },
    log: { error: (m, d) => logged.push({ m, d }) },
  });
  assert.equal(r.raised, 0);
  assert.ok(r.dropped > 0, `dropped was ${r.dropped}`);
  assert.ok(logged.length > 0, 'the drop reaches the container log');
  assert.match(logged[0].m, /not raised/);
  assert.match(String(logged[0].d.booking), /MF-BKG/);
});

test('a sweep that raised NOTHING because everything failed still speaks',
  async () => {
    // `if (log && raised)` hid exactly this case: zero raised because
    // every queue write failed logged nothing at all, and crons.js
    // ignores the return value, so the silence was total.
    const lines = [];
    // An OVERDUE task, so the sweep genuinely has something to raise —
    // the same shape the sweep test above uses.
    const db = await withBookings([booking({ tasks: [late] })]);
    const r = await runBookingAlertSweep(db, {
      queue: async () => { throw new Error('Firestore is down'); },
      nowMs: NOW,
      log: { info: (m, d) => lines.push({ level: 'info', m, d }),
        error: (m, d) => lines.push({ level: 'error', m, d }) },
    });
    assert.equal(r.raised, 0);
    assert.ok(r.dropped > 0, `dropped was ${r.dropped}`);
    assert.ok(lines.some((l) => l.level === 'error' &&
      /NOT raised/.test(l.m)), JSON.stringify(lines).slice(0, 200));
  });

test('the sweep skips dormant bookings and raises the rest', async () => {
  const raised = [];
  const db = await withBookings([
    booking({ tasks: [late] }),
    booking({ number: 'MF-BKG-2', stage: 'cancelled', tasks: [late] }),
  ]);
  const r = await runBookingAlertSweep(db, {
    queue: async (_db, n) => { raised.push(n.event); },
    nowMs: NOW,
  });
  assert.equal(r.scanned, 1, 'the cancelled one is not scanned');
  assert.deepEqual(raised, ['task.overdue']);
});

test('a booking nobody touched for a month still gets its reminder',
  async () => {
    // The sweep read the 120 last changed bookings: with more than that on
    // the books, the one confirmed in June and flying next week was never
    // looked at again.
    const others = Array.from({ length: 130 }, (_, i) => booking({
      number: `MF-BKG-NEW-${i}`, updatedAt: hours(-1), travelStartAt: '' }));
    const old = booking({ number: 'MF-BKG-OLD', tasks: [late],
      updatedAt: days(-40), travelStartAt: days(9), travelEndAt: days(20) });
    const raised = [];
    const r = await runBookingAlertSweep(await withBookings([...others, old]),
      { queue: async (_db, n) => { raised.push(n.title); }, nowMs: NOW });
    assert.equal(r.scanned, 121, 'the newest 120 and the dated one, once each');
    assert.equal(raised.length, 1);
    assert.match(raised[0], /MF-BKG-OLD/);
  });

test('nothing is asked of a service that was cancelled', () => {
  const gone = { id: 'f1', kind: 'flight', status: 'cancelled',
    supplierRef: '', deadlines: [{ kind: 'ticketing', at: hours(2) }] };
  const b = booking({ travelStartAt: days(1),
    components: [gone, { id: 'v1', kind: 'visa', status: 'confirmed',
      supplierRef: 'V-1', deadlines: [] }],
    tasks: [{ code: 't', title: 'Ticket issued', state: 'pending',
      blocking: true, dueAt: hours(-3), componentId: 'f1' }] });
  assert.deepEqual(bookingDueAlerts(b, NOW), []);
  // A service without an id must not silence the booking's own tasks.
  const own = bookingDueAlerts({ ...b,
    components: [{ ...gone, id: '' }],
    tasks: [{ ...late, title: 'Balance collected' }] }, NOW);
  assert.deepEqual(ids(own), ['task.overdue']);
  assert.match(own[0].body, /Balance collected/);
});

test('a ticket that carries its numbers has no ticketing limit', () => {
  const flight = (fields) => booking({ components: [{ id: 'f1',
    kind: 'flight', status: 'confirmed', supplierRef: 'XKPQ7Z', fields,
    deadlines: [{ kind: 'ticketing', at: hours(2) },
      { kind: 'payment', at: hours(3) }] }] });
  const named = (b) => bookingDueAlerts(b, NOW).map((e) => e.key);
  assert.equal(named(flight({})).length, 2);
  const left = named(flight({ ticketNumbers: '065 1234567890' }));
  assert.equal(left.length, 1);
  assert.match(left[0], /payment/, 'the other deadlines still speak');
});

test('and it is actually wired to a schedule', () => {
  const crons = read('server/crons.js');
  assert.match(crons, /runBookingAlertSweep/);
  assert.match(crons, /bookingAlertsRunning/,
    'a sweep that can overlap itself sends everything twice');
  const triggers = read('server/triggers.js');
  assert.match(triggers, /raiseBookingAlerts/);
  assert.match(triggers, /bookingPrev/,
    'a change needs a before to be compared with');
});

test('a booking the listener has never seen is not therefore NEW', () => {
  // The listener holds previous versions in memory, so after a deploy
  // every booking arrives with `before == null` — including one
  // confirmed in June that somebody just edited. Announcing that as
  // "Booking confirmed" re-queues the WhatsApp and resets the
  // notification's read state on the way past.
  const cutoff = new Date(NOW).toISOString();
  const oldOne = booking({ createdAt: days(-90) });
  assert.deepEqual(bookingChangeEvents(null, oldOne, { newSince: cutoff }),
    [], 'a three-month-old booking is not news');

  const freshOne = booking({ createdAt: hours(0.5) });
  assert.deepEqual(
    ids(bookingChangeEvents(null, freshOne, { newSince: cutoff })),
    ['booking.confirmed', 'booking.assigned']);
});

test('a booking with no creation date is not announced either', () => {
  const cutoff = new Date(NOW).toISOString();
  const undated = booking({ createdAt: '' });
  assert.deepEqual(
    bookingChangeEvents(null, undated, { newSince: cutoff }), [],
    'unknown is not the same as new');
});

test('and a REAL change is still news, whatever its age', () => {
  const cutoff = new Date(NOW).toISOString();
  const before = booking({ createdAt: days(-90) });
  const after = booking({ createdAt: days(-90), stage: 'cancelled',
    cancellation: { at: hours(-1), reason: 'refused' } });
  assert.deepEqual(ids(bookingChangeEvents(before, after,
    { newSince: cutoff })), ['booking.cancelled']);
});

test('the listener passes its own cutoff', () => {
  const triggers = read('server/triggers.js');
  assert.match(triggers, /newSince: bookingCutoffIso/);
});
