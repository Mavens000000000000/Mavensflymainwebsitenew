// The one-time repair of older hotel bookings (Settings, the CEO only):
// first what would change, with nothing written, then at most fifty invoices
// at a time. The proof that it is done is a second check that finds nothing.
//
//   NODE_PATH=$PWD/server/node_modules node --test tool/rules/hotelstaysrepair.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { hotelWorld, api, hotelLine, visaLine, invoice, mail, standing, told }
  from './hotel-world.mjs';

const require = createRequire(import.meta.url);
const { planOldStays, repairStays, skipReason, MAX_NUMBERS } =
  require('../../functions/stay-repair.js');
const { syncInvoiceStays } = require('../../functions/invoice-stays.js');

const NOW = new Date('2026-12-21T06:00:00.000Z');
const CEO = 'owner@example.test';
/** Everything the repair must never write. */
const OUTSIDE = ['invoices', 'finTxns', 'postingRows', 'bookingCosts', 'parties', 'staff'];

const num = (n) => `MF-INV-202612${String(n).padStart(2, '0')}-00${String(n).padStart(2, '0')}`;
const bk = (n) => num(n).replace('MF-INV', 'MF-BKG');

/**
 * The booking the program before this one made from an invoice: every line
 * a service with its title and price, the quantity as the number of guests,
 * and no hotel, date or guest.
 */
const oldCopy = (inv, o = {}) => ({ number: inv.number.replace('MF-INV', 'MF-BKG'),
  stage: 'confirmed', customerName: inv.agencyName || inv.customerName, phone: inv.phone,
  email: inv.email, dept: inv.dept, assignedTo: inv.createdBy, priority: 'normal',
  invoiceNumber: inv.number, partyType: inv.partyType, agentId: inv.agentId || '',
  components: inv.items.map((it, i) => ({ id: `inv${i + 1}`,
    kind: /^hotel/i.test(it.title) ? 'hotel' : /^visa/i.test(it.title) ? 'visa' : 'other',
    status: 'draft', supplierId: '', supplierName: '', supplierRef: '', tzLabel: 'PKT',
    pax: it.qty, sellPkr: it.unitPkr * it.qty, deadlines: [], fields: { title: it.title } })),
  tasks: [], notes: `Created from invoice ${inv.number}.`, createdBy: inv.createdBy,
  createdAt: '2026-12-01T09:00:00.000Z', confirmedAt: inv.createdAt,
  updatedAt: '2026-12-01T09:00:00.000Z', fromInvoice: true, ...o });

/** A hotel service as the booking form and the old travel box stored one. */
const service = (id, from, to, o = {}) => ({ id, kind: 'hotel', status: 'draft', supplierId: '',
  supplierName: '', supplierRef: '', tzLabel: 'PKT', pax: 0, sellPkr: 0, deadlines: [],
  startAt: `${from}T19:00:00.000Z`, endAt: `${to}T19:00:00.000Z`,
  fields: { hotelName: 'Sample Towers', city: 'Makkah', roomType: 'Quad', rooms: '1' }, ...o });
/** A booking the staff made in the Booking CRM. */
const staffBooking = (number, o = {}) => ({ number, stage: 'confirmed', customerName: 'Typed By Desk',
  phone: '0300 0000099', email: 'desk.customer@example.test', partyType: 'b2c', dept: 'hotels',
  invoiceNumber: '', tasks: [], createdBy: mail('desk'), createdAt: '2026-12-02T06:00:00.000Z',
  updatedAt: '2026-12-03T07:00:00.000Z', travelStartAt: '2027-01-09T19:00:00.000Z',
  travelEndAt: '2027-01-14T19:00:00.000Z',
  components: [service('c1', '2027-01-09', '2027-01-14', { status: 'confirmed' })], ...o });
const S1 = 'MF-BKG-261202-100001'; const S2 = 'MF-BKG-261202-100002';
const S3 = 'MF-BKG-261202-100003'; const S4 = 'MF-BKG-261202-100004';
const S5 = 'MF-BKG-261202-100005';

/** One older sale of every kind, by the number of its invoice. */
function books() {
  const day = (from, to, o = {}) => hotelLine({ from, to, ...o });
  const doc = (n, items, o) => invoice(num(n), items, { createdAt: '2026-11-20T06:00:00.000Z', ...o });
  const i = {
    // 1: its copy has the hotel, without hotel name, dates or guests.
    1: doc(1, [hotelLine({ rooms: 2, guests: ['Adeel Sample'], hcn: 'H-1' }), visaLine()]),
    // 2: no booking was ever made. 3: raised from a booking of the desk.
    2: doc(2, [day('2027-02-01', '2027-02-05')], { customerName: 'Sana Sample' }),
    3: doc(3, [hotelLine({ hcn: 'H-3' })], { bookingNumber: S1 }),
    // 4: a booking of the desk AND an old copy of one sale.
    4: doc(4, [hotelLine()]),
    5: doc(5, [hotelLine()], { status: 'cancelled' }),
    // 6 was deleted; see below. 7: the hotel was taken off later.
    7: doc(7, [visaLine()]),
    // 8: cancelled, but the desk has checked the guests in.
    8: doc(8, [{ title: 'Umrah package · 10 days', qty: 1, unitPkr: 300000, details: [] }],
      { status: 'cancelled' }),
    // 9: in house since 15 December, nobody could mark it.
    9: doc(9, [day('2026-12-15', '2026-12-28')], { customerName: 'Bilal Sample' }),
    // Left alone.
    10: { ...doc(10, [hotelLine()]), number: 'MF-INV-260814-0010' },
    11: doc(11, [hotelLine()], { customerName: 'TEST Adeel' }),
    12: doc(12, [hotelLine()]), 13: { ...doc(12, [day('2027-03-01', '2027-03-04')]) },
    14: doc(14, [hotelLine()]),
    15: doc(15, [day('2026-11-20', '2026-12-04')], { customerName: 'Omar Sample' }),
    16: doc(16, [hotelLine()], { bookingNumber: S3 }),
    17: doc(17, [{ title: 'Hotel Makkah five nights', qty: 1, unitPkr: 5000 }]),
    // Nothing about a hotel, or nothing left to say: never listed.
    18: doc(18, [visaLine()]),
    19: doc(19, [visaLine()], { customerName: 'Renamed Sample' }),
    20: doc(20, [visaLine()]),
    21: doc(21, [hotelLine()], { status: 'cancelled' }),
    22: doc(22, [{ title: 'Hotel Makkah five nights', qty: 1, unitPkr: 5000 }], { bookingNumber: S5 }),
  };
  const six = doc(6, [hotelLine()]);
  const eight = oldCopy(i[8], { components: [...oldCopy(i[8]).components,
    service('trvH1', '2026-12-18', '2026-12-26')],
  ops: { trvH1: { status: 'checkedIn', day: '2026-12-19', statusBy: mail('desk') } } });
  return {
    invoices: { ...Object.fromEntries(Object.entries(i).map(([k, v]) => [`i${k}`, v])),
      r1: { ...doc(90, []), number: 'MF-RCP-20261201-0001', kind: 'receipt', relatedNumber: num(1) } },
    confirmedBookings: {
      [bk(1)]: oldCopy(i[1]),
      [S1]: staffBooking(S1),
      [S2]: staffBooking(S2, { invoiceNumber: num(4) }), [bk(4)]: oldCopy(i[4]),
      [bk(5)]: oldCopy(i[5]),
      [bk(6)]: oldCopy(six),
      [bk(7)]: oldCopy(doc(7, [hotelLine(), visaLine()])),
      [bk(8)]: eight,
      [bk(9)]: oldCopy(i[9]),
      'MF-BKG-260814-0010': oldCopy(i[10]),
      [bk(11)]: oldCopy(i[11]),
      [bk(14)]: oldCopy(i[14], { stage: 'cancelled' }),
      [S3]: staffBooking(S3, { invoiceNumber: num(3) }),
      [bk(17)]: oldCopy(i[17]),
      [bk(18)]: oldCopy(i[18]),
      [bk(19)]: oldCopy(i[19], { customerName: 'Older Name' }),
      [bk(21)]: oldCopy(i[21], { stage: 'cancelled' }),
      // The desk typed the hotel and its dates; the invoice only names it.
      [S5]: staffBooking(S5),
      // A booking of the desk that no invoice was raised from.
      [S4]: staffBooking(S4),
    },
    finTxns: { t1: { voucher: 'sale', refNo: num(1), voided: false, amountPkr: 300000 } },
    bookingCosts: { [bk(1)]: { components: { inv1: 0 } } },
    postingRows: { p1: { service: 'hotel', fields: { name: 'Adeel Sample' } } },
    parties: { AG1: { name: 'Sample Travels', type: 'agent' } },
  };
}
const world = (seed = books()) => hotelWorld(seed);
const rows = (list) => list.rows.map((r) => [r.invoice, r.booking, r.name, r.hotel, r.checkIn, r.checkOut, r.what]);
const why = (list) => Object.fromEntries(list.rows.map((r) => [r.invoice, r.why]));

// ── The check ──────────────────────────────────────────────────────────

test('the check says what would change, in plain words, and writes nothing', async () => {
  const w = world();
  const before = w.text();
  const p = await planOldStays(w.db, { now: NOW });
  assert.equal(w.meter.writes, 0);
  assert.equal(w.text(), before, 'nothing was written');

  assert.deepEqual(rows(p.show), [
    [num(2), bk(2), 'Sana Sample', 'Sample Towers', '2027-02-01', '2027-02-05', 'new on the board'],
    [num(4), S2, 'Typed By Desk', 'Sample Towers', '2027-01-10', '2027-01-15', 'linked to its invoice'],
    [num(3), S1, 'Typed By Desk', 'Sample Towers', '2027-01-10', '2027-01-15', 'gets its confirmation number'],
    [num(1), bk(1), 'Adeel Sample', 'Sample Towers', '2027-01-10', '2027-01-15', 'gets its dates'],
    [num(9), bk(9), 'Bilal Sample', 'Sample Towers', '2026-12-15', '2026-12-28', 'gets its dates'],
  ].sort((a, b) => b[4].localeCompare(a[4]) || a[0].localeCompare(b[0])), 'the latest check-in first');
  assert.equal(p.show.count, 5);
  assert.deepEqual(p.show.rows[0], { invoice: num(2), booking: bk(2), name: 'Sana Sample', hotel: 'Sample Towers',
    checkIn: '2027-02-01', checkOut: '2027-02-05', what: 'new on the board' });

  assert.deepEqual(rows(p.cancel).map((r) => [r[0], r[1], r[6]]).sort(), [
    [num(4), bk(4), 'this sale is on another booking'],
    [num(5), bk(5), 'the invoice was cancelled'],
    [num(6), bk(6), 'the invoice was deleted'],
    [num(7), bk(7), 'taken off the invoice']]);
  assert.deepEqual(rows(p.flag), [[num(8), bk(8), 'Adeel Sample', 'Sample Towers',
    '2026-12-19', '2026-12-27', 'the invoice was cancelled']]);
  assert.deepEqual(why(p.left), {
    'MF-INV-260814-0010': 'August test number',
    [num(11)]: 'marked TEST',
    [num(12)]: 'two live invoices share this number',
    [num(14)]: 'closed by the desk',
    [num(15)]: 'its stays are over',
    [num(16)]: 'its booking is billed on another live invoice',
    [num(17)]: 'no check-in date on the invoice' });
  assert.equal(p.left.count, 7);
  assert.deepEqual(p.left.rows.find((r) => r.invoice === num(14)),
    { invoice: num(14), booking: bk(14), name: 'Adeel Sample', why: 'closed by the desk' });

  assert.deepEqual([...p.todo].sort(), [1, 2, 3, 4, 5, 6, 7, 8, 9].map(num),
    'the invoices to put right; the ones without a hotel are not named at all');
  assert.equal(p.bookings, 9);
  assert.equal(p.made, 1, 'one of them has no booking yet');
  assert.equal(p.unmarked, 1, 'one began in the last fifteen days and nobody could mark it');
  assert.deepEqual(p.read, { invoices: 21, bookings: 19 }, 'the receipt beside them is no invoice');
});

test('older sales in the words from before the rooms, and edited since in today’s: the check and the repair do the same', async () => {
  /** The same sales, their hotel lines and the titles of their old copies in other words. */
  const inWords = (line, title) => {
    const seed = books();
    for (const v of Object.values(seed.invoices)) v.items = v.items.map((it) => (/^Hotel ·/.test(it.title) ? line(it) : it));
    for (const c of Object.values(seed.confirmedBookings).flatMap((b) => b.components)) {
      if (/^Hotel ·/.test(c.fields.title || '')) c.fields.title = title(c.fields.title);
    }
    return seed;
  };
  const basis = (it, v) => it.details.filter((d) => d.l !== 'Rate basis').concat(v ? [{ l: 'Rate basis', v }] : []);
  const quoted = (more) => () => `Hotel: Sample Towers (Makkah, Quad) - 5 nights x 1 rooms${more} @ SAR 400`;
  const shared = (title) => `${title} · (per person sharing)`;
  for (const [title, was, now, then] of [
    [shared, (it) => ({ ...it, title: shared(it.title), details: basis(it, 'Per person') }),
      (it) => ({ ...it, title: shared(it.title), details: basis(it, 'Per person per night') }), 'the form'],
    [quoted(''), (it) => ({ ...it, title: quoted('')(), details: basis(it, '') }),
      (it) => ({ ...it, title: quoted(' (2 pax)')(), details: basis(it, 'Total') }), 'a quotation']]) {
    const [a, b] = [world(inWords(was, title)), world(inWords(now, title))];
    const [p, q] = [await planOldStays(a.db, { now: NOW }), await planOldStays(b.db, { now: NOW })];
    assert.equal(p.todo.length, 9, then);
    assert.deepEqual(q, p, `${then}: the check`);
    assert.deepEqual(await repairStays(b.db, { numbers: q.todo, by: CEO, now: NOW }),
      await repairStays(a.db, { numbers: p.todo, by: CEO, now: NOW }), `${then}: the repair`);
    const left = (w) => JSON.stringify(w.all('confirmedBookings')).replace(/"title":"Hotel[^"]*"/g, '"title":""');
    assert.equal(left(b), left(a), `${then}: the bookings`);
  }
});

test('the check reads every invoice and booking once, and two more for each stay it would cancel', async () => {
  const w = world();
  const size = (c) => w.all(c).length;
  w.reset();
  const p = await planOldStays(w.db, { now: NOW });
  assert.equal(p.cancel.count, 4);
  // Four bookings lose a stay; the copy beside a booking of the desk needs no look.
  assert.deepEqual(w.meter.by, { invoices: size('invoices'), confirmedBookings: size('confirmedBookings'),
    bookingCosts: 3, finTxns: 3 });
  assert.equal(w.meter.reads, size('invoices') + size('confirmedBookings') + 6);
});

// ── Putting it right ───────────────────────────────────────────────────

test('put right: every stay is on the board as its invoice says, and a second check finds nothing', async () => {
  const w = world();
  const outside = w.text(...OUTSIDE);
  const was = new Map(w.all('confirmedBookings').map((b) => [b.id, JSON.parse(JSON.stringify(b))]));
  const p = await planOldStays(w.db, { now: NOW });
  const out = await repairStays(w.db, { numbers: p.todo, by: CEO, now: NOW });
  assert.deepEqual(out, { changed: 9, same: 0, failed: [], stopped: false });
  assert.equal(w.text(...OUTSIDE), outside, 'invoices, ledger, costs and posting rows: byte for byte the same');

  const at = (id) => w.at(`confirmedBookings/${id}`);
  assert.deepEqual(told(at(bk(1)).components[0]), { hotel: 'Sample Towers', city: 'Makkah', room: 'Quad',
    rooms: '2', in: '2027-01-10', out: '2027-01-15', guests: 'Adeel Sample', hcn: 'H-1' });
  assert.equal(at(bk(1)).components[0].pax, 0, 'ten nights times rooms were never ten guests');
  assert.equal(at(bk(1)).travelEndAt, '2027-01-14T19:00:00.000Z', 'in the range the board reads');
  assert.equal(at(bk(1)).components[1].kind, 'visa');
  assert.equal(at(bk(1)).components[1].pax, 1, 'another service is not touched');
  assert.equal(at(S1).components[0].supplierRef, 'H-3', 'a blank of the desk’s booking is filled');
  assert.equal(at(S1).customerName, 'Typed By Desk');
  assert.equal(at(S1).invoiceStays.c1.invoice, num(3));
  assert.deepEqual([standing(at(S2)).length, standing(at(bk(4))).length], [1, 0], 'one sale, one stay');
  for (const n of [5, 6, 7]) assert.equal(at(bk(n)).components[0].status, 'cancelled', bk(n));
  assert.equal(at(bk(8)).components[1].status, 'draft', 'somebody checked these guests in');
  assert.deepEqual([at(bk(8)).invoiceStays.trvH1.gone, at(bk(8)).invoiceStays.trvH1.kept], ['cancelled', 'desk']);

  for (const b of w.all('confirmedBookings')) {
    const o = was.get(b.id);
    if (!o) continue;
    for (const k of ['updatedAt', 'createdAt', 'stage', 'ops', 'tasks', 'notes', 'assignedTo', 'invoiceNumber']) {
      assert.deepEqual(b[k], o[k], `${b.id} ${k}`);
    }
    assert.deepEqual(b.components.map((c) => c.id), o.components.map((c) => c.id), 'no service is gone');
  }
  for (const id of ['MF-BKG-260814-0010', bk(11), bk(14), bk(17), bk(18), bk(19), bk(21), S3, S4, S5]) {
    const { id: _, ...b } = was.get(id);
    assert.deepEqual(at(id), b, `${id} is left alone`);
  }
  for (const n of [12, 15, 20]) assert.equal(at(bk(n)), undefined, 'no booking is made of it');

  const again = await planOldStays(w.db, { now: NOW });
  assert.deepEqual([again.show.count, again.cancel.count, again.flag.count, again.bookings, again.todo],
    [0, 0, 0, 0, []], 'nothing is left to do');
  assert.deepEqual(why(again.left), why(p.left), 'what was left alone still is, and says why');
  assert.equal(again.unmarked, 0);
});

test('the booking it makes carries the dates of its invoice, so nobody is alerted about it', async () => {
  const w = world();
  await repairStays(w.db, { numbers: [num(2)], by: CEO, now: NOW });
  const b = w.at(`confirmedBookings/${bk(2)}`);
  assert.deepEqual([b.createdAt, b.updatedAt, b.confirmedAt], Array(3).fill('2026-11-20T06:00:00.000Z'));
  assert.equal(b.createdBy, mail('sales'), 'whoever made the invoice');
  assert.deepEqual(told(standing(b)[0]).in, '2027-02-01');
  const [e] = w.timeline(bk(2));
  assert.deepEqual([e.what, e.detail, e.by, 'before' in e],
    ['Older booking put right', `Booking created: From invoice ${num(2)}`, CEO, false]);
});

test('the history keeps each booking as it was, so that one can be put back by hand', async () => {
  const w = world();
  const old = JSON.parse(JSON.stringify(w.at(`confirmedBookings/${S1}`)));
  const copy = JSON.parse(JSON.stringify(w.at(`confirmedBookings/${bk(1)}`)));
  await repairStays(w.db, { numbers: [num(1), num(3)], by: CEO, now: NOW });
  const [e] = w.timeline(S1);
  assert.equal(w.timeline(S1).length, 1);
  assert.equal(e.what, 'Older booking put right');
  assert.equal(e.detail, `Hotel stay linked to invoice ${num(3)}: Confirmation no. none › H-3`);
  assert.deepEqual([e.by, e.invoice, e.componentIds, e.at], [CEO, num(3), ['c1'], NOW.toISOString()]);
  const { invoiceStays: _, ...now } = w.at(`confirmedBookings/${S1}`);
  assert.deepEqual({ ...now, ...e.before }, old, 'services and dates, exactly as they were');
  assert.deepEqual(w.timeline(bk(1))[0].before, { components: copy.components },
    'a booking that had no dates keeps that it had none');
  assert.ok(!/@|0300/.test(JSON.stringify(e.before)), 'no address and no phone number in the history');
});

test('the same press again: nothing is changed, nothing is written', async () => {
  const w = world();
  const numbers = [num(1), num(5), num(8)];
  assert.deepEqual(await repairStays(w.db, { numbers, by: CEO, now: NOW }),
    { changed: 3, same: 0, failed: [], stopped: false });
  const before = w.text();
  w.reset();
  assert.deepEqual(await repairStays(w.db, { numbers, by: CEO, now: NOW }),
    { changed: 0, same: 3, failed: [], stopped: false });
  assert.equal(w.text(), before);
  assert.equal(w.meter.writes, 0);
});

test('two to five reads for each invoice put right', async () => {
  const reads = {};
  for (const n of [1, 2, 3, 4, 5, 6, 7, 8]) {
    const w = world();
    await repairStays(w.db, { numbers: [num(n)], by: CEO, now: NOW });
    reads[n] = w.meter.reads;
  }
  assert.deepEqual(reads, { 1: 2, 2: 3, 3: 3, 4: 3, 5: 4, 6: 4, 7: 4, 8: 2 });
});

test('left alone, whoever asks: August numbers, TEST and the other reasons hold in the repair itself', async () => {
  const w = world();
  const before = w.text();
  const numbers = ['MF-INV-260814-0010', ...[11, 12, 14, 15, 16].map(num), 'MF-INV-20261201-9999'];
  assert.deepEqual(await repairStays(w.db, { numbers, by: CEO, now: NOW }),
    { changed: 0, same: 7, failed: [], stopped: false });
  assert.equal(w.text(), before);
});

test('the word TEST, wherever it stands, and the mark isTest', () => {
  const line = hotelLine(); const inv = invoice(num(1), [line]); const b = oldCopy(inv);
  assert.equal(skipReason(bk(1), b, inv), '');
  assert.equal(skipReason('MF-BKG-260801-0001', b, inv), 'August test number');
  assert.equal(skipReason('', null, { ...inv, number: 'MF-INV-260801-0001' }), 'August test number',
    'the number a copy would get');
  for (const [what, booking, bill] of [
    ['isTest on the booking', { ...b, isTest: true }, inv],
    ['isTest on the invoice', b, { ...inv, isTest: true }],
    ['the customer', b, { ...inv, customerName: 'Test Customer' }],
    ['the agency', b, { ...inv, agencyName: 'TEST TRAVELS' }],
    ['the notes', b, { ...inv, notes: 'a test invoice, please ignore' }],
    ['a line', b, { ...inv, items: [visaLine(), { title: 'Hotel · TEST' }] }],
    ['a guest', b, { ...inv, items: [hotelLine({ guests: ['Adeel Sample', 'TEST GUEST'] })] }],
    ['the customer of the booking', { ...b, customerName: 'TEST' }, inv],
    ['the notes of the booking', { ...b, notes: 'TEST booking' }, null],
    ['a service', { ...b, components: [{ id: 'c1', fields: { title: 'TEST hotel' } }] }, null],
    ['a guest on the booking', { ...b, components: [{ id: 'c1', fields: { travellers: 'Sana Sample\nTest Guest' } }] }, null],
  ]) assert.equal(skipReason(bk(1), booking, bill), 'marked TEST', what);
  for (const name of ['Testa Sample', 'Contest Travels', 'Greatest Tours']) {
    assert.equal(skipReason(bk(1), b, { ...inv, customerName: name }), '', name);
  }
});

test('only what the board can show is promised; the rest is named beside it', async () => {
  const two = invoice(num(1), [hotelLine(), { title: 'Hotel · Sample Inn', qty: 1, unitPkr: 1, details: [{ l: 'Hotel', v: 'Sample Inn' }] }]);
  const gone = invoice(num(2), [hotelLine(), hotelLine({ hotel: 'Sample Inn' })]);
  const cancelledByDesk = oldCopy(gone); cancelledByDesk.components[1].status = 'cancelled';
  // The desk cancelled the only hotel of this one, and typed the dates the invoice of that one lacks.
  const ended = invoice(num(4), [hotelLine()], { bookingNumber: S1 });
  const endedByDesk = staffBooking(S1, { components: [service('c1', '2027-01-09', '2027-01-14', { status: 'cancelled' })] });
  const bare = invoice(num(5), [{ title: 'Hotel Makkah five nights', qty: 1, unitPkr: 5000 }]);
  const datedByDesk = oldCopy(bare); datedByDesk.components[0].startAt = '2027-01-09T19:00:00.000Z';
  // Cancelled test invoices: one left a stay with dates on the board, one did not.
  const august = (n) => ({ ...invoice(num(3), [visaLine()], { status: 'cancelled' }), number: `MF-INV-260801-000${n}` });
  const w = hotelWorld({ invoices: { i1: two, i2: gone, i3: august(1), i4: august(2), i5: ended, i6: bare }, confirmedBookings: {
    [bk(1)]: oldCopy(two), [bk(2)]: cancelledByDesk, [S1]: endedByDesk, [bk(5)]: datedByDesk,
    'MF-BKG-260801-0001': oldCopy(august(1), { components: [service('trvH1', '2026-12-18', '2026-12-26')] }),
    'MF-BKG-260801-0002': oldCopy(august(2)) } });
  const p = await planOldStays(w.db, { now: NOW });
  assert.deepEqual(p.show.rows.map((r) => [r.invoice, r.hotel, r.what]), [
    [num(1), 'Sample Towers', 'gets its dates'], [num(2), 'Sample Towers', 'gets its dates']],
  'not the hotel without a date, and not the one the desk cancelled');
  assert.deepEqual(why(p.left), { [num(1)]: 'no check-in date on the invoice', 'MF-INV-260801-0001': 'August test number' });
  await repairStays(w.db, { numbers: p.todo, by: CEO, now: NOW });
  assert.equal(w.at(`confirmedBookings/${bk(2)}`).components[1].status, 'cancelled');
  assert.deepEqual((await planOldStays(w.db, { now: NOW })).todo, []);
});

test('a booking of the Booking CRM and a sale of today need no repair', async () => {
  const w = hotelWorld({ confirmedBookings: { [S4]: staffBooking(S4) },
    invoices: { i1: invoice(num(1), [hotelLine()]) } });
  await syncInvoiceStays(w.db, { number: num(1), by: mail('sales'), now: NOW });
  const p = await planOldStays(w.db, { now: NOW });
  assert.deepEqual([p.show.count, p.cancel.count, p.flag.count, p.left.count, p.todo], [0, 0, 0, 0, []]);
});

test('a stay in the house whose invoice says something else: flagged once, with the words; a bill is named', async () => {
  // Both were made by today's program; the saves after it were never heard.
  const w = hotelWorld({ invoices: { i1: invoice(num(1), [hotelLine()]), i2: invoice(num(2), [hotelLine()]) } });
  for (const n of [1, 2]) await syncInvoiceStays(w.db, { number: num(n), now: NOW });
  w.at(`confirmedBookings/${bk(1)}`).ops = { inv1: { status: 'checkedIn', day: '2027-01-10' } };
  w.at('invoices/i1').items = [hotelLine({ to: '2027-01-17', rooms: 2 })];
  w.at('invoices/i2').status = 'cancelled';
  w.put(`bookingCosts/${bk(2)}`, { components: { inv1: 40000 } });
  const p = await planOldStays(w.db, { now: NOW });
  assert.deepEqual(p.flag.rows.map((r) => [r.invoice, r.checkOut, r.what]).sort(), [
    [num(1), '2027-01-15', 'the invoice says Check-out 17 Jan 2027 · Rooms 2'],
    [num(2), '2027-01-15', "the invoice was cancelled; a supplier's bill still stands"]]);
  assert.deepEqual([p.show.count, p.cancel.count, p.unmarked], [0, 0, 0]);
  assert.deepEqual(await repairStays(w.db, { numbers: p.todo, by: CEO, now: NOW }), { changed: 2, same: 0, failed: [], stopped: false });
  assert.deepEqual(w.at(`confirmedBookings/${bk(1)}`).invoiceStays.inv1.says, { checkOut: '2027-01-17', rooms: '2' });
  const again = await planOldStays(w.db, { now: NOW });
  assert.deepEqual([again.flag.count, again.todo], [0, []], 'it is on the board now, there is nothing left to do here');
});

test('one invoice that fails is named, and the others are still put right', async () => {
  const w = world();
  const run = w.db.runTransaction;
  let n = 0;
  w.db.runTransaction = (fn) => {
    n += 1;
    return n === 2 ? Promise.reject(new Error('the connection was cut')) : run(fn);
  };
  const out = await repairStays(w.db, { numbers: [num(1), num(2), num(3)], by: CEO, now: NOW });
  assert.deepEqual(out, { changed: 2, same: 0, stopped: false,
    failed: [{ invoice: num(2), error: 'Error: the connection was cut' }] });
});

test('the day’s allowance is used up: it stops, and says how far it got', async () => {
  const w = world();
  const run = w.db.runTransaction;
  let n = 0;
  w.db.runTransaction = (fn) => {
    n += 1;
    return n > 2 ? Promise.reject(new Error('8 RESOURCE_EXHAUSTED: Quota exceeded.')) : run(fn);
  };
  const out = await repairStays(w.db, { numbers: [1, 2, 3, 5].map(num), by: CEO, now: NOW });
  assert.deepEqual(out, { changed: 2, same: 0, failed: [], stopped: true });
  assert.equal(n, 3, 'the fourth is not tried');
});

test('three hundred rows a list at most; the count and the work are whole', async () => {
  const many = Array.from({ length: 320 }, (_, i) => invoice(`MF-INV-20261130-${1000 + i}`,
    [hotelLine({ from: '2027-01-10', to: '2027-01-12' })], { createdAt: '2026-11-30T06:00:00.000Z' }));
  const w = hotelWorld({ invoices: Object.fromEntries(many.map((d, i) => [`m${i}`, d])) });
  const p = await planOldStays(w.db, { now: NOW });
  assert.deepEqual([p.show.count, p.show.rows.length, p.todo.length, p.bookings, p.made],
    [320, 300, 320, 320, 320]);
});

test('one odd record is named and does not hide the others; a database that is away is no odd record', async () => {
  const w = world();
  w.at(`confirmedBookings/${bk(9)}`).invoiceStays = { inv1: null };
  w.at('invoices/i2').items.unshift({ title: { odd: true }, details: 'not a list' });
  const p = await planOldStays(w.db, { now: NOW });
  assert.deepEqual(p.left.rows.find((r) => r.invoice === num(9)), { invoice: num(9), booking: '',
    name: 'Bilal Sample', why: 'something on it could not be read' });
  assert.deepEqual([...p.todo].sort(), [1, 2, 3, 4, 5, 6, 7, 8].map(num));
  const out = await repairStays(w.db, { numbers: [num(9), num(1)], by: CEO, now: NOW });
  assert.deepEqual([out.changed, out.failed.map((f) => f.invoice), out.stopped], [1, [num(9)], false]);

  const away = world();
  const open = away.db.collection;
  away.db.collection = (name) => (name === 'bookingCosts'
    ? { doc: () => ({ get: async () => { throw new Error('14 UNAVAILABLE'); } }) } : open(name));
  await assert.rejects(planOldStays(away.db, { now: NOW }), /UNAVAILABLE/);
});

// ── The route ──────────────────────────────────────────────────────────

const PATH = '/admin/records/hotel-stays';
/** The same sales, moved to today: the route takes the real clock. */
function booksNow() {
  const day = (n) => new Date(Date.now() + 5 * 3600000 + n * 86400000).toISOString().slice(0, 10);
  const doc = invoice(num(1), [hotelLine({ from: day(5), to: day(9) })]);
  const past = invoice(num(2), [hotelLine({ from: day(-3), to: day(1) })]);
  return { invoices: { i1: doc, i2: past },
    confirmedBookings: { [bk(1)]: oldCopy(doc), [bk(2)]: oldCopy(past) } };
}

test('the route: the CEO checks, puts it right, and the next check is empty', async (t) => {
  const w = hotelWorld(booksNow());
  const { call, close } = await api(w);
  t.after(close);
  let r = await call('ceo', PATH, {});
  assert.equal(r.status, 200);
  assert.deepEqual(Object.keys(r.body).sort(), ['bookings', 'cancel', 'flag', 'left', 'made', 'ok',
    'read', 'show', 'todo', 'unmarked']);
  assert.deepEqual([r.body.ok, r.body.bookings, r.body.made, r.body.unmarked, r.body.read],
    [true, 2, 0, 1, { invoices: 2, bookings: 2 }]);
  assert.equal(w.all('activity').length, 0, 'a check leaves no line');

  r = await call('ceo', PATH, { apply: true, numbers: [...r.body.todo, r.body.todo[0], ''] });
  assert.deepEqual(r, { status: 200, body: { ok: true, changed: 2, same: 0, failed: [], stopped: false } });
  assert.equal(standing(w.at(`confirmedBookings/${bk(1)}`)).length, 1);
  const lines = w.all('activity');
  assert.deepEqual(lines.map((a) => [a.action, a.detail, a.module]),
    [['Older bookings put on Hotel check-ins and Transport dispatch', '2 bookings', 'settings']]);

  r = await call('ceo', PATH, {});
  assert.deepEqual([r.body.todo, r.body.bookings], [[], 0]);
  r = await call('ceo', PATH, { apply: true, numbers: [num(1)] });
  assert.deepEqual(r.body, { ok: true, changed: 0, same: 1, failed: [], stopped: false });
  assert.equal(w.all('activity').length, 1, 'nothing changed, no line');
});

test('the route: how far it got is the answer, also when the allowance ends there', async (t) => {
  const w = hotelWorld(booksNow());
  const { call, close } = await api(w);
  t.after(close);
  const full = () => { throw new Error('8 RESOURCE_EXHAUSTED: Quota exceeded.'); };
  const run = w.db.runTransaction; const open = w.db.collection; let n = 0;
  w.db.runTransaction = async (fn) => { n += 1; return n > 1 ? full() : run(fn); };
  w.db.collection = (name) => (name === 'activity' ? { doc: () => ({ set: async () => full() }) } : open(name));
  const r = await call('ceo', PATH, { apply: true, numbers: [num(1), num(2)] });
  assert.deepEqual(r, { status: 200, body: { ok: true, changed: 1, same: 0, failed: [], stopped: true } });
});

test('the route: only the CEO, and one to fifty numbers', async (t) => {
  const w = hotelWorld(booksNow());
  const { call, close } = await api(w);
  t.after(close);
  const before = w.text('confirmedBookings');
  for (const who of ['sales', 'accounts', 'desk', 'visitor']) {
    for (const body of [{}, { apply: true, numbers: [num(1)] }]) {
      const r = await call(who, PATH, body);
      assert.deepEqual([r.status, r.body], [403, { error: 'not authorised' }], who);
    }
  }
  assert.equal(MAX_NUMBERS, 50);
  for (const numbers of [undefined, [], [''], 'MF-INV-1', Array.from({ length: 51 }, (_, i) => `MF-INV-${i}`)]) {
    const r = await call('ceo', PATH, { apply: true, numbers });
    assert.deepEqual([r.status, r.body], [400, { error: 'Which invoices?' }]);
  }
  assert.equal(w.text('confirmedBookings'), before);
});
