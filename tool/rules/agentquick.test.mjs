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
srv.close();
console.log(`\nagentquick: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
