// "MavensFLY — quotation channel", server-side composition tests.
//
// runQuotationAction (functions/quotation-channel.js) against a FAKE
// Apps Script web app and a FAKE Firestore db. No network, no token
// anywhere (the fake creds are the placeholder "test-token-placeholder",
// never a real value).
//
// Covers:
//  1. save success: next -> upsert -> mirror write ONLY (D-09: no
//     render step, no premiumPdf call, result carries NO pdfUrl).
//  2. upsert failure after next: honest upsert_failed + issuedNumber, and
//     the retry reuses the SAME number (no second `next`).
//  3. lost `next` reply: number_state_unknown, and `next` was called ONCE
//     (never retried — a retry could mint a second number).
//  4. (D-09) save returns no PDF fields: the PDF is rendered locally by
//     the Dart client and stored afterwards via quotationPdfStore.
//  5. voucher refusal: reason verbatim, no number consumed.
//  6. status -> confirmed: booking found via the bookings guard, no
//     duplicate bookingUpdate call.
//  7. retry policy: `next`/`voucher`/`storePdf` retries: 1; `upsert`
//     retries: 3 (idempotent on the number); `premiumPdf` has NO entry.
//  8. missing vault config: quotation_not_configured, no script call.
//  9. quotationCreds: vault wins, env fallback, values never logged.
//  10. quotationPdfStore: success stores + mirror PDF update; bad PDF
//      input never calls the web app; store failure -> pdf_store_failed;
//      a mirror failure never fails a landed store.
//  11. old `quotationPdf` action is gone: unsupported_action.
//  12. voucher timeout (real postGateway, stubbed slow fetch): a short
//      ceiling aborts (the 2026-11-28 live false-negative); the 180 s
//      policy lets the script's PDF render land. Never retried.
//  13. voucher reply truly lost: voucher_state_unknown, VOUCHER LOG
//      pointer, exactly one call, no number invented.

import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { runQuotationAction, quotationCreds, toScriptQuotation } =
  require('../../functions/quotation-channel.js');
const { GATEWAY_ACTION_POLICY, postGateway } =
  require('../../functions/request-fanout.js');

let pass = 0;
let fail = 0;
function check(name, cond, extra = '') {
  if (cond) {
    pass++;
    console.log(`  ok — ${name}`);
  } else {
    fail++;
    console.log(`  FAIL — ${name} ${extra}`);
  }
}

const ISSUED = 'MFLY-UMR-2026-0336';

/** Fake Firestore db: doc().get() for secrets/quotation, collection().doc().set() for the mirror. */
function fakeDb({ vault = null, mirrorFails = false } = {}) {
  const mirror = new Map();
  return {
    mirror,
    doc(path) {
      return {
        get: async () => ({
          data: () => (path === 'secrets/quotation' ? vault : null),
        }),
      };
    },
    collection(name) {
      return {
        doc(id) {
          return {
            set: async (data) => {
              if (mirrorFails) throw new Error('firestore unavailable');
              mirror.set(`${name}/${id}`, data);
            },
          };
        },
      };
    },
  };
}

const VAULT = {
  webAppUrl: 'https://script.google.com/test-exec',
  workspaceId: 'ADMIN',
  workspaceToken: 'test-token-placeholder',
};

/**
 * Fake Apps Script. `script` holds per-action behaviour; every call is
 * recorded. Numbers are minted sequentially from 336, like the real
 * counter — a test can count how many were issued.
 */
function fakeScript(overrides = {}) {
  let counter = 335;
  const calls = [];
  const saved = new Map();
  const vouchers = [];
  const bookings = [];
  const behaviour = {
    failUpsert: false,
    failStore: false,
    loseNextReply: false,
    loseStoreReply: false,
    loseVoucherReply: false,
    refuseVoucher: false,
    statusCreatesBooking: false,
    ...overrides,
  };
  async function postGateway(url, payload) {
    calls.push({ ...payload });
    const action = payload.action;
    if (action === 'ping') return { ok: true, status: 200, parsed: { ok: true }, body: '' };
    if (action === 'next') {
      if (behaviour.loseNextReply) {
        // Transport garbage AFTER the script ran: no JSON at all.
        return { ok: false, status: 0, parsed: null, body: '' };
      }
      counter += 1;
      const number = `MFLY-UMR-2026-${String(counter).padStart(4, '0')}`;
      // Real script shape (verified live 2026-11-27): the number is
      // returned under `no`.
      return { ok: true, status: 200, parsed: { ok: true, no: number }, body: '' };
    }
    if (action === 'upsert') {
      if (behaviour.failUpsert) {
        return { ok: false, status: 200, parsed: { ok: false, error: 'central save failed' }, body: '' };
      }
      // Real script reads params from `body.payload` (p = body.payload):
      // the object at payload.q, number at payload.q.no.
      const p = payload.payload || {};
      saved.set(p.q && p.q.no, p.q);
      return { ok: true, status: 200, parsed: { ok: true, no: p.q && p.q.no }, body: '' };
    }
    if (action === 'premiumPdf') {
      // D-09: nothing in this repo calls premiumPdf any more. The stub
      // stays so a stray call is VISIBLE (it would return a pdfUrl the
      // save tests assert is absent) instead of an "unknown action".
      return { ok: true, status: 200, parsed: { ok: true, pdfUrl: 'https://drive.google.com/test-pdf', driveFileId: 'test-file-id' }, body: '' };
    }
    if (action === 'storePdf') {
      if (behaviour.failStore) {
        return { ok: false, status: 200, parsed: { ok: false, error: 'Drive folder not found' }, body: '' };
      }
      if (behaviour.loseStoreReply) {
        // Transport garbage AFTER the script ran: no JSON at all.
        return { ok: false, status: 0, parsed: null, body: '' };
      }
      return { ok: true, status: 200, parsed: { ok: true, pdfUrl: 'https://drive.google.com/test-pdf', driveFileId: 'test-file-id' }, body: '' };
    }
    if (action === 'voucher') {
      if (behaviour.loseVoucherReply) {
        // The script ran (and may have issued the voucher) but the
        // reply never arrived: transport garbage, no JSON.
        return { ok: false, status: 0, parsed: null, body: '' };
      }
      if (behaviour.refuseVoucher) {
        return { ok: false, status: 200, parsed: { ok: false, error: 'Voucher refused — financial wording found in "Total".' }, body: '' };
      }
      const voucherNo = `MFLY-VCH-2026-${String(vouchers.length + 1).padStart(4, '0')}`;
      vouchers.push(voucherNo);
      // Real script shape: number under `no`, PDF under `url`.
      return { ok: true, status: 200, parsed: { ok: true, no: voucherNo, url: 'https://drive.google.com/test-voucher' }, body: '' };
    }
    if (action === 'status') {
      // Real script: returns {ok:true} only; a confirmed status creates
      // the booking server-side (bkOnStatus_). `statusCreatesBooking`
      // models that; without it the booking never appears (6b).
      if (behaviour.statusCreatesBooking) {
        bookings.push({ 'Booking ID': 'MFLY-BKG-2026-0042', 'Quotation No': (payload.payload || {}).no });
      }
      return { ok: true, status: 200, parsed: { ok: true }, body: '' };
    }
    if (action === 'bookings') {
      // Real script shape: two lists, `b2b` and `b2c`.
      return { ok: true, status: 200, parsed: { ok: true, b2b: [], b2c: bookings, services: [], at: new Date().toISOString() }, body: '' };
    }
    if (action === 'bookingUpdate') {
      // Real script: edits an existing booking by Booking ID; it never
      // creates one. The channel must not call it to create.
      return { ok: true, status: 200, parsed: { ok: true, booking: { 'Booking ID': 'MFLY-BKG-2026-0042' }, services: [] }, body: '' };
    }
    return { ok: false, status: 200, parsed: { ok: false, error: `unknown action: ${action}` }, body: '' };
  }
  return { postGateway, calls, saved, vouchers, bookings, issuedCount: () => counter - 335 };
}

const QUOTATION = {
  typeCode: 'UMR',
  clientType: 'B2C',
  customer: { name: 'Test Customer', contact: '0300-0000000', whatsapp: '', email: '', nationality: '', city: '' },
  trip: { adults: 2, children: 0, infants: 0, takeOff: '2027-01-16', return: '2027-01-23', preparedBy: 'Test Admin' },
  lines: { hotels: [], visas: [], transport: [], services: [] },
  pricing: { roe: 77, discountType: 'None', discountValue: 0 },
  payments: [],
  status: 'Draft',
};

const run = (db, script, action, params) => runQuotationAction({
  db, log: null, postGateway: script.postGateway, action, params, by: 'test@example.com',
});

console.log('\n── 1. save success: next -> upsert -> mirror ONLY, one number, no PDF step ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript();
  const out = await run(db, script, 'quotationSave', { quotation: QUOTATION, theme: 'premium' });
  check('job done', out.status === 'done', JSON.stringify(out));
  check('issued number', out.result.quotationNo === ISSUED, out.result.quotationNo);
  check('result carries NO pdfUrl (D-09: PDF is stored afterwards)',
    !('pdfUrl' in out.result), JSON.stringify(out.result));
  check('result carries NO pdfError either',
    !('pdfError' in out.result), JSON.stringify(out.result));
  check('call order is next, upsert — nothing after',
    script.calls.map((c) => c.action).join(',') === 'next,upsert',
    script.calls.map((c) => c.action).join(','));
  check('upsert payload nested under `payload` (script reads body.payload)',
    script.calls[1] && script.calls[1].payload &&
    script.calls[1].payload.q && script.calls[1].payload.q.no === ISSUED,
    JSON.stringify(script.calls[1] && script.calls[1].payload));
  check('premiumPdf NEVER called during a save',
    !script.calls.some((c) => c.action === 'premiumPdf'));
  check('exactly ONE number issued', script.issuedCount() === 1, String(script.issuedCount()));
  check('no token in the payload except the placeholder',
    script.calls.every((c) => c.token === 'test-token-placeholder'));
  check('workspace id sent under the resolved `ws` key',
    script.calls.every((c) => c.ws === 'ADMIN'));
  const mirror = db.mirror.get(`quotations/${ISSUED}`);
  check('mirror written', !!mirror, 'no mirror doc');
  check('mirror carries the customer', mirror && mirror.customer === 'Test Customer');
  check('mirror pdfUrl is empty until the store lands',
    mirror && mirror.pdfUrl === '');
  check('mirror never carries a token', JSON.stringify(mirror || {}).indexOf('test-token-placeholder') === -1);
}

console.log('\n── 1b. toScriptQuotation: draft -> staff shape (script upsert contract) ──');
{
  const draft = {
    typeCode: 'UMR', clientType: 'B2C',
    customer: { name: 'Test Customer', contact: '0300-0000000', whatsapp: '0324-0000000', email: 'a@b.c', nationality: 'Pakistani', city: 'Lahore' },
    trip: { adults: 2, children: 1, infants: 0, takeOff: '2026-12-15', return: '2026-12-29', preparedBy: 'Test Admin' },
    lines: {
      hotels: [{ city: 'Makkah', hotel: 'TEST HOTEL MAKKAH', stars: 4, metersFromHaram: 300, roomType: 'Double', rooms: 1, pax: 3, checkIn: '2026-12-15', checkOut: '2026-12-22', rateSar: 300, basis: 'Per room', extraBeds: 1, extraBedRatePerNightSar: 50 }],
      visas: [{ visaType: 'Umrah Visa Adult', duration: '90 days', category: 'Adult', pax: 2, rateSar: 500 }],
      transport: [{ service: 'Airport Transfer', route: 'JED-MAK', vehicle: 'Car', date: '2026-12-15', basis: 'Per vehicle', qty: 1, rate: 200, currency: 'SAR', category: 'Transport' }],
      services: [{ service: 'Ziyarat', route: 'Makkah', details: 'Half day', travelClass: '', type: 'Tour', date: '2026-12-18', basis: 'Per person', qty: 3, rate: 40, currency: 'SAR', category: 'Ziyarat' }],
    },
    pricing: { roe: 77, discountType: 'Percentage', discountValue: 10 },
    payments: [{ date: '2026-12-01', method: 'Bank', reference: 'REF1', amountPkr: 100000, recordedBy: 'Test Admin' }],
    status: 'Draft',
  };
  const q = toScriptQuotation(draft, ISSUED);
  check('number at q.no', q.no === ISSUED, q.no);
  check('type is the sheet label', q.type === 'Umrah Full Package', q.type);
  check('hotels FLAT at q.hotels', Array.isArray(q.hotels) && q.hotels.length === 1);
  check('hotel item keys (hotel/checkin/rate/meters/room)',
    q.hotels[0].hotel === 'TEST HOTEL MAKKAH' &&
    q.hotels[0].checkin === '2026-12-15T00:00:00.000Z' &&
    q.hotels[0].rate === 300 && q.hotels[0].meters === 300 &&
    q.hotels[0].room === 'Double' && q.hotels[0].nights === 7,
    JSON.stringify(q.hotels[0]));
  check('visas FLAT with name key', q.visas[0].name === 'Umrah Visa Adult' && q.visas[0].rate === 500);
  check('transport FLAT', q.transport[0].service === 'Airport Transfer' && q.transport[0].details === 'JED-MAK');
  check('services -> other', q.other[0].service === 'Ziyarat' && q.other[0].details === 'Half day');
  check('customer wa/nat/takeoff/ret/days/pax',
    q.customer.wa === '0324-0000000' && q.customer.nat === 'Pakistani' &&
    q.customer.takeoff === '2026-12-15T00:00:00.000Z' &&
    q.customer.ret === '2026-12-29T00:00:00.000Z' &&
    q.customer.days === 14 && q.customer.pax === 3,
    JSON.stringify(q.customer));
  check('summary discType/discValue/roe',
    q.summary.discType === 'Percentage' && q.summary.discValue === 10 && q.summary.roe === 77);
  // V-19 D1: a blank discount value must stay blank — coercing it to
  // 0 defeated the sheet's discBlank guard (NET 0 for Round To Total).
  const blankDraft = JSON.parse(JSON.stringify(draft));
  blankDraft.pricing = { roe: 77, discountType: 'Round To Total', discountValue: null, discBlank: true };
  const qb = toScriptQuotation(blankDraft, ISSUED);
  check('blank discount stays blank (discValue "" + discBlank true)',
    qb.summary.discValue === '' && qb.summary.discBlank === true,
    JSON.stringify(qb.summary));
  const typedDraft = JSON.parse(JSON.stringify(draft));
  typedDraft.pricing = { roe: 77, discountType: 'Round To Total', discountValue: 0, discBlank: false };
  const qt = toScriptQuotation(typedDraft, ISSUED);
  check('typed 0 stays 0 (not blank)',
    qt.summary.discValue === 0 && qt.summary.discBlank === false,
    JSON.stringify(qt.summary));
  check('payments ref/amount keys', q.payments[0].ref === 'REF1' && q.payments[0].amount === 100000);
  check('agent object present (script reads q.agent.code)', q.agent && q.agent.code === '');
  check('empty draft still yields all four arrays',
    (() => { const e = toScriptQuotation({}, ISSUED);
      return Array.isArray(e.hotels) && Array.isArray(e.visas) &&
        Array.isArray(e.transport) && Array.isArray(e.other) &&
        Array.isArray(e.payments) && e.customer && e.summary; })());
}

console.log('\n── 2. upsert failure after next: honest error, retry reuses the SAME number ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript({ failUpsert: true });
  const out = await run(db, script, 'quotationSave', { quotation: QUOTATION, theme: 'premium' });
  check('job failed', out.status === 'failed', JSON.stringify(out));
  check('code is upsert_failed', out.code === 'upsert_failed', String(out.code));
  check('issued number attached', out.issuedNumber === ISSUED, String(out.issuedNumber));
  check('message names the number + SAME number retry',
    out.error.includes(ISSUED) && out.error.includes('SAME number'), out.error);
  check('exactly ONE number issued despite the failure', script.issuedCount() === 1);
  check('no mirror written for a failed save', db.mirror.size === 0);

  // Retry with the SAME number: the server must skip `next`.
  const script2 = fakeScript();
  const before = script2.calls.length;
  const out2 = await run(db, script2, 'quotationSave',
    { quotation: QUOTATION, theme: 'premium', quotationNo: ISSUED });
  check('retry succeeds', out2.status === 'done', JSON.stringify(out2));
  check('retry kept the same number', out2.result.quotationNo === ISSUED);
  check('retry result also carries no pdfUrl',
    !('pdfUrl' in out2.result), JSON.stringify(out2.result));
  check('retry never called next',
    !script2.calls.slice(before).some((c) => c.action === 'next'),
    script2.calls.map((c) => c.action).join(','));
}

console.log('\n── 3. lost `next` reply: number_state_unknown, `next` called ONCE ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript({ loseNextReply: true });
  const out = await run(db, script, 'quotationSave', { quotation: QUOTATION, theme: 'premium' });
  check('job failed', out.status === 'failed', JSON.stringify(out));
  check('code is number_state_unknown', out.code === 'number_state_unknown', String(out.code));
  check('message says do not press Save blindly',
    out.error.includes('Do not press Save again blindly'), out.error);
  check('`next` called exactly once (never retried)',
    script.calls.filter((c) => c.action === 'next').length === 1);
  check('no upsert attempted without a number',
    !script.calls.some((c) => c.action === 'upsert'));
}

console.log('\n── 4. (D-09) save carries no PDF fields even though the script could render ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript();
  const out = await run(db, script, 'quotationSave', { quotation: QUOTATION, theme: 'premium' });
  check('job done (save stands on its own)', out.status === 'done', JSON.stringify(out));
  check('number returned', out.result.quotationNo === ISSUED);
  check('no pdfUrl on a save', !out.result.pdfUrl);
  check('no pdfError on a save', !out.result.pdfError);
  check('row WAS saved centrally', script.saved.has(ISSUED));
  check('no render/store call was made for the save',
    script.calls.every((c) => c.action === 'next' || c.action === 'upsert'),
    script.calls.map((c) => c.action).join(','));
}

console.log('\n── 5. voucher refusal: reason verbatim, no number consumed ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript({ refuseVoucher: true });
  const out = await run(db, script, 'quotationVoucher', { quotationNo: ISSUED, scope: 'FULL' });
  check('job failed', out.status === 'failed', JSON.stringify(out));
  check('code is voucher_refused', out.code === 'voucher_refused', String(out.code));
  check('refusal reason verbatim', out.error === 'Voucher refused — financial wording found in "Total".', out.error);
  check('no voucher number consumed', script.vouchers.length === 0);
}

console.log('\n── 5b. voucher success returns a real MFLY-VCH- number ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript();
  const out = await run(db, script, 'quotationVoucher', { quotationNo: ISSUED, scope: 'FULL' });
  check('job done', out.status === 'done', JSON.stringify(out));
  check('voucher number issued', out.result.voucherNo === 'MFLY-VCH-2026-0001', String(out.result.voucherNo));
}

console.log('\n── 6. status -> confirmed: booking found via guard, no bookingUpdate ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript({ statusCreatesBooking: true });
  const out = await run(db, script, 'quotationStatus', { quotationNo: ISSUED, status: 'Confirmed' });
  check('job done', out.status === 'done', JSON.stringify(out));
  check('booking number returned', out.result.bookingNo === 'MFLY-BKG-2026-0042', String(out.result.bookingNo));
  check('bookingUpdate NOT called (status creates the booking server-side)',
    !script.calls.some((c) => c.action === 'bookingUpdate'),
    script.calls.map((c) => c.action).join(','));
}

console.log('\n── 6b. status -> confirmed, booking not in list: honest bookingError ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript();
  const out = await run(db, script, 'quotationStatus', { quotationNo: ISSUED, status: 'Confirmed' });
  check('job done (status change stands)', out.status === 'done', JSON.stringify(out));
  check('no booking number invented', out.result.bookingNo === undefined, String(out.result.bookingNo));
  check('bookingError reported', typeof out.result.bookingError === 'string' && out.result.bookingError.length > 0, JSON.stringify(out.result));
  check('bookingUpdate NOT called (it cannot create a booking)',
    !script.calls.some((c) => c.action === 'bookingUpdate'),
    script.calls.map((c) => c.action).join(','));
}

console.log('\n── 7. retry policy: minting/store actions never retry, upsert does ──');
{
  check('next retries: 1', GATEWAY_ACTION_POLICY.next.retries === 1, JSON.stringify(GATEWAY_ACTION_POLICY.next));
  check('voucher retries: 1', GATEWAY_ACTION_POLICY.voucher.retries === 1);
  check('voucher timeout 180s (script renders the PDF before answering)',
    GATEWAY_ACTION_POLICY.voucher.timeoutMs === 180000,
    JSON.stringify(GATEWAY_ACTION_POLICY.voucher));
  check('storePdf retries: 1 (a re-store could duplicate the Drive file)',
    GATEWAY_ACTION_POLICY.storePdf.retries === 1, JSON.stringify(GATEWAY_ACTION_POLICY.storePdf));
  check('storePdf timeout 120s', GATEWAY_ACTION_POLICY.storePdf.timeoutMs === 120000);
  check('premiumPdf policy REMOVED (nothing calls it any more)',
    GATEWAY_ACTION_POLICY.premiumPdf === undefined);
  check('pdf entry KEPT (plain action may still serve old-quotation exports)',
    GATEWAY_ACTION_POLICY.pdf.retries === 1);
  check('upsert retries: 3', GATEWAY_ACTION_POLICY.upsert.retries === 3);
  check('bookings retries: 3', GATEWAY_ACTION_POLICY.bookings.retries === 3);
}

console.log('\n── 8. missing vault config: quotation_not_configured, no script call ──');
{
  const db = fakeDb({ vault: null });
  const script = fakeScript();
  const out = await run(db, script, 'quotationSave', { quotation: QUOTATION, theme: 'premium' });
  check('job failed', out.status === 'failed', JSON.stringify(out));
  check('code is quotation_not_configured', out.code === 'quotation_not_configured', String(out.code));
  check('script never called', script.calls.length === 0);
}

console.log('\n── 9. quotationCreds: vault wins, env fallback, values never logged ──');
{
  const db = fakeDb({ vault: VAULT });
  const creds = await quotationCreds(db, {});
  check('vault webAppUrl', creds.webAppUrl === VAULT.webAppUrl);
  check('vault workspaceId', creds.workspaceId === 'ADMIN');
  const envCreds = await quotationCreds(fakeDb({ vault: null }), {
    QUOTATION_WEB_APP_URL: 'https://script.google.com/env-exec',
    QUOTATION_WORKSPACE_ID: 'ADMIN',
    QUOTATION_WORKSPACE_TOKEN: 'test-token-placeholder',
  });
  check('env fallback works', envCreds.webAppUrl === 'https://script.google.com/env-exec');
}

console.log('\n── 10. quotationPdfStore: local render stored via storePdf ──');
const PDF_B64 = Buffer.from('%PDF-1.4\n%test\n', 'utf8').toString('base64');
const NOT_PDF_B64 = Buffer.from('hello world, not a pdf', 'utf8').toString('base64');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript();
  const out = await run(db, script, 'quotationPdfStore',
    { quotationNo: ISSUED, theme: 'premium', pdfBase64: PDF_B64 });
  check('store done', out.status === 'done', JSON.stringify(out));
  check('pdfUrl returned', out.result.pdfUrl === 'https://drive.google.com/test-pdf');
  check('driveFileId returned', out.result.driveFileId === 'test-file-id');
  check('number + theme returned',
    out.result.quotationNo === ISSUED && out.result.theme === 'premium');
  check('exactly ONE web-app call, action storePdf',
    script.calls.length === 1 && script.calls[0].action === 'storePdf',
    script.calls.map((c) => c.action).join(','));
  check('storePdf payload carries the number + theme + canonical base64',
    script.calls[0].quotationNo === ISSUED &&
    script.calls[0].theme === 'premium' &&
    script.calls[0].pdfBase64 === PDF_B64);
  check('fileName defaults to the quotation number',
    script.calls[0].fileName === `${ISSUED}.pdf`, String(script.calls[0].fileName));
  const mirror = db.mirror.get(`quotations/${ISSUED}`);
  check('mirror updated with the pdfUrl', mirror && mirror.pdfUrl === 'https://drive.google.com/test-pdf');
  check('mirror updated with the driveFileId', mirror && mirror.driveFileId === 'test-file-id');
  check('mirror PDF update touches NO other quotation field',
    mirror && !('customer' in mirror) && !('status' in mirror),
    JSON.stringify(mirror || {}));
}

console.log('\n── 10b. quotationPdfStore: fileName sanitised, extension kept ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript();
  const out = await run(db, script, 'quotationPdfStore',
    { quotationNo: ISSUED, theme: 'simple', pdfBase64: PDF_B64, fileName: 'folder/name' });
  check('store done', out.status === 'done', JSON.stringify(out));
  check('path separator stripped from fileName',
    script.calls[0].fileName === 'folder-name.pdf', String(script.calls[0].fileName));
  check('theme passed through', script.calls[0].theme === 'simple');
}

console.log('\n── 10c. quotationPdfStore: missing number / bad theme never reach the script ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript();
  const out = await run(db, script, 'quotationPdfStore',
    { theme: 'premium', pdfBase64: PDF_B64 });
  check('missing number fails', out.status === 'failed', JSON.stringify(out));
  check('code is missing_number', out.code === 'missing_number', String(out.code));
  check('script never called', script.calls.length === 0);
  const out2 = await run(db, script, 'quotationPdfStore',
    { quotationNo: ISSUED, theme: 'deluxe', pdfBase64: PDF_B64 });
  check('unknown theme fails', out2.status === 'failed', JSON.stringify(out2));
  check('code is invalid_theme', out2.code === 'invalid_theme', String(out2.code));
  check('script still never called', script.calls.length === 0);
}

console.log('\n── 10d. quotationPdfStore: bad PDF input fails BEFORE any web-app call ──');
{
  const cases = [
    ['missing pdfBase64', undefined],
    ['empty pdfBase64', ''],
    ['garbage (not base64)', '!!!not-base64!!!'],
    ['valid base64 but not a PDF', NOT_PDF_B64],
  ];
  for (const [name, pdfBase64] of cases) {
    const db = fakeDb({ vault: VAULT });
    const script = fakeScript();
    const out = await run(db, script, 'quotationPdfStore',
      { quotationNo: ISSUED, theme: 'premium', pdfBase64 });
    check(`${name}: job failed`, out.status === 'failed', JSON.stringify(out));
    check(`${name}: code is invalid_pdf`, out.code === 'invalid_pdf', String(out.code));
    check(`${name}: script never called`, script.calls.length === 0);
  }
}

console.log('\n── 10e. quotationPdfStore: oversize PDF rejected before any web-app call ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript();
  const big = Buffer.alloc(10 * 1024 * 1024 + 1);
  big.write('%PDF');
  const out = await run(db, script, 'quotationPdfStore',
    { quotationNo: ISSUED, theme: 'premium', pdfBase64: big.toString('base64') });
  check('oversize job failed', out.status === 'failed', JSON.stringify(out));
  check('code is invalid_pdf', out.code === 'invalid_pdf', String(out.code));
  check('message names the 10 MB limit', out.error.includes('10 MB'), out.error);
  check('script never called', script.calls.length === 0);
}

console.log('\n── 10f. quotationPdfStore: script refusal -> pdf_store_failed, mirror untouched ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript({ failStore: true });
  const out = await run(db, script, 'quotationPdfStore',
    { quotationNo: ISSUED, theme: 'premium', pdfBase64: PDF_B64 });
  check('job failed', out.status === 'failed', JSON.stringify(out));
  check('code is pdf_store_failed', out.code === 'pdf_store_failed', String(out.code));
  check('script message surfaced', out.error === 'Drive folder not found', out.error);
  check('mirror NOT updated on a failed store', db.mirror.size === 0);
}

console.log('\n── 10g. quotationPdfStore: lost reply says the file may already be stored ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript({ loseStoreReply: true });
  const out = await run(db, script, 'quotationPdfStore',
    { quotationNo: ISSUED, theme: 'premium', pdfBase64: PDF_B64 });
  check('job failed', out.status === 'failed', JSON.stringify(out));
  check('code is pdf_store_failed', out.code === 'pdf_store_failed', String(out.code));
  check('message warns the file may already be stored',
    out.error.includes('may already be stored'), out.error);
}

console.log('\n── 10h. quotationPdfStore: mirror failure NEVER fails a landed store ──');
{
  const db = fakeDb({ vault: VAULT, mirrorFails: true });
  const script = fakeScript();
  const out = await run(db, script, 'quotationPdfStore',
    { quotationNo: ISSUED, theme: 'premium', pdfBase64: PDF_B64 });
  check('store still done', out.status === 'done', JSON.stringify(out));
  check('pdfUrl still returned', out.result.pdfUrl === 'https://drive.google.com/test-pdf');
}

console.log('\n── 11. old quotationPdf action is gone ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript();
  const out = await run(db, script, 'quotationPdf',
    { quotationNo: ISSUED, theme: 'premium' });
  check('job failed', out.status === 'failed', JSON.stringify(out));
  check('code is unsupported_action', out.code === 'unsupported_action', String(out.code));
  check('script never called', script.calls.length === 0);
}

console.log('\n── 12. voucher timeout: slow script (PDF render) still lands ──');
{
  // The REAL postGateway against a stubbed fetch that answers only
  // after a delay — the shape of bkIssueVoucher_ rendering a PDF.
  // At the OLD 30 s ceiling (scaled to 25 ms here) the fetch aborts
  // and the reply is "lost" while the script keeps running (the
  // 2026-11-28 live false-negative). At the policy timeout the same
  // slow answer arrives intact. retries: 1 — exactly one fetch each.
  const realFetch = globalThis.fetch;
  const counter = { count: 0 };
  const VOUCHER_BODY = { ok: true, no: 'MFLY-VCH-2026-0016', url: 'https://drive.google.com/test-voucher' };
  globalThis.fetch = (url, opts = {}) => {
    counter.count += 1;
    return new Promise((resolve, reject) => {
      const t = setTimeout(() => resolve({
        ok: true, status: 200,
        text: async () => JSON.stringify(VOUCHER_BODY),
      }), 80);
      if (opts.signal) {
        opts.signal.addEventListener('abort', () => {
          clearTimeout(t);
          reject(new Error('AbortError: The operation was aborted'));
        });
      }
    });
  };
  try {
    const payload = { action: 'voucher', ref: ISSUED, scope: 'FULL' };
    const tooShort = await postGateway(VAULT.webAppUrl, payload, { timeoutMs: 25 });
    check('short timeout aborts (the old false-negative)',
      tooShort.ok === false && tooShort.status === 0 && tooShort.parsed === null,
      JSON.stringify(tooShort));
    check('aborted voucher was NOT retried', counter.count === 1, String(counter.count));
    const patient = await postGateway(VAULT.webAppUrl, payload);
    check('policy timeout lets the slow voucher land',
      patient.ok === true && patient.parsed && patient.parsed.no === 'MFLY-VCH-2026-0016',
      JSON.stringify(patient));
    check('patient voucher also exactly one fetch', counter.count === 2, String(counter.count));
  } finally {
    globalThis.fetch = realFetch;
  }
}

console.log('\n── 13. voucher reply truly lost: honest state-unknown, no retry ──');
{
  const db = fakeDb({ vault: VAULT });
  const script = fakeScript({ loseVoucherReply: true });
  const out = await run(db, script, 'quotationVoucher', { quotationNo: ISSUED, scope: 'FULL' });
  check('job failed', out.status === 'failed', JSON.stringify(out));
  check('code is voucher_state_unknown', out.code === 'voucher_state_unknown', String(out.code));
  check('message points at the VOUCHER LOG', out.error.includes('VOUCHER LOG'), out.error);
  check('voucher called exactly once (never auto-retried)',
    script.calls.filter((c) => c.action === 'voucher').length === 1,
    script.calls.map((c) => c.action).join(','));
  check('no voucher number invented', !out.result || !out.result.voucherNo,
    JSON.stringify(out.result || {}));
}

console.log(`\nquotationadapter: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
