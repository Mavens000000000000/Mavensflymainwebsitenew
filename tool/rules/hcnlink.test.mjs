import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { syncHcn, hcnOfItem, LABEL } = require('../../functions/hcn-link.js');
const { cleanItems } = require('../../functions/quotation-confirm.js');
const { bookingOf } = require('../../functions/invoice-booking.js');
let pass = 0, fail = 0;
const ok = (n, c) => { if (c) pass++; else { fail++; console.log('FAIL', n); } };
function fakeDb(seed) {
  const data = JSON.parse(JSON.stringify(seed));
  const snap = (col, id) => ({ id, exists: data[col][id] != null, data: () => data[col][id], ref: { col, id } });
  const setPath = (o, k, v) => { const p = k.split('.'); let x = o; while (p.length > 1) x = x[p.shift()]; x[p[0]] = v; };
  const col = (c) => ({
    doc: (id) => ({ col: c, id, get: async () => snap(c, id) }),
    where: (f, _o, v) => { const q = { limit: () => q, get: async () => ({ docs: Object.keys(data[c]).filter((id) => data[c][id][f] === v).map((id) => snap(c, id)) }) }; return q; },
  });
  return { data, collection: col, batch: () => { const ops = []; return { update: (r, u) => ops.push([r, u]), commit: async () => ops.forEach(([r, u]) => Object.entries(u).forEach(([k, v]) => setPath(data[r.col][r.id], k, v))) }; } };
}
const seed = () => ({
  quotations: { Q1: { quotation: { lines: { hotels: [
    { hotel: '', rateSar: 0 }, { hotel: 'Swissotel', rateSar: 600 }, { hotel: 'Pullman', rateSar: 500 }] } } } },
  invoices: { I1: { number: 'MF-INV-1', kind: 'invoice', quotationNumber: 'Q1', items: [
    { title: 'Hotel: Swissotel', qty: 1, unitPkr: 100, details: [{ l: 'Hotel', v: 'Swissotel' }] },
    { title: 'Visa: Umrah', qty: 1, unitPkr: 50 },
    { title: 'Hotel: Pullman', qty: 1, unitPkr: 90 }] } },
  confirmedBookings: { B1: { invoiceNumber: 'MF-INV-1', components: [
    { id: 'inv1', supplierRef: '' }, { id: 'inv2', supplierRef: 'VISA9' }, { id: 'inv3', supplierRef: '' }] } },
});
// cleanItems keeps what the app sends
const ci = cleanItems([{ title: 'Hotel: A', qty: 1, unitPkr: 10, details: [{ l: LABEL, v: 'H1' }, { l: 'x', v: '' }, { label: 'City', value: 'Makkah' }] }]);
ok('details kept as l/v', ci[0].details.length === 2 && ci[0].details[0].l === LABEL && ci[0].details[1].v === 'Makkah');
ok('hcn read from item', hcnOfItem(ci[0]) === 'H1');
const b = bookingOf({ number: 'MF-INV-20260101-0001', kind: 'invoice', dept: 'hotels', items: ci, createdBy: 'a@b' }, 'now');
ok('booking born with the HCN', b.components[0].supplierRef === 'H1');
// quotation -> invoice + booking
let db = fakeDb(seed()); db.data.quotations.Q1.quotation.lines.hotels[2].confirmationNo = 'PUL-77';
let r = await syncHcn(db, { quotation: 'Q1', from: 'quotation' });
ok('from quotation: invoice line 3', hcnOfItem(db.data.invoices.I1.items[2]) === 'PUL-77' && hcnOfItem(db.data.invoices.I1.items[0]) === '');
ok('from quotation: booking line 3 only', db.data.confirmedBookings.B1.components[2].supplierRef === 'PUL-77' && db.data.confirmedBookings.B1.components[1].supplierRef === 'VISA9');
ok('amounts untouched', db.data.invoices.I1.items[2].unitPkr === 90 && r.changed === 2);
// booking -> invoice + quotation
db = fakeDb(seed()); db.data.confirmedBookings.B1.components[0].supplierRef = 'SW-1';
await syncHcn(db, { booking: 'B1', from: 'booking' });
ok('from booking: invoice', hcnOfItem(db.data.invoices.I1.items[0]) === 'SW-1');
ok('from booking: quotation hotel 2 (first priced)', db.data.quotations.Q1.quotation.lines.hotels[1].confirmationNo === 'SW-1' && !db.data.quotations.Q1.quotation.lines.hotels[0].confirmationNo);
// corrected number on booking wins
db.data.confirmedBookings.B1.components[0].supplierRef = 'SW-2';
await syncHcn(db, { booking: 'B1', from: 'booking' });
ok('correction carried', hcnOfItem(db.data.invoices.I1.items[0]) === 'SW-2' && db.data.quotations.Q1.quotation.lines.hotels[1].confirmationNo === 'SW-2' && db.data.invoices.I1.items[0].details.length === 2);
// nothing typed -> nothing written; empty never wipes
db = fakeDb(seed()); r = await syncHcn(db, { quotation: 'Q1', from: 'quotation' }); ok('nothing to do', r.changed === 0);
db.data.invoices.I1.items[0].details.push({ l: LABEL, v: 'KEEP' });
await syncHcn(db, { quotation: 'Q1', from: 'quotation' });
ok('empty does not wipe; fills the rest', hcnOfItem(db.data.invoices.I1.items[0]) === 'KEEP' && db.data.quotations.Q1.quotation.lines.hotels[1].confirmationNo === 'KEEP');
// quotation hotels changed since invoicing: quotation side left alone
db = fakeDb(seed()); db.data.quotations.Q1.quotation.lines.hotels.pop(); db.data.confirmedBookings.B1.components[2].supplierRef = 'X';
await syncHcn(db, { booking: 'B1', from: 'booking' });
ok('unpaired quotation untouched, invoice still updated', hcnOfItem(db.data.invoices.I1.items[2]) === 'X' && !db.data.quotations.Q1.quotation.lines.hotels[1].confirmationNo);
r = await syncHcn(fakeDb(seed()), { quotation: 'NOPE' }); ok('no invoice, no error', r.ok && r.changed === 0);
console.log(`hcnlink: ${pass} passed, ${fail} failed`); process.exit(fail ? 1 : 0);
