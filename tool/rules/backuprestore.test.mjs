/**
 * A backup is worth what comes back out of it: copies a database with one
 * of everything, puts the copy into an empty database with
 * tool/backup/restore.mjs, and compares every record.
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
const { packBackup } = require('../functions/backup-file.js');
if (!process.env.FIRESTORE_EMULATOR_HOST) {
  console.error('run under: npx firebase-tools emulators:exec --only firestore');
  process.exit(1);
}
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => { if (cond) { pass++; console.log(`  ok    ${name}`); } else { fail++; console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); } };

const FROM = projectFor(import.meta.url);
const TO = `${FROM}-back`;
await clearEmulator(FROM);
await clearEmulator(TO);
const db = admin.initializeApp({ projectId: FROM }, 'from').firestore();
const back = admin.initializeApp({ projectId: TO }, 'to').firestore();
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
const restore = (...args) => {
  const r = spawnSync('node', ['tool/backup/restore.mjs', ...args], { cwd: new URL('../..', import.meta.url).pathname, encoding: 'utf8' });
  return { code: r.status, out: `${r.stdout}${r.stderr}` };
};

const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'mfly-restore-'));
const made = await packBackup(db, dir, { by: 'test' });
const text = zlib.gunzipSync(fs.readFileSync(made.file)).toString();
const parsed = JSON.parse(text);
check('the file is one valid JSON file with its name on it', parsed.meta.format === 'mavensfly-backup-1' && /^mavensfly-backup-.*\.json\.gz$/.test(made.name) && !fs.readdirSync(dir).some((n) => n.endsWith('.part')));
check('a collection of several pages is complete', Object.keys(parsed.data.finTxns).length === 620 && made.counts.finTxns === 620);
check('no key and no password is in it', !text.includes('never-in-the-file') && parsed.data.secrets === undefined && parsed.meta.leftOut.join() === 'secrets');
check('a top-level collection is not in it twice', Object.keys(parsed.data.documents).join() === 'top' && Object.keys(parsed.data['nested.documents']).join() === 'confirmedBookings/MF-BKG-1/documents/d1');

let r = restore(made.file);
check('the tool finds it whole', r.code === 0 && r.out.includes(`whole, ${made.records} records`), r.out);
r = restore(made.file, '--into', TO);
check('and puts it back', r.code === 0 && r.out.includes(`${made.records} records`), r.out);
const was = await everything(db);
delete was['secrets/smtp'];
const now = await everything(back);
const lost = Object.keys(was).filter((k) => !(k in now));
const extra = Object.keys(now).filter((k) => !(k in was));
const changed = Object.keys(was).filter((k) => k in now && !same(was[k], now[k]));
check(`all ${Object.keys(was).length} records came back, nothing else, nothing changed`, Object.keys(was).length === made.records && !lost.length && !extra.length && !changed.length, JSON.stringify({ lost, extra, changed }).slice(0, 600));

await back.doc('invoices/I1').update({ paidPkr: 77 });
r = restore(made.file, '--into', TO);
check('a database that holds anything is refused and left alone', r.code === 1 && /not empty/.test(r.out) && (await back.doc('invoices/I1').get()).data().paidPkr === 77, r.out);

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
check('a file from before this change is still read', r.code === 0 && /whole, 2 records/.test(r.out), r.out);

fs.rmSync(dir, { recursive: true });
console.log(`\nbackuprestore: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
