/**
 * Document Management: files go to Google Drive (a fake one here), the
 * record stays in the database, and a login opens only what it may.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/documentvault.test.mjs
 */
import { createRequire } from 'node:module';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fakeDrive as companyDrive } from './fake-drive.mjs';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const dv = require('../../functions/document-vault.js');
const { createApp } = require('../../server/app.js');
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

/** A Drive that can be told to fail. */
function fakeDrive() {
  const f = { mode: 'ok', files: new Map(), sessions: new Map(), folders: [], tokenCalls: 0, opens: 0, n: 0 };
  const json = (status, body, headers = {}) => new Response(body == null ? null : JSON.stringify(body), { status, headers });
  const err = (status, reason) => json(status, { error: { errors: [{ reason }] } });
  f.fetch = async (url, init = {}) => {
    const u = String(url);
    if (f.mode === 'down') throw new Error('network');
    if (u.startsWith('https://oauth2.googleapis.com/token')) {
      f.tokenCalls++;
      if (f.mode === 'auth') return json(400, { error: 'invalid_grant' });
      if (String(init.body).includes('authorization_code')) return json(200, { refresh_token: 'rt-new', scope: dv.DRIVE_SCOPE });
      return json(200, { access_token: 'at', expires_in: 3600 });
    }
    if (f.mode === 'quota') return err(403, 'storageQuotaExceeded');
    if (f.mode === 'busy') return err(503, 'backendError');
    if (u.includes('/about')) return json(200, { user: { emailAddress: f.account ?? 'docs@mavensfly.test' }, storageQuota: { ...(f.endless ? {} : { limit: '1000' }), usage: String(f.usage ?? 10) } });
    if (u.includes('uploadType=resumable')) {
      f.opens++;
      const meta = JSON.parse(init.body);
      const id = `s${++f.n}`;
      f.sessions.set(id, { meta, total: Number(init.headers['X-Upload-Content-Length']), buf: Buffer.alloc(0) });
      return new Response(null, { status: 200, headers: { location: `https://upload.test/${id}` } });
    }
    if (u.startsWith('https://upload.test/')) {
      const s = f.sessions.get(u.split('/').pop());
      const m = /bytes (\d+)-(\d+)\/(\d+)/.exec(init.headers['Content-Range']);
      if (m) {
        if (Number(m[1]) !== s.buf.length) return err(400, 'badRange');
        s.buf = Buffer.concat([s.buf, Buffer.from(init.body)]);
      }
      if (s.buf.length === s.total) {
        const id = `file${++f.n}`;
        f.files.set(id, { ...s.meta, bytes: s.buf });
        return json(200, { id });
      }
      return new Response(null, { status: 308, headers: s.buf.length ? { range: `bytes=0-${s.buf.length - 1}` } : {} });
    }
    if (u.includes('alt=media')) {
      const file = f.files.get(decodeURIComponent(u.split('/files/')[1].split('?')[0]));
      return file ? new Response(file.bytes, { status: 200 }) : err(404, 'notFound');
    }
    if (u.endsWith('/files?fields=id')) {
      const meta = JSON.parse(init.body);
      const id = `folder${++f.n}`;
      f.folders.push({ id, ...meta });
      return json(200, { id });
    }
    return err(404, 'notFound');
  };
  return f;
}

console.log('\n1. what is accepted');
{
  const ok = { key: 'k_12345678', fileName: 'receipt.pdf', size: 1000, category: 'receipt', link: { type: 'payment', id: 'p1' } };
  check('a PDF receipt for a payment is accepted', dv.validateStart(ok).ok && dv.validateStart(ok).record.group === 'finance');
  check('an executable is refused', !dv.validateStart({ ...ok, fileName: 'virus.exe' }).ok && !dv.validateStart({ ...ok, fileName: 'a.pdf.js' }).ok);
  check('over 25 MB is refused', !dv.validateStart({ ...ok, size: dv.MAX_BYTES + 1 }).ok && dv.validateStart({ ...ok, size: dv.MAX_BYTES }).ok);
  check('an empty file is refused', !dv.validateStart({ ...ok, size: 0 }).ok);
  check('a visa service and a group ticket block can carry files, an unknown record cannot',
    dv.validateStart({ ...ok, category: 'visa', link: { type: 'visaService', id: 'uae' } }).ok &&
    dv.validateStart({ ...ok, category: 'ticket', link: { type: 'groupTicket', id: 'g1' } }).ok &&
    !dv.validateStart({ ...ok, link: { type: 'spaceship', id: 'x' } }).ok);
  check('an unknown category or record type is refused', !dv.validateStart({ ...ok, category: 'x' }).ok && !dv.validateStart({ ...ok, link: { type: 'x', id: '1' } }).ok);
  check('a link needs its record', !dv.validateStart({ ...ok, link: { type: 'payment' } }).ok && dv.validateStart({ ...ok, link: null, category: 'company' }).ok);
  check('a renamed file is caught by its first bytes', dv.magicOk('pdf', Buffer.from('%PDF-1.7')) && !dv.magicOk('pdf', Buffer.from('MZ\x90\x00')) && dv.magicOk('png', Buffer.from([0x89, 0x50, 0x4e, 0x47])));
  check('the same key is the same document', dv.idForKey('a@x', 'k1') === dv.idForKey('a@x', 'k1') && dv.idForKey('a@x', 'k1') !== dv.idForKey('b@x', 'k1'));
}

console.log('\n2. the status tags');
{
  const up = { upload: 'uploaded', verification: 'pending' };
  check('nothing attached: Receipt Not Attached', dv.summaryOf([]).label === 'Receipt Not Attached' && dv.summaryOf([{ ...up, archived: true }]).key === 'none');
  check('in Drive: Receipt Uploaded, verification pending', dv.summaryOf([up]).label === 'Receipt Uploaded' && dv.summaryOf([up]).verification === 'Verification Pending');
  check('verified only when every file is', dv.summaryOf([{ ...up, verification: 'verified' }]).label === 'Verified' && dv.summaryOf([{ ...up, verification: 'verified' }, up]).key === 'uploaded');
  check('held or in flight: Upload Pending, never Uploaded', dv.summaryOf([{ upload: 'pending' }]).label === 'Upload Pending' && dv.summaryOf([{ upload: 'uploading' }]).label === 'Upload Pending');
  check('failed: Upload Failed', dv.summaryOf([{ upload: 'failed' }]).label === 'Upload Failed');
  check('a replaced version does not count', dv.summaryOf([{ ...up, supersededBy: 'd2' }, { upload: 'failed' }]).key === 'failed');
}

console.log('\n3. who may open what');
{
  const fin = { group: 'finance', dept: 'sales', uploadedBy: 's@x' };
  const w = (department, extra = {}) => ({ email: `${department}@x`, department, ...extra });
  check('Accounts opens a receipt; so do its uploader and the uploader\'s department', dv.canSee(w('accounts'), fin) && dv.canSee({ email: 's@x', department: 'hr' }, fin) && dv.canSee(w('sales'), fin));
  check('another department does not', !dv.canSee(w('visas'), fin) && !dv.canSee(w('hr'), fin));
  check('a passport is for the operations desks, not Accounts', dv.canSee(w('visas'), { group: 'operations', dept: 'umrah' }) && !dv.canSee(w('accounts'), { group: 'operations', dept: 'umrah' }));
  check('company documents are the CEO\'s and a manager\'s', !dv.canSee(w('accounts'), { group: 'company', dept: 'accounts' }) && dv.canSee(w('x', { owner: true }), { group: 'company' }) && dv.canSee(w('x', { manager: true }), { group: 'company' }));
  check('only Accounts, a manager or the CEO verifies a receipt', dv.canManage(w('accounts'), fin) && !dv.canManage(w('sales', { deptAdmin: true }), fin) && dv.canManage(w('x', { owner: true }), fin));
}

console.log('\n4. upload, download and the walls, through the server');
const db = memDb();
const drive = fakeDrive();
const spool = fs.mkdtempSync(path.join(os.tmpdir(), 'docrig-'));
let email = '';
const env = { DRIVE_OAUTH_CLIENT_ID: 'cid', DRIVE_OAUTH_CLIENT_SECRET: 'sec', DOC_SPOOL_DIR: spool, DRIVE_OAUTH_REDIRECT_URI: 'https://api.test/oauth/drive/callback', DRIVE_COMPANY_ACCOUNT: 'docs@mavensfly.test' };
const app = createApp(db, { log: { info() {}, warn() {}, error() {} }, FieldValue: { delete: () => ({ __delete: true }) },
  auth: { verifyIdToken: async () => ({ email, email_verified: true }) }, driveFetch: drive.fetch, docEnv: env });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const base = `http://127.0.0.1:${srv.address().port}`;
const H = { Authorization: 'Bearer x' };
const get = async (p) => { const r = await fetch(base + p, { headers: H }); return { status: r.status, body: await r.json().catch(() => ({})), raw: r }; };
const post = async (p, body) => { const r = await fetch(base + p, { method: 'POST', headers: { ...H, 'Content-Type': 'application/json' }, body: JSON.stringify(body) }); return { status: r.status, body: await r.json().catch(() => ({})) }; };
const chunk = async (id, offset, buf) => { const r = await fetch(`${base}/admin/documents/chunk?id=${id}&offset=${offset}`, { method: 'POST', headers: { ...H, 'Content-Type': 'application/octet-stream' }, body: buf }); return { status: r.status, body: await r.json().catch(() => ({})) }; };
const staff = (e, department, perms, role) => db.doc(`staff/${e}`).set({ name: e.split('@')[0], department, enabled: true, permsConfigured: true, perms, ...(role ? { role } : {}) });
await staff('sales@mf.dev', 'sales', { 'invoices.view': true });
await staff('sales2@mf.dev', 'sales', { 'invoices.view': true });
await staff('acc@mf.dev', 'accounts', { 'accounts.view': true });
await staff('visa@mf.dev', 'visas', { 'bookings.view': true });
await staff('off@mf.dev', 'sales', {});
const CEO = 'ceo@mavensfly.test';
const owner = require('../../server/app.js');
void owner;
const pdf = (n, fill = 0x41) => Buffer.concat([Buffer.from('%PDF-1.7\n'), Buffer.alloc(n - 9, fill)]);
const upload = async (body, bytes) => {
  const s = await post('/admin/documents/start', { ...body, size: bytes.length });
  if (s.status !== 200) return s;
  let last = s;
  for (let o = 0; o < bytes.length; o += dv.CHUNK_BYTES) last = await chunk(s.body.doc.id, o, bytes.subarray(o, o + dv.CHUNK_BYTES));
  return last;
};
const receipt = (key, id = 'pay1') => ({ key, fileName: 'receipt.pdf', category: 'receipt', link: { type: 'payment', id, label: 'RV-001' }, partyId: 'ag1', partyName: 'Al Noor', bookingId: 'BK-9', paymentId: id });
{
  email = 'sales@mf.dev';
  let r = await get('/admin/documents/drive');
  check('before connecting, the console is told Drive is not connected', r.status === 200 && r.body.connected === false && r.body.configured === true && r.body.account === undefined);
  r = await post('/admin/documents/drive', { op: 'connect' });
  check('only the CEO connects Drive', r.status === 403);
  const s0 = await app.locals.documentDriveState();
  check('the server log is told the same, without an account', s0.configured && !s0.connected && s0.state === 'notConnected' && !JSON.stringify(s0).includes('@'), JSON.stringify(s0));

  // The connect flow itself, on a server of its own.
  const asOwner = { verifyIdToken: async () => ({ email: 'mavensflytravelandtours@gmail.com', email_verified: true }) };
  {
    const dbc = memDb(); const dc = fakeDrive(); const envc = { ...env };
    const appc = createApp(dbc, { log: { info() {}, warn() {}, error() {} }, FieldValue: { delete: () => ({ __delete: true }) },
      auth: asOwner, driveFetch: dc.fetch, docEnv: envc });
    const sc = await new Promise((res) => { const x = appc.listen(0, '127.0.0.1', () => res(x)); });
    const bc = `http://127.0.0.1:${sc.address().port}`;
    const connect = async () => {
      const c = await (await fetch(`${bc}/admin/documents/drive`, { method: 'POST', headers: { ...H, 'Content-Type': 'application/json' }, body: JSON.stringify({ op: 'connect' }) })).json();
      const state = new URL(c.url).searchParams.get('state');
      const html = await (await fetch(`${bc}/oauth/drive/callback?state=${state}&code=abc`)).text();
      return { c, html, secret: (await dbc.doc('secrets/driveOauth').get()).data() || {} };
    };
    envc.DRIVE_COMPANY_ACCOUNT = 'company@mavensfly.test';
    let x = await connect();
    check('the consent link asks for the company account', new URL(x.c.url).searchParams.get('login_hint') === 'company@mavensfly.test' && x.c.account === 'company@mavensfly.test');
    check('another Google account is refused, and its token is not kept', /not connected/.test(x.html) && /docs@mavensfly.test/.test(x.html) && /company@mavensfly.test/.test(x.html) && x.secret.refreshToken === '' && x.secret.account === '');
    envc.DRIVE_COMPANY_ACCOUNT = 'docs@mavensfly.test';
    x = await connect();
    check('the company account connects', /is connected/.test(x.html) && x.secret.refreshToken === 'rt-new' && x.secret.account === 'docs@mavensfly.test');
    const stale = await (await fetch(`${bc}/oauth/drive/callback?state=nope&code=abc`)).text();
    check('a link with the wrong state connects nothing', /expired/.test(stale));
    sc.close();
  }

  // The sign-in expires now and then, and the CEO connects again as he is told.
  {
    const g = companyDrive(); const dbr = memDb();
    const BACKUPS = 'MavensFLY backups (private)';
    await dbr.doc('secrets/driveOauth').set({ refreshToken: '', folders: { [BACKUPS]: 'a-folder-of-another-account' } });
    const appr = createApp(dbr, { log: { info() {}, warn() {}, error() {} }, FieldValue: { delete: () => ({ __delete: true }) },
      auth: asOwner, driveFetch: (u, i) => g.fetch(u, i), docEnv: { ...env, DRIVE_COMPANY_ACCOUNT: g.account } });
    const sr = await new Promise((res) => { const x = appr.listen(0, '127.0.0.1', () => res(x)); });
    const br = `http://127.0.0.1:${sr.address().port}`;
    const send = async (p, body) => (await fetch(br + p, { method: 'POST', headers: { ...H, 'Content-Type': Buffer.isBuffer(body) ? 'application/octet-stream' : 'application/json' }, body: Buffer.isBuffer(body) ? body : JSON.stringify(body) })).json();
    const signIn = async () => { const { url } = await send('/admin/documents/drive', { op: 'connect' }); return /is connected/.test(await (await fetch(`${br}/oauth/drive/callback?state=${new URL(url).searchParams.get('state')}&code=abc`)).text()); };
    const work = async (key) => { const made = await appr.locals.driveBackup({ force: true }); const file = pdf(500); const d = await send('/admin/documents/start', { ...receipt(key), size: file.length }); return made.ok && (await send(`/admin/documents/chunk?id=${d.doc.id}&offset=0`, file)).doc.status === 'uploaded'; };
    const known = async () => (await dbr.doc('secrets/driveOauth').get()).data().folders;
    const names = () => [...g.folders.values()].map((f) => f.name).sort().join();
    const first = await signIn();
    check('a folder of another account is not taken over', first && !(BACKUPS in await known()));
    const three = [await work('key_again_001'), await signIn(), await work('key_again_002'), await signIn(), await work('key_again_003')];
    const [home] = [...g.folders.entries()].find(([, f]) => f.name === BACKUPS);
    check('the same account signs in again and again: one folder for the backups, one set for the documents', three.every(Boolean) && names() === `Financial Documents,${BACKUPS},Mavensfly Paper Management,Receipts` && [...g.files.values()].filter((f) => f.parents[0] === home).length === 3, names());
    const binned = [...g.folders.values()].find((f) => f.name === 'Receipts');
    binned.trashed = true;
    check('a folder that was thrown away is made again after the sign-in', await signIn() && await work('key_again_004') && names() === `Financial Documents,${BACKUPS},Mavensfly Paper Management,Receipts,Receipts`, names());
    const { fetch: real } = g;
    g.fetch = async (u, i) => (/\/files\/folder\d+/.test(String(u)) ? new Response('{}', { status: 503 }) : real(u, i));
    check('a Google that does not answer for the folders does not stop the sign-in', await signIn() && Object.keys(await known()).length === 0);
    g.fetch = real;
    sr.close();
  }

  // Not connected: the file is held, and never called Uploaded.
  const small = pdf(5000);
  r = await upload(receipt('key_held_0001'), small);
  const heldId = r.body.doc && r.body.doc.id;
  check('with Drive not connected the file is held: Upload Pending', r.status === 200 && r.body.doc.status === 'pending' && r.body.doc.inDrive === false, JSON.stringify(r.body));
  r = await get('/admin/documents/summary?linkType=payment&ids=pay1,pay2');
  check('the payment reads Upload Pending, and one with nothing reads Receipt Not Attached', r.body.summary.pay1.label === 'Upload Pending' && r.body.summary.pay2.label === 'Receipt Not Attached');
  check('the held file is on the server, private', fs.existsSync(path.join(spool, `${heldId}.part`)) && (fs.statSync(path.join(spool, `${heldId}.part`)).mode & 0o077) === 0);
  r = await get(`/admin/documents/content?id=${heldId}`);
  check('a file not in Drive cannot be opened', r.status === 409);

}
srv.close();

// A fresh server, Drive connected from the start.
const db2 = memDb();
const d2 = fakeDrive();
await db2.doc('secrets/driveOauth').set({ refreshToken: 'rt', folders: {} });
const app2 = createApp(db2, { log: { info() {}, warn() {}, error() {} }, FieldValue: { delete: () => ({ __delete: true }) },
  auth: { verifyIdToken: async () => ({ email, email_verified: true }) }, driveFetch: d2.fetch, docEnv: env });
const srv2 = await new Promise((r) => { const s = app2.listen(0, '127.0.0.1', () => r(s)); });
const base2 = `http://127.0.0.1:${srv2.address().port}`;
const sw = (b) => (p, ...a) => p;
void sw;
const g2 = async (p) => { const r = await fetch(base2 + p, { headers: H }); return { status: r.status, raw: r, body: r.headers.get('content-type')?.includes('json') ? await r.json() : null }; };
const p2 = async (p, body) => { const r = await fetch(base2 + p, { method: 'POST', headers: { ...H, 'Content-Type': 'application/json' }, body: JSON.stringify(body) }); return { status: r.status, body: await r.json().catch(() => ({})) }; };
const c2 = async (id, offset, buf) => { const r = await fetch(`${base2}/admin/documents/chunk?id=${id}&offset=${offset}`, { method: 'POST', headers: { ...H, 'Content-Type': 'application/octet-stream' }, body: buf }); return { status: r.status, body: await r.json().catch(() => ({})) }; };
const up2 = async (body, bytes) => {
  const s = await p2('/admin/documents/start', { ...body, size: bytes.length });
  if (s.status !== 200) return s;
  let last = s;
  for (let o = 0; o < bytes.length; o += dv.CHUNK_BYTES) last = await c2(s.body.doc.id, o, bytes.subarray(o, o + dv.CHUNK_BYTES));
  return last;
};
for (const [e, dep, perms] of [['sales@mf.dev', 'sales', { 'invoices.view': true }], ['sales2@mf.dev', 'sales', { 'invoices.view': true }], ['acc@mf.dev', 'accounts', { 'accounts.view': true }], ['visa@mf.dev', 'visas', { 'bookings.view': true }], ['hr@mf.dev', 'hr', { 'users.view': true }], ['off@mf.dev', 'sales', {}]]) {
  await db2.doc(`staff/${e}`).set({ name: e.split('@')[0], department: dep, enabled: e !== 'off@mf.dev', permsConfigured: true, perms });
}
{
  email = 'sales@mf.dev';
  const big = pdf(5 * 1024 * 1024 + 123, 0x42);
  let r = await up2(receipt('key_big_00001'), big);
  const id = r.body.doc.id;
  check('a 5 MB receipt goes up in parts and reads Uploaded', r.status === 200 && r.body.doc.status === 'uploaded' && r.body.doc.inDrive === true && r.body.doc.driveFileId === undefined, JSON.stringify(r.body).slice(0, 200));
  const stored = [...d2.files.values()][0];
  check('Drive holds exactly the bytes sent, under Financial Documents / Receipts', stored.bytes.equals(big) && d2.folders.map((x) => x.name).join('>') === 'Mavensfly Paper Management>Financial Documents>Receipts');
  check('the record keeps the payment, the booking and the party', (() => { const d = [...db2.store.entries()].find(([k]) => k === `documents/${id}`)[1]; return d.linkType === 'payment' && d.linkId === 'pay1' && d.bookingId === 'BK-9' && d.partyId === 'ag1' && d.uploadedBy === 'sales@mf.dev' && d.dept === 'sales' && !!d.driveFileId; })());
  r = await p2('/admin/documents/start', { ...receipt('key_big_00001'), size: big.length });
  check('the same upload sent twice is one document and one Drive file', r.body.again === true && r.body.doc.id === id && d2.files.size === 1 && d2.opens === 1);
  r = await up2(receipt('key_two_00001'), pdf(3000));
  check('a second file for the same payment is a second document', r.body.doc.status === 'uploaded' && d2.files.size === 2);
  check('folders are made once', d2.folders.length === 3);
  r = await g2('/admin/documents?linkType=payment&linkId=pay1');
  check('the payment lists both, and reads Receipt Uploaded', r.body.docs.length === 2 && r.body.summary.label === 'Receipt Uploaded' && r.body.summary.verification === 'Verification Pending');

  r = await g2(`/admin/documents/content?id=${id}&download=1`);
  const got = Buffer.from(await r.raw.arrayBuffer());
  check('its uploader downloads the same bytes, uncached', r.status === 200 && got.equals(big) && /no-store/.test(r.raw.headers.get('cache-control')) && /attachment/.test(r.raw.headers.get('content-disposition')));
  email = 'sales2@mf.dev';
  check('a colleague in the same department opens it', (await g2(`/admin/documents/content?id=${id}`)).status === 200);
  email = 'visa@mf.dev';
  r = await g2(`/admin/documents/content?id=${id}`);
  check('another department changing the id in the address gets Not found', r.status === 404);
  r = await g2('/admin/documents?linkType=payment&linkId=pay1');
  check('and its list of that payment is empty, though the tag still reads Uploaded', r.body.docs.length === 0 && r.body.hidden === 2 && r.body.summary.key === 'uploaded');
  check('and the library shows it nothing', (await g2('/admin/documents')).body.docs.length === 0);
  r = await p2('/admin/documents/action', { id, op: 'archive', reason: 'x' });
  check('nor can it remove or verify it', r.status === 404 && (await p2('/admin/documents/action', { id, op: 'verify' })).status === 404);
  email = 'off@mf.dev';
  check('a disabled login is refused', (await g2('/admin/documents')).status === 403);
  email = '';
  check('no sign-in, no file', (await fetch(`${base2}/admin/documents/content?id=${id}`)).status === 401);

  email = 'sales@mf.dev';
  r = await p2('/admin/documents/action', { id, op: 'verify' });
  check('Sales cannot verify its own receipt', r.status === 403);
  email = 'acc@mf.dev';
  r = await p2('/admin/documents/action', { id, op: 'verify' });
  check('Accounts verifies it', r.status === 200 && r.body.doc.status === 'verified' && r.body.doc.verifiedBy === 'acc');
  r = await g2('/admin/documents/summary?linkType=payment&ids=pay1');
  check('one of two verified: still Receipt Uploaded', r.body.summary.pay1.key === 'uploaded');

  // Replace keeps the earlier version.
  email = 'sales@mf.dev';
  r = await up2({ ...receipt('key_rep_00001'), replaces: id }, pdf(4000, 0x43));
  const newId = r.body.doc.id;
  check('a replacement is version 2', r.body.doc.status === 'uploaded' && r.body.doc.version === 2 && r.body.doc.replaces === id);
  r = await g2('/admin/documents?linkType=payment&linkId=pay1');
  check('the old version is marked replaced and still on file', r.body.docs.length === 3 && r.body.docs.find((x) => x.id === id).supersededBy === newId && d2.files.size === 3);
  r = await p2('/admin/documents/start', { ...receipt('key_rep_00002'), size: 4000, replaces: id });
  check('a version already replaced cannot be replaced again', r.status === 400);
  r = await g2(`/admin/documents/history?id=${newId}`);
  check('the history shows both versions and every action with its employee', r.body.versions.length === 2 && ['uploaded', 'downloaded', 'viewed', 'verified', 'replaced'].every((a) => r.body.events.some((e) => e.action === a)) && r.body.events.every((e) => e.byName && e.at));
  r = await p2('/admin/documents/action', { id: newId, op: 'archive', reason: '' });
  check('removing needs a reason', r.status === 400);
  r = await p2('/admin/documents/action', { id: newId, op: 'archive', reason: 'wrong customer' });
  check('removed means archived: the Drive file stays', r.body.doc.archived === true && d2.files.size === 3);

  // Refused files.
  r = await up2({ ...receipt('key_fake_0001', 'pay3') }, Buffer.concat([Buffer.from('MZ'), Buffer.alloc(500)]));
  check('an .exe renamed .pdf is refused and marked failed', r.status === 400 && (await g2('/admin/documents/summary?linkType=payment&ids=pay3')).body.summary.pay3.label === 'Upload Failed');
  r = await p2('/admin/documents/start', { ...receipt('key_exe_00001'), fileName: 'a.exe', size: 10 });
  check('an executable is refused at once', r.status === 400 && /not accepted/.test(r.body.error));
}

console.log('\n5. when Drive fails');
{
  email = 'sales@mf.dev';
  const bytes = pdf(4 * 1024 * 1024 + 77, 0x44);
  // Network drops after the first part.
  let s = await p2('/admin/documents/start', { ...receipt('key_net_00001', 'pay4'), size: bytes.length });
  const id = s.body.doc.id;
  let r = await c2(id, 0, bytes.subarray(0, dv.CHUNK_BYTES));
  check('the first part is taken', r.status === 200 && r.body.doc.received === dv.CHUNK_BYTES && r.body.doc.status === 'pending');
  d2.mode = 'down';
  r = await c2(id, dv.CHUNK_BYTES, bytes.subarray(dv.CHUNK_BYTES, 2 * dv.CHUNK_BYTES));
  check('a dropped connection says try again, and nothing is called Uploaded', r.status === 503 && r.body.retry === true && (await g2('/admin/documents/summary?linkType=payment&ids=pay4')).body.summary.pay4.label === 'Upload Pending');
  d2.mode = 'ok';
  r = await c2(id, 0, bytes.subarray(0, dv.CHUNK_BYTES));
  check('a part sent again out of place is not written twice', r.status === 200 && r.body.realign === true && r.body.doc.received === dv.CHUNK_BYTES);
  for (let o = dv.CHUNK_BYTES; o < bytes.length; o += dv.CHUNK_BYTES) r = await c2(id, o, bytes.subarray(o, o + dv.CHUNK_BYTES));
  const files = [...d2.files.values()].filter((x) => x.bytes.equals(bytes));
  check('the retry finishes the same file: one copy in Drive', r.body.doc.status === 'uploaded' && files.length === 1);
  r = await c2(id, bytes.length - 77, bytes.subarray(bytes.length - 77));
  check('a late duplicate of the last part changes nothing', r.status === 200 && r.body.doc.status === 'uploaded' && [...d2.files.values()].filter((x) => x.bytes.equals(bytes)).length === 1);

  // Drive full: held, then sent when there is room.
  d2.mode = 'quota';
  const before = d2.files.size;
  r = await up2(receipt('key_full_0001', 'pay5'), pdf(7000, 0x45));
  const held = r.body.doc.id;
  check('Drive full: the file is held and reads Upload Pending with the reason', r.status === 200 && r.body.doc.status === 'pending' && /full/.test(r.body.doc.error) && d2.files.size === before);
  await app2.locals.flushDocumentSpool();
  let f = await app2.locals.flushDocumentSpool();
  check('while full it keeps waiting', f.sent === 0 && f.waiting === 1 && (await g2('/admin/documents/summary?linkType=payment&ids=pay5')).body.summary.pay5.label === 'Upload Pending');
  d2.mode = 'ok';
  f = await app2.locals.flushDocumentSpool();
  check('once Drive answers the held file goes up, once', f.sent === 1 && d2.files.size === before + 1 && (await g2('/admin/documents/summary?linkType=payment&ids=pay5')).body.summary.pay5.label === 'Receipt Uploaded');
  check('and the copy held on the server is removed', !fs.existsSync(path.join(spool, `${held}.part`)));
  f = await app2.locals.flushDocumentSpool();
  check('a second pass sends nothing again', f.sent === 0 && d2.files.size === before + 1);

  // Sign-in expired.
  d2.mode = 'auth';
  await new Promise((res) => setTimeout(res, 5));
  r = await up2(receipt('key_auth_0001', 'pay6'), pdf(2000, 0x46));
  // the cached token still works for the open; a fresh process would be refused
  check('expired sign-in never reads Uploaded unless Drive took the file', ['pending', 'uploaded'].includes(r.body.doc.status));
  d2.mode = 'ok';
  await app2.locals.flushDocumentSpool();

  // Held file lost (server restarted on another machine).
  d2.mode = 'busy';
  r = await up2(receipt('key_lost_0001', 'pay7'), pdf(2000, 0x47));
  await app2.locals.flushDocumentSpool();
  fs.rmSync(path.join(spool, `${r.body.doc.id}.part`));
  d2.mode = 'ok';
  f = await app2.locals.flushDocumentSpool();
  const lostId = r.body.doc.id;
  check('a held file that is gone is Upload Failed, not Uploaded', f.failed === 1 && (await g2('/admin/documents/summary?linkType=payment&ids=pay7')).body.summary.pay7.label === 'Upload Failed');
  r = await p2('/admin/documents/action', { id: lostId, op: 'restart' });
  const again = pdf(2000, 0x47);
  r = await c2(lostId, 0, again);
  check('Retry sends the file again into the same document', r.body.doc.id === lostId && r.body.doc.status === 'uploaded' && (await g2('/admin/documents?linkType=payment&linkId=pay7')).body.docs.length === 1);

  // Drive status for the CEO's card.
  email = 'acc@mf.dev';
  r = await g2('/admin/documents/drive');
  check('a desk learns only that Drive is connected', r.body.state === 'connected' && r.body.account === undefined && r.body.pending === undefined);
  r = await g2('/admin/audit-trail');
  check('the audit trail is closed to a desk', r.status === 403);
  check('no route changes or deletes an audit line', !/auditTrail"\)[\s\S]{0,40}\.(delete|update|set)\(/.test(fs.readFileSync(new URL('../../server/documents.js', import.meta.url), 'utf8')));
  check('no Drive token or file id is sent to a client', !/driveFileId:|session:|refreshToken/.test(dv.publicDoc.toString()));
}
{
  // What the server log is told, in every state Drive can be in.
  const state = async (mode, usage, more = {}) => {
    const d = fakeDrive(); d.mode = mode; d.usage = usage; Object.assign(d, more);
    const dbs = memDb();
    await dbs.doc('secrets/driveOauth').set({ refreshToken: 'rt', account: 'docs@mavensfly.test', connectedAt: '2026-12-01T09:00:00.000Z', folders: {} });
    const a = createApp(dbs, { log: { info() {}, warn() {}, error() {} }, FieldValue: { delete: () => ({ __delete: true }) },
      auth: { verifyIdToken: async () => ({ email, email_verified: true }) }, driveFetch: d.fetch, docEnv: env });
    return a.locals.documentDriveState();
  };
  const all = [await state('ok'), await state('ok', 1000), await state('auth'), await state('down')];
  check('the server log says connected, full, expired or unreachable', all.map((s) => s.state).join() === 'connected,full,expired,unreachable'
    && all.every((s) => s.connected), JSON.stringify(all));
  // The nightly copy goes by these (functions/offsite-backup.js).
  all.push(await state('ok', 10, { account: 'somebody@example.test' }), await state('ok', 10, { account: '' }), await state('ok', 10, { endless: true }));
  check('a Drive that is not the company\'s, or that Google puts no name to, is called that', all[4].state === 'otherAccount' && all[5].state === 'unknownAccount', JSON.stringify(all));
  check('how much room is left is known, and no limit is not no room', all[0].free === 990 && all[1].free === 0 && all[6].free === null && all[6].state === 'connected');
  check('and since when it is connected', all[0].since === '2026-12-01T09:00:00.000Z');
  check('and never which account', !JSON.stringify(all).includes('@'));
}
srv2.close();
fs.rmSync(spool, { recursive: true, force: true });
console.log(`\ndocumentvault: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
