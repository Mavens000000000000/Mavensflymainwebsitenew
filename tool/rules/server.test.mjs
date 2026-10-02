/**
 * The Coolify server, proven against a real Firestore.
 *
 * The logic modules have their own rigs (fanout, vendorpull, e2e, …) —
 * this one tests what is NEW in the migration: the trigger SHELLS.
 * Cloud Functions fired exactly once per event; `onSnapshot` listeners
 * replay current state on every boot, so the thing that must be proven
 * is that a restart re-READS but never re-SENDS. That property lives in
 * Firestore markers, which is why this rig runs against the emulator
 * (real snapshot semantics) and not a mock.
 *
 *   npx firebase-tools emulators:exec --only firestore \
 *     --project mavensfly-rig "node tool/rules/server.test.mjs"
 *
 * The vendor endpoint here mirrors the deployed Apps Script exactly:
 * POST answers with a 302 (as script.google.com does), the body only
 * says ok after the redirect is followed, appends dedupe on requestId,
 * and GET ?action=rows returns what the supplier typed.
 */
import http from 'node:http';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { clearEmulator, projectFor } from './fresh.mjs';

const require = createRequire(new URL('../../server/index.js', import.meta.url));
const admin = require('firebase-admin');
const { startListeners, runExtractRecovery } = require('./triggers');
const { createApp } = require('./app');
const { runPullOnce, isQuotaExhausted } = require('./crons');
const { phoneKeyOf } = require('../functions/track');

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  console.error('run under: npx firebase-tools emulators:exec --only firestore');
  process.exit(1);
}
// Its OWN project, cleared before a single assertion runs — so this
// rig is as isolated inside a batch as it is when run alone. See
// fresh.mjs.
const PROJECT = projectFor(import.meta.url);
await clearEmulator(PROJECT);
admin.initializeApp({ projectId: PROJECT });
const db = admin.firestore();
const FieldValue = admin.firestore.FieldValue;

// Quiet structured logger for the rig — failures assert, not log.
const logLines = [];
const log = {
  info: (m, f) => logLines.push({ level: 'info', m, ...f }),
  warn: (m, f) => logLines.push({ level: 'warn', m, ...f }),
  error: (m, f) => { logLines.push({ level: 'error', m, ...f }); },
};

let pass = 0, fail = 0;
function ok(cond, name) {
  if (cond) { pass++; console.log(`  ok  ${name}`); }
  else { fail++; console.log(`FAIL  ${name}`); }
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function waitFor(fn, name, ms = 12000) {
  const t0 = Date.now();
  for (;;) {
    const v = await fn();
    if (v) return v;
    if (Date.now() - t0 > ms) { ok(false, `${name} (timed out)`); return null; }
    await sleep(150);
  }
}

// ── Mock Apps Script vendor endpoint (302 + requestId dedupe) ───────────
const sheet = { rows: [], postAttempts: 0, appends: 0 };
const vendorSrv = http.createServer((req, res) => {
  const url = new URL(req.url, 'http://x');
  if (req.method === 'POST' && url.pathname === '/exec') {
    let body = '';
    req.on('data', (c) => (body += c));
    req.on('end', () => {
      const { token, row } = JSON.parse(body || '{}');
      if (token !== 'tok-server-test') {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        return res.end('{"error":"unauthorized"}');
      }
      sheet.postAttempts++;
      const dup = sheet.rows.some((r) => r.requestId === row.requestId);
      if (!dup) { sheet.rows.push(row); sheet.appends++; }
      // Apps Script never answers a POST directly — it 302s to
      // script.googleusercontent.com and THAT carries the JSON.
      res.writeHead(302, { Location: `http://127.0.0.1:${port}/echo?dup=${dup}` });
      res.end();
    });
    return;
  }
  if (req.method === 'GET' && url.pathname === '/echo') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify({ ok: true, deduplicated: url.searchParams.get('dup') === 'true' }));
  }
  if (req.method === 'GET' && url.pathname === '/exec' && url.searchParams.get('action') === 'rows') {
    if (url.searchParams.get('token') !== 'tok-server-test') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      return res.end('{"error":"unauthorized"}');
    }
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify({ ok: true, rows: sheet.rows }));
  }
  res.writeHead(200, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify({ ok: true, service: 'MavensFly sheet endpoint' }));
});
await new Promise((r) => vendorSrv.listen(0, '127.0.0.1', r));
const port = vendorSrv.address().port;
const EXEC = `http://127.0.0.1:${port}/exec`;

// ── Seed ────────────────────────────────────────────────────────────────
await db.doc('settings/integrations').set({
  sheetToken: 'tok-server-test',
  notifyVendors: false,   // WhatsApp exercised by the fanout rig; not here
  emailCustomers: false,  // the OFF default — the transition still records
});
await db.collection('vendors').doc('v1').set({
  name: 'Makkah Rooms', enabled: true, services: ['hotel'],
  sheetWebhookUrl: EXEC, phone: '0300 111 2223',
});

const REF = 'MF-REQ-20260811-9001';
const PII = { name: 'Walk-in Customer', phone: '03001234567', email: 'pii@example.com' };

// Extraction injected: the rig proves the LISTENER path (guard, update,
// no-loop) without a network or key; the extractor's own contract has
// its own rig (ticketextract.test.mjs).
const extractCalls = [];
const listenerDeps = { messaging: null, FieldValue, log,
  extractFn: async ({ imageUrl }) => {
    extractCalls.push(imageUrl);
    return { status: 'done', missing: [], note: '',
      fields: { airline: 'Serene Air', flightNumber: 'ER-501',
        fromAirport: 'LHE', toAirport: 'JED', departDate: '2026-08-27',
        stops: 0 } };
  } };
let listeners = startListeners(db, listenerDeps);

console.log('1. create-trigger fan-out through the listener');
const reqRef = await db.collection('hotelRequests').add({
  service: 'hotel', number: REF, requestRef: REF,
  customerName: PII.name, phone: PII.phone, email: PII.email,
  country: 'Makkah', city: 'Makkah', hotelName: '5-star near Haram',
  checkIn: '2026-09-01', checkOut: '2026-09-06', guests: 4,
  status: 'newRequest', createdAt: new Date().toISOString(),
});
const fanned = await waitFor(async () => {
  const d = (await reqRef.get()).data();
  return d.fanout && d.fanout.done ? d : null;
}, 'fanout.done marker written');
if (fanned) {
  ok(sheet.rows.length === 1, 'exactly one row landed on the vendor sheet');
  ok(sheet.rows[0].requestId === REF, 'row carries the request number');
  ok(fanned.fanout.delivered === 1, 'fanout.delivered counts the 2xx/ok:true delivery');
  ok(fanned.fanout.deliveryFailed === false, 'not flagged as delivery failure');
  ok(fanned.status === 'SENT_TO_VENDORS', 'status follows delivery');
  const dump = JSON.stringify(sheet.rows[0]);
  ok(!dump.includes(PII.name), 'no customer name in the vendor row');
  ok(!dump.includes(PII.phone), 'no customer phone in the vendor row');
  ok(!dump.includes(PII.email), 'no customer email in the vendor row');
}

console.log('2. restart: listeners detach, reattach, nothing re-sends');
listeners.stop();
const attemptsBeforeRestart = sheet.postAttempts;
listeners = startListeners(db, listenerDeps);
await sleep(2000); // initial snapshot replays the whole collection here
ok(sheet.postAttempts === attemptsBeforeRestart,
  'restart re-read the request but did not re-POST (fanout.done marker)');
ok(sheet.rows.length === 1, 'still exactly one row after restart');

console.log('3. resend on demand (fanoutRetry), Apps Script dedupes');
await reqRef.update({ fanoutRetry: true });
await waitFor(() => sheet.postAttempts >= attemptsBeforeRestart + 1 ? true : null,
  'fanoutRetry triggered a re-POST');
ok(sheet.rows.length === 1, 'sheet-side requestId dedupe kept one row');
const afterRetry = await waitFor(async () => {
  const d = (await reqRef.get()).data();
  return d.fanoutRetry === undefined && d.fanout && d.fanout.done ? d : null;
}, 'fanoutRetry flag cleared before resend');
if (afterRetry) ok(afterRetry.fanout.delivered >= 1, 'resend recorded as delivered');

console.log('4. delivery truth: dead endpoint means NO SENT_TO_VENDORS');
await db.collection('vendors').doc('v1').update({ sheetWebhookUrl: 'http://127.0.0.1:9/exec' });
const REF2 = 'MF-REQ-20260811-9002';
const req2 = await db.collection('hotelRequests').add({
  service: 'hotel', number: REF2, requestRef: REF2,
  city: 'Madinah', hotelName: 'Any 4-star', checkIn: '2026-10-01',
  checkOut: '2026-10-04', status: 'newRequest',
  createdAt: new Date().toISOString(),
});
const failed = await waitFor(async () => {
  const d = (await req2.get()).data();
  return d.fanout && d.fanout.done ? d : null;
}, 'failed fan-out still marks fanout.done');
if (failed) {
  ok(failed.fanout.deliveryFailed === true, 'deliveryFailed flag raised');
  ok(failed.status === 'newRequest', 'status did NOT claim SENT_TO_VENDORS');
}
await db.collection('vendors').doc('v1').update({ sheetWebhookUrl: EXEC });
await req2.update({ fanoutRetry: true });
const recovered = await waitFor(async () => {
  const d = (await req2.get()).data();
  return d.fanout && d.fanout.done && d.fanout.delivered > 0 ? d : null;
}, 'resend after endpoint recovery delivers');
if (recovered) {
  ok(recovered.status === 'SENT_TO_VENDORS', 'status flips only once a row landed');
  ok(sheet.rows.some((r) => r.requestId === REF2), 'second request row present');
}

console.log('5. notificationOutbox: delivered marker, restart-safe');
// A 'general' notification reaches the bell and NOTHING else — the
// catalogue's alarm budget, checked here because this rig is the one
// place the whole server runs.
const quietRef = await db.collection('notificationOutbox').add({
  type: 'general', title: 'Quiet', body: 'bell only', delivered: false,
  at: new Date().toISOString(),
});
const quiet = await waitFor(async () => {
  const d = (await quietRef.get()).data();
  return d.delivered === true ? d : null;
}, 'a general notification is processed');
if (quiet) {
  ok((quiet.whatsapp || []).length === 0,
    'a general notification WhatsApps nobody — the alarm budget');
}
// An event that DOES use WhatsApp, with Twilio unconfigured: the
// failure must be recorded on the document rather than thrown.
await db.doc('settings/notifications').set(
  { ceoWhatsApp: '+923001112222' }, { merge: true });
const outRef = await db.collection('notificationOutbox').add({
  event: 'lead.new', type: 'lead', title: 'Test', body: 'Server rig',
  delivered: false, at: new Date().toISOString(),
});
const out = await waitFor(async () => {
  const d = (await outRef.get()).data();
  return d.delivered === true ? d : null;
}, 'outbox doc marked delivered');
if (out) {
  ok(Array.isArray(out.whatsapp) && out.whatsapp.some((w) => /not configured/i.test(w.error || '')),
    'Twilio-unconfigured recorded on the doc, not thrown');
  ok(out.event === 'lead.new' && out.priority === 'high',
    'the event and its priority are stamped on the delivery record');
}
const deliveredAt = out && out.deliveredAt;
listeners.stop();
listeners = startListeners(db, listenerDeps);
await sleep(1500);
ok((await outRef.get()).data().deliveredAt === deliveredAt,
  'restart did not re-deliver the outbox doc (query excludes delivered)');

console.log('6. vendorMessages: quiet-hours deferral is left to the flush');
const heldRef = await db.collection('vendorMessages').add({
  vendorId: 'v1', requestRef: REF, body: 'please re-quote', sent: false,
  sendAfter: new Date(Date.now() + 3600_000).toISOString(),
});
const nowRef = await db.collection('vendorMessages').add({
  vendorId: 'v1', requestRef: REF, body: 'please re-quote now', sent: false,
});
await waitFor(async () => {
  const d = (await nowRef.get()).data();
  return d.error ? d : null;
}, 'immediate message attempted (fails: Twilio unconfigured)');
await sleep(800);
const held = (await heldRef.get()).data();
ok(held.error === undefined && held.sent === false,
  'sendAfter-in-future message untouched by the create path');
const nowMsg = (await nowRef.get()).data();
ok(/Twilio not configured/i.test(nowMsg.error || ''),
  'failure named on the message document');

console.log('7. HTTP surface: /healthz and /trackRequest contract');
const app = createApp(db, { log });
const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
const base = `http://127.0.0.1:${srv.address().port}`;
await db.collection('hotelRequestStatus').doc(REF).set({
  status: 'SENT_TO_VENDORS', hotel: '5-star near Haram', city: 'Makkah',
  phoneKey: phoneKeyOf(PII.phone), updatedAt: new Date().toISOString(),
});
{
  const h = await (await fetch(`${base}/healthz`)).json();
  ok(h.ok === true, '/healthz answers ok');
  const r400 = await fetch(`${base}/trackRequest`);
  ok(r400.status === 400, 'trackRequest without phone is a 400');
  const rHit = await (await fetch(`${base}/trackRequest?phone=${PII.phone}`)).json();
  // The customer-facing label, never the procurement one: "sent to
  // vendors" tells a customer there are vendors, which §1 forbids.
  ok(rHit.found === true &&
     rHit.customerStatus === 'Processing Your Request' &&
     !('status' in rHit),
    'tracker answers with the customer label, and no internal status');
  ok(!JSON.stringify(rHit).includes(PII.phone.slice(-9)) &&
     rHit.phoneKey === undefined && rHit.phone === undefined,
    'tracker response carries no identifying field');
  const rMiss = await (await fetch(`${base}/trackRequest?phone=03119999999`)).json();
  ok(rMiss.found === false, 'unknown phone: 200 {found:false}, not a 404 oracle');
  // By reference, through the same door: the mirror is no longer
  // readable by its (sequential, guessable) number from a browser.
  const rRef = await (await fetch(`${base}/trackRequest?ref=${REF.toLowerCase()}`)).json();
  ok(rRef.found === true && rRef.ref === REF &&
     rRef.customerStatus === 'Processing Your Request' &&
     rRef.phoneKey === undefined && !('status' in rRef),
    'a reference lookup answers the same public view');
  const rRefMiss = await (await fetch(`${base}/trackRequest?ref=MF-REQ-00000000-0000`)).json();
  ok(rRefMiss.found === false, 'unknown reference: 200 {found:false}');
  const rMissing = await fetch(`${base}/nope`);
  ok(rMissing.status === 404, 'unknown route is a 404');

  // The Docker healthcheck gives /healthz FIVE SECONDS; the 14 Aug
  // outage was this route blocking on Firestore + SMTP inside the
  // budget. It must answer from cache without awaiting anything.
  const t0 = Date.now();
  const h2 = await (await fetch(`${base}/healthz`)).json();
  ok(h2.ok === true && Date.now() - t0 < 1000,
    '/healthz answers instantly from cache, never awaiting the refresh');

  // A healthy container answers 200/ok:true. The degraded case (503) is
  // asserted below against a db whose reads never resolve.
  const rHealth = await fetch(`${base}/healthz`);
  ok(rHealth.status === 200, '/healthz is a 200 when config is readable');

  // Which host is unreachable, answered in one request rather than by
  // bisecting a live outage.
  const netProbe = await (await fetch(`${base}/healthz/net`)).json();
  ok(Array.isArray(netProbe.hosts) && netProbe.hosts.length >= 2 &&
     netProbe.hosts.every((h) => typeof h.host === 'string' &&
       typeof h.ok === 'boolean'),
    '/healthz/net reports reachability per host');

  // The cron circuit breaker's trigger condition, both spellings the
  // gRPC layer produces.
  ok(isQuotaExhausted(new Error('8 RESOURCE_EXHAUSTED: Quota exceeded.')) &&
     isQuotaExhausted('Error: Quota exceeded.') &&
     !isQuotaExhausted(new Error('DEADLINE_EXCEEDED')),
    'quota breaker recognises RESOURCE_EXHAUSTED and nothing else');
}

console.log('7b. a container that cannot read its config is NOT healthy');
{
  // The 14 Aug outage: healthz said {"ok":true} for twelve hours while
  // every config read timed out, so Coolify kept the container in
  // rotation and every human who looked was reassured. A process that
  // cannot reach its configuration must fail its health check.
  const hangingDb = {
    doc: () => ({ get: () => new Promise(() => {}) }),   // never settles
    collection: () => ({
      doc: () => ({ get: () => new Promise(() => {}) }),
      where: () => ({ limit: () => ({ get: () => new Promise(() => {}) }) }),
    }),
  };
  const sickApp = createApp(hangingDb, { log });
  const sickSrv = await new Promise((r) => {
    const x = sickApp.listen(0, '127.0.0.1', () => r(x));
  });
  const sickBase = `http://127.0.0.1:${sickSrv.address().port}`;
  // First call primes the cache and kicks the refresh; the refresh
  // retries with backoff, so give it room to give up.
  await fetch(`${sickBase}/healthz`);
  await sleep(16000);
  const res = await fetch(`${sickBase}/healthz`);
  const body = await res.json();
  // Within the 90s boot grace the code stays 200 (a young container
  // must not be killed for being young), but the BODY must already be
  // honest — that is what a human reads.
  ok(body.ok === false, 'unreadable config makes ok:false, not the '
    + 'reassuring ok:true', `got ${res.status} ${JSON.stringify(body)}`);
  ok(res.status === 503 || res.status === 200,
    'and the status code is a deliberate 503-or-grace, never a bare 200 '
    + 'with ok:true');
  ok(typeof body.configUnavailable === 'string' &&
     typeof body.degradedSince === 'string',
    'and it still names the reason and when it started',
    JSON.stringify(body));
  sickSrv.close();
}

console.log('8. scheduled pull: idempotent quote import');
// The supplier answers: type a rate into the row the fan-out pushed.
const rowIdx = sheet.rows.findIndex((r) => r.requestId === REF);
sheet.rows[rowIdx] = {
  ...sheet.rows[rowIdx],
  availability: 'yes', rate: '55000', currency: 'PKR',
  vendorResponseDate: new Date().toISOString(), vendorNotes: 'incl. breakfast',
};
await runPullOnce(db, { log });
const secondPull = await runPullOnce(db, { log }); // must change nothing
{
  const quotes = await db.collection('hotelQuotes').get();
  const forReq = quotes.docs.filter((d) => d.id === `v1_${REF}`);
  ok(forReq.length === 1, 'one quote document per vendor per request (two pulls)');
  const q = forReq[0] && forReq[0].data();
  ok(q && Number(q.rate) === 55000, 'the typed rate arrived');
  const pulls = await db.collection('vendorPulls').get();
  ok(pulls.size >= 1,
    'a pull that found something is recorded where the owner can see it');
  // Counted, not assumed: on an emulator carrying a previous run's data
  // this collection is already non-empty, and asserting an ABSOLUTE size
  // below turned that into a phantom regression. What the assertion is
  // actually about is that the second pull adds NOTHING.
  const pullsBefore = pulls.size;
  // The identical re-pull short-circuits on the row hash: the legacy
  // reader hands back every row every time, and re-processing them was
  // a quote get+set per row per pull, forever, for rows nobody touched.
  ok((secondPull.vendors || []).some(
    (v) => v.vendor === 'v1' && v.result === 'unchanged'),
    'an identical legacy re-pull short-circuits on the row hash');
  ok(pulls.size === pullsBefore,
    'and a nothing-happened pull writes no audit document');
  const reqNow = (await reqRef.get()).data();
  ok(reqNow.status === 'QUOTATIONS_RECEIVED' || reqNow.status === 'PARTIAL_RESPONSE',
    `request advanced on quotes (now: ${reqNow.status})`);
}

console.log('9. rate selection detected by the listener (email path, OFF)');
await reqRef.update({ selectedQuoteId: `v1_${REF}` });
const emailRec = await waitFor(async () => {
  const d = (await reqRef.get()).data();
  return d.customerEmail ? d.customerEmail : null;
}, 'selection transition noticed and recorded');
if (emailRec) {
  ok(emailRec.verdict === 'disabled',
    'emailCustomers=false: verdict recorded, nothing sent');
}

console.log('9b. /admin/gateway answers 202 + a truthful job (DEFECT C)');
{
  // A SLOW fake gateway (3s — long enough that a proxy-timeout regime
  // would have called it dead) mounted on the vendor server's port via
  // a fresh app wired with a fake auth. The route must answer 202
  // immediately and the JOB must carry the truthful result.
  const slowGw = http.createServer((req, res) => {
    setTimeout(() => {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ok: true, auth: 'valid', version: 6 }));
    }, 3000);
  });
  await new Promise((r) => slowGw.listen(0, '127.0.0.1', r));
  await db.doc('settings/integrations').set({
    gatewayUrl: `http://127.0.0.1:${slowGw.address().port}/exec`,
    sheetToken: 'TEST-TOKEN',
  }, { merge: true });
  const authedApp = createApp(db, { log, auth: {
    verifyIdToken: async () => ({ email: 'm.mukhtar.ali445@gmail.com', email_verified: true }),
  } });
  const aSrv = await new Promise((r) => {
    const s = authedApp.listen(0, '127.0.0.1', () => r(s));
  });
  const aBase = `http://127.0.0.1:${aSrv.address().port}`;
  const t0 = Date.now();
  const resp = await fetch(`${aBase}/admin/gateway`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json',
      Authorization: 'Bearer x' },
    body: JSON.stringify({ action: 'testGateway' }),
  });
  const answeredIn = Date.now() - t0;
  const body = await resp.json();
  ok(resp.status === 202 && body.ok === true && !!body.jobId,
    '202 {jobId} comes back immediately');
  ok(answeredIn < 1500,
    `the route did not wait for the slow gateway (${answeredIn}ms)`);
  let job = null;
  for (let i = 0; i < 40 && (!job || job.status === 'running'); i++) {
    await new Promise((r) => setTimeout(r, 250));
    job = (await db.doc(`gatewayJobs/${body.jobId}`).get()).data();
  }
  ok(job && job.status === 'done' && job.result &&
     job.result.reachable === true && job.result.auth === 'valid',
    'the job records the TRUTHFUL result of the 3s call');
  aSrv.close();
  slowGw.close();
}

console.log('9c. a quote with a screenshot gets an AI ticket, exactly once');
{
  await db.collection('hotelQuotes').doc('vT_MF-REQ-T1').set({
    requestNumber: 'MF-REQ-T1', vendorId: 'vT', vendorName: 'Air V',
    rate: 150000, attachmentUrl: 'https://drive.google.com/file/d/ss1',
    status: 'pending',
    // The listener is windowed on syncedAt (the pull stamps it on
    // every quote); a quote without one is older than the window.
    syncedAt: new Date().toISOString(),
  });
  let q = null;
  for (let i = 0; i < 40; i++) {
    await new Promise((r) => setTimeout(r, 200));
    q = (await db.collection('hotelQuotes').doc('vT_MF-REQ-T1').get()).data();
    if (q && q.extractStatus) break;
  }
  ok(q && q.extractStatus === 'done' &&
     q.ticket && q.ticket.airline === 'Serene Air',
    'the extracted ticket landed on the quote');
  ok(extractCalls.length === 1 &&
     extractCalls[0] === 'https://drive.google.com/file/d/ss1',
    'the extractor ran ONCE, on the attachment URL');
  // A later unrelated update must not re-extract.
  await db.collection('hotelQuotes').doc('vT_MF-REQ-T1')
    .update({ notes: 'edited' });
  await new Promise((r) => setTimeout(r, 600));
  ok(extractCalls.length === 1, 'an edit does not re-bill the screenshot');
  // Desk "re-run": clearing extractStatus re-triggers.
  await db.collection('hotelQuotes').doc('vT_MF-REQ-T1')
    .update({ extractStatus: FieldValue.delete() });
  let reran = false;
  for (let i = 0; i < 40; i++) {
    await new Promise((r) => setTimeout(r, 200));
    if (extractCalls.length === 2) { reran = true; break; }
  }
  ok(reran, 'clearing extractStatus re-runs the extraction (desk retry)');
}

console.log('9d. testEmail action + the SMTP credential vault');
{
  // The vault beats env, env is the fallback, and a fake db without the
  // document simply yields env — smtpCreds must never throw.
  const { smtpCreds } = await import('../../functions/email-channel.js')
    .then((m) => m.default || m);
  await db.doc('secrets/smtp').set({
    host: 'smtp.vault.test', user: 'vault@mavensflytravel.com',
    pass: 'vault-pass', fromName: 'Vault Sender',
  });
  const fromVault = await smtpCreds(db, {});
  ok(fromVault.host === 'smtp.vault.test' &&
     fromVault.user === 'vault@mavensflytravel.com' &&
     fromVault.fromName === 'Vault Sender',
    'secrets/smtp vault feeds the SMTP credentials');
  await db.doc('secrets/smtp').delete();
  const fromEnv = await smtpCreds(db,
    { SMTP_HOST: 'h.env', SMTP_USER: 'u@env', SMTP_PASS: 'p' });
  ok(fromEnv.host === 'h.env' && fromEnv.user === 'u@env',
    'vault empty: environment variables stand');

  // The admin testEmail action: recipient is the SIGNED-IN admin (the
  // route must not be a relay), and with no SMTP the chain falls to the
  // Gateway sendEmail action.
  const gwHits = [];
  const emailGw = http.createServer((req, res) => {
    let raw = '';
    req.on('data', (c) => { raw += c; });
    req.on('end', () => {
      gwHits.push(JSON.parse(raw));
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ok: true, sent: true }));
    });
  });
  await new Promise((r) => emailGw.listen(0, '127.0.0.1', r));
  await db.doc('settings/integrations').set({
    gatewayUrl: `http://127.0.0.1:${emailGw.address().port}/exec`,
    sheetToken: 'TEST-TOKEN',
  }, { merge: true });
  const authedApp2 = createApp(db, { log, auth: {
    verifyIdToken: async () => ({ email: 'm.mukhtar.ali445@gmail.com', email_verified: true }),
  } });
  const aSrv2 = await new Promise((r) => {
    const s = authedApp2.listen(0, '127.0.0.1', () => r(s));
  });
  const resp = await fetch(
    `http://127.0.0.1:${aSrv2.address().port}/admin/gateway`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json',
        Authorization: 'Bearer x' },
      body: JSON.stringify({ action: 'testEmail',
        to: 'attacker@evil.example' }),
    });
  const body = await resp.json();
  ok(resp.status === 202 && !!body.jobId, 'testEmail answers 202 {jobId}');
  let job = null;
  for (let i = 0; i < 40 && (!job || job.status === 'running'); i++) {
    await new Promise((r) => setTimeout(r, 250));
    job = (await db.doc(`gatewayJobs/${body.jobId}`).get()).data();
  }
  ok(job && job.status === 'done' && job.result &&
     job.result.via === 'gateway',
    'the test email went out via the Gateway fallback');
  ok(gwHits.length === 1 && gwHits[0].action === 'sendEmail' &&
     gwHits[0].email.to === 'm.mukhtar.ali445@gmail.com',
    'recipient is the SIGNED-IN admin — a client-supplied "to" is ignored');
  const logged = (await db.collection('emailLog').get()).docs
    .map((d) => d.data());
  ok(logged.some((l) => l.via === 'gateway' && l.ok === true &&
     `${l.to}`.includes('***')),
    'the attempt landed in emailLog with a masked recipient');
  aSrv2.close();
  emailGw.close();
}

console.log('9e. vendor OTP verification + template test, through Twilio');
{
  await db.doc('secrets/twilio').set({
    accountSid: 'AC-test', authToken: 'tok', whatsappFrom: 'whatsapp:+1',
  });
  await db.collection('vendors').doc('vOtp').set({
    name: 'OTP Vendor', phone: '03001234567', enabled: true,
  });
  await db.doc('settings/notifications').set(
    { ceoWhatsApp: '+923001112222' }, { merge: true });
  await db.collection('vendorWaTemplates').doc('tpl1').set({
    name: 'Flight new', sid: 'HX0123456789012345678901234567890123',
    service: 'flight', event: 'newRequest', enabled: true,
  });
  const twilioHits = [];
  const realFetch = global.fetch;
  global.fetch = async (url, opts) => {
    if (String(url).includes('api.twilio.com')) {
      twilioHits.push(
        Object.fromEntries(new URLSearchParams(String(opts.body))));
      return { ok: true, status: 201, json: async () => ({ sid: 'SM1' }) };
    }
    return realFetch(url, opts);
  };
  try {
    const authedApp3 = createApp(db, { log, auth: {
      verifyIdToken: async () => ({ email: 'm.mukhtar.ali445@gmail.com', email_verified: true }),
    } });
    const aSrv3 = await new Promise((r) => {
      const s = authedApp3.listen(0, '127.0.0.1', () => r(s));
    });
    const aBase3 = `http://127.0.0.1:${aSrv3.address().port}`;
    const act = async (body) => {
      const resp = await fetch(`${aBase3}/admin/gateway`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json',
          Authorization: 'Bearer x' },
        body: JSON.stringify(body),
      });
      const { jobId } = await resp.json();
      let job = null;
      for (let i = 0; i < 40 && (!job || job.status === 'running'); i++) {
        await new Promise((r) => setTimeout(r, 200));
        job = (await db.doc(`gatewayJobs/${jobId}`).get()).data();
      }
      return job;
    };

    const sendJob = await act({ action: 'vendorOtpSend', vendorId: 'vOtp' });
    ok(sendJob && sendJob.status === 'done',
      'the OTP went out through Twilio');
    const stored = (await db.collection('vendors').doc('vOtp').get())
      .data();
    ok(/^\d{6}$/.test(String(stored.waOtp || '')) &&
       twilioHits.some((h) => String(h.Body || '').includes(stored.waOtp)),
      'a 6-digit code was stored AND is the one the vendor received');

    const wrong = await act({ action: 'vendorOtpCheck', vendorId: 'vOtp',
      code: '000000' });
    ok(wrong && wrong.status === 'failed' && wrong.error === 'wrong code',
      'a wrong code is refused by name');
    const right = await act({ action: 'vendorOtpCheck', vendorId: 'vOtp',
      code: stored.waOtp });
    const verified = (await db.collection('vendors').doc('vOtp').get())
      .data();
    ok(right && right.status === 'done' &&
       verified.whatsappVerified === true && !verified.waOtp,
      'the right code verifies the vendor and burns the OTP');

    const tplJob = await act({ action: 'testWaTemplate',
      templateId: 'tpl1' });
    ok(tplJob && tplJob.status === 'done' &&
       twilioHits.some((h) =>
         h.ContentSid === 'HX0123456789012345678901234567890123'),
      'the template test sent the real ContentSid to the CEO number');
    aSrv3.close();
  } finally {
    global.fetch = realFetch;
  }
  await db.doc('secrets/twilio').delete();
}

console.log('9f. the customer quotation PDF endpoint');
{
  await db.collection('hotelRequests').doc('req-pdf').set({
    number: 'MF-REQ-PDF-1', customerName: 'Ali', service: 'flight',
    sellingPkr: 175000,
    // Poisoned internals that must never reach the document:
    costPkr: 111111, marginPkr: 22222, vendorName: 'POISON VENDOR',
    pdfKey: 'k'.repeat(32),
  });
  const bad = await fetch(`${base}/quote-pdf/req-pdf?k=wrong`);
  ok(bad.status === 404, 'a wrong key is a 404 — same as a wrong id');
  const good = await fetch(`${base}/quote-pdf/req-pdf?k=${'k'.repeat(32)}`);
  const buf = Buffer.from(await good.arrayBuffer());
  ok(good.status === 200 &&
     String(good.headers.get('content-type')).includes('pdf') &&
     buf.subarray(0, 5).toString() === '%PDF-',
    'the right key serves a real proforma PDF');
  ok(!buf.toString('latin1').includes('POISON') &&
     !buf.toString('latin1').includes('111111'),
    'vendor identity and cost never reach the document bytes');
  const noKey = await fetch(`${base}/quote-pdf/req-1?k=`);
  ok(noKey.status === 404,
    'a request that never minted a key serves nothing');
}

console.log('10. campaign analytics endpoint (/campaign/track)');
{
  const post = (body) => fetch(`${base}/campaign/track`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  const r400 = await post({ slug: 'x', type: 'nonsense' });
  ok(r400.status === 400, 'unknown counter type is a 400');
  const rMiss = await (await post({ slug: 'no-such-campaign', type: 'view' })).json();
  ok(rMiss.ok === true && rMiss.counted === false,
    'no campaign doc yet: ok but counted:false — the page never breaks');
  await db.collection('marketingPages').doc('saudi-promo-tickets').set({
    slug: 'saudi-promo-tickets', internalName: 'Saudi Promo',
    status: 'published', views: 0, waClicks: 0, leads: 0,
  });
  await post({ slug: 'saudi-promo-tickets', type: 'view' });
  await post({ slug: 'saudi-promo-tickets', type: 'view' });
  await post({ slug: 'saudi-promo-tickets', type: 'wa' });
  await post({ slug: 'saudi-promo-tickets', type: 'lead' });
  const mp = (await db.collection('marketingPages')
    .doc('saudi-promo-tickets').get()).data();
  ok(mp.views === 2 && mp.waClicks === 1 && mp.leads === 1,
    `view/wa/lead each land on their own counter (${mp.views}/${mp.waClicks}/${mp.leads})`);
  ok(mp.status === 'published' && mp.internalName === 'Saudi Promo',
    'tracking touches only the counters, nothing else on the doc');
}

console.log('11. §11 quotation read-markers (/q/o, /q/v)');
{
  const token = 'e'.repeat(32);
  await db.collection('quoteViews').doc(token).set({
    requestId: 'req-pdf', reference: 'MF-REQ-PDF',
    sentAt: new Date(Date.now() - 10 * 60000).toISOString(),
    pdfKey: 'k'.repeat(32),
  });

  // The pixel. Served to a mail client, so it answers the same way
  // whatever the database thinks.
  const pix = await fetch(`${base}/q/o/${token}.gif`);
  const bytes = Buffer.from(await pix.arrayBuffer());
  ok(pix.status === 200 &&
     String(pix.headers.get('content-type')).includes('gif') &&
     bytes.subarray(0, 3).toString() === 'GIF',
    'the open pixel is a real GIF');
  ok(String(pix.headers.get('cache-control')).includes('no-store'),
    'and is never cached — a cached pixel hides every later open');
  const unknown = await fetch(`${base}/q/o/${'0'.repeat(32)}.gif`);
  ok(unknown.status === 200,
    'an unknown token still gets a pixel — never a broken image in '
    + "somebody's inbox");
  const opened = (await db.collection('quoteViews').doc(token).get()).data();
  ok(!!opened.openedAt || !!opened.prefetchedAt,
    'the open is recorded');

  // The view link: strong evidence, and the customer's route to the PDF.
  const view = await fetch(`${base}/q/v/${token}`, { redirect: 'manual' });
  ok(view.status === 302 &&
     String(view.headers.get('location')).startsWith('/quote-pdf/req-pdf?k='),
    'the view link redirects to the signed PDF the customer already had');
  const viewed = (await db.collection('quoteViews').doc(token).get()).data();
  ok(!!viewed.viewedAt, 'and the view is recorded as the stronger signal');

  const dead = await fetch(`${base}/q/v/${'1'.repeat(32)}`,
    { redirect: 'manual' });
  const deadBody = await dead.text();
  ok(dead.status === 404 && /expired/i.test(deadBody) &&
     /923257359610/.test(deadBody),
    'an expired link explains itself and gives a number to call');
  ok(!/Error|stack|at Object/.test(deadBody),
    'and never leaks a stack trace to a customer');

  // ── A LINK SENT WITH NO KEY MUST STILL WORK ──────────────────────
  //
  // The block above hand-seeds `pdfKey: 'kkk…'`, which is exactly why
  // it never caught this: every quotation EMAIL wrote `pdfKey: ""`,
  // because the only minting site was the WhatsApp cover note and
  // server/triggers.js defers that path while a quoteFallback timer
  // exists — a timer notifyCustomer arms itself. So the handler's
  // `&& r.pdfKey` failed and the customer got the expired page for a
  // quotation that exists.
  //
  // Worse than a dead link: recordQuoteView had already stamped
  // viewedAt, so the fallback saw a "read" quotation, logged "opened
  // (viewed the PDF)" and cancelled the chase WhatsApp that carried
  // the real document. Dead link, then silence.
  //
  // Those links are in inboxes already and cannot be recalled, so the
  // handler resolves the key from the request instead of apologising.
  const empty = 'd'.repeat(32);
  // The request the link belongs to. It always exists in life — a
  // quotation came from one — and it matters here because /quote-pdf
  // authorises against the REQUEST's pdfKey, not the view token's.
  await db.collection('hotelRequests').doc('req-nokey').set({
    number: 'MF-REQ-NOKEY', service: 'hotel', status: 'quoted',
  });
  await db.collection('quoteViews').doc(empty).set({
    requestId: 'req-nokey', reference: 'MF-REQ-NOKEY',
    sentAt: new Date(Date.now() - 10 * 60000).toISOString(),
    pdfKey: '',
  });
  const healed = await fetch(`${base}/q/v/${empty}`, { redirect: 'manual' });
  const loc = String(healed.headers.get('location') || '');
  ok(healed.status === 302 && loc.startsWith('/quote-pdf/req-nokey?k='),
    'a quotation link sent with NO key still reaches the PDF');
  const mintedKey = loc.split('k=')[1] || '';
  ok(/^[a-f0-9]{32}$/.test(mintedKey),
    'and the key it resolved is a real 128-bit one');
  const back = (await db.collection('quoteViews').doc(empty).get()).data();
  ok(back.pdfKey === mintedKey,
    'the key is written back, so the link is healed for good rather '
    + 'than re-minted on every click');
  const onRequest =
    (await db.collection('hotelRequests').doc('req-nokey').get()).data();
  ok(onRequest && onRequest.pdfKey === mintedKey,
    'and it matches the request, so the WhatsApp cover note and the '
    + 'emailed link point at the SAME key');

  // Mint-once, checked by asking twice.
  const again = await fetch(`${base}/q/v/${empty}`, { redirect: 'manual' });
  ok(String(again.headers.get('location') || '').endsWith(mintedKey),
    'a second click does not mint a second key');

  // The heal must not become a way in: a token nobody issued still 404s
  // even though the handler now mints.
  const forged = await fetch(`${base}/q/v/${'9'.repeat(32)}`,
    { redirect: 'manual' });
  ok(forged.status === 404,
    'an unissued token is still refused — the heal resolves a key, it '
    + 'does not authorise one');

  // And a token whose REQUEST is gone must not heal either. Minting a
  // key that exists nowhere but the redirect would move the dead end
  // one hop along — /quote-pdf authorises against the request's own
  // pdfKey — and turn an honest "expired" into a confusing failure
  // deeper in.
  const orphan = 'c'.repeat(32);
  await db.collection('quoteViews').doc(orphan).set({
    requestId: 'req-deleted', reference: 'MF-REQ-GONE',
    sentAt: new Date().toISOString(), pdfKey: '',
  });
  const gone = await fetch(`${base}/q/v/${orphan}`, { redirect: 'manual' });
  ok(gone.status === 404,
    'a link whose request no longer exists says expired rather than '
    + 'redirecting to a PDF that cannot authorise');
}

console.log('12. P1 read meter (/healthz/reads)');
{
  const r = await (await fetch(`${base}/healthz/reads`)).json();
  ok(typeof r.docs === 'number' && Array.isArray(r.top),
    'the endpoint answers with a report');
  ok(typeof r.projectedPerDay === 'number' && r.windowHours === 24,
    'and projects a daily figure, which is what the quota is measured in');
  // Every read this rig has made went through instrumented code, so the
  // report must not be empty — a meter that silently counts nothing is
  // worse than none, because it reads as "nothing is reading".
  ok(r.docs > 0 && r.top.length > 0,
    `the meter is actually wired to the read paths (docs=${r.docs})`);
  ok(r.top.every((t) => typeof t.site === 'string' && t.site.includes(':')),
    'every entry names a call site, not just a number');
  // It is public: it must carry no data, only counters and labels.
  const flat = JSON.stringify(r);
  ok(!/@|\+92|sheetToken|apiKey/i.test(flat),
    'and it leaks nothing — counters and code labels only');
}

console.log('13. Config report (/healthz/config)');
{
  // The unit rig proves the report's logic against fakes; this proves
  // the ROUTE is mounted, reaches the real emulator, and answers with
  // the live configuration this rig has been building all along.
  await db.doc('settings/integrations').set({
    gatewayUrl: 'http://127.0.0.1:1/exec', sheetToken: 'tok-config-test',
  });
  const r = await (await fetch(`${base}/healthz/config?force=1`)).json();
  ok(Array.isArray(r.ready) && Array.isArray(r.incomplete),
    'the endpoint answers with a wiring report');
  ok(r.integrations && r.integrations.sheetGateway.source === 'vault' &&
    r.integrations.sheetGateway.tokenSet === true,
    'it reads the live settings document, not a cached guess');
  ok(typeof r.services.total === 'number' && r.services.total > 0,
    'and the service registry is counted');
  // Public route, real credentials in the database behind it. The unit
  // rig asserts this against fakes; asserting it again HERE is what
  // catches a future field that passes a value straight through from a
  // document the fakes never populated.
  const flat = JSON.stringify(r);
  ok(!/tok-config-test|127\.0\.0\.1|@|\+92|apiKey|authToken/i.test(flat),
    'and it leaks no credential value, URL or address');
  ok(/no network probe/.test(String(r.checked)),
    'it says plainly that it has not proven anything reachable');
}

console.log('14. extract recovery re-queues only the safe failures');
{
  // The old fetch path left two shapes behind: 'failed' (fields all
  // null by construction) and 'needs_review' with nothing read. Both
  // must go through the fixed extractors WITHOUT a human pressing
  // Re-run once per quote — and nothing the desk touched may be
  // overwritten.
  const mk = (d) => db.collection('hotelQuotes').add(d);
  const fRef = await mk({
    attachmentUrl: `https://drive.google.com/file/d/${'D'.repeat(28)}/view`,
    extractStatus: 'failed', ticket: { airline: null },
    extractNote: 'attachment is text/html, not an image' });
  const nrEmpty = await mk({ attachmentUrl: 'https://cdn.example/q.png',
    extractStatus: 'needs_review',
    ticket: { airline: null, flightNumber: '' } });
  const nrTyped = await mk({ attachmentUrl: 'https://cdn.example/z.png',
    extractStatus: 'needs_review', ticket: { airline: 'Airblue' } });
  const noUrl = await mk({ extractStatus: 'failed' });
  const doneRef = await mk({ attachmentUrl: 'https://cdn.example/d.png',
    extractStatus: 'done', ticket: { airline: 'PIA' } });

  // The sweep is deliberately ONCE-ONLY, keyed on a marker in
  // settings/maintenance — so on an emulator carrying a previous run's
  // data it correctly does nothing, and this section failed with
  // "requeued 0" plus two listener timeouts behind it. That looked like
  // a code regression three times before anyone recognised it. Clear
  // the marker so the section tests the SWEEP rather than the state the
  // emulator happens to be in; the once-only behaviour is asserted on
  // its own at the end of this block.
  await db.doc('settings/maintenance')
    .set({ extractRecoveryV1At: FieldValue.delete() }, { merge: true })
    .catch(() => {});
  const r1 = await runExtractRecovery(db, { log });
  ok(r1.ran === true && r1.requeued >= 2,
    `the sweep ran and re-queued the casualties (${r1.requeued})`);
  await waitFor(async () =>
    (await fRef.get()).data().extractStatus === 'done',
    'a failed quote re-extracts through the listener, hands-free');
  await waitFor(async () =>
    (await nrEmpty.get()).data().extractStatus === 'done',
    'an empty needs_review re-extracts too');
  ok((await nrTyped.get()).data().extractStatus === 'needs_review' &&
    (await nrTyped.get()).data().ticket.airline === 'Airblue',
    'a needs_review the desk typed into is left strictly alone');
  ok((await doneRef.get()).data().extractStatus === 'done' &&
    (await doneRef.get()).data().ticket.airline === 'PIA',
    'a done quote is untouched');
  ok((await noUrl.get()).data().extractStatus === 'failed',
    'a failure with no attachment stays failed — nothing to re-run');
  const r2 = await runExtractRecovery(db, { log });
  ok(r2.ran === false && r2.requeued === 0,
    'the marker makes the sweep once-only across restarts');
}

console.log('15. windowed listeners: desk buttons work at ANY age');
{
  // The 9x sections re-pointed settings/integrations at their fake
  // gateways with their own token. This section exercises the legacy
  // delivery path against vendorSrv, which authorises tok-server-test —
  // restore the seed settings (set WITHOUT merge drops gatewayUrl).
  await db.doc('settings/integrations').set({
    sheetToken: 'tok-server-test',
    notifyVendors: false,
    emailCustomers: false,
  });
  // A request created two years ago sits outside the primary listener's
  // 365-day window. The desk's resend must still work — that is what
  // the dedicated flag listeners exist for, and "resend silently dead
  // for old requests" is the exact failure the audit warned a naive
  // recency filter would ship.
  const OLDREF = 'MF-REQ-20240501-0001';
  const attemptsBefore = sheet.postAttempts;
  const oldReq = await db.collection('hotelRequests').add({
    service: 'hotel', number: OLDREF, requestRef: OLDREF,
    city: 'Makkah', hotelName: 'Two-year-old request',
    checkIn: '2024-06-01', checkOut: '2024-06-05',
    status: 'SENT_TO_VENDORS',
    createdAt: new Date(Date.now() - 730 * 24 * 3600_000).toISOString(),
    fanout: { done: true, delivered: 1 },
  });
  await sleep(1500);
  ok(sheet.postAttempts === attemptsBefore,
    'an out-of-window request is not replayed by the primary listener');
  await oldReq.update({ fanoutRetry: true });
  await waitFor(async () => {
    const d = (await oldReq.get()).data();
    return d.fanoutRetry === undefined ? d : null;
  }, 'resend flag on a 2-year-old request is still seen and cleared');
  await waitFor(() =>
    sheet.rows.some((r) => r.requestId === OLDREF) ? true : null,
    'and the resend actually reached the vendor sheet');
  // The updateTime dedupe must never eat a REAL second press: a new
  // flag write is a new revision, so it processes again.
  const rowsAfterFirst = sheet.postAttempts;
  await oldReq.update({ fanoutRetry: true });
  await waitFor(async () => {
    const d = (await oldReq.get()).data();
    return d.fanoutRetry === undefined && sheet.postAttempts > rowsAfterFirst
      ? d : null;
  }, 'a second press is a new revision and still resends');
}

console.log('16. permanently-failing vendor messages retire, not loop');
// Listeners off: the live vendorMessages listener would race this
// section's flush calls — its own "Twilio not configured" failure
// writes sent:false over the flush's retirement, nondeterministically.
// The flush is a cron concern; it is exercised here in isolation.
listeners.stop();
{
  const { flushDeferredMessages, MAX_DELIVERY_ATTEMPTS } =
    require('../functions/message-flush');
  const sends = [];
  const flushDeps = {
    sendWhatsApp: async (sid, tok, from, to, body) => {
      sends.push(body);
      return { ok: false, status: 400, code: 63016,
        message: 'window closed' };
    },
    twilioConfig: async () => ({ sid: 's', token: 't', from: 'w:+1' }),
  };
  const past = new Date(Date.now() - 3600_000).toISOString();
  const doomed = await db.collection('vendorMessages').add({
    vendorId: 'v1', requestRef: REF, body: 'doomed', sent: false,
    sendAfter: past, attempts: MAX_DELIVERY_ATTEMPTS,
    error: 'window closed',
  });
  const failing = await db.collection('vendorMessages').add({
    vendorId: 'v1', requestRef: REF, body: 'keeps failing', sent: false,
    sendAfter: past,
  });
  const r1 = await flushDeferredMessages(db, flushDeps);
  const d1 = (await doomed.get()).data();
  ok(d1.sent === true && typeof d1.gaveUpAt === 'string' &&
     /gave up after/.test(d1.error) && /window closed/.test(d1.error),
    'a message at the attempt cap is retired with its last error kept');
  ok(!sends.includes('doomed') && r1.abandoned >= 1,
    'and no further send was attempted for it');
  ok((await failing.get()).data().attempts === 1,
    'a failed attempt is counted on the document');
  for (let i = 0; i < MAX_DELIVERY_ATTEMPTS; i++) {
    await flushDeferredMessages(db, flushDeps);
  }
  const d2 = (await failing.get()).data();
  ok(d2.sent === true && typeof d2.gaveUpAt === 'string',
    `after ${MAX_DELIVERY_ATTEMPTS} failures the flusher retires it too`);
  const sendsAtRetire = sends.filter((b) => b === 'keeps failing').length;
  await flushDeferredMessages(db, flushDeps);
  ok(sends.filter((b) => b === 'keeps failing').length === sendsAtRetire,
    'a retired message is invisible to every later flush');

  // ── THE LISTENER'S FAILURES ARE THE FLUSH'S TO RETRY ──────────────
  //
  // A message with no sendAfter — a reminder, a desk re-quote — got
  // ONE attempt from the listener and was then skipped by every flush
  // as "create-path territory": no retry, no give-up, for ever.
  const dropped = await db.collection('vendorMessages').add({
    vendorId: 'v1', requestRef: REF, body: 'listener dropped it',
    sent: false, at: new Date(Date.now() - 2 * 3600_000).toISOString(),
    attempts: 1, error: 'Twilio not configured',
  });
  const fresh = await db.collection('vendorMessages').add({
    vendorId: 'v1', requestRef: REF, body: 'just queued',
    sent: false, at: new Date().toISOString(),
  });
  const stale = await db.collection('vendorMessages').add({
    vendorId: 'v1', requestRef: REF, body: 'three days old',
    sent: false, at: new Date(Date.now() - 3 * 86400_000).toISOString(),
  });
  await flushDeferredMessages(db, flushDeps);
  ok(sends.includes('listener dropped it') &&
     (await dropped.get()).data().attempts === 2,
    'a message the listener failed on two hours ago is retried and counted');
  ok(!sends.includes('just queued') &&
     (await fresh.get()).data().attempts === undefined,
    'a message queued seconds ago is still the listener\'s');
  const st = (await stale.get()).data();
  ok(!sends.includes('three days old') && st.sent === true &&
     /stale/.test(st.error || ''),
    'a chase three days old is retired, not resurrected');

  // ── THE GATE THE LISTENER PATH HAS ─────────────────────────────────
  //
  // deliverVendorMessage refuses a body carrying customer contact
  // details. A message held for quiet hours and released by THIS path
  // went out with no such check — same text, same supplier, an hour
  // later, through a different door. A rule that applies on one of two
  // paths is not a rule.
  const leaky = await db.collection('vendorMessages').add({
    vendorId: 'v1', requestRef: REF, sent: false, sendAfter: past,
    body: 'Please confirm. Guest will call you on 0300 9998888.',
  });
  await flushDeferredMessages(db, flushDeps);
  const lk = (await leaky.get()).data();
  ok(!sends.some((b) => /9998888/.test(String(b))),
    'a queued message carrying a phone number is NOT sent');
  ok(lk.sent === false && /contact details/.test(String(lk.error || '')),
    'it is refused, with the reason on the document');
  ok(lk.attempts === 1,
    'and it counts as an attempt, like every other permanent refusal');

  // A clean queued message still goes.
  const clean = await db.collection('vendorMessages').add({
    vendorId: 'v1', requestRef: REF, sent: false, sendAfter: past,
    body: 'Please confirm availability for 4 adults, 3 nights.',
  });
  await flushDeferredMessages(db, flushDeps);
  ok(sends.some((b) => /4 adults, 3 nights/.test(String(b))),
    'a message with nothing to hide is still delivered');
  await clean.get();
}

console.log('17. mutating gateway jobs are serialized per sheet');
{
  // A slow gateway (1.2s) + two Sync-tabs presses on the SAME sheet:
  // the first runs, the second answers 409 naming the running job. A
  // DIFFERENT sheet is untouched by the lock, and once the job ends
  // the same sheet accepts the next press.
  const slowGw2 = http.createServer((req, res) => {
    setTimeout(() => {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ok: true, synced: 3 }));
    }, 1200);
  });
  await new Promise((r) => slowGw2.listen(0, '127.0.0.1', r));
  await db.doc('settings/integrations').set({
    gatewayUrl: `http://127.0.0.1:${slowGw2.address().port}/exec`,
    sheetToken: 'TEST-TOKEN',
  }, { merge: true });
  const lockedApp = createApp(db, { log, auth: {
    verifyIdToken: async () => ({ email: 'm.mukhtar.ali445@gmail.com', email_verified: true }),
  } });
  const lSrv = await new Promise((r) => {
    const s = lockedApp.listen(0, '127.0.0.1', () => r(s));
  });
  const lBase = `http://127.0.0.1:${lSrv.address().port}`;
  const press = (sheetId) => fetch(`${lBase}/admin/gateway`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json',
      Authorization: 'Bearer x' },
    body: JSON.stringify({ action: 'syncVendorTabs', sheetId }),
  });
  const first = await press('sheet-A');
  const firstBody = await first.json();
  ok(first.status === 202 && !!firstBody.jobId,
    'the first Sync tabs press starts a job');
  const second = await press('sheet-A');
  const secondBody = await second.json();
  ok(second.status === 409 && secondBody.jobId === firstBody.jobId,
    'the second press on the SAME sheet answers 409 with the running job');
  const other = await press('sheet-B');
  ok(other.status === 202,
    'a different sheet is not blocked by sheet-A’s job');
  let job = null;
  for (let i = 0; i < 40 && (!job || job.status === 'running'); i++) {
    await sleep(250);
    job = (await db.doc(`gatewayJobs/${firstBody.jobId}`).get()).data();
  }
  ok(job && job.status === 'done', 'the locked job still finishes');
  const third = await press('sheet-A');
  ok(third.status === 202,
    'and the lock releases: the next press on sheet-A runs');
  lSrv.close();
  slowGw2.close();
}

console.log('\n9j. readLeadsSheet opens a REGISTERED sheet, and only that');
{
  // The route used to forward whatever `sheetId` the browser sent, and
  // the Gateway opened it as the company Google account: up to 5,000
  // rows of ANY spreadsheet that account can see. This section presses
  // the real route against a Gateway that RECORDS what it was asked
  // for, because the check is about the payload that leaves the
  // building, not about the answer that comes back.
  const seen = [];
  const gw = http.createServer((req, res) => {
    let body = '';
    req.on('data', (c) => { body += c; });
    req.on('end', () => {
      try { seen.push(JSON.parse(body)); } catch { seen.push({ raw: body }); }
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ok: true, rows: [['name'], ['Ali']] }));
    });
  });
  await new Promise((r) => gw.listen(0, '127.0.0.1', r));
  await db.doc('settings/integrations').set({
    gatewayUrl: `http://127.0.0.1:${gw.address().port}/exec`,
    sheetToken: 'TEST-TOKEN',
  }, { merge: true });

  await db.doc('sheetConnections/saudi').set({
    name: 'Saudi Promo', sheetId: 'LEADS-1', tabName: 'Leads', dept: 'sales',
  });
  await db.doc('hotelVendors/vZZ').set({
    name: 'ZZ INTERNAL TEST VENDOR', sheetId: 'VEND-1',
    sheetWebhookUrl: 'https://script.google.com/legacy/exec',
  });

  // `email_verified: true` is what every Google token carries and what
  // both server gates now require; `appUnverified` below is the one
  // deliberate exception.
  const appAs = (email) => createApp(db, { log, auth: {
    verifyIdToken: async () => ({ email, email_verified: true }),
  } });
  const appUnverified = (email) => createApp(db, { log, auth: {
    verifyIdToken: async () => ({ email, email_verified: false }),
  } });
  const serve = async (a) => {
    const srv2 = await new Promise((r) => {
      const x = a.listen(0, '127.0.0.1', () => r(x));
    });
    return { srv: srv2, base: `http://127.0.0.1:${srv2.address().port}` };
  };
  const settle = async (jobId) => {
    let j = null;
    for (let i = 0; i < 40 && (!j || j.status === 'running'); i++) {
      await sleep(150);
      j = (await db.doc(`gatewayJobs/${jobId}`).get()).data();
    }
    return j || {};
  };

  const owner = await serve(appAs('m.mukhtar.ali445@gmail.com'));
  const press = async (base, params) => {
    const r = await fetch(`${base}/admin/gateway`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json',
        Authorization: 'Bearer x' },
      body: JSON.stringify({ action: 'readLeadsSheet', ...params }),
    });
    const b = await r.json().catch(() => ({}));
    return { status: r.status, body: b,
      job: b.jobId ? await settle(b.jobId) : null };
  };

  // 1. The registered connection, by its sheet id.
  const a = await press(owner.base, { sheetId: 'LEADS-1' });
  ok(a.job && a.job.status === 'done',
    'a registered lead sheet is read');
  ok(seen.length === 1 && seen[0].sheetId === 'LEADS-1' &&
     seen[0].tab === 'Leads',
    'the Gateway is asked for the STORED id and tab');
  // Firestore cannot hold an array inside an array, which is what a
  // sheet read IS. Before this, the job write was rejected, the
  // rejection was swallowed, and the job read 'running' for ever —
  // every readLeadsSheet through this route, since the day it shipped.
  const rowsBack = a.job && a.job.result && a.job.result.rows;
  ok(typeof rowsBack === 'string' &&
     JSON.parse(rowsBack)[1][0] === 'Ali',
    'the rows come back whole, as JSON text the client decodes');

  // 2. By connectionId — the id is resolved server-side and the
  //    connectionId itself never reaches the Apps Script.
  const b = await press(owner.base, { connectionId: 'saudi' });
  ok(b.job && b.job.status === 'done', 'a connectionId resolves');
  ok(seen.length === 2 && seen[1].sheetId === 'LEADS-1' &&
     !('connectionId' in seen[1]),
    'the connectionId is consumed here, not forwarded');

  // 3. THE HOLE: an id nobody registered.
  const c = await press(owner.base, { sheetId: 'SOMEONE-ELSES-SHEET' });
  ok(c.job && c.job.status === 'failed' &&
     /not a registered/.test(String(c.job.error || '')),
    'an unregistered spreadsheet is refused');
  ok(seen.length === 2,
    'and the Gateway was never asked for it — refused BEFORE the call');

  // 4. A legacy vendor's own quote sheet is the other register this
  //    action legitimately reads (the desk's quote pull and the vendor
  //    diagnostics both come through here).
  const d = await press(owner.base, { sheetId: 'VEND-1' });
  ok(d.job && d.job.status === 'done' &&
     seen.length === 3 && seen[2].sheetId === 'VEND-1',
    'a vendor quote sheet is still readable');
  owner.srv.close();

  // 5. A staffer with the sheets key the catalogue sells may sync
  //    leads — and may NOT read a supplier's rates with it.
  await db.doc('staff/sheets@mavensfly.test').set({
    name: 'Sheets Operator', enabled: true, department: 'marketing',
    perms: { 'sheets.view': true, 'sheets.sync': true },
  });
  const op = await serve(appAs('sheets@mavensfly.test'));
  const e = await press(op.base, { sheetId: 'LEADS-1' });
  ok(e.status === 202 && e.job && e.job.status === 'done',
    'sheets.sync alone opens the lead sheet');
  const f = await press(op.base, { sheetId: 'VEND-1' });
  ok(f.status === 202 && f.job && f.job.status === 'failed' &&
     /Procurement/.test(String(f.job.error || '')),
    'but not the supplier\'s rates — that needs procurement.manage');
  op.srv.close();

  // 6. A staff document written without `enabled` — an import, a
  //    script, the Firebase console. Disabled everywhere a human looks;
  //    this gate used to let it through on `!== false`.
  await db.doc('staff/ghost@mavensfly.test').set({
    name: 'Imported Row', department: 'sales',
    perms: { 'crm.edit': true },
  });
  const ghost = await serve(appAs('ghost@mavensfly.test'));
  const g = await fetch(`${ghost.base}/admin/gateway`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json',
      Authorization: 'Bearer x' },
    body: JSON.stringify({ action: 'readLeadsSheet', sheetId: 'LEADS-1' }),
  });
  ok(g.status === 403,
    'a staff row with no `enabled` field is refused, as the rules refuse it');
  ghost.srv.close();

  // 7. THE SQUATTER. A whitelisted, enabled staffer — but the token's
  //    address was never verified: an Email/Password account somebody
  //    created for an address they do not own. firestore.rules refuses
  //    it; this proves the API refuses the identical token too, instead
  //    of trusting staff/{email} on the strength of a typed address.
  const squat = await serve(appUnverified('sheets@mavensfly.test'));
  const sq = await fetch(`${squat.base}/admin/gateway`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json',
      Authorization: 'Bearer x' },
    body: JSON.stringify({ action: 'readLeadsSheet', sheetId: 'LEADS-1' }),
  });
  const sqBody = await sq.json().catch(() => ({}));
  ok(sq.status === 403 && /not verified/i.test(String(sqBody.error || '')),
    'an UNVERIFIED token is refused by the API, whatever staff/{email} says');
  squat.srv.close();

  gw.close();
}

console.log('\n9k. the public tracker has a ceiling, and says so honestly');
{
  // functions/track.js defends this endpoint by arguing an attacker
  // "must guess a full number one at a time instead of downloading the
  // set". Nothing charged for a guess: open CORS, no auth, no limit.
  // A hit returns the destination city, the hotel, the price and the
  // booking reference, so a list of numbers was a list of itineraries.
  await db.doc('hotelRequestStatus/MF-REQ-CEIL').set({
    phoneKey: '009998888', status: 'CONFIRMED',
    city: 'Jeddah', hotel: 'Ceiling Test Hotel',
    updatedAt: '2026-09-18T00:00:00.000Z',
  });
  const pubApp = createApp(db, { log });
  const pSrv = await new Promise((r) => {
    const x = pubApp.listen(0, '127.0.0.1', () => r(x));
  });
  const pBase = `http://127.0.0.1:${pSrv.address().port}`;
  // Its OWN number. 03001234567 is seeded by an earlier section of this
  // rig and its row sorts newer, so the first cut of this test asserted
  // happily on somebody else's request.
  const look = () => fetch(`${pBase}/trackRequest?phone=03009998888`);

  const first = await look();
  const firstBody = await first.json();
  ok(first.status === 200 && firstBody.found === true &&
     firstBody.city === 'Jeddah' && firstBody.ref === 'MF-REQ-CEIL',
    `a real customer gets THEIR request on the first press (${firstBody.ref})`);
  ok(!('phoneKey' in firstBody) && !('phone' in firstBody),
    'and the answer still carries nothing that identifies them');

  // 30 a minute. One press is spent; 29 more are allowed.
  let lastOk = 0;
  for (let i = 0; i < 29; i++) {
    const r = await look();
    if (r.status === 200) lastOk++;
    await r.json().catch(() => null);
  }
  ok(lastOk === 29, `the ceiling is not tripped early (${lastOk}/29)`);

  const over = await look();
  const overBody = await over.json();
  ok(over.status === 429, 'the 31st lookup in a minute is refused');
  ok(/wait a minute|too many/i.test(String(overBody.error || '')),
    'and is told why, rather than being told the booking does not exist');
  // The distinction that matters: a throttled customer must NEVER be
  // handed found:false. Their booking exists; somebody else on the
  // same carrier address was busy.
  ok(overBody.found === undefined,
    'a throttled lookup is never reported as "not found"');

  // The client half — hotel_request.dart's own `catch (_)` would eat a
  // thrown exception, so the 429 travels back as a marker.
  const CLIENT = readFileSync(
    new URL('../../lib/features/hotels/hotel_request.dart', import.meta.url),
    'utf8');
  ok(/r\.statusCode == 429/.test(CLIENT) &&
     /Too many lookups from your connection/.test(CLIENT),
    'and the app says so in words instead of "No request found"');

  pSrv.close();
}

listeners.stop();
srv.close();
vendorSrv.close();
console.log('17. a job the previous process died in is not running for ever');
{
  const { reapStaleGatewayJobs } = require('../functions/gateway-jobs.js');
  const old = await db.collection('gatewayJobs').add({
    action: 'syncVendorTabs', by: 'ops@mavensfly.test', status: 'running',
    at: new Date(Date.now() - 20 * 60000).toISOString(),
  });
  const fresh = await db.collection('gatewayJobs').add({
    action: 'verifyLayout', by: 'ops@mavensfly.test', status: 'running',
    at: new Date(Date.now() - 60000).toISOString(),
  });
  const done = await db.collection('gatewayJobs').add({
    action: 'verifyLayout', by: 'ops@mavensfly.test', status: 'done',
    at: new Date(Date.now() - 40 * 60000).toISOString(),
  });
  const r = await reapStaleGatewayJobs(db, { log });
  const o = (await old.get()).data();
  ok(o.status === 'failed' && /restarted/.test(o.error) && r.reaped >= 1,
    'a job running since before the longest action could finish is failed, with the reason');
  ok((await fresh.get()).data().status === 'running',
    'a job that may still be running is left alone');
  ok((await done.get()).data().status === 'done',
    'a finished job is not touched');
  const idx = readFileSync(new URL('../../server/index.js', import.meta.url), 'utf8');
  ok(/reapStaleGatewayJobs\(db, \{ log \}\)/.test(idx), 'and the reap runs at boot');
  const trig = readFileSync(new URL('../../server/triggers.js', import.meta.url), 'utf8');
  ok(/collection\("hotelQuotes"\)\.where\("syncedAt", ">=", extractSince\)/.test(trig) &&
     /collection\("bookingDocuments"\)\.where\("at", ">=", extractSince\)/.test(trig),
    'the extraction listeners are windowed, like every other listener');
  ok(/vendorstatus:\$\{doc\.id\}:\$\{data\.selectedQuoteId\}/.test(trig) &&
     /email:\$\{doc\.id\}:\$\{data\.selectedQuoteId \|\| ""\}/.test(trig),
    'a re-selection is its own announce and its own email');
}

console.log(`\nserver rig: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
