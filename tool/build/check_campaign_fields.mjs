#!/usr/bin/env node
// Every campaign form field must have somewhere to go.
//
// ── THE DEFECT THIS EXISTS TO MAKE UNREACHABLE ─────────────────────────
//
// `composeMarketingSubmission` built one map of the customer's answers,
// keyed by the human LABEL: `details['Room type'] = 'Deluxe'`. The vendor
// row builders in functions/vendor-row.js look answers up by field KEY —
// `pick(d, "roomType")`, `num(d.makkahNights)` — so every one of them
// resolved to nothing. A hotel campaign's supplier received a row with no
// room type, no meal plan, no star rating and no preferred hotel; an
// Umrah campaign's supplier got no nights, no hotel category and neither
// the visa nor the transport flag.
//
// And it reported SUCCESS. `emptyRequirementPayload` only fires when the
// payload is entirely empty, and adults, children and the travel dates
// are promoted to top-level fields — so they were populated, the guard
// stayed quiet, the fan-out recorded a delivery, and the desk had no
// reason to look. A vendor quoting against half a question is worse than
// a vendor who never got the question, because somebody acts on the
// answer.
//
// Two languages, no shared type, and the compiler cannot see across the
// gap. So this walks it: for every service form, every field key must be
// accounted for — read by that service's builder, carried by the
// VENDOR_FIELDS allowlist, or declared customer-only with a reason.
// Adding a field now forces that decision instead of deferring it to a
// supplier's confused reply.
import { readFileSync } from 'node:fs';

const dart = readFileSync('lib/features/marketing/campaign_form_spec.dart',
  'utf8');
const vendorRow = readFileSync('functions/vendor-row.js', 'utf8');
const fanout = readFileSync('functions/request-fanout.js', 'utf8');

// Fields the customer is asked but a supplier is deliberately NOT told.
// Each needs a reason, because "the builder ignores it" is exactly what
// the defect above looked like from here.
const CUSTOMER_ONLY = {
  flexibleDates: 'a negotiating position, not a requirement — telling a '
    + 'supplier the dates are flexible before they quote invites a worse '
    + 'fare, so the desk decides when to mention it',
  days: 'the umrah builder derives the package length from the Makkah '
    + 'and Madinah nights; the transport builder DOES read this one, and '
    + 'is matched above',
};

function serviceForms() {
  // `const MarketingFormSpec kXForm = MarketingFormSpec(` … `);`
  const out = {};
  const re = /const MarketingFormSpec k\w+ = MarketingFormSpec\(([\s\S]*?)\n\);/g;
  for (const m of dart.matchAll(re)) {
    const body = m[1];
    const key = (body.match(/serviceKey:\s*'([^']+)'/) || [])[1];
    if (!key) continue;
    out[key] = [...body.matchAll(/FormFieldSpec\(\s*'([a-zA-Z]\w*)'/g)]
      .map((f) => f[1]);
  }
  return out;
}

/** Every key read by a chunk of builder source. */
function keysIn(body, into = new Set()) {
  for (const m of body.matchAll(/pick\(d,\s*([^)]*)\)/g)) {
    for (const q of m[1].matchAll(/"([^"]+)"/g)) into.add(q[1]);
  }
  for (const m of body.matchAll(/\bd\.([a-zA-Z]\w*)/g)) into.add(m[1]);
  return into;
}

/** The source of a top-level `function name(...)`, or ''. */
function fnBody(name) {
  const at = vendorRow.indexOf(`\nfunction ${name}(`);
  if (at < 0) return '';
  const end = vendorRow.indexOf('\n}', at);
  return vendorRow.slice(at, end);
}

/**
 * The keys one builder actually looks up — following its helpers.
 *
 * A builder rarely reads everything itself: the flight row gets its
 * origin and destination from `routeOf(d)`, which picks `from`/`origin`/
 * `departureCity` internally. Stopping at the builder body would report
 * `from` and `to` as unreached and send someone to fix working code,
 * which is how a guard trains people to ignore it.
 */
function builderKeys(service) {
  const at = vendorRow.indexOf(`\n  ${service}: (d) => ({`);
  if (at < 0) return null;
  const end = vendorRow.indexOf('\n  }),', at);
  const body = vendorRow.slice(at, end);
  const keys = keysIn(body);
  // One level of indirection is enough for the helpers that exist; a
  // helper calling a helper would need a real walk, and there are none.
  for (const m of body.matchAll(/\b([a-z]\w*(?:Of|Cell|Between))\(/g)) {
    keysIn(fnBody(m[1]), keys);
  }
  return keys;
}

const sheetModel = readFileSync('functions/sheet-model.js', 'utf8');
const vendorFields = new Set(
  [...(fanout.match(/const VENDOR_FIELDS = \[([\s\S]*?)\];/) || ['', ''])[1]
    .matchAll(/"([^"]+)"/g)].map((m) => m[1]));

const problems = [];
const forms = serviceForms();
if (!Object.keys(forms).length) {
  problems.push('parsed no forms out of campaign_form_spec.dart — this '
    + 'guard has gone blind, which is worse than the defect');
}

for (const [service, fields] of Object.entries(forms)) {
  const keys = builderKeys(service);
  if (!keys) {
    problems.push(`${service}: no vendor-row builder. A form whose `
      + 'answers reach no supplier is a form that loses the quote.');
    continue;
  }
  const reached = fields.filter((f) => keys.has(f));
  if (!reached.length) {
    problems.push(`${service}: NOT ONE of its ${fields.length} field keys `
      + `is read by the ${service} builder. This is the label-keyed `
      + 'defect exactly: the vendor gets a hollow row and the fan-out '
      + 'still reports a delivery.');
  }
  for (const f of fields) {
    // VENDOR_FIELDS feeds only the legacy /exec row and the owner's
    // master row. A supplier on the Gateway receives the builder's
    // columns and nothing else, so a field that reaches VENDOR_FIELDS
    // alone reaches a Gateway supplier not at all. Every campaign
    // service has a Gateway tab; the escape is kept for the day one
    // does not, and says so.
    const gatewayTab = !!(sheetModel.match(
      new RegExp(`\\b${service}:\\s*\\{[\\s\\S]*?tab:`)));
    if (keys.has(f) || (!gatewayTab && vendorFields.has(f)) ||
        CUSTOMER_ONLY[f]) continue;
    problems.push(`${service}.${f}: asked of the customer and read by `
      + 'nobody. Either the builder should pick it up, or add it to '
      + 'CUSTOMER_ONLY in this file with the reason a supplier does not '
      + 'need it.');
  }
}

// The composer must key `details` by field key. A regression to labels
// would satisfy every check above — the keys would still exist in the
// Dart — so the write itself is pinned.
const composer = readFileSync(
  'lib/features/marketing/campaign_submission.dart', 'utf8');
if (!/if \(v\(f\.key\)\.isNotEmpty\) f\.key: v\(f\.key\)/.test(composer)) {
  problems.push('campaign_submission.dart: `details` is no longer keyed '
    + 'by f.key. The vendor row builders look answers up by key; keying '
    + 'this map by f.label is what hollowed out every campaign row.');
}
if (!/if \(v\(f\.key\)\.isNotEmpty\) f\.label: v\(f\.key\)/.test(composer)) {
  problems.push('campaign_submission.dart: `formAnswers` is no longer '
    + 'keyed by f.label. The CRM lead dialog and the Central Leads '
    + "register render it, and both want the customer's own words.");
}

if (problems.length) {
  console.error('campaign form fields:\n');
  for (const p of problems) console.error(`  · ${p}\n`);
  process.exit(1);
}
const n = Object.values(forms).reduce((a, f) => a + f.length, 0);
console.log(`campaign fields ok — ${n} fields across `
  + `${Object.keys(forms).length} forms, every one accounted for`);
