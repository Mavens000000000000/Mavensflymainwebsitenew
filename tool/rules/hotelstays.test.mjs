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
        .filter(([k, v]) => v && !['title', 'stem'].includes(k))) }));
    assert.deepEqual(got, f.stays);
  });
}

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

test('names compare without what the desk typed beside them, and that is kept', () => {
  const d = desk([hotelLine({ guests: ['Adeel Sample', 'Sana Sample'] })]);
  d.stay('inv1').fields.travellers = 'Adeel Sample · ZZ0000001 · Male\nSana Sample';
  assert.equal(d.sync().changed, false, 'the same people');
  d.save([hotelLine({ guests: ['Adeel Sample', 'Omar Sample'] })]);
  assert.equal(d.stay('inv1').fields.travellers, 'Adeel Sample · ZZ0000001 · Male\nOmar Sample');
  assert.deepEqual(d.last.plan.changes, [{ componentId: 'inv1', field: 'travellers',
    from: 'Adeel Sample\nSana Sample', to: 'Adeel Sample\nOmar Sample' }], 'and it is not in the history');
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
  // The same on a booking staff made: its own cancelled service, its other hotel.
  const staff = { number: 'MF-BKG-1', stage: 'confirmed', tasks: [], components: [
    { id: 'c1', kind: 'hotel', status: 'cancelled', startAt: '2027-01-09T19:00:00.000Z', fields: { hotelName: 'Sample Towers' } },
    { id: 'c2', kind: 'hotel', status: 'draft', startAt: '2027-01-09T19:00:00.000Z', fields: { hotelName: 'Sample Garden' } }] };
  assert.deepEqual(standing(meet(inv, staff)).map((c) => c.id), ['c2']);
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

test('two live invoices with one number, and one booking of two invoices: the check touches neither', async () => {
  const w = world({ i1: invoice(N, [hotelLine()]), i2: invoice(N, [hotelLine({ hotel: 'Sample Inn' })]) });
  assert.deepEqual(await ib.runInvoiceBookingSweep(w.db, { now: NOW }), { ok: true, made: 0, caught: 0 });
  assert.equal(w.all('confirmedBookings').length, 0);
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
