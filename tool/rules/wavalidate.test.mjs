// Does a registered WhatsApp template actually deliver, and what do we
// do when it does not?
//
// The failure this guards against has no symptom. A Content SID that
// Meta has rejected sends exactly like an approved one: Twilio accepts
// the request, returns a message SID, our desk shows a green tick, and
// WhatsApp drops the message. The supplier is simply never told. Nothing
// in the system notices, which is why the verdict has to be asked for on
// a schedule and acted on at send time.
//
// Two properties matter more than the happy path:
//
//   1. `error` is not `rejected`. A slow minute at Twilio must never be
//      read as "this template is broken" — a guard that blocks on
//      network trouble takes the whole pipeline down.
//   2. No check at all never blocks. Every template registered before
//      validation existed carries no verdict, and those must keep
//      working exactly as they do today.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { validateTemplate, validateAllTemplates, templateBlocked,
  normaliseApproval } = require('../../functions/wa-validate.js');
const { pickTemplate } = require('../../functions/wa-templates.js');
import { memDb } from './mem-db.mjs';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const CFG = { sid: 'ACtest', token: 'tok', from: 'whatsapp:+1' };
const NOW = () => new Date('2026-08-16T00:00:00.000Z');

/** A fetch that answers the two Twilio URLs from a script. */
function fakeFetch({ content = null, approval = null,
  contentStatus = 200, approvalStatus = 200, throwOn = null } = {}) {
  return async (url) => {
    const isApproval = String(url).includes('/ApprovalRequests');
    if (throwOn && String(url).includes(throwOn)) {
      throw new Error('socket hang up');
    }
    const status = isApproval ? approvalStatus : contentStatus;
    const body = isApproval ? approval : content;
    return {
      ok: status >= 200 && status < 300,
      status,
      json: async () => body || {},
      text: async () => JSON.stringify(body || {}),
    };
  };
}

const CONTENT_OK = { sid: 'HX1', friendly_name: 'mf_need_booking',
  language: 'en' };

console.log('\nwa-validate — approval verdicts');

{
  const r = await validateTemplate(CFG, 'HX1', {
    fetchImpl: fakeFetch({ content: CONTENT_OK,
      approval: { whatsapp: { status: 'approved', category: 'UTILITY' } } }),
    now: NOW });
  check('approved template reports approved', r.status === 'approved', r.status);
  check('carries the friendly name back',
    r.friendlyName === 'mf_need_booking', r.friendlyName);
  check('carries the language back', r.language === 'en', r.language);
  check('no rejection reason on the happy path',
    r.rejectionReason === undefined, String(r.rejectionReason));
}

{
  const r = await validateTemplate(CFG, 'HX1', {
    fetchImpl: fakeFetch({ content: CONTENT_OK,
      approval: { whatsapp: { status: 'received' } } }),
    now: NOW });
  check("Twilio's 'received' normalises to pending",
    r.status === 'pending', r.status);
}

{
  // The one that has to survive verbatim: Meta's sentence is the only
  // actionable thing in a rejection, and it used to be sliced to 200
  // characters — which cut it off mid-clause, exactly where the reason
  // was.
  const reason = 'The template was rejected because the body contains ' +
    'content that violates the WhatsApp Business Messaging Policy, ' +
    'specifically promotional language in a template submitted under ' +
    'the UTILITY category. Resubmit under MARKETING or remove the ' +
    'promotional wording from the message body before trying again.';
  const r = await validateTemplate(CFG, 'HX1', {
    fetchImpl: fakeFetch({ content: CONTENT_OK,
      approval: { whatsapp: { status: 'rejected',
        rejection_reason: reason } } }),
    now: NOW });
  check('rejected template reports rejected', r.status === 'rejected',
    r.status);
  check('rejection reason is kept VERBATIM, not truncated',
    r.rejectionReason === reason,
    `${(r.rejectionReason || '').length} chars of ${reason.length}`);
}

{
  const r = await validateTemplate(CFG, 'HXgone', {
    fetchImpl: fakeFetch({ contentStatus: 404 }), now: NOW });
  check('a SID not on the account reports missing',
    r.status === 'missing', r.status);
}

{
  // A Content SID that was never submitted to Meta has no approval
  // record at all. That is not "pending" — nothing is in a queue, and
  // waiting will never change it.
  const r = await validateTemplate(CFG, 'HX1', {
    fetchImpl: fakeFetch({ content: CONTENT_OK, approval: {} }), now: NOW });
  check('never-submitted reports rejected, not pending',
    r.status === 'rejected', r.status);
  check('and says it was never submitted',
    /never submitted/.test(r.rejectionReason || ''), r.rejectionReason);
}

console.log('\nwa-validate — a bad minute is not bad news');

{
  const r = await validateTemplate(CFG, 'HX1', {
    fetchImpl: fakeFetch({ throwOn: 'Content' }), now: NOW });
  check('a network failure reports error, NEVER rejected',
    r.status === 'error', r.status);
}

{
  const r = await validateTemplate(CFG, 'HX1', {
    fetchImpl: fakeFetch({ contentStatus: 500 }), now: NOW });
  check('a Twilio 500 reports error, NEVER missing',
    r.status === 'error', r.status);
}

{
  const r = await validateTemplate({ sid: '', token: '' }, 'HX1',
    { fetchImpl: fakeFetch({}), now: NOW });
  check('unconfigured Twilio reports error, not a verdict',
    r.status === 'error', r.status);
}

console.log('\nwa-validate — the send-time guard');

check('no check at all never blocks a send',
  templateBlocked({ sid: 'HX1' }) === null);
check('an approved check never blocks',
  templateBlocked({ sid: 'HX1', check: { status: 'approved' } }) === null);
check('a PENDING check does not block — Meta may approve before we send',
  templateBlocked({ sid: 'HX1', check: { status: 'pending' } }) === null);
check('an ERROR check does not block — we simply do not know',
  templateBlocked({ sid: 'HX1', check: { status: 'error' } }) === null);
check('a rejected check blocks',
  templateBlocked({ sid: 'HX1', check: { status: 'rejected' } })?.status ===
    'rejected');
check('a missing check blocks',
  templateBlocked({ sid: 'HX1', check: { status: 'missing' } })?.status ===
    'missing');

console.log('\nwa-validate — pickTemplate refuses rather than downgrades');

{
  const rejected = [{ id: 't1', name: 'Need booking', sid: 'HX1',
    service: '', event: 'needBooking', enabled: true,
    check: { status: 'rejected', rejectionReason: 'promotional wording' } }];
  const p = pickTemplate(rejected, 'flight', 'needBooking');
  check('a rejected template BLOCKS the send', p && p.blocked === true,
    JSON.stringify(p));
  check('and never yields a SID that would be sent anyway',
    p && p.sid === undefined);
  check("the block quotes Meta's reason",
    /promotional wording/.test((p && p.why) || ''), p && p.why);
  // This is the whole point. Falling back to free-form here would send a
  // business-initiated message Meta drops outside a 24h session, and the
  // desk would be told it went.
  check('free-form fallback is NOT offered for a covered event',
    p !== null);
}

{
  const pendingTpl = [{ id: 't1', name: 'Need booking', sid: 'HX1',
    service: '', event: 'needBooking', enabled: true,
    check: { status: 'pending' } }];
  const p = pickTemplate(pendingTpl, 'flight', 'needBooking');
  check('a pending template still sends — Twilio is the authority',
    p && p.sid === 'HX1', JSON.stringify(p));
}

{
  const unchecked = [{ id: 't1', name: 'Need booking', sid: 'HX1',
    service: '', event: 'needBooking', enabled: true }];
  check('a template registered before validation existed still sends',
    pickTemplate(unchecked, 'flight', 'needBooking')?.sid === 'HX1');
}

{
  const disabled = [{ id: 't1', name: 'Need booking', sid: 'HX1',
    service: '', event: 'needBooking', enabled: false }];
  const p = pickTemplate(disabled, 'flight', 'needBooking');
  check('disabled still blocks, as before', p && p.blocked === true);
  check('and says why', /disabled/.test((p && p.why) || ''), p && p.why);
}

check('an event with nothing registered still falls back to free-form',
  pickTemplate([], 'flight', 'needBooking') === null);

console.log('\nwa-validate — validate-all stamps the collection');

{
  const db = memDb();
  await db.collection('vendorWaTemplates').doc('a').set({
    name: 'A', sid: 'HXa', event: 'needBooking', enabled: true });
  await db.collection('vendorWaTemplates').doc('b').set({
    name: 'B', sid: 'HXb', event: 'paymentReceived', enabled: true,
    check: { status: 'approved' } });

  let calls = 0;
  const f = async (url) => {
    calls++;
    const isApproval = String(url).includes('/ApprovalRequests');
    return { ok: true, status: 200,
      json: async () => isApproval
        ? { whatsapp: { status: 'approved' } } : CONTENT_OK,
      text: async () => '{}' };
  };
  const results = await validateAllTemplates(db, CFG,
    { fetchImpl: f, now: NOW });
  check('every registered template is checked', results.length === 2,
    String(results.length));
  check('both come back approved',
    results.every((r) => r.status === 'approved'));
  const a = (await db.collection('vendorWaTemplates').doc('a').get()).data();
  check('the verdict is stamped on the document',
    a.check && a.check.status === 'approved', JSON.stringify(a.check));
  check('the previous verdict is reported alongside the new one',
    results.find((r) => r.id === 'b').was === 'approved');
}

{
  // A daily cron that rewrites every document every day is a daily write
  // bill for no new information.
  const db = memDb();
  await db.collection('vendorWaTemplates').doc('a').set({
    name: 'A', sid: 'HXa', event: 'needBooking', enabled: true,
    check: { status: 'approved' } });
  let writes = 0;
  const ref = db.collection('vendorWaTemplates').doc('a');
  const realSet = ref.set.bind(ref);
  const col = db.collection('vendorWaTemplates');
  const snap = await col.get();
  for (const d of snap.docs) {
    const orig = d.ref.set.bind(d.ref);
    d.ref.set = (...a) => { writes++; return orig(...a); };
  }
  void realSet;
  await validateAllTemplates(db, CFG, {
    fetchImpl: async (url) => ({ ok: true, status: 200,
      json: async () => String(url).includes('/ApprovalRequests')
        ? { whatsapp: { status: 'approved' } } : CONTENT_OK,
      text: async () => '{}' }),
    now: NOW });
  check('an unchanged verdict writes nothing', writes === 0, String(writes));
}

console.log('\nwa-validate — vocabulary');
check("'approved' maps to approved",
  normaliseApproval('approved') === 'approved');
check("'REJECTED' is case-insensitive",
  normaliseApproval('REJECTED') === 'rejected');
check("'unsubmitted' is pending, not approved",
  normaliseApproval('unsubmitted') === 'pending');
check('an empty status is unknown, not approved',
  normaliseApproval('') === 'unknown');
check('a status nobody has seen before is pending, never approved',
  normaliseApproval('some_new_twilio_state') === 'pending');

console.log(`\nwa-validate: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
