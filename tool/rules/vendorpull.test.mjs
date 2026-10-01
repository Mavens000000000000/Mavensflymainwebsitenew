/**
 * Do the quotes a supplier types actually come back?
 *
 * The push half is covered by fanout.test.mjs. This is the other
 * direction, and it had no coverage because it had no implementation: a
 * vendor set up the way the guide describes got rows pushed to them
 * forever and had no path back.
 *
 * Like the fan-out rig, this needs no Firebase — a fake `db` and a real
 * local HTTP server standing in for the Apps Script web app, so the
 * assertions are about what actually crosses the wire.
 *
 *   node tool/rules/vendorpull.test.mjs
 */
import http from 'node:http';
import { pullQuotes, isAvailable, toAmount, rowToQuote, archiveAttachment, attachmentName, advanceRequest } from '../../functions/vendor-pull.js';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

// ── A local stand-in for the Apps Script web app ───────────────────────
const TOKEN = 'TEST-TOKEN';
const sheets = {
  '/hotel': [
    // Answered.
    { requestId: 'MF-REQ-260810-1111', availability: 'Yes', rate: 'PKR 185,000',
      currency: 'PKR', rateValidUntil: '2026-08-20', vendorNotes: 'Haram view',
      vendorResponseDate: '2026-08-10T09:00:00Z',
      attachmentUrl: 'https://vendor.example/rate-screenshot.png' },
    // Pushed but not yet answered — every request starts like this.
    { requestId: 'MF-REQ-260810-2222', availability: '', rate: '', currency: '',
      rateValidUntil: '', vendorNotes: '', vendorResponseDate: '' },
    // A reference nobody issued.
    { requestId: 'MF-REQ-991231-9999', availability: 'Yes', rate: '1' },
    // Declined, with a reason.
    { requestId: 'MF-REQ-260810-3333', availability: 'No', rate: '',
      vendorNotes: 'Sold out for those dates' },
  ],
  '/multi': [
    { requestId: 'MF-REQ-260810-1111', availability: 'available', rate: '172500',
      currency: 'pkr', vendorNotes: 'Street view' },
  ],
  '/broken': null,     // 500
  '/signin': 'html',   // deployed wrong: Google's sign-in page, HTTP 200
  '/oldscript': 'old', // the previous, write-only version of the script
};

const server = http.createServer((req, res) => {
  const url = new URL(req.url, 'http://localhost');
  const rows = sheets[url.pathname];
  if (rows === null) {
    res.writeHead(500, { 'Content-Type': 'text/plain' });
    res.end('script exploded');
    return;
  }
  if (rows === 'html') {
    res.writeHead(200, { 'Content-Type': 'text/html' });
    res.end('<!DOCTYPE html><html><body>Sign in with Google</body></html>');
    return;
  }
  if (rows === 'old') {
    // The write-only script ignores action=rows and always answers the
    // health line. This is the state of every vendor set up before the
    // pull shipped, so it is the most likely failure in production.
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, service: 'MavensFly sheet endpoint', rows: 4 }));
    return;
  }
  if (url.pathname === '/master') {
    // The owner's script: files the attachment and returns a Drive link.
    let body = '';
    req.on('data', (c) => (body += c));
    req.on('end', () => {
      const p = JSON.parse(body || '{}');
      archived.push(p.archive || {});
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ok: true, url: 'https://drive.google.com/file/FILED' }));
    });
    return;
  }
  if (url.searchParams.get('action') !== 'rows') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, service: 'MavensFly sheet endpoint' }));
    return;
  }
  if (url.searchParams.get('token') !== TOKEN) {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'unauthorised' }));
    return;
  }
  res.writeHead(200, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify({ ok: true, rows: rows || [] }));
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;

// ── A fake Firestore, only the surface pullQuotes touches ──────────────
const archived = [];
const written = { hotelQuotes: {}, updates: [], mirror: {}, requests: {},
  // hotelRequests/{id}/private/{docId} — where supplier cost and
  // margin belong, because a subcollection does not inherit the
  // parent's read rule and the customer can read the parent.
  private: {} };
// Admin pipeline switches under test (settings/serviceRegistry).
const registryOverrides = {};
const vendorList = [
  { id: 'v-hotel', name: 'Makkah Rooms', enabled: true,
    sheetWebhookUrl: `${base}/hotel` },
  { id: 'v-multi', name: 'Al-Haram Group', enabled: true,
    sheetWebhookUrl: `${base}/multi` },
  { id: 'v-broken', name: 'Broken Sheet Co', enabled: true,
    sheetWebhookUrl: `${base}/broken` },
  { id: 'v-signin', name: 'Misdeployed Ltd', enabled: true,
    sheetWebhookUrl: `${base}/signin` },
  { id: 'v-old', name: 'Old Script Ltd', enabled: true,
    sheetWebhookUrl: `${base}/oldscript` },
  { id: 'v-nourl', name: 'No Endpoint Ltd', enabled: true, sheetWebhookUrl: '' },
];
const requestDocs = [
  { id: 'r1', number: 'MF-REQ-260810-1111', status: 'SENT_TO_VENDORS',
    service: 'hotel', createdAt: '2026-08-10T08:00:00Z' },
  { id: 'r2', number: 'MF-REQ-260810-2222', status: 'SENT_TO_VENDORS',
    service: 'hotel', createdAt: '2026-08-10T08:00:00Z' },
  { id: 'r3', number: 'MF-REQ-260810-3333', status: 'CONFIRMED',
    service: 'hotel', createdAt: '2026-08-10T08:00:00Z' },
];
const collections = { vendors: vendorList, hotelVendors: [] };

const db = {
  doc: (path) => ({
    get: async () => ({
      data: () => (path === 'settings/integrations'
        ? { sheetToken: TOKEN, masterSheetWebhook: `${base}/master` }
        : path === 'settings/serviceRegistry' ? registryOverrides : {}),
    }),
  }),
  collection: (name) => ({
    // The pull resolves a request LAZILY now — one equality query per
    // reference a supplier actually quoted, instead of scanning the last
    // 500 requests on every pass. The fake models that query shape, or
    // it would answer "no such request" for every quote.
    where: (field, _op, value) => ({
      limit: () => ({
        get: async () => {
          const docs = requestDocs
            .filter((r) => String(r[field] ?? '') === String(value))
            .map((r) => ({ id: r.id, data: () => r }));
          return { docs, empty: docs.length === 0 };
        },
      }),
      get: async () => {
        const docs = (collections[name] || []).filter((v) => v.enabled)
          .map((v) => ({ id: v.id, data: () => v }));
        return { docs, empty: docs.length === 0 };
      },
    }),
    orderBy: () => ({
      limit: () => ({
        get: async () => ({
          docs: requestDocs.map((r) => ({ id: r.id, data: () => r })),
        }),
      }),
    }),
    doc: (id) => ({
      // These requests carry no fan-out record, so `advanceRequest` cannot
      // know anybody is still owed and settles on QUOTATIONS_RECEIVED —
      // which is what the assertions below expect. The partial case has
      // its own section further down.
      get: async () => ({
        exists: name === 'hotelQuotes' && !!written.hotelQuotes[id],
        data: () => (name === 'hotelQuotes' ? written.hotelQuotes[id] : {}),
      }),
      set: async (d) => {
        if (name === 'hotelQuotes') written.hotelQuotes[id] = d;
        if (name === 'hotelRequestStatus') written.mirror[id] = d;
        if (name === 'hotelRequests') {
          written.requests[id] = { ...(written.requests[id] || {}), ...d };
        }
      },
      update: async (d) => { written.updates.push({ name, id, d }); },
      collection: (sub) => ({
        doc: (sid) => ({
          set: async (d) => {
            const key = `${name}/${id}/${sub}/${sid}`;
            written.private[key] = { ...(written.private[key] || {}), ...d };
          },
        }),
      }),
    }),
    add: async () => {},
  }),
};

console.log('\n── 1. Reading a cell a supplier actually typed ──');
check('"Yes" is available', isAvailable('Yes'));
check('"available" is available', isAvailable('available'));
check('"OK" is available', isAvailable('OK'));
check('"No" is NOT available', !isAvailable('No'));
check('"sold out" is NOT available', !isAvailable('sold out'));
check('empty is NOT available', !isAvailable(''));
// The one that protects a pilgrim: a cell nobody understood must never
// become an offer. Quoting a rate for a room that does not exist is
// worse than showing no quote at all.
check('a cell nobody understands is NOT available', !isAvailable('maybe?'));
check('"PKR 185,000" reads as 185000', toAmount('PKR 185,000') === 185000);
check('"185000.00" reads as 185000', toAmount('185000.00') === 185000);
check('a blank rate is 0, not NaN', toAmount('') === 0);
check('text-only rate is 0, not NaN', toAmount('call me') === 0);

console.log('\n── 2. An unanswered row is not a quote ──');
check('a row with empty answer columns yields nothing',
  rowToQuote({ requestId: 'X', availability: '', rate: '', vendorNotes: '' },
    { id: 'v', name: 'V' }, 'X') === null);
check('a row with only a note IS a quote (a decline is an answer)',
  rowToQuote({ availability: '', rate: '', vendorNotes: 'sold out' },
    { id: 'v', name: 'V' }, 'X') !== null);

console.log('\n── 3. A full pull ──');
const report = await pullQuotes(db, fetch);
const byVendor = Object.fromEntries(report.vendors.map((v) => [v.vendor, v]));

check('the answered quote was written',
  !!written.hotelQuotes['v-hotel_MF-REQ-260810-1111'],
  Object.keys(written.hotelQuotes).join(', '));
check('the rate came through',
  written.hotelQuotes['v-hotel_MF-REQ-260810-1111']?.rate === 185000);
check('the decline came through as unavailable',
  written.hotelQuotes['v-hotel_MF-REQ-260810-3333']?.available === false);
check('the UNANSWERED row was not written as a zero-rate quote',
  !written.hotelQuotes['v-hotel_MF-REQ-260810-2222'],
  'an empty row became a quote — the comparison screen would fill with '
    + 'zero-rate entries from every supplier');
check('a reference nobody issued was not written',
  !Object.keys(written.hotelQuotes).some((k) => k.includes('991231')));
check('and it is reported rather than silently dropped',
  byVendor['v-hotel']?.unmatched === 1, JSON.stringify(byVendor['v-hotel']));
check('the second supplier competed on the same request',
  written.hotelQuotes['v-multi_MF-REQ-260810-1111']?.rate === 172500);
check('lower-case "pkr" is normalised',
  written.hotelQuotes['v-multi_MF-REQ-260810-1111']?.currency === 'PKR');

console.log('\n── 4. A supplier cannot quote as somebody else ──');
// The identity on a quote comes from the vendor record we pulled FROM.
// If it came from the sheet, a supplier could post a rate under a
// competitor's name and undercut them on our own record.
const forged = rowToQuote(
  { availability: 'Yes', rate: '1', vendorId: 'v-multi', vendorName: 'Al-Haram Group' },
  { id: 'v-hotel', name: 'Makkah Rooms' }, 'MF-REQ-260810-1111');
check('vendorId comes from the record, not the sheet', forged.vendorId === 'v-hotel');
check('vendorName comes from the record, not the sheet',
  forged.vendorName === 'Makkah Rooms');

console.log('\n── 5. A broken sheet does not stop the others ──');
check('the 500 is reported against that vendor',
  byVendor['v-broken']?.result.startsWith('failed'), byVendor['v-broken']?.result);
check('a misdeployed web app says WHY, not "unexpected token <"',
  /not deployed|Who has access/.test(byVendor['v-signin']?.result || ''),
  byVendor['v-signin']?.result);
check('a vendor with no endpoint is reported, not skipped silently',
  byVendor['v-nourl']?.result === 'not configured');
// Every vendor set up before this shipped is in exactly this state, so
// the message has to name the one-line fix. "no rows in response" would
// read as twelve broken sheets rather than twelve that need a re-paste.
check('an older, write-only script is told to re-paste and redeploy',
  /re-paste|redeploy/.test(byVendor['v-old']?.result || ''),
  byVendor['v-old']?.result);
check('the healthy suppliers still succeeded',
  byVendor['v-hotel']?.result === 'ok' && byVendor['v-multi']?.result === 'ok');
check('the failures were stamped on the vendor row',
  written.updates.some((u) => u.id === 'v-broken' && u.d.lastError));
// quotesCount is a LIFETIME counter and the vendor list divides
// acceptedCount by it. An earlier version of the pull wrote this pull's
// count into it, which would have shown a supplier who answered two
// requests today and won nine over the year as 450% reliable.
check('the pull does not overwrite the lifetime quote counter',
  !written.updates.some((u) => 'quotesCount' in u.d),
  JSON.stringify(written.updates.map((u) => Object.keys(u.d))));

console.log('\n── 6. A sheet cannot drive the pipeline past quoting ──');
// §21: Firestore is the source of truth. A supplier typing in their own
// sheet may say "I have quoted"; they may not confirm a booking or take
// a request off payment hold.
check('a waiting request moved to QUOTATIONS_RECEIVED',
  written.updates.some((u) => u.name === 'hotelRequests' && u.id === 'r1'
    && u.d.status === 'QUOTATIONS_RECEIVED'));
check('the public mirror moved with it',
  written.mirror['MF-REQ-260810-1111']?.status === 'QUOTATIONS_RECEIVED');
check('a CONFIRMED request was NOT dragged backwards to quoting',
  !written.updates.some((u) => u.name === 'hotelRequests' && u.id === 'r3'),
  'a supplier answering late would have reopened a confirmed booking');

console.log('\n── 6b. A supplier\'s screenshot is filed, not just linked ──');
// §9/§11. The supplier pastes a link to their own Drive or an image
// host, and those links rot: they tidy up, the share expires, the
// account closes — and a quotation approved six weeks ago loses the
// screenshot it was approved ON.
check('the attachment was sent to the owner\'s Drive script',
  archived.length === 1, JSON.stringify(archived));
check('filed under the request reference',
  archived[0]?.requestRef === 'MF-REQ-260810-1111');
check('and under the supplier who sent it',
  archived[0]?.vendor === 'Makkah Rooms');
check('the Drive copy is stored on the quote',
  written.hotelQuotes['v-hotel_MF-REQ-260810-1111']?.archivedUrl
    === 'https://drive.google.com/file/FILED');
check('and the supplier\'s original link is kept too',
  written.hotelQuotes['v-hotel_MF-REQ-260810-1111']?.attachmentUrl
    === 'https://vendor.example/rate-screenshot.png',
  'a failed archive must degrade to the link we were given, never to '
    + 'no attachment at all');
// The filename is stable per vendor per request, so the Drive side can
// recognise a re-pull and not upload the same screenshot 96 times a day.
check('the archive filename is stable across pulls',
  attachmentName('https://x/a.png?v=2', 'v-hotel', 'MF-REQ-1')
    === attachmentName('https://x/a.png?v=9', 'v-hotel', 'MF-REQ-1'));
check('and keeps the extension so Drive previews it',
  attachmentName('https://x/shot.png', 'v1', 'MF-REQ-1').endsWith('.png'));
// Nothing typed by a third party into a spreadsheet should decide what
// the agency's Google account reaches for.
check('a file:// attachment is never fetched',
  (await archiveAttachment(fetch, `${base}/master`, TOKEN,
    { url: 'file:///etc/passwd', requestRef: 'r', vendor: 'v' })) === '');
check('nor a javascript: one',
  (await archiveAttachment(fetch, `${base}/master`, TOKEN,
    { url: 'javascript:alert(1)', requestRef: 'r', vendor: 'v' })) === '');
check('and with no master sheet configured it simply does not archive',
  (await archiveAttachment(fetch, '', TOKEN,
    { url: 'https://x/a.png', requestRef: 'r', vendor: 'v' })) === '');

console.log('\n── 7. The token is required to read rows ──');
const noToken = await fetch(`${base}/hotel?action=rows`);
check('a rows read without the token is refused',
  (await noToken.json()).error === 'unauthorised');
const health = await fetch(`${base}/hotel`);
const healthBody = await health.json();
check('but the health line still answers, with no data in it',
  healthBody.ok === true && healthBody.rows === undefined);

// ── 8. Which waiting status a request lands on ────────────────────────
//
// The first supplier to answer used to mark the request "quotations
// received", which announces to the rest of the system that the waiting
// is over. `queueReminders` reads that field to decide whether a request
// is still open, so the suppliers who had said nothing were never
// chased — the exact case the reminder scheduler exists for.
console.log('\n── 8. Partial vs complete ──');

/** A fake carrying one fan-out record and whichever quotes exist. */
function advanceDb({ askedVendors, quotes, liveStatus = null }) {
  const wrote = {};
  return {
    wrote,
    collection: (name) => ({
      doc: (id) => ({
        get: async () => {
          if (name === 'requestFanout') {
            return askedVendors
              ? { exists: true, data: () => ({ vendors: askedVendors }) }
              : { exists: false, data: () => ({}) };
          }
          // The request AS IT IS NOW — advanceRequest re-reads it
          // before writing. Absent, the fake stands for a deleted
          // document and the cached status decides.
          if (name === 'hotelRequests') {
            return liveStatus
              ? { exists: true, data: () => ({ status: liveStatus }) }
              : { exists: false, data: () => ({}) };
          }
          return { exists: quotes.includes(id), data: () => ({}) };
        },
        update: async (d) => { wrote[name] = d; },
        set: async (d) => { wrote[name] = d; },
      }),
    }),
  };
}

const REF8 = 'MF-REQ-260810-8888';
const asked3 = [
  { vendor: 'v-a', sheet: 'ok' },
  { vendor: 'v-b', sheet: 'ok' },
  { vendor: 'v-c', sheet: 'ok' },
];

let d8 = advanceDb({ askedVendors: asked3, quotes: [`v-a_${REF8}`] });
// The desk approved while the pull was still running: the request the
// pull resolved minutes ago said SENT_TO_VENDORS, the live one says
// RATE_SELECTED. The pull used to write PARTIAL_RESPONSE over it.
{
  const dLive = advanceDb({ askedVendors: asked3, quotes: [`v-a_${REF8}`],
    liveStatus: 'RATE_SELECTED' });
  const moved = await advanceRequest(dLive, REF8,
    { id: 'r8', status: 'SENT_TO_VENDORS' });
  check('a status the desk set meanwhile is NOT overwritten by the pull',
    moved === null && dLive.wrote.hotelRequests === undefined &&
    dLive.wrote.hotelRequestStatus === undefined,
    JSON.stringify({ moved, wrote: dLive.wrote }));
  const dSame = advanceDb({ askedVendors: asked3, quotes: [`v-a_${REF8}`],
    liveStatus: 'SENT_TO_VENDORS' });
  check('a request still waiting is moved',
    (await advanceRequest(dSame, REF8, { id: 'r8', status: 'SENT_TO_VENDORS' }))
      === 'PARTIAL_RESPONSE' && dSame.wrote.hotelRequests.status === 'PARTIAL_RESPONSE');
}

check('one of three answered → PARTIAL_RESPONSE',
  (await advanceRequest(d8, REF8, { id: 'r8', status: 'SENT_TO_VENDORS' }))
    === 'PARTIAL_RESPONSE');

d8 = advanceDb({
  askedVendors: asked3,
  quotes: [`v-a_${REF8}`, `v-b_${REF8}`, `v-c_${REF8}`],
});
check('all three answered → QUOTATIONS_RECEIVED',
  (await advanceRequest(d8, REF8, { id: 'r8', status: 'SENT_TO_VENDORS' }))
    === 'QUOTATIONS_RECEIVED');
check('and the public tracker was moved with it',
  d8.wrote.hotelRequestStatus?.status === 'QUOTATIONS_RECEIVED');

// A request already sitting at PARTIAL_RESPONSE has to be able to finish.
d8 = advanceDb({
  askedVendors: asked3,
  quotes: [`v-a_${REF8}`, `v-b_${REF8}`, `v-c_${REF8}`],
});
check('the last straggler closes a PARTIAL_RESPONSE out',
  (await advanceRequest(d8, REF8, { id: 'r8', status: 'PARTIAL_RESPONSE' }))
    === 'QUOTATIONS_RECEIVED');

// ...and must not be rewritten to itself every quarter-hour, which would
// bump `updatedAt` on the public tracker forever.
d8 = advanceDb({ askedVendors: asked3, quotes: [`v-a_${REF8}`] });
check('a request already PARTIAL_RESPONSE is left alone',
  (await advanceRequest(d8, REF8, { id: 'r8', status: 'PARTIAL_RESPONSE' }))
    === null && Object.keys(d8.wrote).length === 0);

// A supplier with no sheet was never asked. Counting them would strand
// every request at PARTIAL_RESPONSE for ever.
d8 = advanceDb({
  askedVendors: [{ vendor: 'v-a', sheet: 'ok' },
                 { vendor: 'v-z', sheet: 'not configured' }],
  quotes: [`v-a_${REF8}`],
});
check('a supplier who was never reached does not hold it open',
  (await advanceRequest(d8, REF8, { id: 'r8', status: 'SENT_TO_VENDORS' }))
    === 'QUOTATIONS_RECEIVED');

d8 = advanceDb({ askedVendors: null, quotes: [`v-a_${REF8}`] });
check('with no fan-out record at all, the quotes in hand are all there is',
  (await advanceRequest(d8, REF8, { id: 'r8', status: 'SENT_TO_VENDORS' }))
    === 'QUOTATIONS_RECEIVED');

// The line a supplier's typing may not cross (§21).
for (const locked of ['RATE_SELECTED', 'CONFIRMED', 'CANCELLED']) {
  d8 = advanceDb({ askedVendors: asked3, quotes: [] });
  check(`a ${locked} request is not dragged backwards`,
    (await advanceRequest(d8, REF8, { id: 'r8', status: locked })) === null
      && Object.keys(d8.wrote).length === 0);
}

console.log('\n── 9. Auto-send: armed per service, margin-guarded, once ──');
{
  // Armed with a real margin: the FIRST usable quote is approved and
  // selected — which is what triggers the customer delivery listener.
  registryOverrides.hotel = { autoSendQuote: true, marginPct: 15 };
  await pullQuotes(db, fetch);
  const r1 = written.requests.r1 || {};
  check('the first usable quote was selected',
    r1.selectedQuoteId === 'v-hotel_MF-REQ-260810-1111');
  check('status advanced to RATE_SELECTED', r1.status === 'RATE_SELECTED');
  const costing1 =
    written.private['hotelRequests/r1/private/costing'] || {};
  check('the customer-readable request carries the SELLING price',
    r1.sellingPkr === 212750);
  check('and carries NO supplier cost or margin',
    r1.costPkr === undefined && r1.marginPkr === undefined &&
    r1.marginSource === undefined,
    'the buy price is on a document the customer can read');
  check('cost and margin went to private/costing instead',
    costing1.costPkr === 185000 && costing1.marginPkr === 27750,
    JSON.stringify(costing1));
  check('selling = cost + service margin, never cost',
    costing1.costPkr === 185000 && r1.sellingPkr === 212750 &&
    costing1.marginPkr === 27750);
  check('the auto-send is stamped once, durably',
    typeof r1.autoQuoteSentAt === 'string');
  check('the public mirror got the SELLING price only',
    (written.mirror['MF-REQ-260810-1111'] || {}).tentativeRatePkr ===
      212750);
  check('the second vendor quote did NOT overwrite the selection',
    r1.selectedQuoteId === 'v-hotel_MF-REQ-260810-1111');

  // Once, ever: a request carrying the stamp is never touched again.
  requestDocs[0].autoQuoteSentAt = r1.autoQuoteSentAt;
  delete written.requests.r1;
  await pullQuotes(db, fetch);
  check('a re-pull never re-sends', written.requests.r1 === undefined);
  delete requestDocs[0].autoQuoteSentAt;

  // The margin guard: no margin = NO send, a visible hold instead.
  registryOverrides.hotel = { autoSendQuote: true, marginPct: 0 };
  delete written.requests.r1;
  await pullQuotes(db, fetch);
  const held = written.requests.r1 || {};
  check('no margin -> nothing sent to the customer',
    held.selectedQuoteId === undefined && held.sellingPkr === undefined);
  check('the hold is stamped where the desk can see it',
    String(held.autoQuoteSkipped || '').includes('no margin'));

  // Off (the default): nothing at all.
  registryOverrides.hotel = {};
  requestDocs[0].autoQuoteSkipped = undefined;
  delete written.requests.r1;
  await pullQuotes(db, fetch);
  check('switch off -> the desk reviews, as always',
    written.requests.r1 === undefined);
}

server.close();
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
