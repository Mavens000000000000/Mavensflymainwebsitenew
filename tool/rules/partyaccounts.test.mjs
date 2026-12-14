/**
 * Agents, customers and vendors under sub-heads of the Chart of Accounts.
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/partyaccounts.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const pa = require('../../functions/party-accounts.js');
const st = require('../../functions/agent-statement.js');
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const db = memDb();
await db.doc('parties/agentA').set({ name: 'Al Noor', type: 'agent' });
await db.doc('parties/custB').set({ name: 'Ahmed', type: 'customer' });
await db.doc('parties/vendV').set({ name: 'Saudia', type: 'vendor' });
await db.doc('parties/agentVip').set({ name: 'Karwan', type: 'agent', accountId: 'ar_vip_agents' });
await db.doc('parties/agentBad').set({ name: 'Odd', type: 'agent', accountId: 'cash' });
const T = (id, o) => db.doc(`finTxns/${id}`).set({ voided: false, ...o });
await T('s1', { voucher: 'sale', amountPkr: 100, debitAccountId: 'ar', creditAccountId: 'sales_umrah', partyId: 'agentA' });
await T('r1', { voucher: 'receipt', amountPkr: 40, debitAccountId: 'cash', creditAccountId: 'ar', partyId: 'agentA' });
await T('s2', { voucher: 'sale', amountPkr: 70, debitAccountId: 'ar', creditAccountId: 'sales_visas', partyId: 'custB' });
await T('b1', { voucher: 'bill', amountPkr: 55, debitAccountId: 'cos_umrah', creditAccountId: 'ap', partyId: 'vendV' });
await T('p1', { voucher: 'payment', amountPkr: 20, debitAccountId: 'ap', creditAccountId: 'bank', partyId: 'vendV' });
await T('s3', { voucher: 'sale', amountPkr: 10, debitAccountId: 'ar', creditAccountId: 'sales_umrah', partyId: 'agentVip' });
await T('j1', { voucher: 'journal', amountPkr: 5, debitAccountId: 'ar', creditAccountId: 'other_income' });
const get = async (id) => (await db.doc(`finTxns/${id}`).get()).data();
const total = async () => (await db.collection('finTxns').get()).docs.reduce((a, d) => a + d.data().amountPkr, 0);
const before = await total();

check('a type has its own sub-head', pa.subHeadOf({ type: 'agent' }) === 'ar_agents' &&
  pa.subHeadOf({ type: 'customer' }) === 'ar_customers' && pa.subHeadOf({ type: 'vendor' }) === 'ap_vendors');
check('a chosen sub-head wins; one on the wrong side does not',
  pa.subHeadOf({ type: 'agent', accountId: 'ar_vip_agents' }) === 'ar_vip_agents' &&
  pa.subHeadOf({ type: 'agent', accountId: 'ap_vendors' }) === 'ar_agents' &&
  pa.subHeadOf({ type: 'agent', accountId: 'cash' }) === 'ar_agents');

let moved = await pa.syncAll(db);
check('every earlier party voucher is filed', moved === 6, `moved ${moved}`);
check('the three sub-heads exist in the chart',
  (await db.doc('finAccounts/ar_agents').get()).exists && (await db.doc('finAccounts/ap_vendors').get()).data().type === 'liability');
check('an agent sale and its receipt sit under Travel Agents',
  (await get('s1')).debitAccountId === 'ar_agents' && (await get('r1')).creditAccountId === 'ar_agents' &&
  (await get('r1')).debitAccountId === 'cash');
check('a customer under Customers, a vendor under Vendors',
  (await get('s2')).debitAccountId === 'ar_customers' && (await get('b1')).creditAccountId === 'ap_vendors' &&
  (await get('p1')).debitAccountId === 'ap_vendors');
check('an agent with its own sub-head goes there', (await get('s3')).debitAccountId === 'ar_vip_agents');
check('a voucher with no party stays on the general account', (await get('j1')).debitAccountId === 'ar');
check('no amount changed', (await total()) === before);
check('running it again moves nothing', (await pa.syncAll(db)) === 0);
check('the agent statement still counts the sub-head as receivable',
  st.signed(await get('s1')) === 100 && st.signed(await get('r1')) === -40,
  `${st.signed(await get('s1'))} ${st.signed(await get('r1'))}`);

await db.doc('parties/agentA').set({ name: 'Al Noor', type: 'agent', accountId: 'ar_vip_agents' });
moved = await pa.syncParty(db, 'agentA');
check('re-filing an agent moves its vouchers and nobody else\'s', moved === 2 &&
  (await get('s1')).debitAccountId === 'ar_vip_agents' && (await get('s2')).debitAccountId === 'ar_customers');
console.log(`\npartyaccounts: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
