// The quotation PDF key is minted in ONE place, and both paths use it.
//
// It used to be minted in exactly one place for the wrong reason: the
// WhatsApp cover note minted it, and the EMAIL path merely snapshotted
// whatever `hotelRequests.pdfKey` happened to hold. On a first approval
// that is "", because server/triggers.js defers the WhatsApp path while
// a quoteFallback timer exists — a timer notifyCustomer arms itself two
// lines later.
//
// So every emailed "View your quotation (PDF)" link carried an empty
// key, the /q/v handler failed its `&& r.pdfKey`, and the customer got
// the expired-link page for a quotation that exists. Worse:
// recordQuoteView had already stamped viewedAt, so fifteen minutes
// later the fallback saw a read quotation, logged "opened (viewed the
// PDF)" and cancelled the chase WhatsApp carrying the real document.
// Dead link, then silence.
//
// server.test.mjs covers the HTTP heal for links already in inboxes. It
// canNOT cover this half — it never runs the email trigger — which a
// negative control proved: reverting the root-cause fix left the whole
// server rig green. Hence this suite.
import { readFileSync } from 'node:fs';
import { ensurePdfKey } from '../../functions/quote-view.js';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

// ── A fake Firestore, so the behaviour is testable without a server ────

const fakeDb = (docs) => {
  const store = new Map(Object.entries(docs));
  const writes = [];
  return {
    writes,
    collection: (c) => ({
      doc: (id) => ({
        get: async () => ({
          exists: store.has(`${c}/${id}`),
          data: () => store.get(`${c}/${id}`),
        }),
        update: async (patch) => {
          // Firestore's update() REJECTS on a missing document. The
          // first draft of the fix used it against a request that may
          // not exist, and .catch(() => {}) swallowed the rejection —
          // so the key was handed out and never persisted. Modelled
          // faithfully, because that is the bug the fake has to be able
          // to reproduce.
          if (!store.has(`${c}/${id}`)) throw new Error('NOT_FOUND');
          writes.push([`${c}/${id}`, patch]);
          store.set(`${c}/${id}`, { ...store.get(`${c}/${id}`), ...patch });
        },
      }),
    }),
  };
};

// ── Mint once, reuse forever ───────────────────────────────────────────

{
  const db = fakeDb({ 'hotelRequests/r1': { number: 'MF-REQ-1' } });
  const first = await ensurePdfKey(db, 'r1', null);
  check('a request with no key gets one', /^[a-f0-9]{32}$/.test(first),
    first);
  check('and it is persisted onto the request, not just returned',
    db.writes.some(([p, v]) => p === 'hotelRequests/r1'
      && v.pdfKey === first));
  const second = await ensurePdfKey(db, 'r1', null);
  check('a second call returns the SAME key — the WhatsApp cover note '
    + 'and the emailed link must point at one document',
    second === first, `${first} vs ${second}`);
}

{
  const db = fakeDb({ 'hotelRequests/r2': { pdfKey: 'a'.repeat(32) } });
  check('an existing key on the request is reused untouched',
    (await ensurePdfKey(db, 'r2', null)) === 'a'.repeat(32));
  check('and nothing is rewritten', db.writes.length === 0);
}

{
  const db = fakeDb({ 'hotelRequests/r3': {} });
  check('a key already on the snapshot short-circuits the read',
    (await ensurePdfKey(db, 'r3', { pdfKey: 'b'.repeat(32) }))
      === 'b'.repeat(32));
  check('with no write', db.writes.length === 0);
}

// ── It refuses rather than inventing ───────────────────────────────────

{
  const db = fakeDb({});
  check('a request that does not exist yields NO key — minting one '
    + 'would move the dead end one hop along, because /quote-pdf '
    + 'authorises against the request\'s own pdfKey',
    (await ensurePdfKey(db, 'ghost', null)) === '');
  check('and writes nothing', db.writes.length === 0);
}
{
  const db = fakeDb({ 'hotelRequests/r4': {} });
  check('no requestId at all yields no key',
    (await ensurePdfKey(db, '', null)) === '');
}

// ── Neither caller may go back to snapshotting ─────────────────────────

const email = readFileSync(
  new URL('../../functions/customer-email.js', import.meta.url), 'utf8');

check('the EMAIL path mints through the shared helper',
  /ensurePdfKey\(db, requestId, after\)/.test(email));
check('and never writes a snapshotted key into quoteViews again — the '
  + 'exact regression',
  !/quoteViews[\s\S]{0,300}?pdfKey:\s*String\(after\.pdfKey/.test(email));
check('the WHATSAPP path mints through the same helper',
  /ensurePdfKey\(db, requestId, data\)/.test(email));
check('and no longer carries its own private crypto mint',
  !/randomBytes\(16\)/.test(email));

// ── The guard must not pass vacuously ──────────────────────────────────
check('customer-email.js still contains a quoteViews write for these '
  + 'assertions to be about',
  /collection\("quoteViews"\)/.test(email));
check('and still builds a quote-pdf media URL',
  /quote-pdf\//.test(email));

console.log(`\n  ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
