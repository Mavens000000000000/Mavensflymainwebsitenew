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
    where: (f, _op, v) => ({ limit: () => ({ get: async () => {
      const docs = Object.entries(cols[name] || {}).filter(([, d]) => d[f] === v).map(([id]) => ({ id }));
      return { empty: docs.length === 0, docs };
    } }) }),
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
console.log(`invoicebooking: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
