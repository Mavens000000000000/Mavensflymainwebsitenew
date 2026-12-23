/**
 * Travellers held by an invoice or a booking (functions/traveller-
 * allocation.js and its routes): one person, one record, one live hold
 * per service; holds made and freed only inside transactions; the
 * Posting Center posting says whose account it went to; a cancelled or
 * deleted invoice frees its travellers at once.
 *
 * Built from the probes of the Traveller Register map (posting P1-P5,
 * invoice probe-api, modules S1/S7/S8, map M3-M6), each proven defect
 * turned round into what must now hold.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/travellerallocation.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb, FieldValue } from './mem-db-fv.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const ta = require('../../functions/traveller-allocation.js');
const st = require('../../functions/agent-statement.js');
const ib = require('../../functions/invoice-booking.js');

let pass = 0; let fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; } else {
    console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++;
  }
};
const log = { info() {}, warn() {}, error() {} };
const OLD = new Date(Date.now() - 10 * 60 * 1000).toISOString();

/** A fresh database and server; the bearer token names the caller. */
async function world() {
  const db = memDb();
  const app = createApp(db, { log, FieldValue,
    auth: { verifyIdToken: async (t) => ({ email: t, email_verified: true }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const base = `http://127.0.0.1:${srv.address().port}`;
  const call = async (as, p, body) => {
    const headers = { Authorization: `Bearer ${as}` };
    const r = await fetch(`${base}${p}`, body === undefined ? { headers } : { method: 'POST',
      headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body) });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const staff = (email, department, perms) => db.doc(`staff/${email}`).set({
    name: email.split('@')[0], department, enabled: true, permsConfigured: true,
    perms: Object.fromEntries(perms.map((p) => [p, true])) });
  await staff(ACC, 'accounts', ['accounts.view', 'accounts.post', 'invoices.view', 'invoices.create', 'bookings.view']);
  await staff(SALES, 'sales', ['bookings.view', 'bookings.update', 'invoices.create', 'invoices.view']);
  await staff(SALES2, 'sales', ['bookings.view', 'bookings.update', 'invoices.create', 'invoices.view']);
  await staff(VISA, 'visas', ['bookings.view', 'bookings.update']);
  await db.doc('parties/AG1').set({ name: 'Al Noor Travels', code: 'AG-0001', type: 'agent', phone: '0300', enabled: true });
  await db.doc('parties/AG2').set({ name: 'Karwan Travels', code: 'AG-0002', type: 'agent', enabled: true });
  await db.doc('parties/CU1').set({ name: 'Walk In Khan', code: 'CU-0001', type: 'customer', phone: '0311', enabled: true });
  const docs = (col) => [...db.store.entries()]
    .filter(([k]) => k.startsWith(`${col}/`) && !k.slice(col.length + 1).includes('/'))
    .map(([k, v]) => ({ id: k.slice(col.length + 1), ...v }));
  const row = (name) => docs('postingRows').find((r) => r.fields.name === name);
  const rowsOf = (name) => docs('postingRows').filter((r) => r.fields.name === name);
  const listOf = (name) => docs('accountTravellers').find((t) => t.name === name);
  const close = () => new Promise((r) => srv.close(r));
  return { db, call, docs, row, rowsOf, listOf, close };
}
const ACC = 'accounts.desk@example.test';
const SALES = 'sales.desk@example.test';
const SALES2 = 'sales.two@example.test';
const VISA = 'visa.desk@example.test';
const HEAD = ['Passenger name', 'Passport number', 'Visa type', 'Gender', 'Agent', 'Sale amount (PKR)'];
const vrow = (n, pp, agent = 'Al Noor Travels', type = 'Umrah') => [n, pp, type, 'Male', agent, '40000'];
const link = (number, refs, more = {}) => ({ number, kind: 'invoice', partyType: 'b2b', agentId: 'AG1',
  agentName: 'Al Noor Travels', customerName: 'Al Noor Travels', service: 'Visa',
  lines: refs.map((ref) => ({ ref, serviceKey: 'visa', amountPkr: 40000 })), ...more });

console.log('\n0. the in-memory database used here');
{
  const db = memDb();
  await db.doc('t/1').set({ a: ['x'], b: { c: 1 } });
  await db.doc('t/1').update({ a: FieldValue.arrayUnion('y'), 'b.c': FieldValue.delete() });
  const got = await db.runTransaction((tx) => tx.getAll(db.doc('t/1'), db.doc('t/2')));
  check('FieldValue sentinels and tx.getAll work', JSON.stringify(db.store.get('t/1')) === '{"a":["x","y"],"b":{}}'
    && got[0].exists && !got[1].exists);
}

console.log('\n1. one record, one invoice (P1.8-P1.11, probe-api §3, §6)');
{
  const w = await world();
  const imp = await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'dec.xlsx',
    table: [HEAD, vrow('Ali One', 'AA1000001'), vrow('Ali Two', 'AA1000002'), vrow('Ali Four', 'AA1000004'),
      vrow('Ali Five', 'AA1000005')] });
  check('a visa sheet is imported', imp.status === 200 && imp.body.count.valid === 4, JSON.stringify(imp.body.count));
  const r1 = `row:${w.row('Ali One').id}`;
  let r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-A', [r1]));
  check('the invoice takes the record', r.status === 200 && r.body.linked === 1, JSON.stringify(r.body));
  const p = w.row('Ali One').posting;
  check('the link names the service, the party and who', p.invoice === 'MF-INV-A' && p.serviceKey === 'visa'
    && p.partyName === 'Al Noor Travels' && p.account === 'agent' && p.by === SALES, JSON.stringify(p));
  r = await w.call(SALES2, '/admin/posting/link-invoice', link('MF-INV-B', [r1], { agentId: 'AG2', agentName: 'Karwan Travels' }));
  check('the same record on a second invoice: 409 naming the invoice AND its agent',
    r.status === 409 && /Ali One is already on MF-INV-A for Al Noor Travels \(Visa\)/.test(r.body.error)
      && r.body.taken[0].partyName === 'Al Noor Travels' && r.body.taken[0].samePerson === false, JSON.stringify(r.body));
  check('and nothing was written for the second', w.row('Ali One').posting.invoice === 'MF-INV-A' && w.row('Ali One').agentId === 'AG1');
  r = await w.call(ACC, '/admin/posting/post', { ids: [w.row('Ali One').id] });
  check('Posting Center cannot post a record an invoice holds (P1.9)', r.body.already === 1 && r.body.postings.length === 0, JSON.stringify(r.body));
  r = await w.call(ACC, '/admin/posting/post', { ids: [w.row('Ali Four').id] });
  const bulkInv = r.body.postings[0] && r.body.postings[0].invoice;
  r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-C', [`row:${w.row('Ali Four').id}`]));
  check('an invoice cannot take a record Posting Center posted (P1.10)', r.status === 409
    && new RegExp(`already on ${bulkInv} for Al Noor Travels`).test(r.body.error), r.body.error);
  r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-D', ['P:AA1000002']));
  check('a register key is not a record (probe-api §3): refused, nothing made', r.status === 409 && /no longer exists/.test(r.body.error));
  // Two people save two invoices with the same traveller at the same moment.
  const r5 = `row:${w.row('Ali Five').id}`;
  const [x, y] = await Promise.all([
    w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-E', [r5])),
    w.call(SALES2, '/admin/posting/link-invoice', link('MF-INV-F', [r5], { agentId: 'AG2', agentName: 'Karwan Travels' }))]);
  const win = x.status === 200 ? 'E' : 'F';
  const loser = x.status === 200 ? y : x;
  check('two simultaneous saves: one 200, one 409 (probe-api §6, P1.11)', [x.status, y.status].sort().join() === '200,409', `${x.status}/${y.status}`);
  check('the 409 names the invoice and the agent that won', new RegExp(`already on MF-INV-${win} for ${win === 'E' ? 'Al Noor' : 'Karwan'} Travels`).test(loser.body.error), loser.body.error);
  check('the record holds the winner only', w.row('Ali Five').posting.invoice === `MF-INV-${win}`);
  await w.close();
}

console.log('\n2. one person, one live hold per service (D1; P1.13, P1.14, probe-api §4)');
{
  const w = await world();
  await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'a.xlsx', table: [HEAD,
    vrow('Ali Eleven', 'AA1000011', '', 'Umrah'), vrow('Ali Eleven', 'AA1000011', '', 'Umrah Visa'),
    vrow('Ali Three', 'AA1000003', ''), vrow('Sara Twin', 'ST1000001', '')] });
  const [e1, e2] = w.rowsOf('Ali Eleven').map((r) => `row:${r.id}`);
  let r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-1', [e1]));
  check('the first visa record of a passport goes on an invoice', r.status === 200);
  r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-2', [e2], { agentId: 'AG2', agentName: 'Karwan Travels' }));
  check('the same passport under a second visa-type spelling: refused, naming invoice and agent (P1.13)',
    r.status === 409 && r.body.taken[0].samePerson === true && /Ali Eleven is already on MF-INV-1 for Al Noor Travels \(Visa\)/.test(r.body.error), JSON.stringify(r.body));
  await w.call(SALES, '/admin/travellers/import', { accountId: 'AG1', source: 'list.xlsx',
    rows: [{ name: 'Ali Three', passportNumber: 'AA1000003' }, { name: 'Sara Twin', passportNumber: 'ST1000001' }] });
  const l3 = `list:${w.listOf('Ali Three').id}`;
  r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-3', [l3]));
  check('a saved-list record goes on an invoice', r.status === 200, JSON.stringify(r.body));
  r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-4', [`row:${w.row('Ali Three').id}`], { agentId: 'AG2', agentName: 'Karwan Travels' }));
  check('the same passport through its sheet row: refused (P1.14)', r.status === 409 && /already on MF-INV-3 for Al Noor Travels/.test(r.body.error), r.body.error);
  r = await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-5', []), service: 'Hotel',
    lines: [{ ref: l3, serviceKey: 'hotel', amountPkr: 9000 }] });
  check('the same saved traveller on another invoice for ANOTHER service: allowed (D1)', r.status === 200, JSON.stringify(r.body));
  const posted = w.listOf('Ali Three').posted.map((p) => `${p.invoice}/${p.serviceKey}`).sort().join(' ');
  check('the record keeps one hold per service', posted === 'MF-INV-3/visa MF-INV-5/hotel', posted);
  // Two records of one person saved at the same moment by two people.
  const [x, y] = await Promise.all([
    w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-6', [`list:${w.listOf('Sara Twin').id}`])),
    w.call(SALES2, '/admin/posting/link-invoice', link('MF-INV-7', [`row:${w.row('Sara Twin').id}`], { agentId: 'AG2', agentName: 'Karwan Travels' }))]);
  check('two records of one person, two saves at once: one 200, one 409 naming the other',
    [x.status, y.status].sort().join() === '200,409' && /Sara Twin is already on MF-INV-[67] for (Al Noor|Karwan) Travels/
      .test((x.status === 409 ? x : y).body.error), `${x.status}/${y.status} ${(x.status === 409 ? x : y).body.error}`);
  // Accounts may allow the same person twice for one service, with a reason.
  r = await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-8', [e2]), allowReason: 'Second Umrah visa' });
  check('a desk cannot allow it', r.status === 403);
  r = await w.call(ACC, '/admin/posting/link-invoice', { ...link('MF-INV-8', [e2]), allowReason: 'ok' });
  check('Accounts must write a reason', r.status === 400);
  r = await w.call(ACC, '/admin/posting/link-invoice', { ...link('MF-INV-8', [e2]), allowReason: 'Second Umrah visa, agent confirmed' });
  const allowed = (w.row('Ali Eleven') && w.rowsOf('Ali Eleven').find((x2) => `row:${x2.id}` === e2).posting.allowed) || {};
  check('Accounts allows it; the reason and the other invoice are kept on the link',
    r.status === 200 && allowed.reason === 'Second Umrah visa, agent confirmed' && allowed.over.join() === 'MF-INV-1' && allowed.by === ACC, JSON.stringify(allowed));
  await w.close();
}

console.log('\n3. lines, amounts, size (D1 map probe, probe-api §8, P4)');
{
  const w = await world();
  const rows = Array.from({ length: 130 }, (_, i) => vrow(`Bulk ${i}`, `BK${100000 + i}`, ''));
  await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'bulk.xlsx', table: [HEAD, ...rows] });
  const ref = (i) => `row:${w.row(`Bulk ${i}`).id}`;
  let r = await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-AMT', []),
    lines: [{ ref: ref(0), serviceKey: 'visa', amountPkr: 1000 }, { ref: ref(0), serviceKey: 'visa', amountPkr: 2500.5 }] });
  check('two lines on one record: their amounts are added, not overwritten', r.status === 200 && w.row('Bulk 0').posting.amountPkr === 3500.5,
    JSON.stringify(w.row('Bulk 0').posting));
  r = await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-OLD', []), lines: [],
    ids: [ref(1)], amounts: { [ref(1)]: 777 } });
  check('an older console (ids and amounts) still links', r.status === 200 && w.row('Bulk 1').posting.amountPkr === 777
    && w.row('Bulk 1').posting.serviceKey === 'visa');
  // 120 lines, timed with every read taking 20 ms.
  const lines = Array.from({ length: 120 }, (_, i) => ({ ref: ref(i + 2), serviceKey: 'visa', amountPkr: 40000 }));
  w.db.stats.latency = 20; w.db.stats.trips = 0; w.db.stats.reads = 0;
  let t0 = Date.now();
  const out = await ta.link(w.db, FieldValue, { ...link('MF-INV-BIG', []), lines, by: SALES });
  const ms = Date.now() - t0;
  check('120 lines are linked in 10 or fewer round trips (P4: 137 sequential reads before)',
    out.status === 200 && out.linked === 120 && w.db.stats.trips <= 10,
    `trips ${w.db.stats.trips}, reads ${w.db.stats.reads}, ${ms} ms at 20 ms a read`);
  console.log(`        link of 120 lines: ${w.db.stats.trips} round trips, ${w.db.stats.reads} reads, ${ms} ms at 20 ms a read`);
  w.db.stats.trips = 0; w.db.stats.reads = 0; t0 = Date.now();
  r = await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-BIG', []), lines });
  console.log(`        the whole request, sign-in included: ${w.db.stats.trips} round trips, ${w.db.stats.reads} reads, ${Date.now() - t0} ms`);
  check('saving the same 120 again is one request too', r.status === 200 && r.body.linked === 120);
  w.db.stats.latency = 0;
  const many = Array.from({ length: 501 }, (_, i) => ({ ref: `row:nope${i}`, serviceKey: 'visa', amountPkr: 1 }));
  r = await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-HUGE', []), lines: many });
  check('501 travellers on one invoice: 400 in words, nothing dropped in silence', r.status === 400 && /at most 500/.test(r.body.error), JSON.stringify(r.body));
  // Taken off on the next save: free again, with history.
  r = await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-BIG', []), lines: lines.slice(1) });
  const off = w.row('Bulk 2');
  check('a traveller taken off the invoice is freed, the reason kept', r.status === 200 && !off.posting
    && off.reversals.some((x) => x.invoice === 'MF-INV-BIG' && x.reason === 'Taken off the invoice' && x.by === SALES), JSON.stringify(off.reversals));
  await w.close();
}

console.log('\n4. releases never wipe a newer link (P2.1, P2.2) and keep history (M3, M4)');
{
  const w = await world();
  await w.db.doc('postingRows/R1').set({ service: 'visa', state: 'imported', fields: { name: 'Race Ali', passportNumber: 'RA1000001', visaType: 'Umrah', salePkr: 1 },
    agentId: 'AG1', agentName: 'Al Noor Travels',
    posting: { invoice: 'INV-A', via: 'invoice', reserved: false, account: 'agent', ref: '', at: OLD, by: 'x', prevAgentId: 'AG1', prevAgentName: 'Al Noor Travels' } });
  await w.db.doc('invoices/INV-A').set({ number: 'INV-A', kind: 'invoice', status: 'cancelled', items: [{ rowId: 'row:R1' }] });
  // User X's release decides R1 is free, and is held up before it writes.
  let go; const gate = new Promise((r) => { go = r; });
  let held = false;
  w.db.stats.beforeTx.push(async () => { if (!held) { held = true; await gate; } });
  const x = ta.releaseStale(w.db, FieldValue);
  await new Promise((r) => setTimeout(r, 30));
  // User Y saves INV-B with R1 meanwhile.
  const y = await ta.link(w.db, FieldValue, { ...link('INV-B', ['row:R1'], { agentId: 'AG2', agentName: 'Karwan Travels' }), by: 'y' });
  go();
  const freedByX = await x;
  const r1 = w.db.store.get('postingRows/R1');
  check('P2.1 inverted: the late release leaves the newer link alone', y.status === 200 && r1.posting && r1.posting.invoice === 'INV-B'
    && r1.agentId === 'AG2' && freedByX === 0, JSON.stringify({ y: y.status, posting: r1.posting && r1.posting.invoice, freedByX }));
  check('the cancelled invoice\'s hold is in the history once, from the save that took it over',
    r1.reversals.filter((v) => v.invoice === 'INV-A' && v.reason === 'Invoice cancelled').length === 1, JSON.stringify(r1.reversals));
  const z = await ta.link(w.db, FieldValue, { ...link('INV-C', ['row:R1']), by: 'z' });
  check('P2.2 inverted: a third invoice is refused, naming INV-B and its agent', z.status === 409
    && z.taken[0].invoice === 'INV-B' && z.taken[0].partyName === 'Karwan Travels', JSON.stringify(z));
  // M3: a saved-list record keeps why and when it was freed.
  await w.call(SALES, '/admin/travellers/import', { accountId: 'AG1', source: 'l.xlsx', rows: [{ name: 'List Lina', passportNumber: 'LL1000001' }] });
  const lina = w.listOf('List Lina');
  await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-C1', [`list:${lina.id}`]));
  await w.db.doc('invoices/c1').set({ number: 'MF-INV-C1', kind: 'invoice', status: 'cancelled', items: [{ rowId: `list:${lina.id}` }] });
  const freed = await ta.releaseStale(w.db, FieldValue, Date.now() + 4 * 60 * 1000);
  const after = w.listOf('List Lina');
  check('M3 inverted: the list record keeps the release (invoice, reason, when) and no stale number',
    freed >= 1 && after.posted.length === 0 && after.invoiceLinked === false && after.invoiceNumbers.length === 0
      && after.released.some((v) => v.invoice === 'MF-INV-C1' && v.reason === 'Invoice cancelled' && v.serviceKey === 'visa' && !!v.at),
    JSON.stringify(after));
  // M4: a reserved hold kept for a traveller named only in a line's travellers.
  await w.db.doc('postingRows/H1').set({ service: 'visa', state: 'imported', fields: { name: 'Hold One', passportNumber: 'HO1000001' }, agentId: 'AG1', agentName: 'Al Noor Travels' });
  await w.db.doc('postingRows/H2').set({ service: 'visa', state: 'imported', fields: { name: 'Hold Two', passportNumber: 'HO1000002' }, agentId: 'AG1', agentName: 'Al Noor Travels' });
  const h = await ta.link(w.db, FieldValue, { ...link('MF-INV-H', ['row:H1', 'row:H2']), kind: 'draft', by: 'x' });
  await w.db.doc('invoices/h').set({ number: 'MF-INV-H', kind: 'invoice', status: 'unpaid',
    items: [{ title: 'Visa', rowId: 'row:H1' }, { title: 'Visa', travellers: [{ key: 'P:HO1000002', ref: 'row:H2' }, { key: 'P:X', ref: 'row:other' }] }] });
  await ta.releaseStale(w.db, FieldValue, Date.now() + 4 * 60 * 1000);
  check('M4 inverted: a reserved second traveller on a line is kept', h.status === 200
    && w.db.store.get('postingRows/H1').posting.invoice === 'MF-INV-H' && w.db.store.get('postingRows/H2').posting.invoice === 'MF-INV-H');
  // 150 saved editor invoices: the release looks them up together.
  for (let i = 0; i < 150; i++) {
    await w.db.doc(`postingRows/E${i}`).set({ service: 'visa', state: 'imported', fields: { name: `Ed ${i}`, passportNumber: `ED${100000 + i}` },
      posting: { invoice: `MF-INV-E${i}`, via: 'invoice', reserved: false, account: 'agent', at: OLD, by: 'x' } });
    // One in ten of them cancelled since.
    await w.db.doc(`invoices/e${i}`).set({ number: `MF-INV-E${i}`, kind: 'invoice', status: i % 10 ? 'unpaid' : 'cancelled', items: [{ rowId: `row:E${i}` }] });
  }
  w.db.stats.latency = 20; w.db.stats.trips = 0; w.db.stats.reads = 0;
  const t0 = Date.now();
  const freed150 = await ta.releaseStale(w.db, FieldValue);
  const ms = Date.now() - t0;
  console.log(`        150 editor invoices, 15 cancelled: ${w.db.stats.trips} round trips, ${w.db.stats.reads} reads, ${ms} ms at 20 ms a read`);
  check('the release with 150 editor invoices (15 cancelled) takes 5 or fewer round trips (P4: about 159 before)',
    freed150 === 15 && w.db.stats.trips <= 5, `freed ${freed150}, trips ${w.db.stats.trips}, reads ${w.db.stats.reads}, ${ms} ms`);
  check('the 15 are free, the 135 still held', [...Array(150).keys()].every((i) => !!w.db.store.get(`postingRows/E${i}`).posting === (i % 10 !== 0)));
  w.db.stats.trips = 0; w.db.stats.reads = 0;
  const t1 = Date.now();
  const el = await w.call(SALES, '/admin/posting/eligible');
  console.log(`        the whole picker request (sign-in, scope, register read): ${w.db.stats.trips} round trips, ${w.db.stats.reads} reads, ${Date.now() - t1} ms`);
  w.db.stats.latency = 0;
  check('and the picker still answers', el.status === 200 && Array.isArray(el.body.travellers));
  await w.close();
}

console.log('\n5. a cancelled or deleted invoice frees its travellers at once (P1.20, P1.22, D4)');
{
  const w = await world();
  await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'c.xlsx', table: [HEAD, vrow('Can One', 'CA1000001'), vrow('Can Two', 'CA1000002'), vrow('Del One', 'DE1000001')] });
  await w.call(SALES, '/admin/travellers/import', { accountId: 'AG1', source: 'c.xlsx', rows: [{ name: 'Can List', passportNumber: 'CL1000001' }] });
  const refs = [`row:${w.row('Can One').id}`, `list:${w.listOf('Can List').id}`];
  await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-CAN', refs));
  await w.db.doc('invoices/can').set({ number: 'MF-INV-CAN', kind: 'invoice', status: 'unpaid', partyType: 'b2b', agentId: 'AG1',
    customerName: 'Al Noor Travels', items: refs.map((ref) => ({ title: 'Visa', qty: 1, unitPkr: 40000, travellers: [{ key: '', ref }] })) });
  let r = await w.call(ACC, '/admin/posting/release-invoice', { number: 'MF-INV-CAN', reason: 'Customer withdrew' });
  check('an invoice that still stands is not freed', r.status === 400 && /not cancelled/.test(r.body.error), JSON.stringify(r.body));
  await w.db.doc('invoices/can').update({ status: 'cancelled', cancelledAt: new Date().toISOString(), cancelledBy: ACC });
  r = await w.call(SALES, '/admin/posting/release-invoice', { number: 'MF-INV-CAN', reason: 'Customer withdrew' });
  check('a desk that cannot cancel invoices cannot free them', r.status === 403);
  r = await w.call(ACC, '/admin/posting/release-invoice', { number: 'MF-INV-CAN', reason: 'Customer withdrew' });
  const row = w.row('Can One');
  const list = w.listOf('Can List');
  check('Accounts frees both at once, with the reason, who and when', r.status === 200 && r.body.freed === 2
    && !row.posting && row.reversals.some((v) => v.invoice === 'MF-INV-CAN' && v.reason === 'Customer withdrew' && v.by === ACC)
    && list.posted.length === 0 && list.released.some((v) => v.reason === 'Customer withdrew' && v.by === ACC), JSON.stringify({ body: r.body, rev: row.reversals }));
  const reg = (await w.call(ACC, '/admin/traveller-register?pick=1&q=CA1000001')).body.travellers || [];
  check('the register says Cancelled or Reversed with the invoice and reason (P1.22 inverted)',
    reg.length === 1 && reg[0].status === 'Cancelled or Reversed' && reg[0].records.some((x) => x.invoice === 'MF-INV-CAN' && x.reason === 'Customer withdrew'),
    JSON.stringify(reg.map((t) => ({ status: t.status, records: t.records.map((x) => [x.state, x.invoice, x.reason]) }))));
  const el = (await w.call(SALES, '/admin/posting/eligible')).body.travellers || [];
  check('and both are free to pick again at once (P1.20 inverted)', el.some((t) => t.id === refs[0]) && el.some((t) => t.id === refs[1]),
    JSON.stringify(el.map((t) => [t.id, t.status])));
  // Deleted (Super Admin): the document is gone.
  const d1 = `row:${w.row('Del One').id}`;
  await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-DEL', [d1]));
  r = await w.call(ACC, '/admin/posting/release-invoice', { number: 'MF-INV-DEL' });
  check('a deleted invoice frees its travellers, "Invoice deleted"', r.status === 200 && r.body.freed === 1
    && w.row('Del One').reversals.some((v) => v.reason === 'Invoice deleted'), JSON.stringify(r.body));
  // A Posting Center invoice is reversed there (D4).
  r = await w.call(ACC, '/admin/posting/post', { ids: [w.row('Can Two').id] });
  const bulk = r.body.postings[0].invoice;
  await w.db.doc(`invoices/${bulk}`).update({ status: 'cancelled' });
  r = await w.call(ACC, '/admin/posting/release-invoice', { number: bulk, reason: 'wrong agent' });
  check('a Posting Center invoice is sent to its reversal', r.status === 400 && /Reverse it there/.test(r.body.error)
    && w.row('Can Two').posting.invoice === bulk, r.body.error);
  await w.close();
}

console.log('\n6. Posting Center posting: whose account, and no double billing (S2.4, S2.5, P1.18, P5.1)');
{
  const w = await world();
  await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'p.xlsx', table: [HEAD,
    vrow('Bee One', 'BE1000001'), vrow('Cee One', 'CE1000001', ''), vrow('Dup One', 'DU1000001'), vrow('Del Bulk', 'DB1000001')] });
  let r = await w.call(ACC, '/admin/posting/post', { ids: [w.row('Bee One').id] });
  const pb = w.row('Bee One').posting;
  check('a B2B posting says agent, with the party', r.status === 200 && pb.account === 'agent' && pb.partyId === 'AG1' && pb.partyName === 'Al Noor Travels', JSON.stringify(pb));
  await w.call(ACC, '/admin/posting/allocate', { ids: [w.row('Cee One').id], agentId: 'CU1' });
  r = await w.call(ACC, '/admin/posting/post', { ids: [w.row('Cee One').id] });
  const pc = w.row('Cee One').posting;
  check('a B2C posting says customer, never agent (P1.18 inverted)', pc.account === 'customer' && pc.partyId === 'CU1' && pc.partyName === 'Walk In Khan', JSON.stringify(pc));
  const reg = (await w.call(ACC, '/admin/traveller-register?pick=1&q=CE1000001')).body.travellers || [];
  check('the register reads Posted to B2C Customer for it', reg[0] && reg[0].status === 'Posted to B2C Customer', JSON.stringify(reg[0] && reg[0].status));
  // The same passport held by an editor invoice for the same service.
  await w.call(SALES, '/admin/travellers/import', { accountId: 'AG1', source: 'd.xlsx', rows: [{ name: 'Dup One', passportNumber: 'DU1000001' }] });
  await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-DUP', [`list:${w.listOf('Dup One').id}`]));
  r = await w.call(ACC, '/admin/posting/post', { ids: [w.row('Dup One').id] });
  check('a bulk post of a passport an invoice already holds for the service is blocked and named',
    r.status === 200 && r.body.postings.length === 0 && r.body.blocked.some((b) => /Dup One is already on MF-INV-DUP for Al Noor Travels \(Visa\)/.test(b.reason))
      && !w.row('Dup One').posting, JSON.stringify(r.body));
  // P5.1: a Posting Center invoice deleted outside the reversal.
  r = await w.call(ACC, '/admin/posting/post', { ids: [w.row('Del Bulk').id] });
  const num = r.body.postings[0].invoice;
  w.db.store.delete(`invoices/${num}`);
  r = await w.call(ACC, '/admin/posting/reverse', { invoice: num, reason: 'deleted by mistake' });
  const sale = w.db.store.get(`finTxns/sale_${num}`);
  check('P5.1 inverted: its reversal still works; the sale is voided, the row freed', r.status === 200 && sale.voided === true
    && !w.row('Del Bulk').posting && w.row('Del Bulk').reversals.some((v) => v.invoice === num), JSON.stringify(r.body));
  const el = (await w.call(SALES, '/admin/posting/eligible')).body.travellers || [];
  check('and the traveller is free again', el.some((t) => t.id === `row:${w.row('Del Bulk').id}`));
  r = await w.call(ACC, '/admin/posting/reverse', { invoice: num, reason: 'again' });
  check('reversing it again finds nothing', r.status === 404);
  await w.close();
}

console.log('\n7. Booking CRM: one booking per service, its own invoice takes it, cancelling frees it (D3; S1, S7, S8, P3.2)');
{
  const w = await world();
  for (const n of ['MF-BKG-1', 'MF-BKG-2', 'MF-BKG-3', 'MF-BKG-4', 'MF-BKG-901']) {
    await w.db.doc(`confirmedBookings/${n}`).set({ number: n, stage: 'confirmed', dept: 'sales', customerName: 'Al Noor Travels',
      partyType: 'b2b', agentId: 'AG1', invoiceNumber: '', createdBy: SALES });
  }
  await w.call(SALES, '/admin/travellers/import', { accountId: 'AG1', source: 'g.xlsx', rows: [
    { name: 'Ayesha Khan', passportNumber: 'AB1234567' }, { name: 'Bilal Ahmed', passportNumber: 'BA1234567' },
    { name: 'Omar Ali', passportNumber: 'EF1111111' }, { name: 'Zara Noor', passportNumber: 'ZN1111111' }] });
  const id = (n) => w.listOf(n).id;
  const [a, b] = await Promise.all([
    w.call(SALES, '/admin/travellers/post', { ids: [id('Bilal Ahmed')], booking: 'MF-BKG-3', service: 'Visa' }),
    w.call(SALES2, '/admin/travellers/post', { ids: [id('Bilal Ahmed')], booking: 'MF-BKG-4', service: 'Visa' })]);
  const tags = w.listOf('Bilal Ahmed').posted;
  check('two bookings at once for one service: one 200, one 409, and no tag lost or doubled (S7, P3.2)',
    [a.status, b.status].sort().join() === '200,409' && tags.length === 1 && tags[0].via === 'booking' && tags[0].serviceKey === 'visa',
    JSON.stringify({ a: a.status, b: b.status, tags }));
  check('the 409 names the booking and its party', /Bilal Ahmed is already on booking MF-BKG-[34] for Al Noor Travels/.test((a.status === 409 ? a : b).body.error),
    (a.status === 409 ? a : b).body.error);
  let r = await w.call(SALES, '/admin/travellers/post', { ids: [id('Bilal Ahmed')], booking: 'MF-BKG-1', service: 'Hotel' });
  check('the same traveller on another booking for ANOTHER service is fine', r.status === 200);
  await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-77', [`list:${id('Omar Ali')}`]));
  r = await w.call(SALES, '/admin/travellers/post', { ids: [id('Omar Ali'), id('Zara Noor')], booking: 'MF-BKG-2', service: 'Visa' });
  check('a traveller an invoice holds is refused for another booking, naming the invoice (S7)',
    r.status === 409 && /Omar Ali is already on MF-INV-77 for Al Noor Travels/.test(r.body.error), r.body.error);
  check('and nothing of that press was tagged, Zara neither', w.listOf('Zara Noor').posted.length === 0);
  // S1: the booking's own invoice takes the tag.
  r = await w.call(SALES, '/admin/travellers/post', { ids: [id('Ayesha Khan')], booking: 'MF-BKG-901', componentId: 'c1', service: 'Visa' });
  check('a traveller tagged to a booking reads as held for it', r.status === 200 && w.listOf('Ayesha Khan').posted[0].via === 'booking');
  r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-OTHER', [`list:${id('Ayesha Khan')}`]));
  check('another invoice for the same service is refused, naming the booking', r.status === 409 && /booking MF-BKG-901/.test(r.body.error), r.body.error);
  r = await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-901', [`list:${id('Ayesha Khan')}`]), booking: 'MF-BKG-901' });
  const ay = w.listOf('Ayesha Khan').posted;
  check('S1 inverted: the booking\'s own invoice takes her, the tag completed into the link', r.status === 200 && ay.length === 1
    && ay[0].via === 'invoice' && ay[0].invoice === 'MF-INV-901' && ay[0].booking === 'MF-BKG-901' && ay[0].componentId === 'c1', JSON.stringify(ay));
  // Without the booking named: the booking already points at the invoice.
  r = await w.call(SALES, '/admin/travellers/post', { ids: [id('Zara Noor')], booking: 'MF-BKG-2', service: 'Visa' });
  await w.db.doc('confirmedBookings/MF-BKG-2').update({ invoiceNumber: 'MF-INV-902' });
  r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-902', [`list:${id('Zara Noor')}`]));
  check('the booking\'s own invoice is known from the booking too', r.status === 200 && w.listOf('Zara Noor').posted.length === 1, JSON.stringify(r.body));
  // S8: the booking is cancelled.
  const winner = tags[0].booking;
  await w.db.doc(`confirmedBookings/${winner}`).update({ stage: 'cancelled' });
  const other = winner === 'MF-BKG-3' ? 'MF-BKG-4' : 'MF-BKG-3';
  r = await w.call(SALES, '/admin/travellers/post', { ids: [id('Bilal Ahmed')], booking: other, service: 'Visa' });
  const bil = w.listOf('Bilal Ahmed');
  check('S8 inverted: once the booking is cancelled the traveller is free; the old tag kept as released',
    r.status === 200 && bil.posted.some((p) => p.booking === other) && !bil.posted.some((p) => p.booking === winner)
      && bil.released.some((v) => v.booking === winner && v.reason === 'Booking cancelled'), JSON.stringify(bil));
  await w.close();
}

console.log('\n8. the agent account shows every traveller; the booking lists them (S4, M5, M6)');
{
  const big = { kind: 'invoice', items: Array.from({ length: 120 }, (_, i) => ({ title: `Visa · Pax ${i}`, qty: 1,
    travellers: [{ key: `P:PX${i}`, ref: `row:${i}` }], details: [{ l: 'Traveller', v: `Pax ${i}` }] })) };
  check('M6 inverted: a 120-line invoice shows 120 lines on the statement', st.documentDetails(big).length === 120, `${st.documentDetails(big).length}`);
  const withRow = st.itemWords({ title: 'Visa · Ali · Passport X1', qty: 1, details: [{ l: 'Traveller', v: 'Ali' }, { l: 'Visa type', v: 'Umrah' }], rowId: 'row:1' });
  const withList = st.itemWords({ title: 'Visa · Ali · Passport X1', qty: 1, details: [{ l: 'Traveller', v: 'Ali' }, { l: 'Visa type', v: 'Umrah' }], travellers: [{ ref: 'row:1' }] });
  check('M5: a line with travellers reads as a line with a rowId', withRow === withList, `${withRow} | ${withList}`);
  const inv = { number: 'MF-INV-20261219-0001', kind: 'invoice', status: 'unpaid', dept: 'visas', createdBy: SALES,
    items: [
      { title: 'Visa · Umrah', qty: 2, unitPkr: 40000, travellers: [{ key: 'P:AA1', ref: 'row:r1', name: 'Ali One' }, { key: 'P:AA2', ref: 'list:l2' }] },
      { title: 'Hotel · Makkah', qty: 1, unitPkr: 9000, travellers: [{ key: 'P:AA1', ref: 'row:r1' }] },
      { title: 'Visa · Old', qty: 1, unitPkr: 1, rowId: 'row:r3', details: [{ l: 'Traveller', v: 'Old Line' }, { l: 'Passport', v: 'ol123' }] },
      { title: 'Typed line', qty: 1, unitPkr: 1, details: [{ l: 'Traveller', v: 'Typed Person' }] }] };
  const people = new Map([['list:l2', { name: 'Sara Two', passportNumber: 'AA2', passportExpiry: '2031-01-01' }]]);
  const pil = ib.bookingOf(inv, 'now', people).pilgrims;
  check('the booking made from the invoice lists each register traveller once, with the record',
    JSON.stringify(pil.map((p) => [p.name, p.passportNumber || '', p.ref || '', p.key || ''])) ===
      JSON.stringify([['Ali One', 'AA1', 'row:r1', 'P:AA1'], ['Sara Two', 'AA2', 'list:l2', 'P:AA2'], ['Old Line', 'OL123', 'row:r3', '']]),
    JSON.stringify(pil));
  check('a typed name with no record is not made a register traveller', !pil.some((p) => p.name === 'Typed Person'));
  const many = { ...inv, items: [...Array.from({ length: 100 }, (_, i) => ({ title: `Visa · Pax ${i}`, qty: 1, unitPkr: 1000 })),
    ...Array.from({ length: 20 }, (_, i) => ({ title: `Hotel · Room ${i}`, qty: 2, unitPkr: 500 }))] };
  const comps = ib.bookingOf(many, 'now').components;
  check('a 120-line invoice: no line left off the booking (one service per service billed)',
    comps.length === 2 && comps[0].pax === 100 && comps[0].sellPkr === 100000 && comps[1].pax === 40 && comps[1].sellPkr === 20000
      && /Visa \(100 lines\)/.test(comps[0].fields.title), JSON.stringify(comps.map((c) => [c.fields.title, c.pax, c.sellPkr])));
  check('40 lines or fewer stay one service a line, as before', ib.bookingOf(inv, 'now').components.length === 4);
}

console.log('\n9. end to end: allocated on save, posted only by the authorised posting, shown on the agent account');
{
  const w = await world();
  await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'e.xlsx', table: [HEAD, vrow('End One', 'EN1000001'), vrow('End Two', 'EN1000002')] });
  const refs = [`row:${w.row('End One').id}`, `row:${w.row('End Two').id}`];
  let r = await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-END', refs), kind: 'draft' });
  let reg = (await w.call(ACC, '/admin/traveller-register?pick=1&q=EN1000001')).body.travellers || [];
  check('a draft (waiting for approval) never reads as posted: Selected in Draft', r.status === 200 && reg[0].status === 'Selected in Draft', reg[0] && reg[0].status);
  r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-END', refs));
  await w.db.doc('invoices/end').set({ number: 'MF-INV-END', kind: 'invoice', partyType: 'b2b', customerName: 'Al Noor Travels',
    agentId: 'AG1', dept: 'visas', status: 'unpaid', createdBy: SALES, createdAt: new Date().toISOString(), paidPkr: 0, taxPkr: 0,
    discountPkr: 0, discountPct: 0, marginPkr: 0, ledgerPending: true,
    items: [{ title: 'Visa · Umrah', qty: 2, unitPkr: 40000, travellers: refs.map((ref, i) => ({ key: `P:EN100000${i + 1}`, ref })),
      details: [{ l: 'Traveller 1', v: 'End One' }, { l: 'Traveller 2', v: 'End Two' }] }] });
  reg = (await w.call(ACC, '/admin/traveller-register?pick=1&q=EN1000001')).body.travellers || [];
  check('saved, not yet in the ledger: Allocated to Invoice', reg[0] && reg[0].status === 'Allocated to Invoice', reg[0] && reg[0].status);
  r = await w.call(SALES, '/admin/invoice-ledger', { id: 'end' });
  reg = (await w.call(ACC, '/admin/traveller-register?pick=1&q=EN1000001')).body.travellers || [];
  const rec = reg[0] && reg[0].records.find((x) => x.invoice === 'MF-INV-END');
  // The reference of an editor invoice's posting is its number (C-R3).
  check('posted to the agent through the existing ledger post: Posted to Agent, with agent, invoice and date',
    r.status === 200 && reg[0].status === 'Posted to Agent' && rec && rec.partyName === 'Al Noor Travels' && !!rec.postedAt
      && rec.invoice === 'MF-INV-END' && rec.postingRef === '',
    JSON.stringify({ ledger: r.body, rec }));
  r = await w.call(SALES2, '/admin/posting/link-invoice', link('MF-INV-AGAIN', [refs[0]]));
  check('a posted traveller is not free for another invoice', r.status === 409 && /End One is already on MF-INV-END for Al Noor Travels/.test(r.body.error), r.body.error);
  const stm = await w.call(ACC, '/admin/agent-statement?party=AG1');
  const line = ((stm.body.statement || stm.body).lines || []).find((l) => l.ref === 'MF-INV-END');
  check('the agent\'s statement shows the travellers of the invoice', !!line && line.details.some((d) => /End One/.test(d) && /End Two/.test(d)),
    JSON.stringify(line && line.details));
  await w.close();
}

console.log('\n10. review fixes (R1-R5, R7-R9 of the phase-1 review)');
{
  const w = await world();
  const reg = async (q, as = ACC, more = '') => ((await w.call(as,
    `/admin/traveller-register?${more}q=${encodeURIComponent(q)}`)).body.travellers || []);
  // R1: a Posting Center invoice cancelled in Invoices & Receipts keeps
  // its live sale until the reversal there (D4): never "free again".
  await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'pc.xlsx', table: [HEAD, vrow('Pc One', 'PC1000001')] });
  const pc = w.row('Pc One').id;
  let r = await w.call(ACC, '/admin/posting/post', { ids: [pc] });
  const num = r.body.postings[0].invoice;
  await w.db.doc(`invoices/${num}`).update({ status: 'cancelled' });
  r = await w.call(ACC, '/admin/posting/release-invoice', { number: num, reason: 'Invoice cancelled' });
  let t = (await reg('PC1000001', ACC, 'pick=1&'))[0];
  const pcRow = (await w.call(ACC, '/admin/posting/rows?service=visa')).body.rows.find((x) => x.id === pc);
  check('R1: a cancelled Posting Center invoice still charged reads Posted to Agent, saying reverse it in Posting Center',
    r.status === 400 && t.status === 'Posted to Agent' && /reverse it in Posting Center/.test(t.records[0].reason)
      && pcRow.status.posting === 'Posted to Agent Account' && pcRow.status.state === 'Posted to Agent',
    JSON.stringify([r.body, t, pcRow.status]));
  // R2: a hold the server treats as dead is not shown as held (browse,
  // no sweep), and a picker opening sweeps it away.
  await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'rj.xlsx', table: [HEAD, vrow('Rej One', 'RJ1000001'), vrow('Ghost One', 'GH1000001')] });
  const rj = w.row('Rej One').id;
  const gh = w.row('Ghost One').id;
  await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-RJ', [`row:${rj}`]), kind: 'draft' });
  await w.db.doc('approvals/rj').set({ type: 'discount', number: 'MF-INV-RJ', status: 'rejected' });
  await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-GHOST', [`row:${gh}`]));
  const OLDER = new Date(Date.now() - 20 * 60 * 1000).toISOString();
  for (const id of [rj, gh]) {
    const d = w.db.store.get(`postingRows/${id}`);
    d.posting.at = OLD;
    d.allocatedAt = OLDER;
  }
  const [a, b] = [(await reg('RJ1000001'))[0], (await reg('GH1000001'))[0]];
  check('R2: a refused discount and a never-saved invoice are not held (Cancelled or Reversed, free again)',
    a.status === 'Cancelled or Reversed' && a.records[0].reason === 'Discount not approved'
      && b.status === 'Cancelled or Reversed' && b.records[0].reason === 'Invoice never saved' && !a.warning && !b.warning,
    JSON.stringify([a, b]));
  await w.db.doc('approvals/ok').set({ type: 'discount', number: 'MF-INV-OPEN', status: 'pending' });
  await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'op.xlsx', table: [HEAD, vrow('Open One', 'OP1000001')] });
  await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-OPEN', [`row:${w.row('Open One').id}`]), kind: 'draft' });
  w.db.store.get(`postingRows/${w.row('Open One').id}`).posting.at = OLD;
  check('R2: a reservation whose request is still open stays Selected in Draft',
    (await reg('OP1000001'))[0].status === 'Selected in Draft');
  await w.call(ACC, '/admin/traveller-register?pick=1');
  check('R2: opening the picker sweeps the dead holds (the sweep the old picker ran)',
    !w.row('Rej One').posting && !w.row('Ghost One').posting && !!w.row('Open One').posting,
    JSON.stringify([w.row('Rej One').posting, w.row('Ghost One').posting]));
  // R7: a reservation is not counted as posted by the summary.
  const sum = (await w.call(ACC, '/admin/posting/summary')).body.all;
  check('R7: the Unposted Entries summary counts a reservation as Selected in Draft, not posted',
    sum.draft === 1 && sum.posted === 1 && sum.total === sum.posted + sum.draft + sum.allocated + sum.unposted, JSON.stringify(sum));
  // R4: a saved-list passport is stored as compared, so the same-person
  // check finds it whichever record is saved first.
  await w.call(SALES, '/admin/travellers/import', { accountId: 'AG1', source: 'l.xlsx', rows: [{ name: 'Sim Pax', passportNumber: 'sp 100 0001' }] });
  await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'x.xlsx', table: [HEAD, vrow('Sim Pax', 'SP1000001', '')] });
  const lst = w.listOf('Sim Pax');
  r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-S1', [`list:${lst.id}`]));
  const r2 = await w.call(SALES2, '/admin/posting/link-invoice', link('MF-INV-S2', [`row:${w.row('Sim Pax').id}`], { agentId: 'AG2', agentName: 'Karwan Travels' }));
  check('R4: "sp 100 0001" is stored SP1000001, and the sheet row of that passport is refused for the same visa',
    lst.passportNumber === 'SP1000001' && r.status === 200 && r2.status === 409 && /Sim Pax is already on MF-INV-S1/.test(r2.body.error),
    JSON.stringify([lst.passportNumber, r.status, r2.body]));
  // R9: one passport twice for one service, in one posting or on one invoice.
  await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'd.xlsx', table: [HEAD,
    vrow('Dup Twin', 'DT1000001', 'Al Noor Travels', 'Umrah'), vrow('Dup Twin', 'DT1000001', 'Al Noor Travels', 'Umrah Visa')] });
  r = await w.call(ACC, '/admin/posting/post', { ids: w.rowsOf('Dup Twin').map((x) => x.id) });
  check('R9: one posting bills one passport once for one service; the other row is named and left',
    r.body.postings[0].rows === 1 && r.body.blocked.length === 1 && /Dup Twin is in this posting twice for Visa/.test(r.body.blocked[0].reason)
      && !/Cancel or reverse/.test(r.body.blocked[0].reason), JSON.stringify(r.body));
  await w.call(VISA, '/admin/posting/import', { service: 'visa', source: 'e.xlsx', table: [HEAD,
    vrow('Ed Twin', 'ET1000001', 'Al Noor Travels', 'Umrah'), vrow('Ed Twin', 'ET1000001', 'Al Noor Travels', 'Umrah Visa')] });
  const twins = w.rowsOf('Ed Twin').map((x) => `row:${x.id}`);
  r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-TWIN', twins));
  check('R9: one invoice cannot take two records of one passport for one service', r.status === 409
    && /Ed Twin is on this invoice twice for Visa/.test(r.body.error) && !w.rowsOf('Ed Twin').some((x) => x.posting), r.body.error);
  r = await w.call(ACC, '/admin/posting/link-invoice', { ...link('MF-INV-TWIN', twins), allowReason: 'Two visas, agent confirmed' });
  check('R9: Accounts may allow it, the reason kept on the link', r.status === 200
    && w.rowsOf('Ed Twin').some((x) => x.posting && x.posting.allowed && x.posting.allowed.reason === 'Two visas, agent confirmed'), JSON.stringify(r.body));
  r = await w.call(SALES, '/admin/posting/link-invoice', link('MF-INV-TWIN', twins));
  check('R9: saved again as it is, the invoice keeps both', r.status === 200, JSON.stringify(r.body));
  // R5: a booking-level tag (no component) holds no service; the
  // booking's own invoice takes it over, whatever its service.
  for (const n of ['MF-BKG-7', 'MF-BKG-8']) {
    await w.db.doc(`confirmedBookings/${n}`).set({ number: n, stage: 'confirmed', dept: 'sales', customerName: 'Al Noor Travels',
      partyType: 'b2b', agentId: 'AG1', invoiceNumber: '', createdBy: SALES });
  }
  await w.call(SALES, '/admin/travellers/import', { accountId: 'AG1', source: 'g.xlsx', rows: [{ name: 'Ayesha Khan', passportNumber: 'AB1234567' }] });
  const ay = w.listOf('Ayesha Khan').id;
  r = await w.call(SALES, '/admin/travellers/post', { ids: [ay], booking: 'MF-BKG-7', componentId: '', service: 'Traveller list' });
  const r8 = await w.call(SALES, '/admin/travellers/post', { ids: [ay], booking: 'MF-BKG-8', componentId: '', service: 'Traveller list' });
  t = (await reg('AB1234567'))[0];
  check('R5: a booking-level tag holds no service: a second booking adds her the same way',
    r.status === 200 && r8.status === 200 && t.records.every((x) => x.serviceKey === ''), JSON.stringify([r8.body, t.records]));
  r = await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-OWN', [`list:${ay}`]), booking: 'MF-BKG-7' });
  const posted = w.listOf('Ayesha Khan').posted;
  check('R5: the booking\'s own visa invoice takes the tag over: one entry, the booking kept on it',
    r.status === 200 && posted.filter((x) => x.booking === 'MF-BKG-7').length === 1
      && posted.find((x) => x.booking === 'MF-BKG-7').invoice === 'MF-INV-OWN' && posted.find((x) => x.booking === 'MF-BKG-7').via === 'invoice',
    JSON.stringify(posted));
  // R8: a saved traveller billed to a B2C customer is filed under that
  // customer while the invoice holds them, the list kept apart.
  await w.call(SALES, '/admin/travellers/import', { accountId: 'AG1', source: 'a.xlsx', rows: [{ name: 'Bee Customer', passportNumber: 'BC1000001' }] });
  const bee = `list:${w.listOf('Bee Customer').id}`;
  await w.call(SALES, '/admin/posting/link-invoice', { ...link('MF-INV-B2C', [bee]), partyType: 'b2c', agentId: '', agentName: '', customerName: 'Walk In Khan' });
  await w.db.doc('invoices/b2c').set({ number: 'MF-INV-B2C', kind: 'invoice', partyType: 'b2c', customerName: 'Walk In Khan', phone: '0311',
    agentId: '', dept: 'visas', status: 'unpaid', createdBy: SALES, createdAt: new Date().toISOString(), paidPkr: 0, taxPkr: 0,
    discountPkr: 0, discountPct: 0, marginPkr: 0, ledgerPending: true,
    items: [{ title: 'Umrah visa', qty: 1, unitPkr: 40000, travellers: [{ key: 'P:BC1000001', ref: bee, name: 'Bee Customer' }] }] });
  r = await w.call(SALES, '/admin/invoice-ledger', { id: 'b2c' });
  t = (await reg('BC1000001'))[0];
  const ag1 = (await w.call(ACC, '/admin/traveller-register?pick=1&account=AG1')).body.travellers.map((x) => x.name);
  check('R8: a B2C-posted saved traveller is under the customer, not the agent whose list it is in',
    r.status === 200 && t.status === 'Posted to B2C Customer' && t.account === 'Walk In Khan' && t.accountType === 'customer'
      && t.records[0].listAccountId === 'AG1' && !ag1.includes('Bee Customer'), JSON.stringify([t, ag1]));
  // R3: the agent's statement names the travellers of a line made with
  // "Add line" (typed words, travellers from the invoice's set), each
  // name written once per invoice.
  const people = Array.from({ length: 3 }, (_, i) => ({ key: `P:ST${100000 + i}`, ref: `row:s${i}`, name: `Statement Pax ${i}` }));
  const items = [{ title: 'Umrah visa fee', qty: 3, unitPkr: 40000, travellers: people },
    { title: 'Transport', qty: 1, unitPkr: 9000, travellers: people.map(({ key, ref }) => ({ key, ref })) }];
  const words = st.documentDetails({ kind: 'invoice', items });
  check('R3: the statement names the travellers of each line (names written once per invoice)',
    /3 x Umrah visa fee · Travellers: Statement Pax 0 \(ST100000\), Statement Pax 1 \(ST100001\), Statement Pax 2 \(ST100002\)/.test(words[0])
      && /^Transport · Travellers: Statement Pax 0 \(ST100000\)/.test(words[1]), JSON.stringify(words));
  check('R3: a line that names its traveller in its words is not named twice',
    st.itemWords({ title: 'Visa · Ali One · Passport AB1', qty: 1, travellers: [{ key: 'P:AB1', ref: 'row:x', name: 'Ali One' }] }) === 'Visa · Ali One · Passport AB1');
  await w.close();
}

console.log(`\ntravellerallocation: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
