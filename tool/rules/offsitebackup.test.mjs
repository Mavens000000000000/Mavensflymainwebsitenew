/**
 * The nightly copy in the company Google Drive (a fake one here): one good
 * copy a night, private, whole, never deleted, and a plain sentence for
 * the CEO when there is none.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/offsitebackup.test.mjs
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import os from 'node:os';
import zlib from 'node:zlib';
import { fakeDrive } from './fake-drive.mjs';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const dv = require('../../functions/document-vault.js');
const ob = require('../../functions/offsite-backup.js');
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => { if (cond) { pass++; console.log(`  ok    ${name}`); } else { fail++; console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); } };
const HOUR = 3600 * 1000;

const left = () => fs.readdirSync(os.tmpdir()).filter((n) => n.startsWith('mfly-backup-'));

const g = fakeDrive();
const creds = { clientId: 'c', clientSecret: 's', refreshToken: 'r', folders: {} };
const drive = dv.createDrive({ loadCreds: async () => creds, saveFolders: async (m) => { creds.folders = { ...creds.folders, ...m }; }, fetchImpl: g.fetch });
let state = { connected: false, state: 'notConnected' };
const driveState = async () => state;
const db = memDb();
await db.doc('invoices/I1').set({ number: 'MF-INV-1', totalPkr: 300000 });
await db.doc('finTxns/T1').set({ voucher: 'sale', amountPkr: 300000 });
await db.doc('confirmedBookings/B1/timeline/e1').set({ what: 'Confirmed' });
await db.doc('secrets/smtp').set({ pass: 'never-in-the-file' });
const run = (o = {}) => ob.runDriveBackup(db, { drive, driveState, wait: async () => {}, ...o });
const saved = async () => (await db.doc(ob.STATE).get()).data() || {};
const T0 = new Date('2026-12-21T21:20:00.000Z'); // 2:20 am in Lahore
const before = left().length;

console.log('\n1. while Drive is not connected');
let r = await run({ now: T0 });
check('nothing is sent and the reason is in words', r.ok === false && r.error === 'Google Drive is not connected yet.' && g.files.size === 0);
check('the next try is not held up', (await saved()).busySince === '' && !(await saved()).at);

console.log('\n2. a good copy');
state = { connected: true, state: 'connected' };
r = await run({ now: T0 });
const [[, first]] = [...g.files.entries()];
const folder = [...g.folders.entries()];
check('one file goes to its own folder at the top of the Drive', r.ok === true && g.files.size === 1 && folder.length === 1 && folder[0][1].name === 'MavensFLY backups (private)' && folder[0][1].parents === undefined && first.parents.join() === folder[0][0], JSON.stringify(r));
const inside = JSON.parse(zlib.gunzipSync(first.bytes).toString());
check('it holds the records, nested ones too, and no password', inside.data.invoices.I1.totalPkr === 300000 && inside.data['nested.timeline']['confirmedBookings/B1/timeline/e1'].what === 'Confirmed' && !JSON.stringify(inside).includes('never-in-the-file'));
const s1 = await saved();
check('when, how many and how large is remembered', s1.at === T0.toISOString() && s1.records === r.records && s1.bytes === first.bytes.length && s1.error === '' && s1.name === first.name);
check('it is in the activity log', [...db.store.values()].some((v) => v.action === 'Backup copied to Google Drive'));
check('nothing is left on the server', left().length === before);

console.log('\n3. one a night');
r = await run({ now: new Date(+T0 + 2 * HOUR) });
check('the same night is left alone', r.skipped === 'done' && g.files.size === 1);
r = await run({ now: new Date(+T0 + 3 * HOUR), force: true, by: 'ceo@example.test' });
check('the CEO can ask for one more', r.ok === true && g.files.size === 2);
r = await run({ now: new Date(+T0 + 27 * HOUR) });
check('the next night has its own copy', r.ok === true && g.files.size === 3);

console.log('\n4. when something goes wrong');
await db.doc('bookingFiles/big').set({ data: crypto.randomBytes(9_000_000).toString('base64') });
g.dropAfter = 1;
const day = (n) => new Date(+T0 + (27 + 24 * n) * HOUR);
r = await run({ now: day(1) });
const big = [...g.files.values()].at(-1);
check('a line that goes dead half-way is picked up where it stopped', r.ok === true && g.files.size === 4 && big.bytes.length === r.bytes && JSON.parse(zlib.gunzipSync(big.bytes).toString()).data.bookingFiles.big.data.length === 12_000_000, JSON.stringify(r));
await db.doc('bookingFiles/big').delete();
const good = (await saved()).at;
g.full = true;
r = await run({ now: day(2) });
check('a full Drive is said in words', r.ok === false && r.error === 'The company Google Drive is full.');
check('and the last good copy is still known', (await saved()).at === good && (await saved()).error === r.error);
g.full = false;
g.folders.get(folder[0][0]).shared = true;
r = await run({ now: day(2) });
check('a folder shared with somebody gets no copy', r.ok === false && /is shared with other people\. Stop sharing it/.test(r.error) && g.files.size === 4, r.error);
g.folders.get(folder[0][0]).shared = false;
g.folders.get(folder[0][0]).trashed = true;
r = await run({ now: day(2) });
check('a folder thrown away is made again', r.ok === true && g.folders.size === 2 && [...g.files.values()].at(-1).parents.join() === [...g.folders.keys()].at(-1));
g.spoil = true;
r = await run({ now: day(3) });
check('a copy that Drive holds differently is not called good', r.ok === false && /not the same/.test(r.error) && (await saved()).at === day(2).toISOString());
g.spoil = false;
process.env.BACKUP_MAX_RECORDS = '3';
const reads = g.files.size;
r = await run({ now: day(4) });
check('too many records for the free plan: said, not tried', r.ok === false && /more than the nightly copy may read/.test(r.error) && g.files.size === reads, r.error);
r = await run({ now: day(4), force: true });
check('the CEO can still ask for it', r.ok === true);
delete process.env.BACKUP_MAX_RECORDS;
await db.doc(ob.STATE).set({ busySince: new Date(+day(6) - 5 * 60000).toISOString() }, { merge: true });
r = await run({ now: day(6) });
check('two servers side by side make one copy', r.skipped === 'busy');
r = await run({ now: new Date(+day(6) + HOUR) });
check('a server that died half-way does not block the next hour', r.ok === true);
const list = db.listCollections;
db.listCollections = async () => { throw new Error('8 RESOURCE_EXHAUSTED: Quota exceeded.'); };
let thrown = '';
try { await run({ now: day(8), force: true }); } catch (e) { thrown = String(e); }
db.listCollections = list;
check('a database that stops answering is reported to the scheduler, and tried again later', /RESOURCE_EXHAUSTED/.test(thrown) && (await saved()).busySince === '' && (await saved()).error === 'The copy could not be made.');
check('nothing is left on the server', left().length === before);
check('nothing in the Drive was ever deleted', g.deleted === 0);

console.log(`\noffsitebackup: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
