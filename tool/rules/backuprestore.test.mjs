/**
 * A backup is worth what comes back out of it: copies a database with one
 * of everything, puts the copy into an empty database with
 * tool/backup/restore.mjs, and compares every record. Then the ways it
 * can go wrong: attachments too large for one request, a write that is
 * refused, a record that gets lost, a file from an older version or one
 * that an editor has saved.
 *
 *   npx firebase-tools emulators:exec --only firestore \
 *     --project mavensfly-rules-test "node tool/rules/backuprestore.test.mjs"
 */
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';
import { clearEmulator, projectFor } from './fresh.mjs';

const require = createRequire(new URL('../../server/package.json', import.meta.url));
const admin = require('firebase-admin');
const { LEFT_OUT, packBackup, writeBackup } = require('../functions/backup-file.js');
if (!process.env.FIRESTORE_EMULATOR_HOST) {
  console.error('run under: npx firebase-tools emulators:exec --only firestore');
  process.exit(1);
}
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => { if (cond) { pass++; console.log(`  ok    ${name}`); } else { fail++; console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); } };

const FROM = projectFor(import.meta.url);
const TO = `${FROM}-back`;
const NEW = `${FROM}-new`;
const HOST = process.env.FIRESTORE_EMULATOR_HOST;
await clearEmulator(FROM);
await clearEmulator(TO);
const db = admin.initializeApp({ projectId: FROM }, 'from').firestore();
const back = admin.initializeApp({ projectId: TO }, 'to').firestore();
const fresh = admin.initializeApp({ projectId: NEW }, 'new').firestore();
const { Timestamp, GeoPoint } = admin.firestore;

// One of everything the console keeps, and every kind of value.
const put = (p, d) => db.doc(p).set(d);
const batch = db.batch();
for (let i = 0; i < 450; i++) batch.set(db.doc(`finTxns/T${i}`), { voucher: 'sale', amountPkr: i * 1000 + 0.5, partyId: `P${i % 7}` });
await batch.commit();
const more = db.batch();
for (let i = 450; i < 620; i++) more.set(db.doc(`finTxns/T${i}`), { voucher: 'receipt', amountPkr: i });
await more.commit();
await put('finTxns/T1/blob/data', { data: Buffer.from([0, 1, 2, 250, 255]), name: 'receipt.pdf' });
await put('invoices/I1', { number: 'MF-INV-1', createdAt: Timestamp.fromMillis(1766300000123), lines: [{ title: 'Umrah "3 star"', qty: 2, detail: { Hotel: 'Al Safwa', nights: 5 } }, { title: 'فلائٹ' }], notes: 'one\ntwo\u2028three \\ {"a":1},', paidPkr: 0, none: null, empty: {}, list: [] });
await put('confirmedBookings/MF-BKG-1', { number: 'MF-BKG-1', invoice: db.doc('invoices/I1'), where: new GeoPoint(21.4, 39.8) });
await put('confirmedBookings/MF-BKG-1/timeline/e1', { what: 'Confirmed', at: Timestamp.fromMillis(1) });
await put('confirmedBookings/MF-BKG-1/documents/d1', { name: 'passport.jpg' });
await put('confirmedBookings/MF-BKG-1/documents/d1/blob/b1', { data: 'aGVsbG8=' });
await put('inquiries/L 1.é/notes/n1', { text: '🙂 call back' });
await put('hotelRequests/H1/private/costing', { cost: Number.NaN, best: Number.POSITIVE_INFINITY });
await put('documentsLinked/X', { ok: true });
await put('documents/top', { fileName: 'agreement.pdf' });
await put('vendors/V1/mySheet/s1', { rows: 3 });
await put('quoteDocs/Q1/versions/v1', { v: 1 });
await put('quoteDocs/Q1/files/f1', { data: 'x'.repeat(200000) });
await put('brochures/B1/parts/0', { data: 'AAAA' });
await put('secrets/smtp', { pass: 'never-in-the-file' });

/** Every record of a database, however deep it hangs. */
async function everything(d) {
  const out = {};
  const walk = async (cols) => {
    for (const c of cols) {
      for (const ref of await c.listDocuments()) {
        const s = await ref.get();
        if (s.exists) out[ref.path] = s.data();
        await walk(await ref.listCollections());
      }
    }
  };
  await walk(await d.listCollections());
  return out;
}
const same = (a, b) => {
  if (a && b && typeof a.isEqual === 'function' && a.path === undefined) return a.isEqual(b);
  if (a && a.path !== undefined && a.firestore) return !!b && b.path === a.path;
  if (Buffer.isBuffer(a)) return Buffer.isBuffer(b) && a.equals(b);
  if (typeof a === 'number') return Object.is(a, b);
  if (!a || typeof a !== 'object') return a === b;
  if (!b || typeof b !== 'object' || Array.isArray(a) !== Array.isArray(b)) return false;
  const k = Object.keys(a);
  return k.length === Object.keys(b).length && k.every((x) => same(a[x], b[x]));
};
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'mfly-restore-'));
/**
 * Stands between the tool and the database. Writes down how large each
 * request is, refuses one over 10 MB as Google does (the emulator takes
 * any size), and loses the record named in LOSE without a word.
 */
const between = path.join(dir, 'between.cjs');
const SIZES = path.join(dir, 'sizes');
fs.writeFileSync(between, `
  const fs = require('node:fs');
  const { Firestore } = require('node:module').createRequire(${JSON.stringify(require.resolve('firebase-admin'))})('@google-cloud/firestore');
  const real = Firestore.prototype.request;
  Firestore.prototype.request = async function (method, request, ...rest) {
    if (method !== 'batchWrite') return real.call(this, method, request, ...rest);
    const bytes = Buffer.byteLength(JSON.stringify(request));
    fs.appendFileSync(${JSON.stringify(SIZES)}, bytes + '\\n');
    if (bytes > 10 * 1024 * 1024) throw Object.assign(new Error('Request payload size exceeds the limit'), { code: 3 });
    const kept = request.writes.filter((w) => !process.env.LOSE || !w.update.name.endsWith(process.env.LOSE));
    if (kept.length === request.writes.length) return real.call(this, method, request, ...rest);
    await real.call(this, method, { ...request, writes: kept }, ...rest);
    return { writeResults: request.writes.map(() => ({ updateTime: { seconds: '1', nanos: 0 } })), status: request.writes.map(() => ({ code: 0 })) };
  };
`);
const run = (args, env = {}) => {
  const r = spawnSync('node', ['-r', between, 'tool/backup/restore.mjs', ...args], { cwd: new URL('../..', import.meta.url).pathname, encoding: 'utf8', env: { ...process.env, ...env } });
  return { code: r.status, out: `${r.stdout}${r.stderr}` };
};
const restore = (file, to, env) => run(to ? [file, '--into', to, '--emulator'] : [file], env);
/** A backup file with these records: { section: [[key, data], ...] }. */
const fileOf = (name, data, end = {}) => {
  const f = path.join(dir, name);
  const out = [`{"meta":${JSON.stringify({ at: '2026-12-01T00:00:00.000Z', by: 'x', format: 'mavensfly-backup-1', leftOut: LEFT_OUT })},"data":{\n`];
  Object.entries(data).forEach(([section, records], i) => out.push(`${i ? ',\n' : ''}${JSON.stringify(section)}:{\n${records.map(([k, d]) => `${JSON.stringify(k)}:${JSON.stringify(d)}`).join(',\n')}\n}`));
  const counts = Object.fromEntries(Object.entries(data).map(([k, v]) => [k, v.length]));
  out.push(`\n},${JSON.stringify({ counts, oneMoment: true, ...end }).slice(1)}`);
  fs.writeFileSync(f, out.join(''));
  return f;
};

console.log('\n1. there and back');
const made = await packBackup(db, dir, { by: 'test' });
const text = zlib.gunzipSync(fs.readFileSync(made.file)).toString();
const parsed = JSON.parse(text);
check('the file is one valid JSON file with its name on it', parsed.meta.format === 'mavensfly-backup-1' && /^mavensfly-backup-.*\.json\.gz$/.test(made.name) && !fs.readdirSync(dir).some((n) => n.endsWith('.part')));
check('a collection of several pages is complete', Object.keys(parsed.data.finTxns).length === 620 && made.counts.finTxns === 620);
check('no key and no password is in it', !text.includes('never-in-the-file') && parsed.data.secrets === undefined && parsed.meta.leftOut.join() === LEFT_OUT.join() && LEFT_OUT.length > 1);
check('a top-level collection is not in it twice', Object.keys(parsed.data.documents).join() === 'top' && Object.keys(parsed.data['nested.documents']).join() === 'confirmedBookings/MF-BKG-1/documents/d1');

let r = restore(made.file);
check('the tool finds it whole, and names what has to be typed in again', r.code === 0 && r.out.includes(`whole, ${made.records} records`) && r.out.includes(LEFT_OUT.join(', ')) && !/older file|not of one moment/.test(r.out), r.out);
r = run([made.file, '--into', TO], { GOOGLE_APPLICATION_CREDENTIALS: '/not/there.json' });
check('with a test database left set, nothing goes anywhere until --emulator is given', r.code === 1 && /STOPPED: FIRESTORE_EMULATOR_HOST is set/.test(r.out) && !(await back.listCollections()).length, r.out);
r = run([made.file, '--into', TO, '--emulator'], { FIRESTORE_EMULATOR_HOST: '' });
check('and --emulator without a test database does not go to Google', r.code === 1 && /STOPPED: --emulator needs/.test(r.out), r.out);
r = restore(made.file, TO);
check('it is put back, and the tool says where the records went', r.code === 0 && r.out.includes(`${made.records} records. They are in the test database at ${HOST}, project ${TO}.`), r.out);
const was = await everything(db);
delete was['secrets/smtp'];
const now = await everything(back);
const lost = Object.keys(was).filter((k) => !(k in now));
const extra = Object.keys(now).filter((k) => !(k in was));
const changed = Object.keys(was).filter((k) => k in now && !same(was[k], now[k]));
check(`all ${Object.keys(was).length} records came back, nothing else, nothing changed`, Object.keys(was).length === made.records && !lost.length && !extra.length && !changed.length, JSON.stringify({ lost, extra, changed }).slice(0, 600));

await back.doc('invoices/I1').update({ paidPkr: 77 });
r = restore(made.file, TO);
check('a database that holds anything is refused and left alone', r.code === 1 && /not empty/.test(r.out) && (await back.doc('invoices/I1').get()).data().paidPkr === 77, r.out);


console.log('\n2. a file that is not whole, or not from today');
const cut = path.join(dir, 'cut.json');
fs.writeFileSync(cut, text.slice(0, -40));
r = restore(cut);
check('a file that was cut short is refused', r.code === 1 && /NOT a good backup/.test(r.out), r.out);
const cutGz = path.join(dir, 'cut.json.gz');
fs.writeFileSync(cutGz, fs.readFileSync(made.file).subarray(0, made.bytes - 200));
r = restore(cutGz);
check('and so is a packed one', r.code === 1 && /NOT a good backup/.test(r.out), r.out);
const less = path.join(dir, 'less.json');
fs.writeFileSync(less, text.replace(/"T5":\{[^\n]*\n/, ''));
r = restore(less);
check('and one with a record missing', r.code === 1 && /620 records in finTxns and holds 619/.test(r.out), r.out);
const old = path.join(dir, 'old.json');
fs.writeFileSync(old, JSON.stringify({ meta: { at: '2026-12-01T00:00:00.000Z', by: 'x', format: 'mavensfly-backup-1' }, data: { invoices: { I1: { number: 'I1' } }, 'finTxns.blob': { 'finTxns/T1/blob/data': { data: 'x' } } }, counts: { invoices: 1, 'finTxns.blob': 1 } }));
r = restore(old);
check('an older download is still read, and what it never held is said', r.code === 0 && /whole, 2 records/.test(r.out) && /older file\. Records kept inside other records, such as notes and timelines, were not copied at that time/.test(r.out) && !/no counts/.test(r.out), r.out);
const nightly = path.join(dir, 'nightly.json.gz');
fs.writeFileSync(nightly, zlib.gzipSync(JSON.stringify({ meta: { at: '2026-12-01T00:00:00.000Z', by: 'nightly', format: 'mavensfly-backup-1' }, data: { invoices: { I1: { number: 'I1' } }, finTxns: { T1: { amountPkr: 5 } } } })));
await clearEmulator(NEW);
r = restore(nightly, NEW);
check('an older nightly file has no counts and no receipts: it is whole, that is said, and it goes back', r.code === 0 && /whole, 2 records/.test(r.out) && /such as notes, timelines and receipts, were not copied at that time/.test(r.out) && /no counts of its own to check it against/.test(r.out) && (await fresh.doc('finTxns/T1').get()).data()?.amountPkr === 5, r.out);
const oldCut = path.join(dir, 'oldcut.json');
fs.writeFileSync(oldCut, zlib.gunzipSync(fs.readFileSync(nightly)).subarray(0, -12));
r = restore(oldCut);
check('the same file cut short is refused', r.code === 1 && /NOT a good backup/.test(r.out), r.out);
fs.writeFileSync(oldCut, '{"hello":1}');
r = restore(oldCut);
check('and so is a file of something else', r.code === 1 && /not a MavensFLY backup file/.test(r.out), r.out);
// The runbook has people open the file. What editors do to it when it is saved:
for (const [what, saved] of [
  ['adds an empty line at the end', `${text}\n\n`],
  ['ends its lines as Windows does', `\ufeff${text.replaceAll('\n', '\r\n')}\r\n`],
  ['lays it out anew', JSON.stringify(parsed, null, 2)]]) {
  const f = path.join(dir, 'saved.json');
  fs.writeFileSync(f, saved);
  await clearEmulator(NEW);
  r = restore(f, NEW);
  const there = await everything(fresh);
  const wrong = Object.keys(was).filter((k) => !same(was[k], there[k]));
  check(`a file that an editor has saved, which ${what}, goes back whole`, r.code === 0 && r.out.includes(`whole, ${made.records} records`) && !/older file|no counts|not of one moment/.test(r.out) && !wrong.length && Object.keys(there).length === made.records, `${r.out}${wrong}`);
}
fs.writeFileSync(less, JSON.stringify({ ...parsed, data: { ...parsed.data, finTxns: { T1: {} } } }, null, 2));
r = restore(less);
check('but not one with records missing', r.code === 1 && /620 records in finTxns and holds 1/.test(r.out), r.out);

r = restore(fileOf('split.json', { invoices: [['I1', { n: 1 }]] }, { oneMoment: false }));
check('a copy that is not of one moment says so', r.code === 0 && /not of one moment/.test(r.out), r.out);

console.log('\n3. everything as it stood at one moment');
// An invoice and its entry are saved together after the entries were read
// and before the invoices are.
let copy = '';
let saved = false;
const moment = await writeBackup(db, async (t) => {
  copy += t;
  if (saved || !copy.includes('"hotelRequests":{')) return;
  saved = true;
  await db.batch().set(db.doc('invoices/I9'), { totalPkr: 250000 }).set(db.doc('finTxns/sale_I9'), { amountPkr: 250000 }).commit();
});
const { data: at } = JSON.parse(copy);
check('an invoice saved during the copy is not in it without its ledger entry', saved && !('sale_I9' in at.finTxns) && !('I9' in at.invoices) && 'I1' in at.invoices, JSON.stringify({ entry: 'sale_I9' in at.finTxns, invoice: 'I9' in at.invoices }));
check('and the file says that it is of one moment', moment.oneMoment === true && JSON.parse(copy).oneMoment === true && parsed.oneMoment === true);

console.log('\n4. what the restore does when a write goes wrong');
// Half of them in Urdu: Google counts bytes, and a letter takes two.
const many = fileOf('many.json', { 'nested.files': Array.from({ length: 60 }, (_, i) => [`quoteDocs/Q1/files/F${i}`, { data: i % 2 ? 'x'.repeat(700000) : 'ف'.repeat(350000) }]) });
await clearEmulator(NEW);
fs.rmSync(SIZES, { force: true });
r = restore(many, NEW);
const sizes = fs.readFileSync(SIZES, 'utf8').trim().split('\n').map(Number);
check(`60 attachments of 700 KB go back in requests under 8 MB (the largest ${(Math.max(...sizes) / 1e6).toFixed(1)} MB)`, r.code === 0 && Math.max(...sizes) < 8e6 && sizes.reduce((a, b) => a + b, 0) > 42e6 && (await fresh.collectionGroup('files').count().get()).data().count === 60, `${r.out}${sizes}`);
// An editor on Windows ends every line in its own way. Such a file must
// still be read line by line, or a large one does not fit in the memory.
const windows = path.join(dir, 'windows.json');
fs.writeFileSync(windows, `${fs.readFileSync(many, 'utf8').replaceAll('\n', '\r\n')}\r\n`);
r = run([windows], { NODE_OPTIONS: '--max-old-space-size=64' });
check('a large file that an editor on Windows has saved is checked with 64 MB of memory', r.code === 0 && /whole, 60 records/.test(r.out), r.out.slice(0, 300));
const twice = fileOf('twice.json', { invoices: [['I1', { n: 1 }], ['I2', { n: 1 }], ['I1', { n: 2 }]] });
await clearEmulator(NEW);
r = restore(twice, NEW);
check('a write that is refused makes it end with an error, and the next step', r.code === 1 && /1 records were NOT written, the first: invoices\/I1/.test(r.out) && /Start again with another new, empty project/.test(r.out) && !/Put back/.test(r.out), r.out);
check('and what is there is never written over', (await fresh.doc('invoices/I1').get()).data()?.n === 1);
const inside = fileOf('inside.json', { finTxns: [['T1', { n: 1 }]], blob: [['top', { n: 1 }]], 'nested.blob': [1, 2, 3].map((n) => [`finTxns/T1/blob/b${n}`, { n }]) });
await clearEmulator(NEW);
r = restore(inside, NEW, { LOSE: 'finTxns/T1/blob/b2' });
check('a record inside another that never arrived is missed', r.code === 1 && /blob inside other records: 3 records in the file, 2 in the database/.test(r.out) && !/Put back/.test(r.out), r.out);
await clearEmulator(NEW);
r = restore(inside, NEW);
check('and nothing is missed when all are there', r.code === 0 && /Put back and counted: 5 records/.test(r.out), r.out);

fs.rmSync(dir, { recursive: true });
console.log(`\nbackuprestore: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
