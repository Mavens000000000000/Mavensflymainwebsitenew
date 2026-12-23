// The bell half of the Transport dispatch and Hotel check-ins boards.
//
// Two alerts, both raised by the API server with nobody pressing
// anything (functions/board-alerts.js, scheduled in server/crons.js):
//
//   transfer.noDriver  a trip within two hours of its pick-up — or, with
//                      no time set, from 06:00 at its pick-up place on its
//                      day — that still has no driver;
//   stay.unmarked      a stay whose check-in day was yesterday and that
//                      nobody marked.
//
// What can go wrong, and what this file pins:
//   · the wrong trips: a driver phone already on the line is a driver; a
//     step marked before the trip was moved does not count; a cancelled,
//     declined or dormant booking says nothing;
//   · the wrong moment: two hours means 120 minutes, both ends included,
//     read in the pick-up place's own zone;
//   · the wrong day: a stay's "yesterday" turns at midnight in Lahore, a
//     trip's day at midnight where it is picked up (Lahore, Dubai or
//     Makkah), and a trip is keyed on its voucher day;
//   · the wrong audience: one copy for the booking's department, one for
//     the desk when that is another department, never one for everyone;
//   · the same news twice: one key per line and day, so the sweep every
//     fifteen minutes and the five morning runs refresh one bell item;
//   · bookings never read: the range is read in pages, all of them, and a
//     run that stops at the page cap says so in the log;
//   · bookings read for nothing: between two reads of the whole range the
//     transfer sweep reads only what may have changed, and raises exactly
//     what it raised when it read them all, 96 times a day.
//
//   NODE_PATH=$PWD/server/node_modules node tool/rules/boardalerts.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');

const ba = require('../../functions/board-alerts.js');
const ot = require('../../functions/ops-time.js');
const { EVENTS, eventFor, resolveChannels } =
  require('../../functions/notify-events.js');
const { queueStaffNotification } = require('../../functions/notify-outbox.js');
const meter = require('../../functions/read-meter.js');

// The cron file, with node-cron's scheduler swapped for a recorder so a
// job can be run on demand against a fake database.
const serverRequire = createRequire(`${ROOT}/server/crons.js`);
const nodeCron = serverRequire('node-cron');
const { startCrons } = serverRequire('./crons.js');

const MIN = 60000;
const HOUR = 60 * MIN;
const DAY = 24 * HOUR;
// 14:20 in Makkah, 16:20 in Lahore — the approved picture's "now".
const NOW = Date.parse('2026-12-08T11:20:00.000Z');
const NUMBER = 'MF-BKG-261208-123450';

const clone = (v) => (v === undefined ? v : JSON.parse(JSON.stringify(v)));

/** A transfer at a Saudi clock on 8 Dec, typed on the voucher's fields. */
const trip = (clock, { fields = {}, ...over } = {}) => ({
  id: 'c2', kind: 'transport', status: 'confirmed',
  startAt: '2026-12-08T11:00:00.000Z',
  fields: {
    serviceDate: '2026-12-08', pickupTime: clock,
    pickupPoint: 'Jeddah Airport', dropPoint: 'Makkah · Al Safa Heights',
    airport: 'JED', vehicle: 'GMC Yukon XL', ...fields,
  },
  ...over,
});

const booking = (over = {}) => ({
  number: NUMBER, stage: 'confirmed', customerName: 'Tariq Mahmood',
  dept: 'sales', travelEndAt: '2026-12-10T10:00:00.000Z', ops: {},
  components: [trip('16:19')],
  ...over,
});

/** "HH:MM" in Saudi Arabia, `m` minutes after NOW. */
const saudiClock = (m) => ot.clockOf(NOW + m * MIN, 3);

const keysOf = (alerts) => alerts.map((a) => a.key);

// ── A Firestore stand-in ───────────────────────────────────────────────
//
// Records every query it is asked, and answers the way Firestore does:
// a range on one field, ordered by that field and then by document id,
// `startAfter` a document snapshot; one booking is read by its number. The
// notification collections behave like documents, so the real
// queueStaffNotification can write to them.
function fakeDb(bookings = [], { failWith = null } = {}) {
  const rows = bookings.map((b) => ({ id: String(b.number), d: clone(b) }));
  const store = new Map();
  const queries = [];
  let auto = 0;

  const snapOf = (r) => ({ id: r.id, exists: true, data: () => clone(r.d) });
  const cmp = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

  function bookingQuery(calls) {
    const next = (call) => bookingQuery([...calls, call]);
    return {
      where: (f, op, v) => next(['where', f, op, v]),
      orderBy: (f, dir = 'asc') => next(['orderBy', f, dir]),
      startAfter: (snap) => next(['startAfter', snap]),
      limit: (n) => next(['limit', n]),
      async get() {
        queries.push(calls);
        if (failWith) throw failWith;
        let out = rows.slice();
        let order = null; let after = null; let lim = Infinity;
        for (const c of calls) {
          if (c[0] === 'where') {
            const [, f, op, v] = c;
            out = out.filter((r) => {
              const a = r.d[f];
              if (a === undefined || a === null) return false;
              if (op === '>=') return a >= v;
              if (op === '<=') return a <= v;
              if (op === '>') return a > v;
              if (op === '<') return a < v;
              if (op === '==') return a === v;
              throw new Error(`the fake does not know ${op}`);
            });
          } else if (c[0] === 'orderBy') order = c;
          else if (c[0] === 'startAfter') after = c[1];
          else if (c[0] === 'limit') lim = c[1];
        }
        if (order) {
          const [, f, dir] = order;
          const sign = dir === 'desc' ? -1 : 1;
          // A document without the ordered field is not in the result.
          out = out.filter((r) => r.d[f] !== undefined && r.d[f] !== null);
          out.sort((a, b) =>
            sign * (cmp(a.d[f], b.d[f]) || cmp(a.id, b.id)));
          if (after) {
            const av = after.data()[f];
            out = out.filter((r) =>
              sign * (cmp(r.d[f], av) || cmp(r.id, after.id)) > 0);
          }
        }
        out = out.slice(0, lim);
        const docs = out.map(snapOf);
        return { docs, size: docs.length, empty: docs.length === 0 };
      },
    };
  }

  function docRef(col, id) {
    const path = `${col}/${id}`;
    return {
      id,
      async get() {
        const d = store.get(path);
        return { exists: d !== undefined, id, data: () => clone(d) };
      },
      async set(data, opts) {
        const cur = (opts && opts.merge && store.get(path)) || {};
        store.set(path, { ...cur, ...clone(data) });
      },
      async update(data) {
        const cur = store.get(path);
        if (!cur) throw new Error(`update on missing ${path}`);
        store.set(path, { ...cur, ...clone(data) });
      },
    };
  }

  const bookingRef = (id) => ({ ...docRef('confirmedBookings', id),
    async get() {
      queries.push([['doc', id]]);
      if (failWith) throw failWith;
      const r = rows.find((x) => x.id === id);
      return r ? snapOf(r) : { id, exists: false, data: () => undefined };
    } });

  return {
    queries,
    store,
    /** The bookings themselves, for a rig that changes them in between. */
    rows,
    fail(e) { failWith = e; },
    collection(name) {
      const doc = (id) => docRef(name, id === undefined ? `auto-${++auto}` : id);
      if (name === 'confirmedBookings') return { ...bookingQuery([]), doc: bookingRef };
      return { doc };
    },
    doc(path) {
      const [c, i] = path.split('/');
      return docRef(c, i);
    },
    /** Every document of a collection, with its id. */
    of(col) {
      return [...store.entries()]
        .filter(([k]) => k.startsWith(`${col}/`))
        .map(([k, v]) => ({ id: k.slice(col.length + 1), ...v }));
    },
  };
}

function logger() {
  const lines = [];
  const at = (level) => (msg, fields = {}) => lines.push({ level, msg, fields });
  return { lines, info: at('info'), warn: at('warn'), error: at('error') };
}

/** The cron jobs of server/crons.js, bound to `db`, by expression. */
function cronJobs(db, log) {
  const jobs = new Map();
  const real = nodeCron.schedule;
  nodeCron.schedule = (expr, fn) => {
    jobs.set(expr, fn);
    return { stop() {} };
  };
  try {
    startCrons(db, { log });
  } finally {
    nodeCron.schedule = real;
  }
  return jobs;
}

/** Runs `fn` with Date.now() fixed at `ms`, as a cron would see it. */
async function atClock(ms, fn) {
  const real = Date.now;
  Date.now = () => ms;
  try {
    return await fn();
  } finally {
    Date.now = real;
  }
}

// ── 1. Who is told, and in which words ────────────────────────────────

test('a trip 1 h 59 min away with no driver: the department and the '
  + 'Transport desk', () => {
  const out = ba.transferNoDriverAlerts(booking(), NOW);
  const base = {
    event: 'transfer.noDriver',
    key: `trfnodriver_${NUMBER}_c2_2026-12-08`,
    title: `Trip starts soon with no driver — ${NUMBER}`,
    body: '16:19 pick-up (Saudi time) · Jeddah Airport › Makkah · Al Safa '
      + 'Heights · Tariq Mahmood',
    toEmail: '',
  };
  assert.deepEqual(out, [
    { ...base, dept: 'sales' },
    { ...base, dept: 'transport', key: `${base.key}_transport` },
  ]);
});

test('a Transport booking gets one copy; a booking with no department '
  + 'only the desk\'s', () => {
  const own = ba.transferNoDriverAlerts(booking({ dept: 'transport' }), NOW);
  assert.deepEqual(own.map((a) => [a.dept, a.key]),
    [['transport', `trfnodriver_${NUMBER}_c2_2026-12-08`]]);
  const none = ba.transferNoDriverAlerts(booking({ dept: '' }), NOW);
  assert.deepEqual(none.map((a) => [a.dept, a.key]),
    [['transport', `trfnodriver_${NUMBER}_c2_2026-12-08_transport`]],
    'never a document for dept "" — that would reach everyone');
});

test('two hours means 120 minutes, both ends included', () => {
  const at = (m) => ba.transferNoDriverAlerts(
    booking({ components: [trip(saudiClock(m))] }), NOW).length;
  assert.equal(at(121), 0, '2 h 01 min away: not yet');
  assert.equal(at(120), 2, 'exactly two hours: yes');
  assert.equal(at(119), 2, '1 h 59 min: yes');
  assert.equal(at(0), 2, 'the pick-up minute itself: yes');
  assert.equal(at(-1), 0, 'a pick-up that has passed: no');
});

test('a driver, a phone, a later step or a closed line stops the alert',
  () => {
    const quiet = (b, why) =>
      assert.deepEqual(ba.transferNoDriverAlerts(b, NOW), [], why);
    const loud = (b, why) =>
      assert.equal(ba.transferNoDriverAlerts(b, NOW).length, 2, why);
    quiet(booking({ components: [trip('16:19',
      { fields: { driverName: 'Naveed Akhtar' } })] }), 'a driver name');
    quiet(booking({ components: [trip('16:19',
      { fields: { driverContact: '+92 312 0000000' } })] }),
    'a driver phone only (C9) is a driver');
    loud(booking({ components: [trip('16:19',
      { fields: { driverContact: 'N/A' } })] }), '"N/A" is no driver');
    loud(booking({ components: [trip('16:19',
      { fields: { driverName: '   ' } })] }), 'a blank name is no driver');
    quiet(booking({ ops: { c2: { status: 'onTheWay', day: '2026-12-08' } } }),
      'on the way, marked on the trip\'s day');
    loud(booking({ ops: { c2: { status: 'onTheWay', day: '2026-12-07' } } }),
      'marked on another day: the trip was moved since (C14)');
    loud(booking({ ops: { c2: { status: 'bogus' } } }),
      'an unknown word is ignored');
    for (const stage of ['cancelled', 'completed', 'onHold']) {
      quiet(booking({ stage }), `a dormant booking (${stage})`);
    }
    loud(booking({ stage: 'travelling' }), 'travelling is live');
    for (const status of ['cancelled', 'declined']) {
      quiet(booking({ components: [trip('16:19', { status })] }),
        `a ${status} line`);
    }
    loud(booking({ components: [trip('16:19', { status: 'requested' })] }),
      'a line still on request with the company');
    quiet(booking({ components: [{ ...trip('16:19'), kind: 'hotel' }] }),
      'not a transfer');
  });

test('a stored step that is not a string is ignored: a list, a map, a '
  + 'number, true (design 1.2, L4)', () => {
  // The console reads it the same way (LineOps.statusText): the stored
  // value when it is a string, else nothing.
  for (const [odd, word] of [[['onTheWay'], 'list'],
    [{ status: 'onTheWay' }, 'map'], [3, 'number'], [true, 'true']]) {
    assert.equal(ba.liveOpsStatus({ status: odd }, '2026-12-08'), '', word);
    assert.equal(ba.liveOpsStatus({ status: odd, day: '2026-12-08' },
      '2026-12-08'), '', `${word}, marked on the line's day`);
    // So the trip has no step and no driver: the bell rings.
    assert.equal(ba.transferNoDriverAlerts(booking({
      ops: { c2: { status: odd, day: '2026-12-08' } } }), NOW).length, 2, word);
  }
  // The stay nobody marked is still unmarked.
  for (const odd of [['checkedIn'], { status: 'checkedIn' }, 1, true]) {
    assert.equal(ba.staysUnmarkedAlerts(stayBooking({
      ops: { h1: { status: odd, day: '2026-12-08' } } }), MORNING).length, 2,
    JSON.stringify(odd));
  }
  // A string is read as it is, one the boards do not know included; a
  // step of another day is still ignored.
  assert.equal(ba.liveOpsStatus({ status: 'onTheWay' }, '2026-12-08'),
    'onTheWay');
  assert.equal(ba.liveOpsStatus({ status: 'bogus' }, '2026-12-08'), 'bogus');
  assert.equal(ba.liveOpsStatus({ status: '' }, '2026-12-08'), '');
  assert.equal(ba.liveOpsStatus({ status: 'onTheWay', day: '2026-12-07' },
    '2026-12-08'), '');
  assert.equal(ba.transferNoDriverAlerts(booking({
    ops: { c2: { status: 'onTheWay', day: '2026-12-08' } } }), NOW).length, 0);
});

test('no time set: from 06:00 at the pick-up place (Makkah, Lahore) until '
  + 'midnight in Makkah (C13c)', () => {
  const b = booking({ components: [trip('', {
    fields: { serviceDate: '2026-12-09', pickupPoint: 'Makkah hotel',
      dropPoint: 'Jeddah Airport', airport: '' } })] });
  const at = (iso) => ba.transferNoDriverAlerts(b, Date.parse(iso));
  assert.deepEqual(at('2026-12-09T02:59:00.000Z'), [],
    '05:59 in Makkah: too early');
  const six = at('2026-12-09T03:00:00.000Z');
  assert.equal(six.length, 2, '06:00 in Makkah');
  assert.equal(six[0].title, `Trip today with no driver and no time — ${NUMBER}`);
  assert.equal(six[0].body,
    'Pick-up time not set · Makkah hotel › Jeddah Airport · Tariq Mahmood');
  const late = at('2026-12-09T20:59:00.000Z');
  assert.deepEqual(keysOf(late), keysOf(six), 'the same key all day');
  assert.deepEqual(at('2026-12-09T21:00:00.000Z'), [],
    'none the next day (00:00 in Makkah)');
  // In Lahore, 06:00 is 01:00Z.
  const lhe = booking({ components: [trip('', {
    fields: { serviceDate: '2026-12-09', airport: 'LHE',
      pickupPoint: 'Gulberg' } })] });
  assert.deepEqual(ba.transferNoDriverAlerts(lhe,
    Date.parse('2026-12-09T00:59:00.000Z')), []);
  assert.equal(ba.transferNoDriverAlerts(lhe,
    Date.parse('2026-12-09T01:00:00.000Z')).length, 2);
});

test('an older line saved with a date only is a trip with no time', () => {
  // startAt at Lahore midnight: the voucher prints the date and no hour.
  const b = booking({ components: [{ id: 'c5', kind: 'transport',
    status: 'confirmed', startAt: '2026-12-07T19:00:00.000Z',
    fields: { route: 'Madinah hotel to MED' } }] });
  const out = ba.transferNoDriverAlerts(b, Date.parse('2026-12-08T05:00:00Z'));
  assert.equal(out[0].key, `trfnodriver_${NUMBER}_c5_2026-12-08`);
  assert.equal(out[0].body,
    'Pick-up time not set · Madinah hotel to MED · Tariq Mahmood');
});

test('the body says when the zone was guessed, and names Lahore\'s clock',
  () => {
    const guessed = ba.transferNoDriverAlerts(booking({ components: [{
      id: 'c3', kind: 'transport', status: 'confirmed',
      fields: { serviceDate: '2026-12-08', pickupTime: '16:00',
        pickupPoint: 'Hilton hotel', dropPoint: 'Conference centre' } }] }),
    Date.parse('2026-12-08T12:00:00Z'));
    assert.equal(guessed[0].body, '16:00 pick-up (Saudi time, guessed) · '
      + 'Hilton hotel › Conference centre · Tariq Mahmood');
    // 16:00 in Lahore is 11:00Z: an hour away at 10:00Z.
    const lhe = ba.transferNoDriverAlerts(booking({ components: [{
      id: 'c4', kind: 'transport', status: 'confirmed',
      fields: { serviceDate: '2026-12-08', pickupTime: '16:00',
        airport: 'LHE', pickupPoint: 'Hotel Pearl Continental' } }] }),
    Date.parse('2026-12-08T10:00:00Z'));
    assert.match(lhe[0].body, /^16:00 pick-up \(Pakistan time\) · /);
    assert.equal(lhe[0].body, '16:00 pick-up (Pakistan time) · '
      + 'Hotel Pearl Continental › — · Tariq Mahmood');
    // The same trip read as Saudi time would be three hours later.
    assert.deepEqual(ba.transferNoDriverAlerts(booking({ components: [{
      id: 'c4', kind: 'transport', status: 'confirmed',
      fields: { serviceDate: '2026-12-08', pickupTime: '16:00',
        airport: 'LHE' } }] }), Date.parse('2026-12-08T08:00:00Z')), [],
    'three hours before a Lahore 16:00 is not within two');
  });

test('a driver a booking edit removed is named at the head of the body '
  + '(S10)', () => {
  const assigned = { action: 'assignDriver', from: 'requested',
    to: 'driverAssigned', at: '2026-12-07T15:15:40.010Z',
    by: 'sana.khalid@example.test', byName: 'Sana Khalid',
    driverName: 'Asif Javed', driverContact: '+92 321 0000000',
    prevDriverName: '', prevDriverContact: '' };
  const removedByEdit = ba.transferNoDriverAlerts(booking({
    ops: { c2: { history: [assigned] } } }), NOW);
  assert.equal(removedByEdit[0].body, 'Driver removed by a booking edit · '
    + '16:19 pick-up (Saudi time) · Jeddah Airport › Makkah · Al Safa '
    + 'Heights · Tariq Mahmood');
  const removedOnBoard = ba.transferNoDriverAlerts(booking({
    ops: { c2: { history: [assigned, { action: 'unassignDriver',
      from: 'driverAssigned', to: 'requested',
      at: '2026-12-07T16:00:00.000Z', reason: 'Driver unwell',
      prevDriverName: 'Asif Javed', prevDriverContact: '+92 321 0000000' }] } },
  }), NOW);
  assert.match(removedOnBoard[0].body, /^16:19 pick-up/,
    'removed on the board itself: nothing to explain');
  // Stored out of order: the latest by time decides.
  const outOfOrder = ba.transferNoDriverAlerts(booking({
    ops: { c2: { history: [{ action: 'unassignDriver',
      at: '2026-12-07T16:00:00.000Z' }, assigned] } } }), NOW);
  assert.match(outOfOrder[0].body, /^16:19 pick-up/);
});

test('every line of a booking is judged on its own', () => {
  const out = ba.transferNoDriverAlerts(booking({ components: [
    trip('16:19'),
    { ...trip('16:30'), id: 'c3',
      fields: { ...trip('16:30').fields, driverName: 'Imran Yousaf' } },
    { ...trip('16:10'), id: 'c4' },
    { id: 'h1', kind: 'hotel', status: 'confirmed',
      startAt: '2026-12-07T19:00:00.000Z', fields: {} },
  ] }), NOW);
  assert.deepEqual(keysOf(out), [
    `trfnodriver_${NUMBER}_c2_2026-12-08`,
    `trfnodriver_${NUMBER}_c2_2026-12-08_transport`,
    `trfnodriver_${NUMBER}_c4_2026-12-08`,
    `trfnodriver_${NUMBER}_c4_2026-12-08_transport`,
  ]);
});

// ── 2. Stays ──────────────────────────────────────────────────────────

// 09:23 in Lahore on 9 Dec: "yesterday" is Tuesday 8 December.
const MORNING = Date.parse('2026-12-09T04:23:00.000Z');
const stay = (checkInMidnightZ, over = {}) => ({
  id: 'h1', kind: 'hotel', status: 'confirmed', supplierRef: 'DAN-000002',
  supplierName: 'Dar Al Noor Hotels',
  startAt: checkInMidnightZ, endAt: '2026-12-11T19:00:00.000Z',
  fields: { hotelName: 'Dar Al Noor', city: 'Makkah', roomType: 'Triple' },
  ...over,
});
const stayBooking = (over = {}) => booking({
  customerName: 'Imtiaz Rana',
  components: [stay('2026-12-07T19:00:00.000Z')], ...over,
});

test('a stay due yesterday that nobody marked: the department and the '
  + 'Hotels desk', () => {
  const out = ba.staysUnmarkedAlerts(stayBooking(), MORNING);
  const base = {
    event: 'stay.unmarked',
    key: `stayunmarked_${NUMBER}_h1_2026-12-08`,
    title: `Stay not marked yesterday — ${NUMBER}`,
    body: 'Imtiaz Rana · Dar Al Noor, Makkah · was due Tue 8 Dec',
    toEmail: '',
  };
  assert.deepEqual(out, [
    { ...base, dept: 'sales' },
    { ...base, dept: 'hotels', key: `${base.key}_hotels` },
  ]);
  assert.deepEqual(ba.staysUnmarkedAlerts(stayBooking({ dept: 'hotels' }),
    MORNING).map((a) => a.key), [base.key]);
  assert.deepEqual(ba.staysUnmarkedAlerts(stayBooking({ dept: '' }),
    MORNING).map((a) => [a.dept, a.key]), [['hotels', `${base.key}_hotels`]]);
});

test('marked, due today or due the day before: no alert', () => {
  const none = (b, why) =>
    assert.deepEqual(ba.staysUnmarkedAlerts(b, MORNING), [], why);
  for (const status of ['checkedIn', 'noShow', 'checkedOut', 'leftEarly']) {
    none(stayBooking({ ops: { h1: { status, day: '2026-12-08' } } }),
      `marked ${status} on its check-in day`);
    none(stayBooking({ ops: { h1: { status } } }), `marked ${status}`);
  }
  none(stayBooking({ components: [stay('2026-12-08T19:00:00.000Z')] }),
    'due today');
  none(stayBooking({ components: [stay('2026-12-06T19:00:00.000Z')] }),
    'due the day before yesterday');
  none(stayBooking({ stage: 'cancelled' }), 'a cancelled booking');
  none(stayBooking({ stage: 'onHold' }), 'a booking on hold');
  none(stayBooking({ components: [stay('2026-12-07T19:00:00.000Z',
    { status: 'cancelled' })] }), 'a cancelled stay');
  none(stayBooking({ components: [stay('2026-12-07T19:00:00.000Z',
    { status: 'declined' })] }), 'a declined stay');
  none(stayBooking({ components: [stay(undefined)] }), 'no check-in date');
});

test('checked in for another check-in day is not marked for this one '
  + '(C14)', () => {
  const out = ba.staysUnmarkedAlerts(stayBooking({
    ops: { h1: { status: 'checkedIn', day: '2026-12-05' } } }), MORNING);
  assert.equal(out.length, 2);
  const reserved = ba.staysUnmarkedAlerts(stayBooking({ components: [
    stay('2026-12-07T19:00:00.000Z', { status: 'requested' })] }), MORNING);
  assert.equal(reserved.length, 2, 'a stay still on request counts too');
});

test('the hotel is the voucher\'s: the typed name, else the supplier', () => {
  const out = ba.staysUnmarkedAlerts(stayBooking({ components: [
    stay('2026-12-07T19:00:00.000Z', { fields: { city: 'Madinah' } })] }),
  MORNING);
  assert.equal(out[0].body,
    'Imtiaz Rana · Dar Al Noor Hotels, Madinah · was due Tue 8 Dec');
  const bare = ba.staysUnmarkedAlerts(stayBooking({ customerName: '',
    components: [stay('2026-12-07T19:00:00.000Z',
      { supplierName: '', fields: {} })] }), MORNING);
  assert.equal(bare[0].body, 'was due Tue 8 Dec', 'nothing dangling');
});

test('23:59 in Lahore on 8 Dec, still 8 Dec in every zone: yesterday is '
  + 'the 7th', () => {
  // 18:59Z is 21:59 in Makkah, 22:59 in Dubai and 18:59 UTC, the same
  // date everywhere, so this case cannot tell the zones apart; the
  // midnight cases below do.
  const out = ba.staysUnmarkedAlerts(stayBooking({ components: [
    stay('2026-12-06T19:00:00.000Z')] }), Date.parse('2026-12-08T18:59:00Z'));
  assert.equal(out[0].key, `stayunmarked_${NUMBER}_h1_2026-12-07`);
  assert.match(out[0].body, /was due Mon 7 Dec$/);
});

// ── 2b. Midnight in Lahore and in Dubai ──────────────────────────────
//
// Between 19:00Z and 21:00Z the date in Lahore, Dubai and Makkah is not
// the same. A rule that read the wrong zone's calendar would answer
// these cases differently (lead decision L5).

test('stays: "yesterday" turns at midnight in Lahore, not in Makkah, Dubai '
  + 'or UTC', () => {
  // Checked in on Tuesday 8 Dec: 00:00 in Lahore is 19:00Z on the 7th.
  const b = stayBooking({ dept: 'hotels' });
  const keysAt = (iso) => keysOf(ba.staysUnmarkedAlerts(b, Date.parse(iso)));
  const key = [`stayunmarked_${NUMBER}_h1_2026-12-08`];
  assert.deepEqual(keysAt('2026-12-08T18:59:00.000Z'), [],
    '23:59 in Lahore: the check-in day is still today');
  assert.deepEqual(keysAt('2026-12-08T19:00:00.000Z'), key,
    '00:00 on 9 Dec in Lahore, while it is 8 Dec in Makkah (22:00), Dubai '
    + '(23:00) and UTC');
  const due = ba.staysUnmarkedAlerts(b, Date.parse('2026-12-08T19:30:00.000Z'));
  assert.deepEqual(keysOf(due), key, '00:30 in Lahore');
  assert.match(due[0].body, /was due Tue 8 Dec$/);
  assert.deepEqual(keysAt('2026-12-08T20:00:00.000Z'), key,
    'midnight in Dubai changes nothing');
  assert.deepEqual(keysAt('2026-12-08T21:00:00.000Z'), key,
    'nor midnight in Makkah');
  // The stay due the day before stops being "yesterday" at that minute.
  const before = stayBooking({ dept: 'hotels',
    components: [stay('2026-12-06T19:00:00.000Z')] });
  assert.deepEqual(keysOf(ba.staysUnmarkedAlerts(before,
    Date.parse('2026-12-08T18:59:00.000Z'))),
  [`stayunmarked_${NUMBER}_h1_2026-12-07`]);
  assert.deepEqual(ba.staysUnmarkedAlerts(before,
    Date.parse('2026-12-08T19:00:00.000Z')), []);
});

test('a Lahore pick-up at 01:30 on 9 Dec: two hours before it, across '
  + 'midnight in Lahore, keyed and checked on its voucher day, not on the '
  + 'Saudi day (C10, C14)', () => {
  // 01:30 in Lahore on 9 Dec is 20:30Z on the 8th: still 8 Dec (23:30)
  // in Makkah, where the board shows the trip.
  const line = { id: 'c2', kind: 'transport', status: 'confirmed',
    startAt: '2026-12-08T20:30:00.000Z',
    fields: { serviceDate: '2026-12-09', pickupTime: '01:30', airport: 'LHE',
      pickupPoint: 'Gulberg' } };
  const at = (iso, ops = {}) => ba.transferNoDriverAlerts(
    booking({ dept: 'transport', ops, components: [line] }), Date.parse(iso));
  const key = [`trfnodriver_${NUMBER}_c2_2026-12-09`];
  assert.deepEqual(at('2026-12-08T18:29:00.000Z'), [],
    '23:29 in Lahore: 2 h 01 min before');
  assert.deepEqual(keysOf(at('2026-12-08T18:30:00.000Z')), key,
    '23:30 in Lahore on the 8th: two hours before');
  const due = at('2026-12-08T19:00:00.000Z');
  assert.deepEqual(keysOf(due), key, '00:00 in Lahore');
  assert.equal(due[0].body,
    '01:30 pick-up (Pakistan time) · Gulberg › — · Tariq Mahmood');
  assert.deepEqual(at('2026-12-08T19:00:00.000Z',
    { c2: { status: 'onTheWay', day: '2026-12-09' } }), [],
  'on the way, marked on its voucher day');
  assert.deepEqual(keysOf(at('2026-12-08T19:00:00.000Z',
    { c2: { status: 'onTheWay', day: '2026-12-08' } })), key,
  'marked for 8 Dec, the Saudi day of the pick-up: another day (C14)');
});

test('no time set in Lahore: until midnight in Lahore, not in Makkah '
  + '(C13c)', () => {
  const lhe = booking({ dept: 'transport', components: [trip('', {
    fields: { serviceDate: '2026-12-09', airport: 'LHE',
      pickupPoint: 'Gulberg' } })] });
  const keysAt = (iso) => keysOf(ba.transferNoDriverAlerts(lhe,
    Date.parse(iso)));
  assert.deepEqual(keysAt('2026-12-09T18:59:00.000Z'),
    [`trfnodriver_${NUMBER}_c2_2026-12-09`], '23:59 in Lahore');
  assert.deepEqual(keysAt('2026-12-09T19:00:00.000Z'), [],
    '00:00 on 10 Dec in Lahore (22:00 on the 9th in Makkah)');
});

test('no time set in Dubai: from 06:00 until midnight in Dubai (C13c)',
  () => {
    const dxb = booking({ dept: 'transport', components: [trip('', {
      fields: { serviceDate: '2026-12-09', airport: 'DXB',
        pickupPoint: 'Dubai Marina hotel', dropPoint: 'Dubai Airport' } })] });
    const keysAt = (iso) => keysOf(ba.transferNoDriverAlerts(dxb,
      Date.parse(iso)));
    const key = [`trfnodriver_${NUMBER}_c2_2026-12-09`];
    assert.deepEqual(keysAt('2026-12-09T01:59:00.000Z'), [], '05:59 in Dubai');
    assert.deepEqual(keysAt('2026-12-09T02:00:00.000Z'), key, '06:00 in Dubai');
    assert.deepEqual(keysAt('2026-12-09T19:00:00.000Z'), key,
      '23:00 in Dubai, already 10 Dec in Lahore');
    assert.deepEqual(keysAt('2026-12-09T19:59:00.000Z'), key, '23:59 in Dubai');
    assert.deepEqual(keysAt('2026-12-09T20:00:00.000Z'), [],
      '00:00 on 10 Dec in Dubai (23:00 on the 9th in Makkah)');
  });

test('a Dubai pick-up at 00:30 on 10 Dec: two hours before it, across '
  + 'midnight in Dubai, keyed and checked on its voucher day, not on the '
  + 'Saudi day (C10, C14)', () => {
  // 00:30 in Dubai on 10 Dec is 20:30Z on the 9th: still 9 Dec (23:30)
  // in Makkah, and 01:30 on the 10th in Lahore.
  const line = { id: 'c2', kind: 'transport', status: 'confirmed',
    startAt: '2026-12-09T20:30:00.000Z',
    fields: { serviceDate: '2026-12-10', pickupTime: '00:30', airport: 'DXB',
      pickupPoint: 'Dubai International', dropPoint: 'Jumeirah hotel' } };
  const at = (iso, ops = {}) => ba.transferNoDriverAlerts(
    booking({ dept: 'transport', ops, components: [line] }), Date.parse(iso));
  const key = [`trfnodriver_${NUMBER}_c2_2026-12-10`];
  assert.deepEqual(at('2026-12-09T18:29:00.000Z'), [],
    '22:29 in Dubai: 2 h 01 min before');
  const due = at('2026-12-09T18:30:00.000Z');
  assert.deepEqual(keysOf(due), key, '22:30 in Dubai: two hours before');
  assert.equal(due[0].body, '00:30 pick-up (UAE time) · Dubai International '
    + '› Jumeirah hotel · Tariq Mahmood');
  assert.deepEqual(keysOf(at('2026-12-09T20:00:00.000Z')), key,
    '00:00 in Dubai');
  assert.deepEqual(at('2026-12-09T20:31:00.000Z'), [],
    'a minute after the pick-up');
  assert.deepEqual(at('2026-12-09T20:00:00.000Z',
    { c2: { status: 'onTheWay', day: '2026-12-10' } }), [],
  'on the way, marked on its voucher day');
  assert.deepEqual(keysOf(at('2026-12-09T20:00:00.000Z',
    { c2: { status: 'onTheWay', day: '2026-12-09' } })), key,
  'marked for 9 Dec, the Saudi day of the pick-up: another day (C14)');
});

// ── 3. The sweeps ─────────────────────────────────────────────────────

test('the same sweep twice: the same keys, one document each', async () => {
  const db = fakeDb([booking()]);
  const first = await ba.runTransferNoDriverSweep(db,
    { queue: queueStaffNotification, nowMs: NOW });
  const second = await ba.runTransferNoDriverSweep(db,
    { queue: queueStaffNotification, nowMs: NOW + 15 * MIN });
  assert.deepEqual(first, { scanned: 1, raised: 2, dropped: 0, full: false });
  assert.deepEqual(second, { scanned: 1, raised: 2, dropped: 0, full: false });
  assert.deepEqual(db.of('notifications').map((n) => n.id).sort(), [
    `trfnodriver_${NUMBER}_c2_2026-12-08`,
    `trfnodriver_${NUMBER}_c2_2026-12-08_transport`,
  ]);
  assert.equal(db.of('notificationOutbox').length, 2);
  for (const n of db.of('notifications')) {
    assert.equal(n.event, 'transfer.noDriver');
    assert.equal(n.refPath, `confirmedBookings/${NUMBER}`, 'the way in');
    assert.equal(n.byEmail, 'operations boards');
    assert.equal(n.priority, 'high');
  }
  for (const o of db.of('notificationOutbox')) {
    assert.deepEqual(o.channels, ['inApp'], 'in-app only, as queued');
  }
});

test('every page is the same single-field chain, the next one after the '
  + 'last document (C13a)', async () => {
  const bookings = [];
  for (let i = 0; i < 813; i++) {
    bookings.push(booking({
      number: `MF-BKG-261208-${String(100000 + i)}`,
      dept: 'transport',
      // Fifty distinct end times: ties are broken by document id.
      travelEndAt: new Date(NOW + (i % 50) * HOUR).toISOString(),
      components: [trip(saudiClock(60))],
    }));
  }
  // Out of range on both sides: never read, never alerted.
  bookings.push(booking({ number: 'OLD-1',
    travelEndAt: new Date(NOW - 2 * DAY).toISOString() }));
  bookings.push(booking({ number: 'FAR-1',
    travelEndAt: new Date(NOW + 61 * DAY).toISOString() }));
  const db = fakeDb(bookings);
  const queued = [];
  meter.reset();
  const r = await ba.runTransferNoDriverSweep(db,
    { queue: async (_db, n) => { queued.push(n); }, nowMs: NOW });
  assert.deepEqual(r, { scanned: 813, raised: 813, dropped: 0, full: false });
  assert.equal(db.queries.length, 3, 'three pages for 813 bookings');
  const lo = new Date(NOW - DAY).toISOString();
  const hi = new Date(NOW + 60 * DAY).toISOString();
  const shape = (calls) => calls.filter((c) => c[0] !== 'startAfter');
  for (const calls of db.queries) {
    assert.deepEqual(shape(calls), [
      ['where', 'travelEndAt', '>=', lo],
      ['where', 'travelEndAt', '<=', hi],
      ['orderBy', 'travelEndAt', 'asc'],
      ['limit', 400],
    ]);
  }
  assert.ok(!db.queries[0].some((c) => c[0] === 'startAfter'),
    'the first page starts at the beginning');
  // Pages after the first start after the previous page's last document.
  const pages = [];
  for (const calls of db.queries) {
    pages.push(calls.find((c) => c[0] === 'startAfter'));
  }
  assert.equal(pages[1][1].id, queued[399].refPath.split('/')[1]);
  assert.equal(pages[2][1].id, queued[799].refPath.split('/')[1]);
  const seen = new Set(queued.map((n) => n.refPath));
  assert.equal(seen.size, 813, 'every booking in range was checked once');
  assert.ok(!seen.has('confirmedBookings/OLD-1') &&
    !seen.has('confirmedBookings/FAR-1'), 'and none outside it');
  const metered = meter.report().top
    .find((s) => s.site === 'cron:transfer-no-driver');
  assert.equal(metered.docs, 813, 'the read meter counts every page');
  assert.equal(metered.calls, 3);
});

test('the page cap stops at ten pages and says so', async () => {
  const bookings = [];
  for (let i = 0; i < 4400; i++) {
    bookings.push({ number: `MF-BKG-261208-${String(200000 + i)}`,
      stage: 'confirmed', dept: 'transport',
      travelEndAt: new Date(NOW + (i % 97) * HOUR).toISOString(),
      components: [trip('16:19', { fields: { driverName: 'Naveed Akhtar' } })] });
  }
  const got = await ba.pagedRange(fakeDb(bookings), 'rig:cap',
    new Date(NOW - DAY).toISOString(), new Date(NOW + 60 * DAY).toISOString());
  assert.equal(got.full, true);
  assert.equal(got.docs.length, 4000);
  assert.equal(new Set(got.docs.map((d) => d.id)).size, 4000,
    'no document read twice across pages');
  // A range that ends exactly on a page boundary reads one empty page more
  // rather than calling itself full.
  const exact = await ba.pagedRange(fakeDb(bookings.slice(0, 800)), 'rig:cap',
    new Date(NOW - DAY).toISOString(), new Date(NOW + 60 * DAY).toISOString());
  assert.equal(exact.full, false);
  assert.equal(exact.docs.length, 800);

  // And the cron: one ERROR line, the counts in it.
  const db = fakeDb(bookings);
  const log = logger();
  const jobs = cronJobs(db, log);
  await atClock(NOW, () => jobs.get('7-59/15 * * * *')());
  const errors = log.lines.filter((l) => l.level === 'error');
  assert.equal(errors.length, 1, JSON.stringify(errors).slice(0, 300));
  assert.equal(errors[0].msg, 'transfer alerts stopped at the page cap');
  assert.equal(errors[0].fields.full, true);
  assert.equal(errors[0].fields.scanned, 4000);
});

test('a failing queue is counted and logged; a failing query is an '
  + 'error, never a throw', async () => {
  const log = logger();
  const r = await ba.runTransferNoDriverSweep(fakeDb([booking()]), {
    queue: async () => { throw new Error('Firestore is down'); },
    nowMs: NOW, log,
  });
  assert.deepEqual(r, { scanned: 1, raised: 0, dropped: 2, full: false });
  assert.equal(log.lines.length, 2);
  for (const l of log.lines) {
    assert.equal(l.level, 'error');
    assert.equal(l.msg, 'board alert not raised');
    assert.equal(l.fields.booking, NUMBER);
    assert.equal(l.fields.event, 'transfer.noDriver');
    assert.match(l.fields.error, /Firestore is down/);
  }
  const broken = fakeDb([booking()], { failWith: new Error('UNAVAILABLE') });
  assert.deepEqual(await ba.runTransferNoDriverSweep(broken,
    { queue: queueStaffNotification, nowMs: NOW }),
  { error: 'Error: UNAVAILABLE' });
  assert.deepEqual(await ba.runStayUnmarkedSweep(broken,
    { queue: queueStaffNotification, nowMs: MORNING }),
  { error: 'Error: UNAVAILABLE' });
  // Nothing at all to read is not an error either.
  assert.deepEqual(await ba.runTransferNoDriverSweep(fakeDb([]),
    { queue: queueStaffNotification }),
  { scanned: 0, raised: 0, dropped: 0, full: false });
});

test('dormant bookings are read but neither scanned nor alerted', async () => {
  const db = fakeDb([booking(), booking({ number: 'MF-BKG-261208-999990',
    stage: 'onHold' })]);
  const queued = [];
  const r = await ba.runTransferNoDriverSweep(db,
    { queue: async (_db, n) => { queued.push(n.key); }, nowMs: NOW });
  assert.equal(r.scanned, 1);
  assert.ok(queued.every((k) => k.includes(NUMBER)));
});

// A whole day, a run every fifteen minutes, while the desks work. Beside
// each run stands what a run raised before, when it read its whole range.
/** What a run raises when it reads every booking in its range. */
async function readingAll(db, nowMs) {
  const at = (ms) => new Date(ms).toISOString();
  const got = await ba.pagedRange(db, 'rig:every booking', at(nowMs - DAY), at(nowMs + 60 * DAY));
  return got.docs.flatMap((d) => ba.transferNoDriverAlerts({ ...d.data(), number: d.id }, nowMs))
    .map((a) => JSON.stringify(a)).sort();
}
const readsOf = (site) => (meter.report({ limit: 100 }).top.find((s) => s.site === site) || { docs: 0 }).docs;

/** A small deterministic generator. */
const dice = (seed) => {
  let x = seed;
  const rnd = () => { x = (x * 48271) % 2147483647; return x / 2147483647; };
  return { rnd, any: (list) => list[Math.floor(rnd() * list.length)],
    upTo: (n) => Math.floor(rnd() * n) };
};
const START = Date.parse('2026-12-08T00:07:00.000Z');
/** A trip [minutes] from the start of the day played, at one of three places. */
function tripAt({ any, rnd }, id, minutes, o = {}) {
  const [zone, airport, pickupPoint] = any([['SA', 'JED', 'Jeddah Airport'],
    ['PK', 'LHE', 'Lahore Airport'], ['AE', 'DXB', 'Dubai Airport']]);
  const when = START + minutes * MIN; const off = ot.ZONE_OFFSET[zone];
  return trip('', { id, status: 'confirmed', startAt: new Date(when).toISOString(), fields: {
    serviceDate: ot.civilDateOf(when, off), pickupTime: rnd() < 0.15 ? '' : ot.clockOf(when, off),
    airport, pickupPoint, driverName: rnd() < 0.4 ? 'Naveed Sample' : '' }, ...o });
}
/** 300 bookings in the range: 60 with trips, a third of them around today. */
function season(d) {
  const { any, upTo, rnd } = d; const out = [];
  for (let i = 0; i < 300; i += 1) {
    const near = i % 15 === 0; const has = i % 5 === 0;
    out.push(booking({ number: `MF-BKG-261208-${300000 + i}`, dept: any(['sales', 'umrah', 'transport', '']),
      stage: rnd() < 0.05 ? 'onHold' : 'confirmed', updatedAt: new Date(START - 5 * DAY).toISOString(),
      travelEndAt: new Date(START + (near ? upTo(5) : upTo(58)) * DAY + upTo(20) * HOUR).toISOString(),
      components: has ? [tripAt(d, 'c1', near ? upTo(26 * 60) : (2 + upTo(20)) * 1440),
        tripAt(d, 'c2', (3 + upTo(20)) * 1440)] : [{ id: 'c1', kind: 'hotel', fields: {} }] }));
  }
  // Longer than sixty days, with a trip today: they come into the range
  // while the day goes on.
  for (let i = 0; i < 6; i += 1) {
    out.push(booking({ number: `MF-BKG-261208-${400000 + i}`, updatedAt: new Date(START - 9 * DAY).toISOString(),
      travelEndAt: new Date(START + 60 * DAY + (2 + i * 3) * HOUR).toISOString(),
      components: [tripAt(d, 'c1', (3 + i * 3) * 60)] }));
  }
  // The travel ends today: they leave the range tomorrow.
  out.push(booking({ number: 'MF-BKG-261208-500000', updatedAt: new Date(START - 9 * DAY).toISOString(),
    travelEndAt: new Date(START - 14 * HOUR).toISOString(), components: [tripAt(d, 'c1', 9 * 60)] }));
  return out;
}
/** What the desks do in the quarter of an hour before [nowMs]. */
function work(db, d, nowMs, n) {
  const { any, upTo, rnd } = d;
  const saved = () => new Date(nowMs - upTo(14) * MIN - upTo(4) * MIN).toISOString();
  const withTrip = db.rows.filter((r) => r.d.components.some((c) => c.kind === 'transport'));
  const r = any(withTrip); const c = r.d.components.find((x) => x.kind === 'transport');
  switch (n % 9) {
    // On the board: nothing moves `updatedAt`.
    case 0: c.fields.driverName = c.fields.driverName ? '' : 'Bilal Sample'; break;
    case 1: r.d.ops = { ...r.d.ops, [c.id]: { status: any(['onTheWay', 'pickedUp']), day: c.fields.serviceDate } }; break;
    case 2: r.d.ops = {}; break;
    // On the booking.
    case 3: Object.assign(c, tripAt(d, c.id, (nowMs - START) / MIN + 20 + upTo(300)));
      r.d.updatedAt = saved(); break;
    case 4: r.d.stage = any(['cancelled', 'confirmed']); r.d.updatedAt = saved(); break;
    case 5: {
      const id = `MF-BKG-261208-${600000 + db.rows.length}-${n}`;
      db.rows.push({ id, d: booking({ number: id, updatedAt: saved(), travelEndAt: new Date(nowMs + 3 * DAY).toISOString(),
        components: [tripAt(d, 'c1', (nowMs - START) / MIN + 15 + upTo(180), { fields: { ...tripAt(d, 'x', 0).fields,
          driverName: '', serviceDate: ot.civilDateOf(nowMs + HOUR, 3), pickupTime: ot.clockOf(nowMs + HOUR, 3),
          airport: 'JED', pickupPoint: 'Jeddah Airport' } })] }) });
      break;
    }
    case 6: if (rnd() < 0.5) db.rows.splice(db.rows.indexOf(r), 1); break;
    case 7: r.d.dept = any(['sales', 'umrah']); r.d.updatedAt = saved(); break;
    default: {
      // Saved without any end date: outside the range, it was never told of.
      const id = `MF-BKG-261208-${700000 + db.rows.length}-${n}`;
      const { travelEndAt: _, ...b } = booking({ number: id, updatedAt: saved(), components: [trip(ot.clockOf(nowMs + HOUR, 3),
        { fields: { serviceDate: ot.civilDateOf(nowMs + HOUR, 3) } })] });
      db.rows.push({ id, d: b });
    }
  }
}

test('a whole day, reading only what changed: the same alerts at every run, for a fifth of the reads', async () => {
  for (const seed of [11, 2026, 90210]) {
    const d = dice(seed);
    const db = fakeDb(season(d));
    let near = 0; let raised = 0; let wide = 0;
    meter.reset();
    for (let n = 0; n < 96; n += 1) {
      const nowMs = START + n * 15 * MIN;
      if (n) { work(db, d, nowMs, n); work(db, d, nowMs, n * 7 + 3); }
      const want = await readingAll(db, nowMs);
      db.queries.length = 0;
      const got = [];
      const r = await ba.runTransferNoDriverSweep(db, { nowMs, queue: async (_db, a) => {
        const { refPath, byEmail, ...alert } = a;
        assert.equal(byEmail, 'operations boards');
        assert.ok(alert.key.includes(refPath.split('/')[1]));
        got.push(JSON.stringify(alert));
      } });
      assert.deepEqual(got.sort(), want, `seed ${seed}, run ${n}`);
      assert.deepEqual([r.raised, r.dropped, r.full], [want.length, 0, false]);
      raised += want.length;
      near += db.queries.filter((q) => q[0][0] === 'doc').length;
      if (db.queries[0][0][1] === 'travelEndAt') wide += 1;
    }
    const before = readsOf('rig:every booking'); const now = readsOf('cron:transfer-no-driver');
    assert.ok(raised > 100, `the day raises something at most runs: ${raised}`);
    assert.equal(wide, 8, 'the whole range eight times a day');
    assert.ok(before > 96 * 300, `${before} reads when every run reads all`);
    // Eight times the range, then at each run in between two questions, the
    // bookings saved since, and one read for each booking with a trip around
    // now: some 38 on this busy day.
    assert.ok(now < before / 4, `${now} reads now, ${near} of them single bookings`);
    assert.ok(near / 88 < 45 && now - near < before * (8 / 96) + 88 * 5,
      `${now - near} reads beside them`);
  }
});

test('the runs between ask for what was saved and what came into the range, and nothing else', async () => {
  const far = booking({ number: 'MF-BKG-261208-700001', components: [trip('10:00', { fields: { serviceDate: '2026-12-20' } })] });
  const db = fakeDb([booking(), far, booking({ number: 'MF-BKG-261208-700002', components: [] })]);
  const run = (nowMs) => ba.runTransferNoDriverSweep(db, { queue: async () => {}, nowMs });
  const at = (ms) => new Date(ms).toISOString();
  await run(NOW);
  db.queries.length = 0;
  await run(NOW + 15 * MIN);
  assert.deepEqual(db.queries, [
    [['where', 'updatedAt', '>', at(NOW - 5 * MIN)], ['limit', 200]],
    [['where', 'travelEndAt', '>=', at(NOW + 60 * DAY)], ['where', 'travelEndAt', '<=', at(NOW + 60 * DAY + 15 * MIN)],
      ['orderBy', 'travelEndAt', 'asc'], ['limit', 400]],
    [['doc', NUMBER]]], 'one booking has a trip today');
  db.queries.length = 0;
  await run(NOW + 3 * HOUR);
  assert.deepEqual(db.queries.map((q) => q[0]), [['where', 'travelEndAt', '>=', at(NOW + 2 * HOUR - 23 * HOUR)]],
    'three hours later the whole range again');
});

test('two hundred bookings saved at once: the whole range is read, and nothing is missed', async () => {
  const db = fakeDb([booking()]);
  const got = [];
  const run = (nowMs) => ba.runTransferNoDriverSweep(db, { nowMs, queue: async (_db, a) => { got.push(a.key); } });
  await run(NOW);
  for (let i = 0; i < 230; i += 1) {
    const id = `MF-BKG-261208-${800000 + i}`;
    db.rows.push({ id, d: booking({ number: id, dept: 'transport', updatedAt: new Date(NOW + 5 * MIN).toISOString(),
      components: [trip(saudiClock(100))] }) });
  }
  got.length = 0; db.queries.length = 0;
  await run(NOW + 15 * MIN);
  assert.equal(got.length, 232, 'every one of them, and the one before');
  assert.equal(db.queries.at(-1)[0][1], 'travelEndAt');
});

test('a run that fails forgets nothing: the next one looks back over both', async () => {
  const db = fakeDb([booking({ components: [] })]);
  const got = [];
  const run = (nowMs) => ba.runTransferNoDriverSweep(db, { nowMs, queue: async (_db, a) => { got.push(a.key); } });
  await run(NOW);
  db.rows.push({ id: 'MF-BKG-261208-900001', d: booking({ number: 'MF-BKG-261208-900001', dept: 'transport',
    updatedAt: new Date(NOW + 2 * MIN).toISOString(), components: [trip(saudiClock(110))] }) });
  db.fail(new Error('UNAVAILABLE'));
  assert.deepEqual(await run(NOW + 15 * MIN), { error: 'Error: UNAVAILABLE' });
  db.fail(null);
  await run(NOW + 30 * MIN);
  assert.deepEqual(got, ['trfnodriver_MF-BKG-261208-900001_c2_2026-12-08'],
    'saved before the run that failed, raised by the one after it');
});

test('a range too large for one read is said at every run that works from it', async () => {
  const bookings = Array.from({ length: 4100 }, (_, i) => ({ number: `MF-BKG-261208-${200000 + i}`, stage: 'confirmed',
    travelEndAt: new Date(NOW + (i % 97) * HOUR).toISOString(), components: [] }));
  const db = fakeDb(bookings);
  const run = (nowMs) => ba.runTransferNoDriverSweep(db, { nowMs, queue: async () => {} });
  assert.equal((await run(NOW)).full, true);
  assert.equal((await run(NOW + 15 * MIN)).full, true, 'some bookings are still not looked at');
});

test('the stay sweep reads from the day before yesterday', async () => {
  const db = fakeDb([stayBooking({ travelEndAt: '2026-12-11T19:00:00.000Z' })]);
  const r = await ba.runStayUnmarkedSweep(db,
    { queue: queueStaffNotification, nowMs: MORNING });
  assert.deepEqual(r, { scanned: 1, raised: 2, dropped: 0, full: false });
  const where = db.queries[0].filter((c) => c[0] === 'where');
  // Yesterday is 8 Dec; 00:00 PKT on the 7th is 19:00Z on the 6th.
  assert.deepEqual(where, [
    ['where', 'travelEndAt', '>=', '2026-12-06T19:00:00.000Z'],
    ['where', 'travelEndAt', '<=', new Date(MORNING + 60 * DAY).toISOString()],
  ]);
});

// ── 4. The schedule ───────────────────────────────────────────────────

test('the cron: the transfer sweep runs after the booking sweep, inside '
  + 'its guard', async () => {
  const src = read('server/crons.js');
  assert.ok(src.includes('"23 4-8 * * *"'));
  assert.ok(src.includes('runStayUnmarkedSweep'));
  assert.ok(src.includes('stayAlertsRunning'));
  const start = src.indexOf('cron.schedule("7-59/15 * * * *"');
  const end = src.indexOf('cron.schedule(', start + 10);
  assert.ok(start >= 0 && end > start);
  const job = src.slice(start, end);
  const sweep = job.indexOf('await runBookingAlertSweep(db');
  const transfer = job.indexOf('runTransferNoDriverSweep(db');
  assert.ok(sweep > 0 && transfer > sweep,
    'runTransferNoDriverSweep after runBookingAlertSweep');
  assert.ok(job.indexOf('bookingAlertsRunning = true') < sweep &&
    job.indexOf('bookingAlertsRunning = false') > transfer,
  'inside the same in-flight guard');
  assert.ok(nodeCron.validate('23 4-8 * * *'));

  // Behaviour, not just text: the booking sweep's reads come first, every
  // trip that is not over and then the newest 120 bookings (it read the
  // newest alone until 22 December, and older trips got no reminder).
  const db = fakeDb([booking()]);
  const log = logger();
  await atClock(NOW, () => cronJobs(db, log).get('7-59/15 * * * *')());
  const byEnd = (calls) => calls.some((c) => c[1] === 'travelEndAt');
  assert.ok(byEnd(db.queries[0]), 'the trips that are not over');
  assert.deepEqual(db.queries[1], [['orderBy', 'updatedAt', 'desc'],
    ['limit', 120]], 'and the newest bookings');
  assert.ok(byEnd(db.queries[2]), 'the transfer sweep after them');
  assert.ok(log.lines.some((l) => l.level === 'info' &&
    l.msg === 'transfer alerts' && l.fields.raised === 2),
  JSON.stringify(log.lines).slice(0, 300));
  assert.ok(db.of('notifications').some((n) =>
    n.event === 'transfer.noDriver'));
});

test('a failing range read is logged by the cron as transfer alerts failed',
  async () => {
    const log = logger();
    const db = fakeDb([], { failWith: new Error('UNAVAILABLE: try later') });
    await atClock(NOW, () => cronJobs(db, log).get('7-59/15 * * * *')());
    const errors = log.lines.filter((l) => l.level === 'error');
    assert.deepEqual(errors.map((l) => l.msg), ['transfer alerts failed']);
  });

test('five morning runs raise each stay alert once; the later ones only '
  + 'refresh it', async () => {
  const db = fakeDb([stayBooking({ travelEndAt: '2026-12-11T19:00:00.000Z' })]);
  const log = logger();
  const job = cronJobs(db, log).get('23 4-8 * * *');
  assert.ok(job, 'the stay job is scheduled at 23 4-8');
  await atClock(Date.parse('2026-12-09T04:23:00.000Z'), job);
  const keys = [`stayunmarked_${NUMBER}_h1_2026-12-08`,
    `stayunmarked_${NUMBER}_h1_2026-12-08_hotels`];
  assert.deepEqual(db.of('notifications').map((n) => n.id).sort(), keys);
  assert.deepEqual(db.of('notificationOutbox').map((n) => n.id).sort(), keys);
  // Delivered (in-app) and read by somebody, as happens between runs.
  for (const o of db.of('notificationOutbox')) {
    await db.doc(`notificationOutbox/${o.id}`).set({ delivered: true },
      { merge: true });
  }
  await db.doc(`notifications/${keys[0]}`).set({ readBy: ['someone'] },
    { merge: true });
  for (const hh of ['05', '06', '07', '08']) {
    await atClock(Date.parse(`2026-12-09T${hh}:23:00.000Z`), job);
  }
  assert.deepEqual(db.of('notifications').map((n) => n.id).sort(), keys,
    'still one bell item per key');
  assert.deepEqual(db.of('notificationOutbox').map((n) => n.id).sort(), keys);
  for (const o of db.of('notificationOutbox')) {
    assert.equal(o.delivered, true, 'never queued for delivery again');
  }
  const read = db.of('notifications').find((n) => n.id === keys[0]);
  assert.deepEqual(read.readBy, ['someone'], 'a later run does not mark it '
    + 'unread');
  assert.equal(read.title, `Stay not marked yesterday — ${NUMBER}`);
  assert.equal(log.lines.filter((l) => l.msg === 'stay alerts').length, 5);
  assert.ok(!log.lines.some((l) => l.level === 'error'));
});

// ── 5. The catalogue ──────────────────────────────────────────────────

test('both events sit right after booking.voucher, in-app only', () => {
  const ids = EVENTS.map((e) => e.id);
  const at = ids.indexOf('booking.voucher');
  assert.deepEqual(ids.slice(at + 1, at + 3),
    ['transfer.noDriver', 'stay.unmarked']);
  for (const [id, priority] of [['transfer.noDriver', 'high'],
    ['stay.unmarked', 'normal']]) {
    const e = eventFor(id);
    assert.equal(e.id, id, `${id} is a real entry, not the fallback`);
    assert.deepEqual(e.channels, ['inApp']);
    assert.deepEqual(resolveChannels(id), ['inApp']);
    assert.deepEqual(resolveChannels(id, { matrix: { pushEnabled: true },
      user: {} }), ['inApp']);
    assert.equal(e.priority, priority);
    assert.equal(e.audience, 'department');
    assert.equal(e.group, 'Bookings');
    assert.ok(e.about.trim());
  }
});

test('the alert modules name no other event and no route of delivery',
  () => {
    for (const f of ['functions/board-alerts.js', 'functions/ops-time.js']) {
      const src = read(f);
      assert.ok(!src.includes('settings/notifications'), f);
      assert.ok(!/whatsapp/i.test(src), f);
      assert.ok(!src.includes('channels'), f);
      for (const e of EVENTS) {
        if (e.id === 'transfer.noDriver' || e.id === 'stay.unmarked') continue;
        assert.ok(!src.includes(e.id), `${f} names ${e.id}`);
      }
      const built = [...src.matchAll(/event:\s*"([^"]+)"/g)].map((m) => m[1]);
      for (const id of built) {
        assert.ok(['transfer.noDriver', 'stay.unmarked'].includes(id), id);
      }
    }
  });

// ── 6. Whatever a document holds ──────────────────────────────────────

test('nothing a booking document can hold makes a rule throw', async () => {
  // A small deterministic generator: plausible shapes mixed with junk.
  let seed = 20261208;
  const rnd = () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 2 ** 32;
  };
  const any = (list) => list[Math.floor(rnd() * list.length)];
  const junk = [undefined, null, 0, 7, NaN, '', ' ', 'x', 'N/A', true, [],
    [1], {}, { a: 1 }, '2026-12-08', '2026-02-30', '16:00', '25:00',
    '2026-12-08T11:00:00.000Z', 'not a date', '+92 300 0000000'];
  const field = () => (rnd() < 0.5 ? any(junk) : any(['Jeddah Airport',
    'LHE', 'isb', 'Makkah', 'Dubai-Abu Dhabi', 'Hotel Madina, Lahore']));
  const line = () => (rnd() < 0.1 ? any(junk) : {
    id: any(['c1', 'h1', '', null, 3]),
    kind: any(['transport', 'hotel', 'flight', '', null, 5]),
    status: any(['confirmed', 'requested', 'cancelled', 'declined', '', null,
      {}]),
    startAt: any(junk), endAt: any(junk), supplierName: any(junk),
    fields: rnd() < 0.1 ? any(junk) : {
      serviceDate: any(junk), pickupTime: any(junk), dropoffTime: any(junk),
      pickupPoint: field(), dropPoint: field(), route: field(),
      airport: field(), driverName: any(junk), driverContact: any(junk),
      hotelName: any(junk), city: any(junk),
    },
  });
  const opsFor = () => (rnd() < 0.2 ? any(junk) : {
    c1: rnd() < 0.2 ? any(junk) : { status: any(['onTheWay', 'checkedIn',
      'bogus', null, 3]), day: any(junk), history: rnd() < 0.5 ? any(junk)
      : [any(junk), { action: 'assignDriver', at: any(junk),
        driverName: any(junk) }] },
    h1: { status: 'checkedIn', day: any(junk) },
  });
  const docs = [];
  for (let i = 0; i < 3000; i++) {
    const b = rnd() < 0.05 ? any(junk) : {
      number: any(['B1', '', null, 12, undefined]),
      stage: any(['confirmed', 'onHold', '', null, {}, 'travelling']),
      dept: any(junk), customerName: any(junk), ops: opsFor(),
      components: rnd() < 0.1 ? any(junk) : [line(), line(), line()],
    };
    const now = any([NOW, MORNING, NaN, 0, Date.parse('2026-12-09T03:00:00Z')]);
    for (const a of [...ba.transferNoDriverAlerts(b, now),
      ...ba.staysUnmarkedAlerts(b, now)]) {
      assert.ok(['transfer.noDriver', 'stay.unmarked'].includes(a.event));
      for (const k of ['key', 'title', 'body', 'dept']) {
        assert.equal(typeof a[k], 'string', k);
      }
      assert.equal(a.toEmail, '');
      assert.ok(a.dept, 'never a document for every department');
    }
    for (const c of (b && Array.isArray(b.components) ? b.components : [])) {
      ba.tripNeedsDriver(b, c);
      ba.stayUnmarkedYesterday(b, c, now);
    }
    ba.liveOpsStatus(any(junk), any(junk));
    if (b && typeof b === 'object' && !Array.isArray(b)) {
      docs.push({ ...b, number: `J-${i}`, travelEndAt:
        new Date(NOW + DAY).toISOString() });
    }
  }
  const r = await ba.runTransferNoDriverSweep(fakeDb(docs.slice(0, 300)),
    { queue: async () => {}, nowMs: NOW });
  assert.equal(typeof r.scanned, 'number');
});
