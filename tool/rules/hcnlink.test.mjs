import { createRequire } from 'node:module';
import { hotelWorld } from './hotel-world.mjs';
const require = createRequire(import.meta.url);
const { syncHcn, hcnOfItem, LABEL } = require('../../functions/hcn-link.js');
const { cleanItems } = require('../../functions/quotation-confirm.js');
const { bookingOf } = require('../../functions/invoice-booking.js');
let pass = 0, fail = 0;
const ok = (n, c) => { if (c) pass++; else { fail++; console.log('FAIL', n); } };
/** The rig database, with its documents at `data.<collection>.<id>`. */
function fakeDb(seed) {
  const w = hotelWorld(seed);
  const data = Object.fromEntries(Object.entries(seed).map(([col, docs]) =>
    [col, Object.fromEntries(Object.keys(docs).map((id) => [id, w.at(`${col}/${id}`)]))]));
  return Object.assign(w.db, { data });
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
// A line that only begins with the word is no hotel line: it takes no number, and the hotels still pair up.
db = fakeDb(seed());
db.data.invoices.I1.items.push({ title: 'Hotel · SANA SAMPLE · Passport ZZ0000001', qty: 1, unitPkr: 0, details: [{ l: 'Traveller', v: 'SANA SAMPLE' }] },
  { title: 'Hotel transfer Jeddah to Makkah', qty: 1, unitPkr: 10 });
db.data.quotations.Q1.quotation.lines.hotels[1].confirmationNo = 'SW-9';
await syncHcn(db, { quotation: 'Q1', from: 'quotation' });
ok('a billed traveller and a hotel transfer are no hotels', hcnOfItem(db.data.invoices.I1.items[0]) === 'SW-9' && !hcnOfItem(db.data.invoices.I1.items[3]) && !hcnOfItem(db.data.invoices.I1.items[4]));
const facts = (i) => db.data.invoices.I1.items[i].details.map((d) => `${d.l}: ${d.v}`).join(', ');
// The number stands on the line under another label: it is corrected there, never written twice.
db = fakeDb(seed());
db.data.invoices.I1.items[0].details = [{ l: 'Hotel', v: 'Swissotel' }, { l: 'Booking reference', v: 'R-1' }];
db.data.confirmedBookings.B1.components[0].supplierRef = 'R-1';
r = await syncHcn(db, { booking: 'B1', from: 'booking' });
ok('the same number under another label is no change on the invoice', facts(0) === 'Hotel: Swissotel, Booking reference: R-1');
db.data.confirmedBookings.B1.components[0].supplierRef = 'R-2';
await syncHcn(db, { booking: 'B1', from: 'booking' });
ok('a corrected one is corrected in place', facts(0) === 'Hotel: Swissotel, Booking reference: R-2');
// The invoice's own copy, its lines in another order since (invoice-stays.js): each service keeps its own number.
db = fakeDb(seed());
Object.assign(db.data.confirmedBookings.B1, { fromInvoice: true, invoiceStays: { header: { customerName: 'x' },
  inv1: { invoice: 'MF-INV-1', from: 'line', at: 2 }, inv3: { invoice: 'MF-INV-1', from: 'line', at: 0 } } });
db.data.confirmedBookings.B1.components[2].supplierRef = 'THIRD';
await syncHcn(db, { booking: 'B1', from: 'booking' });
ok('a moved line: the number goes where its service is', hcnOfItem(db.data.invoices.I1.items[0]) === 'THIRD' && !hcnOfItem(db.data.invoices.I1.items[2]) && !db.data.confirmedBookings.B1.components[0].supplierRef);
// Another hotel has no number yet: the first one's never goes to it, on any of the three papers.
const named = () => { const d = fakeDb(seed()); const { Q1 } = d.data.quotations; const { I1 } = d.data.invoices; const { B1 } = d.data.confirmedBookings;
  Q1.quotation.lines.hotels[1].confirmationNo = 'SW-1'; I1.items[0].details.push({ l: LABEL, v: 'SW-1' });
  Object.assign(B1.components[0], { supplierRef: 'SW-1', fields: { hotelName: 'Swissotel Makkah' } });
  return { d, hotel: Q1.quotation.lines.hotels[1], line: I1.items[0], service: B1.components[0],
    all: () => [Q1.quotation.lines.hotels[1].confirmationNo, hcnOfItem(I1.items[0]), B1.components[0].supplierRef].join('|') }; };
let n = named(); r = await syncHcn(n.d, { quotation: 'Q1', from: 'quotation' });
ok('one hotel, one number: nothing to do', r.changed === 0 && n.all() === 'SW-1|SW-1|SW-1');
n = named(); Object.assign(n.hotel, { hotel: 'Pullman Zamzam', confirmationNo: '' });
r = await syncHcn(n.d, { quotation: 'Q1', from: 'quotation' });
ok('the quotation is changed to another hotel: it takes no number of the first', r.changed === 0 && n.all() === '|SW-1|SW-1');
n.hotel.confirmationNo = 'PZ-7'; await syncHcn(n.d, { quotation: 'Q1', from: 'quotation' });
ok('its own number waits for the invoice to name that hotel', n.all() === 'PZ-7|SW-1|SW-1');
n.line.details = [{ l: 'Hotel', v: 'Pullman Zamzam' }]; await syncHcn(n.d, { invoiceId: 'I1', from: 'quotation' });
ok('then it goes there, and not to the booking of the first hotel', n.all() === 'PZ-7|PZ-7|SW-1');
n = named(); n.line.details = [{ l: 'Hotel', v: 'Pullman Zamzam' }];
for (const from of ['booking', 'invoice', 'quotation']) await syncHcn(n.d, { invoiceId: 'I1', from });
ok('the invoice names another hotel: no number of the first, whoever asks', n.all() === 'SW-1||SW-1');
n = named(); Object.assign(n.service, { supplierRef: 'PZ-7', fields: { hotelName: 'Pullman Zamzam Makkah' } });
await syncHcn(n.d, { booking: 'B1', from: 'booking' });
ok('the desk changed the hotel on the booking: its number stays there', n.all() === 'SW-1|SW-1|PZ-7');
n = named(); Object.assign(n.service, { supplierRef: 'SW-2', fields: { hotelName: 'The Swissotel Al Maqam, Makkah' } });
await syncHcn(n.d, { booking: 'B1', from: 'booking' });
ok('one hotel typed in two ways is one hotel', n.all() === 'SW-2|SW-2|SW-2');
console.log(`hcnlink: ${pass} passed, ${fail} failed`); process.exit(fail ? 1 : 0);
