// An invoice puts one confirmed booking on the Booking CRM, once.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const ib = require('../../functions/invoice-booking.js');
let pass = 0, fail = 0;
const check = (n, ok, d = '') => { if (ok) pass++; else { fail++; console.log('FAIL', n, d); } };
function fakeDb(seed) {
  const cols = seed;
  const col = (name) => ({
    doc: (id) => ({
      get: async () => ({ exists: !!(cols[name] || {})[id], id, data: () => (cols[name] || {})[id] }),
      create: async (v) => { cols[name] = cols[name] || {}; if (cols[name][id]) { const e = new Error('ALREADY_EXISTS'); e.code = 6; throw e; } cols[name][id] = v; },
      collection: (sub) => ({ add: async (v) => { (cols[`${name}/${sub}`] = cols[`${name}/${sub}`] || []).push(v); } }),
    }),
    where: (f, _op, v) => {
      const get = async () => {
        const docs = Object.entries(cols[name] || {}).filter(([, d]) => d[f] === v)
          .map(([id, d]) => ({ id, data: () => d, ref: { delete: async () => { delete cols[name][id]; } } }));
        return { empty: docs.length === 0, docs };
      };
      return { get, limit: () => ({ get }) };
    },
    orderBy: () => ({ limit: () => ({ get: async () => ({ docs: Object.keys(cols[name] || {}).map((id) => ({ id })) }) }) }),
  });
  return { collection: col, cols };
}
const inv = { kind: 'invoice', status: 'unpaid', number: 'MF-INV-20261215-0003', customerName: 'Azam Ali', phone: '0300', dept: 'ticketing', createdBy: 'sana@x.test', createdAt: '2026-12-15T05:00:00.000Z', items: [{ title: 'LHE to JED', qty: 2, unitPkr: 85500 }] };
const b = ib.bookingOf(inv, '2026-12-15T06:00:00.000Z');
check('number follows the invoice', b.number === 'MF-BKG-20261215-0003', b.number);
check('customer, owner and link', b.customerName === 'Azam Ali' && b.assignedTo === 'sana@x.test' && b.invoiceNumber === inv.number && b.stage === 'confirmed');
check('a ticket invoice is a flight', b.components.length === 1 && b.components[0].kind === 'flight' && b.components[0].pax === 2 && b.components[0].sellPkr === 171000);
check('a receipt is no booking', ib.bookingOf({ ...inv, kind: 'receipt' }, 'x') === null);
check('a cancelled invoice is no booking', ib.bookingOf({ ...inv, status: 'cancelled' }, 'x') === null);
check('an agent invoice is named for the agency', ib.bookingOf({ ...inv, agencyName: 'Al Noor' }, 'x').customerName === 'Al Noor');
const db = fakeDb({ invoices: { i1: inv, i2: { ...inv, number: 'MF-INV-20261215-0004' } }, confirmedBookings: { 'MF-BKG-OLD': { invoiceNumber: 'MF-INV-20261215-0004' } } });
const first = await ib.ensureInvoiceBooking(db, 'i1');
check('created once', first.created && !!db.cols.confirmedBookings['MF-BKG-20261215-0003']);
check('timeline entry written', (db.cols['confirmedBookings/timeline'] || []).length === 1);
const again = await ib.ensureInvoiceBooking(db, 'i1');
check('a second save makes nothing', !again.created && again.number === 'MF-BKG-20261215-0003');
const linked = await ib.ensureInvoiceBooking(db, 'i2');
check('a booking already linked is kept', !linked.created && linked.number === 'MF-BKG-OLD');
const sweep = await ib.runInvoiceBookingSweep(db);
check('the sweep adds nothing twice', sweep.made === 0 && Object.keys(db.cols.confirmedBookings).length === 2);
// Raised from a booking: that booking is the record.
db.cols.confirmedBookings['MF-BKG-STAFF'] = { invoiceNumber: '', createdAt: 'a', updatedAt: 'b' };
db.cols.invoices.i3 = { ...inv, number: 'MF-INV-20261215-0009', bookingNumber: 'MF-BKG-STAFF' };
const fromBooking = await ib.ensureInvoiceBooking(db, 'i3');
check('an invoice raised from a booking makes no second booking', !fromBooking.created && fromBooking.number === 'MF-BKG-STAFF' && !db.cols.confirmedBookings['MF-BKG-20261215-0009']);
check('a b2b invoice makes a b2b booking', ib.bookingOf({ ...inv, partyType: 'b2b', agentId: 'ag1' }, 'x').partyType === 'b2b' && ib.bookingOf({ ...inv, partyType: 'b2b', agentId: 'ag1' }, 'x').agentId === 'ag1');
// An old copy: the booking made from the invoice and the staff's own booking both name it.
db.cols.confirmedBookings['MF-BKG-COPY'] = { invoiceNumber: 'MF-INV-X', fromInvoice: true, createdAt: 't', updatedAt: 't' };
db.cols.confirmedBookings['MF-BKG-REAL'] = { invoiceNumber: 'MF-INV-X', createdAt: 't', updatedAt: 'u' };
db.cols.confirmedBookings['MF-BKG-EDITED'] = { invoiceNumber: 'MF-INV-Y', fromInvoice: true, createdAt: 't', updatedAt: 'later' };
db.cols.confirmedBookings['MF-BKG-REAL2'] = { invoiceNumber: 'MF-INV-Y', createdAt: 't', updatedAt: 'u' };
await ib.runInvoiceBookingSweep(db);
check('the untouched copy is removed, the staff booking kept', !db.cols.confirmedBookings['MF-BKG-COPY'] && !!db.cols.confirmedBookings['MF-BKG-REAL']);
check('a copy somebody worked on is never removed', !!db.cols.confirmedBookings['MF-BKG-EDITED']);
// Travel details of an Umrah invoice become price-free booking services.
{
  const tc = ib.travelComponents({ travel: {
    hotels: [{ city: 'Makkah', hotel: 'Kiswa Towers', roomType: 'Quad', checkIn: '2027-01-10', checkOut: '2027-01-16', confirmNo: 'HCN-1' }, 'junk'],
    transport: [{ route: 'JED - MAK', vehicle: 'Bus', date: 'not a day' }],
    flights: [{ flightNo: 'PK741', from: 'Lahore', to: 'Jeddah', departOn: '2027-01-10', returnOn: '2027-01-20' }] } });
  check('travel: one service per row, junk dropped', tc.map((c) => `${c.id}:${c.kind}`).join() === 'trvH1:hotel,trvT1:transport,trvF1:flight', JSON.stringify(tc.map((c) => c.id)));
  check('travel: never priced', tc.every((c) => c.sellPkr === 0 && c.status === 'draft'));
  check('travel: hotel dates are Lahore midnights', tc[0].startAt === '2027-01-09T19:00:00.000Z' && tc[0].endAt === '2027-01-15T19:00:00.000Z', tc[0].startAt);
  check('travel: hotel fields the voucher reads', tc[0].fields.hotelName === 'Kiswa Towers' && tc[0].fields.city === 'Makkah' && tc[0].supplierRef === 'HCN-1');
  check('travel: a bad date is left out', !('startAt' in tc[1]));
  check('travel: none typed, none made', ib.travelComponents({}).length === 0 && ib.travelComponents({ travel: { hotels: 'x' } }).length === 0);
}
// The sale agent (owner, 19 Dec): a booking made from an invoice carries it.
{
  check('sale agent: an older invoice without one gives a booking without one', !('saleAgent' in b));
  const sa = ib.bookingOf({ ...inv, saleAgent: 'Sana@X.test', createdBy: 'sana@x.test', enteredBy: 'nida.accounts@x.test' }, 'x');
  check('sale agent: carried onto the booking, in lower case; the booking is still the sale agent\'s',
    sa.saleAgent === 'sana@x.test' && sa.assignedTo === 'sana@x.test' && sa.createdBy === 'sana@x.test', JSON.stringify(sa));
  const office = ib.bookingOf({ ...inv, saleAgent: '', createdBy: 'nida.accounts@x.test' }, 'x');
  check('sale agent: the office\'s own sale stays \'\' on the booking', office.saleAgent === '' && office.assignedTo === 'nida.accounts@x.test');
  check('sale agent: anything that is not text is not copied', !('saleAgent' in ib.bookingOf({ ...inv, saleAgent: null }, 'x'))
    && !('saleAgent' in ib.bookingOf({ ...inv, saleAgent: 7 }, 'x')));
  const sdb = fakeDb({ invoices: { s1: { ...inv, number: 'MF-INV-20261219-0001', saleAgent: 'omar@x.test', createdBy: 'omar@x.test' } }, confirmedBookings: {} });
  await ib.ensureInvoiceBooking(sdb, 's1');
  check('sale agent: the stored booking carries it', sdb.cols.confirmedBookings['MF-BKG-20261219-0001'].saleAgent === 'omar@x.test');
}
console.log(`invoicebooking: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
