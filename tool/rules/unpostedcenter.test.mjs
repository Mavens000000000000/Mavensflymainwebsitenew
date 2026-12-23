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

console.log('\n1. templates carry what identifies the record and, last, whose account it goes to');
// Travel and return dates joined the owner's format with the visa
// travelling dates (owner, 21 Dec, 7af12b1c). Agent joined every template
// as its last column, so that nobody writes the agency into the
// traveller's name (owner, 22 Dec).
check('visa: the owner\'s format: name, passport, visa type, gender, travel and return dates, and the agent behind them', JSON.stringify(sp.template('visa')) === JSON.stringify([['Passenger name', 'Passport number', 'Visa type', 'Gender', 'Travel date', 'Return date', 'Agent'], ['Muhammad Ali (example)', 'AB1234567', 'Umrah', 'Male', '2027-01-15', '2027-01-15', 'AG-0007 or the exact account name']]), JSON.stringify(sp.template('visa')));
for (const s of Object.keys(sp.SERVICES)) {
  const t = sp.template(s);
  const own = t[1].map((v, i) => (i === 0 ? 'Zainab Bibi' : v));
  const read = sp.parseTable(s, [t[0], t[1], own]);
  check(`${s}: no rate or note column, the agent last; the example row is filled in, never imported, and a real row under it reads back`,
    !t[0].some((h) => /sale|amount|note/i.test(h)) && t[0].indexOf('Agent') === t[0].length - 1 && t[1].every((v) => String(v).trim())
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
  const post = (roe) => call('/admin/posting/post', { ids: [row.id], agentId: 'AG1', rates: { [row.id]: 100000 }, costs: { [row.id]: { vendorId: 'V2', costPkr: 80000 } },
    fx: { rates: { [row.id]: { currency: 'SAR', amount: '1,000', rate: '100' } }, costs: { [row.id]: { currency: 'SAR', amount: 800, rate: roe } } } });
  if (service === 'tour') {
    // Until 22 Dec the riyals were dropped without a word, and the bill was in rupees.
    r = await post(99);
    check('a typed ROE that does not come to the rupees is held back in words, never guessed', r.body.postings.length === 0 && r.body.blocked.length === 1
      && r.body.blocked[0].reason === 'Cost working does not add up: SAR 800 at 99 is PKR 79,200, not PKR 80,000. Open the row again.'
      && !docs('invoices').some((i) => i.dept === 'tours'), JSON.stringify(r.body));
  }
  r = await post(100);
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
  // The bill's words carry the working since one costing mechanism
  // (6112c634, owner 20 Dec); the rate is the ROE. A stay is said as the
  // stay it is (22 Dec), every other service per person.
  check('and a cost typed in SAR is kept on the vendor bill with its ROE', hb.currency === 'SAR' && hb.fxRate === 100 && hb.amountFx === 800 && hb.amountPkr === 80000 && hb.description.endsWith(' — Total for the stay: SAR 800 at 100 = PKR 80,000 (5 nights)'), JSON.stringify(hb));
  const tb = db.store.get(`finTxns/${docs('invoices').find((i) => i.dept === 'tours').number}-COST-1`);
  check('and that of a tour, per person', tb.currency === 'SAR' && tb.fxRate === 100 && /SAR 800 per person × 1 person = SAR 800 at 100 = PKR 80000/.test(tb.description), JSON.stringify(tb));
}
sum = (await call('/admin/posting/summary')).body;
check('Accounts sees every service counted', Object.keys(sum.services).sort().join() === 'hotel,ticket,tour,transport,umrah,visa' && sum.services.hotel.posted === 1);
const live = docs('finTxns').filter((t) => !t.voided);
const dr = live.reduce((a, t) => a + t.amountPkr, 0);
check('every entry is one debit and one credit of the same amount', live.every((t) => t.debitAccountId && t.creditAccountId && t.amountPkr > 0) && dr > 0);

console.log('\n4. whose desk, whose sale, and where to correct it');
{
  who = 'visa.desk@example.test';
  const closed = [];
  for (const [method, path] of [['rows', '/admin/posting/rows?service=hotel'], ['rows', '/admin/posting/rows?service=bogus'], ['rows', '/admin/posting/rows']]) closed.push([method, await call(path)]);
  closed.push(['import', await call('/admin/posting/import', { service: 'hotel', source: 's.csv', table: [['Guest name', 'Hotel'], ['A Guest', 'Swissotel']] })]);
  check('a service that is not open to a login is refused with those that are, so that the page can open one of them', closed.every(([, x]) => x.status === 403
    && x.body.error === 'This service is not open to your login.' && JSON.stringify(x.body.services) === '["visa"]'), JSON.stringify(closed));
  who = 'accounts.desk@example.test';
  const all = await call('/admin/posting/rows?service=bogus');
  check('in the order of the buttons for a login that has them all', all.status === 403 && all.body.services.join() === 'visa,ticket,hotel,transport,umrah,tour', JSON.stringify(all.body));

  // The CEO has linked this agent to a sales person. Made in the invoice form the invoice counts for him.
  await db.doc('parties/AG7').set({ name: 'Linked Travels', type: 'agent', enabled: true, salesAgent: 'sales.person@example.test' });
  const table = [['Passenger name', 'Passport number', 'Visa type'], ['Linked One', 'AB3000001', 'Umrah'], ['Linked Two', 'AB3000002', 'Umrah'], ['Moved Three', 'AB3000003', 'Umrah']];
  await call('/admin/posting/import', { service: 'visa', source: 'linked.xlsx', table });
  list = (await call('/admin/posting/rows?service=visa')).body;
  const [one, two, three] = ['Linked One', 'Linked Two', 'Moved Three'].map((n) => by(n).id);
  const posted = await call('/admin/posting/post', { ids: [one, two], agentId: 'AG7', rates: { [one]: 45000, [two]: 45000 } });
  const made = db.store.get(`invoices/${posted.body.postings[0].invoice}`);
  check('a posting to an agent the CEO linked to a sales person counts for that person, and says who posted it', made.createdBy === 'sales.person@example.test'
    && made.postedBy === 'accounts.desk@example.test', JSON.stringify([made.createdBy, made.postedBy]));
  await call('/admin/posting/post', { ids: [three], agentId: 'AG1', rates: { [three]: 45000 } });
  const alone = db.store.get(`invoices/${db.store.get(`postingRows/${three}`).posting.invoice}`);
  check('one to an agent nobody is linked to counts for whoever posted it, as before', alone.createdBy === 'accounts.desk@example.test', alone.createdBy);
  const moved = await call('/admin/posting/edit-posted', { id: two, agentId: 'AG1' });
  const back = await call('/admin/posting/edit-posted', { id: two, agentId: 'AG7' });
  check('and so does the invoice an entry gets when it moves to such an agent', moved.status === 200 && back.status === 200
    && db.store.get(`invoices/${moved.body.invoice}`).createdBy === 'accounts.desk@example.test', JSON.stringify([moved.body, back.body]));
  const board = await call('/admin/posting/rows?service=visa');
  check('the list does not tell every desk whose agent it is', board.body.agents.some((a) => a.id === 'AG7') && !JSON.stringify(board.body.agents).includes('sales.person'), JSON.stringify(board.body.agents));
  const late = await call('/admin/posting/update', { id: one, fields: { nationality: 'Pakistani' } });
  check('a posted entry is corrected where the invoice moves with it, and the words say how to get there', late.status === 400
    && late.body.error === `This row is posted (${made.number}). Open the row and press Edit, so that the invoice and the ledger move with it.`, late.body.error);
}
srv.close();
console.log(`\nunpostedcenter: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
