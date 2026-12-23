/**
 * Our supplier's name is not on the customer's invoice (question 3 of the
 * Posting Center import, 23 Dec). A transfer, an Umrah package or a tour may
 * have a Supplier, typed in the row or read from a "Vendor" column of the
 * sheet. It went onto the customer's line as one fact more, and the paper
 * prints every fact; the statement has always left it out.
 *
 *  1. posted: on no part of the invoice, of its sale entry or of what the
 *     invoice form offers; the row keeps it, and the vendor keeps his bill;
 *  2. an invoice from before: gone with the next correction of the entry.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingsupplier.test.mjs
 *
 * Every name, passport and address is made up.
 */
import { ACCOUNTS, SALES, postingWorld } from './posting-world.mjs';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail === '' ? '' : `\n        ${typeof detail === 'string' ? detail : JSON.stringify(detail)}`}`); fail++; }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const HIS = 'Sample Transfers and Hotels';
/** One row of each service that has a Supplier, and the facts its line says. */
const ROWS = {
  transport: [{ name: 'Test Traveller One', pickup: 'Sample Airport', dropoff: 'Makkah', vehicle: 'Bus', date: '2027-01-10', time: '14:30', passengers: 4 },
    ['Passenger name', 'Pickup', 'Drop-off', 'Vehicle or service', 'Date', 'Time', 'Passengers']],
  umrah: [{ name: 'Test Traveller Two', passportNumber: 'ZZ0000002', package: 'Economy 15 days', travelDate: '2027-01-10', returnDate: '2027-01-24', nights: 14,
    makkahHotel: 'Sample Towers', madinahHotel: 'Sample Garden', roomType: 'Quad' },
  ['Pilgrim name', 'Passport number', 'Package', 'Travel date', 'Return date', 'Nights', 'Makkah hotel', 'Madinah hotel', 'Room type']],
  tour: [{ name: 'Test Traveller Three', destination: 'Testland', travelDate: '2027-01-10', returnDate: '2027-01-17', passengers: 2, passportNumber: 'ZZ0000003' },
    ['Traveller name', 'Destination', 'Travel date', 'Return date', 'Passengers', 'Passport number']],
};
const stored = (service, fields) => ({ service, state: 'imported', line: 2, source: `${service}.xlsx`, key: `key-${service}`, agentId: 'AG1', agentName: 'Test Agent One',
  posting: null, cost: null, fields: { ...fields, supplier: HIS, agent: '', salePkr: 45000, note: '' }, errors: [], importedAt: '2026-12-22T05:00:00.000Z' });
const labels = (item) => item.details.map((d) => d.l);

for (const [service, [fields, facts]] of Object.entries(ROWS)) {
  console.log(`\n${service}`);
  const w = await postingWorld();
  w.put('postingRows/a', stored(service, fields));
  const offered = (await w.call(SALES, '/admin/posting/eligible')).body.travellers.find((t) => t.id === 'row:a');
  check('"Imported travellers" of the invoice form does not hand the name to the invoice', !!offered && !JSON.stringify(offered.details).includes(HIS), offered && offered.details);
  const r = await w.call(ACCOUNTS, '/admin/posting/post', { ids: ['a'], agentId: 'AG1', rates: { a: 45000 }, costs: { a: { vendorId: 'V1', costPkr: 30000 } } });
  const { invoice } = r.body.postings[0];
  const inv = w.get(`invoices/${invoice}`), sale = w.get(`finTxns/sale_${invoice}`);
  check('posted: his name is nowhere on the invoice, nor in its sale entry', !JSON.stringify([inv, sale]).includes(HIS), inv.items[0].details);
  check('everything else that was typed is on the line', same(labels(inv.items[0]), facts), labels(inv.items[0]));
  const bill = w.get(`finTxns/${invoice}-COST-1`);
  check('the entry still says who supplies it, and the vendor has his bill', w.get('postingRows/a').fields.supplier === HIS && bill.partyId === 'V1' && bill.amountPkr === 30000, bill);

  // As the invoice stood before: the name is on its line.
  w.put(`invoices/${invoice}`, { ...inv, items: [{ ...inv.items[0], details: [...inv.items[0].details, { l: 'Supplier', v: HIS }] }] });
  const edit = await w.call(ACCOUNTS, '/admin/posting/edit-posted', { id: 'a', fields: { name: 'Test Traveller Uno' } });
  const now = w.get(`invoices/${invoice}`).items[0];
  check('an invoice from before: the next correction of the entry takes the name off', edit.status === 200 && !JSON.stringify(now).includes(HIS)
    && same(labels(now), facts) && now.details[0].v === 'Test Traveller Uno', [edit.body, now]);
  w.close();
}

console.log(`\npostingsupplier: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
