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
 *   ... --into <project id> --emulator
 *       The same into the test database on this computer, the one
 *       FIRESTORE_EMULATOR_HOST names. Without --emulator the tool stops
 *       when that variable is set: left over from a test, it would send
 *       everything there while the new project stays empty.
 *
 * The second form is for the day the database is lost: into a new Firebase
 * project, with GOOGLE_APPLICATION_CREDENTIALS set to its key. It refuses
 * a database that holds anything at all, so it can never write over live
 * records. Keys and passwords are not in the file and are typed in again
 * on their setup screens. The free Firebase plan takes 20,000 writes a
 * day; a larger file needs the paid plan while it is being put back.
 * docs/ROLLBACK-RUNBOOK.md, "If the records are lost", has every step.
 *
 * tool/rules/backuprestore.test.mjs makes a copy of a database, puts it
 * back into an empty one and compares every record.
 */
import { createReadStream } from 'node:fs';
import { createRequire } from 'node:module';
import { createGunzip } from 'node:zlib';

const FORMAT = 'mavensfly-backup-1';
const OPEN = ',"data":{';
const FOREIGN = 'This is not a MavensFLY backup file.';
/** Google refuses a request over 10 MB; the writer puts 20 records in one. */
const MOST = 8e6;
const AGAIN = 'Start again with another new, empty project.';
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

/**
 * A file that has no line for each record: an older one, or one an editor
 * has laid out anew. Read in one piece. It only parses when its end is
 * there, so it is whole even without counts; the older nightly files have
 * none. `older` names what was not copied at that time.
 */
function* whole(text) {
  const f = JSON.parse(text);
  if (f?.meta?.format !== FORMAT) throw new Error(FOREIGN);
  yield { meta: f.meta };
  const sections = Object.keys(f.data);
  for (const section of sections) {
    for (const [key, data] of Object.entries(f.data[section])) yield { section, key, data };
  }
  const older = sections.some((n) => n.startsWith('nested.')) ? ''
    : sections.includes('finTxns.blob') ? 'notes and timelines' : 'notes, timelines and receipts';
  yield { counts: f.counts, oneMoment: f.oneMoment, older };
}

/**
 * {meta}, then {section, key, data} for each record, then {counts}. An
 * editor in which the file was saved may have added an empty line, or may
 * end lines in its own way: only the JSON of a line counts.
 */
async function* read(file) {
  let section = null;
  let n = 0;
  let piece = null; // the lines of a file that has none for each record
  for await (const raw of lines(file)) {
    const line = raw.trim();
    if (!line) continue;
    n += 1;
    if (n === 1 && !line.endsWith(OPEN)) piece = [];
    if (piece) {
      piece.push(line);
    } else if (n === 1) {
      yield { meta: JSON.parse(`${line.slice(0, -OPEN.length)}}`).meta };
    } else if (line.startsWith('},"counts":')) {
      yield JSON.parse(`{${line.slice(2)}`);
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
  if (piece) yield* whole(piece.join('\n'));
}

const args = process.argv.slice(2);
const at = args.indexOf('--into');
const into = at < 0 ? '' : args[at + 1];
const file = args.find((a, i) => !a.startsWith('--') && (at < 0 || i !== at + 1));
const emulator = args.includes('--emulator');
const host = process.env.FIRESTORE_EMULATOR_HOST || '';
if (!file || (at >= 0 && (!into || into.startsWith('--')))) {
  fail('usage: restore.mjs <backup file> [--into <project id of an EMPTY database> [--emulator]]');
}
if (into && host && !emulator) {
  fail(`STOPPED: FIRESTORE_EMULATOR_HOST is set, so every record would go into the test database at ${host} and none to ${into}. Unset it, or add --emulator if a test is what you want.`);
}
if (into && emulator && !host) {
  fail('STOPPED: --emulator needs FIRESTORE_EMULATOR_HOST, the address of the test database. Without it the records would go to Google.');
}
if (into && !emulator && !process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  fail('Set GOOGLE_APPLICATION_CREDENTIALS to the key file of the new project.');
}

/** Goes through the whole file and checks it against its own counts. */
async function check(each = async () => {}) {
  const seen = {};
  let end = null;
  let meta = null;
  for await (const r of read(file)) {
    if (r.meta) meta = r.meta;
    else if (r.section === undefined) end = r;
    else { seen[r.section] = (seen[r.section] || 0) + 1; await each(r); }
  }
  if (!meta || meta.format !== FORMAT) throw new Error(FOREIGN);
  if (!end) throw new Error('The file is cut short: its end is missing.');
  const counts = end.counts || seen;
  for (const [name, n] of Object.entries(counts)) {
    if ((seen[name] || 0) !== n) throw new Error(`The file says ${n} records in ${name} and holds ${seen[name] || 0}.`);
  }
  return { meta, end, counts, total: Object.values(counts).reduce((a, b) => a + b, 0) };
}

let seen;
try { seen = await check(); } catch (e) { fail(`NOT a good backup. ${e.message}\nTake the copy of another day.`); }
console.log(`Backup of ${seen.meta.at}: whole, ${seen.total} records.`);
if (seen.end.older) console.log(`It is an older file. Records kept inside other records, such as ${seen.end.older}, were not copied at that time and are not in it.`);
if (!seen.end.counts) console.log('It has no counts of its own to check it against.');
if (seen.end.oneMoment === false) console.log('It is not of one moment: records saved while it was being made may be in it in part.');
for (const [name, n] of Object.entries(seen.counts)) if (n) console.log(`  ${String(n).padStart(8)}  ${name}`);
if (seen.meta.leftOut) console.log(`Left out, type these in again: ${seen.meta.leftOut.join(', ')}.`);
if (!into) process.exit(0);

const require = createRequire(new URL('../../server/package.json', import.meta.url));
const admin = require('firebase-admin');
admin.initializeApp({ projectId: into });
const db = admin.firestore();
const { Timestamp, GeoPoint } = admin.firestore;
const place = emulator ? `the test database at ${host}, project ${into}` : `the Firebase project ${into}`;
let there;
try { there = await db.listCollections(); } catch (e) {
  fail(`STOPPED: ${place} does not open. ${e.message}\nCheck the project id and its key file.`);
}
if (there.length) fail(`STOPPED: ${place} is not empty, and a backup is only put back into an empty database. ${AGAIN}`);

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

/** What a value takes in a request to Google, a little over rather than under. */
function weigh(v) {
  if (typeof v === 'string') return 16 + Buffer.byteLength(v);
  if (!v || typeof v !== 'object') return 16;
  return Object.entries(v).reduce((n, [k, x]) => n + 16 + Buffer.byteLength(k) + weigh(x), 16);
}

const writer = db.bulkWriter();
const lost = [];
const sent = {}; // name of the collection: [records at the top, records inside others]
let waiting = 0;
let held = 0;
const put = async ({ section, key, data }) => {
  // A nested record is filed under its full path, a plain one by its id.
  const ref = key.includes('/') ? db.doc(key) : db.collection(section).doc(key);
  // Everything that waits could end up in one request: send it before the
  // next record would make that too large.
  const size = 200 + Buffer.byteLength(ref.path) + weigh(data);
  if (held + size > MOST || waiting === 1000) {
    await writer.flush();
    held = 0;
    waiting = 0;
  }
  held += size;
  waiting += 1;
  writer.create(ref, revive(data)).catch((e) => lost.push(`${ref.path}: ${e.message}`));
  const path = ref.path.split('/');
  const kind = (sent[path[path.length - 2]] ||= [0, 0]);
  kind[path.length === 2 ? 0 : 1] += 1;
};
try { await check(put); } catch (e) { fail(`STOPPED half-way. ${e.message}\n${AGAIN}`); }
await writer.close();
if (lost.length) fail(`${lost.length} records were NOT written, the first: ${lost[0]}\n${AGAIN}`);

// Counted where they are now, the ones inside other records too.
const count = async (query) => (await query.count().get()).data().count;
for (const [name, [top, inside]] of Object.entries(sent)) {
  const here = await count(db.collection(name));
  const nested = inside ? await count(db.collectionGroup(name)) - here : 0;
  for (const [what, n, got] of [[name, top, here], [`${name} inside other records`, inside, nested]]) {
    if (got !== n) fail(`${what}: ${n} records in the file, ${got} in the database.\n${AGAIN}`);
  }
}
console.log(`Put back and counted: ${seen.total} records. They are in ${place}.`);
