// §3 — what the vendor's sheet is told, and when.
//
// The rule this file exists to defend: SELECTED IS NOT WON. Marking a
// supplier "won" when the admin merely picked their price tells them to
// hold inventory — or start ticketing — against a booking the customer
// has not agreed to. Marking it only at selection leaves a real sale
// looking provisional. Two events, two words, and a test that fails
// loudly if they are ever collapsed.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { VENDOR_STATUS, STATUS_NOTE, announceSelection, announceWon } =
  require('../../functions/vendor-status.js');
const { announceNeedBooking } = require('../../functions/quote-outcome.js');
const { needBookingMessage, VENDOR_WA_EVENTS } =
  require('../../functions/wa-templates.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

// Records every status write the Gateway would have received.
let sent = [];
const deps = {
  gatewayUrl: 'https://script.example/exec',
  token: 'TOK',
  postGateway: async (_url, payload) => {
    sent.push(payload);
    return { ok: true, status: 200, parsed: { ok: true, updated: 1 } };
  },
};

const asked = [
  { vendor: 'v-win', name: 'Qasim Travel', sheetId: 'SHEET_WIN' },
  { vendor: 'v-lose', name: 'Other Supplier', sheetId: 'SHEET_LOSE' },
  { vendor: 'v-quiet', name: 'Never Replied', sheetId: 'SHEET_QUIET' },
];

console.log('\n── 1. Selection: one winner, everyone else told plainly ──');
{
  sent = [];
  const res = await announceSelection(deps, {
    fanoutVendors: asked, winnerVendorId: 'v-win',
    tab: 'Air Tickets', requestId: 'MF-REQ-1',
  });
  check('every supplier who was asked gets an answer', sent.length === 3);
  const byId = Object.fromEntries(sent.map((p) => [p.sheetId, p.status]));
  check('the chosen supplier reads SELECTED',
    byId.SHEET_WIN === VENDOR_STATUS.selected, byId.SHEET_WIN);
  check('the others read LOST',
    byId.SHEET_LOSE === VENDOR_STATUS.lost &&
    byId.SHEET_QUIET === VENDOR_STATUS.lost);

  // THE RULE.
  check('NOBODY is marked WON at selection time — the customer has not '
    + 'agreed to anything yet',
    !sent.some((p) => p.status === VENDOR_STATUS.won),
    sent.map((p) => p.status).join(' | '));

  check('a supplier who never replied is still told, not left hanging',
    byId.SHEET_QUIET === VENDOR_STATUS.lost);
  check('the losing note releases held space rather than blaming them',
    /release any space|no action needed/i.test(
      sent.find((p) => p.sheetId === 'SHEET_LOSE').note || ''));
  check('every write targets the right row and tab',
    sent.every((p) => p.requestId === 'MF-REQ-1' &&
      p.tab === 'Air Tickets' && p.action === 'setRequestStatus'));
  check('all three writes reported success', res.filter((r) => r.ok).length === 3);
}

console.log('\n── 2. Customer confirms: only then is it WON ──');
{
  sent = [];
  const r = await announceWon(deps, {
    vendor: { vendor: 'v-win', sheetId: 'SHEET_WIN' },
    tab: 'Air Tickets', requestId: 'MF-REQ-1',
  });
  check('the winner is marked WON', r.ok === true &&
    sent[0].status === VENDOR_STATUS.won);
  check('and ONLY the winner hears about it — the losers already had '
    + 'their answer', sent.length === 1 && sent[0].sheetId === 'SHEET_WIN');
  check('the note tells them to proceed',
    /CONFIRMED/i.test(sent[0].note || ''));
}

console.log('\n── 3. Failures are contained, never thrown ──');
{
  sent = [];
  let calls = 0;
  const flaky = {
    ...deps,
    postGateway: async (_u, p) => {
      calls += 1;
      if (p.sheetId === 'SHEET_LOSE') throw new Error('sheet unreachable');
      sent.push(p);
      return { ok: true, status: 200, parsed: { ok: true, updated: 1 } };
    },
  };
  const res = await announceSelection(flaky, {
    fanoutVendors: asked, winnerVendorId: 'v-win',
    tab: 'Air Tickets', requestId: 'MF-REQ-2',
  });
  check('one unreachable sheet does not stop the others being told',
    calls === 3 && sent.length === 2);
  check('and the failure is reported, not swallowed',
    res.some((r) => r.ok === false && /unreachable/.test(r.error || '')));

  // A vendor with no sheet at all is skipped, not crashed on.
  sent = [];
  const res2 = await announceSelection(deps, {
    fanoutVendors: [{ vendor: 'v-nosheet', sheetId: '' }],
    winnerVendorId: 'v-nosheet', tab: 'Air Tickets', requestId: 'MF-REQ-3',
  });
  check('a vendor with no sheet is skipped with a reason',
    sent.length === 0 && res2[0].skipped === 'no sheet');
}

console.log('\n── 4. An unconfigured gateway cannot pretend to succeed ──');
{
  sent = [];
  const res = await announceSelection(
    { gatewayUrl: '', token: '', postGateway: deps.postGateway },
    { fanoutVendors: asked, winnerVendorId: 'v-win',
      tab: 'Air Tickets', requestId: 'MF-REQ-4' });
  check('nothing is posted and every result says why',
    sent.length === 0 &&
    res.every((r) => r.ok === false && /not configured/.test(r.error)));
}

console.log('\n── 5. The vocabulary is one list, shared ──');
{
  check('selected and won are DIFFERENT strings',
    VENDOR_STATUS.selected !== VENDOR_STATUS.won);
  check('"won" says confirmed, so a vendor cannot misread it as a pick',
    /confirm/i.test(VENDOR_STATUS.won));
  check('no status leaks a customer-identifying word',
    !Object.values(VENDOR_STATUS).some((v) => /customer name|phone|email/i
      .test(v)));
}

// ── §5 — NEED BOOKING ──────────────────────────────────────────────────
//
// The client accepted the price but wants the seat or the room HELD
// before paying. Four things have to happen together, and the operator
// has to be told the truth about each of them.

/** A db just real enough for announceNeedBooking. */
function bookingDb({ vendors = {}, templates = [], gateway = true } = {}) {
  const written = { updates: [] };
  return {
    written,
    doc: (path) => ({
      get: async () => ({
        data: () => (path === 'settings/integrations'
          ? (gateway
            ? { gatewayUrl: 'https://script.example/exec', sheetToken: 'TOK' }
            : {})
          : {}),
      }),
    }),
    collection: (name) => ({
      get: async () => ({
        docs: name === 'vendorWaTemplates'
          ? templates.map((t) => ({ id: t.id, data: () => t })) : [],
      }),
      doc: (id) => ({
        get: async () => ({
          exists: name === 'vendors' && !!vendors[id],
          data: () => (name === 'vendors' ? vendors[id] : undefined),
        }),
        update: async (d) => { written.updates.push({ name, id, d }); },
        set: async () => {},
      }),
    }),
  };
}

const REQUEST = {
  requestRef: 'MF-REQ-20260814-0007',
  service: 'Air Ticket',
  city: 'Jeddah',
  customerName: 'Ahmed Raza',
  phone: '+923001234567',
  email: 'ahmed@example.com',
  fanout: { serviceKey: 'flight', vendors: [{ vendor: 'v-win' }] },
  vendorOutcome: { selectedVendor: 'v-win' },
};

console.log('\n── 6. Need booking reaches the chosen vendor, both ways ──');
{
  const db = bookingDb({
    vendors: { 'v-win': { name: 'Qasim Travel', sheetId: 'SHEET_WIN',
      phone: '03211234567' } },
  });
  const waSent = [];
  const r = await announceNeedBooking(db, 'req1', REQUEST, {
    sendWhatsApp: async (_s, _t, _f, to, body, opts = {}) => {
      waSent.push({ to, body, opts });
      return { ok: true, to };
    },
    twilioConfig: async () => ({ sid: 's', token: 't', from: 'whatsapp:+1' }),
    // The gateway poster is reached through the module's own postGateway,
    // so this run exercises the real path up to the HTTP call; the sheet
    // leg is asserted separately below against a stubbed poster.
  });
  check('the vendor is WhatsApped', waSent.length === 1);
  check('on their own number, normalised',
    waSent[0] && waSent[0].to === '+923211234567', waSent[0]?.to);
  check('the message names the request',
    /MF-REQ-20260814-0007/.test(waSent[0]?.body || ''));
  check('it asks for a booking REFERENCE back, not just "please book"',
    /booking reference|PNR/i.test(waSent[0]?.body || ''));
  check('it forbids issuing before payment',
    /do not issue|not issue/i.test(waSent[0]?.body || ''));

  // THE PII RULE. A supplier asked to hold a seat needs the seat, not
  // the passenger.
  const body = waSent[0]?.body || '';
  check('the vendor is told WHAT to book without being told WHO for',
    !/Ahmed Raza/.test(body) && !/923001234567/.test(body) &&
    !/ahmed@example\.com/.test(body), body.slice(0, 200));

  check('the attempt is recorded on the request, both legs',
    db.written.updates.some((u) => u.d.needBooking &&
      u.d.needBooking.sheet && u.d.needBooking.whatsapp));
  check('and the record names the vendor for the audit trail',
    db.written.updates.some((u) =>
      (u.d.needBooking || {}).vendor === 'v-win'));
  check('the sheet leg is reported separately from the phone leg — they '
    + 'fail independently and "sent" must not cover both',
    !!r.sheet && !!r.whatsapp && r.sheet !== r.whatsapp);
}

console.log('\n── 7. It refuses the states where it would do harm ──');
{
  // No selection yet: asking a supplier to hold inventory against a
  // quotation nobody picked is exactly the loss §3 exists to prevent.
  const db = bookingDb({ vendors: {} });
  const r = await announceNeedBooking(db, 'req2',
    { ...REQUEST, vendorOutcome: {} }, {});
  check('no approved quotation → refused, with a reason the operator can act on',
    r.ok === false && /approve a quotation first/.test(r.skipped || ''));
  check('and nothing was written to the request',
    db.written.updates.length === 0);

  const db2 = bookingDb({
    vendors: { 'v-win': { name: 'Qasim', sheetId: 'S', phone: '03211234567' } },
  });
  const r2 = await announceNeedBooking(db2, 'req3',
    { ...REQUEST, fanout: { serviceKey: 'nonsense' } }, {});
  check('an unroutable service is refused rather than guessed at',
    r2.ok === false && /service tab/.test(r2.skipped || ''));
}

console.log('\n── 8. A silent WhatsApp is reported, never assumed ──');
{
  const db = bookingDb({
    vendors: { 'v-win': { name: 'Qasim', sheetId: 'S', phone: '' } },
  });
  const r = await announceNeedBooking(db, 'req4', REQUEST, {
    sendWhatsApp: async () => ({ ok: true }),
    twilioConfig: async () => ({ sid: 's', token: 't', from: 'f' }),
  });
  check('a vendor with no usable number is named as unreached',
    r.whatsapp.ok !== true && /phone/i.test(r.whatsapp.skipped || ''));

  const db2 = bookingDb({
    vendors: { 'v-win': { name: 'Qasim', sheetId: 'S',
      phone: '03211234567', notifyWhatsApp: false } },
  });
  const r2 = await announceNeedBooking(db2, 'req5', REQUEST, {
    sendWhatsApp: async () => { throw new Error('must not send'); },
    twilioConfig: async () => ({ sid: 's', token: 't', from: 'f' }),
  });
  check('a vendor who opted out of WhatsApp is not messaged anyway',
    r2.whatsapp.ok !== true && /opted out/.test(r2.whatsapp.skipped || ''));

  // A registered-but-disabled template must BLOCK, not silently fall
  // back to freeform — Meta drops business-initiated freeform outside
  // the 24h window and the operator would be told "sent".
  const db3 = bookingDb({
    vendors: { 'v-win': { name: 'Qasim', sheetId: 'S',
      phone: '03211234567' } },
    templates: [{ id: 't1', name: 'Booking ask', sid: 'HX123',
      event: 'needBooking', service: 'flight', enabled: false }],
  });
  const r3 = await announceNeedBooking(db3, 'req6', REQUEST, {
    sendWhatsApp: async () => { throw new Error('must not send'); },
    twilioConfig: async () => ({ sid: 's', token: 't', from: 'f' }),
  });
  check('a disabled template blocks the send with a named error',
    r3.whatsapp.ok !== true &&
    /template_not_usable/.test(r3.whatsapp.error || ''), r3.whatsapp.error);
}

console.log('\n── 9. The vocabulary carries the new step ──');
{
  check('NEED BOOKING is its own status, not a synonym for WON',
    VENDOR_STATUS.needBooking !== VENDOR_STATUS.won &&
    /booking/i.test(VENDOR_STATUS.needBooking));
  check('admins can register a WhatsApp template for it',
    VENDOR_WA_EVENTS.includes('needBooking'));
  const msg = needBookingMessage('MF-REQ-1', 'Air Ticket',
    'Route: LHE → JED', 'MavensFly', 'hold until Friday');
  check('an operator instruction reaches the vendor verbatim',
    msg.includes('hold until Friday'));
  check('the message fits one WhatsApp', msg.length <= 1500);
}

console.log('\n── 10. The lifecycle reads as one sequence, not a pile ──');
{
  // §9/§10. Every state a vendor can be told, and the two that must
  // never be confused with each other.
  check('holding is not paying is not issued',
    new Set([VENDOR_STATUS.needBooking, VENDOR_STATUS.paymentReceived,
      VENDOR_STATUS.issued, VENDOR_STATUS.bookingReceived]).size === 4);
  check('"please issue" says the money arrived, so nobody issues on hope',
    /payment received/i.test(VENDOR_STATUS.paymentReceived) &&
    /issue/i.test(VENDOR_STATUS.paymentReceived));
  check('BOOKING RECEIVED tells them to hold, NOT to issue',
    /do not issue/i.test(STATUS_NOTE[VENDOR_STATUS.bookingReceived]));
  check('and the payment note says where the issued document goes — a '
    + 'ticket sent to a phone is a ticket nobody can find later',
    /booking columns/i.test(STATUS_NOTE[VENDOR_STATUS.paymentReceived]));
  check('ISSUED closes the row, asking for nothing further',
    /nothing further/i.test(STATUS_NOTE[VENDOR_STATUS.issued]));
  check('no status names a customer', !Object.values(VENDOR_STATUS)
    .some((v) => /customer name|passenger|phone|email/i.test(v)));

  // The sheet write that makes the second ask possible.
  sent = [];
  const { announcePaymentReceived, announceIssued } =
    require('../../functions/vendor-status.js');
  await announcePaymentReceived(deps, {
    vendor: { vendor: 'v-win', sheetId: 'SHEET_WIN' },
    tab: 'Air Tickets', requestId: 'MF-REQ-9',
  });
  check('paying hands the booking block back, or the issued ticket can '
    + 'never be collected', sent[0].clearBooking === true);
  sent = [];
  await announceIssued(deps, {
    vendor: { vendor: 'v-win', sheetId: 'SHEET_WIN' },
    tab: 'Air Tickets', requestId: 'MF-REQ-9',
  });
  check('issuing does NOT hand it back again — the row is finished',
    sent[0].status === VENDOR_STATUS.issued && !sent[0].clearBooking);
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
