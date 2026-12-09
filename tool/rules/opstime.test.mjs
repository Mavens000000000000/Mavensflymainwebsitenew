// One clock for the board and the bell.
//
// The Transport dispatch board (Dart, lib/features/admin/ops/) and the
// server's bell alerts (JS, functions/ops-time.js and board-alerts.js)
// each decide on their own which day a trip is on, which zone its hour
// is read in, and when its pick-up really happens. If the two disagree,
// the bell rings about a trip the board shows two hours later, or not at
// all. So both read the SAME cases from tool/rules/opstime.fixtures.json:
// test/ops_time_test.dart on the console side, this file on the server
// side. A case added there is asserted by both.
//
//   node tool/rules/opstime.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const ot = require('../../functions/ops-time.js');
const ba = require('../../functions/board-alerts.js');

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const fixture = JSON.parse(
  readFileSync(`${ROOT}/tool/rules/opstime.fixtures.json`, 'utf8'));

const iso = (ms) => (ms === null ? null : new Date(ms).toISOString());

/** Everything the fixture records about one trip line, computed here. */
function tripOf(line) {
  const pick = ot.voucherPickup(line);
  const z = ot.zoneOf(line.fields);
  const pickupMs = pick.clock === null
    ? null : ot.instantAt(pick.day, pick.clock, z.zone);
  const drop = ot.voucherDropoff(line, pick);
  const dropoffMs = drop === null
    ? null : ot.instantAt(drop.day, drop.clock, z.zone);
  return {
    day: pick.day,
    clock: pick.clock,
    fromText: pick.fromText,
    zone: z.zone,
    zoneSource: z.source,
    pickupAt: iso(pickupMs),
    dropoffAt: iso(dropoffMs),
    dropoffText: drop === null ? null : drop.text,
    // The board's day for a trip: the Saudi date of its pick-up moment,
    // else its voucher day (design 3.1.7).
    boardDay: pickupMs === null ? pick.day : ot.civilDateOf(pickupMs, 3),
  };
}

test('the fixture holds every kind of case', () => {
  for (const k of ['tokens', 'zone', 'today', 'trip', 'needsDriver', 'stay',
    'unmarked']) {
    assert.ok(fixture[k], `${k} is missing`);
  }
  for (const k of ['zone', 'today', 'trip', 'needsDriver', 'stay',
    'unmarked']) {
    assert.ok(fixture[k].length > 0, `${k} is empty`);
  }
});

test('the place tables are the fixture\'s, both ways', () => {
  // Same words, same codes, same order: a word added to one side only
  // would put a trip in one zone on the board and another in the bell.
  for (const zone of ['PK', 'AE', 'SA']) {
    assert.deepEqual(ot.ZONE_WORDS[zone], fixture.tokens[zone].words,
      `${zone} words`);
    assert.deepEqual(ot.ZONE_CODES[zone], fixture.tokens[zone].codes,
      `${zone} codes`);
  }
  assert.deepEqual(Object.keys(ot.ZONE_WORDS).sort(),
    Object.keys(fixture.tokens).sort());
  assert.deepEqual(Object.keys(ot.ZONE_CODES).sort(),
    Object.keys(fixture.tokens).sort());
  assert.equal(ot.ZONE_WORDS.PK.length, 60, 'sixty Pakistani place words');
  assert.equal(ot.ZONE_CODES.PK.length, 21, 'twenty-one Pakistani codes');
  for (const zone of ['PK', 'AE', 'SA']) {
    for (const w of ot.ZONE_WORDS[zone]) {
      assert.equal(w, w.toLowerCase(), `${w} is lower case`);
    }
    for (const c of ot.ZONE_CODES[zone]) {
      assert.match(c, /^[A-Z]{3}$/, `${c} is three capitals`);
    }
  }
});

test('the zone of every fixture place', () => {
  for (const c of fixture.zone) {
    const z = ot.zoneOf(c.fields);
    assert.deepEqual(z, { zone: c.zone, source: c.source }, c.name);
  }
});

test('today on both boards, across both midnights', () => {
  for (const c of fixture.today) {
    const ms = Date.parse(c.now);
    assert.equal(ot.civilDateOf(ms, 3), c.saudi, `${c.now} in Saudi Arabia`);
    assert.equal(ot.civilDateOf(ms, 5), c.pakistan, `${c.now} in Pakistan`);
  }
});

test('every trip: its day, clock, zone, moments and board day', () => {
  for (const c of fixture.trip) {
    const got = tripOf(c.line);
    for (const k of ['day', 'clock', 'fromText', 'zone', 'zoneSource',
      'pickupAt', 'dropoffAt', 'dropoffText', 'boardDay']) {
      assert.equal(got[k], c[k], `${c.name}: ${k}`);
    }
  }
});

test('a pick-up just after Pakistan or UAE midnight is on the previous '
  + 'Saudi day', () => {
  // The C10 cases, named so a change to the board-day rule reads as one.
  const after = fixture.trip.filter((c) => c.boardDay && c.day &&
    c.boardDay !== c.day);
  assert.deepEqual(after.map((c) => c.zone).sort(), ['AE', 'PK']);
  for (const c of after) {
    assert.equal(ot.addDays(c.boardDay, 1), c.day, c.name);
  }
});

test('needsDriver: the bell\'s rule on every fixture case', () => {
  for (const c of fixture.needsDriver) {
    const b = { ...c.booking, components: [c.line] };
    assert.equal(ba.tripNeedsDriver(b, c.line), c.expected, c.name);
  }
});

test('every stay: its check-in and check-out days', () => {
  for (const c of fixture.stay) {
    assert.deepEqual(ot.stayDays(c.line),
      { checkIn: c.checkIn, checkOut: c.checkOut }, c.name);
  }
});

test('unmarked: the morning rule on every fixture case', () => {
  for (const c of fixture.unmarked) {
    const b = { ...c.booking, components: [c.line] };
    assert.equal(ba.stayUnmarkedYesterday(b, c.line, Date.parse(c.now)),
      c.expected, c.name);
  }
});

test('a day is a real calendar date or nothing', () => {
  assert.deepEqual(ot.parseDay('2026-12-08'), { y: 2026, m: 12, d: 8 });
  assert.deepEqual(ot.parseDay('2028-02-29'), { y: 2028, m: 2, d: 29 });
  for (const bad of ['2026-02-30', '2026-1-5', '2026-13-01', 'tomorrow', '',
    ' 2026-12-08', '2026-12-08T00:00:00Z', null, undefined, 20261208]) {
    assert.equal(ot.parseDay(bad), null, String(bad));
  }
});

test('days and moments across months, years and zones', () => {
  assert.equal(ot.addDays('2026-12-31', 1), '2027-01-01');
  assert.equal(ot.addDays('2026-03-01', -1), '2026-02-28');
  assert.equal(ot.addDays('2028-03-01', -1), '2028-02-29');
  assert.equal(ot.addDays('nonsense', 1), '');
  assert.equal(new Date(ot.startUtcOf('2026-12-08', 5)).toISOString(),
    '2026-12-07T19:00:00.000Z');
  assert.equal(new Date(ot.startUtcOf('2026-12-08', 3)).toISOString(),
    '2026-12-07T21:00:00.000Z');
  assert.equal(new Date(ot.instantAt('2026-12-08', '16:00', 'SA'))
    .toISOString(), '2026-12-08T13:00:00.000Z');
  assert.equal(new Date(ot.instantAt('2026-12-09', '00:30', 'AE'))
    .toISOString(), '2026-12-08T20:30:00.000Z');
  assert.ok(Number.isNaN(ot.instantAt('2026-12-08', '4pm', 'SA')));
  assert.ok(Number.isNaN(ot.instantAt('2026-12-08', '16:00', 'XX')));
  assert.equal(ot.clockOf(Date.parse('2026-12-08T09:30:00Z'), 5), '14:30');
  assert.equal(ot.civilDateOf(Date.parse('2026-12-08T19:00:00Z'), 5),
    '2026-12-09');
});

test('each zone\'s date turns at its own midnight: Lahore 19:00Z, Dubai '
  + '20:00Z, Makkah 21:00Z', () => {
  const MIN = 60000;
  for (const [zone, offset, midnight] of [
    ['PK', 5, '2026-12-08T19:00:00.000Z'],
    ['AE', 4, '2026-12-08T20:00:00.000Z'],
    ['SA', 3, '2026-12-08T21:00:00.000Z'],
  ]) {
    const ms = Date.parse(midnight);
    assert.equal(ot.ZONE_OFFSET[zone], offset, zone);
    assert.equal(ot.civilDateOf(ms - MIN, offset), '2026-12-08',
      `${zone}: a minute before`);
    assert.equal(ot.clockOf(ms - MIN, offset), '23:59', zone);
    assert.equal(ot.civilDateOf(ms, offset), '2026-12-09', `${zone}: midnight`);
    assert.equal(ot.clockOf(ms, offset), '00:00', zone);
    assert.equal(new Date(ot.startUtcOf('2026-12-09', offset)).toISOString(),
      midnight, zone);
    assert.equal(new Date(ot.instantAt('2026-12-09', '00:00', zone))
      .toISOString(), midnight, zone);
  }
  // Between the three midnights the zones disagree on the date.
  const between = Date.parse('2026-12-08T19:30:00.000Z');
  assert.deepEqual([5, 4, 3].map((o) => ot.civilDateOf(between, o)),
    ['2026-12-09', '2026-12-08', '2026-12-08']);
  const later = Date.parse('2026-12-08T20:30:00.000Z');
  assert.deepEqual([5, 4, 3].map((o) => ot.civilDateOf(later, o)),
    ['2026-12-09', '2026-12-09', '2026-12-08']);
});

test('a driver phone is seven digits or more', () => {
  for (const [s, want] of [['N/A', false], ['-', false], ['300-000', false],
    ['3000000', true], ['+92 300 0000000', true], ['', false], [null, false],
    [undefined, false], [3001234567, true]]) {
    assert.equal(ot.hasDriverPhone(s), want, String(s));
  }
  assert.equal(ot.phoneDigits('+92 (300) 000-0000'), '923000000000');
});

test('the short date reads like the board\'s', () => {
  assert.equal(ot.shortDate('2026-12-07'), 'Mon 7 Dec');
  assert.equal(ot.shortDate('2026-12-31'), 'Thu 31 Dec');
  assert.equal(ot.shortDate('2027-01-01'), 'Fri 1 Jan');
  assert.equal(ot.shortDate('2026-09-07'), 'Mon 7 Sep');
  assert.equal(ot.shortDate('nonsense'), '');
});

test('the module is pure: no require, and the fixture is never read',
  () => {
    // The server image copies functions/*.js only, so reading the
    // fixture at run time would work here and fail in production.
    const src = readFileSync(`${ROOT}/functions/ops-time.js`, 'utf8');
    assert.ok(!/require\(/.test(src), 'ops-time.js requires something');
    assert.ok(!/fixtures/.test(src.replace(/^\s*\*.*$/gm, '')),
      'ops-time.js reads the fixture');
  });
