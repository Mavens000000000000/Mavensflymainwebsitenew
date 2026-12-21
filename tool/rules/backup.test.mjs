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

// Records kept inside another record, and what stays out.
await db.doc('confirmedBookings/B1/timeline/e1').set({ what: 'Confirmed' });
await db.doc('inquiries/L1/notes/n1').set({ text: 'call back' });
await db.doc('hotelRequests/H1/private/costing').set({ cost: 5 });
await db.doc('documents/top').set({ fileName: 'agreement.pdf' });
await db.doc('secrets/smtp').set({ pass: 'never-in-the-file' });
const r2 = await get();
j = JSON.parse(r2.text);
check('notes, timelines and supplier costs inside a record are in it, under their full path', j.data['nested.timeline']['confirmedBookings/B1/timeline/e1'].what === 'Confirmed' && j.data['nested.notes']['inquiries/L1/notes/n1'].text === 'call back' && j.data['nested.private']['hotelRequests/H1/private/costing'].cost === 5 && j.counts['nested.timeline'] === 1);
check('no key and no password is in it, and the file says so', !r2.text.includes('never-in-the-file') && j.meta.leftOut.join() === 'secrets');
check('the records of a nested kind that is also a collection are in it once', Object.keys(j.data.documents).join() === 'top' && j.counts['nested.documents'] === 0);

// A new kind of nested record must be added to the backup, or it is lost.
{
  const fs = await import('node:fs');
  const { NESTED } = require('../../functions/backup-file.js');
  const read = (p) => fs.readFileSync(new URL(`../../${p}`, import.meta.url), 'utf8');
  const inRules = [...read('firestore.rules').matchAll(/^ {6,}match \/(\w+)\/\{/gm)].map((m) => m[1]);
  check('every nested kind in the database rules is copied', inRules.length > 5 && inRules.every((n) => NESTED.includes(n)), inRules.filter((n) => !NESTED.includes(n)).join());
  const code = ['functions', 'server'].flatMap((d) => fs.readdirSync(new URL(`../../${d}`, import.meta.url)).filter((f) => f.endsWith('.js')).map((f) => `${d}/${f}`));
  const inCode = code.flatMap((f) => [...read(f).matchAll(/(\bdb|irestore\(\))?\s*\.collection\("(\w+)"\)/g)].filter((m) => !m[1]).map((m) => m[2]));
  check('and every one the server writes', inCode.length > 5 && inCode.every((n) => NESTED.includes(n)), [...new Set(inCode.filter((n) => !NESTED.includes(n)))].join());
}

// The phone is put down half-way: the server stops reading.
{
  const { randomBytes } = await import('node:crypto');
  for (let i = 0; i < 200; i++) await db.doc(`quoteDocs/Q1/files/F${i}`).set({ data: randomBytes(60000).toString('base64') });
  const group = db.collectionGroup;
  let pagesRead = 0;
  const slow = (q) => ({ startAfter: (d) => slow(q.startAfter(d)),
    get: async () => { pagesRead += 1; await new Promise((ok) => { setTimeout(ok, 30); }); return q.get(); } });
  db.collectionGroup = (n) => (n !== 'files' ? group(n)
    : { orderBy: (f) => ({ limit: (size) => slow(group(n).orderBy(f).limit(size)) }) });
  const logged = () => [...db.store.values()].filter((v) => v.action === 'Full backup downloaded').length;
  await get();
  const whole = pagesRead;
  const before2 = logged();
  pagesRead = 0;
  const phone = new AbortController();
  const x = await fetch(`http://127.0.0.1:${srv.address().port}/admin/backup`, { headers: { Authorization: 'Bearer x' }, signal: phone.signal });
  await x.body.getReader().read();
  phone.abort();
  await new Promise((ok) => { setTimeout(ok, 900); });
  check('a download that is closed stops the reading', whole === 11 && pagesRead < whole, `${pagesRead} of ${whole} pages`);
  check('and is not logged as downloaded', logged() === before2);
  db.collectionGroup = group;
}
srv.close();
console.log(`\nbackup: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
