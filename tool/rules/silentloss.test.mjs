// A request accepted by the public page must never reach nobody
// quietly.
//
// ── WHAT HAPPENED ──────────────────────────────────────────────────────
//
// A real customer submitted a multi-city request on the promo page. The
// page said "Request submitted successfully" and gave them a request
// number. The row reached neither vendor sheet. Nothing anywhere showed
// an error — not the public page, not the admin.
//
// The mechanism was a column I added. `Campaign` was filled from the
// attribution tag, which carries the raw UTM string from the ad click:
//
//   SAUDIA Promo 2026 | utm_source=facebook&utm_campaign=120210987654321
//
// Meta and Google both use 15-17 digit campaign ids. The Gateway's PII
// guard — correctly cautious about a phone number reaching a supplier —
// read that as contact details and refused the WHOLE row. Apps Script
// answers HTTP 200 for a refusal, so the caller saw a 200 and moved on.
//
// Three separate things had to be true for a customer request to
// vanish, and each one is asserted here:
//   1. the payload carried marketing data it had no business carrying;
//   2. the guard could not tell an ad id from a phone number;
//   3. a 200 that wrote nothing was read as a success.
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { gatewayRow } = require('../../functions/vendor-row.js');

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const GW = readFileSync(`${ROOT}/tool/sheets/mavensfly-gateway.gs`, 'utf8');
const FANOUT = readFileSync(`${ROOT}/functions/request-fanout.js`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

/** The Gateway's PII guard, lifted from source so this tests the real one. */
const piiSrc = /var looksLikePii = function \(v\) \{[\s\S]*?\n  \};/.exec(GW)[0]
  .replace('var looksLikePii = function (v) {', 'function looksLikePii(v) {')
  .replace(/;\s*$/, '');
// eslint-disable-next-line no-new-func
const looksLikePii = new Function(`${piiSrc}; return looksLikePii;`)();

console.log('\nsilent loss — 1. the payload carries no marketing data');

{
  const req = {
    kind: 'procurement', number: 'MF-REQ-20260815-9874',
    campaignId: 'saudi-promo-tickets',
    // What the campaign page actually sends.
    campaign: 'SAUDIA Promo 2026 | utm_source=facebook&' +
      'utm_campaign=120210987654321&utm_content=carousel_a',
    details: { from: 'Lahore', to: 'Jeddah', departDate: '2026-08-25',
      adults: 2, children: 1, infants: 1, cabin: 'Economy' },
  };
  const gr = gatewayRow('flight', req,
    { name: 'Air tickets', campaignName: 'SAUDIA Promo 2026',
      campaignId: 'saudi-promo-tickets', slaHours: 24 });
  check('the Campaign column carries the campaign NAME',
    gr.row.Campaign === 'SAUDIA Promo 2026', gr.row.Campaign);
  check('the raw UTM string never reaches the sheet',
    !JSON.stringify(gr.row).includes('utm_'), JSON.stringify(gr.row.Campaign));
  check('nor does the ad platform campaign id',
    !JSON.stringify(gr.row).includes('120210987654321'));

  // An unnamed campaign still identifies itself, rather than going blank.
  const gr2 = gatewayRow('flight', req,
    { name: 'Air tickets', campaignName: '',
      campaignId: 'saudi-promo-tickets', slaHours: 24 });
  check('an unnamed campaign falls back to its slug, not the tag',
    gr2.row.Campaign === 'saudi-promo-tickets', gr2.row.Campaign);
}

console.log('\nsilent loss — 2. the guard knows an ad id from a phone number');

check('a Meta campaign id is NOT treated as contact details',
  !looksLikePii('SAUDIA Promo 2026 | utm_campaign=120210987654321'));
check('a gclid is NOT treated as contact details',
  !looksLikePii('Promo | gclid=Cj0KCQjw1234567890abcdefg'));
// The guard still has to do its actual job.
check('a bare phone number is STILL refused',
  looksLikePii('call us on 03257359610'));
check('a phone sitting beside a utm token is STILL refused',
  looksLikePii('utm_source=fb whatsapp 0325 735 9610'));
check('an email is STILL refused', looksLikePii('ali@example.com'));
check('a request reference is not a phone number',
  !looksLikePii('MF-REQ-20260815-9874'));
check('a date is not a phone number', !looksLikePii('2026-09-15'));
check('a route is not a phone number', !looksLikePii('Lahore → Jeddah'));

console.log('\nsilent loss — 3. a 200 that wrote nothing is not a success');

check('every unconfirmed delivery is checked against the sheet',
  /if \(!r\.ok\) \{[\s\S]{0,400}action: "readRequest"/.test(FANOUT),
  'the readRequest confirmation is still transport-error-only');
check('a confirmed-absent row is marked as such',
  /confirmedAbsent/.test(FANOUT));
check('the Gateway\'s own refusal is translated into a named reason',
  /function gatewayReason/.test(FANOUT));
check('pii_in_payload gets a sentence a human can act on',
  /pii_in_payload:/.test(FANOUT));
check('forbidden_sheet gets one too', /forbidden_sheet:/.test(FANOUT));
check('unauthorized gets one too', /unauthorized:/.test(FANOUT));
check('the reason is recorded per vendor on the ledger',
  /reason: r\.reason \|\| gatewayReason\(r\)/.test(FANOUT));
check('the verbatim gateway body is kept alongside the reason',
  /body: r\.body,/.test(FANOUT));
check('status only advances when a row actually landed',
  /delivered > 0 \|\| \(sheetOff && waDelivered > 0\)/.test(FANOUT));
check('a request whose deliveries all failed is flagged, not left normal',
  /deliveryFailed: !sheetOff && vendors\.length > 0 && delivered === 0/
    .test(FANOUT));

console.log('\nsilent loss — one tab must not take down the whole sync');

check('syncVendorTabs collects per-tab results',
  /tabResults\.push\(\{ tab: n, ok: true, unchanged:/.test(GW));
// "Synced 8 tabs" was equally true of a run that changed nothing and a
// run that rewrote all eight. Running it twice and seeing the second
// run say there was nothing left to do is how a migration gets trusted,
// so each tab reports what it actually did.
check('and says whether the tab actually changed',
  /unchanged: !!m\.unchanged/.test(GW));
check('a failing tab is recorded and the next one still runs',
  /catch \(err\) \{\s*\n?\s*tabResults\.push\(\{ tab: n, ok: false/.test(GW));
check('the caller is told which tabs failed', /failedTabs: failed/.test(GW));
check('and gets the resulting layout back in the same call',
  /layout: verifyLayout_\(ss\)/.test(GW));
// The rescue used to be a special case with its own fallback path.
// It is now just one of the operations the planner emits — a stranded
// column is a column in the wrong position, and a move fixes it like any
// other. See headerplan.test.mjs.
check('a stranded column is repaired by the ordinary planner',
  /function planHeaderOps_/.test(GW) && /op: "move"/.test(GW));
// This used to assert that a failure mid-migration reported how far it
// had got. It reported honestly on a design that could half-rewrite a
// live tab, and one did: three real requests were emptied. A migration
// now commits in a single write behind a backup, so the failure report
// is a restorable tab name rather than an operation count.
check('a failure mid-migration names a tab that can be restored',
  /The tab BEFORE this ran is kept as/.test(GW) &&
  !/partial: true/.test(GW));

console.log('\nsilent loss — the money columns read correctly');

check('rate columns carry a thousands separator',
  /setNumberFormat\("#,##0"\)/.test(GW));
check('and no data validation, which on a numeric cell means nothing',
  /setNumberFormat\("#,##0"\)\s*\n?\s*\.setDataValidation\(null\)/.test(GW));

console.log(`\nsilentloss: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
