// The approved template rides on the DOCUMENT — and both consumers of
// that document have to honour it.
//
// fanOut queues a vendor WhatsApp message during quiet hours by writing
// a vendorMessages doc carrying `contentSid` and `contentVariables`:
// the template it resolved and validated at queue time. TWO different
// pieces of code later send that document.
//
//   message-flush.js       honoured them ("the template rides on the
//                          doc") and sent the approved template
//   vendor-message.js      called sendWhatsApp with no opts at all, so
//                          both fields were dropped and the message
//                          went FREE-FORM
//
// A queued message is by definition being sent outside the 24-hour
// window, and Meta drops a business-initiated free-form message there
// without telling anybody. Twilio still returns 201, so `sent: true`
// was written and the desk's comms log showed a green delivery for a
// message the supplier never saw. Nobody chased a quote that was never
// actually asked for.
//
// This suite reads both files and asserts they agree, because the bug
// was never in either one alone — it was in the two of them describing
// the same document differently.
import { readFileSync } from 'node:fs';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const flush = read('../../functions/message-flush.js');
const vendor = read('../../functions/vendor-message.js');
const fanout = read('../../functions/request-fanout.js');

// ── The producer really does attach a template ─────────────────────────

check('fanOut writes contentSid onto the queued vendorMessages doc',
  /collection\("vendorMessages"\)[\s\S]{0,700}?contentSid:\s*tpl\.sid/
    .test(fanout));
check('and contentVariables beside it',
  /collection\("vendorMessages"\)[\s\S]{0,700}?contentVariables:/
    .test(fanout));

// ── Both consumers honour it ───────────────────────────────────────────

for (const [label, src] of [
  ['message-flush.js', flush],
  ['vendor-message.js', vendor],
]) {
  check(`${label} passes contentSid through to sendWhatsApp`,
    /sendWhatsApp\([\s\S]{0,400}?contentSid:/.test(src));
  check(`${label} passes contentVariables too`,
    /sendWhatsApp\([\s\S]{0,400}?contentVariables:/.test(src));
  check(`${label} reads them from the DOCUMENT, not from a local `
    + `re-resolution`, /\bm(sg)?\.contentSid\b/.test(src));
}

// ── The specific regression ────────────────────────────────────────────
//
// The defect was a bare five-argument call, so assert that no send
// which consumes a VENDOR message drops the options argument.
//
// Scoped deliberately. message-flush.js also drains internalMessages —
// alerts to MavensFly's own number, written by vendor-pull.js with only
// { to, body, sent } and never a template — and that send is correctly
// bare. The first draft of this suite asserted "no bare send anywhere"
// and flagged it, which was the TEST being wrong rather than the code:
// a guard that fires on correct code gets switched off, and then it
// guards nothing.
const VENDOR_SCOPE = {
  // Everything before the internalMessages drain is the vendorMessages
  // loop; that split is what makes the assertion below specific.
  'message-flush.js': flush.slice(
      0, flush.indexOf('.collection("internalMessages")')),
  'vendor-message.js': vendor,
};
for (const [label, src] of Object.entries(VENDOR_SCOPE)) {
  const bare = [...src.matchAll(
    /sendWhatsApp\(\s*[\w.]+\s*,\s*[\w.]+\s*,\s*[\w.]+\s*,\s*[\w.]+\s*,[^;]*?\)\s*;/g)]
    .filter((m) => !/contentSid/.test(m[0]));
  check(`${label}'s VENDOR send never drops the template options`,
    bare.length === 0, bare.map((m) => m[0].slice(0, 90)).join(' | '));
}
check('and the vendor scope of message-flush.js is a real slice, not '
  + 'an empty string hiding the assertion',
  VENDOR_SCOPE['message-flush.js'].includes('sendWhatsApp('),
  `${VENDOR_SCOPE['message-flush.js'].length} chars`);
check('the internal-alert send stays deliberately bare — those '
  + 'documents carry no template and go to our own number',
  /sendWhatsApp\(sid, token, from, to, msg\.body \|\| ""\);/
    .test(flush.slice(
        flush.indexOf('.collection("internalMessages")'))));

// ── The guard must not pass vacuously ──────────────────────────────────
//
// Every assertion above is a regex over source. If a refactor renames
// sendWhatsApp, they all stop matching and quietly report success — the
// exact failure mode that let two tests pass for the wrong reason
// earlier in this project.
const sends = (s) => (s.match(/sendWhatsApp\(/g) || []).length;
check('both files actually contain sends for this suite to inspect',
  sends(flush) > 0 && sends(vendor) > 0,
  `flush=${sends(flush)} vendor=${sends(vendor)}`);
check('and fanOut still queues into vendorMessages',
  /collection\("vendorMessages"\)/.test(fanout));

console.log(`\n  ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
