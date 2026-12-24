// Transport dispatch, through the real API: every way a transfer gets into
// the console, and what it must leave on the booking the board reads.
//
//   NODE_PATH=$PWD/server/node_modules node --test tool/rules/transfersroutes.test.mjs
//
// The twin of hotelstaysroutes.test.mjs. No route is new: a transfer goes
// the way of a hotel stay (server/hotel-checkins.js).
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { hotelWorld, api, hotelLine, tripLine, invoice, mail, driving, ride,
  standing, day } from './hotel-world.mjs';

const fixtures = JSON.parse(readFileSync(
  new URL('./transfers.fixtures.json', import.meta.url), 'utf8'));
const items = (name) => JSON.parse(JSON.stringify(fixtures.find((f) => f.name === name).items));
const N = 'MF-INV-20261221-0001'; const B = 'MF-BKG-20261221-0001';
const BOOKS = ['invoices', 'finTxns', 'postingRows', 'parties', 'quotations'];

async function open(t, seed = {}) {
  const w = hotelWorld({ parties: {
    AG1: { name: 'Sample Travels', type: 'agent', enabled: true, phone: '0300 0000011', email: 'travels@example.test' },
    AG2: { name: 'Second Travels', type: 'agent', enabled: true },
    V1: { name: 'Sample Transport Co', type: 'vendor', enabled: true } }, ...seed });
  const a = await api(w);
  t.after(() => a.close());
  const booking = (n = B) => w.at(`confirmedBookings/${n}`);
  const sync = async (number, body = {}, who = 'sales') => {
    const books = w.text(...BOOKS);
    const r = await a.call(who, '/admin/posting/sync-invoice', { number, ...body });
    assert.equal(w.text(...BOOKS), books, 'the invoice, the ledger and the posting rows stay as they were');
    return r;
  };
  return { w, call: a.call, booking, sync,
    save: async (doc, who = 'sales') => { w.put('invoices/i1', doc); return sync(doc.number, {}, who); },
    trips: (n = B) => driving(booking(n)), rides: (n = B) => driving(booking(n)).map(ride),
    link: (id, n = B) => (booking(n).invoiceTransfers || {})[id], history: (n = B) => w.timeline(n) };
}

test('an invoice made directly: the transfer with everything it says, by the call every save makes', async (t) => {
  const { save, booking, rides, history, call, w } = await open(t);
  assert.equal((await save(invoice(N, items('invoice editor, everything filled in'), { dept: 'transport' }))).status, 200);
  assert.deepEqual(rides(), [{ way: 'Jeddah Airport › Makkah hotel', car: 'HiAce', day: '2027-01-10', time: '',
    people: '6', names: 'Adeel Sample\nSana Sample' }]);
  assert.deepEqual([booking().travelStartAt, booking().travelEndAt], ['2027-01-09T19:00:00.000Z', '2027-01-09T19:00:00.000Z']);
  assert.ok(!JSON.stringify([booking(), history()]).includes('ZZ0000001'), 'no passport number on the booking or in its history');
  // The invoice goes to the ledger: the same booking, the same transfer.
  const r = await call('sales', '/admin/invoice-ledger', { id: 'i1' });
  assert.deepEqual([r.status, r.body.booking, rides().length], [200, B, 1]);
  const was = w.text('confirmedBookings'); await save(w.at('invoices/i1'));
  assert.equal(w.text('confirmedBookings'), was, 'the same save again writes nothing');
});

test('a confirmed quotation: its transfers without a day; the day comes with the invoice', async (t) => {
  const Q = 'MFLY-TRN-2026-0001';
  const lines = items('a confirmed quotation: it has no day');
  const { w, call, rides, trips } = await open(t, { quotations: { [Q]: { number: Q, status: 'Sent', date: '2026-12-01',
    preparedBy: 'The sales login', createdBy: mail('sales'), customer: 'Adeel Sample', type: 'TRN', clientType: 'B2C',
    netTotalPkr: 65450, totalsSource: 'client', totalPax: 5,
    quotation: { clientType: 'B2C', typeCode: 'TRN', customer: { name: 'Adeel Sample' }, trip: { adults: 5 } } } } });
  const r = await call('sales', '/admin/quotation-confirm', { number: Q,
    invoice: { customerName: 'Adeel Sample', dept: 'transport', items: lines, discountPkr: 0 } });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  const bk = w.all('confirmedBookings')[0].id;
  assert.deepEqual(rides(bk).map((x) => [x.way, x.car, x.day]), [['Airport transfer · Jeddah Airport to Makkah', 'GMC', ''],
    ['Makkah ziyarat · Makkah', 'Coaster', '']]);
  assert.deepEqual(trips(bk).map((c) => c.pax), [0, 0], 'the quantity is no passenger');
});

// ── The Posting Center ─────────────────────────────────────────────────

const HEAD = ['Passenger name', 'Pickup', 'Drop-off', 'Vehicle', 'Date', 'Time', 'Passengers'];
const ROWS = [['Adeel Sample', 'Jeddah Airport', 'Sample Towers, Makkah', 'HiAce', '2027-01-10', '14:30', '6'],
  ['Sana Sample', 'Makkah', 'Madinah', 'Coaster', '2027-01-15', '', '22']];
async function posted(t, rows = ROWS) {
  const o = await open(t);
  await o.call('accounts', '/admin/posting/import', { service: 'transport', source: 'transfers.xlsx', table: [HEAD, ...rows] });
  const ids = o.w.all('postingRows').sort((a, b) => a.line - b.line).map((r) => r.id);
  assert.equal(ids.length, rows.length, 'every row was imported');
  const r = await o.call('accounts', '/admin/posting/post', { ids, agentId: 'AG1',
    rates: Object.fromEntries(ids.map((i, n) => [i, 22000 + n])), costs: { [ids[0]]: { vendorId: 'V1', costPkr: 15000 } } });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  const number = r.body.postings[0].invoice;
  return { ...o, ids, number, bk: number.replace('MF-INV', 'MF-BKG') };
}

test('two transport rows posted from a sheet: two transfers with their hour, the company and never the cost', async (t) => {
  const { bk, booking, rides, trips, history } = await posted(t);
  assert.deepEqual(rides(bk), [
    { way: 'Jeddah Airport › Sample Towers, Makkah', car: 'HiAce', day: '2027-01-10', time: '14:30', people: '6', names: 'Adeel Sample' },
    { way: 'Makkah › Madinah', car: 'Coaster', day: '2027-01-15', time: '', people: '22', names: 'Sana Sample' }]);
  assert.deepEqual(trips(bk).map((c) => [c.kind, c.supplierName]), [['transport', 'Sample Transport Co'], ['transport', '']]);
  assert.deepEqual([booking(bk).customerName, booking(bk).partyType, day(booking(bk).travelEndAt)], ['Sample Travels', 'b2b', '2027-01-15']);
  assert.ok(!JSON.stringify([booking(bk), history(bk)]).includes('15000'), 'no cost on the booking');
});

test('a posted row corrected, reversed and posted again: one transfer each time', async (t) => {
  const { w, call, bk, ids, number, rides, trips, link } = await posted(t);
  let r = await call('accounts', '/admin/posting/edit-posted', { id: ids[0], fields: { date: '2027-01-11', time: '16:00' }, reason: 'the flight moved' });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.deepEqual(rides(bk).map((x) => [x.day, x.time]), [['2027-01-11', '16:00'], ['2027-01-15', '']]);
  r = await call('accounts', '/admin/posting/reverse', { invoice: number, reason: 'wrong agent' });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.deepEqual([trips(bk).length, link('inv1', bk).gone], [0, 'cancelled']);
  r = await call('accounts', '/admin/posting/post', { ids, agentId: 'AG2', rates: Object.fromEntries(ids.map((i) => [i, 22000])) });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.equal(w.all('confirmedBookings').reduce((n, b) => n + driving(b).length, 0), 2, 'each transfer once');
});

// ── The travel box, a cancelled and a deleted invoice ──────────────────

test('the Umrah travel box: every row a transfer with its own id, the answer as before', async (t) => {
  const { w, call, rides, trips, booking } = await open(t);
  const row = (route, date) => ({ route, vehicle: 'HiAce', date });
  const send = async (transport) => {
    w.put('invoices/i1', invoice(N, items('an Umrah package names no transfer'), { dept: 'umrah', travel: { transport,
      flights: [{ flightNo: 'XY 741', from: 'Lahore', to: 'Jeddah', departOn: '2027-01-10', returnOn: '2027-01-20' }] } }));
    return call('sales', '/admin/invoice-travel', { id: 'i1' });
  };
  const [a, b, c] = [row('Jeddah Airport › Makkah', '2027-01-10'), row('Makkah › Madinah', '2027-01-15'), row('Madinah › Madinah Airport', '')];
  assert.deepEqual(await send([a, b, c]), { status: 200, body: { ok: true, number: B, services: 4 } });
  assert.deepEqual(rides().map((x) => [x.way, x.day]), [['Jeddah Airport › Makkah', '2027-01-10'], ['Makkah › Madinah', '2027-01-15'],
    ['Madinah › Madinah Airport', '']]);
  await send([b, c]);
  assert.deepEqual(trips().map((x) => x.id), ['trvT2', 'trvT3']);
  assert.ok(booking().components.some((x) => x.id === 'trvF1'), 'the flight stays');
  const was = w.text('confirmedBookings'); await send([b, c]);
  assert.equal(w.text('confirmedBookings'), was, 'the same again: nothing is written');
});

test('a cancelled invoice and a deleted one: nothing of them is left to drive', async (t) => {
  const { w, save, sync, trips, booking } = await open(t);
  await save(invoice(N, [hotelLine(), tripLine()]));
  await save(invoice(N, [hotelLine(), tripLine()], { status: 'cancelled' }));
  assert.deepEqual([trips().length, standing(booking()).length], [0, 0]);
  await save(invoice(N, [hotelLine(), tripLine()]));
  assert.equal(trips().length, 1);
  w.drop('invoices/i1');
  await sync(N, { deleted: true });
  assert.equal(trips().length, 0);
});

test('an invoice raised from a booking of the staff: one booking, one transfer, with the hour the desk typed', async (t) => {
  const { save, trips, w } = await open(t, { confirmedBookings: { 'MF-BKG-7': { number: 'MF-BKG-7', stage: 'confirmed',
    customerName: 'Sample Agency', dept: 'umrah', tasks: [], createdAt: '2026-12-20T06:00:00.000Z', updatedAt: '2026-12-20T06:00:00.000Z',
    components: [{ id: 'c1', kind: 'transport', status: 'confirmed', supplierRef: 'TR-55', pax: 0, deadlines: [],
      startAt: '2027-01-10T09:30:00.000Z', fields: { vehicle: 'HiAce', route: 'Jeddah Airport to Makkah', pax: '6',
        serviceDate: '2027-01-10', pickupTime: '14:30' } }] } } });
  await save(invoice(N, items('raised from a staff booking'), { bookingNumber: 'MF-BKG-7' }));
  assert.equal(w.all('confirmedBookings').length, 1);
  assert.deepEqual(trips('MF-BKG-7').map((c) => [c.id, ride(c).day, ride(c).time, ride(c).names]),
    [['c1', '2027-01-10', '14:30', 'Adeel Sample\nSana Sample']]);
});

test('one invoice with a hotel and a transfer: one save, both boards follow, neither twice', async (t) => {
  const { w, call, save, sync, booking, history } = await open(t);
  const both = () => {
    const c = booking().components.filter((x) => x.status !== 'cancelled');
    return [c.filter((x) => x.kind === 'hotel').map((x) => day(x.startAt)),
      c.filter((x) => x.kind === 'transport').map((x) => ride(x).day)];
  };
  await save(invoice(N, [hotelLine(), tripLine()]));
  assert.deepEqual(both(), [['2027-01-10'], ['2027-01-10']], 'one save and both are there');
  assert.equal(w.all('confirmedBookings').length, 1);
  assert.equal(history().length, 1, 'one line of history for the two of them');
  // The other calls a save makes, one after another and all at once: the same
  // booking, the same stay, the same transfer.
  const was = w.text('confirmedBookings');
  await call('sales', '/admin/invoice-ledger', { id: 'i1' });
  await sync(N);
  const again = () => call('sales', '/admin/posting/sync-invoice', { number: N });
  await Promise.all([again(), call('sales', '/admin/invoice-ledger', { id: 'i1' }), again()]);
  assert.equal(w.text('confirmedBookings'), was, 'nothing is written a second time');
  // Both move with the next save.
  await save(invoice(N, [hotelLine({ from: '2027-01-12' }), tripLine({ day: '2027-01-12' })]));
  assert.deepEqual(both(), [['2027-01-12'], ['2027-01-12']]);
  assert.equal(history().length, 2);
});

test('a sale without a transfer costs no read more than it did', async (t) => {
  const { w, save } = await open(t);
  await save(invoice(N, [hotelLine()])); w.reset();
  await save(invoice(N, [hotelLine({ to: '2027-01-16' })]));
  const one = w.meter.reads; w.reset();
  await save(invoice(N, [hotelLine({ to: '2027-01-17' }), tripLine()]));
  assert.equal(w.meter.reads, one);
});
