/**
 * The email a customer gets when a rate has been chosen for them.
 *
 * This one sends mail to real people, so most of what is asserted here is
 * about NOT sending: not twice, not when it is switched off, not with a
 * supplier's name in it, and not with what the supplier charged.
 *
 *   node tool/rules/customeremail.test.mjs
 */
import http from 'node:http';
import { notifyCustomer, composeEmail, validEmail } from '../../functions/customer-email.js';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

// ── A local stand-in for the owner's Apps Script ───────────────────────
const sent = [];
const server = http.createServer((req, res) => {
  let body = '';
  req.on('data', (c) => (body += c));
  req.on('end', () => {
    const payload = JSON.parse(body || '{}');
    if (new URL(req.url, 'http://x').pathname === '/broken') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ error: 'Service invoked too many times' }));
      return;
    }
    sent.push(payload);
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, sent: payload.email?.to }));
  });
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;

let settings = {
  emailCustomers: true,
  masterSheetWebhook: `${base}/master`,
  sheetToken: 'TEST-TOKEN',
};
const updates = [];
// Enough of a store for the §11 read-markers and the fallback timer,
// which the email path writes on its way out.
const store = new Map();
const db = {
  store,
  doc: () => ({ get: async () => ({ data: () => settings }) }),
  collection: (name) => ({
    doc: (id) => ({
      update: async (d) => {
        updates.push({ id, d });
        store.set(`${name}/${id}`, { ...(store.get(`${name}/${id}`) || {}), ...d });
      },
      set: async (d, opts) => {
        const cur = (opts && opts.merge && store.get(`${name}/${id}`)) || {};
        store.set(`${name}/${id}`, { ...cur, ...d });
      },
      get: async () => {
        const d = store.get(`${name}/${id}`);
        return { exists: !!d, data: () => (d ? { ...d } : undefined) };
      },
    }),
  }),
};

const REQUEST = {
  requestRef: 'MF-REQ-260810-1111',
  customerName: 'Bilal Ahmed',
  email: 'bilal@example.com',
  phone: '03211234567',
  service: 'hotel',
  city: 'Makkah',
  checkIn: '2026-09-01',
  checkOut: '2026-09-08',
  tentativeRatePkr: 185000,
  selectedQuoteId: 'q1',
};
const reset = () => { sent.length = 0; updates.length = 0; };

console.log('\n── 1. It only fires on the transition ──');
reset();
check('a fresh selection sends',
  (await notifyCustomer(db, fetch, 'r1', { selectedQuoteId: '' }, REQUEST)) === 'sent');
check('the same request touched again does NOT send again',
  (await notifyCustomer(db, fetch, 'r1', REQUEST, REQUEST)) === 'no selection change');
// A desk editing an internal note on an approved request must not put a
// second quotation in the customer's inbox.
check('editing a note on an approved request does not send',
  (await notifyCustomer(db, fetch, 'r1',
    { ...REQUEST, internalNotes: 'a' },
    { ...REQUEST, internalNotes: 'b' })) === 'no selection change');
check('and the already-notified stamp stops a re-send outright',
  (await notifyCustomer(db, fetch, 'r1', { selectedQuoteId: '' },
    { ...REQUEST, customerNotified: '2026-08-10T10:00:00Z' })) === 'already notified');
// A second approval inside the first's send window is a DIFFERENT
// quotation: the stamp names the quote it was for, and a selection of
// another one goes out. A legacy stamp with no quote id still reads as
// "told", so a boot replay never re-sends.
check('a stamp for ANOTHER quote does not stop the new selection',
  (await notifyCustomer(db, fetch, 'r1', { selectedQuoteId: 'q-old' },
    { ...REQUEST, selectedQuoteId: 'q-new',
      customerNotified: '2026-08-10T10:00:00Z',
      customerNotifiedQuote: 'q-old' })) === 'sent');
check('a stamp for THIS quote does',
  (await notifyCustomer(db, fetch, 'r1', { selectedQuoteId: 'q-old' },
    { ...REQUEST, selectedQuoteId: 'q-new',
      customerNotified: '2026-08-10T10:00:00Z',
      customerNotifiedQuote: 'q-new' })) === 'already notified');
check('exactly two emails left the building — one per quotation', sent.length === 2,
  `${sent.length} sent`);

console.log('\n── 2. Off until somebody turns it on ──');
reset();
settings = { ...settings, emailCustomers: false };
check('switched off means nothing is sent',
  (await notifyCustomer(db, fetch, 'r1', { selectedQuoteId: '' }, REQUEST)) === 'disabled');
// The setting must be exactly true. A stray "true" string or a 1 from a
// hand-edited document is not consent to email a stranger.
for (const value of ['true', 1, {}, undefined]) {
  settings = { ...settings, emailCustomers: value };
  check(`emailCustomers=${JSON.stringify(value)} does not send`,
    (await notifyCustomer(db, fetch, 'r1', { selectedQuoteId: '' }, REQUEST)) === 'disabled');
}
check('nothing was sent while it was off', sent.length === 0);
settings = { ...settings, emailCustomers: true };

console.log('\n── 3. Nothing goes out half-addressed ──');
reset();
const verdict = (over) =>
  notifyCustomer(db, fetch, 'r1', { selectedQuoteId: '' }, { ...REQUEST, ...over });
check('no email address is named, not thrown',
  (await verdict({ email: '' })) === 'no email address');
check('a phone number in the email field is not an address',
  (await verdict({ email: '03211234567' })) === 'no email address');
check('no rate means no quotation',
  (await verdict({ tentativeRatePkr: 0, confirmedRatePkr: 0 })) === 'no rate to quote');
check('no endpoint at all is named (gateway AND master sheet absent)',
  (await (async () => {
    const keep = settings;
    settings = { ...settings, masterSheetWebhook: '', gatewayUrl: '' };
    const v = await verdict({});
    settings = keep;
    return v;
  })()) === 'no email endpoint (gateway or master sheet)');
check('nothing was sent in any of those', sent.length === 0);
check('the confirmed rate wins over the tentative one',
  (await verdict({ confirmedRatePkr: 210000 })) === 'sent'
    && sent.at(-1).email.body.includes('210,000'),
  sent.at(-1)?.email?.body);

console.log('\n── 4. What the customer is NOT told ──');
reset();
await notifyCustomer(db, fetch, 'r1', { selectedQuoteId: '' }, {
  ...REQUEST,
  // Everything on the document that must not travel.
  hotelName: 'Swissotel Al Maqam',
  internalNotes: 'margin 40k, push them to the Hilton',
  selectedQuoteId: 'q1',
});
const body = sent[0]?.email?.body || '';
// A customer who learns which supplier was chosen books with the
// supplier; a customer who learns the wholesale rate never accepts the
// retail one.
check('no internal note reaches the customer', !body.includes('margin'));
check('no supplier is named', !/Swissotel/i.test(body));
check('no phone number of theirs is quoted back', !body.includes('03211234567'));
check('but the reference IS there — it is what they quote back',
  body.includes('MF-REQ-260810-1111'));
check('and the rate they are being offered', body.includes('185,000'));
check('and where to check the status', body.includes('/track'));

console.log('\n── 4b. The cost and the margin never leave ──');
reset();
await notifyCustomer(db, fetch, 'r1', { selectedQuoteId: '' }, {
  ...REQUEST,
  // What the desk writes at approval. Only sellingPkr may be quoted.
  costPkr: 150000,
  marginPkr: 35000,
  sellingPkr: 185000,
  selectedQuoteId: 'q1',
});
const priced = sent[0]?.email?.body || '';
check('the customer is quoted the SELLING price', priced.includes('185,000'));
check('never the supplier cost', !priced.includes('150,000'));
check('never the margin', !priced.includes('35,000'));
// The fallback chain must not reach for cost when a selling price is
// missing. "Whatever number is on the document" finds costPkr.
reset();
const noSelling = await notifyCustomer(db, fetch, 'r1', { selectedQuoteId: '' }, {
  ...REQUEST, tentativeRatePkr: 0, confirmedRatePkr: 0,
  costPkr: 150000, marginPkr: 35000, selectedQuoteId: 'q1',
});
check('with no selling price it sends NOTHING rather than the cost',
  noSelling === 'no rate to quote' && sent.length === 0,
  `${noSelling}, ${sent.length} sent`);

console.log('\n── 5. A failure is not marked done ──');
reset();
settings = { ...settings, masterSheetWebhook: `${base}/broken` };
let threw = false;
try {
  await notifyCustomer(db, fetch, 'r1', { selectedQuoteId: '' }, REQUEST);
} catch (e) {
  threw = /too many times/.test(String(e));
}
check('a refusal from Google surfaces as an error', threw);
// The stamp is written only after a successful send. Marking a failed
// send as notified would lose the customer silently and permanently.
check('and the request is NOT stamped as notified',
  !updates.some((u) => u.d.customerNotified), JSON.stringify(updates));
settings = { ...settings, masterSheetWebhook: `${base}/master` };

console.log('\n── 6. Addresses ──');
check('a normal address passes', validEmail('a.b@example.co.uk') === 'a.b@example.co.uk');
check('case is normalised', validEmail('A@B.COM') === 'a@b.com');
check('no @ is rejected', validEmail('nope') === '');
check('no dot in the domain is rejected', validEmail('a@b') === '');
check('empty is rejected', validEmail('') === '');

console.log('\n── 7. The message itself ──');
const { subject, body: composed } = composeEmail(REQUEST, 185000);
check('the subject carries the reference', subject.includes('MF-REQ-260810-1111'));
check('it opens the way a customer here expects', composed.startsWith('Assalam o Alaikum'));
check('it says what happens next', /What happens next/.test(composed));
check('it is plain text, not HTML', !/<[a-z]/i.test(composed));

// ── The Gateway path (v8+): preferred over the legacy master sheet ────
console.log('\n── 6. The Gateway carries the email when configured ──');
{
  settings = { ...settings, gatewayUrl: `${base}/gateway` };
  updates.length = 0;
  sent.length = 0;
  const v = await notifyCustomer(db, fetch, 'r1', { selectedQuoteId: '' },
    { ...REQUEST });
  check('sent through the gateway', v === 'sent' && sent.length === 1);
  check('with the Gateway action name, not the legacy one',
    sent[0].action === 'sendEmail');
  check('the message itself is unchanged',
    sent[0].email.to === REQUEST.email &&
    sent[0].email.subject.includes(REQUEST.requestRef));
  settings = { ...settings, gatewayUrl: '' };
}

// ── §11 The read-markers ride out with the email ──────────────────────
console.log('\n── 7. The email carries its own read-markers ──');
{
  store.clear();
  updates.length = 0;
  sent.length = 0;
  const v = await notifyCustomer(db, fetch, 'r7', { selectedQuoteId: '' },
    { ...REQUEST });
  check('it sends', v === 'sent');
  const token = [...store.keys()]
    .find((k) => k.startsWith('quoteViews/'))?.split('/')[1];
  const view = store.get(`quoteViews/${token}`);
  check('the token is filed against the request, with the send time',
    !!view && view.requestId === 'r7' && !!view.sentAt);
  check('the token is NOT the request number — that is printed on '
    + 'everything the customer forwards',
    !!token && !token.includes('MF') &&
    !String(REQUEST.requestRef).includes(token));

  const timer = store.get('quoteFallback/r7');
  check('and the chase is armed for 15 minutes after the send',
    !!timer && timer.token === token &&
    Date.parse(timer.dueAt) - Date.parse(timer.armedAt) === 15 * 60000);

  // The switch. Off = no timer, and the WhatsApp goes at once as before.
  store.clear();
  settings = { ...settings, quoteFallbackEnabled: false };
  await notifyCustomer(db, fetch, 'r8', { selectedQuoteId: '' },
    { ...REQUEST });
  check('switched off, nothing is armed',
    !store.has('quoteFallback/r8'));
  settings = { ...settings, quoteFallbackEnabled: true };
}

console.log('\n── 9. A send that happened is never reported as not-sent ──');
{
  // The send is irreversible and billed; the update is the only evidence
  // it occurred AND the once-stamp that stops it occurring again. It was
  // written with `.catch(() => {})`, so a rejected write left the desk
  // showing "No customer delivery attempted yet" about a quotation the
  // customer was already holding — and the operator's fix for that,
  // "Retry customer delivery", strips both stamps and re-sends BOTH
  // channels: a second quotation email with the PDF and a second
  // WhatsApp carrying the same document.
  reset();
  let failWrites = true;
  const brittle = {
    store,
    doc: () => ({ get: async () => ({ data: () => settings }) }),
    collection: (name) => ({
      doc: (id) => ({
        update: async (d) => {
          if (failWrites) throw new Error('firestore unavailable');
          updates.push({ id, d });
          store.set(`${name}/${id}`,
            { ...(store.get(`${name}/${id}`) || {}), ...d });
        },
        set: async (d, opts) => {
          const cur = (opts && opts.merge && store.get(`${name}/${id}`)) || {};
          store.set(`${name}/${id}`, { ...cur, ...d });
        },
        get: async () => {
          const d = store.get(`${name}/${id}`);
          return { exists: !!d, data: () => (d ? { ...d } : undefined) };
        },
      }),
    }),
  };
  const verdict = await notifyCustomer(
    brittle, fetch, 'r-brittle', { selectedQuoteId: '' }, REQUEST);
  check('the email still goes out', sent.length === 1, `${sent.length}`);
  check('the verdict does NOT say a clean "sent"', verdict !== 'sent',
    verdict);
  check('it says the record did not save',
    /did not save/i.test(String(verdict)), verdict);
  check('and it names the button that would double-send',
    /Retry customer delivery/i.test(String(verdict)), verdict);

  // And the ordinary path is unchanged.
  failWrites = false;
  reset();
  const ok = await notifyCustomer(
    brittle, fetch, 'r-ok', { selectedQuoteId: '' }, REQUEST);
  check('a recorded delivery still reports plain "sent"', ok === 'sent', ok);
}

server.close();
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
