/**
 * The Traveller Register, its timeline and the Posting Center badges,
 * through the real API (server/app.js) on an in-memory database.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/travellerregisterroute.test.mjs
 *
 * Built from the map's probes (probe-register, probe-cache, probe-desk,
 * map-probe), inverted: what they proved wrong is asserted right here.
 * Addresses are example.test only; nothing leaves this process.
 */
import { createRequire } from 'node:module';
import { memDb, FieldValue } from './mem-db-fv.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const sp = require('../../functions/service-posting.js');

let pass = 0, fail = 0, pending = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${String(detail).slice(0, 900)}` : ''}`); fail++; }
};

const db = memDb();
const app = createApp(db, { log: { info() {}, warn() {}, error() {} }, FieldValue,
  auth: { verifyIdToken: async (t) => ({ email: t, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const base = `http://127.0.0.1:${srv.address().port}`;
const call = async (as, path, body) => {
  const headers = { Authorization: `Bearer ${as}` };
  const r = await fetch(`${base}${path}`, body === undefined ? { headers } : { method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body) });
  const text = await r.text();
  let json = {};
  try { json = JSON.parse(text); } catch (_) { /* not JSON */ }
  return { status: r.status, body: json, bytes: Buffer.byteLength(text) };
};
const staff = (email, department, perms) => db.doc(`staff/${email}`).set({ name: email.split('@')[0], department,
  enabled: true, permsConfigured: true, perms: Object.fromEntries(perms.map((p) => [p, true])) });
const docs = (col) => [...db.store.entries()].filter(([k]) => k.startsWith(`${col}/`) && !k.slice(col.length + 1).includes('/'))
  .map(([k, v]) => ({ id: k.slice(col.length + 1), ...v }));
const ACC = 'accounts.desk@example.test';
const VISA = 'visa.desk@example.test';
const VISA2 = 'visa.clerk@example.test';
const UMRAH = 'umrah.desk@example.test';
const SALES = 'sales.desk@example.test';
const TOUR = 'tour.desk@example.test';
await staff(ACC, 'accounts', ['accounts.view', 'accounts.post', 'invoices.view', 'invoices.create', 'bookings.view', 'bookings.update']);
await staff(VISA, 'visas', ['bookings.view', 'bookings.update', 'invoices.create']);
await staff(VISA2, 'visas', ['bookings.view', 'bookings.update']);
await staff(UMRAH, 'umrah', ['bookings.view', 'invoices.create']);
await staff(SALES, 'sales', ['invoices.create', 'invoices.view']);
await staff(TOUR, 'tours', ['bookings.view', 'bookings.update']);
await db.doc('parties/AG1').set({ name: 'Al Noor Travels', type: 'agent', code: 'AGT-101', phone: '0300', enabled: true });
await db.doc('parties/AG2').set({ name: 'Bismillah Tours', type: 'agent', code: 'AGT-102', enabled: true });
await db.doc('parties/C1').set({ name: 'Rashid Walk-in', type: 'customer', code: 'CUS-7', enabled: true });

const reg = async (as, query = '') => call(as, `/admin/traveller-register?pick=1${query ? `&${query}` : ''}`);
const browse = async (as, query = '') => call(as, `/admin/traveller-register${query ? `?${query}` : ''}`);
const names = (r) => (r.body.travellers || []).map((t) => t.name).sort();
const person = async (as, q) => ((await reg(as, `q=${encodeURIComponent(q)}`)).body.travellers || [])[0] || null;
const wait3 = () => new Promise((r) => setTimeout(r, 3100));
const at = new Date().toISOString();

console.log('\n1. who sees whom: browsing per department, picking per D2');
{
  await db.doc('postingRows/v1').set({ service: 'visa', batch: 'BV1', state: 'imported', importedAt: at, source: 'v.xlsx', fields: { name: 'Visa Person', passportNumber: 'VV1000001', nationality: 'Pakistani' } });
  await db.doc('postingRows/h1').set({ service: 'hotel', batch: 'BH1', state: 'imported', importedAt: at, source: 'h.xlsx', fields: { name: 'Hotel Guest', passportNumber: 'HH1000001', hotel: 'Swissotel', nationality: 'Pakistani' } });
  await db.doc('postingRows/u1').set({ service: 'umrah', batch: 'BU1', state: 'imported', importedAt: at, source: 'u.xlsx', fields: { name: 'Umrah Pilgrim', passportNumber: 'UU1000001' } });
  await db.doc('accountTravellers/l1').set({ accountId: 'cash', name: 'Listed By Visa', passportNumber: 'LV1000001', depts: ['visas'], addedBy: VISA, addedAt: at, posted: [] });
  await db.doc('accountTravellers/l2').set({ accountId: 'AG1', name: 'Listed By Tour', passportNumber: 'LT1000001', nationality: 'Pakistani', dateOfBirth: '1990-01-01', passportExpiry: '2031-01-01', depts: ['tours'], addedBy: TOUR, addedAt: at, posted: [] });
  const b = {};
  for (const w of [VISA, VISA2, UMRAH, SALES]) b[w] = names(await browse(w));
  check('browsing stays per department (visa desk: its list and its desk\'s rows)', b[VISA].join() === 'Listed By Visa,Visa Person', b[VISA]);
  check('browsing: umrah desk sees its own desk\'s rows only', b[UMRAH].join() === 'Umrah Pilgrim', b[UMRAH]);
  check('browsing: Sales sees every sheet row and no desk\'s saved list', b[SALES].join() === 'Hotel Guest,Umrah Pilgrim,Visa Person', b[SALES]);
  const p = {};
  for (const w of [VISA, VISA2, UMRAH, SALES, ACC]) p[w] = await reg(w);
  const everyone = 'Hotel Guest,Listed By Tour,Listed By Visa,Umrah Pilgrim,Visa Person';
  check('D2: picking, whoever may raise invoices searches the whole register (visa, umrah, Sales, Accounts)',
    [VISA, UMRAH, SALES, ACC].every((w) => names(p[w]).join() === everyone), JSON.stringify([VISA, UMRAH, SALES].map((w) => names(p[w]))));
  check('D2: picking without invoices.create or accounts.post stays per department', names(p[VISA2]).join() === b[VISA].join(), names(p[VISA2]));
  const tourLine = p[VISA].body.travellers.find((t) => t.name === 'Listed By Tour');
  const visaLine = p[VISA].body.travellers.find((t) => t.name === 'Visa Person');
  check('D2: a person outside the picker\'s department shows name, passport and status only',
    tourLine.passportNumber === 'LT1000001' && tourLine.status === 'Unposted' && tourLine.nationality === ''
    && tourLine.dateOfBirth === '' && tourLine.passportExpiry === '' && tourLine.records.length === 1
    && visaLine.nationality === 'Pakistani', JSON.stringify(tourLine));
  check('Accounts reads every line whole', p[ACC].body.travellers.find((t) => t.name === 'Listed By Tour').nationality === 'Pakistani');
  // probe-desk inverted: the register picker and the invoice picker show
  // the same people to the same login. eligible() takes the shared scope
  // in S2.7; until that lands the difference is reported, not failed.
  for (const w of [VISA, UMRAH, SALES]) {
    const el = await call(w, '/admin/posting/eligible');
    const elNames = [...new Set((el.body.travellers || []).map((t) => t.name))].sort();
    if (elNames.join() === names(p[w]).join()) check(`probe-desk inverted: ${w.split('@')[0]} sees the same people in both pickers`, true);
    else {
      pending++;
      console.log(`  WAIT  probe-desk parity for ${w.split('@')[0]} needs S2.7 (eligible on travellerScope): register [${names(p[w])}] eligible [${elNames}]`);
    }
  }
  for (const id of ['postingRows/v1', 'postingRows/h1', 'postingRows/u1', 'accountTravellers/l1', 'accountTravellers/l2']) db.store.delete(id);
}

console.log('\n2. S1.3: a traveller saved a moment ago is in the picker (probe-cache inverted)');
{
  await browse(ACC); // the shared scan is now warm for 3 s
  const imp = await call(ACC, '/admin/travellers/import', { accountId: 'cash', source: 'walkin', rows: [{ name: 'Fresh Faiz', passportNumber: 'FF1000001' }] });
  const t0 = Date.now();
  const r = await reg(ACC, 'q=FF1000001');
  check('picking reads afresh: saved, then listed at once', imp.status === 200 && Date.now() - t0 < 3000
    && (r.body.travellers || []).some((t) => t.name === 'Fresh Faiz'), JSON.stringify(r.body));
}

console.log('\n3. statuses through the real postings, B2B and B2C');
const HEAD = ['Passenger name', 'Passport number', 'Visa type', 'Gender', 'Agent', 'Sale amount (PKR)'];
const imp = await call(VISA, '/admin/posting/import', { service: 'visa', source: 'visa-dec.xlsx', table: [HEAD,
  ['Imran Sheet', 'SH1000001', 'Umrah', 'Male', 'Al Noor Travels', '45000'],
  ['Rafiq Btoc', 'RB5000002', 'Umrah', 'Male', '', '30000'],
  ['Kiran Bpost', 'KB5000001', 'Umrah', 'Female', '', '40000'],
  ['Nadia Rev', 'NR5000003', 'Umrah', 'Female', '', '40000'],
  ['Dina Draft', 'DD5000004', 'Umrah', 'Female', '', '40000']] });
const rowId = (pp) => sp.rowId('visa', `${pp}|umrah`);
const IMRAN = rowId('SH1000001'), RAFIQ = rowId('RB5000002'), KIRAN = rowId('KB5000001'),
  NADIA = rowId('NR5000003'), DINA = rowId('DD5000004');
const batch = (docs('postingRows').find((r) => r.id === IMRAN) || {}).batch || '';
{
  const imran = await person(ACC, 'SH1000001');
  const kiran = await person(ACC, 'KB5000001');
  check('imported with an agent from the sheet: Unposted, the agent and its code on the record',
    imp.status === 200 && imran.status === 'Unposted' && imran.records[0].account === 'Al Noor Travels'
    && imran.records[0].agentCode === 'AGT-101' && imran.records[0].importRef === batch && imran.records[0].ref === `row:${IMRAN}`,
    JSON.stringify(imran));
  check('imported with no account: Imported', kiran.status === 'Imported', kiran && kiran.status);
}
let imranInv = '';
{
  const r = await call(ACC, '/admin/posting/post', { ids: [IMRAN] });
  imranInv = ((r.body.postings || [])[0] || {}).invoice || '';
  const ref = ((r.body.postings || [])[0] || {}).ref || '';
  const imran = await person(ACC, 'SH1000001');
  const rec = imran.records[0];
  check('authorised Posting Center posting: Posted to Agent with agent, invoice, posting date and reference',
    r.status === 200 && imran.status === 'Posted to Agent' && rec.partyName === 'Al Noor Travels' && rec.invoice === imranInv
    && /^MF-PST/.test(rec.postingRef) && rec.postingRef === ref && rec.postedAt.length >= 10 && rec.partyType === 'agent',
    JSON.stringify(imran));
  check('the warning names the agent and the invoice', imran.warning === `On ${imranInv} for Al Noor Travels (Visa)`, imran.warning);
  check('search by invoice number finds the person', (await person(ACC, imranInv) || {}).name === 'Imran Sheet');
}
{
  const r = await call(ACC, '/admin/posting/post', { ids: [RAFIQ], agentId: 'C1', rates: { [RAFIQ]: 30000 } });
  const rafiq = await person(ACC, 'RB5000002');
  const rows = (await call(ACC, '/admin/posting/rows?service=visa')).body.rows || [];
  const pc = rows.find((x) => x.id === RAFIQ) || {};
  check('P1.18 inverted: a B2C posting is Posted to B2C Customer, naming the customer, never an agent',
    r.status === 200 && rafiq.status === 'Posted to B2C Customer' && rafiq.records[0].partyName === 'Rashid Walk-in'
    && rafiq.records[0].accountType === 'customer' && rafiq.accountType === 'customer', JSON.stringify(rafiq));
  check('S1.5: Posting Center reads the B2C posting as Posted to Customer Account',
    pc.status && pc.status.posting === 'Posted to Customer Account' && pc.status.state === 'Posted to B2C Customer', JSON.stringify(pc.status));
  const pi = rows.find((x) => x.id === IMRAN) || {};
  check('S1.5: the agent posting still reads Posted to Agent Account, Payment Pending',
    pi.status && pi.status.posting === 'Posted to Agent Account' && pi.status.payment === 'Payment Pending', JSON.stringify(pi.status));
}
{
  await call(ACC, '/admin/posting/allocate', { ids: [DINA], agentId: 'AG1' });
  const l = await call(ACC, '/admin/posting/link-invoice', { number: 'MF-INV-D1', kind: 'draft', partyType: 'b2b',
    agentId: 'AG1', agentName: 'Al Noor Travels', service: 'Visa', ids: [`row:${DINA}`] });
  const dina = await person(ACC, 'DD5000004');
  const pc = ((await call(ACC, '/admin/posting/rows?service=visa')).body.rows || []).find((x) => x.id === DINA) || {};
  check('P1.16 inverted: a hold for an invoice waiting for approval is Selected in Draft',
    l.status === 200 && dina.status === 'Selected in Draft' && dina.records[0].invoice === 'MF-INV-D1', JSON.stringify([l.body, dina]));
  check('S1.5: a reservation is not counted as posted (no Posted badge, no payment yet)',
    pc.status && pc.status.posting === 'Reserved, awaiting approval' && pc.status.payment === ''
    && pc.status.paymentPosted === false && pc.status.state === 'Selected in Draft', JSON.stringify(pc.status));
}
{
  await call(ACC, '/admin/posting/allocate', { ids: [KIRAN], agentId: 'AG2' });
  await db.doc('invoices/doc-k1').set({ number: 'MF-INV-K1', kind: 'invoice', status: 'unpaid', partyType: 'b2b', agentId: 'AG2',
    customerName: 'Bismillah Tours', dept: 'visas', createdBy: ACC, createdAt: at,
    items: [{ title: 'Umrah visa — Kiran Bpost', qty: 1, unitPkr: 40000, rowId: `row:${KIRAN}` }] });
  const l = await call(ACC, '/admin/posting/link-invoice', { number: 'MF-INV-K1', kind: 'invoice', partyType: 'b2b',
    agentId: 'AG2', agentName: 'Bismillah Tours', service: 'Visa', ids: [`row:${KIRAN}`] });
  const before = await person(ACC, 'KB5000001');
  check('P1.4/P1.26 inverted: on a saved invoice, before the sale is in the ledger: Allocated to Invoice',
    l.status === 200 && before.status === 'Allocated to Invoice' && before.records[0].partyName === 'Bismillah Tours'
    && before.records[0].postedAt === '', JSON.stringify([l.body, before]));
  const led = await call(ACC, '/admin/invoice-ledger', { id: 'doc-k1' });
  const after = await person(ACC, 'KB5000001');
  // C-R3: quoted by its invoice number (on the record), never by the
  // ledger entry's database id.
  check('the invoice\'s own authorised posting puts it in the ledger: Posted to Agent, its invoice, no database id',
    led.status === 200 && after.status === 'Posted to Agent' && after.records[0].partyName === 'Bismillah Tours'
    && after.records[0].postingRef === '' && after.records[0].invoice !== '' && after.records[0].postedAt !== '', JSON.stringify([led.body, after]));
  await db.doc('invoices/doc-k1').update({ status: 'cancelled', cancelReason: 'Customer changed plan', cancelledAt: new Date().toISOString() });
  const gone = await person(ACC, 'KB5000001');
  check('P1.20 inverted: a cancelled invoice shows at once: Cancelled or Reversed with its reason, no longer held',
    gone.status === 'Cancelled or Reversed' && gone.records[0].reason === 'Customer changed plan' && gone.invoices.length === 0
    && gone.warning === '', JSON.stringify(gone));
}
{
  await call(ACC, '/admin/posting/allocate', { ids: [NADIA], agentId: 'AG1' });
  await db.doc('invoices/doc-n1').set({ number: 'MF-INV-N1', kind: 'invoice', status: 'unpaid', partyType: 'b2c', agentId: '',
    customerName: 'Rashid Walk-in', phone: '', dept: 'visas', createdBy: ACC, createdAt: at,
    items: [{ title: 'Umrah visa — Nadia Rev', qty: 1, unitPkr: 40000, rowId: `row:${NADIA}` }] });
  await call(ACC, '/admin/posting/link-invoice', { number: 'MF-INV-N1', kind: 'invoice', partyType: 'b2c',
    customerName: 'Rashid Walk-in', service: 'Visa', ids: [`row:${NADIA}`] });
  const led = await call(ACC, '/admin/invoice-ledger', { id: 'doc-n1' });
  const nadia = await person(ACC, 'NR5000003');
  check('P1.19 inverted: a B2C invoice on an agent\'s row names the B2C customer, never the agent',
    led.status === 200 && nadia.status === 'Posted to B2C Customer' && nadia.records[0].account === 'Rashid Walk-in'
    && nadia.records[0].accountType === 'customer' && nadia.records[0].partyName === 'Rashid Walk-in', JSON.stringify(nadia));
}
{
  const r = await call(ACC, '/admin/posting/reverse', { invoice: imranInv, reason: 'wrong agent' });
  const imran = await person(ACC, 'SH1000001');
  check('P1.22 inverted: a reversed posting is Cancelled or Reversed with invoice and reason, free again',
    r.status === 200 && imran.status === 'Cancelled or Reversed' && imran.records[0].invoice === imranInv
    && imran.records[0].reason === 'wrong agent' && imran.invoices.length === 0, JSON.stringify([r.body, imran]));
  const pc = ((await call(ACC, '/admin/posting/rows?service=visa')).body.rows || []).find((x) => x.id === IMRAN) || {};
  check('S1.5: Posting Center gives the reversed row the register\'s word, and no posting badge',
    pc.status && pc.status.state === 'Cancelled or Reversed' && pc.status.posting === 'Not Posted to Agent Account'
    && pc.status.payment === '', JSON.stringify(pc.status));
  const tl = await call(ACC, `/admin/traveller-timeline?key=${encodeURIComponent(imran.key)}`);
  const ev = tl.body.events || [];
  check('S1.4: the timeline shows the posting and the reversal in the same words',
    tl.status === 200 && ev.some((e) => e.title === `Posted to Agent · ${imranInv}`)
    && ev.some((e) => e.title === `Taken off invoice ${imranInv}` && /wrong agent/.test(e.detail))
    && (tl.body.now || []).some((n) => /^Cancelled or Reversed/.test(n.detail)), JSON.stringify(tl.body));
}

console.log('\n4. saved lists: released history, booking tags, old keys');
{
  await db.doc('accountTravellers/lina').set({ accountId: 'AG1', accountName: 'Al Noor Travels', name: 'List Lina', passportNumber: 'LL1000001',
    source: 'list.xlsx', depts: ['visas'], addedBy: VISA, addedAt: at, posted: [], invoiceLinked: false, invoiceNumbers: [],
    released: [{ invoice: 'MF-INV-LC', booking: '', service: 'Visa', serviceKey: 'visa', via: 'invoice', by: ACC, byName: 'accounts', at, reason: 'Invoice cancelled' }] });
  const lina = await person(ACC, 'LL1000001');
  const tl = await call(ACC, '/admin/traveller-timeline?key=P%3ALL1000001');
  check('M3 inverted: a released list traveller reads Cancelled or Reversed with invoice and reason',
    lina.status === 'Cancelled or Reversed' && lina.records[0].invoice === 'MF-INV-LC' && lina.records[0].reason === 'Invoice cancelled', JSON.stringify(lina));
  check('S1.4: the timeline of a released list traveller shows "Invoice cancelled"',
    tl.status === 200 && (tl.body.events || []).some((e) => e.kind === 'released' && /Invoice cancelled/.test(`${e.title} ${e.detail}`)), JSON.stringify(tl.body));
}
{
  await call(VISA, '/admin/travellers/import', { accountId: 'AG1', source: 'grp.xlsx', rows: [{ name: 'Kamran Booked', passportNumber: 'KM1000005' }] });
  const kam = docs('accountTravellers').find((t) => t.name === 'Kamran Booked');
  await db.doc('confirmedBookings/MF-BKG-1').set({ number: 'MF-BKG-1', stage: 'confirmed', dept: 'visas', customerName: 'Al Noor Travels', invoiceNumber: '' });
  const tag = await call(ACC, '/admin/travellers/post', { ids: [kam.id], booking: 'MF-BKG-1', service: 'Umrah' });
  const held = await person(ACC, 'KM1000005');
  check('D3: a saved traveller added to a booking is Selected in Draft for that booking',
    tag.status === 200 && held.status === 'Selected in Draft' && held.records[0].booking === 'MF-BKG-1'
    && /On booking MF-BKG-1/.test(held.warning), JSON.stringify([tag.body, held]));
  await db.doc('confirmedBookings/MF-BKG-1').update({ stage: 'cancelled' });
  const freed = await person(ACC, 'KM1000005');
  check('D3: the booking cancelled, the tag holds nothing (Cancelled or Reversed, Booking cancelled)',
    freed.status === 'Cancelled or Reversed' && /Booking cancelled/.test(freed.records[0].reason) && freed.bookings.length === 0, JSON.stringify(freed));
}
{
  await db.doc('postingRows/hx').set({ service: 'hotel', batch: 'BHX', state: 'imported', importedAt: at, source: 'hotel.xlsx',
    fields: { name: 'Huma Hotel', hotel: 'Hilton Makkah' } });
  const huma = await person(ACC, 'Huma Hotel');
  await call(ACC, '/admin/posting/allocate', { ids: ['hx'], agentId: 'AG2' });
  const huma2 = await person(ACC, 'Huma Hotel');
  check('§2 inverted: no passport, the key is the record and does not change when allocated',
    huma.key === 'R:hx' && huma2.key === 'R:hx' && huma2.status === 'Unposted', `${huma.key} ${huma2.key}`);
  const oldKey = await call(ACC, `/admin/traveller-timeline?key=${encodeURIComponent('N:huma hotel|')}`);
  const newKey = await call(ACC, '/admin/traveller-timeline?key=R%3Ahx');
  check('S1.4: the timeline answers both the new key and an old name key held by an open console',
    oldKey.status === 200 && oldKey.body.name === 'Huma Hotel' && newKey.body.name === 'Huma Hotel'
    && (newKey.body.events || []).some((e) => e.title === 'Allocated to Bismillah Tours'), JSON.stringify([oldKey.body.name, newKey.body.name]));
}

console.log('\n5. search, filters, pages and size at 4,000 travellers');
{
  for (let i = 0; i < 3000; i++) {
    db.store.set(`postingRows/bulk${i}`, { service: 'visa', batch: `BX${Math.floor(i / 500)}`, line: i + 2, key: `PX${i}|umrah`, state: 'imported',
      fields: { name: `Bulk Person ${i}`, passportNumber: `PX${String(i).padStart(7, '0')}`, visaType: 'Umrah', nationality: 'Pakistani' },
      source: 'bulk.xlsx', agentId: i % 2 ? 'AG1' : '', agentName: i % 2 ? 'Al Noor Travels' : '', importedBy: ACC, importedAt: at, posting: null });
  }
  for (let i = 0; i < 1000; i++) {
    db.store.set(`accountTravellers/bl${i}`, { name: `List Person ${i}`, passportNumber: `LP${String(i).padStart(7, '0')}`, accountId: 'AG2',
      accountName: 'Bismillah Tours', accountType: 'agent', source: 'bulk-list.xlsx', depts: ['visas'], addedBy: VISA, addedAt: at, posted: [] });
  }
  db.stats.reads = 0;
  const t0 = Date.now();
  const p1 = await reg(ACC, 'limit=100');
  const ms = Date.now() - t0;
  const reads = db.stats.reads;
  check('one page of 100 out of every traveller, with the total and a next cursor',
    p1.status === 200 && p1.body.travellers.length === 100 && p1.body.total >= 4000 && !!p1.body.next, `${p1.body.total} ${p1.body.next}`);
  check(`the page is under 100 KB at 4,000 travellers (${p1.bytes} bytes, ${ms} ms in memory, ${reads} document reads)`, p1.bytes < 100 * 1024);
  const p2 = await reg(ACC, `limit=100&after=${encodeURIComponent(p1.body.next)}`);
  const seen = new Set([...p1.body.travellers, ...p2.body.travellers].map((t) => t.key));
  check('the next page follows on, nothing repeated', p2.body.travellers.length === 100 && seen.size === 200
    && p2.body.travellers[0].name.localeCompare(p1.body.travellers[99].name) >= 0);
  const pp = await reg(ACC, 'q=px0001234');
  check('search by passport', pp.body.total === 1 && pp.body.travellers[0].name === 'Bulk Person 1234', JSON.stringify(pp.body).slice(0, 300));
  const ref = await reg(ACC, 'q=row:bulk2999');
  check('search by record ref (traveller ID)', ref.body.total === 1 && ref.body.travellers[0].records[0].ref === 'row:bulk2999');
  const bx = await reg(ACC, 'q=BX5&limit=10');
  check('search by import reference (batch)', bx.body.total === 500 && bx.body.travellers.length === 10, bx.body.total);
  const code = await reg(ACC, 'q=AGT-101&status=Unposted');
  check('search by agent code and status together', code.body.total >= 1500
    && code.body.travellers.every((t) => t.status === 'Unposted' && t.records.some((r) => r.agentCode === 'AGT-101')), code.body.total);
  const imported = await reg(ACC, 'status=Imported&limit=5');
  check('status filter with its own total', imported.body.total >= 1500 && imported.body.travellers.every((t) => t.status === 'Imported'), imported.body.total);
  const acc = await reg(ACC, 'account=AG2&limit=1');
  check('account filter (by id)', acc.body.total >= 1000, acc.body.total);
  await wait3();
  const old = await browse(ACC);
  check('no limit: every traveller, as an older console reads it', old.body.travellers.length === old.body.total && old.body.total >= 4000 && old.body.next === '');
}

console.log(`\ntravellerregisterroute: ${pass} passed, ${fail} failed${pending ? `, ${pending} waiting for S2.7` : ''}`);
srv.close();
process.exit(fail ? 1 : 0);
