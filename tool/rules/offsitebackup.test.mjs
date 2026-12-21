/**
 * The nightly copy in the company Google Drive (a fake one here) and in the
 * server's own folder: one good copy a night, private, whole, never deleted
 * from the Drive, never paid for twice, and a plain sentence with a next
 * step for the CEO when there is none.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/offsitebackup.test.mjs
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';
import { fakeDrive } from './fake-drive.mjs';
import { memDb, metered } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const dv = require('../../functions/document-vault.js');
const ob = require('../../functions/offsite-backup.js');
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => { if (cond) { pass++; console.log(`  ok    ${name}`); } else { fail++; console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); } };
const HOUR = 3600 * 1000;
const MB = 1024 * 1024;
for (const k of ['BACKUP_DIR', 'BACKUP_MAX_RECORDS']) delete process.env[k];
// A temporary folder of this rig's own: what others leave in the shared one is not its business.
process.env.TMPDIR = fs.mkdtempSync(path.join(os.tmpdir(), 'obrig-'));
const left = () => fs.readdirSync(os.tmpdir()).filter((n) => n.startsWith('mfly-backup-'));
const read = (p) => fs.readFileSync(new URL(`../../${p}`, import.meta.url), 'utf8');

/** A database, a Drive and the copy between them. `state` is what the server says of the Drive. */
async function office(records = {}) {
  const g = fakeDrive();
  const creds = { clientId: 'c', clientSecret: 's', refreshToken: 'r', folders: {} };
  const drive = dv.createDrive({ loadCreds: async () => creds, saveFolders: async (m) => { creds.folders = { ...creds.folders, ...m }; }, fetchImpl: (...a) => g.fetch(...a) });
  const db = memDb();
  for (const [p, d] of Object.entries(records)) await db.doc(p).set(d);
  const o = { g, drive, db, waits: [], state: { connected: true, state: 'connected' } };
  o.run = (opts = {}) => ob.runDriveBackup(o.metered || db, { drive, driveState: async () => o.state, wait: async (ms) => { o.waits.push(ms); }, ...opts });
  o.saved = async () => (await db.doc(ob.STATE).get()).data() || {};
  o.shown = (now) => ob.backupState(db, async () => o.state, now);
  o.copies = () => [...g.files.values()];
  o.folder = () => [...g.folders.values()].at(-1);
  return o;
}
/** Runs the hours the schedule tries: 2:20 to 6:20 am in Lahore. */
const lahore = (day, h, m = 0) => new Date(Date.UTC(2026, 11, day, h - 5, m));
const night = async (o, day) => { const out = []; for (let h = 2; h <= 6; h++) out.push(await o.run({ now: lahore(day, h, 20) })); return out; };

const o = await office({ 'invoices/I1': { number: 'MF-INV-1', totalPkr: 300000 },
  'finTxns/T1': { voucher: 'sale', amountPkr: 300000 },
  'confirmedBookings/B1/timeline/e1': { what: 'Confirmed' },
  'secrets/smtp': { pass: 'never-in-the-file' } });
const { g, db, run, saved } = o;
const T0 = new Date('2026-12-21T21:20:00.000Z'); // 2:20 am in Lahore
const day = (n) => new Date(+T0 + 24 * n * HOUR);

console.log('\n1. while Drive is not connected');
o.state = { connected: false, state: 'notConnected' };
let r = await run({ now: T0 });
check('nothing is sent and the reason is in words, with what to do', r.ok === false && r.error === 'Google Drive is not connected. Connect it in Documents.' && g.files.size === 0, r.error);
check('the next try is not held up', (await saved()).busySince === '' && !(await saved()).at && !(await saved()).readAt);

console.log('\n2. a good copy');
o.state = { connected: true, state: 'connected' };
let modes = null;
const { open } = o.drive;
o.drive.open = async (x) => { const d = path.join(os.tmpdir(), left()[0]); modes = [d, path.join(d, fs.readdirSync(d)[0])].map((f) => (fs.statSync(f).mode & 0o777).toString(8)).join(); return open(x); };
r = await run({ now: T0 });
o.drive.open = open;
const [first] = o.copies();
const folder = [...g.folders.entries()];
check('one file goes to its own folder at the top of the Drive', r.ok === true && g.files.size === 1 && folder.length === 1 && folder[0][1].name === 'MavensFLY backups (private)' && folder[0][1].parents === undefined && first.parents.join() === folder[0][0], JSON.stringify(r));
const inside = JSON.parse(zlib.gunzipSync(first.bytes).toString());
check('it holds the records, nested ones too, and no password', inside.data.invoices.I1.totalPkr === 300000 && inside.data['nested.timeline']['confirmedBookings/B1/timeline/e1'].what === 'Confirmed' && !JSON.stringify(inside).includes('never-in-the-file'));
const s1 = await saved();
check('when, how many and how large is remembered', s1.at === T0.toISOString() && s1.records === r.records && s1.bytes === first.bytes.length && s1.error === '' && s1.name === first.name);
check('it is in the activity log', [...db.store.values()].some((v) => v.action === 'Backup copied to Google Drive'));
check('while it waits on the server, only the server can open it: folder 700, file 600', modes === '700,600', String(modes));
check('nothing is left on the server', left().length === 0);

console.log('\n3. one a night');
r = await run({ now: new Date(+T0 + 2 * HOUR) });
check('the same night is left alone', r.skipped === 'done' && g.files.size === 1);
r = await run({ now: new Date(+T0 + 3 * HOUR), force: true, by: 'ceo@example.test' });
check('the CEO can ask for one more', r.ok === true && g.files.size === 2);
r = await run({ now: day(1) });
check('the next night has its own copy', r.ok === true && g.files.size === 3);

console.log('\n4. when something goes wrong');
await db.doc('bookingFiles/big').set({ data: crypto.randomBytes(9_000_000).toString('base64') });
g.dropAfter = 1;
r = await run({ now: day(2) });
const big = o.copies().at(-1);
check('a line that goes dead half-way is picked up where it stopped', r.ok === true && g.files.size === 4 && big.bytes.length === r.bytes && JSON.parse(zlib.gunzipSync(big.bytes).toString()).data.bookingFiles.big.data.length === 12_000_000, JSON.stringify(r));
await db.doc('bookingFiles/big').delete();
const good = (await saved()).at;
g.full = true;
r = await run({ now: day(3) });
check('a Drive that fills up is said in words', r.ok === false && r.error === 'The company Google Drive is full. Free some space in it.', r.error);
check('and the last good copy is still known', (await saved()).at === good && (await saved()).error === r.error);
g.full = false;
g.folders.get(folder[0][0]).shared = true;
r = await run({ now: day(4) });
check('a folder shared with somebody gets no copy, and its name is said', r.ok === false && /“MavensFLY backups \(private\)” in Google Drive is shared with other people\. Stop sharing it\./.test(r.error) && g.files.size === 4, r.error);
g.folders.get(folder[0][0]).shared = false;
g.folders.get(folder[0][0]).trashed = true;
r = await run({ now: new Date(+day(4) + HOUR) });
check('nothing was read for that, so the next hour tries again; a folder thrown away is made again', r.ok === true && g.folders.size === 2 && o.copies().at(-1).parents.join() === [...g.folders.keys()].at(-1), JSON.stringify(r));
g.spoil = true;
r = await run({ now: day(5) });
check('a copy that Drive holds differently is not called good', r.ok === false && /not the same/.test(r.error) && (await saved()).at === new Date(+day(4) + HOUR).toISOString());
g.spoil = false;
await db.doc(ob.STATE).set({ busySince: new Date(+day(6) - 5 * 60000).toISOString() }, { merge: true });
r = await run({ now: day(6) });
check('two servers side by side make one copy', r.skipped === 'busy');
r = await run({ now: new Date(+day(6) + HOUR) });
check('a server that died before it began to read does not block the next hour', r.ok === true);
const list = db.listCollections;
db.listCollections = async () => { throw new Error('8 RESOURCE_EXHAUSTED: Quota exceeded.'); };
let thrown = '';
try { await run({ now: day(8), force: true }); } catch (e) { thrown = String(e); }
db.listCollections = list;
check('a database that stops answering is reported to the scheduler, and tried again later', /RESOURCE_EXHAUSTED/.test(thrown) && (await saved()).busySince === '' && (await saved()).error === 'The database has answered all it may today. Try again after 1 pm.', (await saved()).error);
check('nothing is left on the server', left().length === 0);
check('nothing in the Drive was ever deleted', g.deleted === 0);

console.log('\n5. what a night costs');
{
  const many = {};
  for (let i = 0; i < 300; i++) many[`${['finTxns', 'invoices', 'inquiries'][i % 3]}/D${i}`] = { n: i };
  for (let i = 0; i < 100; i++) many[`inquiries/D2/notes/N${i}`] = { text: 'x' };
  const c = await office(many);
  c.metered = metered(c.db);
  const cost = async (d) => { c.metered.reads = 0; const out = await night(c, d); return { reads: c.metered.reads, out }; };
  c.state = { connected: true, state: 'full' };
  let n = await cost(1);
  check('a Drive that says it is full: five tries, no record read', n.reads < 15 && n.out.every((x) => !x.ok && /is full\. Free some space/.test(x.error)) && c.g.files.size === 0, `${n.reads} reads`);
  c.state = { connected: true, state: 'unreachable' };
  const quiet = await c.run({ now: lahore(2, 1, 20) });
  c.state = { connected: true, state: 'connected', free: 100 * MB };
  check('a Drive that does not answer at first: nothing was read, so the next hour has its try', /could not be reached/.test(quiet.error) && !(await c.saved()).readAt);
  n = await cost(2);
  const whole = n.reads;
  check('a good night reads every record once', n.out[0].ok && n.out[0].records === 401 && whole > 400 && whole < 460, `${whole} reads for ${n.out[0].records} records`);
  const { bytes } = await c.saved();
  c.state.free = Math.floor(1.19 * bytes);
  n = await cost(3);
  check('less room than the last copy and a fifth more: refused before a record is read', n.reads < 15 && n.out.every((x) => /too little space left for a copy\. Free some space/.test(x.error)), `${n.reads} reads, ${n.out[0].error}`);
  c.state.free = Math.ceil(1.21 * bytes);
  check('with that much room the copy is made', (await night(c, 4))[0].ok === true);
  c.state.free = 100 * MB;
  c.g.full = true;
  n = await cost(5);
  check('a failure after the reading is not read again that night', n.reads < whole + 10 && !!n.out[0].error && n.out.slice(1).every((x) => x.skipped === 'done'), `${n.reads} reads`);
  const morning = (await c.shown(lahore(5, 10))).drive;
  check('and the CEO sees it, with the last good copy', morning.error === n.out[0].error && morning.at === lahore(4, 2, 20).toISOString(), JSON.stringify(morning));
  c.g.full = false;
  c.state.free = null;
  check('the next night tries again, and an account without a limit has room', (await night(c, 6))[0].ok === true);

  process.env.BACKUP_MAX_RECORDS = '350'; // more than the 300 at the top, fewer than all
  n = await cost(7);
  const { counted } = await c.saved();
  check('records kept inside others count towards the limit, and nothing is read above it', counted > 400 && n.reads < 5 * 25 && n.out.every((x) => !x.ok) && c.g.files.size === 3, `${n.reads} reads, ${counted} counted`);
  check('the sentence names the number, the limit and the way that always works', n.out[0].error === `There are ${counted} records, more than the 350 an automatic copy may read. Use “Download full backup” in Settings: it always works.`, n.out[0].error);
  r = await c.run({ now: lahore(7, 11), force: true });
  check('“Back up now” respects the same limit', r.ok === false && r.error === n.out[0].error && c.g.files.size === 3);
  delete process.env.BACKUP_MAX_RECORDS;
  const holding = (size) => ({ ...c.db, collection: (name) => (name === 'finTxns' ? { count: () => ({ get: async () => ({ data: () => ({ count: size }) }) }) } : c.db.collection(name)) });
  r = await ob.runDriveBackup(holding(25001), { drive: c.drive, driveState: async () => c.state, now: lahore(8, 2, 20) }).catch((e) => ({ error: `read on: ${e.message}` }));
  check('the limit is 25,000 records', ob.MAX_RECORDS === 25000 && /more than the 25,000 an automatic copy may read/.test(r.error), r.error);
  check('and the description of the server settings says the same', /`BACKUP_MAX_RECORDS`[^\n]*25,000/.test(read('docs/COOLIFY_MIGRATION.md')));
  const before = (await c.saved()).readAt;
  const silent = { ...c.db, collectionGroup: (name) => (name === 'files' ? { count: () => ({ get: async () => { throw new Error('8 RESOURCE_EXHAUSTED'); } }) } : c.db.collectionGroup(name)) };
  r = await ob.runDriveBackup(silent, { drive: c.drive, driveState: async () => c.state, now: lahore(9, 2, 20) }).catch((e) => ({ error: String(e) }));
  check('a kind that cannot be counted is not taken for none: nothing is read', /RESOURCE_EXHAUSTED/.test(r.error) && (await c.saved()).readAt === before, r.error);
}

console.log('\n6. a copy made by hand never takes the next night\'s');
for (const [h, m] of [[9, 30], [11, 0], [15, 0], [23, 30]]) {
  const c = await office({ 'invoices/I1': { n: 1 } });
  await night(c, 22);
  r = await c.run({ now: lahore(22, h, m), force: true });
  const made = [];
  for (const d of [23, 24]) made.push((await night(c, d)).filter((x) => x.ok).length);
  check(`by hand at ${h}:${String(m).padStart(2, '0')}: one copy the next night, one the night after`, r.ok === true && made.join() === '1,1', made.join());
}
{
  const c = await office({ 'invoices/I1': { n: 1 } });
  await c.db.doc(ob.STATE).set({ at: '2027-06-01T00:00:00.000Z', readAt: '2027-06-01T00:00:00.000Z' });
  check('a clock that was once wrong does not stop the copies', (await c.run({ now: T0 })).ok === true);
}

console.log('\n7. sending');
{
  const c = await office({ 'invoices/I1': { n: 1 } });
  c.g.deaf = true;
  r = await Promise.race([c.run({ now: T0 }), new Promise((ok) => { setTimeout(() => ok({ error: 'still running' }), 5000); })]);
  check('a Drive that keeps nothing of what it is sent: five waits, each longer, then it stops', r.ok === false && c.waits.join() === '2000,8000,18000,32000,50000' && /too busy\. Press/.test(r.error) && /keeps nothing/.test(r.why.drive), `${JSON.stringify(r)} ${c.waits}`);
  c.g.deaf = false;
  const real = c.g.fetch;
  let down = 2;
  c.g.fetch = async (u, i) => (String(u).includes('uploadType=resumable') && down-- > 0 ? new Response('{}', { status: 503 }) : real(u, i));
  c.waits.length = 0;
  r = await c.run({ now: day(1) });
  check('a Drive that is busy for a moment after the reading does not cost the night', r.ok === true && c.waits.length === 2, JSON.stringify(r));
}

console.log('\n8. only the company sees it');
{
  const c = await office({ 'finTxns/T1': { n: 1 }, 'invoices/I1': { passport: 'ZZ0000001' } });
  await c.run({ now: T0 });
  const { collection } = c.db;
  // Shared once the invoices are being read, minutes after the first look at the folder.
  c.db.collection = (name) => { const q = collection(name); return name !== 'invoices' ? q : { ...q, orderBy: (f) => { c.folder().shared = true; return q.orderBy(f); } }; };
  r = await c.run({ now: day(1) });
  c.db.collection = collection;
  check('a folder shared while the database was being read gets nothing', r.ok === false && c.g.files.size === 1 && /“MavensFLY backups \(private\)”.*Stop sharing it\./.test(r.error), r.error);
  c.folder().shared = false;
  const { open: opens } = c.drive;
  c.drive.open = async (x) => { c.folder().shared = true; return opens(x); };
  r = await c.run({ now: day(2) });
  c.drive.open = opens;
  check('shared while the copy was going in: a failure the CEO sees, with the folder\'s name', r.ok === false && /“MavensFLY backups \(private\)” in Google Drive was shared while a copy was going into it.*Stop sharing the folder\./.test(r.error) && (await c.shown(day(2))).drive.error === r.error && (await c.saved()).at === T0.toISOString(), r.error);
  c.folder().shared = false;
  for (const [state, words] of [['otherAccount', /an account that is not the company's\. Connect the company account in Documents\./], ['unknownAccount', /did not say whose Drive this is\. Connect the company account again/]]) {
    c.state = { connected: true, state };
    const files = c.g.files.size;
    r = await c.run({ now: day(3), force: true });
    check(`${state}: nothing is sent, nothing is read, no address is shown`, r.ok === false && words.test(r.error) && c.g.files.size === files && !JSON.stringify([r, await c.saved()]).includes('@') && (await c.saved()).readAt === day(2).toISOString(), r.error);
  }
}

console.log('\n9. what an interrupted copy leaves on the server');
{
  const c = await office({ 'invoices/I1': { n: 1 } });
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'folder-'));
  const NAME = 'mavensfly-backup-2026-12-20T2120.json.gz';
  const put = (d, name, hours) => { fs.mkdirSync(d, { recursive: true }); const f = path.join(d, name); fs.writeFileSync(f, 'ZZ0000001'); const t = new Date(Date.now() - hours * HOUR); fs.utimesSync(f, t, t); fs.utimesSync(d, t, t); return f; };
  const tmp = (n) => path.join(os.tmpdir(), n);
  const gone = [put(tmp('mfly-backup-AAAAA1'), `${NAME}.part`, 2), put(tmp('mfly-backup-AAAAA2'), NAME, 2), put(dir, `${NAME}.part`, 2)];
  const stay = [put(tmp('mfly-backup-AAAAA3'), `${NAME}.part`, 0.2), put(tmp('mfly-backup-AAAAA4'), 'somebody-elses.txt', 2), put(tmp('mfly-backup-notes'), NAME, 2), put(tmp('other'), `${NAME}.part`, 2), put(dir, 'mavensfly-backup-2026-12-21T2110.json.gz.part', 0.2), put(dir, 'report.pdf.part', 2), put(dir, NAME, 2)];
  process.env.BACKUP_DIR = dir;
  r = await c.run({ now: T0 });
  check('its folder and its half-written files are gone after the next copy', r.ok === true && gone.every((f) => !fs.existsSync(f)) && !fs.existsSync(tmp('mfly-backup-AAAAA1')), gone.filter((f) => fs.existsSync(f)).join());
  check('a copy that may still be running, other files and finished copies stay', stay.every((f) => fs.existsSync(f)), stay.filter((f) => !fs.existsSync(f)).join());
  delete process.env.BACKUP_DIR;
  for (const n of [...left(), 'other']) fs.rmSync(tmp(n), { recursive: true, force: true });
}

console.log('\n10. the server\'s own folder as well');
{
  const many = {};
  for (let i = 0; i < 200; i++) many[`invoices/D${i}`] = { n: i };
  const c = await office(many);
  c.metered = metered(c.db);
  const dir = path.join(os.tmpdir(), 'backups');
  process.env.BACKUP_DIR = dir;
  c.metered.reads = 0;
  r = await c.run({ now: T0 });
  const file = path.join(dir, r.name);
  check('one reading, one file, both places', r.ok === true && c.metered.reads < 260 && fs.readFileSync(file).equals(c.copies()[0].bytes), `${c.metered.reads} reads`);
  check('the folder is closed to other users, 700, and its files are, 600', (fs.statSync(dir).mode & 0o777) === 0o700 && (fs.statSync(file).mode & 0o777) === 0o600);
  c.folder().shared = true;
  r = await c.run({ now: day(1) });
  check('when only the Drive fails, the server still has its copy, and that is what is said', r.ok === false && fs.readdirSync(dir).length === 2 && c.g.files.size === 1 && /^The copy is on the server, but not in Google Drive\. The folder “/.test(r.error), r.error);
  let shown = await c.shown(day(1));
  check('and only the Drive is shown with a fault', shown.error === undefined && /Stop sharing it/.test(shown.drive.error) && shown.files[0].at === day(1).toISOString(), JSON.stringify(shown));
  c.folder().shared = false;
  fs.rmSync(dir, { recursive: true });
  fs.writeFileSync(dir, 'a file where the folder should be');
  r = await c.run({ now: day(2) });
  shown = await c.shown(day(2));
  check('when only the folder fails, the Drive still has its copy', r.ok === false && c.g.files.size === 2 && /^The copy is in Google Drive, but not on the server\. .*Tell the developer\.$/.test(r.error), r.error);
  check('and only the folder is shown with a fault', shown.drive.error === '' && /Tell the developer\.$/.test(shown.error), JSON.stringify(shown));
  check('the log is told what the system said', /EEXIST|ENOTDIR/.test(r.why.server), JSON.stringify(r.why));
  fs.rmSync(dir);
  c.state = { connected: false, state: 'notConnected' };
  r = await c.run({ now: day(3) });
  check('without Drive the folder alone is enough', r.ok === true && fs.readdirSync(dir).length === 1 && left().length === 0);
  for (let i = 1; i <= 5; i++) fs.writeFileSync(path.join(dir, `mavensfly-backup-2026-01-0${i}T2120.json.gz`), 'x');
  await require('../../functions/safeguards.js').pruneBackups(3);
  check('the newest are kept, the older ones go', fs.readdirSync(dir).sort().join() === `mavensfly-backup-2026-01-04T2120.json.gz,mavensfly-backup-2026-01-05T2120.json.gz,${r.name}`, fs.readdirSync(dir).join());
  delete process.env.BACKUP_DIR;
}

console.log('\n11. what the CEO is told');
{
  const c = await office({ 'invoices/I1': { n: 1 } });
  const told = async (state, fields, now = day(1)) => { c.state = state; await c.db.doc(ob.STATE).set({ busySince: '', at: '', error: '', cause: '', serverAt: '', serverError: '', ...fields }); return c.shown(now); };
  const ok = { connected: true, state: 'connected', since: '2026-12-01T09:00:00.000Z' };
  const at = T0.toISOString();
  const errors = [];
  const says = async (name, words, ...given) => { const s = (await told(...given)).drive.error; errors.push(s); check(name, words.test(s), s); };
  check('Drive was never set up: not a fault', (await told({ connected: false, state: 'notConnected' }, { error: 'x', cause: 'notConnected' })).drive.error === '');
  check('a good copy: no fault', (await told(ok, { at })).drive.error === '');
  await says('Drive was disconnected after a good copy', /not connected\. Connect it in Documents\.$/, { connected: false, state: 'notConnected' }, { at });
  await says('the Google sign-in has expired', /sign-in has expired\. Connect it again in Documents\.$/, { connected: true, state: 'expired' }, { at });
  check('and the date of the last good copy goes with it', (await told({ connected: true, state: 'expired' }, { at })).drive.at === at);
  await says('the Drive is full', /is full\. Free some space in it\.$/, { connected: true, state: 'full' }, { at });
  await says('the Drive has too little room for the next copy', /too little space left/, { ...ok, free: 100 }, { at, bytes: 100 });
  await says('another Google account', /not the company's\. Connect the company account/, { connected: true, state: 'otherAccount' }, { at });
  await says('connected again: the old reason is not repeated', /^Google Drive is ready again\. Press “Back up now”/, ok, { at, error: 'The Google Drive sign-in has expired. Connect it again in Documents.', cause: 'auth' });
  await says('another failure stays until a copy is made', /^The folder/, ok, { at, error: 'The folder “x” is shared. Stop sharing it.' });
  await says('a try that stopped half-way', /^The last try stopped half-way\. Press “Back up now”/, ok, { at, busySince: new Date(+day(1) - 31 * 60000).toISOString() });
  check('a copy that is being made now is not called stopped', (await told(ok, { at, busySince: new Date(+day(1) - 29 * 60000).toISOString() })).drive.error === '');
  await says('no copy for more than 48 hours and no reason known', /^No copy was made since then\. Press “Back up now”/, ok, { at }, new Date(+T0 + 49 * HOUR));
  check('47 hours are not yet a fault', (await told(ok, { at }, new Date(+T0 + 47 * HOUR))).drive.error === '');
  await says('connected for days, and never a copy', /^Press “Back up now”/, ok, {});
  check('connected today: the first copy comes tonight', (await told({ ...ok, since: T0.toISOString() }, {})).drive.error === '');
  check('Google out of reach while the CEO looks is no fault of the copy', (await told({ connected: true, state: 'unreachable' }, { at })).drive.error === '');
  const slow = await Promise.race([ob.backupState(c.db, () => new Promise(() => {}), T0, 50), new Promise((late) => { setTimeout(late, 3000, null); })]);
  check('and a Google that never answers does not hold up the screen', !!slow && slow.drive.at === at && slow.drive.connected === true && slow.drive.error === '', JSON.stringify(slow));
  const dir = path.join(os.tmpdir(), 'ceo');
  fs.mkdirSync(dir);
  process.env.BACKUP_DIR = dir;
  const server = async (...a) => (await told({ connected: false, state: 'notConnected' }, ...a)).error;
  check('a new folder without a copy yet: no fault', await server({}) === undefined);
  check('a folder that lost its copies', /no longer in the folder on the server\. Tell the developer\.$/.test(await server({ serverAt: at })));
  fs.writeFileSync(path.join(dir, 'mavensfly-backup-2026-12-21T2120.json.gz'), 'x');
  check('a good copy on the server: no fault', await server({ serverAt: at }) === undefined);
  check('no copy on the server for more than 48 hours', /^No copy was made since then\. Press/.test(await server({ serverAt: at }, new Date(+T0 + 49 * HOUR))));
  check('a try that stopped after the file was whole is no fault of the folder, one before it is', await server({ busySince: at }) === undefined && /half-way/.test(await server({ busySince: day(1).toISOString() }, new Date(+day(1) + HOUR))));
  delete process.env.BACKUP_DIR;
  const steps = /(Press “Back up now” under Invoices & Receipts › Month-end|Connect [^.]+ in Documents|Free some space in it|Stop sharing (it|the folder)|Tell the developer|Try again after 1 pm|Look again in half an hour)\.$/;
  const all = [...errors, ...['auth', 'quota', 'busy', 'network', 'refused', 'notConnected'].map((kind) => ob.words(new dv.DriveError(kind, 'x'))), ob.words(new Error('x')), ob.words(Object.assign(new Error('x'), { syscall: 'open' })), ob.words(new Error('8 RESOURCE_EXHAUSTED'))];
  check('every reason ends with one next step', all.length > 18 && all.every((t) => steps.test(t)), all.filter((t) => !steps.test(t)).join(' | '));
  check('and none has an arrow or an address in it', !read('functions/offsite-backup.js').includes(String.fromCharCode(0x2192)) && all.every((t) => !t.includes('@')));
}

console.log('\n12. the schedule really makes the copy');
{
  // node-cron, as the server loads it, replaced by a list of what was asked for.
  const crons = require.resolve('../../server/crons.js');
  const cron = createRequire(crons).resolve('node-cron');
  const jobs = [];
  require.cache[cron] = { id: cron, filename: cron, loaded: true, exports: { schedule: (when, job, opts = {}) => { jobs.push({ when, job, zone: opts.timezone }); return { stop() {} }; } } };
  const { startCrons } = require(crons);
  const c = await office({ 'invoices/I1': { n: 1 } });
  const lines = [];
  const log = { info: (m, d) => lines.push([m, d]), warn() {}, error: (m, d) => lines.push([m, d]) };
  let calls = 0;
  let work = () => c.run({ now: T0 });
  startCrons(c.db, { log, driveBackup: () => { calls += 1; return work(); } });
  const nightly = jobs.filter((j) => j.when === '20 2-6 * * *' && j.zone === 'Asia/Karachi');
  check('there is one job for it, from 2:20 to 6:20 in Lahore', nightly.length === 1);
  await nightly[0]?.job();
  check('it calls the copy, and the copy is in the Drive', calls === 1 && c.g.files.size === 1);
  check('the log says how many records, and whether they are of one moment', lines.some(([m, d]) => m === 'nightly backup' && d.ok === true && d.records > 0 && typeof d.oneMoment === 'boolean'), JSON.stringify(lines));
  await nightly[0]?.job();
  check('a night that has its copy says nothing more', calls === 2 && lines.length === 1 && c.g.files.size === 1);
  work = async () => { throw new Error('8 RESOURCE_EXHAUSTED: Quota exceeded.'); };
  await nightly[0]?.job();
  await nightly[0]?.job();
  check('when the database has nothing left to give, the schedule stands down', calls === 3 && lines.length === 2, JSON.stringify(lines));
  check('the server hands the schedule the copy', /startCrons\(db, \{[^}]*driveBackup: \(\) => app\.locals\.driveBackup\(\)/.test(read('server/index.js')));
}

fs.rmSync(process.env.TMPDIR, { recursive: true, force: true });
console.log(`\noffsitebackup: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
