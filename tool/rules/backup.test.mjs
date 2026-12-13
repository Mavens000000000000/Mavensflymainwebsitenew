// The CEO's full backup: every collection, counted, read-only.
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
let pass = 0, fail = 0;
const check = (name, cond, extra = '') => { if (cond) { pass++; console.log(`  ok    ${name}`); } else { fail++; console.log(`  FAIL  ${name} ${extra}`); } };
const db = memDb();
await db.doc('staff/acc@example.test').set({ name: 'A', department: 'accounts', enabled: true, perms: { 'users.manage': true } });
await db.doc('invoices/I1').set({ number: 'I1', total: 5, note: 'quote " and , inside' });
await db.doc('invoices/I2').set({ number: 'I2' });
await db.doc('finTxns/T1').set({ voucher: 'sale', amountPkr: 5 });
await db.doc('parties/P1').set({ name: 'Al Noor', type: 'agent' });
let who = 'acc@example.test';
const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
  auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const get = async (q = '', headers = { Authorization: 'Bearer x' }) => {
  const x = await fetch(`http://127.0.0.1:${srv.address().port}/admin/backup${q}`, { headers });
  return { status: x.status, text: await x.text(), disp: x.headers.get('content-disposition') || '' };
};
check('no sign-in: 401', (await get('', {})).status === 401);
check('Accounts with user management: 403, the CEO only', (await get()).status === 403);
who = 'm.mukhtar.ali445@gmail.com';
const before = JSON.stringify([...db.store.entries()].filter(([k]) => !k.startsWith('activity/')));
const r = await get();
let j = null; try { j = JSON.parse(r.text); } catch { /* checked below */ }
check('the CEO gets one valid JSON file to keep', r.status === 200 && !!j && /attachment; filename="mavensfly-backup-\d{4}-\d\d-\d\d\.json"/.test(r.disp));
check('every document is in it, as stored', j.data.invoices.I1.note === 'quote " and , inside' && j.data.finTxns.T1.amountPkr === 5 && j.data.parties.P1.name === 'Al Noor' && !!j.data.staff['acc@example.test']);
check('with the count of each collection', j.counts.invoices === 2 && j.counts.finTxns === 1 && j.counts.parties === 1);
check('it changed nothing', before === JSON.stringify([...db.store.entries()].filter(([k]) => !k.startsWith('activity/'))));
check('and it is in the activity log', [...db.store.entries()].some(([k, v]) => k.startsWith('activity/') && v.action === 'Full backup downloaded'));
const c = JSON.parse((await get('?counts=1')).text);
check('the counts alone can be asked for, to check the file against', c.ok === true && c.counts.invoices === 2 && c.counts.invoices === j.counts.invoices);
srv.close();
console.log(`\nbackup: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
