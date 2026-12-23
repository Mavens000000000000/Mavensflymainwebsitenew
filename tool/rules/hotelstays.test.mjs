// The rules of the hotel stays (functions/invoice-stays.js), one by one:
// what is a stay, which stay is which line, what follows and what is only
// said, the dates, the history, and the number of reads.
//
//   NODE_PATH=$PWD/server/node_modules node --test tool/rules/hotelstays.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { hotelWorld, hotelLine, visaLine, invoice, mail, standing, told, day }
  from './hotel-world.mjs';

const require = createRequire(import.meta.url);
const hs = require('../../functions/invoice-stays.js');
const ib = require('../../functions/invoice-booking.js');
const json = (name) => JSON.parse(readFileSync(new URL(`./${name}`, import.meta.url), 'utf8'));

const N = 'MF-INV-20261221-0001';
const B = 'MF-BKG-20261221-0001';
const NOW = new Date('2026-12-21T09:00:00.000Z');
const clone = (v) => JSON.parse(JSON.stringify(v));

/** A booking and its invoice, synced step by step without a database. */
function desk(items, o = {}) {
  let inv = invoice(N, items, o);
  let b = ib.bookingOf(inv, NOW.toISOString());
  const last = {};
  const sync = (mode = 'live', extra = {}) => {
    const plan = hs.planInvoiceStays({ booking: b, invoice: inv, number: N, doc: 'i1', mode, ...extra });
    b = { ...b, ...plan.header, components: plan.components, invoiceStays: plan.invoiceStays };
    Object.assign(last, { plan });
    return plan;
  };
  sync();
  return { sync, last, get b() { return b; }, set b(v) { b = v; },
    /** Saves the invoice with other lines. */
    save: (next, more = {}) => { inv = invoice(N, next, { ...o, ...more }); return sync(); },
    stay: (id) => b.components.find((c) => c.id === id),
    link: (id) => b.invoiceStays[id],
    checkIn: (id) => { b = { ...b, ops: { ...(b.ops || {}), [id]: { status: 'checkedIn',
      day: day(b.components.find((c) => c.id === id).startAt) } } }; },
    get stays() { return standing(b); } };
}

// ── 1. What is a stay ──────────────────────────────────────────────────

for (const f of json('hotelstays.fixtures.json')) {
  test(`read from ${f.writer}: ${f.name}`, () => {
    const got = hs.staysOfInvoice(f).filter((x) => !x.s.weak).map((x) => ({ from: x.from, at: x.at,
      ...Object.fromEntries(Object.entries(x.s)
        .filter(([k, v]) => v && ['bare', ...hs.FIELDS].includes(k))) }));
    assert.deepEqual(got, f.stays);
  });
}

/** Four adults, a child and an infant in two rooms: the editor's line of the fixtures. */
const FAMILY = { rooms: 2, meal: 'Breakfast', adults: 4, children: 1, infants: 1, hcn: 'HCN-7781',
  guests: ['Adeel Sample · Passport ZZ0000001 · Male', 'Sana Sample'] };
const OLD = ' (saved before this release)';
const lineOf = (name) => clone(json('hotelstays.fixtures.json').find((f) => f.name === name).items[0]);

test('the hotel line of these rigs is the line the editor writes: four ways to price, and the old words', () => {
  for (const [name, o] of [['per room and night', {}], ['per person sharing', { basis: 'person' }],
    [`per person sharing${OLD}`, { basis: 'person', old: true }],
    ['per person for the stay', { basis: 'stay' }], ['total for the stay', { basis: 'total' }]]) {
    assert.deepEqual(hotelLine({ ...FAMILY, ...o }), lineOf(`invoice editor, ${name}`), name);
  }
});

test('a day is a real calendar day, or none', () => {
  for (const [v, want] of [['10 Jan 2027', '2027-01-10'], ['2027-01-10', '2027-01-10'],
    ['1 September 2027', '2027-09-01'], ['29 Feb 2028', '2028-02-29'], ['29 Feb 2027', ''],
    ['31 Apr 2027', ''], ['10 Xyz 2027', ''], ['Jan 2027', ''], ['10/01/2027', ''],
    ['2027-13-01', ''], ['', ''], [null, ''], [undefined, ''], ['tomorrow', ''], [20270110, '']]) {
    assert.equal(hs.dayOf(v), want, String(v));
  }
});

test('the kind of a line: only what is known to be no hotel loses the name', () => {
  const kind = (item, dept, prev) => hs.kindOfLine(item, prev || null, ib.bookingOf(
    invoice(N, [{ ...item, title: item.title }], { dept }), 'x').components[0].kind);
  const person = { title: 'Hotel · ADEEL SAMPLE · Passport ZZ0000001', qty: 1, unitPkr: 0,
    details: [{ l: 'Traveller', v: 'ADEEL SAMPLE' }, { l: 'Passport no.', v: 'ZZ0000001' }] };
  assert.equal(kind(person, 'hotels'), 'other');
  assert.equal(kind({ ...person, details: undefined }, 'hotels'), 'other');
  assert.equal(kind({ title: 'Hotel transfer Jeddah to Makkah', qty: 1, unitPkr: 1 }, 'hotels'), 'transport');
  assert.equal(kind({ title: 'Sample Towers, Makkah — Adeel Sample', qty: 1, unitPkr: 1,
    details: [{ l: 'Hotel', v: 'Sample Towers' }, { l: 'Check-in', v: '2027-01-10' }] }, 'sales'), 'hotel');
  assert.equal(kind({ title: 'Five nights at the towers', qty: 1, unitPkr: 1 }, 'hotels'), 'hotel',
    'typed by hand on a hotels invoice: as today');
  assert.equal(kind({ title: 'Five nights at the towers', qty: 1, unitPkr: 1 }, 'sales'), 'other', 'as today');
  assert.equal(kind(visaLine(), 'hotels'), 'visa', 'as today');
  const [adults, child] = json('hotelstays.fixtures.json')
    .find((f) => f.name === 'raised from a staff booking, priced by age: one stay').items;
  assert.equal(kind(child, 'hotels', hs.stayOfItem(adults, null)), 'other',
    'a price by age is no second hotel');
  assert.deepEqual(ib.bookingOf(invoice(N, [adults, child], { dept: 'hotels' }), 'x')
    .components.map((c) => c.kind), ['hotel', 'other']);
});

test('names only: no passport number, however it was typed', () => {
  const who = (...rows) => hs.stayOfItem({ title: 'Hotel · Sample Towers', details: [
    { l: 'Hotel', v: 'Sample Towers' }, ...rows.map((v, i) => ({ l: `Traveller ${i + 1}`, v }))] }, null).travellers;
  assert.equal(who('Adeel Sample · Passport ZZ0000001 · Male', 'Sana Sample passport ZZ0000002',
    'Omar Sample ZZ0000003', 'Hina Sample, ZZ0000004, F', 'ZZ0000005', 'Adeel Sample'),
  'Adeel Sample\nSana Sample\nOmar Sample\nHina Sample');
  assert.equal(hs.stayOfItem({ title: 'x', details: [{ l: 'Hotel', v: 'Sample Towers' },
    { l: 'Names', v: 'Adeel Sample, Sana Sample ZZ0000002' }] }, null).travellers, 'Adeel Sample\nSana Sample');
});

test('an imported hotel row picked into an invoice names its guest as "Traveller", and is a stay', () => {
  const s = hs.stayOfItem({ title: 'Hotel · Adeel Sample', details: [{ l: 'Traveller', v: 'Adeel Sample' },
    { l: 'Hotel', v: 'Sample Towers' }, { l: 'Check-in', v: '2027-01-10' }] }, null);
  assert.deepEqual([s.hotelName, s.checkIn, s.travellers], ['Sample Towers', '2027-01-10', 'Adeel Sample']);
  assert.equal(hs.stayOfItem({ title: 'Hotel · Adeel Sample', details: [
    { l: 'Traveller', v: 'Adeel Sample' }, { l: 'Room', v: 'Quad' }] }, null), null, 'a billed person is none');
});

test('the travel box beside hotel lines: told twice is one stay, another room is another stay', () => {
  const row = (o = {}) => ({ hotel: 'Sample Towers', city: 'Makkah', roomType: 'Quad', rooms: '1',
    checkIn: '2027-01-10', checkOut: '2027-01-15', confirmNo: '', ...o });
  const stays = (items, hotels) => hs.staysOfInvoice(invoice(N, items, { travel: { hotels } }))
    .map((x) => [x.from, x.at, x.s.roomType, x.s.hcn]);
  assert.deepEqual(stays([hotelLine()], [row({ confirmNo: 'H-1' })]), [['line', 0, 'Quad', 'H-1']],
    'the row fills what the line leaves out');
  assert.deepEqual(stays([hotelLine()], [row({ checkIn: '2027-01-09' })]), [['line', 0, 'Quad', '']],
    'a day apart');
  assert.deepEqual(stays([hotelLine(), hotelLine({ room: 'Triple' })],
    [row({ roomType: 'Triple', confirmNo: 'H-3' }), row({ confirmNo: 'H-4' })]),
  [['line', 0, 'Quad', 'H-4'], ['line', 1, 'Triple', 'H-3']], 'the room type decides');
  assert.deepEqual(stays([hotelLine()], [row(), row({ roomType: 'Double' })]),
    [['line', 0, 'Quad', ''], ['box', 1, 'Double', '']], 'a second room of the same hotel');
  assert.deepEqual(stays([hotelLine()], [row(), row()]), [['line', 0, 'Quad', '']], 'the same row twice');
  assert.deepEqual(stays([hotelLine({ hotel: 'Towers of Sample' })], [row()]), [['line', 0, 'Quad', '']],
    'the hotel’s name typed in two ways, on exactly the same days');
});

test('the travel box of a large group: every hotel is a stay', () => {
  const hotels = Array.from({ length: 15 }, (_, i) => ({ hotel: `Sample House ${i + 1}`, checkIn: '2027-01-10' }));
  assert.equal(hs.staysOfInvoice(invoice(N, [visaLine()], { travel: { hotels } })).filter((x) => x.from === 'box').length, 15);
});

test('a hotel called like its city is compared by its whole name', () => {
  const d = desk([hotelLine({ hotel: 'Makkah Hotel' }), hotelLine({ hotel: 'Al Madinah Hotel' })]);
  d.save([hotelLine({ hotel: 'Al Madinah Hotel', to: '2027-01-17' })]);
  assert.equal(told(d.stay('inv2')).out, '2027-01-17');
  assert.equal(d.stay('inv1').status, 'cancelled');
});

test('a voucher’s rooms are kept as typed when they are no number', () => {
  const rooms = (v) => hs.staysOfInvoice({ items: [], travel: { hotels: [{ hotel: 'Sample Towers',
    checkIn: '2027-01-10', rooms: v }] } })[0].s.rooms;
  assert.deepEqual(['2', '2 rooms', '2 + 1', '0', ''].map(rooms), ['2', '2', '2 + 1', '', '']);
});

/** What a line says when somebody retyped its description: the console drops its facts. */
const retyped = (line, title = line.title) => ({ title, qty: line.qty, unitPkr: line.unitPkr });
const readOf = (...items) => hs.staysOfInvoice({ items }).filter((x) => !x.s.weak)
  .map((x) => Object.fromEntries(hs.FIELDS.filter((k) => x.s[k]).map((k) => [k, x.s[k]])));

test('a line that lost its facts: its title tells the stay, in every shape the console writes or wrote', () => {
  const FORM = 'Hotel · Sample Towers, Makkah · Quad · Breakfast · 4 guests · 10 Jan 2027 › 15 Jan 2027 · 5 nights × 2 rooms';
  const RAISED = 'Hotel · Sample Towers, Makkah, Quad · 10 Jan 2027 to 15 Jan 2027';
  const says = (title, more) => assert.deepEqual(readOf({ title, qty: 600, unitPkr: 1 }), [{ hotelName: 'Sample Towers',
    city: 'Makkah', roomType: 'Quad', checkIn: '2027-01-10', checkOut: '2027-01-15', ...more }], title);
  // The invoice form: the guests stand before the dates, the rooms behind them.
  const form = { mealPlan: 'Breakfast', rooms: '2', pax: '4' };
  for (const tail of ['', ' · (per person sharing)', ' · (per person for the stay)', ' · (total for the stay)']) {
    says(FORM + tail, form);
  }
  // Raised from a booking, before the rooms and now.
  says(RAISED, {});
  says(`${RAISED} · 5 travellers`, { pax: '5' });
  says(`${RAISED} · 2 rooms × 5 nights · 5 guests`, { rooms: '2', pax: '5' });
  says(`${RAISED} · 1 room × 5 nights · 1 guest`, { rooms: '1', pax: '1' });
  says(`${RAISED} · 5 nights · 5 guests`, { pax: '5' });
  says(`${RAISED} · 2 rooms × 5 nights (per room per night)`, { rooms: '2' });
  says(`${RAISED} · 5 persons × 5 nights (per person per night)`, { pax: '5' });
  says(`${RAISED} · 2 rooms · 5 persons × 5 nights (per person per night)`, { rooms: '2', pax: '5' });
  says(`${RAISED} · 5 persons (per person)`, { pax: '5' });
  says(`${RAISED} · 2 rooms · 5 persons (per person)`, { rooms: '2', pax: '5' });
  says(`${RAISED} · 2 rooms (per room)`, { rooms: '2' });
  says(`${RAISED} · 5 nights (per night)`, {});
  says(`${RAISED} · 2 rooms · 5 nights (per night)`, { rooms: '2' });
  says(`${RAISED} · 4 adults (per adult)`, { adults: '4', children: '0', infants: '0' });
  // The desk priced an invoice's stay anew on its booking: the words added last are the newest.
  says(`${FORM} · (per person sharing) · 3 rooms · 5 persons × 5 nights (per person per night)`, { ...form, rooms: '3', pax: '5' });
  // A clerk's own words behind the dates are no count of the console's.
  for (const words of ['Haram view, 4 persons in each room', '2 quad rooms or 3 triple rooms', 'Room 12', '(4 persons)']) {
    says(`${RAISED} · ${words}`, {});
  }
  // A quotation's title has no dates: without its facts the hotel is undated, as before.
  for (const title of ['Hotel: Sample Towers (Makkah, Quad) - 5 nights x 2 rooms @ SAR 400',
    'Hotel: Sample Towers (Makkah, Quad) - 5 nights x 2 rooms (5 pax) @ SAR 400']) {
    assert.deepEqual(hs.staysOfInvoice({ items: [{ title, qty: 1, unitPkr: 1 }] }).map((x) => x.s.bare), [true], title);
  }
});

test('every title of the contract tells the same stay as its facts, and never the quantity', () => {
  let n = 0;
  for (const f of json('hotelstays.fixtures.json')) {
    const [line, ...rest] = f.items; const [want] = f.stays;
    if (!want || want.bare || !/^Hotel · .*2027 (›|to) /.test(line.title)) continue;
    n += 1;
    const [got, ...more] = readOf(retyped({ ...line, qty: 600 }), ...rest);
    assert.deepEqual(more, [], f.name);
    for (const k of ['hotelName', 'city', 'roomType', 'checkIn', 'checkOut']) assert.equal(got[k], want[k], `${f.name}: ${k}`);
    if (/\d rooms?\b/.test(line.title)) assert.equal(got.rooms, want.rooms, `${f.name}: rooms`);
    const everybody = ['adults', 'children', 'infants'].reduce((a, k) => a + Number(want[k] || 0), 0);
    const told = got.pax || ['adults', 'children', 'infants'].reduce((a, k) => a + Number(got[k] || 0), 0);
    if (Number(told)) assert.ok([want.adults, String(everybody)].includes(String(told)), `${f.name}: ${told} guests`);
  }
  assert.equal(n, 18);
});

test('a price by age whose lines lost their facts: the children and the infants of the lines behind it are counted too', () => {
  const line = (words) => ({ title: `Hotel · Sample Towers, Makkah, Quad · 10 Jan 2027 to 15 Jan 2027 · ${words}`, qty: 1, unitPkr: 1 });
  const guests = (...items) => readOf(...items).map((x) => [x.adults, x.children, x.infants, x.pax]);
  assert.deepEqual(guests(line('3 adults (per adult)'), line('2 children (per child)'), line('1 infant (per infant)')),
    [['3', '2', '1', undefined]], 'one stay');
  assert.deepEqual(guests(line('1 adult (per adult)'), visaLine(), line('1 child (per child)')), [['1', '1', '0', undefined]]);
  // Where the first line has its facts, they have named everybody.
  const [adults, child] = json('hotelstays.fixtures.json')
    .find((f) => f.name === 'raised from a staff booking, priced by age: one stay').items;
  assert.deepEqual(guests({ ...adults, title: adults.title.replace('4 adults', '9 adults') }, child), [['4', '1', '0', undefined]]);
});

// ── 2. Which stay is which line: a mark never moves to another guest ───

test('the desk’s check-in mark stays with its guest when lines are edited, moved or taken off', () => {
  const adeel = { guests: ['Adeel Sample'] }; const sana = { guests: ['Sana Sample'] };
  // Two families, the same hotel, day and room. One is checked in.
  for (const marked of ['inv1', 'inv2']) {
    // The first family leaves the invoice and the second stays two nights more.
    let d = desk([hotelLine(adeel), hotelLine(sana)]);
    d.checkIn(marked);
    d.save([hotelLine({ ...sana, to: '2027-01-17' })]);
    assert.equal(told(d.stay('inv2')).guests, 'Sana Sample', `${marked}: Sana keeps her own stay`);
    assert.equal(told(d.stay('inv1')).guests, 'Adeel Sample', `${marked}: and Adeel his`);
    assert.equal(d.stay('inv1').status, marked === 'inv1' ? 'draft' : 'cancelled');
    assert.equal(d.link('inv1').gone, 'removed');
    // Both hotels' names are retyped in one save.
    d = desk([hotelLine({ ...adeel, hotel: 'Swiss Sample' }), hotelLine({ ...sana, hotel: 'Swiss Sample' })]);
    d.checkIn(marked);
    d.save([hotelLine({ ...adeel, hotel: 'Swissotel Sample' }), hotelLine({ ...sana, hotel: 'Swissotel Sample' })]);
    assert.deepEqual(['inv1', 'inv2'].map((id) => told(d.stay(id)).guests), ['Adeel Sample', 'Sana Sample']);
    assert.equal(d.stays.length, 2);
    // The two lines change places, and one of them its room.
    d = desk([hotelLine(adeel), hotelLine(sana)]);
    d.checkIn(marked);
    d.save([hotelLine({ ...sana, room: 'Triple' }), hotelLine(adeel)]);
    assert.deepEqual(['inv1', 'inv2'].map((id) => told(d.stay(id)).guests), ['Adeel Sample', 'Sana Sample']);
  }
});

test('without names: between two equal rows the one somebody works on is never the odd one', () => {
  const same = hotelLine();
  const d = desk([same, same, same]);
  d.checkIn('inv2');
  d.save([same]);
  assert.deepEqual(d.stays.map((c) => c.id), ['inv2']);
  assert.equal(d.link('inv2').gone, undefined);
});

test('without names: two retyped hotels keep their own places', () => {
  const d = desk([hotelLine({ hotel: 'Swiss Sample', unit: 1000 }), hotelLine({ hotel: 'Swiss Garden', unit: 2000 })]);
  d.checkIn('inv2');
  d.save([hotelLine({ hotel: 'Sample One', unit: 1000 }), hotelLine({ hotel: 'Sample Two', unit: 2000 })]);
  assert.equal(told(d.stay('inv1')).hotel, 'Sample One');
  assert.deepEqual(d.link('inv2').says, { hotelName: 'Sample Two' }, 'the checked-in one is only told');
  assert.equal(d.stays.length, 2);
});

test('another guest’s new line never takes a stay in work: that one is flagged, the line is a new stay', () => {
  for (const next of [{ hotel: 'Sample Plaza' }, { from: '2027-01-20', to: '2027-01-22' }]) {
    const d = desk([hotelLine({ guests: ['Adeel Sample'] })]);
    d.checkIn('inv1');
    d.save([hotelLine({ guests: ['Sana Sample'], ...next })]);
    assert.equal(told(d.stay('inv1')).guests, 'Adeel Sample');
    assert.deepEqual([d.link('inv1').gone, d.link('inv1').kept], ['removed', 'desk']);
    assert.deepEqual(d.stays.map((c) => [c.id, told(c).guests]),
      [['inv1', 'Adeel Sample'], ['inv2', 'Sana Sample']], 'a new id');
  }
});

test('two lines that change places, one of them edited as well: each keeps its own stay', () => {
  const d = desk([hotelLine({ hcn: 'H-1' }), hotelLine()]);
  let p = d.save([hotelLine(), hotelLine({ hcn: 'H-1', to: '2027-01-17' })]);
  assert.deepEqual([told(d.stay('inv1')).hcn, told(d.stay('inv1')).out], ['H-1', '2027-01-17']);
  assert.deepEqual([told(d.stay('inv2')).hcn, told(d.stay('inv2')).out], ['', '2027-01-15'], 'told as before: the same stay');
  assert.deepEqual(p.changes.map((c) => [c.componentId, c.field]), [['inv1', 'checkOut']]);
  const e = desk([hotelLine({ hcn: 'H-1' }), hotelLine({ hcn: 'H-2' })]);
  p = e.save([hotelLine({ hcn: 'H-2', to: '2027-01-17' }), hotelLine({ hcn: 'H-1', to: '2027-01-17' })]);
  assert.deepEqual(['inv1', 'inv2'].map((id) => told(e.stay(id)).hcn), ['H-1', 'H-2'], 'the confirmation number tells them apart');
  assert.deepEqual(p.changes.map((c) => c.field), ['checkOut', 'checkOut']);
});

test('a posted row is known by its own id, whatever was corrected on it', () => {
  const row = (o) => ({ ...hotelLine(o), postingRowId: 'r1' });
  const d = desk([row(), { ...hotelLine({ hotel: 'Sample Inn' }), postingRowId: 'r2' }]);
  d.checkIn('inv1');
  const p = d.save([row({ hotel: 'Sample Garden', from: '2027-02-01', to: '2027-02-03' }),
    { ...hotelLine({ hotel: 'Sample Inn' }), postingRowId: 'r2' }]);
  assert.equal(d.b.components.length, 2, 'no second stay beside it');
  assert.deepEqual(p.events, [{ id: 'inv1', what: 'says' }], 'the guest is in the house: said, not done');
  assert.deepEqual(d.link('inv1').says, { hotelName: 'Sample Garden', checkIn: '2027-02-01', checkOut: '2027-02-03' });
});

test('a hotel line retyped until it says nothing keeps its stay, and what it said of a stay in work', () => {
  const d = desk([hotelLine(), visaLine()]);
  d.checkIn('inv1');
  d.save([hotelLine({ to: '2027-01-17' }), visaLine()]);
  const p = d.save([visaLine(), { title: 'Hotel, as in our letter', qty: 1, unitPkr: 5 }]);
  assert.deepEqual(p.events, []);
  assert.deepEqual(d.stays.map((c) => [c.id, told(c).in, told(c).out]), [['inv1', '2027-01-10', '2027-01-15']]);
  assert.deepEqual(d.link('inv1').says, { checkOut: '2027-01-17' });
});

test('a line that names another service is no retyped hotel line: the stay ends with its line', () => {
  // At the same place and at the same price, typed by hand without facts.
  const line = hotelLine(); const sell = line.qty * line.unitPkr;
  for (const title of ['Visa · Umrah · Saudi Arabia', 'Umrah visas for two', 'Air ticket Lahore to Jeddah',
    'Flights as agreed', 'Transport, Makkah to Madinah']) {
    const d = desk([line]);
    const p = d.save([{ title, qty: 1, unitPkr: sell }]);
    assert.deepEqual(p.events, [{ id: 'inv1', what: 'cancelled', why: 'removed' }], title);
    assert.deepEqual(d.stays, [], title);
    const e = desk([line]);
    e.checkIn('inv1');
    e.save([{ title, qty: 1, unitPkr: sell }]);
    assert.equal(e.link('inv1').gone, 'removed', 'a guest in the house is flagged');
    assert.equal(e.stays.length, 1);
  }
  // Words that name no other service still hold the place of the hotel.
  for (const title of ['Five nights as in our letter', 'Umrah stay in Makkah', 'Visa and hotel, one price']) {
    const d = desk([line]);
    assert.deepEqual(d.save([{ title, qty: 1, unitPkr: sell }]).events, [], title);
    assert.deepEqual(d.stays.map((c) => c.id), ['inv1'], title);
  }
});

test('an id is never used twice: a new stay never comes with an old check-in mark', () => {
  const two = [hotelLine(), hotelLine({ hotel: 'Sample Garden' })];
  const d = desk(two);
  d.checkIn('inv2');
  d.b = { ...d.b, components: d.b.components.filter((c) => c.id !== 'inv2') }; // deleted on the booking
  d.sync();
  assert.deepEqual(d.stays.map((c) => c.id), ['inv1', 'inv3'], 'the invoice still has the hotel');
  // The same on a booking from before this build, which has only the mark.
  const e = desk(two);
  e.b = { ...e.b, invoiceStays: undefined, components: e.b.components.slice(0, 1), ops: { inv2: { status: 'checkedIn' } } };
  e.sync();
  assert.deepEqual(e.stays.map((c) => c.id), ['inv1', 'inv3']);
});

test('two rows of the Posting Center are never one stay', () => {
  const row = (id, name) => ({ title: `Sample Towers, Makkah — ${name}`, qty: 1, unitPkr: 5000,
    postingRowId: id, details: [{ l: 'Guest name', v: name }, { l: 'Hotel', v: 'Sample Towers' },
      { l: 'City', v: 'Makkah' }, { l: 'Check-in', v: '2027-01-10' }, { l: 'Check-out', v: '2027-01-15' }] });
  const d = desk([row('r1', 'Adeel Sample')]);
  d.checkIn('inv1');
  d.save([row('r2', 'Adeel Sample')]);
  assert.equal(d.link('inv1').kept, 'desk');
  assert.deepEqual(d.stays.map((c) => c.id), ['inv1', 'inv2']);
  // The console drops the row's id when it saves the invoice: still the same stay.
  const { postingRowId, ...bare } = row('r2', 'Adeel Sample');
  assert.ok(postingRowId);
  d.save([bare]);
  assert.equal(d.stays.length, 2);
  assert.equal(d.link('inv2').gone, undefined);
});

test('the order in which the database gives the keys back decides nothing', () => {
  const lines = [hotelLine({ hotel: 'Swiss Sample' }), hotelLine({ hotel: 'Swiss Garden', from: '2027-01-15', to: '2027-01-18' })];
  const after = [hotelLine({ hotel: 'Sample One' }), hotelLine({ hotel: 'Sample Two', from: '2027-01-15', to: '2027-01-18' })];
  for (const turn of [false, true]) {
    const d = desk(lines);
    const keys = Object.keys(d.b.invoiceStays); if (turn) keys.reverse();
    d.b = { ...d.b, invoiceStays: Object.fromEntries(keys.map((k) => [k, d.b.invoiceStays[k]])) };
    d.save(after);
    assert.deepEqual(d.stays.map((c) => [c.id, told(c).hotel]), [['inv1', 'Sample One'], ['inv2', 'Sample Two']]);
  }
});

// ── 3. What follows and what is only said ──────────────────────────────

test('the number of guests is one fact, told by age or as a count', () => {
  const guests = (v) => ({ title: 'Hotel · Sample Towers', qty: 1, unitPkr: 1, details: [
    { l: 'Hotel', v: 'Sample Towers' }, { l: 'Check-in', v: '10 Jan 2027' }, { l: 'Guests', v }] });
  const people = (d) => { const c = d.stay('inv1'); return [c.fields.adults || '', c.fields.children || '', c.fields.infants || '', c.pax]; };
  const d = desk([guests('4 adults, 1 child')]);
  assert.deepEqual(people(d), ['4', '1', '', 0]);
  d.save([guests('5')]); // a quotation or a posted row counts them all: the same five
  assert.deepEqual([people(d), d.last.plan.changes, d.last.plan.events], [['4', '1', '', 0], [], []]);
  d.save([guests('3')]); // the editor writes a bare count when nobody is a child
  assert.deepEqual(people(d), ['', '', '', 3], 'the child left with the adults’ old number');
  assert.deepEqual(d.last.plan.changes.map((c) => [c.field, c.from, c.to]),
    [['adults', '4', ''], ['children', '1', ''], ['pax', '', '3']]);
  d.save([guests('2 adults, 2 children, 1 infant')]);
  assert.deepEqual(people(d), ['2', '2', '1', 0]);
  d.save([guests('')]);
  assert.deepEqual(people(d), ['2', '2', '1', 0], 'empty never erases');
  // The desk corrects it on the booking; the invoice then says a third number.
  d.stay('inv1').fields.adults = '5';
  d.save([guests('2 adults, 2 children, 1 infant')]);
  assert.deepEqual(people(d), ['5', '2', '1', 0], 'the desk’s word stands');
  assert.equal(d.link('inv1').says, undefined);
  d.save([guests('6 adults, 2 children, 1 infant')]);
  assert.deepEqual(d.link('inv1').says, { adults: '6' });
  assert.equal(d.sync().changed, false);
  d.stay('inv1').fields.adults = '6';
  d.sync();
  assert.equal(d.link('inv1').says, undefined, 'typed: the word goes by itself');
  // "10" is the number the desk had typed by age; its next correction is no other word of the invoice.
  d.stay('inv1').fields.children = '3';
  d.save([guests('10')]);
  assert.deepEqual([people(d), d.last.plan.changes, d.link('inv1').says], [['6', '3', '1', 0], [], undefined]);
  d.stay('inv1').fields.children = '4';
  d.save([guests('10')]);
  assert.deepEqual([people(d), d.last.plan.changes, d.link('inv1').says], [['6', '4', '1', 0], [], undefined]);
});

test('a fact the invoice dropped and then gives anew still follows: nobody at the desk typed it', () => {
  const d = desk([hotelLine({ hcn: 'H-1', guests: ['Adeel Sample'] })]);
  d.save([hotelLine()]);
  assert.deepEqual([told(d.stay('inv1')).hcn, told(d.stay('inv1')).guests], ['H-1', 'Adeel Sample'], 'empty never erases');
  assert.equal(d.sync().changed, false);
  d.save([hotelLine({ hcn: 'H-2', guests: ['Adeel Sample', 'Sana Sample'] })]);
  assert.deepEqual([told(d.stay('inv1')).hcn, told(d.stay('inv1')).guests], ['H-2', 'Adeel Sample\nSana Sample']);
  assert.equal(d.link('inv1').says, undefined);
});

// The words of a hotel line changed with the rooms (22 December). An invoice
// saved before has the old ones, a tab that was not refreshed yet still writes
// them, and "Refresh details from booking" writes the booking's own.

/** The line "Refresh details from booking" writes for the stay of [line] (bookingInvoiceLines). */
const refreshed = (line, o = {}) => {
  const fact = (l) => (line.details.find((d) => d.l === l) || {}).v;
  const heads = (fact('Guests').match(/\d+/g) || []).reduce((a, n) => a + Number(n), 0);
  const [rooms, nights] = [`${fact('Rooms')} rooms`, `${fact('Nights')} nights`];
  const total = line.qty * line.unitPkr;
  return { title: line.title, qty: 1, unitPkr: total, details: [
    ...['Hotel', 'City', 'Room type', 'Rooms', 'Meal plan', 'Check-in', 'Check-out', 'Nights'].map((l) => [l, fact(l)]),
    ['Guests', /[a-z]/.test(fact('Guests')) ? `${fact('Guests')} (${heads} in all)` : fact('Guests')],
    ['Hotel confirmation number', fact('Hotel confirmation no. (HCN)')],
    ...line.details.filter((d) => /^Traveller /.test(d.l)).map((d) => [d.l, d.v.split(' · ')[0]]),
    ...(o.old ? [] : [['Rate basis', 'Total']]),
    ['Calculation', `PKR ${total.toLocaleString('en-US')} for the whole stay: ${rooms} × ${nights}`],
  ].filter(([, v]) => v).map(([l, v]) => ({ l, v })) };
};
/** Every way one stay stands on an invoice: by the form or the booking, now or before, and with its facts lost. */
const everyWay = (o) => ({ 'the form': hotelLine(o),
  ...(o.basis === 'stay' ? {} : { 'the form before': hotelLine({ ...o, old: true }) }),
  'refreshed': refreshed(hotelLine(o)), 'refreshed before': refreshed(hotelLine(o), { old: true }),
  'a retyped line': retyped(hotelLine(o)) });

test('the refreshed line of these rigs is the line the console writes, now and before the rooms', () => {
  const name = 'an invoice-made stay after "Refresh details from booking"';
  assert.deepEqual(refreshed(hotelLine(FAMILY)), lineOf(name));
  assert.deepEqual(refreshed(hotelLine(FAMILY), { old: true }), lineOf(name + OLD));
});

/** Saves [from], then [to], then [from] again: one stay, nothing added, cancelled, changed or said. */
const sameStay = (from, to, why, start = desk) => {
  for (const marked of [false, true]) {
    const d = start(from);
    const [before] = d.stays;
    if (marked) d.checkIn(before.id);
    const was = clone({ ...before, fields: { ...before.fields, title: '' } });
    for (const items of [to, from, to]) {
      const p = d.save(items);
      const say = `${why}${marked ? ', the guests in the house' : ''}`;
      assert.deepEqual([p.events, p.changes, d.stays.map((c) => c.id)], [[], [], [before.id]], say);
      assert.deepEqual({ ...d.stays[0], fields: { ...d.stays[0].fields, title: '' } }, was, `${say}: the stay is untouched`);
      assert.equal(d.link(before.id).says, undefined, say);
      assert.equal(hs.timelineEntry({ number: N, plan: p, by: 'x', at: 'y' }), null, `${say}: no word in the history`);
      assert.equal(d.sync().changed, false, say);
    }
  }
};

for (const basis of ['room', 'person', 'stay', 'total']) {
  test(`old words, new words and back, priced per ${basis}: one stay with the same id, and not a word of a change`, () => {
    for (const o of [{ ...FAMILY, basis }, { rooms: 15, adults: 60, to: '2027-01-20', basis }]) {
      const { 'a retyped line': bare, ...ways } = everyWay(o);
      for (const [a, from] of Object.entries(ways)) {
        for (const [b, to] of Object.entries({ ...ways, 'a retyped line': bare })) {
          sameStay([from, visaLine()], [to, visaLine()], `${a} › ${b}`);
        }
        // A line without facts gets them: the same stay, and only what was not known is filled in.
        const d = desk([bare]); const p = d.save([from]);
        assert.deepEqual([p.events, d.stays.map((c) => c.id)], [[], ['inv1']], a);
        assert.ok(p.changes.every((c) => !['hotelName', 'city', 'roomType', 'mealPlan', 'checkIn', 'checkOut', 'rooms'].includes(c.field)), a);
        assert.equal(hs.read(d.stay('inv1'), 'adults') || hs.read(d.stay('inv1'), 'pax'), String(o.adults), a);
      }
      // The line taken off and entered anew in the form: it stands last now.
      sameStay([hotelLine({ ...o, old: basis !== 'stay' }), visaLine()], [visaLine(), hotelLine(o)], 'entered anew');
    }
  });
}

/** The desk's own booking with this hotel; the invoice is raised from it. */
const staff = (items) => {
  const d = desk(items); const made = d.stays[0];
  d.b = { number: 'MF-BKG-1', stage: 'confirmed', tasks: [], components: [{ ...made, id: 'c1', status: 'draft',
    fields: { ...made.fields, title: undefined } }] };
  d.sync();
  return d;
};

test('every old line of the contract and the line written now are one stay, on the invoice’s copy and on a booking of the desk', () => {
  const now = json('hotelstays.fixtures.json').filter((f) => f.name.endsWith(OLD)).map((f) => f.name.slice(0, -OLD.length));
  assert.equal(now.length, 6);
  for (const name of now) {
    const [before, after] = [lineOf(name + OLD), lineOf(name)];
    assert.notDeepEqual(before, after, name);
    for (const start of [desk, staff]) sameStay([before, visaLine()], [after, visaLine()], name, start);
  }
  // Raised from a booking, in every way to price one: the rooms came into the title, and its facts may be lost.
  const raised = json('hotelstays.fixtures.json').filter((f) => f.writer === 'bookingInvoiceLines' && /^raised/.test(f.name));
  assert.equal(raised.length, 7);
  for (const f of raised) {
    const [first, ...rest] = f.items;
    const old = { ...first, details: first.details.filter((d) => d.l !== 'Rate basis'),
      title: first.title.replace(/ · 2 rooms × 5 nights · 5 guests$| · 2 rooms(?= · )/, '') };
    for (const start of [desk, staff]) {
      sameStay([old, ...rest], [first, ...rest], f.name, start);
      sameStay([first, ...rest], [retyped(first), ...rest], `${f.name}, retyped`, start);
    }
  }
});

test('a line raised from a booking and then entered anew in the invoice form: the ages stay known', () => {
  const booked = lineOf('raised from a staff booking');
  const five = { ...booked, details: booked.details.map((d) => (d.l === 'Guests' ? { l: 'Guests', v: '5 adults (5 in all)' } : d)) };
  const form = hotelLine({ rooms: 2, meal: 'Breakfast', adults: 5, hcn: 'HCN-77', guests: ['ADEEL SAMPLE', 'SANA SAMPLE'] });
  assert.equal(form.details.find((d) => d.l === 'Guests').v, '5', 'the form writes a bare number when nobody is a child');
  for (const start of [desk, staff]) for (const old of [false, true]) {
    sameStay([five, visaLine()], [{ ...form, ...(old ? { details: form.details.filter((d) => d.l !== 'Rate basis') } : {}) }, visaLine()], 'five adults', start);
  }
});

test('a retyped title that counts other guests or other rooms is followed', () => {
  const d = desk([lineOf('raised from a staff booking')]);
  const people = () => { const c = d.stay('inv1'); return [c.fields.rooms, c.fields.adults || '', c.fields.children || '', c.pax]; };
  assert.deepEqual(people(), ['2', '4', '1', 0]);
  const at = 'Hotel · Sample Towers, Makkah, Quad · 10 Jan 2027 to 15 Jan 2027';
  d.save([{ title: `${at} · 3 rooms × 5 nights · 5 guests`, qty: 1, unitPkr: 500000 }]);
  assert.deepEqual(people(), ['3', '4', '1', 0], 'the same five guests: who they are stays known');
  d.save([{ title: `${at} · 3 rooms × 5 nights · 7 guests`, qty: 1, unitPkr: 500000 }]);
  assert.deepEqual(people(), ['3', '', '', 7]);
  assert.deepEqual(d.last.plan.changes.map((c) => [c.field, c.from, c.to]), [['adults', '4', ''], ['children', '1', ''], ['pax', '', '7']]);
  // The invoice form counts the adults in its title: four of them are the four adults, whoever comes along.
  const e = desk([hotelLine(FAMILY)]);
  e.save([retyped(hotelLine(FAMILY), `${hotelLine(FAMILY).title} · Haram view`)]);
  assert.deepEqual(['adults', 'children', 'infants'].map((k) => e.stay('inv1').fields[k]), ['4', '1', '1']);
  assert.equal(e.stay('inv1').pax, 0);
});

test('a price by age, its first line typed anew: the children’s line behind it is no stay of its own and takes nobody off', () => {
  const [adults, child] = json('hotelstays.fixtures.json')
    .find((f) => f.name === 'raised from a staff booking, priced by age: one stay').items;
  const at = 'Hotel · Sample Towers, Makkah, Quad · 10 Jan 2027 to 15 Jan 2027';
  const typed = ['Haram view', '4 adults (per adult) · Haram view', '4 adults, extra bed (per adult)'].map((w) => `${at} · ${w}`);
  // Words that no longer say the hotel and its days: the line behind it still does.
  const lost = ['Hotel Sample Towers for four adults', 'Four adults at Sample Towers'];
  const guests = (c) => ['adults', 'children', 'infants', 'rooms'].map((k) => c.fields[k] || '').concat(c.pax || 0);
  for (const start of [desk, staff]) {
    for (const title of [...typed, ...lost]) {
      const d = start([adults, child, visaLine()]); const [{ id }] = d.stays;
      assert.deepEqual(guests(d.stay(id)), ['4', '1', '', '2', 0], title);
      const p = d.save([retyped(adults, title), child, visaLine()]);
      assert.deepEqual([p.events.filter((e) => e.id === id), p.changes], [[], []], title);
      assert.deepEqual(guests(d.stay(id)), ['4', '1', '', '2', 0], title);
      assert.deepEqual(d.stays.filter((c) => c.startAt).map((c) => c.id), [id], `${title}: one stay on the board`);
    }
    // One of the two lines taken off: nobody said who left.
    for (const items of [[retyped(adults), visaLine()], [child, visaLine()]]) {
      const d = start([adults, child, visaLine()]); const [{ id }] = d.stays;
      const p = d.save(items);
      assert.deepEqual([p.events, p.changes, guests(d.stay(id))], [[], [], ['4', '1', '', '2', 0]], items[0].title);
    }
  }
  // Two rooms by age in one hotel on the same days: the second one's lines never go to the first.
  const triple = (l) => ({ ...clone(l), title: l.title.replace('Quad', 'Triple'),
    details: (l.details || []).map((x) => (x.l === 'Room type' ? { ...x, v: 'Triple' } : x)) });
  const [three, kid] = [triple(adults), triple(child)];
  for (const [first, second] of [[adults, retyped(three, 'Four adults at Sample Towers')], [retyped(adults), retyped(three)]]) {
    const d = desk([adults, child, three, kid]);
    assert.deepEqual(d.stays.filter((c) => c.startAt).map((c) => c.id), ['inv1', 'inv3']);
    const p = d.save([first, child, { ...second, unitPkr: second.unitPkr + 10 }, kid]);
    assert.deepEqual([p.events, p.changes], [[], []], second.title);
    assert.deepEqual(d.stays.filter((c) => c.startAt).map((c) => [c.id, c.fields.roomType, ...guests(c)]),
      [['inv1', 'Quad', '4', '1', '', '2', 0], ['inv3', 'Triple', '4', '1', '', '2', 0]], second.title);
  }
  // Another number is another word, and is followed.
  const d = staff([adults, child]);
  d.save([retyped(adults, `${at} · 3 adults (per adult)`), child]);
  assert.deepEqual(guests(d.stay('c1')), ['3', '1', '', '2', 0]);
});

test('two rooms of one hotel, their lines moved and without facts: the number of guests tells which is which', () => {
  const at = 'Hotel · Sample Towers, Makkah, Quad · 10 Jan 2027 to 15 Jan 2027 · 1 room × 5 nights';
  const room = (adults, children) => ({ title: `${at} · ${adults + children} guests`, qty: 1, unitPkr: 5000,
    details: [['Hotel', 'Sample Towers'], ['City', 'Makkah'], ['Room type', 'Quad'], ['Rooms', '1'], ['Check-in', '10 Jan 2027'], ['Check-out', '15 Jan 2027'],
      ['Guests', `${adults} adults, ${children} child (${adults + children} in all)`]].map(([l, v]) => ({ l, v })) });
  const d = desk([room(4, 1), room(2, 1)]);
  const p = d.save([retyped(room(2, 1)), retyped(room(4, 1))]);
  assert.deepEqual([p.events, p.changes], [[], []]);
  assert.deepEqual(d.stays.map((c) => [c.id, c.fields.adults, c.fields.children]), [['inv1', '4', '1'], ['inv2', '2', '1']]);
});

test('names compare without what the desk typed beside them, and that is kept', () => {
  const d = desk([hotelLine({ guests: ['Adeel Sample', 'Sana Sample'] })]);
  d.stay('inv1').fields.travellers = 'Adeel Sample · ZZ0000001 · Male\nSana Sample';
  assert.equal(d.sync().changed, false, 'the same people');
  d.save([hotelLine({ guests: ['Adeel Sample', 'Omar Sample'] })]);
  assert.equal(d.stay('inv1').fields.travellers, 'Adeel Sample · ZZ0000001 · Male\nOmar Sample');
  assert.deepEqual(d.last.plan.changes, [{ componentId: 'inv1', field: 'travellers',
    from: 'Adeel Sample\nSana Sample', to: 'Adeel Sample\nOmar Sample' }], 'and it is not in the history');
});

test('a stay the desk cancelled is left as it is, whatever its line does', () => {
  const d = desk([hotelLine(), visaLine()]);
  d.stay('inv1').status = 'cancelled';
  const was = clone(d.stay('inv1'));
  assert.deepEqual(d.save([hotelLine({ to: '2027-01-18' }), visaLine()]).events, []);
  assert.deepEqual(d.stay('inv1'), was, 'a changed date is not written on it');
  assert.deepEqual(d.sync('cancelled').events, [], 'the desk cancelled it, not the invoice');
  assert.deepEqual([d.link('inv1').gone, d.link('inv1').by], ['cancelled', undefined]);
  d.sync();
  assert.deepEqual([d.stays, d.b.components.length], [[], 2], 'the invoice stands again: the desk’s cancel does too');
  d.save([visaLine()]);
  assert.deepEqual([d.link('inv1').gone, d.link('inv1').by], ['removed', undefined]);
  d.save([visaLine(), hotelLine()]);
  assert.deepEqual(d.stays.map((c) => c.id), ['inv3'], 'taken off and sold again: a new stay beside it');
  assert.equal(d.stay('inv1').status, 'cancelled');
});

test('a stay that comes back has the status it had', () => {
  const d = desk([hotelLine()]);
  d.stay('inv1').status = 'requested';
  assert.deepEqual(d.sync('cancelled').events, [{ id: 'inv1', what: 'cancelled', why: 'cancelled' }]);
  assert.equal(d.link('inv1').prev, 'requested');
  d.sync();
  assert.equal(d.stay('inv1').status, 'requested');
});

test('a service the staff made is never cancelled by a machine, also when nobody has worked on it', () => {
  const inv = invoice(N, [hotelLine()]);
  let b = { number: 'MF-BKG-1', stage: 'confirmed', tasks: [], components: [
    { id: 'c1', kind: 'hotel', status: 'draft', startAt: '2027-01-09T19:00:00.000Z', fields: { hotelName: 'Sample Towers' } }] };
  for (const mode of ['live', 'cancelled']) {
    const p = hs.planInvoiceStays({ booking: b, invoice: inv, number: N, mode });
    b = { ...b, components: p.components, invoiceStays: p.invoiceStays };
  }
  assert.equal(b.components[0].status, 'draft');
  assert.deepEqual([b.invoiceStays.c1.gone, b.invoiceStays.c1.kept, b.invoiceStays.c1.by], ['cancelled', 'desk', undefined]);
});

test('a supplier chosen, a voucher, a deadline, a confirmed status, a done task: each is work', () => {
  const c = { id: 'inv1', status: 'draft', deadlines: [] };
  const w = (b, more = {}, link, billed) => hs.workedOn(b, { ...c, ...more }, link, billed);
  assert.equal(w({}), '');
  assert.equal(w({}, { status: 'requested' }), '');
  assert.equal(w({ ops: { inv1: {} }, vouchers: { inv2: { number: 'x' } } }), '');
  assert.equal(w({ tasks: [{ componentId: 'inv1', state: 'pending' }] }), '');
  assert.equal(w({}, { supplierName: 'Sample Supplier' }, { supplier: 'Sample Supplier' }), '',
    'a name the sync itself filled in');
  for (const [name, args] of Object.entries({
    mark: [{ ops: { inv1: { status: 'checkedIn' } } }],
    voucher: [{ vouchers: { inv1: { number: 'MF-VOU-1' } } }],
    deadline: [{}, { deadlines: [{ kind: 'freeCancel', at: 'x' }] }],
    confirmed: [{}, { status: 'confirmed' }], declined: [{}, { status: 'declined' }],
    supplier: [{}, { supplierName: 'Sample Supplier' }], 'supplier id': [{}, { supplierId: 'V1' }],
    'another supplier': [{}, { supplierName: 'Other' }, { supplier: 'Sample Supplier' }],
    'done task': [{ tasks: [{ componentId: 'inv1', state: 'done' }] }],
    'waived task': [{ tasks: [{ componentId: 'inv1', state: 'waived' }] }] })) {
    assert.equal(w(...args), 'desk', name);
  }
  assert.equal(w({}, {}, {}, new Set(['inv1'])), 'bill');
});

test('which stay a supplier’s bill belongs to', () => {
  const [a, b, same] = [hotelLine({ hotel: 'Sample One' }).title, hotelLine({ hotel: 'Sample Two' }).title,
    hotelLine().title];
  const comps = (...titles) => titles.map((title, i) => ({ id: `inv${i + 1}`, fields: { title } }));
  const bill = (description, o = {}) => ({ voucher: 'bill', refNo: `${N}-COST-1`, voided: false,
    description: `Cost of invoice ${N} — ${description} — Sample Supplier — PKR 1,000`, ...o });
  const ids = (bills, components, cost = null) => [...hs.billedStays(cost, bills, components, N)].sort();
  assert.deepEqual(ids([bill(`Line 2: ${b}`)], comps(a, b)), ['inv2']);
  assert.deepEqual(ids([bill(`Line 1: ${b}`)], comps(a, b)), ['inv2'], 'its words win over a number that moved');
  assert.deepEqual(ids([bill(`Line 2: ${same}`)], comps(same, same, same)), ['inv2'], 'three equal lines: the number');
  assert.deepEqual(ids([bill(b)], comps(a, b)), ['inv2'], 'a corrected posting names no line number');
  assert.deepEqual(ids([bill('Line 2: Rooms')], comps(a, b)), ['inv2']);
  assert.deepEqual(ids([bill('Rooms')], comps(a, b)), ['inv1', 'inv2'], 'nobody knows: neither is cancelled');
  assert.deepEqual(ids([bill(`Line 1: ${a}`, { voided: true })], comps(a)), []);
  const rev = { voucher: 'journal', refNo: `${N}-COST-1-REV`, voided: false };
  assert.deepEqual(ids([bill(`Line 1: ${a}`), rev], comps(a)), [], 'reversed');
  assert.deepEqual(ids([bill(`Line 1: ${a}`), { ...rev, voided: true }], comps(a)), ['inv1'],
    'the reversal was voided: the bill stands again');
  assert.deepEqual(ids([bill(`Line 1: ${a}`, { invoiceId: 'MF-INV-9' })], comps(a)), [], 'it moved along to another invoice');
  assert.deepEqual(ids([bill(`Line 1: ${a}`, { invoiceId: 'someDocId' })], comps(a)), ['inv1']);
  assert.deepEqual(ids([], comps(a, b), { components: { inv1: 500, inv2: 0 } }), ['inv1'], 'a typed cost');
  assert.deepEqual(ids([], comps(a, b), { links: { inv2: { txnId: 't' } } }), ['inv2'], 'an allocated bill');
});

test('the copy’s customer follows; another account takes the first one’s phone and address off', () => {
  const agent = { partyType: 'b2b', agencyName: 'Sample Travels', customerName: 'Mr Sample', agentId: 'AG1',
    phone: '0300 0000011', email: 'travels@example.test' };
  let d = desk([visaLine()], agent);
  const head = () => ['customerName', 'partyType', 'agentId', 'phone', 'email'].map((k) => d.b[k]);
  assert.deepEqual(head(), ['Sample Travels', 'b2b', 'AG1', '0300 0000011', 'travels@example.test']);
  d.save([visaLine()], { phone: '' });
  assert.equal(d.b.phone, '0300 0000011', 'the same account: empty never erases');
  d.save([visaLine()], { partyType: 'b2c', agencyName: '', customerName: 'Sana Sample', agentId: '', phone: '', email: '' });
  assert.deepEqual(head(), ['Sana Sample', 'b2c', '', '', '']);
  assert.deepEqual(hs.timelineEntry({ number: N, plan: d.last.plan, by: 'x', at: 'y' }).detail,
    'Customer Sample Travels › Sana Sample', 'no phone, address or account in the history');
  assert.deepEqual(hs.timelineEntry({ number: N, plan: d.last.plan, by: 'x', at: 'y' }).changes.map((c) => c.field),
    ['customerName']);
  // What the desk typed stands.
  d = desk([visaLine()], agent);
  d.b = { ...d.b, phone: '0300 0000077' };
  d.save([visaLine()], { agencyName: 'Second Travels', agentId: 'AG2', phone: '0300 0000012' });
  assert.deepEqual([d.b.customerName, d.b.agentId, d.b.phone], ['Second Travels', 'AG2', '0300 0000077']);
  d.save([visaLine()], { agencyName: '', customerName: '' });
  assert.equal(d.b.customerName, 'Second Travels', 'a name is never erased');
});

// ── 4. Bookings from before this build ─────────────────────────────────

/** The booking an invoice had until now: titles and quantities only. */
const older = (inv, o = {}) => {
  const b = ib.bookingOf(inv, '2026-12-15T05:00:00.000Z');
  return { ...b, components: b.components.map((c, i) => ({ ...c, kind: o.kind || 'hotel',
    pax: Math.max(1, inv.items[i].qty) })), ...o.more };
};
const meet = (inv, booking, mode = 'live') => hs.planInvoiceStays({ booking, invoice: inv, number: N, doc: 'i1', mode });

test('an older copy gets its dates, guests and links; the quantity was never a number of guests', () => {
  const inv = invoice(N, [hotelLine({ rooms: 2, guests: ['Adeel Sample'], hcn: 'H-1' }), visaLine()]);
  const p = meet(inv, older(inv));
  assert.deepEqual(told(p.components[0]), { hotel: 'Sample Towers', city: 'Makkah', room: 'Quad', rooms: '2',
    in: '2027-01-10', out: '2027-01-15', guests: 'Adeel Sample', hcn: 'H-1' });
  assert.equal(p.components[0].pax, 0);
  assert.equal(p.components.length, 2);
  assert.deepEqual(p.events, [{ id: 'inv1', what: 'linked' }]);
});

/** Sixty guests in fifteen quad rooms for ten nights: the quantity of the line in each way to price. */
const QUANTITY = { room: 150, person: 600, stay: 60, total: 1 };
const sixty = (basis, o = {}) => hotelLine({ basis, adults: 60, rooms: 15, to: '2027-01-20', unit: 100, hcn: 'H-60', ...o });
/** The same line where nobody wrote how many guests: no fact and no word of the title. */
const uncounted = (line) => ({ ...line, title: line.title.replace(/ · \d+ guests/, ''),
  details: line.details.filter((d) => d.l !== 'Guests') });
/** What "Refresh details from booking" makes of the line while its booking is an older copy: the
 * copy's title and its number of guests, which is the line's quantity (bookingServiceFacts). */
const fromCopy = (copy) => { const [c] = copy.components; return { title: c.fields.title, qty: 1, unitPkr: c.sellPkr,
  details: [{ l: 'Details', v: c.fields.title.split(' · ').slice(1).join(' · ') }, { l: 'Guests', v: String(c.pax) },
    { l: 'Rate basis', v: 'Total' }] }; };

for (const [basis, qty] of Object.entries(QUANTITY)) {
  test(`60 guests in 15 quad rooms for 10 nights, priced per ${basis}: a quantity of ${qty} is never a number of guests`, async () => {
    assert.equal(sixty(basis).qty, qty);
    for (const [who, line] of [['60', sixty(basis)], ['', uncounted(sixty(basis))]]) {
      const copy = older(invoice(N, [line]));
      const ended = async (now, booking) => {
        const w = world({ i1: invoice(N, [now]) });
        if (booking) w.put(`confirmedBookings/${B}`, booking);
        await count(w, { number: N });
        const [c, ...more] = standing(w.at(`confirmedBookings/${B}`));
        assert.deepEqual([c.id, more], ['inv1', []], 'one stay');
        const { hotel, room, rooms, in: from, out } = told(c);
        assert.deepEqual([hotel, room, rooms, from, out, c.fields.adults], ['Sample Towers', 'Quad', '15', '2027-01-10', '2027-01-20', undefined]);
        return hs.read(c, 'pax');
      };
      const say = (words) => `${words}, ${who ? 'with' : 'without'} its number of guests`;
      assert.equal(copy.components[0].pax, qty, 'what the copy was given until now');
      assert.equal(await ended(line), who, say('a new booking'));
      assert.equal(await ended(line, copy), who, say('a booking that stood before'));
      assert.equal(await ended(fromCopy(copy), copy), who, say('one whose invoice was refreshed from it first'));
      // The invoice was changed after its copy was made: the copy still has the quantity of that day.
      const then = { rooms: 13, to: '2027-01-18', adults: 52 };
      const early = who ? sixty(basis, then) : uncounted(sixty(basis, then));
      assert.equal(await ended(line, older(invoice(N, [early]))), who, say('one made before the line was changed'));
      // Somebody typed the hotel and its days on the copy and left the number as it stood.
      const typed = clone(copy);
      Object.assign(typed, { updatedAt: '2026-12-16T05:00:00.000Z' });
      Object.assign(typed.components[0], { startAt: '2027-01-09T19:00:00.000Z', endAt: '2027-01-19T19:00:00.000Z',
        fields: { ...typed.components[0].fields, hotelName: 'Sample Towers', city: 'Makkah' } });
      assert.equal(await ended(line, typed), who, say('one the desk has saved'));
      if (qty > 1) assert.equal(await ended({ ...line, qty: qty - 5 }, typed), who, say('one the desk has saved, the quantity changed since'));
      assert.equal(await ended({ ...line, unitPkr: line.unitPkr + 20 }, typed), who, say('one the desk has saved, the price changed since'));
      // A number the desk typed itself stands.
      typed.components[0].pax = 55;
      assert.equal(await ended(line, typed), '55', say('the desk’s own number'));
    }
  });
}

test('an undated hotel and a line of the Service Rates: the quantity does not stand on the booking as guests either', () => {
  const facts = [['Rate', 'SAR 50'], ['Rooms', '15'], ['Nights', '10'], ['Guests', '60'], ['Rate basis', 'Per person per night']]
    .map(([l, v]) => ({ l, v }));
  for (const title of ['Hotel Makkah ten nights', 'Hotel Quad Makkah', 'Sample Towers Quad']) {
    const inv = invoice(N, [{ title, qty: 600, unitPkr: 50, details: facts }, visaLine()], { dept: 'hotels' });
    for (const booking of [ib.bookingOf(inv, 'x'), older(inv, { more: { updatedAt: '2026-12-16T05:00:00.000Z' } })]) {
      booking.components[1].kind = 'visa';
      const p = meet(inv, booking);
      assert.deepEqual(p.components.map((c) => [c.id, c.kind, c.pax]), [['inv1', 'hotel', 0], ['inv2', 'visa', 1]], title);
      const next = { ...booking, components: p.components, invoiceStays: p.invoiceStays };
      assert.equal(meet(inv, next).changed, false, `${title}: once`);
      // Then the desk writes how many they are, on the service with its hotel.
      Object.assign(next.components[0], { pax: 60, fields: { ...next.components[0].fields, hotelName: 'Sample Towers' } });
      assert.equal(meet(inv, next).components[0].pax, 60, title);
    }
  }
});

test('an older copy of a line that is no hotel keeps its number: one person, two cars, two children', () => {
  const line = (title, qty, details = []) => ({ title, qty, unitPkr: 100, details: details.map(([l, v]) => ({ l, v })) });
  const inv = invoice(N, [line('Hotel · ADEEL SAMPLE · Passport ZZ0000001', 1, [['Traveller', 'ADEEL SAMPLE'], ['Passport no.', 'ZZ0000001']]),
    line('Hotel transfer Jeddah to Makkah', 2, [['Route', 'Jeddah to Makkah']]),
    line('Hotel · Sample Towers, Makkah, Quad · 10 Jan 2027 to 15 Jan 2027 · 3 adults (per adult)', 3,
      [['Hotel', 'Sample Towers'], ['Check-in', '10 Jan 2027'], ['Check-out', '15 Jan 2027'], ['Guests', '3 adults, 2 children (5 in all)']]),
    line('Hotel · Sample Towers, Makkah, Quad · 10 Jan 2027 to 15 Jan 2027 · 2 children (per child)', 2)], { dept: 'hotels' });
  const p = meet(inv, older(inv));
  assert.deepEqual(p.components.map((c) => [c.id, c.pax, c.fields.adults, c.fields.children]),
    [['inv1', 1, undefined, undefined], ['inv2', 2, undefined, undefined], ['inv3', 0, '3', '2'], ['inv4', 2, undefined, undefined]]);
});

test('an older copy: its customer follows when nobody touched it, a chosen supplier and the desk’s words stand', () => {
  const inv = invoice(N, [{ ...hotelLine(), postingRowId: 'r1' }], { customerName: 'Sana Sample', phone: '0300 0000012' });
  const old = older(inv, { more: { customerName: 'Adeel Sample', phone: '0300 0000001' } });
  let p = meet(inv, old);
  assert.deepEqual(p.header, { customerName: 'Sana Sample', phone: '0300 0000012' });
  p = meet(inv, { ...old, updatedAt: '2026-12-16T05:00:00.000Z' });
  assert.deepEqual(p.header, {}, 'the desk has saved this booking since');
  old.components[0].supplierName = 'Other Supplier';
  p = hs.planInvoiceStays({ booking: old, invoice: inv, number: N, vendors: new Map([['r1', 'Sample Supplier']]) });
  assert.deepEqual([p.components[0].supplierName, p.invoiceStays.inv1.supplier], ['Other Supplier', undefined]);
});

test('an older copy whose quotation was changed in the new words, or the old: the same service, nothing added or cancelled', () => {
  for (const name of ['a confirmed quotation', 'a confirmed quotation, priced per person']) {
    const [before, after] = [lineOf(name + OLD), lineOf(name)];
    for (const [was, is] of [[before, after], [after, before]]) {
      const copy = older(invoice(N, [visaLine(), was])); copy.components[0].kind = 'visa';
      const p = meet(invoice(N, [visaLine(), is]), copy);
      assert.deepEqual(p.events, [{ id: 'inv2', what: 'linked' }], name);
      assert.deepEqual(standing(p).map((c) => [c.id, told(c).in, told(c).rooms, c.pax]), [['inv2', '2027-01-10', '2', 5]], name);
      // Before the hotel has confirmed there is no number to know it by: its words do.
      const open = (l) => invoice(N, [{ ...l, details: l.details.filter((d) => !/HCN/.test(d.l)) }]);
      const q = meet(open(is), older(open(was)));
      assert.deepEqual([q.events, standing(q).map((c) => [c.id, told(c).in])],
        [[{ id: 'inv1', what: 'linked' }], [['inv1', '2027-01-10']]], `${name}, not confirmed yet`);
    }
    // A booking keeps the first two hundred letters of a title.
    const long = invoice(N, [{ ...after, title: after.title.replace('Sample Towers', 'Sample Towers '.repeat(11).trim()),
      details: after.details.filter((d) => !/HCN/.test(d.l)) }]);
    const copy = older(long); copy.components[0].fields.title = long.items[0].title.slice(0, 200);
    assert.deepEqual(meet(long, copy).events, [{ id: 'inv1', what: 'linked' }], `${name}, a long name`);
    // Another hotel sold in its place is another stay.
    const other = JSON.parse(JSON.stringify(after).replaceAll('Sample Towers', 'Sample Garden').replaceAll('HCN-1', 'HCN-2'));
    assert.deepEqual(meet(invoice(N, [other]), older(invoice(N, [before]))).events.map((e) => [e.id, e.what]),
      [['inv2', 'added'], ['inv1', 'cancelled']], name);
  }
});

test('the lines of another invoice’s copy are not this invoice’s to cancel', () => {
  const old = older(invoice('MF-INV-OLD', [hotelLine(), hotelLine({ hotel: 'Sample Garden' })]));
  const p = hs.planInvoiceStays({ booking: old, invoice: invoice(N, [hotelLine()]), number: N, over: 'MF-INV-OLD' });
  assert.deepEqual(standing(p).map((c) => c.id), ['inv1', 'inv2']);
  assert.deepEqual([p.invoiceStays.inv1.invoice, p.invoiceStays.inv2], [N, undefined]);
});

test('an older copy with the same stay twice: the marked record is the stay, the other is no second one', () => {
  const inv = invoice(N, [hotelLine()], { travel: { hotels: [{ hotel: 'Sample Towers', city: 'Makkah',
    roomType: 'Quad', checkIn: '2027-01-10', checkOut: '2027-01-15' }] } });
  const box = ib.travelComponents(inv);
  const both = older(inv); both.components.push(...box);
  let p = meet(inv, both);
  assert.deepEqual(standing(p).map((c) => c.id), ['inv1']);
  assert.deepEqual([p.invoiceStays.trvH1.twin, p.invoiceStays.trvH1.gone], ['inv1', 'removed']);
  assert.deepEqual(p.events.map((e) => [e.id, e.what, e.why]), [['inv1', 'linked', undefined], ['trvH1', 'cancelled', 'twin']]);
  p = meet(inv, { ...clone(both), ops: { trvH1: { status: 'checkedIn' } } });
  assert.equal(p.components.find((c) => c.id === 'trvH1').status, 'draft', 'the marked one stays');
  assert.equal(p.invoiceStays.inv1.twin, 'trvH1', 'the line’s own record keeps its price and is no second stay');
  assert.equal(p.invoiceStays.trvH1.from, 'line');
  const again = hs.planInvoiceStays({ booking: { ...both, ops: { trvH1: { status: 'checkedIn' } },
    ...p.header, components: p.components, invoiceStays: p.invoiceStays }, invoice: inv, number: N, doc: 'i1' });
  assert.equal(again.changed, false);
});

test('a hotel service the desk had cancelled is not brought back beside its cancelled record', () => {
  const inv = invoice(N, [hotelLine(), hotelLine({ hotel: 'Sample Garden' })]);
  const b = older(inv); b.components[0].status = 'cancelled';
  const p = meet(inv, b);
  assert.deepEqual(standing(p).map((c) => c.id), ['inv2']);
  assert.equal(p.components.length, 2);
  assert.deepEqual(p.components[0], b.components[0], 'left as it is');
  // The same on a booking staff made: its own cancelled service, its other hotel.
  const staff = { number: 'MF-BKG-1', stage: 'confirmed', tasks: [], components: [
    { id: 'c1', kind: 'hotel', status: 'cancelled', startAt: '2027-01-09T19:00:00.000Z', fields: { hotelName: 'Sample Towers' } },
    { id: 'c2', kind: 'hotel', status: 'draft', startAt: '2027-01-09T19:00:00.000Z', fields: { hotelName: 'Sample Garden' } }] };
  assert.deepEqual(standing(meet(inv, staff)).map((c) => c.id), ['c2']);
});

/** A booking of the desk with these hotels: [id, hotel, day, more]. */
const made = (...hotels) => ({ number: 'MF-BKG-1', stage: 'confirmed', tasks: [], components: hotels.map(([id, hotelName, at, o = {}]) => ({
  id, kind: 'hotel', status: 'draft', supplierRef: '', startAt: new Date(`${at}T00:00:00+05:00`).toISOString(), fields: { hotelName }, ...o })) });

test('the first meeting with a booking of the desk: what is the same stay, and what nobody can know', () => {
  const met = (booking, ...items) => {
    const p = meet(invoice(N, items), booking);
    return [standing(p).map((c) => c.id), Object.fromEntries(Object.entries(p.invoiceStays).map(([id, l]) => [id, l.at]))];
  };
  const [royal, other] = [hotelLine({ hotel: 'Royal Tower', hcn: 'H-77' }), hotelLine({ hotel: 'Sample Inn' })];
  assert.deepEqual(met(made(['c1', 'Clock Royal', '2027-01-10', { supplierRef: 'H-77' }], ['c2', 'Sample Plaza', '2027-03-01']), other, royal),
    [['c1', 'c2', 'inv1'], { c1: 1, inv1: 0 }], 'the same confirmation number, though the hotel is typed in two ways');
  assert.deepEqual(met(made(['c1', 'Clock Royal', '2027-01-11']), hotelLine({ hotel: 'Royal Tower' })), [['c1'], { c1: 0 }],
    'the only hotel of both, within a day');
  assert.deepEqual(met(made(['c1', 'Clock Royal', '2027-01-12']), hotelLine({ hotel: 'Royal Tower' })), [['c1', 'inv1'], { inv1: 0 }],
    'two days apart: another stay');
  assert.deepEqual(met(made(['c1', 'Clock Royal', '2027-01-10'], ['c2', 'Sample Plaza', '2027-01-10']), hotelLine({ hotel: 'Royal Tower' })),
    [['c1', 'c2', 'inv1'], { inv1: 0 }], 'one of two: nobody guesses');
  assert.deepEqual(met(made(['c1', 'Sample Towers', '2027-01-10', { status: 'cancelled' }], ['c2', 'Sample Towers', '2027-01-10']), hotelLine()),
    [['c2'], { c2: 0 }], 'a cancelled service beside the one that stands: it is the one that stands');
  const booking = made(['c1', 'Sample Towers', '2027-01-10']);
  assert.equal(meet(invoice(N, [{ title: 'Hotel Makkah five nights', qty: 1, unitPkr: 5000 }]), booking).changed, false,
    'a hotel line without a date adds nothing to it');
});

test('an older copy whose hotel ends at once: its quantity does not stay behind as guests either', () => {
  const inv = invoice(N, [sixty('person'), visaLine()]);
  const ended = (now, mode) => { const [c] = meet(now, older(inv), mode).components; return [c.status, c.pax]; };
  assert.deepEqual(ended(invoice(N, [visaLine()])), ['cancelled', 0], 'taken off the invoice');
  assert.deepEqual(ended(inv, 'cancelled'), ['cancelled', 0], 'the invoice was cancelled');
});

test('two stays the desk made in one hotel, one of them in the house: each line finds its own, also when it is billed alone', () => {
  const stay = (id, { from, adults, room }) => ({ id, kind: 'hotel', status: 'draft', supplierRef: '', startAt: new Date(`${from}T00:00:00+05:00`).toISOString(),
    endAt: new Date('2027-01-18T00:00:00+05:00').toISOString(), fields: { hotelName: 'Sample Towers', roomType: room, adults: String(adults) } });
  const line = (o, hcn) => hotelLine({ ...o, to: '2027-01-18', hcn });
  const quad = { from: '2027-01-12', adults: 10, room: 'Quad' };
  for (const [why, other] of [['a day later', { ...quad, from: '2027-01-13', adults: 5 }], ['fewer guests', { ...quad, adults: 5 }],
    ['another room', { ...quad, room: 'Double' }]]) {
    // The ten are in the house when the invoice meets the booking.
    const b = { number: 'MF-BKG-1', stage: 'confirmed', tasks: [], components: [stay('c1', other), stay('c2', quad)], ops: { c2: { status: 'checkedIn' } } };
    const numbers = (...items) => { const p = meet(invoice(N, items), b);
      return [p.events.map((e) => [e.id, e.what]), p.components.map((c) => c.supplierRef)]; };
    const both = [[['c1', 'linked'], ['c2', 'linked']], ['H-O', 'H-Q']];
    for (const items of [[line(other, 'H-O'), line(quad, 'H-Q')], [line(quad, 'H-Q'), line(other, 'H-O')]]) {
      const [events, refs] = numbers(...items);
      assert.deepEqual([events.sort(), refs], both, why);
    }
    assert.deepEqual(numbers(line(other, 'H-O')), [[['c1', 'linked']], ['H-O', '']], `${why}: billed alone`);
    assert.deepEqual(numbers(line(quad, 'H-Q')), [[['c2', 'linked']], ['', 'H-Q']], `${why}: the one in the house alone`);
  }
});

test('lines an older copy no longer has are cancelled; one somebody worked on is flagged', () => {
  const was = invoice(N, [hotelLine(), hotelLine({ hotel: 'Sample Garden' }), hotelLine({ hotel: 'Sample Inn' })]);
  const b = older(was); b.components[1].status = 'confirmed';
  const p = meet(invoice(N, [hotelLine({ hotel: 'Sample Inn' })]), b);
  assert.deepEqual(p.components.map((c) => c.status), ['cancelled', 'confirmed', 'draft']);
  assert.deepEqual([p.invoiceStays.inv1.gone, p.invoiceStays.inv2.kept, p.invoiceStays.inv3.gone],
    ['removed', 'desk', undefined]);
});

test('old papers print a day early: the booking’s own day stands and nothing is flagged', () => {
  const f = json('hotelstays.fixtures.json').find((x) => /printed one day early/.test(x.name));
  const staff = { number: 'MF-BKG-1', stage: 'confirmed', tasks: [], components: [
    { id: 'c1', kind: 'hotel', status: 'confirmed', startAt: '2027-01-09T19:00:00.000Z', endAt: '2027-01-14T19:00:00.000Z',
      fields: { hotelName: 'Sample Towers', city: 'Makkah' } }] };
  const p = meet(invoice(N, f.items), staff);
  assert.deepEqual(standing(p).map((c) => [c.id, told(c).in]), [['c1', '2027-01-10']]);
  assert.equal(p.invoiceStays.c1.says, undefined);
});

test('a stay of an invoice that no longer stands is free for the next one, also when its cancel was not heard', () => {
  const staff = { number: 'MF-BKG-1', stage: 'confirmed', invoiceNumber: 'MF-INV-OLD', tasks: [], components: [
    { id: 'c1', kind: 'hotel', status: 'draft', startAt: '2027-01-09T19:00:00.000Z', fields: { hotelName: 'Sample Towers' } }],
  invoiceStays: { c1: { invoice: 'MF-INV-OLD', from: 'line', at: 0, sell: 1, seen: {} } } };
  const plan = (over) => hs.planInvoiceStays({ booking: staff, invoice: invoice(N, [hotelLine()]), number: N, over });
  assert.deepEqual(standing(plan('MF-INV-OLD')).map((c) => c.id), ['c1']);
  assert.deepEqual(standing(plan('')).map((c) => c.id), ['c1', 'inv1'], 'a live invoice’s stay is not taken');
});

// ── 5. The dates of a booking ──────────────────────────────────────────

for (const f of json('rollup.fixtures.json')) {
  test(`dates as the console works them out: ${f.name}`, () => {
    const tasks = hs.moveTasks(f.tasks, f.components);
    assert.deepEqual({ ...hs.rollUpDates({ ...f, tasks }, Date.parse(f.now)),
      dueAt: tasks.filter((t) => t.dueAt).map((t) => t.dueAt) }, f.want);
  });
}

// ── 6. The writer: reads, races, repeats ───────────────────────────────

const world = (invoices = {}, more = {}) => hotelWorld({ invoices, confirmedBookings: {}, ...more });
const count = async (w, args) => {
  w.reset();
  const out = await hs.syncInvoiceStays(w.db, { now: NOW, by: mail('sales'), ...args });
  return { ...out, reads: w.meter.reads, writes: w.meter.writes };
};

test('the reads of a sync, case by case', async () => {
  const posted = (id, i) => ({ title: `Sample House ${i}, Makkah — Adeel Sample`, qty: 1, unitPkr: 1000 + i, postingRowId: id,
    details: [{ l: 'Hotel', v: `Sample House ${i}` }, { l: 'Check-in', v: '2027-01-10' }, { l: 'Check-out', v: '2027-01-12' }] });
  const w = world({ i1: invoice(N, [hotelLine()]), i2: invoice('MF-INV-P', [posted('r1', 1), posted('r2', 2)]) },
    { postingRows: Object.fromEntries(['r1', 'r2'].map((id) => [id, { posting: { invoice: 'MF-INV-P' }, cost: { vendorName: 'Sample Supplier' } }])) });
  const table = {};
  const note = (name, r) => { table[name] = [r.reads, r.writes]; };
  note('a new invoice', await count(w, { number: N }));
  note('the same again', await count(w, { number: N }));
  note('the same again, by its document', await count(w, { id: 'i1' }));
  w.at('invoices/i1').items = [hotelLine({ to: '2027-01-18' })];
  note('a changed date', await count(w, { number: N }));
  w.at('invoices/i1').status = 'cancelled';
  note('cancelled', await count(w, { number: N }));
  note('cancelled, again', await count(w, { number: N }));
  note('two posted rows', await count(w, { number: 'MF-INV-P' }));
  note('two posted rows, again', await count(w, { number: 'MF-INV-P' }));
  note('no such invoice', await count(w, { number: 'MF-INV-NONE' }));
  assert.deepEqual(table, { 'a new invoice': [3, 2], 'the same again': [2, 0],
    'the same again, by its document': [3, 0], 'a changed date': [2, 2], cancelled: [4, 2],
    'cancelled, again': [2, 0], 'two posted rows': [5, 2], 'two posted rows, again': [2, 0],
    'no such invoice': [1, 0] });
});

test('a sync writes the booking and its history, and nothing else', async () => {
  const w = world({ i1: invoice(N, [hotelLine()]) }, { finTxns: { t: { a: 1 } }, bookingCosts: { [B]: { components: {} } },
    postingRows: { r: { b: 2 } } });
  const books = () => w.text('invoices', 'finTxns', 'bookingCosts', 'postingRows');
  const before = books();
  await count(w, { number: N });
  w.at(`confirmedBookings/${B}`).ops = { inv1: { status: 'checkedIn', day: '2027-01-10' } };
  w.at('invoices/i1').items = [visaLine()];
  const marks = JSON.stringify(w.at(`confirmedBookings/${B}`).ops);
  const books2 = books();
  await count(w, { number: N });
  assert.equal(books(), books2);
  assert.equal(before.length > 0, true);
  assert.equal(JSON.stringify(w.at(`confirmedBookings/${B}`).ops), marks);
  assert.deepEqual([...w.db.store.keys()].map((k) => k.split('/')[0]).filter((c, i, a) => a.indexOf(c) === i).sort(),
    ['bookingCosts', 'confirmedBookings', 'finTxns', 'invoices', 'postingRows']);
});

test('the first invoice of a booking was cancelled and nobody heard: the next one takes over its stay', async () => {
  const staff = { ...made(['c1', 'Sample Towers', '2027-01-10']), number: 'MF-BKG-S', invoiceNumber: 'MF-INV-OLD',
    invoiceStays: { c1: { invoice: 'MF-INV-OLD', from: 'line', at: 0, sell: 1, seen: {} } } };
  const w = world({ i0: invoice('MF-INV-OLD', [hotelLine()], { status: 'cancelled' }),
    i1: invoice(N, [hotelLine()], { bookingNumber: 'MF-BKG-S' }) }, { confirmedBookings: { 'MF-BKG-S': staff } });
  await count(w, { number: N });
  const b = w.at('confirmedBookings/MF-BKG-S');
  assert.deepEqual(standing(b).map((c) => c.id), ['c1'], 'no second stay beside it');
  assert.equal(b.invoiceStays.c1.invoice, N);
});

test('what no machine decides: a number that is taken, a closed copy, a quotation with two bookings', async () => {
  // The copy's number belongs to a booking that names another invoice.
  let w = world({ i1: invoice(N, [hotelLine()]) }, { confirmedBookings: { [B]: { ...made(), number: B, invoiceNumber: 'MF-INV-OTHER' } } });
  let before = w.text();
  assert.deepEqual([(await count(w, { number: N })).note, w.text() === before], ['the number is taken', true]);
  // The staff booking is the record; the old copy is closed and stays as it is.
  w = world({ i1: invoice(N, [hotelLine()]) });
  await count(w, { number: N });
  w.at(`confirmedBookings/${B}`).stage = 'cancelled';
  before = JSON.stringify(w.at(`confirmedBookings/${B}`));
  w.put('confirmedBookings/MF-BKG-S', { ...made(['c1', 'Sample Towers', '2027-01-10']), invoiceNumber: N });
  assert.equal((await count(w, { number: N })).number, 'MF-BKG-S');
  assert.equal(JSON.stringify(w.at(`confirmedBookings/${B}`)), before);
  // Two bookings of one quotation, or one that is invoiced already: not taken over.
  const quoted = (o) => ({ ...made(['c1', 'Sample Towers', '2027-01-10']), quotationNumber: 'Q-1', ...o });
  for (const [name, bookings] of Object.entries({ two: { S1: quoted(), S2: quoted() },
    invoiced: { S1: quoted({ invoiceNumber: 'MF-INV-OTHER' }) }, closed: { S1: quoted({ stage: 'completed' }) } })) {
    w = world({ i1: invoice(N, [hotelLine()], { quotationNumber: 'Q-1' }) }, { confirmedBookings: bookings });
    const r = await count(w, { number: N });
    assert.deepEqual([r.created, r.number], [true, B], name);
    for (const [id, b] of Object.entries(bookings)) assert.deepEqual(w.at(`confirmedBookings/${id}`), b, `${name}: ${id}`);
  }
});

test('two hundred posted rows: one booking well under the limit of a document, twice the same', async () => {
  const items = Array.from({ length: 200 }, (_, i) => ({ title: `Sample House ${i}, Makkah — Adeel Sample ${i % 7}`, qty: 1,
    unitPkr: 1000 + i, postingRowId: `r${i}`, details: [['Guest name', 'Adeel Sample'], ['Hotel', `Sample House ${i}`],
      ['City', 'Makkah'], ['Check-in', '2027-01-10'], ['Check-out', '2027-01-15'], ['Rooms', '2'], ['Guests', '5'],
      ['Room type', 'Quad'], ['Confirmation number', `HCN-${i}`]].map(([l, v]) => ({ l, v })) }));
  const w = world({ i1: invoice(N, items) });
  await count(w, { number: N });
  const b = w.at(`confirmedBookings/${B}`);
  assert.equal(standing(b).length, 200);
  assert.ok(JSON.stringify(b).length < 200000, `${JSON.stringify(b).length} bytes of 1,048,576`);
  assert.ok(JSON.stringify(w.timeline(B)[0]).length < 5000, 'a new booking’s history repeats nothing');
  // The console saves the invoice without the rows' ids; one line is gone.
  w.at('invoices/i1').items = items.slice(1).map(({ postingRowId, ...x }) => x);
  const at = Date.now();
  await count(w, { number: N });
  assert.ok(Date.now() - at < 1500, `${Date.now() - at} ms`);
  assert.equal(standing(w.at(`confirmedBookings/${B}`)).length, 199);
  assert.equal((await count(w, { number: N })).changed, false);
});

test('ten syncs of one invoice at the same moment: one booking, one stay, one entry', async () => {
  const w = world({ i1: invoice(N, [hotelLine()]) });
  const all = await Promise.all(Array.from({ length: 10 }, () => hs.syncInvoiceStays(w.db, { number: N, now: NOW })));
  assert.equal(all.filter((r) => r.created).length, 1);
  assert.equal(w.all('confirmedBookings').length, 1);
  assert.equal(w.timeline(B).length, 1);
});

test('tasks counted from the check-in move with it; a date somebody typed does not', async () => {
  const w = world({ i1: invoice(N, [hotelLine()]) });
  await count(w, { number: N });
  const b = w.at(`confirmedBookings/${B}`);
  const task = (code, o = {}) => ({ code: `inv1:${code}`, title: code, componentId: 'inv1', state: 'pending',
    anchor: 'serviceStart', offsetHours: -72, dueAt: '2027-01-06T19:00:00.000Z', ...o });
  b.tasks = [task('voucher'), task('confirm', { dueOverridden: true })];
  w.at('invoices/i1').items = [hotelLine({ from: '2027-01-12', to: '2027-01-15' })];
  await count(w, { number: N });
  assert.deepEqual(w.at(`confirmedBookings/${B}`).tasks.map((t) => t.dueAt),
    ['2027-01-08T19:00:00.000Z', '2027-01-06T19:00:00.000Z']);
  assert.equal(w.at(`confirmedBookings/${B}`).nextDeadlineAt, '2027-01-06T19:00:00.000Z');
});

test('the history says what, where from, where to and who, in plain words', async () => {
  const w = world({ i1: invoice(N, [hotelLine({ guests: ['Adeel Sample'] }), hotelLine({ hotel: 'Sample Garden' })]) });
  await count(w, { number: N });
  w.at('invoices/i1').items = [hotelLine({ guests: ['Adeel Sample', 'Sana Sample'], to: '2027-01-17' }),
    hotelLine({ hotel: 'Sample Inn', from: '2027-02-01', to: '2027-02-03' }), hotelLine({ hotel: 'Sample Plaza', from: '2027-02-03', to: '2027-02-05' })];
  w.at('invoices/i1').customerName = 'Sana Sample';
  await count(w, { number: N });
  const [made, e] = w.timeline(B);
  assert.deepEqual([made.what, made.detail, made.changes, made.componentIds],
    ['Booking created', `From invoice ${N}`, [], ['inv1', 'inv2']]);
  assert.equal(e.what, `Hotel stays updated from invoice ${N}`);
  assert.equal(e.detail, 'Customer Adeel Sample › Sana Sample; ' +
    `Sample Towers: changed from invoice ${N} (Check-out 15 Jan 2027 › 17 Jan 2027 · Guest names Adeel Sample › Adeel Sample, Sana Sample); ` +
    `Sample Inn: changed from invoice ${N} (Hotel Sample Garden › Sample Inn · Check-in 10 Jan 2027 › 1 Feb 2027 · Check-out 15 Jan 2027 › 3 Feb 2027); ` +
    `Sample Plaza: added from invoice ${N}`);
  assert.deepEqual([e.by, e.at, e.invoice], [mail('sales'), NOW.toISOString(), N]);
  assert.ok(!JSON.stringify(w.timeline(B)).includes('\u2192'), 'no old arrow');
});

// ── 7. The half-hour check of the server ───────────────────────────────

const many = (n, o = {}) => {
  const invoices = {}; const confirmedBookings = {};
  for (let i = 0; i < n; i += 1) {
    const number = `MF-INV-20261201-${String(i).padStart(4, '0')}`;
    invoices[`i${i}`] = invoice(number, [visaLine(1000 + i)], { createdAt: new Date(Date.UTC(2026, 11, 1) + i * 60000).toISOString() });
    confirmedBookings[number.replace('INV', 'BKG')] = { ...ib.bookingOf(invoices[`i${i}`], '2026-12-01T00:00:00.000Z'), ...o };
  }
  return hotelWorld({ invoices, confirmedBookings });
};

test('500 invoices and 500 bookings: 1,000 reads once a day, then one a run', async () => {
  const w = many(500);
  const run = async (at) => { w.reset(); const r = await ib.runInvoiceBookingSweep(w.db, { now: new Date(at) }); return [w.meter.reads, r.made, r.caught]; };
  const start = Date.parse('2026-12-21T05:00:00.000Z');
  assert.deepEqual(await run(start), [1000, 0, 0], 'after a start (2,502 before)');
  let day = 1000;
  for (let i = 1; i < 28; i += 1) { const [reads] = await run(start + i * 1800000); assert.equal(reads, 1); day += reads; }
  assert.deepEqual(await run(Date.parse('2026-12-21T19:30:00.000Z')), [1000, 0, 0], 'the next day in Pakistan');
  assert.ok(day < 1100);
});

test('an invoice whose own call was missed gets its booking within the half hour, a changed one the next day', async () => {
  const w = world({ i1: invoice(N, [hotelLine()], { createdAt: '2026-12-21T05:10:00.000Z' }) });
  const run = (at) => ib.runInvoiceBookingSweep(w.db, { now: new Date(at) });
  await run('2026-12-21T05:00:00.000Z');
  assert.equal(standing(w.at(`confirmedBookings/${B}`)).length, 1, 'made at the start');
  const second = 'MF-INV-20261221-0002';
  w.put('invoices/i2', invoice(second, [hotelLine()], { createdAt: '2026-12-21T05:20:00.000Z' }));
  assert.deepEqual(await run('2026-12-21T05:30:00.000Z'), { ok: true, made: 1, caught: 0 });
  assert.equal(w.timeline(second.replace('INV', 'BKG'))[0].by, 'automatic check');
  w.at('invoices/i1').items = [hotelLine({ to: '2027-01-20' })];
  assert.deepEqual(await run('2026-12-21T06:00:00.000Z'), { ok: true, made: 0, caught: 0 }, 'looked at once a day');
  assert.deepEqual(await run('2026-12-22T05:00:00.000Z'), { ok: true, made: 0, caught: 1 });
  assert.equal(told(standing(w.at(`confirmedBookings/${B}`))[0]).out, '2027-01-20');
  w.at('invoices/i1').status = 'cancelled';
  await run('2026-12-23T05:00:00.000Z');
  assert.equal(standing(w.at(`confirmedBookings/${B}`)).length, 0);
});

test('a booking from before this build is left to its next save or to the repair', async () => {
  const inv = invoice(N, [hotelLine()]);
  const w = world({ i1: inv }); w.put(`confirmedBookings/${B}`, older(inv));
  const before = w.text('confirmedBookings');
  await ib.runInvoiceBookingSweep(w.db, { now: NOW });
  assert.equal(w.text('confirmedBookings'), before);
});

test('a booking the desk has closed is left alone, and costs the check nothing', async () => {
  const w = world({ i1: invoice(N, [hotelLine()]) });
  await count(w, { number: N });
  w.at(`confirmedBookings/${B}`).stage = 'completed';
  w.at('invoices/i1').items = [hotelLine({ to: '2027-01-20' })];
  const before = w.text(); w.reset();
  assert.equal((await ib.runInvoiceBookingSweep(w.db, { now: NOW })).caught, 0);
  assert.deepEqual([w.text() === before, w.meter.reads], [true, 2], 'the invoice and its booking, nothing more');
});

test('a booking of the desk names the invoice later: its stays go there first, then the copy goes', async () => {
  for (const [name, change, want] of [
    ['nobody touched the copy', () => {}, { copy: false, staff: ['inv1'] }],
    // A mark on the board does not move the booking's saved time.
    ['a guest was checked in on it', (b) => { b.ops = { inv1: { status: 'checkedIn', day: '2027-01-10' } }; }, { copy: true, staff: ['inv1'] }],
    ['somebody has saved it', (b) => { b.updatedAt = '2026-12-21T10:00:00.000Z'; }, { copy: true, staff: ['inv1'] }],
    ['the desk has closed its own booking', (_, s) => { s.stage = 'cancelled'; }, { copy: false, staff: [] }]]) {
    const w = world({ i1: invoice(N, [hotelLine()]) });
    await count(w, { number: N });
    w.put('confirmedBookings/MF-BKG-S', { ...made(), number: 'MF-BKG-S', invoiceNumber: N });
    change(w.at(`confirmedBookings/${B}`), w.at('confirmedBookings/MF-BKG-S'));
    const run = (at) => ib.runInvoiceBookingSweep(w.db, { now: new Date(at) });
    await run('2026-12-22T05:00:00.000Z');
    const copy = w.at(`confirmedBookings/${B}`);
    assert.equal(!!copy, want.copy, name);
    assert.deepEqual(standing(w.at('confirmedBookings/MF-BKG-S')).map((c) => c.id), want.staff, name);
    if (/checked in/.test(name)) {
      assert.deepEqual([copy.ops.inv1.status, copy.invoiceStays.inv1.gone, copy.invoiceStays.inv1.kept], ['checkedIn', 'moved', 'desk'],
        'the mark is kept, and the desk is told');
    }
    if (/saved/.test(name)) assert.equal(standing(copy).length, 0, 'the stay is on the board once');
    const before = w.text();
    await run('2026-12-23T05:00:00.000Z');
    assert.equal(w.text(), before, `${name}: the next day there is nothing to do`);
  }
  // Its stays had already gone to the desk's booking with a save: the copy goes with the next check.
  const w = world({ i1: invoice(N, [hotelLine()]) });
  await count(w, { number: N });
  w.put('confirmedBookings/MF-BKG-S', { ...made(), number: 'MF-BKG-S', invoiceNumber: N });
  await count(w, { number: N });
  assert.equal(w.at(`confirmedBookings/${B}`).components[0].status, 'cancelled');
  await ib.runInvoiceBookingSweep(w.db, { now: NOW });
  assert.equal(w.at(`confirmedBookings/${B}`), undefined, 'the program’s own cancel is nobody’s work');
  // No machine knows whose sale this is: the stay stays where it is.
  const x = world({ i1: invoice(N, [hotelLine()]), i2: invoice('MF-INV-OTHER', [visaLine()]) });
  await count(x, { number: N });
  x.at('invoices/i1').bookingNumber = 'MF-BKG-X';
  x.put('confirmedBookings/MF-BKG-X', { ...made(), number: 'MF-BKG-X', invoiceNumber: 'MF-INV-OTHER' });
  x.put('confirmedBookings/MF-BKG-S', { ...made(), number: 'MF-BKG-S', invoiceNumber: N });
  await ib.runInvoiceBookingSweep(x.db, { now: NOW });
  assert.equal(standing(x.at(`confirmedBookings/${B}`)).length, 1);
});

test('two live invoices with one number: the check touches neither, and asks nothing about them', async () => {
  const w = world({ i1: invoice(N, [hotelLine()]), i2: invoice(N, [hotelLine({ hotel: 'Sample Inn' })]) });
  w.reset();
  assert.deepEqual(await ib.runInvoiceBookingSweep(w.db, { now: NOW }), { ok: true, made: 0, caught: 0 });
  assert.equal(w.all('confirmedBookings').length, 0);
  assert.equal(w.meter.reads, 3, 'the two invoices, and no booking of them');
});

test('an invoice that came a little late is found: the check looks an hour back', async () => {
  const w = world({ i1: invoice(N, [visaLine()], { createdAt: '2026-12-21T04:00:00.000Z' }) });
  const run = (at) => ib.runInvoiceBookingSweep(w.db, { now: new Date(at) });
  await run('2026-12-21T05:00:00.000Z');
  // Its computer's clock was slow, or its save took long: made before the last look, there after it.
  w.put('invoices/i2', invoice('MF-INV-20261221-0002', [hotelLine()], { createdAt: '2026-12-21T04:15:00.000Z' }));
  assert.equal((await run('2026-12-21T05:30:00.000Z')).made, 1);
});

test('the check when one invoice fails, and when the allowance is used up', async () => {
  const w = world(Object.fromEntries([1, 2, 3].map((i) => [`i${i}`, invoice(`MF-INV-20261221-000${i}`, [hotelLine()])])));
  const run = w.db.runTransaction; const errors = []; let fail = null; let n = 0;
  w.db.runTransaction = (fn) => { n += 1; return n === 2 && fail ? Promise.reject(new Error(fail)) : run(fn); };
  const check = () => { n = 0; w.reset(); return ib.runInvoiceBookingSweep(w.db, { now: NOW,
    log: { info() {}, error: (m, f) => errors.push([m, f.id]) } }); };
  fail = '8 RESOURCE_EXHAUSTED: Quota exceeded.';
  await assert.rejects(check(), /RESOURCE_EXHAUSTED/, 'the cron holds everything back until tomorrow');
  assert.equal(w.all('confirmedBookings').length, 1);
  fail = 'the connection was cut';
  assert.equal((await check()).made, 1, 'nothing was remembered: all are looked at again, one fails');
  assert.deepEqual(errors, [['invoice not checked', 'i3']]);
  fail = null;
  await check();
  assert.ok(w.meter.reads < 4, 'the one that failed waits for tomorrow, or for its next save');
});

test('forty lines of any kind, and every hotel after them', () => {
  const kinds = (items) => ib.bookingOf(invoice(N, items), 'x').components.map((c) => c.kind);
  assert.equal(kinds(Array(45).fill(visaLine())).length, 40, 'as before');
  assert.deepEqual(kinds([...Array(45).fill(visaLine()), hotelLine()]).slice(39), ['visa', 'hotel']);
  assert.equal(kinds(Array.from({ length: 45 }, (_, i) => hotelLine({ hotel: `Sample House ${i}` }))).length, 45);
});

// ── 8. A confirmation number, one number everywhere ────────────────────

test('a confirmation number written on a booking never undoes a sync that landed in between', async () => {
  const { syncHcn } = require('../../functions/hcn-link.js');
  const w = world({ i1: invoice(N, [hotelLine()]) });
  await count(w, { number: N });
  w.at(`confirmedBookings/${B}`).components[0].supplierRef = 'H-7';
  // While the numbers are being compared, the invoice's dates change and are synced.
  const real = w.db.collection.bind(w.db); let once = true;
  const db = { ...w.db, collection: (name) => real(name), batch: () => w.db.batch(),
    runTransaction: async (fn) => {
      if (once) {
        once = false;
        w.at('invoices/i1').items = [hotelLine({ to: '2027-01-19' })];
        await hs.syncInvoiceStays(w.db, { number: N, now: NOW });
      }
      return w.db.runTransaction(fn);
    } };
  await syncHcn(db, { booking: B, from: 'booking', now: NOW });
  const c = w.at(`confirmedBookings/${B}`).components[0];
  assert.deepEqual([told(c).out, told(c).hcn], ['2027-01-19', 'H-7'], 'the new date and the number');
  assert.equal(w.at('invoices/i1').items[0].details.find((d) => /HCN/.test(d.l)).v, 'H-7');
  assert.equal(w.at('invoices/i1').items[0].details.find((d) => d.l === 'Check-out').v, '19 Jan 2027',
    'the invoice’s new line is not put back either');
});

// ── 9. What the reviews of 23 December found ───────────────────────────

/** The desk's own booking with every hotel of these lines; the invoice is raised from it. */
const staffOf = (items) => {
  const d = desk(items);
  d.b = { number: 'MF-BKG-1', stage: 'confirmed', tasks: [], components: d.stays.map((c, i) => ({ ...c, id: `c${i + 1}`,
    status: 'draft', fields: { ...c.fields, title: undefined } })) };
  d.sync();
  return d;
};

test('an agent’s group in one hotel on the same days: a mark never moves to another guest', () => {
  const g = (name, hcn = '', o = {}) => hotelLine({ guests: [name], hcn, room: 'Quad', ...o });
  const [a, b, c, d] = [g('Adeel Sample', 'H-A'), g('Sana Tester', 'H-B'), g('Omar Fiction', 'H-C'), g('Bilal Example', 'H-D')];
  const who = (e) => e.stays.map((x) => [x.id, told(x).guests, told(x).hcn]);
  const others = [['inv2', 'Sana Tester', 'H-B'], ['inv3', 'Omar Fiction', 'H-C'], ['inv4', 'Bilal Example', 'H-D']];
  for (const saves of [[[b, c], [b, c, d]], [[b, c, d]], [[d, b, c]]]) { // in two saves, in one, in his place
    const e = desk([a, b, c]);
    e.checkIn('inv1');
    for (const s of saves) e.save(s);
    assert.deepEqual(who(e), [['inv1', 'Adeel Sample', 'H-A'], ...others]);
    assert.deepEqual([e.link('inv1').gone, e.link('inv1').kept], ['removed', 'desk'], 'flagged');
  }
  // Another hotel from the next day, in a later save: the only line, and the only stay left over.
  let e = desk([a, visaLine()]);
  e.checkIn('inv1');
  e.save([visaLine()]);
  e.save([visaLine(), g('Omar Fiction', '', { hotel: 'Sample Plaza', city: 'Madinah', from: '2027-01-11', to: '2027-01-14' })]);
  assert.deepEqual(e.stays.map((x) => [told(x).hotel, told(x).guests, told(x).hcn]),
    [['Sample Towers', 'Adeel Sample', 'H-A'], ['Sample Plaza', 'Omar Fiction', '']]);
  // The invoice was cancelled and stands again for another guest: the desk's cancel was the first one's.
  e = desk([a]);
  e.stay('inv1').status = 'cancelled';
  e.sync('cancelled');
  e.save([d]);
  assert.deepEqual(who(e), [['inv2', 'Bilal Example', 'H-D']]);
});

test('the same guest typed anew, a guest the desk changed itself, or the same confirmation number: one stay', () => {
  const g = (name, o = {}) => hotelLine({ guests: [name], hcn: 'H-A', ...o });
  const kept = (e) => [e.stays.map((x) => x.id), e.link('inv1').gone, e.b.ops.inv1.status];
  for (const [why, name, o] of [['a longer name', 'Adeel Sample Khan', { hcn: '' }], ['as an airline writes it', 'SAMPLE/ADEEL MR', { hcn: '' }],
    ['the number is the same', 'Bilal Example', {}], ['the number is the same, on another day', 'Bilal Example', { from: '2027-01-11' }]]) {
    const e = desk([g('Adeel Sample')]);
    e.checkIn('inv1');
    e.save([g(name, o)]);
    assert.deepEqual(kept(e), [['inv1'], undefined, 'checkedIn'], why);
  }
  // The desk changed the guest on the booking, and the invoice was refreshed from it, later with other days.
  for (const saves of [[{}], [{ to: '2027-01-17' }], [{ from: '2027-01-11' }], [{}, { from: '2027-01-11' }]]) {
    const e = desk([g('Adeel Sample', { hcn: '' })]);
    e.checkIn('inv1');
    e.stay('inv1').fields.travellers = 'Bilal Example';
    for (const o of saves) e.save([g('Bilal Example', { hcn: '', ...o })]);
    assert.deepEqual(kept(e), [['inv1'], undefined, 'checkedIn'], JSON.stringify(saves));
  }
});

test('two equal rooms priced by age, the second family’s adults corrected in the description: both stays stand', () => {
  const at = 'Hotel · Sample Towers, Makkah, Quad · 10 Jan 2027 to 15 Jan 2027';
  const room = (name, hcn) => [{ title: `${at} · 2 adults (per adult)`, qty: 2, unitPkr: 137,
    details: hotelLine({ room: 'Quad', guests: [name], adults: 2, children: 1, hcn }).details },
  { title: `${at} · 1 child (per child)`, qty: 1, unitPkr: 100 }];
  const [one, two] = [room('Adeel Sample', 'H-1'), room('Omar Fiction', 'H-2')];
  // The console drops the facts of a line whose description is typed anew.
  const typedAnew = (n) => ({ title: `${at} · ${n} adults (per adult)`, qty: n, unitPkr: 137 });
  for (const start of [desk, staffOf]) {
    for (const n of [3, 2]) { // corrected, or typed again as it was
      const d = start([...one, ...two]);
      const ids = d.stays.map((c) => c.id);
      assert.equal(ids.length, 2);
      const p = d.save([...one, typedAnew(n), two[1]]);
      assert.deepEqual(p.events, [], `${n} adults: nothing is added, ended or flagged`);
      assert.deepEqual(d.stays.map((c) => [c.id, told(c).guests, told(c).hcn, c.fields.adults, c.fields.children]),
        [[ids[0], 'Adeel Sample', 'H-1', '2', '1'], [ids[1], 'Omar Fiction', 'H-2', String(n), '1']]);
      // The first family's line typed anew as well: still two.
      d.save([typedAnew(2), one[1], typedAnew(n), two[1]]);
      assert.deepEqual(d.stays.map((c) => [c.id, told(c).guests]), [[ids[0], 'Adeel Sample'], [ids[1], 'Omar Fiction']]);
    }
  }
});

test('a confirmation number is its hotel’s and its guests’: it does not stay behind for others', () => {
  const [towers, garden] = [hotelLine({ hcn: 'HCN-7' }), hotelLine({ hotel: 'Sample Garden' })];
  for (const start of [desk, staffOf]) {
    for (const saves of [[[garden]], ...(start === desk ? [[[], [garden]]] : [])]) { // in one save, in two
      const d = start([towers]);
      for (const s of saves) d.save(s);
      assert.deepEqual(d.stays.map((c) => [told(c).hotel, told(c).hcn]), [['Sample Garden', '']]);
      assert.deepEqual(d.last.plan.changes.filter((c) => c.field === 'hcn').map((c) => [c.from, c.to]), [['HCN-7', '']]);
      assert.match(hs.timelineEntry({ number: N, plan: d.last.plan, by: 'x', at: 'y' }).detail, /Confirmation no\. HCN-7 › none/);
      assert.equal(d.sync().changed, false, 'once');
      d.save([hotelLine({ hotel: 'Sample Garden', hcn: 'G-1' })]);
      assert.equal(told(d.stays[0]).hcn, 'G-1', 'its own number, when it comes');
    }
  }
  // The guest left and another one is sold his room: the hotel has not confirmed him.
  for (const saves of [[[], ['Bilal Example']], [['Bilal Example']]]) {
    const d = desk([hotelLine({ guests: ['Adeel Sample'], hcn: 'H-A' })]);
    for (const guests of saves) d.save(guests.length ? [hotelLine({ guests })] : []);
    assert.deepEqual(d.stays.map((c) => [told(c).guests, told(c).hcn]), [['Bilal Example', '']]);
  }
});

test('a confirmation number stays while the hotel does: the number left out, the name written longer, a guest in the house', () => {
  const at = (name) => `Hotel · ${name}, Makkah · Quad · 10 Jan 2027 › 15 Jan 2027 · 5 nights × 1 room`;
  const old = hotelLine({ hotel: 'Swiss Sample', hcn: 'HCN-7' });
  for (const [why, now, want] of [
    ['the number is left out', hotelLine({ hotel: 'Swiss Sample' }), 'HCN-7'],
    ['the name typed with other small words', hotelLine({ hotel: 'The Swiss Sample Hotel Makkah' }), 'HCN-7'],
    ['the new hotel with that number, as somebody typed it', hotelLine({ hotel: 'Sample Garden', hcn: 'HCN-7' }), 'HCN-7'],
    // A description typed anew has lost its facts: a title never says a number.
    ['a longer name in a retyped description', { title: at('Swiss Sample Al Maqam'), qty: 5, unitPkr: 30000 }, 'HCN-7'],
    ['another hotel in a retyped description', { title: at('Sample Garden'), qty: 5, unitPkr: 30000 }, '']]) {
    const d = desk([old]);
    d.save([now]);
    assert.deepEqual(d.stays.map((c) => told(c).hcn), [want], why);
  }
  // Somebody of the party stays, the desk had changed the guest itself, or the name on a posted row was wrong: one party.
  const party = (names, now, change = () => {}, row = '') => { const line = (guests, hcn) => ({ ...hotelLine({ guests, hcn }), ...(row ? { postingRowId: row } : {}) });
    const d = desk([line(names, 'HCN-7')]); change(d.stay('inv1')); d.save([line(now, '')]); return d.stays.map((c) => [told(c).guests, told(c).hcn]); };
  assert.deepEqual(party(['Adeel Sample', 'Sana Tester'], ['Sana Tester', 'Omar Fiction']), [['Sana Tester\nOmar Fiction', 'HCN-7']]);
  assert.deepEqual(party(['Adeel Sample'], ['Bilal Example'], (c) => { c.fields.travellers = 'Bilal Example'; }), [['Bilal Example', 'HCN-7']]);
  assert.deepEqual(party(['Adil Smaple'], ['Adeel Sample'], () => {}, 'r1'), [['Adeel Sample', 'HCN-7']]);
  // The guest is in the first hotel: the invoice's new hotel is only said, and the number is still his.
  const d = desk([old]);
  d.checkIn('inv1');
  d.save([hotelLine({ hotel: 'Sample Garden' })]);
  assert.deepEqual([told(d.stay('inv1')).hotel, told(d.stay('inv1')).hcn, d.link('inv1').says], ['Swiss Sample', 'HCN-7', { hotelName: 'Sample Garden' }]);
});

test('a supplier’s bill in the console’s own words is the bill of its line, corrected or not', () => {
  const titles = [hotelLine({ hotel: 'Sample One' }).title, hotelLine({ hotel: 'Sample Two' }).title, visaLine().title];
  const comps = titles.map((title, i) => ({ id: `inv${i + 1}`, fields: { title } }));
  const ids = (description, ref = `${N}-COST-1`) => [...hs.billedStays(null, [{ voucher: 'bill', refNo: ref, voided: false, description }], comps, N)].sort();
  const tag = (n) => `Line ${n}: ${titles[n - 1]}`;
  // invoice_costs.dart buildCostBill: the service, the supplier, the line, the working.
  const words = (service, ...lines) => `Cost of invoice ${N} — ${service} — Sample Supplier — ${lines.map(tag).join(' — ')} — PKR 500 × 2 rooms × 5 nights = PKR 5,000`;
  assert.deepEqual(ids(words('Hotel', 2)), ['inv2']);
  assert.deepEqual(ids(words('Hotel', 1)), ['inv1']);
  assert.deepEqual(ids(words('Visa', 3)), ['inv3'], 'no hotel is owed for');
  assert.deepEqual(ids(words('Hotel', 1, 2)), ['inv1', 'inv2'], 'one bill for two lines');
  assert.deepEqual(ids(`Correction of ${N}-COST-1: ${words('Hotel', 2)}`, `${N}-COST-1-C1`), ['inv2']);
  assert.deepEqual(ids(`Cost of invoice ${N} — Hotel — Sample Supplier — Vendor invoice 4411`), ['inv1', 'inv2', 'inv3'],
    'a bill for the whole invoice: nobody knows, none is cancelled');
});

test('a stay kept only for a supplier’s bill ends when the bill does: with the next save, or with the daily check', async () => {
  const [makkah, madinah] = [hotelLine(), hotelLine({ hotel: 'Sample Garden', city: 'Madinah', from: '2027-01-15', to: '2027-01-18' })];
  for (const [how, removed] of [['taken off', true], ['the invoice cancelled', false]]) {
    for (const act of ['voided', 'reversed', 'none', 'desk']) {
      const w = world({ i1: invoice(N, [makkah, madinah]) });
      await count(w, { number: N });
      w.put('finTxns/b', { voucher: 'bill', refNo: `${N}-COST-1`, voided: false, amountPkr: 1000,
        description: `Cost of invoice ${N} — Hotel — Sample Supplier — Line 2: ${madinah.title} — PKR 1,000` });
      Object.assign(w.at('invoices/i1'), removed ? { items: [makkah] } : { status: 'cancelled' });
      await count(w, { number: N });
      const stay = () => { const b = w.at(`confirmedBookings/${B}`); const l = b.invoiceStays.inv2;
        return [b.components.find((c) => c.id === 'inv2').status, l.gone, l.kept]; };
      const gone = removed ? 'removed' : 'cancelled';
      assert.deepEqual(stay(), ['draft', gone, 'bill'], how);
      const before = w.text(); const kept = w.timeline(B).length;
      assert.equal((await count(w, { number: N })).changed, false, 'the bill stands: nothing changes');
      assert.equal(w.text(), before);
      if (act === 'voided') w.at('finTxns/b').voided = true;
      if (act === 'reversed') w.put('finTxns/r', { voucher: 'journal', refNo: `${N}-COST-1-REV`, voided: false });
      if (act === 'desk') w.at(`confirmedBookings/${B}`).ops = { inv2: { status: 'checkedIn', day: '2027-01-15' } };
      if (removed) await count(w, { number: N }); // its next save; a cancelled invoice has none
      else await ib.runInvoiceBookingSweep(w.db, { now: new Date('2026-12-22T05:00:00.000Z') });
      const want = { voided: ['cancelled', gone, undefined], reversed: ['cancelled', gone, undefined],
        none: ['draft', gone, 'bill'], desk: ['draft', gone, 'desk'] }[act];
      assert.deepEqual(stay(), want, `${how}, ${act}`);
      assert.deepEqual(w.timeline(B).slice(kept).map((e) => e.what), want[0] === 'cancelled'
        ? [`Hotel stay cancelled: ${removed ? `taken off invoice ${N}` : `invoice ${N} was cancelled`}`] : [], `${how}, ${act}`);
      const after = w.text();
      await count(w, { number: N });
      assert.equal(w.text(), after, `${how}, ${act}: once`);
    }
  }
});

test('what the invoice says of a guest in the house is said until one of the two changes, also when its line is gone for a while', () => {
  const full = { rooms: 1, meal: 'Half board', adults: 4, guests: ['Adeel Sample'] };
  const line = hotelLine({ ...full, to: '2027-01-17', adults: 6 });
  const start = () => { const d = desk([hotelLine({ ...full, meal: 'Breakfast' }), visaLine()]); d.checkIn('inv1');
    d.stay('inv1').pax = 5; // the desk's own count
    d.save([line, visaLine()]); return d; };
  const want = (d, why, o = { mealPlan: 'Half board', checkOut: '2027-01-17', pax: '6' }) => assert.deepEqual(d.link('inv1').says, o, why);
  let d = start();
  want(d, 'said');
  // Taken off and put back; cancelled and standing again.
  for (const away of [() => d.save([visaLine()]), () => d.sync('cancelled')]) {
    away();
    assert.equal(d.link('inv1').kept, 'desk');
    const p = d.save([line, visaLine()]);
    want(d, 'its line is back');
    assert.deepEqual(p.events, [{ id: 'inv1', what: 'back' }]);
    assert.equal(d.sync().changed, false);
  }
  // In the words of a quotation, which name no meal, and then without the guests.
  const quotation = { title: 'Hotel: Sample Towers (Makkah, Quad) - 7 nights x 1 rooms @ SAR 400', qty: 1, unitPkr: 5, details: line.details
    .filter((x) => !/^(Meal plan|Guests|Rate basis|Calculation)$/.test(x.l)) };
  const p = d.save([quotation, visaLine()]);
  want(d, 'the line does not mention the meal');
  assert.deepEqual([p.events, p.changes], [[], []]);
  d.save([line, visaLine()]);
  want(d, 'and mentions it again');
  // The desk types it, while the line is gone or silent: the word goes by itself.
  for (const items of [[visaLine()], [quotation, visaLine()]]) {
    d = start();
    d.save(items);
    d.stay('inv1').fields.mealPlan = 'Half board';
    d.stay('inv1').pax = 6;
    d.save([line, visaLine()]);
    want(d, 'typed on the booking', { checkOut: '2027-01-17' });
  }
  // The invoice takes its word back.
  d.save([hotelLine({ ...full, meal: 'Breakfast', adults: 6 }), visaLine()]);
  assert.deepEqual(d.link('inv1').says, { mealPlan: 'Breakfast' });
});

test('a comma in the name of the hotel or of the room, a hotel without a city: a word typed onto the description changes nothing', () => {
  const form = (o) => hotelLine({ guests: ['Adeel Sample'], ...o });
  // As the console raises a line from a booking: hotel, city and room with commas between them.
  const raised = (o) => { const line = form(o); const { hotel, city = 'Makkah', room = 'Quad' } = o;
    return { ...line, title: `Hotel · ${[hotel, city, room].filter(Boolean).join(', ')} · 10 Jan 2027 to 15 Jan 2027 · 1 room × 5 nights` }; };
  const suites = 'Sample Suites, Tower 2';
  for (const line of [form({ hotel: suites }), form({ hotel: suites, city: '' }), form({ hotel: suites, room: 'Quad, Haram view', meal: 'Breakfast' }),
    raised({ hotel: suites }), raised({ hotel: suites, city: '' }), raised({ hotel: suites, room: '' }), raised({ hotel: 'Sample Suites', city: '' }),
    raised({ hotel: 'Sample Suites', room: 'Quad, Haram view' }), raised({ hotel: suites, room: 'Quad, Haram view' })]) {
    const facts = Object.fromEntries(line.details.map((d) => [d.l, d.v]));
    for (const start of [desk, staffOf]) {
      for (const title of [line.title, `${line.title} · Haram view`]) {
        sameStay([line, visaLine()], [retyped(line, title), visaLine()], title, start);
      }
      // Another day in the retyped description is followed, and nothing else moves.
      const d = start([line, visaLine()]);
      const p = d.save([retyped(line, line.title.replace('15 Jan', '17 Jan')), visaLine()]);
      assert.deepEqual(p.changes.map((c) => [c.field, c.to]), [['checkOut', '2027-01-17']], line.title);
      const { hotel, city, room } = told(d.stays[0]);
      assert.deepEqual([hotel, city, room], [facts.Hotel, facts.City || '', facts['Room type'] || ''], line.title);
    }
  }
  // A new line without facts: the form writes the city last, and the room apart.
  assert.deepEqual(readOf(retyped(form({ hotel: suites }))).map((x) => [x.hotelName, x.city, x.roomType]), [[suites, 'Makkah', 'Quad']]);
});

test('the spelling of a guest’s name corrected on the invoice: one stay, with the desk’s work and its number', () => {
  const g = (name, o = {}) => hotelLine({ guests: [].concat(name), ...o });
  const works = { in: (d) => d.checkIn('inv1'), supplier: (d) => Object.assign(d.stay('inv1'), { supplierId: 'V1', supplierName: 'Sample Supplier' }),
    confirmed: (d) => { d.stay('inv1').status = 'confirmed'; }, nobody: () => {} };
  for (const [was, now] of [['Adeel Khan', 'Adil Khan'], ['Mohammad Tester', 'Muhammad Tester'], ['AdeelKhan', 'Adeel Khan'], ['Adeel Kahn', 'Adeel Khan'], ['Adeel Khan.', 'Adeel Khan'],
    [['Adeel Khan', 'Sana Kahn'], ['Adil Khan', 'Sana Khan']]]) {
    for (const [how, work] of Object.entries(works)) {
      for (const o of [{}, { to: '2027-01-17' }]) { // alone, or with two nights more
        const d = desk([g(was), hotelLine({ hotel: 'Sample Garden', guests: ['Omar Fiction'] })]);
        d.stay('inv1').supplierRef = 'H-1'; // typed on the booking only
        work(d);
        d.save([g(now, o), hotelLine({ hotel: 'Sample Garden', guests: ['Omar Fiction'] })]);
        const why = `${was} › ${now}, ${how}`;
        assert.deepEqual(d.stays.map((c) => [c.id, told(c).guests, told(c).hcn]), [['inv1', [].concat(now).join('\n'), 'H-1'], ['inv2', 'Omar Fiction', '']], why);
        assert.equal(d.link('inv1').gone, undefined, why);
      }
    }
  }
  // Not another guest with nearly his name, in his place or in another one, in one save or in two.
  for (const saves of [[[g('Sana Tester')], [g('Sana Tester'), g('Asif Khan')]], [[g('Sana Tester'), g('Asif Khan')]]]) {
    const d = desk([g('Arif Khan'), g('Sana Tester')]);
    d.checkIn('inv1');
    for (const s of saves) d.save(s);
    assert.deepEqual([told(d.stay('inv1')).guests, d.link('inv1').gone], ['Arif Khan', 'removed']);
    assert.equal(d.stays.length, 3);
  }
  for (const [first, second] of [['Ali Khan', 'Adil Khan'], ['Sana Sample', 'Hina Sample'], ['Arif Khan', 'Asif Khan']]) {
    const d = desk([g(first)]);
    d.checkIn('inv1');
    d.save([g(second)]);
    assert.deepEqual(d.stays.map((c) => told(c).guests), [first, second]);
  }
});
