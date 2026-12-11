/**
 * Erasing the trading data: the CEO only, with the word typed.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/erasedata.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const er = require('../../functions/erase-data.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

const db = memDb();
let who = '';
const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
  auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const call = async (as, body) => {
  who = as;
  const r = await fetch(`http://127.0.0.1:${srv.address().port}/admin/erase-trading-data`, { method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer x' }, body: JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const CEO = 'mavensflytravelandtours@gmail.com', MGR = 'imran@example.test';
await db.doc(`staff/${MGR}`).set({ name: 'Imran', department: 'admin', enabled: true, permsConfigured: true,
  perms: { 'users.manage': true } });
const erasable = Object.values(er.ERASE_GROUPS).flat();
const kept = ['staff', 'parties', 'vendors', 'finAccounts', 'packages', 'settings', 'counters', 'accountTravellers'];
for (const c of erasable) await db.doc(`${c}/a`).set({ x: 1 });
for (const c of kept) await db.doc(`${c}/keep`).set({ x: 1 });
const has = async (path) => (await db.doc(path).get()).exists;

let r = await call(MGR, { confirm: 'ERASE' });
check('a manager with user management is refused', r.status === 403 && await has('invoices/a'));
r = await call(CEO, {});
check('the CEO without the word is refused, nothing erased', r.status === 400 && await has('quotations/a'), JSON.stringify(r.body));
r = await call(CEO, { confirm: 'erase' });
check('the word must be exact', r.status === 400 && await has('quotations/a'));
r = await call(CEO, { confirm: 'ERASE' });
let gone = true;
for (const c of erasable) gone = gone && !(await has(`${c}/a`));
check('the CEO with the word: every lead, booking, quotation and money record is gone',
  r.status === 200 && r.body.total === erasable.length && gone, JSON.stringify(r.body));
let stays = true;
for (const c of kept) stays = stays && await has(`${c}/keep`);
check('staff, customers, vendors, accounts, packages, settings, counters and traveller lists stay', stays);
const log = (await db.collection('activity').get()).docs.map((d) => d.data());
check('and it is in the activity log with who did it', log.some((a) => a.user === CEO && /erased/.test(a.action)));
r = await call(CEO, { confirm: 'ERASE' });
check('a second press finds nothing', r.status === 200 && r.body.total === 0);

await db.doc('invoices/b').set({ x: 1 });
r = await call(CEO, { confirm: 'ERASE', restartNumbers: true });
check('asked to restart the numbers: the counters go too, so the next document is 0001',
  r.status === 200 && r.body.erased.counters === 1 && !(await has('counters/keep')) && await has('staff/keep'),
  JSON.stringify(r.body));

srv.close();
console.log(`\nerasedata: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
