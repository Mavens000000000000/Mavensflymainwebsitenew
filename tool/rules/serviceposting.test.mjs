/**
 * Service imports and bulk posting to an agent's account.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/serviceposting.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');
const st = require('../../functions/agent-statement.js');
const { createApp } = require('../../server/app.js');

let pass = 0, fail = 0;
let DB;
const docs = (col) => [...DB.store.entries()].filter(([k]) => k.startsWith(`${col}/`)).map(([, v]) => v);
const doc = (path) => DB.store.get(path);
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

const HEAD = ['Traveller name', 'Passport No', 'Nationality', 'Passport expiry', 'Visa country', 'Visa type', 'Agent', 'Sale amount (PKR)'];
const SHEET = [HEAD,
  ['Ali Raza', 'ab1234567', 'Pakistani', '2031-05-01', 'Saudi Arabia', 'Umrah', 'Al Noor Travels', '45,000'],
  ['Sara Raza', 'AB1234568', 'Pakistani', '2031-05-01', 'Saudi Arabia', 'Umrah', '', '45000'],
  ['Bilal Khan', 'AB1234569', 'Pakistani', '2031-05-01', 'Saudi Arabia', 'Umrah', '', ''],
  ['No Passport', '', 'Pakistani', '2031-05-01', 'Saudi Arabia', 'Umrah', '', '45000'],
  ['Ali Again', 'AB1234567', 'Pakistani', '2031-05-01', 'Saudi Arabia', 'umrah', '', '45000'],
  ['Bad Money', 'AB1234570', 'Pakistani', '2031-05-01', 'Saudi Arabia', 'Umrah', '', 'forty'],
];

console.log('\n1. a sheet is checked row by row');
{
  const p = sp.parseTable('visa', SHEET);
  check('every row comes back', p.ok && p.rows.length === 6);
  check('passport upper-cased, amount read with its comma',
    p.rows[0].fields.passportNumber === 'AB1234567' && p.rows[0].fields.salePkr === 45000);
  check('a missing passport is an error in words', /Passport number is missing/.test(p.rows[3].errors[0]));
  check('the same passport and visa twice is a duplicate', p.rows[4].duplicate === true);
  check('an amount that is not a number is an error', /not an amount/.test(p.rows[5].errors[0]));
  check('a sheet without a required column is refused',
    sp.parseTable('visa', [['Name'], ['A']]).ok === false);
  check('dates in three spellings', sp.sheetDate('15/01/2027') === '2027-01-15'
    && sp.sheetDate('15-Jan-2027') === '2027-01-15' && sp.sheetDate('2027-02-30') === null);
  check('a bare day number is no date; an Excel serial still is',
    sp.sheetDate('10') === null && sp.sheetDate('14') === null && sp.sheetDate('46402') === '2027-01-15');
  // The console hands a date cell over as Excel's day count: 15 Mar 1985 is
  // 31121. With one limit for every date, everybody born before 2000 was
  // refused.
  const born = (v) => sp.parseTable('visa', [['Name', 'Passport number', 'Visa type', 'Date of birth'],
    ['Test Traveller One', 'ZZ1000001', 'Umrah', v]]).rows[0];
  check('a birthday from an Excel date cell comes in, also before 2000',
    [['31121', '1985-03-15'], ['7306', '1920-01-01'], ['38000', '2004-01-14']]
      .every(([v, day]) => born(v).fields.dateOfBirth === day && born(v).errors.length === 0));
  check('"15/03/85" is a birthday in 1985, and a travel date in 2085',
    born('15/03/85').fields.dateOfBirth === '1985-03-15' && sp.sheetDate('15/03/85') === '2085-03-15');
  check('a day, a year or "010185" alone is no birthday',
    ['10', '31', '1985', '010185'].every((v) => /is not a date/.test(born(v).errors.join())));
  const bornRow = (dateOfBirth) => sp.cleanRow('visa', { name: 'Test Traveller One', passportNumber: 'ZZ1000001', visaType: 'Umrah', dateOfBirth });
  check('a bare year, a bare day and a count from before 1920 are refused in these words',
    ['1985', '15', '7305'].every((d) => bornRow(d).errors.join() === `Date of birth "${d}" is not a date.`));
  for (const s of ['visa', 'ticket', 'hotel', 'transport']) {
    const t = sp.template(s);
    check(`${s} template reads back through its own parser`,
      sp.parseTable(s, [t[0], t[1].map((v, i) => (i === 0 ? 'Zainab Bibi' : v))]).ok === true);
  }
  const hotel = sp.parseTable('hotel', [['Guest name', 'Hotel', 'City', 'Check-in', 'Check-out'],
    ['A', 'Swissotel', 'Makkah', '2027-01-10', '2027-01-05']]);
  check('check-out before check-in is an error', /before check-in/.test(hotel.rows[0].errors.join()));
}

console.log('\n2. import, allocate, post, pay');
{
  const db = memDb(); DB = db;
  const log = { info() {}, warn() {}, error() {} };
  let who = 'accounts.desk@example.test';
  const app = createApp(db, { log,
    auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const base = `http://127.0.0.1:${srv.address().port}`;
  const call = async (path, body) => {
    const headers = { Authorization: 'Bearer x' };
    const r = await fetch(`${base}${path}`, body === undefined ? { headers } : { method: 'POST',
      headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body) });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const staff = (email, department, perms) => db.doc(`staff/${email}`).set({ name: email, department,
    enabled: true, permsConfigured: true, perms: Object.fromEntries(perms.map((p) => [p, true])) });
  await staff('accounts.desk@example.test', 'accounts', ['accounts.view', 'accounts.post']);
  await staff('visa.desk@example.test', 'visas', ['bookings.view', 'bookings.update']);
  await staff('sales.desk@example.test', 'sales', ['bookings.view', 'bookings.update', 'accounts.post']);
  await staff('hr.desk@example.test', 'hr', ['users.view']);
  await db.doc('parties/AG1').set({ name: 'Al Noor Travels', type: 'agent', phone: '0300', enabled: true });
  await db.doc('parties/AG2').set({ name: 'Madina Tours', type: 'agent', enabled: true });

  who = 'hr.desk@example.test';
  check('a login without the permission is refused', (await call('/admin/posting/rows?service=visa')).status === 403);
  who = 'visa.desk@example.test';
  check('the visa desk cannot open tickets', (await call('/admin/posting/rows?service=ticket')).status === 403);

  const dry = await call('/admin/posting/import', { service: 'visa', source: 'group.xlsx', table: SHEET, dryRun: true });
  check('a dry run counts 3 valid, 3 failed and stores nothing',
    dry.body.count.valid === 3 && dry.body.count.invalid === 3 && docs('postingRows').length === 0, JSON.stringify(dry.body.count));
  const imp = await call('/admin/posting/import', { service: 'visa', source: 'group.xlsx', table: SHEET });
  check('the import stores every row', imp.status === 200 && imp.body.count.valid === 3);
  const again = await call('/admin/posting/import', { service: 'visa', source: 'group.xlsx', table: SHEET });
  check('the same sheet again adds nothing at all', again.body.count.valid === 0 && again.body.count.invalid === 0
    && again.body.count.duplicates === 6 && docs('postingRows').length === 6,
    JSON.stringify(again.body.count));

  let list = (await call('/admin/posting/rows?service=visa')).body;
  const by = (name) => list.rows.find((r) => r.fields.name === name && r.state === 'imported');
  check('the agent named in the sheet is allocated', by('Ali Raza').status.allocation === 'Allocated');
  check('a row without an agent is Not Allocated and Not Posted',
    by('Sara Raza').status.allocation === 'Not Allocated'
    && by('Sara Raza').status.posting === 'Not Posted to Agent Account');
  check('failed rows are kept with their reasons',
    list.rows.filter((r) => r.state === 'failed').length >= 3);
  check('the visa desk may import but not post', list.canImport === true && list.canPost === false);

  const alloc = await call('/admin/posting/allocate', { ids: [by('Sara Raza').id, by('Bilal Khan').id], agentId: 'AG1' });
  check('two rows allocated together', alloc.body.done === 2);
  check('the visa desk is refused the posting',
    (await call('/admin/posting/post', { ids: [by('Ali Raza').id] })).status === 403);
  who = 'sales.desk@example.test';
  check('accounts.post outside the Accounts department is refused too',
    (await call('/admin/posting/post', { ids: [by('Ali Raza').id] })).status === 403);

  who = 'accounts.desk@example.test';
  list = (await call('/admin/posting/rows?service=visa')).body;
  const ids = ['Ali Raza', 'Sara Raza', 'Bilal Khan'].map((n) => by(n).id);
  const blocked = await call('/admin/posting/post', { ids: [by('Bilal Khan').id] });
  check('a row without an amount stops the posting, in words',
    blocked.status === 200 && blocked.body.postings.length === 0 && blocked.body.blocked.length === 1
    && /Rate required/.test(blocked.body.blocked[0].reason) && blocked.body.blocked[0].name === 'Bilal Khan', JSON.stringify(blocked.body));
  check('and nothing was posted', docs('finTxns').length === 0);
  const fix = await call('/admin/posting/update', { id: by('Bilal Khan').id, fields: { salePkr: '40000' } });
  check('the amount is corrected inline', fix.status === 200 && fix.body.errors.length === 0);

  const [a, b] = await Promise.all([call('/admin/posting/post', { ids }), call('/admin/posting/post', { ids })]);
  const made = [...a.body.postings, ...b.body.postings];
  check('pressed twice at once: ONE posting', made.length === 1 && a.body.already + b.body.already === 3,
    JSON.stringify([a.body, b.body]));
  const p = made[0];
  check('one invoice for the agent with three lines', p.rows === 3 && p.totalPkr === 130000 && /^MF-INV-\d{8}-\d{4}$/.test(p.invoice));
  const inv = doc(`invoices/${p.invoice}`);
  check('the invoice is a B2B invoice of the visa department with traveller details',
    inv.partyType === 'b2b' && inv.customerName === 'Al Noor Travels' && inv.dept === 'visas'
    && inv.items.length === 3 && inv.items[0].details.some((d) => d.l === 'Passport number'));
  const txns = docs('finTxns');
  check('one sale voucher: receivable up, visa sales up, on the agent',
    txns.length === 1 && txns[0].voucher === 'sale' && txns[0].debitAccountId === 'ar'
    && txns[0].creditAccountId === 'sales_visas' && txns[0].partyId === 'AG1'
    && txns[0].amountPkr === 130000 && txns[0].refNo === p.invoice);
  const stmt = st.buildStatement({ name: 'Al Noor Travels', openingPkr: 0 }, txns, { today: '2026-12-12' });
  check('the agent statement closes at what was posted', JSON.stringify(stmt).includes('130000'));

  list = (await call('/admin/posting/rows?service=visa')).body;
  check('the rows now read Posted to Agent Account, Payment Pending, with the reference',
    ids.every((id) => { const r = list.rows.find((x) => x.id === id);
      return r.status.posting === 'Posted to Agent Account' && r.status.payment === 'Payment Pending'
        && r.posting.invoice === p.invoice && /^MF-PST-/.test(r.posting.ref) && r.posting.by; }));
  check('no posted row is left ready for posting',
    list.rows.filter((r) => r.state === 'imported' && !r.posting).length === 0);
  check('a posted row cannot be edited or re-allocated',
    (await call('/admin/posting/update', { id: ids[0], fields: { salePkr: '1' } })).status === 400
    && (await call('/admin/posting/allocate', { ids: [ids[0]], agentId: 'AG2' })).body.done === 0);
  const third = await call('/admin/posting/post', { ids });
  check('posting again later posts nothing', third.body.postings.length === 0 && third.body.already === 3
    && docs('finTxns').length === 1 && docs('invoices').length === 1);

  {
    // a second, wrong posting on another agent, then reversed
    who = 'visa.desk@example.test';
    await call('/admin/posting/import', { service: 'visa', source: 'wrong.csv', table: [HEAD,
      ['Zara Wrong', 'ZZ1234567', 'Pakistani', '2031-05-01', 'Saudi Arabia', 'Umrah', 'Madina Tours', '50000']] });
    who = 'accounts.desk@example.test';
    let l2 = (await call('/admin/posting/rows?service=visa')).body;
    const z = l2.rows.find((r) => r.fields.name === 'Zara Wrong');
    const wrong = (await call('/admin/posting/post', { ids: [z.id] })).body.postings[0];
    check('reversal needs a reason', (await call('/admin/posting/reverse', { invoice: wrong.invoice, reason: '' })).status === 400);
    who = 'visa.desk@example.test';
    check('a desk cannot reverse', (await call('/admin/posting/reverse', { invoice: wrong.invoice, reason: 'wrong agent' })).status === 403);
    who = 'accounts.desk@example.test';
    await db.doc('paymentSubmissions/PS-W').set({ invoice: wrong.invoice, amountPkr: 1, status: 'pending' });
    check('refused while a payment waits to be verified',
      (await call('/admin/posting/reverse', { invoice: wrong.invoice, reason: 'wrong agent' })).status === 400);
    await db.doc('paymentSubmissions/PS-W').update({ status: 'rejected' });
    const rev = await call('/admin/posting/reverse', { invoice: wrong.invoice, reason: 'wrong agent' });
    check('one press reverses it', rev.status === 200 && rev.body.rows === 1 && rev.body.totalPkr === 50000, JSON.stringify(rev.body));
    check('the invoice is cancelled and its sale voucher voided, with the reason',
      doc(`invoices/${wrong.invoice}`).status === 'cancelled'
      && doc(`finTxns/sale_${wrong.invoice}`).voided === true
      && /wrong agent/.test(doc(`finTxns/sale_${wrong.invoice}`).voidReason));
    l2 = (await call('/admin/posting/rows?service=visa')).body;
    const back = l2.rows.find((r) => r.id === z.id);
    check('the row is back to Allocated and Not Posted, with the reversal in its history',
      back.status.posting === 'Not Posted to Agent Account' && back.status.allocation === 'Allocated'
      && back.reversals.length === 1 && back.reversals[0].reason === 'wrong agent' && back.block === '');
    check('the reversal is in the history list', l2.reversals.length === 1 && l2.reversals[0].invoice === wrong.invoice
      && l2.reversals[0].by === 'accounts.desk@example.test');
    check('reversing again finds nothing', (await call('/admin/posting/reverse', { invoice: wrong.invoice, reason: 'again' })).status === 404);
    await call('/admin/posting/allocate', { ids: [z.id], reject: true });
  }

  await db.doc('paymentSubmissions/PS-1').set({ invoice: p.invoice, amountPkr: 50000, status: 'pending' });
  list = (await call('/admin/posting/rows?service=visa')).body;
  check('a submitted payment reads Payment Submitted, not paid',
    list.rows.find((x) => x.id === ids[0]).status.payment === 'Payment Submitted');
  await db.doc('paymentSubmissions/PS-1').update({ status: 'verified' });
  await db.doc(`invoices/${p.invoice}`).update({ paidPkr: 50000, status: 'partial' });
  list = (await call('/admin/posting/rows?service=visa')).body;
  check('a posting with money received cannot be reversed',
    (await call('/admin/posting/reverse', { invoice: p.invoice, reason: 'too late' })).status === 400
    && doc(`invoices/${p.invoice}`).status === 'partial');
  check('after Accounts verifies part: Partially Paid',
    list.rows.find((x) => x.id === ids[0]).status.payment === 'Partially Paid');
  await db.doc(`invoices/${p.invoice}`).update({ paidPkr: 130000, status: 'paid' });
  list = (await call('/admin/posting/rows?service=visa')).body;
  check('after the rest: Fully Paid', list.rows.find((x) => x.id === ids[0]).status.payment === 'Fully Paid');
  check('the import is in the history with its counts',
    list.batches.length === 3 && list.batches.some((x) => x.valid === 3 && x.invalid === 3)
    && list.batches.some((x) => x.duplicates === 6));
  const failed = list.rows.find((r) => r.state === 'failed');
  const rej = await call('/admin/posting/allocate', { ids: [failed.id], reject: true });
  check('a failed row can be set aside as Rejected, not deleted',
    rej.body.done === 1 && doc(`postingRows/${failed.id}`).state === 'rejected');
  {
    who = 'visa.desk@example.test';
    check('a desk that cannot post cannot add a service type',
      (await call('/admin/entry-types', { visaType: 'Medical visa' })).status === 403);
    who = 'accounts.desk@example.test';
    let r = await call('/admin/entry-types', { visaType: 'Medical visa' });
    check('a new visa type is added once', r.status === 200 && r.body.visaTypes.length === 1
      && (await call('/admin/entry-types', { visaType: 'medical VISA' })).body.visaTypes.length === 1);
    r = await call('/admin/entry-types', { type: { label: 'Travel insurance', dept: 'nonsense',
      fields: [{ label: 'Policy number' }, { label: 'Start date', type: 'date' }, { label: '' }] } });
    check('a new service type keeps its fields, with keys and safe values',
      r.status === 200 && r.body.types.length === 1 && r.body.types[0].dept === ''
      && r.body.types[0].fields.length === 2 && r.body.types[0].fields[1].type === 'date'
      && r.body.types[0].fields[0].key === 'f1' && r.body.visaTypes.length === 1);
    check('the same name twice, or no fields, is refused in words',
      (await call('/admin/entry-types', { type: { label: 'travel INSURANCE', fields: [{ label: 'x' }] } })).status === 400
      && (await call('/admin/entry-types', { type: { label: 'Empty', fields: [] } })).status === 400);
  }
  srv.close();
}

{
  // The two services the import lacked: Umrah & Hajj packages and tours.
  const u = sp.parseTable('umrah', [
    ['Pilgrim name', 'Passport no', 'Package', 'Departure', 'Agent', 'Sale'],
    ['Ali Raza', 'ab1234567', 'Economy Umrah 15 days', '2027-01-15', 'Al Noor Travels', '245,000'],
    ['No Package', 'CD7654321', '', '2027-01-15', 'Al Noor Travels', '1'],
  ]);
  const good = (u.rows || []).filter((r) => !(r.errors || []).length);
  check('an Umrah sheet is read: one good pilgrim, one refused for no package',
    good.length === 1 && (u.rows || []).length === 2, JSON.stringify(u).slice(0, 300));
  const t = sp.parseTable('tour', [sp.template('tour')[0],
    ['Sana Rauf', 'ZZ0000001', 'Turkey', '2027-02-01', '2027-02-08', '2', 'Al Noor Travels']]);
  check('a tour row under the template headings reads with no error',
    (t.rows || []).length === 1 && !((t.rows[0].errors || []).length) && t.rows[0].fields.destination === 'Turkey'
      && t.rows[0].fields.passengers === 2 && t.rows[0].fields.agent === 'Al Noor Travels', JSON.stringify(t).slice(0, 300));
  check('both post to their own sales account',
    sp.SERVICES.umrah.dept === 'umrah' && sp.SERVICES.tour.dept === 'tours');
}

console.log('\nvisa files carry what tracking needs');
// The travel date joined the reminders with the visa travelling dates
// (owner, 21 Dec, 7af12b1c): a visa without one is reminded, never held.
check('a visa row without nationality, passport expiry, country, gender and travel date is reminded of them',
  sp.missingOf('visa', { name: 'A', passportNumber: 'AB1', visaType: 'Umrah' }).join()
    === 'Nationality,Passport expiry,Visa country,Gender,Travel date',
  sp.missingOf('visa', { name: 'A', passportNumber: 'AB1', visaType: 'Umrah' }).join());
check('a visa that carries its travel date is not reminded of it',
  sp.missingOf('visa', { name: 'A', passportNumber: 'AB1', visaType: 'Umrah', travelDate: '2027-01-15' }).join()
    === 'Nationality,Passport expiry,Visa country,Gender',
  sp.missingOf('visa', { name: 'A', passportNumber: 'AB1', visaType: 'Umrah', travelDate: '2027-01-15' }).join());

console.log('\ngender in the visa import (owner format, 19 Dec)');
{
  const g = (v) => sp.parseTable('visa', [['Passenger name', 'Passport number', 'Visa type', 'Gender'], ['Ali', 'AB7654321', 'Umrah', v]]).rows[0];
  check('M, male, F, FEMALE, "f.", Mr, Mrs and Urdu words are read as Male or Female',
    ['M', 'male', 'F', 'FEMALE', 'f.', 'Mr', 'Mrs', 'مرد', 'خاتون', 'ذكر', 'أنثى'].map((v) => g(v).fields.gender).join()
      === 'Male,Male,Female,Female,Female,Male,Female,Male,Female,Male,Female');
  check('"-", "N/A" or anything else is left blank: never an error, never a Failed row (details do not hold a row back)',
    ['-', 'N/A', 'X'].every((v) => !g(v).errors.length && g(v).fields.gender === '' && sp.missingOf('visa', g(v).fields).includes('Gender')));
  check('headings "Gender (M/F)", "Sex", "M/F" are read',
    ['Gender (M/F)', 'Sex', 'M/F'].every((h) => sp.parseTable('visa', [['Passenger name', 'Passport number', 'Visa type', h], ['Ali', 'AB7654321', 'Umrah', 'F']]).rows[0].fields.gender === 'Female'));
  check('a blank gender is no error, only a reminder',
    !g('').errors.length && g('').fields.gender === '' && sp.missingOf('visa', g('').fields).includes('Gender'));
  const old = sp.parseTable('visa', [['Passenger name', 'Passport number', 'Visa type'], ['Ali', 'AB7654321', 'Umrah']]);
  check('a sheet with no Gender column still imports', old.ok && old.rows.length === 1 && !old.rows[0].errors.length);
  const t = sp.template('visa');
  const keep = sp.parseTable('visa', [t[0], t[1], ['Sara Khan', 'CD7654321', 'Visit', 'F']]);
  check('the example row left in the sheet is not imported; the real row is',
    keep.ok && keep.rows.length === 1 && keep.rows[0].fields.name === 'Sara Khan' && keep.rows[0].fields.gender === 'Female');
  const real = sp.parseTable('transport', [sp.template('transport')[0], ['Muhammad Ali', '2027-01-15', '14:30', 'Jeddah Airport', 'Makkah hotel', 'Bus', '4', '']]);
  check('a real Muhammad Ali on the same transfer as the example is imported (the example is marked "(example)")', real.ok && real.rows.length === 1 && !real.rows[0].errors.length);
  const tk = sp.template('ticket');
  check('the example is still skipped when Excel rewrote its ticket number as 1.57235E+12',
    /only has the template's example row/.test(sp.parseTable('ticket', [tk[0], [tk[1][0], tk[1][1], tk[1][2], '1.57235E+12', tk[1][4]]]).error || ''));
  const old8 = sp.parseTable('visa', [['Passenger name', 'Passport number', 'Nationality', 'Passport expiry', 'Visa type', 'Visa country', 'Travel date', 'Return date'],
    ['', 'AB1234567', '', '2027-01-15', '', '', '46402', '46402'], ['Ali', 'AB7654321', 'Pakistani', '2031-01-01', 'Umrah', 'Saudi Arabia', '', '']]);
  check('the half-empty example row of the old 8-column template is skipped too', old8.ok && old8.rows.length === 1 && old8.rows[0].fields.name === 'Ali');
  const noName = sp.parseTable('visa', [t[0], ['', 'CD1112223', 'Umrah', 'M']]);
  check('a real row with no name still comes back as Failed, in words', noName.rows.length === 1 && /Passenger name is missing/.test(noName.rows[0].errors.join()));
  const item = sp.invoiceItem('visa', { fields: { name: 'Ali', passportNumber: 'AB7654321', visaType: 'Umrah', gender: 'Male', salePkr: 45000 } });
  check('gender stays off the invoice line, which reads as before',
    !item.details.some((d) => d.l === 'Gender') && item.details.map((d) => d.l).join() === 'Passenger name,Passport number,Visa type');
  check('the template column, the header the console reads, is "Gender"',
    sp.SERVICES.visa.fields.find((f) => f.key === 'gender').aliases.includes('gender'));
}

console.log('\ninvoice moved to another agent');
{
  // The route knows keep, amount, unpost and manual: any other word would
  // take the row back to Unposted and void its vendor bill.
  const row = { id: 'r1', row: { service: 'visa', agentId: 'ag1', agentName: 'Sample Agency One',
    fields: { name: 'Test Traveller One', passportNumber: 'ZZ1000001', salePkr: 45000 },
    posting: { invoice: 'MF-INV-1', amountPkr: 45000 } } };
  const inv = (agentId, unitPkr) => ({ agentId, agencyName: 'Sample Agency Two', status: 'unpaid',
    items: [{ title: 'Umrah visa — Test Traveller One', rowId: 'row:r1', qty: 1, unitPkr }] });
  const [moved] = sp.syncDecisions([row], inv('ag2', 45000));
  check('the row stays posted and the decision names the new account',
    moved.action === 'keep' && moved.account && moved.account.id === 'ag2' && moved.account.name === 'Sample Agency Two',
    JSON.stringify(moved));
  const [both] = sp.syncDecisions([row], inv('ag2', 47000));
  check('a new amount is still synced when the agent moved too',
    both.action === 'amount' && both.amountPkr === 47000 && both.account.id === 'ag2', JSON.stringify(both));
  const [same] = sp.syncDecisions([row], inv('ag1', 45000));
  check('nothing is said when the agent is the same', same.action === 'keep' && !('account' in same));
}

console.log(`\n# tests ${pass + fail}\n# pass ${pass}\n# fail ${fail}`);
process.exit(fail ? 1 : 0);
