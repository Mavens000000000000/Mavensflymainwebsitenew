/**
 * §25 — the quotation has a reference of its own, and revisions differ.
 *
 * The quotation used to be stamped with the REQUEST number and then
 * print it a second time two rows down: the same string twice on one
 * page. And two quotations for one request, a fortnight and a price
 * apart, were indistinguishable — "the one you sent me" had no answer.
 *
 * The hard part is not the number. It is that the document is rebuilt on
 * EVERY fetch (Twilio pulls the media, the customer opens it, then they
 * forward it), so a naive implementation becomes the statement PDF's
 * `MF-STM-<ms % 10000>`: a new number per print, meaning nothing.
 *
 *   npx firebase-tools emulators:exec --only firestore \
 *     --project mavensfly-rig \
 *     "node tool/rules/quotationnumber.test.mjs"
 */
import { createRequire } from 'node:module';
import { clearEmulator, projectFor } from './fresh.mjs';
import { pdfTextSquashed } from './pdf-text.mjs';

const require = createRequire(new URL('../../server/index.js', import.meta.url));
const admin = require('firebase-admin');
const { stampQuotation, pricedFingerprint, labelFor } =
  require('../functions/quotation-number.js');
const { buildQuotationPdf } = require('../functions/quote-pdf.js');
const { QUOTATION_REF_PATTERN } = require('../functions/doc-number.js');

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  console.error('run under: npx firebase-tools emulators:exec --only firestore');
  process.exit(1);
}
if (!admin.apps.length) {
  // Its OWN project, cleared before a single assertion runs — so this
// rig is as isolated inside a batch as it is when run alone. See
// fresh.mjs.
const PROJECT = projectFor(import.meta.url);
await clearEmulator(PROJECT);
admin.initializeApp({ projectId: PROJECT });
}
const db = admin.firestore();

let pass = 0, fail = 0;
const ok = (cond, name) => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}`); }
};

const id = `qtn-${Date.now()}`;
const ref = db.collection('hotelRequests').doc(id);
const BASE = {
  number: 'MF-REQ-20260821-0201', service: 'hotel', serviceKey: 'hotel',
  customerName: 'Ayesha Ali', city: 'Makkah', adults: 2,
  selectedQuoteId: 'quote-a',
};
await ref.set(BASE);

console.log('\n── 1. A number is allocated once, not per print ──');
{
  const first = await stampQuotation(db, id, BASE, 240000);
  ok(QUOTATION_REF_PATTERN.test(first.number),
    `the first render mints ${first.number}`);
  ok(first.revision === 1, 'at revision 1');
  ok(first.label === first.number,
    'and prints without an "R1" marker — a revision marker on a '
      + 'document nobody has revised is noise');

  // Twilio's fetch, the customer's open, the forward. Three renders of
  // ONE document.
  const stored = (await ref.get()).data();
  const again = await stampQuotation(db, id, stored, 240000);
  const third = await stampQuotation(db, id, (await ref.get()).data(), 240000);
  ok(again.number === first.number && third.number === first.number,
    'three fetches of the same offer carry the same number');
  ok(again.revision === 1 && third.revision === 1,
    'and the same revision');

  const before = (await ref.get()).data().quotationRenderedAt;
  await new Promise((r) => setTimeout(r, 30));
  await stampQuotation(db, id, (await ref.get()).data(), 240000);
  ok((await ref.get()).data().quotationRenderedAt === before,
    'an unchanged render writes NOTHING — the repeat fetches are pure '
      + 'reads');
}

console.log('\n── 2. A re-quote is a new revision, same number ──');
{
  const before = (await ref.get()).data();
  await ref.update({ sellingPkr: 265000 });
  const r2 = await stampQuotation(db, id, (await ref.get()).data(), 265000);
  ok(r2.number === before.quotationNumber,
    'a new price keeps the quotation number');
  ok(r2.revision === 2, 'and moves to revision 2');
  ok(r2.label.endsWith('R2'),
    `so the page says which one this is (${r2.label})`);

  // A different supplier at the same price is still a different offer.
  await ref.update({ selectedQuoteId: 'quote-b' });
  const r3 = await stampQuotation(db, id, (await ref.get()).data(), 265000);
  ok(r3.revision === 3, 'a different selected quote is a new revision too');

  ok(pricedFingerprint({ selectedQuoteId: 'q' }, 100) ===
     pricedFingerprint({ selectedQuoteId: 'q', internalNotes: 'typo fixed' },
       100),
    'but an edit that changes neither price nor supplier is the SAME '
      + 'offer — a corrected note does not re-number the customer\'s '
      + 'quotation');
  ok(labelFor('MF-QTN-20260821-0001', 1) === 'MF-QTN-20260821-0001' &&
     labelFor('MF-QTN-20260821-0001', 4) === 'MF-QTN-20260821-0001  R4',
    'and the label only carries R when there is something to say');
}

console.log('\n── 3. The page stops printing one number twice ──');
{
  const data = (await ref.get()).data();
  const stamp = await stampQuotation(db, id, data, 265000);

  const withNumber = pdfTextSquashed(await buildQuotationPdf(
    data, 265000, null, { quotationLabel: stamp.label }));
  const bare = pdfTextSquashed(await buildQuotationPdf(data, 265000, null));

  const count = (hay, needle) => hay.split(needle).length - 1;
  // THE §25 DEFECT was the request number in the header AND again two
  // rows down in "Prepared for". (Proven against origin/main separately
  // — a suite cannot load two versions of the builder; here the
  // invariant is that NEITHER path can print one reference twice.)
  ok(count(withNumber, 'MF-REQ-20260821-0201') === 1,
    'stamped — the request number prints once, as a cross-reference');
  ok(count(withNumber, stamp.number.replace(/\s/g, '')) === 1,
    'and the quotation number prints once, in the header');
  ok(count(bare, 'MF-REQ-20260821-0201') === 1,
    'unstamped — the request number is the header and nothing repeats it');
  ok(!bare.includes('RequestMF-REQ'),
    'with no orphan "Request" row when the header already IS the '
      + 'request number');
  ok(withNumber.includes(stamp.number.replace(/\s/g, '')),
    'and the header carries the quotation\'s own number instead');
  ok(withNumber.includes('R3') || withNumber.includes('R4'),
    'with the revision visible to a customer holding an older one');
}

console.log('\n── 4. A counter that cannot be reached costs no document ──');
{
  // This runs inside the PUBLIC route. A customer opening their
  // quotation from a WhatsApp thread must not get a 500 because a
  // counter was unreachable.
  const brokenDb = {
    collection: () => { throw new Error('firestore unavailable'); },
    runTransaction: () => Promise.reject(new Error('firestore unavailable')),
  };
  const warned = [];
  const s = await stampQuotation(brokenDb, id, { number: 'MF-REQ-1' }, 1000,
    { log: { warn: (m, f) => warned.push({ m, ...f }) } });
  ok(s.number === 'MF-REQ-1' && s.revision === 0,
    'it falls back to the request number, exactly as before this existed');
  ok(warned.length === 1 && warned[0].m.includes('quotation number'),
    'and says so in the log rather than silently');

  const pdf = await buildQuotationPdf({ number: 'MF-REQ-1', service: 'hotel',
    customerName: 'A' }, 1000, null, { quotationLabel: '' });
  ok(pdf.length > 2000 && pdf.subarray(0, 5).toString() === '%PDF-',
    'and the document still renders');
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
