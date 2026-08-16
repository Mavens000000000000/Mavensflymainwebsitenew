// Creating the vendor WhatsApp templates over Twilio's Content API.
//
// The two bodies now live in source rather than in somebody's memory of
// what they pasted into a console, which means they can be checked —
// and they NEED checking, because Meta rejects a template for reasons
// that are invisible when you read the text:
//
//   - a body may not start or end with a variable;
//   - two variables may not sit next to each other;
//   - a variable's VALUE may not contain a newline, a tab, or four-plus
//     consecutive spaces (that half is enforced at send time by
//     templateSafe, and is asserted in fanout.test.mjs).
//
// A rejection costs a round trip and arrives as a terse 400. These
// assertions cost nothing and name the rule.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { ensureVendorTemplates, createTemplate, bodyProblems, variablesIn,
  VENDOR_TEMPLATES, SAMPLE_VARIABLES } =
  require('../../functions/wa-content-api.js');
import { memDb } from './mem-db.mjs';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const CFG = { sid: 'ACtest', token: 'tok', from: 'whatsapp:+1' };

/** A Twilio that says yes, and records what it was asked. */
function fakeTwilio({ createOk = true, approveOk = true } = {}) {
  const calls = [];
  let n = 0;
  const impl = async (url, opts) => {
    calls.push({ url, body: JSON.parse(opts.body), headers: opts.headers });
    if (url.includes('/ApprovalRequests/')) {
      return approveOk
        ? { ok: true, status: 201, text: async () =>
            JSON.stringify({ status: 'pending' }) }
        : { ok: false, status: 400, text: async () =>
            JSON.stringify({ message: 'category invalid' }) };
    }
    n += 1;
    return createOk
      ? { ok: true, status: 201, text: async () =>
          JSON.stringify({ sid: `HX0000000000000000000000000000000${n}` }) }
      : { ok: false, status: 400, text: async () =>
          JSON.stringify({ message: 'invalid body' }) };
  };
  return { impl, calls };
}

console.log('\n── 1. Meta body rules, checked before spending a call ──');
{
  check('a body that STARTS with a variable is refused',
    bodyProblems('{{1}} is your reference').length === 1);
  check('a body that ENDS with a variable is refused',
    bodyProblems('Your reference is {{1}}').length === 1);
  check('ADJACENT variables are refused',
    bodyProblems('Ref {{1}}{{2}} today').length === 1);
  check('an empty body is refused', bodyProblems('   ').length === 1);
  check('a good body passes',
    bodyProblems('Ref: {{1}} — please book. Thanks.').length === 0);
  // The rule the checker exists to enforce, on the real product.
  for (const t of VENDOR_TEMPLATES) {
    check(`the shipped ${t.event} body satisfies every Meta rule`,
      bodyProblems(t.body).length === 0,
      bodyProblems(t.body).join('; '));
  }
}

console.log('\n── 2. The variable contract is the documented one ──');
{
  for (const t of VENDOR_TEMPLATES) {
    check(`${t.event} uses exactly {{1}} {{2}} {{3}}`,
      JSON.stringify(variablesIn(t.body)) === JSON.stringify([1, 2, 3]),
      JSON.stringify(variablesIn(t.body)));
  }
  // Meta reviews against the samples, and rejects a multi-line one —
  // which is the same trap templateSafe exists for at send time.
  for (const [k, v] of Object.entries(SAMPLE_VARIABLES)) {
    check(`sample {{${k}}} is single-line and tab-free`,
      !/[\n\t]/.test(v) && !/ {4}/.test(v), JSON.stringify(v));
  }
}

console.log('\n── 3. What actually goes to Twilio ──');
{
  const { impl, calls } = fakeTwilio();
  const r = await createTemplate(CFG, VENDOR_TEMPLATES[0],
    { fetchImpl: impl });
  check('it returns the Content SID', /^HX/.test(r.sid || ''), r.error || '');
  check('creation posts twilio/text with the body',
    calls[0].body.types['twilio/text'].body === VENDOR_TEMPLATES[0].body);
  check('and carries the sample variables Meta reviews',
    calls[0].body.variables['3'] === SAMPLE_VARIABLES[3]);
  check('language is English', calls[0].body.language === 'en');
  check('credentials go in a Basic auth header, not the body',
    /^Basic /.test(calls[0].headers.Authorization) &&
    !JSON.stringify(calls[0].body).includes(CFG.token));
  // Utility, not Marketing: these are transactional messages to a
  // supplier. Marketing costs more and a recipient's preferences can
  // suppress it — on a vendor instruction that is a dropped booking.
  check('approval is requested as UTILITY, never Marketing',
    calls[1].body.category === 'UTILITY');
}

console.log('\n── 4. A failed approval does not lose the template ──');
{
  const { impl } = fakeTwilio({ approveOk: false });
  const r = await createTemplate(CFG, VENDOR_TEMPLATES[0],
    { fetchImpl: impl });
  // The template EXISTS and has a usable SID. Reporting this as a
  // create failure would send somebody hunting for something that is
  // already on the account.
  check('creation still succeeds', r.ok === true && /^HX/.test(r.sid));
  check('and the approval problem is reported, not swallowed',
    /approval request failed/.test(r.status), r.status);
}

console.log('\n── 5. Idempotent by EVENT ──');
{
  const db = memDb();
  const { impl } = fakeTwilio();
  const first = await ensureVendorTemplates(db, CFG, { fetchImpl: impl });
  // Six now, not two. Four of the eight vendor events had no template
  // for any service — read live off the admin — and an uncovered event
  // falls back to free-form text, which WhatsApp delivers only inside a
  // 24-hour window and otherwise drops without an error. "Quotation
  // approved" and "Request cancelled" were among them.
  const EXPECTED = ['needBooking', 'paymentReceived', 'quoteApproved',
    'quoteReceived', 'requestCancelled', 'requestUpdated'];
  check('every missing event is created',
    first.filter((r) => r.ok).length === EXPECTED.length,
    JSON.stringify(first.map((r) => r.event)));
  check('and all are registered so the send paths can find them',
    (await db.collection('vendorWaTemplates').get()).docs.length ===
      EXPECTED.length);
  check('registered against the right events',
    (await db.collection('vendorWaTemplates').get()).docs
      .map((d) => d.data().event).sort().join(',') === EXPECTED.join(','));
  check('service is blank, so they cover every service',
    (await db.collection('vendorWaTemplates').get()).docs
      .every((d) => d.data().service === ''));

  const second = await ensureVendorTemplates(db, CFG, { fetchImpl: impl });
  check('running it again creates NOTHING',
    second.every((r) => r.skipped), JSON.stringify(second));
  check('and does not duplicate the registrations',
    (await db.collection('vendorWaTemplates').get()).docs.length ===
      EXPECTED.length);
}

console.log('\n── 6. It respects templates registered by hand ──');
{
  const db = memDb();
  // Somebody already built needBooking in the console and registered
  // it. That event is covered; touching it would create a second
  // template competing for the same event.
  await db.collection('vendorWaTemplates').add({
    name: 'Hand-made', sid: 'HXmanual', service: '',
    event: 'needBooking', enabled: true,
  });
  const { impl } = fakeTwilio();
  const r = await ensureVendorTemplates(db, CFG, { fetchImpl: impl });
  check('the covered event is skipped',
    r.find((x) => x.event === 'needBooking').skipped !== undefined);
  check('the uncovered one is still created',
    r.find((x) => x.event === 'paymentReceived').ok === true);

  // A DISABLED template is not coverage: it blocks the send with a
  // named error rather than falling back, so the event is worse off
  // than with nothing at all.
  const db2 = memDb();
  await db2.collection('vendorWaTemplates').add({
    name: 'Off', sid: 'HXoff', service: '',
    event: 'needBooking', enabled: false,
  });
  const r2 = await ensureVendorTemplates(db2, CFG,
    { fetchImpl: fakeTwilio().impl });
  check('a DISABLED template does not count as coverage',
    r2.find((x) => x.event === 'needBooking').ok === true);
}

console.log('\n── 7. A create failure is reported per template ──');
{
  const db = memDb();
  const { impl } = fakeTwilio({ createOk: false });
  const r = await ensureVendorTemplates(db, CFG, { fetchImpl: impl });
  check('both are reported failed', r.every((x) => x.ok === false));
  check('with Twilio\'s own message, not a generic one',
    /invalid body/.test(r[0].error), r[0].error);
  check('and nothing is registered',
    (await db.collection('vendorWaTemplates').get()).docs.length === 0);
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
