/**
 * A travel agent account opened by the selling desk from a quotation
 * or invoice.
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/agentquick.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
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
const post = async (as, body) => {
  who = as;
  const r = await fetch(`http://127.0.0.1:${srv.address().port}/admin/quotation-agents`, {
    method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: 'Bearer x' },
    body: JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
const SALES = 'sana@example.test', OPS = 'omar@example.test';
await db.doc(`staff/${SALES}`).set({ department: 'sales', enabled: true, permsConfigured: true, perms: {} });
await db.doc(`staff/${OPS}`).set({ department: 'operations', enabled: true, permsConfigured: true, perms: {} });
await db.doc('parties/old').set({ name: 'Al Noor Travels', type: 'agent', phone: '0300-1112223', enabled: true });
await db.doc('parties/off').set({ name: 'Closed Agency', type: 'agent', phone: '', enabled: false });
const agents = async () => (await db.collection('parties').where('type', '==', 'agent').get()).docs;

let r = await post(OPS, { name: 'X Travels' });
check('a desk that does not sell cannot open an agent account', r.status === 403);
r = await post(SALES, { name: ' ' });
check('a name is needed', r.status === 400);
r = await post(SALES, { name: 'Karwan Travels', phone: '123' });
check('a phone too short to be one is refused', r.status === 400);
r = await post(SALES, { name: 'Karwan Travels', phone: '0321-5550001', email: 'k@karwan.pk', city: 'Lahore', openingPkr: 900000 });
check('Sales opens the account', r.status === 200 && r.body.existing === false && r.body.agent.name === 'Karwan Travels');
const made = (await db.doc(`parties/${r.body.agent.id}`).get()).data();
check('as an agent, enabled, with a zero opening balance whatever was sent',
  made.type === 'agent' && made.enabled === true && made.openingPkr === 0 && made.createdBy === SALES);
check('with the keys later invoices match on', made.phoneKey === '3215550001' && made.nameKey === 'karwan travels');
r = await post(SALES, { name: 'KARWAN  travels' });
check('the same name gives back the same account', r.body.existing === true && (await agents()).length === 3);
r = await post(SALES, { name: 'Someone Else', phone: '03001112223' });
check('the same phone gives back the account that holds it', r.body.existing === true && r.body.agent.id === 'old');
r = await post(SALES, { name: 'Closed Agency' });
check('a disabled account is not reopened from here', r.status === 409);
// Customer accounts, from a B2C invoice or quotation.
const cust = async (as, body, method = 'POST') => {
  who = as;
  const r = await fetch(`http://127.0.0.1:${srv.address().port}/admin/quick-customers`, {
    method, headers: { 'Content-Type': 'application/json', Authorization: 'Bearer x' },
    body: method === 'POST' ? JSON.stringify(body) : undefined });
  return { status: r.status, body: await r.json().catch(() => ({})) };
};
await db.doc('parties/c-off').set({ name: 'Gone Customer', type: 'customer', phone: '', enabled: false, openingPkr: 5000 });
r = await cust(OPS, { name: 'Azam Ali' });
check('a desk that does not sell cannot open a customer account', r.status === 403);
r = await cust(OPS, null, 'GET');
check('nor read the customer list', r.status === 403);
r = await cust(SALES, { name: 'Azam Ali', phone: '0333-4445556', cnic: '35202-1234567-1', openingPkr: 70000, type: 'vendor', accountId: 'ar_x' });
const c = (await db.doc(`parties/${r.body.agent.id}`).get()).data();
check('Sales opens a customer account', r.status === 200 && r.body.existing === false);
check('a customer, zero opening, no sub-head, whatever was sent',
  c.type === 'customer' && c.openingPkr === 0 && c.accountId === undefined && c.cnic === '35202-1234567-1');
r = await cust(SALES, { name: 'Somebody', phone: '03334445556' });
check('the same phone gives back the same customer', r.body.existing === true);
r = await cust(SALES, { name: 'Karwan Travels' });
check('an agent of the same name is not handed back as a customer', r.body.existing === false);
r = await cust(SALES, null, 'GET');
check('the list has enabled customers only, and no balance',
  r.status === 200 && r.body.agents.some((a) => a.name === 'Azam Ali') &&
  !r.body.agents.some((a) => a.name === 'Gone Customer') &&
  r.body.agents.every((a) => !('openingPkr' in a) && !('balancePkr' in a)));
srv.close();
console.log(`\nagentquick: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
