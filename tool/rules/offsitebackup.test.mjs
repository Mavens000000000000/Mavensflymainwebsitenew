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
import { Writable } from 'node:stream';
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
const NOW = 'press “Back up now” under Invoices & Receipts › Month-end.';
// Started first and looked at last: how long the screen waits for a Google that never answers.
const began = Date.now();
const patience = ob.backupState(memDb(), () => new Promise(() => {})).then(() => Date.now() - began);

/** A database, a Drive and the copy between them. `state` is what the server says of the Drive. */
async function office(records = {}) {
  const g = fakeDrive();
  const creds = { clientId: 'c', clientSecret: 's', refreshToken: 'r', folders: {} };
  const drive = dv.createDrive({ loadCreds: async () => creds, saveFolders: async (m) => { creds.folders = { ...creds.folders, ...m }; }, fetchImpl: (...a) => g.fetch(...a) });
  const db = memDb();
  for (const [p, d] of Object.entries(records)) await db.doc(p).set(d);
  const o = { g, drive, db, waits: [], state: { connected: true, state: 'connected' } };
  o.look = async () => (typeof o.state === 'function' ? o.state() : o.state);
  o.run = (opts = {}) => ob.runDriveBackup(o.metered || db, { drive, driveState: o.look, wait: async (ms) => { o.waits.push(ms); }, ...opts });
  o.saved = async () => (await db.doc(ob.STATE).get()).data() || {};
  o.shown = (now) => ob.backupState(db, o.look, now);
  o.copies = () => [...g.files.values()];
  o.folder = () => [...g.folders.values()].at(-1);
  return o;
}
/** Runs the hours the schedule tries: 2:20 to 6:20 am in Lahore. */
const lahore = (day, h, m = 0) => new Date(Date.UTC(2026, 11, day, h - 5, m));
const night = async (o, day) => { const out = []; for (let h = 2; h <= 6; h++) out.push(await o.run({ now: lahore(day, h, 20) })); return out; };
/** What `work` reads of the metered database. */
const cost = async (o, work) => { o.metered.reads = 0; const out = await work(); return { reads: o.metered.reads, out }; };
/** `n` records in two collections, and the meter on them. */
const shop = async (n, more = {}) => { const o = await office(Object.fromEntries(Array.from({ length: n }, (_, i) => [`${['finTxns', 'invoices'][i % 2]}/D${i}`, { n: i, ...more }]))); o.metered = metered(o.db); return o; };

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
check('when, how many and how large is remembered', s1.at === T0.toISOString() && s1.records === r.records && s1.bytes === first.bytes.length && s1.size === s1.bytes && s1.why === '' && s1.name === first.name);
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
check('a Drive that fills up is said in words', r.ok === false && r.error === `The company Google Drive did not take the copy: it is full. Free some space in it. P${NOW.slice(1)}`, r.error);
check('and the last good copy is still known', (await saved()).at === good && (await o.shown(day(3))).drive.error === r.error);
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
check('a database that stops answering is reported to the scheduler, and tried again later', /RESOURCE_EXHAUSTED/.test(thrown) && (await saved()).busySince === '' && (await saved()).why === 'exhausted' && ob.brokenOff(new Error(thrown), day(8)) === `The database has answered all it may for one day. After 1 pm, ${NOW}`, ob.brokenOff(new Error(thrown), day(8)));
check('nothing is left on the server', left().length === 0);
check('nothing in the Drive was ever deleted', g.deleted === 0);

console.log('\n5. what a night costs');
{
  const many = {};
  for (let i = 0; i < 300; i++) many[`${['finTxns', 'invoices', 'inquiries'][i % 3]}/D${i}`] = { n: i };
  for (let i = 0; i < 100; i++) many[`inquiries/D2/notes/N${i}`] = { text: 'x' };
  const c = await office(many);
  c.metered = metered(c.db);
  const nights = (d) => cost(c, () => night(c, d));
  c.state = { connected: true, state: 'full' };
  let n = await nights(1);
  check('a Drive that says it is full: five tries, no record read', n.reads < 15 && n.out.every((x) => !x.ok && /is full\. Free some space/.test(x.error)) && c.g.files.size === 0, `${n.reads} reads`);
  c.state = { connected: true, state: 'unreachable' };
  const quiet = await c.run({ now: lahore(2, 1, 20) });
  c.state = { connected: true, state: 'connected', free: 100 * MB };
  check('a Drive that does not answer at first: nothing was read, so the next hour has its try', /could not be reached/.test(quiet.error) && !(await c.saved()).readAt);
  n = await nights(2);
  const whole = n.reads;
  check('a good night reads every record once', n.out[0].ok && n.out[0].records === 401 && whole > 400 && whole < 460, `${whole} reads for ${n.out[0].records} records`);
  const { bytes } = await c.saved();
  c.state.free = Math.floor(1.19 * bytes);
  n = await nights(3);
  check('less room than the last copy and a fifth more: refused before a record is read', n.reads < 15 && n.out.every((x) => /too little space left for a copy\. Free some space/.test(x.error)), `${n.reads} reads, ${n.out[0].error}`);
  c.state.free = Math.ceil(1.21 * bytes);
  check('with that much room the copy is made', (await night(c, 4))[0].ok === true);
  c.state.free = 100 * MB;
  c.g.full = true;
  n = await nights(5);
  check('a failure after the reading is not read again that night', n.reads < whole + 10 && !!n.out[0].error && n.out.slice(1).every((x) => x.skipped === 'done'), `${n.reads} reads`);
  const morning = (await c.shown(lahore(5, 10))).drive;
  check('and the CEO sees it, with the last good copy', morning.error === n.out[0].error && morning.at === lahore(4, 2, 20).toISOString(), JSON.stringify(morning));
  c.g.full = false;
  c.state.free = null;
  check('the next night tries again, and an account without a limit has room', (await night(c, 6))[0].ok === true);

  process.env.BACKUP_MAX_RECORDS = '350'; // more than the 300 at the top, fewer than all
  n = await nights(7);
  const { counted } = await c.saved();
  check('records kept inside others count towards the limit, and nothing is read above it', counted > 400 && n.reads < 5 * 25 && n.out.every((x) => !x.ok) && c.g.files.size === 3, `${n.reads} reads, ${counted} counted`);
  check('the sentence names the number, the limit and the way that always works', n.out[0].error === `There are ${counted} records, more than the 350 an automatic copy may read. Use “Download full backup” in Settings: it always works.`, n.out[0].error);
  r = await c.run({ now: lahore(7, 11), force: true });
  check('“Back up now” respects the same limit', r.ok === false && r.error === n.out[0].error && c.g.files.size === 3);
  check('and the card says it too', (await c.shown(lahore(7, 12))).drive.error === r.error);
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
{
  // The server is killed while it reads: what is written down is all that is known of it.
  const c = await shop(60);
  const { collection } = c.metered;
  let pages = 0;
  const dying = (q) => new Proxy(q, { get: (t, k) => (k === 'get' ? () => (++pages > 1 ? new Promise(() => {}) : t.get()) : ['orderBy', 'limit', 'startAfter'].includes(k) ? (...a) => dying(t[k](...a)) : t[k]) });
  c.metered.collection = (name) => (name === 'invoices' ? dying(collection(name)) : collection(name));
  await Promise.race([c.run({ now: lahore(21, 2, 20) }), new Promise((ok) => { setTimeout(ok, 300); })]);
  c.metered.collection = collection;
  const n = await cost(c, async () => { const out = []; for (const h of [3, 4, 5, 6]) out.push(await c.run({ now: lahore(21, h, 20) })); return out; });
  check('a server that is killed while it reads does not read again that night', pages > 1 && n.out.every((x) => x.skipped === 'done') && n.reads === 4, `${n.reads} reads ${JSON.stringify(n.out)}`);
  check('the next night has its copy', (await night(c, 22))[0].ok === true);
  for (const f of left()) fs.rmSync(path.join(os.tmpdir(), f), { recursive: true });
}
{
  // A copy that never fitted: how large it is, is known all the same.
  const c = await shop(100, { text: 'a long note' });
  c.state = { connected: true, state: 'connected', free: 200, since: '2026-12-01T09:00:00.000Z' };
  const first = await cost(c, () => night(c, 21));
  const later = await cost(c, async () => [...await night(c, 22), ...await night(c, 23), await c.run({ now: lahore(23, 9), force: true })]);
  const small = /too little space left for a copy\. Free some space in it\.$/;
  check('a Drive with too little room for the first copy: read once, then refused before a record is read', first.reads > 100 && later.reads < 11 * 20 && [...first.out.slice(0, 1), ...later.out].every((x) => small.test(x.error)) && c.g.files.size === 0, `${first.reads}, then ${later.reads} reads`);
  check('the CEO is told to free space, not that the Drive is ready', small.test((await c.shown(lahore(23, 9))).drive.error), (await c.shown(lahore(23, 9))).drive.error);
  c.state.free = 1e6;
  check('once there is room he is told that, and the next copy is made', (await c.shown(lahore(23, 10))).drive.error === `Google Drive is ready now. P${NOW.slice(1)}` && (await night(c, 24))[0].ok === true);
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

console.log('\n7. all copies of one of Google\'s days together');
{
  // 400 stands for the 25,000 here, and 384 records for a database close to it.
  process.env.BACKUP_MAX_RECORDS = '400';
  const N = 384;
  const PM = `After 1 pm, ${NOW}`;
  const again = `The database was already read for a copy in the last 24 hours, and reading it again now could stop the console for everybody. ${PM}`;
  let c = await shop(N);
  let n = await cost(c, async () => [await c.run({ now: lahore(21, 15), force: true }), ...await night(c, 22)]);
  check('by hand in the afternoon and the night after it: one reading for both', n.out[0].ok === true && n.out.slice(1).every((x) => !x.ok && x.skipped === 'day') && n.reads < 1.4 * N && c.g.files.size === 1, `${n.reads} reads ${JSON.stringify(n.out.map((x) => x.skipped || x.ok))}`);
  const card = (await c.shown(lahore(22, 9))).drive;
  check('the screen shows that copy and no fault', card.at === lahore(21, 15).toISOString() && card.error === '', JSON.stringify(card));
  const days = {};
  const dayOf = (t) => new Date(+t - 8 * HOUR).toISOString().slice(0, 10); // 1 pm in Lahore is 8:00 UTC
  for (const d of [22, 23, 24, 25]) {
    for (const [work, t] of [[() => c.run({ now: lahore(d, 10), force: true }), lahore(d, 10)], [() => c.run({ now: lahore(d, 15), force: true }), lahore(d, 15)], [() => night(c, d + 1), lahore(d + 1, 2)]]) {
      const { reads } = await cost(c, work);
      const seen = (days[dayOf(t)] ||= { reads: 0, copies: 0 });
      seen.reads += reads;
    }
  }
  for (const f of c.copies()) { const [, d, h] = /(\d{4}-\d\d-\d\d)T(\d\d)/.exec(f.name); const seen = days[dayOf(new Date(`${d}T${h}:00:00Z`))]; if (seen) seen.copies += 1; }
  check('with a press every morning and every afternoon: never more than the share of a day, and a copy in each', Object.keys(days).length === 5 && Object.values(days).every((x) => x.reads < 1.4 * 400 && x.copies === 1), JSON.stringify(days));

  c = await shop(N);
  await night(c, 20);
  const real = c.g.fetch;
  c.g.fetch = async (u, i) => (String(u).startsWith('https://upload.test/') ? new Response('{}', { status: 503 }) : real(u, i));
  const bad = (await night(c, 21))[0];
  check('Drive takes nothing that night: the CEO is not sent to a press that would be refused', bad.error === `Google Drive was too busy. ${PM}` && (await c.shown(lahore(21, 9))).drive.error === bad.error, bad.error);
  n = await cost(c, async () => [await c.run({ now: lahore(21, 9, 1), force: true }), await c.run({ now: lahore(21, 9, 30), force: true })]);
  check('pressed all the same: refused before the reading, with the reason', n.out.every((x) => !x.ok && x.error === again) && n.reads < 2 * 25, `${n.reads} reads ${n.out[0].error}`);
  check('and the screen still says what is wrong', (await c.shown(lahore(21, 9, 31))).drive.error === bad.error);
  check('after 1 pm it says: press', (await c.shown(lahore(21, 13, 1))).drive.error === `Google Drive was too busy. P${NOW.slice(1)}`);
  r = await c.run({ now: lahore(21, 13, 5), force: true });
  check('pressed then, and Drive is still down: the next time is tomorrow', r.error === `Google Drive was too busy. Tomorrow after 1 pm, ${NOW}` && (await c.run({ now: lahore(21, 16), force: true })).error === again.replace('After', 'Tomorrow after'), r.error);
  const quiet = await night(c, 22);
  check('the night keeps off too, and the fault stays on the screen', quiet.every((x) => x.skipped === 'day') && (await c.shown(lahore(22, 9))).drive.error === bad.error);
  c.g.fetch = real;
  check('the night after makes its copy', (await night(c, 23))[0].ok === true && (await c.shown(lahore(23, 9))).drive.error === '');

  // A try that died while it read: nothing but this sentence tells of it.
  await c.db.doc(ob.STATE).set({ busySince: lahore(24, 2, 20).toISOString(), readAt: lahore(24, 2, 20).toISOString() }, { merge: true });
  await ob.spend(c.db, N, { now: lahore(24, 2, 20) });
  r = await c.run({ now: lahore(24, 9), force: true });
  const half = (await c.shown(lahore(24, 9, 5))).drive.error;
  check('a refused press does not hide a try that stopped half-way', r.error === again && half === `The last try stopped half-way. ${PM}`, half);

  c = await shop(100);
  const pressed = [];
  for (let i = 0; i < 6; i += 1) pressed.push((await c.run({ now: lahore(21, 14, 10 * i), force: true })).ok);
  check('a small database can be copied several times a day', pressed.join() === 'true,true,true,true,true,false', pressed.join());

  c = await shop(N);
  await ob.spend(c.db, N, { now: lahore(21, 15) }); // what the server notes for a download
  check('a download is one of the copies of its day: the night after it keeps off, the next one does not', (await night(c, 22)).every((x) => x.skipped === 'day') && (await night(c, 23))[0].ok === true);

  const twice = async (first, second) => { const x = await shop(N); const one = await x.run({ now: new Date(first), force: true }); const two = await x.run({ now: new Date(second), force: true }); return `${one.ok},${two.ok}`; };
  check('Google\'s day begins at noon in Lahore in summer, and at 1 pm in winter', await twice('2026-07-15T04:00:00Z', '2026-07-15T07:30:00Z') === 'true,true' && await twice('2026-12-15T04:00:00Z', '2026-12-15T07:30:00Z') === 'true,false' && await twice('2026-12-15T04:00:00Z', '2026-12-15T08:01:00Z') === 'true,true');
  delete process.env.BACKUP_MAX_RECORDS;

  // The figure itself, to the record.
  const large = (x) => ({ ...x.db, collection: (name) => (name === 'finTxns' ? { ...x.db.collection(name), count: () => ({ get: async () => ({ data: () => ({ count: 20000 }) }) }) } : x.db.collection(name)) });
  const after = async (before) => { const x = await shop(4); await ob.spend(x.db, before, { now: lahore(21, 14) }); const made = await ob.runDriveBackup(large(x), { drive: x.drive, driveState: x.look, now: lahore(21, 15), force: true }); return { ok: made.ok, counted: (await x.saved()).counted }; };
  const { counted } = await after(0);
  check('all copies of a day read 35,000 records at the most', counted > 20000 && (await after(35000 - counted)).ok === true && (await after(35001 - counted)).ok === false, String(counted));
  check('and the description of the server settings says so', /`BACKUP_MAX_RECORDS`[^\n]*35,000/.test(read('docs/COOLIFY_MIGRATION.md')));
}

console.log('\n8. sending');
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
  let parts = 0;
  c.g.fetch = async (u, i) => { const x = await real(u, i); if (String(u).startsWith('https://upload.test/') && i.body && ++parts === 1) throw new Error('the line went dead'); return x; };
  const files = c.g.files.size;
  r = await c.run({ now: day(2) });
  check('the answer to the last part is lost: Drive is asked, and it has the whole file', r.ok === true && parts === 1 && c.g.files.size === files + 1, `${parts} parts ${JSON.stringify(r)}`);
  let looks = 0;
  c.g.fetch = async (u, i) => (/files\/file\d+/.test(String(u)) && ++looks <= 3 ? new Response('{}', { status: 503 }) : real(u, i));
  r = await c.run({ now: day(3) });
  check('a Drive that is busy when the copy is looked at afterwards is asked again', r.ok === true && looks === 4, `${looks} ${JSON.stringify(r)}`);
}

console.log('\n9. only the company sees it');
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
  check('shared while the copy was going in: a failure the CEO sees, with the folder\'s name', r.ok === false && /“MavensFLY backups \(private\)” in Google Drive was shared while a copy was going into it.*Stop sharing the folder\./.test(r.error) && (await c.saved()).why === 'sharedLate' && (await c.saved()).at === T0.toISOString(), r.error);
  c.state = { connected: true, state: 'connected', shared: true };
  check('while it is shared the screen says so, with the one step', /is shared with other people\. Stop sharing it\.$/.test((await c.shown(day(2))).drive.error));
  c.state = { connected: true, state: 'connected', shared: false };
  check('once it is not, the screen does not go on saying it', (await c.shown(day(2))).drive.error === `Google Drive is ready now. P${NOW.slice(1)}`);
  c.folder().shared = false;
  for (const [state, words] of [['otherAccount', /an account that is not the company's\. Connect the company account in Documents\./], ['unknownAccount', /did not say whose Drive this is\. Connect the company account again/]]) {
    c.state = { connected: true, state };
    const files = c.g.files.size;
    r = await c.run({ now: day(3), force: true });
    check(`${state}: nothing is sent, nothing is read, no address is shown`, r.ok === false && words.test(r.error) && c.g.files.size === files && !JSON.stringify([r, await c.saved()]).includes('@') && (await c.saved()).readAt === day(2).toISOString(), r.error);
  }
  // Reading the database takes minutes. What was true of the Drive before may not be true after.
  for (const [what, state, words] of [
    ['another Google account was connected', { connected: true, state: 'otherAccount' }, /not the company's/],
    ['the sign-in expired', { connected: true, state: 'expired' }, /has expired/],
    ['the Drive filled up', { connected: true, state: 'connected', free: 10 }, /too little space left/]]) {
    const x = await office({ 'invoices/I1': { passport: 'ZZ0000001' } });
    let asked = 0;
    x.state = () => (++asked === 1 ? { connected: true, state: 'connected', free: 1e6 } : state);
    r = await x.run({ now: T0 });
    check(`while the database was being read, ${what}: nothing goes there`, r.ok === false && words.test(r.error) && x.g.files.size === 0 && x.g.sessions.size === 0 && !!(await x.saved()).readAt, `${r.error} ${x.g.sessions.size}`);
  }
}

console.log('\n10. what an interrupted copy leaves on the server');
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
  // One in each folder that the system does not let go of, and this copy's own temporary folder.
  const { rm } = fs.promises;
  const held = [put(tmp('mfly-backup-AAAAA5'), `${NAME}.part`, 2), put(dir, 'mavensfly-backup-2026-12-19T2120.json.gz.part', 2)];
  fs.promises.rm = async (f, how) => { if (held.includes(f) || how.recursive) throw Object.assign(new Error('EPERM: operation not permitted'), { code: 'EPERM', syscall: 'rm' }); return rm(f, how); };
  r = await c.run({ now: day(1) });
  fs.promises.rm = rm;
  check('a leftover that cannot be removed does not keep a copy from being made, and the log is told', r.ok === true && r.leftovers === 3 && (await c.saved()).busySince === '' && c.g.files.size === 2 && fs.existsSync(path.join(dir, r.name)) && held.every((f) => fs.existsSync(f)), JSON.stringify(r));
  delete process.env.BACKUP_DIR;
  for (const n of [...left(), 'other']) fs.rmSync(tmp(n), { recursive: true, force: true });
}

console.log('\n11. the server\'s own folder as well');
{
  const many = {};
  for (let i = 0; i < 200; i++) many[`invoices/D${i}`] = { n: i };
  const c = await office(many);
  c.metered = metered(c.db);
  const dir = path.join(os.tmpdir(), 'backups');
  process.env.BACKUP_DIR = dir;
  c.metered.reads = 0;
  let early = [];
  const { open: opens } = c.drive;
  c.drive.open = async (up) => { early = fs.readdirSync(dir); return opens(up); };
  r = await c.run({ now: T0 });
  c.drive.open = opens;
  const file = path.join(dir, r.name);
  check('the server has its copy before the upload begins: a release in the middle of that does not cost it', early.join() === r.name, early.join());
  check('one reading, one file, both places', r.ok === true && c.metered.reads < 260 && fs.readFileSync(file).equals(c.copies()[0].bytes), `${c.metered.reads} reads`);
  check('the folder is closed to other users, 700, and its files are, 600', (fs.statSync(dir).mode & 0o777) === 0o700 && (fs.statSync(file).mode & 0o777) === 0o600);
  c.folder().shared = true;
  r = await c.run({ now: day(1) });
  check('when only the Drive fails, the server still has its copy, and that is what is said', r.ok === false && fs.readdirSync(dir).length === 2 && c.g.files.size === 1 && /^The copy is on the server, but not in Google Drive\. The folder “/.test(r.error), r.error);
  let shown = await c.shown(day(1));
  check('and only the Drive is shown with a fault', shown.error === undefined && shown.drive.error !== '' && shown.drive.at === T0.toISOString() && shown.files[0].at === day(1).toISOString(), JSON.stringify(shown));
  c.folder().shared = false;
  fs.rmSync(dir, { recursive: true });
  fs.writeFileSync(dir, 'a file where the folder should be');
  r = await c.run({ now: day(2) });
  shown = await c.shown(day(2));
  check('when only the folder fails, the Drive still has its copy', r.ok === false && c.g.files.size === 2 && /^The copy is in Google Drive, but not on the server\. .*Tell the developer\.$/.test(r.error), r.error);
  check('and only the folder is shown with a fault', shown.drive.error === '' && /Tell the developer\.$/.test(shown.error), JSON.stringify(shown));
  check('its last good copy is still the one of the night before', (await c.saved()).serverAt === day(1).toISOString(), (await c.saved()).serverAt);
  check('the log is told what the system said', /EEXIST|ENOTDIR/.test(r.why.server), JSON.stringify(r.why));
  fs.rmSync(dir);
  c.state = { connected: false, state: 'notConnected' };
  r = await c.run({ now: day(3) });
  check('without Drive the folder alone is enough', r.ok === true && fs.readdirSync(dir).length === 1 && left().length === 0);
  const old = (d) => `mavensfly-backup-2026-01-${String(d).padStart(2, '0')}T2120.json.gz`;
  for (let i = 1; i <= 31; i++) fs.writeFileSync(path.join(dir, old(i)), 'x');
  const before = r.name;
  r = await c.run({ now: day(4) });
  const kept = fs.readdirSync(dir).sort();
  check('a copy leaves the newest 30 in the folder and removes only older ones', r.ok === true && kept.join() === [...Array.from({ length: 28 }, (_, i) => old(i + 4)), before, r.name].join(), kept.join());
  delete process.env.BACKUP_DIR;
}

console.log('\n12. a disk without room');
{
  const dir = path.join(os.tmpdir(), 'full');
  process.env.BACKUP_DIR = dir;
  const { copyFile, statfs } = fs.promises;
  /** What the system says is free, in the backup folder and in the temporary one. */
  const free = (own, temp = 1e12) => { fs.promises.statfs = async (d) => ({ blocks: 1e6, bsize: 1, bavail: String(d) === dir ? own : temp }); };
  const enospc = (syscall) => Object.assign(new Error('ENOSPC: no space left on device'), { code: 'ENOSPC', syscall });
  const DISK = /The server's disk had too little space left for a copy\. Tell the developer\.$/;
  const c = await shop(200);
  // The first copy of all: how large it is, nobody knows yet.
  fs.promises.copyFile = async (_, to) => { fs.writeFileSync(to, 'half of it'); throw enospc('copyfile'); };
  let n = await cost(c, () => night(c, 21));
  fs.promises.copyFile = copyFile;
  let shown = await c.shown(lahore(21, 9));
  check('the backup folder is full: the Drive has its copy, from the one reading', n.reads < 300 && c.g.files.size === 1 && n.out[0].ok === false && DISK.test(n.out[0].error) && fs.readdirSync(dir).length === 0, `${n.reads} reads ${JSON.stringify(n.out[0])}`);
  check('and only the line of the server is red', shown.drive.error === '' && shown.drive.at === lahore(21, 2, 20).toISOString() && DISK.test(shown.error), JSON.stringify(shown));
  free(Math.floor(1.19 * (await c.saved()).size));
  for (const d of [22, 23]) n = await cost(c, () => night(c, d));
  shown = await c.shown(lahore(23, 9));
  check('so it is every night for as long as that lasts', c.g.files.size === 3 && n.reads < 300 && shown.drive.error === '' && DISK.test(shown.error) && fs.readdirSync(dir).length === 0, JSON.stringify(shown));
  free(Math.ceil(1.21 * (await c.saved()).size));
  r = (await night(c, 24))[0];
  check('with room again the folder has its copy and the fault is gone', r.ok === true && fs.readdirSync(dir).join() === r.name && (await c.shown(lahore(24, 9))).error === undefined, JSON.stringify(r));
  free(1e12, 10);
  r = (await night(c, 25))[0];
  check('no room in the temporary folder: the backup folder serves both', r.ok === true && c.g.files.size === 5 && fs.readdirSync(dir).length === 2, JSON.stringify(r));
  delete process.env.BACKUP_DIR;
  n = await cost(c, () => night(c, 26));
  check('and without a backup folder: refused before a record is read, and told', n.reads < 5 * 20 && n.out.every((x) => !x.ok && DISK.test(x.error)) && DISK.test((await c.shown(lahore(26, 9))).drive.error), `${n.reads} reads ${JSON.stringify(n.out[0])}`);

  // A server with nothing but the folder, whose disk fills up under the copy.
  process.env.BACKUP_DIR = dir;
  free(1e12);
  const x = await shop(200);
  x.state = { connected: false, state: 'notConnected' };
  const { createWriteStream } = fs;
  fs.createWriteStream = () => { let had = 0; return new Writable({ write(b, _, done) { had += b.length; done(had > 200 ? enospc('write') : null); } }); };
  const threw = await x.run({ now: lahore(21, 2, 20) }).then(() => '', (e) => e.code);
  fs.createWriteStream = createWriteStream;
  check('a disk that fills up under a copy: how much there was by then is remembered', threw === 'ENOSPC' && (await x.saved()).size > 200 && DISK.test((await x.shown(lahore(21, 9))).error), `${threw} ${JSON.stringify(await x.saved())}`);
  free(200);
  n = await cost(x, () => night(x, 22));
  check('so the next night is refused before a record is read', n.reads < 5 * 20 && n.out.every((y) => DISK.test(y.error)), `${n.reads} reads`);
  fs.promises.statfs = statfs;

  x.state = () => { throw new Error('14 UNAVAILABLE'); };
  await x.run({ now: lahore(23, 2, 20) }).catch(() => {});
  x.state = { connected: false, state: 'notConnected' };
  shown = await x.shown(lahore(23, 9));
  check('a fault before the first look at the Drive is noted for the folder too; a Drive that was never set up has none', shown.error === 'The copy could not be made. Tell the developer.' && shown.drive.error === '', JSON.stringify(shown));
  delete process.env.BACKUP_DIR;

  const bare = fs.mkdtempSync(path.join(os.tmpdir(), 'bare-'));
  let half = [];
  const breaks = { orderBy: () => breaks, limit: () => breaks, get: async () => { await new Promise((ok) => { setTimeout(ok, 100); }); half = fs.readdirSync(bare); throw new Error('14 UNAVAILABLE'); } };
  const why = await require('../../functions/backup-file.js').packBackup({ ...x.db, collectionGroup: () => breaks }, bare).catch((e) => e);
  check('a reading that breaks off leaves no half file behind', /UNAVAILABLE/.test(why.message) && half.length === 1 && half[0].endsWith('.part') && fs.readdirSync(bare).length === 0, `${half} ${fs.readdirSync(bare)}`);
}

console.log('\n13. what the CEO is told');
{
  const c = await office({ 'invoices/I1': { n: 1 } });
  const told = async (state, fields, now = day(1)) => { c.state = state; await c.db.doc(ob.STATE).set({ busySince: '', at: '', why: '', serverAt: '', serverWhy: '', ...fields }); return c.shown(now); };
  const ok = { connected: true, state: 'connected', since: '2026-12-01T09:00:00.000Z' };
  const at = T0.toISOString();
  const errors = [];
  const says = async (name, words, ...given) => { const s = (await told(...given)).drive.error; errors.push(s); check(name, words.test(s), s); };
  check('Drive was never set up: not a fault', (await told({ connected: false, state: 'notConnected' }, { why: 'notConnected' })).drive.error === '');
  check('a good copy: no fault', (await told(ok, { at })).drive.error === '');
  await says('Drive was disconnected after a good copy', /not connected\. Connect it in Documents\.$/, { connected: false, state: 'notConnected' }, { at });
  await says('the Google sign-in has expired', /sign-in has expired\. Connect it again in Documents\.$/, { connected: true, state: 'expired' }, { at });
  check('and the date of the last good copy goes with it', (await told({ connected: true, state: 'expired' }, { at })).drive.at === at);
  await says('the Drive is full', /is full\. Free some space in it\.$/, { connected: true, state: 'full' }, { at });
  await says('the Drive has too little room for the next copy', /too little space left/, { ...ok, free: 100 }, { at, size: 100 });
  await says('another Google account', /not the company's\. Connect the company account/, { connected: true, state: 'otherAccount' }, { at });
  await says('its folder is shared, whatever else is wrong with it', /is shared with other people\. Stop sharing it\.$/, { connected: true, state: 'full', shared: true }, { at });
  await says('it was shared and nobody could look since: that is said, not that it is ready', /was shared with other people when the last copy was due\. Stop sharing it\. Press/, ok, { at, why: 'shared' });
  await says('the same when Google does not answer', /was shared with other people/, { connected: true, state: 'unreachable' }, { at, why: 'shared' });
  await says('it was shared and is not any more', /^Google Drive is ready now\. Press/, { ...ok, shared: false }, { at, why: 'shared' });
  await says('connected again: the old reason is not repeated', /^Google Drive is ready now\. Press “Back up now”/, ok, { at, why: 'auth' });
  await says('Google does not answer: an expired sign-in is not called ready', /sign-in has expired\. Connect it again/, { connected: true, state: 'unreachable' }, { at, why: 'auth' });
  await says('another failure stays until a copy is made', /^Google Drive was too busy\. Press “Back up now”/, ok, { at, why: 'busy' });
  await says('so does an upload that was refused as full, whatever the Drive says of its room', /did not take the copy: it is full\. Free some space in it\. Press/, { ...ok, free: 1e9 }, { at, why: 'quota' });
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
  const steps = /((Press|, press) “Back up now” under Invoices & Receipts › Month-end|Connect [^.]+ in Documents|Free some space in it|Stop sharing (it|the folder)|Tell the developer|Use “Download full backup” in Settings: it always works)\.$/;
  const broke = (e) => ob.brokenOff(e, lahore(21, 9));
  const all = [...errors, ...ob.KINDS.map((kind) => ob.words(kind)), ...['x', '8 RESOURCE_EXHAUSTED: Quota exceeded.'].map((m) => broke(new Error(m))), ...['ENOSPC', 'EACCES'].map((code) => broke(Object.assign(new Error(code), { code, syscall: 'open' })))];
  check('every reason ends with the next step', all.length > 40 && all.every((t) => steps.test(t) && !/undefined/.test(t)), all.filter((t) => !steps.test(t)).join(' | '));
  const kinds = /kind: ([\w| ]+) \*\//.exec(read('functions/document-vault.js'))[1].split(' | ');
  check('and everything that Google Drive can answer has its words', kinds.length > 5 && kinds.every((k) => ob.KINDS.includes(k)), kinds.join());
  check('and none has an arrow or an address in it', !read('functions/offsite-backup.js').includes(String.fromCharCode(0x2192)) && all.every((t) => !t.includes('@')));
}

console.log('\n14. the schedule really makes the copy');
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

const waited = await Promise.race([patience, new Promise((ok) => { setTimeout(ok, began + 20000 - Date.now(), Infinity); })]);
check('the screen waits ten seconds for Google, not longer', waited > 9000 && waited < 20000, `${waited} ms`);

fs.rmSync(process.env.TMPDIR, { recursive: true, force: true });
console.log(`\noffsitebackup: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
