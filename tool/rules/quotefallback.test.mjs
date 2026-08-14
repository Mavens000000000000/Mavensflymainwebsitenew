// §11 — the WhatsApp that goes only if the quotation email went unread.
//
// Two rules this file exists to defend:
//
//   1. A customer who has READ the quotation is not chased. Both
//      channels used to fire at once; that is one message too many for
//      the person already reading the email.
//   2. A customer who has NOT read it always is. Every path that could
//      swallow the chase — no timer, a machine prefetch counted as a
//      human, a transport failure — is a lost booking, so each one is
//      asserted rather than assumed.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { recordQuoteView, wasRead, mintViewToken, pixelHtml, viewUrl,
  injectMarkers,
  PIXEL_GIF, PREFETCH_GRACE_MS } = require('../../functions/quote-view.js');
const { runQuoteFallback, scheduleFallback, cancelFallback,
  fallbackMinutes, fallbackEnabled } =
  require('../../functions/quote-fallback.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

/** Firestore, only the surface these two modules touch. */
function memDb(seed = {}) {
  const store = new Map(Object.entries(seed));
  const docRef = (col, id) => ({
    id,
    async get() {
      const d = store.get(`${col}/${id}`);
      return { exists: !!d, id, data: () => (d ? { ...d } : undefined) };
    },
    async set(d, opts) {
      const cur = (opts && opts.merge && store.get(`${col}/${id}`)) || {};
      store.set(`${col}/${id}`, { ...cur, ...d });
    },
    async update(d) {
      store.set(`${col}/${id}`, { ...(store.get(`${col}/${id}`) || {}), ...d });
    },
    async delete() { store.delete(`${col}/${id}`); },
  });
  const collection = (col) => {
    const q = { before: null, lim: Infinity };
    const b = {
      where(f, op, v) { q.before = [f, op, v]; return b; },
      limit(n) { q.lim = n; return b; },
      async get() {
        let rows = [...store.entries()]
          .filter(([k]) => k.startsWith(`${col}/`))
          .map(([k, v]) => ({ id: k.slice(col.length + 1), d: v }));
        if (q.before) {
          const [f, , v] = q.before;
          rows = rows.filter((r) => String(r.d[f] || '') <= v);
        }
        rows = rows.slice(0, q.lim);
        return {
          docs: rows.map((r) => ({ id: r.id, data: () => ({ ...r.d }),
            ref: docRef(col, r.id) })),
          empty: rows.length === 0,
        };
      },
      doc: (id) => docRef(col, id),
    };
    return b;
  };
  return {
    store,
    doc: (p) => { const [c, i] = p.split('/'); return docRef(c, i); },
    collection,
  };
}

const T0 = Date.parse('2026-08-14T10:00:00.000Z');
const REQ = { number: 'MF-REQ-20260814-0042', phone: '+923001234567',
  email: 'customer@example.com', selectedQuoteId: 'q1', sellingPkr: 185000 };

/** A db with one armed timer whose email went out at T0. */
function armed({ minutes = 15, view = {}, settings = {} } = {}) {
  const token = 'a'.repeat(32);
  return {
    token,
    db: memDb({
      'settings/integrations': settings,
      'hotelRequests/r1': { ...REQ },
      [`quoteViews/${token}`]: { requestId: 'r1', reference: REQ.number,
        sentAt: new Date(T0).toISOString(), pdfKey: 'PDFKEY', ...view },
      'quoteFallback/r1': { requestId: 'r1', reference: REQ.number, token,
        dueAt: new Date(T0 + minutes * 60000).toISOString(),
        armedAt: new Date(T0).toISOString() },
    }),
  };
}
const deps = (sent) => ({
  sendWhatsApp: async () => ({ ok: true }),
  twilioConfig: async () => ({ sid: 's', token: 't', from: 'f' }),
  notifyCustomerWhatsApp: async (_db, id) => { sent.push(id); return 'sent'; },
});

console.log('\n── 1. Unread at the deadline → the WhatsApp goes ──');
{
  const { db } = armed();
  const sent = [];
  const r = await runQuoteFallback(db, {
    ...deps(sent), now: T0 + 16 * 60000 });
  check('the customer is chased', sent.length === 1 && sent[0] === 'r1');
  check('and the report says WHY, not just that something ran',
    /unread/.test(r[0].result), r[0].result);
  check('the timer is cleared, so it cannot fire every minute forever',
    !db.store.has('quoteFallback/r1'));
}

console.log('\n── 2. Read → no chase ──');
{
  // A pixel open, comfortably after delivery.
  const opened = armed({ view: {
    openedAt: new Date(T0 + 5 * 60000).toISOString() } });
  const sentA = [];
  const rA = await runQuoteFallback(opened.db,
    { ...deps(sentA), now: T0 + 16 * 60000 });
  check('a customer who opened the email is NOT interrupted',
    sentA.length === 0 && /opened/.test(rA[0].result));

  // The stronger signal: they clicked through to the PDF.
  const viewed = armed({ view: {
    viewedAt: new Date(T0 + 9 * 60000).toISOString() } });
  const sentB = [];
  const rB = await runQuoteFallback(viewed.db,
    { ...deps(sentB), now: T0 + 16 * 60000 });
  check('nor one who opened the PDF itself',
    sentB.length === 0 && /viewed the PDF/.test(rB[0].result));
  check('and both timers are cleared',
    !opened.db.store.has('quoteFallback/r1') &&
    !viewed.db.store.has('quoteFallback/r1'));
}

console.log('\n── 3. THE PREFETCH TRAP ──');
{
  // Apple Mail Privacy Protection fetches every image the instant a
  // message arrives, opened or not. Trusting that would suppress the
  // chase for a customer who never saw the mail — the exact failure
  // this feature exists to prevent, disguised as it working.
  const { db, token } = armed();
  const r = await recordQuoteView(db, token,
    { kind: 'open', at: T0 + 2000 });
  check('an open two seconds after sending is recorded as a PREFETCH',
    r.prefetch === true && r.trusted === false);
  const v = db.store.get(`quoteViews/${token}`);
  check('and is stored honestly, under its own name',
    !!v.prefetchedAt && !v.openedAt);
  check('so wasRead() still says nobody has read it',
    wasRead(v) === false);
  const sent = [];
  await runQuoteFallback(db, { ...deps(sent), now: T0 + 16 * 60000 });
  check('and the customer IS chased — a machine is not a reader',
    sent.length === 1);

  // The same open, one minute later, is a person.
  const later = armed();
  const r2 = await recordQuoteView(later.db, later.token,
    { kind: 'open', at: T0 + PREFETCH_GRACE_MS + 1000 });
  check('the same open after the grace window IS trusted',
    r2.trusted === true && r2.prefetch === false);
  const sent2 = [];
  await runQuoteFallback(later.db, { ...deps(sent2), now: T0 + 16 * 60000 });
  check('and that customer is left alone', sent2.length === 0);

  // A VIEW is never a prefetch: nothing clicks a redirect.
  const clicked = armed();
  const r3 = await recordQuoteView(clicked.db, clicked.token,
    { kind: 'view', at: T0 + 1000 });
  check('a PDF click is trusted at any age — machines do not click',
    r3.trusted === true &&
    !!clicked.db.store.get(`quoteViews/${clicked.token}`).viewedAt);
}

console.log('\n── 4. Not yet due, and cancelled ──');
{
  const { db } = armed();
  const sent = [];
  const r = await runQuoteFallback(db, { ...deps(sent), now: T0 + 5 * 60000 });
  check('a timer that has not come due is left alone',
    sent.length === 0 && r.length === 0);
  check('and stays armed', db.store.has('quoteFallback/r1'));

  await cancelFallback(db, 'r1');
  check('cancelling disarms it', !db.store.has('quoteFallback/r1'));
  await cancelFallback(db, 'never-armed');
  check('cancelling something that was never armed is not an error', true);
}

console.log('\n── 5. The admin switches ──');
{
  check('the chase is ON unless someone turns it off',
    fallbackEnabled({}) === true &&
    fallbackEnabled({ quoteFallbackEnabled: false }) === false);
  check('15 minutes by default', fallbackMinutes({}) === 15);
  check('an admin number is honoured',
    fallbackMinutes({ quoteFallbackMinutes: 30 }) === 30);
  // A zero would fire the "fallback" before the email had left the
  // queue; a year would not be a fallback at all.
  check('nonsense is clamped, never obeyed',
    fallbackMinutes({ quoteFallbackMinutes: 0 }) === 15 &&
    fallbackMinutes({ quoteFallbackMinutes: -5 }) === 15 &&
    fallbackMinutes({ quoteFallbackMinutes: 1 }) === 2 &&
    fallbackMinutes({ quoteFallbackMinutes: 99999 }) === 1440);

  const off = armed({ settings: { quoteFallbackEnabled: false } });
  const sent = [];
  const r = await runQuoteFallback(off.db,
    { ...deps(sent), now: T0 + 16 * 60000 });
  check('switched off, an armed timer resolves silently — no message',
    sent.length === 0 && /disabled/.test(r[0].result));
}

console.log('\n── 6. Failures do not eat the only chase a customer gets ──');
{
  const { db } = armed();
  let calls = 0;
  const flaky = {
    sendWhatsApp: async () => ({ ok: true }),
    twilioConfig: async () => ({ sid: 's', token: 't', from: 'f' }),
    notifyCustomerWhatsApp: async () => {
      calls += 1; throw new Error('twilio unreachable');
    },
  };
  const r1 = await runQuoteFallback(db, { ...flaky, now: T0 + 16 * 60000 });
  check('a failed send leaves the timer armed for the next pass',
    db.store.has('quoteFallback/r1') && /attempt 1/.test(r1[0].result));
  await runQuoteFallback(db, { ...flaky, now: T0 + 17 * 60000 });
  const r3 = await runQuoteFallback(db, { ...flaky, now: T0 + 18 * 60000 });
  check('but it is abandoned after three, not retried forever',
    calls === 3 && !db.store.has('quoteFallback/r1') &&
    /given up/.test(r3[0].result), r3[0].result);

  // A request deleted underneath us resolves rather than looping.
  const gone = armed();
  gone.db.store.delete('hotelRequests/r1');
  const sent = [];
  const rg = await runQuoteFallback(gone.db,
    { ...deps(sent), now: T0 + 16 * 60000 });
  check('a request that no longer exists clears its timer',
    sent.length === 0 && /gone/.test(rg[0].result) &&
    !gone.db.store.has('quoteFallback/r1'));
}

console.log('\n── 7. The markers themselves ──');
{
  const db = memDb();
  const r = await recordQuoteView(db, 'not-a-real-token');
  check('a malformed token is refused before any read',
    r.ok === false && /bad token/.test(r.why));
  const r2 = await recordQuoteView(db, 'f'.repeat(32));
  check('an unknown token is a clean miss, not a crash',
    r2.ok === false && /unknown/.test(r2.why));
  check('the .gif suffix a mail client requests is stripped',
    (await recordQuoteView(db, `${'f'.repeat(32)}.gif`)).why === 'unknown token');

  const t = mintViewToken();
  check('tokens are long and unguessable, and are NOT the request number',
    /^[a-f0-9]{32}$/.test(t) && !t.includes('MF-'));
  check('two tokens are never the same', mintViewToken() !== mintViewToken());
  check('the pixel is a real 1x1 gif, not a placeholder',
    PIXEL_GIF.length > 20 && PIXEL_GIF.slice(0, 3).toString() === 'GIF');
  const html = pixelHtml(t, 'https://api.example');
  check('the pixel html carries no alt text to render when blocked',
    html.includes('alt=""') && html.includes(`https://api.example/q/o/${t}`));
  check('the view link points at our own API, not a tracker',
    viewUrl(t, 'https://api.example') === `https://api.example/q/v/${t}`);

  // What the customer's email actually carries.
  const body = '<html><body><h1>Your quotation</h1><p>PKR 185,000</p>' +
    '</body></html>';
  const marked = injectMarkers(body, t, 'https://api.example');
  check('the quotation itself survives injection untouched',
    marked.includes('<h1>Your quotation</h1>') &&
    marked.includes('PKR 185,000'));
  check('the click-through link is there, in words a customer reads',
    marked.includes(`https://api.example/q/v/${t}`) &&
    /View your quotation/.test(marked));
  // A client that stops rendering early has still shown the quotation.
  check('and the pixel is LAST, after everything worth reading',
    marked.indexOf('/q/o/') > marked.indexOf('View your quotation') &&
    marked.indexOf('/q/o/') > marked.indexOf('PKR 185,000'));
  check('nothing is inserted outside the body',
    marked.endsWith('</body></html>'));
  // A quotation must never be lost to a tracking concern.
  check('html with nowhere to inject comes back unharmed',
    injectMarkers('just a paragraph', t) === 'just a paragraph' &&
    injectMarkers('', t) === '' &&
    injectMarkers(body, '') === body);
}

console.log('\n── 8. Arming happens on the schedule, not by guesswork ──');
{
  const db = memDb();
  const due = await scheduleFallback(db, { requestId: 'r9',
    reference: 'MF-9', token: 'b'.repeat(32), minutes: 15, now: T0 });
  check('the deadline is the send time plus the configured wait',
    due === new Date(T0 + 15 * 60000).toISOString());
  const t = db.store.get('quoteFallback/r9');
  check('the timer knows which request, reference and token it is for',
    t.requestId === 'r9' && t.reference === 'MF-9' &&
    t.token === 'b'.repeat(32));
  check('one timer per request — re-arming replaces, never duplicates',
    [...db.store.keys()].filter((k) => k.startsWith('quoteFallback/'))
      .length === 1);
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
