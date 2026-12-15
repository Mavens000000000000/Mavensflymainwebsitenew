/**
 * Traveller lists under an account: the upload checks and the routes.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/travellerlists.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const tl = require('../../functions/traveller-lists.js');
const { createApp } = require('../../server/app.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

console.log('\n1. an upload is checked before anything is stored');
{
  const ok = tl.validateImport({ accountId: 'cash', source: 'group.xlsx', rows: [
    { name: ' Ali Raza ', passportNumber: 'ab1234567', passportExpiry: '2031-04-18' },
    { name: 'Sara Raza' }] });
  check('a clean upload passes', ok.ok === true && ok.value.rows.length === 2);
  check('names are trimmed and passports upper-cased',
    ok.value.rows[0].name === 'Ali Raza' && ok.value.rows[0].passportNumber === 'AB1234567');
  for (const [name, body] of [
    ['no account', { rows: [{ name: 'A' }] }],
    ['no rows', { accountId: 'cash', rows: [] }],
    ['a row without a name', { accountId: 'cash', rows: [{ name: 'A' }, { name: ' ' }] }],
    ['a date that is not a date', { accountId: 'cash', rows: [{ name: 'A', passportExpiry: '2031-02-30' }] }],
    ['a date written day first', { accountId: 'cash', rows: [{ name: 'A', dateOfBirth: '18/04/1984' }] }],
    ['more than 500 rows', { accountId: 'cash', rows: Array(501).fill({ name: 'A' }) }],
  ]) {
    const r = tl.validateImport(body);
    check(`${name} is refused in plain words`, r.ok === false && /[A-Z].*\.$/.test(r.error), r.error);
  }
  check('the same passport is the same traveller, whatever the name',
    tl.travellerKey({ name: 'Ali', passportNumber: 'ab 123' }) === tl.travellerKey({ name: 'ALI RAZA', passportNumber: 'AB123' }));
  check('without a passport the name decides',
    tl.travellerKey({ name: 'Ali  Raza' }) === tl.travellerKey({ name: 'ali raza' })
    && tl.travellerKey({ name: 'Ali Raza' }) !== tl.travellerKey({ name: 'Sara Raza' }));
  check('the same traveller under two accounts is two records',
    tl.travellerId('cash', 'p:AB1') !== tl.travellerId('P1', 'p:AB1'));
  check('a posting needs travellers and a booking',
    tl.validatePost({ ids: [], booking: 'B' }).ok === false
    && tl.validatePost({ ids: ['x'], booking: '' }).ok === false
    && tl.validatePost({ ids: ['x', 'x'], booking: 'B' }).value.ids.length === 1);
}

console.log('\n2. the routes');
{
  const db = memDb();
  const log = { info() {}, warn() {}, error() {} };
  let who = 'ops.editor@example.test';
  const app = createApp(db, { log,
    auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const base = `http://127.0.0.1:${srv.address().port}`;
  const call = async (path, body, headers = { Authorization: 'Bearer x' }) => {
    const r = await fetch(`${base}${path}`, body === undefined ? { headers } : { method: 'POST',
      headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body) });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  await db.doc('staff/ops.editor@example.test').set({ name: 'Omar Farooq', department: 'sales',
    enabled: true, permsConfigured: true, perms: { 'bookings.view': true, 'bookings.update': true } });
  await db.doc('staff/ops.viewer@example.test').set({ name: 'Hina Shah', department: 'sales',
    enabled: true, permsConfigured: true, perms: { 'bookings.view': true } });
  await db.doc('staff/hr.only@example.test').set({ name: 'Zara Malik', department: 'hr',
    enabled: true, permsConfigured: true, perms: { 'staff.view': true } });
  await db.doc('parties/AG1').set({ name: 'Al Noor Travels', type: 'agent', enabled: true });
  await db.doc('parties/CU1').set({ name: 'Bilal Hussain', type: 'customer' });
  await db.doc('parties/VE1').set({ name: 'Saudia', type: 'vendor' });
  await db.doc('parties/AG2').set({ name: 'Closed Agency', type: 'agent', enabled: false });
  await db.doc('confirmedBookings/MF-BKG-1').set({ number: 'MF-BKG-1', invoiceNumber: 'MF-INV-7', dept: 'sales' });
  await db.doc('confirmedBookings/MF-BKG-2').set({ number: 'MF-BKG-2', createdBy: 'ops.editor@example.test' });
  await db.doc('confirmedBookings/MF-BKG-9').set({ number: 'MF-BKG-9', dept: 'visas' });

  let r = await call('/admin/traveller-accounts', undefined, {});
  check('no sign-in: 401', r.status === 401);
  who = 'hr.only@example.test';
  r = await call('/admin/traveller-accounts');
  check('a login without bookings.view: 403', r.status === 403);
  r = await call('/admin/travellers?account=cash');
  check('and it cannot read a list', r.status === 403);

  who = 'ops.viewer@example.test';
  r = await call('/admin/traveller-accounts');
  check('Cash sale first, then customers and agents by name; vendors and closed accounts left out',
    r.status === 200 && JSON.stringify(r.body.accounts.map((a) => [a.id, a.type]))
      === JSON.stringify([['cash', 'cash'], ['AG1', 'agent'], ['CU1', 'customer']]),
    JSON.stringify(r.body.accounts));
  check('only id, name, code and type leave the server',
    r.body.accounts.every((a) => ['id,name,type', 'code,id,name,type'].includes(Object.keys(a).sort().join())));
  const rows = [
    { name: 'Ali Raza', passportNumber: 'AB1234567', passportExpiry: '2031-04-18', nationality: 'Pakistani' },
    { name: 'Sara Raza', passportNumber: 'CD7654321' },
    { name: 'Omar Raza' }];
  r = await call('/admin/travellers/import', { accountId: 'AG1', source: 'group.xlsx', rows });
  check('a view-only login cannot upload', r.status === 403);

  who = 'ops.editor@example.test';
  r = await call('/admin/travellers/import', { accountId: 'VE1', source: 'x.csv', rows });
  check('a vendor is not an account for travellers', r.status === 400 && /Unknown account/.test(r.body.error));
  r = await call('/admin/travellers/import', { accountId: 'AG1', source: 'group.xlsx', rows });
  check('an upload adds every row', r.status === 200 && r.body.added === 3 && r.body.skipped === 0, JSON.stringify(r.body));
  r = await call('/admin/travellers/import', { accountId: 'AG1', source: 'again.csv',
    rows: [{ name: 'ALI RAZA', passportNumber: 'ab1234567' }, { name: 'omar raza' }, { name: 'Hamza Raza' }] });
  check('the same file again adds only who is new', r.status === 200 && r.body.added === 1 && r.body.skipped === 2, JSON.stringify(r.body));
  r = await call('/admin/travellers/import', { accountId: 'cash', source: 'walkin.csv', rows: [{ name: 'Ali Raza', passportNumber: 'AB1234567' }] });
  check('the same person under Cash sale is a separate record', r.status === 200 && r.body.added === 1);

  r = await call('/admin/travellers?account=AG1');
  const list = r.body.travellers || [];
  check('the list comes back by name, with the account', r.status === 200 && r.body.account.name === 'Al Noor Travels'
    && list.map((t) => t.name).join() === 'Ali Raza,Hamza Raza,Omar Raza,Sara Raza', list.map((t) => t.name).join());
  check('a new traveller is not posted', list.every((t) => t.posted.length === 0));
  check('who uploaded stays on the server', list.every((t) => !('addedBy' in t)));
  r = await call('/admin/travellers?account=nope');
  check('an unknown account: 400', r.status === 400);

  const ali = list.find((t) => t.name === 'Ali Raza');
  const sara = list.find((t) => t.name === 'Sara Raza');
  const omar = list.find((t) => t.name === 'Omar Raza');
  r = await call('/admin/travellers/post', { ids: [ali.id, sara.id], booking: 'MF-BKG-404' });
  check('a booking that is not there: 400, nothing tagged', r.status === 400);
  r = await call('/admin/travellers/post', { ids: [ali.id], booking: 'MF-BKG-9', service: 'Visa' });
  check('another department\'s booking is "not there" too', r.status === 400 && /no longer exists/.test(r.body.error || ''), JSON.stringify(r.body));
  r = await call('/admin/travellers/post', { ids: [ali.id, sara.id, 'missing'], booking: 'MF-BKG-1', componentId: 'c1', service: 'Air ticket' });
  check('posting tags the travellers and answers with the invoice', r.status === 200 && r.body.posted === 2 && r.body.invoice === 'MF-INV-7', JSON.stringify(r.body));
  r = await call('/admin/travellers/post', { ids: [ali.id], booking: 'MF-BKG-1', componentId: 'c1', service: 'Air ticket' });
  r = await call('/admin/travellers/post', { ids: [ali.id], booking: 'MF-BKG-1', componentId: 'c2', service: 'Hotel' });
  r = await call('/admin/travellers/post', { ids: [ali.id], booking: 'MF-BKG-2', service: 'Traveller list' });
  check('a booking without an invoice says so with an empty number', r.status === 200 && r.body.invoice === '');
  r = await call('/admin/travellers?account=AG1');
  const after = r.body.travellers;
  const aliAfter = after.find((t) => t.id === ali.id);
  check('the same service twice is one tag; each service and booking has its own',
    aliAfter.posted.map((p) => `${p.booking}/${p.componentId}/${p.service}/${p.invoice}`).join(' ')
      === 'MF-BKG-1/c1/Air ticket/MF-INV-7 MF-BKG-1/c2/Hotel/MF-INV-7 MF-BKG-2//Traveller list/',
    JSON.stringify(aliAfter.posted));
  check('the tag names who posted it', aliAfter.posted[0].by === 'ops.editor@example.test' && !!aliAfter.posted[0].at);
  check('an unticked traveller stays not posted', after.find((t) => t.id === omar.id).posted.length === 0);

  who = 'ops.viewer@example.test';
  r = await call('/admin/travellers/post', { ids: [omar.id], booking: 'MF-BKG-1' });
  check('a view-only login cannot post', r.status === 403);
  r = await call('/admin/travellers/remove', { ids: [omar.id] });
  check('or remove', r.status === 403);
  who = 'ops.editor@example.test';
  r = await call('/admin/travellers/remove', { ids: [omar.id, ali.id] });
  check('removing takes off the unposted and keeps the posted', r.status === 200 && r.body.removed === 1 && r.body.kept === 1, JSON.stringify(r.body));
  r = await call('/admin/travellers?account=AG1');
  check('the list shows it', r.body.travellers.map((t) => t.name).join() === 'Ali Raza,Hamza Raza,Sara Raza');

  // Department wall: a traveller list belongs to the department that added it.
  const PERM = { 'bookings.view': true, 'bookings.update': true };
  await db.doc('staff/visa.desk@example.test').set({ name: 'Hina Visa', department: 'visas', enabled: true, permsConfigured: true, perms: PERM });
  await db.doc('staff/sales.two@example.test').set({ name: 'Bilal Sales', department: 'sales', enabled: true, permsConfigured: true, perms: PERM });
  await db.doc('staff/acc.desk@example.test').set({ name: 'Asad', department: 'accounts', enabled: true, permsConfigured: true, perms: PERM });
  await db.doc('staff/hotel.desk@example.test').set({ name: 'Hamid', department: 'hotels', enabled: true, permsConfigured: true, perms: PERM });
  const names = async () => (await call('/admin/travellers?account=AG1')).body.travellers.map((t) => t.name).join();
  who = 'sales.two@example.test';
  check('a colleague in the same department reads the list', await names() === 'Ali Raza,Hamza Raza,Sara Raza');
  who = 'visa.desk@example.test';
  check('another department reads none of it', await names() === '');
  r = await call('/admin/travellers/post', { ids: [sara.id], booking: 'MF-BKG-9', service: 'Visa' });
  check('and cannot post a traveller it cannot see', r.status === 200 && r.body.posted === 0, JSON.stringify(r.body));
  r = await call('/admin/travellers/remove', { ids: [sara.id] });
  check('or remove one', r.status === 200 && r.body.removed === 0 && !!(await db.doc(`accountTravellers/${sara.id}`).get()).data());
  r = await call('/admin/travellers/import', { accountId: 'AG1', source: 'visa.csv', rows: [{ name: 'Hamza Raza' }, { name: 'Noor Fatima', passportNumber: 'NF1234567' }] });
  check('its own upload adds its travellers; one another department has is shared, not doubled',
    r.status === 200 && r.body.added === 2 && await names() === 'Hamza Raza,Noor Fatima', JSON.stringify(r.body));
  const hamza = (await call('/admin/travellers?account=AG1')).body.travellers.find((t) => t.name === 'Hamza Raza');
  r = await call('/admin/travellers/import', { accountId: 'AG1', source: 'visa.csv', rows: [{ name: 'Hamza Raza' }] });
  check('the same upload again adds nothing', r.body.added === 0 && r.body.skipped === 1);
  who = 'sales.two@example.test';
  check('the first department still has its three, and not the other\'s new one', await names() === 'Ali Raza,Hamza Raza,Sara Raza');
  r = await call('/admin/travellers/remove', { ids: [hamza.id] });
  check('removing a shared traveller takes it off this department\'s list only', r.body.removed === 1 && await names() === 'Ali Raza,Sara Raza');
  who = 'visa.desk@example.test';
  check('the other department keeps it', await names() === 'Hamza Raza,Noor Fatima');
  who = 'acc.desk@example.test';
  check('Accounts reads every department\'s', await names() === 'Ali Raza,Hamza Raza,Noor Fatima,Sara Raza');
  who = 'hotel.desk@example.test';
  check('and so does the hotel desk, which serves every department\'s travellers', await names() === 'Ali Raza,Hamza Raza,Noor Fatima,Sara Raza');
  who = 'm.mukhtar.ali445@gmail.com';
  check('and the CEO', await names() === 'Ali Raza,Hamza Raza,Noor Fatima,Sara Raza');
  await db.doc('accountTravellers/legacy1').set({ name: 'Old Record', accountId: 'AG1', addedBy: 'Visa.Desk@example.test', posted: [] });
  who = 'visa.desk@example.test';
  check('a traveller saved before departments were kept belongs to the department of who added it', (await names()).includes('Old Record'));
  who = 'sales.two@example.test';
  check('and to no other', !(await names()).includes('Old Record'));
  who = 'ops.editor@example.test';

  const big = { accountId: 'cash', source: 'big.csv', rows: Array.from({ length: 500 }, (_, i) => ({
    name: `Traveller Number ${i}`, passportNumber: `PK${100000 + i}`, passportExpiry: '2031-04-18', nationality: 'Pakistani' })) };
  r = await call('/admin/travellers/import', big);
  check('a 500-row file is accepted (larger than the 64 KB default body)', r.status === 200 && r.body.added === 500, `${r.status} ${JSON.stringify(r.body)}`);
  srv.close();
}

console.log(`\ntravellerlists: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
