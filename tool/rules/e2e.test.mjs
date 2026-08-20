/**
 * One request, all the way through (§25).
 *
 * Every other rig here tests one module against fakes. That leaves the
 * seams between them untested, and the seams are where this pipeline
 * actually breaks: the reference the fan-out writes into a vendor's
 * sheet has to be the exact string the pull matches quotes back on, and
 * the price the desk approves has to be the one the customer email
 * quotes. No single-module test can see either of those.
 *
 * So this runs ONE request through the real modules in order, with one
 * shared fake Firestore, exactly as the deployed functions would:
 *
 *   submit → fan out to 3 suppliers → they answer in their sheets →
 *   pull → margin → approve → customer email → track
 *
 *   node tool/rules/e2e.test.mjs
 */
import http from 'node:http';
import { fanOut } from '../../functions/request-fanout.js';
import { pullQuotes } from '../../functions/vendor-pull.js';
import { notifyCustomer } from '../../functions/customer-email.js';
import { queueReminders } from '../../functions/reminders.js';
import { trackByPhone } from '../../functions/track.js';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

const TOKEN = 'E2E-TOKEN';
const REF = 'MF-REQ-260810-7788';
const NOW = Date.parse('2026-08-10T12:00:00Z');
// The request went out three hours before the reminder sweep runs. Fan
// out and sweep at the same instant and every supplier has been silent
// for zero hours, so nothing is ever due and the section below passes
// for the wrong reason.
const SENT = NOW - 3 * 3600000;

// ── Three supplier sheets and the owner's master sheet ─────────────────
//
// Each holds its own rows, so "vendor A never sees vendor B's quotation"
// is a property of the fixture rather than an assertion bolted on after.
const sheets = { '/a': [], '/b': [], '/c': [] };
const posted = [];
const emails = [];

const server = http.createServer((req, res) => {
  const url = new URL(req.url, 'http://localhost');
  const json = (o) => {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify(o));
  };
  if (req.method === 'GET') {
    if (url.searchParams.get('action') !== 'rows') return json({ ok: true });
    if (url.searchParams.get('token') !== TOKEN) return json({ error: 'unauthorised' });
    return json({ ok: true, rows: sheets[url.pathname] || [] });
  }
  let body = '';
  req.on('data', (c) => (body += c));
  req.on('end', () => {
    const p = JSON.parse(body || '{}');
    if (p.action === 'email') { emails.push(p.email); return json({ ok: true }); }
    if (p.action === 'archive') {
      return json({ ok: true, url: 'https://drive.google.com/file/ARCHIVED' });
    }
    posted.push({ path: url.pathname, row: p.row });
    // The supplier's sheet gains the row, exactly as Apps Script would —
    // which is what makes the pull below read what the fan-out wrote.
    if (sheets[url.pathname]) sheets[url.pathname].push({ ...p.row });
    json({ ok: true });
  });
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;

// ── One shared fake Firestore ──────────────────────────────────────────
const store = {
  vendors: {
    'v-a': { name: 'Makkah Rooms', phone: '03001111111', services: ['hotel'],
             sheetWebhookUrl: `${base}/a`, enabled: true },
    'v-b': { name: 'Al-Haram Group', phone: '03002222222', services: ['hotel'],
             sheetWebhookUrl: `${base}/b`, enabled: true },
    'v-c': { name: 'Anjum Stays', phone: '03003333333', services: ['hotel'],
             sheetWebhookUrl: `${base}/c`, enabled: true },
    'v-air': { name: 'SkyFares', phone: '03004444444', services: ['flight'],
               sheetWebhookUrl: `${base}/air`, enabled: true },
  },
  hotelVendors: {},
  hotelRequests: {
    r1: {
      requestRef: REF, number: REF, service: 'hotel', city: 'Makkah',
      customerName: 'Bilal Ahmed', phone: '03211234567',
      email: 'bilal@example.com', rooms: 2, adults: 4,
      status: 'SENT_TO_VENDORS',
      createdAt: new Date(NOW - 3 * 3600000).toISOString(),
    },
  },
  hotelQuotes: {},
  hotelRequestStatus: { [REF]: { status: 'NEW', phoneKey: '211234567',
                                 hotel: 'Makkah', updatedAt: '2026-08-10T09:00:00Z' } },
  requestFanout: {},
  // A campaign's procurement identity — its own collection, never a
  // field on the publicly readable campaign page.
  campaignRouting: {},
  vendorMessages: {},
  notificationOutbox: {},
};
const settings = {
  'settings/integrations': {
    sheetToken: TOKEN, masterSheetWebhook: `${base}/master`,
    notifyVendors: true, emailCustomers: true,
    // This scenario deliberately reaches ALL ten flight suppliers; the
    // default cap is 5 (§3a) and its behaviour is asserted in
    // tool/rules/gateway.test.mjs, not here.
    maxVendorsPerRequest: 10,
  },
  'settings/procurement': { reminderHours: [2, 24] },
};

const db = {
  doc: (path) => ({ get: async () => ({ data: () => settings[path] || {} }) }),
  collection: (name) => ({
    where: (field, op, value) => {
      // `in` matches like production: value is the ARRAY of accepted
      // states (the reminder scan filters by status this way).
      const match = (d) => !field ? true
        : op === 'in'
          ? Array.isArray(value) && value.includes(d[field])
          : d[field] === value;
      const run = async (max) => {
        const docs = Object.entries(store[name] || {})
          .filter(([, d]) => match(d))
          .map(([id, d]) => ({ id, data: () => d }))
          .slice(0, max ?? Infinity);
        return { docs, empty: docs.length === 0 };
      };
      return { get: () => run(), limit: (n) => ({ get: () => run(n) }) };
    },
    orderBy: () => ({
      limit: () => ({
        get: async () => ({
          docs: Object.entries(store[name] || {})
            .map(([id, d]) => ({ id, data: () => d })),
        }),
      }),
    }),
    doc: (id) => ({
      get: async () => ({
        exists: !!(store[name] || {})[id],
        data: () => (store[name] || {})[id],
      }),
      set: async (d) => { (store[name] ||= {})[id] = { ...(store[name][id] || {}), ...d }; },
      update: async (d) => { (store[name] ||= {})[id] = { ...(store[name][id] || {}), ...d }; },
    }),
    add: async (d) => { (store[name] ||= {})[`gen${Math.abs(JSON.stringify(d).length)}_${Object.keys(store[name] || {}).length}`] = d; },
  }),
};

const sentWhatsApp = [];
const sendWhatsApp = async (sid, tok, from, to, body) => {
  sentWhatsApp.push({ to, body });
  return { to, ok: true, status: 200 };
};
const twilioConfig = async () => ({ sid: 's', token: 't', from: 'whatsapp:+1' });

// ══ 1. The request goes out ═══════════════════════════════════════════
console.log('\n── 1. One hotel request reaches three suppliers ──');
const fan = await fanOut(db, 'hotelRequests', 'r1', store.hotelRequests.r1,
  sendWhatsApp, twilioConfig, SENT);
store.requestFanout['hotelRequests_r1'] = { ...fan, reference: REF };

const to = (p) => posted.filter((x) => x.path === p).length;
check('all three hotel suppliers got a sheet row',
  to('/a') === 1 && to('/b') === 1 && to('/c') === 1);
check('the air-ticket supplier did not', to('/air') === 0);
check('the owner master sheet got a copy', to('/master') === 1);
check('all three were WhatsApped', sentWhatsApp.length === 3,
  `${sentWhatsApp.length} sent`);
check('every channel carries the SAME reference',
  posted.filter((x) => x.row).every((x) => x.row.requestId === REF)
    && sentWhatsApp.every((w) => w.body.includes(REF)));
// The property the whole design turns on.
const outbound = JSON.stringify(posted) + JSON.stringify(sentWhatsApp);
check('no supplier was told who the customer is',
  !outbound.includes('Bilal') && !outbound.includes('03211234567')
    && !outbound.includes('bilal@example.com'));

// ══ 2. Suppliers answer in their own sheets ═══════════════════════════
console.log('\n── 2. Two answer, one stays silent ──');
sheets['/a'][0].availability = 'Yes';
sheets['/a'][0].rate = 'PKR 150,000';
sheets['/a'][0].attachmentUrl = 'https://vendor.example/rate.png';
sheets['/b'][0].availability = 'Yes';
sheets['/b'][0].rate = '162000';
// '/c' is left exactly as delivered — the supplier has not replied.

const pull = await pullQuotes(db, fetch);
check('two quotes came back', Object.keys(store.hotelQuotes).length === 2,
  Object.keys(store.hotelQuotes).join(','));
check('the silent supplier produced no quote',
  !store.hotelQuotes[`v-c_${REF}`]);
check('each quote is attributed to the supplier it came FROM',
  store.hotelQuotes[`v-a_${REF}`].vendorId === 'v-a'
    && store.hotelQuotes[`v-b_${REF}`].vendorId === 'v-b');
// Not QUOTATIONS_RECEIVED: one supplier is still owed. Saying the
// waiting is over while somebody has not answered is what stopped the
// reminders below from firing.
check('the request reads PARTIAL_RESPONSE, because one is still owed',
  store.hotelRequests.r1.status === 'PARTIAL_RESPONSE',
  store.hotelRequests.r1.status);
check('and the public tracker says the same',
  store.hotelRequestStatus[REF].status === 'PARTIAL_RESPONSE');
check('the attachment was filed in Drive, and the original kept',
  store.hotelQuotes[`v-a_${REF}`].archivedUrl.includes('ARCHIVED')
    && store.hotelQuotes[`v-a_${REF}`].attachmentUrl.includes('vendor.example'));
check('no pull error on any supplier',
  pull.vendors.every((v) => v.result === 'ok'), JSON.stringify(pull.vendors));

// ══ 3. The silent one is chased ══════════════════════════════════════
console.log('\n── 3. Only the silent supplier is chased ──');
const rem = await queueReminders(db, NOW);
const chased = Object.values(store.vendorMessages).map((m) => m.vendorId);
check('exactly one reminder was queued', rem.queued === 1, JSON.stringify(rem));
check('and it is for the supplier who did not answer',
  chased.length === 1 && chased[0] === 'v-c', chased.join(','));

// ══ 4. Margin, and what the customer is told ═════════════════════════
//
// The desk applies the margin and approves — in the app that is
// admin_hotel_desk.dart writing sellingPkr; here the same write, so the
// email is exercised against exactly what the desk produces.
console.log('\n── 4. Approval publishes the selling price, not the cost ──');
const cost = store.hotelQuotes[`v-a_${REF}`].rate;   // 150,000
const selling = Math.round(cost * 1.2);              // a 20% margin
const before = { ...store.hotelRequests.r1 };
await db.collection('hotelRequests').doc('r1').update({
  selectedQuoteId: `v-a_${REF}`,
  costPkr: cost, marginPkr: selling - cost, sellingPkr: selling,
});
await db.collection('hotelRequestStatus').doc(REF).set({
  status: 'RATE_SELECTED', tentativeRatePkr: selling,
});

const verdict = await notifyCustomer(db, fetch, 'r1', before,
  store.hotelRequests.r1);
check('the customer was emailed', verdict === 'sent', verdict);
const body = emails[0]?.body || '';
check('quoting the SELLING price', body.includes('180,000'));
check('never the supplier cost', !body.includes('150,000'), body);
check('never the margin', !body.includes('30,000'));
check('never the supplier name', !body.includes('Makkah Rooms'));
check('but the reference they can quote back', body.includes(REF));

// ══ 5. What the customer can see for themselves ══════════════════════
console.log('\n── 5. Tracking shows the customer their own request ──');
const tracked = await trackByPhone(db, '03211234567');
check('their phone number finds it', tracked !== null);
check('showing the selling price', tracked.tentativeRatePkr === selling);
check('and nothing that identifies them back to them',
  !JSON.stringify(tracked).includes('211234567'));
check('another number finds nothing',
  (await trackByPhone(db, '03009998888')) === null);

// ══ 6. Suppliers stayed isolated throughout ══════════════════════════
console.log('\n── 6. No supplier ever saw another supplier ──');
for (const [path, rows] of Object.entries(sheets)) {
  const text = JSON.stringify(rows);
  const others = { '/a': ['162000', 'Al-Haram'], '/b': ['150,000', 'Makkah Rooms'],
                   '/c': ['150,000', '162000'] }[path] || [];
  check(`${path} contains no other supplier's figures`,
    others.every((o) => !text.includes(o)), text.slice(0, 200));
}
check('and no supplier was sent the margin or the selling price',
  !JSON.stringify(sheets).includes('180000')
    && !JSON.stringify(sheets).includes('180,000'));

// ══ 7. A rejected quotation reaches nobody ═══════════════════════════
//
// §12: admin review is mandatory, and §25's sixth scenario is the one
// that matters most — the desk turns a quotation down and the customer
// must never learn it existed.
console.log('\n── 7. Rejecting a quote tells the customer nothing ──');
const emailsBefore = emails.length;
await db.collection('hotelQuotes').doc(`v-b_${REF}`).update({
  status: 'rejected', reviewNote: 'rate above the client budget',
});
const afterReject = { ...store.hotelRequests.r1 };
const rejectVerdict = await notifyCustomer(db, fetch, 'r1',
  store.hotelRequests.r1, afterReject);
check('no email goes out on a rejection',
  emails.length === emailsBefore, `${emails.length - emailsBefore} sent`);
check('because nothing was selected', rejectVerdict === 'no selection change',
  rejectVerdict);
check('and the rejected quote keeps its reason on the record',
  store.hotelQuotes[`v-b_${REF}`].reviewNote.includes('budget'));
// The desk re-saving an already-approved request must not re-send either.
const resend = await notifyCustomer(db, fetch, 'r1',
  { ...store.hotelRequests.r1, selectedQuoteId: null },
  store.hotelRequests.r1);
check('nor does re-saving an approved request send it twice',
  resend === 'already notified' && emails.length === emailsBefore, resend);

// ══ 8. Ten suppliers, and not a hotel among them ═════════════════════
//
// §2 and §25's second scenario: the spine is service-independent. A
// request that is not for hotels must reach every supplier who handles
// that service and none who do not.
console.log('\n── 8. A ten-supplier air-ticket request ──');
for (let i = 1; i <= 9; i++) {
  sheets[`/f${i}`] = [];
  store.vendors[`v-f${i}`] = {
    name: `Ticketing ${i}`, phone: `0300555000${i}`, services: ['flight'],
    sheetWebhookUrl: `${base}/f${i}`, enabled: true,
  };
}
sheets['/air'] = [];   // the flight supplier that was in the book already
const FREF = 'MF-REQ-260810-9001';
store.hotelRequests.r2 = {
  requestRef: FREF, number: FREF, service: 'flight',
  route: 'LHE → JED', customerName: 'Sana Iqbal', phone: '03337654321',
  email: 'sana@example.com', status: 'NEW',
  createdAt: new Date(SENT).toISOString(),
};
const before8 = posted.length, wa8 = sentWhatsApp.length;
await fanOut(db, 'hotelRequests', 'r2', store.hotelRequests.r2,
  sendWhatsApp, twilioConfig, SENT);
const flightRows = posted.slice(before8).filter((x) => x.path !== '/master');
check('all ten air-ticket suppliers were reached', flightRows.length === 10,
  `${flightRows.length}: ${flightRows.map((r) => r.path).join(' ')}`);
check('and all ten were WhatsApped too',
  sentWhatsApp.length - wa8 === 10, `${sentWhatsApp.length - wa8}`);
check('no hotel supplier was troubled with an air ticket',
  !flightRows.some((r) => ['/a', '/b', '/c'].includes(r.path)));
check('every one of them carries the flight reference',
  flightRows.every((r) => r.row.requestId === FREF));
check('and the route in its own column, not buried in a blob',
  flightRows.every((r) => (r.row.route || '').includes('→')),
  JSON.stringify(flightRows[0]?.row.route));
const flightOut = JSON.stringify(posted.slice(before8))
  + JSON.stringify(sentWhatsApp.slice(wa8));
check('and none of them was told who is flying',
  !flightOut.includes('Sana') && !flightOut.includes('03337654321')
    && !flightOut.includes('sana@example.com'));
// The hotel request must not have been disturbed by any of this.
check('the hotel request is untouched', store.hotelRequests.r1.status
  === 'PARTIAL_RESPONSE' && sheets['/a'].length === 1);

console.log('\n── 9. The Saudi promo: a campaign reaches ONLY its own '
  + 'suppliers ──');
{
  // Ten air-ticket suppliers are now in the book (§8). The promotional
  // fare is an arrangement with exactly one of them. The whole point of
  // campaign routing is that categorising the campaign as "air ticket"
  // must NOT hand the promo to the other nine.
  store.campaignRouting['saudi-promo-tickets'] = {
    name: 'Saudi Airlines Promo 2026',
    serviceKey: 'flight',
    mode: 'manualVendors',
    vendorIds: ['v-f3'],
  };
  const CREF = 'MF-REQ-260810-9100';
  store.hotelRequests.r3 = {
    requestRef: CREF, number: CREF, service: 'Air Ticket',
    campaignId: 'saudi-promo-tickets',
    route: 'LHE → JED', customerName: 'Hamza Tariq', phone: '03005559911',
    email: 'hamza@example.com', status: 'NEW',
    createdAt: new Date(SENT).toISOString(),
  };
  const before9 = posted.length, wa9 = sentWhatsApp.length;
  await fanOut(db, 'hotelRequests', 'r3', store.hotelRequests.r3,
    sendWhatsApp, twilioConfig, SENT);
  const rows = posted.slice(before9).filter((x) => x.path !== '/master');

  check('exactly one supplier received the promotional request',
    rows.length === 1 && rows[0].path === '/f3',
    `${rows.length}: ${rows.map((r) => r.path).join(' ')}`);
  check('the other nine air-ticket suppliers never saw it',
    !rows.some((r) => ['/air', '/f1', '/f2', '/f4', '/f5'].includes(r.path)));
  check('only that one supplier was WhatsApped',
    sentWhatsApp.length - wa9 === 1);
  check('the request went out, not into a hole',
    store.hotelRequests.r3.status === 'SENT_TO_VENDORS' &&
    store.hotelRequests.r3.fanout.done === true);
  check('the fan-out record names the campaign, so the desk can '
    + 'separate promo demand',
    store.requestFanout['hotelRequests_r3'].campaignId ===
      'saudi-promo-tickets');
  const promoOut = JSON.stringify(posted.slice(before9))
    + JSON.stringify(sentWhatsApp.slice(wa9));
  check('and the supplier still learns nothing about the traveller',
    !promoOut.includes('Hamza') && !promoOut.includes('03005559911') &&
    !promoOut.includes('hamza@example.com'));

  // ── The return path: the promo fare has to come BACK. ──────────────
  const row = sheets['/f3'].find((r) => r.requestId === CREF);
  check('the chosen supplier can see the request in their own sheet',
    !!row);
  Object.assign(row, {
    availability: 'yes', rate: '118000', currency: 'PKR',
    vendorResponseDate: new Date(SENT + 1800000).toISOString(),
    vendorNotes: 'Promo fare, 20kg',
  });
  await pullQuotes(db, fetch);
  const quote = Object.values(store.hotelQuotes)
    .find((q) => q.requestNumber === CREF);
  check('their promotional fare is pulled back against the campaign '
    + 'request', !!quote && Number(quote.rate) === 118000,
    JSON.stringify(quote && quote.rate));

  // ── And an UNCONFIGURED campaign reaches nobody, visibly. ──────────
  store.campaignRouting['unwired-promo'] = {
    name: 'Unwired Promo', serviceKey: 'flight', mode: 'none',
    vendorIds: [],
  };
  const UREF = 'MF-REQ-260810-9200';
  store.hotelRequests.r4 = {
    requestRef: UREF, number: UREF, service: 'Air Ticket',
    campaignId: 'unwired-promo', route: 'LHE → MED',
    customerName: 'Test Only', phone: '03005550000', status: 'NEW',
    createdAt: new Date(SENT).toISOString(),
  };
  const before10 = posted.length;
  await fanOut(db, 'hotelRequests', 'r4', store.hotelRequests.r4,
    sendWhatsApp, twilioConfig, SENT);
  check('an unconfigured campaign sends to NOBODY',
    posted.slice(before10).filter((x) => x.path !== '/master').length === 0);
  check('and says so out loud instead of looking like "waiting"',
    store.hotelRequests.r4.status === 'NO_VENDOR_MATCHED' &&
    String(store.hotelRequests.r4.fanout.campaignRouting || '')
      .includes('not configured'));

  // Everything that came before is untouched by any of this.
  check('the ten-supplier request from §8 is unaffected',
    sheets['/f1'].filter((r) => r.requestId === FREF).length === 1);
}

server.close();
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
