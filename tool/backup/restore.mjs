#!/usr/bin/env node
/**
 * Reads a backup file (functions/backup-file.js), and puts it back.
 *
 *   node tool/backup/restore.mjs <file>
 *       Is the file whole, and how many records of each kind are in it.
 *       Reads the file only.
 *
 *   node tool/backup/restore.mjs <file> --into <project id>
 *       Writes every record into an EMPTY database.
 *
 * The second form is for the day the database is lost: into a new Firebase
 * project, with GOOGLE_APPLICATION_CREDENTIALS set to its key. It refuses
 * a database that holds anything at all, so it can never write over live
 * records. Keys and passwords are not in the file and are typed in again
 * on their setup screens. The free Firebase plan takes 20,000 writes a
 * day; a larger file needs the paid plan while it is being put back.
 *
 * tool/rules/backuprestore.test.mjs makes a copy of a database, puts it
 * back into an empty one and compares every record.
 */
import { createReadStream } from 'node:fs';
import { createRequire } from 'node:module';
import { createGunzip } from 'node:zlib';

const FORMAT = 'mavensfly-backup-1';
const OPEN = ',"data":{';
const fail = (text) => { console.error(text); process.exit(1); };

/**
 * The file, line by line, unpacked when it is packed. Not node:readline:
 * it also ends a line at U+2028, which is ordinary text in a record.
 */
async function* lines(file) {
  const raw = createReadStream(file);
  const input = file.endsWith('.gz') ? raw.pipe(createGunzip()) : raw;
  if (input !== raw) raw.on('error', (e) => input.destroy(e));
  const utf8 = new TextDecoder();
  let held = [];
  for await (const chunk of input) {
    const text = utf8.decode(chunk, { stream: true });
    let from = 0;
    for (let i = text.indexOf('\n'); i >= 0; i = text.indexOf('\n', from)) {
      yield held.join('') + text.slice(from, i);
      held = [];
      from = i + 1;
    }
    held.push(text.slice(from));
  }
  yield held.join('') + utf8.decode();
}

/** A file from before one record went to a line: read in one piece. */
function* whole(text) {
  const f = JSON.parse(text);
  yield { meta: f.meta };
  for (const [section, records] of Object.entries(f.data)) {
    for (const [key, data] of Object.entries(records)) yield { section, key, data };
  }
  yield { counts: f.counts };
}

/** {meta}, then {section, key, data} for each record, then {counts}. */
async function* read(file) {
  let section = null;
  let n = 0;
  for await (const line of lines(file)) {
    n += 1;
    if (n === 1) {
      if (!line.endsWith(OPEN)) { yield* whole(line); return; }
      yield { meta: JSON.parse(`${line.slice(0, -OPEN.length)}}`).meta };
    } else if (line.startsWith('},"counts":')) {
      yield { counts: JSON.parse(`{${line.slice(2)}`).counts };
    } else if (line === '}' || line === '},') {
      section = null;
    } else if (section === null) {
      section = JSON.parse(line.slice(0, -2));
    } else {
      const [[key, data]] = Object.entries(JSON.parse(
        `{${line.endsWith(',') ? line.slice(0, -1) : line}}`));
      yield { section, key, data };
    }
  }
}

const args = process.argv.slice(2);
const file = args.find((a) => !a.startsWith('--'));
const into = args.includes('--into') ? args[args.indexOf('--into') + 1] : '';
if (!file || (args.includes('--into') && !into)) {
  fail('usage: restore.mjs <backup file> [--into <project id of an EMPTY database>]');
}

/** Goes through the whole file and checks it against its own counts. */
async function check(each = async () => {}) {
  const seen = {};
  let meta = null;
  let counts = null;
  for await (const r of read(file)) {
    if (r.meta) meta = r.meta;
    else if (r.counts) counts = r.counts;
    else { seen[r.section] = (seen[r.section] || 0) + 1; await each(r); }
  }
  if (!meta || meta.format !== FORMAT) throw new Error('This is not a MavensFLY backup file.');
  if (!counts) throw new Error('The file is cut short: its end is missing.');
  for (const [name, n] of Object.entries(counts)) {
    if ((seen[name] || 0) !== n) throw new Error(`The file says ${n} records in ${name} and holds ${seen[name] || 0}.`);
  }
  return { meta, counts, total: Object.values(counts).reduce((a, b) => a + b, 0) };
}

let seen;
try { seen = await check(); } catch (e) { fail(`NOT a good backup. ${e.message}`); }
console.log(`Backup of ${seen.meta.at}: whole, ${seen.total} records.`);
for (const [name, n] of Object.entries(seen.counts)) if (n) console.log(`  ${String(n).padStart(8)}  ${name}`);
if (!into) process.exit(0);

const require = createRequire(new URL('../../server/package.json', import.meta.url));
const admin = require('firebase-admin');
if (!process.env.FIRESTORE_EMULATOR_HOST && !process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  fail('Set GOOGLE_APPLICATION_CREDENTIALS to the key file of the new project.');
}
admin.initializeApp({ projectId: into });
const db = admin.firestore();
const { Timestamp, GeoPoint } = admin.firestore;
if ((await db.listCollections()).length) {
  fail(`STOPPED: the database of ${into} is not empty. A backup is only put back into an empty one.`);
}

/** The values JSON has no word for, as backup-file.js wrote them. */
function revive(v) {
  if (Array.isArray(v)) return v.map(revive);
  if (!v || typeof v !== 'object') return v;
  const k = Object.keys(v).sort().join();
  if (k === '_nanoseconds,_seconds') return new Timestamp(v._seconds, v._nanoseconds);
  if (k === '_latitude,_longitude') return new GeoPoint(v._latitude, v._longitude);
  if (k === '_bytes') return Buffer.from(v._bytes, 'base64');
  if (k === '_ref') return db.doc(v._ref);
  if (k === '_number') return Number(v._number);
  if (k === 'data,type' && v.type === 'Buffer') return Buffer.from(v.data);
  return Object.fromEntries(Object.entries(v).map(([n, x]) => [n, revive(x)]));
}

const writer = db.bulkWriter();
const lost = [];
let sent = 0;
await check(async ({ section, key, data }) => {
  // A nested record is filed under its full path, a plain one by its id.
  const ref = key.includes('/') ? db.doc(key) : db.collection(section).doc(key);
  writer.create(ref, revive(data)).catch((e) => lost.push(`${ref.path}: ${e.message}`));
  sent += 1;
  if (sent % 1000 === 0) await writer.flush();
});
await writer.close();
if (lost.length) fail(`${lost.length} records were NOT written, the first: ${lost[0]}`);
for (const [name, n] of Object.entries(seen.counts)) {
  if (name.includes('.')) continue; // nested, counted by the test
  const got = (await db.collection(name).count().get()).data().count;
  if (got !== n) fail(`${name}: ${n} records in the file, ${got} in the database.`);
}
console.log(`Put back into ${into}: ${seen.total} records.`);
