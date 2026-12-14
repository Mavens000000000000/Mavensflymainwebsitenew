/**
 * The service catalogue: content checks, the approval steps and who may
 * take each of them through the routes.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/catalogue.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const sc = require('../../functions/service-catalogue.js');
const { createApp } = require('../../server/app.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

const hotel = { category: 'makkahHotels', name: 'Swissotel Makkah', destination: 'Makkah',
  rates: [{ label: 'Double room', amount: 650, currency: 'sar', unit: 'per night' },
    { label: 'Triple room', amount: '780', currency: 'SAR', unit: 'per night' }],
  validFrom: '2026-12-01', validTo: '2027-01-31', inclusions: 'Breakfast\n\nWi-Fi ',
  terms: 'Non refundable.', instructions: 'Minimum 3 nights.' };

console.log('\n1. content is checked before anything is stored');
{
  const ok = sc.validateContent(hotel);
  check('a clean service passes', ok.ok === true);
  check('currency is upper-cased and amounts are numbers',
    ok.content.rates[0].currency === 'SAR' && ok.content.rates[1].amount === 780);
  check('blank lines are dropped from the lists', ok.content.inclusions.join('|') === 'Breakfast|Wi-Fi');
  for (const [name, body] of [
    ['no category', { ...hotel, category: 'nonsense' }],
    ['no name', { ...hotel, name: ' ' }],
    ['a date that is not a date', { ...hotel, validTo: '2027-02-30' }],
    ['valid to before valid from', { ...hotel, validTo: '2026-11-01' }],
    ['a rate without an amount', { ...hotel, rates: [{ label: 'Double', amount: 'abc' }] }],
    ['a rate without a label', { ...hotel, rates: [{ label: '', amount: 5 }] }],
    ['an unknown currency', { ...hotel, rates: [{ label: 'Double', amount: 5, currency: 'XYZ' }] }],
  ]) {
    const r = sc.validateContent(body);
    check(`${name} is refused in plain words`, r.ok === false && /[A-Z].*\.$/.test(r.error), r.error);
  }
  const pdf = `data:application/pdf;base64,${Buffer.from('%PDF-1.4 test').toString('base64')}`;
  check('a PDF is accepted', sc.validateFile({ fileName: 'rates.pdf', dataUri: pdf }).ok === true);
  check('a program is refused', sc.validateFile({ fileName: 'x.exe',
    dataUri: 'data:application/x-msdownload;base64,AAAA' }).ok === false);
  check('a file over 700 KB is refused', sc.validateFile({ fileName: 'big.pdf',
    dataUri: `data:application/pdf;base64,${'A'.repeat(1000 * 1024)}` }).ok === false);
  check('an expired rate is not current', sc.saleState({ validTo: '2026-12-01' }, '2026-12-11') === 'expired');
  check('a rate that has not started is upcoming', sc.saleState({ validFrom: '2027-01-01' }, '2026-12-11') === 'upcoming');
  check('an open rate is current', sc.saleState({}, '2026-12-11') === 'current');
}

console.log('\n2. the steps, and who may take them');
{
  const db = memDb();
  const log = { info() {}, warn() {}, error() {} };
  let who = '';
  const app = createApp(db, { log,
    auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const base = `http://127.0.0.1:${srv.address().port}`;
  const call = async (as, path, body) => {
    who = as;
    const headers = { Authorization: 'Bearer x' };
    const r = await fetch(`${base}${path}`, body === undefined ? { headers } : { method: 'POST',
      headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body) });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const SALES = 'sana@example.test', OPS = 'omar@example.test', MGR = 'imran@example.test',
    ACC = 'nida@example.test', HR = 'zara@example.test', OLD = 'legacy@example.test';
  await db.doc(`staff/${SALES}`).set({ name: 'Sana Khalid', department: 'sales', enabled: true, permsConfigured: true, perms: {} });
  await db.doc(`staff/${OPS}`).set({ name: 'Omar Farooq', department: 'operations', enabled: true, permsConfigured: true, perms: {} });
  await db.doc(`staff/${MGR}`).set({ name: 'Imran Manager', department: 'sales', role: 'systemAdmin', enabled: true });
  await db.doc(`staff/${ACC}`).set({ name: 'Nida Akram', department: 'accounts', enabled: true, permsConfigured: true,
    perms: { 'accounts.view': true, 'rates.view': true, 'rates.add': true, 'rates.submit': true } });
  const WEB = 'wajiha@example.test';
  await db.doc(`staff/${WEB}`).set({ name: 'Omar Farooq', department: 'digitalMarketing', enabled: true, permsConfigured: true, perms: {} });
  await db.doc(`staff/${HR}`).set({ name: 'Zara Malik', department: 'hr', enabled: true, permsConfigured: true, perms: {} });
  await db.doc(`staff/${OLD}`).set({ name: 'Old Login', department: 'sales', enabled: true });

  let r = await call(HR, '/admin/catalogue');
  check('a login with no rates permission is refused', r.status === 403);
  r = await call(SALES, '/admin/catalogue/save', hotel);
  check('Sales cannot add a rate', r.status === 403);
  r = await call(OPS, '/admin/catalogue/save', hotel);
  check('Operations cannot add a rate', r.status === 403);
  r = await call(WEB, '/admin/catalogue/save', hotel);
  check('the Website department adds a rate as a draft', r.status === 200 && !!r.body.id, JSON.stringify(r.body));
  const id = r.body.id;
  r = await call(WEB, '/admin/catalogue/save', hotel);
  check('the same name in the same category is refused', r.status === 400 && /already/.test(r.body.error));
  r = await call(SALES, '/admin/catalogue');
  check('Sales does not see a draft', r.status === 200 && r.body.items.length === 0 && r.body.desk.length === 0);
  check('Sales is told it can only view', r.body.can['rates.view'] === true && r.body.can['rates.add'] === false);
  r = await call(OLD, '/admin/catalogue');
  check('a never-configured login gets its department default, not everything',
    r.status === 200 && r.body.can['rates.view'] === true && r.body.can['rates.publish'] === false);

  const pdf = `data:application/pdf;base64,${Buffer.from('%PDF-1.4 swissotel').toString('base64')}`;
  r = await call(SALES, '/admin/catalogue/file', { id, fileName: 'x.pdf', dataUri: pdf });
  check('Sales cannot upload a file', r.status === 403);
  r = await call(WEB, '/admin/catalogue/file', { id, fileName: 'swissotel.pdf', dataUri: pdf });
  check('Operations uploads a PDF', r.status === 200, JSON.stringify(r.body));

  r = await call(OPS, '/admin/catalogue/action', { id, action: 'publish' });
  check('Operations cannot publish', r.status === 403);
  r = await call(OPS, '/admin/catalogue/action', { id, action: 'approve' });
  check('Operations cannot approve', r.status === 403);
  r = await call(MGR, '/admin/catalogue/action', { id, action: 'approve' });
  check('a draft that was not submitted cannot be approved', r.status === 400);
  r = await call(MGR, '/admin/catalogue/action', { id, action: 'submit' });
  check('Operations sends it for approval', r.status === 200);
  r = await call(MGR, '/admin/catalogue/action', { id, action: 'return', note: 'Add the triple rate' });
  check('the manager sends it back with a note', r.status === 200);
  r = await call(WEB, '/admin/catalogue');
  check('the desk sees why', r.body.desk[0].draftStatus === 'returned' && r.body.desk[0].returnNote === 'Add the triple rate');
  await call(MGR, '/admin/catalogue/action', { id, action: 'submit' });
  r = await call(MGR, '/admin/catalogue/action', { id, action: 'approve' });
  check('the manager approves', r.status === 200);
  r = await call(SALES, '/admin/catalogue');
  check('approved is still not on sale', r.body.items.length === 0);
  r = await call(MGR, '/admin/catalogue/action', { id, action: 'publish' });
  check('the manager publishes', r.status === 200);

  r = await call(SALES, '/admin/catalogue');
  const item = r.body.items[0];
  check('Sales sees the published rate', r.body.items.length === 1 && item.name === 'Swissotel Makkah' && item.version === 1);
  check('with who posted it and from which department', item.postedBy === 'Omar Farooq' && item.sourceDept === 'digitalMarketing');
  check('and no draft or history', r.body.desk.length === 0 && item.history === undefined && item.draft === undefined);
  const fileId = item.files[0].id;
  r = await call(SALES, `/admin/catalogue/file?id=${id}&fileId=${fileId}`);
  check('Sales downloads the published PDF', r.status === 200 && r.body.dataUri === pdf);
  r = await call(SALES, `/admin/catalogue/versions?id=${id}`);
  check('Sales cannot read version history', r.status === 403);

  r = await call(WEB, '/admin/catalogue/save', { ...hotel, id,
    rates: [{ label: 'Double room', amount: 700, currency: 'SAR', unit: 'per night' }] });
  check('Operations changes the rate as a working copy', r.status === 200);
  r = await call(SALES, '/admin/catalogue');
  check('the old rate stays on sale meanwhile', r.body.items[0].rates[0].amount === 650);
  r = await call(MGR, '/admin/catalogue/action', { id, action: 'publish' });
  check('a working copy is published with no approval step in between', r.status === 200);
  r = await call(MGR, '/admin/catalogue/action', { id, action: 'publish' });
  check('with nothing new, there is nothing to publish', r.status === 400);
  r = await call(SALES, '/admin/catalogue');
  check('the new rate replaces it', r.body.items[0].rates[0].amount === 700 && r.body.items[0].version === 2);
  check('the uploaded file is kept across the change', r.body.items[0].files.length === 1);
  r = await call(MGR, `/admin/catalogue/versions?id=${id}`);
  check('the replaced version is kept', r.body.versions.length === 1 && r.body.versions[0].version === 1
    && r.body.versions[0].content.rates[0].amount === 650);

  r = await call(ACC, '/admin/catalogue/save', { category: 'transportRates', name: 'GMC Makkah to Madinah',
    rates: [{ label: 'One way', amount: 900, currency: 'SAR' }] });
  check('Accounts with the ticked permission adds a rate', r.status === 200);
  r = await call(ACC, '/admin/catalogue/save', { ...hotel, id });
  check('but cannot edit without the edit permission', r.status === 403);

  r = await call(OPS, '/admin/catalogue/action', { id, action: 'archive' });
  check('Operations cannot archive', r.status === 403);
  r = await call(MGR, '/admin/catalogue/action', { id, action: 'archive' });
  check('the manager archives', r.status === 200);
  r = await call(SALES, '/admin/catalogue');
  check('an archived rate leaves the Sales catalogue', r.body.items.length === 0);
  r = await call(SALES, `/admin/catalogue/file?id=${id}&fileId=${fileId}`);
  check('and its file is closed to Sales', r.status === 404);
  r = await call(MGR, '/admin/catalogue/action', { id, action: 'restore' });
  r = await call(SALES, '/admin/catalogue');
  check('restoring puts it back', r.body.items.length === 1);
  const log2 = (await db.collection('activity').get()).docs.map((d) => d.data());
  check('every step is in the activity log', log2.filter((a) => a.module === 'rates').length >= 10,
    `${log2.length}`);
  srv.close();
}

console.log(`\ncatalogue: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
