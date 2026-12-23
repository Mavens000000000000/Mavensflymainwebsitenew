/**
 * The Traveller Register built from the stored facts (functions/traveller-register.js).
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/travellerregister.test.mjs
 *
 * Part 1 is the register as it was first tested; three status words were
 * changed on purpose on 19 Dec 2026 (Agent linked › Unposted, a booking
 * tag › Selected in Draft, a Posting Center posting › Posted to Agent).
 * Part 2 turns the defects the map proved (P1.x, M3, probe-register) into
 * assertions of the owner's seven words.
 */
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const tr = require('../../functions/traveller-register.js');
const { buildRegister } = tr;
let pass = 0, fail = 0;
const ok = (n, c, d = '') => { if (c) pass++; else { fail++; console.log('FAIL', n, d); } };

// ---------------------------------------------------------------- part 1
const r = buildRegister({
  accounts: { a1: { name: 'Al Noor Travels', type: 'agent' } },
  labels: { visa: 'Visa' },
  listed: [
    { accountId: 'a1', name: 'Ayesha Khan', passportNumber: 'AB1234567', source: 'group.xlsx', addedAt: '2026-12-01' },
    { accountId: 'a1', name: 'Bilal Ahmed', passportNumber: '', posted: [{ booking: 'BK-1', invoice: 'MF-INV-1', service: 'hotel' }] },
    { accountId: 'a1', name: '' }],
  rows: [
    { service: 'visa', state: 'imported', fields: { name: 'AYESHA KHAN', passportNumber: 'ab 1234567' }, agentId: 'a1', agentName: 'Al Noor Travels', source: 'visa.csv' },
    { service: 'visa', state: 'imported', fields: { name: 'Sara Ali', passportNumber: 'ZZ99' }, posting: { invoice: 'MF-INV-9' } },
    { service: 'visa', state: 'imported', fields: { name: 'Omar', passportNumber: 'X1' } },
    { service: 'visa', state: 'rejected', fields: { name: 'Bad Row', passportNumber: 'B0' } }],
});
const by = (n, list = r) => list.find((t) => t.name.toLowerCase() === n.toLowerCase());
ok('one line a person across list and sheet', r.filter((t) => /ayesha/i.test(t.name)).length === 1);
ok('both sources and the service kept', by('Ayesha Khan').sources.length === 2 && by('Ayesha Khan').services.includes('Visa') && by('Ayesha Khan').batches.length === 2);
// Changed on purpose: "Agent linked" and "Saved" are both Unposted now.
ok('allocated to an agent: Unposted, with the account', by('Ayesha Khan').status === 'Unposted' && by('Ayesha Khan').account === 'Al Noor Travels');
// Changed on purpose: a booking tag holds the traveller for the booking
// (owner decision D3); its invoice has no saved document here.
ok('a booking tag from a list: Selected in Draft for its booking', by('Bilal Ahmed').status === 'Selected in Draft' && by('Bilal Ahmed').bookings[0] === 'BK-1' && /On booking BK-1/.test(by('Bilal Ahmed').warning));
// Changed on purpose: with the ledger not read, a Posting Center
// posting (its sale is written with the row) reads Posted to Agent.
ok('posted sheet row', by('Sara Ali').status === 'Posted to Agent' && by('Sara Ali').invoices[0] === 'MF-INV-9');
ok('imported only', by('Omar').status === 'Imported');
ok('rejected and nameless left out', r.length === 4 && !by('Bad Row'));
ok('sorted by name', r.map((t) => t.name).join() === [...r.map((t) => t.name)].sort((a, b) => a.localeCompare(b)).join());

// ---------------------------------------------------------------- part 2
const accounts = {
  AG1: { name: 'Al Noor Travels', type: 'agent', code: 'AGT-101' },
  AG2: { name: 'Bismillah Tours', type: 'agent', code: 'AGT-102' },
  C1: { name: 'Rashid Walk-in', type: 'customer', code: 'CUS-7' },
  cash: { name: 'Walk-in / cash customer', type: 'customer' } };
const labels = { visa: 'Visa', hotel: 'Hotel', tour: 'Tour' };
const T0 = '2026-12-10T08:00:00.000Z';
const T1 = '2026-12-11T08:00:00.000Z';
const T2 = '2026-12-12T08:00:00.000Z';
const T3 = '2026-12-13T08:00:00.000Z';
const row = (id, name, pp, extra = {}) => ({ id, service: 'visa', batch: `B${id}`, state: 'imported',
  fields: { name, passportNumber: pp, visaType: 'Umrah' }, source: `${id}.xlsx`, importedAt: T0, ...extra });
const inv = (number, extra = {}) => ({ id: `doc-${number}`, number, kind: 'invoice', status: 'unpaid', partyType: 'b2b', ...extra });
const sale = (number, partyId, extra = {}) => ({ id: `sale_${number}`, voucher: 'sale', refNo: number, partyId, date: T2, voided: false, ...extra });

const rows = [
  // P1.16: a hold for an invoice waiting for discount approval.
  row('r-res', 'Reserved Rana', 'RS1000001', { agentId: 'AG1', agentName: 'Al Noor Travels',
    posting: { invoice: 'MF-INV-D1', via: 'invoice', reserved: true, account: 'agent', at: T1, by: 'sales@example.test' } }),
  // P1.4: linked to a number with no saved invoice yet.
  row('r-early', 'Early Ehsan', 'EE1000001', { agentId: 'AG1', agentName: 'Al Noor Travels',
    posting: { invoice: 'MF-INV-NEW', via: 'invoice', reserved: false, account: 'agent', at: T1 } }),
  // P1.26: on a saved invoice whose ledger post was refused (no sale).
  row('r-noledger', 'Ledger Less', 'LL1000009', { agentId: 'AG1', agentName: 'Al Noor Travels',
    posting: { invoice: 'MF-INV-NL', via: 'invoice', reserved: false, account: 'agent', at: T1 } }),
  // Posting Center posting to an agent, sale live.
  row('r-bulk', 'Bulk Bano', 'BB1000001', { agentId: 'AG1', agentName: 'Al Noor Travels', allocatedAt: T0,
    posting: { ref: 'MF-PST-0007', invoice: 'MF-INV-P7', txn: 'sale_MF-INV-P7', amountPkr: 45000, by: 'acc@example.test', byName: 'Accounts', at: T2 } }),
  // P1.18: Posting Center B2C posting (agentId holds the CUSTOMER id, no posting.account).
  row('r-b2c', 'Rafiq Btoc', 'RB5000002', { agentId: 'C1', agentName: 'Rashid Walk-in',
    posting: { ref: 'MF-PST-0008', invoice: 'MF-INV-P8', txn: 'sale_MF-INV-P8', amountPkr: 30000, at: T2 } }),
  // P1.19: allocated to an agent, then put on a B2C invoice from the editor.
  row('r-b2clink', 'Nadia Rev', 'NR5000003', { agentId: 'AG1', agentName: 'Al Noor Travels', customer: 'Rashid Walk-in',
    posting: { invoice: 'MF-INV-B2C', via: 'invoice', reserved: false, account: 'customer', at: T1 } }),
  // P1.22: a reversed Posting Center posting.
  row('r-rev', 'Imran Sheet', 'SH1000001', { agentId: 'AG1', agentName: 'Al Noor Travels', allocatedAt: T0, posting: null,
    reversals: [{ ref: 'MF-PST-0003', invoice: 'MF-INV-P3', amountPkr: 45000, by: 'acc@example.test', byName: 'Accounts', at: T2, reason: 'wrong agent' }] }),
  // Reversed, then allocated to another agent: free under the new agent.
  row('r-realloc', 'Moved Moin', 'MM1000001', { agentId: 'AG2', agentName: 'Bismillah Tours', allocatedAt: T3,
    reversals: [{ invoice: 'MF-INV-P4', at: T2, reason: 'wrong agent' }] }),
  // An editor invoice cancelled in Invoices & Receipts, not yet released.
  row('r-cxl', 'Kiran Bpost', 'KB5000001', { agentId: 'AG2', agentName: 'Bismillah Tours',
    posting: { invoice: 'MF-INV-C1', via: 'invoice', reserved: false, account: 'agent', at: T1, prevAgentId: '', prevAgentName: '' } }),
  // P5: a Posting Center invoice deleted while its sale is still live.
  row('r-del', 'Deleted Dua', 'DD1000001', { agentId: 'AG1', agentName: 'Al Noor Travels',
    posting: { ref: 'MF-PST-0009', invoice: 'MF-INV-P9', txn: 'sale_MF-INV-P9', at: T2 } }),
  // A sale voided in Vouchers while the invoice stays.
  row('r-void', 'Voided Vali', 'VV1000001', { agentId: 'AG1', agentName: 'Al Noor Travels',
    posting: { invoice: 'MF-INV-VD', via: 'invoice', reserved: false, account: 'agent', at: T1 } }),
  // probe-register §2: a hotel guest with no passport, before and after allocation.
  { id: 'r-hotel', service: 'hotel', batch: 'BH', state: 'imported', fields: { name: 'Huma Hotel', hotel: 'Hilton' }, source: 'hotel.xlsx', importedAt: T0 },
  // probe-register §3: one passport on a sheet row (Bismillah, on MF-INV-A) ...
  row('r-asad', 'Asad Both', 'AB7000001', { agentId: 'AG2', agentName: 'Bismillah Tours',
    posting: { invoice: 'MF-INV-A', via: 'invoice', reserved: false, account: 'agent', at: T1 } }),
  // probe-register §7: a sheet traveller with no passport.
  { id: 'r-ali', service: 'tour', batch: 'BT', state: 'imported', fields: { name: 'Ali Raza' }, source: 'tour.xlsx', importedAt: T0 },
];
const listed = [
  // ... and the same passport in two saved lists (Al Noor on MF-INV-B, Bismillah free).
  { id: 'l-asad1', accountId: 'AG1', accountName: 'Al Noor Travels', name: 'Asad Both', passportNumber: 'AB7000001', source: 'visa-list.xlsx', addedAt: T0,
    posted: [{ booking: '', componentId: '', service: 'Visa', invoice: 'MF-INV-B', via: 'invoice', reserved: false, at: T1 }] },
  { id: 'l-asad2', accountId: 'AG2', accountName: 'Bismillah Tours', name: 'Asad Both', passportNumber: 'AB7000001', source: 'agent2.xlsx', addedAt: T0, posted: [] },
  // M3: a list record released (the new released[] history).
  { id: 'l-lina', accountId: 'AG1', accountName: 'Al Noor Travels', name: 'List Lina', passportNumber: 'LL1000001', source: 'list.xlsx', addedAt: T0,
    posted: [], invoiceLinked: false, invoiceNumbers: ['MF-INV-LC'],
    released: [{ invoice: 'MF-INV-LC', service: 'Visa', reason: 'Invoice cancelled', by: 'acc@example.test', at: T2 }] },
  // D3: a booking tag of a cancelled booking, and one of a live booking.
  { id: 'l-kam', accountId: 'AG1', name: 'Kamran Booked', passportNumber: 'KM1000005', addedAt: T0,
    posted: [{ booking: 'BK-X', componentId: 'c1', service: 'Umrah', invoice: '', by: 'ops@example.test', at: T1 }] },
  { id: 'l-bus', accountId: 'AG1', name: 'Bushra Booking', passportNumber: 'BK1000004', addedAt: T0,
    posted: [{ booking: 'BK-1', componentId: 'c1', service: 'Umrah', invoice: '', by: 'ops@example.test', at: T1 }] },
  // probe-register §7: the cash list's "Ali  Raza" (two spaces), no passport.
  { id: 'l-ali', accountId: 'cash', accountName: 'Cash sale', name: 'Ali  Raza', passportNumber: '', addedAt: T0, posted: [] },
  // D1: visa and ticket for the same person on two live invoices (list record).
  { id: 'l-two', accountId: 'AG1', name: 'Two Services', passportNumber: 'TS1000001', addedAt: T0,
    posted: [{ service: 'Visa', serviceKey: 'visa', invoice: 'MF-INV-V2', via: 'invoice', reserved: false, at: T1 },
      { service: 'Air ticket', invoice: 'MF-INV-T2', via: 'invoice', reserved: false, at: T2 }] },
];
const invoices = new Map(Object.entries({
  'MF-INV-NL': inv('MF-INV-NL', { customerName: 'Al Noor Travels', agentId: 'AG1', ledgerPending: true, ledgerError: 'Sales confirmation pending' }),
  'MF-INV-P7': inv('MF-INV-P7', { id: 'MF-INV-P7', customerName: 'Al Noor Travels', agentId: 'AG1', postingRef: 'MF-PST-0007' }),
  'MF-INV-P8': inv('MF-INV-P8', { id: 'MF-INV-P8', partyType: 'b2c', agentId: '', customerName: 'Rashid Walk-in', postingRef: 'MF-PST-0008' }),
  'MF-INV-B2C': inv('MF-INV-B2C', { partyType: 'b2c', customerName: 'Rashid Walk-in' }),
  'MF-INV-C1': inv('MF-INV-C1', { status: 'cancelled', customerName: 'Bismillah Tours', cancelReason: 'Customer changed plan', cancelledAt: T3, cancelledBy: 'acc@example.test' }),
  'MF-INV-VD': inv('MF-INV-VD', { customerName: 'Al Noor Travels' }),
  'MF-INV-A': inv('MF-INV-A', { customerName: 'Bismillah Tours', agentId: 'AG2' }),
  'MF-INV-B': inv('MF-INV-B', { customerName: 'Al Noor Travels', agentId: 'AG1' }),
  'MF-INV-V2': inv('MF-INV-V2', { customerName: 'Al Noor Travels' }),
  'MF-INV-T2': inv('MF-INV-T2', { customerName: 'Al Noor Travels' }),
}));
const sales = new Map(Object.entries({
  'MF-INV-P7': sale('MF-INV-P7', 'AG1'),
  'MF-INV-P8': sale('MF-INV-P8', 'C1'),
  'MF-INV-B2C': sale('MF-INV-B2C', 'C1', { id: 'sale_doc-MF-INV-B2C', date: T3 }),
  'MF-INV-P9': sale('MF-INV-P9', 'AG1'),
  'MF-INV-VD': sale('MF-INV-VD', 'AG1', { voided: true, voidReason: 'wrong amount' }),
  'MF-INV-A': sale('MF-INV-A', 'AG2'),
  'MF-INV-B': sale('MF-INV-B', 'AG1'),
  'MF-INV-V2': sale('MF-INV-V2', 'AG1'),
}));
const bookings = new Map([['BK-X', { stage: 'cancelled', cancelledAt: T3 }], ['BK-1', { stage: 'confirmed' }]]);
const reg = buildRegister({ rows, listed, accounts, labels, invoices, sales, bookings });
const rec = (name, ref) => (by(name, reg) || { records: [] }).records.find((x) => !ref || x.ref === ref) || {};
const show = (name) => JSON.stringify(by(name, reg));

ok('P1.16 inverted: a reservation is Selected in Draft, not Posted',
  by('Reserved Rana', reg).status === 'Selected in Draft' && rec('Reserved Rana').reason === 'Waiting for discount approval'
  && by('Reserved Rana', reg).invoices[0] === 'MF-INV-D1', show('Reserved Rana'));
ok('P1.4 inverted: a link to a number with no saved invoice is Selected in Draft',
  by('Early Ehsan', reg).status === 'Selected in Draft' && rec('Early Ehsan').reason === 'Invoice not saved yet', show('Early Ehsan'));
ok('P1.26 inverted: a saved invoice with no sale in the ledger is Allocated to Invoice, not Posted',
  by('Ledger Less', reg).status === 'Allocated to Invoice' && rec('Ledger Less').partyName === 'Al Noor Travels'
  && rec('Ledger Less').postedAt === '', show('Ledger Less'));
ok('Posting Center posting with a live sale: Posted to Agent, with agent, date, reference and code',
  by('Bulk Bano', reg).status === 'Posted to Agent' && rec('Bulk Bano').partyName === 'Al Noor Travels'
  && rec('Bulk Bano').postedAt === T2 && rec('Bulk Bano').postingRef === 'MF-PST-0007' && rec('Bulk Bano').agentCode === 'AGT-101'
  && rec('Bulk Bano').invoice === 'MF-INV-P7', show('Bulk Bano'));
ok('P1.18 inverted: a B2C Posting Center posting is Posted to B2C Customer, never an agent',
  by('Rafiq Btoc', reg).status === 'Posted to B2C Customer' && rec('Rafiq Btoc').partyType === 'customer'
  && rec('Rafiq Btoc').partyName === 'Rashid Walk-in' && rec('Rafiq Btoc').accountType === 'customer'
  && by('Rafiq Btoc', reg).accountType === 'customer' && rec('Rafiq Btoc').agentCode === '', show('Rafiq Btoc'));
ok('P1.19 inverted: a B2C invoice link on an agent row names the customer',
  by('Nadia Rev', reg).status === 'Posted to B2C Customer' && rec('Nadia Rev').account === 'Rashid Walk-in'
  && rec('Nadia Rev').accountType === 'customer' && by('Nadia Rev', reg).account === 'Rashid Walk-in'
  // C-R3: an editor invoice's posting is quoted by its number, never by
  // a ledger entry's database id.
  && rec('Nadia Rev').postingRef === '' && rec('Nadia Rev').invoice === 'MF-INV-B2C', show('Nadia Rev'));
ok('P1.22 inverted: a reversed row is Cancelled or Reversed with its invoice and reason',
  by('Imran Sheet', reg).status === 'Cancelled or Reversed' && rec('Imran Sheet').invoice === 'MF-INV-P3'
  && rec('Imran Sheet').reason === 'wrong agent' && by('Imran Sheet', reg).invoices.length === 0
  && by('Imran Sheet', reg).warning === '', show('Imran Sheet'));
ok('allocated again after a reversal: Unposted under the new agent',
  by('Moved Moin', reg).status === 'Unposted' && by('Moved Moin', reg).account === 'Bismillah Tours', show('Moved Moin'));
ok('M3 inverted: a released list record is Cancelled or Reversed with its invoice and reason',
  by('List Lina', reg).status === 'Cancelled or Reversed' && rec('List Lina').invoice === 'MF-INV-LC'
  && rec('List Lina').reason === 'Invoice cancelled' && by('List Lina', reg).invoices.length === 0, show('List Lina'));
ok('P1.20 inverted: an invoice cancelled in Invoices & Receipts reads Cancelled or Reversed at once, before any release',
  by('Kiran Bpost', reg).status === 'Cancelled or Reversed' && rec('Kiran Bpost').reason === 'Customer changed plan'
  && rec('Kiran Bpost').at === T3 && by('Kiran Bpost', reg).invoices.length === 0, show('Kiran Bpost'));
ok('P5: a deleted Posting Center invoice whose sale is live still reads Posted to Agent',
  by('Deleted Dua', reg).status === 'Posted to Agent' && rec('Deleted Dua').postingRef === 'MF-PST-0009', show('Deleted Dua'));
ok('a voided sale on a saved invoice: Allocated to Invoice, saying the sale was voided',
  by('Voided Vali', reg).status === 'Allocated to Invoice' && rec('Voided Vali').reason === 'Sale entry voided', show('Voided Vali'));
ok('D3: the tag of a cancelled booking holds nothing (Cancelled or Reversed, Booking cancelled)',
  by('Kamran Booked', reg).status === 'Cancelled or Reversed' && rec('Kamran Booked').reason === 'Booking cancelled'
  && by('Kamran Booked', reg).bookings.length === 0, show('Kamran Booked'));
ok('D3: the tag of a live booking is Selected in Draft for that booking',
  by('Bushra Booking', reg).status === 'Selected in Draft' && rec('Bushra Booking').booking === 'BK-1'
  && by('Bushra Booking', reg).warning === 'On booking BK-1 (Umrah)', show('Bushra Booking'));

// Stable keys: probe-register §2 and §7 inverted.
const hotelBefore = by('Huma Hotel', reg).key;
const allocated = buildRegister({ rows: [{ ...rows.find((x) => x.id === 'r-hotel'), agentId: 'AG2', agentName: 'Bismillah Tours' }], accounts, labels });
ok('§2 inverted: a traveller with no passport keeps the key R:<row id> when allocated',
  hotelBefore === 'R:r-hotel' && allocated[0].key === 'R:r-hotel' && allocated[0].status === 'Unposted', `${hotelBefore} ${allocated[0].key}`);
const alis = reg.filter((t) => /^Ali\s+Raza$/.test(t.name));
ok('§7: two passport-less records with one name stay two people (L:/R:), never merged by name',
  alis.length === 2 && alis.some((t) => t.key === 'L:l-ali') && alis.some((t) => t.key === 'R:r-ali'), JSON.stringify(alis.map((t) => t.key)));

// One person on two agents: probe-register §3 inverted.
const asad = by('Asad Both', reg);
ok('§3 inverted: one passport, three records, both agents and both invoices shown',
  reg.filter((t) => t.name === 'Asad Both').length === 1 && asad.records.length === 3
  && asad.records.some((x) => x.ref === 'row:r-asad' && x.partyName === 'Bismillah Tours' && x.invoice === 'MF-INV-A')
  && asad.records.some((x) => x.ref === 'list:l-asad1' && x.partyName === 'Al Noor Travels' && x.invoice === 'MF-INV-B')
  && asad.records.some((x) => x.ref === 'list:l-asad2' && x.state === 'Unposted' && x.account === 'Bismillah Tours')
  && asad.invoices.length === 2 && asad.status === 'Posted to Agent', JSON.stringify(asad.records));
ok('the warning names every agent and invoice that holds the person',
  /On MF-INV-A for Bismillah Tours \(Visa\)/.test(asad.warning) && /On MF-INV-B for Al Noor Travels \(Visa\)/.test(asad.warning), asad.warning);
const two = by('Two Services', reg);
ok('D1: one list record on two live invoices for two services gives two records with their service keys',
  two.records.length === 2 && two.records.some((x) => x.serviceKey === 'visa' && x.state === 'Posted to Agent')
  && two.records.some((x) => x.serviceKey === 'ticket' && x.state === 'Allocated to Invoice')
  && two.status === 'Posted to Agent', JSON.stringify(two.records));
ok('every line keeps its old fields and gains status, warning and records',
  reg.every((t) => ['key', 'name', 'passportNumber', 'passportExpiry', 'dateOfBirth', 'nationality', 'account', 'accountType',
    'services', 'batches', 'invoices', 'bookings', 'status', 'addedAt', 'sources', 'warning', 'records'].every((k) => k in t))
  && reg.every((t) => tr.STATES.includes(t.status)));
ok('every record carries the contract fields',
  reg.flatMap((t) => t.records).every((x) => ['ref', 'source', 'service', 'serviceKey', 'importRef', 'file', 'account',
    'accountType', 'agentCode', 'state', 'invoice', 'booking', 'partyName', 'partyType', 'postedAt', 'postingRef',
    'reason', 'at'].every((k) => k in x)));
ok('record refs are row:/list: document ids, never the key', reg.flatMap((t) => t.records).every((x) => /^(row|list):/.test(x.ref)));

// Search, filters and pages.
const q = (s) => tr.filterRegister(reg, { q: s }).map((t) => t.name);
ok('search by passport (with spaces and lower case)', q('ab 7000001').join() === 'Asad Both' && q('rs1000001').join() === 'Reserved Rana');
ok('search by record ref', q('r-noledger').join() === 'Ledger Less' && q('list:l-lina').join() === 'List Lina');
ok('search by import reference (batch)', q('Br-bulk').join() === 'Bulk Bano');
ok('search by agent code and agent name', q('AGT-102').includes('Asad Both') && q('AGT-102').includes('Moved Moin') && q('rashid').includes('Rafiq Btoc'));
ok('search by invoice, booking and status words', q('MF-INV-P7').join() === 'Bulk Bano' && q('bk-1').includes('Bushra Booking')
  && q('posted b2c').sort().join() === 'Nadia Rev,Rafiq Btoc', JSON.stringify(q('posted b2c')));
ok('status filter', tr.filterRegister(reg, { status: 'Selected in Draft' }).map((t) => t.name).sort().join() === 'Bushra Booking,Early Ehsan,Reserved Rana');
ok('service filter keeps free saved-list people for any service',
  tr.filterRegister(reg, { service: 'hotel' }).map((t) => t.name).includes('Huma Hotel')
  && tr.filterRegister(reg, { service: 'Hotel' }).some((t) => t.name === 'Ali  Raza')
  && !tr.filterRegister(reg, { service: 'hotel' }).some((t) => t.name === 'Bulk Bano'));
ok('account filter by id or name',
  tr.filterRegister(reg, { account: 'AG2' }).map((t) => t.name).sort().join() === 'Asad Both,Kiran Bpost,Moved Moin'
  && tr.filterRegister(reg, { account: 'rashid walk-in' }).length === 2,
  JSON.stringify(tr.filterRegister(reg, { account: 'AG2' }).map((t) => t.name)));
const p1 = tr.pageRegister(reg, { limit: 5 });
const p2 = tr.pageRegister(reg, { limit: 5, after: p1.next });
const all = [];
for (let next = '', i = 0; i < 20; i++) {
  const p = tr.pageRegister(reg, { limit: 4, after: next });
  all.push(...p.lines); next = p.next; if (!next) break;
}
ok('pages follow on, none lost or repeated', p1.lines.length === 5 && p2.lines[0].key !== p1.lines[4].key
  && all.length === reg.length && new Set(all.map((t) => t.key)).size === reg.length);
ok('no limit: every line (older consoles)', tr.pageRegister(reg, {}).lines.length === reg.length && tr.pageRegister(reg, {}).next === '');

// Keys, service keys and the state function on their own.
ok('keyOf: passport, else the record', tr.keyOf('ab 12', 'row:x') === 'P:AB12' && tr.keyOf('', 'row:x') === 'R:x'
  && tr.keyOf('', 'list:y') === 'L:y' && tr.keyOf('', '') === '');
ok('serviceKeyOf: Posting Center services, invoice departments and labels',
  ['visa', 'visas', 'Visa'].every((x) => tr.serviceKeyOf(x) === 'visa')
  && ['ticket', 'ticketing', 'groupTickets', 'Air ticket', 'Group tickets'].every((x) => tr.serviceKeyOf(x) === 'ticket')
  && ['umrah', 'Umrah & Hajj', 'Umrah / Hajj'].every((x) => tr.serviceKeyOf(x) === 'umrah')
  && tr.serviceKeyOf('tours') === 'tour' && tr.serviceKeyOf('sales') === 'other' && tr.serviceKeyOf('Other') === 'other'
  && tr.serviceKeyOf('') === '');
ok('matchesKey: new keys and the old name keys of an open console',
  tr.matchesKey('R:r-hotel', 'row', rows.find((x) => x.id === 'r-hotel'))
  && !tr.matchesKey('R:r-hotel', 'row', rows.find((x) => x.id === 'r-ali'))
  && tr.matchesKey('P:AB7000001', 'list', listed[0])
  && tr.matchesKey('N:huma hotel|', 'row', rows.find((x) => x.id === 'r-hotel'))
  && tr.matchesKey('N:huma hotel|bismillah tours', 'row', { ...rows.find((x) => x.id === 'r-hotel') }, 'Bismillah Tours')
  && tr.matchesKey('N:ali  raza|walk-in / cash customer', 'list', listed.find((x) => x.id === 'l-ali'), 'Walk-in / cash customer'));
const st = (link, i, s) => tr.travellerState(link, i, s, { accounts }).state;
ok('travellerState with the ledger not read: an editor invoice reads its own ledger flags',
  st({ invoice: 'N', via: 'invoice' }, { kind: 'invoice', ledgerPending: true }, undefined) === 'Allocated to Invoice'
  && st({ invoice: 'N', via: 'invoice' }, { kind: 'invoice', ledgerPending: false }, undefined) === 'Posted to Agent'
  && st({ invoice: 'N', via: 'invoice', account: 'customer' }, { kind: 'invoice', partyType: 'b2c', ledgerPending: true, ledgerPostedAt: T2 }, undefined) === 'Posted to B2C Customer'
  && st({ invoice: 'N', via: 'invoice' }, null, undefined) === 'Selected in Draft');
ok('travellerState: an editor link whose invoice is cancelled is not Posted, whatever the ledger says',
  st({ invoice: 'N', via: 'invoice' }, { status: 'cancelled' }, sale('N', 'AG1')) === 'Cancelled or Reversed');
// R1 (review): a Posting Center invoice cancelled in Invoices & Receipts
// keeps its live sale until the reversal there (owner decision D4): it
// must not read "free again" while the agent is still charged.
{
  const full = (link, i, s) => tr.travellerState(link, i, s, { accounts });
  const a = full({ invoice: 'N', via: 'posting', ref: 'MF-PST-1' }, { status: 'cancelled' }, sale('N', 'AG1'));
  const b = full({ invoice: 'N', via: 'posting', ref: 'MF-PST-1' }, { status: 'cancelled' }, undefined);
  const c = full({ invoice: 'N', via: 'posting', ref: 'MF-PST-1' }, { status: 'cancelled', customerName: 'X' }, { ...sale('N', 'AG1'), voided: true });
  ok('R1: a cancelled Posting Center invoice with a live sale stays Posted, saying reverse it in Posting Center',
    a.live && a.state === 'Posted to Agent' && /reverse it in Posting Center/.test(a.reason) && a.postingRef === 'MF-PST-1'
    && b.live && b.state === 'Posted to Agent' && c.live && c.state === 'Allocated to Invoice'
    && /reverse it in Posting Center/.test(c.reason), JSON.stringify([a, b, c]));
}

// Posting Center's badges from the same rule (service-posting.js statuses).
const sp = require('../../functions/service-posting.js');
const b2cRow = rows.find((x) => x.id === 'r-b2c');
const b2c = sp.statuses(b2cRow, invoices.get('MF-INV-P8'), 0);
ok('S1.5: an old B2C Posting Center row (no posting.account) reads Posted to Customer Account from its invoice',
  b2c.posting === 'Posted to Customer Account' && b2c.state === 'Posted to B2C Customer' && b2c.payment === 'Payment Pending', JSON.stringify(b2c));
const held = sp.statuses(rows.find((x) => x.id === 'r-res'), null, 500);
ok('S1.5: a reservation is not counted as posted: no payment badge, nothing submitted',
  held.posting === 'Reserved, awaiting approval' && held.payment === '' && held.paymentPosted === false
  && held.submitted === false && held.state === 'Selected in Draft', JSON.stringify(held));
const cxl = sp.statuses(rows.find((x) => x.id === 'r-cxl'), invoices.get('MF-INV-C1'), 0);
ok('S1.5: a cancelled invoice reads Invoice cancelled, not posted',
  cxl.posting === 'Not Posted to Agent Account' && cxl.payment === 'Invoice cancelled' && cxl.state === 'Cancelled or Reversed', JSON.stringify(cxl));
console.log(`travellerregister: ${pass} passed, ${fail} failed`); process.exit(fail ? 1 : 0);
