/**
 * Currencies and the daily rate of exchange.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/fx.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';
import { readFileSync } from 'node:fs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const fx = require('../../functions/fx.js');
const { postInvoiceSale } = require('../../functions/invoice-ledger.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const db = memDb();
const log = { info() {}, warn() {}, error() {} };
let who = '';
const app = createApp(db, { log,
  auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const base = `http://127.0.0.1:${srv.address().port}`;
const call = async (as, path, body) => {
  who = as;
  const r = await fetch(`${base}${path}`, body === undefined
    ? { headers: { Authorization: 'Bearer x' } }
    : { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: 'Bearer x' }, body: JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const all = (col) => [...db.store.entries()].filter(([k]) => k.startsWith(`${col}/`)).map(([k, v]) => ({ id: k.slice(col.length + 1), ...v }));
const staff = (email, name, department, role, perms) => db.doc(`staff/${email}`).set({ name, department, role,
  enabled: true, permsConfigured: true, perms: Object.fromEntries(perms.map((p) => [p, true])) });
const ACCM = 'accm@example.test', ACC = 'acc@example.test', OPSM = 'opsm@example.test', OPS = 'ops@example.test',
  SALES = 'sales@example.test', GRANT = 'grant@example.test';
await staff(ACCM, 'Asad Manager', 'accounts', 'deptAdmin', ['accounts.view', 'accounts.post']);
await staff(ACC, 'Nida Akram', 'accounts', 'staff', ['accounts.view', 'accounts.post', 'bookings.update']);
await staff(OPSM, 'Hamza Sheikh', 'operations', 'deptAdmin', ['bookings.view', 'bookings.update']);
await staff(OPS, 'Omar Farooq', 'operations', 'staff', ['bookings.view']);
await staff(SALES, 'Sana Khalid', 'sales', 'staff', ['quotations.view', 'invoices.view', 'invoices.create']);
await staff(GRANT, 'Given Access', 'sales', 'staff', ['quotations.view', 'fx.manage']);
const ADMIN = 'admin@example.test';
await staff(ADMIN, 'Adeel Admin', 'sales', 'systemAdmin', ['crm.view']);
// The CEO login, read from the server's own list and never printed.
const OWNER = (/const SUPER_ADMINS = \[([\s\S]*?)\]/.exec(readFileSync(new URL('../../server/app.js', import.meta.url), 'utf8')) || ['', ''])[1]
  .match(/"([^"\s]+@[^"\s]+)"/)?.[1] || '';

console.log('\n1. Arithmetic without floating point');
check('1,000 SAR at 77 is 77,000 PKR', fx.toBasePkr(fx.toMinor('1000', 2), 2, '77') === 77000);
check('0.1 + 0.2 SAR at 77 is exact', fx.toBasePkr(fx.toMinor('0.30', 2), 2, '77') === 23);
check('1,234.56 USD at 280.35', fx.toBasePkr(fx.toMinor('1234.56', 2), 2, '280.35') === 346109);
check('the reverse of 77 is 0.012987', fx.inverse('77') === '0.012987');
check('rupees back to SAR minor units', fx.fromBasePkr(77000, 2, '77') === 100000 && fx.fromBasePkr(-77000, 2, '77') === -100000);
check('zero, text and a negative are not rates', [0, '0', '', 'abc', '-5', '0.0000001'].every((v) => fx.rateMicro(v) == null));
check('more decimals than the currency has is refused', fx.toMinor('10.005', 2) == null && fx.toMinor('10.50', 2) === 1050n);

console.log('\n2. Who may change the daily rates');
let r = await call(SALES, '/admin/fx/rates', { date: '2026-12-10', from: 'SAR', to: 'PKR', rate: '77' });
check('sales is refused', r.status === 403);
r = await call(OPS, '/admin/fx/rates', { date: '2026-12-10', from: 'SAR', to: 'PKR', rate: '77' });
check('an operations desk is refused', r.status === 403);
r = await call(ACC, '/admin/fx/rates', { date: '2026-12-10', from: 'SAR', to: 'PKR', rate: '77' });
check('accounts staff who is not the manager is refused', r.status === 403);
check('a refusal writes nothing', all('fxDailyRates').length === 0);
r = await call(ACCM, '/admin/fx/rates', { date: '2026-12-10', from: 'SAR', to: 'PKR', rate: '77', remarks: 'Bank rate' });
check('the accounts manager adds SAR to PKR 77', r.status === 200, JSON.stringify(r));
r = await call(OPSM, '/admin/fx/rates', { date: '2026-12-10', from: 'USD', to: 'PKR', rate: '280' });
check('the operations manager is refused', r.status === 403);
r = await call(ADMIN, '/admin/fx/rates', { date: '2026-12-10', from: 'USD', to: 'PKR', rate: '280' });
check('an Admin (Manager) is refused', r.status === 403);
r = await call(GRANT, '/admin/fx/rates', { date: '2026-12-12', from: 'PKR', to: 'SAR', rate: '0.01299' });
check('a login given fx.manage is refused', r.status === 403);
check('those refusals write nothing', all('fxDailyRates').length === 1);
r = await call(OWNER, '/admin/fx/rates', { date: '2026-12-10', from: 'USD', to: 'PKR', rate: '280' });
check('the CEO adds USD to PKR 280', !!OWNER && r.status === 200);
r = await call(ACCM, '/admin/fx/rates', { date: '2026-12-12', from: 'PKR', to: 'SAR', rate: '0.01299' });
check('the accounts manager adds PKR to SAR', r.status === 200);
r = await call(ACCM, '/admin/fx/rates', { date: '2026-12-10', from: 'SAR', to: 'PKR', rate: '0' });
check('zero is refused', r.status === 400);
r = await call(ACCM, '/admin/fx/rates', { date: '2026-12-10', from: 'SAR', to: 'EUR', rate: '4' });
check('a currency that is not switched on is refused', r.status === 400);

console.log('\n3. The rate a transaction gets');
r = await call(SALES, '/admin/fx/rate?currency=SAR&date=2026-12-11');
check('sales reads the SAR rate of the day', r.body.fxRate === '77' && r.body.rateSource === 'daily' && r.body.can.manage === false, JSON.stringify(r.body));
r = await call(SALES, '/admin/fx/rate?currency=SAR&date=2026-12-09');
check('before the first rate there is none: missing, not zero', r.body.missing === true && r.body.fxRate === undefined);
r = await call(SALES, '/admin/fx/rate?currency=SAR&date=2026-12-13');
check('the reverse pair entered later is used from its day', r.body.fxRate === fx.inverse('0.01299') && r.body.rateDate === '2026-12-12', JSON.stringify(r.body));
r = await call(ACCM, '/admin/fx/rates', { date: '2026-12-14', from: 'SAR', to: 'PKR', rate: '77.5' });
r = await call(SALES, '/admin/fx/rate?currency=SAR&date=2026-12-11');
check('a new rate does not change an earlier day', r.body.fxRate === '77');
r = await call(SALES, '/admin/fx/rate?currency=SAR&date=2026-12-20');
check('the latest rate holds until the next one', r.body.fxRate === '77.5');
r = await call(SALES, '/admin/fx/rate?currency=PKR&date=2026-12-20');
check('PKR needs no conversion', r.body.fxRate === '1' && r.body.rateSource === 'base');
r = await call(ACCM, '/admin/fx/rates', { date: '2026-12-14', from: 'SAR', to: 'PKR', rate: '77.6', remarks: 'Corrected' });
const day14 = all('fxDailyRates').find((x) => x.id === '2026-12-14_SAR_PKR');
check('editing a day keeps who and what it was', day14.rate === '77.6' && day14.history.length === 2 && day14.history[1].was === '77.5'
  && day14.createdByName === 'Asad Manager');

console.log('\n4. A rate typed over the daily one');
r = await call(SALES, '/admin/fx/apply', { currency: 'SAR', date: '2026-12-11', rate: '78.5' });
check('sales needs a reason too', r.status === 400 && all('fxOverrides').length === 0);
r = await call(SALES, '/admin/fx/apply', { currency: 'SAR', date: '2026-12-11', rate: '78.5', reason: 'Customer paid at 78.5', document: 'MF-INV-S1' });
const sov = all('fxOverrides').find((x) => x.document === 'MF-INV-S1');
check('sales types its own rate for its entry, on record by name', r.status === 200 && r.body.rateSource === 'override'
  && sov && sov.byName === 'Sana Khalid' && sov.appliedRate === '78.5' && sov.autoRate === '77');
r = await call(ACC, '/admin/fx/apply', { currency: 'SAR', date: '2026-12-11', rate: '78' });
check('an override needs a reason', r.status === 400);
r = await call(ACC, '/admin/fx/apply', { currency: 'SAR', date: '2026-12-11', rate: '78', reason: 'Agreed with customer', document: 'MF-INV-1' });
check('accounts overrides 77 with 78', r.status === 200 && r.body.fxRate === '78' && r.body.rateSource === 'override' && r.body.autoRate === '77', JSON.stringify(r.body));
const ov = all('fxOverrides').filter((x) => x.document === 'MF-INV-1');
check('the override is on record: who, when, why, both rates', ov.length === 1 && ov[0].autoRate === '77' && ov[0].appliedRate === '78'
  && ov[0].byName === 'Nida Akram' && ov[0].reason === 'Agreed with customer' && !!ov[0].at && ov[0].document === 'MF-INV-1');
r = await call(SALES, '/admin/fx/rate?currency=SAR&date=2026-12-11');
check('the daily rate is unchanged by it', r.body.fxRate === '77');
r = await call(SALES, '/admin/fx/apply', { currency: 'SAR', date: '2026-12-11', rate: '77' });
check('typing the daily rate itself is not an override', r.status === 200 && r.body.rateSource === 'daily' && all('fxOverrides').length === 2);
r = await call(SALES, '/admin/fx/apply', { currency: 'USD', date: '2026-12-01' });
check('no rate and none typed: refused, and says so', r.status === 409 && r.body.missingRate === true);

console.log('\n5. Currencies');
r = await call(SALES, '/admin/fx/currencies', { code: 'AED', name: 'UAE Dirham', symbol: 'AED', decimals: 2 });
check('sales may not add a currency', r.status === 403);
r = await call(ACCM, '/admin/fx/currencies', { code: 'AED', name: 'UAE Dirham', symbol: 'AED', decimals: 2 });
check('the accounts manager adds AED', r.status === 200);
r = await call(ACCM, '/admin/fx/currencies', { code: 'PKR', name: 'Rupee', decimals: 0, active: false });
check('PKR cannot be switched off', r.status === 400);
r = await call(SALES, '/admin/fx/overview?date=2026-12-20');
check('the overview lists the currencies, the rates in force and what is missing',
  r.body.currencies.map((c) => c.code).join() === 'PKR,AED,SAR,USD' && r.body.missing.join() === 'AED'
  && r.body.current.find((c) => c.currency === 'SAR').rate === '77.6' && r.body.overrides.length === 0, JSON.stringify(r.body).slice(0, 400));
r = await call(ACCM, '/admin/fx/overview');
check('the manager sees the override history', r.body.overrides.length === 2 && r.body.can.manage === true);
r = await call(OPSM, '/admin/fx/overview');
check('the operations manager reads the rates, not who typed over them, and changes none', r.status === 200 && r.body.current.length > 0
  && r.body.overrides.length === 0 && r.body.can.manage === false);

console.log('\n6. A SAR invoice in the ledger');
await db.doc('invoices/I1').set({ number: 'MF-INV-1', kind: 'invoice', partyType: 'b2c', customerName: 'Bilal', dept: 'hotel',
  items: [{ title: 'Hotel', qty: 1, unitPkr: 77000 }], status: 'unpaid', createdBy: ACC, createdAt: '2026-12-11T10:00:00.000Z',
  currency: 'SAR', totalFx: 1000 });
let out = await postInvoiceSale(db, 'I1', { email: ACC, all: true });
check('a SAR invoice with no rate is not posted', out.status === 409 && out.body.missingRate === true && all('finTxns').length === 0);
await db.doc('invoices/I1').set({ fxRate: '77', rateSource: 'daily' }, { merge: true });
out = await postInvoiceSale(db, 'I1', { email: ACC, all: true });
const sale = all('finTxns').find((t) => t.voucher === 'sale');
check('posted in rupees, keeping the SAR amount and the rate', out.status === 200 && sale && sale.amountPkr === 77000 && sale.currency === 'SAR'
  && sale.fxRate === 77 && sale.amountFx === 1000 && sale.rateSource === 'daily', JSON.stringify(sale || out));
await db.doc('invoices/I2').set({ number: 'MF-INV-2', kind: 'invoice', partyType: 'b2c', customerName: 'Sana', dept: 'hotel',
  items: [{ title: 'Hotel', qty: 1, unitPkr: 50000 }], status: 'unpaid', createdBy: ACC, createdAt: '2026-12-11T10:00:00.000Z' });
out = await postInvoiceSale(db, 'I2', { email: ACC, all: true });
const pk = all('finTxns').find((t) => t.voucher === 'sale' && t.invoiceId === 'I2');
check('a PKR invoice carries no conversion', pk && pk.amountPkr === 50000 && pk.currency === undefined && pk.fxRate === undefined);

srv.close();
console.log(`\nfx: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
