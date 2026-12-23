/**
 * Delete (owner, 22 Dec): the CEO removes imported traveller rows from
 * the Posting Center in bulk; every other login is refused; a posted
 * row never goes; a copy of each removed row lands in postingRowsBin.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/postingdelete.test.mjs
 *
 * The owner login's address is read at run time from the console's own
 * list (kSuperAdminEmails) and the rules' isSuperAdmin(), as the
 * boardwrites rig does; it is never printed: every line says "owner".
 */
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const sp = require('../../functions/service-posting.js');
const { createApp } = require('../../server/app.js');
const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

// ── The owner login, from the console's own list ───────────────────────
const quoted = (text) => [...text.matchAll(/'([^'\s]+@[^'\s]+)'/g)].map((m) => m[1]);
const providers = readFileSync(`${ROOT}/lib/features/admin/admin_providers.dart`, 'utf8');
const consoleBlock = /const kSuperAdminEmails = \[([\s\S]*?)\];/.exec(providers);
const rules = readFileSync(`${ROOT}/firestore.rules`, 'utf8');
const rulesBlock = /function isSuperAdmin\(\) \{([\s\S]*?)\n\s*\}/.exec(rules);
const consoleOwners = consoleBlock ? quoted(consoleBlock[1]) : [];
const rulesOwners = rulesBlock ? quoted(rulesBlock[1]) : [];
const OWNER = consoleOwners.find((a) => rulesOwners.includes(a)) || '';

console.log('\npostingdelete — the CEO deletes traveller rows, nobody else');
check('an owner login is known to the console and the rules alike', OWNER !== '');

const db = memDb();
let who = '';
const app = createApp(db, { log: { info() {}, warn() {}, error() {} },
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
const ACCOUNTS = 'accounts.desk@example.test';
const VISA = 'visa.desk@example.test';
const staff = (email, department, perms) => db.doc(`staff/${email}`).set({
  name: email, department, enabled: true, permsConfigured: true,
  perms: Object.fromEntries(perms.map((p) => [p, true])) });
await staff(ACCOUNTS, 'accounts', ['accounts.view', 'accounts.post']);
await staff(VISA, 'visas', ['bookings.view', 'bookings.update']);

const row = (id, service, extra = {}) => db.doc(`postingRows/${id}`).set({
  service, state: 'imported', line: 2,
  fields: { name: `Traveller ${id}`, passportNumber: `AB00000${id}`, visaType: 'Umrah', salePkr: 45000 },
  importedAt: '2026-12-22T03:00:00Z', source: 'hotel.xlsx', ...extra });
await row('r1', 'visa');
await row('r2', 'visa', { state: 'failed', errors: ['Passport number is missing.'] });
await row('r3', 'visa', { state: 'rejected', rejectedBy: VISA });
await row('r4', 'visa', { posting: { invoice: 'MF-INV-20261222-0001', ref: 'MF-PST-20261222-0001' } });
await row('r5', 'hotel');
const has = async (path) => (await db.doc(path).get()).exists;

console.log('\n1. who may delete');
{
  const v = await call(VISA, '/admin/posting/delete', { ids: ['r1'] });
  check('a service desk that may import is refused', v.status === 403 && await has('postingRows/r1'));
  const a = await call(ACCOUNTS, '/admin/posting/delete', { ids: ['r1'] });
  check('Accounts, who may post, is refused too', a.status === 403 && await has('postingRows/r1'));
  check('the refusal says who may', /CEO/.test(String(a.body.error || '')));
  const rowsA = await call(ACCOUNTS, '/admin/posting/rows?service=visa');
  check('the board tells Accounts it cannot delete', rowsA.status === 200 && rowsA.body.canDelete === false);
  const rowsO = await call(OWNER, '/admin/posting/rows?service=visa');
  check('the board tells the owner it can', rowsO.status === 200 && rowsO.body.canDelete === true);
  check('the board still says who may import and post',
    rowsO.body.canImport === true && rowsO.body.canPost === true && rowsA.body.canPost === true);
}

const binCopies = async (rowId) => (await db.collection('postingRowsBin')
  .where('rowId', '==', rowId).get()).docs.map((d) => d.data());
const activity = async () => (await db.collection('activity').get()).docs
  .map((d) => d.data()).filter((a) => a.action === 'Traveller rows deleted');

console.log('\n2. what goes and what stays');
{
  const empty = await call(OWNER, '/admin/posting/delete', { ids: [] });
  check('nothing ticked is a 400, not a delete', empty.status === 400
    && /Tick at least one row/.test(String(empty.body.error)));
  const tooMany = await call(OWNER, '/admin/posting/delete',
    { ids: Array.from({ length: sp.MAX_ROWS + 1 }, (_, i) => `x${i}`) });
  check('more than the cap in one call is refused with words that say so',
    tooMany.status === 400 && /At most 2000 rows/.test(String(tooMany.body.error))
    && await has('postingRows/r1'));
  const r = await call(OWNER, '/admin/posting/delete', { ids: ['r1', 'r2', 'r3', 'r4', 'nope', 'r1'] });
  check('imported, failed and rejected rows go; the posted one and the unknown one stay',
    r.status === 200 && r.body.done === 3 && r.body.skipped === 2 && r.body.posted === 1,
    JSON.stringify(r.body));
  check('the three are gone from the Posting Center',
    !(await has('postingRows/r1')) && !(await has('postingRows/r2')) && !(await has('postingRows/r3')));
  check('the posted row is untouched', await has('postingRows/r4')
    && (await db.doc('postingRows/r4').get()).data().posting.invoice === 'MF-INV-20261222-0001');
  const bin = (await binCopies('r2'))[0] || {};
  check('a copy of each removed row is in the bin, whole, with who and when',
    (await binCopies('r1')).length === 1 && (await binCopies('r3')).length === 1
    && bin.service === 'visa' && bin.state === 'failed' && bin.rowId === 'r2'
    && bin.fields && bin.fields.passportNumber === 'AB00000r2'
    && bin.deletedBy === OWNER && /^2026-/.test(String(bin.deletedAt || ''))
    && bin.deletedFrom === 'postingRows');
  check('the posted row has no copy in the bin: nothing was removed', (await binCopies('r4')).length === 0);
  const logged = await activity();
  check('one activity line says what was deleted, by whom, in both the server\'s and the console\'s words',
    logged.length === 1 && logged[0].user === OWNER && logged[0].module === 'posting'
    && logged[0].byEmail === OWNER && logged[0].summary === logged[0].detail
    && logged[0].dept === 'super' && /^2026-\d\d-\d\d$/.test(String(logged[0].day))
    && /3 deleted from the Posting Center, 1 posted kept, 1 not found/.test(logged[0].detail)
    && /r1, r2, r3, r4, nope/.test(logged[0].detail), JSON.stringify(logged));
  const again = await call(OWNER, '/admin/posting/delete', { ids: ['r1'] });
  check('deleting a gone row again removes nothing and says so',
    again.status === 200 && again.body.done === 0 && again.body.skipped === 1 && again.body.posted === 0
    && (await activity()).length === 1);
  // The same traveller imported again under the same row id and
  // deleted again: the first copy stays beside the second.
  await row('r1', 'visa', { agentId: 'AG9', agentName: 'Second Import Travels' });
  const twice = await call(OWNER, '/admin/posting/delete', { ids: ['r1'] });
  const copies = await binCopies('r1');
  check('a re-imported row deleted again keeps both copies in the bin',
    twice.body.done === 1 && copies.length === 2
    && copies.some((c) => !c.agentId) && copies.some((c) => c.agentId === 'AG9'));
  const hotel = await call(OWNER, '/admin/posting/delete', { ids: ['r5'] });
  check('the owner sees every service, so a hotel row goes too',
    hotel.status === 200 && hotel.body.done === 1 && !(await has('postingRows/r5')));
  const board = await call(OWNER, '/admin/posting/rows?service=visa');
  check('the visa board now lists only the posted row',
    board.status === 200 && board.body.rows.length === 1 && board.body.rows[0].id === 'r4');
}

console.log('\n3. a row posted before the delete reads it stays');
{
  // Honest scope: the in-memory database has no version check on
  // commit, so this does NOT prove the race protection. That guarantee
  // is Firestore's serializable transaction (the route reads, decides
  // and deletes inside one db.runTransaction per slice) and is not
  // tested here. What this proves is the decision input: a posting
  // that lands before the delete's read keeps the row, with no copy
  // in the bin and the row counted as posted.
  await row('r6', 'visa');
  const posting = db.runTransaction(async (tx) => {
    const ref = db.doc('postingRows/r6');
    const s = await tx.get(ref);
    tx.update(ref, { posting: { ...(s.data().posting || {}), invoice: 'MF-INV-20261222-0002', ref: 'MF-PST-20261222-0002' } });
  });
  const del = call(OWNER, '/admin/posting/delete', { ids: ['r6'] });
  await posting;
  const out = await del;
  check('the row posted before the read is kept and counted as posted',
    out.status === 200 && out.body.done === 0 && out.body.posted === 1 && await has('postingRows/r6')
    && (await binCopies('r6')).length === 0, JSON.stringify(out.body));
}

srv.close();
console.log(`\n${pass} ok, ${fail} failed`);
process.exit(fail ? 1 : 0);
