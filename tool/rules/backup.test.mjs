// The CEO's full backup: every collection, counted, read-only.
import { spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { memDb, metered } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const { createApp } = require('../../server/app.js');
const { LEFT_OUT, NESTED, writeBackup } = require('../../functions/backup-file.js');
let pass = 0, fail = 0;
const check = (name, cond, extra = '') => { if (cond) { pass++; console.log(`  ok    ${name}`); } else { fail++; console.log(`  FAIL  ${name} ${extra}`); } };
const db = memDb();
await db.doc('staff/acc@example.test').set({ name: 'A', department: 'accounts', enabled: true, perms: { 'users.manage': true } });
await db.doc('invoices/I1').set({ number: 'I1', total: 5, note: 'quote " and , inside' });
await db.doc('invoices/I2').set({ number: 'I2' });
await db.doc('finTxns/T1').set({ voucher: 'sale', amountPkr: 5 });
await db.doc('parties/P1').set({ name: 'Al Noor', type: 'agent' });
let who = 'acc@example.test';
const said = [];
const app = createApp(db, { log: { info(...a) { said.push(a); }, warn() {}, error() {} },
  auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const get = async (q = '', headers = { Authorization: 'Bearer x' }) => {
  const x = await fetch(`http://127.0.0.1:${srv.address().port}/admin/backup${q}`, { headers });
  return { status: x.status, text: await x.text(), disp: x.headers.get('content-disposition') || '' };
};
check('no sign-in: 401', (await get('', {})).status === 401);
check('Accounts with user management: 403, the CEO only', (await get()).status === 403);
who = 'm.mukhtar.ali445@gmail.com';
// Two things are noted: the activity line, and what was read, for the automatic copies of the same day.
const records = () => JSON.stringify([...db.store.entries()].filter(([k]) => !k.startsWith('activity/') && k !== 'settings/driveBackup'));
const before = records();
const r = await get();
let j = null; try { j = JSON.parse(r.text); } catch { /* checked below */ }
check('the CEO gets one valid JSON file to keep', r.status === 200 && !!j && /attachment; filename="mavensfly-backup-\d{4}-\d\d-\d\d\.json"/.test(r.disp));
check('every document is in it, as stored', j.data.invoices.I1.note === 'quote " and , inside' && j.data.finTxns.T1.amountPkr === 5 && j.data.parties.P1.name === 'Al Noor' && !!j.data.staff['acc@example.test']);
check('with the count of each collection', j.counts.invoices === 2 && j.counts.finTxns === 1 && j.counts.parties === 1);
check('it changed nothing', before === records());
const noted = () => (db.store.get('settings/driveBackup') || {}).readSum;
check('how many records it read is noted, so that the next night knows', noted() === 5 && Object.keys(db.store.get('settings/driveBackup')).sort().join() === 'readDay,readSum', JSON.stringify(db.store.get('settings/driveBackup')));
check('and it is in the activity log, as the screen counts it', [...db.store.entries()].some(([k, v]) => k.startsWith('activity/') && v.action === 'Full backup downloaded' && v.detail === '5 documents in 4 collections'));
const c = JSON.parse((await get('?counts=1')).text);
check('the counts alone can be asked for, to check the file against', c.ok === true && c.counts.invoices === 2 && c.counts.invoices === j.counts.invoices);

// Records kept inside another record, and what stays out.
await db.doc('confirmedBookings/B1/timeline/e1').set({ what: 'Confirmed' });
await db.doc('inquiries/L1/notes/n1').set({ text: 'call back' });
await db.doc('hotelRequests/H1/private/costing').set({ cost: 5 });
await db.doc('documents/top').set({ fileName: 'agreement.pdf' });
await db.doc('secrets/smtp').set({ pass: 'never-in-the-file' });
await db.doc('settings/integrations').set({ sheetToken: 'never-in-the-file', googleSheetsApiKey: 'never-in-the-file', gatewayUrl: 'https://script.example.test/exec', pullMinutes: 5 });
await db.doc('settings/ticketing').set({ tpToken: 'never-in-the-file', markup: 3 });
const r2 = await get();
j = JSON.parse(r2.text);
const c2 = JSON.parse((await get('?counts=1')).text).counts;
check('notes, timelines and supplier costs inside a record are in it, under their full path', j.data['nested.timeline']['confirmedBookings/B1/timeline/e1'].what === 'Confirmed' && j.data['nested.notes']['inquiries/L1/notes/n1'].text === 'call back' && j.data['nested.private']['hotelRequests/H1/private/costing'].cost === 5 && j.counts['nested.timeline'] === 1);
check('the counts asked for name them too', NESTED.every((n) => c2[`nested.${n}`] === j.counts[`nested.${n}`]), JSON.stringify(c2));
check('no key and no password is in it, and the file names each one', !r2.text.includes('never-in-the-file') && j.meta.leftOut.join() === LEFT_OUT.join() && ['secrets', 'settings/integrations.sheetToken', 'settings/integrations.googleSheetsApiKey', 'settings/ticketing.tpToken'].every((n) => LEFT_OUT.includes(n)));
check('the rest of those settings is', j.data.settings.integrations.gatewayUrl === 'https://script.example.test/exec' && j.data.settings.integrations.pullMinutes === 5 && j.data.settings.ticketing.markup === 3);
check('and the settings themselves still hold their keys', db.store.get('settings/integrations').sheetToken === 'never-in-the-file');
check('the records of a nested kind that is also a collection are in it once', Object.keys(j.data.documents).join() === 'top' && j.counts['nested.documents'] === 0);
check('the log says how many records, and whether they are of one moment', said.some(([what, more]) => what === 'full backup downloaded' && more.records === Object.values(j.counts).reduce((a, b) => a + b, 0) && more.oneMoment === false), JSON.stringify(said.slice(-1)));

const fs = await import('node:fs');
const read = (p) => fs.readFileSync(new URL(`../../${p}`, import.meta.url), 'utf8');

// A new key must be left out, or it is carried about in every copy.
{
  const files = ['lib', 'functions', 'server'].flatMap((d) => fs.readdirSync(new URL(`../../${d}`, import.meta.url), { recursive: true })
    .filter((f) => /\.(dart|js)$/.test(f) && !f.includes('node_modules')).map((f) => `${d}/${f}`));
  const keys = files.flatMap((f) => {
    const text = read(f);
    return [...text.matchAll(/saveSettings\(\s*'(\w+)',|\.doc\(["']settings\/(\w+)["']\)\s*\.(?:set|update)\(/g)].flatMap((m) => {
      // What is saved: everything up to the bracket that closes the call.
      let end = m.index + m[0].length;
      for (let open = 1; open && end < text.length; end += 1) open += { '(': 1, ')': -1 }[text[end]] || 0;
      return [...text.slice(m.index + m[0].length, end).matchAll(/(?:[{,]\s*|['"])(\w*(?:token|secret|passw|api_?key)\w*)['"]?\s*:/gi)].map((k) => `settings/${m[1] || m[2]}.${k[1]}`);
    });
  });
  check('every key the console or the server saves with the settings is left out', keys.length > 2 && keys.every((k) => LEFT_OUT.includes(k)), `${[...new Set(keys)].filter((k) => !LEFT_OUT.includes(k)).join()} looks like a key: add it to KEY_FIELDS in functions/backup-file.js`);

  // The addresses of the two scripts stay in the file. No Google service is
  // given to them here, so touching one before the token is checked fails.
  const script = (name) => new Function('ContentService', 'PropertiesService', 'console', `${read(`tool/sheets/${name}`)}\nreturn { doPost, doGet };`)(
    { MimeType: {}, createTextOutput: (t) => ({ setMimeType: () => t }) },
    { getScriptProperties: () => ({ getProperty: () => 'the-token' }) }, { warn() {} });
  const post = (s, body) => s.doPost({ postData: { contents: JSON.stringify(body) } });
  const both = [script('mavensfly-gateway.gs'), script('mavensfly-sheet-endpoint.gs')];
  check('and both sheet scripts do nothing for somebody who has only their address', both.every((s) => [undefined, '', 'guess'].every((token) => /unauthori[sz]ed/.test(post(s, { token, action: 'email', email: { to: 'a@example.test', subject: 'x', body: 'x' } }))))
    && /unauthorised/.test(both[1].doGet({ parameter: { action: 'rows' } })) && !/quotes|rows/.test(both[0].doGet({ parameter: { action: 'readQuotes', sheetId: 'S1' } })));
}

// A new kind of nested record must be added to the backup, or it is lost.
{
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
  const read2 = noted();
  pagesRead = 0;
  const phone = new AbortController();
  const x = await fetch(`http://127.0.0.1:${srv.address().port}/admin/backup`, { headers: { Authorization: 'Bearer x' }, signal: phone.signal });
  await x.body.getReader().read();
  phone.abort();
  await new Promise((ok) => { setTimeout(ok, 900); });
  check('a download that is closed stops the reading', whole === 11 && pagesRead < whole, `${pagesRead} of ${whole} pages`);
  check('and is not logged as downloaded', logged() === before2);
  check('but what it had read by then is noted', noted() > read2 && noted() < read2 + 200 + 40, `${noted() - read2} of about 220`);
  db.collectionGroup = group;
}
srv.close();

// Every record as it stood at the moment of the first page.
{
  /** `misses` read-only transactions fail before one is answered. */
  const timed = (misses) => {
    const d = metered(memDb());
    for (let i = 0; i < 45; i++) d.store.set(`finTxns/T${100 + i}`, { i });
    d.store.set('finTxns/T100/blob/data', { data: 'x' });
    const seen = { sizes: new Set(), plain: 0, at: [], misses, db: d };
    const query = (q) => ({ orderBy: (f) => query(q.orderBy(f)), startAfter: (x) => query(q.startAfter(x)),
      limit: (n) => { seen.sizes.add(n); return query(q.limit(n)); },
      get: async (inside) => { if (!inside) seen.plain += 1; return { ...await q.get(), readTime: `moment ${seen.plain}` }; } });
    const { collection, collectionGroup } = d;
    d.collection = (n) => query(collection(n));
    d.collectionGroup = (n) => query(collectionGroup(n));
    d.runTransaction = async (fn, options) => {
      seen.at.push(options);
      if (seen.misses > 0) { seen.misses -= 1; throw new Error('14 UNAVAILABLE'); }
      return fn({ get: (q) => q.get(true) });
    };
    return seen;
  };
  const copy = async (seen) => { let text = ''; const made = await writeBackup(seen.db, (t) => { text += t; }); return { made, file: JSON.parse(text), text }; };
  const [good, dropped, refused] = [timed(0), timed(2), timed(1e9)];
  const [a, b, c] = await Promise.all([copy(good), copy(dropped), copy(refused)]);
  check('after the first page every page is read as it stood then, and nothing is written', good.plain === 1 && good.at.length > 10 && good.at.every((o) => o.readOnly === true && o.readTime === 'moment 1') && a.file.oneMoment === true && a.made.oneMoment === true);
  check('a line that drops twice does not cost the moment', dropped.plain === 1 && b.file.oneMoment === true && b.file.counts.finTxns === 45);
  check('a database that refuses it is read in the ordinary way, the file says so, and the copy is whole', refused.at.length === 3 && c.file.oneMoment === false && c.made.oneMoment === false && c.file.counts.finTxns === 45 && c.file.counts['nested.blob'] === 1);
  check('and no record is read twice for it', good.db.reads === refused.db.reads, `${good.db.reads} and ${refused.db.reads}`);
  check('every page of every kind asks for 20 records', [good, refused].every((s) => [...s.sizes].join() === '20'), [...good.sizes].join());
}

// The website keeps the bank receipt inside the booking: 400 of 600 KB,
// and 400 scans inside one booking, with less memory than one page of 300
// would need.
{
  const child = spawnSync(process.execPath, ['--max-old-space-size=96', '-e', `
    const { writeBackup } = require(${JSON.stringify(require.resolve('../../functions/backup-file.js'))});
    const picture = (i) => JSON.parse(JSON.stringify({ i, data: String.fromCharCode(65 + (i % 26)).repeat(600000) }));
    const query = (kind, from = 0, size = 0) => ({ orderBy: () => query(kind, from, size), limit: (n) => query(kind, from, n), startAfter: (d) => query(kind, d.i + 1, size),
      get: async () => ({ docs: Array.from({ length: kind === 'bookings' || kind === 'documents' ? Math.min(size, 400 - from) : 0 }, (_, n) => {
        const i = from + n;
        const data = picture(i);
        return { i, id: 'B' + i, ref: { path: kind === 'bookings' ? 'bookings/B' + i : 'bookings/B1/documents/D' + i }, data: () => data };
      }) }) });
    let bytes = 0;
    writeBackup({ listCollections: async () => [{ id: 'bookings' }], collection: query, collectionGroup: query }, (t) => { bytes += t.length; })
      .then((made) => { console.log(made.records, bytes); }, (e) => { console.error(e); process.exit(1); });`], { encoding: 'utf8' });
  const [records, bytes] = child.stdout.split(' ').map(Number);
  check('800 pictures, 480 MB, are written with 96 MB of memory', child.status === 0 && records === 800 && bytes > 480e6, `${child.stdout}${child.stderr.slice(0, 300)}`);
}
console.log(`\nbackup: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
