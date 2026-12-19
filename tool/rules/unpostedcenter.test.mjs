// Import basic data, complete it in the console, post with rates and vendor costs: every service.
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');
const { createApp } = require('../../server/app.js');
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => { if (cond) { pass++; console.log(`  ok    ${name}`); } else { fail++; console.log(`  FAIL  ${name} ${detail}`); } };

const db = memDb();
const docs = (col) => [...db.store.entries()].filter(([k]) => k.startsWith(`${col}/`)).map(([, v]) => v);
let who = 'accounts.desk@example.test';
const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
  auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const call = async (path, body) => {
  const headers = { Authorization: 'Bearer x' };
  const r = await fetch(`http://127.0.0.1:${srv.address().port}${path}`, body === undefined ? { headers } : { method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const staff = (email, department, perms) => db.doc(`staff/${email}`).set({ name: email, department,
  enabled: true, permsConfigured: true, perms: Object.fromEntries(perms.map((p) => [p, true])) });
await staff('accounts.desk@example.test', 'accounts', ['accounts.view', 'accounts.post']);
await staff('visa.desk@example.test', 'visas', ['bookings.view', 'bookings.update']);
await db.doc('parties/AG1').set({ name: 'Al Noor Travels', type: 'agent', enabled: true });
await db.doc('parties/V1').set({ name: 'Saudi Visa Centre', type: 'vendor', enabled: true });
await db.doc('parties/V2').set({ name: 'Makkah Towers', type: 'vendor', enabled: true });

console.log('\n1. templates carry only what identifies the record');
check('visa: the owner\'s format: name, passport, visa type, gender', JSON.stringify(sp.template('visa')) === JSON.stringify([['Passenger name', 'Passport number', 'Visa type', 'Gender'], ['Muhammad Ali (example)', 'AB1234567', 'Umrah', 'Male']]), JSON.stringify(sp.template('visa')));
for (const s of Object.keys(sp.SERVICES)) {
  const t = sp.template(s);
  const own = t[1].map((v, i) => (i === 0 ? 'Zainab Bibi' : v));
  const read = sp.parseTable(s, [t[0], t[1], own]);
  check(`${s}: no agent, rate or note column; the example row is filled in, never imported, and a real row under it reads back`,
    !t[0].some((h) => /agent|sale|amount|note/i.test(h)) && t[1].every((v) => String(v).trim())
    && read.ok === true && read.rows.length === 1 && read.rows[0].fields.name === 'Zainab Bibi' && !read.rows[0].errors.length,
    JSON.stringify([t, read]).slice(0, 400));
  check(`${s}: a file with only the example row says so`, /only has the template's example row/.test(sp.parseTable(s, [t[0], t[1]]).error || ''));
}
check('an older sheet with every column is still read', sp.parseTable('visa', [['Traveller name', 'Passport No', 'Nationality', 'Visa type', 'Agent', 'Sale amount (PKR)'],
  ['Ali', 'AB1234567', 'Pakistani', 'Umrah', 'Al Noor Travels', '45,000']]).rows[0].fields.salePkr === 45000);

console.log('\n2. visa: import three columns, rate in the console, post');
who = 'visa.desk@example.test';
const VISA = [['Passenger name', 'Passport number', 'Nationality', 'Passport expiry', 'Visa type', 'Visa country'],
  ['Ali Raza', 'AB1000001', 'Pakistani', '2031-05-01', 'Umrah', 'Saudi Arabia'], ['Sara Raza', 'AB1000002', 'Pakistani', '2031-05-01', 'Umrah', 'Saudi Arabia'],
  ['Bilal Khan', 'AB1000003', 'Pakistani', '2031-05-01', 'Visit', 'Saudi Arabia'], ['Hina Shah', 'AB1000004', 'Pakistani', '2031-05-01', 'Umrah', 'Saudi Arabia'],
  ['Bad Passport', '12', 'Pakistani', '2031-05-01', 'Umrah', 'Saudi Arabia'], ['Ali Raza', 'AB1000001', 'Pakistani', '2031-05-01', 'umrah', 'Saudi Arabia']];
let r = await call('/admin/posting/import', { service: 'visa', source: 'v.xlsx', table: VISA, dryRun: true });
check('preview: 4 valid, 1 invalid, the repeat marked, nothing stored', r.body.count.valid === 4 && r.body.count.invalid >= 1 && docs('postingRows').length === 0, JSON.stringify(r.body.count));
r = await call('/admin/posting/import', { service: 'visa', source: 'v.xlsx', table: VISA });
check('imported without agent or amount', r.status === 200 && r.body.count.valid === 4);
let sum = (await call('/admin/posting/summary')).body;
check('the visa desk sees only visa counters', Object.keys(sum.services).join() === 'visa' && sum.canPost === false);
check('counters: 6 unposted, none ready, 4 need agent and rate, 2 invalid (bad passport, repeat)', sum.all.unposted === 6 && sum.all.ready === 0 && sum.all.noAgent === 4 && sum.all.noRate === 4 && sum.all.invalid === 2 && sum.all.posted === 0, JSON.stringify(sum.all));
let list = (await call('/admin/posting/rows?service=visa')).body;
const by = (name) => list.rows.find((x) => x.fields.name === name);
check('each unposted row says why', by('Ali Raza').reasons.join('|') === 'Agent not selected|Rate required' && by('Bad Passport').reasons.join() === 'Validation required');
check('the desk is not shown vendors or costs', list.vendors.length === 0);
const ids = ['Ali Raza', 'Sara Raza', 'Bilal Khan', 'Hina Shah'].map((n) => by(n).id);
check('the desk cannot post', (await call('/admin/posting/post', { ids, agentId: 'AG1', rates: { [ids[0]]: 1 } })).status === 403);

who = 'accounts.desk@example.test';
r = await call('/admin/posting/post', { ids, agentId: 'AG1' });
check('no rate: nothing posts, every row named with its reason', r.status === 200 && r.body.postings.length === 0 && r.body.blocked.length === 4
  && r.body.blocked.every((b) => b.reason === 'Rate required') && docs('finTxns').length === 0 && docs('invoices').length === 0, JSON.stringify(r.body));
check('and the refused posting left the rows as they were', !docs('postingRows').some((x) => x.agentId || x.posting));
r = await call('/admin/posting/post', { ids, agentId: 'AG1',
  rates: { [ids[0]]: 45000, [ids[1]]: 45000, [ids[2]]: 52000, [ids[3]]: 0 },
  costs: { [ids[0]]: { vendorId: 'V1', costPkr: 38000, billRef: 'SVC-77' }, [ids[1]]: { vendorId: 'V1', costPkr: 0 } } });
check('three post on one invoice at their own rates; the zero rate and the vendor with no cost are named',
  r.body.postings.length === 1 && r.body.postings[0].rows === 2 && r.body.postings[0].totalPkr === 97000
  && r.body.blocked.length === 2 && r.body.blocked.some((b) => b.name === 'Hina Shah' && /Rate required/.test(b.reason))
  && r.body.blocked.some((b) => b.name === 'Sara Raza' && /Cost missing/.test(b.reason)), JSON.stringify(r.body));
const inv = r.body.postings[0].invoice;
const sale = db.store.get(`finTxns/sale_${inv}`);
check('one sale: receivable up, visa sales up, on the agent', sale.debitAccountId === 'ar' && sale.creditAccountId === 'sales_visas' && sale.amountPkr === 97000 && sale.partyId === 'AG1');
const bill = db.store.get(`finTxns/${inv}-COST-1`);
check('the vendor bill: visa cost up, payable to the vendor up, tied to the invoice line',
  bill && bill.voucher === 'bill' && bill.debitAccountId === 'cos_visas' && bill.creditAccountId === 'ap' && bill.amountPkr === 38000
  && bill.partyId === 'V1' && bill.invoiceId === inv && / — Line 1: /.test(bill.description) && /SVC-77/.test(bill.description), JSON.stringify(bill));
check('only two ledger entries exist', docs('finTxns').length === 2);
list = (await call('/admin/posting/rows?service=visa')).body;
const ali = by('Ali Raza');
check('the row reads Posted to Agent Account with agent, rate, reference, who and when',
  ali.status.posting === 'Posted to Agent Account' && ali.agentName === 'Al Noor Travels' && ali.posting.amountPkr === 45000
  && /^MF-PST-/.test(ali.posting.ref) && ali.posting.by === 'accounts.desk@example.test' && !!ali.posting.at && ali.reasons.length === 0 && ali.cost.costPkr === 38000);
check('the unposted stay unposted and untouched', by('Hina Shah').posting === null && by('Hina Shah').agentId === '' && by('Sara Raza').posting === null);
check('a visa posted without travel dates carries none', db.store.get(`postingRows/${ids[0]}`).travel === undefined);
r = await call('/admin/posting/post', { ids, agentId: 'AG1', rates: { [ids[3]]: 41000 }, travel: { departure: '2026-12-15', return: '2026-12-01' } });
check('travel dates the wrong way round stop the posting', r.status === 400 && /return date/.test(r.body.error) && db.store.get(`postingRows/${ids[3]}`).posting == null);
r = await call('/admin/posting/post', { ids, agentId: 'AG1', rates: { [ids[0]]: 99999, [ids[1]]: 45000, [ids[3]]: 41000 }, travel: { departure: '2026-12-15', return: '2027-01-05' } });
{
  const t = db.store.get(`postingRows/${ids[3]}`).travel;
  check('optional travel dates are saved on the visas posted with them', t && t.departure === '2026-12-15' && t.return === '2027-01-05'
    && t.history.length === 1 && t.updatedBy === 'accounts.desk@example.test', JSON.stringify(t));
  check('and not on the ones posted earlier', db.store.get(`postingRows/${ids[0]}`).travel === undefined);
  const rep = await call('/admin/visa-travel');
  const line = rep.body.rows.find((x) => x.id === ids[3]);
  check('the travel report shows them against their agent and posting', rep.status === 200 && rep.body.rows.length === 4 && line.plannedDays === 21
    && line.agentName === 'Al Noor Travels' && /^MF-PST-/.test(line.ref) && rep.body.rows.filter((x) => x.status === 'none').length === 2, JSON.stringify(rep.body.summary));
}
check('posting again: the posted are not posted twice, the completed two post', r.body.already === 2 && r.body.postings.length === 1 && r.body.postings[0].rows === 2
  && r.body.postings[0].totalPkr === 86000 && docs('finTxns').filter((t) => t.voucher === 'sale').length === 2, JSON.stringify(r.body));
check('and a posted row keeps the rate it was posted at', db.store.get(`postingRows/${ids[0]}`).fields.salePkr === 45000);
sum = (await call('/admin/posting/summary')).body;
check('counters follow: 4 posted, the 2 invalid still unposted', sum.all.posted === 4 && sum.all.unposted === 2 && sum.all.invalid === 2, JSON.stringify(sum.all));
r = await call('/admin/posting/reverse', { invoice: inv, reason: 'test' });
check('reversing takes the sale and its vendor bill out, and the rows are unposted again',
  r.status === 200 && db.store.get(`finTxns/sale_${inv}`).voided === true && db.store.get(`finTxns/${inv}-COST-1`).voided === true
  && (await call('/admin/posting/summary')).body.all.unposted === 4);

console.log('\n3. the other services: basic import, completed in the console, then posted');
const cases = {
  ticket: { sheet: [['Passenger name', 'PNR'], ['Omar Farooq', 'XY12AB']], missing: /Airline, Route, Travel date/, fill: { airline: 'Saudia', sector: 'LHE-JED', travelDate: '2027-01-15' }, acct: 'ticketing' },
  hotel: { sheet: [['Guest name', 'Hotel'], ['Omar Farooq', 'Swissotel']], missing: /City, Check-in, Check-out/, fill: { city: 'Makkah', checkIn: '2027-01-10', checkOut: '2027-01-15' }, acct: 'hotels' },
  transport: { sheet: [['Passenger name'], ['Omar Group']], missing: /Pickup, Drop-off, Vehicle or service, Date/, fill: { pickup: 'JED airport', dropoff: 'Makkah', vehicle: 'GMC', date: '2027-01-10' }, acct: 'transport' },
  umrah: { sheet: [['Pilgrim name', 'Passport number', 'Package'], ['Omar Farooq', 'AB2000001', 'Economy 15 days']], missing: /Travel date/, fill: { travelDate: '2027-01-15' }, acct: 'umrah' },
  tour: { sheet: [['Traveller name', 'Destination'], ['Omar Farooq', 'Turkey']], missing: /Travel date/, fill: { travelDate: '2027-02-01' }, acct: 'tours' },
};
for (const [service, c] of Object.entries(cases)) {
  r = await call('/admin/posting/import', { service, source: 's.csv', table: c.sheet });
  check(`${service}: the basic sheet imports`, r.status === 200 && r.body.count.valid === 1, JSON.stringify(r.body));
  let row = (await call(`/admin/posting/rows?service=${service}`)).body.rows[0];
  check(`${service}: it says what is still to fill in, as a reminder that holds nothing back`, c.missing.test(row.missing.join(', ')) && !row.reasons.some((x) => /Details missing/.test(x)), `${row.missing} / ${row.reasons}`);
  check(`${service}: the row is not held back for them`, row.block === '' || !/Details/.test(row.block), row.block);
  r = await call('/admin/posting/update', { id: row.id, fields: c.fill });
  check(`${service}: completed in the console`, r.status === 200 && r.body.errors.length === 0, JSON.stringify(r.body));
  r = await call('/admin/posting/post', { ids: [row.id], agentId: 'AG1', rates: { [row.id]: 100000 }, costs: { [row.id]: { vendorId: 'V2', costPkr: 80000 } },
    fx: { rates: { [row.id]: { currency: 'SAR', amount: '1,000', rate: '100' } }, costs: { [row.id]: { currency: 'SAR', amount: 800, rate: service === 'tour' ? 99 : 100 } } } });
  const n = r.body.postings[0] && r.body.postings[0].invoice;
  check(`${service}: posted to the agent and the vendor, to its own accounts`, !!n
    && db.store.get(`finTxns/sale_${n}`).creditAccountId === `sales_${c.acct}`
    && db.store.get(`finTxns/${n}-COST-1`).debitAccountId === `cos_${c.acct}` && db.store.get(`finTxns/${n}-COST-1`).partyId === 'V2', JSON.stringify(r.body));
}
{
  const hotelInv = docs('invoices').find((i) => i.dept === 'hotels');
  const priced = hotelInv.items[0].details.find((d) => d.l === 'Priced at');
  const hb = db.store.get(`finTxns/${hotelInv.number}-COST-1`);
  check('a rate typed in SAR with its ROE is kept on the invoice line', !!priced && priced.v === 'SAR 1000 at ROE 100', JSON.stringify(hotelInv.items[0].details));
  check('and a cost typed in SAR is kept on the vendor bill with its ROE', hb.currency === 'SAR' && hb.fxRate === 100 && hb.amountFx === 800 && hb.amountPkr === 80000 && /SAR 800 at ROE 100/.test(hb.description), JSON.stringify(hb));
  const tb = db.store.get(`finTxns/${docs('invoices').find((i) => i.dept === 'tours').number}-COST-1`);
  check('a typed ROE that does not come to the rupees posted is dropped, never guessed', tb.currency === 'PKR' && tb.fxRate === 1 && tb.amountFx === 0 && !/ROE/.test(tb.description), JSON.stringify(tb));
}
sum = (await call('/admin/posting/summary')).body;
check('Accounts sees every service counted', Object.keys(sum.services).sort().join() === 'hotel,ticket,tour,transport,umrah,visa' && sum.services.hotel.posted === 1);
const live = docs('finTxns').filter((t) => !t.voided);
const dr = live.reduce((a, t) => a + t.amountPkr, 0);
check('every entry is one debit and one credit of the same amount', live.every((t) => t.debitAccountId && t.creditAccountId && t.amountPkr > 0) && dr > 0);

console.log('\n4. the sale agent of a posting (owner, 19 Dec): never the Accounts login that posts');
{
  const ACC = 'accounts.desk@example.test';
  const SANA = 'sana.sales@example.test', OMAR = 'omar.umrah@example.test';
  await db.doc(`staff/${SANA}`).set({ name: 'Sana Khalid', department: 'sales', enabled: true, permsConfigured: true, perms: { 'quotations.manage': true } });
  await db.doc(`staff/${OMAR}`).set({ name: 'Omar Umrah', department: 'umrah', enabled: true, permsConfigured: true, perms: {} });
  await db.doc('staff/gone.sales@example.test').set({ name: 'Gone Sales', department: 'sales', enabled: false });
  await db.doc('staff/hr.desk@example.test').set({ name: 'Hina HR', department: 'hr', enabled: true });
  // AG3: the CEO linked Sana (typed with capitals). AG4: nobody linked.
  // AG5: linked to the Accounts login, who is not a sale agent.
  await db.doc('parties/AG3').set({ name: 'Bukhari Travels', type: 'agent', enabled: true, salesAgent: 'Sana.Sales@Example.test' });
  await db.doc('parties/AG4').set({ name: 'Hira Tours', type: 'agent', enabled: true });
  await db.doc('parties/AG5').set({ name: 'Zam Zam Agency', type: 'agent', enabled: true, salesAgent: ACC });
  await db.doc('parties/CU1').set({ name: 'Bilal Hussain', type: 'customer', enabled: true, salesAgent: SANA });
  let n = 0;
  const fresh = async (count) => {
    const names = Array.from({ length: count }, () => `Sale Agent Case ${++n}`);
    const table = [['Passenger name', 'Passport number', 'Visa type'],
      ...names.map((nm, i) => [nm, `SA${String(4000000 + n * 10 + i).slice(0, 7)}`, 'Umrah'])];
    const imp = await call('/admin/posting/import', { service: 'visa', source: 'sa.csv', table });
    const rows = (await call('/admin/posting/rows?service=visa')).body.rows;
    return { ok: imp.status === 200, ids: names.map((nm) => (rows.find((x) => x.fields.name === nm) || {}).id) };
  };
  const invoiceOf = (res) => db.store.get(`invoices/${(res.body.postings[0] || {}).invoice}`) || {};
  const post = (ids, agentId, extra = {}) => call('/admin/posting/post',
    { ids, agentId, rates: Object.fromEntries(ids.map((id) => [id, 30000])), ...extra });

  who = ACC;
  let board = (await call('/admin/posting/rows?service=visa')).body;
  check('the posting board carries the CEO link of each agent and customer, in lower case',
    board.agents.find((a) => a.id === 'AG3').salesAgent === SANA && board.agents.find((a) => a.id === 'AG4').salesAgent === ''
    && board.customers.find((c) => c.id === 'CU1').salesAgent === SANA, JSON.stringify(board.agents.map((a) => [a.id, a.salesAgent])));
  const listed = (board.saleAgents || []).map((s) => s.email);
  check('and lists the sale agents to choose from: selling desks only, enabled, with names',
    listed.includes(SANA) && listed.includes(OMAR) && !listed.includes(ACC) && !listed.includes('hr.desk@example.test')
    && !listed.includes('gone.sales@example.test') && board.saleAgents.find((s) => s.email === SANA).name === 'Sana Khalid', JSON.stringify(listed));
  who = 'visa.desk@example.test';
  check('a desk that cannot post is given no sale agent list', ((await call('/admin/posting/rows?service=visa')).body.saleAgents || []).length === 0);
  who = ACC;

  let f = await fresh(1);
  r = await post(f.ids, 'AG3');
  let i = invoiceOf(r);
  check('an agent the CEO linked to a sale agent: the posting counts for that sale agent, not the Accounts poster (the proven bug)',
    f.ok && r.status === 200 && i.saleAgent === SANA && i.createdBy === SANA && i.enteredBy === ACC && i.postedBy === ACC, JSON.stringify([r.body, i.saleAgent, i.createdBy]));
  check('the posted row still records who posted it', db.store.get(`postingRows/${f.ids[0]}`).posting.by === ACC);

  f = await fresh(1);
  r = await post(f.ids, 'AG3', { saleAgent: OMAR });
  i = invoiceOf(r);
  check('a sale agent chosen on the screen wins over the link', r.status === 200 && i.saleAgent === OMAR && i.createdBy === OMAR && i.enteredBy === ACC, JSON.stringify(i));

  f = await fresh(1);
  r = await post(f.ids, 'AG3', { saleAgent: '  Sana.Sales@EXAMPLE.test ' });
  check('a chosen address is stored trimmed and in lower case', r.status === 200 && invoiceOf(r).saleAgent === SANA);

  f = await fresh(1);
  r = await post(f.ids, 'AG3', { saleAgent: '' });
  i = invoiceOf(r);
  check('"No sale agent (office sale)" is kept as \'\', and the invoice stays with the login that posted it',
    r.status === 200 && i.saleAgent === '' && i.createdBy === ACC && i.enteredBy === ACC, JSON.stringify(i));

  for (const [label, bad] of [['an Accounts address', ACC], ['an HR address', 'hr.desk@example.test'],
    ['a disabled salesperson', 'gone.sales@example.test'], ['an address that is not staff', 'someone@example.test'], ['a number', 42]]) {
    f = await fresh(1);
    const before = docs('invoices').length;
    r = await post(f.ids, 'AG3', { saleAgent: bad });
    check(`${label} as sale agent is refused with a 400 in plain words, and nothing is posted`,
      r.status === 400 && /not a sale agent/.test(r.body.error) && !/@/.test(r.body.error)
      && docs('invoices').length === before && !db.store.get(`postingRows/${f.ids[0]}`).posting, JSON.stringify(r));
  }

  f = await fresh(1);
  r = await post(f.ids, 'AG4');
  i = invoiceOf(r);
  check('an agent nobody is linked to, and no choice sent (an older console): saved without a sale agent, so it reads "Sale agent not set"; never the Accounts login, never the office sale nobody picked',
    r.status === 200 && !('saleAgent' in i) && i.createdBy === ACC && i.postedBy === ACC && i.enteredBy === ACC, JSON.stringify(i));

  f = await fresh(1);
  r = await post(f.ids, 'AG5');
  check('a link to someone who is not a sale agent is not credited (not set)', r.status === 200 && !('saleAgent' in invoiceOf(r)), JSON.stringify(invoiceOf(r)));

  f = await fresh(1);
  r = await post(f.ids, 'CU1');
  i = invoiceOf(r);
  check('B2C: a customer the CEO linked to a sale agent counts for that sale agent', r.status === 200 && i.partyType === 'b2c' && i.saleAgent === SANA, JSON.stringify(i));

  // Rows already allocated to two agents, posted together with no agent
  // and no sale agent chosen: each invoice goes to its own account's link.
  f = await fresh(2);
  await call('/admin/posting/allocate', { ids: [f.ids[0]], agentId: 'AG3' });
  await call('/admin/posting/allocate', { ids: [f.ids[1]], agentId: 'AG4' });
  r = await call('/admin/posting/post', { ids: f.ids, rates: { [f.ids[0]]: 30000, [f.ids[1]]: 30000 } });
  const byAgent = Object.fromEntries(r.body.postings.map((p) => [p.agent,
    'saleAgent' in db.store.get(`invoices/${p.invoice}`) ? db.store.get(`invoices/${p.invoice}`).saleAgent : 'not set']));
  check('two accounts in one posting: each invoice counts for its own account\'s sale agent; the unlinked one is not set, not the office sale',
    r.status === 200 && r.body.postings.length === 2 && byAgent['Bukhari Travels'] === SANA && byAgent['Hira Tours'] === 'not set', JSON.stringify(byAgent));

  // A system admin filed under Sales is a sale agent: an older console
  // that sends no choice credits them for an unlinked agent.
  const SYS = 'sys.sales@example.test';
  await db.doc(`staff/${SYS}`).set({ name: 'Sami Admin', department: 'sales', role: 'systemAdmin', enabled: true, permsConfigured: true, perms: { 'accounts.view': true, 'accounts.post': true } });
  who = SYS;
  f = await fresh(1);
  r = await post(f.ids, 'AG4');
  i = invoiceOf(r);
  check('a poster who is a sale agent is credited when nothing is chosen and nobody is linked', r.status === 200 && i.saleAgent === SYS && i.createdBy === SYS && i.enteredBy === SYS, JSON.stringify([r.status, i]));
  f = await fresh(1);
  r = await post(f.ids, 'AG3');
  check('but the CEO link still comes first', r.status === 200 && invoiceOf(r).saleAgent === SANA);
  who = ACC;
}
srv.close();
console.log(`\nunpostedcenter: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
