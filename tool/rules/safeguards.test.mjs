/**
 * Closed months, the approval limit, record history, overdue invoices,
 * the nightly backup and the WhatsApp sender: who may do what, and
 * what each refuses.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/safeguards.test.mjs
 */
import { createRequire } from 'node:module';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';
import { fakeDrive } from './fake-drive.mjs';
import { memDb, metered } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const sg = require('../../functions/safeguards.js');
const ta = require('../../functions/traveller-allocation.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
for (const k of ['BACKUP_DIR', 'META_WHATSAPP_PHONE_NUMBER_ID', 'META_WHATSAPP_ACCESS_TOKEN']) delete process.env[k];

const db = memDb();
const CEO = 'mavensflytravelandtours@gmail.com';
let who = '';
const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
  auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const call = async (as, p, body) => {
  who = as;
  const r = await fetch(`http://127.0.0.1:${srv.address().port}${p}`, body === undefined
    ? { headers: { Authorization: 'Bearer x' } }
    : { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: 'Bearer x' }, body: JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})), raw: r };
};
const SALES = 'sana@example.test', ACC = 'nida@example.test', MGR = 'manager@example.test', OPS = 'ops@example.test';
await db.doc(`staff/${SALES}`).set({ name: 'Sana', department: 'sales', enabled: true });
await db.doc(`staff/${ACC}`).set({ name: 'Nida', department: 'accounts', enabled: true });
await db.doc(`staff/${MGR}`).set({ name: 'Manager', department: 'sales', role: 'systemAdmin', enabled: true });
await db.doc(`staff/${OPS}`).set({ name: 'Ops', department: 'hr', enabled: true, permsConfigured: true, perms: {} });
const superOk = (await call(CEO, '/admin/books')).body.isCeo === true;
check('the rig knows the CEO login', superOk);

console.log('\n1. closing and reopening a month');
const now = new Date();
const thisMonth = sg.monthOf(now.toISOString());
const lastMonth = sg.monthOf(new Date(now.getFullYear(), now.getMonth(), 0, 12).toISOString());
let r = await call(OPS, '/admin/books');
check('a desk that does not touch money is refused', r.status === 403);
r = await call(SALES, '/admin/books/close', { month: lastMonth });
check('Sales cannot close a month', r.status === 403);
r = await call(ACC, '/admin/books/close', { month: thisMonth });
check('a month that has not ended cannot be closed', r.status === 400 && /not ended/.test(r.body.error));
r = await call(ACC, '/admin/books/close', { month: lastMonth });
check('Accounts closes last month', r.status === 200 && r.body.closedThrough === lastMonth, JSON.stringify(r.body));
r = await call(ACC, '/admin/books/reopen', { month: lastMonth, reason: 'a late supplier bill' });
check('Accounts cannot reopen it', r.status === 403 && /Only the CEO/.test(r.body.error));
r = await call(CEO, '/admin/books/reopen', { month: lastMonth, reason: '' });
check('the CEO must say why', r.status === 400);

console.log('\n2. a closed month takes no new or changed ledger entry');
const old = new Date(now.getFullYear(), now.getMonth(), 0, 12).toISOString();
const inv = (number, over = {}) => ({ number, kind: 'invoice', partyType: 'b2c', customerName: 'Ahmed Raza',
  phone: '0300-1234567', dept: 'umrah', items: [{ title: 'Umrah', qty: 1, unitPkr: 300000 }], discountPkr: 0,
  discountPct: 0, marginPkr: 0, taxPkr: 0, paidPkr: 0, status: 'unpaid', createdBy: SALES, createdAt: old, ...over });
await db.doc('invoices/o1').set(inv('MF-INV-OLD-1'));
r = await call(SALES, '/admin/invoice-ledger', { id: 'o1' });
check('an invoice dated in the closed month is not posted', r.status === 409 && r.body.monthClosed === true && /is closed/.test(r.body.error), JSON.stringify(r.body));
check('and nothing was written', ![...db.store.keys()].some((k) => k.startsWith('finTxns/')));
await db.doc('invoices/n1').set(inv('MF-INV-NEW-1', { createdAt: now.toISOString() }));
r = await call(SALES, '/admin/invoice-ledger', { id: 'n1' });
check('an invoice of the open month posts', r.status === 200 && r.body.posted === true);
r = await call(CEO, '/admin/books/reopen', { month: lastMonth, reason: 'a late supplier bill' });
check('the CEO reopens it, and it is logged', r.status === 200 && r.body.closedThrough < lastMonth
  && [...db.store.values()].some((v) => v.action === 'books' && /Reopened/.test(v.summary)));
r = await call(SALES, '/admin/invoice-ledger', { id: 'o1' });
check('then the old invoice posts', r.status === 200);
await call(ACC, '/admin/books/close', { month: lastMonth });
await db.doc('invoices/o1').set(inv('MF-INV-OLD-1', { items: [{ title: 'Umrah', qty: 1, unitPkr: 250000 }] }));
r = await call(SALES, '/admin/invoice-ledger', { id: 'o1' });
check('once closed again its amount cannot be changed', r.status === 409 && db.store.get('finTxns/sale_o1').amountPkr === 300000);
await db.doc('invoices/o1').set(inv('MF-INV-OLD-1', { paidPkr: 0, notes: 'thanks' }));
r = await call(SALES, '/admin/invoice-ledger', { id: 'o1' });
check('but saving it unchanged is fine', r.status === 200);
r = await call(SALES, '/admin/books/settings', { accountsMayReopen: true });
check('only the CEO changes the safeguards', r.status === 403);
await call(CEO, '/admin/books/settings', { accountsMayReopen: true });
r = await call(ACC, '/admin/books/reopen', { month: lastMonth, reason: 'allowed by the CEO' });
check('when the CEO allows it, Accounts reopens', r.status === 200);

console.log('\n3. the history of a record');
r = await call(SALES, '/admin/record-history', { recordId: 'n1', number: 'MF-INV-NEW-1', kind: 'invoice',
  changes: [{ field: 'Total', from: 'Rs 300,000', to: 'Rs 280,000' }, { field: 'Notes', from: 'x', to: 'x' }] });
check('a change is recorded', r.status === 200);
r = await call(ACC, '/admin/record-history?id=n1');
const h = (r.body.entries || [])[0] || {};
check('with who, when, old and new; an unchanged field is dropped',
  h.by === SALES && h.byName === 'Sana' && !!h.at && h.changes.length === 1
  && h.changes[0].from === 'Rs 300,000' && h.changes[0].to === 'Rs 280,000', JSON.stringify(h));
r = await call(SALES, '/admin/record-history', { recordId: 'n1', changes: [], by: 'someone@else' });
check('an empty change is not recorded', r.status === 400);

console.log('\n4. changes over the limit wait for approval');
r = await call(SALES, '/admin/books');
check('the limit is Rs 1,000,000 until the CEO changes it', r.body.approvalLimitPkr === 1000000 && r.body.canApprove === false);
r = await call(SALES, '/admin/approvals', { type: 'discount', recordId: 'n1', amountPkr: 900000, summary: 'x' });
check('a change under the limit is not queued', r.status === 400);
r = await call(SALES, '/admin/approvals', { type: 'discount', recordId: 'n1', number: 'MF-INV-NEW-1',
  amountPkr: 1500000, summary: 'Discount of Rs 1,500,000 on MF-INV-NEW-1', payload: { discountPkr: 1500000 } });
const aid = r.body.id;
check('one over the limit is', r.status === 200 && !!aid);
const told = async (id) => (await db.doc(`notifications/${id}`).get()).data() || {};
let bell = await told(`approval_${aid}`);
check('the CEO and the managers are told at once, in no other bell', bell.event === 'approval.requested'
  && bell.dept === 'super' && bell.toEmail === '' && /PKR 1,500,000/.test(bell.title) && /asked by Sana/.test(bell.body)
  && bell.refPath === `approvals/${aid}`, JSON.stringify(bell));
const noBell = { ...db, collection: (n) => {
  if (n === 'notifications') throw new Error('the bell is down');
  return db.collection(n);
} };
const quiet = await sg.requestApproval(noBell, { email: SALES, name: 'Sana', department: 'sales' },
  { type: 'refund', recordId: 'n2', amountPkr: 1200000, summary: 'Refund of Rs 1,200,000' });
check('a notice that cannot be written does not undo the request', quiet.status === 200
  && (await db.doc(`approvals/${quiet.body.id}`).get()).data().status === 'pending', JSON.stringify(quiet));
r = await call(ACC, '/admin/approvals/decide', { id: aid, approve: true });
check('Accounts cannot approve', r.status === 403);
await db.doc(`staff/${SALES}`).set({ name: 'Sana', department: 'sales', role: 'systemAdmin', enabled: true });
r = await call(SALES, '/admin/approvals/decide', { id: aid, approve: true });
check('nobody approves their own request, even a manager', r.status === 403 && /your own/.test(r.body.error));
await db.doc(`staff/${SALES}`).set({ name: 'Sana', department: 'sales', enabled: true });
r = await call(SALES, '/admin/approvals/applied', { id: aid });
check('it cannot be applied before it is approved', r.status === 409);
r = await call(MGR, '/admin/approvals');
check('the manager sees it waiting', r.body.approvals.some((a) => a.id === aid && a.canDecide === true));
r = await call(MGR, '/admin/approvals/decide', { id: aid, approve: true, note: 'agreed with the agent' });
check('the manager approves', r.status === 200 && r.body.status === 'approved');
bell = await told(`approval_${aid}_answer`);
check('the one who asked hears the answer', bell.event === 'approval.decided' && bell.toEmail === SALES
  && bell.title === 'Approved: MF-INV-NEW-1' && /agreed with the agent/.test(bell.body), JSON.stringify(bell));
r = await call(CEO, '/admin/approvals/decide', { id: aid, approve: false });
check('a decision is made once', r.status === 409);
r = await call(ACC, '/admin/approvals/applied', { id: aid });
check('only the one who asked applies it', r.status === 409);
r = await call(SALES, '/admin/approvals/applied', { id: aid });
check('they get the approved change back', r.status === 200 && r.body.payload.discountPkr === 1500000);
r = await call(SALES, '/admin/approvals/applied', { id: aid });
check('and it cannot be used twice', r.status === 409);

console.log('\n4b. an approved request that will not be applied is put away');
{
  // The customer went elsewhere, or the invoice changed and the approval is
  // of no use. Approved and never applied, it counted as waiting for ever.
  const day = 86400000;
  r = await call(SALES, '/admin/approvals', { type: 'discount', recordId: 'MF-INV-NEW-2', number: 'MF-INV-NEW-2',
    amountPkr: 1200000, summary: 'Discount of Rs 1,200,000 on MF-INV-NEW-2' });
  const id = r.body.id;
  // A traveller chosen for that invoice, which was never saved, is held for it.
  await db.doc('postingRows/t1').set({ service: 'visa', state: 'posted', fields: { name: 'Bilal Aslam' },
    posting: { via: 'invoice', reserved: true, invoice: 'MF-INV-NEW-2', at: new Date(Date.now() - day).toISOString() } });
  const free = () => ta.releaseStale(db, { delete: () => null, arrayUnion: (x) => [x] });
  const state = async (as) => ((await call(as, '/admin/approvals')).body.approvals || []).find((a) => a.id === id)?.status;
  r = await call(SALES, '/admin/approvals/decide', { id, withdraw: true });
  check('not before it is approved: it waits for an answer', r.status === 409 && await state(SALES) === 'pending', JSON.stringify(r.body));
  await call(MGR, '/admin/approvals/decide', { id, approve: true });
  check('approved, it holds the traveller', await free() === 0);
  for (const [as, name] of [[ACC, 'Accounts'], [MGR, 'the manager'], [CEO, 'the CEO']]) {
    r = await call(as, '/admin/approvals/decide', { id, withdraw: true });
    check(`only the one who asked puts it away, not ${name}`, r.status === 403 && /Only the person who asked/.test(r.body.error)
      && await state(SALES) === 'approved', JSON.stringify(r));
  }
  r = await call(SALES, '/admin/approvals/decide', { id, withdraw: true });
  const kept = (await db.doc(`approvals/${id}`).get()).data();
  check('the one who asked puts it away', r.status === 200 && r.body.status === 'withdrawn' && kept.status === 'withdrawn', JSON.stringify(r.body));
  check('who approved it, and when it went, stay on it', kept.decidedBy === MGR && !!kept.decidedAt && !!kept.withdrawnAt, JSON.stringify(kept));
  check('it is told as put away to the one who asked, and to no approver any more',
    await state(SALES) === 'withdrawn' && await state(MGR) === undefined);
  check('the traveller is free again', await free() === 1 && !(await db.doc('postingRows/t1').get()).data().posting);
  r = await call(SALES, '/admin/approvals/decide', { id, withdraw: true });
  check('twice is said, not done again', r.status === 409 && /Already withdrawn/.test(r.body.error), JSON.stringify(r.body));
  r = await call(SALES, '/admin/approvals/applied', { id });
  check('and it cannot be applied any more', r.status === 409);
  r = await call(CEO, '/admin/approvals/decide', { id, approve: true });
  check('nor approved again', r.status === 409);
  // An answer never puts a request away, and putting away never answers one.
  r = await call(SALES, '/admin/approvals/decide', { id: aid, withdraw: true });
  check('an applied one stays applied', r.status === 409 && (await db.doc(`approvals/${aid}`).get()).data().status === 'applied');
  await db.doc('postingRows/t1').delete();
}

console.log('\n5. overdue invoices');
const ago = (d) => new Date(Date.now() - d * 86400000).toISOString();
await db.doc('invoices/d1').set(inv('MF-INV-D1', { createdAt: ago(40), customerName: 'Al Noor Travels', partyType: 'b2b', agentId: 'AG1', paidPkr: 100000, status: 'partial' }));
await db.doc('invoices/d2').set(inv('MF-INV-D2', { createdAt: ago(12), customerName: 'Al Noor Travels', partyType: 'b2b', agentId: 'AG1' }));
await db.doc('invoices/d3').set(inv('MF-INV-D3', { createdAt: ago(30), customerName: 'Paid Customer', paidPkr: 300000, status: 'paid' }));
await db.doc('invoices/d4').set(inv('MF-INV-D4', { createdAt: ago(2), customerName: 'New Customer' }));
await db.doc('invoices/d5').set(inv('MF-INV-D5', { createdAt: ago(30), customerName: 'Gone', status: 'cancelled' }));
r = await call(SALES, '/admin/overdue');
check('Sales does not see the list', r.status === 403);
r = await call(ACC, '/admin/overdue?days=7');
const ag = (r.body.parties || []).find((p) => p.name === 'Al Noor Travels');
check('the agent owes both invoices, oldest first', ag && ag.agent === true && ag.duePkr === 500000 && ag.oldestDays === 40
  && ag.invoices.map((i) => i.number).join() === 'MF-INV-D1,MF-INV-D2', JSON.stringify(ag));
check('paid, cancelled and recent invoices are not listed',
  !JSON.stringify(r.body).match(/MF-INV-D3|MF-INV-D4|MF-INV-D5/));

console.log('\n6. the nightly backup');
r = await call(CEO, '/admin/backups');
check('with no folder set it says so', r.status === 200 && r.body.configured === false);
check('and that Google Drive is not connected', r.body.drive && r.body.drive.connected === false && r.body.drive.at === '', JSON.stringify(r.body));
r = await call(CEO, '/admin/backups/run', {});
check('and a run is refused in words, with the next step', r.status === 503 && /Connect it in Documents/.test(r.body.error), JSON.stringify(r.body));
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'mfbk-'));
process.env.BACKUP_DIR = dir;
r = await call(ACC, '/admin/backups/run', {});
check('only the CEO runs one', r.status === 403);
r = await call(CEO, '/admin/backups/run', {});
check('the CEO runs one', r.status === 200 && r.body.records > 5 && /\.json\.gz$/.test(r.body.name), JSON.stringify(r.body));
const file = path.join(dir, r.body.name);
const parsed = JSON.parse(zlib.gunzipSync(fs.readFileSync(file)).toString());
check('the file is whole and holds the records', parsed.meta.format === 'mavensfly-backup-1'
  && parsed.data.invoices.n1.number === 'MF-INV-NEW-1' && !fs.readdirSync(dir).some((n) => n.endsWith('.part')));
r = await call(CEO, '/admin/backups');
check('it is listed', r.body.files.length === 1 && r.body.files[0].bytes > 100);
who = CEO;
const dl = await fetch(`http://127.0.0.1:${srv.address().port}/admin/backups/file?name=${r.body.files[0].name}`, { headers: { Authorization: 'Bearer x' } });
check('and downloads', dl.status === 200 && (await dl.arrayBuffer()).byteLength === fs.statSync(file).size);
r = await call(CEO, '/admin/backups/file?name=../../etc/passwd');
check('no other file can be asked for', r.status === 404);
for (let i = 1; i <= 4; i++) fs.writeFileSync(path.join(dir, `mavensfly-backup-2026-01-0${i}T2110.json.gz`), 'x');
fs.writeFileSync(path.join(dir, 'accounts.xlsx'), 'x');
const gone = path.join(dir, 'mavensfly-backup-2026-01-05T2110.json.gz');
fs.symlinkSync(path.join(dir, 'nowhere'), gone); // listed, and not there when it is looked at
r = await call(CEO, '/admin/backups');
check('a file that goes while the folder is read does not spoil the list', r.status === 200 && r.body.files.length === 5, JSON.stringify(r.body).slice(0, 200));
fs.unlinkSync(gone);
await sg.pruneBackups(3);
check('old backups are pruned to the number kept, and nothing else is touched', fs.readdirSync(dir).sort().join() === ['accounts.xlsx', 'mavensfly-backup-2026-01-03T2110.json.gz', 'mavensfly-backup-2026-01-04T2110.json.gz', path.basename(file)].join(), fs.readdirSync(dir).join());
fs.rmSync(dir, { recursive: true });
delete process.env.BACKUP_DIR;
{
  // The same buttons once the company Drive is connected.
  const g = fakeDrive();
  await db.doc('secrets/driveOauth').set({ refreshToken: 'rt', folders: {} });
  for (let i = 0; i < 300; i++) await db.doc(`inquiries/Z${i}`).set({ i });
  const meter = metered(db);
  let expired = false;
  const google = (url, init) => (expired && String(url).includes('/token')
    ? Promise.resolve(new Response('{"error":"invalid_grant"}', { status: 400 })) : g.fetch(url, init));
  // A server that has just started: it has no sign-in of Google's in hand.
  const start = () => {
    const app2 = createApp(meter, { log: { info() {}, warn() {}, error() {} }, driveFetch: google,
      auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) },
      docEnv: { DRIVE_OAUTH_CLIENT_ID: 'c', DRIVE_OAUTH_CLIENT_SECRET: 's', DRIVE_COMPANY_ACCOUNT: 'company@example.test' } });
    return new Promise((ok) => { const s = app2.listen(0, '127.0.0.1', () => ok(s)); });
  };
  let s2 = await start();
  const at = async (as, p, body) => { who = as; const x = await fetch(`http://127.0.0.1:${s2.address().port}${p}`, { headers: { Authorization: 'Bearer x', 'Content-Type': 'application/json' }, ...(body ? { method: 'POST', body: JSON.stringify(body) } : {}) }); return { status: x.status, body: await x.json() }; };
  r = await at(ACC, '/admin/backups/run', {});
  check('with Drive connected, still only the CEO', r.status === 403 && g.files.size === 0);
  r = await at(CEO, '/admin/backups/run', {});
  check('Back up now puts a copy in the company Drive', r.status === 200 && r.body.ok === true && g.files.size === 1, JSON.stringify(r.body));
  r = await at(CEO, '/admin/backups');
  check('and the CEO sees when, how many and where', r.body.drive.connected === true && r.body.drive.records > 5 && !!r.body.drive.at && r.body.drive.error === '' && /private/.test(r.body.drive.folder), JSON.stringify(r.body.drive));
  const good = r.body.drive.at;

  const both = fs.mkdtempSync(path.join(os.tmpdir(), 'mfbk-'));
  process.env.BACKUP_DIR = both;
  meter.reads = 0;
  r = await at(CEO, '/admin/backups/run', {});
  const packed = [...g.files.values()].at(-1).bytes;
  check('with a folder on the server too: one press, one reading, the same file in both places', r.status === 200 && g.files.size === 2 && fs.readdirSync(both).join() === r.body.name
    && fs.readFileSync(path.join(both, r.body.name)).equals(packed) && meter.reads < r.body.records * 1.5, `${meter.reads} reads for ${r.body.records} records ${JSON.stringify(r.body)}`);
  process.env.BACKUP_MAX_RECORDS = '100';
  meter.reads = 0;
  r = await at(CEO, '/admin/backups/run', {});
  check('above the limit it is refused before the reading, with the way that always works', r.status === 503 && /There are 3\d\d records, more than the 100/.test(r.body.error) && /Download full backup/.test(r.body.error) && meter.reads < 100, `${meter.reads} ${JSON.stringify(r.body)}`);
  delete process.env.BACKUP_MAX_RECORDS;
  delete process.env.BACKUP_DIR;
  fs.rmSync(both, { recursive: true });

  g.account = 'somebody@example.test';
  r = await at(CEO, '/admin/backups/run', {});
  check('nothing goes to the Drive of another account, and its address is not shown', r.status === 503 && /not the company's/.test(r.body.error) && g.files.size === 2 && !JSON.stringify(r.body).includes('@'), JSON.stringify(r.body));
  g.account = 'company@example.test';

  const folder = [...g.folders.values()].at(-1);
  folder.shared = true;
  r = await at(CEO, '/admin/backups/run', {});
  check('nor into a folder that other people can open', r.status === 503 && /Stop sharing it\./.test(r.body.error) && g.files.size === 2, JSON.stringify(r.body));
  r = await at(CEO, '/admin/backups');
  check('the CEO reads that it is shared for as long as it is', /is shared with other people\. Stop sharing it\.$/.test(r.body.drive.error), JSON.stringify(r.body.drive));
  folder.shared = false;
  r = await at(CEO, '/admin/backups');
  check('and once he has put that right, the step after it', /^Google Drive is ready now\. Press “Back up now”/.test(r.body.drive.error), JSON.stringify(r.body.drive));
  const { listCollections } = meter;
  meter.listCollections = async () => { throw new Error('8 RESOURCE_EXHAUSTED: Quota exceeded.'); };
  r = await at(CEO, '/admin/backups/run', {});
  meter.listCollections = listCollections;
  check('a database that gives no answer: the reason and the step are on the screen', r.status === 503 && /^The database has answered all it may for one day\. (Tomorrow after|After) 1 pm, press “Back up now”/.test(r.body.error), JSON.stringify(r.body));
  r = await at(CEO, '/admin/backups/run', {});
  check('and the next press makes the copy', r.status === 200 && g.files.size === 3 && (await at(CEO, '/admin/backups')).body.drive.error === '', JSON.stringify(r.body));

  s2.close();
  expired = true;
  s2 = await start();
  r = await at(CEO, '/admin/backups');
  check('an expired Google sign-in is said, with the date of the last good copy', r.body.drive.connected === false && r.body.drive.at >= good && /sign-in has expired. Connect it again in Documents/.test(r.body.drive.error), JSON.stringify(r.body.drive));
  s2.close();
}

console.log('\n7. WhatsApp from the company number');
check('local numbers get the country code', sg.waNumber('0300-1234567') === '923001234567'
  && sg.waNumber('+92 300 1234567') === '923001234567' && sg.waNumber('12') === '');
r = await call(SALES, '/admin/whatsapp/send', { to: '0300-1234567', message: 'Your invoice' });
check('not set up: said so, so the console opens WhatsApp instead', r.status === 503 && r.body.configured === false);
process.env.META_WHATSAPP_PHONE_NUMBER_ID = '111';
process.env.META_WHATSAPP_ACCESS_TOKEN = 'secret-token';
const calls = [];
const ok = async (url, o) => { calls.push({ url, o }); return { ok: true, status: 200, json: async () => (url.endsWith('/media') ? { id: 'M1' } : { messages: [{ id: 'wamid.1' }] }) }; };
let s = await sg.sendWhatsapp({ to: '0300-1234567', message: 'Your invoice MF-INV-1' }, ok);
check('a text goes to the Graph API with the number in full', s.status === 200 && s.body.id === 'wamid.1'
  && calls[0].url === 'https://graph.facebook.com/v23.0/111/messages' && JSON.parse(calls[0].o.body).to === '923001234567'
  && calls[0].o.headers.Authorization === 'Bearer secret-token');
calls.length = 0;
s = await sg.sendWhatsapp({ to: '0300-1234567', message: 'Invoice', pdfBase64: Buffer.from('%PDF-1.4').toString('base64'), filename: 'inv.pdf' }, ok);
check('a PDF is uploaded, then sent as a document', s.status === 200 && calls[0].url.endsWith('/111/media')
  && JSON.parse(calls[1].o.body).document.id === 'M1' && JSON.parse(calls[1].o.body).document.filename === 'inv.pdf');
const bad = (status, code) => async () => ({ ok: false, status, json: async () => ({ error: { code, message: 'RAW secret-token detail' } }) });
s = await sg.sendWhatsapp({ to: '0300-1234567', message: 'x' }, bad(401, 190));
check('a bad key is explained, never the provider\'s raw error', s.status === 502 && /key is wrong/.test(s.body.error) && !/RAW|secret/.test(JSON.stringify(s.body)));
s = await sg.sendWhatsapp({ to: '0300-1234567', message: 'x' }, bad(400, 131047));
check('a closed 24-hour window is explained', /24 hours/.test(s.body.error));
s = await sg.sendWhatsapp({ to: '12', message: 'x' }, ok);
check('a number without a country code is refused', s.status === 400);

srv.close();
console.log(`\nsafeguards: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
