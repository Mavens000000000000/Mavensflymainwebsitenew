// The transfers of an invoice on Transport dispatch (functions/
// invoice-transfers.js), the same work as the hotel stays by the same
// engine (functions/invoice-stays.js, hotelstays.test.mjs).
//
// 1. Which transfers an invoice tells of, on the lines the console's own
//    builders write (transfers.fixtures.json; test/transfer_lines_fixture_
//    test.dart makes the same lines in Dart).
// 2. What stands on the booking after a save: the day, the hour, the way,
//    the vehicle and who travels, each transfer once, and never a price.
// 3. What a change of the invoice does to it, and what it leaves alone
//    once a driver is on it.
// 4. The travel box, a booking the staff made, and older bookings.
//
// Made-up data only.
import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { hotelWorld, invoice, hotelLine, visaLine, tripLine, driving, ride,
  standing, day } from './hotel-world.mjs';

const require = createRequire(import.meta.url);
const ib = require('../../functions/invoice-booking.js');
const hs = require('../../functions/invoice-stays.js');
const it = () => require('../../functions/invoice-transfers.js');
const cases = JSON.parse(readFileSync(
  new URL('./transfers.fixtures.json', import.meta.url), 'utf8'));
const caseOf = (name) => cases.find((c) => c.name === name);

const N = 'MF-INV-261221-0001'; const B = 'MF-BKG-261221-0001';
const AT = new Date('2026-12-22T06:00:00.000Z');
const clone = (v) => JSON.parse(JSON.stringify(v));

/** One invoice in a world of its own: saved, changed, cancelled. */
function desk(items, more = {}, booking = null) {
  const w = hotelWorld({ invoices: { i1: invoice(N, items, more) } });
  if (booking) w.put(`confirmedBookings/${booking.number}`, booking);
  const at = booking ? booking.number : B; let turn = 0;
  const sync = async (o = {}) => {
    turn += 1;
    const now = new Date(AT.getTime() + turn * 60000);
    return hs.syncInvoiceStays(w.db, { id: 'i1', now, by: 'sales', ...o });
  };
  const d = {
    w, sync,
    get b() { return w.at(`confirmedBookings/${at}`); },
    get trips() { return driving(d.b); },
    get rides() { return d.trips.map(ride); },
    link: (id) => ((d.b.invoiceTransfers || {})[id] || {}),
    trip: (id) => d.b.components.find((c) => c.id === id),
    async save(next, o = {}) {
      w.put('invoices/i1', { ...w.at('invoices/i1'), items: clone(next), ...o });
      return sync();
    },
    /** The desk's own change of one service, as the console saves it. */
    async edit(id, fn) {
      const b = clone(d.b); fn(b.components.find((c) => c.id === id), b);
      w.put(`confirmedBookings/${at}`, { ...b, updatedAt: '2026-12-23T00:00:00.000Z' });
    },
    /** A driver put on a transfer by the board. */
    assign: (id) => d.edit(id, (c, b) => {
      c.fields = { ...c.fields, driverName: 'Usman Sample', driverContact: '+966 50 0000000' };
      b.ops = { ...(b.ops || {}), [id]: { day: c.fields.serviceDate || '', statusAt: 'x',
        history: [{ action: 'assignDriver', driverName: 'Usman Sample' }] } };
    }),
    get story() { return w.timeline(at).map((e) => [e.what, e.detail]); },
  };
  return d;
}

// ── 1. Reading an invoice ──────────────────────────────────────────────

const facts = (s) => Object.fromEntries(Object.entries(s)
  .filter(([k, v]) => v && !['title', 'lost', 'named'].includes(k)).sort());

test('every line the console and the Posting Center write is read, word for word', () => {
  for (const c of cases) {
    const got = it().transfersOfInvoice({ dept: c.dept || 'umrah', items: c.items, travel: c.travel })
      .map(({ from, at, s }) => facts({ from, at: String(at), ...s }));
    assert.deepEqual(got, c.transfers.map((t) => facts({ ...t, at: String(t.at) })), c.name);
  }
});

test('the words of a line: what they say, and nothing they do not', () => {
  for (const c of cases) {
    c.items.forEach((item, i) => {
      if (c.words[i]) assert.deepEqual(facts(it().wordsOf(item.title)), facts(c.words[i]), item.title);
    });
  }
});

test('the line of these rigs is the line the invoice editor writes', () => {
  assert.deepEqual(tripLine({ names: ['Adeel Sample · Passport ZZ0000001 · Male', 'Sana Sample'] }),
    caseOf('invoice editor, everything filled in').items[0]);
  assert.deepEqual(tripLine({ route: 'Makkah › Madinah', day: '2027-01-15', persons: 12, vehicles: 2, unit: 38000 }),
    caseOf('invoice editor, two vehicles').items[0]);
  assert.deepEqual(tripLine({ route: 'Madinah › Madinah Airport', vehicle: 'GMC', day: '', persons: 0, unit: 15000 }),
    caseOf('invoice editor, no date').items[0]);
});

test('an hour as people type it, and as Excel hands it over', () => {
  for (const [typed, clock] of [['14:30', '14:30'], ['2:30 PM', '14:30'], ['2.30 pm', '14:30'], ['1430', '14:30'],
    ['14:30:00', '14:30'], ['0.6041666667', '14:30'], ['12:05 am', '00:05'], ['12 pm', '12:00'], ['7', '7'],
    ['after Zuhr', 'after Zuhr'], ['25:10', '25:10'], ['', '']]) {
    assert.equal(it().clockOf(typed), clock, typed);
  }
});

test('one way is one way however it is typed, and the way back is another', () => {
  const same = (a, b) => it().sameWay({ route: a }, { route: b });
  for (const [a, b] of [['Jeddah Airport › Makkah hotel', 'JED - Makkah'], ['Jeddah to Makkah', 'Jeddah Airport › Makkah'],
    ['Makkah › Madinah', 'Mecca to Medina'], ['Airport transfer', 'Airport']]) assert.ok(same(a, b), `${a} = ${b}`);
  for (const [a, b] of [['Makkah › Madinah', 'Madinah › Makkah'], ['Jeddah › Makkah', 'Jeddah › Madinah'],
    ['Jeddah › Makkah › Madinah', 'Jeddah › Makkah'], ['', 'Jeddah › Makkah']]) assert.ok(!same(a, b), `${a} ≠ ${b}`);
  assert.ok(it().sameWay({ route: '', pickupPoint: 'Jeddah Airport', dropPoint: 'Makkah' }, { route: 'JED › Makkah' }));
});

test('lines that sell something else are no transfer', () => {
  const none = (title, details = []) => assert.equal(it().transferOfItem({ title,
    details: details.map(([l, v]) => ({ l, v })) }), null, title);
  none('Bank transfer charges'); none('Iqama transfer'); none('Umrah package with transport');
  none('Hotel · Sample Towers, Makkah'); none('Visa · Umrah · Saudi Arabia', [['Visa type', 'Umrah']]);
  none('Air Ticket · LHE › JED', [['Route', 'LHE › JED'], ['Departure', '10 Jan 2027']]);
  none('Transport · ADEEL SAMPLE · Passport ZZ0000001');
});

// ── 2. On the booking ──────────────────────────────────────────────────

test('whatever way it was entered, the booking holds each transfer once, with its facts and no price', async () => {
  for (const c of cases) {
    const d = desk(c.items, { dept: c.dept || 'umrah', ...(c.travel ? { travel: c.travel } : {}) });
    await d.sync();
    const want = c.transfers.map((t) => (t.bare ? {} : t));
    const got = d.trips.filter((t) => !d.link(t.id).twin);
    assert.equal(got.length, want.length, `${c.name}: one service for each`);
    want.forEach((t, i) => {
      const f = got[i].fields;
      for (const k of ['route', 'pickupPoint', 'dropPoint', 'vehicle', 'travellers', 'flightNo', 'pax']) {
        assert.equal(f[k] || '', t[k] || '', `${c.name}: ${k}`);
      }
      assert.deepEqual([f.serviceDate || '', f.pickupTime || ''], [t.day || '', t.time || ''], `${c.name}: day and hour`);
      assert.equal(day(got[i].startAt), t.day || '', `${c.name}: the day the range is asked with`);
      assert.equal(got[i].supplierRef, t.ref || '', c.name);
      assert.equal(got[i].pax, Number(t.pax) || 0, `${c.name}: vehicles are no passengers`);
    });
    const last = want.map((t) => t.day || '').sort().pop();
    if (last) assert.equal(day(d.b.travelEndAt), last, `${c.name}: the board finds the booking by its last day`);
    const said = JSON.stringify([d.trips.map((t) => ({ ...t, sellPkr: 0, fields: { ...t.fields, title: '' } })), d.b.invoiceTransfers || {}]
      .map((x) => JSON.parse(JSON.stringify(x, (k, v) => (k === 'sell' ? undefined : v)))));
    assert.ok(!/SAR|PKR|Rs|ZZ0000001/.test(said), `${c.name}: no price and no passport beside the facts`);
  }
});

test('the hour stands on the clock of the voucher', async () => {
  const d = desk(caseOf('Posting Center, an imported sheet').items);
  await d.sync();
  assert.deepEqual(d.rides, [{ way: 'Jeddah Airport › Sample Towers, Makkah', car: 'HiAce', day: '2027-01-10',
    time: '14:30', people: '6', names: 'Adeel Sample' }]);
  assert.equal(d.trips[0].startAt, '2027-01-10T09:30:00.000Z', '14:30 on a Lahore desk');
  assert.equal(d.trips[0].kind, 'transport', 'a posted row does not begin with the word Transport');
});

test('hotels, a visa and transfers of one invoice: each on its board, the same save again changes nothing', async () => {
  const d = desk([hotelLine({ guests: ['Adeel Sample'] }), tripLine(), visaLine(), tripLine({ route: 'Makkah › Madinah', day: '2027-01-15' })]);
  await d.sync();
  assert.deepEqual([standing(d.b).length, d.rides.map((r) => r.day)], [1, ['2027-01-10', '2027-01-15']]);
  assert.deepEqual([Object.keys(d.b.invoiceStays).sort(), Object.keys(d.b.invoiceTransfers).sort()], [['header', 'inv1'], ['inv2', 'inv4']]);
  assert.deepEqual(d.story, [['Booking created', `From invoice ${N}`]]);
  const was = d.w.text('confirmedBookings'); await d.sync();
  assert.equal(d.w.text('confirmedBookings'), was);
});

test('an invoice without a transfer writes nothing about transfers', async () => {
  const d = desk([hotelLine(), visaLine()]);
  await d.sync();
  assert.equal('invoiceTransfers' in d.b, false);
});

// ── 3. The invoice changes ─────────────────────────────────────────────

test('a changed day, way, vehicle and number of people follow, with one line in the history', async () => {
  const d = desk([tripLine(), visaLine()]);
  await d.sync();
  await d.save([tripLine({ route: 'Jeddah Airport › Madinah hotel', vehicle: 'Coaster', day: '2027-01-12', persons: 14 }), visaLine()]);
  assert.deepEqual(d.rides, [{ way: 'Jeddah Airport › Madinah hotel', car: 'Coaster', day: '2027-01-12', time: '', people: '14', names: '' }]);
  assert.deepEqual([d.trips[0].id, day(d.b.travelEndAt)], ['inv1', '2027-01-12']);
  assert.deepEqual(d.story[1], [`Transfer changed from invoice ${N}`,
    'Route Jeddah Airport › Makkah hotel › Jeddah Airport › Madinah hotel · Vehicle HiAce › Coaster · ' +
    'Day 10 Jan 2027 › 12 Jan 2027 · Passengers 6 › 14']);
  assert.deepEqual(d.w.timeline(B)[1].componentIds, ['inv1']);
});

test('what the desk typed stands: the hour, a pick-up point, another vehicle; the invoice’s other word is only said', async () => {
  const d = desk([tripLine()]);
  await d.sync();
  await d.edit('inv1', (c) => { c.fields = { ...c.fields, pickupTime: '14:30', pickupPoint: 'Terminal 1', vehicle: 'GMC' };
    c.startAt = '2027-01-10T09:30:00.000Z'; });
  await d.save([tripLine({ vehicle: 'Coaster', day: '2027-01-11' })]);
  const c = d.trip('inv1');
  assert.deepEqual([c.fields.vehicle, c.fields.pickupTime, c.fields.pickupPoint], ['GMC', '14:30', 'Terminal 1']);
  assert.deepEqual([c.fields.serviceDate, c.startAt], ['2027-01-11', '2027-01-11T09:30:00.000Z'], 'the day follows, with its hour');
  assert.deepEqual(d.link('inv1').says, { vehicle: 'Coaster' });
  await d.save([tripLine({ vehicle: 'GMC', day: '2027-01-11' })]);
  assert.equal(d.link('inv1').says, undefined);
});

test('a day the desk entered stays when the invoice has none', async () => {
  const d = desk([tripLine({ day: '' })]);
  await d.sync();
  assert.equal(d.trips[0].startAt, undefined);
  await d.edit('inv1', (c) => { c.fields = { ...c.fields, serviceDate: '2027-01-20', pickupTime: '09:00' }; c.startAt = '2027-01-20T04:00:00.000Z'; });
  await d.save([tripLine({ day: '', persons: 8 })]);
  assert.deepEqual(d.rides.map((r) => [r.day, r.time, r.people]), [['2027-01-20', '09:00', '8']]);
});

test('a transfer with a driver is not moved: the board is told what the invoice says now', async () => {
  for (const how of ['the board', 'the booking form']) {
    const d = desk([tripLine()]);
    await d.sync();
    if (how === 'the board') await d.assign('inv1');
    else await d.edit('inv1', (c) => { c.fields = { ...c.fields, driverContact: '+966 50 0000000' }; });
    await d.save([tripLine({ day: '2027-01-12', persons: 8 })]);
    assert.deepEqual(d.rides.map((r) => [r.day, r.people]), [['2027-01-10', '8']], how);
    assert.deepEqual(d.link('inv1').says, { day: '2027-01-12' }, how);
    assert.deepEqual(d.story[1], [`Invoice ${N} says something else`, 'Day 12 Jan 2027'], how);
  }
});

test('a line taken off, the invoice cancelled, deleted and put back', async () => {
  const [a, b] = [tripLine(), tripLine({ route: 'Makkah › Madinah', day: '2027-01-15' })];
  const d = desk([a, b]);
  await d.sync();
  await d.save([a]);
  assert.deepEqual([d.trips.map((c) => c.id), d.trip('inv2').status, d.link('inv2').gone], [['inv1'], 'cancelled', 'removed']);
  assert.deepEqual(d.story[1], [`Transfer cancelled: taken off invoice ${N}`, '']);
  await d.save([a, b]);
  assert.deepEqual(d.trips.map((c) => c.id), ['inv1', 'inv2'], 'the same service again');
  await d.save([a, b], { status: 'cancelled' });
  assert.deepEqual([d.trips.length, d.link('inv1').gone, d.link('inv1').by], [0, 'cancelled', 'sync']);
  await d.save([a, b], { status: 'unpaid' });
  assert.deepEqual(d.trips.map((c) => [c.id, c.status]), [['inv1', 'draft'], ['inv2', 'draft']]);
  d.w.drop('invoices/i1');
  await d.sync({ id: '', number: N, deleted: true });
  assert.deepEqual([d.trips.length, d.link('inv1').gone], [0, 'deleted']);
});

test('a cancelled sale with a driver on the way is not cancelled in silence: it stands, and says so', async () => {
  const d = desk([tripLine(), tripLine({ route: 'Makkah › Madinah', day: '2027-01-15' })]);
  await d.sync(); await d.assign('inv1');
  await d.save(d.w.at('invoices/i1').items, { status: 'cancelled' });
  assert.deepEqual(d.trips.map((c) => c.id), ['inv1']);
  assert.deepEqual([d.link('inv1').gone, d.link('inv1').kept, d.link('inv2').by], ['cancelled', 'desk', 'sync']);
});

test('lines in another order, one entered before the others, the facts lost: every transfer keeps its service', async () => {
  const lines = [tripLine(), tripLine({ route: 'Makkah › Madinah', day: '2027-01-15' }), tripLine({ route: 'Madinah › Jeddah Airport', day: '2027-01-20' })];
  const d = desk(lines);
  await d.sync(); await d.assign('inv2');
  const by = () => Object.fromEntries(d.trips.map((c) => [c.id, c.fields.serviceDate]));
  const was = by();
  await d.save([lines[2], lines[0], lines[1]]); assert.deepEqual(by(), was);
  await d.save([visaLine(), ...lines.map(({ title, qty, unitPkr }) => ({ title, qty, unitPkr }))]); assert.deepEqual(by(), was);
  await d.save([lines[2], lines[1]]);
  assert.deepEqual(by(), { inv2: '2027-01-15', inv3: '2027-01-20' });
  assert.equal(d.trip('inv2').fields.driverName, 'Usman Sample', 'the driver stays with his transfer');
});

test('two vehicles, then three; people are never counted by vehicles', async () => {
  const d = desk([tripLine({ vehicles: 2, persons: 0 })]);
  await d.sync();
  assert.deepEqual([d.rides[0].car, d.rides[0].people, d.trips[0].pax], ['HiAce × 2', '', 0]);
  await d.save([tripLine({ vehicles: 3, persons: 0 })]);
  assert.deepEqual([d.rides[0].car, d.rides[0].people, d.trips[0].pax], ['HiAce × 3', '', 0]);
});

test('a line that becomes a hotel, or a transfer: the old service ends, the new one has its own id', async () => {
  const d = desk([tripLine(), visaLine()]);
  await d.sync();
  await d.save([hotelLine(), visaLine()]);
  assert.deepEqual([d.trips.length, standing(d.b).map((c) => c.id), d.trip('inv1').status], [0, ['inv3'], 'cancelled']);
  await d.save([tripLine(), visaLine()]);
  assert.deepEqual([d.trips.map((c) => c.id), standing(d.b).length], [['inv1'], 0], 'and back: the same transfer');
});

// ── 4. The travel box, the staff's booking, older bookings ─────────────

const row = (route, date, vehicle = 'HiAce') => ({ route, vehicle, date });

test('the transfers of the travel box keep their driver when a row above them goes', async () => {
  const pack = caseOf('an Umrah package names no transfer').items;
  const rows = [row('Jeddah Airport › Makkah', '2027-01-10'), row('Makkah › Madinah', '2027-01-15'), row('Madinah › Madinah Airport', '')];
  const d = desk(pack, { travel: { transport: rows } });
  await ib.syncInvoiceTravel(d.w.db, 'i1', AT, 'sales');
  assert.deepEqual(d.trips.map((c) => [c.id, ride(c).day]), [['trvT1', '2027-01-10'], ['trvT2', '2027-01-15'], ['trvT3', '']]);
  await d.assign('trvT2');
  d.w.put('invoices/i1', { ...d.w.at('invoices/i1'), travel: { transport: rows.slice(1) } });
  await ib.syncInvoiceTravel(d.w.db, 'i1', AT, 'sales');
  assert.deepEqual(d.trips.map((c) => [c.id, ride(c).way, c.fields.driverName || '']),
    [['trvT2', 'Makkah › Madinah', 'Usman Sample'], ['trvT3', 'Madinah › Madinah Airport', '']]);
  assert.equal(d.trip('trvT1').status, 'cancelled');
});

test('the box of an older booking, whose transfers have no link yet: the same services', async () => {
  const pack = caseOf('an Umrah package names no transfer').items;
  const travel = { transport: [row('Jeddah Airport › Makkah', '2027-01-10'), row('Makkah › Madinah', '')] };
  const d = desk(pack, { travel });
  await d.sync();
  const old = clone(d.b); delete old.invoiceTransfers; delete old.travelEndAt;
  old.components = [old.components[0], ...ib.travelComponents(d.w.at('invoices/i1')).filter((c) => c.kind === 'transport')];
  d.w.put(`confirmedBookings/${B}`, old);
  await d.sync();
  assert.deepEqual(d.trips.map((c) => [c.id, ride(c).day]), [['trvT1', '2027-01-10'], ['trvT2', '']]);
  assert.equal(day(d.b.travelEndAt), '2027-01-10');
});

test('"Transport" and a price beside the rows of the box: the rows are the transfers, the line is told by them', async () => {
  const rows = [row('Jeddah Airport › Makkah', '2027-01-10'), row('Makkah › Madinah', '2027-01-15')];
  const line = { title: 'Transport', qty: 1, unitPkr: 60000 };
  const d = desk([line], { travel: { transport: rows } });
  await d.sync();
  const shown = () => d.trips.filter((c) => !d.link(c.id).twin).map((c) => [c.id, ride(c).day]);
  assert.deepEqual([shown(), d.link('inv1').twin], [[['trvT1', '2027-01-10'], ['trvT2', '2027-01-15']], 'trvT1']);
  const was = d.w.text('confirmedBookings'); await d.sync();
  assert.equal(d.w.text('confirmedBookings'), was);
  await d.save([line], { travel: null });
  assert.deepEqual(shown(), [['inv1', '']], 'the box is empty again: the line speaks for itself');
  // One line and one row are one transfer, on the line's own service.
  const e = desk([line], { travel: { transport: rows.slice(0, 1) } });
  await e.sync();
  assert.deepEqual(e.trips.map((c) => [c.id, ride(c).way, ride(c).day]), [['inv1', 'Jeddah Airport › Makkah', '2027-01-10']]);
});

/** A transfer the staff made in the booking form. */
const own = (id, o = {}) => ({ id, kind: 'transport', status: 'confirmed', supplierName: 'Sample Transport Co',
  supplierRef: o.ref || '', pax: 0, deadlines: [], ...(o.day ? { startAt: new Date(`${o.day}T${o.time || '00:00'}:00+05:00`).toISOString() } : {}),
  fields: { route: o.route || 'JED - Makkah', vehicle: o.vehicle || 'HiAce', ...(o.day ? { serviceDate: o.day } : {}),
    ...(o.time ? { pickupTime: o.time } : {}), pax: '6' } });
const booking = (...components) => ({ number: 'MF-BKG-1', stage: 'confirmed', customerName: 'Sample Agency', invoiceNumber: N,
  tasks: [], components, createdAt: '2026-12-20T06:00:00.000Z', updatedAt: '2026-12-20T07:00:00.000Z' });

test('a booking of the staff and its invoice are one transfer, in whatever words the line was typed', async () => {
  const staff = own('c1', { day: '2027-01-10', time: '14:30', ref: 'TR-55' });
  for (const [name, line] of Object.entries({
    'raised from it': caseOf('raised from a staff booking').items[0],
    'its facts lost': { title: caseOf('raised from a staff booking').items[0].title, qty: 1, unitPkr: 22000 },
    'entered in the form': tripLine(), 'without its day': tripLine({ day: '' }),
    'another name for the way, the same day': tripLine({ route: 'Airport pick-up' }),
    'typed by hand': { title: 'Transport Jeddah to Makkah', qty: 1, unitPkr: 22000 },
    'only the word': { title: 'Transport', qty: 1, unitPkr: 22000 } })) {
    const d = desk([line, visaLine()], { bookingNumber: 'MF-BKG-1' }, booking(staff));
    await d.sync();
    assert.deepEqual(d.trips.map((c) => [c.id, ride(c).day, ride(c).time, ride(c).way]),
      [['c1', '2027-01-10', '14:30', 'JED - Makkah']], name);
  }
});

test('a transfer the invoice sells and the staff booking has not is added; another day is another transfer', async () => {
  const d = desk([tripLine(), tripLine({ route: 'Makkah › Madinah', day: '' }), tripLine({ day: '2027-01-14' })],
    { bookingNumber: 'MF-BKG-1' }, booking(own('c1', { day: '2027-01-10' })));
  await d.sync();
  assert.deepEqual(d.trips.map((c) => [c.id, ride(c).way, ride(c).day]), [['c1', 'JED - Makkah', '2027-01-10'],
    ['inv2', 'Makkah › Madinah', ''], ['inv3', 'Jeddah Airport › Makkah hotel', '2027-01-14']]);
  await d.save([tripLine()]);
  assert.deepEqual(d.trips.map((c) => c.id), ['c1'], 'and leaves with its line; what the staff made stays');
});

test('an older copy, saved with a sentence and a quantity, gets its facts and keeps its mark', async () => {
  const d = desk([tripLine({ vehicles: 2, persons: 12 }), { ...caseOf('Posting Center, an imported sheet').items[0] }]);
  const inv = d.w.at('invoices/i1');
  const old = ib.bookingOf(inv, '2026-12-21T06:00:00.000Z');
  old.components = old.components.map((c, i) => ({ ...c, kind: i ? 'other' : 'transport', pax: i ? 1 : 2 }));
  old.ops = { inv1: { day: '2027-01-10', status: 'onTheWay', statusAt: 'x' } };
  d.w.put(`confirmedBookings/${B}`, old);
  await d.sync();
  assert.deepEqual(d.trips.map((c) => [c.id, ride(c).car, ride(c).day, c.pax]),
    [['inv1', 'HiAce × 2', '2027-01-10', 12], ['inv2', 'HiAce', '2027-01-10', 6]]);
  assert.equal(d.b.ops.inv1.status, 'onTheWay');
});

test('the daily check brings the transfers of a booking the hotel release has linked in step', async () => {
  const d = desk([hotelLine(), tripLine()]);
  await d.sync();
  // As the hotel release left it: the stay has its link, the transfer a sentence.
  const b = clone(d.b); delete b.invoiceTransfers;
  Object.assign(b.components[1], { pax: 1, fields: { title: b.components[1].fields.title } }); delete b.components[1].startAt;
  d.w.put(`confirmedBookings/${B}`, b);
  await ib.runInvoiceBookingSweep(d.w.db, { now: AT });
  assert.deepEqual(d.rides.map((r) => [r.way, r.day]), [['Jeddah Airport › Makkah hotel', '2027-01-10']]);
  const was = d.w.text('confirmedBookings');
  await ib.runInvoiceBookingSweep(d.w.db, { now: new Date(AT.getTime() + 86400000) });
  assert.equal(d.w.text('confirmedBookings'), was);
});

test('a bill that stands for a transfer keeps it, a posted row names its company', async () => {
  const line = { ...caseOf('Posting Center, an imported sheet').items[0], postingRowId: 'r1' };
  const d = desk([line]);
  d.w.put('postingRows/r1', { posting: { invoice: N }, cost: { vendorName: 'Sample Transport Co' } });
  await d.sync();
  assert.equal(d.trips[0].supplierName, 'Sample Transport Co');
  d.w.put('finTxns/t1', { voucher: 'bill', refNo: `${N}-COST-1`, voided: false,
    description: `Cost of invoice ${N} — Line 1: ${line.title} — Sample Transport Co — PKR 15,000` });
  await d.save([visaLine()]);
  assert.deepEqual([d.trips.map((c) => c.id), d.link('inv1').kept], [['inv1'], 'bill']);
});

test('a task counted from the pick-up moves with its day', async () => {
  const d = desk([tripLine()]);
  await d.sync();
  await d.edit('inv1', (c, b) => { b.tasks = [{ code: 'inv1.driver', componentId: 'inv1', anchor: 'serviceStart', offsetHours: -24,
    dueAt: '2027-01-08T19:00:00.000Z', state: 'pending' }]; });
  await d.save([tripLine({ day: '2027-01-12' })]);
  assert.equal(d.b.tasks[0].dueAt, '2027-01-10T19:00:00.000Z');
});

test('the words of the history name a transfer as a transfer', async () => {
  const d = desk([hotelLine(), tripLine()]);
  await d.sync();
  await d.save([hotelLine({ to: '2027-01-16' }), tripLine({ day: '2027-01-11' })]);
  assert.deepEqual(d.story[1], [`Stays and transfers updated from invoice ${N}`,
    `Sample Towers: changed from invoice ${N} (Check-out 15 Jan 2027 › 16 Jan 2027); ` +
    `Jeddah Airport › Makkah hotel: changed from invoice ${N} (Day 10 Jan 2027 › 11 Jan 2027)`]);
  });

// ── 5. The one-time repair of older bookings ───────────────────────────

test('the CEO’s repair: an older booking’s sentences become transfers, and a second check finds nothing', async () => {
  const { planOldStays, repairStays } = require('../../functions/stay-repair.js');
  const now = new Date('2027-01-05T07:00:00.000Z');
  const sale = (n, items, more = {}) => invoice(`MF-INV-261210-000${n}`, items, { customerName: `Sample Agency ${n}`, ...more });
  const sales = { i1: sale(1, [tripLine(), hotelLine()]), i2: sale(2, caseOf('Posting Center, an imported sheet').items),
    i3: sale(3, [tripLine({ day: '' })]), i4: sale(4, [tripLine()], { status: 'cancelled' }), i5: sale(5, [tripLine({ day: '2026-11-02' })]),
    // A sheet row without its day: saved as "other", so no list showed it.
    i7: sale(7, caseOf('Posting Center, an imported sheet').items.map((i) => ({ ...i,
      details: i.details.filter((d) => d.l !== 'Date') }))),
    i6: sale(6, [tripLine({ day: '2027-01-20' })]) };
  const w = hotelWorld({ invoices: sales });
  // Until now a booking held the words of each line and its quantity.
  for (const inv of Object.values(sales).filter((x) => /[1-47]$/.test(x.number))) {
    const b = ib.bookingOf({ ...inv, status: 'unpaid' }, inv.createdAt);
    b.components = b.components.map((c) => ({ ...c, kind: /^Transport/.test(c.fields.title) ? 'transport' : /^Hotel/.test(c.fields.title) ? 'hotel' : 'other', pax: 1 }));
    w.put(`confirmedBookings/${b.number}`, b);
  }
  const p = await planOldStays(w.db, { now });
  assert.deepEqual(p.show.rows.map((r) => [r.invoice.slice(-1), r.hotel, r.checkIn, r.checkOut, r.what]), [
    ['6', 'Jeddah Airport › Makkah hotel', '2027-01-20', '', 'new on the board'],
    ['1', 'Jeddah Airport › Makkah hotel', '2027-01-10', '', 'gets its day'],
    ['1', 'Sample Towers', '2027-01-10', '2027-01-15', 'gets its dates'],
    ['2', 'Jeddah Airport › Sample Towers, Makkah', '2027-01-10', '', 'gets its day'],
    ['7', 'Jeddah Airport › Sample Towers, Makkah', '', '', 'new, without a day']]);
  assert.deepEqual([p.cancel.rows.map((r) => [r.invoice.slice(-1), r.what]), p.unmarked], [[['4', 'the invoice was cancelled']], 0]);
  assert.deepEqual(p.left.rows.map((r) => [r.invoice.slice(-1), r.why]), [['5', 'its stays are over']]);
  const out = await repairStays(w.db, { numbers: p.todo, by: 'ceo', now });
  assert.deepEqual([out.changed, out.failed], [p.todo.length, []]);
  const at = (n) => driving(w.at(`confirmedBookings/MF-BKG-261210-000${n}`)).map((c) => [ride(c).day, ride(c).time, ride(c).car]);
  assert.deepEqual([at(1), at(2), at(6)], [[['2027-01-10', '', 'HiAce']], [['2027-01-10', '14:30', 'HiAce']], [['2027-01-20', '', 'HiAce']]]);
  assert.deepEqual(at(7), [['', '14:30', 'HiAce']]);
  assert.equal(w.at('confirmedBookings/MF-BKG-261210-0001').updatedAt, sales.i1.createdAt, 'and stays out of the way of today’s work');
  const again = await planOldStays(w.db, { now });
  assert.deepEqual([again.show.count, again.cancel.count, again.flag.count, again.todo], [0, 0, 0, []]);
});
