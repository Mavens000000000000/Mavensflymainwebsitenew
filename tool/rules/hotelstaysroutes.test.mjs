// Hotel check-ins, through the real API: every way an invoice with a hotel
// is made or changed, and the stay it must leave on its booking.
//
//   NODE_PATH=$PWD/server/node_modules node --test tool/rules/hotelstaysroutes.test.mjs
//
// Proof is the stored booking, the API's answer and the linked ids. Beside
// it, every test compares what a sync must never write: the invoices, the
// ledger, the posting rows and the desk's own check-in marks.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { hotelWorld, api, hotelLine, visaLine, invoice, mail, standing, told }
  from './hotel-world.mjs';

const require = createRequire(import.meta.url);
const fixtures = JSON.parse(readFileSync(
  new URL('./hotelstays.fixtures.json', import.meta.url), 'utf8'));
const lines = (name) => JSON.parse(JSON.stringify(
  fixtures.find((f) => f.name === name)));

const N = 'MF-INV-20261221-0001';
const B = 'MF-BKG-20261221-0001';
/** What a sync never writes. */
const BOOKS = ['invoices', 'finTxns', 'postingRows', 'parties', 'quotations'];

/** A world with the real API on it, closed when the test ends. */
async function open(t, seed = {}, options = {}) {
  const w = hotelWorld({
    parties: {
      AG1: { name: 'Sample Travels', type: 'agent', enabled: true,
        phone: '0300 0000011', email: 'travels@example.test' },
      AG2: { name: 'Second Travels', type: 'agent', enabled: true,
        phone: '0300 0000012', email: 'second@example.test' },
      V1: { name: 'Sample Supplier', type: 'vendor', enabled: true },
    }, ...seed });
  const a = await api(w, options);
  t.after(() => a.close());
  const booking = (number = B) => w.at(`confirmedBookings/${number}`);
  /** The console's call after every save, cancel and delete. */
  const sync = async (number, body = {}, who = 'sales') => {
    const books = w.text(...BOOKS);
    const marks = JSON.stringify(w.all('confirmedBookings').map((b) => [b.id, b.ops, b.stage]));
    w.reset();
    const r = await a.call(who, '/admin/posting/sync-invoice', { number, ...body });
    assert.equal(w.text(...BOOKS), books, 'the invoice, the ledger and the posting rows stay as they were');
    const after = JSON.stringify(w.all('confirmedBookings')
      .filter((b) => marks.includes(`"${b.id}"`)).map((b) => [b.id, b.ops, b.stage]));
    assert.equal(after, marks, 'no mark of the desk and no stage is written');
    return r;
  };
  return { w, call: a.call, booking, sync,
    /** Saves an invoice as the console does: the document, then the call. */
    save: async (doc, id = 'i1', who = 'sales') => {
      w.put(`invoices/${id}`, doc);
      return sync(doc.number, {}, who);
    },
    /** The desk marks a stay on the board, as ops_writer.dart does. */
    checkIn: (id, number = B) => {
      const b = booking(number);
      const c = b.components.find((x) => x.id === id);
      b.ops = { ...(b.ops || {}), [id]: { status: 'checkedIn', day: told(c).in,
        checkedInAt: `${told(c).in}T10:00:00.000Z`, statusBy: mail('desk'),
        history: [{ action: 'checkIn', to: 'checkedIn', by: mail('desk') }] } };
    },
    stays: (number = B) => standing(booking(number)),
    stay: (id, number = B) => booking(number).components.find((c) => c.id === id),
    link: (id, number = B) => (booking(number).invoiceStays || {})[id],
    history: (number = B) => w.timeline(number) };
}

// ── 1. Every way a hotel gets onto an invoice ──────────────────────────

for (const [name, dept] of [
  ['invoice editor, per person sharing', 'hotels'],
  ['invoice editor, per room and night', 'sales'],
  ['invoice editor, per person for the stay', 'hotels'],
  ['invoice editor, total for the stay', 'umrah']]) {
  test(`${name}, on ${dept === 'umrah' ? 'an' : 'a'} ${dept} invoice: a stay with every fact`,
    async (t) => {
      const { save, booking, stays, history, w } = await open(t);
      const r = await save(invoice(N, lines(name).items, { dept }));
      assert.equal(r.status, 200);
      assert.equal(w.all('confirmedBookings').length, 1, 'one booking');
      assert.equal(stays().length, 1, 'one stay');
      assert.equal(stays()[0].id, 'inv1');
      assert.deepEqual(told(stays()[0]), { hotel: 'Sample Towers', city: 'Makkah',
        room: 'Quad', rooms: '2', in: '2027-01-10', out: '2027-01-15',
        guests: 'Adeel Sample\nSana Sample', hcn: 'HCN-7781' });
      const f = stays()[0].fields;
      assert.deepEqual([f.adults, f.children, f.infants, f.mealPlan], ['4', '1', '1', 'Breakfast']);
      assert.equal(stays()[0].pax, 0, 'the quantity of the line is not a number of guests');
      assert.equal(booking().travelStartAt, '2027-01-09T19:00:00.000Z', 'Lahore midnight');
      assert.equal(booking().travelEndAt, '2027-01-14T19:00:00.000Z', 'in the range the board reads');
      assert.equal(booking().customerName, 'Adeel Sample');
      assert.equal(booking().dept, dept);
      assert.equal(booking().invoiceStays.inv1.invoice, N);
      assert.deepEqual(history().map((e) => [e.what, e.by]), [['Booking created', mail('sales')]]);
      assert.ok(!JSON.stringify([booking(), history()]).includes('ZZ0000001'),
        'no passport number on the booking or in its history');
    });
}

test('Sales: the invoice goes to the ledger and its stay to the booking in one call', async (t) => {
  const { w, call, booking, stays } = await open(t);
  w.put('invoices/i1', invoice(N, [hotelLine()]));
  const r = await call('sales', '/admin/invoice-ledger', { id: 'i1' });
  assert.equal(r.status, 200);
  assert.equal(r.body.booking, B, 'the answer names the booking, as before');
  assert.equal(stays().length, 1);
  assert.equal(told(stays()[0]).in, '2027-01-10');
  assert.equal(booking().travelEndAt, '2027-01-14T19:00:00.000Z');
});

test('a confirmed quotation, and the same quotation changed', async (t) => {
  const Q = 'MFLY-HTL-2026-0002';
  const item = lines('a confirmed quotation').items[0];
  const { w, call, stays, history, booking } = await open(t, { quotations: { [Q]: {
    number: Q, status: 'Sent', date: '2026-12-01', preparedBy: 'The sales login',
    createdBy: mail('sales'), customer: 'Adeel Sample', type: 'HTL', clientType: 'B2C',
    netTotalPkr: 308000, totalsSource: 'client', totalPax: 5,
    quotation: { clientType: 'B2C', typeCode: 'HTL', customer: { name: 'Adeel Sample' },
      trip: { adults: 5 } } } } });
  let r = await call('sales', '/admin/quotation-confirm', { number: Q,
    invoice: { customerName: 'Adeel Sample', dept: 'hotels', items: [item], discountPkr: 0 } });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  const number = w.all('confirmedBookings')[0].id;
  assert.deepEqual(told(stays(number)[0]), { hotel: 'Sample Towers', city: 'Makkah',
    room: 'Quad', rooms: '2', in: '2027-01-10', out: '2027-01-15', guests: '', hcn: 'HCN-1' });
  assert.equal(stays(number)[0].pax, 5, 'a bare count of guests');
  assert.equal(history(number).length, 1);

  const later = { ...item, details: item.details.map((d) =>
    (d.l === 'Check-out' ? { l: d.l, v: '17 Jan 2027' } : d)) };
  r = await call('sales', '/admin/quotation-amend', { number: Q, reason: 'two nights more',
    invoice: { items: [later], discountPkr: 0 } });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.equal(told(stays(number)[0]).out, '2027-01-17', 'the stay follows the quotation');
  assert.equal(booking(number).travelEndAt, '2027-01-16T19:00:00.000Z');
  assert.equal(w.all('confirmedBookings').length, 1);
});

test('a confirmed quotation changed to another hotel: the first hotel’s number stays on no paper', async (t) => {
  const { writeQuotation } = require('../../functions/quotation-native.js');
  const Q = 'MFLY-HTL-2026-0004'; const now = new Date('2026-12-21T09:00:00.000Z');
  const item = lines('a confirmed quotation').items[0];
  const { w, call, stays, history } = await open(t);
  const quoted = (hotel, confirmationNo) => writeQuotation(w.db, { number: Q, by: mail('sales'), now, quotation: { status: 'Sent',
    typeCode: 'HTL', clientType: 'B2C', customer: { name: 'Adeel Sample' }, trip: { adults: 5, preparedBy: 'The sales login' }, pricing: { netTotalPkr: 308000 },
    lines: { hotels: [{ hotel, city: 'Makkah', rateSar: 400, confirmationNo }] } } });
  const line = (hotel, number) => JSON.parse(JSON.stringify(item).replaceAll('Sample Towers', hotel), (k, v) =>
    (k === 'details' ? v.map((d) => (/HCN/.test(d.l) ? { ...d, v: number } : d)).filter((d) => d.v) : v));
  await quoted('Sample Towers', 'HCN-1');
  let r = await call('sales', '/admin/quotation-confirm', { number: Q,
    invoice: { customerName: 'Adeel Sample', dept: 'hotels', items: [line('Sample Towers', 'HCN-1')], discountPkr: 0 } });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  const [{ id: bk }] = w.all('confirmedBookings'); const [{ id: inv }] = w.all('invoices');
  const numbers = () => [w.at(`quotations/${Q}`).quotation.lines.hotels[0].confirmationNo || '',
    (w.at(`invoices/${inv}`).items[0].details.find((d) => /HCN/.test(d.l)) || {}).v || '', stays(bk)[0].supplierRef];
  assert.deepEqual(numbers(), ['HCN-1', 'HCN-1', 'HCN-1']);

  await quoted('Sample Garden', '');
  assert.deepEqual(numbers(), ['', 'HCN-1', 'HCN-1'], 'the invoice and the booking still name the first hotel');
  r = await call('sales', '/admin/quotation-amend', { number: Q, reason: 'another hotel',
    invoice: { items: [line('Sample Garden', '')], discountPkr: 0 } });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.equal(told(stays(bk)[0]).hotel, 'Sample Garden');
  assert.deepEqual(numbers(), ['', '', ''], 'the board asks for the new hotel’s number');
  assert.match(history(bk).at(-1).detail, /Confirmation no\. HCN-1 › none/);
  await call('desk', '/admin/hcn-sync', { booking: bk });
  assert.deepEqual(numbers(), ['', '', '']);

  // The desk gets it and types it once: it stands on all three.
  stays(bk)[0].supplierRef = 'GARDEN-5';
  r = await call('desk', '/admin/hcn-sync', { booking: bk });
  assert.deepEqual([r.status, numbers()], [200, ['GARDEN-5', 'GARDEN-5', 'GARDEN-5']]);
});

test('a confirmed quotation names the presser on the booking it makes, by the same path as every other route', async (t) => {
  // The call that makes the booking inside postSale carries the login; the
  // listener's own sync afterwards does too. Watched on the module the
  // routes file requires at call time.
  const made = require('../../functions/invoice-booking.js');
  const own = made.ensureInvoiceBooking;
  const asked = [];
  made.ensureInvoiceBooking = (db, id, now, by) => { asked.push(by || ''); return own(db, id, now, by); };
  t.after(() => { made.ensureInvoiceBooking = own; });
  const Q = 'MFLY-HTL-2026-0003';
  const item = lines('a confirmed quotation').items[0];
  const { w, call, history } = await open(t, { quotations: { [Q]: {
    number: Q, status: 'Sent', date: '2026-12-01', preparedBy: 'The sales login',
    createdBy: mail('sales'), customer: 'Adeel Sample', type: 'HTL', clientType: 'B2C',
    netTotalPkr: 308000, totalsSource: 'client', totalPax: 5,
    quotation: { clientType: 'B2C', typeCode: 'HTL', customer: { name: 'Adeel Sample' },
      trip: { adults: 5 } } } } });
  const r = await call('sales', '/admin/quotation-confirm', { number: Q,
    invoice: { customerName: 'Adeel Sample', dept: 'hotels', items: [item], discountPkr: 0 } });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.deepEqual(asked, [mail('sales')], 'the presser goes with the call, never left to the invoice\'s author');
  const number = w.all('confirmedBookings')[0].id;
  assert.deepEqual(history(number).map((e) => e.by), [mail('sales')]);
});

test('the Umrah travel box: hotels, a transfer and a flight; a hotel is taken off', async (t) => {
  const { w, call, booking, stay, stays, link, checkIn, history } = await open(t);
  const row = (hotel, city, from, to, confirmNo = '') => ({ hotel, city, roomType: 'Quad',
    rooms: '2', checkIn: from, checkOut: to, confirmNo });
  const makkah = row('Sample Towers', 'Makkah', '2027-01-10', '2027-01-15', 'HCN-M1');
  const madinah = row('Sample Garden', 'Madinah', '2027-01-15', '2027-01-19', 'HCN-N1');
  const doc = (hotels) => invoice(N, [{ title: 'Umrah package · 10 days', qty: 2,
    unitPkr: 300000 }], { dept: 'umrah', travel: { hotels,
    transport: [{ route: 'Jeddah to Makkah', vehicle: 'Bus', date: '2027-01-10' }],
    flights: [{ flightNo: 'XY 741', from: 'Lahore', to: 'Jeddah', departOn: '2027-01-10',
      returnOn: '2027-01-20' }] } });
  const send = async (hotels) => {
    w.put('invoices/i1', doc(hotels));
    return call('sales', '/admin/invoice-travel', { id: 'i1' });
  };
  let r = await send([makkah, madinah]);
  assert.deepEqual(r, { status: 200, body: { ok: true, number: B, services: 4 } },
    'the answer counts the services, as before');
  assert.deepEqual(stays().map((c) => [c.id, told(c).hotel, told(c).in]),
    [['trvH1', 'Sample Towers', '2027-01-10'], ['trvH2', 'Sample Garden', '2027-01-15']]);
  assert.deepEqual(booking().components.map((c) => c.id).sort(),
    ['inv1', 'trvF1', 'trvH1', 'trvH2', 'trvT1']);
  assert.equal(booking().travelEndAt, '2027-01-19T19:00:00.000Z', 'the flight home ends the travel');
  const before = w.text('confirmedBookings');
  await send([makkah, madinah]);
  assert.equal(w.text('confirmedBookings'), before, 'the same again: nothing is written');

  checkIn('trvH2');
  r = await send([madinah]);
  assert.equal(r.status, 200);
  assert.equal(told(stay('trvH2')).hotel, 'Sample Garden', 'the second hotel keeps its own id');
  assert.equal(booking().ops.trvH2.status, 'checkedIn', 'and its own check-in mark');
  assert.equal(stay('trvH1').status, 'cancelled', 'the first one is cancelled, not deleted');
  assert.equal(link('trvH1').gone, 'removed');
  assert.deepEqual(stays().map((c) => c.id), ['trvH2']);
  assert.ok(history().some((e) => e.what === `Hotel stay cancelled: taken off invoice ${N}`));
  assert.ok(booking().components.some((c) => c.id === 'trvT1'), 'transport and flights stay');
});

test('an imported hotel row picked into an invoice is a stay, a picked visa is not', async (t) => {
  // admin_invoices.dart addImported: the guest as "Traveller", then every
  // fact of the imported row, on a line that carries the row's id.
  const { save, stays, booking } = await open(t);
  await save(invoice(N, [
    { title: 'Hotel · Adeel Sample', qty: 1, unitPkr: 90000, rowId: 'row:r9', details: [
      { l: 'Traveller', v: 'Adeel Sample' }, { l: 'Hotel', v: 'Sample Towers' },
      { l: 'City', v: 'Makkah' }, { l: 'Check-in', v: '2027-01-10' },
      { l: 'Check-out', v: '2027-01-15' }, { l: 'Rooms', v: '1' },
      { l: 'Confirmation number', v: 'HCN-9' }] },
    { title: 'Visa · Sana Sample · Passport ZZ0000001', qty: 1, unitPkr: 45000,
      rowId: 'row:r8', details: [{ l: 'Traveller', v: 'Sana Sample' },
        { l: 'Passport', v: 'ZZ0000001' }, { l: 'Visa type', v: 'Umrah' }] }]));
  assert.equal(stays().length, 1);
  assert.deepEqual(told(stays()[0]), { hotel: 'Sample Towers', city: 'Makkah', room: '',
    rooms: '1', in: '2027-01-10', out: '2027-01-15', guests: 'Adeel Sample', hcn: 'HCN-9' });
  assert.equal(booking().components[1].kind, 'visa');
});

// ── 2. Saved again, changed, taken off, put back ───────────────────────

test('the same save again: nothing is written', async (t) => {
  const { w, save, sync, history } = await open(t);
  await save(invoice(N, [hotelLine({ guests: ['Adeel Sample'], hcn: 'H-1' }), visaLine()]));
  const before = w.text('confirmedBookings');
  for (let i = 0; i < 3; i += 1) {
    const r = await sync(N);
    assert.equal(r.status, 200);
    assert.equal(w.text('confirmedBookings'), before, 'byte for byte the same');
    assert.equal(w.meter.writes, 0);
  }
  assert.equal(history().length, 1);
});

for (const [name, change, want, field] of [
  ['check-in', { from: '2027-01-08' }, { in: '2027-01-08' }, ['checkIn', '2027-01-10', '2027-01-08']],
  ['check-out', { to: '2027-01-17' }, { out: '2027-01-17' }, ['checkOut', '2027-01-15', '2027-01-17']],
  ['hotel', { hotel: 'Sample Garden' }, { hotel: 'Sample Garden' }, ['hotelName', 'Sample Towers', 'Sample Garden']],
  ['room type', { room: 'Triple' }, { room: 'Triple' }, ['roomType', 'Quad', 'Triple']],
  ['number of rooms', { rooms: 3 }, { rooms: '3' }, ['rooms', '1', '3']],
  ['guests', { guests: ['Adeel Sample', 'Omar Sample'] }, { guests: 'Adeel Sample\nOmar Sample' },
    ['travellers', 'Adeel Sample', 'Adeel Sample\nOmar Sample']],
  ['confirmation number', { hcn: 'H-2' }, { hcn: 'H-2' }, ['hcn', 'H-1', 'H-2']]]) {
  test(`a changed ${name} follows onto the same stay, with one entry of history`, async (t) => {
    const { w, save, stays, booking, history } = await open(t);
    const first = { guests: ['Adeel Sample'], hcn: 'H-1' };
    await save(invoice(N, [hotelLine(first), visaLine()]));
    const was = told(stays()[0]);
    await save(invoice(N, [hotelLine({ ...first, ...change }), visaLine()]));
    assert.equal(stays().length, 1);
    assert.equal(stays()[0].id, 'inv1', 'the same id');
    assert.deepEqual(told(stays()[0]), { ...was, ...want });
    assert.equal(booking().travelStartAt, stays()[0].startAt);
    assert.equal(booking().travelEndAt, stays()[0].endAt);
    assert.equal(w.meter.writes, 2, 'the booking and one entry');
    assert.equal(history().length, 2);
    const [componentId, from, to] = ['inv1', field[1], field[2]];
    assert.deepEqual(history()[1].changes, [{ componentId, field: field[0], from, to }]);
    assert.deepEqual(history()[1].componentIds, ['inv1']);
    assert.equal(history()[1].what, `Hotel stay changed from invoice ${N}`);
    assert.equal(history()[1].by, mail('sales'));
  });
}

for (const { name, items } of fixtures.filter((f) => f.name.endsWith(' (saved before this release)'))) {
  const now = name.replace(' (saved before this release)', '');
  test(`saved in the words from before the rooms, then in today’s, then before again: ${now}`, async (t) => {
    const { save, stays, history, link, booking, checkIn } = await open(t);
    await save(invoice(N, items));
    const [stay] = stays(); const said = { ...link('inv1').seen };
    checkIn('inv1');
    for (const words of [lines(now).items, items, lines(now).items]) {
      const r = await save(invoice(N, words));
      assert.equal(r.status, 200);
      assert.deepEqual(stays().map((c) => ({ ...c, fields: { ...c.fields, title: '' } })),
        [{ ...stay, fields: { ...stay.fields, title: '' } }], 'the stay as it was');
      assert.deepEqual([link('inv1').seen, link('inv1').says, booking().components.length], [said, undefined, 1]);
      assert.equal(history().length, 1, 'no word of a change nobody made');
    }
  });
}

test('4 adults and 1 child become 3 adults; an emptied confirmation number stays', async (t) => {
  const { save, stays } = await open(t);
  await save(invoice(N, [hotelLine({ adults: 4, children: 1, hcn: 'H-1' })]));
  assert.deepEqual([stays()[0].fields.adults, stays()[0].fields.children], ['4', '1']);
  await save(invoice(N, [{ ...hotelLine({ adults: 3 }), details: hotelLine({ adults: 3 }).details
    .map((d) => (d.l === 'Guests' ? { l: d.l, v: '3 adults' } : d)) }]));
  assert.deepEqual([stays()[0].fields.adults, stays()[0].fields.children], ['3', '0']);
  assert.equal(stays()[0].supplierRef, 'H-1', 'empty never erases');
});

test('a hotel line taken off: its stay is cancelled and readable; put back: it is back', async (t) => {
  const { w, save, stay, stays, link, booking, history } = await open(t);
  const one = hotelLine({ guests: ['Adeel Sample'] });
  const two = hotelLine({ hotel: 'Sample Garden', city: 'Madinah', from: '2027-01-15', to: '2027-01-19' });
  await save(invoice(N, [one, visaLine(), two]));
  assert.deepEqual(stays().map((c) => c.id), ['inv1', 'inv3']);
  await save(invoice(N, [visaLine(), two]));
  assert.equal(stay('inv1').status, 'cancelled');
  assert.equal(told(stay('inv1')).hotel, 'Sample Towers', 'it stays readable');
  assert.deepEqual([link('inv1').gone, link('inv1').by, link('inv1').prev], ['removed', 'sync', 'draft']);
  assert.deepEqual(stays().map((c) => c.id), ['inv3'], 'the other keeps its id though its line moved');
  assert.equal(stay('inv2').kind, 'visa');
  assert.equal(stay('inv2').status, 'draft', 'the visa is not touched');
  assert.equal(booking().travelStartAt, '2027-01-14T19:00:00.000Z', 'the dates are those that are left');
  await save(invoice(N, [one, visaLine(), two]));
  assert.equal(stay('inv1').status, 'draft');
  assert.equal(link('inv1').gone, undefined);
  assert.equal(stays().length, 2);
  assert.equal(booking().components.length, 3, 'no second record of it');
  assert.deepEqual(history().slice(1).map((e) => e.what), [
    `Hotel stay cancelled: taken off invoice ${N}`, `Hotel stay is back on invoice ${N}`]);
});

test('a stay the sync cancelled, taken for a line sold anew on its days: the line is followed whole', async (t) => {
  const { save, stay, stays, link, history } = await open(t);
  await save(invoice(N, [hotelLine({ guests: ['Test Traveller One'], hcn: 'H-1' })]));
  await save(invoice(N, []));
  assert.deepEqual([stay('inv1').status, link('inv1').gone, link('inv1').by], ['cancelled', 'removed', 'sync']);
  // Another hotel, alone on the same days: the only line meets the only stay.
  await save(invoice(N, [hotelLine({ guests: ['Test Traveller Two'], hcn: 'H-2',
    hotel: 'Sample Plaza', room: 'Triple' })]));
  assert.deepEqual(stays().map((c) => c.id), ['inv1'], 'the cancelled stay is the line\'s, no second record');
  assert.equal(stay('inv1').status, 'draft', 'it is back');
  assert.deepEqual(told(stay('inv1')), { hotel: 'Sample Plaza', city: 'Makkah', room: 'Triple',
    rooms: '1', in: '2027-01-10', out: '2027-01-15', guests: 'Test Traveller Two', hcn: 'H-2' },
  'nobody worked on the stay, so the hotel and the room type follow like the names');
  assert.equal(link('inv1').says, undefined, 'nothing is only said');
  assert.deepEqual(history().slice(1).map((e) => e.what), [
    `Hotel stay cancelled: taken off invoice ${N}`, `Hotel stay is back on invoice ${N}`]);
});

test('a cancelled invoice: its stays are cancelled, the booking and its other services are not', async (t) => {
  const { save, stay, stays, link, booking, history } = await open(t);
  const doc = invoice(N, [hotelLine(), visaLine()]);
  await save(doc);
  await save({ ...doc, status: 'cancelled' });
  assert.equal(stays().length, 0);
  assert.equal(stay('inv1').status, 'cancelled');
  assert.equal(link('inv1').gone, 'cancelled');
  assert.equal(stay('inv2').status, 'draft');
  assert.equal(booking().stage, 'confirmed', 'a stage change would message the whole department');
  assert.equal(history()[1].what, `Hotel stay cancelled: invoice ${N} was cancelled`);
  const text = JSON.stringify(booking());
  await save({ ...doc, status: 'cancelled' });
  assert.equal(JSON.stringify(booking()), text, 'once');
});

test('a deleted invoice; "deleted" said of an invoice that stands cancels nothing', async (t) => {
  const { w, save, sync, stays, stay, link } = await open(t);
  await save(invoice(N, [hotelLine()]));
  await sync(N, { deleted: true });
  assert.equal(stays().length, 1, 'the invoice is still there');
  w.drop('invoices/i1');
  await sync(N);
  assert.equal(stays().length, 1, 'gone, but nobody said deleted: nothing is guessed');
  await sync(N, { deleted: true });
  assert.equal(stay('inv1').status, 'cancelled');
  assert.equal(link('inv1').gone, 'deleted');
});

// ── 3. The desk's work is never undone by a machine ────────────────────

test('a stay the desk checked in is never moved or cancelled: the invoice’s word is shown beside it',
  async (t) => {
    const { save, stay, link, booking, checkIn, history } = await open(t);
    await save(invoice(N, [hotelLine({ guests: ['Adeel Sample'] })]));
    checkIn('inv1');
    await save(invoice(N, [hotelLine({ guests: ['Adeel Sample'], to: '2027-01-17', rooms: 3 })]));
    assert.deepEqual([told(stay('inv1')).out, told(stay('inv1')).rooms], ['2027-01-15', '1'], 'not moved');
    assert.deepEqual(link('inv1').says, { checkOut: '2027-01-17', rooms: '3' });
    assert.equal(history()[1].what, `Invoice ${N} says something else`);
    assert.equal(history()[1].detail, 'Check-out 17 Jan 2027 · Rooms 3');
    const length = history().length;
    await save(invoice(N, [hotelLine({ guests: ['Adeel Sample'], to: '2027-01-17', rooms: 3 })]));
    assert.equal(history().length, length, 'said once');

    // The desk types it on the booking: the word goes by itself.
    stay('inv1').endAt = '2027-01-16T19:00:00.000Z';
    stay('inv1').fields.rooms = '3';
    await save(invoice(N, [hotelLine({ guests: ['Adeel Sample'], to: '2027-01-17', rooms: 3 })]));
    assert.equal(link('inv1').says, undefined);

    await save(invoice(N, [visaLine()]));
    assert.equal(stay('inv1').status, 'draft', 'still standing');
    assert.deepEqual([link('inv1').gone, link('inv1').kept], ['removed', 'desk']);
    assert.equal(booking().ops.inv1.status, 'checkedIn');
    assert.equal(history().at(-1).what, `Hotel stay kept, although taken off invoice ${N}`);
  });

test('a stay with a standing supplier’s bill is flagged when its invoice is cancelled; a reversed bill does not hold it',
  async (t) => {
    for (const reversed of [false, true]) {
      const { w, save, stay, link } = await open(t);
      const doc = invoice(N, [hotelLine()]);
      await save(doc);
      w.put(`finTxns/${N}-COST-1`, { voucher: 'bill', refNo: `${N}-COST-1`, voided: false,
        amountPkr: 1000, partyId: 'V1',
        description: `Cost of invoice ${N} — Line 1: ${doc.items[0].title} — Sample Supplier — PKR 1,000` });
      if (reversed) {
        w.put(`finTxns/${N}-COST-1-REV`, { voucher: 'journal', refNo: `${N}-COST-1-REV`, voided: false });
      }
      await save({ ...doc, status: 'cancelled' });
      assert.equal(stay('inv1').status, reversed ? 'cancelled' : 'draft');
      assert.deepEqual([link('inv1').gone, link('inv1').kept], ['cancelled', reversed ? undefined : 'bill']);
    }
  });

test('Makkah, Madinah and a visa on one invoice: a bill holds the hotel it is for, and no other', async (t) => {
  const [makkah, madinah, visa] = [hotelLine(), hotelLine({ hotel: 'Sample Garden', city: 'Madinah', from: '2027-01-15', to: '2027-01-18' }), visaLine()];
  for (const [billed, items, status, want] of [
    [[3], [makkah, visa], 'unpaid', { inv1: 'draft', inv2: 'cancelled' }],
    [[1], [makkah, visa], 'unpaid', { inv1: 'draft', inv2: 'cancelled' }],
    [[2], [makkah, visa], 'unpaid', { inv1: 'draft', inv2: 'bill' }],
    [[3], [makkah, madinah, visa], 'cancelled', { inv1: 'cancelled', inv2: 'cancelled' }],
    [[2, 3], [makkah, madinah, visa], 'cancelled', { inv1: 'cancelled', inv2: 'bill' }]]) {
    const { w, save, stay, link } = await open(t);
    const all = [makkah, madinah, visa];
    await save(invoice(N, all));
    for (const n of billed) { // as the console's cost window words it
      w.put(`finTxns/b${n}`, { voucher: 'bill', refNo: `${N}-COST-${n}`, voided: false, amountPkr: 1000, partyId: 'V1',
        description: `Cost of invoice ${N} — ${n === 3 ? 'Visa' : 'Hotel'} — Sample Supplier — Line ${n}: ${all[n - 1].title} — PKR 1,000` });
    }
    await save(invoice(N, items, { status }));
    assert.deepEqual(Object.fromEntries(['inv1', 'inv2'].map((id) => [id, link(id).kept || stay(id).status])), want,
      `bills on ${billed}, ${items.length} lines, ${status}`);
  }
});

test('what the desk typed on the booking stands; what it left alone still follows', async (t) => {
  const { save, stay, link } = await open(t);
  await save(invoice(N, [hotelLine({ room: 'Quad' })]));
  stay('inv1').fields.roomType = 'Triple';
  await save(invoice(N, [hotelLine({ room: 'Quad', to: '2027-01-16' })]));
  assert.deepEqual([told(stay('inv1')).room, told(stay('inv1')).out], ['Triple', '2027-01-16']);
  assert.equal(link('inv1').says, undefined, 'the invoice said nothing new about the room');
  await save(invoice(N, [hotelLine({ room: 'Double', to: '2027-01-16' })]));
  assert.equal(told(stay('inv1')).room, 'Triple');
  assert.deepEqual(link('inv1').says, { roomType: 'Double' }, 'both changed it: said, not done');
});

// ── 4. One sale, one booking ───────────────────────────────────────────

const STAFF = 'MF-BKG-261220-111110';
const staffBooking = (o = {}) => ({ number: STAFF, stage: 'confirmed', customerName: 'Typed By Desk',
  phone: '0300 0000099', partyType: 'b2c', dept: 'hotels', invoiceNumber: '', tasks: [],
  createdBy: mail('desk'), createdAt: '2026-12-20T06:00:00.000Z', updatedAt: '2026-12-20T07:00:00.000Z',
  travelStartAt: '2027-01-09T19:00:00.000Z', travelEndAt: '2027-01-14T19:00:00.000Z',
  components: [{ id: 'c1', kind: 'hotel', status: 'confirmed', supplierId: '', supplierName: 'Sample Supplier',
    supplierRef: '', startAt: '2027-01-09T19:00:00.000Z', endAt: '2027-01-14T19:00:00.000Z', tzLabel: 'PKT',
    pax: 0, sellPkr: 500000, deadlines: [], fields: { hotelName: 'Sample Towers', city: 'Makkah',
      roomType: 'Quad', rooms: '2', adults: '4', children: '1' } }], ...o });

test('an invoice raised from a booking uses that booking and its own service', async (t) => {
  const { w, save, booking, stays, link, history } = await open(t,
    { confirmedBookings: { [STAFF]: staffBooking() } });
  const doc = { ...invoice(N, lines('raised from a staff booking').items), bookingNumber: STAFF };
  await save(doc);
  assert.equal(w.all('confirmedBookings').length, 1, 'no second booking');
  assert.deepEqual(stays(STAFF).map((c) => c.id), ['c1'], 'no second stay');
  assert.equal(link('c1', STAFF).invoice, N);
  assert.equal(stays(STAFF)[0].supplierRef, 'HCN-77', 'a blank is filled');
  assert.equal(stays(STAFF)[0].status, 'confirmed');
  assert.equal(booking(STAFF).customerName, 'Typed By Desk', 'the desk’s customer is not written');
  assert.equal(history(STAFF)[0].what, `Hotel stay linked to invoice ${N}`);

  await save({ ...doc, status: 'cancelled' });
  assert.equal(stays(STAFF).length, 1, 'staff made this stay: it is only flagged');
  assert.deepEqual([link('c1', STAFF).gone, link('c1', STAFF).kept], ['cancelled', 'desk']);

  // A second invoice for the same booking, after the first was cancelled.
  const second = 'MF-INV-20261222-0009';
  await save({ ...doc, number: second }, 'i2');
  assert.equal(link('c1', STAFF).invoice, second);
  assert.equal(link('c1', STAFF).gone, undefined);
  assert.equal(w.all('confirmedBookings').length, 1);
});

test('one booking billed on two live invoices: the second is left alone, and no copy is made', async (t) => {
  const { w, save, booking } = await open(t,
    { confirmedBookings: { [STAFF]: staffBooking({ invoiceNumber: N }) } });
  await save({ ...invoice(N, lines('raised from a staff booking').items), bookingNumber: STAFF });
  const before = JSON.stringify(booking(STAFF));
  await save({ ...invoice('MF-INV-20261222-0009', [hotelLine({ hotel: 'Sample Plaza' })]),
    bookingNumber: STAFF }, 'i2');
  assert.equal(JSON.stringify(booking(STAFF)), before);
  assert.equal(w.all('confirmedBookings').length, 1);
});

test('a booking and an invoice made apart from one quotation meet: one booking, "Invoice raised"', async (t) => {
  const Q = 'MFLY-HTL-2026-0007';
  const { w, save, booking, stays, history } = await open(t,
    { confirmedBookings: { [STAFF]: staffBooking({ quotationNumber: Q }) } });
  await save({ ...invoice(N, lines('a confirmed quotation').items), quotationNumber: Q });
  assert.equal(w.all('confirmedBookings').length, 1);
  assert.equal(booking(STAFF).invoiceNumber, N, 'so it is never invoiced twice');
  assert.deepEqual(stays(STAFF).map((c) => c.id), ['c1']);
  assert.deepEqual(history(STAFF).map((e) => [e.what, e.detail]), [['Invoice raised', `Invoice ${N}`]]);
});

test('older data with both bookings: the staff one is the record, the copy’s stay is cancelled', async (t) => {
  const { w, save, booking, stays, link, sync, history } = await open(t);
  const doc = invoice(N, [hotelLine({ rooms: 2 })]);
  await save(doc);
  w.put(`confirmedBookings/${STAFF}`, staffBooking({ invoiceNumber: N }));
  await sync(N);
  assert.deepEqual(stays(STAFF).map((c) => c.id), ['c1']);
  assert.equal(stays(B).length, 0, 'one stay on the board');
  assert.equal(link('inv1', B).gone, 'moved');
  assert.equal(link('c1', STAFF).invoice, N);
  assert.equal(history(B).at(-1).what, 'Hotel stay cancelled: this sale is on another booking');
  assert.equal(booking(B).updatedAt, booking(B).createdAt,
    'nobody touched the copy: the clean-up may still take it away, as today');
});

test('two saves at the same moment: one booking, one stay, one entry', async (t) => {
  const { w, call, stays, history } = await open(t);
  w.put('invoices/i1', invoice(N, [hotelLine()]));
  const all = await Promise.all([
    call('sales', '/admin/posting/sync-invoice', { number: N }),
    call('accounts', '/admin/posting/sync-invoice', { number: N }),
    call('sales', '/admin/invoice-ledger', { id: 'i1' })]);
  assert.deepEqual(all.map((r) => r.status), [200, 200, 200]);
  assert.equal(w.all('confirmedBookings').length, 1);
  assert.equal(stays().length, 1);
  assert.equal(history().length, 1);

  // Two people save two different dates: what the invoice holds is what counts.
  w.put('invoices/i1', invoice(N, [hotelLine({ to: '2027-01-18' })]));
  const a = call('sales', '/admin/posting/sync-invoice', { number: N });
  w.put('invoices/i1', invoice(N, [hotelLine({ to: '2027-01-20' })]));
  const b = call('accounts', '/admin/posting/sync-invoice', { number: N });
  await Promise.all([a, b]);
  assert.equal(told(stays()[0]).out, '2027-01-20');
  assert.equal(stays().length, 1);
});

// ── 5. The Posting Center ──────────────────────────────────────────────

const HEAD = ['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests',
  'Room type', 'Confirmation number'];
async function posted(t, rows) {
  const o = await open(t);
  await o.call('accounts', '/admin/posting/import', { service: 'hotel', source: 'stays.xlsx',
    table: [HEAD, ...rows] });
  const ids = o.w.all('postingRows').sort((a, b) => a.line - b.line).map((r) => r.id);
  assert.equal(ids.length, rows.length, 'every row was imported');
  const r = await o.call('accounts', '/admin/posting/post', { ids, agentId: 'AG1',
    rates: Object.fromEntries(ids.map((i, n) => [i, 50000 + n])),
    costs: { [ids[0]]: { vendorId: 'V1', costPkr: 40000 } } });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  const number = r.body.postings[0].invoice;
  return { ...o, ids, number, bk: number.replace('MF-INV', 'MF-BKG') };
}
const TWO = [
  ['Adeel Sample', 'Sample Towers', 'Makkah', '2027-01-10', '2027-01-15', '2', '5', 'Quad', 'HCN-9'],
  ['Sana Sample', 'Sample Garden', 'Madinah', '2027-01-15', '2027-01-18', '1', '2', 'Double', '']];

test('two hotel rows posted from a sheet: two stays for the agent, with the supplier’s name, never the cost',
  async (t) => {
    const { bk, number, booking, stays, history, ids, link } = await posted(t, TWO);
    assert.deepEqual(stays(bk).map((c) => [c.id, c.kind, told(c).guests, told(c).in, told(c).out, c.supplierName]), [
      ['inv1', 'hotel', 'Adeel Sample', '2027-01-10', '2027-01-15', 'Sample Supplier'],
      ['inv2', 'hotel', 'Sana Sample', '2027-01-15', '2027-01-18', '']]);
    assert.equal(booking(bk).customerName, 'Sample Travels');
    assert.equal(booking(bk).agentId, 'AG1');
    assert.equal(link('inv1', bk).row, ids[0]);
    assert.ok(!JSON.stringify([booking(bk), history(bk)]).includes('40000'), 'no cost on the booking');
    assert.equal(history(bk).length, 1);
    assert.deepEqual([history(bk)[0].invoice, history(bk)[0].by], [number, mail('accounts')]);
  });

test('a posted entry corrected in place: its stay follows; the other is not touched', async (t) => {
  const { call, bk, ids, stay, history } = await posted(t, TWO);
  const other = JSON.parse(JSON.stringify(stay('inv2', bk)));
  const r = await call('accounts', '/admin/posting/edit-posted', { id: ids[0],
    fields: { checkOut: '2027-01-17', name: 'Adeel Sample Khan' }, reason: 'the guest stays longer' });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.deepEqual([told(stay('inv1', bk)).out, told(stay('inv1', bk)).guests],
    ['2027-01-17', 'Adeel Sample Khan']);
  assert.deepEqual(stay('inv2', bk), other);
  assert.equal(history(bk).length, 2);
  assert.equal(history(bk)[1].by, mail('accounts'), 'who corrected it');
});

test('a posted entry alone on its invoice moves to another account: the stay stays, the customer follows whole',
  async (t) => {
    const { w, call, bk, ids, stays, booking } = await posted(t, [TWO[0]]);
    w.put('parties/AG2', { name: 'Second Travels', type: 'agent', enabled: true });
    const r = await call('accounts', '/admin/posting/edit-posted',
      { id: ids[0], agentId: 'AG2', reason: 'wrong account' });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.equal(stays(bk).length, 1);
    assert.equal(booking(bk).customerName, 'Second Travels');
    assert.equal(booking(bk).agentId, 'AG2');
    assert.equal(booking(bk).phone, '', 'the first account’s phone does not stay on another’s booking');
    assert.equal(booking(bk).email, '');
  });

test('a posting reversed: the stays are cancelled; posted again: a stay on its own invoice, once', async (t) => {
  const { w, call, bk, ids, number, stays, stay, link, booking } = await posted(t, TWO);
  let r = await call('accounts', '/admin/posting/reverse', { invoice: number, reason: 'wrong agent' });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.equal(stays(bk).length, 0);
  assert.equal(link('inv1', bk).gone, 'cancelled');
  assert.equal(booking(bk).stage, 'confirmed');
  r = await call('accounts', '/admin/posting/post', { ids, agentId: 'AG2',
    rates: Object.fromEntries(ids.map((i) => [i, 50000])) });
  const again = r.body.postings[0].invoice.replace('MF-INV', 'MF-BKG');
  assert.deepEqual(stays(again).map((c) => told(c).guests), ['Adeel Sample', 'Sana Sample']);
  assert.equal(stay('inv1', bk).status, 'cancelled');
  assert.equal(w.all('confirmedBookings').reduce((n, b) => n + standing(b).length, 0), 2, 'each stay once');
});

test('the CEO’s Full detail import: the stays of every invoice it raises are on the board with the answer', async (t) => {
  const { w, call, booking, stays, stay, history } = await open(t);
  const heads = [...HEAD, 'Agent account', 'Selling rate', 'Selling currency', 'Selling basis',
    'Vendor account', 'Cost rate', 'Cost currency', 'Cost basis'];
  const sold = (agent) => [agent, '50000', 'PKR', 'Total for the stay', 'Sample Supplier', '40000', 'PKR', 'Total for the stay'];
  const tabs = (third) => [{ name: 'Hotel', table: [heads, [...TWO[0], ...sold('Sample Travels')], [...TWO[1], ...sold('Second Travels')], ...third] },
    { name: 'Visa', table: [['Passenger name', 'Passport number', 'Visa type', 'Agent account', 'Selling rate', 'Selling currency'],
      ['Omar Sample', 'ZZ0000003', 'Umrah', 'Sample Travels', '45000', 'PKR']] }];
  const send = async (mode, body) => {
    const r = await call('ceo', '/admin/posting/full-import', { mode, source: 'full.xlsx', size: 1000, ...body });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    return r.body;
  };
  const seen = await send('check', { tabs: tabs([]) });
  assert.equal(w.all('confirmedBookings').length, 0, 'a check books nothing');
  const { postings } = await send('post', { tabs: tabs([]), digest: seen.digest });
  assert.deepEqual(postings.map((p) => [p.service, p.agent]).sort(),
    [['hotel', 'Sample Travels'], ['hotel', 'Second Travels'], ['visa', 'Sample Travels']]);
  const on = (service, agent) => postings.find((p) => p.service === service && p.agent === agent).invoice.replace('MF-INV', 'MF-BKG');
  const [one, two] = [on('hotel', 'Sample Travels'), on('hotel', 'Second Travels')];
  assert.deepEqual([one, two].map((b) => stays(b).map((c) => [c.id, told(c).hotel, told(c).guests, told(c).in, told(c).out, c.supplierName])), [
    [['inv1', 'Sample Towers', 'Adeel Sample', '2027-01-10', '2027-01-15', 'Sample Supplier']],
    [['inv1', 'Sample Garden', 'Sana Sample', '2027-01-15', '2027-01-18', 'Sample Supplier']]]);
  assert.deepEqual([one, two].map((b) => [booking(b).customerName, booking(b).agentId]),
    [['Sample Travels', 'AG1'], ['Second Travels', 'AG2']]);
  assert.deepEqual([one, two].map((b) => history(b).length), [1, 1]);
  assert.ok(!JSON.stringify([booking(one), history(one)]).includes('40000'), 'no cost on the booking');
  assert.equal(stays(on('visa', 'Sample Travels')).length, 0);

  // Reversed as any posting is: its stay goes with it.
  const [first] = postings.filter((p) => p.service === 'hotel' && p.agent === 'Sample Travels');
  const r = await call('accounts', '/admin/posting/reverse', { invoice: first.invoice, reason: 'wrong agent' });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.deepEqual([stays(one).length, stay('inv1', one).status, stays(two).length], [0, 'cancelled', 1]);
});

test('Add entry: one hotel entered by hand and posted', async (t) => {
  const { save, stays } = await open(t);
  await save(invoice(N, lines('Posting Center, Add entry').items, { dept: 'hotels' }), N, 'accounts');
  assert.deepEqual(told(stays()[0]), { hotel: 'Sample Towers', city: 'Makkah', room: 'Quad',
    rooms: '2', in: '2027-01-10', out: '2027-01-15', guests: 'Adeel Sample', hcn: 'HCN-9' });
  assert.deepEqual([stays()[0].fields.adults, stays()[0].fields.children], ['4', '1']);
});

// ── 6. Dates that are missing, wrong or odd ────────────────────────────

test('a missing, half-filled or impossible date', async (t) => {
  const { save, stay, booking } = await open(t);
  const facts = (o) => ({ title: 'Hotel · Sample Towers, Makkah', qty: 1, unitPkr: 1000,
    details: Object.entries({ Hotel: 'Sample Towers', ...o }).map(([l, v]) => ({ l, v })) });
  await save(invoice(N, [facts({ 'Check-in': '10 Jan 2027' }),
    facts({ Hotel: 'Sample Garden', 'Check-in': '12 Jan 2027', 'Check-out': '9 Jan 2027' }),
    facts({ Hotel: 'Sample Plaza', 'Check-in': '30 Feb 2027', 'Check-out': 'Jan 2027' }),
    facts({ Hotel: 'Sample Inn' }),
    { title: 'Hotel Makkah five nights', qty: 1, unitPkr: 5000 }]));
  assert.deepEqual(['inv1', 'inv2', 'inv3', 'inv4', 'inv5'].map((id) =>
    [stay(id).kind, told(stay(id)).in, told(stay(id)).out]), [
    ['hotel', '2027-01-10', ''], ['hotel', '2027-01-12', ''],
    ['hotel', '', ''], ['hotel', '', ''], ['hotel', '', '']]);
  assert.ok(!('startAt' in stay('inv3')), 'no date is invented');
  assert.equal(booking().travelEndAt, '2027-01-11T19:00:00.000Z', 'a stay with no check-out ends on its check-in');
});

test('the title keeps the dates when a retyped line lost its facts', async (t) => {
  const { save, stays } = await open(t);
  await save(invoice(N, [hotelLine()]));
  const line = hotelLine({ to: '2027-01-16' });
  await save(invoice(N, [{ title: line.title, qty: line.qty, unitPkr: line.unitPkr }]));
  assert.equal(stays().length, 1);
  assert.equal(stays()[0].id, 'inv1');
  assert.equal(told(stays()[0]).out, '2027-01-16');
  assert.equal(stays()[0].pax, 0);
  await save(invoice(N, [{ title: 'Rooms at the towers', qty: line.qty, unitPkr: line.unitPkr }]));
  assert.equal(stays().length, 1, 'a title that says nothing keeps the stay it had');
  assert.equal(told(stays()[0]).out, '2027-01-16');
});

// ── 7. Many lines ──────────────────────────────────────────────────────

test('fifty hotel lines are fifty stays; the same save again changes nothing', async (t) => {
  const { w, save, sync, stays, booking } = await open(t);
  const items = Array.from({ length: 50 }, (_, i) => hotelLine({ hotel: `Sample House ${i + 1}`,
    unit: 1000 + i, guests: [`Guest ${String.fromCharCode(65 + (i % 26))} Sample`] }));
  await save(invoice(N, items));
  assert.equal(stays().length, 50);
  assert.deepEqual(stays().map((c) => c.id), items.map((_, i) => `inv${i + 1}`));
  const before = JSON.stringify(booking());
  await sync(N);
  assert.equal(JSON.stringify(booking()), before);
  assert.equal(w.meter.writes, 0);
});

test('several rooms on one day: Quad × 2 and Triple × 1, and two identical rows', async (t) => {
  const { save, stays } = await open(t);
  const same = hotelLine({ room: 'Double' });
  await save(invoice(N, [hotelLine({ rooms: 2 }), hotelLine({ room: 'Triple' }), same, same]));
  assert.deepEqual(stays().map((c) => [told(c).room, told(c).rooms]),
    [['Quad', '2'], ['Triple', '1'], ['Double', '1'], ['Double', '1']]);
  await save(invoice(N, [hotelLine({ rooms: 2 }), hotelLine({ room: 'Triple' }), same]));
  assert.equal(stays().length, 3);
});

// ── 8. Who may call, and what the answer is ────────────────────────────

test('a login without the right gets its 403 and nothing is written', async (t) => {
  const { w, call } = await open(t);
  w.put('invoices/i1', invoice(N, [hotelLine()]));
  for (const [path, body] of [['/admin/posting/sync-invoice', { number: N }],
    ['/admin/invoice-ledger', { id: 'i1' }], ['/admin/invoice-travel', { id: 'i1' }]]) {
    const r = await call('visitor', path, body);
    assert.equal(r.status, 403, path);
  }
  assert.equal(w.all('confirmedBookings').length, 0);
});

/**
 * A working day through the real API, each step with its reads and its
 * answer. Without the stays the same calls run as if this release were not
 * there, so the difference is what the stays cost and change, whatever
 * else a route does.
 */
async function workingDay(t, stays) {
  const hc = require('../../server/hotel-checkins.js');
  const ib = require('../../functions/invoice-booking.js');
  const [mount, ensure] = [hc.mountHotelCheckins, ib.ensureInvoiceBooking];
  if (!stays) {
    hc.mountHotelCheckins = () => {};
    ib.ensureInvoiceBooking = async () => ({ created: false });
  }
  try {
    const { w, call } = await open(t);
    const steps = {};
    const step = async (name, who, path, body) => {
      w.reset();
      const r = await call(who, path, body);
      assert.equal(r.status, 200, `${name}: ${JSON.stringify(r.body)}`);
      steps[name] = { reads: w.meter.reads, says: Object.keys(r.body).sort(), body: r.body };
      return r.body;
    };
    const save = (name, items, o) => {
      w.put('invoices/i1', invoice(N, items, o));
      return step(name, 'sales', '/admin/posting/sync-invoice', { number: N });
    };
    const garden = hotelLine({ hotel: 'Sample Garden', from: '2027-01-15', to: '2027-01-19' });
    await save('a new invoice', [hotelLine(), garden, visaLine()]);
    await save('the same again', [hotelLine(), garden, visaLine()]);
    await save('a date changed', [hotelLine({ to: '2027-01-16' }), garden, visaLine()]);
    await save('a hotel taken off', [garden, visaLine()]);
    await save('the invoice cancelled', [garden, visaLine()], { status: 'cancelled' });
    w.put('invoices/i2', invoice('MF-INV-20261221-0002', Array.from({ length: 50 }, (_, i) =>
      hotelLine({ hotel: `Sample House ${i + 1}` }))));
    await step('fifty hotels, new', 'sales', '/admin/posting/sync-invoice', { number: 'MF-INV-20261221-0002' });
    w.put('invoices/i3', invoice('MF-INV-20261221-0003', [hotelLine()]));
    await step('a new invoice to the ledger', 'sales', '/admin/invoice-ledger', { id: 'i3' });
    await call('accounts', '/admin/posting/import', { service: 'hotel', source: 'stays.xlsx', table: [HEAD, ...TWO] });
    const ids = w.all('postingRows').sort((a, b) => a.line - b.line).map((r) => r.id);
    const { postings } = await step('two hotel rows posted', 'accounts', '/admin/posting/post', { ids,
      agentId: 'AG1', rates: Object.fromEntries(ids.map((i) => [i, 50000])) });
    await step('a posted entry corrected', 'accounts', '/admin/posting/edit-posted', { id: ids[0],
      fields: { checkOut: '2027-01-17' }, reason: 'the guest stays longer' });
    await step('a posting reversed', 'accounts', '/admin/posting/reverse',
      { invoice: postings[0].invoice, reason: 'wrong agent' });
    return steps;
  } finally {
    hc.mountHotelCheckins = mount; ib.ensureInvoiceBooking = ensure;
  }
}

test('what the stays cost: the reads of each call beside the same call without them', async (t) => {
  const [now, without] = [await workingDay(t, true), await workingDay(t, false)];
  const more = Object.fromEntries(Object.entries(now)
    .map(([k, v]) => [k, v.reads - without[k].reads]));
  assert.deepEqual(more, {
    'a new invoice': 3, 'the same again': 2, 'a date changed': 2,
    // Two more: the costs and the bills of the booking.
    'a hotel taken off': 4, 'the invoice cancelled': 4,
    'fifty hotels, new': 3,
    // This call made the booking before: two of the four are new.
    'a new invoice to the ledger': 4,
    // Two more, the first time: the supplier of each row.
    'two hotel rows posted': 5, 'a posted entry corrected': 2, 'a posting reversed': 4 });
});

test('the console gets the answer it always got', async (t) => {
  const [now, without] = [await workingDay(t, true), await workingDay(t, false)];
  for (const [name, step] of Object.entries(now)) {
    if (name === 'a new invoice to the ledger') continue; // it names the booking it made, as before
    assert.deepEqual(step.says, without[name].says, name);
  }
  for (const name of ['a new invoice', 'the same again', 'a date changed', 'the invoice cancelled']) {
    assert.deepEqual(now[name].body, without[name].body, name);
  }
  const { sync } = await open(t);
  assert.deepEqual((await sync('')).body, { error: 'Which invoice?' });
});

test('a booking the desk cancelled or completed is left alone, and no other is made', async (t) => {
  for (const stage of ['cancelled', 'completed']) {
    const { w, save, booking } = await open(t);
    await save(invoice(N, [hotelLine()]));
    booking().stage = stage;
    const before = w.text('confirmedBookings');
    await save(invoice(N, [hotelLine({ to: '2027-01-20' }), hotelLine({ hotel: 'Sample Inn' })]));
    assert.equal(w.text('confirmedBookings'), before);
  }
});

test('two live invoices with one number: a machine does not choose', async (t) => {
  const { w, save, call } = await open(t);
  w.put('invoices/i2', invoice(N, [hotelLine({ hotel: 'Sample Inn' })]));
  await save(invoice(N, [hotelLine()]));
  assert.equal(w.all('confirmedBookings').length, 0);
  const r = await call('sales', '/admin/invoice-travel', { id: 'i1' });
  assert.equal(r.status, 400);
  assert.match(r.body.error, /Two invoices have the number MF-INV-20261221-0001/);
});

// ── 9. A confirmation number typed on the booking ──────────────────────

test('a confirmation number typed on the booking goes to its own line, also when lines moved', async (t) => {
  const { w, save, call, stay } = await open(t);
  const towers = hotelLine(); const garden = hotelLine({ hotel: 'Sample Garden', from: '2027-01-15', to: '2027-01-18' });
  await save(invoice(N, [visaLine(), towers, garden]));
  await save(invoice(N, [garden, visaLine(), towers]));
  stay('inv2').supplierRef = 'TOWERS-1';
  const r = await call('desk', '/admin/hcn-sync', { booking: B });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  const hcn = (i) => (w.at('invoices/i1').items[i].details
    .find((d) => d.l === 'Hotel confirmation no. (HCN)') || {}).v;
  assert.deepEqual([hcn(0), hcn(2)], [undefined, 'TOWERS-1']);
  assert.equal(stay('inv3').supplierRef, '', 'the other hotel is not given it');
  // One hotel is taken off, and the other now stands where it stood.
  await save(invoice(N, [w.at('invoices/i1').items[2]]));
  assert.equal(stay('inv3').status, 'cancelled');
  stay('inv2').supplierRef = 'TOWERS-2';
  await call('desk', '/admin/hcn-sync', { booking: B });
  assert.equal(hcn(0), 'TOWERS-2');
  assert.equal(stay('inv3').supplierRef, '', 'and not the one that is gone');
});

// ── 10. The listener itself ────────────────────────────────────────────

test('a sync that fails or takes too long never fails the save', async (t) => {
  const express = require('../../server/node_modules/express');
  const { mountHotelCheckins, WAIT_MS } = require('../../server/hotel-checkins.js');
  assert.equal(WAIT_MS, 5000, 'the answer waits five seconds at most');
  const errors = []; const asked = [];
  const app = express();
  app.use(express.json());
  let run = async () => { throw new Error('the database is away'); };
  mountHotelCheckins(app, { express, db: {}, requireStaffAny: async () => ({ ok: false }),
    SUPER_ADMINS: [], log: { info() {}, warn() {}, error: (m, f) => errors.push([m, f]) },
    waitMs: 60, sync: (args) => { asked.push(args); return run(args); } });
  app.post('/admin/posting/edit-posted', (req, res) => {
    req.staffEmail = mail('accounts');
    res.status(200).json({ ok: true, invoice: 'MF-INV-2', oldInvoice: 'MF-INV-1' });
  });
  app.post('/admin/posting/post', (req, res) => { res.status(400).json({ error: 'no' }); });
  app.post('/admin/posting/reverse', (req, res) => { res.status(409).json({ ok: true, invoice: 'MF-INV-1' }); });
  app.post('/admin/quotation-confirm', (req, res) => { res.status(200).json({ ok: false, invoiceNumber: 'MF-INV-1' }); });
  const server = await new Promise((done) => { const s = app.listen(0, '127.0.0.1', () => done(s)); });
  t.after(() => { server.closeAllConnections(); server.close(); });
  const call = async (path) => {
    const at = Date.now();
    const r = await fetch(`http://127.0.0.1:${server.address().port}${path}`, { method: 'POST' });
    return { status: r.status, body: await r.json(), ms: Date.now() - at };
  };
  let r = await call('/admin/posting/edit-posted');
  assert.deepEqual([r.status, r.body], [200, { ok: true, invoice: 'MF-INV-2', oldInvoice: 'MF-INV-1' }]);
  assert.deepEqual(asked.map((a) => a.number), ['MF-INV-1', 'MF-INV-2'], 'both invoices, the old one first');
  assert.equal(asked[0].by, mail('accounts'), 'who saved it');
  assert.equal(errors.length, 2, 'logged');

  run = () => new Promise(() => {});
  r = await call('/admin/posting/edit-posted');
  assert.equal(r.status, 200);
  assert.ok(r.ms < 2000, 'the answer does not wait for ever');

  asked.length = 0;
  r = await call('/admin/posting/post');
  assert.deepEqual([r.status, r.body, asked.length], [400, { error: 'no' }, 0], 'a refusal is not listened to');
  r = await call('/admin/posting/reverse');
  assert.deepEqual([r.status, asked.length], [409, 0], 'nor anything but a 200');
  r = await call('/admin/quotation-confirm');
  assert.deepEqual([r.body.ok, asked.length], [false, 0], 'that says it is done');
});
