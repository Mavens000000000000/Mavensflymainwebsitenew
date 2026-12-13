/**
 * Service Rate Management (Admin's rate catalogue) and the agent of a
 * B2B quotation.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/servicerates.test.mjs
 */
import { createRequire } from 'node:module';
import fs from 'node:fs';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const sr = require('../../functions/service-rates.js');
const qn = require('../../functions/quotation-native.js');
const { createApp } = require('../../server/app.js');
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const who = { email: 'admin@mf.dev', name: 'Admin' };
const hotel = (o = {}) => ({ name: 'Hotel A', city: 'Makkah', roomType: 'Double', mealPlan: 'BB', b2cAdult: '400', b2bAdult: '380', ...o });

console.log('\n1. a rate, its history and its Last Rate Updated date');
{
  let r = sr.applySave('hotel', [], hotel(), who, '2026-12-01T05:00:00.000Z');
  check('a hotel room rate is added', r.ok && r.row.id && r.row.b2cAdult === 400 && r.row.currency === 'SAR' && r.row.rateUpdatedAt === '2026-12-01T05:00:00.000Z' && r.event.action === 'added');
  let rows = r.rows;
  check('the same hotel takes other room types, each its own rate', (() => { const t = sr.applySave('hotel', rows, hotel({ roomType: 'Triple', b2cAdult: '520' }), who, 'x'); const q = sr.applySave('hotel', t.rows, hotel({ roomType: 'Quad', b2cAdult: '600' }), who, 'x'); return t.ok && q.ok && q.rows.length === 3; })());
  check('the same rate twice is refused', !sr.applySave('hotel', rows, hotel(), who, 'x').ok);
  check('but a second season of it, with its own dates, is a rate of its own', sr.applySave('hotel', rows, hotel({ validFrom: '2027-03-01', validTo: '2027-03-30', b2cAdult: '900' }), who, 'x').ok);
  check('a row with no rate, no name or a bad date is refused with the reason', !sr.validateRow('hotel', hotel({ b2cAdult: '', b2bAdult: '' })).ok && !sr.validateRow('hotel', hotel({ name: '' })).ok && /not a date/.test(sr.validateRow('hotel', hotel({ validFrom: '31/02/2026' })).errors.join()) && /before/.test(sr.validateRow('hotel', hotel({ validFrom: '2026-12-10', validTo: '2026-12-01' })).errors.join()));
  const id = rows[0].id;
  r = sr.applySave('hotel', rows, { ...hotel({ location: 'Ajyad' }), id }, who, '2026-12-05T05:00:00.000Z');
  check('changing a detail does not move Last Rate Updated', r.ok && r.row.rateUpdatedAt === '2026-12-01T05:00:00.000Z' && r.row.updatedAt === '2026-12-05T05:00:00.000Z' && r.event.action === 'details changed');
  r = sr.applySave('hotel', r.rows, { ...hotel({ b2cAdult: '450' }), id }, who, '2026-12-12T05:00:00.000Z');
  check('changing the rate does, and the history keeps the old and new rate', r.row.rateUpdatedAt === '2026-12-12T05:00:00.000Z' && /B2C Rate 400/.test(r.event.before) && /B2C Rate 450/.test(r.event.after) && r.row.updatedByName === 'Admin');
  rows = r.rows;
  const T = '2026-12-14';
  check('a current rate is on offer', sr.isCurrent(rows[0], T) && sr.standing(rows[0], T) === 'Current');
  check('an expired, a future, a switched-off and an archived rate are not', !sr.isCurrent({ ...rows[0], validTo: '2026-12-13' }, T) && sr.standing({ ...rows[0], validTo: '2026-12-13' }, T) === 'Expired' && !sr.isCurrent({ ...rows[0], validFrom: '2026-12-15' }, T) && !sr.isCurrent({ ...rows[0], active: false }, T) && !sr.isCurrent({ ...rows[0], archived: true }, T));
  r = sr.applyState('hotel', rows, id, 'archive', who, 'x');
  check('archive keeps the row; restore brings it back', r.ok && r.rows.length === 1 && r.row.archived === true && sr.applyState('hotel', r.rows, id, 'restore', who, 'y').row.archived === false);
  const pub = sr.publicRow('hotel', { ...rows[0], notes: 'cost 300', vendor: 'V1' });
  check('the desk\'s copy carries no update date, employee, supplier or note', !('rateUpdatedAt' in pub) && !('updatedByName' in pub) && !('vendor' in pub) && !('notes' in pub) && pub.b2cAdult === 450);
}

console.log('\n2. bulk import');
{
  check('an Excel date cell (a day number) is read as its date', sr.toDay('47956') === '2031-04-18' && sr.toDay('46357') === '2026-12-01' && sr.toDay('12') === '' && sr.toDay('99999') === '');
  const header = ['Hotel Name', 'City', 'Room Type', 'Meal Plan', 'B2C Rate', 'B2B Rate', 'Valid From', 'Valid Until', 'Colour'];
  const lines = [
    ['Hotel A', 'Makkah', 'Double', 'BB', '400', '380', '', '', ''],
    ['Hotel A', 'Makkah', 'Triple', 'BB', '520', '500', '01/12/2026', '31/12/2026', ''],
    ['Hotel B', 'Madinah', 'Quad', 'HB', '610', '', '', '', ''],
    ['Hotel B', 'Madinah', 'Quad', 'HB', '620', '', '', '', ''],
    ['Hotel C', 'Madinah', 'Double', '', 'abc', '', '', '', ''],
    ['', '', '', '', '', '', '', '', ''],
  ];
  let p = sr.planImport('hotel', [], header, lines, 'add', who, 'x');
  check('three hotels and room rates go in from one sheet', p.add.length === 3 && p.rows.length === 3 && p.rows[1].validTo === '2026-12-31' && p.rows.every((r) => r.source === 'import'));
  check('a repeat inside the sheet and a bad amount are reported by line', p.error.length === 2 && p.error[0].line === 5 && /line 4/.test(p.error[0].why) && p.error[1].line === 6 && /not an amount/.test(p.error[1].why));
  check('an unknown column is named, an empty line ignored', p.unknown.join() === 'Colour');
  check('a sheet without a required column is refused whole', sr.planImport('hotel', [], ['City', 'B2C Rate'], [['Makkah', '1']], 'add', who, 'x').missing.length === 2);
  const have = p.rows;
  p = sr.planImport('hotel', have, header, lines.slice(0, 3), 'add', who, 'y');
  check('importing the same sheet again adds nothing: every row is a conflict', p.add.length === 0 && p.conflict.length === 3 && p.rows.length === 3);
  p = sr.planImport('hotel', have, header, lines.slice(0, 3), 'skip', who, 'y');
  check('"skip duplicates" leaves them', p.skip.length === 3 && p.add.length === 0);
  const changed = [['Hotel A', 'Makkah', 'Double', 'BB', '430', '380', '', '', ''], lines[1], ['Hotel D', 'Makkah', 'Double', 'BB', '300', '', '', '', '']];
  p = sr.planImport('hotel', have, header, changed, 'update', who, '2026-12-14T05:00:00.000Z');
  check('"update existing" changes the one rate that differs, adds the new hotel, leaves the same one', p.update.length === 1 && /400/.test(p.update[0].before) && /430/.test(p.update[0].after) && p.add.length === 1 && p.skip.length === 1 && p.rows.length === 4 && p.rows[0].rateUpdatedAt === '2026-12-14T05:00:00.000Z');
}

console.log('\n3. through the server: who may change rates');
const db = memDb();
let email = '';
const app = createApp(db, { log: { info() {}, warn() {}, error() {} }, FieldValue: { delete: () => ({ __delete: true }) },
  auth: { verifyIdToken: async () => ({ email, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const url = `http://127.0.0.1:${srv.address().port}/admin/service-rates`;
const H = { Authorization: 'Bearer x', 'Content-Type': 'application/json' };
const get = async (q) => { const r = await fetch(`${url}?${q}`, { headers: H }); return { status: r.status, body: await r.json().catch(() => ({})) }; };
const post = async (body) => { const r = await fetch(url, { method: 'POST', headers: H, body: JSON.stringify(body) }); return { status: r.status, body: await r.json().catch(() => ({})) }; };
const staff = (e, department, perms, role) => db.doc(`staff/${e}`).set({ name: e.split('@')[0], department, enabled: true, permsConfigured: true, perms, ...(role ? { role } : {}) });
await staff('admin@mf.dev', 'operations', {}, 'systemAdmin');
await staff('sales@mf.dev', 'sales', { 'quotations.view': true, 'quotations.manage': true });
await staff('acc@mf.dev', 'accounts', { 'accounts.view': true, 'quotations.view': true });
await staff('accadmin@mf.dev', 'accounts', {}, 'systemAdmin');
{
  email = 'sales@mf.dev';
  let r = await post({ kind: 'hotel', op: 'save', row: hotel() });
  check('Sales cannot add or change a master rate', r.status === 403);
  email = 'acc@mf.dev';
  r = await post({ kind: 'hotel', op: 'save', row: hotel() });
  check('Accounts cannot, and is told rates are Admin\'s', r.status === 403 && /Admin, not Accounts/.test(r.body.error));
  email = 'accadmin@mf.dev';
  check('nor can an Accounts manager', (await post({ kind: 'hotel', op: 'save', row: hotel() })).status === 403);
  email = 'admin@mf.dev';
  r = await post({ kind: 'hotel', op: 'save', row: hotel({ vendor: 'Supplier X', notes: 'net 300' }) });
  const id = r.body.row && r.body.row.id;
  check('Admin adds a hotel rate', r.status === 200 && !!id);
  check('a wrong amount is refused with the reason', (await post({ kind: 'hotel', op: 'save', row: hotel({ roomType: 'Suite', b2cAdult: 'x' }) })).status === 400);
  r = await post({ kind: 'hotel', op: 'save', row: { ...hotel({ b2cAdult: '450' }), id } });
  check('Admin changes the rate', r.status === 200 && r.body.row.b2cAdult === 450);
  r = await post({ kind: 'hotel', op: 'save', row: hotel({ roomType: 'Old', validTo: '2020-01-01' }) });
  r = await get('kind=hotel');
  check('Admin sees every rate with its standing and Last Rate Updated', r.body.canEdit === true && r.body.rows.length === 2 && r.body.rows[0].rateUpdatedAt && r.body.rows[0].updatedByName === 'admin' && r.body.rows[1].standing === 'Expired');
  r = await get(`kind=hotel&history=${id}`);
  check('the history has who, when, the previous and the new rate', r.body.events.length === 2 && r.body.events[0].action === 'rate changed' && /400/.test(r.body.events[0].before) && /450/.test(r.body.events[0].after) && r.body.events[0].byName === 'admin');
  r = await post({ kind: 'hotel', op: 'import', dryRun: true, mode: 'add', header: ['Hotel Name', 'City', 'Room Type', 'Meal Plan', 'B2C Rate'], lines: [['Hotel Z', 'Madinah', 'Double', '', '350'], ['Hotel A', 'Makkah', 'Double', 'BB', '999']] });
  check('an import preview writes nothing', r.body.added === 1 && r.body.conflicts === 1 && (await get('kind=hotel')).body.rows.length === 2);
  r = await post({ kind: 'hotel', op: 'import', mode: 'add', fileName: 'rates.xlsx', header: ['Hotel Name', 'City', 'Room Type', 'Meal Plan', 'B2C Rate'], lines: [['Hotel Z', 'Madinah', 'Double', '', '350'], ['Hotel A', 'Makkah', 'Double', 'BB', '999']] });
  r = await get('kind=hotel');
  check('the import adds the new hotel, leaves the conflict alone, and is in the import history', r.body.rows.length === 3 && r.body.rows[0].b2cAdult === 450 && r.body.imports.length === 1 && r.body.imports[0].added === 1 && r.body.imports[0].conflicts === 1);

  email = 'sales@mf.dev';
  r = await get('kind=hotel');
  check('Sales browses the current rates only, without internal fields', r.status === 200 && r.body.canEdit === false && r.body.rows.length === 2 && r.body.rows.every((x) => !('rateUpdatedAt' in x) && !('vendor' in x) && !('notes' in x) && !('updatedByName' in x)));
  check('and not the history', (await get(`kind=hotel&history=${id}`)).status === 403);
  const wizard = await qn.readMasters(db, 'hotel');
  check('the quotation builder is offered the same current rates, the new rate, nothing expired', wizard.length === 2 && wizard[0].b2cAdult === 450 && !('rateUpdatedAt' in wizard[0]) && !wizard.some((x) => x.roomType === 'Old'));
  const stamp = [...db.store.entries()].find(([k]) => k === 'settings/quotation');
  check('every change re-stamps the rate version', !!stamp && !!stamp[1].rateVersion);
}
srv.close();

console.log('\n4. the agent of a B2B quotation');
{
  const NOW = new Date('2026-12-14T10:00:00Z');
  const q = (o = {}) => ({ typeCode: 'UMR', clientType: 'B2B', customer: { name: 'Al Hadi Travels', contact: '', whatsapp: '', email: '', nationality: '', city: '' },
    trip: { adults: 2, children: 0, infants: 0, takeOff: '2026-12-20', return: '2026-12-30', preparedBy: 'T' },
    lines: { hotels: [{ city: 'Makkah', hotel: 'Hotel A', stars: '5', metersFromHaram: 300, roomType: 'Double', rooms: 1, pax: 2, checkIn: '2026-12-20', checkOut: '2026-12-25', rateSar: 450, basis: 'Per Room', extraBeds: 0, extraBedRatePerNightSar: 0 }], visas: [], transport: [], services: [] },
    pricing: { roe: 77, discountType: 'None', discountValue: 0 }, payments: [], status: 'Draft', ...o });
  const save = (quotation) => qn.runNativeQuotationAction({ db, action: 'quotationSave', by: 'sales@mf.dev', now: NOW, params: { quotation, theme: 'premium' } });
  await db.doc('parties/ag1').set({ type: 'agent', name: 'Al Hadi Travels', enabled: true });
  await db.doc('parties/ag2').set({ type: 'agent', name: 'Closed Agent', enabled: false });
  await db.doc('parties/c1').set({ type: 'customer', name: 'A Customer', enabled: true });
  let out = await save(q({ agent: { accountId: 'ag1', name: 'typed wrongly', code: '' } }));
  const number = out.result && out.result.quotationNo;
  const stored = number && [...db.store.entries()].find(([k]) => k === `quotations/${number}`)[1];
  check('an agent chosen from Agent Management saves with no agent code', out.status === 'done' && !!number, JSON.stringify(out).slice(0, 200));
  check('the saved quotation carries the agent account id and the account\'s name', stored && stored.quotation.agent.accountId === 'ag1' && stored.quotation.agent.name === 'Al Hadi Travels');
  out = await save(q({ agent: { accountId: 'nope', name: 'Ghost' } }));
  check('an agent id that is not an account is refused with a clear message', out.status === 'failed' && /Agent Management/.test(out.error && (out.error.message || out.error)), JSON.stringify(out).slice(0, 200));
  check('a disabled agent and a customer account are refused as agents', (await save(q({ agent: { accountId: 'ag2' } }))).status === 'failed' && (await save(q({ agent: { accountId: 'c1' } }))).status === 'failed');
  check('a quotation that carries the agent portal\'s register id is untouched', (await save(q({ agent: { id: 'AGT-9', name: 'Old Agency', code: 'AG-9' } }))).status === 'done');
  check('a B2C quotation needs no agent', (await save(q({ clientType: 'B2C' }))).status === 'done');
  const dart = fs.readFileSync(new URL('../../lib/features/admin/quotation/quotation_adapter.dart', import.meta.url), 'utf8');
  check('the console sends the agent account id with the quotation', /'agent': \{\s*'accountId': header\.agentId/.test(dart));
  const tabs = fs.readFileSync(new URL('../../lib/features/admin/widgets/admin_quotation_button.dart', import.meta.url), 'utf8');
  check('the quotation workspace has no Masters tab', !/'Masters'/.test(tabs) && !/AdminQuotationMasters\(/.test(tabs));
  const live = ['functions/quotation-native.js', 'functions/service-rates.js', 'server/service-rates.js'].map((f) => fs.readFileSync(new URL(`../../${f}`, import.meta.url), 'utf8')).join('\n');
  check('no rate is read from a Google Sheet', !/spreadsheets|script\.google\.com|docs\.google\.com/.test(live));
}
console.log(`\nservicerates: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
